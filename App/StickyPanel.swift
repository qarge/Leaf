// SPDX-License-Identifier: PolyForm-Noncommercial-1.0.0
// Copyright (c) 2026 qarge

import AppKit

/// The panel of a note in its own window: ⌘W closes it, and so does ⌘Q while Leaf is not the active app, as ⌘Q hides
/// the sheet then (audit AP-10); every other key goes where it goes in the sheet.
final class StickyPanel: SheetPanel {
    /// Closes the note's window.
    var onDismiss: () -> Void = {}

    override func performKeyEquivalent(with event: NSEvent) -> Bool {
        let keys = event.modifierFlags.intersection(.deviceIndependentFlagsMask).subtracting(.capsLock)
        // With ⌘ the Russian layout types Latin letters; without modifiers, as `charactersIgnoringModifiers` gives
        // them, it types Cyrillic ones, and ⌘Q went on to quit Leaf.
        let key = event.characters?.lowercased()
        // `NSApp.isActive` is true too while this window has the keyboard over another app.
        if keys == .command, key == "w" || (key == "q" && !NSRunningApplication.current.isActive) {
            onDismiss()
            return true
        }
        return super.performKeyEquivalent(with: event)
    }
}
