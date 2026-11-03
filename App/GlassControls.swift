// SPDX-License-Identifier: PolyForm-Noncommercial-1.0.0
// Copyright (c) 2026 qarge

import LeafCore
import SwiftUI

extension Notification.Name {
    /// The sheet hid: menus, bubbles and cards over its screens close, so it never comes back with one open.
    static let sheetDidHide = Notification.Name("LeafSheetDidHide")
}
