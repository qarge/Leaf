// SPDX-License-Identifier: PolyForm-Noncommercial-1.0.0
// Copyright (c) 2026 qarge

/// What is wrong with a shortcut.
public enum ShortcutIssue: Equatable, Sendable {
    /// A global shortcut with no ⌘, ⌃ or ⌥ would take a plain key away from every app.
    case needsModifier
    /// Inside the sheet, ⌥ or Shift with a key types a character, so a command needs ⌘ or ⌃ (or an F key).
    case needsCommandOrControl
    /// Another Leaf action already has these keys.
    case alreadyUsed(by: String)
    /// ⌥ without ⌘ or ⌃: allowed, but those keys also type characters in other apps.
    case optionOnly
    /// macOS uses these keys itself, so they may never reach Leaf.
    case takenBySystem

    /// Whether the shortcut is refused, rather than kept with a warning.
    public var blocks: Bool {
        switch self {
        case .needsModifier, .needsCommandOrControl, .alreadyUsed: true
        case .optionOnly, .takenBySystem: false
        }
    }
}
