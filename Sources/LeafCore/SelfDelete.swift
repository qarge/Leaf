// SPDX-License-Identifier: PolyForm-Noncommercial-1.0.0
// Copyright (c) 2026 qarge

import Foundation
import MarkdownEngine

/// Self-deleting notes (ADR-0017): a note with `delete-after: N` goes to the trash N days
/// after its last edit in Leaf. The day is written in the note as `deletes: YYYY-MM-DD` and moved forward by each
/// edit. Both keys are Leaf's own (`NoteStore.ownKeys`). Anything malformed means "keep the note".
public enum SelfDelete {
    /// The key of the days without an edit after which the note goes.
    static let periodKey = "delete-after"
    /// The key of the day it goes.
    static let dateKey = "deletes"

    /// The longest period: anything longer was not chosen in Leaf.
    private static let longestPeriod = 36_500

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
    static func renewed(_ text: NoteText, today: Date, calendar: Calendar = .current) -> NoteText {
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

    /// The three texts of a merge with one choice and one day in all of them, so that these lines are no conflict: two
    /// Macs that edit a note on different days both write its day. A choice changed on one side stands, Never included,
    /// and its days count from the later of the two last edits, so nothing just typed goes to the trash. Unchanged, and
    /// left to the merge by lines, when a line a person wrote themselves would be lost. Nil, a conflict, when each side
    /// chose something else: by lines, two choices that moved the keys could merge into the one chosen first.
    static func settled(
        base: NoteText, ours: NoteText, theirs: NoteText, today: Date = Date(), calendar: Calendar = .current
    ) -> (base: NoteText, ours: NoteText, theirs: NoteText)? {
        let unsettled = (base, ours, theirs)
        guard [base, ours, theirs].contains(where: { $0[periodKey] != nil }) else { return unsettled }  // not Leaf's
        let choice: NoteText
        if ours[periodKey] == base[periodKey] || ours[periodKey] == theirs[periodKey] {
            choice = theirs
        } else if theirs[periodKey] == base[periodKey] {
            choice = ours
        } else {
            return nil
        }
        var day = choice[dateKey]
        if let length = period(of: choice), date(of: choice, calendar: calendar) != nil {  // any other keeps the note
            // When each side was last edited, by its own day and period; one without them may have been just now.
            let edits = [ours, theirs].map { side in
                guard let day = date(of: side, calendar: calendar), let own = period(of: side) else { return today }
                return calendar.date(byAdding: .day, value: -own, to: day) ?? today
            }
            day = edits.max().flatMap { string(of: $0, plus: length, calendar: calendar) }
        }
        let losesALine = [ours, theirs].contains { side in
            guard let line = side[dateKey], line != base[dateKey], line != day else { return false }
            return date(of: side, calendar: calendar) == nil
        }
        guard !losesALine else { return unsettled }
        func settled(_ text: NoteText) -> NoteText {
            var text = text
            text[periodKey] = choice[periodKey]
            text[dateKey] = day
            return text
        }
        return (settled(base), settled(ours), settled(theirs))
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
