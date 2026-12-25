// SPDX-License-Identifier: PolyForm-Noncommercial-1.0.0
// Copyright (c) 2026 qarge

import Foundation
import Testing

@testable import LeafCore

@Suite struct SelfDeleteTests {
    let calendar: Calendar = {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "Europe/Moscow")!
        return calendar
    }()

    func day(_ year: Int, _ month: Int, _ day: Int, hour: Int = 12) -> Date {
        calendar.date(from: DateComponents(year: year, month: month, day: day, hour: hour))!
    }

    @Test func choosingAPeriodWritesBothKeysAndNeverRemovesThem() {
        let note = NoteText(parsing: "---\nid: 1\n---\n# Scratch\n")
        let set = SelfDelete.setting(7, on: note, today: day(2026, 10, 15), calendar: calendar)
        #expect(set.text == "---\nid: 1\ndelete-after: 7\ndeletes: 2026-10-22\n---\n# Scratch\n")
        let never = SelfDelete.setting(nil, on: set, today: day(2026, 10, 15), calendar: calendar)
        #expect(never.text == "---\nid: 1\n---\n# Scratch\n")
    }

    @Test func anEditMovesTheDayByThePeriod() {
        let note = NoteText(parsing: "---\ndelete-after: 7\ndeletes: 2026-10-22\n---\nbody")
        #expect(SelfDelete.renewed(note, today: day(2026, 10, 30), calendar: calendar)["deletes"] == "2026-11-06")
        #expect(SelfDelete.renewed(note, today: day(2026, 12, 28), calendar: calendar)["deletes"] == "2027-01-04")
    }

    @Test func anEditLeavesANoteThatDoesNotDeleteItselfAlone() {
        let note = NoteText(parsing: "---\nid: 1\n---\nbody")
        #expect(SelfDelete.renewed(note, today: day(2026, 10, 15), calendar: calendar) == note)
    }

    @Test func dueFromTheStartOfItsDay() {
        let note = NoteText(parsing: "---\ndelete-after: 1\ndeletes: 2026-10-15\n---\n")
        #expect(SelfDelete.isDue(note, today: day(2026, 10, 15, hour: 0), calendar: calendar))
        #expect(SelfDelete.isDue(note, today: day(2026, 11, 1), calendar: calendar))
        #expect(!SelfDelete.isDue(note, today: day(2026, 10, 14, hour: 23), calendar: calendar))
    }

    /// Anything Leaf did not write the pair for means "keep the note".
    @Test(arguments: [
        ("0", "2026-10-01"), ("-3", "2026-10-01"), ("week", "2026-10-01"), ("7", "2026-02-30"),
        ("7", "15.10.2026"), ("7", "2026-10-1"), ("7", "+026-10-01"), ("7", "2026-+1-05"), ("+7", "2026-10-01"),
    ])
    func malformedKeysKeepTheNote(_ period: String, _ date: String) {
        let note = NoteText(parsing: "---\ndelete-after: \(period)\ndeletes: \(date)\n---\n")
        #expect(!SelfDelete.isDue(note, today: day(2027, 1, 1), calendar: calendar))
    }

    @Test func aDateAloneOrAPeriodAloneKeepsTheNote() {
        #expect(!SelfDelete.isDue(NoteText(parsing: "---\ndeletes: 2026-10-01\n---\n"), today: day(2027, 1, 1)))
        #expect(!SelfDelete.isDue(NoteText(parsing: "---\ndelete-after: 7\n---\n"), today: day(2027, 1, 1)))
    }

    @Test func aPinnedNoteIsNeverDue() {
        let note = NoteText(parsing: "---\npinned: true\ndelete-after: 1\ndeletes: 2026-10-01\n---\n")
        #expect(!SelfDelete.isDue(note, today: day(2027, 1, 1), calendar: calendar))
    }

    /// Review focus: a note written with CRLF keeps it, and everything else, byte for byte.
    @Test func crlfAndOtherKeysRoundTrip() {
        let file = "---\r\ntitle: \"Kept: as is\"\r\n---\r\nBody\r\n"
        let set = SelfDelete.setting(1, on: NoteText(parsing: file), today: day(2026, 10, 15), calendar: calendar)
        #expect(
            set.text == "---\r\ntitle: \"Kept: as is\"\r\ndelete-after: 1\r\ndeletes: 2026-10-16\r\n---\r\nBody\r\n")
        let renewed = SelfDelete.renewed(set, today: day(2026, 10, 20), calendar: calendar)
        #expect(
            renewed.text
                == "---\r\ntitle: \"Kept: as is\"\r\ndelete-after: 1\r\ndeletes: 2026-10-21\r\n---\r\nBody\r\n")
    }

    @Test func anEditOfANoteRenewsItsDay() {
        var note = Note(
            id: UUID(), url: URL(filePath: "/tmp/a.md"),
            text: NoteText(parsing: "---\ndelete-after: 7\ndeletes: 2000-01-01\n---\nbody"))
        note.renewSelfDelete(today: Date())
        #expect(SelfDelete.date(of: note.text).map { $0 > Date() } == true)
    }

    /// The day is written in Gregorian digits, whatever calendar the Mac is set to: read by another calendar, a day a
    /// month away was centuries ago, and the note went to the trash at once.
    @Test func theDayIsTheSameInEveryCalendar() {
        var buddhist = Calendar(identifier: .buddhist)
        buddhist.timeZone = calendar.timeZone
        let note = NoteText(parsing: "---\nid: 1\n---\nbody")
        let set = SelfDelete.setting(7, on: note, today: day(2026, 10, 15), calendar: buddhist)
        #expect(set["deletes"] == "2026-10-22")
        #expect(!SelfDelete.isDue(set, today: day(2026, 10, 21), calendar: buddhist))
        #expect(SelfDelete.isDue(set, today: day(2026, 10, 22), calendar: buddhist))
    }

    /// A period too long for the calendar must not make the note due today (review): past a hundred years it is
    /// malformed, and a day that cannot be worked out is left out.
    @Test func aHugePeriodKeepsTheNote() {
        let note = NoteText(parsing: "---\ndelete-after: 99999999999999\ndeletes: 2026-10-01\n---\n")
        #expect(SelfDelete.period(of: note) == nil)
        #expect(!SelfDelete.isDue(note, today: day(2027, 1, 1), calendar: calendar))
        #expect(SelfDelete.period(of: NoteText(parsing: "---\ndelete-after: 36500\n---\n")) == 36500)
    }
}
