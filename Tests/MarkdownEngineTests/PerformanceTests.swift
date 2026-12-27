// SPDX-License-Identifier: PolyForm-Noncommercial-1.0.0
// Copyright (c) 2026 qarge

import Foundation
import Testing

@testable import MarkdownEngine

/// Budgets are for release builds (ADR-0011: well under 1 ms per paragraph). `swift test` builds debug code,
/// which is several times slower, so the assertions are loose and the real numbers are printed.
@Suite struct PerformanceTests {
    private static func note(lines: Int) -> String {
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

    @Test func tenThousandLinesAreParsedAndEditedQuickly() throws {
        let clock = ContinuousClock()
        let text = Self.note(lines: 10_000)
        var document = MarkdownDocument("")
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
        let percentile95 = typing[typing.count * 95 / 100]
        let slowest = try #require(typing.last)
        print(
            "MarkdownEngine, 10,000 lines: parse \(open), keystroke p95 \(percentile95), max \(slowest), open fence at top \(fence)"
        )
        #expect(open < .seconds(2))
        #expect(percentile95 < .milliseconds(10))
        #expect(fence < .seconds(2))
    }

    /// Generated or hostile lines must parse in time linear in their length (audit PERF-1): a line is parsed again on
    /// each keystroke in it. Compared with a line a quarter as long, a linear parse takes about 4 times as long and a
    /// quadratic one 16 times, whatever the machine; the release times are printed.
    @Test(arguments: [
        "[a](", "![a](", "[a](x[", "[a](x (", "[a](x \"\\\"", "[[a](b)", "*a", "**a", "*a**", "_a ", "==a", "~~a",
        "[[a", "`a", "<ab:", "[a www.b ", "[a www.b](c)",
    ])
    func aLineOfOneOpeningOverAndOverIsParsedInLinearTime(unit: String) {
        func line(_ length: Int) -> String { String(repeating: unit, count: length / unit.utf16.count) }
        expectLinear(unit.debugDescription) { parsing(line($0)) }
        expectLinear(unit.debugDescription + " + )") { parsing(line($0) + ")") }
    }

    /// Reminders are found after the inline parse, on checklist lines only: each `(@` is looked at once.
    @Test(arguments: ["(@", "(@2026-10-1", "(@2026-10-16 15:0", "`(@2026-10-16)`"])
    func reminderOpeningsAreReadInLinearTime(unit: String) {
        expectLinear("\(unit.debugDescription) in a checklist item", orWithin: .milliseconds(40)) { length in
            let line = "- [ ] " + String(repeating: unit, count: length / unit.utf16.count)
            return { _ = MarkdownDocument(line).spans(inLineAt: 0) }
        }
    }

    /// Backtick runs of every length, `` ` `` then ``` `` ``` and so on, none of them closed: searching the rest of the
    /// line for each one's closing run would take about n·√n in all.
    @Test func backtickRunsOfEveryLengthAreReadInLinearTime() {
        expectLinear("backtick runs of every length", from: 4_000, to: 64_000) { length in
            var text = ""
            var run = 1
            while text.utf16.count + run + 1 <= length {
                text += String(repeating: "`", count: run) + "a"
                run += 1
            }
            return parsing(text)
        }
    }

    @Test func aURLEndingInManyParenthesesIsReadInLinearTime() {
        expectLinear("http://a + ))))") { parsing("http://a" + String(repeating: ")", count: $0)) }
    }

    /// Each address belongs to the innermost picture around it: the ones outside do not look at it again.
    @Test func addressesInNestedPicturesAreReadInLinearTime() {
        expectLinear("![a www.b + ](x)") { length in
            let depth = length / 14
            return parsing(String(repeating: "![a www.b ", count: depth) + String(repeating: "](x)", count: depth))
        }
    }

    /// The text is read once for an export, not once for each line: a debug build took 43 s for 10,000 lines.
    @Test func anExportTakesTimeLinearInItsLines() {
        expectLinear("lines exported", from: 500, to: 2_000) { lines in
            let document = MarkdownDocument(Self.note(lines: lines))
            return { _ = document.htmlBody }
        }
    }

    /// The inline parse of `line`, its characters read beforehand.
    private func parsing(_ line: String) -> () -> Void {
        let units = Array(line.utf16)
        return { _ = InlineParser.parse(units, range: 0..<units.count) }
    }

    /// Checks that a line `long` characters long takes no more than twice its share of the time one of `short` does,
    /// or is done within `limit`. Whatever else the Mac does can slow one try down, a quadratic parse is slow in each
    /// of three. `prepare` makes the parse to time for a length.
    private func expectLinear(
        _ name: String, from short: Int = 8_000, to long: Int = 32_000, orWithin limit: Duration = .milliseconds(20),
        _ prepare: (Int) -> () -> Void
    ) {
        let clock = ContinuousClock()
        func fastest(_ length: Int) -> Duration {
            let parse = prepare(length)
            return min(clock.measure(parse), clock.measure(parse), clock.measure(parse))
        }
        var elapsed = Duration.zero
        var ratio = 0.0
        var isLinear = false
        for _ in 0..<3 where !isLinear {
            let share = fastest(short)
            elapsed = fastest(long)
            ratio = elapsed / share
            isLinear = elapsed < limit || ratio < Double(2 * long / short)
        }
        print("MarkdownEngine, \(long) × \(name): \(elapsed), \(ratio) times \(short)")
        #expect(isLinear, "\(name): \(elapsed), \(ratio) times \(short)")
    }
}
