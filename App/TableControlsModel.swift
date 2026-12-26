// SPDX-License-Identifier: PolyForm-Noncommercial-1.0.0
// Copyright (c) 2026 qarge

import SwiftUI

/// The table button's state: whether its menu is open, and what a press does.
@Observable
final class TableControlsModel {
    /// The table's menu shows.
    var isOpen = false
    /// Opens or closes the menu.
    @ObservationIgnored var onToggle: () -> Void = {}
}
