// SPDX-License-Identifier: PolyForm-Noncommercial-1.0.0
// Copyright (c) 2026 qarge

import AppKit
import LeafCore

/// Self-deleting notes (ADR-0017): Delete When Unused for a note, and the notes whose day has come going to the trash.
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
                Log.storage.error(
                    "Could not move a self-deleting note to the trash: \(error.localizedDescription, privacy: .private)"
                )
            }
        }
        if moved, mode == .gallery { await reloadGallery() }
    }
}
