// SPDX-License-Identifier: PolyForm-Noncommercial-1.0.0
// Copyright (c) 2026 qarge

import AppKit
import CoreSpotlight
import LeafCore
import UniformTypeIdentifiers

/// The notes in macOS Spotlight: title, text and date, keyed by the file's path, so a choice there opens the file
/// (`AppDelegate` gets it as a `CSSearchableItemActionType` activity). The index is a cache: it is rebuilt from the
/// notes folder a few seconds after the folder last changed, and emptied when the setting is off.
final class SpotlightIndex {
    /// How long after a change the index is made again, so a burst of saves makes it once.
    private static let reloadDelay = Duration.seconds(3)

    private var pending: Task<Void, Never>?

    /// Indexes the notes in `store` again, a moment after the last change.
    // ponytail: rebuilds the whole index on every change; per-file updates if large folders make it slow.
    func reload(from store: NoteStore) {
        // UI tests and manual checks share the index with the installed Leaf: they must not replace the owner's notes
        // in Spotlight with their temporary ones (audit SEC-6).
        guard !Preferences.isTestingRun else { return }
        pending?.cancel()
        pending = Task {
            try? await Task.sleep(for: Self.reloadDelay)  // cancelled, it is checked for next
            guard !Task.isCancelled else { return }
            guard Preferences.isOn(Preferences.showInSpotlight, byDefault: Preferences.showsInSpotlightByDefault) else {
                return await Self.clear()
            }
            let items = await store.allSummaries().map(Self.item)
            guard !Task.isCancelled else { return }
            await Self.clear()
            do {
                try await CSSearchableIndex.default().indexSearchableItems(items)
            } catch {
                Log.spotlight.error("Could not index the notes: \(error.localizedDescription, privacy: .private)")
            }
        }
    }

    private static func clear() async {
        // What stays is out of date, not lost: the next change clears the index again.
        try? await CSSearchableIndex.default().deleteAllSearchableItems()
    }

    private static func item(_ note: NoteSummary) -> CSSearchableItem {
        let attributes = CSSearchableItemAttributeSet(contentType: .text)
        attributes.title = note.title
        attributes.contentDescription = note.preview
        attributes.textContent = note.body
        attributes.contentCreationDate = note.created
        attributes.contentModificationDate = note.modified
        return CSSearchableItem(uniqueIdentifier: note.url.path, domainIdentifier: "notes", attributeSet: attributes)
    }
}
