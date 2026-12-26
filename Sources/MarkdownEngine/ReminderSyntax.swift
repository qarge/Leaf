// SPDX-License-Identifier: PolyForm-Noncommercial-1.0.0
// Copyright (c) 2026 qarge

import Foundation

/// The shape of a reminder, `(@YYYY-MM-DD HH:mm)` or `(@YYYY-MM-DD)` (9:00), as Obsidian's Reminder plugin writes it.
/// The parser and the reminder list follow this one rule.
public enum ReminderSyntax {
    /// The hour of a reminder written without one.
    public static let defaultHour = 9

    /// The first reminder in `range` of `c` that does not touch `code` (inline code ranges, sorted). Each `(@` is
    /// looked at once, a fixed number of characters on, so a line full of them stays linear (audit PERF-1).
    static func first(in c: [UInt16], range: Range<Int>, avoiding code: [NSRange]) -> (
        range: NSRange, time: ReminderTime
    )? {
        var codeIndex = 0
        var i = range.lowerBound
        while i + 1 < range.upperBound {
            defer { i += 1 }
            guard c[i] == ascii("("), c[i + 1] == ascii("@"),
                let (end, time) = parse(c, from: i + 2, limit: range.upperBound)
            else { continue }
            while codeIndex < code.count, NSMaxRange(code[codeIndex]) <= i { codeIndex += 1 }
            if codeIndex < code.count, code[codeIndex].location < end { continue }  // inside inline code
            return (NSRange(location: i, length: end - i), time)
        }
        return nil
    }

    /// `YYYY-MM-DD)` or `YYYY-MM-DD HH:mm)` at `start`: where it ends, after the `)`, and the time.
    private static func parse(_ c: [UInt16], from start: Int, limit: Int) -> (Int, ReminderTime)? {
        func number(_ at: Int, _ count: Int) -> Int? {
            guard at + count <= limit else { return nil }
            var value = 0
            for k in at..<(at + count) {
                guard isDigit(c[k]) else { return nil }
                value = value * 10 + Int(c[k] - ascii("0"))
            }
            return value
        }
        func holds(_ at: Int, _ expected: Unicode.Scalar) -> Bool { at < limit && c[at] == ascii(expected) }
        guard let year = number(start, 4), holds(start + 4, "-"), let month = number(start + 5, 2),
            holds(start + 7, "-"), let day = number(start + 8, 2), (1...12).contains(month), (1...31).contains(day)
        else { return nil }
        if holds(start + 10, ")") {
            return (start + 11, ReminderTime(year: year, month: month, day: day, hour: defaultHour, minute: 0))
        }
        guard holds(start + 10, " "), let hour = number(start + 11, 2), holds(start + 13, ":"),
            let minute = number(start + 14, 2), holds(start + 16, ")"), hour < 24, minute < 60
        else { return nil }
        return (start + 17, ReminderTime(year: year, month: month, day: day, hour: hour, minute: minute))
    }
}
