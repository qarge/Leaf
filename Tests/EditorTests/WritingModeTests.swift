// SPDX-License-Identifier: PolyForm-Noncommercial-1.0.0
// Copyright (c) 2026 qarge

import AppKit
import Testing

@testable import Editor

@MainActor
@Suite struct WritingModeTests {
    private func paragraph(_ editor: MarkdownEditor, line index: Int) -> NSAttributedString? {
        let line = editor.document.line(at: index)
        let range = NSRange(location: line.range.location, length: line.range.length + line.separatorLength)
        return editor.textContentStorage(editor.textView.textContentStorage!, textParagraphWith: range)?
            .attributedString
    }

    private func alpha(_ string: NSAttributedString?, at index: Int) -> CGFloat {
        (string?.attribute(.foregroundColor, at: index, effectiveRange: nil) as? NSColor)?.alphaComponent ?? -1
    }

    @Test func focusModeFadesEveryLineButTheOneBeingWritten() {
        let (editor, window) = EmojiTests.makeEditor()
        defer { window.close() }
        editor.load("First line\n- [ ] a task\nThe line being written", selection: NSRange(location: 30, length: 0))
        let full = alpha(paragraph(editor, line: 0), at: 0)
        let faded = full * MarkdownEditor.focusDimming
        #expect(alpha(paragraph(editor, line: 2), at: 0) == full, "nothing fades while focus mode is off")

        editor.isFocusModeOn = true
        #expect(alpha(paragraph(editor, line: 0), at: 0) == faded)
        #expect(alpha(paragraph(editor, line: 2), at: 0) == full, "the caret's line keeps its colour")

        editor.textView.setSelectedRange(NSRange(location: 2, length: 0))
        #expect(alpha(paragraph(editor, line: 0), at: 0) == full, "focus follows the caret")
        #expect(alpha(paragraph(editor, line: 2), at: 0) == faded)

        editor.isFocusModeOn = false
        #expect(alpha(paragraph(editor, line: 2), at: 0) == full)
    }

    @Test func hiddenSyntaxStaysHiddenInFocusMode() {
        let styled = NSMutableAttributedString(
            string: "**bold**", attributes: [.foregroundColor: NSColor.clear])
        MarkdownEditor.dim(styled)
        #expect(alpha(styled, at: 0) == 0)
    }

    /// A redraw of the whole text estimates the heights above the view anew: the line being read stays where it was.
    @Test func aNewStyleOrAppearanceKeepsThePlaceInTheText() {
        let (editor, window) = EmojiTests.makeEditor()
        defer { window.close() }
        let lines = (1...300).map {
            $0.isMultiple(of: 7)
                ? "# Heading \($0)" : "Line \($0) " + String(repeating: "and more words ", count: $0 % 9)
        }
        editor.load(lines.joined(separator: "\n"), selection: NSRange(location: 0, length: 0))
        let read = (editor.text as NSString).range(of: "Line 200")
        editor.selectAtTop(read)
        editor.textView.setSelectedRange(NSRange(location: 0, length: 0))  // the caret elsewhere, as when reading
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

    @Test func typewriterModeKeepsTheCaretLineInTheMiddle() async throws {
        let (editor, window) = EmojiTests.makeEditor()
        defer { window.close() }
        editor.load((1...200).map { "Line \($0)" }.joined(separator: "\n"), selection: NSRange(location: 0, length: 0))
        editor.isTypewriterModeOn = true
        let clip = editor.scrollView.contentView
        #expect(editor.textView.textContainerInset.height == (clip.bounds.height / 2).rounded())

        /// Where the caret is drawn, as the text view itself reports it, against the middle of the view.
        func caretOffsetFromMiddle() -> CGFloat {
            let caret = editor.textView.firstRect(forCharacterRange: editor.textView.selectedRange(), actualRange: nil)
            let inView = editor.scrollView.convert(window.convertFromScreen(caret), from: nil)
            return inView.midY - editor.scrollView.bounds.height / 2
        }
        for location in [0, 500, 900, (editor.text as NSString).length] {
            editor.textView.setSelectedRange(NSRange(location: location, length: 0))
            editor.centerCaretLine()
            #expect(abs(caretOffsetFromMiddle()) < 2, "at \(location): \(caretOffsetFromMiddle())")
        }
        editor.load("One\ntwo\n", selection: nil)  // the caret on the empty line after a final line break
        editor.centerCaretLine()
        #expect(abs(caretOffsetFromMiddle()) < 2, "an empty last line: \(caretOffsetFromMiddle())")

        editor.isTypewriterModeOn = false
        #expect(editor.textView.textContainerInset == MarkdownEditor.textInset)
    }
}
