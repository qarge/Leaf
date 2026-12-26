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
