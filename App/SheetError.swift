// SPDX-License-Identifier: PolyForm-Noncommercial-1.0.0
// Copyright (c) 2026 qarge

import Foundation

/// A failure of the sheet's own work, said in Leaf's words (CV-5.2).
enum SheetError: LocalizedError, Sendable {
    /// Another notebook or folder in the notes folder already has the name chosen.
    case notebookNameTaken

    var errorDescription: String? {
        switch self {
        case .notebookNameTaken: String(localized: "A notebook or folder with that name already exists.")
        }
    }
}
