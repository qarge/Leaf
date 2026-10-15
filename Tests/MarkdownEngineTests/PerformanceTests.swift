// SPDX-License-Identifier: PolyForm-Noncommercial-1.0.0
// Copyright (c) 2026 qarge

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

    /// Generated or hostile lines must parse in time linear in their length (audit PERF-1): a line is parsed again on
    /// each keystroke in it. Compared with a line a quarter as long, a linear parse takes about 4 times as long and a
    /// quadratic one 16 times, whatever the machine; the release times are printed.
    @Test(arguments: [
        "[a](", "![a](", "[a](x[", "[a](x (", "[a](x \"\\\"", "[[a](b)", "*a", "**a", "*a**", "_a ", "==a", "~~a",
        "[[a", "`a", "<ab:",
    ])
    func pathologicalLine(_ unit: String) {
        func line(_ length: Int) -> String { String(repeating: unit, count: length / unit.utf16.count) }
        assertLinear(unit.debugDescription) { line($0) }
        assertLinear(unit.debugDescription + " + )") { line($0) + ")" }
    }

    /// Reminders are found after the inline parse, on checklist lines only: each `(@` is looked at once.
    @Test(arguments: ["(@", "(@2026-10-1", "(@2026-10-16 15:0", "`(@2026-10-16)`"])
    func checklistLineFullOfReminderOpenings(_ unit: String) {
        func fastest(_ length: Int) -> Duration {
            let line = "- [ ] " + String(repeating: unit, count: length / unit.utf16.count)
            return (0..<3).map { _ in
                ContinuousClock().measure { _ = MarkdownDocument(line).spans(inLineAt: 0) }
            }.min()!
        }
        let short = fastest(8_000)
        let long = fastest(32_000)
        print("MarkdownEngine, 32,000 × \(unit.debugDescription) in a checklist item: \(long)")
        #expect(long < .milliseconds(40) || long / short < 8, "\(unit): \(long), \(long / short) times 8,000")
    }

    @Test func urlEndingInManyParentheses() {
        assertLinear("http://a + ))))") { "http://a" + String(repeating: ")", count: $0) }
    }

    private func assertLinear(_ name: String, _ line: (Int) -> String) {
        func fastest(_ length: Int) -> Duration {
            let units = Array(line(length).utf16)
            return (0..<3).map { _ in
                ContinuousClock().measure { _ = InlineParser.parse(units, range: 0..<units.count) }
            }.min()!
        }
        let short = fastest(8_000)
        let long = fastest(32_000)
        print("MarkdownEngine, 32,000 × \(name): \(long), \(long / short) times 8,000")
        #expect(long < .milliseconds(20) || long / short < 8, "\(name): \(long), \(long / short) times 8,000")
    }
}
