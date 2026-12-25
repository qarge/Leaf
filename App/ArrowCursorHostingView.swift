// SPDX-License-Identifier: PolyForm-Noncommercial-1.0.0
// Copyright (c) 2026 qarge

import AppKit
import SwiftUI

/// A hosting view that keeps the arrow cursor, even where it floats over the text view. Not generic: Xcode 26.6's
/// optimizer crashed on the deinit of the generic form in Release builds for Intel (CI, 2026-10-01).
final class ArrowCursorHostingView: NSHostingView<AnyView> {
    /// False while the menu it holds fades out: a click goes to what is under it.
    var takesClicks = true

    override func resetCursorRects() {
        addCursorRect(bounds, cursor: .arrow)
    }

    /// The text view under the panel sets the I-beam as the pointer moves; this sets it back.
    override func cursorUpdate(with event: NSEvent) {
        NSCursor.arrow.set()
    }

    private var arrowArea: NSTrackingArea?

    /// Replaces only its own area: SwiftUI's hover tracking lives in areas this view also owns, and removing those
    /// left buttons without hover highlights until something (a scroll) made SwiftUI add them again.
    override func updateTrackingAreas() {
        super.updateTrackingAreas()
        if let arrowArea { removeTrackingArea(arrowArea) }
        let area = NSTrackingArea(
            rect: .zero, options: [.cursorUpdate, .mouseMoved, .activeAlways, .inVisibleRect], owner: self)
        addTrackingArea(area)
        arrowArea = area
    }

    override func mouseMoved(with event: NSEvent) {
        super.mouseMoved(with: event)  // SwiftUI follows the pointer through it
        NSCursor.arrow.set()
    }

    /// SwiftUI hit-tests only its controls, so a click on an icon, a label or the padding of the panel would fall
    /// through to the text underneath and move the caret. The panel takes every click inside it.
    override func hitTest(_ point: NSPoint) -> NSView? {
        guard takesClicks else { return nil }
        let hit = super.hitTest(point)
        guard hit == nil, let superview else { return hit }
        return bounds.contains(convert(point, from: superview)) ? self : nil
    }
}
