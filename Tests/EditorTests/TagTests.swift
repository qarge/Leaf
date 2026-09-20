// SPDX-License-Identifier: PolyForm-Noncommercial-1.0.0
// Copyright (c) 2026 <OWNER>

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
