// SPDX-License-Identifier: PolyForm-Noncommercial-1.0.0
// Copyright (c) 2026 qarge

import Foundation
import MarkdownEngine
import Testing

@testable import Editor

@Suite struct ReminderPresetTests {
    private let calendar: Calendar

    init() throws {
        calendar = try .moscow()
    }

    /// A moment of October 2026, whose 15th is a Thursday.
    private func at(_ day: Int, _ hour: Int, _ minute: Int = 0) throws -> Date {
        try #require(
            calendar.date(from: DateComponents(year: 2026, month: 10, day: day, hour: hour, minute: minute)))
    }

    private func time(_ day: Int, _ hour: Int, _ minute: Int = 0) -> ReminderTime {
        ReminderTime(year: 2026, month: 10, day: day, hour: hour, minute: minute)
    }

    @Test func eachPresetHasItsTimeOnAThursdayAfternoon() throws {
        let now = try at(15, 14, 20)
        #expect(ReminderPreset.inAnHour.time(from: now, calendar: calendar) == time(15, 15, 20))
        #expect(ReminderPreset.thisEvening.time(from: now, calendar: calendar) == time(15, 18))
        #expect(ReminderPreset.tomorrowMorning.time(from: now, calendar: calendar) == time(16, 9))
        #expect(ReminderPreset.nextMonday.time(from: now, calendar: calendar) == time(19, 9))
    }

    @Test func thisEveningIsGoneFromSixOClock() throws {
        #expect(try ReminderPreset.thisEvening.time(from: at(15, 18), calendar: calendar) == nil)
    }

    @Test func nextMondayIsNeverToday() throws {
        #expect(try ReminderPreset.nextMonday.time(from: at(19, 7), calendar: calendar) == time(26, 9))
    }
}
