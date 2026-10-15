// SPDX-License-Identifier: PolyForm-Noncommercial-1.0.0
// Copyright (c) 2026 qarge

import AppKit
import LeafCore
import SwiftUI

extension ActionMenu.Item {
    /// Delete When Unused, its choices unfolding under it (the owner's choice of 2026-10-15): never, or after a day,
    /// a week or a month without an edit. `deletes` is the day the note goes, shown under the name.
    static func deleteWhenUnused(days: Int?, deletes: Date?, choose: @escaping (Int?) -> Void) -> Self {
        let choices: [(days: Int?, title: LocalizedStringKey)] = [
            (nil, "Never"), (1, "After a Day"), (7, "After a Week"), (30, "After a Month"),
        ]
        return .init(
            title: "Delete When Unused", systemImage: "hourglass",
            unfolds: choices.map { choice in
                .init(title: choice.title, systemImage: "", checked: choice.days == days) { choose(choice.days) }
            },
            detail: deletes.map { Text("Goes to the trash on \($0, format: .dateTime.day().month(.wide))") })
    }
}

extension SheetController {
    /// Delete When Unused for a note: in its own window, in the sheet or neither, as pins and colours change.
    func setSelfDelete(of url: URL, after days: Int?) async {
        await change(url, failure: String(localized: "Leaf could not change the note")) {
            try await $0.setSelfDelete(after: days, for: $1)
        }
    }
}
