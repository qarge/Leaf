// SPDX-License-Identifier: PolyForm-Noncommercial-1.0.0
// Copyright (c) 2026 <OWNER>

import Foundation
import Testing

@testable import MarkdownEngine

/// Budgets are for release builds (ADR-0011: well under 1 ms per paragraph). `swift test` builds debug code,
/// which is several times slower, so the assertions are loose and the real numbers are printed.
@Suite struct PerformanceTests {
    static func note(lines: Int) -> String {
        (0..<lines).map { index in
            switch index % 50 {
            case 0: "# Heading \(index) 🍃"
            case 10: "```swift\nlet value = \(index)\n```"
            case 20: "- [ ] Task \(index) with **bold** text"
            case 30: "> [!note] Callout with *italic* and `code` 🇺🇦"
            default:
                "Line \(index): plain text with **bold**, *italic*, `inline code`, [a link](https://example.com) и кириллица."
            }
        }.joined(separator: "\n")
    }

    @Test func tenThousandLines() {
        let clock = ContinuousClock()
        let text = Self.note(lines: 10_000)
        var document: MarkdownDocument!
        let open = clock.measure { document = MarkdownDocument(text) }

        let middle = document.line(at: document.lineCount / 2).range.location
        var typing: [Duration] = []
        for offset in 0..<500 {
            typing.append(
                clock.measure {
                    let changed = document.replaceCharacters(
                        in: NSRange(location: middle + offset, length: 0), with: "a")
                    for index in changed { _ = document.spans(inLineAt: index) }
                })
        }
        let fence = clock.measure {
            let changed = document.replaceCharacters(in: NSRange(location: 0, length: 0), with: "```\n")
            _ = changed
        }
        typing.sort()
        let p95 = typing[typing.count * 95 / 100]
        print(
            "MarkdownEngine, 10,000 lines: parse \(open), keystroke p95 \(p95), max \(typing.last!), open fence at top \(fence)"
        )
        #expect(open < .seconds(2))
        #expect(p95 < .milliseconds(10))
        #expect(fence < .seconds(2))
    }
}
