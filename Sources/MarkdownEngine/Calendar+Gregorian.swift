// SPDX-License-Identifier: PolyForm-Noncommercial-1.0.0
// Copyright (c) 2026 qarge

import Foundation

extension Calendar {
    /// The Gregorian calendar in this one's time zone. A date in a note's text is written in its digits, the same on
    /// every Mac: `Calendar.current` counts years as the person's Mac is set to, 2569 for 2026 in the Buddhist one.
    public var gregorian: Calendar {
        var gregorian = Calendar(identifier: .gregorian)
        gregorian.timeZone = timeZone
        return gregorian
    }
}
