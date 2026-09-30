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
    @Bindable var backups: BackupModel

    @AppStorage(Preferences.notesFolderPath) private var notesFolderPath = Preferences.defaultNotesFolder.path
    @AppStorage(Preferences.archiveFolderPath, store: Preferences.store) private var archiveFolderPath = ""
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
    @AppStorage(Preferences.outlineColor, store: Preferences.store) private var outlineColor = OutlineColor.mint
        .rawValue
    @State private var launchAtLogin = Self.isLoginItemOn(SMAppService.mainApp.status)
    /// macOS registered the login item but waits for the user's approval in System Settings.
    @State private var loginItemNeedsApproval = SMAppService.mainApp.status == .requiresApproval
    @State private var loginItemError: String?
    /// Bumped by every recorder, so the warnings under the shortcuts are worked out again.
    @State private var shortcutsChanged = 0
    /// How many shortcut groups fit side by side, at least 250 points each.
    @State private var shortcutColumns = 2
    /// The font chooser while it is open; a new one each time, so its lists are fresh.
    @State private var fontChooser: FontChooserModel?
    @State private var importer = ImportModel()

    var body: some View {
        VStack(spacing: 0) {
            SheetToolbar {
                GlassIconButton(systemImage: "chevron.left", label: "Back", action: onBack)
                    .accessibilityIdentifier("backButton")
                Text("Settings").font(.leafTitle)
                Spacer()
            }

            ScrollView {
                VStack(spacing: 12) {
                    shortcuts
                    card("Appearance", icon: "paintpalette.fill", colors: [.pink, .orange]) {
                        row("Theme") {
                            GlassSegments(
                                selection: $theme,
                                segments: [
                                    .init(
                                        value: Theme.system.rawValue, systemImage: "circle.lefthalf.filled",
                                        label: "System"),
                                    .init(value: Theme.light.rawValue, systemImage: "sun.max", label: "Light"),
                                    .init(value: Theme.dark.rawValue, systemImage: "moon", label: "Dark"),
                                ])
                        }
                        row("Outline color", detail: "Marks the chosen note in the gallery, in tiles and in the list.")
                        {
                            GradientSwatches(selection: $outlineColor)
                        }
                        row("Transparency", detail: "How much of what is behind the sheet shows through.") {
                            GlassSlider(value: $transparency, label: "Transparency").frame(width: 150)
                        }
                        row(
                            "Hide from screen capture",
                            detail: "Keeps the sheet out of screenshots and screen sharing, where macOS allows it."
                        ) { SoftToggle(isOn: $hideFromScreenCapture, label: "Hide from screen capture") }
                        row(
                            "Show notes in Spotlight",
                            detail: "Finds notes by their titles and text in macOS Spotlight. Off takes them out."
                        ) { SoftToggle(isOn: $showInSpotlight, label: "Show notes in Spotlight") }
                    }
                    card("Writing", icon: "textformat", colors: [.orange, .red]) {
                        row("Font") {
                            GlassSegments(
                                selection: $editorFont,
                                segments: [
                                    .init(value: EditorFont.system.rawValue, label: "Default"),
                                    .init(value: EditorFont.rounded.rawValue, label: "Rounded"),
                                    .init(value: EditorFont.serif.rawValue, label: "Serif"),
                                    .init(value: EditorFont.monospaced.rawValue, label: "Mono"),
                                ])
                        }
                        row("Other fonts", detail: otherFontDetail) {
                            GlassTextButton(title: "Choose…") { fontChooser = FontChooserModel() }
                                .accessibilityIdentifier("otherFontsButton")
                        }
                        row("Size", detail: "Points, from 8 to 96. Type any number.") {
                            NumberField(value: $fontSize, range: 8...96, label: "Size")
                        }
                        row("Line spacing") {
                            GlassSegments(
                                selection: $lineSpacing,
                                segments: [
                                    .init(value: 0.1, label: "Compact"), .init(value: 0.25, label: "Normal"),
                                    .init(value: 0.5, label: "Relaxed"),
                                ])
                        }
                        row("Focus mode", detail: "Fades every line but the one you are writing.") {
                            SoftToggle(isOn: $focusMode, label: "Focus mode")
                        }
                        row("Typewriter mode", detail: "Keeps the line you are writing in the middle of the sheet.") {
                            SoftToggle(isOn: $typewriterMode, label: "Typewriter mode")
                        }
                        row("Check spelling", detail: "Underlines words the system dictionary does not know.") {
                            SoftToggle(isOn: $spellChecking, label: "Check spelling")
                        }
                        row("Emoji shortcodes", detail: "Type :heart: for ❤️. Suggestions appear after the colon.") {
                            SoftToggle(isOn: $emojiShortcodes, label: "Emoji shortcodes")
                        }
                    }
                    card("Sheet", icon: "macwindow", colors: [.teal, .blue]) {
                        row(
                            "Where it appears",
                            detail:
                                "Where you left it, in the middle of the screen you point at, or sliding in from its edge."
                        ) {
                            GlassSegments(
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
                            row("Edge", detail: "The side of the screen the sheet slides in from.") {
                                GlassSegments(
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
                        row("Hide on a click outside", detail: "A click in another app sends the sheet away.") {
                            SoftToggle(isOn: $hideOnOutsideClick, label: "Hide on a click outside")
                        }
                        row(
                            "Hide after opening something",
                            detail: "After a link opens, or a note is shown in Finder."
                        ) { SoftToggle(isOn: $hideAfterOpening, label: "Hide after opening something") }
                    }
                    card("Storage", icon: "folder.fill", colors: [.cyan, .blue]) {
                        folderRow(
                            "Notes", path: notesFolderPath,
                            detail: "Plain Markdown files. Pick a folder in iCloud Drive to have them on every Mac.",
                            choose: chooseNotesFolder)
                        folderRow(
                            "Archive", path: archiveFolderPath.isEmpty ? archiveDefaultPath : archiveFolderPath,
                            detail: "Where ⌘E puts a note. Notes already archived stay where they are.",
                            choose: chooseArchiveFolder)
                        row("Empty the trash after", detail: "Deleted notes wait in the trash this long.") {
                            GlassSegments(
                                selection: $trashDays,
                                segments: [
                                    .init(value: 7, label: "7 days"), .init(value: 30, label: "30 days"),
                                    .init(value: 90, label: "90 days"), .init(value: 0, label: "Never"),
                                ])
                        }
                    }
                    templateCard
                    backupCard
                    importCard
                    card("General", icon: "gearshape.fill", colors: [Look.mint, Look.teal]) {
                        row("Launch at login", detail: "Leaf starts with your Mac, ready for the shortcut.") {
                            SoftToggle(isOn: $launchAtLogin, label: "Launch at login")
                                .onChange(of: launchAtLogin) { _, enabled in setLaunchAtLogin(enabled) }
                        }
                        if let loginItemError {
                            Text(loginItemError).font(.leafCaption).foregroundStyle(.red)
                        }
                        if loginItemNeedsApproval {
                            row(
                                "Waiting for your approval",
                                detail: "macOS asks you to allow Leaf in System Settings, under Login Items."
                            ) {
                                GlassTextButton(title: "Open Login Items") {
                                    SMAppService.openSystemSettingsLoginItems()
                                }
                            }
                        }
                        row("Show icon in Dock", detail: "Leaf always has its leaf in the menu bar.") {
                            SoftToggle(isOn: $showDockIcon, label: "Show icon in Dock")
                                .onChange(of: showDockIcon) { _, show in
                                    NSApp.setActivationPolicy(show ? .regular : .accessory)
                                }
                        }
                    }
                }
                .padding(12)
            }
        }
        .overlay {
            if let fontChooser { FontChooser(model: fontChooser) { self.fontChooser = nil } }
            if backups.isListOpen { BackupList(model: backups) }
        }
        .onExitCommand(perform: onHide)
        .onAppear(perform: readLoginItemStatus)
    }

    // MARK: Templates

    private var templateCard: some View {
        card("Templates", icon: "doc.badge.plus", colors: [.yellow, .orange]) {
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
        card("Import", icon: "square.and.arrow.down.fill", colors: [.indigo, .blue]) {
            row(
                "A folder of notes",
                detail: "Markdown or text files, such as an export from Bear or Obsidian. They are copied, as they are."
            ) {
                GlassTextButton(title: "Choose…", action: importer.importFolder)
                    .accessibilityIdentifier("importFolderButton")
            }
            row(
                "Apple Notes",
                detail:
                    "Notes you choose, turned into Markdown with their pictures. macOS asks once to let Leaf read them."
            ) {
                GlassTextButton(title: "Import", action: importer.importAppleNotes)
                    .accessibilityIdentifier("importAppleNotesButton")
            }
            Text("Imported notes go into a new notebook; nothing is changed where they come from.")
                .font(.leafCaption)
                .foregroundStyle(Look.muted)
            if importer.isWorking { ProgressView().controlSize(.small) }
            ImportChooser(model: importer)
            if let message = importer.message {
                ImportMessageCapsule(message: message).transition(.opacity.combined(with: .scale(scale: 0.95)))
            }
        }
        .animation(.easeInOut(duration: 0.35), value: importer.message)
    }

    // MARK: Backups

    private var backupCard: some View {
        card("Backups", icon: "clock.arrow.circlepath", colors: [.green, .teal]) {
            row(
                "Backup folder",
                detail: "A copy of every note, made once a day while Leaf runs. The 30 newest are kept."
            ) {
                HStack(spacing: 8) {
                    Text(
                        backups.folderPath.isEmpty
                            ? String(localized: "Not chosen")
                            : (backups.folderPath as NSString).abbreviatingWithTildeInPath
                    )
                    .foregroundStyle(Look.muted)
                    .lineLimit(1)
                    .truncationMode(.middle)
                    .frame(maxWidth: 170, alignment: .trailing)
                    .help(backups.folderPath)
                    GlassTextButton(title: "Choose…", action: chooseBackupFolder)
                        .accessibilityIdentifier("chooseBackupFolderButton")
                }
            }
            if backups.folder != nil {
                row("Last backup", detail: lastBackupDetail) {
                    HStack(spacing: 8) {
                        if backups.isWorking { ProgressView().controlSize(.small) }
                        GlassTextButton(title: "Back Up Now", action: backups.backUpNow)
                            .disabled(backups.isWorking)
                            .accessibilityIdentifier("backUpNowButton")
                    }
                }
                row(
                    "Restore",
                    detail: "Brings notes back from a backup. Nothing is lost: newer text goes to the trash."
                ) {
                    GlassTextButton(title: "Restore…") { backups.isListOpen = true }
                        .disabled(backups.isWorking || backups.backups.isEmpty)
                        .accessibilityIdentifier("openRestoreButton")
                }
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
        guard let last = backups.backups.first else { return "None yet. The first one is made in a moment." }
        let when = last.created.formatted(.relative(presentation: .named))
        return LocalizedStringKey("\(when) · \(BackupModel.notes(last.noteCount))")  // already in the reader's language
    }

    private func chooseBackupFolder() {
        let current = backups.folderPath.isEmpty ? URL.documentsDirectory.path : backups.folderPath
        guard let url = chooseFolder(String(localized: "Choose a folder for backups of your notes"), from: current)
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
        backups.backUpIfDue()
    }

    private var otherFontDetail: LocalizedStringKey {
        if case .family(let name) = EditorFont(rawValue: editorFont) { return "Writing in \(name)." }
        return "Any font on this Mac, one Apple offers to download, or a font file you add."
    }

    // MARK: Shortcuts

    private var shortcuts: some View {
        card("Shortcuts", icon: "command", colors: [.purple, .indigo]) {
            // Not a lazy grid: one rebuilt its recorders while scrolling back up, and their changing height made the
            // scroll view jump.
            let groups = shortcutGroups
            let perRow = shortcutColumns
            Grid(alignment: .topLeading, horizontalSpacing: 16, verticalSpacing: 16) {
                ForEach(Array(stride(from: 0, to: groups.count, by: perRow)), id: \.self) { start in
                    GridRow {
                        ForEach(start..<min(start + perRow, groups.count), id: \.self) { index in
                            column(groups[index].title, detail: groups[index].detail, names: groups[index].names)
                                .frame(maxWidth: .infinity, alignment: .topLeading)
                        }
                    }
                }
            }
            .onGeometryChange(for: Int.self) {
                max(1, min(4, Int(($0.size.width + 16) / (250 + 16))))
            } action: {
                shortcutColumns = $0
            }
            row("The main shortcut opens", detail: "What shows when the sheet appears.") {
                GlassSegments(
                    selection: $opening,
                    segments: [
                        .init(value: SheetOpening.lastNote.rawValue, systemImage: "note.text", label: "The last note"),
                        .init(value: SheetOpening.gallery.rawValue, systemImage: "square.grid.2x2", label: "All notes"),
                        .init(
                            value: SheetOpening.newNote.rawValue, systemImage: "square.and.pencil", label: "A new note"),
                        .init(value: SheetOpening.search.rawValue, systemImage: "magnifyingglass", label: "Search"),
                    ])
            }
            HStack {
                Spacer()
                GlassTextButton(title: "All Shortcuts…", action: onShowShortcuts)
                    .accessibilityIdentifier("allShortcutsButton")
            }
        }
    }

    private var shortcutGroups:
        [(
            title: LocalizedStringKey, detail: LocalizedStringKey,
            names: [(name: KeyboardShortcuts.Name, title: LocalizedStringResource)]
        )]
    {
        [
            ("Everywhere", "Work in any app, even when the sheet is hidden.", KeyboardShortcuts.Name.global),
            ("In the sheet", "Work while the sheet is in front.", KeyboardShortcuts.Name.inSheet),
            ("Writing", "Work while you are in a note.", KeyboardShortcuts.Name.writing),
            ("Find and replace", "The bar in a note, and the gallery's search.", KeyboardShortcuts.Name.finding),
        ]
    }

    /// What the rules say about a shortcut already set (audit AP-7). One set before the rules existed is never
    /// removed behind the user's back: it is flagged, with a way back to the default, and the recorder beside it
    /// takes a new one.
    @ViewBuilder
    private func shortcutWarnings(for name: KeyboardShortcuts.Name) -> some View {
        let issues = name.issues()
        let _ = shortcutsChanged  // read so the warnings follow every change
        if let blocking = issues.first(where: \.blocks) {
            HStack(spacing: 8) {
                Text(verbatim: blocking.message).font(.leafCaption).foregroundStyle(.orange)
                    .fixedSize(horizontal: false, vertical: true)
                GlassTextButton(title: "Use Default") {
                    KeyboardShortcuts.reset(name)
                    shortcutsChanged += 1
                }
            }
        }
        ForEach(issues.filter { !$0.blocks }, id: \.message) { warning in
            Text(verbatim: warning.message).font(.leafCaption).foregroundStyle(Look.muted)
                .fixedSize(horizontal: false, vertical: true)
        }
    }

    private func column(
        _ title: LocalizedStringKey, detail: LocalizedStringKey,
        names: [(name: KeyboardShortcuts.Name, title: LocalizedStringResource)]
    ) -> some View {
        VStack(alignment: .leading, spacing: 9) {
            VStack(alignment: .leading, spacing: 2) {
                Text(title).font(.leafBody.weight(.semibold))
                Text(detail).font(.leafCaption).foregroundStyle(Look.muted)
            }
            ForEach(names, id: \.name.rawValue) { item in
                VStack(alignment: .trailing, spacing: 4) {
                    HStack {
                        Text(item.title)
                        Spacer(minLength: 8)
                        KeyboardShortcuts.Recorder(for: item.name) { _ in shortcutsChanged += 1 }
                            .shortcutValidation(item.name.validation)
                    }
                    shortcutWarnings(for: item.name)
                }
            }
        }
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

    /// A setting: its name, a line on what it does, and the control on the right.
    private func row(
        _ title: LocalizedStringKey, detail: LocalizedStringKey? = nil, @ViewBuilder control: () -> some View
    ) -> some View {
        HStack(spacing: 12) {
            VStack(alignment: .leading, spacing: 2) {
                Text(title)
                if let detail {
                    Text(detail)
                        .font(.leafCaption)
                        .foregroundStyle(Look.muted)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
            Spacer(minLength: 8)
            control()
        }
    }

    private func folderRow(
        _ title: LocalizedStringKey, path: String, detail: LocalizedStringKey, choose: @escaping () -> Void
    ) -> some View {
        row(title, detail: detail) {
            HStack(spacing: 8) {
                Text((path as NSString).abbreviatingWithTildeInPath)
                    .foregroundStyle(Look.muted)
                    .lineLimit(1)
                    .truncationMode(.middle)
                    .frame(maxWidth: 170, alignment: .trailing)
                    .help(path)
                GlassTextButton(title: "Choose…", action: choose)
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
