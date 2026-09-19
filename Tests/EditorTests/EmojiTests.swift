// SPDX-License-Identifier: PolyForm-Noncommercial-1.0.0
// Copyright (c) 2026 <OWNER>

import AppKit
import MarkdownEngine
import Testing

@testable import Editor

@MainActor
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

    static let query: EditCommandsTests.Command = { text, document, selection in
        guard let found = EditCommands.shortcodeQuery(text: text, document: document, caret: selection.location) else {
            return nil
        }
        return TextEdit(range: found.range, replacement: "<\(found.query)>", selection: NSRange(location: 0, length: 0))
    }
    static let completed: EditCommandsTests.Command = {
        EditCommands.completedShortcode(text: $0, document: $1, caret: $2.location)
    }

    @Test(
        arguments: [
            ("I :hea‸", "‸I <hea>"),
            (":+1‸", nil),
            ("(:smi‸", "‸(<smi>"),
            ("> :smi‸", "‸> <smi>"),
            ("- :ok‸", "‸- <ok>"),
        ] as [(String, String?)])
    func shortcodeQueries(before: String, after: String?) {
        #expect(EditCommandsTests.run(before, Self.query) == after)
    }

    @Test(arguments: ["10:30‸", "a:hea‸", ":h‸", "`x :hea‸`", "```\n:hea‸\n```", "http://ex‸", ":hea rt‸", "no colon‸"])
    func noShortcodeQuery(before: String) {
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
        let (editor, window) = Self.makeEditor()
        defer { window.close() }
        var cancelled = false
        editor.onCancel = { cancelled = true }
        editor.load("")
        for character in "Love :hea" {
            editor.textView.insertText(String(character), replacementRange: editor.textView.selectedRange())
        }
        #expect(editor.emojiSuggestions.first?.shortcode == "heart")

        editor.textView.doCommand(by: #selector(NSResponder.moveDown(_:)))
        editor.textView.doCommand(by: #selector(NSResponder.moveUp(_:)))
        editor.textView.doCommand(by: #selector(NSResponder.insertNewline(_:)))
        #expect(editor.text == "Love ❤️")
        #expect(editor.emojiSuggestions.isEmpty)

        editor.textView.insertText(" :smi", replacementRange: editor.textView.selectedRange())
        #expect(!editor.emojiSuggestions.isEmpty)
        editor.textView.doCommand(by: #selector(NSResponder.cancelOperation(_:)))
        #expect(editor.emojiSuggestions.isEmpty, "Esc closes the suggestions")
        #expect(!cancelled, "…and does not hide the sheet")
        #expect(editor.text == "Love ❤️ :smi")
    }

    @Test func shortcodesCanBeTurnedOff() {
        let (editor, window) = Self.makeEditor()
        defer { window.close() }
        editor.emojiShortcodes = false
        editor.load("")
        for character in "ok :tada:" {
            editor.textView.insertText(String(character), replacementRange: editor.textView.selectedRange())
        }
        #expect(editor.emojiSuggestions.isEmpty)
        #expect(editor.text == "ok :tada:", "nothing is replaced")
    }

    @Test func typingTheClosingColonReplacesAndUndoRestores() {
        let (editor, window) = Self.makeEditor()
        defer { window.close() }
        editor.load("")
        for character in "ok :tada" {
            editor.textView.insertText(String(character), replacementRange: editor.textView.selectedRange())
        }
        RunLoop.current.run(until: Date())
        editor.textView.insertText(":", replacementRange: editor.textView.selectedRange())
        #expect(editor.text == "ok 🎉")
        #expect(editor.document.string == editor.text)
        editor.textView.undoManager?.undo()
        #expect(editor.text == "ok :tada:", "undo brings the shortcode back")
    }

    static func makeEditor() -> (MarkdownEditor, NSWindow) {
        _ = NSApplication.shared
        let editor = MarkdownEditor()
        let window = NSWindow(
            contentRect: NSRect(x: 100, y: 100, width: 500, height: 400), styleMask: [.titled], backing: .buffered,
            defer: false)
        window.isReleasedWhenClosed = false
        window.contentView = editor.scrollView
        return (editor, window)
    }
}
