// SPDX-License-Identifier: PolyForm-Noncommercial-1.0.0
// Copyright (c) 2026 qarge

import SwiftUI

/// What the strip above a note shows besides the outline: whether its More menu is open, and where its buttons are,
/// so the menus under them know their place and leave the buttons' own clicks alone.
@Observable
final class EditorToolbarModel {
    /// The More menu shows.
    var isMoreOpen = false
    /// Where the outline's button is.
    @ObservationIgnored let outlineAnchor = ViewAnchor()
    /// Where the More button is.
    @ObservationIgnored let moreAnchor = ViewAnchor()
}
