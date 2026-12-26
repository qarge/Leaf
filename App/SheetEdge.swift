// SPDX-License-Identifier: PolyForm-Noncommercial-1.0.0
// Copyright (c) 2026 qarge

import Foundation

/// The edge the sheet slides in from.
enum SheetEdge: String {
    case left
    case right
    case top

    /// Where the sheet stands on screen, and where it slides from: just past the edge. It keeps its size, as far as
    /// the screen's working area allows, and is centred along the edge, a small margin in from it.
    func frames(for size: NSSize, in area: NSRect, margin: CGFloat = Look.Space.m) -> (shown: NSRect, hidden: NSRect) {
        let width = min(size.width, area.width - 2 * margin)
        let height = min(size.height, area.height - 2 * margin)
        var shown = NSRect(x: area.midX - width / 2, y: area.midY - height / 2, width: width, height: height)
        var hidden = shown
        switch self {
        case .left:
            shown.origin.x = area.minX + margin
            hidden.origin.x = area.minX - width - margin
        case .right:
            shown.origin.x = area.maxX - width - margin
            hidden.origin.x = area.maxX + margin
        case .top:
            shown.origin.y = area.maxY - height - margin
            hidden.origin.y = area.maxY + margin
        }
        if self != .top { hidden.origin.y = shown.origin.y }
        return (shown.integral, hidden.integral)
    }
}
