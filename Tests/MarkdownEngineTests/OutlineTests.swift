// SPDX-License-Identifier: PolyForm-Noncommercial-1.0.0
// Copyright (c) 2026 qarge

import Foundation
import Testing

@testable import MarkdownEngine

@Suite struct OutlineTests {
    @Test func headingsComeInOrderWithCleanTitles() {
        let document = MarkdownDocument(
            "# Plan\ntext\n## **Step** one ##\n```\n# not a heading\n```\n### Привет `code`\n")
        #expect(document.headings.map(\.level) == [1, 2, 3])
        #expect(document.headings.map(\.title) == ["Plan", "Step one", "Привет code"])
        #expect(document.headings.map(\.location) == [0, 12, 55])
    }

    /// A title is what the note shows: its markup is left out, and characters that only look like markup stay.
    @Test(arguments: [
        ("# Learning C#", "Learning C#"), ("## E=mc²", "E=mc²"), ("# ~/.zshrc", "~/.zshrc"), ("# 2 * 3", "2 * 3"),
        ("## [Guide](https://x.com) ##", "Guide"), ("> # ==New== ~~old~~ `a*b`", "New old a*b"),
        ("# See [[Trip ideas]] \\*now\\*", "See Trip ideas *now*"), ("#", "…"), ("# ##", "…"),
    ])
    func aTitleIsWhatTheNoteShows(markdown: String, title: String) {
        #expect(MarkdownDocument(markdown).headings.map(\.title) == [title])
    }

    @Test func aTextWithoutHeadingsHasNone() {
        #expect(MarkdownDocument("just text\n- a list").headings.isEmpty)
    }

    @Test func statsCountWordsNotMarkup() {
        let stats = TextStats("# Hello, world!\n- **bold** item 👋🏽\n\nПривет мир")
        #expect(stats.words == 6)
        #expect(stats.characters == 42, "the emoji with its skin tone counts once, line breaks do not")
        #expect(stats.readingMinutes == 1)
        #expect(TextStats("").readingMinutes == 0)
        #expect(TextStats(String(repeating: "word ", count: 660)).readingMinutes == 3)
    }
}
