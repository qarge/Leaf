// SPDX-License-Identifier: PolyForm-Noncommercial-1.0.0
// Copyright (c) 2026 qarge

import AppKit
import MarkdownEngine
import Testing

@testable import Editor

@MainActor
@Suite struct TagAndWikiLinkTests {
    // MARK: What the caret is typing

    static let wikiQuery: EditCommandsTests.Command = { text, document, selection in
        guard let found = EditCommands.wikiLinkQuery(text: text, document: document, caret: selection.location)
        else { return nil }
        return TextEdit(range: found.range, replacement: "<\(found.query)>", selection: NSRange(location: 0, length: 0))
    }
    static let tagQuery: EditCommandsTests.Command = { text, document, selection in
        guard let found = EditCommands.tagQuery(text: text, document: document, caret: selection.location)
        else { return nil }
        return TextEdit(range: found.range, replacement: "<\(found.query)>", selection: NSRange(location: 0, length: 0))
    }

    @Test(
        arguments: [
            ("see [[Kit‸", "‸see <Kit>"),
            ("see [[‸", "‸see <>"),
            ("[[My note‸", "‸<My note>"),
            ("a [b] [[c‸", "‸a [b] <c>"),
            ("[[done]] ‸", nil),
            ("[one‸", nil),
            ("`[[Kit‸`", nil),
            ("plain‸", nil),
        ] as [(String, String?)])
    func wikiLinkQueries(before: String, after: String?) {
        #expect(EditCommandsTests.run(before, Self.wikiQuery) == after)
    }

    @Test(
        arguments: [
            ("todo #kit‸", "‸todo <kit>"),
            ("#дом/ку‸", "‸<дом/ку>"),
            ("(#a‸", "‸(<a>"),
            ("🔥#ho‸", "‸🔥<ho>"),
            ("# heading‸", nil),
            ("#‸", nil),
            ("#1‸", nil),
            ("issue#12‸", nil),
            ("`#kit‸`", nil),
        ] as [(String, String?)])
    func tagQueries(before: String, after: String?) {
        #expect(EditCommandsTests.run(before, Self.tagQuery) == after)
    }

    // MARK: Suggestions through the text view

    @Test func typingBracketsSuggestsNoteTitlesAndReturnInsertsTheLink() {
        let (editor, window) = EmojiTests.makeEditor()
        defer { window.close() }
        editor.noteTitles = ["Kitchen plans", "Groceries", "kite flying"]
        editor.load("")
        for character in "see [[kit" {
            editor.textView.insertText(String(character), replacementRange: editor.textView.selectedRange())
        }
        #expect(editor.suggestions.map(\.label) == ["Kitchen plans", "kite flying"])
        editor.textView.doCommand(by: #selector(NSResponder.insertNewline(_:)))
        #expect(editor.text == "see [[Kitchen plans]]")
        #expect(editor.suggestions.isEmpty)
        #expect(editor.textView.selectedRange().location == (editor.text as NSString).length, "caret after the link")
    }

    @Test func typingAHashSuggestsKnownTags() {
        let (editor, window) = EmojiTests.makeEditor()
        defer { window.close() }
        editor.knownTags = ["kitchen", "kites", "work"]
        editor.load("")
        for character in "todo #kit" {
            editor.textView.insertText(String(character), replacementRange: editor.textView.selectedRange())
        }
        #expect(editor.suggestions.map(\.label) == ["#kitchen", "#kites"])
        editor.textView.doCommand(by: #selector(NSResponder.moveDown(_:)))
        editor.textView.doCommand(by: #selector(NSResponder.insertTab(_:)))
        #expect(editor.text == "todo #kites")
    }

    /// Audit SEC-5: when the sheet is hidden from screen capture, so is the list of note titles and tags.
    @Test func theSuggestionListFollowsTheScreenCaptureSetting() {
        let editor = MarkdownEditor()
        editor.sharingType = .none
        #expect(editor.completionPanel.sharingType == .none)
        editor.sharingType = .readOnly
        #expect(editor.completionPanel.sharingType == .readOnly)
    }

    /// Audit L10N-1: VoiceOver names the list in the user's language.
    @Test func theSuggestionListTakesItsNameFromTheApp() {
        let editor = MarkdownEditor()
        editor.suggestionsLabel = "Подсказки"
        #expect(editor.completionPanel.listLabel == "Подсказки")
    }

    @Test func aFinishedTagIsNotSuggestedBackToItself() {
        let (editor, window) = EmojiTests.makeEditor()
        defer { window.close() }
        editor.knownTags = ["work"]
        editor.load("")
        for character in "#work" {
            editor.textView.insertText(String(character), replacementRange: editor.textView.selectedRange())
        }
        #expect(editor.suggestions.isEmpty)
    }

    /// Audit ED-9: `#work` is a tag of its own even when `#workshop` is known too; Return ends the line.
    @Test func returnAfterAKnownTagStartsANewLine() {
        let (editor, window) = EmojiTests.makeEditor()
        defer { window.close() }
        editor.knownTags = ["work", "workshop"]
        editor.load("")
        for character in "#work" {
            editor.textView.insertText(String(character), replacementRange: editor.textView.selectedRange())
        }
        #expect(editor.suggestions.isEmpty, "a tag already in use is finished as typed")
        editor.textView.doCommand(by: #selector(NSResponder.insertNewline(_:)))
        #expect(editor.text == "#work\n")

        editor.load("")
        for character in "#wor" {
            editor.textView.insertText(String(character), replacementRange: editor.textView.selectedRange())
        }
        #expect(editor.suggestions.map(\.label) == ["#work", "#workshop"], "an unfinished tag is still completed")
    }

    // MARK: ⌘-click

    @Test func commandClickFindsTheWikiLinkOrTagUnderIt() {
        let editor = MarkdownEditor()
        editor.load("[[Kitchen plans]] and #work")
        let spans = editor.document.spans(inLineAt: 0)
        #expect(editor.kind(in: spans, near: 4) == .wikiLink("Kitchen plans"))
        #expect(editor.kind(in: spans, near: 25) == .tag("work"))
        #expect(editor.kind(in: spans, near: 19) == nil, "the plain text between them")
    }
}

@MainActor
@Suite struct TableEditingTests {
    static let tab: EditCommandsTests.Command = {
        EditCommands.tableTab(text: $0, document: $1, selection: $2, outdent: false)
    }
    static let backtab: EditCommandsTests.Command = {
        EditCommands.tableTab(text: $0, document: $1, selection: $2, outdent: true)
    }
    static let newline: EditCommandsTests.Command = {
        EditCommands.tableRow(text: $0, document: $1, selection: $2)
    }

    private static let table = "| a | b |\n| --- | --- |\n| 1 | 2 |"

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

    /// The caret Tab, Return and a click leave in an empty cell, after its first space, is in that cell: from there
    /// Return went to the first column and Tab chose the same cell again.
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

    @Test func insertingATableLeavesTheCaretInTheFirstCell() {
        let inserted = EditCommandsTests.run(
            "‸",
            { text, _, selection in
                EditCommands.insertTable(text: text, selection: selection)
            })
        #expect(inserted == "| ‸ |  |\n| --- | --- |\n|  |  |")
        let afterText = EditCommandsTests.run(
            "note‸",
            { text, _, selection in
                EditCommands.insertTable(text: text, selection: selection)
            })
        #expect(afterText?.hasPrefix("note\n|") == true, "a table starts its own line")
        let midLine = EditCommandsTests.run(
            "abc‸def",
            { text, _, selection in
                EditCommands.insertTable(text: text, selection: selection)
            })
        #expect(midLine == "abc\n| ‸ |  |\n| --- | --- |\n|  |  |\ndef", "and ends it (audit ED-14)")
    }

    /// A table wider than the text moves sideways, as far as it reaches and no further, and keeps its place while
    /// the text before it changes; one that fits does not move.
    @Test func aWideTableScrollsSideways() throws {
        let (editor, window) = EmojiTests.makeEditor()
        defer { window.close() }
        let header = "| " + (1...8).map { "column number \($0)" }.joined(separator: " | ") + " |"
        let table = header + "\n|" + String(repeating: " --- |", count: 8) + "\n| a | b | c | d | e | f | g | h |"
        editor.load("intro\n" + table + "\n\n| x |\n| --- |\n| y |", selection: NSRange(location: 0, length: 0))
        func point(inRowAt location: Int) throws -> NSPoint {
            let rect = try #require(editor.containerRect(of: NSRange(location: location, length: 0)))
            let origin = editor.textView.textContainerOrigin
            return NSPoint(x: origin.x + 40, y: origin.y + rect.midY)
        }
        let body = ("intro\n" + table as NSString).range(of: "| a | b").location
        #expect(editor.sidewaysBlock(at: try point(inRowAt: body)) == 6, "keyed by the table's first character")
        editor.scrollSideways(block: 6, by: -50)
        #expect(editor.sidewaysShift(at: try point(inRowAt: body)) == 50)
        editor.scrollSideways(block: 6, by: -100_000)
        let farthest = editor.sidewaysShift(at: try point(inRowAt: body))
        #expect(farthest > 50 && farthest < 2_000, "stops at the table's right edge")
        editor.textView.setSelectedRange(NSRange(location: 0, length: 0))
        editor.textView.insertText("more ", replacementRange: NSRange(location: 0, length: 0))
        #expect(editor.sidewaysShift(at: try point(inRowAt: body + 5)) == farthest, "an edit above keeps its place")
        editor.textView.setSelectedRange(NSRange(location: body + 7, length: 0))
        editor.perform(.rowBelow)
        #expect(editor.sidewaysShift(at: try point(inRowAt: 11)) == farthest, "and so does a row added to the table")
        editor.scrollSideways(block: 11, by: 100_000)
        #expect(editor.sidewaysShift(at: try point(inRowAt: body + 5)) == 0)
        let narrow = (editor.text as NSString).range(of: "| y |").location
        #expect(editor.sidewaysBlock(at: try point(inRowAt: narrow)) == nil, "a table that fits stays")
    }

    /// A click in a grid row goes into the cell under the pointer, an empty one too: AppKit's nearest character to
    /// any point of an empty middle cell was in the next cell, across a hidden pipe (the owner's report of 2026-10-06).
    @Test func aClickInATableRowLandsInTheCellUnderThePointer() throws {
        let (editor, window) = EmojiTests.makeEditor()
        defer { window.close() }
        let text = "| name | wide header | c |\n| --- | --- | --- |\n| x |  | z |\nafter"
        editor.load(text)  // the caret at the end: every row is drawn in its grid
        let row = (text as NSString).range(of: "| x |").location
        let rect = try #require(editor.containerRect(of: NSRange(location: row, length: 0)))
        let origin = editor.textView.textContainerOrigin
        let padding = editor.textView.textContainer?.lineFragmentPadding ?? 0
        let widths = editor.tableColumns(forLineAt: 2)
        #expect(widths.count == 3)
        func click(column: Int, at fraction: CGFloat) -> Int? {
            let left = widths.prefix(column).reduce(0, +)
            let x = origin.x + padding + left + widths[column] * fraction
            return editor.tableCaret(at: NSPoint(x: x, y: origin.y + rect.midY))
        }
        for fraction in [0.1, 0.5, 0.9] as [CGFloat] {
            #expect(click(column: 1, at: fraction) == row + 6, "between the empty cell's pipes, after a space")
            let first = try #require(click(column: 0, at: fraction))
            #expect((row + 2)...(row + 3) ~= first, "on x: \(first - row)")
            let last = try #require(click(column: 2, at: fraction))
            #expect((row + 9)...(row + 10) ~= last, "on z: \(last - row)")
        }
        let after = (text as NSString).range(of: "after").location
        let below = try #require(editor.containerRect(of: NSRange(location: after, length: 1)))
        #expect(editor.tableCaret(at: NSPoint(x: origin.x + 20, y: origin.y + below.midY)) == nil, "not a table row")
        editor.select(NSRange(location: row + 2, length: 0))
        #expect(click(column: 1, at: 0.5) == nil, "the caret's own row shows its Markdown, and AppKit places the caret")
    }

    /// The table menu names the cell its commands act on.
    @Test func theTableAtTheCaretKnowsItsRowAndColumn() {
        let (editor, window) = EmojiTests.makeEditor()
        defer { window.close() }
        let text = "| a | b |\n| --- | --- |\n| 1 | 2 |\n| 3 | 4 |"
        editor.load(text, selection: NSRange(location: (text as NSString).range(of: "4").location, length: 0))
        #expect(editor.tableAtCaret?.row == 2)
        #expect(editor.tableAtCaret?.column == 1)
        editor.select(NSRange(location: 2, length: 0))
        #expect(editor.tableAtCaret?.row == 0, "the header")
        #expect(editor.tableAtCaret?.column == 0)
    }

    /// A row emptied in the middle of a table goes, line break and all: left blank, it ended the table there and the
    /// rows under it became plain text (the owner's report of 2026-10-06). One Undo brings the row back.
    @Test func emptyingARowInTheMiddleRemovesItAndKeepsTheTableWhole() throws {
        let (editor, window) = EmojiTests.makeEditor()
        defer { window.close() }
        let text = "| a | b |\n| --- | --- |\n| 1 | 2 |\n| 3 | 4 |\n| 5 | 6 |"
        let middle = (text as NSString).range(of: "| 3 | 4 |")
        editor.load(text, selection: middle)
        editor.textView.delete(nil)
        #expect(editor.text == "| a | b |\n| --- | --- |\n| 1 | 2 |\n| 5 | 6 |")
        #expect(editor.textView.selectedRange() == NSRange(location: middle.location - 1, length: 0), "after 2")
        if case .table = editor.document.line(at: 3).info.block {} else { Issue.record("the last row is still a row") }
        editor.textView.undoManager?.undo()
        #expect(editor.text == text, "one Undo")

        // Backspace by Backspace from the end of the row: the last one takes the row.
        editor.load(text, selection: NSRange(location: NSMaxRange(middle), length: 0))
        for _ in 0..<middle.length { editor.textView.deleteBackward(nil) }
        #expect(editor.text == "| a | b |\n| --- | --- |\n| 1 | 2 |\n| 5 | 6 |")

        // The last row may be left blank: under it the table simply ends.
        let last = (text as NSString).range(of: "| 5 | 6 |")
        editor.load(text, selection: last)
        editor.textView.delete(nil)
        #expect(editor.text == "| a | b |\n| --- | --- |\n| 1 | 2 |\n| 3 | 4 |\n")
    }

    static func table(_ action: TableAction) -> EditCommandsTests.Command {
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
}
