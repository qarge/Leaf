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
    private var pending: Task<Void, Never>?

    // ponytail: rebuilds the whole index on every change; per-file updates if large folders make it slow.
    func refresh(from store: NoteStore) {
        #if DEBUG
            // UI tests and manual checks share the bundle ID, and so the index, with the installed Leaf: they must
            // not replace the owner's notes in Spotlight with their temporary ones (audit SEC-6).
            if UserDefaults.standard.string(forKey: Preferences.recoveryFolderPath) != nil { return }
        #endif
        pending?.cancel()
        pending = Task {
            try? await Task.sleep(for: .seconds(3))
            guard !Task.isCancelled else { return }
            guard Preferences.isOn(Preferences.showInSpotlight) else { return await Self.clear() }
            let items = await store.allSummaries().map(Self.item)
            guard !Task.isCancelled else { return }
            await Self.clear()
            do {
                try await CSSearchableIndex.default().indexSearchableItems(items)
            } catch {
                Log.app.error("Spotlight indexing failed: \(error.localizedDescription, privacy: .private)")
            }
        }
    }

    private static func clear() async {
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
