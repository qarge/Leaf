// SPDX-License-Identifier: PolyForm-Noncommercial-1.0.0
// Copyright (c) 2026 <OWNER>

import AppKit
import MarkdownEngine

/// A live-preview Markdown editor on TextKit 2 (ADR-0003, ADR-0011).
///
/// `NSTextStorage` always holds the plain Markdown text: styling is produced for display only, per paragraph,
/// from a `MarkdownDocument` that mirrors every storage edit. The syntax of the lines under the selection is
/// shown; everywhere else it is hidden.
public final class MarkdownEditor: NSObject, NSTextViewDelegate, NSTextStorageDelegate, NSTextContentStorageDelegate,
    NSTextLayoutManagerDelegate
{
    public let scrollView: NSScrollView
    public let textView: MarkdownTextView
    public private(set) var document = MarkdownDocument("")

    /// Called after every change of the text made by the user (typing, paste, undo, checkbox clicks).
    public var onTextChange: (() -> Void)?
    public var onCancel: (() -> Void)? {
        get { textView.onCancel }
        set { textView.onCancel = newValue }
    }

    /// Shows the raw Markdown with no styling.
    public var showsMarkdownSource = false {
        didSet { if showsMarkdownSource != oldValue { invalidateDisplay(fullRange) } }
    }

    let style = EditorStyle()
    private lazy var styler = ParagraphStyler(style: style)
    private let undo = UndoManager()
    private var isLoading = false
    /// Character ranges (whole lines) whose syntax is currently shown.
    private var revealed: [NSRange] = []
    private var pendingInvalidation: NSRange?

    private var storage: NSTextStorage { textView.textStorage! }
    private var contentStorage: NSTextContentStorage { textView.textContentStorage! }
    private var layoutManager: NSTextLayoutManager { textView.textLayoutManager! }
    private var fullRange: NSRange { NSRange(location: 0, length: storage.length) }

    public override init() {
        scrollView = MarkdownTextView.scrollableTextView()
        guard let textView = scrollView.documentView as? MarkdownTextView, textView.textLayoutManager != nil else {
            preconditionFailure("expected a TextKit 2 MarkdownTextView")
        }
        self.textView = textView
        super.init()
        textView.isRichText = false
        textView.allowsUndo = true
        textView.isAutomaticQuoteSubstitutionEnabled = false  // Markdown needs straight quotes and dashes
        textView.isAutomaticDashSubstitutionEnabled = false
        textView.isAutomaticLinkDetectionEnabled = false
        textView.textContainerInset = NSSize(width: 16, height: 28)
        textView.typingAttributes = style.baseAttributes
        textView.font = style.baseFont
        textView.delegate = self
        storage.delegate = self
        contentStorage.delegate = self
        layoutManager.delegate = self
        textView.editor = self
    }

    func appearanceDidChange() {
        invalidateDisplay(fullRange)
    }

    // MARK: Text

    public var text: String { storage.string }

    /// Replaces the whole text, clears undo and puts the caret at `selection` (default: the end).
    public func load(_ text: String, selection: NSRange? = nil) {
        isLoading = true
        document = MarkdownDocument(text)
        storage.setAttributedString(NSAttributedString(string: text, attributes: style.baseAttributes))
        isLoading = false
        pendingInvalidation = nil
        revealed = []
        let length = storage.length
        textView.setSelectedRange(selection.map { clamped($0) } ?? NSRange(location: length, length: 0))
        textView.scrollRangeToVisible(textView.selectedRange())
        undo.removeAllActions()
        updateRevealedLines()
    }

    // MARK: Mirroring edits into the parser

    public func textStorage(
        _ textStorage: NSTextStorage, didProcessEditing editedMask: NSTextStorageEditActions,
        range editedRange: NSRange,
        changeInLength delta: Int
    ) {
        guard editedMask.contains(.editedCharacters), !isLoading else { return }
        let replaced = NSRange(location: editedRange.location, length: editedRange.length - delta)
        let replacement = textStorage.mutableString.substring(with: editedRange)
        let changedLines = document.replaceCharacters(in: replaced, with: replacement)
        assert(document.length == textStorage.length, "MarkdownDocument out of sync with the text")

        // Lines whose block structure changed may lie outside the edited paragraphs, which TextKit refreshes
        // itself; refresh them once the edit is complete.
        let first = document.line(at: changedLines.lowerBound)
        let last = document.line(at: changedLines.upperBound - 1)
        let affected = NSRange(
            location: first.range.location,
            length: NSMaxRange(last.range) + last.separatorLength - first.range.location)
        pendingInvalidation =
            pendingInvalidation.map { NSUnionRange(shift($0, by: replaced, delta: delta), affected) }
            ?? affected
        revealed = revealed.map { shift($0, by: replaced, delta: delta) }
    }

    public func textDidChange(_ notification: Notification) {
        flushInvalidation()
        onTextChange?()
    }

    public func textViewDidChangeSelection(_ notification: Notification) {
        flushInvalidation()
        updateRevealedLines()
    }

    public func undoManager(for view: NSTextView) -> UndoManager? { undo }

    /// `range` limited to the text. Unlike `NSIntersectionRange`, keeps an empty range at the very end
    /// (which `NSIntersectionRange` turns into `{0, 0}`).
    private func clamped(_ range: NSRange) -> NSRange {
        let location = min(max(range.location, 0), storage.length)
        return NSRange(location: location, length: min(NSMaxRange(range), storage.length) - location)
    }

    /// Where a range recorded before an edit lies afterwards.
    private func shift(_ range: NSRange, by replaced: NSRange, delta: Int) -> NSRange {
        if range.location >= NSMaxRange(replaced) {
            return NSRange(location: range.location + delta, length: range.length)
        }
        if NSMaxRange(range) <= replaced.location { return range }
        return NSRange(location: min(range.location, replaced.location), length: max(0, range.length + delta))
    }

    // MARK: Showing syntax under the selection

    private func updateRevealedLines() {
        let now = revealedRanges()
        guard now != revealed else { return }
        let previous = revealed
        revealed = now
        for range in previous + now { invalidateDisplay(range) }
    }

    private func revealedRanges() -> [NSRange] {
        guard !showsMarkdownSource else { return [] }
        return textView.selectedRanges.map { value in
            let selection = clamped(value.rangeValue)
            let first = document.line(at: document.lineIndex(containing: selection.location))
            let last = document.line(at: document.lineIndex(containing: NSMaxRange(selection)))
            return NSRange(
                location: first.range.location,
                length: NSMaxRange(last.range) + last.separatorLength - first.range.location)
        }
    }

    private func isRevealed(_ line: MarkdownDocument.Line) -> Bool {
        // While loading, the selection still points into the previous text; the caret line is revealed afterwards.
        guard !isLoading else { return false }
        return textView.selectedRanges.contains { value in
            let selection = clamped(value.rangeValue)
            return selection.location <= NSMaxRange(line.range) && NSMaxRange(selection) >= line.range.location
        }
    }

    // MARK: Invalidation

    /// Makes TextKit ask for these paragraphs again, without changing the text or its attributes.
    private func invalidateDisplay(_ range: NSRange) {
        let range = NSIntersectionRange(range, fullRange)
        guard range.length > 0 || storage.length == 0 else { return }
        guard storage.editedMask.isEmpty else {  // cannot re-enter an edit; try again once it is over
            pendingInvalidation = pendingInvalidation.map { NSUnionRange($0, range) } ?? range
            DispatchQueue.main.async { [weak self] in self?.flushInvalidation() }
            return
        }
        storage.beginEditing()
        storage.edited(.editedAttributes, range: range, changeInLength: 0)
        storage.endEditing()
    }

    private func flushInvalidation() {
        guard let range = pendingInvalidation else { return }
        pendingInvalidation = nil
        invalidateDisplay(range)
    }

    // MARK: TextKit 2 delegates

    public func textContentStorage(_ textContentStorage: NSTextContentStorage, textParagraphWith range: NSRange)
        -> NSTextParagraph?
    {
        guard !showsMarkdownSource, document.length == storage.length, NSMaxRange(range) <= storage.length else {
            return nil
        }
        let line = document.line(at: document.lineIndex(containing: range.location))
        guard line.range.location == range.location else { return nil }
        let paragraph = storage.mutableString.substring(with: range)
        let styled = styler.attributedParagraph(
            paragraph, line: line, spans: document.spans(inLineAt: line.index), active: isRevealed(line))
        return NSTextParagraph(attributedString: styled)
    }

    public func textLayoutManager(
        _ textLayoutManager: NSTextLayoutManager, textLayoutFragmentFor location: any NSTextLocation,
        in textElement: NSTextElement
    ) -> NSTextLayoutFragment {
        let range = textElement.elementRange
        guard !showsMarkdownSource, let range, document.length == storage.length else {
            return NSTextLayoutFragment(textElement: textElement, range: range)
        }
        let start = contentStorage.offset(from: contentStorage.documentRange.location, to: range.location)
        let line = document.line(at: document.lineIndex(containing: start))
        let decorations = styler.decorations(
            line: line, spans: document.spans(inLineAt: line.index), active: isRevealed(line),
            appearance: textView.effectiveAppearance)
        guard !decorations.isEmpty else { return NSTextLayoutFragment(textElement: textElement, range: range) }
        return DecoratedLayoutFragment(
            textElement: textElement, range: range, decorations: decorations, quoteIndent: style.quoteIndent)
    }

    // MARK: Commands

    func handleNewline() -> Bool {
        run { EditCommands.newline(text: $0, document: document, selection: $1) }
    }

    func handleTab(outdent: Bool) -> Bool {
        run { EditCommands.indent(text: $0, document: document, selection: $1, outdent: outdent) }
    }

    func toggleWrap(_ marker: String) {
        _ = run { EditCommands.toggleWrap(marker, text: $0, selection: $1) }
    }

    func insertLink() {
        _ = run { EditCommands.insertLink(text: $0, selection: $1) }
    }

    /// Applies a command as one undoable edit. Returns `false` when the command does not apply here, so the text
    /// view falls back to its default behaviour (also while an input method is composing text).
    private func run(_ command: (NSString, NSRange) -> TextEdit?) -> Bool {
        guard textView.isEditable, !textView.hasMarkedText(), textView.selectedRanges.count == 1,
            let edit = command(storage.mutableString, clamped(textView.selectedRange()))
        else { return false }
        if storage.mutableString.substring(with: edit.range) != edit.replacement {
            textView.breakUndoCoalescing()
            guard textView.shouldChangeText(in: edit.range, replacementString: edit.replacement) else { return true }
            storage.replaceCharacters(
                in: edit.range, with: NSAttributedString(string: edit.replacement, attributes: style.baseAttributes))
            textView.didChangeText()
            textView.breakUndoCoalescing()
        }
        textView.setSelectedRange(edit.selection)
        textView.scrollRangeToVisible(edit.selection)
        return true
    }

    // MARK: Clicks

    /// ⌘-click opens a link; a click on a drawn checkbox toggles it.
    func handleClick(at point: NSPoint, modifiers: NSEvent.ModifierFlags) -> Bool {
        guard !showsMarkdownSource, storage.length > 0 else { return false }
        let index = textView.characterIndexForInsertion(at: point)
        let line = document.line(at: document.lineIndex(containing: min(index, storage.length)))
        let spans = document.spans(inLineAt: line.index)
        let offset = index - line.range.location

        if modifiers.contains(.command), let url = link(in: spans, near: offset) {
            NSWorkspace.shared.open(url)
            return true
        }
        guard !isRevealed(line), let box = spans.first(where: { if case .taskMarker = $0.kind { true } else { false } })
        else { return false }
        let boxRange = NSRange(location: line.range.location + box.range.location, length: box.range.length)
        var hit = false
        layoutManager.enumerateTextSegments(in: textRange(boxRange), type: .standard, options: []) { _, frame, _, _ in
            let origin = textView.textContainerOrigin
            hit = hit || frame.offsetBy(dx: origin.x, dy: origin.y).insetBy(dx: -3, dy: -3).contains(point)
            return !hit
        }
        guard hit else { return false }
        toggleTask(inLineAt: line.index)
        return true
    }

    /// Ticks or unticks the checkbox of a task line as an undoable edit.
    public func toggleTask(inLineAt index: Int) {
        let line = document.line(at: index)
        guard let checked = line.info.listItem?.checked,
            let box = document.spans(inLineAt: index).first(where: { $0.kind == .taskMarker(checked: checked) })
        else { return }
        let mark = NSRange(location: line.range.location + box.range.location + 1, length: 1)
        let replacement = checked ? " " : "x"
        guard textView.shouldChangeText(in: mark, replacementString: replacement) else { return }
        storage.replaceCharacters(in: mark, with: replacement)
        textView.didChangeText()
    }

    /// The URL of a link or bare URL at a line offset (clicks land between characters, so check both sides).
    func link(in spans: [Span], near offset: Int) -> URL? {
        for span in spans {
            guard NSLocationInRange(offset, span.range) || (offset > 0 && NSLocationInRange(offset - 1, span.range))
            else {
                continue
            }
            switch span.kind {
            case .link(let destination), .url(let destination):
                if let url = URL(string: destination), url.scheme != nil { return url }
            default:
                continue
            }
        }
        return nil
    }

    private func textRange(_ range: NSRange) -> NSTextRange {
        let start = contentStorage.location(contentStorage.documentRange.location, offsetBy: range.location)!
        let end = contentStorage.location(start, offsetBy: range.length)!
        return NSTextRange(location: start, end: end)!
    }
}
