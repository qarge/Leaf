// SPDX-License-Identifier: PolyForm-Noncommercial-1.0.0
// Copyright (c) 2026 qarge

import Foundation

/// Why a note could not be exported.
public enum ExportError: Error, Sendable {
    /// No PDF could be made in memory for the note.
    case couldNotRender
}
