// SPDX-License-Identifier: PolyForm-Noncommercial-1.0.0
// Copyright (c) 2026 qarge

import Foundation
import MarkdownEngine

/// The times Remind Me offers (ADR-0017). A menu item's tag is its raw value.
public enum ReminderPreset: Int, CaseIterable, Sendable {
    case inAnHour, thisEvening, tomorrowMorning, nextMonday

    /// When the evening starts, for This Evening.
    private static let eveningHour = 18
    /// Monday, as `DateComponents` counts the days of a week: Sunday is 1.
    private static let monday = 2

    /// When the reminder is for, seen from `now`; nil when the preset does not apply (This Evening from 18:00 on).
    public func time(from now: Date, calendar: Calendar = .current) -> ReminderTime? {
        guard let tomorrow = calendar.date(byAdding: .day, value: 1, to: calendar.startOfDay(for: now)) else {
            return nil
        }
        let date: Date? =
            switch self {
            case .inAnHour: calendar.date(byAdding: .hour, value: 1, to: now)
            case .thisEvening:
                calendar.component(.hour, from: now) < Self.eveningHour
                    ? calendar.date(bySettingHour: Self.eveningHour, minute: 0, second: 0, of: now) : nil
            case .tomorrowMorning:
                calendar.date(bySettingHour: ReminderSyntax.defaultHour, minute: 0, second: 0, of: tomorrow)
            case .nextMonday:
                calendar.nextDate(
                    after: tomorrow.addingTimeInterval(-1),
                    matching: DateComponents(hour: ReminderSyntax.defaultHour, minute: 0, weekday: Self.monday),
                    matchingPolicy: .nextTime)
            }
        return date.map { ReminderTime($0, calendar: calendar) }
    }
}
