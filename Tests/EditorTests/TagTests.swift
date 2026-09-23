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
        #expect(EditCommandsTests.run("plain text‸", Self.tab) == nil, "outside a table Tab is left alone")
    }

    @Test func shiftTabWalksBack() {
        #expect(
            EditCommandsTests.run("| a | b‸ |\n| --- | --- |", Self.backtab) == "| «a» | b |\n| --- | --- |")
        #expect(
            EditCommandsTests.run("| a | b |\n| --- | --- |\n| 1‸ | 2 |", Self.backtab)
                == "| a | «b» |\n| --- | --- |\n| 1 | 2 |", "from the first cell back over the delimiter row")
    }

    @Test func returnAddsARowAndAnEmptyRowEndsTheTable() {
        #expect(
            EditCommandsTests.run("| a | b |\n| --- | --- |\n| 1‸ | 2 |", Self.newline)
                == "| a | b |\n| --- | --- |\n| 1 | 2 |\n| ‸ |  |")
        #expect(
            EditCommandsTests.run("| a‸ | b |\n| --- | --- |\n| 1 | 2 |", Self.newline)
                == "| a | b |\n| --- | --- |\n| «1» | 2 |", "Return in the header goes to the first row")
        #expect(
            EditCommandsTests.run("| a | b |\n| --- | --- |\n| ‸ |  |", Self.newline)
                == "| a | b |\n| --- | --- |\n‸", "an empty row ends the table")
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
}
