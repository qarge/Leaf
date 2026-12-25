// SPDX-License-Identifier: PolyForm-Noncommercial-1.0.0
// Copyright (c) 2026 qarge

import Foundation

/// Why the store left a note, or its journal, as it was.
public enum NoteStoreError: Error, Equatable, Sendable {
    /// The file is not valid UTF-8; Leaf does not edit it, so no bytes can be lost in decoding.
    case notUTF8(URL)
    /// Only notes already in the trash can be deleted for good.
    case notInTrash(URL)
    /// Notes move only into the notes folder or one of its notebooks, never the archive, the trash or pictures.
    case notANotebook(URL)
    /// The note is sealed on disk and this would write it in plain text: only `removeEncryption` does that.
    case locked(URL)
    /// A file in the recovery journal cannot be read. It may hold a note's unsaved text, so no note moves until it can
    /// be read, or until someone moves the file out of the journal's folder.
    case unreadableJournalEntry(URL)
    /// The held-back list cannot be read or written now, so a save that would unlink plain originals writes nothing:
    /// an original is never unlinked without a record of it (final review, residual 1).
    case heldBackListUnavailable
    /// The file is in neither this store's notes folder nor its archive, so the store never moves it: a note of
    /// another folder would leave that folder for this one's trash, archive or notebooks.
    case notInStore(URL)
}

extension NoteStoreError: LocalizedError {
    /// The words for a case the person has to act on; the app says the others in its own words. They live in the
    /// app's catalog: `String(localized:)` reads the main bundle.
    public var errorDescription: String? {
        switch self {
        case .unreadableJournalEntry(let file):
            String(
                localized:
                    "A file in Leaf’s recovery journal cannot be read: “\(file.path)”. It may hold a note’s unsaved text, so no note moves until Leaf can read it. Move the file out of that folder, to the Desktop for example, and notes move again.",
                comment: "A move failed; the argument is the full path of the journal file to move away by hand")
        case .notUTF8:
            String(localized: "This file is not UTF-8 text, so Leaf leaves it untouched.")
        case .notInTrash, .notANotebook, .locked, .notInStore, .heldBackListUnavailable:
            nil
        }
    }
}
