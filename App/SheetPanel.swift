// SPDX-License-Identifier: PolyForm-Noncommercial-1.0.0
// Copyright (c) 2026 qarge

import AppKit
import Editor

/// The floating sheet. It never activates the app, so it can appear over any app, including full-screen ones.
class SheetPanel: NSPanel {
    override var canBecomeKey: Bool { true }

    /// Every scroll in the sheet goes through `DirectScrolling`, never to the views: no glide after the fingers lift,
    /// no rubber band, a hard stop at both ends.
    override func sendEvent(_ event: NSEvent) {
        if event.type == .scrollWheel, DirectScrolling.handle(event, at: event.locationInWindow, in: self) { return }
        super.sendEvent(event)
    }

    override func performKeyEquivalent(with event: NSEvent) -> Bool {
        // The app stays inactive, so ⌘C, ⌘V, ⌘Z… must be routed to the main menu from here.
        super.performKeyEquivalent(with: event) || (NSApp.mainMenu?.performKeyEquivalent(with: event) ?? false)
    }
}
