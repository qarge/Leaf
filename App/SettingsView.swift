// SPDX-License-Identifier: PolyForm-Noncommercial-1.0.0
// Copyright (c) 2026 qarge

import Editor
import KeyboardShortcuts
import LeafCore
import ServiceManagement
import SwiftUI

/// Settings, shown inside the sheet as cards. Every row says in a line what it does.
struct SettingsView: View {
    let onBack: () -> Void
    let onHide: () -> Void
    let onShowShortcuts: () -> Void
    /// Called when the notes or the archive folder changes, so the notes can be opened again from there.
    let onNotesFolderChange: (URL) -> Void
    /// How many notes are archived, and moving them all back to the notes, for switching the archive off.
    let onCountArchived: () async -> Int
    let onMoveArchivedBack: () async -> Void
    @Bindable var backups: BackupModel

    @AppStorage(Preferences.notesFolderPath) private var notesFolderPath = Preferences.defaultNotesFolder.path
    @AppStorage(Preferences.archiveFolderPath, store: Preferences.store) private var archiveFolderPath = ""
    @AppStorage(Preferences.archiveEnabled, store: Preferences.store) private var archiveEnabled = true
    /// The archived notes counted when the archive is being switched off, while Settings ask what becomes of them.
    @State private var archivedCount: Int?
    @AppStorage(Preferences.sheetOpening, store: Preferences.store) private var opening = SheetOpening.lastNote
        .rawValue
    @AppStorage(Preferences.sheetEdge, store: Preferences.store) private var sheetEdge = SheetEdge.right.rawValue
    @AppStorage(Preferences.sheetPlacement, store: Preferences.store) private var placement = SheetPlacement
        .whereLeft.rawValue
    @AppStorage(Preferences.hideOnOutsideClick, store: Preferences.store) private var hideOnOutsideClick = true
    @AppStorage(Preferences.hideAfterOpeningElsewhere, store: Preferences.store) private var hideAfterOpening = true
    @AppStorage(Preferences.showDockIcon, store: Preferences.store) private var showDockIcon = false
    @AppStorage(Preferences.theme, store: Preferences.store) private var theme = Theme.system.rawValue
    @AppStorage(Preferences.sheetTransparency, store: Preferences.store) private var transparency = Preferences
        .defaultTransparency
    @AppStorage(Preferences.hideFromScreenCapture, store: Preferences.store) private var hideFromScreenCapture = false
    @AppStorage(Preferences.showInSpotlight, store: Preferences.store) private var showInSpotlight = true
    @AppStorage(Preferences.editorFont, store: Preferences.store) private var editorFont = EditorFont.system.rawValue
    @AppStorage(Preferences.editorFontSize, store: Preferences.store) private var fontSize = Preferences.defaultFontSize
    @AppStorage(Preferences.lineSpacing, store: Preferences.store) private var lineSpacing = 0.25
    @AppStorage(Preferences.spellChecking, store: Preferences.store) private var spellChecking = true
    @AppStorage(Preferences.focusMode, store: Preferences.store) private var focusMode = false
    @AppStorage(Preferences.newNoteTemplate, store: Preferences.store) private var newNoteTemplate = ""
    @AppStorage(Preferences.dailyNoteTemplate, store: Preferences.store) private var dailyNoteTemplate = ""
    @AppStorage(Preferences.typewriterMode, store: Preferences.store) private var typewriterMode = false
    @AppStorage(Preferences.emojiShortcodes, store: Preferences.store) private var emojiShortcodes = true
    @AppStorage(Preferences.trashDays, store: Preferences.store) private var trashDays = 30
    @AppStorage(Preferences.dailyBackups, store: Preferences.store) private var dailyBackups = false
    @AppStorage(Preferences.encryptionMethod, store: Preferences.store) private var encryptionMethod = EncryptionMethod
        .touchID.rawValue
    @State private var launchAtLogin = Self.isLoginItemOn(SMAppService.mainApp.status)
    /// macOS registered the login item but waits for the user's approval in System Settings.
    @State private var loginItemNeedsApproval = SMAppService.mainApp.status == .requiresApproval
    @State private var loginItemError: String?
    /// Bumped by the recorder, so the warnings under the shortcut are worked out again.
    @State private var shortcutsChanged = 0
    /// The font chooser while it is open; a new one each time, so its lists are fresh.
    @State private var fontChooser: FontChooserModel?
    @State private var importer = ImportModel()
    /// The menu of what the main shortcut opens is showing, over the cards below it.
    @State private var openingMenuOpen = false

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
                LazyVStack(spacing: 12) {
                    shortcuts
                    card("Appearance", icon: "paintpalette.fill", colors: Look.Tile.appearance) {
                        SettingRow("Theme") {
                            SoftSegments(
                                selection: $theme,
                                segments: [
                                    .init(
                                        value: Theme.system.rawValue, systemImage: "circle.lefthalf.filled",
                                        label: "System"),
                                    .init(value: Theme.light.rawValue, systemImage: "sun.max", label: "Light"),
                                    .init(value: Theme.dark.rawValue, systemImage: "moon", label: "Dark"),
                                ])
                        }
                        SettingRow(
                            "Accent color", detail: "Buttons, switches and sliders, and the outline of the chosen note."
                        ) {
                            GradientSwatches()
                        }
                        SettingRow("Transparency", detail: "How much of what is behind the sheet shows through.") {
                            SoftSlider(value: $transparency, label: "Transparency").frame(width: 150)
                        }
                        SettingRow(
                            "Hide from screen capture",
                            detail: "Keeps the sheet out of screenshots and screen sharing, where macOS allows it."
                        ) { SoftToggle(isOn: $hideFromScreenCapture, label: "Hide from screen capture") }
                        SettingRow(
                            "Show notes in Spotlight",
                            detail: "Finds notes by their titles and text in macOS Spotlight. Off takes them out."
                        ) { SoftToggle(isOn: $showInSpotlight, label: "Show notes in Spotlight") }
                    }
                    card("Writing", icon: "textformat", colors: Look.Tile.writing) {
                        SettingRow("Font") {
                            // Five choices side by side need about 400 points; a narrower sheet stacks them.
                            ViewThatFits(in: .horizontal) {
                                SoftSegments(selection: $editorFont, segments: fontChoices)
                                SoftSegments(selection: $editorFont, segments: fontChoices, axis: .vertical)
                            }
                        }
                        SettingRow("Size", detail: "Points, from 8 to 96. Type any number.") {
                            NumberField(value: $fontSize, range: 8...96, label: "Size")
                        }
                        SettingRow("Line spacing") {
                            SoftSegments(
                                selection: $lineSpacing,
                                segments: [
                                    .init(value: 0.1, label: "Compact"), .init(value: 0.25, label: "Normal"),
                                    .init(value: 0.5, label: "Relaxed"),
                                ])
                        }
                        SettingRow("Focus mode", detail: "Fades every line but the one you are writing.") {
                            SoftToggle(isOn: $focusMode, label: "Focus mode")
                        }
                        SettingRow(
                            "Typewriter mode", detail: "Keeps the line you are writing in the middle of the sheet."
                        ) {
                            SoftToggle(isOn: $typewriterMode, label: "Typewriter mode")
                        }
                        SettingRow("Check spelling", detail: "Underlines words the system dictionary does not know.") {
                            SoftToggle(isOn: $spellChecking, label: "Check spelling")
                        }
                        SettingRow(
                            "Emoji shortcodes", detail: "Type :heart: for ❤️. Suggestions appear after the colon."
                        ) {
                            SoftToggle(isOn: $emojiShortcodes, label: "Emoji shortcodes")
                        }
                    }
                    card("Sheet", icon: "macwindow", colors: Look.Tile.sheet) {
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
                                        label: "Where you left it"),
                                    .init(
                                        value: SheetPlacement.pointerScreen.rawValue,
                                        systemImage: "rectangle.center.inset.filled",
                                        label: "Centred on the screen with the pointer"),
                                    .init(
                                        value: SheetPlacement.edge.rawValue,
                                        systemImage: "rectangle.righthalf.inset.filled",
                                        label: "Slides in from an edge of the screen"),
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
                            SoftToggle(isOn: $hideOnOutsideClick, label: "Hide on a click outside")
                        }
                        SettingRow(
                            "Hide after opening something",
                            detail: "After a link opens, or a note is shown in Finder."
                        ) { SoftToggle(isOn: $hideAfterOpening, label: "Hide after opening something") }
                    }
                    card("Storage", icon: "folder.fill", colors: Look.Tile.storage) {
                        folderRow(
                            "Notes", path: notesFolderPath,
                            detail: "Plain Markdown files. Pick a folder in iCloud Drive to have them on every Mac.",
                            chooseName: "Choose Notes Folder", choose: chooseNotesFolder)
                        SettingRow("Archive", detail: "Puts notes you are done with out of the way, out of All Notes.")
                        {
                            SoftToggle(isOn: archiveSwitch, label: "Archive")
                                .accessibilityIdentifier("archiveSwitch")
                        }
                        if archiveEnabled {
                            folderRow(
                                "Archive folder",
                                path: archiveFolderPath.isEmpty ? archiveDefaultPath : archiveFolderPath,
                                detail: "Where ⌘E puts a note. Notes already archived stay where they are.",
                                chooseName: "Choose Archive Folder", choose: chooseArchiveFolder)
                        }
                        SettingRow("Empty the trash after", detail: "Deleted notes wait in the trash this long.") {
                            SoftSegments(
                                selection: $trashDays,
                                segments: [
                                    .init(value: 7, label: "7 days"), .init(value: 30, label: "30 days"),
                                    .init(value: 90, label: "90 days"), .init(value: 0, label: "Never"),
                                ])
                        }
                    }
                    templateCard
                    backupCard
                    encryptionCard
                    importCard
                    card("General", icon: "gearshape.fill", colors: Look.Tile.general) {
                        SettingRow("Launch at login", detail: "Leaf starts with your Mac, ready for the shortcut.") {
                            SoftToggle(isOn: $launchAtLogin, label: "Launch at login")
                                .onChange(of: launchAtLogin) { _, enabled in setLaunchAtLogin(enabled) }
                        }
                        if let loginItemError {
                            Text(loginItemError).font(.leafCaption).foregroundStyle(.red)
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
                            SoftToggle(isOn: $showDockIcon, label: "Show icon in Dock")
                                .onChange(of: showDockIcon) { _, show in
                                    NSApp.setActivationPolicy(show ? .regular : .accessory)
                                }
                        }
                    }
                }
                .padding(12)
                .dropdownMenus()  // over every card, not under the ones after the dropdown's
            }
        }
        .overlay {
            // Modal for VoiceOver too: it reaches only what floats over Settings. Each on its own: an empty group
            // made modal hid the whole of Settings.
            if let fontChooser {
                FontChooser(model: fontChooser) { self.fontChooser = nil }.accessibilityAddTraits(.isModal)
            }
            if backups.isListOpen { BackupList(model: backups).accessibilityAddTraits(.isModal) }
            if let archivedCount { archiveQuestion(archivedCount).accessibilityAddTraits(.isModal) }
        }
        .onExitCommand(perform: onHide)
        .onAppear(perform: readLoginItemStatus)
        // What floats over Settings closes when the sheet hides; the settings themselves stay as they are.
        .onReceive(NotificationCenter.default.publisher(for: .sheetDidHide)) { _ in
            fontChooser = nil
            backups.isListOpen = false
            backups.confirming = nil
            archivedCount = nil
        }
    }

    // MARK: Archive

    /// On at once; off asks first what becomes of the notes already archived, when there are any.
    private var archiveSwitch: Binding<Bool> {
        Binding {
            archiveEnabled && archivedCount == nil
        } set: { on in
            guard !on else {
                archiveEnabled = true
                return
            }
            Task {
                let count = await onCountArchived()
                if count == 0 { archiveEnabled = false } else { archivedCount = count }
            }
        }
    }

    /// Switching the archive off with notes in it: they come back to the notes, or stay in the archive folder out of
    /// sight until the archive is on again (the owner's choice of 2026-10-06).
    private func archiveQuestion(_ count: Int) -> some View {
        ZStack {
            Color.black.opacity(0.18)
                .contentShape(Rectangle())
                .onTapGesture { archivedCount = nil }
            VStack(spacing: 12) {
                IconTile(systemImage: "archivebox.fill", colors: Look.Tile.archive, size: Look.TileSize.dialog)
                Text("Turn off the archive?").font(.leafTitle).multilineTextAlignment(.center)
                Text(
                    "Notes in the archive: \(count). They can go back to All Notes, or stay in the archive folder, out of sight until the archive is on again."
                )
                .font(.leafBody)
                .foregroundStyle(Look.muted)
                .multilineTextAlignment(.center)
                .fixedSize(horizontal: false, vertical: true)
                ViewThatFits(in: .horizontal) {
                    HStack(spacing: 10) { archiveButtons }.fixedSize()
                    VStack(spacing: 8) { archiveButtons }
                }
                .padding(.top, 4)
            }
            .padding(22)
            .frame(maxWidth: 360)
            .glassSurface(in: RoundedRectangle(cornerRadius: 20))
            .shadow(color: .black.opacity(0.2), radius: 20, y: 8)
            .padding(24)
        }
        .onExitCommand { archivedCount = nil }
    }

    @ViewBuilder private var archiveButtons: some View {
        SoftTextButton(title: "Cancel") { archivedCount = nil }
            .keyboardShortcut(.cancelAction)
        SoftTextButton(title: "Leave Them") {
            archivedCount = nil
            archiveEnabled = false
        }
        .accessibilityIdentifier("leaveArchivedButton")
        SoftTextButton(title: "Move Back", isProminent: true) {
            archivedCount = nil
            Task {
                await onMoveArchivedBack()
                archiveEnabled = false
            }
        }
        .accessibilityIdentifier("moveArchivedBackButton")
    }

    // MARK: Templates

    private var templateCard: some View {
        card("Templates", icon: "doc.badge.plus", colors: Look.Tile.templates) {
            Text("{{date}}, {{weekday}} and {{time}} are filled in when the note is made.")
                .font(.leafCaption)
                .foregroundStyle(Look.muted)
            VStack(alignment: .leading, spacing: 6) {
                Text("New notes start with")
                TextArea(text: $newNoteTemplate, label: "New notes start with")
                    .accessibilityIdentifier("newNoteTemplateField")
            }
            VStack(alignment: .leading, spacing: 6) {
                Text("Today's note starts with")
                Text("Under its title, today's date. The Today's Note shortcut opens it, or starts it.")
                    .font(.leafCaption)
                    .foregroundStyle(Look.muted)
                TextArea(text: $dailyNoteTemplate, label: "Today's note starts with")
                    .accessibilityIdentifier("dailyNoteTemplateField")
            }
        }
    }

    // MARK: Import

    private var importCard: some View {
        card("Import", icon: "square.and.arrow.down.fill", colors: Look.Tile.importing) {
            SettingRow(
                "A folder of notes",
                detail: "Markdown or text files, such as an export from Bear or Obsidian. They are copied, as they are."
            ) {
                SoftTextButton(title: "Choose…", action: importer.importFolder)
                    .accessibilityLabel("Choose Folder to Import")  // what a press does (DS-3.26)
                    .accessibilityIdentifier("importFolderButton")
            }
            SettingRow(
                "Apple Notes",
                detail:
                    "Notes you choose, turned into Markdown with their pictures. macOS asks once to let Leaf read them."
            ) {
                SoftTextButton(title: "Import", action: importer.importAppleNotes)
                    .accessibilityIdentifier("importAppleNotesButton")
            }
            Text("Imported notes go into a new notebook; nothing is changed where they come from.")
                .font(.leafCaption)
                .foregroundStyle(Look.muted)
            if importer.isWorking { ProgressView().controlSize(.small) }
            ImportChooser(model: importer)
            if let message = importer.message {
                MessageLine(
                    kind: message.isError ? .error : .info, text: Text(verbatim: message.text),
                    systemImage: message.isError ? nil : "checkmark.circle.fill"
                )
                .accessibilityIdentifier("importMessage")
            }
        }
        .animation(.easeInOut(duration: 0.35), value: importer.message)
    }

    // MARK: Encrypted notes

    /// How notes encrypted from now on open (ADR-0019); each note keeps how it was encrypted.
    private var encryptionCard: some View {
        card("Encrypted Notes", icon: "lock.fill", colors: Look.Tile.accent) {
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
        card("Backups", icon: "clock.arrow.circlepath", colors: Look.Tile.backups) {
            SettingRow(
                "Back up every day",
                detail: "A copy of every note, made once a day while Leaf runs. The 30 newest are kept."
            ) {
                SoftToggle(isOn: $dailyBackups, label: "Back up every day")
                    .onChange(of: dailyBackups) { _, on in if on { backups.backUpIfDue() } }
                    .accessibilityIdentifier("dailyBackupsSwitch")
            }
            SettingRow(
                "Backup folder",
                detail: backups.folderPath.isEmpty
                    ? "Leaf's own folder, on this Mac. Choose another, such as an external disk, to keep copies apart."
                    : "Chosen by you."
            ) {
                HStack(spacing: 6) {
                    Text((backups.folder.path as NSString).abbreviatingWithTildeInPath)
                        .foregroundStyle(Look.muted)
                        .lineLimit(1)
                        .truncationMode(.middle)
                        .frame(maxWidth: 150, alignment: .trailing)
                        .help(backups.folder.path)
                    SoftIconButton(
                        systemImage: "folder", label: "Show in Finder", size: Look.IconButtonSize.medium,
                        isBordered: false
                    ) {
                        backups.revealFolder()
                    }
                    .accessibilityIdentifier("showBackupFolderButton")
                    if !backups.folderPath.isEmpty {
                        SoftIconButton(
                            systemImage: "arrow.uturn.backward", label: "Use Leaf's Own Folder",
                            size: Look.IconButtonSize.medium,
                            isBordered: false
                        ) {
                            backups.message = nil
                            backups.folderPath = ""
                        }
                        .accessibilityIdentifier("defaultBackupFolderButton")
                    }
                    SoftTextButton(title: "Choose…", action: chooseBackupFolder)
                        .accessibilityLabel("Choose Backup Folder")
                        .accessibilityIdentifier("chooseBackupFolderButton")
                }
            }
            SettingRow("Last backup", detail: lastBackupDetail) {
                HStack(spacing: 8) {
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
                    .disabled(backups.isWorking || backups.backups.isEmpty)
                    .accessibilityIdentifier("openRestoreButton")
            }
            if let message = backups.message {
                Text(verbatim: message)
                    .font(.leafCaption)
                    .foregroundStyle(Look.muted)
                    .fixedSize(horizontal: false, vertical: true)
                    .accessibilityIdentifier("backupMessage")
            }
        }
        .onAppear(perform: backups.reload)
    }

    private var lastBackupDetail: LocalizedStringKey {
        guard let last = backups.backups.first else {
            return dailyBackups ? "None yet. The first one is made in a moment." : "None yet."
        }
        let when = last.created.formatted(.relative(presentation: .named))
        return LocalizedStringKey("\(when) · \(BackupModel.notes(last.noteCount))")  // already in the reader's language
    }

    private func chooseBackupFolder() {
        guard
            let url = chooseFolder(
                String(localized: "Choose a folder for backups of your notes"), from: backups.folder.path)
        else { return }
        let archive = archiveFolderPath.isEmpty ? archiveDefaultPath : archiveFolderPath
        if Backups.isInside(url, URL(filePath: notesFolderPath)) || Backups.isInside(url, URL(filePath: archive)) {
            backups.message = String(
                localized:
                    "That folder is inside your notes. Choose one outside them, or backups would copy themselves.")
            return
        }
        backups.message = nil
        backups.folderPath = url.path
        backups.backUpIfDue()  // only when daily backups are on
    }

    /// The four faces every Mac has, then Choose…, which opens the font chooser and, once a family is chosen, shows
    /// its name, selected.
    private var fontChoices: [SoftSegments<String>.Segment] {
        let family: String? = if case .family(let name) = EditorFont(rawValue: editorFont) { name } else { nil }
        return [
            .init(value: EditorFont.system.rawValue, label: "Default"),
            .init(value: EditorFont.rounded.rawValue, label: "Rounded"),
            .init(value: EditorFont.serif.rawValue, label: "Serif"),
            .init(value: EditorFont.monospaced.rawValue, label: "Mono"),
            .init(
                value: family == nil ? "choose" : editorFont,
                label: family.map { Text(verbatim: $0) } ?? Text("Choose…"),
                name: family == nil ? Text("Choose Font") : nil,
                isName: family != nil, action: { fontChooser = FontChooserModel() }, identifier: "otherFontsButton"),
        ]
    }

    // MARK: Shortcuts

    /// The main shortcut and what it opens. The rest live on their own screen, All Shortcuts…: dozens of recorders
    /// made Settings slow to open and to resize.
    private var shortcuts: some View {
        card("Shortcuts", icon: "command", colors: Look.Tile.shortcuts) {
            let _ = shortcutsChanged  // read so the warnings follow every change
            ShortcutRecorderRow(
                name: .toggleSheet, title: "Show or hide the sheet", keys: KeyboardShortcuts.Name.toggleSheet.label,
                issues: KeyboardShortcuts.Name.toggleSheet.issues()
            ) { shortcutsChanged += 1 }
            SettingRow("The main shortcut opens", detail: "What shows when the sheet appears.") {
                ChoiceDropdown(
                    label: "The main shortcut opens", choices: openingChoices, selection: $opening,
                    isOpen: $openingMenuOpen
                )
                .accessibilityIdentifier("mainShortcutOpensButton")
            }
            HStack {
                Spacer()
                SoftTextButton(title: "All Shortcuts…", action: onShowShortcuts)
                    .accessibilityIdentifier("allShortcutsButton")
            }
        }
    }

    private var openingChoices: [ChoiceMenu<String>.Choice] {
        [
            .init(value: SheetOpening.lastPlace.rawValue, label: "Where you left off", systemImage: "bookmark"),
            .init(value: SheetOpening.lastNote.rawValue, label: "The last note", systemImage: "note.text"),
            .init(value: SheetOpening.gallery.rawValue, label: "All notes", systemImage: "square.grid.2x2"),
            .init(value: SheetOpening.newNote.rawValue, label: "A new note", systemImage: "square.and.pencil"),
            .init(value: SheetOpening.search.rawValue, label: "Search", systemImage: "magnifyingglass"),
        ]
    }

    // MARK: Pieces

    private func card(
        _ title: LocalizedStringKey, icon: String, colors: [Color], @ViewBuilder content: () -> some View
    ) -> some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack(spacing: 9) {
                IconTile(systemImage: icon, colors: colors)
                Text(title).font(.leafHeadline)
            }
            content()
        }
        .font(.leafBody)
        .padding(16)
        .frame(maxWidth: .infinity, alignment: .leading)
        .glassSurface(in: RoundedRectangle(cornerRadius: 16))
    }

    /// - Parameter chooseName: what VoiceOver calls the Choose… button: what a press does (DS-3.26).
    private func folderRow(
        _ title: LocalizedStringKey, path: String, detail: LocalizedStringKey, chooseName: LocalizedStringKey,
        choose: @escaping () -> Void
    ) -> some View {
        SettingRow(title, detail: detail) {
            HStack(spacing: 8) {
                Text((path as NSString).abbreviatingWithTildeInPath)
                    .foregroundStyle(Look.muted)
                    .lineLimit(1)
                    .truncationMode(.middle)
                    .frame(maxWidth: 170, alignment: .trailing)
                    .help(path)
                SoftTextButton(title: "Choose…", action: choose).accessibilityLabel(chooseName)
            }
        }
    }

    private var archiveDefaultPath: String {
        URL(filePath: notesFolderPath).appending(path: "Archive").path
    }

    // MARK: Actions

    private func chooseNotesFolder() {
        guard let url = chooseFolder(String(localized: "Choose a folder for your notes"), from: notesFolderPath),
            url.path != notesFolderPath
        else { return }
        notesFolderPath = url.path
        onNotesFolderChange(url)
    }

    private func chooseArchiveFolder() {
        let current = archiveFolderPath.isEmpty ? archiveDefaultPath : archiveFolderPath
        guard let url = chooseFolder(String(localized: "Choose a folder for archived notes"), from: current),
            url.path != current
        else { return }
        archiveFolderPath = url.path
        onNotesFolderChange(URL(filePath: notesFolderPath))
    }

    private func chooseFolder(_ message: String, from path: String) -> URL? {
        let panel = NSOpenPanel()
        panel.canChooseDirectories = true
        panel.canChooseFiles = false
        panel.canCreateDirectories = true
        panel.message = message
        panel.directoryURL = URL(filePath: path)
        // The sheet never activates the app, but a modal open panel needs it.
        NSApp.activate()
        return panel.runModal() == .OK ? panel.url : nil
    }

    private func setLaunchAtLogin(_ enabled: Bool) {
        defer { readLoginItemStatus() }
        guard enabled != Self.isLoginItemOn(SMAppService.mainApp.status) else { return }
        do {
            if enabled {
                try SMAppService.mainApp.register()
            } else {
                try SMAppService.mainApp.unregister()
            }
            loginItemError = nil
        } catch {
            loginItemError = String(localized: "Could not change the login item: \(error.localizedDescription)")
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
        if launchAtLogin != Self.isLoginItemOn(status) { launchAtLogin = Self.isLoginItemOn(status) }
        loginItemNeedsApproval = status == .requiresApproval
    }
}
