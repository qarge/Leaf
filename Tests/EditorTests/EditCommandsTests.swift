// SPDX-License-Identifier: PolyForm-Noncommercial-1.0.0
// Copyright (c) 2026 qarge

import Foundation
import MarkdownEngine
import Testing

@testable import Editor

/// Commands written as before → after, where `‸` is the caret and `«…»` the selection.
@Suite struct EditCommandsTests {
    typealias Command = (NSString, MarkdownDocument, NSRange) -> TextEdit?

    private static let newline: Command = { EditCommands.newline(text: $0, document: $1, selection: $2) }
    private static let indent: Command = { EditCommands.indent(text: $0, document: $1, selection: $2, outdents: false) }
    private static let outdent: Command = { EditCommands.indent(text: $0, document: $1, selection: $2, outdents: true) }
    private static let link: Command = { text, _, selection in EditCommands.insertLink(text: text, selection: selection)
    }
    private static let deleteToLineStart: Command = { EditCommands.deleteToLineStart(document: $1, selection: $2) }
    /// Deletes the selection as the text view would, then takes out the row that leaves blank.
    private static let emptyRow: Command = { text, document, selection in
        guard
            let start = EditCommands.emptiedTableRowQuery(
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
    private static let toggleTask: Command = {
        EditCommands.toggleTask(inLineAt: 0, document: $1, selection: $2)
    }

    // MARK: Running a command

    /// The text after `command`, marked like `input`; nil when the command does not handle the key there.
    static func run(_ input: String, _ command: Command) -> String? {
        let before = MarkedText(input)
        let text = before.text as NSString
        guard let edit = command(text, MarkdownDocument(before.text), before.selection) else { return nil }
        return MarkedText.marking(
            edit.selection, in: text.replacingCharacters(in: edit.range, with: edit.replacement))
    }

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
        ("```\n> code‸", "```\n> code\n‸"),
        ("> - ```sh‸", "> - ```sh\n> ‸"),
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

    private static func wrap(_ marker: String) -> Command {
        { EditCommands.toggleWrap(marker, text: $0, document: $1, selection: $2) }
    }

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

    @Test func strikethroughAndHighlightWrapTheSelection() {
        #expect(Self.run("«gone»", Self.wrap("~~")) == "~~«gone»~~")
        #expect(Self.run("~~«gone»~~", Self.wrap("~~")) == "«gone»")
        #expect(Self.run("«Слово 👍»", Self.wrap("==")) == "==«Слово 👍»==")
    }

    /// Marks of another style, or of two different spans, are not the selection's own: it gets marks around them.
    @Test(arguments: [
        ("«**Title**»", "*", "*«**Title**»*"),
        ("«***Title***»", "*", "«**Title**»"),
        ("«***Title***»", "**", "«*Title*»"),
        ("«**Name** and **Value**»", "**", "**«**Name** and **Value**»**"),
        ("**«Name** and **Value»**", "**", "****«Name** and **Value»****"),
        ("«*a* b *c*»", "*", "*«*a* b *c*»*"),
        ("«*a* b»", "**", "**«*a* b»**"),
        ("«**`code`**»", "**", "«`code`»"),
        ("«`code`»", "*", "*«`code`»*"),
        ("~~«==both==»~~", "==", "~~«both»~~"),
        ("«~~==both==~~»", "==", "==«~~==both==~~»=="),
        ("**«word**»", "**", "«word»"),
        ("**« spaced »**", "**", "« spaced »"),
        ("**«one\ntwo»**", "**", "«one\ntwo»"),
        ("«**one\ntwo**»", "**", "«one\ntwo»"),
        ("«**one**\n**two**»", "**", "**«**one**\n**two**»**"),
    ])
    func onlyMarksAroundTheWholeSelectionAreTakenAway(before: String, marker: String, after: String) {
        #expect(Self.run(before, Self.wrap(marker)) == after)
    }

    @Test(
        arguments: ["*", "**", "~~", "=="],
        [
            "«word»", "a ‸ b", "«**Title**»", "«*Title*»", "«***Title***»", "«**Name** and **Value**»",
            "**«Name** and **Value»**", "«*a* b *c*»", "«*a* b»", "«`code`»", "«[a](b.md) c»", "« spaced »",
            "«one\ntwo»",
            "«**one**\n**two**»", "- «item»", "[link](«address»)",
        ])
    func wrappingTwiceGivesTheTextBack(marker: String, text: String) throws {
        let once = try #require(Self.run(text, Self.wrap(marker)))
        guard once.count > text.count else { return }  // the first press took marks away
        #expect(Self.run(once, Self.wrap(marker)) == text, "\(once)")
    }

    /// Only two tildes or equals signs are a mark: next to more of them the highlight would be lost, not made.
    @Test(arguments: [("«==a== b»", "=="), ("«~~a~~ b ~~c~~»", "~~"), ("a =«b»", "==")])
    func aMarkThatWouldRunIntoAnotherIsNotWritten(text: String, marker: String) {
        #expect(Self.run(text, Self.wrap(marker)) == nil)
    }

    @Test func aLinkIsWrittenAroundTheSelection() {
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

    /// Brackets in its name included (audit ED-14).
    @Test func aPastedPictureIsWrittenInPlaceOfTheSelection() {
        let picture: (String) -> Command = { name in
            { EditCommands.insertPicture(named: name, at: "attachments/a%20b.png", selection: $2) }
        }
        #expect(Self.run("see «this»", picture("cat")) == "see ![cat](attachments/a%20b.png)‸")
        #expect(Self.run("‸", picture("")) == "![](attachments/a%20b.png)‸")
        #expect(
            Self.run("‸", picture("a[1]\\")) == "![a\\[1\\]\\\\](attachments/a%20b.png)‸",
            "brackets do not end the markup")
    }

    // MARK: ⌘⌫

    @Test(arguments: [
        ("one\n‸", "one‸"),
        ("one\n‸two", "one‸two"),
        ("one\r\n‸two", "one‸two"),
        ("one\u{2029}‸two", "one‸two"),
    ])
    func commandDeleteAtTheLineStartTakesTheLineBreak(before: String, after: String) {
        #expect(Self.run(before, Self.deleteToLineStart) == after)
    }

    @Test(arguments: ["one\nt‸wo", "‸one", "one\n«two»"])
    func commandDeleteElsewhereFallsBackToTheDefault(before: String) {
        #expect(Self.run(before, Self.deleteToLineStart) == nil)
    }

    // MARK: Emptied table rows

    @Test(arguments: [
        ("| a |\n|---|\n| 1 |\n«| 2 |»\n| 3 |", "| a |\n|---|\n| 1 |‸\n| 3 |"),
        ("| a |\r\n|---|\r\n| 1 |\r\n«| 2 |»\r\n| 3 |", "| a |\r\n|---|\r\n| 1 |‸\r\n| 3 |"),
        ("| a |\n|---|\n«| 1 |» \n| 2 |", "| a |\n|---|‸\n| 2 |"),
    ])
    func aRowLeftBlankInsideATableGoes(before: String, after: String) {
        #expect(Self.run(before, Self.emptyRow) == after)
    }

    @Test(arguments: [
        "| a |\n|---|\n| 1 |\n«| 2 |»", "| a |\n|---|\n| «1» |\n| 2 |", "«| a |»\n|---|\n| 1 |", "«one»\ntwo",
    ])
    func anyOtherLineLeftBlankStays(before: String) {
        #expect(Self.run(before, Self.emptyRow) == nil)
    }

    // MARK: Replacing matches

    @Test func aReplacementIsFilledWithTheMatchsGroups() {
        let digits = FindMatches.Pattern("(\\d)-(\\d)", isRegularExpression: true)
        #expect(
            Self.run("a «1-2» b") { EditCommands.replace($2, with: "$2$1", pattern: digits, text: $0) } == "a 21‸ b")
        let all: Command = { text, _, _ in EditCommands.replaceAll(with: "$2$1", pattern: digits, text: text) }
        #expect(Self.run("1-2, 3-4‸", all) == "‸21, 43")
        #expect(Self.run("nothing‸", all) == nil)
    }

    // MARK: Tasks and reminders

    @Test(arguments: [
        ("- [ ] task‸", "- [x] task‸"),
        ("- [X] t«as»k", "- [ ] t«as»k"),
        ("> 1. [x] quoted‸", "> 1. [ ] quoted‸"),
    ])
    func aTaskIsTickedAndUnticked(before: String, after: String) {
        #expect(Self.run(before, Self.toggleTask) == after)
    }

    @Test func aPlainItemHasNothingToTick() {
        #expect(Self.run("- item‸", Self.toggleTask) == nil)
    }

    private static func remind(_ time: ReminderTime?) -> Command {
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
            "a quoted item")
        // A new time takes the old one's place, so a second reminder written on the line stays second.
        #expect(
            Self.run("- [ ] Call (@2026-10-16 15:00) and (@2026-10-20)‸", Self.remind(later))
                == "- [ ] Call (@2026-10-17 09:00) and (@2026-10-20)‸")
        #expect(Self.run("- [x] Done‸", Self.remind(time)) == nil)
        #expect(Self.run("Plain‸", Self.remind(time)) == nil)
    }
}
