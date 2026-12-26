// SPDX-License-Identifier: PolyForm-Noncommercial-1.0.0
// Copyright (c) 2026 qarge

import Foundation

/// The dates in Leaf's own text: the names of files and backups, a note's frontmatter, a daily note's title. Each form
/// is the same on every Mac, in the Gregorian calendar and plain digits whatever its language and calendar are, so
/// names sort by date and a date written on one Mac is read on another.
enum DateStamp {
    /// `2026-09-30`, in local time.
    static func day(_ date: Date, in timeZone: TimeZone = .current) -> String {
        date.formatted(
            style("\(year: .padded(4))-\(month: .twoDigits)-\(day: .twoDigits)", in: timeZone))
    }

    /// `2026-09-30 14.05`, in local time; a file's name cannot hold a colon.
    static func minute(_ date: Date, in timeZone: TimeZone = .current) -> String {
        date.formatted(
            style(
                """
                \(year: .padded(4))-\(month: .twoDigits)-\(day: .twoDigits) \
                \(hour: .twoDigits(clock: .twentyFourHour, hourCycle: .zeroBased)).\(minute: .twoDigits)
                """, in: timeZone))
    }

    /// `2026-09-30 14.05.09`, in local time.
    static func second(_ date: Date, in timeZone: TimeZone = .current) -> String {
        minute(date, in: timeZone) + date.formatted(style(".\(second: .twoDigits)", in: timeZone))
    }

    /// `2026-09-30T11:05:09Z`, as the `created` key holds a moment.
    static func moment(_ date: Date) -> String { date.formatted(.iso8601) }

    /// The moment `text` holds, in `moment(_:)`'s form or a close one another app writes (an offset, fractions of a
    /// second); nil when it is none.
    static func date(ofMoment text: String) -> Date? {
        try? Date.ISO8601FormatStyle().parse(text)  // no date: the note is treated as one without the key
    }

    private static func style(_ format: Date.FormatString, in timeZone: TimeZone) -> Date.VerbatimFormatStyle {
        Date.VerbatimFormatStyle(
            format: format, locale: Locale(identifier: "en_US_POSIX"), timeZone: timeZone,
            calendar: Calendar(identifier: .gregorian))
    }
}
