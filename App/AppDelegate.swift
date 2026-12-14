// SPDX-License-Identifier: PolyForm-Noncommercial-1.0.0
// Copyright (c) 2026 qarge

import AppKit
import CoreSpotlight
import CoreText
import Editor
import KeyboardShortcuts
import LeafCore
import SwiftUI
import UserNotifications
import os

extension KeyboardShortcuts.Name {
    // Global shortcuts work from any app, so each one is taken from every other app. The main one is ⌥Space; the
    // others are ⌃⌥ with a letter, which types nothing anywhere (the owner's request of 2026-10-06: from 2026-10-02
    // they had none). What is used with the sheet in front is an in-sheet shortcut instead.

    /// ⌥Space is free on most Macs: Spotlight has ⌘Space, input sources ⌃Space. It gives up typing a non-breaking
    /// space with ⌥Space, which few people use.
    static let toggleSheet = Self("toggleSheet", initial: .init(.space, modifiers: [.option]))
    static let newNote = Self("newNote", initial: .init(.n, modifiers: [.control, .option]))
    static let gallery = Self("gallery", initial: .init(.g, modifiers: [.control, .option]))
    /// Today's note, `2026-09-30`, started from the daily template.
    static let todaysNote = Self("todaysNote", initial: .init(.d, modifiers: [.control, .option]))

    // Shortcuts inside the sheet: key equivalents of menu items, changeable too. They never become global, because
    // KeyboardShortcuts only registers names that have handlers.

    static let sheetNewNote = Self("sheetNewNote", initial: .init(.n, modifiers: [.command]))
    static let sheetTodaysNote = Self("sheetTodaysNote", initial: .init(.d, modifiers: [.command]))
    /// Fills the screen's working area, and restores the previous size on the next press: ⌃⌘F, the keys Mac apps
    /// give full screen, which the sheet does not have. Global with ⌃⌥M until 2026-10-02, under the same name.
    static let maximizeSheet = Self("maximizeSheet", initial: .init(.f, modifiers: [.control, .command]))
    static let sheetGallery = Self("sheetGallery", initial: .init(.o, modifiers: [.command]))
    static let sheetSearch = Self("sheetSearch", initial: .init(.p, modifiers: [.command]))
    static let sheetFind = Self("sheetFind", initial: .init(.f, modifiers: [.command]))
    static let sheetArchive = Self("sheetArchive", initial: .init(.e, modifiers: [.command]))
    static let sheetShortcuts = Self("sheetShortcuts", initial: .init(.slash, modifiers: [.command]))
    static let sheetOutline = Self("sheetOutline", initial: .init(.o, modifiers: [.command, .shift]))
    static let sheetSettings = Self("sheetSettings", initial: .init(.comma, modifiers: [.command]))
    static let sheetHide = Self("sheetHide", initial: .init(.w, modifiers: [.command]))
    static let sheetSource = Self("sheetSource", initial: .init(.u, modifiers: [.command, .option]))
    static let focusMode = Self("focusMode", initial: .init(.f, modifiers: [.command, .option]))
    static let historyBack = Self("historyBack", initial: .init(.leftBracket, modifiers: [.command]))
    static let historyForward = Self("historyForward", initial: .init(.rightBracket, modifiers: [.command]))
    static let openInWindow = Self("openInWindow", initial: .init(.o, modifiers: [.command, .option]))
    static let typewriterMode = Self("typewriterMode", initial: .init(.y, modifiers: [.command, .option]))
    static let sheetEmoji = Self("sheetEmoji", initial: .init(.space, modifiers: [.control, .command]))
    static let findNext = Self("findNext", initial: .init(.g, modifiers: [.command]))
    static let findPrevious = Self("findPrevious", initial: .init(.g, modifiers: [.command, .shift]))
    static let formatBold = Self("formatBold", initial: .init(.b, modifiers: [.command]))
    static let formatItalic = Self("formatItalic", initial: .init(.i, modifiers: [.command]))
    static let formatStrikethrough = Self("formatStrikethrough", initial: .init(.x, modifiers: [.command, .shift]))
    static let formatHighlight = Self("formatHighlight", initial: .init(.h, modifiers: [.command, .shift]))
    static let formatLink = Self("formatLink", initial: .init(.k, modifiers: [.command]))
    static let formatTable = Self("formatTable", initial: .init(.t, modifiers: [.command, .option]))
    static let copyRichText = Self("copyRichText", initial: .init(.c, modifiers: [.command, .option]))
    /// The code block at the caret, as its drawn Copy button does (audit A11Y-5). Not ⇧⌘C: clipboard managers such
    /// as Maccy take it everywhere by default.
    static let copyCodeBlock = Self("copyCodeBlock", initial: .init(.c, modifiers: [.command, .control]))

    static let global: [(name: Self, title: LocalizedStringResource)] = [
        (.toggleSheet, "Show or hide the sheet"), (.newNote, "New note"), (.gallery, "All notes"),
        (.todaysNote, "Today's note"),
    ]
    /// The sheet's shortcuts, less Archive while the archive is off.
    static var inSheet: [(name: Self, title: LocalizedStringResource)] {
        allInSheet.filter {
            $0.name != .sheetArchive
                || Preferences.isOn(Preferences.archiveEnabled, byDefault: Preferences.isArchiveEnabledByDefault)
        }
    }
    private static let allInSheet: [(name: Self, title: LocalizedStringResource)] = [
        (.sheetNewNote, "New note"), (.sheetTodaysNote, "Today's note"), (.sheetGallery, "All notes"),
        (.sheetSearch, "Search notes"),
        (.historyBack, "The note opened before"), (.historyForward, "The note opened after"),
        (.sheetArchive, "Move the note to the archive"), (.openInWindow, "Open the note as a sticky note"),
        (.sheetOutline, "Outline of headings"), (.maximizeSheet, "Maximize the sheet"),
        (.sheetSettings, "Settings"),
        (.sheetHide, "Hide the sheet"), (.sheetShortcuts, "All shortcuts"),
    ]
    static let finding: [(name: Self, title: LocalizedStringResource)] = [
        (.sheetFind, "Find in the note or the gallery"), (.findNext, "Find Next"), (.findPrevious, "Find Previous"),
    ]
    static let writing: [(name: Self, title: LocalizedStringResource)] = [
        (.formatBold, "Bold"), (.formatItalic, "Italic"), (.formatStrikethrough, "Strikethrough"),
        (.formatHighlight, "Highlight"), (.formatLink, "Add a link"), (.formatTable, "Insert a table"),
        (.sheetSource, "Show Markdown Source"), (.focusMode, "Focus mode"), (.typewriterMode, "Typewriter mode"),
        (.sheetEmoji, "Emoji & Symbols"), (.copyRichText, "Copy with formatting"),
        (.copyCodeBlock, "Copy the code block"),
    ]

    /// Until 2026-10-02 Leaf took seven shortcuts in every app. A Mac that ran it keeps what it stored, since
    /// KeyboardShortcuts never revisits a stored default, so the old defaults went once; a shortcut someone recorded
    /// stays. Testing runs leave them alone: they share the installed Leaf's defaults. The ⌃⌥ ones are the defaults
    /// again since 2026-10-06, so resetting them now changes nothing; Maximize the sheet still moves to ⌃⌘F. Where
    /// they went, they come back by themselves: KeyboardShortcuts stores the default of a name with nothing stored.
    static func dropOldGlobalDefaults() {
        let standard = UserDefaults.standard
        guard !Preferences.isTestingRun, !standard.bool(forKey: Preferences.oldGlobalShortcutsDropped) else { return }
        standard.set(true, forKey: Preferences.oldGlobalShortcutsDropped)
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

/// What the main shortcut shows when the sheet is hidden.
enum SheetOpening: String {
    /// Wherever the sheet was when it was hidden: a note, the gallery (the trash, a notebook…), Settings.
    case lastPlace
    case lastNote
    case gallery
    case newNote
    case search
}

/// Where the sheet appears.
enum SheetPlacement: String {
    case whereLeft
    case pointerScreen
    /// Slides in from an edge of the screen with the pointer, and back out when hidden.
    case edge
}

/// The edge the sheet slides in from.
enum SheetEdge: String {
    case left
    case right
    case top

    /// Where the sheet stands on screen, and where it slides from: just past the edge. It keeps its size, as far as
    /// the screen's working area allows, and is centred along the edge, a small margin in from it.
    func frames(for size: NSSize, in area: NSRect, margin: CGFloat = 8) -> (shown: NSRect, hidden: NSRect) {
        let width = min(size.width, area.width - 2 * margin)
        let height = min(size.height, area.height - 2 * margin)
        var shown = NSRect(x: area.midX - width / 2, y: area.midY - height / 2, width: width, height: height)
        var hidden = shown
        switch self {
        case .left:
            shown.origin.x = area.minX + margin
            hidden.origin.x = area.minX - width - margin
        case .right:
            shown.origin.x = area.maxX - width - margin
            hidden.origin.x = area.maxX + margin
        case .top:
            shown.origin.y = area.maxY - height - margin
            hidden.origin.y = area.maxY + margin
        }
        if self != .top { hidden.origin.y = shown.origin.y }
        return (shown.integral, hidden.integral)
    }
}

/// How notes encrypted from now on open (ADR-0019); each note keeps how it was encrypted.
enum EncryptionMethod: String {
    case touchID
    case password
    /// Touch ID on this Mac, and the note's password anywhere.
    case both
}

enum Preferences {
    static let notesFolderPath = "notesFolderPath"
    static let recoveryFolderPath = "recoveryFolderPath"  // Debug builds only, for UI tests
    static let lastNoteID = "lastNoteID"
    static let lastNotePath = "lastNotePath"
    /// Recently used notes and where their caret was: `[["id": UUID string, "location": Int]]`, newest first.
    static let caretPositions = "caretPositions"
    static let showDockIcon = "showDockIcon"
    static let welcomeShown = "welcomeShown"
    static let gallerySortOrder = "gallerySortOrder"  // the same keys as before: no migration needed
    static let galleryLayout = "galleryLayout"
    /// Set once the shortcuts Leaf no longer takes in every app are gone (`dropOldGlobalDefaults`), in the domain
    /// they are kept in.
    static let oldGlobalShortcutsDropped = "oldGlobalShortcutsDropped"
    static let defaultsMigrated = "defaultsMigrated"
    static let theme = "theme"
    /// How much of what is behind the sheet shows through, 0…1.
    static let sheetTransparency = "sheetTransparency"
    static let hideFromScreenCapture = "hideFromScreenCapture"
    static let editorFont = "editorFont"
    static let editorFontSize = "editorFontSize"
    static let lineSpacing = "lineSpacing"
    static let spellChecking = "spellChecking"
    static let emojiShortcodes = "emojiShortcodes"
    static let sheetOpening = "sheetOpening"
    static let sheetPlacement = "sheetPlacement"
    static let sheetEdge = "sheetEdge"
    static let hideOnOutsideClick = "hideOnOutsideClick"
    static let hideAfterOpeningElsewhere = "hideAfterOpeningElsewhere"
    static let trashDays = "trashDays"
    static let archiveFolderPath = "archiveFolderPath"
    /// The archive folders chosen in Settings before the one in use, as paths: their notes stay where they are.
    static let pastArchiveFolderPaths = "pastArchiveFolderPaths"
    /// Whether the archive is used at all (on by default). Off, every place, command and setting for it goes; notes
    /// already archived stay in their folder.
    static let archiveEnabled = "archiveEnabled"
    static let outlineColor = "outlineColor"
    /// The symbol each notebook shows instead of a folder, by the notebook's name: `[name: SF Symbol]`.
    static let notebookIcons = "notebookIcons"
    /// The notes open in their own windows, as `[["id": UUID, "frame": NSRect string]]`.
    static let stickyNotes = "stickyNotes"
    /// Whether the notes are in macOS Spotlight (on by default).
    static let showInSpotlight = "showInSpotlight"
    static let focusMode = "focusMode"
    /// The text new notes and daily notes start with; `NoteTemplate` fills in `{{date}}` and the like.
    static let newNoteTemplate = "newNoteTemplate"
    static let dailyNoteTemplate = "dailyNoteTemplate"

    static func template(_ key: String) -> String { store.string(forKey: key) ?? defaultTemplate }
    static let typewriterMode = "typewriterMode"
    /// A folder chosen for backups (ADR-0013); empty for Leaf's own, `defaultBackupFolder`.
    static let backupFolderPath = "backupFolderPath"
    /// Whether a backup is made every day (off by default since 2026-10-06; Back Up Now always works).
    static let dailyBackups = "dailyBackups"
    /// Set once the backups of a folder chosen before 2026-10-06 have moved to `defaultBackupFolder`.
    static let backupsMovedToDefault = "backupsMovedToDefault"
    /// When the sheet last said that the daily backup failed (`BackupModel.failureToShow`), so it says so once a day.
    static let backupFailureShown = "backupFailureShown"
    /// Reminders due up to this moment have been shown (`ReminderClock`).
    static let remindersCheckedUpTo = "remindersCheckedUpTo"
    /// How new notes are encrypted (`EncryptionMethod`); Touch ID until another is chosen.
    static let encryptionMethod = "encryptionMethod"
    /// Set once the card saying that a Touch ID note opens only on this Mac was confirmed.
    static let touchIDNoticeShown = "touchIDNoticeShown"

    /// How a note is encrypted now: Password wherever Touch ID cannot be used (no Secure Enclave, a testing run).
    static var effectiveEncryptionMethod: EncryptionMethod {
        guard NoteEnclave.isAvailable else { return .password }
        return EncryptionMethod(rawValue: store.string(forKey: encryptionMethod) ?? "") ?? defaultEncryptionMethod
    }

    /// Leaf's own place for backups: app-managed data, so Application Support rather than Documents, local and out of
    /// any sync that could carry a deletion into them (ADR-0013). Testing runs keep theirs beside their recovery folder.
    static var defaultBackupFolder: URL {
        isTestingRun
            ? recoveryFolder.deletingLastPathComponent().appending(path: "Backups", directoryHint: .isDirectory)
            : URL.applicationSupportDirectory.appending(path: "Leaf/Backups", directoryHint: .isDirectory)
    }

    static let defaultNotesFolder = URL.documentsDirectory.appending(path: "Leaf")
    static let defaultTransparency = 0.35
    static let defaultTheme = Theme.system

    static let defaultFontSize = 15.0
    /// Space between lines, as a share of the font size: Normal.
    static let defaultLineSpacing = 0.25
    /// Days a deleted note waits in the trash.
    static let defaultTrashDays = 30
    static let defaultOpening = SheetOpening.lastNote
    static let defaultPlacement = SheetPlacement.whereLeft
    static let defaultEdge = SheetEdge.right
    static let defaultEncryptionMethod = EncryptionMethod.touchID
    /// New notes and today's note start empty.
    static let defaultTemplate = ""
    /// Empty for `Archive` inside the notes folder.
    static let defaultArchiveFolderPath = ""
    // The Boolean settings' defaults, named as Booleans (CV-3.1).
    /// The archive is on until it is switched off.
    static let isArchiveEnabledByDefault = true
    static let hidesOnOutsideClickByDefault = true
    static let hidesAfterOpeningElsewhereByDefault = true
    static let showsDockIconByDefault = false
    static let hidesFromScreenCaptureByDefault = false
    static let showsInSpotlightByDefault = true
    static let checksSpellingByDefault = true
    static let isFocusModeOnByDefault = false
    static let isTypewriterModeOnByDefault = false
    static let completesEmojiShortcodesByDefault = true
    static let backsUpDailyByDefault = false

    static var editorStyle: EditorStyle {
        var style = EditorStyle()
        style.font = EditorFont(rawValue: store.string(forKey: editorFont) ?? "") ?? .system
        style.fontSize = store.object(forKey: editorFontSize) as? Double ?? defaultFontSize
        style.lineSpacing = store.object(forKey: lineSpacing) as? Double ?? defaultLineSpacing
        return style
    }

    static var opening: SheetOpening {
        SheetOpening(rawValue: store.string(forKey: sheetOpening) ?? "") ?? defaultOpening
    }
    static var placement: SheetPlacement {
        SheetPlacement(rawValue: store.string(forKey: sheetPlacement) ?? "") ?? defaultPlacement
    }
    static var edge: SheetEdge { SheetEdge(rawValue: store.string(forKey: sheetEdge) ?? "") ?? defaultEdge }
    /// A Boolean setting, or its default (one of the `…ByDefault` above) while it has never been set. Read by
    /// `bool(forKey:)`, which also takes a launch argument's `YES`, a string that `as? Bool` would drop.
    static func isOn(_ key: String, byDefault: Bool) -> Bool {
        store.object(forKey: key) == nil ? byDefault : store.bool(forKey: key)
    }
    /// Days a note stays in the trash; 0 keeps it until the trash is emptied by hand.
    static var trashDaysKept: Int { store.object(forKey: trashDays) as? Int ?? defaultTrashDays }

    /// The archive folder chosen in Settings, or nil for `Archive` inside the notes folder.
    static var archiveFolder: URL? {
        store.string(forKey: archiveFolderPath).flatMap { $0.isEmpty ? nil : URL(filePath: $0) }
    }
    /// The archive folder in use: the one chosen (`chosen` empty for none), or `Archive` in `notes`, as `NoteStore`
    /// makes it (CV-14.16). Settings pass their own stored values, so they follow a change.
    static func archiveFolderInUse(chosen: String, notes: String) -> URL {
        chosen.isEmpty
            ? URL(filePath: notes).appending(path: "Archive", directoryHint: .isDirectory) : URL(filePath: chosen)
    }

    /// The archive folders chosen before the one in use. The picture check reads them too: a note archived there may
    /// link a picture (`NoteStore.pastArchives`; review of the race fix, round 4).
    static var pastArchiveFolders: [URL] {
        (store.stringArray(forKey: pastArchiveFolderPaths) ?? []).map { URL(filePath: $0) }
    }

    /// Adds the archive folder in use to `pastArchiveFolders` before another is chosen. `Archive` inside the notes
    /// folder needs no place there: the notes folder is read whole. Nor does one that holds nothing the picture check
    /// reads, such as a folder chosen by mistake: read at every check, it would only slow it, or stop it for good
    /// (review of the past-archives fix).
    static func rememberArchiveFolder() {
        guard let folder = archiveFolder, !Attachments.namesNothing(in: folder) else { return }
        let path = folder.path
        let paths = store.stringArray(forKey: pastArchiveFolderPaths) ?? []
        if !paths.contains(path) { store.set(paths + [path], forKey: pastArchiveFolderPaths) }
    }

    /// Whether the first-launch tour is done. UI tests pass `-welcomeShown YES` to skip it.
    static var isWelcomeShown: Bool {
        store.bool(forKey: welcomeShown) || UserDefaults.standard.bool(forKey: welcomeShown)
    }

    static var transparency: Double {
        store.object(forKey: sheetTransparency) as? Double ?? defaultTransparency
    }

    static var notesFolder: URL {
        UserDefaults.standard.string(forKey: notesFolderPath).map { URL(filePath: $0) } ?? defaultNotesFolder
    }

    /// Where Leaf keeps its settings, the last note, carets and gallery choices. UI tests and manual checks (Debug
    /// builds started with `-recoveryFolderPath`) use a separate domain, so they never touch the owner's values.
    /// The notes folder is the exception: it is read from the standard domain, where launch arguments land.
    static let testingDomain = "io.github.qarge.Leaf.testing"

    /// A Debug build started by the UI tests or a manual check (`-recoveryFolderPath`). It shares the bundle ID with
    /// the installed Leaf, so it leaves alone what is kept under it outside its own folders and settings: Spotlight,
    /// the sheet's saved frame (audit SEC-6).
    static var isTestingRun: Bool {
        #if DEBUG
            UserDefaults.standard.string(forKey: recoveryFolderPath) != nil
        #else
            false
        #endif
    }

    /// A testing run's pause inside every encryption turn, once editing is off, in seconds (`-testingTurnDelay`), so a
    /// UI test can type meanwhile (open item of 2026-12-08). Zero in any other run.
    static var testingTurnDelay: TimeInterval {
        #if DEBUG
            isTestingRun ? UserDefaults.standard.double(forKey: "testingTurnDelay") : 0
        #else
            0
        #endif
    }

    /// A testing run's pause before a note is unlocked or its new password is made, in seconds
    /// (`-testingPasswordDelay`), so a UI test can hide the sheet meanwhile. Zero in any other run.
    static var testingPasswordDelay: TimeInterval {
        #if DEBUG
            isTestingRun ? UserDefaults.standard.double(forKey: "testingPasswordDelay") : 0
        #else
            0
        #endif
    }

    /// A testing run's pause in seconds, given as a launch argument (`-testingOpenDelay 6`), so a UI test can act while
    /// something runs: a note opening, a window closing. Any other run goes on without suspending.
    @MainActor
    static func testingPause(_ name: String) async {
        #if DEBUG
            let seconds = isTestingRun ? UserDefaults.standard.double(forKey: name) : 0
            if seconds > 0 { try? await Task.sleep(for: .seconds(seconds)) }
        #endif
    }

    /// Debug builds started by the UI tests with `-resetTestingSettings YES` begin from the default settings.
    static func resetTestingSettingsIfAsked() {
        #if DEBUG
            guard UserDefaults.standard.string(forKey: recoveryFolderPath) != nil,
                UserDefaults.standard.bool(forKey: "resetTestingSettings")
            else { return }
            UserDefaults.standard.removePersistentDomain(forName: testingDomain)
        #endif
    }

    /// One instance, made at the first read: the app listens for its changes by the instance (`didChangeNotification`),
    /// and with a new one at every read, a testing run never heard Settings' (the theme stayed as it was).
    static let store: UserDefaults = {
        #if DEBUG
            if UserDefaults.standard.string(forKey: recoveryFolderPath) != nil,
                let testing = UserDefaults(suiteName: testingDomain)
            {
                return testing
            }
        #endif
        return .standard
    }()

    /// Leaf's bundle ID was a placeholder until the project got its owner, and settings,
    /// recorded shortcuts, the last note and the carets all live in the app's own defaults domain. On the first
    /// launch under the real ID they are copied over, so nothing the owner set is lost. It runs once.
    static func migrateFromPlaceholderBundleID() {
        let standard = UserDefaults.standard
        guard !standard.bool(forKey: defaultsMigrated) else { return }
        standard.set(true, forKey: defaultsMigrated)
        let placeholder = "com.example.Leaf"  // leaf:old-bundle-id: read on purpose, to carry old values over
        guard let old = standard.persistentDomain(forName: placeholder) else { return }
        for (key, value) in old where standard.object(forKey: key) == nil {
            standard.set(value, forKey: key)
        }
        Log.app.notice("Settings carried over from the previous bundle identifier")
    }

    static var recoveryFolder: URL {
        #if DEBUG
            if let path = UserDefaults.standard.string(forKey: recoveryFolderPath) { return URL(filePath: path) }
        #endif
        return URL.applicationSupportDirectory.appending(path: "Leaf/Recovery")
    }

    /// Font files added in Settings, registered for Leaf alone (ADR-0012).
    static let fontsFolder = URL.applicationSupportDirectory.appending(path: "Leaf/Fonts")
}

/// Light, dark or whatever the system uses.
enum Theme: String, CaseIterable {
    case system
    case light
    case dark

    static var current: Theme {
        Theme(rawValue: Preferences.store.string(forKey: Preferences.theme) ?? "") ?? Preferences.defaultTheme
    }

    var appearance: NSAppearance? {
        switch self {
        case .system: nil
        case .light: NSAppearance(named: .aqua)
        case .dark: NSAppearance(named: .darkAqua)
        }
    }
}

enum Log {
    static let app = Logger(subsystem: "Leaf", category: "App")
    /// The window, its modes, links, sticky notes, export, alerts (CV-8.2).
    static let sheet = Logger(subsystem: "Leaf", category: "Sheet")
    /// Notes, saves, the journal, the folder, trash, archive, notebooks, import (CV-8.2).
    static let storage = Logger(subsystem: "Leaf", category: "Storage")
    /// `NotesPassword`, Touch ID, sealing and opening notes (CV-8.2).
    static let encryption = Logger(subsystem: "Leaf", category: "Encryption")
}

@main
final class AppDelegate: NSObject, NSApplicationDelegate {
    private let sheet = SheetController()
    private var statusItem: NSStatusItem?

    static func main() {
        let app = NSApplication.shared
        let delegate = AppDelegate()
        app.delegate = delegate
        app.run()
    }

    func applicationDidFinishLaunching(_ notification: Notification) {
        Preferences.migrateFromPlaceholderBundleID()
        KeyboardShortcuts.Name.dropOldGlobalDefaults()
        Preferences.resetTestingSettingsIfAsked()
        // Before launching ends, so a click on a reminder that started Leaf reaches it. Never in testing runs: the
        // notification settings belong to the bundle ID, shared with the installed Leaf.
        if !Preferences.isTestingRun { UNUserNotificationCenter.current().delegate = self }
        UserDefaults.standard.register(defaults: ["NSDisabledCharacterPaletteMenuItem": true])
        let showDockIcon = Preferences.isOn(Preferences.showDockIcon, byDefault: Preferences.showsDockIconByDefault)
        NSApp.setActivationPolicy(showDockIcon ? .regular : .accessory)
        NSApp.appearance = Theme.current.appearance
        NSApp.mainMenu = makeMainMenu()
        let format = NSMenuItem(title: String(localized: "Format"), action: nil, keyEquivalent: "")
        format.image = NSImage(systemSymbolName: "textformat", accessibilityDescription: nil)
        format.submenu = makeFormatMenu()
        MarkdownTextView.formatMenu = format
        statusItem = makeStatusItem()
        KeyboardShortcuts.onKeyDown(for: .toggleSheet) { [weak self] in self?.sheet.toggle() }
        KeyboardShortcuts.onKeyDown(for: .newNote) { [weak self] in self?.newNote() }
        KeyboardShortcuts.onKeyDown(for: .gallery) { [weak self] in self?.showGallery() }
        KeyboardShortcuts.onKeyDown(for: .todaysNote) { [weak self] in self?.openTodaysNote() }
        // The Services menu entries of Config/Info.plist land here.
        NSApp.servicesProvider = self
        NSUpdateDynamicServices()
        NSWorkspace.shared.notificationCenter.addObserver(
            forName: NSWorkspace.willSleepNotification, object: nil, queue: .main
        ) { [weak self] _ in
            MainActor.assumeIsolated { self?.saveNow() }
        }
        // Settings write straight into user defaults; the app and the sheet follow along.
        NotificationCenter.default.addObserver(
            forName: UserDefaults.didChangeNotification, object: Preferences.store, queue: .main
        ) { [weak self] _ in
            MainActor.assumeIsolated {
                NSApp.appearance = Theme.current.appearance
                self?.sheet.applyAppearanceSettings()
            }
        }
        // Added fonts count for this process only, so every launch registers them again (ADR-0012). Registering,
        // removing or downloading a font posts this notification; a family that was missing may draw now.
        NotificationCenter.default.addObserver(
            forName: NSNotification.Name(kCTFontManagerRegisteredFontsChangedNotification as String), object: nil,
            queue: .main
        ) { [weak self] _ in
            MainActor.assumeIsolated { self?.sheet.fontsDidChange() }
        }
        Task { await FontLibrary.registerAddedFonts(in: Preferences.fontsFolder) }
        sheet.onNotesFolderChange = { [weak self] folder in self?.openNotesFolder(folder) }
        openNotesFolder(Preferences.notesFolder)
        if !Preferences.isWelcomeShown { sheet.showWelcome() }
        DispatchQueue.main.asyncAfter(deadline: .now() + 1.5) { [weak self] in self?.sheet.prepareSettings() }
        #if DEBUG
            // UI tests hand links over here: opening a URL through LaunchServices starts more copies of Leaf.
            if UserDefaults.standard.string(forKey: Preferences.recoveryFolderPath) != nil {
                let links = UserDefaults.standard.string(forKey: "testingLinks") ?? ""
                application(NSApp, open: links.split(separator: " ").compactMap { URL(string: String($0)) })
            }
        #endif
    }

    /// A click on the Dock icon (when it is shown) brings the sheet up, as Open Leaf does: Leaf has no other window to
    /// show. A sheet already up stays as it is; showing the note there would close Settings or the gallery.
    func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows flag: Bool) -> Bool {
        openSheet()
        return false
    }

    /// `leaf:` links from other apps, web pages and scripts (`LeafLink`: open, search, new note).
    func application(_ application: NSApplication, open urls: [URL]) {
        for link in urls.compactMap(LeafLink.init) { perform(link) }
    }

    /// A note chosen in Spotlight (`SpotlightIndex` keys each by its path).
    func application(
        _ application: NSApplication, continue userActivity: NSUserActivity,
        restorationHandler: @escaping ([any NSUserActivityRestoring]) -> Void
    ) -> Bool {
        guard userActivity.activityType == CSSearchableItemActionType,
            let path = userActivity.userInfo?[CSSearchableItemActivityIdentifier] as? String
        else { return false }
        Task { await sheet.openFromSpotlight(path) }
        return true
    }

    /// Links and the Shortcuts actions (`LeafIntents`) come here.
    func perform(_ link: LeafLink) {
        Task { await sheet.perform(link) }
    }

    func applicationShouldTerminate(_ sender: NSApplication) -> NSApplication.TerminateReply {
        Task {
            await sheet.flushEverything(renaming: true)
            guard sheet.hasUnsavedChangesAnywhere else {
                sender.reply(toApplicationShouldTerminate: true)
                return
            }
            let alert = NSAlert()
            alert.alertStyle = .warning
            alert.messageText = String(localized: "Leaf could not save your note")
            alert.informativeText = String(
                localized:
                    "The unsaved text stays in the recovery journal and will be restored the next time Leaf opens.")
            alert.addButton(withTitle: String(localized: "Quit Anyway"))
            alert.addButton(withTitle: String(localized: "Cancel"))
            // Not run here: a modal alert inside a task holds the main queue, and every save with it, until answered.
            sheet.presentAlert(alert, onSheet: false) {
                sender.reply(toApplicationShouldTerminate: $0 == .alertFirstButtonReturn)
            }
        }
        return .terminateLater
    }

    private func openNotesFolder(_ folder: URL) {
        let store = NoteStore(
            folder: folder, recoveryFolder: Preferences.recoveryFolder, archiveFolder: Preferences.archiveFolder,
            pastArchives: Preferences.pastArchiveFolders)
        Task { await sheet.start(store: store) }
    }

    private func saveNow() {
        Task { await sheet.flushEverything(renaming: false) }
    }

    // MARK: Actions

    @objc private func toggleSheet() {
        sheet.toggle()
    }

    /// The status menu's Open Leaf: like the main shortcut, but it never hides a sheet that is already up.
    @objc private func openSheet() {
        if !sheet.isSheetShown { sheet.toggle() }
    }

    @objc private func hideSheet() {
        sheet.hide()
    }

    @objc private func newNote() {
        Task { await sheet.newNote() }
    }

    /// File → Open as Sticky Note.
    @objc private func openInWindow() {
        Task { await sheet.openCurrentNoteInWindow() }
    }

    @objc private func goBack() {
        Task { await sheet.goInHistory(by: -1) }
    }

    @objc private func goForward() {
        Task { await sheet.goInHistory(by: 1) }
    }

    /// View → Focus Mode and Typewriter Mode: settings, so Settings shows them too and they last.
    @objc private func toggleFocusMode() {
        let isOn = Preferences.isOn(Preferences.focusMode, byDefault: Preferences.isFocusModeOnByDefault)
        Preferences.store.set(!isOn, forKey: Preferences.focusMode)
    }

    @objc private func toggleTypewriterMode() {
        let isOn = Preferences.isOn(Preferences.typewriterMode, byDefault: Preferences.isTypewriterModeOnByDefault)
        Preferences.store.set(!isOn, forKey: Preferences.typewriterMode)
    }

    @objc private func toggleMaximize() {
        sheet.toggleMaximize()
    }

    @objc private func openTodaysNote() {
        Task { await sheet.openTodaysNote() }
    }

    /// The New Leaf Note service: the text selected in any app becomes a new note.
    @objc func newNoteFromSelection(
        _ pasteboard: NSPasteboard, userData: String?, error: AutoreleasingUnsafeMutablePointer<NSString?>
    ) {
        sheet.captureNewNote(from: pasteboard)
    }

    @objc private func showGallery() {
        Task { await sheet.toggleGallery() }
    }

    @objc private func trashNote() {
        Task { await sheet.trashNote() }
    }

    /// File → Encrypt Note…, or Remove Encryption while an encrypted note is unlocked.
    @objc private func toggleEncryption() {
        Task { await sheet.toggleEncryption() }
    }

    @objc private func changePassword() {
        sheet.openChangePasswordCard()
    }

    @objc private func archiveNote() {
        Task { await sheet.archiveNote() }
    }

    @objc private func setSelfDelete(_ sender: NSMenuItem) {
        guard let url = sheet.note?.url else { return }
        Task { await sheet.setSelfDelete(of: url, after: sender.tag == 0 ? nil : sender.tag) }
    }

    @objc private func showShortcuts() {
        sheet.toggleShortcuts()
    }

    @objc private func showOutline() {
        sheet.toggleOutline()
    }

    @objc private func findInNote() {
        sheet.toggleFind()
    }

    @objc private func findNext() {
        sheet.stepFind(1)
    }

    @objc private func findPrevious() {
        sheet.stepFind(-1)
    }

    @objc private func searchNotes() {
        Task { await sheet.searchGallery() }
    }

    @objc private func exportNote(_ sender: NSMenuItem) {
        guard let format = (sender.representedObject as? String).flatMap(ExportFormat.init(rawValue:)) else { return }
        sheet.exportNote(as: format)
    }

    @objc private func copyAsRichText() {
        sheet.copyAsRichText()
    }

    /// ⌘Q. While the sheet floats over another app, whose menu bar is the one on screen, it works like Esc: the
    /// note is saved and the sheet hides, and Leaf keeps running (the owner's decision, audit AP-3). Leaf quits from
    /// its menu bar icon (Quit Leaf), or with ⌘Q while Leaf itself is the active app.
    @objc private func quitOrHideSheet(_ sender: Any?) {
        if !NSApp.isActive, sheet.isVisible {
            sheet.hide()
        } else {
            NSApp.terminate(sender)
        }
    }

    @objc private func showSettings() {
        sheet.showSettings()
    }

    // MARK: Menus

    private func makeStatusItem() -> NSStatusItem {
        // As wide as the leaf and the system's own margin around it, not a square the bar's height: a square left a
        // wide dead area beside the icon that still opened the menu.
        let item = NSStatusBar.system.statusItem(withLength: NSStatusItem.variableLength)
        item.button?.image = NSImage(systemSymbolName: "leaf", accessibilityDescription: "Leaf")
        item.button?.imagePosition = .imageOnly
        item.button?.setAccessibilityIdentifier("leafStatusItem")

        // Short, in two groups: open, the app. The status menu hides item images, so each icon goes into the title
        // itself.
        let menu = NSMenu()
        for command in [
            (
                String(localized: "Open Leaf"), "leaf", #selector(openSheet), KeyboardShortcuts.Name.toggleSheet,
                "toggleSheet"
            ),
            (String(localized: "New Note"), "square.and.pencil", #selector(newNote), .newNote, "newNote"),
            (String(localized: "Gallery"), "square.grid.2x2", #selector(showGallery), .gallery, "gallery"),
            (String(localized: "Today"), "calendar", #selector(openTodaysNote), .todaysNote, "todaysNote"),
        ] {
            let (title, symbol, action, name, identifier) = command
            let entry = add(title, symbol, action, name, to: menu)
            entry.identifier = NSUserInterfaceItemIdentifier(identifier)
        }
        menu.addItem(.separator())
        let settings = add(String(localized: "Settings…"), nil, #selector(showSettings), key: ",", to: menu)
        settings.identifier = NSUserInterfaceItemIdentifier("settings")
        settings.image = .settingsNut
        let quit = add(String(localized: "Quit"), "power", #selector(NSApplication.terminate(_:)), key: "q", to: menu)
        quit.target = nil
        quit.identifier = NSUserInterfaceItemIdentifier("quit")
        for entry in menu.items where !entry.isSeparatorItem { entry.showImageInTitle() }
        item.menu = menu
        return item
    }

    /// A menu item with an SF Symbol, whose key equivalent follows the shortcut recorded for `name`. `target` is
    /// nil for commands the text view answers through the responder chain.
    @discardableResult
    private func add(
        _ title: String, _ symbol: String?, _ action: Selector, _ name: KeyboardShortcuts.Name, to menu: NSMenu,
        viaResponder: Bool = false
    ) -> NSMenuItem {
        let item = add(title, symbol, action, key: "", to: menu)
        item.target = viaResponder ? nil : self
        item.setShortcut(for: name)
        return item
    }

    /// A menu item with an SF Symbol (nil for an image of Leaf's own, set after) and a fixed key equivalent (or none),
    /// aimed at the app delegate.
    @discardableResult
    private func add(_ title: String, _ symbol: String?, _ action: Selector?, key: String, to menu: NSMenu)
        -> NSMenuItem
    {
        let item = menu.addItem(withTitle: title, action: action, keyEquivalent: key)
        item.target = self
        item.image = symbol.flatMap { NSImage(systemSymbolName: $0, accessibilityDescription: nil) }
        return item
    }

    /// Bold to Insert Table: Format in the menu bar, and again at the top of the editor's right-click menu, so the
    /// formatting is there for the mouse too. The text view answers them through the responder chain.
    private func makeFormatMenu() -> NSMenu {
        let formatMenu = NSMenu(title: String(localized: "Format"))
        for (title, symbol, action, name) in [
            (
                String(localized: "Bold"), "bold", #selector(MarkdownTextView.toggleBold(_:)),
                KeyboardShortcuts.Name.formatBold
            ),
            (String(localized: "Italic"), "italic", #selector(MarkdownTextView.toggleItalic(_:)), .formatItalic),
            (
                String(localized: "Strikethrough"), "strikethrough",
                #selector(MarkdownTextView.toggleStrikethrough(_:)),
                .formatStrikethrough
            ),
            (
                String(localized: "Highlight"), "highlighter", #selector(MarkdownTextView.toggleHighlight(_:)),
                .formatHighlight
            ),
            (String(localized: "Add Link…"), "link", #selector(MarkdownTextView.insertMarkdownLink(_:)), .formatLink),
            (
                String(localized: "Insert Table"), "tablecells", #selector(MarkdownTextView.insertMarkdownTable(_:)),
                .formatTable
            ),
        ] {
            add(title, symbol, action, name, to: formatMenu, viaResponder: true)
        }
        return formatMenu
    }

    private func makeMainMenu() -> NSMenu {
        let appMenu = NSMenu()
        add(String(localized: "Settings…"), nil, #selector(showSettings), .sheetSettings, to: appMenu).image =
            .settingsNut
        add(String(localized: "Hide the Sheet"), "eye.slash", #selector(hideSheet), .sheetHide, to: appMenu)
        appMenu.addItem(.separator())
        add(String(localized: "Quit Leaf"), "power", #selector(quitOrHideSheet), key: "q", to: appMenu)

        // Standard editing commands go to the text view through the responder chain.
        let editMenu = NSMenu(title: String(localized: "Edit"))
        for (title, symbol, action, key) in [
            (String(localized: "Undo"), "arrow.uturn.backward", Selector(("undo:")), "z"),
            (String(localized: "Redo"), "arrow.uturn.forward", Selector(("redo:")), "Z"),
        ] {
            add(title, symbol, action, key: key, to: editMenu).target = nil
        }
        editMenu.addItem(.separator())
        add(String(localized: "Cut"), "scissors", #selector(NSText.cut(_:)), key: "x", to: editMenu).target = nil
        add(String(localized: "Copy"), "doc.on.doc", #selector(NSText.copy(_:)), key: "c", to: editMenu).target = nil
        add(
            String(localized: "Copy with Formatting"), "doc.richtext", #selector(copyAsRichText), .copyRichText,
            to: editMenu)
        add(
            String(localized: "Copy Code Block"), "curlybraces", #selector(MarkdownTextView.copyCodeBlock(_:)),
            .copyCodeBlock, to: editMenu, viaResponder: true)
        add(String(localized: "Paste"), "doc.on.clipboard", #selector(NSText.paste(_:)), key: "v", to: editMenu)
            .target = nil
        add(
            String(localized: "Select All"), "character.textbox", #selector(NSText.selectAll(_:)), key: "a",
            to: editMenu
        )
        .target = nil
        editMenu.addItem(.separator())
        add(String(localized: "Find in Note…"), "magnifyingglass", #selector(findInNote), .sheetFind, to: editMenu)
        add(String(localized: "Find Next"), "chevron.down", #selector(findNext), .findNext, to: editMenu)
        add(String(localized: "Find Previous"), "chevron.up", #selector(findPrevious), .findPrevious, to: editMenu)
        editMenu.addItem(.separator())
        // Replaces the item AppKit would add on its own (disabled at launch), which cannot reach the non-activating
        // sheet. The text view handles it through the responder chain, so it needs no target.
        add(
            String(localized: "Emoji & Symbols"), "face.smiling", #selector(MarkdownTextView.showEmojiPicker(_:)),
            .sheetEmoji, to: editMenu, viaResponder: true)

        let formatMenu = makeFormatMenu()
        formatMenu.addItem(TableControls.menuItem())
        formatMenu.addItem(ReminderClock.menuItem())

        let viewMenu = NSMenu(title: String(localized: "View"))
        add(
            String(localized: "Outline of Headings"), "list.bullet.indent", #selector(showOutline), .sheetOutline,
            to: viewMenu)
        add(
            String(localized: "Show Markdown Source"), "chevron.left.forwardslash.chevron.right",
            #selector(MarkdownTextView.toggleMarkdownSource(_:)), .sheetSource, to: viewMenu, viaResponder: true)
        add(
            String(localized: "Maximize the Sheet"), "arrow.up.left.and.arrow.down.right", #selector(toggleMaximize),
            .maximizeSheet, to: viewMenu)
        viewMenu.addItem(.separator())
        add(String(localized: "Back"), "chevron.backward", #selector(goBack), .historyBack, to: viewMenu)
        add(String(localized: "Forward"), "chevron.forward", #selector(goForward), .historyForward, to: viewMenu)
        viewMenu.addItem(.separator())
        add(String(localized: "Focus Mode"), "scope", #selector(toggleFocusMode), .focusMode, to: viewMenu)
        add(
            String(localized: "Typewriter Mode"), "text.line.first.and.arrowtriangle.forward",
            #selector(toggleTypewriterMode), .typewriterMode, to: viewMenu)

        let fileMenu = NSMenu(title: String(localized: "File"))
        for (title, symbol, action, name) in [
            (
                String(localized: "New Note"), "square.and.pencil", #selector(newNote),
                KeyboardShortcuts.Name.sheetNewNote
            ),
            (String(localized: "Gallery"), "square.grid.2x2", #selector(showGallery), .sheetGallery),
            (String(localized: "Search All Notes…"), "magnifyingglass", #selector(searchNotes), .sheetSearch),
            (String(localized: "Move Note to Archive"), "archivebox", #selector(archiveNote), .sheetArchive),
        ] {
            add(title, symbol, action, name, to: fileMenu)
        }
        add(
            String(localized: "Open as Sticky Note"), "note.text", #selector(openInWindow),
            .openInWindow, to: fileMenu)
        fileMenu.addItem(.separator())
        add(String(localized: "Today's Note"), "calendar", #selector(openTodaysNote), .sheetTodaysNote, to: fileMenu)
        fileMenu.addItem(.separator())
        let selfDeleteMenu = NSMenu(title: String(localized: "Delete When Unused"))
        for (title, days) in [
            (String(localized: "Never"), 0), (String(localized: "After a Day"), 1),
            (String(localized: "After a Week"), 7), (String(localized: "After a Month"), 30),
        ] {
            add(title, nil, #selector(setSelfDelete(_:)), key: "", to: selfDeleteMenu).tag = days
        }
        add(String(localized: "Delete When Unused"), "hourglass", nil, key: "", to: fileMenu).submenu = selfDeleteMenu
        add(String(localized: "Encrypt Note…"), "lock", #selector(toggleEncryption), key: "", to: fileMenu)
        add(String(localized: "Change Password…"), "key", #selector(changePassword), key: "", to: fileMenu)
        add(String(localized: "Move Note to Trash"), "trash", #selector(trashNote), key: "", to: fileMenu)
        fileMenu.addItem(.separator())
        let exportMenu = NSMenu(title: String(localized: "Export"))
        for (title, symbol, tag) in [
            (String(localized: "Markdown File…"), "doc.plaintext", ExportFormat.markdown),
            (String(localized: "Web Page (HTML)…"), "globe", .html),
            (String(localized: "PDF Document…"), "doc.text.image", .pdf),
            (String(localized: "Rich Text (RTF)…"), "doc.richtext", .richText),
        ] {
            add(title, symbol, #selector(exportNote), key: "", to: exportMenu).representedObject = tag.rawValue
        }
        let export = add(String(localized: "Export Note"), "square.and.arrow.up", nil, key: "", to: fileMenu)
        export.submenu = exportMenu

        let helpMenu = NSMenu(title: String(localized: "Help"))
        add(
            String(localized: "Keyboard Shortcuts"), "keyboard", #selector(showShortcuts), .sheetShortcuts, to: helpMenu
        )

        let mainMenu = NSMenu()
        for submenu in [appMenu, fileMenu, editMenu, formatMenu, viewMenu, helpMenu] {
            let item = NSMenuItem()
            item.submenu = submenu
            mainMenu.addItem(item)
        }
        return mainMenu
    }
}

extension NSImage {
    /// Settings' icon: a hex nut, a regular hexagon with rounded corners round a circle, in strokes as thick as an SF
    /// Symbol's at the menu's size (the owner's request of 2026-10-14, for a plainer mark than the gear). A template,
    /// so menus tint it.
    fileprivate static let settingsNut: NSImage = {
        let image = NSImage(size: NSSize(width: 16, height: 16), flipped: false) { rect in
            let center = NSPoint(x: rect.midX, y: rect.midY)
            // A corner at the top and at the bottom, the flat sides upright.
            let corners = (0..<6).map { index in
                let angle = CGFloat(index) * .pi / 3 + .pi / 2
                return NSPoint(x: center.x + 7 * cos(angle), y: center.y + 7 * sin(angle))
            }
            let nut = NSBezierPath()
            nut.move(to: NSPoint(x: (corners[0].x + corners[1].x) / 2, y: (corners[0].y + corners[1].y) / 2))
            for index in 1...6 { nut.appendArc(from: corners[index % 6], to: corners[(index + 1) % 6], radius: 1.8) }
            nut.close()
            nut.append(NSBezierPath(ovalIn: NSRect(x: center.x - 2.7, y: center.y - 2.7, width: 5.4, height: 5.4)))
            nut.lineWidth = 1.2
            NSColor.black.setStroke()
            nut.stroke()
            return true
        }
        image.isTemplate = true
        return image
    }()
}

extension NSMenuItem {
    /// Puts the item's image before its title as text: the status menu does not draw item images.
    fileprivate func showImageInTitle() {
        guard let image else { return }
        // Each symbol is centred in a box of one size, so every title starts at the same place.
        let symbol = image.withSymbolConfiguration(.init(pointSize: 13, weight: .regular)) ?? image
        let box = NSSize(width: 20, height: 16)
        let boxed = NSImage(size: box, flipped: false) { _ in
            let size = symbol.size
            symbol.draw(
                in: NSRect(
                    x: (box.width - size.width) / 2, y: (box.height - size.height) / 2, width: size.width,
                    height: size.height))
            return true
        }
        boxed.isTemplate = true
        let attachment = NSTextAttachment()
        attachment.image = boxed
        attachment.bounds = NSRect(x: 0, y: -3, width: box.width, height: box.height)
        let text = NSMutableAttributedString(attachment: attachment)
        text.append(NSAttributedString(string: "  " + title, attributes: [.font: NSFont.menuFont(ofSize: 0)]))
        attributedTitle = text
    }
}

extension AppDelegate: NSMenuItemValidation {
    /// The writing modes show a check while they are on.
    func validateMenuItem(_ menuItem: NSMenuItem) -> Bool {
        // A note's own window routes its keys through this menu too; the sheet's commands would act on the sheet's
        // note, out of sight, so only the editing commands (sent along the responder chain) and Quit work there.
        if NSApp.keyWindow is StickyPanel, menuItem.target === self, menuItem.action != #selector(quitOrHideSheet) {
            return false
        }
        switch menuItem.action {
        case #selector(toggleFocusMode):
            menuItem.state =
                Preferences.isOn(Preferences.focusMode, byDefault: Preferences.isFocusModeOnByDefault) ? .on : .off
        case #selector(toggleTypewriterMode):
            menuItem.state =
                Preferences.isOn(Preferences.typewriterMode, byDefault: Preferences.isTypewriterModeOnByDefault)
                ? .on : .off
        case #selector(goBack):
            return sheet.canGoBack
        case #selector(goForward):
            return sheet.canGoForward
        case #selector(setSelfDelete(_:)):
            menuItem.state = (sheet.note.flatMap { SelfDelete.period(of: $0.text) } ?? 0) == menuItem.tag ? .on : .off
            return sheet.note != nil
        case #selector(toggleEncryption):
            let unlocked = sheet.note?.lock != nil
            menuItem.title = unlocked ? String(localized: "Remove Encryption") : String(localized: "Encrypt Note…")
            menuItem.image = NSImage(systemSymbolName: unlocked ? "lock.open" : "lock", accessibilityDescription: nil)
            return sheet.note.map { !$0.isLocked } ?? false
        case #selector(changePassword):
            menuItem.isHidden = sheet.note?.lock?.hasPassword != true  // only an unlocked note with a password
            return !menuItem.isHidden
        case #selector(openInWindow):
            return sheet.note?.isEncrypted != true  // an encrypted note stays in the sheet (ADR-0018)
        case #selector(exportNote(_:)), #selector(copyAsRichText):
            return sheet.note?.isLocked != true
        case #selector(archiveNote):
            // Hidden items take no key equivalent either, so ⌘E does nothing while the archive is off.
            menuItem.isHidden = !Preferences.isOn(
                Preferences.archiveEnabled, byDefault: Preferences.isArchiveEnabledByDefault)
            return !menuItem.isHidden
        default: break
        }
        return true
    }
}

extension AppDelegate: UNUserNotificationCenterDelegate {
    /// Shown even while Leaf is in front, which the sheet never makes it.
    nonisolated func userNotificationCenter(
        _ center: UNUserNotificationCenter, willPresent notification: UNNotification
    ) async -> UNNotificationPresentationOptions {
        [.banner, .sound]
    }

    /// A click on a reminder: the sheet shows its note, the item's line chosen.
    nonisolated func userNotificationCenter(
        _ center: UNUserNotificationCenter, didReceive response: UNNotificationResponse
    ) async {
        let info = response.notification.request.content.userInfo
        let noteID = (info["noteID"] as? String).flatMap(UUID.init(uuidString:))
        let path = info["path"] as? String
        let line = info["line"] as? String
        await sheet.openReminder(noteID: noteID, path: path, line: line)
    }
}
