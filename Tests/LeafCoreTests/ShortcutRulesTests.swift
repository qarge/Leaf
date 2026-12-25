// SPDX-License-Identifier: PolyForm-Noncommercial-1.0.0
// Copyright (c) 2026 qarge

import Testing

@testable import LeafCore

/// The owner's rules for shortcuts (audit AP-7, 2026-09-26).
@Suite struct ShortcutRulesTests {
    private let space = 49, n = 45, b = 11, f5 = 96

    private func issues(
        _ key: Int, _ modifiers: ShortcutKeys.Modifiers, isFunctionKey: Bool = false, _ scope: ShortcutScope,
        others: [(title: String, keys: ShortcutKeys)] = []
    ) -> [ShortcutIssue] {
        ShortcutRules.issues(
            for: ShortcutKeys(key: key, modifiers: modifiers, isFunctionKey: isFunctionKey), scope: scope,
            others: others)
    }

    @Test func aGlobalShortcutNeedsAModifier() {
        #expect(issues(n, [], .global) == [.needsModifier])
        #expect(issues(n, [.shift], .global) == [.needsModifier], "Shift alone does not count")
        #expect(issues(f5, [], isFunctionKey: true, .global) == [.needsModifier], "not even an F key, everywhere")
        #expect(issues(n, [.control, .option], .global).isEmpty)
        #expect(issues(n, [.command], .global).isEmpty)
    }

    @Test func optionAloneIsAllowedWithAWarning() {
        let found = issues(space, [.option], .global)
        #expect(found == [.optionOnly], "⌥Space, the default, stays allowed")
        #expect(!found.contains { $0.blocks })
        #expect(issues(n, [.option, .shift], .global) == [.optionOnly])
    }

    @Test func anInSheetShortcutNeedsCommandControlOrAnFKey() {
        #expect(issues(b, [.option], .inSheet) == [.needsCommandOrControl], "⌥B types ∫")
        #expect(issues(b, [], .inSheet) == [.needsCommandOrControl])
        #expect(issues(b, [.shift, .option], .inSheet) == [.needsCommandOrControl])
        #expect(issues(b, [.command], .inSheet).isEmpty)
        #expect(issues(b, [.control, .shift], .inSheet).isEmpty)
        #expect(issues(f5, [], isFunctionKey: true, .inSheet).isEmpty, "an F key types nothing")
    }

    @Test func twoLeafActionsCannotShareKeys() {
        let taken = [
            (title: "New note", keys: ShortcutKeys(key: n, modifiers: [.control, .option], isFunctionKey: false))
        ]
        let found = issues(n, [.control, .option], .global, others: taken)
        #expect(found == [.alreadyUsed(by: "New note")])
        #expect(found.allSatisfy { $0.blocks })
        #expect(issues(n, [.command, .option], .global, others: taken).isEmpty, "other modifiers are other keys")
        #expect(
            issues(
                n, [.command], .inSheet,
                others: [(title: "All notes", keys: ShortcutKeys(key: n, modifiers: [.command], isFunctionKey: false))])
                == [
                    .alreadyUsed(by: "All notes")
                ])
    }

    /// A global action and an in-sheet one share a title: the one with the keys still counts (PROGRESS item 27).
    @Test func actionsWithOneTitleAllCount() {
        let global = ShortcutKeys(key: n, modifiers: [.control, .option], isFunctionKey: false)
        let inSheet = ShortcutKeys(key: n, modifiers: [.command], isFunctionKey: false)
        let others = [(title: "All notes", keys: global), (title: "All notes", keys: inSheet)]
        #expect(issues(n, [.control, .option], .global, others: others) == [.alreadyUsed(by: "All notes")])
        #expect(issues(n, [.command], .inSheet, others: others) == [.alreadyUsed(by: "All notes")])
    }

    @Test func aShortcutThatCannotWorkBlocksAndADoubtfulOneOnlyWarns() {
        #expect(ShortcutIssue.needsModifier.blocks)
        #expect(ShortcutIssue.needsCommandOrControl.blocks)
        #expect(ShortcutIssue.alreadyUsed(by: "x").blocks)
        #expect(!ShortcutIssue.optionOnly.blocks)
        #expect(!ShortcutIssue.takenBySystem.blocks)
    }
}
