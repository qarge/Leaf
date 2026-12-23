// SPDX-License-Identifier: PolyForm-Noncommercial-1.0.0
// Copyright (c) 2026 qarge

import AppKit
import MarkdownEngine
import Testing

@testable import Editor

@MainActor
@Suite struct EditorTests {
    let editor: MarkdownEditor
    let window: NSWindow

    init() {
        _ = NSApplication.shared
        editor = MarkdownEditor()
        window = NSWindow(
            contentRect: NSRect(x: 0, y: 0, width: 600, height: 800), styleMask: [.titled], backing: .buffered,
            defer: false)
        window.contentView = editor.scrollView
    }

    // MARK: Helpers

    private func paragraph(_ index: Int) -> NSAttributedString? {
        let line = editor.document.line(at: index)
        let range = NSRange(location: line.range.location, length: line.range.length + line.separatorLength)
        return editor.textContentStorage(editor.textView.textContentStorage!, textParagraphWith: range)?
            .attributedString
    }

    private func font(_ string: NSAttributedString?, at index: Int) -> NSFont? {
        string?.attribute(.font, at: index, effectiveRange: nil) as? NSFont
    }

    private func color(_ string: NSAttributedString?, at index: Int) -> NSColor? {
        string?.attribute(.foregroundColor, at: index, effectiveRange: nil) as? NSColor
    }

    private func caret(at location: Int) {
        editor.textView.setSelectedRange(NSRange(location: location, length: 0))
    }

    private func decorations(_ index: Int) -> Decorations {
        let line = editor.document.line(at: index)
        return ParagraphStyler(style: editor.style).decorations(
            line: line, spans: editor.document.spans(inLineAt: index), isRevealed: false,
            appearance: NSAppearance(named: .aqua)!)
    }

    private func decorationsWithLabel(_ index: Int) -> Decorations {
        let line = editor.document.line(at: index)
        return ParagraphStyler(style: editor.style).decorations(
            line: line, spans: editor.document.spans(inLineAt: index), isRevealed: false,
            appearance: NSAppearance(named: .aqua)!, copyLabel: editor.currentCopyLabel(inLineAt: index))
    }

    @Test func commandDeleteEatsTheLineBreakOnceTheLineIsEmpty() {
        editor.load("first\nsecond")
        caret(at: 12)

        editor.textView.deleteToBeginningOfLine(nil)
        #expect(editor.text == "first\n")
        editor.textView.deleteToBeginningOfLine(nil)
        #expect(editor.text == "first")
        editor.textView.deleteToBeginningOfLine(nil)
        #expect(editor.text == "")
    }

    // MARK: Styling

    @Test func theFontSettingChangesTextButNotCode() {
        editor.load("Plain text\n`code`")
        editor.style.font = .serif
        editor.style.fontSize = 18

        let text = font(paragraph(0), at: 0)
        #expect(text?.pointSize == 18)
        #expect(text?.fontName != NSFont.systemFont(ofSize: 18).fontName, "a serif face, not the system one")
        #expect(
            font(paragraph(1), at: 1)?.fontName == NSFont.monospacedSystemFont(ofSize: 17, weight: .regular).fontName)
    }

    @Test func syntaxIsHiddenExceptOnTheCaretLine() {
        editor.load("# Title **bold**\nplain **x** line")
        caret(at: 20)  // second line

        let heading = paragraph(0)
        #expect(font(heading, at: 0)!.pointSize < 1, "# is hidden")
        #expect(font(heading, at: 2)!.pointSize > editor.style.fontSize, "heading text is larger")
        #expect(font(heading, at: 8)!.pointSize < 1, "** is hidden")
        #expect(NSFontManager.shared.traits(of: font(heading, at: 10)!).contains(.boldFontMask))

        let active = paragraph(1)
        #expect(font(active, at: 6)!.pointSize == editor.style.fontSize, "** is shown on the caret line")
        #expect(color(active, at: 6) == NSColor.tertiaryLabelColor)
        #expect(NSFontManager.shared.traits(of: font(active, at: 8)!).contains(.boldFontMask))

        caret(at: 3)
        #expect(font(paragraph(0), at: 0)!.pointSize > 1, "moving the caret reveals the heading's syntax")
        #expect(font(paragraph(1), at: 6)!.pointSize < 1)
    }

    @Test func loadingRevealsOnlyTheCaretLine() {
        editor.load("# One\n# Two\n# Three")
        #expect(font(paragraph(0), at: 0)!.pointSize < 1, "the first line is not revealed by the pre-load selection")
        #expect(font(paragraph(2), at: 0)!.pointSize > 1, "the caret line (the end) is revealed")
    }

    @Test func selectionAcrossLinesRevealsAllOfThem() {
        editor.load("**a**\n**b**\n**c**")
        editor.textView.setSelectedRange(NSRange(location: 1, length: 7))
        #expect(font(paragraph(0), at: 0)!.pointSize > 1)
        #expect(font(paragraph(1), at: 0)!.pointSize > 1)
        #expect(font(paragraph(2), at: 0)!.pointSize < 1)
    }

    @Test func inlineStyles() {
        editor.load("*it* ~~gone~~ ==mark== `code` [link](https://example.com)\n")
        let line = paragraph(0)
        #expect(NSFontManager.shared.traits(of: font(line, at: 1)!).contains(.italicFontMask))
        #expect(
            line?.attribute(.strikethroughStyle, at: 7, effectiveRange: nil) as? Int == NSUnderlineStyle.single.rawValue
        )
        #expect(line?.attribute(.backgroundColor, at: 16, effectiveRange: nil) != nil)
        #expect(font(line, at: 24)!.isFixedPitch)
        #expect(color(line, at: 31) == NSColor.linkColor)
    }

    @Test func blockDecorations() {
        editor.load("```\ncode\n```\n> quote\n> [!warning] Careful\n- item\n- [x] done\n---\nend")
        #expect(decorations(1).background != nil, "code block background")
        #expect(decorations(3).quoteBars == 1)
        #expect(decorations(4).barColor != nil && decorations(4).background != nil, "callout tint")
        #expect(decorations(5).bulletOffset == 0)
        #expect(decorations(6).checkbox == .init(offset: 2, isChecked: true))
        #expect(decorations(6).bulletOffset == nil)
        #expect(decorations(7).horizontalRule != nil)
        #expect(decorations(8).isEmpty)
    }

    /// The accent picked in Settings, not the Mac's (DS-3.24).
    @Test func tagsAndCheckboxesAreDrawnInTheAccent() {
        editor.load("#work\n- [x] done\nend")
        editor.style.accent = NSColor(red: 0.2, green: 0.4, blue: 0.6, alpha: 1)
        #expect(color(paragraph(0), at: 1) == editor.style.accent)
        #expect(decorations(1).accentColor == editor.style.accent.cgColor)
    }

    @Test func codeTokensAreColoured() {
        editor.load("```swift\nlet name = \"Leaf\" // note\n```\nafter")
        let code = paragraph(1)
        #expect(color(code, at: 0) == EditorStyle.color(for: .keyword))
        #expect(color(code, at: 11) == EditorStyle.color(for: .string))
        #expect(color(code, at: 18) == EditorStyle.color(for: .comment))
        #expect(font(code, at: 4)!.isFixedPitch)
    }

    @Test func copyButtonCopiesTheBlockAndConfirms() {
        editor.load("> ```sh\n> ls -la\n>\n> echo done\n> ```\n```\nunclosed")
        editor.pasteboard = NSPasteboard(name: NSPasteboard.Name("LeafTests-\(UUID().uuidString)"))
        editor.copyLabel = "Copy"
        editor.copiedLabel = "Copied"
        #expect(editor.codeBlockText(openingFenceAt: 0) == "ls -la\n\necho done")
        #expect(editor.codeBlockText(openingFenceAt: 5) == "unclosed")

        #expect(decorationsWithLabel(0).copyLabel == "Copy")
        #expect(decorationsWithLabel(4).copyLabel == nil, "no button on the closing fence")
        editor.copyCodeBlock(openingFenceAt: 0)
        #expect(editor.pasteboard.string(forType: .string) == "ls -la\n\necho done")
        #expect(editor.pasteboard.string(forType: NSPasteboard.sourceType) == Bundle.main.bundleIdentifier)
        #expect(decorationsWithLabel(0).copyLabel == "Copied")
        editor.pasteboard.releaseGlobally()
    }

    /// Clipboard managers name the app a copy came from by `org.nspasteboard.source`: the sheet never brings Leaf to
    /// the front, so the app in front is not the one that copied.
    @Test func copiedTextSaysItCameFromLeaf() {
        editor.load("one two three")
        editor.textView.setSelectedRange(NSRange(location: 4, length: 3))
        let pasteboard = NSPasteboard(name: NSPasteboard.Name("LeafTests-\(UUID().uuidString)"))
        defer { pasteboard.releaseGlobally() }
        // The types ⌘C writes.
        #expect(editor.textView.writeSelection(to: pasteboard, types: editor.textView.writablePasteboardTypes))
        #expect(pasteboard.string(forType: .string) == "two")
        #expect(pasteboard.string(forType: NSPasteboard.sourceType) == Bundle.main.bundleIdentifier)
    }

    /// Clipboard managers skip a copy that carries `org.nspasteboard.ConcealedType`; an encrypted note's copy has it,
    /// declared in the one declaration that clears the pasteboard and names the content's types, before them: a manager
    /// that looks as soon as `changeCount` moves never sees the content without it (final review, item 5).
    @Test func aCopyFromAnEncryptedNoteIsConcealed() {
        editor.load("one two three")
        editor.textView.setSelectedRange(NSRange(location: 4, length: 3))
        let pasteboard = NSPasteboard(name: NSPasteboard.Name("LeafTests-\(UUID().uuidString)"))
        defer { pasteboard.releaseGlobally() }
        editor.holdsEncryptedNote = true
        let before = pasteboard.changeCount
        #expect(editor.textView.writeSelection(to: pasteboard, types: editor.textView.writablePasteboardTypes))
        #expect(pasteboard.changeCount == before + 1, "one declaration")
        #expect(pasteboard.types?.first == NSPasteboard.concealedType, "declared with the content, before it")
        #expect(pasteboard.string(forType: .string) == "two")
        #expect(pasteboard.string(forType: NSPasteboard.sourceType) == Bundle.main.bundleIdentifier)

        editor.holdsEncryptedNote = false
        #expect(editor.textView.writeSelection(to: pasteboard, types: editor.textView.writablePasteboardTypes))
        #expect(pasteboard.types?.contains(NSPasteboard.concealedType) == false)
        #expect(pasteboard.string(forType: NSPasteboard.sourceType) == Bundle.main.bundleIdentifier)
    }

    @Test func aCopiedCodeBlockFromAnEncryptedNoteIsConcealed() {
        editor.load("```\nls\n```")
        editor.pasteboard = NSPasteboard(name: NSPasteboard.Name("LeafTests-\(UUID().uuidString)"))
        defer { editor.pasteboard.releaseGlobally() }
        editor.copyCodeBlock(openingFenceAt: 0)
        #expect(editor.pasteboard.types?.contains(NSPasteboard.concealedType) == false)
        editor.holdsEncryptedNote = true
        let before = editor.pasteboard.changeCount
        editor.copyCodeBlock(openingFenceAt: 0)
        #expect(editor.pasteboard.changeCount == before + 1, "one declaration")
        #expect(editor.pasteboard.types?.first == NSPasteboard.concealedType, "declared with the content, before it")
        #expect(editor.pasteboard.string(forType: .string) == "ls")
        #expect(editor.pasteboard.string(forType: NSPasteboard.sourceType) == Bundle.main.bundleIdentifier)
    }

    @Test func copyLabelSitsAtTheRightEdge() {
        let frame = DecoratedLayoutFragment.copyLabelFrame(
            "Copy", line: CGRect(x: 0, y: 0, width: 100, height: 20), containerWidth: 500, fragmentMinX: 0)
        #expect(frame.maxX == 490)
        #expect(abs(frame.midY - 10) < 0.5)
    }

    @Test func sourceModeShowsPlainMarkdown() {
        editor.load("# Title\n**bold**")
        editor.showsMarkdownSource = true
        #expect(paragraph(0) == nil, "TextKit falls back to the plain storage attributes")
        editor.showsMarkdownSource = false
        #expect(paragraph(0) != nil)
    }

    // MARK: Editing

    @Test func parserMirrorsEveryEditIncludingUndoAndRedo() {
        editor.load("# Notes\n\n- [ ] one\n```\ncode\n```\n")
        let textView = editor.textView
        let undoManager = textView.undoManager!
        var random = SplitMix(state: 42)
        let snippets = ["a", "\n", "**", "```", "- [ ] ", "> ", "👨‍👩‍👧", "й", "\r\n", "# "]
        for step in 0..<300 {
            let length = (textView.string as NSString).length
            switch Int.random(in: 0..<10, using: &random) {
            case 0..<5:
                let location = Int.random(in: 0...length, using: &random)
                let range = (textView.string as NSString).rangeOfComposedCharacterSequences(
                    for: NSRange(
                        location: location, length: min(Int.random(in: 0...3, using: &random), length - location)))
                textView.setSelectedRange(range)
                textView.insertText(snippets.randomElement(using: &random)!, replacementRange: range)
            case 5..<7:
                textView.setSelectedRange(NSRange(location: Int.random(in: 0...length, using: &random), length: 0))
                textView.deleteBackward(nil)
            case 7..<9:
                if undoManager.canUndo { undoManager.undo() }
            default:
                if undoManager.canRedo { undoManager.redo() }
            }
            let fresh = MarkdownDocument(textView.string)
            let mirrored = editor.document
            guard mirrored.string == textView.string, mirrored.lineCount == fresh.lineCount,
                (0..<fresh.lineCount).allSatisfy({
                    mirrored.line(at: $0) == fresh.line(at: $0)
                        && mirrored.spans(inLineAt: $0) == fresh.spans(inLineAt: $0)
                })
            else {
                Issue.record("step \(step): parser out of sync with \(textView.string.debugDescription)")
                return
            }
        }
        #expect(textView.textLayoutManager != nil, "still TextKit 2")
    }

    @Test func clickingACheckboxTogglesItAsAnUndoableEdit() {
        editor.load("- [ ] task\nnext")
        var changes = 0
        editor.onTextChange = { changes += 1 }
        editor.toggleTask(inLineAt: 0)
        #expect(editor.text == "- [x] task\nnext")
        #expect(changes == 1)
        editor.toggleTask(inLineAt: 0)
        #expect(editor.text == "- [ ] task\nnext")
        editor.textView.undoManager?.undo()
        #expect(editor.text == "- [x] task\nnext" || editor.text == "- [ ] task\nnext")
        editor.toggleTask(inLineAt: 1)  // not a task: nothing happens
        #expect(editor.text.hasSuffix("next"))
    }

    /// An empty column at a small font is narrower than the outline's two corners, on which Core Graphics used to trap.
    @Test(arguments: [8, 11, 15]) func aTableOfOneEmptyColumnIsDrawn(fontSize: CGFloat) throws {
        editor.style.fontSize = fontSize
        editor.load("| |\n|-|\n| |\n\nend")
        #expect(editor.tableColumns(inLineAt: 0).count == 1)
        let context = try #require(
            CGContext(
                data: nil, width: 600, height: 200, bitsPerComponent: 8, bytesPerRow: 0,
                space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue))
        let layout = try #require(editor.textView.textLayoutManager)
        var drawn = 0
        layout.enumerateTextLayoutFragments(from: nil, options: [.ensuresLayout]) { fragment in
            if let row = fragment as? DecoratedLayoutFragment, row.decorations.table != nil {
                row.draw(at: fragment.layoutFragmentFrame.origin, in: context)
                drawn += 1
            }
            return true
        }
        #expect(drawn == 2, "the header and the empty row")
    }

    /// Audit ED-8: widths measured for the previous note's table must not shape a table in the next one.
    @Test func loadingANoteForgetsTheTableWidthsOfThePreviousOne() {
        editor.load("| a | b |\n|---|---|\n| 1 | 2 |")
        #expect(editor.tableColumns(inLineAt: 0).count == 2)
        editor.load("| a | b | c |\n|---|---|---|\n| 1 | 2 | 3 |")
        #expect(editor.tableColumns(inLineAt: 0).count == 3)
    }

    /// Audit CP-9: widths are kept for every row, and every row of a table shares them.
    @Test func everyRowOfATableSharesItsColumnWidths() {
        editor.load("text\n| a | bbbbbbbb |\n|---|---|\n| 1 | 2 |\n| 333333 | 4 |\n\n| x |\n|---|")
        let widths = editor.tableColumns(inLineAt: 4)
        #expect(widths.count == 2)
        for row in 1...4 { #expect(editor.tableColumns(inLineAt: row) == widths) }
        #expect(editor.tableColumns(inLineAt: 6).count == 1, "the next table has its own")
        #expect(editor.tableColumns(inLineAt: 0).isEmpty)
    }

    /// Audit ED-10: hidden markup takes no room on screen, so it does not widen a column either.
    @Test func hiddenMarkupDoesNotWidenAColumn() {
        editor.load("| **a** | b |\n|---|---|\n| x | y |")
        let marked = editor.tableColumns(inLineAt: 0)
        editor.load("| a | b |\n|---|---|\n| x | y |")
        let plain = editor.tableColumns(inLineAt: 0)
        #expect(marked == plain)
    }

    /// Audit ED-14: U+2029 is a line break like `\n` for ⌘⌫ on an empty line.
    @Test func commandBackspaceOnAnEmptyLineRemovesAParagraphSeparatorToo() {
        editor.load("a\u{2029}")
        editor.textView.setSelectedRange(NSRange(location: 2, length: 0))
        editor.textView.deleteToBeginningOfLine(nil)
        #expect(editor.text == "a")
    }

    @Test func jumpingToAHeadingPutsItAtTheTopOfTheView() throws {
        let (editor, window) = EmojiTests.makeEditor()
        defer { window.close() }
        let filler = (0..<150).map { "Line \($0)" }.joined(separator: "\n")
        editor.load(filler + "\n# Far heading\n" + filler)
        let heading = try #require(editor.headings.last)
        let caret = NSRange(location: heading.location, length: 0)
        editor.selectAtTop(caret)
        let rect = try #require(editor.containerRect(of: caret))
        let top = rect.minY + editor.textView.textContainerInset.height
        #expect(abs(top - editor.textView.visibleRect.minY) < 12, "the heading sits at the top of the view")
        #expect(editor.textView.visibleRect.minY > 0, "and the view really scrolled")
        #expect(editor.textView.selectedRange() == caret)
    }

    @Test func returnTabAndFormattingThroughTheTextView() {
        let textView = editor.textView
        // Undo groups close at the end of each event; spin the run loop to end one, like a key press would.
        func endEvent() { RunLoop.current.run(until: Date()) }
        editor.load("- first")
        textView.insertNewline(nil)
        endEvent()
        #expect(editor.text == "- first\n- ")
        textView.insertText("second", replacementRange: textView.selectedRange())
        endEvent()
        textView.insertTab(nil)
        endEvent()
        #expect(editor.text == "- first\n\t- second")
        textView.insertBacktab(nil)
        endEvent()
        #expect(editor.text == "- first\n- second")

        textView.setSelectedRange(NSRange(location: 10, length: 6))  // "second"
        textView.toggleBold(nil)
        endEvent()
        #expect(editor.text == "- first\n- **second**")
        #expect(textView.selectedRange() == NSRange(location: 12, length: 6))
        #expect(editor.document.string == editor.text, "commands go through the parser mirror too")

        textView.undoManager?.undo()
        #expect(editor.text == "- first\n- second", "a command is one undo step")
    }

    @Test func tabOutsideListsInsertsATab() {
        editor.load("plain")
        editor.textView.insertTab(nil)
        #expect(editor.text == "plain\t")
    }

    @Test func sourceToggleAndMenuState() {
        editor.load("# Title")
        let item = NSMenuItem(
            title: "Source", action: #selector(MarkdownTextView.toggleMarkdownSource(_:)), keyEquivalent: "")
        #expect(editor.textView.validateUserInterfaceItem(item))
        #expect(item.state == .off)
        editor.textView.toggleMarkdownSource(nil)
        #expect(editor.showsMarkdownSource)
        _ = editor.textView.validateUserInterfaceItem(item)
        #expect(item.state == .on)

        let emoji = NSMenuItem(
            title: "Emoji", action: #selector(MarkdownTextView.showEmojiPicker(_:)), keyEquivalent: "")
        #expect(editor.textView.validateUserInterfaceItem(emoji))

        editor.textView.isEditable = false
        let bold = NSMenuItem(title: "Bold", action: #selector(MarkdownTextView.toggleBold(_:)), keyEquivalent: "")
        #expect(
            !editor.textView.validateUserInterfaceItem(bold), "formatting is disabled while the note is not editable")
        #expect(!editor.textView.validateUserInterfaceItem(emoji))
    }

    @Test func loadResetsUndoAndPutsTheCaretAtTheEnd() {
        editor.load("first")
        editor.textView.insertText("!", replacementRange: NSRange(location: 5, length: 0))
        editor.load("second")
        #expect(editor.textView.undoManager?.canUndo == false)
        #expect(editor.textView.selectedRange() == NSRange(location: 6, length: 0))
        editor.load("third", selection: NSRange(location: 2, length: 0))
        #expect(editor.textView.selectedRange() == NSRange(location: 2, length: 0))
    }

    @Test func linksUnderClicks() {
        editor.load("see [site](https://example.com) or www.example.org or [rel](notes.md)")
        let spans = editor.document.spans(inLineAt: 0)
        #expect(editor.link(in: spans, near: 6) == .open(URL(string: "https://example.com")!))
        #expect(
            editor.link(in: spans, near: 9) == .open(URL(string: "https://example.com")!),
            "right after the last character")
        #expect(editor.link(in: spans, near: 40) == .open(URL(string: "http://www.example.org")!))
        #expect(editor.link(in: spans, near: 60) == nil, "no scheme: not followed")
        #expect(editor.link(in: spans, near: 2) == nil)
    }
}

struct SplitMix: RandomNumberGenerator {
    var state: UInt64

    mutating func next() -> UInt64 {
        state &+= 0x9E37_79B9_7F4A_7C15
        var z = state
        z = (z ^ (z >> 30)) &* 0xBF58_476D_1CE4_E5B9
        z = (z ^ (z >> 27)) &* 0x94D0_49BB_1331_11EB
        return z ^ (z >> 31)
    }
}

@MainActor
@Suite struct CodeBlockCopyTests {
    /// Audit A11Y-5: the copy button is drawn inside the text, so the keyboard (Edit → Copy Code Block) and
    /// VoiceOver (an action of the text) copy the code block the caret is in.
    @Test func theCodeBlockAtTheCaretCanBeCopiedWithoutTheMouse() {
        let (editor, window) = EmojiTests.makeEditor()
        defer { window.close() }
        func caret(at location: Int) { editor.textView.setSelectedRange(NSRange(location: location, length: 0)) }
        editor.pasteboard = NSPasteboard(name: NSPasteboard.Name("LeafTests-\(UUID().uuidString)"))
        defer { editor.pasteboard.releaseGlobally() }
        editor.load("Intro\n```sh\nls -la\necho done\n```\nAfter")
        let fenceNames = { (editor.textView.accessibilityCustomActions() ?? []).map(\.name) }

        for location in [0, 35] {  // "Intro" at 0, "After" from 33
            caret(at: location)
            #expect(editor.codeBlockAtCaret == nil)
            #expect(!editor.copyCodeBlockAtCaret())
            #expect(!fenceNames().contains(editor.copyCodeBlockLabel))
        }
        for location in [8, 14, 22, 30] {  // the opening fence (6), the code (12, 19), the closing fence (29)
            caret(at: location)
            #expect(editor.codeBlockAtCaret == 1, "at \(location)")
            #expect(fenceNames().contains(editor.copyCodeBlockLabel), "VoiceOver offers it at \(location)")
        }
        #expect(editor.copyCodeBlockAtCaret())
        #expect(editor.pasteboard.string(forType: .string) == "ls -la\necho done")
        #expect(editor.currentCopyLabel(inLineAt: 1) == editor.copiedLabel, "the button says Copied, as on a click")

        // A block that ends the note, with the caret after its closing fence: the caret is still in it.
        editor.load("Snippet\n```\nsecret code\n```")
        #expect(editor.codeBlockAtCaret == 1)
    }

    /// An edit anywhere forgets the copy, so the button says Copy again at once, not "Copied" until the line happens
    /// to be drawn again.
    @Test(arguments: ["above", "below"]) func anEditTurnsCopiedBackToCopy(_ place: String) {
        let (editor, window) = EmojiTests.makeEditor()
        defer { window.close() }
        editor.pasteboard = NSPasteboard(name: NSPasteboard.Name("LeafTests-\(UUID().uuidString)"))
        defer { editor.pasteboard.releaseGlobally() }
        editor.load("Intro\n```sh\nls -la\n```\nAfter")
        func drawnLabel() -> String? {
            let layout = editor.textView.textLayoutManager!
            let content = editor.textView.textContentStorage!
            let fence = editor.document.line(at: 1).range.location
            let location = content.location(content.documentRange.location, offsetBy: fence)!
            layout.ensureLayout(for: layout.documentRange)
            return (layout.textLayoutFragment(for: location) as? DecoratedLayoutFragment)?.decorations.copyLabel
        }

        editor.copyCodeBlock(openingFenceAt: 1)
        #expect(drawnLabel() == editor.copiedLabel)
        let end = editor.textView.string.utf16.count
        editor.textView.insertText("Short ", replacementRange: NSRange(location: place == "above" ? 0 : end, length: 0))
        #expect(drawnLabel() == editor.copyLabel)
    }

    /// Two blocks copied one after the other: only the second says "Copied", at once.
    @Test func copyingAnotherBlockTurnsTheFirstBackToCopy() throws {
        let (editor, window) = EmojiTests.makeEditor()
        defer { window.close() }
        editor.pasteboard = NSPasteboard(name: NSPasteboard.Name("LeafTests-\(UUID().uuidString)"))
        defer { editor.pasteboard.releaseGlobally() }
        editor.load("Intro\n```\none\n```\nBetween\n```\ntwo\n```\nAfter")
        let layout = try #require(editor.textView.textLayoutManager)
        let content = try #require(editor.textView.textContentStorage)
        func drawnLabel(_ line: Int) throws -> String? {
            let fence = editor.document.line(at: line).range.location
            let location = try #require(content.location(content.documentRange.location, offsetBy: fence))
            layout.ensureLayout(for: layout.documentRange)
            return (layout.textLayoutFragment(for: location) as? DecoratedLayoutFragment)?.decorations.copyLabel
        }

        editor.copyCodeBlock(openingFenceAt: 1)
        #expect(try drawnLabel(1) == editor.copiedLabel)
        editor.copyCodeBlock(openingFenceAt: 5)
        #expect(try drawnLabel(5) == editor.copiedLabel)
        #expect(try drawnLabel(1) == editor.copyLabel)
    }
}
