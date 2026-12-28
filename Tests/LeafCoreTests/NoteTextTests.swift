// SPDX-License-Identifier: PolyForm-Noncommercial-1.0.0
// Copyright (c) 2026 qarge

import Foundation
import Testing

@testable import LeafCore

@Suite struct NoteTextTests {
    // MARK: The text comes back as it was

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
        "\u{FEFF}",
        "\u{FEFF}No frontmatter\nbody\n",
        "\u{FEFF}---\nnot closed",
    ])
    func parsingRoundTripsExactly(text: String) {
        #expect(NoteText(parsing: text).text == text)
        #expect(Data(NoteText(parsing: text).text.utf8) == Data(text.utf8))
    }

    // MARK: What counts as frontmatter (audit DS-9)

    /// Fences around lines that are not `key: value` pairs are Markdown rules around text, not frontmatter.
    @Test(arguments: [
        "---\nIntro para\n---\nRest",
        "---\nA thought, with a colon: here\n---\n",
        "---\nhttps://example.com\n---\n",
        "---\n\nJust text\n\n---\nmore",
        "---\r\nIntro para\r\n---\r\nRest\r\n",
        "---\n#️⃣ Channels\n---\n",  // an emoji, not a comment
    ])
    func textBetweenRulesIsBody(file: String) {
        let text = NoteText(parsing: file)
        #expect(text.frontmatter.isEmpty, "\(file.debugDescription) is text")
        #expect(text.body == file)
        #expect(Data(text.text.utf8) == Data(file.utf8))
    }

    /// One rule reads a key everywhere, YAML's: a quoted key is its name, a `#` line is a comment, and `pinned:true` is
    /// text, so its block is no frontmatter and pins nothing. The sealing, the subscript and the blank check all read
    /// keys so.
    @Test func aKeyIsReadByOneRule() {
        let text = NoteText(parsing: "---\n\"color\": teal\n#pinned: true\n---\nbody")
        #expect(text["color"] == "teal")
        #expect(text["pinned"] == nil && text["#pinned"] == nil)
        #expect(NoteText.keyName(of: "#pinned: true") == nil, "a comment")
        #expect(NoteText(parsing: "---\npinned:true\n---\nbody")["pinned"] == nil)
        #expect(NoteText(parsing: "---\r\npinned: true\r\n---\r\nbody")["pinned"] == "true")
    }

    @Test func aNoteStartingWithARuleKeepsItAndGetsItsOwnFrontmatterAbove() {
        var text = NoteText(parsing: "---\nIntro para\n---\nRest")
        text["id"] = "x"
        #expect(text.text == "---\nid: x\n---\n---\nIntro para\n---\nRest", "the user's rules stay text")
        #expect(NoteText(parsing: text.text).body == "---\nIntro para\n---\nRest")
    }

    @Test(arguments: [
        "---\nid: 1\n---\nbody",
        "---\ntitle: \"Quoted: value\"\ntags:\n  - a\n  - b\n# a comment\n\naliases: [x, y]\n---\nbody",
        "---\ntags:\n- flush with the key\n---\n",
        "---\n\"quoted key\": 1\n'other': 2\n---\n",
        "---\ndescription: |\n  line one\n  line two\nempty:\n---\nbody",
        "---\r\nid: 1\r\ntags:\r\n  - a\r\n---\r\nCRLF body\r\n",
        "\u{FEFF}---\nid: 1\n---\nBOM",
        "---\n---\nempty frontmatter",
    ])
    func keyValueBlocksAreFrontmatterKeptByteForByte(file: String) {
        let text = NoteText(parsing: file)
        #expect(!text.frontmatter.isEmpty, "\(file.debugDescription) is frontmatter")
        #expect(Data(text.text.utf8) == Data(file.utf8))
    }

    @Test func anUnclosedFenceIsText() {
        let file = "---\nid: 1\nno closing fence"
        #expect(NoteText(parsing: file).frontmatter.isEmpty)
        #expect(NoteText(parsing: file).body == file)
    }

    @Test func frontmatterIsSplitFromTheBody() {
        let text = NoteText(parsing: "---\nid: abc\ncreated: 2026-09-16T21:14:05Z\n---\n# Hello\n")
        #expect(text.frontmatter == "---\nid: abc\ncreated: 2026-09-16T21:14:05Z\n---\n")
        #expect(text.body == "# Hello\n")
        #expect(text["id"] == "abc")
        #expect(text["created"] == "2026-09-16T21:14:05Z")
        #expect(text["missing"] == nil)
    }

    @Test func aNoteWithOnlyLeafsOwnKeysIsBlank() {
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

    // MARK: Reading and setting values

    @Test func quotedValuesAreReadAndNestedLinesIgnored() {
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

    /// The BOM is the file's, not the text's: Leaf's block goes after it, and the body never holds it.
    @Test func aBOMStaysAtTheStartOfAPlainText() {
        var text = NoteText(parsing: "\u{FEFF}# Plain\r\n")
        #expect(text.body == "# Plain\r\n")
        #expect(text["id"] == nil)
        text["id"] = "x"
        #expect(text.text == "\u{FEFF}---\nid: x\n---\n# Plain\r\n")
        #expect(NoteText(parsing: text.text) == text)
        text.body = "# Other"
        #expect(text.text == "\u{FEFF}---\nid: x\n---\n# Other")
    }

    @Test func bodyAfterFenceWithoutNewlineStartsOnNewLine() {
        var text = NoteText(parsing: "---\nid: 1\n---")
        text.body = "typed"
        #expect(text.text == "---\nid: 1\n---\ntyped")
        #expect(NoteText(parsing: text.text).body == "typed")
    }

    /// A version 3 note with no plain links carries `plain-links:` with nothing after it: it is
    /// frontmatter, it reads as empty, it round-trips, and it is written with no space after the colon.
    @Test func anEmptyValueIsFrontmatterAndRoundTrips() {
        let file = "---\nid: 1\nplain-links:\n---\nbody"
        let text = NoteText(parsing: file)
        #expect(text.frontmatter == "---\nid: 1\nplain-links:\n---\n")
        #expect(text["plain-links"] == "")
        #expect(text.text == file)

        var set = NoteText(parsing: "---\nid: 1\n---\nbody")
        set["plain-links"] = ""
        #expect(set.text == file)
        var fresh = NoteText(body: "body")
        fresh["plain-links"] = ""
        #expect(fresh.text == "---\nplain-links:\n---\nbody")
    }
}
