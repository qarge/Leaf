// SPDX-License-Identifier: PolyForm-Noncommercial-1.0.0
// Copyright (c) 2026 qarge

import AppKit
import MarkdownEngine
import Testing

@testable import Editor

@Suite struct EditorTests {
    let editor: MarkdownEditor
    let window: NSWindow

    init() {
        (editor, window) = makeEditor(size: NSSize(width: 600, height: 800))
    }

    // MARK: Reading the shown text

    private func font(at piece: String) throws -> NSFont {
        try #require(try editor.shown(.font, at: piece))
    }

    private func isBold(at piece: String) throws -> Bool {
        NSFontManager.shared.traits(of: try font(at: piece)).contains(.boldFontMask)
    }

    private func color(at piece: String) throws -> NSColor? {
        try editor.shown(.foregroundColor, at: piece)
    }

    private func decorations(_ index: Int) throws -> Decorations {
        ParagraphStyler(style: editor.style).decorations(
            line: editor.document.line(at: index), spans: editor.document.spans(inLineAt: index), isRevealed: false,
            appearance: try #require(NSAppearance(named: .aqua)), copyLabel: editor.currentCopyLabel(inLineAt: index))
    }

    // MARK: Styling

    @Test func theFontSettingChangesTextButNotCode() throws {
        editor.load("Plain text\n`code`")
        editor.style.font = .serif
        editor.style.fontSize = 18

        let text = try font(at: "‸Plain text")
        #expect(text.pointSize == 18)
        #expect(text.fontName != NSFont.systemFont(ofSize: 18).fontName, "a serif face, not the system one")
        #expect(
            try font(at: "`‸code`").fontName == NSFont.monospacedSystemFont(ofSize: 17, weight: .regular).fontName)
    }

    @Test func syntaxIsHiddenExceptOnTheCaretLine() throws {
        editor.load(marked: "# Title **bold**\nplain **x** l‸ine")

        #expect(try font(at: "‸# Title").pointSize < 1, "# is hidden")
        #expect(try font(at: "# ‸Title").pointSize > editor.style.fontSize, "heading text is larger")
        #expect(try font(at: "‸**bold").pointSize < 1, "** is hidden")
        #expect(try isBold(at: "**‸bold"))

        #expect(try font(at: "‸**x").pointSize == editor.style.fontSize, "** is shown on the caret line")
        #expect(try color(at: "‸**x") == NSColor.tertiaryLabelColor)
        #expect(try isBold(at: "**‸x"))

        try editor.select(marked: "# T‸itle")
        #expect(try font(at: "‸# Title").pointSize > 1, "moving the caret reveals the heading's syntax")
        #expect(try font(at: "‸**x").pointSize < 1)
    }

    @Test func loadingRevealsOnlyTheCaretLine() throws {
        editor.load("# One\n# Two\n# Three")
        #expect(try font(at: "‸# One").pointSize < 1, "the first line is not revealed by the pre-load selection")
        #expect(try font(at: "‸# Three").pointSize > 1, "the caret line (the end) is revealed")
    }

    @Test func aSelectionAcrossLinesRevealsAllOfThem() throws {
        editor.load(marked: "*«*a**\n**»b**\n**c**")
        #expect(try font(at: "‸**a").pointSize > 1)
        #expect(try font(at: "‸**b").pointSize > 1)
        #expect(try font(at: "‸**c").pointSize < 1)
    }

    @Test func inlineStylesAreShown() throws {
        editor.load("*it* ~~gone~~ ==mark== `code` [link](https://example.com)\n")
        #expect(NSFontManager.shared.traits(of: try font(at: "*‸it*")).contains(.italicFontMask))
        #expect(try editor.shown(.strikethroughStyle, at: "~~‸gone") == NSUnderlineStyle.single.rawValue)
        #expect(try editor.shown(.backgroundColor, at: "==‸mark") as NSColor? != nil)
        #expect(try font(at: "`‸code").isFixedPitch)
        #expect(try color(at: "[‸link") == NSColor.linkColor)
    }

    @Test func blocksAreDecorated() throws {
        editor.load("```\ncode\n```\n> quote\n> [!warning] Careful\n- item\n- [x] done\n---\nend")
        #expect(try decorations(1).background != nil, "code block background")
        #expect(try decorations(3).quoteBars == 1)
        let callout = try decorations(4)
        #expect(callout.barColor != nil && callout.background != nil, "callout tint")
        #expect(try decorations(5).bulletOffset == 0)
        #expect(try decorations(6).checkbox == .init(offset: 2, isChecked: true))
        #expect(try decorations(6).bulletOffset == nil)
        #expect(try decorations(7).horizontalRule != nil)
        #expect(try decorations(8).isEmpty)
    }

    /// The accent picked in Settings, not the Mac's (DS-3.24).
    @Test func tagsAndCheckboxesAreDrawnInTheAccent() throws {
        editor.load("#work\n- [x] done\nend")
        editor.style.accent = NSColor(red: 0.2, green: 0.4, blue: 0.6, alpha: 1)
        #expect(try color(at: "#‸work") == editor.style.accent)
        #expect(try decorations(1).accentColor == editor.style.accent.cgColor)
    }

    @Test func codeTokensAreColoured() throws {
        editor.load("```swift\nlet name = \"Leaf\" // note\n```\nafter")
        #expect(try color(at: "‸let name") == EditorStyle.color(for: .keyword))
        #expect(try color(at: "‸\"Leaf\"") == EditorStyle.color(for: .string))
        #expect(try color(at: "‸// note") == EditorStyle.color(for: .comment))
        #expect(try font(at: "let ‸name").isFixedPitch)
    }

    // MARK: Copying

    @Test func theCopyButtonCopiesTheBlockAndConfirms() throws {
        editor.load("> ```sh\n> ls -la\n>\n> echo done\n> ```\n```\nunclosed")
        editor.pasteboard = makePasteboard()
        defer { editor.pasteboard.releaseGlobally() }
        editor.copyLabel = "Copy"
        editor.copiedLabel = "Copied"
        #expect(editor.codeBlockText(openingFenceAt: 0) == "ls -la\n\necho done")
        #expect(editor.codeBlockText(openingFenceAt: 5) == "unclosed")

        #expect(try decorations(0).copyLabel == "Copy")
        #expect(try decorations(4).copyLabel == nil, "no button on the closing fence")
        editor.copyCodeBlock(openingFenceAt: 0)
        #expect(editor.pasteboard.string(forType: .string) == "ls -la\n\necho done")
        #expect(editor.pasteboard.string(forType: NSPasteboard.sourceType) == Bundle.main.bundleIdentifier)
        #expect(try decorations(0).copyLabel == "Copied")
    }

    /// Clipboard managers name the app a copy came from by `org.nspasteboard.source`: the sheet never brings Leaf to
    /// the front, so the app in front is not the one that copied.
    @Test func copiedTextSaysItCameFromLeaf() {
        editor.load(marked: "one «two» three")
        let pasteboard = makePasteboard()
        defer { pasteboard.releaseGlobally() }
        // The types ⌘C writes.
        #expect(editor.textView.writeSelection(to: pasteboard, types: editor.textView.writablePasteboardTypes))
        #expect(pasteboard.string(forType: .string) == "two")
        #expect(pasteboard.string(forType: NSPasteboard.sourceType) == Bundle.main.bundleIdentifier)
    }

    /// Clipboard managers skip a copy that carries `org.nspasteboard.ConcealedType`; an encrypted note's copy has it,
    /// declared in the one declaration that clears the pasteboard and names the content's types, before them: a manager
    /// that looks as soon as `changeCount` moves never sees the content without it.
    @Test func aCopyFromAnEncryptedNoteIsConcealed() {
        editor.load(marked: "one «two» three")
        let pasteboard = makePasteboard()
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
        editor.pasteboard = makePasteboard()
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

    @Test func theCopyLabelSitsAtTheRightEdge() {
        let frame = DecoratedLayoutFragment.copyLabelFrame(
            "Copy", line: CGRect(x: 0, y: 0, width: 100, height: 20), containerWidth: 500, fragmentMinX: 0)
        #expect(frame.maxX == 490)
        #expect(abs(frame.midY - 10) < 0.5)
    }

    // MARK: Source

    @Test func sourceModeShowsPlainMarkdown() throws {
        editor.load("# Title\n**bold**")
        editor.showsMarkdownSource = true
        #expect(try editor.shownLine(0) == nil, "TextKit falls back to the plain storage attributes")
        editor.showsMarkdownSource = false
        #expect(try editor.shownLine(0) != nil)
    }

    // MARK: Editing

    @Test(arguments: [42, 7]) func theParserMirrorsEveryEditIncludingUndoAndRedo(seed: UInt64) throws {
        editor.load("# Notes\n\n- [ ] one\n```\ncode\n```\n")
        let textView = editor.textView
        let undoManager = try #require(textView.undoManager)
        var random = SeededGenerator(state: seed)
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
                textView.insertText(try #require(snippets.randomElement(using: &random)), replacementRange: range)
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
                Issue.record("seed \(seed), step \(step): parser out of sync with \(textView.string.debugDescription)")
                return
            }
        }
        #expect(textView.textLayoutManager != nil, "still TextKit 2")
    }

    @Test func aClickOnACheckboxTogglesItAsAnUndoableEdit() {
        editor.load("- [ ] task\nnext")
        var changes = 0
        editor.onTextChange = { changes += 1 }
        editor.toggleTask(inLineAt: 0)
        #expect(editor.text == "- [x] task\nnext")
        #expect(changes == 1)
        endUndoGroup()
        editor.toggleTask(inLineAt: 0)
        #expect(editor.text == "- [ ] task\nnext")
        editor.textView.undoManager?.undo()
        #expect(editor.text == "- [x] task\nnext")
        editor.toggleTask(inLineAt: 1)  // not a task: nothing happens
        #expect(editor.text == "- [x] task\nnext")
    }

    /// With TextKit 2 AppKit tells the delegate nothing of an undo, and the app saves only what it is told of.
    @Test func undoAndRedoAreToldAsOneChangeEach() throws {
        editor.load("kept\n")
        let undoManager = try #require(editor.textView.undoManager)
        editor.type("a")
        endUndoGroup()
        var texts: [String] = []
        editor.onTextChange = { texts.append(editor.text) }
        undoManager.undo()
        #expect(texts == ["kept\n"])
        undoManager.redo()
        #expect(texts == ["kept\n", "kept\na"])
        undoManager.undo()
        undoManager.undo()  // nothing left to take back
        #expect(texts == ["kept\n", "kept\na", "kept\n"])
        editor.load("another note")
        endUndoGroup()
        #expect(texts.count == 3, "no word of the note before reaches the next one")
    }

    /// Editing is off while a note opens, is locked or is being encrypted: its text must stay as it was read.
    @Test func undoDoesNothingWhileTheNoteIsNotEditable() {
        editor.load("kept")
        editor.type("!")
        endUndoGroup()
        var changes = 0
        editor.onTextChange = { changes += 1 }
        window.makeFirstResponder(editor.textView)

        editor.textView.isEditable = false
        window.tryToPerform(Selector(("undo:")), with: nil)  // what ⌘Z does
        #expect(editor.text == "kept!")
        #expect(changes == 0)

        editor.textView.isEditable = true
        window.tryToPerform(Selector(("undo:")), with: nil)
        #expect(editor.text == "kept", "the edit can still be taken back")
        editor.textView.isEditable = false
        window.tryToPerform(Selector(("redo:")), with: nil)
        #expect(editor.text == "kept")
        #expect(changes == 1)
    }

    // MARK: Marks behind a paragraph

    /// The empty line at the end of a note lies in the last paragraph's fragment, but a quote's bars or a rule never
    /// reaches over it, also in code that is open.
    @Test(arguments: ["> quote", "---", "> ```\n> x"])
    func aMarkEndsAboveTheEmptyLastLine(paragraph: String) throws {
        let alone = try lastDecorated(in: "text\n\n\(paragraph)").markedHeight
        #expect(try lastDecorated(in: "text\n\n\(paragraph)\n").markedHeight == alone)
    }

    /// Nor does the background of a closed code block or of a callout.
    @Test(arguments: ["```\nx\n```", "> [!note]\n> x", "> [!note]\n> ```\n> x"])
    func aBackgroundEndsAboveTheEmptyLastLine(paragraph: String) throws {
        let alone = try lastDecorated(in: "text\n\n\(paragraph)").backgroundHeight
        #expect(try lastDecorated(in: "text\n\n\(paragraph)\n").backgroundHeight == alone)
    }

    /// While a code block is open, the empty last line is code too.
    @Test(arguments: ["```", "```\nx", "```\n> x"])
    func anOpenCodeBlockIsMarkedToTheEmptyLastLine(paragraph: String) throws {
        let alone = try lastDecorated(in: "text\n\n\(paragraph)").backgroundHeight
        let last = try lastDecorated(in: "text\n\n\(paragraph)\n")
        #expect(last.backgroundHeight == last.layoutFragmentFrame.height && last.backgroundHeight > alone)
    }

    /// Deleting the last line leaves the paragraph above it as it was, with the empty line now in its fragment.
    @Test(arguments: ["y", "```"]) func anOpenCodeBlockIsMarkedToAnEmptyLastLineLeftByADeletion(last: String) throws {
        _ = try lastDecorated(in: "text\n\n```\nx\n\(last)")
        for _ in last {
            let end = editor.text.utf16.count
            editor.textView.insertText("", replacementRange: NSRange(location: end - 1, length: 1))
        }
        let fragment = try lastDecorated()
        #expect(editor.text.hasSuffix("x\n") && fragment.textLineFragments.last?.characterRange.length == 0)
        #expect(fragment.backgroundHeight == fragment.layoutFragmentFrame.height)
    }

    /// The last paragraph with something drawn around it, with the caret in the first line: the caret's own line shows
    /// its marks as they are written.
    private func lastDecorated(in text: String) throws -> DecoratedLayoutFragment {
        editor.load(text)
        try editor.select(marked: "t‸ext")
        return try lastDecorated()
    }

    private func lastDecorated() throws -> DecoratedLayoutFragment {
        let layout = try #require(editor.textView.textLayoutManager)
        var last: DecoratedLayoutFragment?
        layout.enumerateTextLayoutFragments(from: nil, options: [.ensuresLayout]) {
            last = $0 as? DecoratedLayoutFragment ?? last
            return true
        }
        return try #require(last)
    }

    // MARK: Tables

    /// An empty column at a small font is narrower than the outline's two corners, on which Core Graphics traps before
    /// macOS 27.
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

    /// Widths measured for the previous note's table must not shape a table in the next one (audit ED-8).
    @Test func loadingANoteForgetsTheTableWidthsOfThePreviousOne() {
        editor.load("| a | b |\n|---|---|\n| 1 | 2 |")
        #expect(editor.tableColumns(inLineAt: 0).count == 2)
        editor.load("| a | b | c |\n|---|---|---|\n| 1 | 2 | 3 |")
        #expect(editor.tableColumns(inLineAt: 0).count == 3)
    }

    /// Widths are kept for every row, and every row of a table shares them (audit CP-9).
    @Test func everyRowOfATableSharesItsColumnWidths() {
        editor.load("text\n| a | bbbbbbbb |\n|---|---|\n| 1 | 2 |\n| 333333 | 4 |\n\n| x |\n|---|")
        let widths = editor.tableColumns(inLineAt: 4)
        #expect(widths.count == 2)
        for row in 1...4 { #expect(editor.tableColumns(inLineAt: row) == widths) }
        #expect(editor.tableColumns(inLineAt: 6).count == 1, "the next table has its own")
        #expect(editor.tableColumns(inLineAt: 0).isEmpty)
    }

    /// Hidden markup takes no room on screen, so it does not widen a column either (audit ED-10).
    @Test func hiddenMarkupDoesNotWidenAColumn() {
        editor.load("| **a** | b |\n|---|---|\n| x | y |")
        let marked = editor.tableColumns(inLineAt: 0)
        editor.load("| a | b |\n|---|---|\n| x | y |")
        let plain = editor.tableColumns(inLineAt: 0)
        #expect(marked == plain)
    }

    // MARK: Keys and commands

    @Test func commandDeleteEatsTheLineBreakOnceTheLineIsEmpty() {
        editor.load(marked: "first\nsecond‸")
        editor.textView.deleteToBeginningOfLine(nil)
        #expect(editor.marked == "first\n‸")
        editor.textView.deleteToBeginningOfLine(nil)
        #expect(editor.marked == "first‸")
        editor.textView.deleteToBeginningOfLine(nil)
        #expect(editor.marked == "‸")
    }

    /// U+2029 is a line break like `\n` for ⌘⌫ on an empty line (audit ED-14).
    @Test func commandDeleteOnAnEmptyLineRemovesAParagraphSeparatorToo() {
        editor.load(marked: "a\u{2029}‸")
        editor.textView.deleteToBeginningOfLine(nil)
        #expect(editor.marked == "a‸")
    }

    @Test func aHeadingJumpedToIsAtTheTopOfTheView() throws {
        let (editor, window) = makeEditor()
        defer { window.close() }
        let filler = (0..<150).map { "Line \($0)" }.joined(separator: "\n")
        editor.load(filler + "\n# Far heading\n" + filler)
        let caret = try editor.range(marked: "‸# Far heading")
        #expect(editor.headings.last?.location == caret.location)
        editor.selectAtTop(caret)
        let rect = try #require(editor.containerRect(of: caret))
        let top = rect.minY + editor.textView.textContainerInset.height
        #expect(abs(top - editor.textView.visibleRect.minY) < 12, "the heading sits at the top of the view")
        #expect(editor.textView.visibleRect.minY > 0, "and the view really scrolled")
        #expect(editor.textView.selectedRange() == caret)
    }

    @Test func keysAndCommandsEditThroughTheTextView() throws {
        let textView = editor.textView
        editor.load("- first")
        textView.insertNewline(nil)
        endUndoGroup()
        #expect(editor.marked == "- first\n- ‸")
        editor.type("second")
        endUndoGroup()
        textView.insertTab(nil)
        endUndoGroup()
        #expect(editor.marked == "- first\n\t- second‸")
        textView.insertBacktab(nil)
        endUndoGroup()
        #expect(editor.marked == "- first\n- second‸")

        try editor.select(marked: "- «second»")
        textView.toggleBold(nil)
        endUndoGroup()
        #expect(editor.marked == "- first\n- **«second»**")
        #expect(editor.document.string == editor.text, "commands go through the parser mirror too")

        textView.undoManager?.undo()
        #expect(editor.text == "- first\n- second", "a command is one undo step")
    }

    @Test func tabOutsideListsInsertsATab() {
        editor.load(marked: "plain‸")
        editor.textView.insertTab(nil)
        #expect(editor.marked == "plain\t‸")
    }

    @Test func menuItemsFollowTheEditor() {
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
        editor.type("!")
        editor.load("second")
        #expect(editor.textView.undoManager?.canUndo == false)
        #expect(editor.marked == "second‸")
        editor.load(marked: "th‸ird")
        #expect(editor.marked == "th‸ird")
    }

    /// What an input method was composing belongs to the note before, and its end is no edit of the one that comes.
    @Test func loadEndsAComposition() {
        editor.load("first")
        editor.textView.setMarkedText(
            "ni", selectedRange: NSRange(location: 2, length: 0),
            replacementRange: NSRange(location: NSNotFound, length: 0))
        var changes = 0
        editor.onTextChange = { changes += 1 }
        editor.load(marked: "sec‸ond")
        #expect(editor.marked == "sec‸ond")
        #expect(!editor.textView.hasMarkedText())
        #expect(changes == 0)
        #expect(editor.textView.undoManager?.canUndo == false)

        editor.textView.insertText("你", replacementRange: NSRange(location: NSNotFound, length: 0))
        #expect(editor.marked == "sec你‸ond")
        #expect(editor.document.string == editor.text)
        #expect(changes == 1)
    }

    /// Before the note is saved to go out of view: the letters composed are in it, and saved.
    @Test func aCompositionEndedKeepsItsLetters() {
        editor.load("first ")
        var changes = 0
        editor.onTextChange = { changes += 1 }
        editor.endComposition()
        #expect(changes == 0, "nothing was being composed")
        editor.textView.setMarkedText(
            "ni", selectedRange: NSRange(location: 2, length: 0),
            replacementRange: NSRange(location: NSNotFound, length: 0))
        editor.endComposition()
        #expect(editor.marked == "first ni‸")
        #expect(!editor.textView.hasMarkedText())
        #expect(editor.document.string == editor.text)
        #expect(changes == 1)
    }

    /// An input method whose letters are given up reports no edit.
    @Test func aCompositionGivenUpEndsTheWaitForIt() async {
        editor.load("first ")
        let nowhere = NSRange(location: NSNotFound, length: 0)
        editor.textView.setMarkedText(
            "ni", selectedRange: NSRange(location: 2, length: 0), replacementRange: nowhere)
        let wait = Task {
            await editor.compositionEnds()
            return editor.text
        }
        await Task.yield()
        editor.textView.setMarkedText(
            "", selectedRange: NSRange(location: 0, length: 0), replacementRange: nowhere)
        let text = await wait.value
        #expect(text == "first ")
    }

    @Test func aClickFindsTheLinkUnderIt() throws {
        editor.load("see [site](https://example.com) or www.example.org or [rel](notes.md)")
        func link(at piece: String) throws -> LinkAction? {
            let (spans, offset) = try editor.spans(at: piece)
            return editor.link(in: spans, near: offset)
        }
        let site = LinkAction.open(try #require(URL(string: "https://example.com")))
        #expect(try link(at: "[s‸ite]") == site)
        #expect(try link(at: "[site‸]") == site, "right after the last character")
        #expect(try link(at: "www.e‸xample") == .open(try #require(URL(string: "http://www.example.org"))))
        #expect(try link(at: "](‸notes.md)") == nil, "no scheme: not followed")
        #expect(try link(at: "se‸e") == nil)

        editor.load("[wiki](https://example.com/Foo_\\(bar\\)) or [web](https\\://example.com)")
        #expect(
            try link(at: "w‸iki") == .open(try #require(URL(string: "https://example.com/Foo_(bar)"))),
            "the backslashes that escape its parentheses are not part of the address")
        #expect(try link(at: "w‸eb") == site)
    }
}

/// The copy button is drawn inside the text, so the keyboard (Edit → Copy Code Block) and VoiceOver (an action of the
/// text) copy the code block the caret is in (audit A11Y-5).
@Suite struct CodeBlockCopyTests {
    private static let block = "Intro\n```sh\nls -la\necho done\n```\nAfter"

    private let editor: MarkdownEditor
    private let window: NSWindow

    init() {
        (editor, window) = makeEditor()
    }

    private var actions: [String] { (editor.textView.accessibilityCustomActions() ?? []).map(\.name) }

    @Test(arguments: ["‸Intro", "Af‸ter"]) func theCaretOutsideABlockCopiesNothing(caret: String) throws {
        editor.load(Self.block)
        try editor.select(marked: caret)
        #expect(editor.codeBlockAtCaret == nil)
        #expect(!editor.copyCodeBlockAtCaret())
        #expect(!actions.contains(editor.copyCodeBlockLabel))
    }

    @Test(arguments: ["``‸`sh", "ls‸ -la", "ec‸ho done", "done\n`‸``"])
    func theBlockAtTheCaretIsCopiedWithoutTheMouse(caret: String) throws {
        editor.pasteboard = makePasteboard()
        defer { editor.pasteboard.releaseGlobally() }
        editor.load(Self.block)
        try editor.select(marked: caret)
        #expect(editor.codeBlockAtCaret == 1)
        #expect(actions.contains(editor.copyCodeBlockLabel), "VoiceOver offers it")
        #expect(editor.copyCodeBlockAtCaret())
        #expect(editor.pasteboard.string(forType: .string) == "ls -la\necho done")
        #expect(editor.currentCopyLabel(inLineAt: 1) == editor.copiedLabel, "the button says Copied, as on a click")
    }

    @Test func aBlockThatEndsTheNoteHoldsTheCaretAfterItsFence() {
        editor.load(marked: "Snippet\n```\nsecret code\n```‸")
        #expect(editor.codeBlockAtCaret == 1)
    }

    /// The label of the copy button as it is drawn on the opening fence at `line`.
    private func drawnLabel(_ line: Int) throws -> String? {
        let layout = try #require(editor.textView.textLayoutManager)
        let content = try #require(editor.textView.textContentStorage)
        let fence = editor.document.line(at: line).range.location
        let location = try #require(content.location(content.documentRange.location, offsetBy: fence))
        layout.ensureLayout(for: layout.documentRange)
        return (layout.textLayoutFragment(for: location) as? DecoratedLayoutFragment)?.decorations.copyLabel
    }

    /// An edit anywhere forgets the copy, so the button says Copy again at once, not "Copied" until the line happens
    /// to be drawn again.
    @Test(arguments: ["‸Intro", "After‸"]) func anEditTurnsCopiedBackToCopy(caret: String) throws {
        editor.pasteboard = makePasteboard()
        defer { editor.pasteboard.releaseGlobally() }
        editor.load("Intro\n```sh\nls -la\n```\nAfter")
        editor.copyCodeBlock(openingFenceAt: 1)
        #expect(try drawnLabel(1) == editor.copiedLabel)
        try editor.select(marked: caret)
        editor.textView.insertText("Short ", replacementRange: editor.textView.selectedRange())
        #expect(try drawnLabel(1) == editor.copyLabel)
    }

    /// Two blocks copied one after the other: only the second says "Copied", at once.
    @Test func copyingAnotherBlockTurnsTheFirstBackToCopy() throws {
        editor.pasteboard = makePasteboard()
        defer { editor.pasteboard.releaseGlobally() }
        editor.load("Intro\n```\none\n```\nBetween\n```\ntwo\n```\nAfter")
        editor.copyCodeBlock(openingFenceAt: 1)
        #expect(try drawnLabel(1) == editor.copiedLabel)
        editor.copyCodeBlock(openingFenceAt: 5)
        #expect(try drawnLabel(5) == editor.copiedLabel)
        #expect(try drawnLabel(1) == editor.copyLabel)
    }
}
