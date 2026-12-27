// SPDX-License-Identifier: PolyForm-Noncommercial-1.0.0
// Copyright (c) 2026 qarge

import AppKit
import Editor
import LeafCore
import SwiftUI

/// Leaf's settings and what it remembers between launches: the keys, their defaults, and how they are read. A key or a
/// default is written nowhere else (CV-10.4).
enum Preferences {
    /// Where a testing run can be made to wait, by a launch argument in seconds (`-testingOpenDelay 6`), so a UI test
    /// can act meanwhile.
    enum TestingDelay: String {
        /// The sheet's note is being saved.
        case save = "testingSaveDelay"
        /// A note is about to be read into the sheet.
        case open = "testingOpenDelay"
        /// A note's window is about to close.
        case close = "testingCloseDelay"
        /// A note's window is about to read its note.
        case windowRead = "testingWindowReadDelay"
        /// The sheet's note was renamed on its way to a window.
        case settle = "testingSettleDelay"
        /// The gallery is about to change a key of a note.
        case change = "testingChangeDelay"
        /// The sheet is about to read its note again.
        case reload = "testingReloadDelay"
        /// Settings are about to count the archived notes.
        case count = "testingCountDelay"
        /// An encryption turn has just turned editing off.
        case turn = "testingTurnDelay"
        /// A note is about to be unlocked, or its new password made.
        case password = "testingPasswordDelay"
    }

    // MARK: Folders and notes

    /// The notes folder, as a path, in the standard domain (`notesFolder`).
    static let notesFolderPath = "notesFolderPath"
    /// The archive folder chosen in Settings, as a path; empty for `Archive` in the notes folder.
    static let archiveFolderPath = "archiveFolderPath"
    /// The archive folders chosen in Settings before the one in use, as paths: their notes stay where they are.
    private static let pastArchiveFolderPaths = "pastArchiveFolderPaths"
    /// Whether the archive is used at all (on by default). Off, every place, command and setting for it goes; notes
    /// already archived stay in their folder.
    static let archiveEnabled = "archiveEnabled"
    /// Days a deleted note waits in the trash (`trashDaysKept`).
    static let trashDays = "trashDays"
    /// The text new notes start with; `NoteTemplate` fills in `{{date}}` and the like.
    static let newNoteTemplate = "newNoteTemplate"
    /// The text today's note starts with, filled in like `newNoteTemplate`.
    static let dailyNoteTemplate = "dailyNoteTemplate"
    /// Whether the notes are in macOS Spotlight (on by default).
    static let showInSpotlight = "showInSpotlight"

    // MARK: The sheet

    /// Whether Leaf has an icon in the Dock.
    static let showDockIcon = "showDockIcon"
    /// Light, dark or the system's (`Theme`).
    static let theme = "theme"
    /// The accent's colours (`OutlineColor`).
    static let outlineColor = "outlineColor"
    /// How much of what is behind the sheet shows through, 0…1.
    static let sheetTransparency = "sheetTransparency"
    /// Whether the sheet stays out of screenshots and recordings.
    static let hideFromScreenCapture = "hideFromScreenCapture"
    /// What the main shortcut shows (`SheetOpening`).
    static let sheetOpening = "sheetOpening"
    /// Where the sheet appears (`SheetPlacement`).
    static let sheetPlacement = "sheetPlacement"
    /// The edge the sheet slides in from (`SheetEdge`).
    static let sheetEdge = "sheetEdge"
    /// Whether a click outside the sheet hides it.
    static let hideOnOutsideClick = "hideOnOutsideClick"
    /// Whether the sheet hides when it opens something in another app.
    static let hideAfterOpeningElsewhere = "hideAfterOpeningElsewhere"

    // MARK: Writing

    /// The editor's font (`EditorFont`).
    static let editorFont = "editorFont"
    /// The editor's font size, in points.
    static let editorFontSize = "editorFontSize"
    /// Space between lines, as a share of the font size.
    static let lineSpacing = "lineSpacing"
    /// Whether spelling is checked while typing.
    static let spellChecking = "spellChecking"
    /// Whether `:name:` offers and completes emoji.
    static let emojiShortcodes = "emojiShortcodes"
    /// Whether all but the paragraph at the caret is dimmed.
    static let focusMode = "focusMode"
    /// Whether the caret's line stays in the middle of the sheet.
    static let typewriterMode = "typewriterMode"

    // MARK: Backups and encryption

    /// A folder chosen for backups (ADR-0013); empty for Leaf's own, `defaultBackupFolder`.
    static let backupFolderPath = "backupFolderPath"
    /// Whether a backup is made every day (off by default since 2026-10-06; Back Up Now always works).
    static let dailyBackups = "dailyBackups"
    /// Set once the backups of a folder chosen before 2026-10-06 have moved to `defaultBackupFolder`.
    static let backupsMovedToDefault = "backupsMovedToDefault"
    /// When the sheet last said that the daily backup failed (`BackupModel.failureToShow`), so it says so once a day.
    static let backupFailureShown = "backupFailureShown"
    /// How new notes are encrypted (`EncryptionMethod`); Touch ID until another is chosen.
    static let encryptionMethod = "encryptionMethod"
    /// Set once the card saying that a Touch ID note opens only on this Mac was confirmed.
    static let touchIDNoticeShown = "touchIDNoticeShown"
    /// The notes password an earlier Leaf kept for Touch ID, sealed (`NotesPassword`).
    static let notesPassword = "notesPassword"

    // MARK: Remembered between launches

    /// The id of the note last open in the sheet.
    static let lastNoteID = "lastNoteID"
    /// The path of the note last open in the sheet.
    static let lastNotePath = "lastNotePath"
    /// Recently used notes and where their caret was: `[["id": UUID string, "location": Int]]`, newest first.
    static let caretPositions = "caretPositions"
    /// The notes open in their own windows, as `[["id": UUID, "frame": NSRect string]]`.
    static let stickyNotes = "stickyNotes"
    /// The gallery's sort order. The key is as old as the gallery, so nothing needs carrying over.
    static let gallerySortOrder = "gallerySortOrder"
    /// The gallery's layout, tiles or a list.
    static let galleryLayout = "galleryLayout"
    /// The symbol each notebook shows instead of a folder, by the notebook's name: `[name: SF Symbol]`.
    static let notebookIcons = "notebookIcons"
    /// Reminders due up to this moment have been shown (`ReminderClock`).
    static let remindersCheckedUpTo = "remindersCheckedUpTo"
    /// Set once the first-launch tour is done (`isWelcomeShown`).
    static let welcomeShown = "welcomeShown"
    /// Set once the shortcuts Leaf no longer takes in every app are gone (`dropOldGlobalDefaults`), in the standard
    /// domain, where the shortcuts are kept.
    static let oldGlobalShortcutsDropped = "oldGlobalShortcutsDropped"
    /// Set once the settings of the placeholder bundle ID were carried over (`migrateFromPlaceholderBundleID`).
    private static let defaultsMigrated = "defaultsMigrated"

    // MARK: Defaults

    /// Leaf's own notes folder.
    static let defaultNotesFolder = URL.documentsDirectory.appending(path: "Leaf")
    /// Font files added in Settings, registered for Leaf alone (ADR-0012).
    static let fontsFolder = URL.applicationSupportDirectory.appending(path: "Leaf/Fonts")
    /// Empty for `Archive` inside the notes folder.
    static let defaultArchiveFolderPath = ""
    /// Days a deleted note waits in the trash.
    static let defaultTrashDays = 30
    /// New notes and today's note start empty.
    static let defaultTemplate = ""
    /// Light or dark as the system is.
    static let defaultTheme = Theme.system
    /// A third of what is behind the sheet shows through.
    static let defaultTransparency = 0.35
    /// The main shortcut shows the last note.
    static let defaultOpening = SheetOpening.lastNote
    /// The sheet appears where it was left.
    static let defaultPlacement = SheetPlacement.whereLeft
    /// The edge a sheet that slides in comes from.
    static let defaultEdge = SheetEdge.right
    /// The editor's font: the system face.
    static let defaultFont = EditorFont.system
    /// The editor's font size, in points.
    static let defaultFontSize = 15.0
    /// Space between lines, as a share of the font size: Normal.
    static let defaultLineSpacing = 0.25
    /// The accent colour.
    static let defaultOutlineColor = OutlineColor.mint
    /// The gallery shows the notes changed last first.
    static let defaultGallerySortOrder = NoteSortOrder.modified
    /// The gallery shows tiles.
    static let defaultGalleryLayout = GalleryModel.LayoutStyle.grid
    /// Touch ID, on a Mac that has a Secure Enclave (`effectiveEncryptionMethod`).
    static let defaultEncryptionMethod = EncryptionMethod.touchID

    // The Boolean settings' defaults, named as Booleans (CV-3.1).
    /// The archive is on until it is switched off.
    static let isArchiveEnabledByDefault = true
    /// A click outside hides the sheet.
    static let hidesOnOutsideClickByDefault = true
    /// The sheet steps aside for what it opens in another app.
    static let hidesAfterOpeningElsewhereByDefault = true
    /// Leaf lives in the menu bar alone.
    static let showsDockIconByDefault = false
    /// The sheet can be captured.
    static let hidesFromScreenCaptureByDefault = false
    /// The notes are found in Spotlight.
    static let showsInSpotlightByDefault = true
    /// Spelling is checked.
    static let checksSpellingByDefault = true
    /// Focus mode is off.
    static let isFocusModeOnByDefault = false
    /// Typewriter mode is off.
    static let isTypewriterModeOnByDefault = false
    /// `:name:` completes to an emoji.
    static let completesEmojiShortcodesByDefault = true
    /// No daily backups.
    static let backsUpDailyByDefault = false

    // MARK: Where they are kept

    /// The defaults domain of a testing run, so it never touches the owner's values.
    private static let testingDomain = "io.github.qarge.Leaf.testing"
    /// Where Leaf keeps its settings, the last note, carets and gallery choices: the standard domain, or
    /// `testingDomain` in a testing run. The notes folder is the exception: it is read from the standard domain, where
    /// launch arguments land.
    ///
    /// One instance, made at the first read: the app listens for its changes by the instance
    /// (`didChangeNotification`), and with a new one at every read, a testing run never heard Settings' (the theme
    /// stayed as it was).
    static let store: UserDefaults =
        isTestingRun ? UserDefaults(suiteName: testingDomain) ?? .standard : .standard

    // MARK: Reading the settings

    /// A Boolean setting, or its default (one of the `…ByDefault` above) while it has never been set. Read by
    /// `bool(forKey:)`, which also takes a launch argument's `YES`, a string that `as? Bool` would drop.
    static func isOn(_ key: String, byDefault isOnByDefault: Bool) -> Bool {
        store.object(forKey: key) == nil ? isOnByDefault : store.bool(forKey: key)
    }

    /// The text of a template, by its key.
    static func template(_ key: String) -> String { store.string(forKey: key) ?? defaultTemplate }

    /// Days a note stays in the trash; 0 keeps it until the trash is emptied by hand.
    static var trashDaysKept: Int { store.object(forKey: trashDays) as? Int ?? defaultTrashDays }

    /// What the main shortcut shows.
    static var opening: SheetOpening {
        SheetOpening(rawValue: store.string(forKey: sheetOpening) ?? "") ?? defaultOpening
    }

    /// Where the sheet appears.
    static var placement: SheetPlacement {
        SheetPlacement(rawValue: store.string(forKey: sheetPlacement) ?? "") ?? defaultPlacement
    }

    /// The edge the sheet slides in from.
    static var edge: SheetEdge { SheetEdge(rawValue: store.string(forKey: sheetEdge) ?? "") ?? defaultEdge }

    /// How much of what is behind the sheet shows through, 0…1.
    static var transparency: Double {
        store.object(forKey: sheetTransparency) as? Double ?? defaultTransparency
    }

    /// The font, its size, the line spacing and the accent the editors draw with.
    static var editorStyle: EditorStyle {
        var style = EditorStyle()
        style.font = EditorFont(rawValue: store.string(forKey: editorFont) ?? "") ?? defaultFont
        style.fontSize = store.object(forKey: editorFontSize) as? Double ?? defaultFontSize
        style.lineSpacing = store.object(forKey: lineSpacing) as? Double ?? defaultLineSpacing
        style.accent = NSColor(Look.accent)
        return style
    }

    /// How a note is encrypted now: Password wherever Touch ID cannot be used (no Secure Enclave, a testing run).
    static var effectiveEncryptionMethod: EncryptionMethod {
        guard NoteEnclave.isAvailable else { return .password }
        return EncryptionMethod(rawValue: store.string(forKey: encryptionMethod) ?? "") ?? defaultEncryptionMethod
    }

    /// Whether the first-launch tour is done. UI tests pass `-welcomeShown YES` to skip it.
    static var isWelcomeShown: Bool {
        store.bool(forKey: welcomeShown) || UserDefaults.standard.bool(forKey: welcomeShown)
    }

    // MARK: Folders in use

    /// The notes folder in use.
    static var notesFolder: URL {
        UserDefaults.standard.string(forKey: notesFolderPath).map { URL(filePath: $0) } ?? defaultNotesFolder
    }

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

    /// Whether the notes can be in `notes` while the archive is `archive` (its path, empty for the notes folder's own).
    /// An archive that is the notes folder, or holds it, would make every note an archived one.
    static func canKeepNotes(in notes: URL, besideArchive archive: String) -> Bool {
        archive.isEmpty || !notes.isInside(URL(filePath: archive))
    }

    /// The archive folders chosen before the one in use. The picture check reads them too: a note archived there may
    /// link a picture (`NoteStore.pastArchives`).
    static var pastArchiveFolders: [URL] {
        (store.stringArray(forKey: pastArchiveFolderPaths) ?? []).map { URL(filePath: $0) }
    }

    /// Adds the archive folder in use to `pastArchiveFolders` before another is chosen. `Archive` inside the notes
    /// folder needs no place there: the notes folder is read whole. Nor does one that holds nothing the picture check
    /// reads, such as a folder chosen by mistake: read at every check, it would only slow it, or stop it for good.
    static func rememberArchiveFolder() {
        guard let folder = archiveFolder, !Attachments.namesNothing(in: folder) else { return }
        let path = folder.path
        let paths = store.stringArray(forKey: pastArchiveFolderPaths) ?? []
        if !paths.contains(path) { store.set(paths + [path], forKey: pastArchiveFolderPaths) }
    }

    /// Leaf's own place for backups: app-managed data, so Application Support rather than Documents, local and out of
    /// any sync that could carry a deletion into them (ADR-0013). Testing runs keep theirs beside their recovery
    /// folder.
    static var defaultBackupFolder: URL {
        isTestingRun
            ? recoveryFolder.deletingLastPathComponent().appending(path: "Backups", directoryHint: .isDirectory)
            : URL.applicationSupportDirectory.appending(path: "Leaf/Backups", directoryHint: .isDirectory)
    }

    /// Where text not yet saved is kept (ADR-0005).
    static var recoveryFolder: URL {
        testingRecoveryFolder ?? URL.applicationSupportDirectory.appending(path: "Leaf/Recovery")
    }

    // MARK: Once on a Mac

    /// Leaf's bundle ID was a placeholder until the project got its owner, and settings, recorded shortcuts, the last
    /// note and the carets all live in the app's own defaults domain. On the first launch under the real ID they are
    /// copied over, so nothing the owner set is lost. It runs once.
    static func migrateFromPlaceholderBundleID() {
        guard claim(defaultsMigrated) else { return }
        let standard = UserDefaults.standard
        let placeholder = "com.example.Leaf"  // leaf:old-bundle-id: read on purpose, to carry old values over
        guard let old = standard.persistentDomain(forName: placeholder) else { return }
        for (key, value) in old where standard.object(forKey: key) == nil {
            standard.set(value, forKey: key)
        }
        Log.app.notice("Settings carried over from the previous bundle identifier")
    }

    /// Marks something done that runs once on a Mac, in the standard domain. False when it was done before.
    static func claim(_ key: String) -> Bool {
        guard !UserDefaults.standard.bool(forKey: key) else { return false }
        UserDefaults.standard.set(true, forKey: key)
        return true
    }

    /// Keeps AppKit from adding its own Emoji & Symbols item, which cannot reach the sheet: Leaf's Edit menu has one.
    static func turnOffSystemEmojiItem() {
        UserDefaults.standard.register(defaults: ["NSDisabledCharacterPaletteMenuItem": true])
    }

    // MARK: Testing runs

    /// A Debug build started by the UI tests or a manual check (`-recoveryFolderPath`). It shares the bundle ID with
    /// the installed Leaf, so it leaves alone what is kept under it outside its own folders and settings: Spotlight,
    /// the sheet's saved frame (audit SEC-6).
    static var isTestingRun: Bool { testingRecoveryFolder != nil }

    /// The recovery folder given at launch (`-recoveryFolderPath`), which makes it a testing run. Debug builds only: a
    /// Release build is always the owner's Leaf, and every other testing argument asks here first.
    private static var testingRecoveryFolder: URL? {
        #if DEBUG
            UserDefaults.standard.string(forKey: "recoveryFolderPath").map { URL(filePath: $0) }
        #else
            nil
        #endif
    }

    /// The links a UI test hands over with `-testingLinks`, parted by spaces: opening a URL through LaunchServices
    /// starts more copies of Leaf. None in any other run.
    static var testingLinks: [URL] {
        guard isTestingRun else { return [] }
        return (UserDefaults.standard.string(forKey: "testingLinks") ?? "").split(separator: " ")
            .compactMap { URL(string: String($0)) }
    }

    /// Begins a testing run from the default settings when it was started with `-resetTestingSettings YES`.
    static func resetTestingSettingsIfAsked() {
        guard isTestingRun, UserDefaults.standard.bool(forKey: "resetTestingSettings") else { return }
        UserDefaults.standard.removePersistentDomain(forName: testingDomain)
    }

    /// How long a testing run waits at `delay`, in seconds. Zero in any other run.
    static func testingSeconds(_ delay: TestingDelay) -> TimeInterval {
        isTestingRun ? UserDefaults.standard.double(forKey: delay.rawValue) : 0
    }

    /// Waits at `delay` in a testing run that asks for it. Any other run goes on without suspending.
    static func testingPause(_ delay: TestingDelay) async {
        let seconds = testingSeconds(delay)
        if seconds > 0 { try? await Task.sleep(for: .seconds(seconds)) }  // cancelled, it only ends sooner
    }
}
