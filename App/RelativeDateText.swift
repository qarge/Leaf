// SPDX-License-Identifier: PolyForm-Noncommercial-1.0.0
// Copyright (c) 2026 qarge

import LeafCore
import SwiftUI

/// "5 minutes ago" for the last week, then the date. Kept current while it is on screen. A row lines its dates up
/// at the right; a tile starts its date at the left, under the text above it.
struct RelativeDateText: View {
    /// Every date's width, in points, so the dates of a list line up (DS-3.19).
    private static let width: CGFloat = 92
    /// How long a date reads as relative ("5 minutes ago"), in seconds: a week.
    private static let relativeFor = 7 * TimeInterval.day

    /// The date shown.
    let date: Date
    /// Where the text stands in its width.
    var alignment = Alignment.trailing

    var body: some View {
        TimelineView(.everyMinute) { timeline in
            Text(Self.label(for: date, now: timeline.date))
                .font(.leafCaption)
                .foregroundStyle(Look.faint)
                .lineLimit(1)
                .frame(width: Self.width, alignment: alignment)
        }
    }

    /// `date` as it reads at `now`.
    static func label(for date: Date, now: Date) -> String {
        guard now.timeIntervalSince(date) >= relativeFor else {
            return date.formatted(.relative(presentation: .named))
        }
        let isSameYear = Calendar.current.isDate(date, equalTo: now, toGranularity: .year)
        return isSameYear
            ? date.formatted(.dateTime.day().month(.abbreviated))
            : date.formatted(.dateTime.day().month(.abbreviated).year())
    }
}
