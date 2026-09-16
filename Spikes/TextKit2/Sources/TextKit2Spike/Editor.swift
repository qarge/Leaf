// SPDX-License-Identifier: PolyForm-Noncommercial-1.0.0
// Copyright (c) 2026 <OWNER>

import AppKit

/// Where live-preview attributes live.
enum Strategy: String, CaseIterable {
    /// Attributes are written into NSTextStorage (restyled in `didProcessEditing` and on caret moves).
    case storage
    /// NSTextStorage stays plain; NSTextContentStorageDelegate returns styled paragraphs for display only.
    case display
}

/// An NSTextView on TextKit 2 with live-preview styling, a code-block background and drawn checkboxes.
final class SpikeEditor: NSObject, NSTextViewDelegate, NSTextStorageDelegate, NSTextContentStorageDelegate,
    NSTextLayoutManagerDelegate
{
    let strategy: Strategy
    let scrollView: NSScrollView
    let textView: NSTextView
    let styler = LineStyler()
    private(set) var codeBlocks = CodeBlocks()
    private(set) var switchedToTextKit1 = false
    private var activeLine = NSRange(location: NSNotFound, length: 0)
    private var pendingRestyle: NSRange?

    var layoutManager: NSTextLayoutManager { textView.textLayoutManager! }
    var contentStorage: NSTextContentStorage { textView.textContentStorage! }
    var string: NSString { textView.textStorage!.string as NSString }

    init(strategy: Strategy) {
        self.strategy = strategy
        scrollView = NSTextView.scrollableTextView()
        textView = scrollView.documentView as! NSTextView
        super.init()
        precondition(textView.textLayoutManager != nil, "expected a TextKit 2 text view")
        textView.isRichText = false
        textView.allowsUndo = true
        textView.isAutomaticQuoteSubstitutionEnabled = false
        textView.isAutomaticDashSubstitutionEnabled = false
        textView.textContainerInset = NSSize(width: 16, height: 16)
        textView.typingAttributes = styler.base
        textView.delegate = self
        layoutManager.delegate = self
        switch strategy {
        case .storage: textView.textStorage!.delegate = self
        case .display: contentStorage.delegate = self
        }
        NotificationCenter.default.addObserver(
            forName: NSTextView.willSwitchToNSLayoutManagerNotification, object: textView, queue: nil
        ) { [weak self] _ in
            MainActor.assumeIsolated { self?.switchedToTextKit1 = true }
        }
    }

    func load(_ text: String) {
        codeBlocks.rescan(text as NSString)
        textView.string = text
        activeLine = string.lineRange(for: textView.selectedRange())
        if strategy == .storage { restyle(NSRange(location: 0, length: string.length)) }
        textView.undoManager?.removeAllActions()
    }

    // MARK: Storage strategy

    func textStorage(
        _ textStorage: NSTextStorage, didProcessEditing editedMask: NSTextStorageEditActions,
        range editedRange: NSRange,
        changeInLength delta: Int
    ) {
        guard editedMask.contains(.editedCharacters) else { return }
        codeBlocks.shift(after: editedRange.location, by: delta)
        if editTouchedFence {
            editTouchedFence = false
            let before = codeBlocks.ranges
            codeBlocks.rescan(string)
            if before != codeBlocks.ranges {  // opening or closing a fence restyles everything after it
                styleWithoutEditing(
                    NSRange(location: editedRange.location, length: string.length - editedRange.location))
                return
            }
        }
        if textView.hasMarkedText() {  // never touch attributes of text being composed by an input method
            pendingRestyle = pendingRestyle.map { NSUnionRange($0, editedRange) } ?? editedRange
            return
        }
        styleWithoutEditing(editedRange)
        if let pending = pendingRestyle, NSMaxRange(pending) <= string.length {
            styleWithoutEditing(pending)
            pendingRestyle = nil
        }
    }

    /// Applies attributes to whole lines; call only where NSTextStorage allows attribute changes.
    private func styleWithoutEditing(_ range: NSRange) {
        let storage = textView.textStorage!
        let text = string
        let caretLine = text.lineRange(for: textView.selectedRange())
        text.enumerateSubstrings(in: text.lineRange(for: range), options: [.byLines]) { line, lineRange, _, _ in
            storage.setAttributes(self.styler.base, range: lineRange)
            self.styler.style(
                line ?? "",
                active: NSLocationInRange(lineRange.location, caretLine) || lineRange.location == caretLine.location,
                inCodeBlock: self.codeBlocks.contains(lineRange.location)
            ) { range, attributes in
                storage.addAttributes(
                    attributes, range: NSRange(location: lineRange.location + range.location, length: range.length))
            }
        }
    }

    private func restyle(_ range: NSRange) {
        let storage = textView.textStorage!
        storage.beginEditing()
        styleWithoutEditing(range)
        storage.endEditing()
    }

    // MARK: Display strategy

    func textContentStorage(_ textContentStorage: NSTextContentStorage, textParagraphWith range: NSRange)
        -> NSTextParagraph?
    {
        let storage = textContentStorage.textStorage!
        let paragraph = NSMutableAttributedString(attributedString: storage.attributedSubstring(from: range))
        let text = paragraph.string as NSString
        var lineLength = text.length
        while lineLength > 0, [0x0A, 0x0D, 0x2029].contains(text.character(at: lineLength - 1)) { lineLength -= 1 }
        let caret = textView.selectedRange().location
        let active = NSLocationInRange(caret, range) || caret == NSMaxRange(range) && lineLength == range.length
        styler.style(
            text.substring(to: lineLength), active: active, inCodeBlock: codeBlocks.contains(range.location)
        ) { range, attributes in
            paragraph.addAttributes(attributes, range: range)
        }
        return NSTextParagraph(attributedString: paragraph)
    }

    /// Makes TextKit 2 ask the delegate again for these paragraphs without changing any attribute.
    private func invalidateDisplay(_ range: NSRange) {
        let storage = textView.textStorage!
        storage.beginEditing()
        storage.edited(.editedAttributes, range: range, changeInLength: 0)
        storage.endEditing()
    }

    func textDidChange(_ notification: Notification) {
        guard strategy == .display else { return }
        // Characters changed: TextKit 2 re-requests the edited paragraph itself. Only fences affect other lines.
        if editTouchedFence {
            editTouchedFence = false
            let before = codeBlocks.ranges
            codeBlocks.rescan(string)
            if before != codeBlocks.ranges { invalidateDisplay(NSRange(location: 0, length: string.length)) }
        }
    }

    /// Set before an edit that adds or removes a fence line, so the block structure is rescanned.
    private var editTouchedFence = false

    func textView(
        _ textView: NSTextView, shouldChangeTextIn affectedCharRange: NSRange, replacementString: String?
    ) -> Bool {
        let replacement = replacementString ?? ""
        let line = string.lineRange(for: affectedCharRange)
        editTouchedFence = replacement.contains("`") || string.substring(with: line).contains("```")
        if strategy == .display {
            codeBlocks.shift(
                after: affectedCharRange.location, by: (replacement as NSString).length - affectedCharRange.length)
        }
        return true
    }

    // MARK: Shared

    /// Reveals the syntax of the line with the caret and hides it on the line the caret left.
    func textViewDidChangeSelection(_ notification: Notification) {
        guard !textView.hasMarkedText() else { return }
        let text = string
        let selection = textView.selectedRange()
        guard selection.location <= text.length else { return }
        let line = text.lineRange(for: NSRange(location: selection.location, length: 0))
        guard line != activeLine else { return }
        let previous = activeLine
        activeLine = line
        for range in [previous, line] where range.location != NSNotFound && NSMaxRange(range) <= text.length {
            switch strategy {
            case .storage: restyle(range)
            case .display: invalidateDisplay(range)
            }
        }
    }

    // MARK: Layout fragments

    func textLayoutManager(
        _ textLayoutManager: NSTextLayoutManager, textLayoutFragmentFor location: any NSTextLocation,
        in textElement: NSTextElement
    ) -> NSTextLayoutFragment {
        guard let elementRange = textElement.elementRange else {
            return NSTextLayoutFragment(textElement: textElement, range: nil)
        }
        let start = contentStorage.offset(from: contentStorage.documentRange.location, to: elementRange.location)
        if codeBlocks.contains(start) {
            return CodeBlockFragment(textElement: textElement, range: elementRange)
        }
        if let paragraph = textElement as? NSTextParagraph {
            let line = paragraph.attributedString.string
            let checked = line.hasPrefix("- [x] ") || line.hasPrefix("- [X] ")
            let caretLine = string.lineRange(for: textView.selectedRange())
            if (checked || line.hasPrefix("- [ ] ")) && !NSLocationInRange(start, caretLine) {
                let fragment = CheckboxFragment(textElement: textElement, range: elementRange)
                fragment.checked = checked
                return fragment
            }
        }
        return NSTextLayoutFragment(textElement: textElement, range: elementRange)
    }

    // MARK: Helpers for the benchmark

    func textRange(_ range: NSRange) -> NSTextRange {
        let start = contentStorage.location(contentStorage.documentRange.location, offsetBy: range.location)!
        let end = contentStorage.location(start, offsetBy: range.length)!
        return NSTextRange(location: start, end: end)!
    }

    /// Total width of the laid-out glyphs in `range`.
    func renderedWidth(of range: NSRange) -> CGFloat {
        var width: CGFloat = 0
        layoutManager.enumerateTextSegments(in: textRange(range), type: .standard, options: []) { _, frame, _, _ in
            width += frame.width
            return true
        }
        return width
    }

    func flushLayoutAndDisplay() {
        textView.layoutSubtreeIfNeeded()
        layoutManager.textViewportLayoutController.layoutViewport()
        textView.window?.displayIfNeeded()
    }
}

/// Draws a rounded background behind every line of a fenced code block.
/// Layout fragments are not main-actor isolated: TextKit 2 may lay them out and draw them off the main thread.
nonisolated final class CodeBlockFragment: NSTextLayoutFragment {
    override func draw(at point: CGPoint, in context: CGContext) {
        context.saveGState()
        let frame = CGRect(
            x: point.x - 6, y: point.y, width: layoutFragmentFrame.width + 12, height: layoutFragmentFrame.height)
        context.setFillColor(NSColor.quaternarySystemFill.cgColor)
        context.fill(frame)
        context.restoreGState()
        super.draw(at: point, in: context)
    }

    override var renderingSurfaceBounds: CGRect {
        super.renderingSurfaceBounds.union(
            CGRect(x: -6, y: 0, width: layoutFragmentFrame.width + 12, height: layoutFragmentFrame.height))
    }
}

/// Draws a checkbox over the transparent "[ ]" of a task line whose syntax is hidden.
nonisolated final class CheckboxFragment: NSTextLayoutFragment {
    var checked = false

    override func draw(at point: CGPoint, in context: CGContext) {
        super.draw(at: point, in: context)
        guard let line = textLineFragments.first else { return }
        let origin = line.locationForCharacter(at: 2)  // "[" follows "- "
        let symbol = NSImage(
            systemSymbolName: checked ? "checkmark.square.fill" : "square", accessibilityDescription: nil)!
        let size = CGSize(width: 15, height: 15)
        let rect = CGRect(
            x: point.x + line.typographicBounds.minX + origin.x,
            y: point.y + line.typographicBounds.minY + (line.typographicBounds.height - size.height) / 2,
            width: size.width, height: size.height)
        NSGraphicsContext.saveGraphicsState()
        NSGraphicsContext.current = NSGraphicsContext(cgContext: context, flipped: true)
        symbol.draw(in: rect)
        NSGraphicsContext.restoreGraphicsState()
    }
}
