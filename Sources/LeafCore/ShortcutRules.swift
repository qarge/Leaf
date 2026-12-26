// SPDX-License-Identifier: PolyForm-Noncommercial-1.0.0
// Copyright (c) 2026 qarge

/// The owner's rules for shortcuts (audit AP-7). System conflicts are found by the app, which can
/// ask macOS; everything else is decided here.
public enum ShortcutRules {
    /// What is wrong with `combo` as a shortcut of `scope`; empty when nothing is.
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
