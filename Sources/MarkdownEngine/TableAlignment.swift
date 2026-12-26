// SPDX-License-Identifier: PolyForm-Noncommercial-1.0.0
// Copyright (c) 2026 qarge

/// How a table column lines its cells up, from the delimiter row (`:---`, `:---:`, `---:`).
public enum TableAlignment: Hashable, Sendable {
    case none
    case left
    case center
    case right
}
