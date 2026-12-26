// SPDX-License-Identifier: PolyForm-Noncommercial-1.0.0
// Copyright (c) 2026 qarge

import Foundation
import Testing

@testable import LeafCore

@Suite struct DateStampTests {
    /// 2026-01-05 21:04:09 UTC, the next day in Moscow.
    private let date = Date(timeIntervalSince1970: 1_767_647_049)
    private let moscow: TimeZone

    init() throws { moscow = try Calendar.moscow().timeZone }

    @Test func eachFormHasItsOwnFixedDigits() {
        #expect(DateStamp.day(date, in: .gmt) == "2026-01-05")
        #expect(DateStamp.minute(date, in: .gmt) == "2026-01-05 21.04")
        #expect(DateStamp.second(date, in: .gmt) == "2026-01-05 21.04.09")
        #expect(DateStamp.moment(date) == "2026-01-05T21:04:09Z")
    }

    @Test func aNameTakesTheLocalDayAndCountsMidnightAsZero() {
        #expect(DateStamp.day(date, in: moscow) == "2026-01-06")
        #expect(DateStamp.minute(date, in: moscow) == "2026-01-06 00.04")
    }

    @Test func aMomentReadsBackAndAnythingElseIsNoDate() {
        #expect(DateStamp.date(ofMoment: DateStamp.moment(date)) == date)
        #expect(DateStamp.date(ofMoment: "yesterday") == nil)
    }
}
