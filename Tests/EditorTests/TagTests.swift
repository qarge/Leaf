// SPDX-License-Identifier: PolyForm-Noncommercial-1.0.0
// Copyright (c) 2026 qarge

import AppKit
import MarkdownEngine
import Testing

@testable import Editor

@Suite struct TagAndWikiLinkTests {
    // MARK: What the caret is typing

    private static let wikiQuery: EditCommandsTests.Command = { text, document, selection in
        guard let found = EditCommands.wikiLinkQuery(text: text, document: document, caret: selection.location)
        else { return nil }
        return TextEdit(range: found.range, replacement: "<\(found.query)>", selection: NSRange(location: 0, length: 0))
    }
    private static let tagQuery: EditCommandsTests.Command = { text, document, selection in
        guard let found = EditCommands.tagQuery(text: text, document: document, caret: selection.location)
        else { return nil }
        return TextEdit(range: found.range, replacement: "<\(found.query)>", selection: NSRange(location: 0, length: 0))
    }

    @Test(arguments: [
        ("see [[Kit‸", "‸see <Kit>"),
        ("see [[‸", "‸see <>"),
        ("[[My note‸", "‸<My note>"),
        ("a [b] [[c‸", "‸a [b] <c>"),
    ])
    func aWikiLinkBeingTypedIsFound(before: String, after: String) {
        #expect(EditCommandsTests.run(before, Self.wikiQuery) == after)
    }

    @Test(arguments: ["[[done]] ‸", "[one‸", "`[[Kit‸`", "plain‸"])
    func anyOtherBracketIsText(before: String) {
        #expect(EditCommandsTests.run(before, Self.wikiQuery) == nil)
    }

    @Test(arguments: [
        ("todo #kit‸", "‸todo <kit>"),
        ("#дом/ку‸", "‸<дом/ку>"),
        ("(#a‸", "‸(<a>"),
        ("🔥#ho‸", "‸🔥<ho>"),
    ])
    func aTagBeingTypedIsFound(before: String, after: String) {
        #expect(EditCommandsTests.run(before, Self.tagQuery) == after)
    }

    @Test(arguments: ["# heading‸", "#‸", "#1‸", "issue#12‸", "`#kit‸`"])
    func anyOtherHashIsText(before: String) {
        #expect(EditCommandsTests.run(before, Self.tagQuery) == nil)
    }

    // MARK: Suggestions through the text view

    @Test func typingBracketsSuggestsNoteTitlesAndReturnInsertsTheLink() {
        let (editor, window) = makeEditor()
        defer { window.close() }
        editor.noteTitles = ["Kitchen plans", "Groceries", "kite flying"]
        editor.load("")
        editor.type("see [[kit")
        #expect(editor.suggestions.map(\.label) == ["Kitchen plans", "kite flying"])
        editor.textView.doCommand(by: #selector(NSResponder.insertNewline(_:)))
        #expect(editor.marked == "see [[Kitchen plans]]‸")
        #expect(editor.suggestions.isEmpty)
    }

    @Test func typingAHashSuggestsKnownTags() {
        let (editor, window) = makeEditor()
        defer { window.close() }
        editor.knownTags = ["kitchen", "kites", "work"]
        editor.load("")
        editor.type("todo #kit")
        #expect(editor.suggestions.map(\.label) == ["#kitchen", "#kites"])
        editor.textView.doCommand(by: #selector(NSResponder.moveDown(_:)))
        editor.textView.doCommand(by: #selector(NSResponder.insertTab(_:)))
        #expect(editor.text == "todo #kites")
    }

    /// When the sheet is hidden from screen capture, so is the list of note titles and tags (audit SEC-5).
    @Test func theSuggestionListFollowsTheScreenCaptureSetting() {
        let editor = MarkdownEditor()
        editor.sharingType = .none
        #expect(editor.completionPanel.sharingType == .none)
        editor.sharingType = .readOnly
        #expect(editor.completionPanel.sharingType == .readOnly)
    }

    /// VoiceOver names the list in the user's language (audit L10N-1).
    @Test func theSuggestionListTakesItsNameFromTheApp() {
        let editor = MarkdownEditor()
        editor.suggestionsLabel = "Подсказки"
        #expect(editor.completionPanel.listLabel == "Подсказки")
    }

    @Test func aFinishedTagIsNotSuggestedBackToItself() {
        let (editor, window) = makeEditor()
        defer { window.close() }
        editor.knownTags = ["work"]
        editor.load("")
        editor.type("#work")
        #expect(editor.suggestions.isEmpty)
    }

    /// `#work` is a tag of its own even when `#workshop` is known too; Return ends the line (audit ED-9).
    @Test func returnAfterAKnownTagStartsANewLine() {
        let (editor, window) = makeEditor()
        defer { window.close() }
        editor.knownTags = ["work", "workshop"]
        editor.load("")
        editor.type("#work")
        #expect(editor.suggestions.isEmpty, "a tag already in use is finished as typed")
        editor.textView.doCommand(by: #selector(NSResponder.insertNewline(_:)))
        #expect(editor.text == "#work\n")

        editor.load("")
        editor.type("#wor")
        #expect(editor.suggestions.map(\.label) == ["#work", "#workshop"], "an unfinished tag is still completed")
    }

    /// A caret that comes into a name by an arrow, a click or an undo wants nothing: the list would take ↓ and Return.
    @Test(arguments: ["see [[Kit‸chen plans]]", "todo #kit‸chen"]) func onlyTypingOpensTheList(name: String) throws {
        let (editor, window) = makeEditor()
        defer { window.close() }
        editor.noteTitles = ["Kitchen plans"]
        editor.knownTags = ["kitchen", "kites"]
        editor.load(marked: name)
        #expect(editor.suggestions.isEmpty)
        editor.textView.moveLeft(nil)
        #expect(editor.suggestions.isEmpty)
        editor.textView.deleteBackward(nil)
        #expect(!editor.suggestions.isEmpty)
        endUndoGroup()
        editor.textView.moveToEndOfDocument(nil)
        editor.textView.undoManager?.undo()
        #expect(editor.suggestions.isEmpty)
    }

    @Test func theListFollowsAMistypedNameAndClosesInAnother() throws {
        let (editor, window) = makeEditor()
        defer { window.close() }
        editor.noteTitles = ["Kitchen plans"]
        editor.knownTags = ["kitchen"]
        editor.load(marked: "[[Kitchen plans]] ‸")
        editor.type("#kix")
        #expect(editor.suggestions.isEmpty)
        editor.textView.deleteBackward(nil)
        #expect(editor.suggestions.map(\.label) == ["#kitchen"], "a letter taken back is typing too")
        try editor.select(marked: "[[Kit‸chen")
        #expect(editor.suggestions.isEmpty)
    }

    @Test(arguments: [
        ("see [[Kit‸en plans]] now", "c", "see [[Kitchen plans]]‸ now"),
        ("[[Kit‸ and [[Groceries]]", "c", "[[Kitchen plans]]‸ and [[Groceries]]"),
        ("todo #p‸ject now", "r", "todo #project‸ now"),
        ("(#p‸)", "r", "(#project‸)"),
        ("off :rock‸t: now", "e", "off 🚀‸ now"),
        ("off :rock‸t now", "e", "off 🚀‸t now"),
        ("off :rocke‸TODO: now", "t", "off 🚀‸TODO: now"),
        ("off :rocke‸:heart: now", "t", "off 🚀‸:heart: now"),
    ])
    func aSuggestionReplacesTheWholeName(before: String, typed: String, after: String) {
        let (editor, window) = makeEditor()
        defer { window.close() }
        editor.noteTitles = ["Kitchen plans"]
        editor.knownTags = ["project"]
        editor.load(marked: before)
        editor.type(typed)
        editor.textView.doCommand(by: #selector(NSResponder.insertNewline(_:)))
        #expect(editor.marked == after)
    }

    // MARK: ⌘-click

    @Test func aCommandClickFindsTheWikiLinkOrTagUnderIt() throws {
        let editor = MarkdownEditor()
        editor.load("[[Kitchen plans]] and #work")
        func kind(at piece: String) throws -> SpanKind? {
            let (spans, offset) = try editor.spans(at: piece)
            return editor.kind(in: spans, near: offset)
        }
        #expect(try kind(at: "[[Ki‸tchen") == .wikiLink("Kitchen plans"))
        #expect(try kind(at: "#wo‸rk") == .tag("work"))
        #expect(try kind(at: "a‸nd") == nil, "the plain text between them")
    }
}

@Suite struct TableEditingTests {
    private static let tab: EditCommandsTests.Command = {
        EditCommands.tableTab(text: $0, document: $1, selection: $2, outdents: false)
    }
    private static let backtab: EditCommandsTests.Command = {
        EditCommands.tableTab(text: $0, document: $1, selection: $2, outdents: true)
    }
    private static let newline: EditCommandsTests.Command = {
        EditCommands.tableRow(text: $0, document: $1, selection: $2)
    }
    private static let insertTable: EditCommandsTests.Command = { text, _, selection in
        EditCommands.insertTable(text: text, selection: selection)
    }

    // MARK: Tab and Return

    @Test func tabWalksTheCellsAndAddsARowAtTheEnd() {
        #expect(EditCommandsTests.run("| ‸a | b |\n| --- | --- |", Self.tab) == "| a | «b» |\n| --- | --- |")
        #expect(
            EditCommandsTests.run("| a | b‸ |\n| --- | --- |\n| 1 | 2 |", Self.tab)
                == "| a | b |\n| --- | --- |\n| «1» | 2 |", "past the last cell comes the next row")
        #expect(
            EditCommandsTests.run("| a | b |\n| --- | --- |\n| 1 | 2‸ |", Self.tab)
                == "| a | b |\n| --- | --- |\n| 1 | 2 |\n| ‸ |  |", "and after the last row, a new one")
        #expect(EditCommandsTests.run("| ‸a |  |\n| --- | --- |", Self.tab) == "| a | ‸ |\n| --- | --- |")
        #expect(EditCommandsTests.run("plain text‸", Self.tab) == nil, "outside a table Tab is left alone")
    }

    @Test func shiftTabWalksBack() {
        #expect(
            EditCommandsTests.run("| a | b‸ |\n| --- | --- |", Self.backtab) == "| «a» | b |\n| --- | --- |")
        #expect(
            EditCommandsTests.run("| a | b |\n| --- | --- |\n| 1‸ | 2 |", Self.backtab)
                == "| a | «b» |\n| --- | --- |\n| 1 | 2 |", "from the first cell back over the delimiter row")
    }

    /// Return goes down a column, as in a spreadsheet, and past the last row into a new one.
    @Test func returnGoesDownTheColumnAndAnEmptyRowEndsTheTable() {
        #expect(
            EditCommandsTests.run("| a | b |\n| --- | --- |\n| 1 | 2‸ |\n| 3 | 4 |\n| 5 | 6 |", Self.newline)
                == "| a | b |\n| --- | --- |\n| 1 | 2 |\n| 3 | «4» |\n| 5 | 6 |", "the next row, same column")
        #expect(
            EditCommandsTests.run("| a | b |\n| --- | --- |\n| 1‸ | 2 |", Self.newline)
                == "| a | b |\n| --- | --- |\n| 1 | 2 |\n| ‸ |  |")
        #expect(
            EditCommandsTests.run("| a | b |\n| --- | --- |\n| 1 | 2‸ |", Self.newline)
                == "| a | b |\n| --- | --- |\n| 1 | 2 |\n|  | ‸ |", "a new row, same column")
        #expect(
            EditCommandsTests.run("| a | b‸ |\n| --- | --- |\n| 1 | 2 |", Self.newline)
                == "| a | b |\n| --- | --- |\n| 1 | «2» |", "Return in the header goes to the first row")
        #expect(
            EditCommandsTests.run("| a | b |\n| --- | --- |\n| 1‸ | 2 |\n|  | 4 |", Self.newline)
                == "| a | b |\n| --- | --- |\n| 1 | 2 |\n| ‸ | 4 |", "into an empty cell, after a space")
        #expect(
            EditCommandsTests.run("| a | b |\n| --- | --- |\n| ‸ |  |", Self.newline)
                == "| a | b |\n| --- | --- |\n‸", "an empty row ends the table")
    }

    /// Return and Tab replace a selection that ends past the table, as in any text; one inside it, its last line break
    /// included, still goes from cell to cell.
    @Test func aSelectionThatEndsPastTheTableIsPlainText() {
        let past = "| a | b |\n| --- | --- |\n| 1 | «2 |\ntext» after"
        for command in [Self.newline, Self.tab, Self.backtab] {
            #expect(EditCommandsTests.run(past, command) == nil)
            #expect(EditCommandsTests.run("| a | b |\n| --- | --- |\n| 1 | «2 |\n»text", command) != nil)
        }
        let (editor, window) = makeEditor()
        defer { window.close() }
        editor.load(marked: past)
        editor.textView.insertNewline(nil)
        #expect(editor.marked == "| a | b |\n| --- | --- |\n| 1 | \n‸ after")
    }

    /// ⇧Return splits the table with an empty line under the caret's row; the rows under it are plain text then.
    /// At the start of a row the line goes above it, and in the header or the delimiter row above the whole table.
    @Test func shiftReturnSplitsTheTableWithAnEmptyLine() {
        let split: EditCommandsTests.Command = { EditCommands.tableSplit(text: $0, document: $1, selection: $2) }
        #expect(
            EditCommandsTests.run("| a | b |\n| --- | --- |\n| 1 | 2‸ |\n| 3 | 4 |", split)
                == "| a | b |\n| --- | --- |\n| 1 | 2 |\n‸\n| 3 | 4 |", "under the caret's row")
        #expect(
            EditCommandsTests.run("| a | b |\n| --- | --- |\n| 1 | 2 |\n‸| 3 | 4 |", split)
                == "| a | b |\n| --- | --- |\n| 1 | 2 |\n‸\n| 3 | 4 |", "at the start of a row, above it")
        #expect(
            EditCommandsTests.run("| a | b |\n| --- | --- |\n| 1 | 2 |\n| ‸3 | 4 |", split)
                == "| a | b |\n| --- | --- |\n| 1 | 2 |\n‸\n| 3 | 4 |", "the first cell's start is the row's")
        #expect(
            EditCommandsTests.run("| a | b |\n| --- | --- |\n| 1 | 2‸ |", split)
                == "| a | b |\n| --- | --- |\n| 1 | 2 |\n‸", "under the last row")
        #expect(
            EditCommandsTests.run("Intro\n\n‸| a | b |\n| --- | --- |", split)
                == "Intro\n\n‸\n| a | b |\n| --- | --- |", "at the table's start, the table moves down")
        #expect(
            EditCommandsTests.run("| a‸ | b |\n| --- | --- |\n| 1 | 2 |", split)
                == "‸\n| a | b |\n| --- | --- |\n| 1 | 2 |", "the header cannot split")
        #expect(
            EditCommandsTests.run("| a | b |\n| -‸-- | --- |\n| 1 | 2 |", split)
                == "‸\n| a | b |\n| --- | --- |\n| 1 | 2 |", "nor the delimiter row")
        #expect(EditCommandsTests.run("plain text‸", split) == nil, "outside a table ⇧Return is left alone")
    }

    /// The caret Tab, Return and a click leave in an empty cell, after its first space, is in that cell: Return goes
    /// down its column, and Tab to the next cell.
    @Test func anEmptyCellKnowsItsColumn() {
        #expect(
            EditCommandsTests.run("| a | b | c |\n| --- | --- | --- |\n| 1 | ‸ | 3 |\n| 4 | 5 | 6 |", Self.newline)
                == "| a | b | c |\n| --- | --- | --- |\n| 1 |  | 3 |\n| 4 | «5» | 6 |", "Return: down the column")
        #expect(
            EditCommandsTests.run("| a | b | c |\n| --- | --- | --- |\n| 1 | ‸ | 3 |", Self.tab)
                == "| a | b | c |\n| --- | --- | --- |\n| 1 |  | «3» |", "Tab: the next cell")
        #expect(
            EditCommandsTests.run("| a | b | c |\n| --- | --- | --- |\n| 1 | ‸ | 3 |", Self.backtab)
                == "| a | b | c |\n| --- | --- | --- |\n| «1» |  | 3 |", "⇧Tab: the cell before")
    }

    // MARK: A new table

    /// It starts a line of its own and ends it (audit ED-14).
    @Test(arguments: [
        ("‸", "| ‸ |  |\n| --- | --- |\n|  |  |"),
        ("note‸", "note\n| ‸ |  |\n| --- | --- |\n|  |  |"),
        ("abc‸def", "abc\n| ‸ |  |\n| --- | --- |\n|  |  |\ndef"),
        ("abc\r\n‸\r\ndef", "abc\r\n| ‸ |  |\n| --- | --- |\n|  |  |\r\ndef"),
        ("abc\r‸\rdef", "abc\r| ‸ |  |\n| --- | --- |\n|  |  |\rdef"),
    ])
    func aNewTableHasTheCaretInItsFirstCell(before: String, after: String) {
        #expect(EditCommandsTests.run(before, Self.insertTable) == after)
    }

    // MARK: In the text view

    /// A table wider than the text moves sideways, as far as it reaches and no further, and keeps its place while
    /// the text before it changes; one that fits does not move.
    @Test func aWideTableScrollsSideways() throws {
        let (editor, window) = makeEditor()
        defer { window.close() }
        let header = "| " + (1...8).map { "column number \($0)" }.joined(separator: " | ") + " |"
        let table = header + "\n|" + String(repeating: " --- |", count: 8) + "\n| a | b | c | d | e | f | g | h |"
        editor.load(marked: "‸intro\n" + table + "\n\n| x |\n| --- |\n| y |")
        func point(inRowAt piece: String) throws -> NSPoint {
            let rect = try #require(editor.containerRect(of: try editor.range(marked: piece)))
            let origin = editor.textView.textContainerOrigin
            return NSPoint(x: origin.x + 40, y: origin.y + rect.midY)
        }
        /// The table's first character, by which its place is kept.
        func block() throws -> Int { try editor.range(marked: "‸| column number 1 ").location }

        #expect(editor.sidewaysBlock(at: try point(inRowAt: "‸| a | b")) == (try block()))
        editor.scrollSideways(block: try block(), by: -50)
        #expect(editor.sidewaysShift(at: try point(inRowAt: "‸| a | b")) == 50)
        editor.scrollSideways(block: try block(), by: -100_000)
        let farthest = editor.sidewaysShift(at: try point(inRowAt: "‸| a | b"))
        #expect(farthest > 50 && farthest < 2_000, "stops at the table's right edge")
        try editor.select(marked: "‸intro")
        editor.type("more ")
        #expect(editor.sidewaysShift(at: try point(inRowAt: "‸| a | b")) == farthest, "an edit above keeps its place")
        try editor.select(marked: "| ‸a | b")
        editor.perform(.rowBelow)
        #expect(
            editor.sidewaysShift(at: try point(inRowAt: "‸| column number 1 ")) == farthest,
            "and so does a row added to the table")
        editor.scrollSideways(block: try block(), by: 100_000)
        #expect(editor.sidewaysShift(at: try point(inRowAt: "‸| a | b")) == 0)
        #expect(editor.sidewaysBlock(at: try point(inRowAt: "‸| y |")) == nil, "a table that fits stays")
    }

    /// A click in a grid row goes into the cell under the pointer, an empty one too: AppKit's nearest character to
    /// any point of an empty middle cell is in the next cell, across a hidden pipe (the owner's report, 2026-10-06).
    @Test(arguments: [0.1, 0.5, 0.9]) func aClickInATableRowLandsInTheCellUnderThePointer(across: CGFloat) throws {
        let (editor, window) = makeEditor()
        defer { window.close() }
        // The caret at the end: every row is drawn in its grid.
        editor.load(marked: "| name | wide header | c |\n| --- | --- | --- |\n| x |  | z |\nafter‸")
        let rect = try #require(editor.containerRect(of: try editor.range(marked: "‸| x |")))
        let origin = editor.textView.textContainerOrigin
        let padding = try #require(editor.textView.textContainer).lineFragmentPadding
        let widths = editor.tableColumns(inLineAt: 2)
        try #require(widths.count == 3)
        /// Where the caret goes from a click into `column`, `across` its width.
        func click(column: Int) -> Int? {
            let x = origin.x + padding + widths.prefix(column).reduce(0, +) + widths[column] * across
            return editor.tableCaret(at: NSPoint(x: x, y: origin.y + rect.midY))
        }
        func location(_ piece: String) throws -> Int { try editor.range(marked: piece).location }

        #expect(click(column: 1) == (try location("| x | ‸ | z |")), "between the empty cell's pipes, after a space")
        #expect((try location("| ‸x |")...location("| x‸ |")).contains(try #require(click(column: 0))), "on x")
        #expect((try location("| ‸z |")...location("| z‸ |")).contains(try #require(click(column: 2))), "on z")

        let below = try #require(editor.containerRect(of: try editor.range(marked: "«a»fter")))
        #expect(editor.tableCaret(at: NSPoint(x: origin.x + 20, y: origin.y + below.midY)) == nil, "not a table row")
        try editor.select(marked: "| ‸x |")
        #expect(click(column: 1) == nil, "the caret's own row shows its Markdown, and AppKit places the caret")
    }

    /// The table menu names the cell its commands act on.
    @Test func theTableAtTheCaretKnowsItsRowAndColumn() throws {
        let (editor, window) = makeEditor()
        defer { window.close() }
        editor.load(marked: "| a | b |\n| --- | --- |\n| 1 | 2 |\n| 3 | ‸4 |")
        #expect(editor.tableAtCaret?.row == 2)
        #expect(editor.tableAtCaret?.column == 1)
        try editor.select(marked: "| ‸a |")
        #expect(editor.tableAtCaret?.row == 0, "the header")
        #expect(editor.tableAtCaret?.column == 0)
    }

    /// A row emptied in the middle of a table goes, line break and all: left blank, it would end the table there and
    /// make the rows under it plain text (the owner's report, 2026-10-06). One Undo brings the row back.
    @Test func emptyingARowInTheMiddleRemovesItAndKeepsTheTableWhole() {
        let (editor, window) = makeEditor()
        defer { window.close() }
        editor.load(marked: "| a | b |\n| --- | --- |\n| 1 | 2 |\n«| 3 | 4 |»\n| 5 | 6 |")
        let text = editor.text
        editor.textView.delete(nil)
        #expect(editor.marked == "| a | b |\n| --- | --- |\n| 1 | 2 |‸\n| 5 | 6 |")
        if case .table = editor.document.line(at: 3).info.block {} else { Issue.record("the last row is still a row") }
        editor.textView.undoManager?.undo()
        #expect(editor.text == text, "one Undo")
        editor.textView.undoManager?.redo()
        #expect(editor.text == "| a | b |\n| --- | --- |\n| 1 | 2 |\n| 5 | 6 |", "one Redo")

        // Backspace by Backspace from the end of the row: the last one takes the row.
        editor.load(marked: "| a | b |\n| --- | --- |\n| 1 | 2 |\n| 3 | 4 |‸\n| 5 | 6 |")
        for _ in "| 3 | 4 |" { editor.textView.deleteBackward(nil) }
        #expect(editor.text == "| a | b |\n| --- | --- |\n| 1 | 2 |\n| 5 | 6 |")

        // The last row may be left blank: under it the table simply ends.
        editor.load(marked: "| a | b |\n| --- | --- |\n| 1 | 2 |\n«| 3 | 4 |»")
        editor.textView.delete(nil)
        #expect(editor.marked == "| a | b |\n| --- | --- |\n| 1 | 2 |\n‸")
    }

    /// Undo gives back the text as it was, a blank line between rows too. TextKit 1 tells the delegate of its edits as
    /// if they were typed; an undo that types stands in for it.
    @Test func aRowUndoLeavesBlankStays() {
        let (editor, window) = makeEditor()
        defer { window.close() }
        editor.load(marked: "| a | b |\n| --- | --- |\n| 1 | 2 |\n«| 9 | 8 |»\n| 5 | 6 |")
        let row = editor.textView.selectedRange()
        editor.textView.undoManager?.registerUndo(withTarget: editor.textView) {
            $0.insertText("", replacementRange: row)
        }
        endUndoGroup()
        var changes = 0
        editor.onTextChange = { changes += 1 }
        editor.textView.undoManager?.undo()
        #expect(editor.text == "| a | b |\n| --- | --- |\n| 1 | 2 |\n\n| 5 | 6 |")
        #expect(changes == 1, "told once, though AppKit called the delegate too")
    }

    /// A drag from a cell selects as in any text, to a row drawn in its grid too: on a table moved sideways, towards
    /// the text drawn there. The rows show their Markdown once the button is up, so nothing moves under the pointer.
    @Test(arguments: [CGFloat(0), 50]) func aDragFromATableRowSelects(movedBy offset: CGFloat) throws {
        let (editor, window) = makeEditor(size: NSSize(width: 300, height: 400))
        defer { window.close() }
        let wide = String(repeating: "wide ", count: 12)
        editor.load(marked: "| one | \(wide) |\n| --- | --- |\n| three | four |\n| five | sixth |\nafter‸")
        editor.scrollSideways(block: 0, by: -offset)
        /// The left edge of the character marked in `piece`, where it is drawn.
        func point(_ piece: String) throws -> NSPoint {
            let rect = try #require(editor.containerRect(of: try editor.range(marked: piece)))
            let origin = editor.textView.textContainerOrigin
            return NSPoint(x: origin.x + rect.minX + 0.5 - offset, y: origin.y + rect.midY)
        }
        let end = try point("si«x»th")
        let steps = [try point("fi«v»e"), end, try point("t«h»ree"), end]
        let anchor = try #require(editor.tableCaret(at: try point("f«o»ur")))
        let drawn = try editor.shownLine(3)
        editor.textView.dragAnchor = anchor
        for step in steps { editor.textView.dragSelection(to: step) }
        #expect(editor.marked.contains("| three | f«our |\n| five | si»xth |"))
        #expect(editor.tableCaret(at: end) != nil, "drawn in its grid while the button is down")
        #expect(try editor.shownLine(3) == drawn, "also when it is laid out as the drag scrolls to it")
        editor.textView.dragAnchor = nil
        editor.textView.setSelectedRange(editor.textView.selectedRange())
        #expect(editor.tableCaret(at: end) == nil, "the row shows its Markdown")
    }

    /// The note can change outside Leaf while the button is down: the drag began in a text that is gone.
    @Test func aTextLoadedDuringADragIsNotSelected() {
        let (editor, window) = makeEditor()
        defer { window.close() }
        editor.load("| one | two |\n| --- | --- |\n| three | four |\n")
        editor.textView.dragAnchor = 30
        editor.load(marked: "sho‸rt\n")
        editor.textView.dragSelection(to: .zero)
        #expect(editor.marked == "sho‸rt\n")
    }

    // MARK: Rows and columns

    private static func table(_ action: TableAction) -> EditCommandsTests.Command {
        { EditCommands.table(action, text: $0, document: $1, selection: $2) }
    }

    @Test func rowsAreAddedAboveAndBelowAndRemoved() {
        #expect(
            EditCommandsTests.run("| a | b |\n| --- | --- |\n| 1 | 2‸ |", Self.table(.rowAbove))
                == "| a | b |\n| --- | --- |\n|  | ‸ |\n| 1 | 2 |", "the caret stays in its column")
        #expect(
            EditCommandsTests.run("| a‸ | b |\n| --- | --- |\n| 1 | 2 |", Self.table(.rowBelow))
                == "| a | b |\n| --- | --- |\n| ‸ |  |\n| 1 | 2 |", "below the header is above the first row")
        #expect(
            EditCommandsTests.run("| a | b |\n| --- | --- |\n| 1‸ | 2 |", Self.table(.rowBelow))
                == "| a | b |\n| --- | --- |\n| 1 | 2 |\n| ‸ |  |")
        #expect(
            EditCommandsTests.run("| a‸ | b |\n| --- | --- |", Self.table(.rowAbove)) == nil, "nothing above the header"
        )
        #expect(
            EditCommandsTests.run("| a | b |\n| --- | --- |\n| 1‸ | 2 |\n| 3 | 4 |", Self.table(.deleteRow))
                == "| a | b |\n| --- | --- |\n| ‸3 | 4 |")
        #expect(
            EditCommandsTests.run("| a | b |\n| --- | --- |\n| 1 | 2‸ |", Self.table(.deleteRow))
                == "| a | ‸b |\n| --- | --- |", "the last row gone, the caret goes up")
        #expect(EditCommandsTests.run("| a‸ | b |\n| --- | --- |", Self.table(.deleteRow)) == nil, "the header stays")
    }

    @Test func columnsAreAddedOnEitherSideAndRemoved() {
        #expect(
            EditCommandsTests.run("| a‸ | b |\n| --- | --- |\n| 1 | 2 |", Self.table(.columnAfter))
                == "| a | ‸ | b |\n| --- | --- | --- |\n| 1 |  | 2 |")
        #expect(
            EditCommandsTests.run("| a | b |\n| --- | --- |\n| 1 | ‸2 |", Self.table(.columnBefore))
                == "| a |  | b |\n| --- | --- | --- |\n| 1 | ‸ | 2 |")
        #expect(
            EditCommandsTests.run("| a | b‸ | c |\n| --- | --- | --- |\n| 1 | 2 | 3 |", Self.table(.deleteColumn))
                == "| a | ‸c |\n| --- | --- |\n| 1 | 3 |")
        #expect(EditCommandsTests.run("| a‸ |\n| --- |", Self.table(.deleteColumn)) == nil, "the last column stays")
        #expect(
            EditCommandsTests.run("| a\\|b‸ | c |\n| --- | --- |", Self.table(.columnAfter))
                == "| a\\|b | ‸ | c |\n| --- | --- | --- |", "an escaped pipe is text")
        // Without pipes at its ends, a row gets them: an empty first or last cell would not be a cell otherwise.
        let bare = EditCommandsTests.run("a | b\n--- | ---\n1‸ | 2", Self.table(.columnBefore)) ?? ""
        #expect(bare == "|  |a | b|\n| --- |--- | ---|\n| ‸ |1 | 2|")
        let parsed = MarkdownDocument(bare.replacingOccurrences(of: "‸", with: ""))
        #expect(
            (0..<3).allSatisfy {
                if case .table(let info) = parsed.line(at: $0).info.block { info.columns == 3 } else { false }
            })
    }

    @Test func aColumnIsLinedUpAndATableDeleted() {
        #expect(
            EditCommandsTests.run("| a | b |\n| --- | --- |\n| 1 | 2‸ |", Self.table(.align(.center)))
                == "| a | b |\n| --- | :---: |\n| 1 | 2‸ |", "the caret stays where it was")
        #expect(
            EditCommandsTests.run("| a | b |\n| :--- | --- |\n| 1‸ | 2 |", Self.table(.align(.none)))
                == "| a | b |\n| --- | --- |\n| 1‸ | 2 |")
        #expect(
            EditCommandsTests.run("before\n| a | b |\n| --- | --- |\n| 1‸ | 2 |\nafter", Self.table(.deleteTable))
                == "before\n‸after")
        #expect(
            EditCommandsTests.run("before\n| a‸ |\n| --- |", Self.table(.deleteTable)) == "before‸",
            "at the end of the text, the line break before it goes")
        #expect(EditCommandsTests.run("plain‸", Self.table(.rowBelow)) == nil, "outside a table")
    }

    /// Every line keeps its own line break, a new row gets the header's, and the caret lands in its cell.
    @Test(arguments: [
        (TableAction.rowBelow, "| a |\r\n| - |\r\n| 1‸ |\n| 2 |", "| a |\r\n| - |\r\n| 1 |\n| ‸ |\r\n| 2 |"),
        (TableAction.rowAbove, "| a |\r\n| - |\r\n| 1 |\n| 2‸ |\r\n", "| a |\r\n| - |\r\n| 1 |\n| ‸ |\r\n| 2 |\r\n"),
        (TableAction.deleteRow, "| a |\r\n| - |\r\n| 1‸ |\n| 2 |\r\nafter", "| a |\r\n| - |\r\n| ‸2 |\r\nafter"),
        (TableAction.columnAfter, "| a |\r\n| - |\r\n| 1‸ |\n| 2 |", "| a |  |\r\n| - | --- |\r\n| 1 | ‸ |\n| 2 |  |"),
        (TableAction.align(.left), "| a |\r\n| - |\r\n| 1‸ |\n| 2 |", "| a |\r\n| :--- |\r\n| 1‸ |\n| 2 |"),
        (TableAction.deleteTable, "before\r\n| a‸ |\r\n| - |\r\nafter", "before\r\n‸after"),
        (TableAction.deleteTable, "before\r\n| a‸ |\r\n| - |", "before‸"),
    ])
    func aTableKeepsItsLineBreaks(action: TableAction, before: String, after: String) {
        #expect(EditCommandsTests.run(before, Self.table(action)) == after)
    }
}
