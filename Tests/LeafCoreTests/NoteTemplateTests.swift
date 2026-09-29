// SPDX-License-Identifier: PolyForm-Noncommercial-1.0.0
// Copyright (c) 2026 qarge

import Foundation
import Testing

@testable import LeafCore

@Suite struct NoteTemplateTests {
    /// 2026-09-30 23:30 in Moscow, which is still the 30th there but already October 1st nowhere near.
    let date = Date(timeIntervalSince1970: 1_790_800_200)
    let moscow = TimeZone(identifier: "Europe/Moscow")!

    @Test func placeholdersAreFilledInAndTheRestIsKept() {
        let english = NoteTemplate.expand(
            "## {{weekday}}, {{date}} at {{time}}\n- [ ] {{unknown}}", at: date, locale: Locale(identifier: "en_GB"),
            timeZone: moscow)
        #expect(english == "## Wednesday, 30 September 2026 at 23:30\n- [ ] {{unknown}}")
        let russian = NoteTemplate.expand("{{date}}", at: date, locale: Locale(identifier: "ru_RU"), timeZone: moscow)
        #expect(russian.contains("2026") && russian.contains("30"))
        #expect(NoteTemplate.expand("plain", at: date) == "plain")
    }

    @Test func theDailyTitleIsTheLocalDate() {
        #expect(NoteTemplate.dailyTitle(for: date, timeZone: moscow) == "2026-09-30")
        #expect(NoteTemplate.dailyTitle(for: date, timeZone: TimeZone(identifier: "Asia/Tokyo")!) == "2026-10-01")
    }

    @Test func aDailyNoteIsItsHeadingAndTheTemplate() {
        #expect(NoteTemplate.dailyNote(template: "", at: date, timeZone: moscow) == "# 2026-09-30\n\n")
        #expect(
            NoteTemplate.dailyNote(template: "## Plans\n- ", at: date, timeZone: moscow)
                == "# 2026-09-30\n\n## Plans\n- ")
        #expect(
            NoteText(parsing: NoteTemplate.dailyNote(template: "", at: date, timeZone: moscow)).body.hasPrefix("# "))
    }
}
