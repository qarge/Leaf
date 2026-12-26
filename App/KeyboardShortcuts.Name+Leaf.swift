// SPDX-License-Identifier: PolyForm-Noncommercial-1.0.0
// Copyright (c) 2026 qarge

import Carbon.HIToolbox
import KeyboardShortcuts
import LeafCore
import SwiftUI

// MARK: Names

/// Leaf's shortcuts. The main one is ⌥Space; the other global ones are ⌃⌥ with a letter.
extension KeyboardShortcuts.Name {
    // Global shortcuts work from any app, so each one is taken from every other app. The main one is ⌥Space; the
    // others are ⌃⌥ with a letter, which types nothing anywhere (the owner's choice, 2026-10-06; from 2026-10-02 they
    // had none). What is used with the sheet in front is an in-sheet shortcut instead.

    /// ⌥Space is free on most Macs: Spotlight has ⌘Space, input sources ⌃Space. It gives up typing a non-breaking
    /// space with ⌥Space, which few people use.
    static let toggleSheet = Self("toggleSheet", initial: .init(.space, modifiers: [.option]))
    /// A new note, from any app.
    static let newNote = Self("newNote", initial: .init(.n, modifiers: [.control, .option]))
    /// The gallery, from any app.
    static let gallery = Self("gallery", initial: .init(.g, modifiers: [.control, .option]))
    /// Today's note, `2026-09-30`, started from the daily template.
    static let todaysNote = Self("todaysNote", initial: .init(.d, modifiers: [.control, .option]))

    // Shortcuts inside the sheet: key equivalents of menu items, changeable too. They never become global, because
    // KeyboardShortcuts only registers names that have handlers.

    /// A new note.
    static let sheetNewNote = Self("sheetNewNote", initial: .init(.n, modifiers: [.command]))
    /// Today's note.
    static let sheetTodaysNote = Self("sheetTodaysNote", initial: .init(.d, modifiers: [.command]))
    /// Fills the screen's working area, and restores the previous size on the next press: ⌃⌘F, the keys Mac apps
    /// give full screen, which the sheet does not have. Global with ⌃⌥M until 2026-10-02, under the same name.
    static let maximizeSheet = Self("maximizeSheet", initial: .init(.f, modifiers: [.control, .command]))
    /// The gallery, and back to the note.
    static let sheetGallery = Self("sheetGallery", initial: .init(.o, modifiers: [.command]))
    /// The gallery with its search open.
    static let sheetSearch = Self("sheetSearch", initial: .init(.p, modifiers: [.command]))
    /// Find in the note; in the gallery, its search.
    static let sheetFind = Self("sheetFind", initial: .init(.f, modifiers: [.command]))
    /// Moves the note to the archive.
    static let sheetArchive = Self("sheetArchive", initial: .init(.e, modifiers: [.command]))
    /// The list of shortcuts.
    static let sheetShortcuts = Self("sheetShortcuts", initial: .init(.slash, modifiers: [.command]))
    /// The outline of the note's headings.
    static let sheetOutline = Self("sheetOutline", initial: .init(.o, modifiers: [.command, .shift]))
    /// Settings.
    static let sheetSettings = Self("sheetSettings", initial: .init(.comma, modifiers: [.command]))
    /// Hides the sheet.
    static let sheetHide = Self("sheetHide", initial: .init(.w, modifiers: [.command]))
    /// Shows the Markdown as it is written.
    static let sheetSource = Self("sheetSource", initial: .init(.u, modifiers: [.command, .option]))
    /// Dims all but the paragraph at the caret.
    static let focusMode = Self("focusMode", initial: .init(.f, modifiers: [.command, .option]))
    /// The note opened before this one.
    static let historyBack = Self("historyBack", initial: .init(.leftBracket, modifiers: [.command]))
    /// The note opened after this one.
    static let historyForward = Self("historyForward", initial: .init(.rightBracket, modifiers: [.command]))
    /// Moves the note to a window of its own.
    static let openInWindow = Self("openInWindow", initial: .init(.o, modifiers: [.command, .option]))
    /// Keeps the caret's line in the middle.
    static let typewriterMode = Self("typewriterMode", initial: .init(.y, modifiers: [.command, .option]))
    /// The system's Emoji & Symbols, at the caret.
    static let sheetEmoji = Self("sheetEmoji", initial: .init(.space, modifiers: [.control, .command]))
    /// The next match.
    static let findNext = Self("findNext", initial: .init(.g, modifiers: [.command]))
    /// The match before.
    static let findPrevious = Self("findPrevious", initial: .init(.g, modifiers: [.command, .shift]))
    /// `**bold**`.
    static let formatBold = Self("formatBold", initial: .init(.b, modifiers: [.command]))
    /// `*italic*`.
    static let formatItalic = Self("formatItalic", initial: .init(.i, modifiers: [.command]))
    /// `~~strikethrough~~`.
    static let formatStrikethrough = Self("formatStrikethrough", initial: .init(.x, modifiers: [.command, .shift]))
    /// `==highlight==`.
    static let formatHighlight = Self("formatHighlight", initial: .init(.h, modifiers: [.command, .shift]))
    /// A link around the selection.
    static let formatLink = Self("formatLink", initial: .init(.k, modifiers: [.command]))
    /// A new table.
    static let formatTable = Self("formatTable", initial: .init(.t, modifiers: [.command, .option]))
    /// Copies the selection as rich text.
    static let copyRichText = Self("copyRichText", initial: .init(.c, modifiers: [.command, .option]))
    /// The code block at the caret, as its drawn Copy button does (audit A11Y-5). Not ⇧⌘C: clipboard managers such
    /// as Maccy take it everywhere by default.
    static let copyCodeBlock = Self("copyCodeBlock", initial: .init(.c, modifiers: [.command, .control]))

    /// The shortcuts that work in every app, with the words Settings and the shortcut list name them by.
    static let global: [(name: Self, title: LocalizedStringResource)] = [
        (.toggleSheet, "Show or Hide the Sheet"), (.newNote, "New Note"), (.gallery, "Show Gallery"),
        (.todaysNote, "Today’s Note"),
    ]
    /// The sheet's shortcuts, less Archive while the archive is off.
    static var inSheet: [(name: Self, title: LocalizedStringResource)] {
        allInSheet.filter {
            $0.name != .sheetArchive
                || Preferences.isOn(Preferences.archiveEnabled, byDefault: Preferences.isArchiveEnabledByDefault)
        }
    }
    private static let allInSheet: [(name: Self, title: LocalizedStringResource)] = [
        (.sheetNewNote, "New Note"), (.sheetTodaysNote, "Today’s Note"), (.sheetGallery, "Show Gallery"),
        (.sheetSearch, "Search All Notes"),
        (.historyBack, "Back"), (.historyForward, "Forward"),
        (.sheetArchive, "Move Note to Archive"), (.openInWindow, "Open as Sticky Note"),
        (.sheetOutline, "Outline of Headings"), (.maximizeSheet, "Maximize the Sheet"),
        (.sheetSettings, "Settings"),
        (.sheetHide, "Hide the Sheet"), (.sheetShortcuts, "Keyboard Shortcuts"),
    ]
    /// The shortcuts of the find bar.
    static let finding: [(name: Self, title: LocalizedStringResource)] = [
        (.sheetFind, "Find in Note"), (.findNext, "Find Next"), (.findPrevious, "Find Previous"),
    ]
    /// The shortcuts that change the text or how it shows.
    static let writing: [(name: Self, title: LocalizedStringResource)] = [
        (.formatBold, "Bold"), (.formatItalic, "Italic"), (.formatStrikethrough, "Strikethrough"),
        (.formatHighlight, "Highlight"), (.formatLink, "Add Link"), (.formatTable, "Insert Table"),
        (.sheetSource, "Show Markdown Source"), (.focusMode, "Focus Mode"), (.typewriterMode, "Typewriter Mode"),
        (.sheetEmoji, "Emoji & Symbols"), (.copyRichText, "Copy with Formatting"),
        (.copyCodeBlock, "Copy Code Block"),
    ]

    /// Until 2026-10-02 Leaf took seven shortcuts in every app. A Mac that ran it keeps what it stored, since
    /// KeyboardShortcuts never revisits a stored default, so the old defaults went once; a shortcut someone recorded
    /// stays. Testing runs leave them alone: they share the installed Leaf's defaults. The ⌃⌥ ones are the defaults
    /// again since 2026-10-06, so resetting them now changes nothing; Maximize the sheet still moves to ⌃⌘F. Where
    /// they went, they come back by themselves: KeyboardShortcuts stores the default of a name with nothing stored.
    static func dropOldGlobalDefaults() {
        guard !Preferences.isTestingRun, Preferences.claim(Preferences.oldGlobalShortcutsDropped) else { return }
        let old: [(Self, KeyboardShortcuts.Key)] = [
            (.newNote, .n), (.gallery, .g), (.todaysNote, .d), (.maximizeSheet, .m),
        ]
        for (name, key) in old
        where KeyboardShortcuts.getShortcut(for: name) == .init(key, modifiers: [.control, .option]) {
            KeyboardShortcuts.reset(name)
        }
    }

    /// The shortcut as text, "⌥Space", or a dash when there is none.
    var label: String { KeyboardShortcuts.getShortcut(for: self)?.description ?? "—" }
}

// MARK: Rules

/// The owner's shortcut rules (audit AP-7) applied to KeyboardShortcuts names: `ShortcutRules` decides, this adds
/// what only the app can know (Leaf's other shortcuts, the ones macOS keeps for itself) and the words.
extension KeyboardShortcuts.Name {
    /// Whether the shortcut works in every app or with the sheet in front.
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

    /// For the recorder: refuses what the rules refuse, with the reason.
    func validation(_ shortcut: KeyboardShortcuts.Shortcut) -> KeyboardShortcuts.ValidationResult {
        guard let blocking = issues(for: shortcut).first(where: \.blocks) else { return .allow }
        return .disallow(reason: "\(blocking.message)")
    }

    /// Every Leaf shortcut with the rules it follows.
    private static var everyAction: [(name: Self, title: LocalizedStringResource, scope: ShortcutScope)] {
        global.map { ($0.name, $0.title, ShortcutScope.global) }
            + (inSheet + writing + finding).map { ($0.name, $0.title, ShortcutScope.inSheet) }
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
        let others = taken.filter { $0.name != self }.map { (title: $0.title, keys: ShortcutKeys($0.shortcut)) }
        var found = ShortcutRules.issues(for: ShortcutKeys(shortcut), scope: scope, others: others)
        if scope == .global, shortcut.isTakenBySystem { found.append(.takenBySystem) }
        return found
    }
}

// MARK: Keys

/// A recorded shortcut in the terms of the rules.
extension ShortcutKeys {
    /// F1…F20: they type nothing, so they may stand alone inside the sheet.
    private static let functionKeys: Set<Int> = [
        kVK_F1, kVK_F2, kVK_F3, kVK_F4, kVK_F5, kVK_F6, kVK_F7, kVK_F8, kVK_F9, kVK_F10, kVK_F11, kVK_F12, kVK_F13,
        kVK_F14, kVK_F15, kVK_F16, kVK_F17, kVK_F18, kVK_F19, kVK_F20,
    ]

    /// The keys of `shortcut`.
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
}

// MARK: Words

/// What the rules say, in words.
extension ShortcutIssue {
    /// Shown beside the recorder, or by it as it refuses a shortcut.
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
