// SPDX-License-Identifier: PolyForm-Noncommercial-1.0.0
// Copyright (c) 2026 qarge

/// Where the sheet appears.
enum SheetPlacement: String {
    case whereLeft
    case pointerScreen
    /// Slides in from an edge of the screen with the pointer, and back out when hidden.
    case edge
}
