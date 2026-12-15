// SPDX-License-Identifier: PolyForm-Noncommercial-1.0.0
// Copyright (c) 2026 qarge

import Foundation

extension Notification.Name {
    /// The sheet hid: menus, bubbles and cards over its screens close, so it never comes back with one open.
    static let sheetDidHide = Notification.Name("LeafSheetDidHide")
    /// A card came over a screen (`OverlayCard`): menus and bubbles under it close (dropdowns, info marks, the note's
    /// More and table menus), or their keys and clicks would answer under the dimming.
    static let cardDidShow = Notification.Name("LeafCardDidShow")
}
