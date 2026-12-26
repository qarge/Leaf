// SPDX-License-Identifier: PolyForm-Noncommercial-1.0.0
// Copyright (c) 2026 qarge

import AppKit
import Testing

@testable import Editor

@Suite struct WritingModeTests {
    @Test func focusModeFadesEveryLineButTheOneBeingWritten() throws {
        let (editor, window) = makeEditor()
        defer { window.close() }
        func alpha(at piece: String) throws -> CGFloat {
            let color: NSColor = try #require(try editor.shown(.foregroundColor, at: piece))
            return color.alphaComponent
        }
        editor.load(marked: "First line\n- [ ] a task\nThe li‸ne being written")
        let full = try alpha(at: "‸First")
        let faded = full * MarkdownEditor.focusDimming
        #expect(try alpha(at: "‸The line") == full, "nothing fades while focus mode is off")

        editor.isFocusModeOn = true
        #expect(try alpha(at: "‸First") == faded)
        #expect(try alpha(at: "‸The line") == full, "the caret's line keeps its colour")

        try editor.select(marked: "Fi‸rst")
        #expect(try alpha(at: "‸First") == full, "focus follows the caret")
        #expect(try alpha(at: "‸The line") == faded)

        editor.isFocusModeOn = false
        #expect(try alpha(at: "‸The line") == full)
    }

    @Test func hiddenSyntaxStaysHiddenInFocusMode() throws {
        let styled = NSMutableAttributedString(
            string: "**bold**", attributes: [.foregroundColor: NSColor.clear])
        MarkdownEditor.dim(styled)
        let color = try #require(styled.attribute(.foregroundColor, at: 0, effectiveRange: nil) as? NSColor)
        #expect(color.alphaComponent == 0)
    }

    /// A redraw of the whole text estimates the heights above the view anew: the line being read stays where it was.
    @Test func aNewStyleOrAppearanceKeepsThePlaceInTheText() throws {
        let (editor, window) = makeEditor()
        defer { window.close() }
        let lines = (1...300).map {
            $0.isMultiple(of: 7)
                ? "# Heading \($0)" : "Line \($0) " + String(repeating: "and more words ", count: $0 % 9)
        }
        editor.load(marked: "‸" + lines.joined(separator: "\n"))
        let read = try editor.range(marked: "«Line 200»")
        editor.selectAtTop(read)
        try editor.select(marked: "‸Line 1 ")  // the caret elsewhere, as when reading
        func offset() -> CGFloat {
            (editor.containerRect(of: read)?.minY ?? .nan) - editor.scrollView.contentView.bounds.minY
        }
        let before = offset()

        var style = editor.style
        style.accent = .systemPink
        editor.style = style
        #expect(abs(offset() - before) < 1, "another accent: \(offset()) after \(before)")

        editor.appearanceDidChange()
        #expect(abs(offset() - before) < 1, "light to dark: \(offset()) after \(before)")

        style.fontSize += 3
        editor.style = style
        #expect(
            abs(offset() - before) < 10,
            "larger text, and so is what shows of the line above: \(offset()) after \(before)")
    }

    /// How far the caret, as the text view itself draws it, is from the middle of the view.
    private func caretOffsetFromMiddle(of editor: MarkdownEditor, in window: NSWindow) -> CGFloat {
        let caret = editor.textView.firstRect(forCharacterRange: editor.textView.selectedRange(), actualRange: nil)
        let inView = editor.scrollView.convert(window.convertFromScreen(caret), from: nil)
        return inView.midY - editor.scrollView.bounds.height / 2
    }

    @Test(arguments: ["‸Line 1\n", "Li‸ne 60\n", "Line 110‸\n", "Line 200‸"])
    func typewriterModeKeepsTheCaretLineInTheMiddle(caret: String) throws {
        let (editor, window) = makeEditor()
        defer { window.close() }
        editor.load(marked: "‸" + (1...200).map { "Line \($0)" }.joined(separator: "\n"))
        editor.isTypewriterModeOn = true
        let clip = editor.scrollView.contentView
        #expect(editor.textView.textContainerInset.height == (clip.bounds.height / 2).rounded())

        try editor.select(marked: caret)
        editor.centerCaretLine()
        let offset = caretOffsetFromMiddle(of: editor, in: window)
        #expect(abs(offset) < 2, "\(offset) from the middle")

        editor.isTypewriterModeOn = false
        #expect(editor.textView.textContainerInset == MarkdownEditor.textInset)
    }

    @Test func typewriterModeCentresAnEmptyLastLine() {
        let (editor, window) = makeEditor()
        defer { window.close() }
        editor.isTypewriterModeOn = true
        editor.load(marked: "One\ntwo\n‸")
        editor.centerCaretLine()
        let offset = caretOffsetFromMiddle(of: editor, in: window)
        #expect(abs(offset) < 2, "\(offset) from the middle")
    }
}
