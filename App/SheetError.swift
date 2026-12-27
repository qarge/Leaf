// SPDX-License-Identifier: PolyForm-Noncommercial-1.0.0
// Copyright (c) 2026 qarge

import Foundation

/// A failure of the sheet's own work, said in Leaf's words (CV-5.2).
enum SheetError: LocalizedError, Sendable {
    /// Another notebook or folder in the notes folder already has the name chosen.
    case notebookNameTaken
    /// The name chosen for a notebook is that of a folder Leaf keeps in the notes folder: the pictures', the archive.
    case notebookNameReserved
    /// The note a link, a reminder or a Spotlight result names is not among the notes folder's notes: an archived
    /// one is not looked for.
    case noteNotFound
    /// Work that needs the notes folder asked before it was open.
    case noNotesFolder
    /// This Mac's Secure Enclave cannot make a note's Touch ID key: the Mac has no identifier, or the key no guard.
    case enclaveUnavailable

    var errorDescription: String? {
        switch self {
        case .notebookNameTaken: String(localized: "A notebook or folder with that name already exists.")
        case .notebookNameReserved: String(localized: "Leaf uses a folder with that name itself. Choose another name.")
        case .noNotesFolder: String(localized: "The notes folder is not open yet.")
        case .enclaveUnavailable:
            String(localized: "Touch ID needs this Mac’s Secure Enclave, which Leaf cannot use here.")
        case .noteNotFound:
            String(
                localized:
                    "The note is not among the notes. It may be in the archive, in the trash or in another notes folder."
            )
        }
    }
}
