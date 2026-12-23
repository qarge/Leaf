// SPDX-License-Identifier: PolyForm-Noncommercial-1.0.0
// Copyright (c) 2026 qarge

/// What the main shortcut shows when the sheet is hidden.
enum SheetOpening: String {
    /// Wherever the sheet was when it was hidden: a note, the gallery (the trash, a notebook…), Settings.
    case lastPlace
    case lastNote
    case gallery
    case newNote
    case search
}
