// SPDX-License-Identifier: PolyForm-Noncommercial-1.0.0
// Copyright (c) 2026 qarge

import Foundation

/// One suggestion: the row the list shows and the text it types.
struct Suggestion: Equatable, Sendable {
    let label: String
    let insert: String
}
