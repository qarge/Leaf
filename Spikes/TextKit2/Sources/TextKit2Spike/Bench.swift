// SPDX-License-Identifier: PolyForm-Noncommercial-1.0.0
// Copyright (c) 2026 <OWNER>

import AppKit

struct Measurement {
    let check: String
    let value: String
    let budget: String
    let pass: Bool?  // nil = informational
}

/// Automated go/no-go checks from ADR-0003 on a 10,000-line document.
final class Bench {
    let editor: SpikeEditor
    let window: NSWindow
    private(set) var results: [Measurement] = []
    private var lineCount = 10_000

    private var textView: NSTextView { editor.textView }
    private var text: NSString { editor.string }

    init(strategy: Strategy) {
        editor = SpikeEditor(strategy: strategy)
        window = NSWindow(
            contentRect: NSRect(x: 60, y: 60, width: 820, height: 900), styleMask: [.titled, .resizable],
            backing: .buffered, defer: false)
        window.title = "TextKit 2 spike — \(strategy.rawValue)"
        window.contentView = editor.scrollView
        window.orderFrontRegardless()
    }

    func run(lines: Int) -> [Measurement] {
        lineCount = lines
        let document = SampleDocument.make(lines: lines)
        progress("open")
        let open = time { editor.load(document) }
        record("Open \(lines) lines (load + first viewport)", ms(open), "< 200 ms", open < 200)
        for (name, check) in [
            ("typing", typing), ("caret", caretMoves), ("markers", markers), ("fragments", layoutFragments),
            ("emoji", emoji), ("ime", inputMethod), ("undo", undo), ("scrolling", scrolling),
        ] {
            progress(name)
            check()
        }
        record(
            "Stays on TextKit 2 (no TextKit 1 fallback)",
            editor.switchedToTextKit1 ? "switched" : "yes", "no switch",
            !editor.switchedToTextKit1 && textView.textLayoutManager != nil)
        record(
            "Accessibility value is the full text", textView.accessibilityValue() == textView.string ? "yes" : "no",
            "info", nil)
        record("Lines styled in total", "\(editor.styler.linesStyled)", "info", nil)
        return results
    }

    // MARK: Checks

    private func typing() {
        select(location(ofLine: 5_000, containing: "Line "))
        let middle = samples(300) { textView.insertText("a", replacementRange: textView.selectedRange()) }
        record(
            "Typing, middle of document (p50 / p95 / max)", summary(middle), "p95 < 16 ms", percentile(middle, 95) < 16)

        select(text.length)
        let end = samples(200) { textView.insertText("z", replacementRange: textView.selectedRange()) }
        record("Typing, end of document", summary(end), "p95 < 16 ms", percentile(end, 95) < 16)

        select(location(ofLine: 3_000, containing: "Line "))
        let newlines = samples(60) { textView.insertNewline(nil) }
        let deletes = samples(60) { textView.deleteBackward(nil) }
        record("Return key (new paragraph)", summary(newlines), "p95 < 16 ms", percentile(newlines, 95) < 16)
        record("Delete backward (joins paragraphs)", summary(deletes), "p95 < 16 ms", percentile(deletes, 95) < 16)

        let fence = location(ofLine: 6_000, containing: "```swift")
        select(fence + 3)
        let fenceEdits = samples(20) { textView.insertText("s", replacementRange: textView.selectedRange()) }
        record(
            "Typing on a code fence line (rescans blocks)", summary(fenceEdits), "p95 < 16 ms",
            percentile(fenceEdits, 95) < 16)
    }

    private func caretMoves() {
        select(location(ofLine: 4_000, containing: "Line "))
        let moves = samples(300) { textView.moveDown(nil) }
        record("Caret down one line (hide + reveal)", summary(moves), "p95 < 16 ms", percentile(moves, 95) < 16)
    }

    private func markers() {
        let line = location(ofLine: 7_000, containing: "Line ")
        let bold = text.range(
            of: "**",
            range: NSRange(location: line, length: text.lineRange(for: NSRange(location: line, length: 0)).length)
        ).location
        select(location(ofLine: 6_990, containing: "Line "))
        let hidden = editor.renderedWidth(of: NSRange(location: bold, length: 2))
        select(bold + 4)
        let revealed = editor.renderedWidth(of: NSRange(location: bold, length: 2))
        select(location(ofLine: 6_990, containing: "Line "))
        let hiddenAgain = editor.renderedWidth(of: NSRange(location: bold, length: 2))
        record(
            "`**` width: hidden / caret on line / hidden again",
            String(format: "%.2f / %.2f / %.2f pt", hidden, revealed, hiddenAgain), "< 1 / > 5 / < 1 pt",
            hidden < 1 && revealed > 5 && hiddenAgain < 1)

        let heading = location(ofLine: 7_050, containing: "# Heading")
        select(heading + 400)
        let headingHidden = editor.renderedWidth(of: NSRange(location: heading, length: 2))
        record("`# ` width with caret elsewhere", String(format: "%.2f pt", headingHidden), "< 1 pt", headingHidden < 1)
    }

    private func layoutFragments() {
        let task = location(ofLine: 8_000, containing: "- [ ] Task")
        select(location(ofLine: 7_990, containing: "Line "))
        let drawn = fragment(at: task) is CheckboxFragment
        select(task + 8)
        let plainWhenActive = !(fragment(at: task) is CheckboxFragment)
        record(
            "Checkbox fragment: drawn when inactive / plain when caret on line", "\(drawn) / \(plainWhenActive)",
            "true / true", drawn && plainWhenActive)

        let code = location(ofLine: 8_100, containing: "let value")
        select(code)
        record(
            "Code block line uses custom background fragment", "\(fragment(at: code) is CodeBlockFragment)", "true",
            fragment(at: code) is CodeBlockFragment)
    }

    private func emoji() {
        let family = location(ofLine: 8_500, containing: "👨‍👩‍👧")
        select(family)
        textView.moveRight(nil)
        let familyStep = textView.selectedRange().location - family
        textView.moveLeft(nil)
        let familyBack = textView.selectedRange().location == family

        let flag = text.range(of: "🇺🇦", range: NSRange(location: family, length: 40)).location
        select(flag)
        textView.moveRight(nil)
        let flagStep = textView.selectedRange().location - flag
        let before = text.length
        textView.undoManager?.removeAllActions()  // the whole bench runs inside one event, i.e. one undo group
        textView.deleteBackward(nil)
        let deleted = before - text.length
        textView.undoManager?.undo()
        let restored = text.substring(with: NSRange(location: flag, length: 4)) == "🇺🇦"

        record(
            "Caret over 👨‍👩‍👧 (8 units) / back / 🇺🇦 (4) / delete 🇺🇦 / undo",
            "\(familyStep) / \(familyBack) / \(flagStep) / \(deleted) / \(restored)", "8 / true / 4 / 4 / true",
            familyStep == 8 && familyBack && flagStep == 4 && deleted == 4 && restored)
    }

    private func inputMethod() {
        let line = location(ofLine: 9_000, containing: "Line ")
        select(line + 5)
        let styledBefore = editor.styler.linesStyled
        textView.setMarkedText(
            "に", selectedRange: NSRange(location: 1, length: 0),
            replacementRange: NSRange(location: NSNotFound, length: 0))
        editor.flushLayoutAndDisplay()
        textView.setMarkedText(
            "にほん", selectedRange: NSRange(location: 3, length: 0),
            replacementRange: NSRange(location: NSNotFound, length: 0))
        editor.flushLayoutAndDisplay()
        let composing = textView.hasMarkedText()
        let styledWhileComposing = editor.styler.linesStyled - styledBefore
        textView.insertText("日本", replacementRange: textView.markedRange())
        editor.flushLayoutAndDisplay()
        let committed =
            text.substring(with: NSRange(location: line + 5, length: 2)) == "日本" && !textView.hasMarkedText()
        let lineRange = text.lineRange(for: NSRange(location: line, length: 0))
        let bold = text.range(of: "**", range: lineRange).location
        select(location(ofLine: 8_990, containing: "Line "))
        let hiddenAfterCommit = editor.renderedWidth(of: NSRange(location: bold, length: 2))
        record(
            "IME: composing / lines styled while composing / committed / styled after",
            "\(composing) / \(styledWhileComposing) / \(committed) / \(hiddenAfterCommit < 1)",
            "true / info / true / true", composing && committed && hiddenAfterCommit < 1)
    }

    private func undo() {
        let undoManager = textView.undoManager!
        undoManager.removeAllActions()
        select(location(ofLine: 2_000, containing: "Line "))
        let original = textView.string
        textView.breakUndoCoalescing()
        for character in ["x", "y", "z"] { textView.insertText(character, replacementRange: textView.selectedRange()) }
        select(location(ofLine: 1_990, containing: "Line "))  // moving the caret restyles two lines
        var undos = 0
        while undoManager.canUndo, undos < 10 {
            undoManager.undo()
            undos += 1
        }
        record(
            "Undo after typing + caret move: steps / text restored", "\(undos) / \(textView.string == original)",
            "1 / true", undos == 1 && textView.string == original)
    }

    private func scrolling() {
        textView.scroll(.zero)
        editor.flushLayoutAndDisplay()
        let startHeight = textView.frame.height
        var jumps = 0
        var y: CGFloat = 0
        while y < textView.frame.height - window.frame.height {
            textView.scroll(NSPoint(x: 0, y: y))
            editor.flushLayoutAndDisplay()
            let top = viewportStart()
            let origin = editor.scrollView.contentView.bounds.origin.y
            editor.flushLayoutAndDisplay()
            if top != viewportStart() || abs(origin - editor.scrollView.contentView.bounds.origin.y) > 0.5 {
                jumps += 1
            }
            y += 2_500
        }
        let endHeight = textView.frame.height
        record("Scroll top→bottom in 2,500 pt steps: content moved after settling", "\(jumps)", "0", jumps == 0)
        record(
            "Document height estimate: before / after scrolling",
            String(format: "%.0f / %.0f pt", startHeight, endHeight),
            "info", nil)

        var misses = 0
        var times: [Double] = []
        for lineNumber in [9_000, 1_500, 7_500, 300, 9_990, 5_000] {
            let target = location(ofLine: lineNumber, containing: "")
            times.append(
                time {
                    textView.scrollRangeToVisible(NSRange(location: target, length: 0))
                })
            if let frame = fragment(at: target)?.layoutFragmentFrame,
                !textView.visibleRect.intersects(
                    frame.offsetBy(dx: textView.textContainerOrigin.x, dy: textView.textContainerOrigin.y))
            {
                misses += 1
            }
        }
        record("Jump to far lines: target visible after one call (misses)", "\(misses)", "0", misses == 0)
        record("Jump to far lines: time (p50 / p95 / max)", summary(times), "p95 < 100 ms", percentile(times, 95) < 100)
    }

    // MARK: Helpers

    private let started = ContinuousClock.now

    private func progress(_ step: String) {
        FileHandle.standardError.write(
            Data("[\(ContinuousClock.now - started)] \(editor.strategy.rawValue): \(step)\n".utf8))
    }

    private func record(_ check: String, _ value: String, _ budget: String, _ pass: Bool?) {
        results.append(Measurement(check: check, value: value, budget: budget, pass: pass))
    }

    /// The location of the first line at or after `number` that contains `needle`.
    private func location(ofLine number: Int, containing needle: String) -> Int {
        let number = number * lineCount / 10_000
        var line = 0
        var found = NSNotFound
        text.enumerateSubstrings(in: NSRange(location: 0, length: text.length), options: [.byLines]) {
            substring, range, _, stop in
            if line >= number, needle.isEmpty || (substring ?? "").contains(needle) {
                found =
                    needle.isEmpty
                    ? range.location : range.location + ((substring ?? "") as NSString).range(of: needle).location
                stop.pointee = true
            }
            line += 1
        }
        precondition(found != NSNotFound, "no line \(number)+ containing \(needle)")
        return found
    }

    private func select(_ location: Int) {
        textView.setSelectedRange(NSRange(location: location, length: 0))
        textView.scrollRangeToVisible(NSRange(location: location, length: 0))
        editor.flushLayoutAndDisplay()
    }

    private func fragment(at location: Int) -> NSTextLayoutFragment? {
        editor.layoutManager.textLayoutFragment(for: editor.textRange(NSRange(location: location, length: 0)).location)
    }

    private func viewportStart() -> Int {
        guard let range = editor.layoutManager.textViewportLayoutController.viewportRange else { return -1 }
        return editor.contentStorage.offset(from: editor.contentStorage.documentRange.location, to: range.location)
    }

    private func time(_ body: () -> Void) -> Double {
        let start = ContinuousClock.now
        body()
        editor.flushLayoutAndDisplay()
        let elapsed = ContinuousClock.now - start
        return Double(elapsed.components.seconds) * 1_000 + Double(elapsed.components.attoseconds) / 1e15
    }

    private func samples(_ count: Int, _ body: () -> Void) -> [Double] {
        (0..<count).map { _ in time(body) }
    }

    private func percentile(_ values: [Double], _ p: Double) -> Double {
        let sorted = values.sorted()
        return sorted[min(sorted.count - 1, Int((Double(sorted.count) * p / 100).rounded(.up)) - 1)]
    }

    private func summary(_ values: [Double]) -> String {
        String(format: "%.1f / %.1f / %.1f ms", percentile(values, 50), percentile(values, 95), values.max() ?? 0)
    }

    private func ms(_ value: Double) -> String { String(format: "%.0f ms", value) }
}
