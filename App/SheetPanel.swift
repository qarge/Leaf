// SPDX-License-Identifier: PolyForm-Noncommercial-1.0.0
// Copyright (c) 2026 qarge

import AppKit
import Editor

/// The floating sheet. It never activates the app, so it can appear over any app, including full-screen ones.
class SheetPanel: NSPanel {
    /// A key kept back while a new note is on its way.
    private struct HeldKey {
        let event: NSEvent
        /// AppKit offered it as a shortcut first, as it does keys pressed with ⌘.
        let isShortcut: Bool
    }

    /// How many new notes are on their way (`holdKeys`).
    private var holds = 0
    private var heldKeys: [HeldKey] = []

    override var canBecomeKey: Bool { true }

    // MARK: Keys pressed while a new note is on its way

    /// Keeps the keys pressed from now on until `releaseKeys`, so that what is typed right after New Note goes into the
    /// new note, in its order, and not into the one still being saved. The shortcuts wait too: ⌘V pastes among the text
    /// typed around it, and Esc hides the sheet after it.
    func holdKeys() { holds += 1 }

    /// Ends one `holdKeys`; after the last one the keys kept go to what has the keyboard then.
    func releaseKeys() {
        holds -= 1
        if holds == 0 { typeHeldKeys() }
    }

    /// Hands the keys kept so far to what has the keyboard now: before Leaf quits, or they would be lost.
    func typeHeldKeys() {
        let keys = heldKeys
        heldKeys = []
        for key in keys where !(key.isShortcut && performShortcut(key.event)) { super.sendEvent(key.event) }
    }

    // MARK: Events

    /// Every scroll in the sheet goes through `DirectScrolling`, never to the views: no glide after the fingers lift,
    /// no rubber band, a hard stop at both ends.
    override func sendEvent(_ event: NSEvent) {
        if event.type == .scrollWheel, DirectScrolling.handle(event, at: event.locationInWindow, in: self) { return }
        if event.type == .keyDown, holds > 0 { return heldKeys.append(HeldKey(event: event, isShortcut: false)) }
        super.sendEvent(event)
    }

    override func performKeyEquivalent(with event: NSEvent) -> Bool {
        guard holds == 0 else {
            heldKeys.append(HeldKey(event: event, isShortcut: true))
            return true
        }
        return performShortcut(event)
    }

    /// The app stays inactive, so ⌘C, ⌘V, ⌘Z… must be routed to the main menu from here.
    private func performShortcut(_ event: NSEvent) -> Bool {
        super.performKeyEquivalent(with: event) || (NSApp.mainMenu?.performKeyEquivalent(with: event) ?? false)
    }
}
