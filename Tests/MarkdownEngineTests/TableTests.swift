// SPDX-License-Identifier: PolyForm-Noncommercial-1.0.0
// Copyright (c) 2026 qarge

import Foundation
import Testing

@testable import MarkdownEngine

@Suite struct TableTests {
    /// The rows of a document, as `kind:cell|cell` for table lines and the block name for the rest.
    private func rows(_ text: String) -> [String] {
        let document = MarkdownDocument(text)
        let string = document.string as NSString
        return (0..<document.lineCount).map { index in
            let line = document.line(at: index)
            guard case .table(let info) = line.info.block else { return "\(line.info.block)" }
            let cells = info.cells.map {
                string.substring(with: NSRange(location: line.range.location + $0.location, length: $0.length))
            }
            let kind =
                switch info.row {
                case .header: "header"
                case .delimiter: "delimiter"
                case .body: "body"
                }
            return "\(kind):" + cells.joined(separator: "|")
        }
    }

    @Test func aTableNeedsADelimiterRowUnderItsHeader() {
        #expect(
            rows("| Name | Size |\n|---|---|\n| Leaf | 2 MB |")
                == ["header:Name|Size", "delimiter:", "body:Leaf|2 MB"])
        #expect(rows("| Name | Size |\nno delimiter") == ["paragraph", "paragraph"], "without one it is text")
        #expect(
            rows("Name | Size\n--- | ---") == ["header:Name|Size", "delimiter:"], "pipes at the edges are optional")
        #expect(rows("| a | b |\n|---|") == ["paragraph", "paragraph"], "the columns have to match")
    }

    @Test func alignmentsComeFromTheDelimiterRow() {
        let document = MarkdownDocument("| l | c | r | n |\n|:--|:-:|--:|---|\n| 1 | 2 | 3 | 4 |")
        guard case .table(let info) = document.line(at: 2).info.block else {
            Issue.record("no table on the third line")
            return
        }
        #expect(info.alignments == [.left, .center, .right, .none])
    }

    @Test func aTableEndsAtABlankLineOrALineWithoutPipes() {
        #expect(
            rows("| a |\n|---|\n| 1 |\n\n| x |") == ["header:a", "delimiter:", "body:1", "blank", "paragraph"],
            "a blank line ends it, and the next line starts fresh")
        #expect(rows("| a |\n|---|\n| 1 |\nplain text") == ["header:a", "delimiter:", "body:1", "paragraph"])
    }

    @Test func cellsKeepEscapedPipesAndAllowMissingOnes() {
        #expect(rows("| a | b |\n|---|---|\n| x \\| y | z |") == ["header:a|b", "delimiter:", "body:x \\| y|z"])
        #expect(rows("| a | b |\n|---|---|\n| only |") == ["header:a|b", "delimiter:", "body:only"])
    }

    /// Code in a table cannot hold a bare pipe either; the backslash before it is markup there, and text elsewhere.
    @Test func anEscapedPipeInCodeIsAPipe() {
        let html = MarkdownDocument("| `a \\| b\\n` | c |\n|---|---|\n| `\\|\\|` | \\| |").htmlBody
        #expect(html.contains("<th><code>a | b\\n</code></th><th>c</th>"), "\(html)")
        #expect(html.contains("<td><code>||</code></td><td>|</td>"), "\(html)")
        #expect(MarkdownDocument("`a \\| b`").htmlBody.contains("<code>a \\| b</code>"))
    }

    /// A pipe without spaces around it still ends a cell, and the address in it.
    @Test func anAddressEndsWithItsCell() {
        let document = MarkdownDocument("|https://a.b/c|www.d.e\\|f|\n|---|---|")
        let addresses = document.spans(inLineAt: 0).compactMap { if case .url(let url) = $0.kind { url } else { nil } }
        #expect(addresses == ["https://a.b/c", "http://www.d.e\\|f"], "an escaped pipe is text")
        #expect(styled("https://a.b/c|d") == [Pair(.url("https://a.b/c|d"), "https://a.b/c|d")], "outside a table")
    }

    @Test func pipesAreMarkedAsRules() {
        let document = MarkdownDocument("| a | b |\n|---|---|\n| 1 | 2 |")
        let rules = document.spans(inLineAt: 0).filter { $0.kind == .tableRule }
        #expect(rules.count == 3, "one span per pipe")
        #expect(document.spans(inLineAt: 1).filter { $0.kind == .tableRule }.count == 1, "the whole delimiter row")
    }

    /// Browsers move text inside a table that is in no cell above it.
    @Test func textRightUnderATableComesAfterItInHTML() {
        let html = MarkdownDocument("| a |\n| - |\n| 1 |\ntext\nmore").htmlBody.replacing("\n", with: "")
        #expect(html.hasSuffix("<td>1</td></tr></table><p>text<br>more</p>"), "\(html)")
    }

    @Test func tablesBecomeHTML() {
        let html = MarkdownDocument("| Name | Size |\n|:--|--:|\n| **Leaf** | 2 MB |\n\nafter").htmlBody
        #expect(html.contains("<table>"))
        #expect(html.contains("<th style=\"text-align: left\">Name</th>"))
        #expect(html.contains("<th style=\"text-align: right\">Size</th>"))
        #expect(html.contains("<td style=\"text-align: left\"><strong>Leaf</strong></td>"))
        #expect(html.contains("</table>"))
        #expect(html.contains("<p>after</p>"))
        #expect(!html.contains("|---|"), "the delimiter row is markup, not text")
    }
}
