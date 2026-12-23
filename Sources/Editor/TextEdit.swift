// SPDX-License-Identifier: PolyForm-Noncommercial-1.0.0
// Copyright (c) 2026 qarge

import Foundation

/// One replacement in the text and the selection to set after it. Applied as a single undoable edit.
struct TextEdit: Equatable {
    var range: NSRange
    var replacement: String
    var selection: NSRange
}
