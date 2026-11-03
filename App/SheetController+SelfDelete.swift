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
                .init(title: choice.title, systemImage: "", isChecked: choice.days == days) { choose(choice.days) }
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

    /// Self-deleting notes whose day has come go to the trash. Run when the notes folder opens, every 30 minutes and
    /// when the Mac wakes. A note open in the sheet or in its own window, or on its way there, waits for a later
    /// check; the store reads each file again before moving it, so an edit saved meanwhile keeps the note.
    func trashSelfDeletedNotes() async {
        guard let store else { return }
        let today = Date()
        var moved = false
        for summary in await store.allSummaries()
        where !summary.pinned && (summary.deletes.map { $0 <= today } ?? false) {
            let path = summary.url.resolvingSymlinksInPath().path
            guard self.store === store, sticky(showing: summary.url) == nil, !notesOpening.contains(path),
                path != note?.url.resolvingSymlinksInPath().path
            else { continue }
            do {
                if try await store.trashIfDue(summary.url, today: today) != nil { moved = true }
            } catch {
                Log.app.error(
                    "Could not move a self-deleting note to the trash: \(error.localizedDescription, privacy: .private)"
                )
            }
        }
        if moved, mode == .gallery { await reloadGallery() }
    }
}
