// SPDX-License-Identifier: PolyForm-Noncommercial-1.0.0
// Copyright (c) 2026 qarge

import Foundation

/// A reminder's time as written in a checklist item, in local time. The parser keeps the numbers; the moment depends
/// on the time zone, so it is worked out when it is needed.
public struct ReminderTime: Hashable, Sendable {
    public let year: Int
    public let month: Int
    public let day: Int
    public let hour: Int
    public let minute: Int

    public init(year: Int, month: Int, day: Int, hour: Int, minute: Int) {
        (self.year, self.month, self.day, self.hour, self.minute) = (year, month, day, hour, minute)
    }

    /// The minute `date` falls in, in `calendar`'s time zone.
    public init(_ date: Date, calendar: Calendar = .current) {
        let parts = calendar.gregorian.dateComponents([.year, .month, .day, .hour, .minute], from: date)
        self.init(
            year: parts.year ?? 0, month: parts.month ?? 0, day: parts.day ?? 0, hour: parts.hour ?? 0,
            minute: parts.minute ?? 0)
    }

    /// The moment in `calendar`'s time zone; nil for a day that does not exist, such as 30 February. A minute the clocks skip
    /// moves on with them, so the reminder still comes.
    public func date(in calendar: Calendar = .current) -> Date? {
        let calendar = calendar.gregorian
        guard
            let date = calendar.date(
                from: DateComponents(year: year, month: month, day: day, hour: hour, minute: minute))
        else { return nil }
        let back = calendar.dateComponents([.year, .month, .day], from: date)
        return back.year == year && back.month == month && back.day == day ? date : nil
    }

    /// As a note holds it: `2026-10-16 15:00`.
    public var text: String { String(format: "%04d-%02d-%02d %02d:%02d", year, month, day, hour, minute) }
}

/// The shape of a reminder, `(@YYYY-MM-DD HH:mm)` or `(@YYYY-MM-DD)` (9:00), as Obsidian's Reminder plugin writes it.
/// The parser and the reminder list follow this one rule.
public enum ReminderSyntax {
    /// The hour of a reminder written without one.
    public static let defaultHour = 9

    /// The first reminder in `range` of `c` that does not touch `code` (inline code ranges, sorted). Each `(@` is
    /// looked at once, a fixed number of characters on, so a line full of them stays linear (PERF-1).
    static func first(in c: [UInt16], range: Range<Int>, avoiding code: [NSRange]) -> (
        range: NSRange, time: ReminderTime
    )? {
        var codeIndex = 0
        var i = range.lowerBound
        while i + 1 < range.upperBound {
            defer { i += 1 }
            guard c[i] == 0x28, c[i + 1] == 0x40, let (end, time) = parse(c, from: i + 2, limit: range.upperBound)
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
                guard (0x30...0x39).contains(c[k]) else { return nil }
                value = value * 10 + Int(c[k] - 0x30)
            }
            return value
        }
        func unit(_ at: Int, _ expected: UInt16) -> Bool { at < limit && c[at] == expected }
        guard let year = number(start, 4), unit(start + 4, 0x2D), let month = number(start + 5, 2),
            unit(start + 7, 0x2D), let day = number(start + 8, 2), (1...12).contains(month), (1...31).contains(day)
        else { return nil }
        if unit(start + 10, 0x29) {
            return (start + 11, ReminderTime(year: year, month: month, day: day, hour: defaultHour, minute: 0))
        }
        guard unit(start + 10, 0x20), let hour = number(start + 11, 2), unit(start + 13, 0x3A),
            let minute = number(start + 14, 2), unit(start + 16, 0x29), hour < 24, minute < 60
        else { return nil }
        return (start + 17, ReminderTime(year: year, month: month, day: day, hour: hour, minute: minute))
    }
}

/// An unticked checklist item's reminder.
public struct Reminder: Hashable, Sendable {
    /// The line it is on.
    public let line: Int
    /// The item's words, without the box and the reminder.
    public let text: String
    /// The whole line as written, to find it again.
    public let written: String
    public let time: ReminderTime

    public init(line: Int, text: String, written: String, time: ReminderTime) {
        (self.line, self.text, self.written, self.time) = (line, text, written, time)
    }

    /// Whether a reminder at `date` shows in a check at `now`: after the time the last check remembered, up to now.
    /// With nothing remembered nothing shows, so one already past when Leaf first reads it never does.
    public static func isDue(at date: Date, checkedUpTo since: Date?, now: Date) -> Bool {
        date > (since ?? now) && date <= now
    }
}

extension MarkdownDocument {
    /// The reminders of the unticked checklist items, top to bottom.
    public var reminders: [Reminder] {
        let all = string as NSString
        return (0..<lineCount).compactMap { index in
            let spans = spans(inLineAt: index)
            guard let marker = spans.first(where: \.kind.isUntickedTask),
                let span = spans.first(where: \.kind.isReminder),
                case .reminder(let time) = span.kind
            else { return nil }
            let content = all.substring(with: line(at: index).range) as NSString
            let start = NSMaxRange(marker.range)
            let before = content.substring(with: NSRange(location: start, length: span.range.location - start))
            let after = content.substring(from: NSMaxRange(span.range))
            let words = (before + " " + after).split(whereSeparator: \.isWhitespace).joined(separator: " ")
            return Reminder(line: index, text: words, written: content as String, time: time)
        }
    }
}
