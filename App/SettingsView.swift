// SPDX-License-Identifier: PolyForm-Noncommercial-1.0.0
// Copyright (c) 2026 qarge

import Editor
import KeyboardShortcuts
import LeafCore
import ServiceManagement
import SwiftUI

/// Settings, shown inside the sheet as cards. A row whose name does not say it all has a line on what it does.
struct SettingsView: View {
    /// A folder's row that says why the folder last chosen was not taken.
    private enum RefusedFolder { case notes, archive }

    /// The most the backup folder's path takes beside its buttons, in points: a long one is cut in the middle.
    private static let backupPathMaxWidth: CGFloat = 150
    /// The note's font sizes, in points.
    private static let fontSizes: ClosedRange<Double> = 8...96

    /// Back to the screen Settings came from.
    let onBack: () -> Void
    /// Hides the sheet.
    let onDismiss: () -> Void
    /// Shows the list of shortcuts.
    let onShowShortcuts: () -> Void
    /// Called when the notes or the archive folder changes, so the notes can be opened again from there.
    let onNotesFolderChange: (URL) -> Void
    /// The archive's switch, and its question before the archive goes off.
    @Bindable var archive: ArchiveSwitchModel
    /// The backups' rows and their list.
    @Bindable var backups: BackupModel

    @State private var launchesAtLogin = Self.isLoginItemOn(SMAppService.mainApp.status)
    /// macOS registered the login item but waits for the user's approval in System Settings.
    @State private var loginItemNeedsApproval = SMAppService.mainApp.status == .requiresApproval
    @State private var loginItemError: String?
    /// The folder last chosen could not be used, which its row says until the sheet hides or another is chosen.
    @State private var refusedFolder: RefusedFolder?
    @State private var shortcutsChanged = 0
    /// The font chooser while it is open; a new one each time, so its lists are fresh.
    @State private var fontChooser: FontChooserModel?
    @State private var importer = ImportModel()
    /// The menu of what the main shortcut opens is showing, over the cards below it.
    @State private var isOpeningMenuOpen = false
    @AppStorage(Preferences.notesFolderPath) private var notesFolderPath = Preferences.defaultNotesFolder.path
    @AppStorage(Preferences.archiveFolderPath, store: Preferences.store)
    private var archiveFolderPath = Preferences.defaultArchiveFolderPath
    @AppStorage(Preferences.sheetOpening, store: Preferences.store)
    private var opening = Preferences.defaultOpening.rawValue
    @AppStorage(Preferences.sheetEdge, store: Preferences.store)
    private var sheetEdge = Preferences.defaultEdge.rawValue
    @AppStorage(Preferences.sheetPlacement, store: Preferences.store)
    private var placement = Preferences.defaultPlacement.rawValue
    @AppStorage(Preferences.hideOnOutsideClick, store: Preferences.store)
    private var hidesOnOutsideClick = Preferences.hidesOnOutsideClickByDefault
    @AppStorage(Preferences.hideAfterOpeningElsewhere, store: Preferences.store)
    private var hidesAfterOpening = Preferences.hidesAfterOpeningElsewhereByDefault
    @AppStorage(Preferences.showDockIcon, store: Preferences.store)
    private var showsDockIcon = Preferences.showsDockIconByDefault
    @AppStorage(Preferences.sheetTransparency, store: Preferences.store)
    private var transparency = Preferences.defaultTransparency
    @AppStorage(Preferences.hideFromScreenCapture, store: Preferences.store)
    private var hidesFromScreenCapture = Preferences.hidesFromScreenCaptureByDefault
    @AppStorage(Preferences.showInSpotlight, store: Preferences.store)
    private var showsInSpotlight = Preferences.showsInSpotlightByDefault
    @AppStorage(Preferences.editorFontSize, store: Preferences.store) private var fontSize = Preferences.defaultFontSize
    @AppStorage(Preferences.lineSpacing, store: Preferences.store)
    private var lineSpacing = Preferences.defaultLineSpacing
    @AppStorage(Preferences.spellChecking, store: Preferences.store)
    private var checksSpelling = Preferences.checksSpellingByDefault
    @AppStorage(Preferences.focusMode, store: Preferences.store)
    private var isFocusModeOn = Preferences.isFocusModeOnByDefault
    @AppStorage(Preferences.newNoteTemplate, store: Preferences.store)
    private var newNoteTemplate = Preferences.defaultTemplate
    @AppStorage(Preferences.dailyNoteTemplate, store: Preferences.store)
    private var dailyNoteTemplate = Preferences.defaultTemplate
    @AppStorage(Preferences.typewriterMode, store: Preferences.store)
    private var isTypewriterModeOn = Preferences.isTypewriterModeOnByDefault
    @AppStorage(Preferences.emojiShortcodes, store: Preferences.store)
    private var completesEmojiShortcodes = Preferences.completesEmojiShortcodesByDefault
    @AppStorage(Preferences.trashDays, store: Preferences.store) private var trashDays = Preferences.defaultTrashDays
    @AppStorage(Preferences.dailyBackups, store: Preferences.store)
    private var backsUpDaily = Preferences.backsUpDailyByDefault
    @AppStorage(Preferences.encryptionMethod, store: Preferences.store)
    private var encryptionMethod = Preferences.defaultEncryptionMethod.rawValue

    var body: some View {
        VStack(spacing: 0) {
            SheetToolbar {
                SoftIconButton(systemImage: "chevron.left", label: "Back", action: onBack)
                    .accessibilityIdentifier("backButton")
                Text("Settings").font(.leafTitle)
                Spacer()
            }

            ScrollView {
                // Lazy: only the cards in view are built, so Settings open at once.
                LazyVStack(spacing: Look.Space.xl) {
                    shortcuts
                    ScreenCard(Text("Appearance"), systemImage: "paintpalette.fill", colors: Look.Tile.appearance) {
                        SettingRow("Theme") { ThemePicker() }
                        SettingRow(
                            "Accent color", detail: "Buttons, switches and sliders, and the outline of the chosen note."
                        ) {
                            GradientSwatches()
                        }
                        SettingRow("Transparency", detail: "How much of what is behind the sheet shows through.") {
                            SoftSlider(value: $transparency, label: "Transparency").frame(width: SoftSlider.rowWidth)
                        }
                        SettingRow(
                            "Hide from screen capture",
                            detail: "Keeps the sheet out of screenshots and screen sharing, where macOS allows it."
                        ) { SoftToggle(isOn: $hidesFromScreenCapture, label: "Hide from screen capture") }
                        SettingRow(
                            "Show notes in Spotlight",
                            detail: "Finds notes by their titles and text in macOS Spotlight. Off takes them out."
                        ) { SoftToggle(isOn: $showsInSpotlight, label: "Show notes in Spotlight") }
                    }
                    ScreenCard(Text("Writing"), systemImage: "textformat", colors: Look.Tile.writing) {
                        SettingRow("Font") { EditorFontPicker { fontChooser = FontChooserModel() } }
                        SettingRow("Size", detail: "Points, from 8 to 96. Type any number.") {
                            NumberField(value: $fontSize, range: Self.fontSizes, label: "Size")
                        }
                        SettingRow("Line spacing") {
                            SoftSegments(
                                selection: $lineSpacing,
                                segments: [
                                    .init(value: 0.1, label: "Compact"),
                                    .init(value: Preferences.defaultLineSpacing, label: "Normal"),
                                    .init(value: 0.5, label: "Relaxed"),
                                ])
                        }
                        SettingRow("Focus Mode", detail: "Fades every line but the one you are writing.") {
                            SoftToggle(isOn: $isFocusModeOn, label: "Focus Mode")
                        }
                        SettingRow(
                            "Typewriter Mode", detail: "Keeps the line you are writing in the middle of the sheet."
                        ) {
                            SoftToggle(isOn: $isTypewriterModeOn, label: "Typewriter Mode")
                        }
                        SettingRow("Check spelling", detail: "Underlines words the system dictionary does not know.") {
                            SoftToggle(isOn: $checksSpelling, label: "Check spelling")
                        }
                        SettingRow(
                            "Emoji shortcodes", detail: "Type :heart: for ❤️. Suggestions appear after the colon."
                        ) {
                            SoftToggle(isOn: $completesEmojiShortcodes, label: "Emoji shortcodes")
                        }
                    }
                    ScreenCard(Text("Sheet"), systemImage: "macwindow", colors: Look.Tile.sheet) {
                        SettingRow(
                            "Where it appears",
                            detail:
                                "Where you left it, in the middle of the screen you point at, or sliding in from its edge."
                        ) {
                            SoftSegments(
                                selection: $placement,
                                segments: [
                                    .init(
                                        value: SheetPlacement.whereLeft.rawValue, systemImage: "pin",
                                        label: "Where You Left It"),
                                    .init(
                                        value: SheetPlacement.pointerScreen.rawValue,
                                        systemImage: "rectangle.center.inset.filled",
                                        label: "Centered on the Screen with the Pointer"),
                                    .init(
                                        value: SheetPlacement.edge.rawValue,
                                        systemImage: "rectangle.righthalf.inset.filled",
                                        label: "Slides In from an Edge of the Screen"),
                                ])
                        }
                        if placement == SheetPlacement.edge.rawValue {
                            SettingRow("Edge", detail: "The side of the screen the sheet slides in from.") {
                                SoftSegments(
                                    selection: $sheetEdge,
                                    segments: [
                                        .init(
                                            value: SheetEdge.left.rawValue, systemImage: "arrow.right.to.line",
                                            label: "Left"),
                                        .init(
                                            value: SheetEdge.top.rawValue, systemImage: "arrow.down.to.line",
                                            label: "Top"),
                                        .init(
                                            value: SheetEdge.right.rawValue, systemImage: "arrow.left.to.line",
                                            label: "Right"),
                                    ])
                            }
                        }
                        SettingRow("Hide on a click outside", detail: "A click in another app sends the sheet away.") {
                            SoftToggle(isOn: $hidesOnOutsideClick, label: "Hide on a click outside")
                        }
                        SettingRow(
                            "Hide after opening something",
                            detail: "After a link opens, or a note is shown in Finder."
                        ) { SoftToggle(isOn: $hidesAfterOpening, label: "Hide after opening something") }
                    }
                    ScreenCard(Text("Storage"), systemImage: "folder.fill", colors: Look.Tile.storage) {
                        FolderRow(
                            title: "Notes", path: notesFolderPath,
                            detail: "Plain Markdown files. Pick a folder in iCloud Drive to have them on every Mac.",
                            chooseName: "Choose Notes Folder", onChoose: chooseNotesFolder
                        )
                        // A new folder opens a new store, and the notes still moving out of the archive would stay in
                        // the old one, out of sight: folder choices and Restore wait for the move. They wait for a
                        // restore too, which opens its folder anew as it ends, over the one chosen meanwhile.
                        .disabled(archive.isUnarchiving || backups.isRestoring)
                        if refusedFolder == .notes { ArchiveHoldsNotesLine() }
                        SettingRow("Archive", detail: "Puts notes you are done with out of the way, out of All Notes.")
                        {
                            SoftToggle(isOn: $archive.isSwitchOn, label: "Archive")
                                .disabled(archive.isUnarchiving || backups.isRestoring)  // a restore opens a new store
                                .accessibilityIdentifier("archiveSwitch")
                        }
                        if archive.isArchiveEnabled {
                            FolderRow(
                                title: "Archive folder",
                                path: archiveFolder.path,
                                detail: "Where archived notes go. Those already archived stay where they are.",
                                chooseName: "Choose Archive Folder", onChoose: chooseArchiveFolder
                            )
                            .disabled(archive.isUnarchiving || backups.isRestoring)
                            if refusedFolder == .archive { ArchiveHoldsNotesLine() }
                        }
                        SettingRow("Empty the trash after", detail: "Deleted notes wait in the trash this long.") {
                            SoftSegments(
                                selection: $trashDays,
                                segments: [
                                    .init(value: 7, label: "7 Days"),
                                    .init(value: Preferences.defaultTrashDays, label: "30 Days"),
                                    .init(value: 90, label: "90 Days"), .init(value: 0, label: "Never"),
                                ])
                        }
                    }
                    templateCard
                    backupCard
                    encryptionCard
                    importCard
                    ScreenCard(Text("General"), systemImage: "gearshape.fill", colors: Look.Tile.general) {
                        SettingRow("Launch at login", detail: "Leaf starts with your Mac, ready for the shortcut.") {
                            SoftToggle(isOn: $launchesAtLogin, label: "Launch at login")
                                .onChange(of: launchesAtLogin) { _, isOn in setLaunchAtLogin(isOn) }
                        }
                        if let loginItemError {
                            MessageLine(kind: .error, text: Text(verbatim: loginItemError))
                        }
                        if loginItemNeedsApproval {
                            SettingRow(
                                "Waiting for your approval",
                                detail: "macOS asks you to allow Leaf in System Settings, under Login Items."
                            ) {
                                SoftTextButton(title: "Open Login Items") {
                                    SMAppService.openSystemSettingsLoginItems()
                                }
                            }
                        }
                        SettingRow("Show icon in Dock", detail: "Leaf always has its leaf in the menu bar.") {
                            SoftToggle(isOn: $showsDockIcon, label: "Show icon in Dock")
                                .onChange(of: showsDockIcon) { _, showsIcon in
                                    NSApp.setActivationPolicy(showsIcon ? .regular : .accessory)
                                }
                        }
                    }
                }
                .padding(Look.Space.xl)
                .dropdownMenus()  // over every card, not under the ones after the dropdown's
            }
        }
        .overlay {
            // Modal for VoiceOver too: it reaches only what floats over Settings. Each on its own: an empty group
            // made modal hid the whole of Settings.
            if let fontChooser {
                FontChooserView(model: fontChooser) { self.fontChooser = nil }
            }
            if backups.isListOpen { BackupListView(model: backups) }
            // The notes to import are found while Settings stay in use, Apple Notes' after minutes: found while another
            // card shows, or under one that comes later, the list waits, or that card's Return and Esc would answer
            // under the dimming. A menu or a bubble open under it closes as it comes (`cardDidShow`).
            if fontChooser == nil, !backups.isListOpen, archive.archivedCount == nil {
                ImportChooserView(model: importer)
            }
            archiveQuestion
        }
        .onExitCommand(perform: onDismiss)
        .onAppear(perform: readLoginItemStatus)
        // Back, or All Shortcuts: a count of the archive that ends later would ask "Turn off the archive?" when
        // Settings next open, long after the press; it goes with Settings, as it does when the sheet hides.
        .onDisappear(perform: archive.dismiss)
        // What floats over Settings closes when the sheet hides; the settings themselves stay as they are.
        .onReceive(NotificationCenter.default.publisher(for: .sheetDidHide)) { _ in
            fontChooser = nil
            refusedFolder = nil
            backups.isListOpen = false
            backups.confirming = nil
            importer.choice = nil
            archive.dismiss()
        }
    }

    // MARK: Archive

    private var archiveFolder: URL {
        Preferences.archiveFolderInUse(chosen: archiveFolderPath, notes: notesFolderPath)
    }

    /// Switching the archive off with notes in it: they come back to the notes, or stay in the archive folder out of
    /// sight until the archive is on again (`ArchiveSwitchModel`).
    @ViewBuilder
    private var archiveQuestion: some View {
        // It waits for a card already open, and for a restore still running once its list closed: a restore opens a
        // new store mid-move, and two cards' Return would answer at once. A backup only reads: it never hides it.
        if let count = archive.archivedCount, fontChooser == nil, !backups.isListOpen, !backups.isRestoring {
            OverlayCard(
                kind: .question, systemImage: "archivebox.fill", colors: Look.Tile.archive,
                title: Text("Turn off the archive?"),
                detail: Text(
                    "Notes in the archive: \(count). They can go back to All Notes, or stay in the archive folder, out of sight until the archive is on again."
                ),
                onCancel: archive.dismiss
            ) {
            } actions: {
                SoftTextButton(title: "Leave Them", action: archive.leaveArchived)
                    .accessibilityIdentifier("leaveArchivedButton")
                SoftTextButton(title: "Unarchive Them", isProminent: true, action: archive.unarchiveAll)
                    // Return, since the notes can be archived again (DS-3.7).
                    .keyboardShortcut(.defaultAction)
                    .accessibilityIdentifier("moveArchivedBackButton")
            }
        }
    }

    // MARK: Templates

    private var templateCard: some View {
        ScreenCard(
            Text("Templates"), systemImage: "doc.badge.plus", colors: Look.Tile.templates,
            detail: Text("{{date}}, {{weekday}} and {{time}} are filled in when the note is made.")
        ) {
            SettingRow("New notes start with") {
                TextArea(text: $newNoteTemplate, label: "New notes start with")
                    .accessibilityIdentifier("newNoteTemplateField")
            }
            SettingRow(
                "Today’s note starts with",
                detail: "Under its title, today’s date. The Today’s Note shortcut opens it, or starts it."
            ) {
                TextArea(text: $dailyNoteTemplate, label: "Today’s note starts with")
                    .accessibilityIdentifier("dailyNoteTemplateField")
            }
        }
    }

    // MARK: Import

    private var importCard: some View {
        ScreenCard(Text("Import"), systemImage: "square.and.arrow.down.fill", colors: Look.Tile.importing) {
            SettingRow(
                "Markdown or text files",
                detail:
                    "Files you choose, or a folder of them, such as an export from Bear or Obsidian. They are copied, as they are."
            ) {
                SoftTextButton(title: "Choose…", action: importer.importFiles)
                    .accessibilityLabel("Choose Files to Import")  // what a press does (DS-3.26)
                    .accessibilityIdentifier("importFolderButton")
            }
            SettingRow(
                "Apple Notes",
                detail:
                    "Notes you choose, turned into Markdown with their pictures. macOS asks once to let Leaf read them."
            ) {
                SoftTextButton(title: "apple-notes.import", action: importer.importAppleNotes)
                    .accessibilityIdentifier("importAppleNotesButton")
            }
            Text("Imported notes go into a new notebook; nothing is changed where they come from.")
                .font(.leafCaption)
                .foregroundStyle(Look.muted)
            if importer.isWorking { ProgressView().controlSize(.small) }
            if let message = importer.message {
                MessageLine(
                    kind: message.isError ? .error : .info, text: Text(verbatim: message.text),
                    systemImage: message.isError ? nil : "checkmark.circle.fill"
                )
                .accessibilityIdentifier("importMessage")
            }
        }
        // The rows make room as the message fades in, at its pace (DS-2.15).
        .animation(.easeOut(duration: Look.Motion.quick), value: importer.message)
    }

    // MARK: Encrypted notes

    /// How notes encrypted from now on open (ADR-0019); each note keeps how it was encrypted.
    private var encryptionCard: some View {
        ScreenCard(Text("Encrypted Notes"), systemImage: "lock.fill", colors: Look.Tile.accent) {
            if NoteEnclave.isAvailable {
                SettingRow(
                    "Encrypt new notes with",
                    detail: NoteEnclave.usesTouchID  // no sensor: the Mac's password stands for it
                        ? "Touch ID notes open only on this Mac. If it is erased or replaced, they cannot be opened."
                        : "Mac’s Password notes open only on this Mac. If it is erased or replaced, they cannot be opened."
                ) {
                    SoftSegments(
                        selection: $encryptionMethod,
                        segments: [
                            .init(
                                value: EncryptionMethod.touchID.rawValue,
                                label: NoteEnclave.usesTouchID ? "Touch ID" : "Mac’s Password"),
                            .init(value: EncryptionMethod.password.rawValue, label: "Password"),
                            .init(value: EncryptionMethod.both.rawValue, label: "Both"),
                        ])
                }
            } else {
                SettingRow(
                    "Encrypt new notes with",
                    detail: "Touch ID needs this Mac’s Secure Enclave, which Leaf cannot use here."
                ) {
                    Text("Password").foregroundStyle(Look.muted)
                }
            }
        }
    }

    // MARK: Backups

    private var backupCard: some View {
        ScreenCard(Text("Backups"), systemImage: "clock.arrow.circlepath", colors: Look.Tile.backups) {
            SettingRow(
                "Back up every day",
                detail: "A backup of every note, made once a day while Leaf runs. The 30 newest are kept."
            ) {
                SoftToggle(isOn: $backsUpDaily, label: "Back up every day")
                    .onChange(of: backsUpDaily) { _, isOn in if isOn { backups.backUpIfDue() } }
                    .accessibilityIdentifier("dailyBackupsSwitch")
            }
            SettingRow(
                "Backup folder",
                detail: backups.folderPath.isEmpty
                    ? "Leaf’s own folder, on this Mac. Choose another, such as an external disk, to keep backups apart."
                    : "Chosen by you."
            ) {
                HStack(spacing: Look.Space.s) {
                    FolderRow.PathLabel(backups.folder.path, maxWidth: Self.backupPathMaxWidth)
                    SoftIconButton(
                        systemImage: Look.Symbol.finder, label: "Show in Finder", size: Look.IconButtonSize.medium,
                        isBordered: false
                    ) {
                        backups.revealFolder()
                    }
                    .accessibilityIdentifier("showBackupFolderButton")
                    if !backups.folderPath.isEmpty {
                        SoftIconButton(
                            systemImage: "arrow.uturn.backward", label: "Use Leaf’s Own Folder",
                            size: Look.IconButtonSize.medium,
                            isBordered: false
                        ) {
                            backups.useDefaultFolder()
                        }
                        .accessibilityIdentifier("defaultBackupFolderButton")
                    }
                    SoftTextButton(title: "Choose…", action: chooseBackupFolder)
                        .accessibilityLabel("Choose Backup Folder")
                        .accessibilityIdentifier("chooseBackupFolderButton")
                }
            }
            SettingRow("Last backup", detail: lastBackupDetail) {
                HStack(spacing: Look.Space.m) {
                    if backups.isWorking { ProgressView().controlSize(.small) }
                    SoftTextButton(title: "Back Up Now", action: backups.backUpNow)
                        .disabled(backups.isWorking)
                        .accessibilityIdentifier("backUpNowButton")
                }
            }
            SettingRow(
                "Restore",
                detail: "Brings notes back from a backup. Nothing is lost: newer text goes to the trash."
            ) {
                SoftTextButton(title: "Restore…") { backups.isListOpen = true }
                    .disabled(backups.isWorking || backups.backups.isEmpty || archive.isUnarchiving)
                    .accessibilityIdentifier("openRestoreButton")
            }
            if let message = backups.message {
                MessageLine(
                    kind: message.isError ? .error : .info, text: Text(verbatim: message.text),
                    systemImage: message.isError ? nil : "checkmark.circle.fill"
                )
                .accessibilityIdentifier("backupMessage")
            }
        }
        .onAppear(perform: backups.reload)
    }

    private var lastBackupDetail: LocalizedStringKey {
        guard let last = backups.backups.first else {
            return backsUpDaily ? "None yet. The first one is made in a moment." : "None yet."
        }
        let when = last.created.formatted(.relative(presentation: .named))
        // One format, "%@ · %@", its parts in the reader's language already (CV-12.3).
        return "\(when) · \(BackupModel.notes(last.noteCount))"
    }

    private func chooseBackupFolder() {
        guard
            let url = OpenPanel.chooseFolder(
                String(localized: "Choose a folder for backups of your notes"), from: backups.folder.path)
        else { return }
        backups.useFolder(url, outside: [URL(filePath: notesFolderPath), archiveFolder])
    }

    // MARK: Shortcuts

    /// The main shortcut and what it opens. The rest live on their own screen, All Shortcuts: dozens of recorders
    /// made Settings slow to open and to resize.
    private var shortcuts: some View {
        ScreenCard(Text("Shortcuts"), systemImage: "command", colors: Look.Tile.shortcuts) {
            let _ = shortcutsChanged  // read so the warnings follow every change
            ShortcutRecorderRow(.toggleSheet, title: "Show or Hide the Sheet") { shortcutsChanged += 1 }
            SettingRow("The main shortcut opens", detail: "What shows when the sheet appears.") {
                ChoiceDropdown(
                    label: "The main shortcut opens", choices: openingChoices, selection: $opening,
                    isOpen: $isOpeningMenuOpen
                )
                .accessibilityIdentifier("mainShortcutOpensButton")
            }
            HStack(spacing: 0) {
                Spacer()
                SoftTextButton(title: "All Shortcuts", action: onShowShortcuts)
                    .accessibilityIdentifier("allShortcutsButton")
            }
        }
    }

    private var openingChoices: [ChoiceMenu<String>.Choice] {
        [
            .init(value: SheetOpening.lastPlace.rawValue, label: "Where You Left Off", systemImage: "bookmark"),
            .init(value: SheetOpening.lastNote.rawValue, label: "The Last Note", systemImage: "note.text"),
            .init(value: SheetOpening.gallery.rawValue, label: "Gallery", systemImage: "square.grid.2x2"),
            .init(value: SheetOpening.newNote.rawValue, label: "A New Note", systemImage: "square.and.pencil"),
            .init(value: SheetOpening.search.rawValue, label: "Search", systemImage: "magnifyingglass"),
        ]
    }

    // MARK: Actions

    private func chooseNotesFolder() {
        guard let url = OpenPanel.chooseNotesFolder(from: notesFolderPath) else { return }
        let isUsable = Preferences.canKeepNotes(in: url, besideArchive: archiveFolderPath)
        refusedFolder = isUsable ? nil : .notes
        guard isUsable else { return }
        notesFolderPath = url.path
        onNotesFolderChange(url)
    }

    private func chooseArchiveFolder() {
        let current = archiveFolder.path
        guard let url = OpenPanel.chooseFolder(String(localized: "Choose a folder for archived notes"), from: current),
            url.path != current
        else { return }
        let isUsable = Preferences.canKeepNotes(in: URL(filePath: notesFolderPath), besideArchive: url.path)
        refusedFolder = isUsable ? nil : .archive
        guard isUsable else { return }
        Preferences.rememberArchiveFolder()  // its notes stay where they are, and may link a picture
        archiveFolderPath = url.path
        onNotesFolderChange(URL(filePath: notesFolderPath))
    }

    private func setLaunchAtLogin(_ isOn: Bool) {
        defer { readLoginItemStatus() }
        guard isOn != Self.isLoginItemOn(SMAppService.mainApp.status) else { return }
        do {
            if isOn {
                try SMAppService.mainApp.register()
            } else {
                try SMAppService.mainApp.unregister()
            }
            loginItemError = nil
        } catch {
            Log.app.error("Could not change the login item: \(error.localizedDescription, privacy: .private)")
            loginItemError = String(localized: "Leaf could not change the login item: \(error.localizedDescription)")
        }
    }

    /// Registered, or registered and waiting for approval. `.notFound` (a fresh install, a build run from Xcode)
    /// is off, so turning the switch on registers Leaf (review RV-1).
    private static func isLoginItemOn(_ status: SMAppService.Status) -> Bool {
        status == .enabled || status == .requiresApproval
    }

    /// The switch follows the real status, which System Settings can change while Leaf runs (audit AP-4).
    private func readLoginItemStatus() {
        let status = SMAppService.mainApp.status
        if launchesAtLogin != Self.isLoginItemOn(status) { launchesAtLogin = Self.isLoginItemOn(status) }
        loginItemNeedsApproval = status == .requiresApproval
    }
}
