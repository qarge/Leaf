// SPDX-License-Identifier: PolyForm-Noncommercial-1.0.0
// Copyright (c) 2026 qarge

import Foundation
import Testing

@testable import MarkdownEngine

@Suite struct ReminderTests {
    private let time = ReminderTime(year: 2026, month: 10, day: 16, hour: 15, minute: 0)

    private func reminder(_ line: String) -> Pair? {
        spans(line).first(where: \.kind.isReminder)
    }

    @Test func anUntickedItemHasItsReminder() {
        #expect(reminder("- [ ] Call Anna (@2026-10-16 15:00)") == Pair(.reminder(time), "(@2026-10-16 15:00)"))
        #expect(
            reminder("- [ ] Call (@2026-10-16)")
                == Pair(.reminder(ReminderTime(year: 2026, month: 10, day: 16, hour: 9, minute: 0)), "(@2026-10-16)"))
        #expect(reminder("> - [ ] Quoted (@2026-10-16 15:00)") != nil, "a quoted item")
        #expect(reminder("\t- [ ] Nested (@2026-10-16 15:00)") != nil)
    }

    @Test(arguments: [
        "- [x] Done (@2026-10-16 15:00)", "Plain (@2026-10-16 15:00)", "- Bullet (@2026-10-16 15:00)",
        "- [ ] In `code (@2026-10-16 15:00)`", "- [ ] (@2026-13-01)", "- [ ] (@2026-10-16 24:00)",
        "- [ ] (@2026-10-16 9:00)", "- [ ] (@26-10-16)", "- [ ] (@2026-10-16 15:00", "- [ ] @2026-10-16",
    ])
    func anyOtherLineDoesNotRemind(line: String) {
        #expect(reminder(line) == nil)
    }

    @Test func fencedCodeDoesNotRemind() {
        let document = MarkdownDocument("```\n- [ ] x (@2026-10-16 15:00)\n```")
        #expect(document.reminders.isEmpty, "code is never a reminder")
    }

    @Test func theFirstTimeInAnItemCounts() {
        #expect(reminder("- [ ] Two (@2026-10-16 15:00) (@2026-10-17 15:00)")?.text == "(@2026-10-16 15:00)")
    }

    @Test func aDocumentListsItsReminders() {
        let document = MarkdownDocument("# Plans\n- [ ] Call Anna (@2026-10-16 15:00) today\n- [x] Old (@2026-10-01)\n")
        #expect(
            document.reminders == [
                Reminder(
                    line: 1, text: "Call Anna today", written: "- [ ] Call Anna (@2026-10-16 15:00) today", time: time)
            ])
    }

    @Test func aTimeIsWorkedOutInItsTimeZone() throws {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = try #require(TimeZone(identifier: "Europe/Berlin"))
        #expect(time.text == "2026-10-16 15:00")
        let date = try #require(time.date(in: calendar))
        #expect(ReminderTime(date, calendar: calendar) == time)
        #expect(ReminderTime(year: 2026, month: 2, day: 30, hour: 9, minute: 0).date(in: calendar) == nil)
        // 02:30 on the night Berlin's clocks skip from 02:00 to 03:00 still fires, at 03:30.
        let skipped = ReminderTime(year: 2026, month: 3, day: 29, hour: 2, minute: 30).date(in: calendar)
        #expect(skipped.map { calendar.component(.hour, from: $0) } == 3)
    }

    /// The digits in a note are Gregorian, whatever calendar the Mac is set to.
    @Test func timesAreTheSameInEveryCalendar() {
        var gregorian = Calendar(identifier: .gregorian)
        var buddhist = Calendar(identifier: .buddhist)
        gregorian.timeZone = .gmt
        buddhist.timeZone = .gmt
        #expect(time.date(in: buddhist) == time.date(in: gregorian))
        #expect(time.date(in: gregorian).map { ReminderTime($0, calendar: buddhist) } == time)
    }

    @Test func exportsKeepTheTextAsWritten() {
        #expect(MarkdownDocument("- [ ] Call (@2026-10-16 15:00)").htmlBody.contains("(@2026-10-16 15:00)"))
    }

    /// What a check at `now` shows: after the time the last check remembered, up to now.
    @Test func aReminderIsDueAfterTheLastCheckUpToNow() {
        let now = Date(timeIntervalSinceReferenceDate: 1_000_000)
        let since = now.addingTimeInterval(-600)
        #expect(!Reminder.isDue(at: now.addingTimeInterval(-60), checkedUpTo: nil, now: now), "a first run starts now")
        #expect(!Reminder.isDue(at: since, checkedUpTo: since, now: now), "the check before showed it")
        #expect(Reminder.isDue(at: since.addingTimeInterval(1), checkedUpTo: since, now: now))
        #expect(Reminder.isDue(at: now, checkedUpTo: since, now: now))
        #expect(!Reminder.isDue(at: now.addingTimeInterval(1), checkedUpTo: since, now: now), "not yet")
        #expect(!Reminder.isDue(at: since.addingTimeInterval(-86_400), checkedUpTo: since, now: now), "written past")
    }
}
