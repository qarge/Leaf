// SPDX-License-Identifier: PolyForm-Noncommercial-1.0.0
// Copyright (c) 2026 qarge

import SwiftUI

/// "5 minutes ago" for the last week, then the date. Kept current while it is on screen. A row lines its dates up
/// at the right; a tile starts its date at the left, under the text above it.
struct RelativeDateText: View {
    let date: Date
    var alignment = Alignment.trailing

    var body: some View {
        TimelineView(.everyMinute) { timeline in
            Text(Self.label(for: date, now: timeline.date))
                .font(.leafCaption)
                .foregroundStyle(Look.faint)
                .lineLimit(1)
                .frame(width: 92, alignment: alignment)
        }
    }

    static func label(for date: Date, now: Date) -> String {
        guard now.timeIntervalSince(date) >= 7 * 86_400 else {
            return date.formatted(.relative(presentation: .named))
        }
        let sameYear = Calendar.current.isDate(date, equalTo: now, toGranularity: .year)
        return sameYear
            ? date.formatted(.dateTime.day().month(.abbreviated))
            : date.formatted(.dateTime.day().month(.abbreviated).year())
    }
}
