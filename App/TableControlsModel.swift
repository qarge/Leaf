// SPDX-License-Identifier: PolyForm-Noncommercial-1.0.0
// Copyright (c) 2026 qarge

import SwiftUI

/// The table button's state: whether its menu is open, and what a press does.
@Observable
final class TableControlsModel {
    var isOpen = false
    @ObservationIgnored var onToggle: () -> Void = {}
}
