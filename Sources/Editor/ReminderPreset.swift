// SPDX-License-Identifier: PolyForm-Noncommercial-1.0.0
// Copyright (c) 2026 qarge

import Foundation
import MarkdownEngine

/// The times Remind Me offers (the owner's design of 2026-10-15). A menu item's tag is its raw value.
public enum ReminderPreset: Int, CaseIterable, Sendable {
    case inAnHour, thisEvening, tomorrowMorning, nextMonday

    /// When the reminder is for, seen from `now`; nil when the preset does not apply (This Evening from 18:00 on).
    public func time(from now: Date, calendar: Calendar = .current) -> ReminderTime? {
        let tomorrow = calendar.date(byAdding: .day, value: 1, to: calendar.startOfDay(for: now))!
        let date: Date? =
            switch self {
            case .inAnHour: calendar.date(byAdding: .hour, value: 1, to: now)
            case .thisEvening:
                calendar.component(.hour, from: now) < 18
                    ? calendar.date(bySettingHour: 18, minute: 0, second: 0, of: now) : nil
            case .tomorrowMorning:
                calendar.date(bySettingHour: ReminderSyntax.defaultHour, minute: 0, second: 0, of: tomorrow)
            case .nextMonday:
                calendar.nextDate(
                    after: tomorrow.addingTimeInterval(-1),
                    matching: DateComponents(hour: ReminderSyntax.defaultHour, minute: 0, weekday: 2),
                    matchingPolicy: .nextTime)
            }
        return date.map { ReminderTime($0, calendar: calendar) }
    }
}
