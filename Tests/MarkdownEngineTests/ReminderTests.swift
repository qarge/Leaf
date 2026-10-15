// SPDX-License-Identifier: PolyForm-Noncommercial-1.0.0
// Copyright (c) 2026 qarge

import Foundation
import Testing

@testable import MarkdownEngine

@Suite struct ReminderTests {
    let time = ReminderTime(year: 2026, month: 10, day: 16, hour: 15, minute: 0)

    func reminder(_ line: String) -> Pair? {
        spans(line).first { if case .reminder = $0.kind { true } else { false } }
    }

    @Test func anUntickedItemHasItsReminder() {
        #expect(reminder("- [ ] Call Anna (@2026-10-16 15:00)") == Pair(.reminder(time), "(@2026-10-16 15:00)"))
        #expect(
            reminder("- [ ] Call (@2026-10-16)")
                == Pair(.reminder(ReminderTime(year: 2026, month: 10, day: 16, hour: 9, minute: 0)), "(@2026-10-16)"))
        #expect(reminder("> - [ ] Quoted (@2026-10-16 15:00)") != nil, "review focus: a quoted item")
        #expect(reminder("\t- [ ] Nested (@2026-10-16 15:00)") != nil)
    }

    @Test(arguments: [
        "- [x] Done (@2026-10-16 15:00)", "Plain (@2026-10-16 15:00)", "- Bullet (@2026-10-16 15:00)",
        "- [ ] In `code (@2026-10-16 15:00)`", "- [ ] (@2026-13-01)", "- [ ] (@2026-10-16 24:00)",
        "- [ ] (@2026-10-16 9:00)", "- [ ] (@26-10-16)", "- [ ] (@2026-10-16 15:00", "- [ ] @2026-10-16",
    ])
    func noReminderHere(_ line: String) {
        #expect(reminder(line) == nil)
    }

    @Test func notInFencedCode() {
        let document = MarkdownDocument("```\n- [ ] x (@2026-10-16 15:00)\n```")
        #expect(document.reminders.isEmpty, "review focus: code is never a reminder")
    }

    @Test func theFirstOneCounts() {
        #expect(reminder("- [ ] Two (@2026-10-16 15:00) (@2026-10-17 15:00)")?.text == "(@2026-10-16 15:00)")
    }

    @Test func theListOfANote() {
        let document = MarkdownDocument("# Plans\n- [ ] Call Anna (@2026-10-16 15:00) today\n- [x] Old (@2026-10-01)\n")
        #expect(
            document.reminders == [
                Reminder(
                    line: 1, text: "Call Anna today", written: "- [ ] Call Anna (@2026-10-16 15:00) today", time: time)
            ])
    }

    @Test func times() {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "Europe/Berlin")!
        #expect(time.text == "2026-10-16 15:00")
        #expect(ReminderTime(time.date(in: calendar)!, calendar: calendar) == time)
        #expect(ReminderTime(year: 2026, month: 2, day: 30, hour: 9, minute: 0).date(in: calendar) == nil)
        // Review focus: 02:30 on the night Berlin's clocks skip from 02:00 to 03:00 still fires, at 03:30.
        let skipped = ReminderTime(year: 2026, month: 3, day: 29, hour: 2, minute: 30).date(in: calendar)
        #expect(skipped.map { calendar.component(.hour, from: $0) } == 3)
    }

    @Test func exportsKeepTheTextAsWritten() {
        #expect(MarkdownDocument("- [ ] Call (@2026-10-16 15:00)").htmlBody.contains("(@2026-10-16 15:00)"))
    }
}
