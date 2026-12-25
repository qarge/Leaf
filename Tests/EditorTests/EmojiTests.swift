// SPDX-License-Identifier: PolyForm-Noncommercial-1.0.0
// Copyright (c) 2026 qarge

import AppKit
import MarkdownEngine
import Testing

@testable import Editor

@Suite struct EmojiTests {
    // MARK: Data

    @Test func shortcodesResolve() {
        #expect(EmojiShortcodes.emoji(for: "heart") == "❤️")
        #expect(EmojiShortcodes.emoji(for: "HEART") == "❤️")
        #expect(EmojiShortcodes.emoji(for: "+1") == "👍")
        #expect(EmojiShortcodes.emoji(for: "thumbsup") == "👍")
        #expect(EmojiShortcodes.emoji(for: "family_man_woman_girl") == "👨‍👩‍👧")
        #expect(EmojiShortcodes.emoji(for: "ukraine") == "🇺🇦")
        #expect(EmojiShortcodes.emoji(for: "not_an_emoji") == nil)
    }

    @Test func suggestionsPreferShortPrefixMatches() {
        let heart = EmojiShortcodes.suggestions(for: "hea")
        #expect(heart.first == .init(emoji: "❤️", shortcode: "heart"))
        #expect(heart.count <= 8)
        #expect(Set(heart.map(\.emoji)).count == heart.count, "one entry per emoji")
        #expect(EmojiShortcodes.suggestions(for: "joy").contains { $0.emoji == "😂" })
        #expect(EmojiShortcodes.suggestions(for: "haha").contains { $0.emoji == "😃" }, "tags match too")
        #expect(EmojiShortcodes.suggestions(for: "zzzzqq").isEmpty)
    }

    // MARK: Commands

    private static let query: EditCommandsTests.Command = { text, document, selection in
        guard let found = EditCommands.shortcodeQuery(text: text, document: document, caret: selection.location) else {
            return nil
        }
        return TextEdit(range: found.range, replacement: "<\(found.query)>", selection: NSRange(location: 0, length: 0))
    }
    private static let completed: EditCommandsTests.Command = {
        EditCommands.completedShortcode(text: $0, document: $1, caret: $2.location)
    }

    @Test(arguments: [
        ("I :hea‸", "‸I <hea>"),
        ("(:smi‸", "‸(<smi>"),
        ("> :smi‸", "‸> <smi>"),
        ("- :ok‸", "‸- <ok>"),
    ])
    func aShortcodeBeingTypedIsFound(before: String, after: String) {
        #expect(EditCommandsTests.run(before, Self.query) == after)
    }

    @Test(arguments: [
        "10:30‸", "a:hea‸", ":h‸", ":+1‸", "`x :hea‸`", "```\n:hea‸\n```", "http://ex‸", ":hea rt‸", "no colon‸",
    ])
    func anyOtherColonIsText(before: String) {
        #expect(EditCommandsTests.run(before, Self.query) == nil)
    }

    @Test func completedShortcodesBecomeEmoji() {
        #expect(EditCommandsTests.run("I :heart:‸ it", Self.completed) == "I ❤️‸ it")
        #expect(EditCommandsTests.run(":+1:‸", Self.completed) == "👍‸")
        #expect(EditCommandsTests.run("- [ ] :family_man_woman_girl:‸", Self.completed) == "- [ ] 👨‍👩‍👧‸")
        #expect(EditCommandsTests.run(":nope:‸", Self.completed) == nil)
        #expect(EditCommandsTests.run("time 10:30:‸", Self.completed) == nil)
        #expect(EditCommandsTests.run("`:heart:‸`", Self.completed) == nil)
    }

    // MARK: Through the text view

    @Test func typingOffersSuggestionsAndReturnAccepts() {
        let (editor, window) = makeEditor()
        defer { window.close() }
        var isCancelled = false
        editor.onCancel = { isCancelled = true }
        editor.load("")
        editor.type("Love :hea")
        #expect(editor.suggestions.first?.label.hasSuffix(":heart:") == true)

        editor.textView.doCommand(by: #selector(NSResponder.moveDown(_:)))
        editor.textView.doCommand(by: #selector(NSResponder.moveUp(_:)))
        editor.textView.doCommand(by: #selector(NSResponder.insertNewline(_:)))
        #expect(editor.text == "Love ❤️")
        #expect(editor.suggestions.isEmpty)

        editor.textView.insertText(" :smi", replacementRange: editor.textView.selectedRange())
        #expect(!editor.suggestions.isEmpty)
        editor.textView.doCommand(by: #selector(NSResponder.cancelOperation(_:)))
        #expect(editor.suggestions.isEmpty, "Esc closes the suggestions")
        #expect(!isCancelled, "…and does not hide the sheet")
        #expect(editor.text == "Love ❤️ :smi")
    }

    @Test func shortcodesCanBeTurnedOff() {
        let (editor, window) = makeEditor()
        defer { window.close() }
        editor.completesShortcodes = false
        editor.load("")
        editor.type("ok :tada:")
        #expect(editor.suggestions.isEmpty)
        #expect(editor.text == "ok :tada:", "nothing is replaced")
    }

    @Test func typingTheClosingColonReplacesAndUndoRestores() {
        let (editor, window) = makeEditor()
        defer { window.close() }
        editor.load("")
        editor.type("ok :tada")
        endUndoGroup()
        editor.type(":")
        #expect(editor.text == "ok 🎉")
        #expect(editor.document.string == editor.text)
        editor.textView.undoManager?.undo()
        #expect(editor.text == "ok :tada:", "undo brings the shortcode back")
    }
}
