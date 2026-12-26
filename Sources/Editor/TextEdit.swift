// SPDX-License-Identifier: PolyForm-Noncommercial-1.0.0
// Copyright (c) 2026 qarge

import Foundation

/// One replacement in the text and the selection to set after it. Applied as a single undoable edit.
struct TextEdit: Equatable {
    /// What is replaced, in the text before the edit.
    var range: NSRange
    /// What comes in its place.
    var replacement: String
    /// The selection afterwards, in the text after the edit.
    var selection: NSRange
}
