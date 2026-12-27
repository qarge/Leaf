// SPDX-License-Identifier: PolyForm-Noncommercial-1.0.0
// Copyright (c) 2026 qarge

import AppKit
import Carbon.HIToolbox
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
    /// What waits until every key kept was handed on. Final: for a subclass's table the compiler spells
    /// a closure of the main actor another way than here, and Leaf would not link.
    private final var afterKeys: [@MainActor () -> Void] = []
    /// Esc and ⌘Q act at once although keys are held: while the notes folder opens, which on a disk that does not
    /// answer may never end.
    var leavesAtOnce = false

    override var canBecomeKey: Bool { true }

    // MARK: Keys pressed while a new note is on its way

    /// Keeps the keys pressed from now on until `releaseKeys`, so that what is typed right after New Note goes into the
    /// new note, in its order, and not into the one still being saved. The shortcuts wait too: ⌘V pastes among the text
    /// typed around it, and Esc hides the sheet after it.
    func holdKeys() { holds += 1 }

    /// Ends one `holdKeys`. From the run loop, not the main queue, as an alert (`presentAlert`): at a ⌘Q among the
    /// keys AppKit waits inside the call for the last save, which needs that queue. Keys pressed until then wait too.
    /// `afterwards` runs once all of them were handed on, those after another New Note among them too. Final, as
    /// `afterKeys`.
    final func releaseKeys(then afterwards: (@MainActor () -> Void)? = nil) {
        if let afterwards { afterKeys.append(afterwards) }
        // Holds the panel on purpose: the keys kept are always handed on.
        RunLoop.main.perform(inModes: [.default, .modalPanel]) { [self] in MainActor.assumeIsolated { handKeysOn() } }
    }

    /// After the last `holdKeys` ended, the keys kept go to what has the keyboard then: today's note may have come
    /// forward in its own window. A New Note among them holds the ones after it again.
    private func handKeysOn() {
        holds -= 1
        while holds == 0, !heldKeys.isEmpty {
            (NSApp.keyWindow as? SheetPanel ?? self).type(heldKeys.removeFirst())
        }
        guard holds == 0 else { return }
        let waiting = afterKeys
        afterKeys = []
        for afterwards in waiting { afterwards() }
    }

    /// Keys wait for a new note. Those pressed after a ⌘Q among them do not count: it is that quit which asks.
    var isHoldingKeys: Bool { holds > 0 && !heldKeys.isEmpty }

    /// A key as if it were pressed now, in this window.
    private func type(_ key: HeldKey) {
        if key.isShortcut, performShortcut(key.event) { return }
        super.sendEvent(key.event)
    }

    /// Whether a key pressed now is held.
    private func isHeld(_ event: NSEvent) -> Bool {
        guard holds > 0 else { return false }
        let keys = event.modifierFlags.intersection(.deviceIndependentFlagsMask).subtracting(.capsLock)
        // With ⌘ the Russian layout types Latin letters.
        let isLeaving =
            event.keyCode == UInt16(kVK_Escape) || keys == .command && event.characters?.lowercased() == "q"
        return !(leavesAtOnce && isLeaving)
    }

    // MARK: Events

    /// Every scroll in the sheet goes through `DirectScrolling`, never to the views: no glide after the fingers lift,
    /// no rubber band, a hard stop at both ends.
    override func sendEvent(_ event: NSEvent) {
        if event.type == .scrollWheel, DirectScrolling.handle(event, at: event.locationInWindow, in: self) { return }
        if event.type == .keyDown, isHeld(event) { return heldKeys.append(HeldKey(event: event, isShortcut: false)) }
        super.sendEvent(event)
    }

    override func performKeyEquivalent(with event: NSEvent) -> Bool {
        guard !isHeld(event) else {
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
