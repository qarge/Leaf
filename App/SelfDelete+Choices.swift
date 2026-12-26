// SPDX-License-Identifier: PolyForm-Noncommercial-1.0.0
// Copyright (c) 2026 qarge

import Foundation
import LeafCore

/// How the app words the periods of a self-deleting note (ADR-0017).
extension SelfDelete {
    /// The choices of Delete When Unused, in the menu bar and in a note's menus: the days without an edit, nil for
    /// never.
    static var choices: [(title: String, days: Int?)] {
        [
            (String(localized: "Never"), nil), (String(localized: "After a Day"), 1),
            (String(localized: "After a Week"), 7), (String(localized: "After a Month"), 30),
        ]
    }
}
