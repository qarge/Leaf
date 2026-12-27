// SPDX-License-Identifier: PolyForm-Noncommercial-1.0.0
// Copyright (c) 2026 qarge

import AppKit
import Editor
import LeafCore
import MarkdownEngine
import SwiftUI
import os

/// The floating sheet: one note in the live Markdown editor, the gallery of all notes, search or Settings, all in the
/// same window.
final class SheetController: NSObject {
    /// The screens of the sheet.
    enum Mode {
        case editor
        case gallery
        case settings
        case shortcuts
        case welcome
    }

    /// The shortest side, in points, of a window `appInFront` counts as one a person sees.
    private static let smallestWindowInFront: CGFloat = 50

    /// The sheet's size until the person resizes it (AppKit keeps the size they choose).
    private static let firstSize = NSSize(width: 520, height: 440)
    /// The sheet is never lower than this.
    private static let minimumHeight: CGFloat = 200
    /// The sheet's material, behind the window (DS-2.11).
    private static let material = NSVisualEffectView.Material.hudWindow

    /// The floating window.
    let panel: SheetPanel
    /// The sheet's own background: a blur of what is behind the window, dimmed by the transparency setting.
    private let backdrop = NSVisualEffectView()
    private let paper = PaperView()
    /// What the window holds: the screens, and the menus and cards over them.
    let container = NSView()
    /// The note's text.
    let editor = MarkdownEditor()
    /// An encrypted note's lock, in the editor's place while the note is locked, and the card that encrypts one.
    let lockModel = LockModel()
    /// The lock's view, drawn from `lockModel`.
    lazy var lockView = topAligned(NSHostingView(rootView: LockedNoteView(model: lockModel)))
    /// The card that encrypts a note or changes its password, while it is open.
    var encryptCard: NSView?
    /// A password change is being made: the lock after hiding leaves the note to it, and it locks the note as it ends.
    var isChangingPassword = false
    private var tableControls: TableControls?
    /// The gallery's notes and choices.
    let gallery = GalleryModel()
    /// Backups into the folder chosen in Settings (ADR-0013), checked every half hour.
    let backups = BackupModel()
    /// Asks every half hour whether a daily backup is due, and which notes delete themselves.
    var backupTimer: Timer?
    /// The notes in Spotlight.
    let spotlight = SpotlightIndex()
    /// The reminders in the notes.
    let reminders = ReminderClock()
    private lazy var galleryView = topAligned(NSHostingView(rootView: GalleryView(model: gallery)))
    private lazy var settingsView = topAligned(
        NSHostingView(
            rootView: SettingsView(
                onBack: { [weak self] in self?.closeOverlay() },
                onDismiss: { [weak self] in self?.hide() },
                onShowShortcuts: { [weak self] in self?.showShortcutsFromSettings() },
                onNotesFolderChange: { [weak self] folder in self?.onNotesFolderChange?(folder) },
                archive: archiveSwitch, backups: backups)))
    /// Settings' archive switch, made with Settings after launch: it reads the setting as it starts.
    private lazy var archiveSwitch: ArchiveSwitchModel = {
        let model = ArchiveSwitchModel()
        model.onCountArchived = { [weak self] in
            await Preferences.testingPause(.count)  // a UI test types while Settings wait
            return await self?.archivedNotes().count ?? 0
        }
        model.onUnarchiveAll = { [weak self] in await self?.moveArchivedBack() }
        return model
    }()
    /// The strip above the note: back to the gallery, a new note, find, the outline and the More menu.
    private lazy var editorToolbar = topAligned(
        NSHostingView(
            rootView: EditorToolbar(
                model: toolbarModel, info: noteInfo, find: find,
                onBack: { [weak self] in Task { await self?.toggleGallery() } },
                onNewNote: { [weak self] in self?.startNewNote() },
                onFind: { [weak self] in self?.toggleFind() },
                onOutline: { [weak self] in self?.toggleOutline() },
                onMore: { [weak self] in self?.toggleMoreMenu() })))
    /// The strip's state: its More menu and where its buttons are.
    let toolbarModel = EditorToolbarModel()
    /// The More menu while it is open, drawn over the note like the table's menu.
    var moreMenu: HostedMenu?
    /// Where the More menu is, so its own clicks go on.
    let moreMenuAnchor = ViewAnchor()
    /// Clicks and Esc while the More menu is open.
    let moreMenuEvents = MenuEvents()
    /// Find and replace, floating under the toolbar while ⌘F is on.
    lazy var findBar = ArrowCursorHostingView(rootView: AnyView(FindBarView(model: find)))
    /// The note's headings and length.
    let noteInfo = NoteInfoModel()
    /// The list of the note's headings, floating under the toolbar.
    lazy var outline = HostedMenu(OutlineView(model: noteInfo))
    /// Clicks while the outline is open: one beside it closes it (CV-11.8).
    let outlineEvents = MenuEvents()
    /// The count of words waiting for typing to pause.
    var statsTask: Task<Void, Never>?
    /// The find bar's state.
    let find = FindModel()
    private lazy var shortcutsView = topAligned(
        NSHostingView(
            rootView: ShortcutsView(
                onBack: { [weak self] in self?.closeOverlay() }, onDismiss: { [weak self] in self?.hide() })))
    private lazy var welcomeView = topAligned(
        NSHostingView(
            rootView: WelcomeView(
                backups: backups,
                onStart: { [weak self] in self?.finishWelcome() },
                onNotesFolderChange: { [weak self] folder in self?.onNotesFolderChange?(folder) })))
    /// The screen in view.
    var mode = Mode.editor
    /// Where Back in Settings and Esc in search return to: the editor or the gallery.
    private var returnMode = Mode.editor
    /// Settings were opened over a note, so Back goes to the gallery the way ⌘O does.
    private var settingsLeftNote = false
    /// The cheat sheet was opened from Settings, so Back goes there.
    private var returnsToSettings = false
    private var outsideClickMonitor: Any?
    /// The sheet's size before the maximize shortcut, to restore on the next press.
    private var frameBeforeMaximize: NSRect?
    private var maximizedFrame: NSRect?
    /// Another notes folder was chosen, or a restore asks for this one to be opened anew.
    var onNotesFolderChange: ((URL) -> Void)?
    /// The notes folder's store; nil until it is open.
    var store: NoteStore?
    /// Set with every note shown, and when Encrypt or Remove Encryption writes the one in view without showing it
    /// again: the editor seals what is pasted into an encrypted note.
    var note: Note? {
        didSet { editor.holdsEncryptedNote = note?.isEncrypted == true }
    }
    /// Tells when something changes in the notes folder.
    var watcher: FolderWatcher?
    /// The notes whose failed save was reported and that no save has gone well for since: their next failure says
    /// nothing.
    var notesNotSaved: Set<UUID?> = []
    /// Alerts that came while the sheet was hidden, shown one at a time (`presentAlert`).
    var waitingAlerts: [(alert: NSAlert, answer: ((NSApplication.ModalResponse) -> Void)?)] = []
    /// The last other app that became active: the one the user was in before Leaf, which gets the keyboard back.
    private var lastOtherApp = NSWorkspace.shared.frontmostApplication.flatMap { $0 == .current ? nil : $0 }
    private let signposter = OSSignposter(subsystem: "Leaf", category: "Sheet")
    /// Saves the sheet's note as it is typed.
    lazy var autosaver: Autosaver<ContinuousClock> = {
        let autosaver = Autosaver { [weak self] in try await self?.saveCurrentText() }
        autosaver.onError = { [weak self] error in self?.reportSaveError(error, of: self?.note?.id) }
        return autosaver
    }()

    // The state of the parts in SheetController+….swift: extensions cannot keep stored properties.

    /// The notes folder is open: its interrupted saves are replayed, and the last note and the windows are back.
    var isFolderOpen = false
    /// Links, Shortcuts actions, Spotlight choices and new notes that arrived before the notes folder was open (Leaf
    /// launched to run them, or another folder chosen a moment ago).
    var pendingLinks: [@MainActor () async -> Void] = []
    /// The link being carried out: the next waits for it, so two links in a row never interleave their notes.
    var linkInProgress: Task<Void, Never>?
    /// The notes open in their own windows.
    var stickies: [StickyNoteWindow] = []
    /// The notes opened in this session, by id (a rename or a move keeps them), and where ⌘[ and ⌘] stand.
    var history: [UUID] = []
    /// The place in `history` of the note in view; -1 before the first.
    var historyIndex = -1
    /// The file ⌘[ or ⌘] is opening, so its note is not recorded as a new one. Not the note's id: a file without one
    /// gets a new one at every open.
    var historyTarget: URL?
    /// How many switches anything but ⌘[ and ⌘] asked for: one since the press is where the person is now.
    var switchesOutsideHistory = 0
    /// The last ⌘[ or ⌘]: the next one waits for it.
    var historyWalk: Task<Void, Never>?
    /// The notes being opened, by resolved path (`holdOpening`).
    var notesOpening: [String] = []
    /// Waiting for an opening to end (`waitWhileOpening`): resumed whenever one does.
    var openingWaiters: [CheckedContinuation<Void, Never>] = []
    /// How many switches to another note were asked for (`switchTo`): the one asked for last is the one shown.
    var switchesAsked = 0
    /// The text a note started with before anyone typed: empty, or its template.
    var pristineText = ""
    /// The pasted pictures still being written, by the place claimed for each: quitting waits for them.
    var pictureWrites: [URL: Task<Void, Never>] = [:]
    /// The reading of titles and tags for the editor's suggestions; a later one takes its place.
    var suggestionScan: Task<Void, Never>?
    /// The gallery's notes are being read.
    var isGalleryReloading = false
    /// The notes folder whose interrupted saves `start` has replayed: a gallery read that began before that missed
    /// what they wrote.
    var recoveredStore: NoteStore?
    /// A change came while the gallery's notes were read: they are read once more.
    var shouldReloadGalleryAgain = false
    /// How many times another place was asked for: only the last one's notes are shown.
    var sourceSwitches = 0
    /// Bumped by each opening of the gallery that waits for a place's notes, and by anything that takes the sheet
    /// elsewhere meanwhile (hiding it, another screen): the opening shows the gallery only if nothing came after it.
    private var galleryOpenings = 0
    /// A slide out is under way; showing again turns it round.
    private var isSlidingOut = false
    /// Counts the times the sheet was hidden, so that what waited can tell whether it was sent away meanwhile.
    private(set) var hidings = 0
    /// The sheet is back only for the keys kept for a new note, and hides once they are in it (`holdKeys`), unless it
    /// is asked for while it is still hidden.
    var hidesAfterKeys = false
    /// Counts the slides out: the end of one turned round never takes off the sheet while a later one slides.
    private var slideOuts = 0
    /// The notes are in Spotlight, as `applyAppearanceSettings` last found the setting.
    private var showsInSpotlight = Preferences.isOn(
        Preferences.showInSpotlight, byDefault: Preferences.showsInSpotlightByDefault)
    /// The block observers' tokens, each with its centre, removed when the controller goes (CV-7.5).
    private var observers: [(center: NotificationCenter, token: any NSObjectProtocol)] = []

    override init() {
        panel = SheetPanel(
            contentRect: NSRect(origin: .zero, size: Self.firstSize),
            styleMask: [.nonactivatingPanel, .titled, .closable, .resizable, .fullSizeContentView],
            backing: .buffered, defer: false)
        panel.level = .floating
        panel.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary]
        panel.title = "Leaf"  // not shown; VoiceOver and the Window menu name the sheet by it
        panel.titleVisibility = .hidden
        panel.titlebarAppearsTransparent = true
        panel.isMovableByWindowBackground = true
        panel.hidesOnDeactivate = false
        panel.isReleasedWhenClosed = false
        panel.minSize = NSSize(width: GalleryView.toolbarMinimum, height: Self.minimumHeight)
        panel.center()
        // AppKit keeps the frame in the standard defaults, which testing runs share with the owner's Leaf.
        if !Preferences.isTestingRun { panel.setFrameAutosaveName("Sheet") }
        // A frame saved while the sheet could be narrower comes back as wide as the sheet may be now.
        var frame = panel.frame
        frame.size.width = max(frame.width, panel.minSize.width)
        panel.setFrame(frame, display: false)

        // No traffic lights: Esc, a click outside or the shortcut hide the sheet.
        for button in [NSWindow.ButtonType.closeButton, .miniaturizeButton, .zoomButton] {
            panel.standardWindowButton(button)?.isHidden = true
        }
        // The app stays inactive, but the controls still light up under the pointer.
        panel.acceptsMouseMovedEvents = true
        panel.isOpaque = false
        panel.backgroundColor = .clear
        backdrop.material = Self.material
        backdrop.blendingMode = .behindWindow
        backdrop.state = .active
        for view in [backdrop, paper] {
            view.frame = container.bounds
            view.autoresizingMask = [.width, .height]
            container.addSubview(view)
        }
        panel.contentView = container

        editor.textView.isEditable = false  // until a note is loaded
        editor.textView.setAccessibilityIdentifier("noteEditor")
        editor.textView.setAccessibilityLabel(String(localized: "Note"))
        editor.copyLabel = String(localized: "code-block.copy", defaultValue: "Copy")
        editor.copiedLabel = String(localized: "code-block.copied", defaultValue: "Copied")
        editor.copyCodeBlockLabel = String(localized: "Copy Code Block")
        editor.suggestionsLabel = String(localized: "Suggestions")
        super.init()
        tableControls = TableControls(editor: editor, container: container)
        editor.textView.reminderMenu = ReminderClock.menuItem()
        reminders.onNotAllowed = { [weak self] in self?.showNotificationsOffAlert() }
        show(editor.scrollView, withToolbar: true)
        applyAppearanceSettings()
        editor.onTextChange = { [weak self] in
            guard let self else { return }
            autosaver.noteChanged()
            scheduleStats()
            if find.isVisible { find.showProgress(editor.findProgress) }  // the matches moved with the text
        }
        editor.onCancel = { [weak self] in  // Esc closes the outline first, then hides the sheet
            guard let self else { return }
            noteInfo.isOutlineOpen ? closeOutline() : hide()
        }
        noteInfo.onJump = { [weak self] heading in self?.jump(to: heading) }
        lockModel.onUnlock = { [weak self] typed in Task { await self?.unlockNote(typed: typed) } }
        lockModel.onEncrypt = { [weak self] password, hint in
            Task { await self?.submitEncryptCard(password: password, hint: hint) }
        }
        lockModel.onCancelEncrypting = { [weak self] in self?.closeEncryptCard() }
        gallery.onOpen = { [weak self] summary in Task { await self?.open(summary) } }
        gallery.onTogglePin = { [weak self] summary in Task { await self?.togglePin(summary) } }
        gallery.onOpenInWindow = { [weak self] summary in Task { await self?.openInWindow(summary) } }
        gallery.onDismiss = { [weak self] in self?.hide() }
        gallery.onNewNote = { [weak self] in self?.startNewNote() }
        gallery.onSourceChange = { [weak self] source in Task { await self?.reloadGallery(showing: source) } }
        gallery.onSetColor = { [weak self] summary, color in
            Task {
                await self?.change(summary.url, failure: String(localized: "Leaf could not label the note")) {
                    try await $0.setColor(color, for: $1)
                }
            }
        }
        gallery.onSetSelfDelete = { [weak self] summary, days in
            Task { await self?.setSelfDelete(of: summary.url, after: days) }
        }
        gallery.onMoveToNotebook = { [weak self] summary, notebook in
            Task { await self?.move(summary, toNotebook: notebook) }
        }
        gallery.onCreateNotebook = { [weak self] name, summary in
            await self?.createNotebook(named: name, moving: summary)
        }
        gallery.onRenameNotebook = { [weak self] notebook, name in
            Task { await self?.renameNotebook(notebook, to: name) }
        }
        gallery.onDeleteNotebook = { [weak self] notebook, keepsNotes in
            Task { await self?.deleteNotebook(notebook, keepsNotes: keepsNotes) }
        }
        backups.onBackUp = { [weak self] reason in
            guard let self else { throw CancellationError() }
            return try await self.backUp(reason)
        }
        backups.onRestore = { [weak self] backup in
            guard let self else { throw CancellationError() }
            return try await self.restoreBackup(backup)
        }
        gallery.onArchive = { [weak self] summary in Task { await self?.archive(summary) } }
        gallery.onUnarchive = { [weak self] summary in Task { await self?.unarchive(summary.url) } }
        gallery.onTrash = { [weak self] summary in Task { await self?.trash(summary) } }
        gallery.onRestoreNotes = { [weak self] notes, returnsToNotebook in
            Task { await self?.restoreFromTrash(notes, returnsToNotebook: returnsToNotebook) }
        }
        gallery.onRestoreStack = { [weak self] stack in Task { await self?.restoreStack(stack) } }
        gallery.onRestoreAll = { [weak self] in Task { await self?.restoreAll() } }
        gallery.onDeleteForever = { [weak self] notes in Task { await self?.deleteForever(notes) } }
        gallery.onDeleteStack = { [weak self] stack in Task { await self?.deleteStack(stack) } }
        gallery.onEmptyTrash = { [weak self] in Task { await self?.emptyTrash() } }
        // Opening another app takes the user there, so the sheet steps aside.
        gallery.onShowInFinder = { [weak self] summary in self?.showInFinder(summary.url) }
        backups.onReveal = { [weak self] url in self?.showInFinder(url) }
        find.onQuery = { [weak self] query in self?.runFind(query) }
        find.onToggleReplace = { [weak self] in self?.find.isReplacing.toggle() }
        find.onReplace = { [weak self] in
            guard let self else { return }
            _ = editor.replaceCurrentMatch(with: find.replacement)
            find.showProgress(editor.findProgress)
        }
        find.onReplaceAll = { [weak self] in
            guard let self else { return }
            _ = editor.replaceAllMatches(with: find.replacement)
            find.showProgress(editor.findProgress)
        }
        find.onStep = { [weak self] step in self?.stepFind(step) }
        find.onDismiss = { [weak self] in self?.closeFind() }
        editor.onOpenLink = { [weak self] action in self?.follow(action) }
        editor.onStorePicture = { [weak self] data, name, fileExtension in
            self?.storePicture(data, preferredName: name, fileExtension: fileExtension)
        }
        editor.onOpenTag = { [weak self] name in Task { await self?.searchGallery(for: "#" + name) } }
        panel.delegate = self
        let workspace = NSWorkspace.shared.notificationCenter
        let activation = workspace.addObserver(
            forName: NSWorkspace.didActivateApplicationNotification, object: nil, queue: .main
        ) { [weak self] notification in
            let app = notification.userInfo?[NSWorkspace.applicationUserInfoKey] as? NSRunningApplication
            MainActor.assumeIsolated {
                if let app, app != .current { self?.lastOtherApp = app }
            }
        }
        // Notes whose day came while the Mac slept go when it wakes. Timers stand still while it sleeps, and a
        // reminder's time is the clock's: reminders are looked at again on waking and when the clock or zone changes.
        let wake = workspace.addObserver(forName: NSWorkspace.didWakeNotification, object: nil, queue: .main) {
            [weak self] _ in
            MainActor.assumeIsolated {
                _ = Task { await self?.trashSelfDeletedNotes() }
                self?.reloadReminders()
            }
        }
        observers = [(workspace, activation), (workspace, wake)]
        for name in [Notification.Name.NSSystemClockDidChange, .NSSystemTimeZoneDidChange] {
            let clock = NotificationCenter.default.addObserver(forName: name, object: nil, queue: .main) {
                [weak self] _ in
                MainActor.assumeIsolated { self?.reloadReminders() }
            }
            observers.append((.default, clock))
        }
        // A card that comes over the note, such as Encrypt from the menu bar, closes the note's menus under it, as it
        // closes the dropdowns and bubbles: their monitors would take Esc and the next click under the dimming. And it
        // takes the keys from a field typed in under it, such as a template or a shortcut being recorded, when it comes
        // on its own (the import's list, the archive's question); a card's own field is focused on the next pass.
        let card = NotificationCenter.default.addObserver(forName: .cardDidShow, object: nil, queue: .main) {
            [weak self] _ in
            MainActor.assumeIsolated {
                guard let self else { return }
                self.closeMoreMenu()
                self.tableControls?.dismiss()
                self.editor.dismissCompletion()  // its own window, over the dimming
                if self.panel.firstResponder is NSTextView { self.panel.makeFirstResponder(nil) }
            }
        }
        observers.append((.default, card))
    }

    isolated deinit {
        for (center, token) in observers { center.removeObserver(token) }
    }

    // MARK: Other apps

    /// Shows a file or a folder in Finder, never opening or running it; Finder takes the user there, so the sheet
    /// steps aside.
    func showInFinder(_ url: URL) {
        // Gone since it was listed: Finder would not come forward, and the sheet would hide with the keyboard nowhere.
        guard FileManager.default.fileExists(atPath: url.path(percentEncoded: false)) else {
            Log.sheet.error("Could not show a file in Finder: it is not there")
            let alert = NSAlert()
            alert.alertStyle = .warning
            alert.messageText = String(localized: "The file is not there")
            alert.informativeText = url.path(percentEncoded: false)
            return presentAlert(alert)
        }
        NSWorkspace.shared.activateFileViewerSelecting([url])
        stepAside()
    }

    /// Opens `url` in the app that handles it, and steps aside when one did.
    func openElsewhere(_ url: URL) {
        guard NSWorkspace.shared.open(url) else { return }  // nothing opened: nothing to step aside for
        stepAside(opener: NSWorkspace.shared.urlForApplication(toOpen: url))
    }

    /// Something opened in another app takes the user there: the sheet hides, when Settings ask for that (CV-14.17).
    /// The app opened takes the keyboard: handed back to the last app as well, that one could come in front of it.
    /// One that never comes to the front (`AppBundle.isBackgroundOnly`) takes none, so it goes back to the last app,
    /// or Leaf stayed active with no window.
    private func stepAside(opener: URL? = nil) {
        guard
            Preferences.isOn(
                Preferences.hideAfterOpeningElsewhere, byDefault: Preferences.hidesAfterOpeningElsewhereByDefault)
        else { return }
        hide(returnsKeyboard: opener.map(AppBundle.isBackgroundOnly) ?? false)
    }

    // MARK: Showing and hiding

    /// The main shortcut: hides the sheet, or shows what Settings chose for it (the last note by default).
    func toggle() {
        guard !isSheetShown else { return hide() }
        hidesAfterKeys = false
        guard Preferences.isWelcomeShown else { return show() }
        switch Preferences.opening {
        case .lastPlace: showLastPlace()
        case .lastNote: show()
        case .gallery: Task { [weak self] in await self?.toggleGallery() }
        case .newNote: startNewNote()
        case .search: Task { [weak self] in await self?.searchGallery() }
        }
    }

    /// Shows the sheet: the note, or the first-launch tour until it is done.
    func show() {
        showMode(Preferences.isWelcomeShown ? .editor : .welcome)
    }

    /// Shows the sheet as it was when it was hidden. The gallery keeps what it showed (the trash, a notebook, a
    /// search) and catches up with changes made meanwhile.
    private func showLastPlace() {
        guard mode == .gallery else { return showMode(mode) }
        showMode(.gallery)
        Task { [weak self] in await self?.reloadGallery() }
    }

    /// On screen and not on its way out: a slide out (`slideOut`) still has the window visible.
    var isSheetShown: Bool { panel.isVisible && !isSlidingOut }

    /// Hides at once; saving and renaming continue in the background. `returnsKeyboard` false leaves the keyboard
    /// to an app the sheet just opened.
    func hide(returnsKeyboard: Bool = true) {
        guard isSheetShown else { return }
        hidings += 1
        galleryOpenings += 1  // an opening of the gallery still reading does not bring the sheet back
        closeFind(returnsFocus: false)
        closeOutline()
        closeMoreMenu()
        tableControls?.dismiss()
        editor.dismissCompletion()
        closeEncryptCard(returnsFocus: false)
        lockModel.password = ""  // a password half typed into the lock goes with it
        lockModel.showProblem(nil)
        if !slideOut() { panel.orderOut(nil) }
        // Menus, bubbles and cards close with it: the sheet comes back with its screen, not with what floated on it.
        NotificationCenter.default.post(name: .sheetDidHide, object: nil)
        if let outsideClickMonitor {
            NSEvent.removeMonitor(outsideClickMonitor)
            self.outsideClickMonitor = nil
        }
        // The emoji viewer and save panels activate Leaf; give the keyboard back to the app the user was in, unless
        // another window is open. With none known, or quit since, the app of the frontmost window takes it, as when an
        // app hides, or the Finder. Hiding Leaf for that hid the notes' own windows too (CV-6.5).
        if returnsKeyboard, NSApp.isActive, !NSApp.windows.contains(where: { $0.isVisible && $0.canBecomeMain }) {
            let back =
                lastOtherApp.flatMap { $0.isTerminated ? nil : $0 } ?? Self.appInFront()
                ?? NSRunningApplication.runningApplications(withBundleIdentifier: "com.apple.finder").first
            back?.activate(from: .current, options: [])
        }
        Task {  // holds the controller on purpose: what was typed is saved and the note locks, whatever comes after
            await flush(renames: true)
            await lockNoteAfterHiding()  // an encrypted note in view locks again (ADR-0018)
        }
    }

    /// Clicks in other apps' windows or on the desktop hide the sheet. Global monitors only see events that go to other
    /// apps, so clicks in the sheet, its popovers or the menu bar icon never count; nor does one that leaves the sheet
    /// the keyboard, such as on the Dock or in an input method's list of words (`NSApp.isActive` stays true).
    private func watchOutsideClicks() {
        guard outsideClickMonitor == nil else { return }
        outsideClickMonitor = NSEvent.addGlobalMonitorForEvents(
            matching: [.leftMouseDown, .rightMouseDown, .otherMouseDown]
        ) { [weak self] _ in
            MainActor.assumeIsolated {
                // While Leaf is active (Emoji & Symbols viewer, open panel, alerts) those windows get the clicks. The
                // system's Touch ID and password dialogs are not Leaf's: a click there hid the sheet, and the note
                // stayed locked.
                guard let self, self.isSheetShown, !NSApp.isActive, !self.lockModel.isWorking,
                    Preferences.isOn(
                        Preferences.hideOnOutsideClick, byDefault: Preferences.hidesOnOutsideClickByDefault)
                else { return }
                self.hide()
            }
        }
    }

    /// The app of the frontmost window on screen that is not Leaf's: the one macOS gives the keyboard to when an app
    /// hides. Window owners need no screen-recording permission, only window titles do.
    private static func appInFront() -> NSRunningApplication? {
        let windows =
            CGWindowListCopyWindowInfo([.optionOnScreenOnly, .excludeDesktopElements], kCGNullWindowID)
            as? [[String: Any]] ?? []
        for window in windows where window[kCGWindowLayer as String] as? Int == 0 {
            // A window no one can see (clear, or a sliver an app keeps for itself) is not the one in front.
            let bounds = (window[kCGWindowBounds as String] as? NSDictionary).flatMap {
                CGRect(dictionaryRepresentation: $0 as CFDictionary)
            }
            guard let owner = window[kCGWindowOwnerPID as String] as? pid_t,
                owner != ProcessInfo.processInfo.processIdentifier,
                (window[kCGWindowAlpha as String] as? Double ?? 0) > 0,
                let bounds, min(bounds.width, bounds.height) >= smallestWindowInFront,
                let app = NSRunningApplication(processIdentifier: owner), app.activationPolicy == .regular
            else { continue }
            return app
        }
        return nil
    }

    // MARK: The screens

    /// Shows the gallery, or goes back to the note if the gallery is already showing. `keepsPlace` false opens it on
    /// all the notes even from a note in a notebook, as a search does.
    func toggleGallery(keepsPlace: Bool = true) async {
        if isSheetShown, mode == .gallery {
            showMode(.editor)
            return
        }
        if !isSheetShown { hidesAfterKeys = false }
        // With the notes already known, the gallery shows at once and catches up after the save and the folder
        // scan, instead of making the shortcut wait for both (audit CP-4). The first time, it waits, so it never
        // flashes empty or shows the archive's notes under "Notes".
        let source = keepsPlace ? galleryPlaceOfOpenNote() : .notes
        let showsAtOnce = gallery.source == source && !gallery.notes.isEmpty
        sourceSwitches += 1  // and a switch still reading its notes does not land after this
        galleryOpenings += 1
        let opening = galleryOpenings
        gallery.isSearching = false
        gallery.query = ""
        var shownSelection: URL?
        if showsAtOnce {
            rememberCaret()  // while the note is still the thing in view
            gallery.update(gallery.notes, selecting: note?.url)
            shownSelection = gallery.selection
            showMode(.gallery)
        }
        await flush(renames: true)
        // A note chosen with the arrows while the list caught up stays chosen (review RV-10); otherwise the
        // selection follows the open note, which the rename may have given a new file name.
        let hasUserMoved = showsAtOnce && gallery.selection != shownSelection
        // Another place comes in only with its notes, in one step, so it never stands empty or under the last
        // place's notes while they are read.
        await reloadGallery(selecting: hasUserMoved ? nil : note?.url, showing: showsAtOnce ? nil : source)
        // An opening that a later opening overtook leaves the showing to it, with its own place and notes; one the
        // person moved on from (Esc, a note, Settings) shows nothing. A place switch that is not an opening (a notebook
        // deleted, renamed) never stops one from showing.
        if !showsAtOnce, opening == galleryOpenings { showMode(.gallery) }
    }

    /// Where the gallery opens: the notebook or the archive it showed, if the open note lives there (so Back from a
    /// note opened in a notebook returns to that notebook); otherwise all the notes, never the trash.
    private func galleryPlaceOfOpenNote() -> GalleryModel.Source {
        let folder: URL? =
            switch gallery.source {
            case .notebook(let notebook): notebook
            case .archive: store?.archiveFolder
            case .notes, .trash: nil
            }
        guard let folder, isNote(note?.url, in: folder) else { return .notes }
        return gallery.source
    }

    /// Shows the keyboard cheat sheet (⌘/), or goes back if it is already showing.
    func toggleShortcuts() {
        if isSheetShown, mode == .shortcuts { return closeOverlay() }
        returnsToSettings = false
        showOverlay(.shortcuts)
    }

    /// The cheat sheet opened from Settings goes back to Settings.
    private func showShortcutsFromSettings() {
        returnsToSettings = true
        showMode(.shortcuts)
    }

    /// Shows the first-launch tour instead of a note. Start Writing closes it for good.
    func showWelcome() {
        showMode(.welcome)
    }

    private func finishWelcome() {
        Preferences.store.set(true, forKey: Preferences.welcomeShown)
        showMode(.editor)
    }

    /// SwiftUI makes Settings the first time they show, which took a noticeable moment on the first ⌘, after
    /// launch. Made ahead, offscreen, while the sheet is away, they open at once.
    func prepareSettings() {
        guard !isSheetShown, settingsView.superview == nil else { return }
        settingsView.frame = container.bounds
        settingsView.layoutSubtreeIfNeeded()
    }

    /// Shows Settings in the sheet; Back returns to the editor or the gallery.
    func showSettings() {
        showOverlay(.settings)
    }

    /// Gives the gallery's search field the keyboard.
    func focusGallerySearch() {
        // On the next pass: the field is there only once SwiftUI has built it (CV-7.3).
        DispatchQueue.main.async { [weak self] in self?.gallery.searchFocusRequest += 1 }
    }

    /// ⌘P and the main shortcut's "Search": the gallery with its search field on.
    func searchGallery() async {
        if mode != .gallery || !isSheetShown {  // from outside, a search looks everywhere
            await toggleGallery(keepsPlace: false)
            gallery.filter = .all
        }
        guard !gallery.isSearching else { return focusGallerySearch() }
        gallery.toggleSearch()
        focusGallerySearch()
    }

    /// A ⌘-clicked `#tag`, or a search a link asks for: the gallery searching for it in every note, whatever place and
    /// filter it was left on.
    func searchGallery(for query: String) async {
        if isSheetShown, mode == .gallery, gallery.source != .notes { await reloadGallery(showing: .notes) }
        await searchGallery()
        gallery.filter = .all
        gallery.query = query
    }

    private func showOverlay(_ overlay: Mode) {
        let isOverNote = !isSheetShown || mode == .editor
        if !isSheetShown {
            returnMode = .editor
        } else if mode == .editor || mode == .gallery {
            if mode == .editor { rememberCaret() }
            returnMode = mode
        }
        // Settings belong to the gallery, where their button is: Back leads there, even when they were opened
        // from a note through the menu bar or ⌘,.
        if overlay == .settings, mode != .settings, mode != .shortcuts {
            settingsLeftNote = isOverNote
            returnMode = .gallery
        }
        showMode(overlay)
    }

    private func closeOverlay() {
        if mode == .shortcuts, returnsToSettings {
            returnsToSettings = false
            return showMode(.settings)
        }
        if mode == .settings, settingsLeftNote {
            settingsLeftNote = false
            // Saves the note first, as going to the gallery always does.
            Task { [weak self] in await self?.toggleGallery() }
            return
        }
        let back = returnMode
        guard back == .gallery else { return showMode(back) }
        // Back to the gallery waits for its notes like any opening of it, and gives way as one does (`toggleGallery`):
        // hidden or taken elsewhere meanwhile, the sheet does not come back.
        galleryOpenings += 1
        let opening = galleryOpenings
        Task { [weak self] in
            await self?.reloadGallery()
            guard let self, opening == galleryOpenings else { return }
            showMode(.gallery)
        }
    }

    /// Shows the sheet on `newMode`'s screen, sliding it in when it is hidden.
    func showMode(_ newMode: Mode) {
        if newMode != .gallery { galleryOpenings += 1 }  // an opening of the gallery still reading gives way
        let interval = signposter.beginInterval("ShowSheet")
        let isAppearing = !isSheetShown
        if mode != newMode {
            if newMode != .editor {
                closeFind(returnsFocus: false)
                closeOutline()
            }
            mode = newMode
            switch newMode {
            case .editor: show(noteContent, withToolbar: true)
            case .gallery: show(galleryView)
            case .settings: show(settingsView)
            case .shortcuts: show(shortcutsView)
            case .welcome: show(welcomeView)
            }
        }
        if !isSheetShown {
            switch Preferences.placement {
            case .edge:
                slideIn()
            case .pointerScreen:
                centerOnPointerScreen()
            case .whereLeft:
                // Left on a display that is gone: bring it back where it can be seen (audit AP-5).
                if !NSScreen.screens.contains(where: { $0.visibleFrame.intersects(panel.frame) }) {
                    centerOnPointerScreen()
                }
            }
        }
        panel.orderFrontRegardless()
        panel.makeKey()
        switch newMode {
        case .editor:
            focusNoteContent()
        case .gallery:
            panel.makeFirstResponder(galleryView)
            gallery.focusRequest += 1
        case .settings:
            panel.makeFirstResponder(settingsView)
        case .shortcuts:
            panel.makeFirstResponder(shortcutsView)
        case .welcome:
            panel.makeFirstResponder(welcomeView)
        }
        watchOutsideClicks()
        if isAppearing, let failure = backups.failureToShow() { reportBackupError(failure) }
        signposter.endInterval("ShowSheet", interval)
    }

    /// Puts `view` on top of the sheet's background, in place of the previous one. The note gets the toolbar strip
    /// above it; the other screens draw their own.
    func show(_ view: NSView, withToolbar hasToolbar: Bool = false) {
        tableControls?.dismiss()
        closeMoreMenu()
        editor.dismissCompletion()
        closeEncryptCard(returnsFocus: false)
        for subview in container.subviews where subview !== backdrop && subview !== paper {
            subview.removeFromSuperview()
        }
        let bar = hasToolbar ? Look.toolbarHeight : 0
        view.frame = NSRect(x: 0, y: 0, width: container.bounds.width, height: container.bounds.height - bar)
        view.autoresizingMask = [.width, .height]
        container.addSubview(view)
        guard hasToolbar else { return }
        editorToolbar.frame = NSRect(
            x: 0, y: container.bounds.height - bar, width: container.bounds.width, height: bar)
        editorToolbar.autoresizingMask = [.width, .minYMargin]
        container.addSubview(editorToolbar)
    }

    /// The sheet has no title bar of its own, so its views start at the very top of the window.
    private func topAligned<V: View>(_ view: NSHostingView<V>) -> NSHostingView<V> {
        view.safeAreaRegions = []
        return view
    }

    // MARK: The place on the screen

    /// Fills the screen's working area (not full screen), or goes back to the size the sheet had before.
    func toggleMaximize() {
        if !isSheetShown { show() }
        guard let screen = panel.screen ?? NSScreen.main else { return }
        // Restore only while the sheet keeps the frame Leaf gave it: once it was moved or resized by hand, the
        // next press maximizes again instead of jumping back to an old frame (audit AP-6). Comparing with the
        // frame Leaf set, not with the screen, keeps this right when the Dock or the menu bar change the screen's
        // free area in between (review RV-5).
        if let previous = frameBeforeMaximize, panel.frame == maximizedFrame {
            frameBeforeMaximize = nil
            maximizedFrame = nil
            panel.setFrame(previous, display: true, animate: true)
        } else {
            frameBeforeMaximize = panel.frame
            panel.setFrame(screen.visibleFrame, display: true, animate: true)
            maximizedFrame = panel.frame  // what the window really took, after any constraining
        }
    }

    private var pointerScreenArea: NSRect? {
        let pointer = NSEvent.mouseLocation
        return (NSScreen.screens.first { NSMouseInRect(pointer, $0.frame, false) } ?? NSScreen.main)?.visibleFrame
    }

    /// Brings the sheet in from the chosen edge of the screen with the pointer. With Reduce Motion it just appears
    /// there.
    private func slideIn() {
        guard let area = pointerScreenArea else { return }
        isSlidingOut = false
        let frames = Preferences.edge.frames(for: panel.frame.size, in: area)
        if NSWorkspace.shared.accessibilityDisplayShouldReduceMotion {
            panel.setFrame(frames.shown, display: false)
            panel.alphaValue = 1
            return
        }
        if !panel.isVisible {
            panel.setFrame(frames.hidden, display: false)
            panel.alphaValue = 0
        }
        NSAnimationContext.runAnimationGroup { context in
            context.duration = Look.Motion.quick
            context.timingFunction = CAMediaTimingFunction(name: .easeOut)
            panel.animator().setFrame(frames.shown, display: true)
            panel.animator().alphaValue = 1
        }
    }

    /// Sends the sheet back past its edge, then takes it off screen. Answers false when there is nothing to slide.
    private func slideOut() -> Bool {
        guard Preferences.placement == .edge, !NSWorkspace.shared.accessibilityDisplayShouldReduceMotion,
            let screen = panel.screen?.visibleFrame
        else { return false }
        let frames = Preferences.edge.frames(for: panel.frame.size, in: screen)
        isSlidingOut = true
        slideOuts += 1
        let slide = slideOuts
        NSAnimationContext.runAnimationGroup { context in
            context.duration = Look.Motion.quick
            context.timingFunction = CAMediaTimingFunction(name: .easeIn)
            panel.animator().setFrame(frames.hidden, display: true)
            panel.animator().alphaValue = 0
        } completionHandler: { [weak self] in
            MainActor.assumeIsolated {
                guard let self, self.isSlidingOut, slide == self.slideOuts else { return }  // shown again meanwhile
                self.isSlidingOut = false
                self.panel.orderOut(nil)
                self.panel.alphaValue = 1
                // Past the edge may be on the next display; the remembered frame stays on this one.
                self.panel.setFrame(frames.shown, display: false)
            }
        }
        return true
    }

    /// Centres the sheet on the screen the pointer is on, keeping its size.
    private func centerOnPointerScreen() {
        guard let area = pointerScreenArea else { return }
        var frame = panel.frame
        frame.origin = NSPoint(x: area.midX - frame.width / 2, y: area.midY - frame.height / 2)
        panel.setFrame(frame, display: false)
    }

    // MARK: Settings and reminders

    /// Applies the appearance settings: how much shows through the sheet, and whether it hides from screen capture.
    func applyAppearanceSettings() {
        paper.alphaValue = 1 - min(max(Preferences.transparency, 0), 1)
        let style = Preferences.editorStyle
        if editor.style != style { editor.style = style }  // defaults change on every save; restyle only when needed
        // Best effort: newer macOS screen capture APIs may ignore it.
        panel.sharingType =
            Preferences.isOn(Preferences.hideFromScreenCapture, byDefault: Preferences.hidesFromScreenCaptureByDefault)
            ? .none : .readOnly
        editor.sharingType = panel.sharingType  // the suggestion list too, which shows note titles and tags
        editor.textView.isContinuousSpellCheckingEnabled = Preferences.isOn(
            Preferences.spellChecking, byDefault: Preferences.checksSpellingByDefault)
        editor.completesShortcodes = Preferences.isOn(
            Preferences.emojiShortcodes, byDefault: Preferences.completesEmojiShortcodesByDefault)
        for sticky in stickies { applyAppearance(to: sticky) }
        editor.isFocusModeOn = Preferences.isOn(Preferences.focusMode, byDefault: Preferences.isFocusModeOnByDefault)
        editor.isTypewriterModeOn = Preferences.isOn(
            Preferences.typewriterMode, byDefault: Preferences.isTypewriterModeOnByDefault)
        // The archive switched off while the gallery shows it: All Notes instead.
        if !Preferences.isOn(Preferences.archiveEnabled, byDefault: Preferences.isArchiveEnabledByDefault),
            gallery.source == .archive
        {
            Task { [weak self] in await self?.reloadGallery(showing: .notes) }
        }
        let isOn = Preferences.isOn(
            Preferences.showInSpotlight, byDefault: Preferences.showsInSpotlightByDefault)
        if isOn != showsInSpotlight, let store {
            showsInSpotlight = isOn
            spotlight.reload(from: store)  // adds the notes, or takes them out
        }
    }

    /// Fonts were registered, removed or downloaded. The chosen family may draw now, or be gone: style the note
    /// again even though the setting is the same.
    func fontsDidChange() {
        guard case .family = Preferences.editorStyle.font else { return }
        editor.style = Preferences.editorStyle
        for sticky in stickies { sticky.restyle(Preferences.editorStyle) }
    }

    private func reloadReminders() {
        if let store { reminders.reload(from: store) }
    }
}

// MARK: NSWindowDelegate

extension SheetController: NSWindowDelegate {
    /// The sheet's close hides it; it is never closed.
    func windowShouldClose(_ sender: NSWindow) -> Bool {
        hide()
        return false
    }
}
