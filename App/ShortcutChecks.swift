// SPDX-License-Identifier: PolyForm-Noncommercial-1.0.0
// Copyright (c) 2026 qarge

import Carbon.HIToolbox
import KeyboardShortcuts
import LeafCore
import SwiftUI

/// The owner's shortcut rules (audit AP-7) applied to KeyboardShortcuts names: `ShortcutRules` decides, this adds
/// what only the app can know (Leaf's other shortcuts, the ones macOS keeps for itself) and the words.
extension KeyboardShortcuts.Name {
    /// Every Leaf shortcut with the rules it follows.
    static var everyAction: [(name: Self, title: LocalizedStringResource, scope: ShortcutScope)] {
        global.map { ($0.name, $0.title, ShortcutScope.global) }
            + (inSheet + writing + finding).map { ($0.name, $0.title, ShortcutScope.inSheet) }
    }

    var scope: ShortcutScope { Self.global.contains { $0.name == self } ? .global : .inSheet }

    /// What is wrong with `shortcut` for this action, or with the one it has now.
    func issues(for shortcut: KeyboardShortcuts.Shortcut? = nil) -> [ShortcutIssue] {
        guard let shortcut = shortcut ?? KeyboardShortcuts.getShortcut(for: self) else { return [] }
        return issues(for: shortcut, taken: Self.takenShortcuts())
    }

    /// What is wrong with every action's shortcut. Each shortcut is read once, not once per other action, so a
    /// screen listing all of them stays quick to draw.
    static func everyIssue() -> [Self: [ShortcutIssue]] {
        let taken = takenShortcuts()
        var found: [Self: [ShortcutIssue]] = [:]
        for item in taken { found[item.name] = item.name.issues(for: item.shortcut, taken: taken) }
        return found
    }

    /// Every action that has a shortcut, with it and the action's title.
    private static func takenShortcuts() -> [(name: Self, title: String, shortcut: KeyboardShortcuts.Shortcut)] {
        everyAction.compactMap { item in
            KeyboardShortcuts.getShortcut(for: item.name).map { (item.name, String(localized: item.title), $0) }
        }
    }

    private func issues(
        for shortcut: KeyboardShortcuts.Shortcut,
        taken: [(name: Self, title: String, shortcut: KeyboardShortcuts.Shortcut)]
    ) -> [ShortcutIssue] {
        var others: [String: ShortcutKeys] = [:]
        for item in taken where item.name != self { others[item.title] = ShortcutKeys(item.shortcut) }
        var found = ShortcutRules.issues(for: ShortcutKeys(shortcut), scope: scope, others: others)
        if scope == .global, shortcut.isTakenBySystem { found.append(.takenBySystem) }
        return found
    }

    /// For the recorder: refuses what the rules refuse, with the reason.
    func validation(_ shortcut: KeyboardShortcuts.Shortcut) -> KeyboardShortcuts.ValidationResult {
        guard let blocking = issues(for: shortcut).first(where: \.blocks) else { return .allow }
        return .disallow(reason: "\(blocking.message)")
    }
}

extension ShortcutKeys {
    init(_ shortcut: KeyboardShortcuts.Shortcut) {
        let flags = shortcut.modifiers
        var modifiers: Modifiers = []
        if flags.contains(.command) { modifiers.insert(.command) }
        if flags.contains(.control) { modifiers.insert(.control) }
        if flags.contains(.option) { modifiers.insert(.option) }
        if flags.contains(.shift) { modifiers.insert(.shift) }
        self.init(
            key: shortcut.carbonKeyCode, modifiers: modifiers,
            isFunctionKey: Self.functionKeys.contains(shortcut.carbonKeyCode))
    }

    /// F1…F20: they type nothing, so they may stand alone inside the sheet.
    static let functionKeys: Set<Int> = [
        kVK_F1, kVK_F2, kVK_F3, kVK_F4, kVK_F5, kVK_F6, kVK_F7, kVK_F8, kVK_F9, kVK_F10, kVK_F11, kVK_F12, kVK_F13,
        kVK_F14, kVK_F15, kVK_F16, kVK_F17, kVK_F18, kVK_F19, kVK_F20,
    ]
}

extension ShortcutIssue {
    var message: String {
        switch self {
        case .needsModifier:
            String(localized: "A shortcut that works in every app needs ⌘, ⌃ or ⌥.")
        case .needsCommandOrControl:
            String(localized: "Inside the sheet, use ⌘ or ⌃ (or an F key): ⌥ or ⇧ with a key types a character.")
        case .alreadyUsed(let action):
            String(localized: "Already used for “\(action)”.")
        case .optionOnly:
            String(localized: "⌥ keys also type characters in other apps; Leaf takes this one everywhere.")
        case .takenBySystem:
            String(localized: "macOS uses this shortcut itself, so it may not reach Leaf.")
        }
    }
}
