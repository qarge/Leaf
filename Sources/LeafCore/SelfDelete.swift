// SPDX-License-Identifier: PolyForm-Noncommercial-1.0.0
// Copyright (c) 2026 qarge

import Foundation
import MarkdownEngine

/// Self-deleting notes (the owner's design of 2026-10-15): a note with `delete-after: N` goes to the trash N days
/// after its last edit in Leaf. The day is written in the note as `deletes: YYYY-MM-DD` and moved forward by each
/// edit. Both keys are Leaf's own (`NoteStore.ownKeys`). Anything malformed means "keep the note".
public enum SelfDelete {
    /// The key of the days without an edit after which the note goes.
    public static let periodKey = "delete-after"
    /// The key of the day it goes.
    public static let dateKey = "deletes"

    /// The longest period: anything longer was not chosen in Leaf.
    static let longestPeriod = 36_500

    /// The period in whole days, or nil when the note does not delete itself.
    public static func period(of text: NoteText) -> Int? {
        guard let value = text[periodKey].flatMap({ number($0.trimmingCharacters(in: .whitespaces)) }),
            (1...longestPeriod).contains(value)
        else { return nil }
        return value
    }

    /// The start of the day the note goes; nil without both a valid period and a valid date.
    public static func date(of text: NoteText, calendar: Calendar = .current) -> Date? {
        guard period(of: text) != nil, let value = text[dateKey] else { return nil }
        return day(from: value.trimmingCharacters(in: .whitespaces), calendar: calendar)
    }

    /// The text after an edit made `today`: its day moves to `today` plus its period. Unchanged without a period.
    public static func renewed(_ text: NoteText, today: Date, calendar: Calendar = .current) -> NoteText {
        guard let days = period(of: text) else { return text }
        var text = text
        text[dateKey] = string(of: today, plus: days, calendar: calendar)
        return text
    }

    /// The text set to go after `days` without an edit, counted from `today`, or never (nil).
    public static func setting(_ days: Int?, on text: NoteText, today: Date, calendar: Calendar = .current)
        -> NoteText
    {
        var text = text
        guard let days, (1...longestPeriod).contains(days) else {
            text[periodKey] = nil
            text[dateKey] = nil
            return text
        }
        text[periodKey] = String(days)
        text[dateKey] = string(of: today, plus: days, calendar: calendar)
        return text
    }

    /// Whether the note's day has come. A pinned note is never due.
    public static func isDue(_ text: NoteText, today: Date, calendar: Calendar = .current) -> Bool {
        guard text[NoteStore.pinnedKey] != "true", let date = date(of: text, calendar: calendar) else { return false }
        return calendar.startOfDay(for: today) >= date
    }

    /// Nil when the calendar cannot add the days: the note then has no day, and stays.
    static func string(of today: Date, plus days: Int, calendar: Calendar) -> String? {
        guard let day = calendar.date(byAdding: .day, value: days, to: calendar.startOfDay(for: today)) else {
            return nil
        }
        return DateStamp.day(day, in: calendar.timeZone)
    }

    /// `YYYY-MM-DD` as the start of that day; nil for anything else, such as 2026-02-30.
    static func day(from string: String, calendar: Calendar) -> Date? {
        let calendar = calendar.gregorian
        let parts = string.split(separator: "-", omittingEmptySubsequences: false)
        guard parts.count == 3, parts[0].count == 4, parts[1].count == 2, parts[2].count == 2,
            let year = number(parts[0]), let month = number(parts[1]), let day = number(parts[2]),
            let date = calendar.date(from: DateComponents(year: year, month: month, day: day))
        else { return nil }
        let back = calendar.dateComponents([.year, .month, .day], from: date)
        return back.year == year && back.month == month && back.day == day ? date : nil
    }

    /// Digits only: `Int` alone reads `+026` too, which Leaf never writes.
    private static func number(_ text: some StringProtocol) -> Int? {
        text.allSatisfy { $0.isASCII && $0.isNumber } ? Int(text) : nil
    }
}

extension Note {
    /// An edit made `today` restarts a self-deleting note's clock. The editors call it before each save; pins,
    /// colours and other own keys do not count as edits.
    public mutating func renewSelfDelete(today: Date = Date()) {
        text = SelfDelete.renewed(text, today: today)
    }
}
