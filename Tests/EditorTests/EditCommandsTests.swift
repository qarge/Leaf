// SPDX-License-Identifier: PolyForm-Noncommercial-1.0.0
// Copyright (c) 2026 qarge

import Foundation
import MarkdownEngine
import Testing

@testable import Editor

/// Commands written as before → after, where `‸` is the caret and `«…»` the selection.
@MainActor
@Suite struct EditCommandsTests {
    typealias Command = (NSString, MarkdownDocument, NSRange) -> TextEdit?

    static func run(_ input: String, _ command: Command) -> String? {
        var text = input as NSString
        var selection: NSRange
        let caret = text.range(of: "‸")
        if caret.location != NSNotFound {
            text = text.replacingCharacters(in: caret, with: "") as NSString
            selection = NSRange(location: caret.location, length: 0)
        } else {
            let open = text.range(of: "«").location
            text = text.replacingCharacters(in: NSRange(location: open, length: 1), with: "") as NSString
            let close = text.range(of: "»").location
            text = text.replacingCharacters(in: NSRange(location: close, length: 1), with: "") as NSString
            selection = NSRange(location: open, length: close - open)
        }
        guard let edit = command(text, MarkdownDocument(text as String), selection) else { return nil }
        let result = text.replacingCharacters(in: edit.range, with: edit.replacement) as NSString
        if edit.selection.length == 0 {
            return result.replacingCharacters(in: edit.selection, with: "‸")
        }
        let closed = result.replacingCharacters(in: NSRange(location: NSMaxRange(edit.selection), length: 0), with: "»")
        return (closed as NSString).replacingCharacters(
            in: NSRange(location: edit.selection.location, length: 0), with: "«")
    }

    static let newline: Command = { EditCommands.newline(text: $0, document: $1, selection: $2) }
    static let indent: Command = { EditCommands.indent(text: $0, document: $1, selection: $2, outdents: false) }
    static let outdent: Command = { EditCommands.indent(text: $0, document: $1, selection: $2, outdents: true) }
    static func wrap(_ marker: String) -> Command {
        { text, _, selection in EditCommands.toggleWrap(marker, text: text, selection: selection) }
    }
    static let link: Command = { text, _, selection in EditCommands.insertLink(text: text, selection: selection) }

    // MARK: Return

    @Test(arguments: [
        ("- item‸", "- item\n- ‸"),
        ("* item‸", "* item\n* ‸"),
        ("  + nested‸", "  + nested\n  + ‸"),
        ("1. one‸", "1. one\n2. ‸"),
        ("9) nine‸", "9) nine\n10) ‸"),
        ("- [x] done‸", "- [x] done\n- [ ] ‸"),
        ("- [ ] todo‸\nnext", "- [ ] todo\n- [ ] ‸\nnext"),
        ("> - [ ] quoted‸", "> - [ ] quoted\n> - [ ] ‸"),
        ("- ab‸cd", "- ab\n- ‸cd"),
        ("- a«bc»", "- a\n- ‸"),
        ("> quote‸", "> quote\n> ‸"),
        (">> nested‸", ">> nested\n>> ‸"),
        ("> [!note] Title‸", "> [!note] Title\n> ‸"),
    ])
    func returnContinuesBlocks(before: String, after: String) {
        #expect(Self.run(before, Self.newline) == after)
    }

    @Test(arguments: [
        ("- ‸", "‸"),
        ("- [ ] ‸", "‸"),
        ("1. ‸", "‸"),
        ("text\n- ‸\nmore", "text\n‸\nmore"),
        ("\t- ‸", "- ‸"),
        ("    - ‸", "- ‸"),
        ("> - ‸", "> ‸"),
        ("> ‸", "‸"),
    ])
    func returnOnAnEmptyItemEndsOrOutdentsIt(before: String, after: String) {
        #expect(Self.run(before, Self.newline) == after)
    }

    @Test func returnInsideCodeKeepsIndentation() {
        #expect(Self.run("```\n    let x = 1‸\n```", Self.newline) == "```\n    let x = 1\n    ‸\n```")
        #expect(Self.run("```\n\tif a {‸\n```", Self.newline) == "```\n\tif a {\n\t‸\n```")
    }

    @Test(arguments: ["plain text‸", "# Heading‸", "-‸ item", "‸- item", "---‸", "- a«\n- b»"])
    func returnFallsBackToTheDefault(before: String) {
        #expect(Self.run(before, Self.newline) == nil)
    }

    // MARK: Tab / Shift-Tab

    @Test func tabIndentsListItems() {
        #expect(Self.run("- a‸", Self.indent) == "\t- a‸")
        #expect(Self.run("> - a‸", Self.indent) == "> \t- a‸")
        #expect(Self.run("«- a\ntext\n- b»", Self.indent) == "\t«- a\ntext\n\t- b»")
        #expect(Self.run("- a\n- b‸", Self.indent) == "- a\n\t- b‸")
    }

    @Test func shiftTabOutdentsListItems() {
        #expect(Self.run("\t- a‸", Self.outdent) == "- a‸")
        #expect(Self.run("      - a‸", Self.outdent) == "  - a‸")
        #expect(Self.run("  - ‸a", Self.outdent) == "- ‸a")
        #expect(Self.run("«\t- a\n\t\t- b»", Self.outdent) == "«- a\n\t- b»")
        #expect(Self.run("- a‸", Self.outdent) == "- a‸", "nothing to outdent: handled, unchanged")
    }

    @Test func selectionEndingAtALineStartDoesNotTouchThatLine() {
        #expect(Self.run("«- a\n»- b", Self.indent) == "\t«- a\n»- b")
    }

    @Test(arguments: ["text‸", "```\n- not a list‸\n```", "# Heading‸"])
    func tabOutsideListsFallsBackToTheDefault(before: String) {
        #expect(Self.run(before, Self.indent) == nil)
        #expect(Self.run(before, Self.outdent) == nil)
    }

    // MARK: Inline formatting

    @Test func boldWrapsAndUnwraps() {
        #expect(Self.run("a «word» b", Self.wrap("**")) == "a **«word»** b")
        #expect(Self.run("a **«word»** b", Self.wrap("**")) == "a «word» b")
        #expect(Self.run("a «**word**» b", Self.wrap("**")) == "a «word» b")
        #expect(Self.run("a ‸ b", Self.wrap("**")) == "a **‸** b")
        #expect(Self.run("a **‸** b", Self.wrap("**")) == "a ‸ b")
    }

    @Test func italicAndBoldCombine() {
        #expect(Self.run("**«x»**", Self.wrap("*")) == "***«x»***")
        #expect(Self.run("***«x»***", Self.wrap("*")) == "**«x»**")
        #expect(Self.run("***«x»***", Self.wrap("**")) == "*«x»*")
        #expect(Self.run("*«x»*", Self.wrap("**")) == "***«x»***")
    }

    @Test func strikethroughAndHighlight() {
        #expect(Self.run("«gone»", Self.wrap("~~")) == "~~«gone»~~")
        #expect(Self.run("~~«gone»~~", Self.wrap("~~")) == "«gone»")
        #expect(Self.run("«Слово 👍»", Self.wrap("==")) == "==«Слово 👍»==")
    }

    @Test func links() {
        #expect(Self.run("see «Leaf»", Self.link) == "see [Leaf](‸)")
        #expect(Self.run("«https://example.com»", Self.link) == "[‸](https://example.com)")
        #expect(
            Self.run("«http://[bad»", Self.link) == "[‸](http://[bad)", "a scheme is read as everywhere (LinkScheme)")
        #expect(Self.run("‸", Self.link) == "[](‸)")
    }

    @Test func aPictureGetsItsWidthWritten() {
        let width: (Int) -> Command = { width in
            { EditCommands.pictureWidth(width, inLineAt: 0, text: $0, document: $1, selection: $2) }
        }
        #expect(Self.run("![cat](cat.png)‸", width(300)) == "![cat|300](cat.png)‸")
        #expect(Self.run("![cat|300](c‸at.png)", width(48)) == "![cat|48](c‸at.png)", "in place of the old width")
        #expect(Self.run("![c‸at|300x200](cat.png)", width(120)) == "![c‸at|120](cat.png)")
        #expect(Self.run("no picture‸", width(10)) == nil)
    }

    @Test func aPastedPictureIsWrittenInPlaceOfTheSelection() {
        let picture: (String) -> Command = { name in
            { EditCommands.insertPicture(named: name, at: "attachments/a%20b.png", selection: $2) }
        }
        #expect(Self.run("see «this»", picture("cat")) == "see ![cat](attachments/a%20b.png)‸")
        #expect(Self.run("‸", picture("")) == "![](attachments/a%20b.png)‸")
        #expect(
            Self.run("‸", picture("a[1]\\")) == "![a\\[1\\]\\\\](attachments/a%20b.png)‸",
            "brackets do not end the markup (audit ED-14)")
    }

    // MARK: ⌘⌫

    @Test(
        arguments: [
            ("one\n‸", "one‸"),
            ("one\n‸two", "one‸two"),
            ("one\r\n‸two", "one‸two"),
            ("one\u{2029}‸two", "one‸two"),
            ("one\nt‸wo", nil),
            ("‸one", nil),
            ("one\n«two»", nil),
        ] as [(String, String?)])
    func commandDeleteAtTheLineStartTakesTheLineBreak(before: String, after: String?) {
        #expect(Self.run(before) { EditCommands.deleteToLineStart(document: $1, selection: $2) } == after)
    }

    // MARK: Emptied table rows

    /// Deletes the selection as the text view would, then takes out the row that leaves blank.
    private static let emptyRow: Command = { text, document, selection in
        guard
            let start = EditCommands.tableRowEmptied(
                byReplacing: selection, with: "", text: text, document: document)
        else { return nil }
        let left = text.replacingCharacters(in: selection, with: "")
        guard
            let edit = EditCommands.removeEmptiedTableRow(
                at: start, text: left as NSString, document: MarkdownDocument(left))
        else { return nil }
        // Both edits as one, for the text before them.
        let range = NSRange(location: edit.range.location, length: edit.range.length + selection.length)
        return TextEdit(range: range, replacement: "", selection: edit.selection)
    }

    @Test(
        arguments: [
            ("| a |\n|---|\n| 1 |\n«| 2 |»\n| 3 |", "| a |\n|---|\n| 1 |‸\n| 3 |"),
            ("| a |\r\n|---|\r\n| 1 |\r\n«| 2 |»\r\n| 3 |", "| a |\r\n|---|\r\n| 1 |‸\r\n| 3 |"),
            ("| a |\n|---|\n«| 1 |» \n| 2 |", "| a |\n|---|‸\n| 2 |"),
            ("| a |\n|---|\n| 1 |\n«| 2 |»", nil),
            ("| a |\n|---|\n| «1» |\n| 2 |", nil),
            ("«| a |»\n|---|\n| 1 |", nil),
            ("«one»\ntwo", nil),
        ] as [(String, String?)])
    func aRowLeftBlankInsideATableGoes(before: String, after: String?) {
        #expect(Self.run(before, Self.emptyRow) == after)
    }

    // MARK: Replacing matches

    @Test func replacingAMatch() {
        let digits = FindMatches.Pattern("(\\d)-(\\d)", isRegularExpression: true)
        #expect(
            Self.run("a «1-2» b") { EditCommands.replace($2, with: "$2$1", pattern: digits, text: $0) } == "a 21‸ b")
        let all: Command = { text, _, _ in EditCommands.replaceAll(with: "$2$1", pattern: digits, text: text) }
        #expect(Self.run("1-2, 3-4‸", all) == "‸21, 43")
        #expect(Self.run("nothing‸", all) == nil)
    }

    // MARK: Tasks and reminders

    @Test(
        arguments: [
            ("- [ ] task‸", "- [x] task‸"),
            ("- [X] t«as»k", "- [ ] t«as»k"),
            ("> 1. [x] quoted‸", "> 1. [ ] quoted‸"),
            ("- item‸", nil),
        ] as [(String, String?)])
    func aTaskIsTickedAndUnticked(before: String, after: String?) {
        #expect(Self.run(before) { EditCommands.toggleTask(inLineAt: 0, document: $1, selection: $2) } == after)
    }

    static func remind(_ time: ReminderTime?) -> Command {
        { EditCommands.remind(time, text: $0, document: $1, selection: $2) }
    }

    @Test func remindMeWritesReplacesAndRemoves() {
        let time = ReminderTime(year: 2026, month: 10, day: 16, hour: 15, minute: 0)
        let later = ReminderTime(year: 2026, month: 10, day: 17, hour: 9, minute: 0)
        #expect(Self.run("- [ ] Call Anna‸", Self.remind(time)) == "- [ ] Call Anna‸ (@2026-10-16 15:00)")
        #expect(Self.run("- [ ] Call Anna  ‸", Self.remind(time)) == "- [ ] Call Anna‸ (@2026-10-16 15:00)")
        #expect(
            Self.run("- [ ] Ca‸ll (@2026-10-16 15:00)", Self.remind(later)) == "- [ ] Ca‸ll (@2026-10-17 09:00)")
        #expect(Self.run("- [ ] Call (@2026-10-16 15:00)‸", Self.remind(nil)) == "- [ ] Call‸")
        #expect(
            Self.run("> - [ ] Quoted‸", Self.remind(time)) == "> - [ ] Quoted‸ (@2026-10-16 15:00)",
            "review focus: a quoted item")
        // A new time takes the old one's place, so a second reminder written on the line stays second (review).
        #expect(
            Self.run("- [ ] Call (@2026-10-16 15:00) and (@2026-10-20)‸", Self.remind(later))
                == "- [ ] Call (@2026-10-17 09:00) and (@2026-10-20)‸")
        #expect(Self.run("- [x] Done‸", Self.remind(time)) == nil)
        #expect(Self.run("Plain‸", Self.remind(time)) == nil)
    }
}
