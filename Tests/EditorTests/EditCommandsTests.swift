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
    static let indent: Command = { EditCommands.indent(text: $0, document: $1, selection: $2, outdent: false) }
    static let outdent: Command = { EditCommands.indent(text: $0, document: $1, selection: $2, outdent: true) }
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
            { EditCommands.imageWidth(width, inLineAt: 0, text: $0, document: $1, selection: $2) }
        }
        #expect(Self.run("![cat](cat.png)‸", width(300)) == "![cat|300](cat.png)‸")
        #expect(Self.run("![cat|300](c‸at.png)", width(48)) == "![cat|48](c‸at.png)", "in place of the old width")
        #expect(Self.run("![c‸at|300x200](cat.png)", width(120)) == "![c‸at|120](cat.png)")
        #expect(Self.run("no picture‸", width(10)) == nil)
    }

    // MARK: Reminders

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
