// SPDX-License-Identifier: PolyForm-Noncommercial-1.0.0
// Copyright (c) 2026 qarge

import Foundation
import Testing

@testable import MarkdownEngine

@Suite struct IncrementalTests {
    /// Everything observable about a document, for comparing an incremental parse with a fresh one.
    private static func snapshot(_ document: MarkdownDocument) -> [String] {
        (0..<document.lineCount).map { index in
            let line = document.line(at: index)
            return "\(line.range) +\(line.separatorLength) \(line.info) \(document.spans(inLineAt: index))"
        }
    }

    @Test(arguments: ["", "a", "a\n", "a\nb", "a\r\nb\rc\u{2029}d\n", "\n\n", "\r\n", "x\u{2028}y"])
    func linesMatchTextKitParagraphs(text: String) {
        let document = MarkdownDocument(text)
        let nsString = text as NSString
        var expected: [NSRange] = []
        nsString.enumerateSubstrings(
            in: NSRange(location: 0, length: nsString.length), options: [.byParagraphs, .substringNotRequired]
        ) {
            _, range, _, _ in expected.append(range)
        }
        let endsWithBreak = expected.last.map { NSMaxRange($0) < nsString.length } ?? true
        if endsWithBreak || nsString.length == 0 { expected.append(NSRange(location: nsString.length, length: 0)) }
        #expect((0..<document.lineCount).map { document.line(at: $0).range } == expected)
        #expect(document.lineIndex(containing: nsString.length) == document.lineCount - 1)
    }

    @Test func openingAFenceReparsesTheRestAndClosingItStops() {
        let body = (0..<50).map { "line \($0) with **bold**" }.joined(separator: "\n")
        let document = MarkdownDocument("intro\n" + body + "\n```\ncode\n```\ntail")
        let changed = document.replaceCharacters(in: NSRange(location: 6, length: 0), with: "```\n")
        #expect(changed.count >= 50)
        #expect(document.line(at: 1).info.block == .fence(language: nil, isOpening: true))
        #expect(document.line(at: 30).info.block == .code(language: nil))

        let typing = document.replaceCharacters(
            in: NSRange(location: document.line(at: 30).range.location, length: 0), with: "x")
        #expect(typing.count <= 3, "typing inside an open fence only touches nearby lines")
        #expect(Self.snapshot(document) == Self.snapshot(MarkdownDocument(document.string)))
    }

    @Test func insertingBetweenCarriageReturnAndLineFeedSplitsTheBreak() {
        let document = MarkdownDocument("a\r\nb")
        document.replaceCharacters(in: NSRange(location: 2, length: 0), with: "# x")
        #expect(document.string == "a\r# x\nb")
        #expect(Self.snapshot(document) == Self.snapshot(MarkdownDocument("a\r# x\nb")))
        #expect(document.line(at: 1).info.block == .heading(level: 1))
    }

    @Test func deletingEverythingLeavesOneEmptyLine() {
        let document = MarkdownDocument("# a\n- b\n```\nc")
        document.replaceCharacters(in: NSRange(location: 0, length: document.length), with: "")
        #expect(document.lineCount == 1)
        #expect(document.line(at: 0).info.block == .blank)
    }

    /// The core guarantee: after any sequence of edits, the incremental parse equals parsing the text from scratch.
    @Test(arguments: 1...32)
    func randomEditsMatchAFreshParse(seed: UInt64) {
        var random = SeededGenerator(state: seed)
        let pieces = [
            "\n", "\r\n", "\r", "\u{2029}", "```", "~~~", "```swift\n", "> ", "> [!note] ", "- ", "- [ ] ", "1. ", "# ",
            "---",
            "**", "*", "_", "~~", "==", "`", "[", "](u)", "![", "<", ">", "https://example.com ", "\\", " ", "  ", "\t",
            "word", "Слово", "👨‍👩‍👧", "🇺🇦", "x", "/*", "*/", "\"\"\"", "// c", "\"", "```py\n", "```json\n", "let ",
            "`", "#if", "--", "| a | b |", "|---|---|", "| 1 | 2 |", "|", ":--", "--:", " | ",
            "(@2026-10-16 15:00)", "(@",
        ]
        var text = (0..<30).map { _ in pieces[Int.random(in: pieces.indices, using: &random)] }.joined()
        let document = MarkdownDocument(text)
        for step in 0..<500 {
            let nsString = text as NSString
            let location = Int.random(in: 0...nsString.length, using: &random)
            let longest = min(6, nsString.length - location)
            let length = Int.random(in: 0...longest, using: &random)
            let replacement = (0..<Int.random(in: 0...3, using: &random)).map { _ in
                pieces[Int.random(in: pieces.indices, using: &random)]
            }
            .joined()
            // Never split a surrogate pair: TextKit does not either.
            let range = nsString.rangeOfComposedCharacterSequences(for: NSRange(location: location, length: length))
            let before = text
            text = nsString.replacingCharacters(in: range, with: replacement)
            document.replaceCharacters(in: range, with: replacement)
            #expect(document.string == text)
            do {
                let incremental = Self.snapshot(document)
                let fresh = Self.snapshot(MarkdownDocument(text))
                guard incremental == fresh else {
                    let firstDifference = zip(incremental, fresh).enumerated().first { $0.element.0 != $0.element.1 }
                    Issue.record(
                        """
                        seed \(seed) step \(step): incremental parse differs for \(text.debugDescription)
                        before the edit: \(before.debugDescription)
                        edit \(range) → \(replacement.debugDescription), lines \(incremental.count) vs \(fresh.count)
                        line \(firstDifference?.offset ?? -1):
                          incremental \(firstDifference?.element.0 ?? "-")
                          fresh       \(firstDifference?.element.1 ?? "-")
                        """)
                    return
                }
            }
        }
    }
}
