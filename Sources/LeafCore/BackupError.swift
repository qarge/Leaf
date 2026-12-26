// SPDX-License-Identifier: PolyForm-Noncommercial-1.0.0
// Copyright (c) 2026 qarge

import Foundation

/// Why a backup or a restore did not happen.
public enum BackupError: Error, Equatable, Sendable {
    /// The backups folder lies inside the notes folder or the archive, so backups would copy themselves.
    case insideNotes(URL)
    /// A folder under the notes or the archive could not be read, so nothing was copied or restored.
    case unreadable(URL)
    /// The note being written could not be saved, so a restore does not start: it could write over that text.
    case notSavedFirst
}

extension BackupError: LocalizedError {
    /// The words for each case, from the app's catalog, as `NoteStoreError`'s. The two that start in lower case end
    /// the app's sentence ("Leaf could not make the backup: …").
    public var errorDescription: String? {
        switch self {
        case .unreadable(let folder):
            String(
                localized: "The folder “\(folder.path)” cannot be read.",
                comment: "A backup or a restore stopped; the argument is the full path of the folder")
        case .insideNotes:
            String(
                localized: "the backup folder is inside the notes folder. Choose another one.",
                comment: "Ends “Leaf could not make the backup: …”")
        case .notSavedFirst:
            String(
                localized: "the note you are writing could not be saved first. Nothing was changed.",
                comment: "Ends “Leaf could not restore the notes: …”")
        }
    }
}
