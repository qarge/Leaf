// SPDX-License-Identifier: PolyForm-Noncommercial-1.0.0
// Copyright (c) 2026 qarge

import Foundation
import MarkdownEngine
import Testing

@testable import Editor

@Suite struct ReminderPresetTests {
    let calendar: Calendar = {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "Europe/Moscow")!
        return calendar
    }()

    func at(_ day: Int, _ hour: Int, _ minute: Int = 0) -> Date {
        // 2026-10-15 is a Thursday.
        calendar.date(from: DateComponents(year: 2026, month: 10, day: day, hour: hour, minute: minute))!
    }

    func time(_ day: Int, _ hour: Int, _ minute: Int = 0) -> ReminderTime {
        ReminderTime(year: 2026, month: 10, day: day, hour: hour, minute: minute)
    }

    @Test func eachPresetFromAThursdayAfternoon() {
        let now = at(15, 14, 20)
        #expect(ReminderPreset.inAnHour.time(from: now, calendar: calendar) == time(15, 15, 20))
        #expect(ReminderPreset.thisEvening.time(from: now, calendar: calendar) == time(15, 18))
        #expect(ReminderPreset.tomorrowMorning.time(from: now, calendar: calendar) == time(16, 9))
        #expect(ReminderPreset.nextMonday.time(from: now, calendar: calendar) == time(19, 9))
    }

    @Test func thisEveningIsGoneFromSixOClock() {
        #expect(ReminderPreset.thisEvening.time(from: at(15, 18), calendar: calendar) == nil)
    }

    @Test func nextMondayIsNeverToday() {
        #expect(ReminderPreset.nextMonday.time(from: at(19, 7), calendar: calendar) == time(26, 9))
    }
}
