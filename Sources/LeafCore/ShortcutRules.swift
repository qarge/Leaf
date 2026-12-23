// SPDX-License-Identifier: PolyForm-Noncommercial-1.0.0
// Copyright (c) 2026 qarge

/// A key with its modifiers, independent of the shortcut library, so the rules can be tested here.
public struct ShortcutKeys: Hashable, Sendable {
    public struct Modifiers: OptionSet, Hashable, Sendable {
        public let rawValue: Int
        public init(rawValue: Int) { self.rawValue = rawValue }
        public static let command = Self(rawValue: 1 << 0)
        public static let control = Self(rawValue: 1 << 1)
        public static let option = Self(rawValue: 1 << 2)
        public static let shift = Self(rawValue: 1 << 3)
    }

    /// The Carbon key code.
    public var key: Int
    public var modifiers: Modifiers
    /// F1…F20, which type nothing.
    public var isFunctionKey: Bool

    public init(key: Int, modifiers: Modifiers, isFunctionKey: Bool) {
        self.key = key
        self.modifiers = modifiers
        self.isFunctionKey = isFunctionKey
    }
}

/// Global shortcuts work in every app; in-sheet ones are menu commands of the sheet.
public enum ShortcutScope: Sendable {
    case global
    case inSheet
}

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

/// The owner's rules for shortcuts (audit AP-7, 2026-09-26). System conflicts are found by the app, which can
/// ask macOS; everything else is decided here.
public enum ShortcutRules {
    /// - Parameter others: every other Leaf action's title and keys. A list, not keyed by title: a global action and an
    ///   in-sheet one can share a title ("Show Gallery"), and keyed by it, one hid the other.
    public static func issues(
        for combo: ShortcutKeys, scope: ShortcutScope, others: [(title: String, keys: ShortcutKeys)]
    ) -> [ShortcutIssue] {
        var found: [ShortcutIssue] = []
        let modifiers = combo.modifiers
        switch scope {
        case .global:
            if modifiers.isDisjoint(with: [.command, .control, .option]) {
                found.append(.needsModifier)
            } else if modifiers.isDisjoint(with: [.command, .control]) {
                found.append(.optionOnly)
            }
        case .inSheet:
            if !combo.isFunctionKey, modifiers.isDisjoint(with: [.command, .control]) {
                found.append(.needsCommandOrControl)
            }
        }
        if let owner = others.filter({ $0.keys == combo }).map(\.title).sorted().first {
            found.append(.alreadyUsed(by: owner))
        }
        return found
    }
}
