// SPDX-License-Identifier: PolyForm-Noncommercial-1.0.0
// Copyright (c) 2026 <OWNER>

import Foundation
import Testing

@testable import LeafCore

@Suite struct NoteTextTests {
    @Test(arguments: [
        "",
        "Just a body",
        "---\nid: 1\n---\n# Title\nbody",
        "---\r\nid: 1\r\ntags:\r\n  - a\r\n---\r\nCRLF body\r\n",
        "\u{FEFF}---\nid: 1\n---\nBOM",
        "---\nid: 1\n---",
        "---\nnot closed\nbody",
        "---\n---\nempty frontmatter",
        "---\nid: 1\n---\n👨‍👩‍👧 Семья 🇺🇦 é\u{301}\n",
        "no trailing newline 🍃",
    ])
    func parsingRoundTripsExactly(_ text: String) {
        #expect(NoteText(parsing: text).text == text)
        #expect(Data(NoteText(parsing: text).text.utf8) == Data(text.utf8))
    }

    @Test func splitsFrontmatterFromBody() {
        let text = NoteText(parsing: "---\nid: abc\ncreated: 2026-09-16T21:14:05Z\n---\n# Hello\n")
        #expect(text.frontmatter == "---\nid: abc\ncreated: 2026-09-16T21:14:05Z\n---\n")
        #expect(text.body == "# Hello\n")
        #expect(text["id"] == "abc")
        #expect(text["created"] == "2026-09-16T21:14:05Z")
        #expect(text["missing"] == nil)
    }

    @Test func blankNotes() {
        let own: Set<String> = ["id", "created"]
        #expect(NoteText(parsing: "").isBlank(allowingKeys: own))
        #expect(NoteText(parsing: "---\nid: 1\ncreated: x\n---\n \n\t").isBlank(allowingKeys: own))
        #expect(!NoteText(parsing: "---\nid: 1\n---\nx").isBlank(allowingKeys: own))
        #expect(!NoteText(parsing: "---\nid: 1\ntags: work\n---\n").isBlank(allowingKeys: own), "foreign metadata")
        #expect(!NoteText(parsing: "---\nid: 1\n  - nested\n---\n").isBlank(allowingKeys: own))
    }

    @Test func unclosedFenceIsBody() {
        let text = NoteText(parsing: "---\nid: 1\nno closing fence")
        #expect(text.frontmatter.isEmpty)
        #expect(text["id"] == nil)
    }

    @Test func readsQuotedValuesAndIgnoresNestedLines() {
        let text = NoteText(parsing: "---\ntitle: \"Quoted: value\"\nlist:\n  id: nested\n# id: comment\n---\n")
        #expect(text["title"] == "Quoted: value")
        #expect(text["id"] == nil)
    }

    @Test func settingValuesKeepsEverythingElseVerbatim() {
        let original = "---\ntags:\n  - one # keep me\nid: old\naliases: [a, b]\n---\nBody stays\n"
        var text = NoteText(parsing: original)
        text["id"] = "new"
        text["pinned"] = "true"
        #expect(text.text == "---\ntags:\n  - one # keep me\nid: new\naliases: [a, b]\npinned: true\n---\nBody stays\n")
        text["pinned"] = nil
        text["id"] = "old"
        #expect(text.text == original)
    }

    @Test func settingKeepsCRLF() {
        var text = NoteText(parsing: "---\r\nid: 1\r\n---\r\nbody\r\n")
        text["color"] = "yellow"
        #expect(text.text == "---\r\nid: 1\r\ncolor: yellow\r\n---\r\nbody\r\n")
    }

    @Test func settingCreatesFrontmatterForPlainText() {
        var text = NoteText(parsing: "# Plain\n")
        text["id"] = "x"
        #expect(text.text == "---\nid: x\n---\n# Plain\n")
        #expect(text.body == "# Plain\n")
    }

    @Test func bodyAfterFenceWithoutNewlineStartsOnNewLine() {
        var text = NoteText(parsing: "---\nid: 1\n---")
        text.body = "typed"
        #expect(text.text == "---\nid: 1\n---\ntyped")
        #expect(NoteText(parsing: text.text).body == "typed")
    }
}
