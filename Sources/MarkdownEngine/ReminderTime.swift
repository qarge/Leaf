// SPDX-License-Identifier: PolyForm-Noncommercial-1.0.0
// Copyright (c) 2026 qarge

import Foundation

/// A reminder's time as written in a checklist item, in local time. The parser keeps the numbers; the moment depends
/// on the time zone, so it is worked out when it is needed.
public struct ReminderTime: Hashable, Sendable {
    /// In the Gregorian calendar, like the month and the day.
    public let year: Int
    /// 1 to 12.
    public let month: Int
    /// 1 to 31, whether the month has that day or not.
    public let day: Int
    /// 0 to 23.
    public let hour: Int
    /// 0 to 59.
    public let minute: Int

    /// The time these numbers write.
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

    /// The moment in `calendar`'s time zone; nil for a day that does not exist, such as 30 February. A minute the
    /// clocks skip moves on with them, so the reminder still comes.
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
