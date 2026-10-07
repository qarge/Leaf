// SPDX-License-Identifier: PolyForm-Noncommercial-1.0.0
// Copyright (c) 2026 qarge

import AppKit
import Editor
import LeafCore
import MarkdownEngine
import SwiftUI
import os

/// A hosting view that keeps the arrow cursor, even where it floats over the text view. Not generic: Xcode 26.6's
/// optimizer crashed on the deinit of the generic form in Release builds for Intel (CI, 2026-10-01).
final class ArrowCursorHostingView: NSHostingView<AnyView> {
    override func resetCursorRects() {
        addCursorRect(bounds, cursor: .arrow)
    }

    /// The text view under the panel sets the I-beam as the pointer moves; this sets it back.
    override func cursorUpdate(with event: NSEvent) {
        NSCursor.arrow.set()
    }

    private var arrowArea: NSTrackingArea?

    /// Replaces only its own area: SwiftUI's hover tracking lives in areas this view also owns, and removing those
    /// left buttons without hover highlights until something (a scroll) made SwiftUI add them again.
    override func updateTrackingAreas() {
        super.updateTrackingAreas()
        if let arrowArea { removeTrackingArea(arrowArea) }
        let area = NSTrackingArea(
            rect: .zero, options: [.cursorUpdate, .mouseMoved, .activeAlways, .inVisibleRect], owner: self)
        addTrackingArea(area)
        arrowArea = area
    }

    override func mouseMoved(with event: NSEvent) {
        super.mouseMoved(with: event)  // SwiftUI follows the pointer through it
        NSCursor.arrow.set()
    }

    /// SwiftUI hit-tests only its controls, so a click on an icon, a label or the padding of the panel would fall
    /// through to the text underneath and move the caret. The panel takes every click inside it.
    override func hitTest(_ point: NSPoint) -> NSView? {
        let hit = super.hitTest(point)
        guard hit == nil, let superview else { return hit }
        return bounds.contains(convert(point, from: superview)) ? self : nil
    }
}

/// The sheet of paper behind the text: `textBackgroundColor`, faded by the transparency setting so that the blurred
/// desktop behind the window shows through.
final class PaperView: NSView {
    override func draw(_ dirtyRect: NSRect) {
        NSColor.textBackgroundColor.setFill()
        dirtyRect.fill()
    }
}

/// The floating sheet. It never activates the app, so it can appear over any app, including full-screen ones.
class SheetPanel: NSPanel {
    override var canBecomeKey: Bool { true }

    /// Every scroll in the sheet goes through `DirectScrolling`, never to the views: no glide after the fingers lift,
    /// no rubber band, a hard stop at both ends.
    override func sendEvent(_ event: NSEvent) {
        if event.type == .scrollWheel, DirectScrolling.handle(event, at: event.locationInWindow, in: self) { return }
        super.sendEvent(event)
    }

    override func performKeyEquivalent(with event: NSEvent) -> Bool {
        // The app stays inactive, so ⌘C, ⌘V, ⌘Z… must be routed to the main menu from here.
        super.performKeyEquivalent(with: event) || (NSApp.mainMenu?.performKeyEquivalent(with: event) ?? false)
    }
}

/// The floating sheet: one note in the live Markdown editor, the gallery of all notes, search or Settings, all in the
/// same window.
final class SheetController: NSObject, NSWindowDelegate {
    private enum Mode {
        case editor
        case gallery
        case settings
        case shortcuts
        case welcome
    }

    private let panel: SheetPanel
    /// The sheet's own background: a blur of what is behind the window, dimmed by the transparency setting.
    private let backdrop = NSVisualEffectView()
    private let paper = PaperView()
    private let container = NSView()
    private let editor = MarkdownEditor()
    private var tableControls: TableControls?
    private let gallery = GalleryModel()
    /// Backups into the folder chosen in Settings (ADR-0013), checked every half hour.
    private let backups = BackupModel()
    private var backupTimer: Timer?
    private let spotlight = SpotlightIndex()
    private lazy var galleryView = topAligned(NSHostingView(rootView: GalleryView(model: gallery)))
    private lazy var settingsView = topAligned(
        NSHostingView(
            rootView: SettingsView(
                onBack: { [weak self] in self?.closeOverlay() },
                onHide: { [weak self] in self?.hide() },
                onShowShortcuts: { [weak self] in self?.showShortcutsFromSettings() },
                onNotesFolderChange: { [weak self] folder in self?.onNotesFolderChange?(folder) },
                onCountArchived: { [weak self] in await self?.archivedNotes().count ?? 0 },
                onMoveArchivedBack: { [weak self] in await self?.moveArchivedBack() }, backups: backups)))
    /// The strip above the note: back to the gallery, a new note, find, the outline and the More menu.
    private lazy var editorToolbar = topAligned(
        NSHostingView(
            rootView: EditorToolbar(
                model: toolbarModel, info: noteInfo, find: find,
                onBack: { [weak self] in Task { await self?.toggleGallery() } },
                onNewNote: { [weak self] in Task { await self?.newNote() } },
                onFind: { [weak self] in self?.toggleFind() },
                onOutline: { [weak self] in self?.toggleOutline() },
                onMore: { [weak self] in self?.toggleMoreMenu() })))
    private let toolbarModel = EditorToolbarModel()
    /// The More menu while it is open, drawn over the note like the table's menu.
    private var moreMenu: NSView?
    private let moreMenuAnchor = ViewAnchor()
    private let moreMenuEvents = MenuEvents()
    /// Find and replace, floating under the toolbar while ⌘F is on.
    private lazy var findBar = ArrowCursorHostingView(rootView: AnyView(FindBarView(model: find)))
    private let noteInfo = NoteInfoModel()
    private lazy var outlineView = ArrowCursorHostingView(rootView: AnyView(OutlineView(model: noteInfo)))
    private var outlineClickMonitor: Any?
    private var statsTask: Task<Void, Never>?
    private let find = FindModel()
    private lazy var shortcutsView = topAligned(
        NSHostingView(
            rootView: ShortcutsView(
                onBack: { [weak self] in self?.closeOverlay() }, onHide: { [weak self] in self?.hide() })))
    private lazy var welcomeView = topAligned(
        NSHostingView(rootView: WelcomeView(onStart: { [weak self] in self?.finishWelcome() })))
    private var mode = Mode.editor
    /// Where Back in Settings and Esc in search return to: the editor or the gallery.
    private var returnMode = Mode.editor
    /// Settings were opened over a note, so Back goes to the gallery the way ⌘O does.
    private var settingsLeftNote = false
    private var shortcutsFromSettings = false
    private var outsideClickMonitor: Any?
    /// The sheet's size before the maximize shortcut, to restore on the next press.
    private var frameBeforeMaximize: NSRect?
    private var maximizedFrame: NSRect?
    var onNotesFolderChange: ((URL) -> Void)?
    private var store: NoteStore?
    private var note: Note?
    private var watcher: FolderWatcher?
    private var isShowingSaveError = false
    private let signposter = OSSignposter(subsystem: "Leaf", category: "Sheet")
    private lazy var autosaver: Autosaver<ContinuousClock> = {
        let autosaver = Autosaver { [weak self] in try await self?.saveCurrentText() }
        autosaver.onError = { [weak self] error in self?.reportSaveError(error) }
        return autosaver
    }()

    override init() {
        panel = SheetPanel(
            contentRect: NSRect(x: 0, y: 0, width: 520, height: 440),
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
        panel.minSize = NSSize(width: 280, height: 200)
        panel.center()
        // AppKit keeps the frame in the standard defaults, which testing runs share with the owner's Leaf.
        if !Preferences.isTestingRun { panel.setFrameAutosaveName("Sheet") }

        // No traffic lights: Esc, a click outside or the shortcut hide the sheet.
        for button in [NSWindow.ButtonType.closeButton, .miniaturizeButton, .zoomButton] {
            panel.standardWindowButton(button)?.isHidden = true
        }
        // The app stays inactive, but the controls still light up under the pointer.
        panel.acceptsMouseMovedEvents = true
        panel.isOpaque = false
        panel.backgroundColor = .clear
        backdrop.material = .hudWindow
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
        show(editor.scrollView, withToolbar: true)
        applyAppearanceSettings()
        editor.onTextChange = { [weak self] in
            guard let self else { return }
            autosaver.noteChanged()
            scheduleStats()
            if find.isVisible { (find.current, find.total) = editor.findProgress }  // the matches moved with the text
        }
        editor.onCancel = { [weak self] in  // Esc closes the outline first, then hides the sheet
            guard let self else { return }
            noteInfo.isOutlineOpen ? closeOutline() : hide()
        }
        noteInfo.onJump = { [weak self] heading in self?.jump(to: heading) }
        gallery.onOpen = { [weak self] summary in Task { await self?.open(summary) } }
        gallery.onTogglePin = { [weak self] summary in Task { await self?.togglePin(summary) } }
        gallery.onOpenInWindow = { [weak self] summary in Task { await self?.openInWindow(summary) } }
        gallery.onHide = { [weak self] in self?.hide() }
        gallery.onShowSettings = { [weak self] in self?.showSettings() }
        gallery.onNewNote = { [weak self] in Task { await self?.newNote() } }
        gallery.onSourceChange = { [weak self] source in Task { await self?.reloadGallery(showing: source) } }
        gallery.onSetColor = { [weak self] summary, color in
            Task {
                await self?.change(summary, failure: String(localized: "Leaf could not label the note")) {
                    try await $0.setColor(color, for: $1)
                }
            }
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
        gallery.onDeleteNotebook = { [weak self] notebook, keepingNotes in
            Task { await self?.deleteNotebook(notebook, keepingNotes: keepingNotes) }
        }
        backups.onBackUp = { [weak self] reason in
            guard let self else { throw CancellationError() }
            return try await self.backUp(reason)
        }
        backups.onRestore = { [weak self] backup in
            guard let self else { throw CancellationError() }
            return try await self.restore(backup)
        }
        gallery.onArchive = { [weak self] summary in Task { await self?.archive(summary) } }
        gallery.onUnarchive = { [weak self] summary in Task { await self?.unarchive(summary) } }
        gallery.onTrash = { [weak self] summary in Task { await self?.trash(summary) } }
        gallery.onRestoreNotes = { [weak self] notes, intoNotebook in
            Task { await self?.restore(notes, intoNotebook: intoNotebook) }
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
            (find.current, find.total) = editor.findProgress
        }
        find.onReplaceAll = { [weak self] in
            guard let self else { return }
            _ = editor.replaceAllMatches(with: find.replacement)
            (find.current, find.total) = editor.findProgress
        }
        find.onStep = { [weak self] step in self?.stepFind(step) }
        find.onClose = { [weak self] in self?.closeFind() }
        editor.openLink = { [weak self] action in self?.follow(action) }
        editor.storeImage = { [weak self] data, name, fileExtension in
            self?.storeImage(data, preferredName: name, fileExtension: fileExtension)
        }
        editor.openTag = { [weak self] name in Task { await self?.searchGallery(for: "#" + name) } }
        panel.delegate = self
    }

    /// Shows a file or a folder in Finder; opening another app takes the user there, so the sheet steps aside.
    private func showInFinder(_ url: URL) {
        NSWorkspace.shared.activateFileViewerSelecting([url])
        if Preferences.isOn(Preferences.hideAfterOpeningElsewhere) { hide() }
    }

    /// The sheet has no title bar of its own, so its views start at the very top of the window.
    private func topAligned<V: View>(_ view: NSHostingView<V>) -> NSHostingView<V> {
        view.safeAreaRegions = []
        return view
    }

    // MARK: Showing and hiding

    /// The main shortcut: hides the sheet, or shows what Settings chose for it (the last note by default).
    func toggle() {
        guard !sheetShown else { return hide() }
        guard Preferences.welcomeWasShown else { return show() }
        switch Preferences.opening {
        case .lastPlace: showLastPlace()
        case .lastNote: show()
        case .gallery: Task { await toggleGallery() }
        case .newNote: Task { await newNote() }
        case .search: Task { await searchGallery() }
        }
    }

    /// Shows the sheet: the note, or the first-launch tour until it is done.
    func show() {
        present(Preferences.welcomeWasShown ? .editor : .welcome)
    }

    /// Shows the sheet as it was when it was hidden. The gallery keeps what it showed (the trash, a notebook, a
    /// search) and catches up with changes made meanwhile.
    private func showLastPlace() {
        guard mode == .gallery else { return present(mode) }
        present(.gallery)
        Task { await reloadGallery() }
    }

    /// Shows the gallery, or goes back to the note if the gallery is already showing. `keepingPlace` false opens it on
    /// all the notes even from a note in a notebook, as a search does.
    func toggleGallery(keepingPlace: Bool = true) async {
        if sheetShown, mode == .gallery {
            present(.editor)
            return
        }
        // With the notes already known, the gallery shows at once and catches up after the save and the folder
        // scan, instead of making the shortcut wait for both (audit CP-4). The first time, it waits, so it never
        // flashes empty or shows the archive's notes under "Notes".
        let source = keepingPlace ? galleryPlaceOfOpenNote() : .notes
        let showAtOnce = gallery.source == source && !gallery.notes.isEmpty
        gallery.source = source
        sourceSwitches += 1  // and a switch still reading its notes does not land after this
        gallery.isSearching = false
        gallery.query = ""
        var shownSelection: URL?
        if showAtOnce {
            rememberCaret()  // while the note is still the thing in view
            gallery.update(gallery.notes, selecting: note?.url)
            shownSelection = gallery.selection
            present(.gallery)
        }
        await flush(renaming: true)
        // A note chosen with the arrows while the list caught up stays chosen (review RV-10); otherwise the
        // selection follows the open note, which the rename may have given a new file name.
        let userMoved = showAtOnce && gallery.selection != shownSelection
        await reloadGallery(selecting: userMoved ? nil : note?.url)
        if !showAtOnce { present(.gallery) }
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

    // MARK: Outline and length

    /// Shows the note's headings under the outline button (⇧⌘O), or closes them.
    func toggleOutline() {
        guard !noteInfo.isOutlineOpen else { return closeOutline() }
        present(.editor)
        noteInfo.headings = editor.headings
        noteInfo.isOutlineOpen = true
        let size = outlineView.fittingSize
        outlineView.frame = NSRect(
            x: container.bounds.width - size.width - 8,
            y: container.bounds.height - Look.toolbarHeight - size.height - 4,
            width: size.width, height: size.height)
        outlineView.autoresizingMask = [.minXMargin, .minYMargin]
        container.addSubview(outlineView)
        // A click anywhere else closes it; the click still goes where it was aimed.
        outlineClickMonitor = NSEvent.addLocalMonitorForEvents(matching: .leftMouseDown) { [weak self] event in
            // Only Sendable facts cross into the main-actor check; the event itself goes on untouched.
            let location = event.locationInWindow
            let windowNumber = event.windowNumber
            MainActor.assumeIsolated {
                guard let self, windowNumber == self.panel.windowNumber else { return }
                let inOutline = self.outlineView.bounds.contains(self.outlineView.convert(location, from: nil))
                if !inOutline, !self.isOutlineButton(at: location) { self.closeOutline() }
            }
            return event
        }
    }

    private func closeOutline() {
        guard noteInfo.isOutlineOpen else { return }
        noteInfo.isOutlineOpen = false
        outlineView.removeFromSuperview()
        if let outlineClickMonitor { NSEvent.removeMonitor(outlineClickMonitor) }
        outlineClickMonitor = nil
    }

    /// The outline button toggles by itself, so its own click must not close the panel first.
    private func isOutlineButton(at location: NSPoint) -> Bool {
        guard let button = toolbarModel.outlineAnchor.view else { return false }
        return button.bounds.contains(button.convert(location, from: nil))
    }

    private func jump(to heading: Heading) {
        noteInfo.jumps += 1
        closeOutline()
        editor.selectAtTop(NSRange(location: heading.location, length: 0))
        panel.makeFirstResponder(editor.textView)
    }

    /// Counts words a moment after typing stops, off the main thread.
    private func scheduleStats(after delay: Duration = .milliseconds(400)) {
        statsTask?.cancel()
        statsTask = Task { [weak self] in
            try? await Task.sleep(for: delay)
            // The text is copied once typing pauses, not on every keystroke (audit CP-16).
            guard !Task.isCancelled, let text = self?.editor.text else { return }
            let stats = await Task.detached { TextStats(text) }.value
            guard !Task.isCancelled else { return }
            self?.noteInfo.stats = stats
        }
    }

    // MARK: The More menu

    /// The More button: the note's commands, each with its name, for whoever does not know their shortcuts.
    func toggleMoreMenu() {
        toolbarModel.isMoreOpen ? closeMoreMenu() : openMoreMenu()
    }

    private func openMoreMenu() {
        guard let button = toolbarModel.moreAnchor.view, button.window === panel else { return }
        closeOutline()
        let room: CGFloat = 16  // around the menu, for its shadow
        let view = ArrowCursorHostingView(
            rootView: AnyView(
                ActionMenu(items: moreMenuItems()) { [weak self] in
                    // After the click is over: the menu's own view goes with it.
                    DispatchQueue.main.async { self?.closeMoreMenu() }
                }
                .glassSurface(in: RoundedRectangle(cornerRadius: 12))
                .shadow(color: .black.opacity(0.18), radius: 12, y: 4)
                .padding(room)))
        // Under the strip like the outline, its right edge under the button's, inside the sheet.
        let size = view.fittingSize
        let anchor = button.convert(button.bounds, to: container)
        let x = min(max(4 - room, anchor.maxX + room - size.width), container.bounds.width - size.width + room - 4)
        let top = container.bounds.height - Look.toolbarHeight - 4
        view.frame = NSRect(x: x, y: top + room - size.height, width: size.width, height: size.height)
        view.autoresizingMask = [.minXMargin, .minYMargin]
        container.addSubview(view)
        moreMenu = view
        moreMenuAnchor.view = view
        toolbarModel.isMoreOpen = true
        moreMenuEvents.start(escape: true) { [weak self] event in
            guard let self else { return true }
            return MenuEvents.dropdownDecision(event, inside: [moreMenuAnchor, toolbarModel.moreAnchor]) {
                self.closeMoreMenu()
            }
        }
    }

    private func closeMoreMenu() {
        guard toolbarModel.isMoreOpen else { return }
        moreMenuEvents.stop()
        moreMenu?.removeFromSuperview()
        moreMenu = nil
        toolbarModel.isMoreOpen = false
    }

    /// What the note's menus hold, in words: the archive (while it is on), its own window, a formatted copy, export,
    /// the ways of showing it, and the trash.
    private func moreMenuItems() -> [ActionMenu.Item] {
        var items: [ActionMenu.Item] = []
        if Preferences.isOn(Preferences.archiveEnabled) {
            items.append(
                .init(title: "note-menu.archive", systemImage: "archivebox") { [weak self] in
                    Task { await self?.archiveNote() }
                })
        }
        let focus = Preferences.store.bool(forKey: Preferences.focusMode)
        let typewriter = Preferences.store.bool(forKey: Preferences.typewriterMode)
        items += [
            .init(title: "Sticky Note", systemImage: "note.text") { [weak self] in
                Task { await self?.openCurrentNoteInWindow() }
            },
            .init(title: "Copy with Formatting", systemImage: "doc.richtext") { [weak self] in self?.copyAsRichText() },
            .init(title: "Export…", systemImage: "square.and.arrow.up") { [weak self] in
                DispatchQueue.main.async { self?.exportNote(as: nil) }  // the save panel once the menu is gone
            },
            .init(
                title: "Markdown Source", systemImage: "chevron.left.forwardslash.chevron.right", separated: true,
                checked: editor.showsMarkdownSource
            ) { [weak self] in self?.editor.showsMarkdownSource.toggle() },
            // Settings, like View → Focus Mode: Settings show them too, and they last.
            .init(title: "Focus Mode", systemImage: "scope", checked: focus) {
                Preferences.store.set(!focus, forKey: Preferences.focusMode)
            },
            .init(
                title: "Typewriter Mode", systemImage: "text.line.first.and.arrowtriangle.forward", checked: typewriter
            ) {
                Preferences.store.set(!typewriter, forKey: Preferences.typewriterMode)
            },
            .init(title: "Delete", systemImage: "trash", destructive: true, separated: true) { [weak self] in
                Task { await self?.trashNote() }
            },
        ]
        return items
    }

    // MARK: Find in the note

    /// Shows the find field above the note (⌘F), or closes it if it is already showing.
    func toggleFind() {
        if mode == .gallery, sheetShown {
            gallery.toggleSearch()
            if gallery.isSearching { focusGallerySearch() }
            return
        }
        guard !find.isVisible else { return closeFind() }
        present(.editor)
        find.isVisible = true
        showFindBar()
        runFind(find.query)
        // The fields exist once SwiftUI has built the bar, so it takes the keyboard on the next pass.
        DispatchQueue.main.async { [weak self] in
            guard let self else { return }
            panel.makeFirstResponder(findBar)
            find.focusRequest += 1
        }
    }

    /// Puts the find bar under the toolbar, on the right. Constraints let it grow with the replace row.
    private func showFindBar() {
        guard findBar.superview == nil else { return }
        findBar.translatesAutoresizingMaskIntoConstraints = false
        container.addSubview(findBar)
        NSLayoutConstraint.activate([
            findBar.trailingAnchor.constraint(equalTo: container.trailingAnchor, constant: -8),
            findBar.topAnchor.constraint(equalTo: container.topAnchor, constant: Look.toolbarHeight + 4),
        ])
    }

    /// Moves to the next (`1`) or previous (`-1`) match.
    func stepFind(_ step: Int) {
        guard find.isVisible else { return toggleFind() }
        editor.goToMatch(step: step)
        (find.current, find.total) = editor.findProgress
    }

    private func runFind(_ query: String) {
        editor.find(query, isRegularExpression: find.isRegularExpression)
        find.isBroken = editor.findPatternIsBroken
        (find.current, find.total) = editor.findProgress
    }

    private func closeFind(returningFocus: Bool = true) {
        guard find.isVisible else { return }
        find.isVisible = false
        findBar.removeFromSuperview()
        editor.clearFind()
        if returningFocus { panel.makeFirstResponder(editor.textView) }
    }

    /// Shows the keyboard cheat sheet (⌘/), or goes back if it is already showing.
    func toggleShortcuts() {
        if sheetShown, mode == .shortcuts { return closeOverlay() }
        shortcutsFromSettings = false
        presentOverlay(.shortcuts)
    }

    /// The cheat sheet opened from Settings goes back to Settings.
    private func showShortcutsFromSettings() {
        shortcutsFromSettings = true
        present(.shortcuts)
    }

    /// Shows the first-launch tour instead of a note. "Start writing" closes it for good.
    func showWelcome() {
        present(.welcome)
    }

    private func finishWelcome() {
        Preferences.store.set(true, forKey: Preferences.welcomeShown)
        present(.editor)
    }

    /// Fills the screen's working area (not full screen), or goes back to the size the sheet had before.
    func toggleMaximize() {
        if !sheetShown { show() }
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

    /// SwiftUI makes Settings the first time they show, which took a noticeable moment on the first ⌘, after
    /// launch. Made ahead, offscreen, while the sheet is away, they open at once.
    func prepareSettings() {
        guard !sheetShown, settingsView.superview == nil else { return }
        settingsView.frame = container.bounds
        settingsView.layoutSubtreeIfNeeded()
    }

    /// Shows Settings in the sheet; Back returns to the editor or the gallery.
    func showSettings() {
        presentOverlay(.settings)
    }

    /// The field exists once SwiftUI has built it, so it takes the keyboard on the next pass.
    private func focusGallerySearch() {
        DispatchQueue.main.async { [weak self] in self?.gallery.searchFocusRequest += 1 }
    }

    /// ⌘P and the main shortcut's "Search": the gallery with its search field on.
    func searchGallery() async {
        if mode != .gallery || !sheetShown { await toggleGallery(keepingPlace: false) }  // a search looks everywhere
        guard !gallery.isSearching else { return focusGallerySearch() }
        gallery.toggleSearch()
        focusGallerySearch()
    }

    /// Follows a ⌘-clicked link as `LinkPolicy` decided (audit SEC-1): web and mail links open, a file is only
    /// shown in Finder, a note opens in the sheet, and anything else asks first with Cancel as the default.
    private func follow(_ action: LinkAction) {
        switch action {
        case .open(let url):
            NSWorkspace.shared.open(url)
            if Preferences.isOn(Preferences.hideAfterOpeningElsewhere) { hide() }
        case .revealInFinder(let url):
            guard FileManager.default.fileExists(atPath: url.path(percentEncoded: false)) else {
                let alert = NSAlert()
                alert.window.sharingType = panel.sharingType
                alert.alertStyle = .informational
                alert.messageText = String(localized: "The file is not there")
                alert.informativeText = url.path(percentEncoded: false)
                alert.beginSheetModal(for: panel)
                return
            }
            NSWorkspace.shared.activateFileViewerSelecting([url])  // shown, never opened or run
            if Preferences.isOn(Preferences.hideAfterOpeningElsewhere) { hide() }
        case .openNote(let name):
            Task { await openWikiLink(name) }
        case .leafCommand(let url, let asksFirst):
            guard let link = LeafLink(url) else { return NSSound.beep() }
            guard asksFirst else {
                Task { await perform(link) }
                return
            }
            // Starting a note writes, so it asks first, like other schemes (audit ED-15).
            let alert = NSAlert()
            alert.window.sharingType = panel.sharingType
            alert.alertStyle = .warning
            alert.messageText = String(localized: "Start a note with this link's text?")
            alert.informativeText = url.absoluteString
            alert.addButton(withTitle: String(localized: "Cancel"))  // first: the default, taken by Return
            alert.addButton(withTitle: String(localized: "Follow Link")).keyEquivalent = ""
            alert.buttons[0].keyEquivalent = "\r"
            alert.beginSheetModal(for: panel) { [weak self] response in
                guard response == .alertSecondButtonReturn else { return }
                Task { await self?.perform(link) }
            }
        case .confirm(let url):
            let alert = NSAlert()
            alert.window.sharingType = panel.sharingType
            alert.alertStyle = .warning
            alert.messageText = String(localized: "Open this link in another app?")
            alert.informativeText = url.absoluteString
            alert.addButton(withTitle: String(localized: "Cancel"))  // first: the default, taken by Return
            let open = alert.addButton(withTitle: String(localized: "Open Link"))
            open.keyEquivalent = ""
            alert.buttons[0].keyEquivalent = "\r"
            alert.beginSheetModal(for: panel) { [weak self] response in
                guard response == .alertSecondButtonReturn else { return }
                NSWorkspace.shared.open(url)
                if Preferences.isOn(Preferences.hideAfterOpeningElsewhere) { self?.hide() }
            }
        }
    }

    /// A ⌘-clicked `#tag`: the gallery searching for it.
    func searchGallery(for query: String) async {
        await searchGallery()
        gallery.query = query
    }

    /// A ⌘-clicked `[[wiki link]]`: the note with that title, or a new note under that name.
    func openWikiLink(_ name: String) async {
        guard let store else { return }
        let wanted = name.trimmingCharacters(in: .whitespaces)
        guard !wanted.isEmpty else { return }
        let existing = await store.allSummaries().first {
            $0.title.localizedCaseInsensitiveCompare(wanted) == .orderedSame
        }
        if let existing { return await open(existing.url) }
        await flush(renaming: true)
        guard !hasUnsavedChanges else { return }  // saving failed: keep the text in view
        do {
            var fresh = try await store.createNote(untitledPrefix: String(localized: "Untitled"))
            fresh.body = "# \(wanted)\n\n"
            guard
                await switchTo(
                    fresh, in: store, selection: NSRange(location: (fresh.body as NSString).length, length: 0))
            else { return }
            autosaver.noteChanged()  // the text came from the link, not from typing, so nothing marked it unsaved
        } catch {
            reportError(String(localized: "Leaf could not create the note"), error)
        }
    }

    private func presentOverlay(_ overlay: Mode) {
        let fromNote = !sheetShown || mode == .editor
        if !sheetShown {
            returnMode = .editor
        } else if mode == .editor || mode == .gallery {
            if mode == .editor { rememberCaret() }
            returnMode = mode
        }
        // Settings belong to the gallery, where their button is: Back leads there, even when they were opened
        // from a note through the menu bar or ⌘,.
        if overlay == .settings, mode != .settings, mode != .shortcuts {
            settingsLeftNote = fromNote
            returnMode = .gallery
        }
        present(overlay)
    }

    private func closeOverlay() {
        if mode == .shortcuts, shortcutsFromSettings {
            shortcutsFromSettings = false
            return present(.settings)
        }
        if mode == .settings, settingsLeftNote {
            settingsLeftNote = false
            Task { await toggleGallery() }  // saves the note first, as going to the gallery always does
            return
        }
        Task {
            if returnMode == .gallery { await reloadGallery() }
            present(returnMode)
        }
    }

    private func present(_ newMode: Mode) {
        let interval = signposter.beginInterval("ShowSheet")
        if mode != newMode {
            if newMode != .editor {
                closeFind(returningFocus: false)
                closeOutline()
            }
            mode = newMode
            switch newMode {
            case .editor: show(editor.scrollView, withToolbar: true)
            case .gallery: show(galleryView)
            case .settings: show(settingsView)
            case .shortcuts: show(shortcutsView)
            case .welcome: show(welcomeView)
            }
        }
        if !sheetShown {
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
            panel.makeFirstResponder(editor.textView)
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
        signposter.endInterval("ShowSheet", interval)
    }

    // MARK: Sliding from an edge

    /// A slide out is under way; showing again turns it round.
    private var slidingOut = false

    private var pointerScreenArea: NSRect? {
        let pointer = NSEvent.mouseLocation
        return (NSScreen.screens.first { NSMouseInRect(pointer, $0.frame, false) } ?? NSScreen.main)?.visibleFrame
    }

    /// Brings the sheet in from the chosen edge of the screen with the pointer. With Reduce Motion it just appears
    /// there.
    private func slideIn() {
        guard let area = pointerScreenArea else { return }
        slidingOut = false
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
            context.duration = 0.22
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
        slidingOut = true
        NSAnimationContext.runAnimationGroup { context in
            context.duration = 0.18
            context.timingFunction = CAMediaTimingFunction(name: .easeIn)
            panel.animator().setFrame(frames.hidden, display: true)
            panel.animator().alphaValue = 0
        } completionHandler: { [weak self] in
            MainActor.assumeIsolated {
                guard let self, self.slidingOut else { return }  // shown again meanwhile
                self.slidingOut = false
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
        let pointer = NSEvent.mouseLocation
        guard let screen = NSScreen.screens.first(where: { NSMouseInRect(pointer, $0.frame, false) }) ?? NSScreen.main
        else { return }
        let area = screen.visibleFrame
        var frame = panel.frame
        frame.origin = NSPoint(x: area.midX - frame.width / 2, y: area.midY - frame.height / 2)
        panel.setFrame(frame, display: false)
    }

    /// Puts `view` on top of the sheet's background, in place of the previous one. The note gets the toolbar strip
    /// above it; the other screens draw their own.
    private func show(_ view: NSView, withToolbar toolbar: Bool = false) {
        tableControls?.close()
        closeMoreMenu()
        for subview in container.subviews where subview !== backdrop && subview !== paper {
            subview.removeFromSuperview()
        }
        let bar = toolbar ? Look.toolbarHeight : 0
        view.frame = NSRect(x: 0, y: 0, width: container.bounds.width, height: container.bounds.height - bar)
        view.autoresizingMask = [.width, .height]
        container.addSubview(view)
        guard toolbar else { return }
        editorToolbar.frame = NSRect(
            x: 0, y: container.bounds.height - bar, width: container.bounds.width, height: bar)
        editorToolbar.autoresizingMask = [.width, .minYMargin]
        container.addSubview(editorToolbar)
    }

    /// Applies the appearance settings: how much shows through the sheet, and whether it hides from screen capture.
    func applyAppearanceSettings() {
        paper.alphaValue = 1 - min(max(Preferences.transparency, 0), 1)
        let style = Preferences.editorStyle
        if editor.style != style { editor.style = style }  // defaults change on every save; restyle only when needed
        // Best effort: newer macOS screen capture APIs may ignore it.
        panel.sharingType = Preferences.store.bool(forKey: Preferences.hideFromScreenCapture) ? .none : .readOnly
        editor.sharingType = panel.sharingType  // the suggestion list too, which shows note titles and tags
        editor.textView.isContinuousSpellCheckingEnabled = Preferences.isOn(Preferences.spellChecking)
        editor.emojiShortcodes = Preferences.isOn(Preferences.emojiShortcodes)
        for sticky in stickies { applyAppearance(to: sticky) }
        editor.focusMode = Preferences.store.bool(forKey: Preferences.focusMode)
        editor.typewriterMode = Preferences.store.bool(forKey: Preferences.typewriterMode)
        // The archive switched off while the gallery shows it: All Notes instead.
        if !Preferences.isOn(Preferences.archiveEnabled), gallery.source == .archive {
            Task { await reloadGallery(showing: .notes) }
        }
        let inSpotlight = Preferences.isOn(Preferences.showInSpotlight)
        if inSpotlight != spotlightWasOn, let store {
            spotlightWasOn = inSpotlight
            spotlight.refresh(from: store)  // adds the notes, or takes them out
        }
    }

    private var spotlightWasOn = Preferences.isOn(Preferences.showInSpotlight)

    /// Fonts were registered, removed or downloaded. The chosen family may draw now, or be gone: style the note
    /// again even though the setting is the same.
    func fontsDidChange() {
        guard case .family = Preferences.editorStyle.font else { return }
        editor.style = Preferences.editorStyle
        for sticky in stickies { sticky.restyle(Preferences.editorStyle) }
    }

    /// Clicks in other apps' windows, the desktop or the Dock hide the sheet. Global monitors only see events
    /// that go to other apps, so clicks in the sheet, its popovers or the menu bar icon never count.
    private func watchOutsideClicks() {
        guard outsideClickMonitor == nil else { return }
        outsideClickMonitor = NSEvent.addGlobalMonitorForEvents(
            matching: [.leftMouseDown, .rightMouseDown, .otherMouseDown]
        ) { [weak self] _ in
            MainActor.assumeIsolated {
                // While Leaf is active (Emoji & Symbols viewer, open panel, alerts) those windows get the clicks.
                guard let self, self.sheetShown, !NSApp.isActive,
                    Preferences.isOn(Preferences.hideOnOutsideClick)
                else { return }
                self.hide()
            }
        }
    }

    var isVisible: Bool { sheetShown }

    /// On screen and not on its way out: a slide out (`slideOut`) still has the window visible.
    var sheetShown: Bool { panel.isVisible && !slidingOut }

    /// Hides at once; saving and renaming continue in the background.
    func hide() {
        guard sheetShown else { return }
        closeFind(returningFocus: false)
        closeOutline()
        closeMoreMenu()
        tableControls?.close()
        editor.dismissCompletion()
        if !slideOut() { panel.orderOut(nil) }
        // Menus, bubbles and cards close with it: the sheet comes back with its screen, not with what floated on it.
        NotificationCenter.default.post(name: .sheetDidHide, object: nil)
        if let outsideClickMonitor {
            NSEvent.removeMonitor(outsideClickMonitor)
            self.outsideClickMonitor = nil
        }
        // The emoji viewer activates Leaf; give the keyboard back to the previous app unless another window is open.
        if NSApp.isActive, !NSApp.windows.contains(where: { $0.isVisible && $0.canBecomeMain }) {
            NSApp.hide(nil)
        }
        Task { await flush(renaming: true) }
    }

    // MARK: Notes and saving

    /// Switches to a notes folder: finishes saving the current note, replays interrupted saves, opens the last note.
    func start(store: NoteStore) async {
        await flush()
        for sticky in stickies {  // windows belong to the folder they came from
            await sticky.flush()
            sticky.close()
        }
        editor.textView.isEditable = false
        self.store = store
        editor.imageFolder = store.folder  // where the relative paths of pictures point
        do {
            let outcomes = try await store.recoverPendingSaves()
            if outcomes.contains(where: { if case .notRecovered = $0 { true } else { false } }) {
                showRecoveryFailedAlert()
            } else if outcomes.contains(where: { if case .alreadySaved = $0 { false } else { true } }) {
                showRecoveryAlert()
            }
        } catch {
            Log.app.error("Recovery failed: \(error.localizedDescription, privacy: .private)")
        }
        // A second folder change may have started while this one waited: the newest one wins (audit CP-13).
        guard self.store === store else { return }
        do {
            let last = try await lastNote(in: store)
            guard self.store === store else { return }
            display(last)
            await restoreStickies()
            spotlight.refresh(from: store)
            let links = pendingLinks
            pendingLinks = []
            for link in links { await link() }
        } catch {
            Log.app.error("Could not open a note: \(error.localizedDescription, privacy: .private)")
            reportError(String(localized: "Leaf could not open the note"), error)
        }
        do {
            let days = Preferences.trashDaysKept
            if days > 0 {
                try await store.emptyTrash(trashedBefore: Date(timeIntervalSinceNow: -Double(days) * 86_400))
            }
        } catch {
            Log.app.error("Could not clean up the trash: \(String(describing: error), privacy: .private)")
        }
        guard self.store === store else { return }
        watcher = FolderWatcher(folder: store.folder) { [weak self] urls in
            Task { @MainActor in await self?.handleExternalChanges(urls) }
        }
        backups.backUpIfDue()
        if backupTimer == nil {
            backupTimer = Timer.scheduledTimer(withTimeInterval: 30 * 60, repeats: true) { [weak self] _ in
                MainActor.assumeIsolated { self?.backups.backUpIfDue() }
            }
        }
    }

    // MARK: Backups

    /// A backup of the notes as they are now, the note being written saved first (ADR-0013).
    private func backUp(_ reason: Backups.Reason) async throws -> Backups.Backup {
        guard let store else { throw CocoaError(.fileNoSuchFile) }
        await flush()
        return try await Backups.make(
            notesFolder: store.folder, archiveFolder: store.archiveFolder, into: backups.folder, reason: reason)
    }

    /// Brings notes back from `backup` without losing anything (ADR-0013). The note being written is saved first,
    /// and a restore never starts over text that could not be saved; the notes as they are now are backed up; then
    /// the notes folder is opened again, so the note in view reads its file anew instead of one moved to the trash.
    private func restore(_ backup: Backups.Backup) async throws -> Backups.RestoreReport {
        guard let store else { throw CocoaError(.fileNoSuchFile) }
        let folder = backups.folder
        await flush(renaming: true)
        guard autosaver.isIdle, self.store === store else { throw NotSavedFirst() }
        try await Backups.make(
            notesFolder: store.folder, archiveFolder: store.archiveFolder, into: folder, reason: .beforeRestore)
        let report = try await Backups.restore(backup, into: store)
        if self.store === store { onNotesFolderChange?(store.folder) }
        return report
    }

    /// Saves pending text and waits for it; optionally renames the file to match the title.
    func flush(renaming: Bool = false) async {
        if renaming { rememberCaret() }
        do {
            try await autosaver.flush()
        } catch {
            return  // reported through onError; the recovery journal still holds the text
        }
        guard renaming, let store, var note, FileManager.default.fileExists(atPath: note.url.path) else { return }
        note.body = editor.text
        do {
            let renamed = try await store.renameToMatchTitle(note, untitledPrefix: String(localized: "Untitled"))
            // Another note may have been opened while the file was renamed; it stays the one in view.
            guard self.note?.id == renamed.id else { return }
            self.note = renamed
            rememberCurrentNote()
        } catch {
            Log.app.error("Rename failed: \(error.localizedDescription, privacy: .private)")
        }
    }

    var hasUnsavedChanges: Bool { autosaver.hasUnsavedChanges }

    /// Shows the sheet with a new, empty note (⌘N, the New Note shortcut). The note left behind is deleted if it
    /// holds nothing anyone wrote; an untouched new note is simply reused. Answers whether an empty note is in view.
    @discardableResult
    func newNote() async -> Bool {
        guard let store, let current = note else { return false }
        // Nothing typed yet and no file: the note is reused, template and all.
        let untouched =
            (editor.text.allSatisfy(\.isWhitespace) || editor.text == pristineText)
            && !FileManager.default.fileExists(atPath: current.url.path)
        guard !untouched else {
            present(.editor)
            return true
        }
        await flush(renaming: true)
        guard !hasUnsavedChanges, self.store === store else {  // saving failed: keep the text in view
            show()
            return false
        }
        do {
            // From a notebook in the gallery, the new note goes into that notebook.
            let notebook = mode == .gallery ? gallery.currentNotebook : nil
            var fresh = try await store.createNote(untitledPrefix: String(localized: "Untitled"), in: notebook)
            fresh.body = NoteTemplate.expand(Preferences.template(Preferences.newNoteTemplate), at: Date())
            guard await startUntouched(fresh, in: store) else {
                show()  // what was typed could not be saved, or another folder opened: keep it in view
                return false
            }
            return true
        } catch {
            reportError(String(localized: "Leaf could not create the note"), error)
            return false
        }
    }

    // MARK: Quick capture

    /// A new note holding what `pasteboard` holds: text, or a picture (the New Leaf Note service). A pasteboard lent by a service is only valid during the call, so its contents are copied at once.
    func captureNewNote(from pasteboard: NSPasteboard) {
        guard MarkdownEditor.canPaste(from: pasteboard) else { return NSSound.beep() }
        let copy = Self.snapshot(of: pasteboard)
        Task { await captureNewNote(copy: copy) }
    }

    /// Takes `copy` over and releases it.
    private func captureNewNote(copy: NSPasteboard) async {
        defer { copy.releaseGlobally() }
        guard await newNote(), editor.text == pristineText else { return }
        editor.select(NSRange(location: (editor.text as NSString).length, length: 0))  // after the template
        editor.paste(from: copy)
    }

    /// Shows today's note (the Today's Note shortcut), starting it from the daily template when there is none. It is
    /// the note titled with today's date, `2026-09-30`, so one made by hand counts too.
    func openTodaysNote() async {
        guard let store else { return }
        let now = Date()
        let title = NoteTemplate.dailyTitle(for: now)
        if let today = await store.allSummaries().first(where: { $0.title == title }) {
            return await open(today.url)
        }
        // Started a moment ago and not typed in yet, so not in the folder: it is the one in view.
        if note != nil, NoteNaming.title(of: editor.text) == title { return present(.editor) }
        await flush(renaming: true)
        guard !hasUnsavedChanges, self.store === store else { return show() }
        do {
            var fresh = try await store.createNote(untitledPrefix: String(localized: "Untitled"))
            fresh.body = NoteTemplate.dailyNote(template: Preferences.template(Preferences.dailyNoteTemplate), at: now)
            guard await startUntouched(fresh, in: store) else { return show() }
        } catch {
            reportError(String(localized: "Leaf could not create the note"), error)
        }
    }

    // MARK: leaf: links, Shortcuts and Spotlight

    /// Links, Shortcuts actions and Spotlight choices that arrived before the notes folder was open (Leaf launched
    /// to run them).
    private var pendingLinks: [@MainActor () async -> Void] = []
    /// The link being carried out: the next waits for it, so two links in a row never interleave their notes.
    private var linkInProgress: Task<Void, Never>?

    /// Carries out a `leaf:` link or a Shortcuts action, after the ones before it. Text goes in through the editor,
    /// like pasting, so it is journaled and saved like typing.
    func perform(_ link: LeafLink) async {
        guard store != nil, note != nil else { return pendingLinks.append { await self.perform(link) } }
        let previous = linkInProgress
        let current = Task {
            await previous?.value
            await carryOut(link)
        }
        linkInProgress = current
        await current.value
    }

    private func carryOut(_ link: LeafLink) async {
        guard let store else { return }
        switch link {
        case .openNote(let title):
            let wanted = await store.allSummaries().first {
                $0.title.localizedCaseInsensitiveCompare(title) == .orderedSame
            }
            if let wanted { await open(wanted.url) } else { await searchGallery(for: title) }
        case .openNoteID(let id):
            guard let url = await store.url(forNoteID: id) else { return NSSound.beep() }
            await open(url)
        case .newNote(let text):
            if text.isEmpty { await newNote() } else { await captureNewNote(copy: Self.pasteboard(holding: text)) }
        case .search(let query):
            await searchGallery(for: query)
        }
    }

    /// A private pasteboard holding only `text`; the capture that takes it releases it.
    private static func pasteboard(holding text: String) -> NSPasteboard {
        let pasteboard = NSPasteboard.withUniqueName()
        pasteboard.clearContents()
        pasteboard.setString(text, forType: .string)
        return pasteboard
    }

    /// A note chosen in Spotlight: its file, if it is still one of this folder's notes.
    func openFromSpotlight(_ path: String) async {
        guard let store, note != nil else { return pendingLinks.append { await self.openFromSpotlight(path) } }
        let url = URL(filePath: path)
        guard await store.allSummaries().contains(where: { $0.url.path == url.path }) else { return NSSound.beep() }
        await open(url)
    }

    // MARK: Notes in their own windows

    private var stickies: [StickyNoteWindow] = []

    private func sticky(showing url: URL) -> StickyNoteWindow? {
        let path = url.resolvingSymlinksInPath().path
        return stickies.first { $0.note.url.resolvingSymlinksInPath().path == path }
    }

    /// Saves and closes the window of a note before the gallery moves it. False when its text could not be saved:
    /// then the note stays where it is.
    private func closeSticky(showing url: URL) async -> Bool {
        guard let sticky = sticky(showing: url) else { return true }
        await sticky.flush()
        guard sticky.isIdle else { return false }
        sticky.close()
        return true
    }

    /// File → Open as Sticky Note: the note in the sheet moves to a window, and the sheet starts a new
    /// one. A note with nothing in it stays: a new note would delete its empty file from under the window.
    func openCurrentNoteInWindow() async {
        guard let current = note, !editor.text.allSatisfy(\.isWhitespace) else { return NSSound.beep() }
        await flush(renaming: true)
        guard autosaver.isIdle, let store, note?.id == current.id else { return }
        let url = await store.current(note ?? current).url
        guard await newNote() else { return }
        await openInWindow(url, frame: nil)
    }

    /// The gallery's Open as Sticky Note. The note in the sheet leaves it first, as with the menu command.
    private func openInWindow(_ summary: NoteSummary) async {
        if let sticky = sticky(showing: summary.url) { return sticky.show() }
        if summary.url.resolvingSymlinksInPath().path == note?.url.resolvingSymlinksInPath().path {
            let wasGallery = mode == .gallery
            await openCurrentNoteInWindow()
            if wasGallery { await toggleGallery() }
            return
        }
        await openInWindow(summary.url, frame: nil)
    }

    private func openInWindow(_ url: URL, frame: NSRect?) async {
        guard let store else { return }
        do {
            let opened = try await store.open(url)
            guard self.store === store, note?.id != opened.id, !stickies.contains(where: { $0.note.id == opened.id })
            else { return }
            let sticky = StickyNoteWindow(note: opened, store: store, frame: frame)
            sticky.onClosed = { [weak self] closed in
                self?.stickies.removeAll { $0 === closed }
                self?.rememberStickies()
            }
            sticky.onChange = { [weak self] in self?.rememberStickies() }
            sticky.onError = { [weak self] error in self?.reportSaveError(error) }
            sticky.onOpenInSheet = { [weak self] sticky in Task { await self?.moveToSheet(sticky) } }
            sticky.editor.openLink = { [weak self] action in self?.follow(action) }
            sticky.editor.openTag = { [weak self] name in Task { await self?.searchGallery(for: "#" + name) } }
            sticky.editor.storeImage = { [weak self, weak sticky] picture, name, fileExtension in
                guard let sticky else { return nil }
                return self?.storeImage(picture, preferredName: name, fileExtension: fileExtension, into: sticky.editor)
            }
            stickies.append(sticky)
            applyAppearance(to: sticky)
            sticky.show()
            rememberStickies()
        } catch {
            reportOpenError(error, url: url)
        }
    }

    /// The window's Open in the Sheet: the window closes, saved, and the sheet shows the note.
    private func moveToSheet(_ sticky: StickyNoteWindow) async {
        await sticky.flush()
        guard sticky.isIdle else { return }
        let url = sticky.note.url
        sticky.close()
        stickies.removeAll { $0 === sticky }
        await open(url)
    }

    private func applyAppearance(to sticky: StickyNoteWindow) {
        sticky.apply(
            style: Preferences.editorStyle, sharingType: panel.sharingType,
            spellChecking: Preferences.isOn(Preferences.spellChecking),
            shortcodes: Preferences.isOn(Preferences.emojiShortcodes))
    }

    /// Which notes are in windows, and where, so they come back at the next launch.
    private func rememberStickies() {
        let entries = stickies.map { ["id": $0.note.id.uuidString, "frame": NSStringFromRect($0.panel.frame)] }
        Preferences.store.set(entries, forKey: Preferences.stickyNotes)
    }

    /// The windows open at the last quit, each on its note, where it was; a note gone since is skipped.
    private func restoreStickies() async {
        guard let store, stickies.isEmpty else { return }
        let entries = Preferences.store.array(forKey: Preferences.stickyNotes) as? [[String: String]] ?? []
        for entry in entries {
            guard let id = entry["id"].flatMap(UUID.init(uuidString:)), note?.id != id,
                let url = await store.url(forNoteID: id)
            else { continue }
            let frame = entry["frame"].map(NSRectFromString)
            let visible =
                frame.map { frame in NSScreen.screens.contains { $0.visibleFrame.intersects(frame) } } ?? false
            await openInWindow(url, frame: visible ? frame : nil)
        }
        rememberStickies()
    }

    /// Everything typed, in the sheet and in every window, saved: for quitting and for sleep.
    func flushEverything(renaming: Bool) async {
        await flush(renaming: renaming)
        for sticky in stickies { await sticky.flush() }
    }

    var hasUnsavedChangesAnywhere: Bool { hasUnsavedChanges || stickies.contains { $0.hasUnsavedChanges } }

    // MARK: Back and forward

    /// The notes opened in this session, by id (a rename or a move keeps them), and where ⌘[ and ⌘] stand.
    private var history: [UUID] = []
    private var historyIndex = -1
    private var walkingHistory = false

    private func record(_ id: UUID) {
        guard history.indices.contains(historyIndex) ? history[historyIndex] != id : true else { return }
        history.removeSubrange(min(historyIndex + 1, history.count)...)
        history.append(id)
        if history.count > 100 { history.removeFirst(history.count - 100) }
        historyIndex = history.count - 1
    }

    var canGoBack: Bool { historyIndex > 0 }
    var canGoForward: Bool { historyIndex < history.count - 1 }

    /// ⌘[ and ⌘]: the note opened before or after this one. Notes gone since (deleted, never saved) are skipped.
    func goInHistory(by step: Int) async {
        guard let store else { return }
        var index = historyIndex + step
        while history.indices.contains(index) {
            if let url = await store.url(forNoteID: history[index]) {
                walkingHistory = true
                defer { walkingHistory = false }
                await open(url)
                if note?.id == history[index] { historyIndex = index }
                return
            }
            history.remove(at: index)
            if index < historyIndex { historyIndex -= 1 }
            if step > 0 { continue }
            index -= 1
        }
        NSSound.beep()
    }

    /// The text a note started with before anyone typed: empty, or its template.
    private var pristineText = ""

    /// Shows a note Leaf has just started, caret at the end. Its starting text is not saved: a file is written only
    /// once something is typed, so a note left as it came leaves nothing behind.
    @discardableResult
    private func startUntouched(_ fresh: Note, in store: NoteStore) async -> Bool {
        guard await switchTo(fresh, in: store, selection: NSRange(location: (fresh.body as NSString).length, length: 0))
        else { return false }
        pristineText = fresh.body
        return true
    }

    /// A private copy of every item on `pasteboard`, in every type it offers.
    private static func snapshot(of pasteboard: NSPasteboard) -> NSPasteboard {
        let copy = NSPasteboard(name: NSPasteboard.Name("io.github.qarge.Leaf.capture-\(UUID().uuidString)"))
        copy.clearContents()
        copy.writeObjects(
            (pasteboard.pasteboardItems ?? []).map { item in
                let duplicate = NSPasteboardItem()
                for type in item.types {
                    if let data = item.data(forType: type) { duplicate.setData(data, forType: type) }
                }
                return duplicate
            })
        return copy
    }

    /// Opens a note from the gallery.
    private func open(_ summary: NoteSummary) async {
        // Opening a search hit puts the caret on the first match in the note.
        await open(summary.url, selectingMatchOf: gallery.isSearching && !gallery.query.isEmpty ? gallery.query : nil)
    }

    private func open(_ url: URL, selectingMatchOf query: String? = nil) async {
        guard let store else { return }
        // A note is open in one place: in its own window, it is brought forward there.
        if let sticky = sticky(showing: url) { return sticky.show() }
        if url.resolvingSymlinksInPath().path == note?.url.resolvingSymlinksInPath().path {
            present(.editor)
            if let query, let match = FindMatches.first(of: query, in: editor.text) { editor.select(match) }
            return
        }
        await flush(renaming: true)
        guard !hasUnsavedChanges else { return present(.editor) }
        do {
            let next = try await store.open(url)
            await switchTo(next, in: store, selection: query.flatMap { FindMatches.first(of: $0, in: next.body) })
        } catch {
            reportOpenError(error, url: url)
        }
    }

    /// Shows `next`, a note of `store`, in the editor. The note left behind is deleted if it holds nothing anyone
    /// wrote. Answers false when what was typed into the note in view could not be saved first (it stays in view), or
    /// when another notes folder opened meanwhile.
    @discardableResult
    private func switchTo(_ next: Note, in store: NoteStore, selection: NSRange? = nil) async -> Bool {
        guard await settleEdits(), self.store === store else { return false }
        let previous = note
        display(next, selection: selection)
        present(.editor)
        guard let previous, previous.id != next.id else { return true }
        do {
            try await store.deleteIfBlank(previous)
        } catch {
            Log.app.error("Could not delete an empty note: \(error.localizedDescription, privacy: .private)")
        }
        return true
    }

    /// Saves what was typed while an await ran, right before another note takes the editor: a key pressed in that
    /// gap went into the text being replaced and was lost with it (audit DS-11). Nothing may be awaited between this
    /// and loading the next note. False when the text could not be saved.
    private func settleEdits() async -> Bool {
        while !autosaver.isIdle {
            do { try await autosaver.flush() } catch { return false }
            await Task.yield()  // lets the finished save count itself done before the next look
        }
        return true
    }

    private func togglePin(_ summary: NoteSummary) async {
        await change(summary, failure: String(localized: "Leaf could not pin the note")) {
            try await $0.setPinned(!summary.pinned, for: $1)
        }
    }

    /// Changes one of Leaf's own frontmatter keys of a note (a pin, a colour label) and reloads the gallery.
    private func change(
        _ summary: NoteSummary, failure: String, _ apply: (NoteStore, Note) async throws -> Note
    ) async {
        guard let store else { return }
        do {
            if let sticky = sticky(showing: summary.url) {
                try await sticky.change { try await apply(store, $0) }  // or its next save undoes it (audit DS-16)
            } else if summary.url.standardizedFileURL == note?.url.standardizedFileURL {
                await flush()  // the open note is saved with the editor's text, so nothing typed is overwritten
                guard var current = note, !hasUnsavedChanges else { return }
                current.body = editor.text
                let changed = try await apply(store, current)
                if note?.id == changed.id {
                    note = changed
                    // The change saves, and a save can merge in an edit made elsewhere: show it, or the next save
                    // would write the editor's older text over it.
                    if changed.body != current.body { await showMerged(changed, sent: current) }
                }
            } else {
                _ = try await apply(store, try await store.open(summary.url))
            }
        } catch {
            reportError(failure, error)
        }
        await reloadGallery()
    }

    /// Moves a note into a notebook, or out of one. The open note is saved first and follows its file.
    private func move(_ summary: NoteSummary, toNotebook notebook: URL?) async {
        guard let store, await closeSticky(showing: summary.url) else { return }
        let isOpen = summary.url.standardizedFileURL == note?.url.standardizedFileURL
        if isOpen {
            await flush(renaming: true)
            guard !hasUnsavedChanges else { return }
        }
        do {
            let source = isOpen ? note?.url ?? summary.url : summary.url
            let moved = try await store.move(source, toNotebook: notebook)
            if isOpen, self.store === store, let open = note { note = await store.current(open) }
            rememberCurrentNote()
            await reloadGallery(selecting: moved)
        } catch {
            reportError(String(localized: "Leaf could not move the note"), error)
        }
    }

    /// Makes a notebook and moves the note into it; with no note (named in the places menu), the gallery stays where
    /// it is and only its list of notebooks takes the new one.
    private func createNotebook(named name: String, moving summary: NoteSummary?) async {
        guard let store else { return }
        do {
            let notebook = try await store.createNotebook(named: name)
            if let summary {
                await move(summary, toNotebook: notebook)
            } else {
                await reloadGallery()
            }
        } catch {
            reportError(String(localized: "Leaf could not make the notebook"), error)
        }
    }

    /// Whether `url` is a note directly inside `notebook`.
    private func isNote(_ url: URL?, in notebook: URL) -> Bool {
        url?.deletingLastPathComponent().resolvingSymlinksInPath().path == notebook.resolvingSymlinksInPath().path
    }

    /// Saves and closes the windows of the notebook's notes, and saves the open note if it is one of them. False when
    /// some text could not be saved: then the notebook stays as it is.
    private func settleNotes(in notebook: URL) async -> Bool {
        for sticky in stickies where isNote(sticky.note.url, in: notebook) {
            guard await closeSticky(showing: sticky.note.url) else { return false }
        }
        if isNote(note?.url, in: notebook) {
            await flush(renaming: true)
            guard !hasUnsavedChanges else { return false }
        }
        return true
    }

    /// Renames a notebook; the open note follows its file.
    private func renameNotebook(_ notebook: URL, to name: String) async {
        guard let store, await settleNotes(in: notebook) else { return }
        do {
            let renamed = try await store.renameNotebook(notebook, to: name)
            if let icon = gallery.notebookIcons.removeValue(forKey: notebook.lastPathComponent) {
                gallery.notebookIcons[renamed.lastPathComponent] = icon  // the icon goes with the name
            }
            if self.store === store, let open = note { note = await store.current(open) }
            rememberCurrentNote()
            // The notebook in view keeps showing under its new name; any other place stays as it is.
            await reloadGallery(showing: gallery.source == .notebook(notebook) ? .notebook(renamed) : nil)
        } catch CocoaError.fileWriteFileExists {
            reportError(
                String(localized: "Leaf could not rename the notebook"),
                Explanation(String(localized: "A notebook or folder with that name already exists.")))
        } catch {
            reportError(String(localized: "Leaf could not rename the notebook"), error)
        }
    }

    /// Deletes a notebook: its notes move into All Notes, or go to the trash as its stack. There, the open note, if
    /// it is one of them, goes first, and the sheet starts a new note in its place; kept, it follows its file.
    private func deleteNotebook(_ notebook: URL, keepingNotes: Bool) async {
        guard let store, await settleNotes(in: notebook) else { return }
        if !keepingNotes, isNote(note?.url, in: notebook) {
            await trashNote()
            guard !isNote(note?.url, in: notebook) else { return }
        }
        do {
            let folderGone = try await store.deleteNotebook(notebook, keepingNotes: keepingNotes)
            if folderGone { gallery.notebookIcons[notebook.lastPathComponent] = nil }
            if keepingNotes, self.store === store, let open = note {
                note = await store.current(open)
                rememberCurrentNote()
            }
            if !folderGone {
                reportError(
                    keepingNotes
                        ? String(localized: "The notes are in All Notes")
                        : String(localized: "The notes are in the trash"),
                    Explanation(
                        String(localized: "The folder stays in the notes folder, because it holds other files.")))
            }
        } catch {
            reportError(String(localized: "Leaf could not delete the notebook"), error)
        }
        await reloadGallery(showing: gallery.source == .notebook(notebook) ? .notes : nil)
    }

    private var galleryReloading = false
    private var galleryReloadAgain = false

    /// A sync can bring changes in quick bursts. While one reload runs, the next ones collapse into a single
    /// reload after it, instead of a full folder scan per burst (audit CP-12).
    private func reloadGalleryForOutsideChanges() async {
        guard !galleryReloading else {
            galleryReloadAgain = true
            return
        }
        galleryReloading = true
        defer { galleryReloading = false }
        repeat {
            galleryReloadAgain = false
            await reloadGallery()
        } while galleryReloadAgain
    }

    private var sourceSwitches = 0

    /// Reads the notes of the place shown, or of `source`, into the gallery. Another place is switched to only once
    /// its notes are read, so the gallery never shows one place's notes, or its "empty" card, under another's name
    /// for a moment. A read that ends after the gallery moved on is dropped.
    private func reloadGallery(selecting url: URL? = nil, showing source: GalleryModel.Source? = nil) async {
        guard let store else { return }
        let wanted = source ?? gallery.source
        if source != nil { sourceSwitches += 1 }
        let ticket = sourceSwitches
        let summaries: [NoteSummary] =
            switch wanted {
            case .notes: await store.allSummaries()
            case .notebook(let notebook): await store.summaries(in: notebook)
            case .archive: await store.summaries(in: store.archiveFolder)
            case .trash: await store.summaries(in: store.trashFolder)
            }
        var stacks: [GalleryModel.Stack] = []
        if wanted == .trash {
            for stack in store.trashStacks() {
                stacks.append(GalleryModel.Stack(stack: stack, notes: await store.summaries(in: stack.url)))
            }
        }
        guard self.store === store else { return }
        gallery.notebooks = store.notebooks()
        if source != nil {
            guard ticket == sourceSwitches else { return }  // a later choice wins
            gallery.source = wanted
        } else if gallery.source != wanted {
            return
        }
        gallery.stacks = stacks
        gallery.update(summaries, selecting: url)
    }

    /// A pasted or dropped picture: its name in the notes folder's `attachments` is claimed at once and written into
    /// the note as a relative link, so the note and its pictures travel together. Reading, converting and writing
    /// the picture happen off the main thread, so a large one never stalls typing (audit CP-10).
    private func storeImage(
        _ picture: PastedPicture, preferredName: String, fileExtension: String, into editor: MarkdownEditor? = nil
    ) -> String? {
        let editor = editor ?? self.editor
        guard let store else { return nil }
        let reserved: (url: URL, relativePath: String)
        do {
            reserved = try Attachments.reserve(
                preferredName: preferredName, fileExtension: fileExtension, in: store.folder)
        } catch {
            reportError(String(localized: "Leaf could not add the picture"), error)
            return nil
        }
        Task {
            do {
                try await Self.write(picture, to: reserved.url)
                editor.pictureSaved(at: reserved.relativePath)
            } catch {
                try? FileManager.default.removeItem(at: reserved.url)  // Leaf's own empty claim
                reportError(String(localized: "Leaf could not add the picture"), error)
            }
        }
        return reserved.relativePath
    }

    @concurrent private static func write(_ picture: PastedPicture, to url: URL) async throws {
        try Attachments.write(try picture.data(), to: url)
    }

    // MARK: Export

    /// File → Export: the note as Markdown, HTML, PDF or rich text, saved wherever the user points. Without a format
    /// (Export… in the More menu) the save panel asks for one too.
    func exportNote(as format: ExportFormat?) {
        let body = editor.text
        let title = NoteNaming.title(of: body) ?? String(localized: "Untitled")
        let save = NSSavePanel()
        // The note's own naming rules give a file name safe on every disk; only the extension differs.
        let name = NoteNaming.fileName(
            title: title, created: note?.created ?? Date(), untitledPrefix: String(localized: "Untitled"))
        let chooser = format == nil ? ExportFormatChooser(panel: save) : nil
        save.accessoryView = chooser
        save.nameFieldStringValue =
            "\((name as NSString).deletingPathExtension).\((format ?? .markdown).fileExtension)"
        save.canCreateDirectories = true
        save.message = String(localized: "Where to save the note")
        NSApp.activate()  // the sheet never activates Leaf, and a modal panel needs it
        guard save.runModal() == .OK, let url = save.url else { return }
        do {
            let data = try Export.data(
                format ?? chooser?.format ?? .markdown, body: body, title: title, baseURL: store?.folder)
            try data.write(to: url, options: .atomic)
        } catch {
            reportExportError(error)
        }
    }

    /// Edit → Copy as Rich Text: the note formatted, with the Markdown as the plain-text fallback.
    func copyAsRichText() {
        let body = editor.text
        do {
            try Export.copyAsRichText(
                body: body, title: NoteNaming.title(of: body) ?? String(localized: "Untitled"),
                baseURL: store?.folder)
        } catch {
            reportExportError(error)
        }
    }

    private func reportExportError(_ error: any Error) {
        Log.app.error("Export failed: \(error.localizedDescription, privacy: .private)")
        let alert = NSAlert()
        alert.window.sharingType = panel.sharingType  // hidden from capture like the sheet
        alert.alertStyle = .warning
        alert.messageText = String(localized: "Leaf could not export the note")
        alert.informativeText = error.localizedDescription
        alert.beginSheetModal(for: panel)
    }

    // MARK: Archive

    /// Moves the note in the sheet to the Archive folder and starts a new one (⌘E). A note with nothing saved yet
    /// has nothing to archive.
    func archiveNote() async {
        guard Preferences.isOn(Preferences.archiveEnabled) else { return NSSound.beep() }
        guard let store else { return }
        await flush(renaming: true)
        guard !hasUnsavedChanges, let current = note, FileManager.default.fileExists(atPath: current.url.path),
            !editor.text.allSatisfy(\.isWhitespace)
        else { return NSSound.beep() }
        do {
            _ = try await store.archive(current)
            let fresh = try await store.createNote(untitledPrefix: String(localized: "Untitled"))
            // Typed meanwhile: saved into the archived note first. Another note or folder in view by now stays.
            guard await settleEdits(), self.store === store, note?.id == current.id else { return }
            display(fresh)
            if mode == .gallery { await reloadGallery() } else { present(.editor) }
        } catch {
            reportError(String(localized: "Leaf could not archive the note"), error)
        }
    }

    /// Archives a note from the gallery; the gallery stays on screen.
    private func archive(_ summary: NoteSummary) async {
        guard let store, await closeSticky(showing: summary.url) else { return }
        if summary.url.resolvingSymlinksInPath().path == note?.url.resolvingSymlinksInPath().path {
            return await archiveNote()
        }
        do {
            _ = try await store.archive(try await store.open(summary.url))
        } catch {
            reportError(String(localized: "Leaf could not archive the note"), error)
        }
        await reloadGallery()
    }

    // MARK: Trash

    /// Moves the note in the sheet to the trash and starts a new one. An unsaved empty note is simply replaced.
    func trashNote() async {
        guard let store else { return }
        await flush(renaming: true)
        guard !hasUnsavedChanges, let current = note else { return }
        do {
            if FileManager.default.fileExists(atPath: current.url.path) { _ = try await store.moveToTrash(current.url) }
            let fresh = try await store.createNote(untitledPrefix: String(localized: "Untitled"))
            // Typed meanwhile: saved first, into the trashed note (or a new file, when the note had none yet).
            // Another note or folder in view by now stays.
            guard await settleEdits(), self.store === store, note?.id == current.id else { return }
            display(fresh)
            if mode == .gallery { await reloadGallery() } else { present(.editor) }
        } catch {
            reportError(String(localized: "Leaf could not move the note to the trash"), error)
        }
    }

    private func trash(_ summary: NoteSummary) async {
        guard let store, await closeSticky(showing: summary.url) else { return }
        if summary.url.resolvingSymlinksInPath().path == note?.url.resolvingSymlinksInPath().path {
            return await trashNote()
        }
        do {
            _ = try await store.moveToTrash(summary.url)
        } catch {
            reportError(String(localized: "Leaf could not move the note to the trash"), error)
        }
        await reloadGallery()
    }

    /// Puts notes back from the trash: a stack's into their notebook (made again when it is gone) or into All Notes.
    private func restore(_ notes: [NoteSummary], intoNotebook: Bool) async {
        guard let store else { return }
        do {
            for summary in notes {
                _ = try await store.restoreFromTrash(
                    summary.url, intoNotebook: intoNotebook, untitledPrefix: String(localized: "Untitled"))
            }
        } catch {
            reportError(String(localized: "Leaf could not put the note back"), error)
        }
        await reloadGallery()
    }

    private func restoreStack(_ stack: TrashStack) async {
        guard let store else { return }
        do {
            _ = try await store.restoreStack(stack.url, untitledPrefix: String(localized: "Untitled"))
        } catch {
            reportError(String(localized: "Leaf could not put the note back"), error)
        }
        await reloadGallery()
    }

    private func restoreAll() async {
        guard let store else { return }
        do {
            try await store.restoreAll(untitledPrefix: String(localized: "Untitled"))
        } catch {
            reportError(String(localized: "Leaf could not put the note back"), error)
        }
        await reloadGallery()
    }

    /// A picture goes with the last note that links to it (ADR-0015), so whatever is typed is saved first: a link
    /// written a moment ago keeps its picture.
    private func deleteForever(_ notes: [NoteSummary]) async {
        guard let store else { return }
        await flushEverything(renaming: false)
        do {
            for summary in notes { try await store.deleteForever(summary.url) }
        } catch {
            reportError(String(localized: "Leaf could not delete the note"), error)
        }
        await reloadGallery()
    }

    private func deleteStack(_ stack: TrashStack) async {
        guard let store else { return }
        await flushEverything(renaming: false)
        do {
            try await store.deleteStack(stack.url)
        } catch {
            reportError(String(localized: "Leaf could not delete the note"), error)
        }
        await reloadGallery()
    }

    private func emptyTrash() async {
        guard let store else { return }
        await flushEverything(renaming: false)
        do {
            try await store.emptyTrash()
        } catch {
            reportError(String(localized: "Leaf could not empty the trash"), error)
        }
        await reloadGallery()
    }

    /// The notes in the archive folder, for the question Settings ask before the archive is switched off.
    private func archivedNotes() async -> [NoteSummary] {
        guard let store else { return [] }
        return await store.summaries(in: store.archiveFolder)
    }

    /// Every archived note back into the notes folder, before the archive is switched off.
    private func moveArchivedBack() async {
        for summary in await archivedNotes() { await unarchive(summary) }
    }

    private func unarchive(_ summary: NoteSummary) async {
        guard let store, await closeSticky(showing: summary.url) else { return }
        if summary.url.resolvingSymlinksInPath().path == note?.url.resolvingSymlinksInPath().path { await flush() }
        do {
            _ = try await store.unarchive(summary.url, untitledPrefix: String(localized: "Untitled"))
        } catch {
            reportError(String(localized: "Leaf could not move the note out of the archive"), error)
        }
        await reloadGallery()
    }

    private func lastNote(in store: NoteStore) async throws -> Note {
        let defaults = Preferences.store
        if let id = defaults.string(forKey: Preferences.lastNoteID).flatMap(UUID.init(uuidString:)) {
            // Standardize first so a stored path with ".." cannot point outside the notes folder.
            let lastURL = defaults.string(forKey: Preferences.lastNotePath).map {
                URL(filePath: $0).standardizedFileURL
            }
            if let url = lastURL, url.path.hasPrefix(store.folder.standardizedFileURL.path + "/"),
                let note = try? await store.open(url), note.id == id
            {
                return note
            }
            if let url = await store.url(forNoteID: id), let note = try? await store.open(url) {
                return note
            }
        }
        return try await store.createNote(untitledPrefix: String(localized: "Untitled"))
    }

    /// Shows `note` with `selection`, or with the caret where it was last left.
    private func display(_ note: Note, selection: NSRange? = nil) {
        if !walkingHistory { record(note.id) }
        self.note = note
        pristineText = ""  // a note Leaf starts sets it again once it is shown
        editor.load(note.body, selection: selection ?? savedCaret(for: note.id))
        closeOutline()
        scheduleStats(after: .zero)
        editor.textView.isEditable = true
        rememberCurrentNote()
        refreshSuggestionSources()
    }

    /// The note titles and tags offered while typing `[[` or `#`, gathered from the notes on disk.
    private func refreshSuggestionSources() {
        guard let store else { return }
        suggestionScan?.cancel()  // switching notes quickly must not stack scans, nor let an older one win
        suggestionScan = Task { [weak self] in
            let notes = await store.allSummaries()
            guard !Task.isCancelled else { return }
            let sources = await Task.detached {
                (titles: notes.map(\.title), tags: notes.flatMap { MarkdownDocument($0.body).tags })
            }.value
            guard !Task.isCancelled else { return }
            self?.editor.noteTitles = sources.titles
            self?.editor.knownTags = sources.tags
        }
    }
    private var suggestionScan: Task<Void, Never>?

    /// Remembers where the caret is in the current note, so reopening the note continues there.
    private func rememberCaret() {
        guard let note, mode == .editor || !sheetShown else { return }
        let id = note.id.uuidString
        var positions = Preferences.store.array(forKey: Preferences.caretPositions) as? [[String: Any]] ?? []
        positions.removeAll { $0["id"] as? String == id }
        positions.insert(["id": id, "location": editor.textView.selectedRange().location], at: 0)
        Preferences.store.set(Array(positions.prefix(200)), forKey: Preferences.caretPositions)
    }

    private func savedCaret(for id: UUID) -> NSRange? {
        let positions = Preferences.store.array(forKey: Preferences.caretPositions) as? [[String: Any]] ?? []
        guard let entry = positions.first(where: { $0["id"] as? String == id.uuidString }),
            let location = entry["location"] as? Int
        else { return nil }
        return NSRange(location: location, length: 0)
    }

    /// Called after every save; it writes only when something changed, because each write makes the app apply all
    /// its appearance settings again (UserDefaults.didChangeNotification, audit CP-15).
    private func rememberCurrentNote() {
        guard let note else { return }
        let store = Preferences.store
        if store.string(forKey: Preferences.lastNoteID) != note.id.uuidString {
            store.set(note.id.uuidString, forKey: Preferences.lastNoteID)
        }
        if store.string(forKey: Preferences.lastNotePath) != note.url.path {
            store.set(note.url.path, forKey: Preferences.lastNotePath)
        }
    }

    private func saveCurrentText() async throws {
        guard let store, var note else { return }
        let sent = editor.text
        note.body = sent
        let saved = try await store.save(note)
        if self.note?.id == saved.id {
            self.note = saved
            if saved.body != sent { await showMerged(saved, sent: note) }
        }
        rememberCurrentNote()
        isShowingSaveError = false
    }

    /// The save merged in a change made outside Leaf: show it, keeping whatever was typed while the save ran.
    private func showMerged(_ saved: Note, sent: Note) async {
        let merged = saved.body
        let current = editor.text
        guard let text = current == sent.body ? merged : TextMerge.merge(base: sent.body, ours: current, theirs: merged)
        else {
            // Typed into the very lines that changed outside, in the moment the save took. Taking what was sent as
            // the base again makes the next save see the merged file as an outside change and keep it as a copy.
            // Awaited here, inside the save, so the next save cannot run before the base is reset.
            await store?.setBase(sent)
            return
        }
        let caret = TextMerge.position(editor.textView.selectedRange().location, from: current, to: text)
        editor.load(text, selection: NSRange(location: caret, length: 0))
        if text != merged { autosaver.noteChanged() }
    }

    private func handleExternalChanges(_ urls: [URL]) async {
        if let store { spotlight.refresh(from: store) }
        if mode == .gallery, sheetShown { await reloadGalleryForOutsideChanges() }
        guard let store, let note else { return }
        let path = note.url.resolvingSymlinksInPath().path
        guard urls.contains(where: { $0.resolvingSymlinksInPath().path == path }) else { return }
        // A save that is pending or still running merges the outside change itself, or keeps it as a conflict
        // copy. Loading the file into the editor meanwhile would lose what that save has not written yet, so wait
        // for it first. If nothing was typed since, the change may have landed after that save wrote: go on and
        // load it, measured against the base the save left (review RV-2).
        if !autosaver.isIdle {
            await flush()
            guard autosaver.isIdle else { return }  // typed meanwhile: the next save merges instead
        }
        guard let current = self.note, current.id == note.id,
            let reloaded = try? await store.reloadIfChanged(current), self.note?.id == reloaded.id
        else { return }
        if !autosaver.isIdle {  // the user typed while we were reading: merge on save instead
            await flush()
            return
        }
        let caret = TextMerge.position(editor.textView.selectedRange().location, from: editor.text, to: reloaded.body)
        self.note = reloaded
        editor.load(reloaded.body, selection: NSRange(location: caret, length: 0))
        await store.acceptDiskVersion(of: reloaded.id)
    }

    // MARK: Alerts

    /// A reason Leaf gives in words of its own, shown by `reportError`.
    private struct Explanation: LocalizedError {
        let errorDescription: String?
        init(_ text: String) { errorDescription = text }
    }

    /// Any failure other than saving the text: says what did not happen, and never blocks later alerts, which
    /// the save alert does until a save succeeds (audit AP-2).
    private func reportError(_ title: String, _ error: any Error) {
        Log.app.error("\(title, privacy: .public): \(error.localizedDescription, privacy: .private)")
        let alert = NSAlert()
        alert.window.sharingType = panel.sharingType  // hidden from capture like the sheet
        alert.alertStyle = .warning
        alert.messageText = title
        alert.informativeText = error.localizedDescription
        if sheetShown {
            alert.beginSheetModal(for: panel)
        } else {
            runModalWhileHidden(alert)
        }
    }

    /// An alert while the sheet is hidden needs Leaf active; afterwards Leaf steps aside again, so the keyboard
    /// goes back to the app the user was in (audit AP-8).
    private func runModalWhileHidden(_ alert: NSAlert) {
        NSApp.activate()
        alert.runModal()
        if !sheetShown { NSApp.hide(nil) }
    }

    private func reportSaveError(_ error: any Error) {
        Log.app.error("Save failed: \(error.localizedDescription, privacy: .private)")
        guard !isShowingSaveError else { return }
        isShowingSaveError = true
        let alert = NSAlert()
        alert.window.sharingType = panel.sharingType  // hidden from capture like the sheet
        alert.alertStyle = .warning
        alert.messageText = String(localized: "Leaf could not save your note")
        alert.informativeText = String(
            localized:
                "Your text is kept in the recovery journal, and Leaf will keep trying to save it. \(error.localizedDescription)"
        )
        if sheetShown {
            alert.beginSheetModal(for: panel)
        } else {
            runModalWhileHidden(alert)
        }
    }

    private func reportOpenError(_ error: any Error, url: URL) {
        Log.app.error("Open failed: \(error.localizedDescription, privacy: .private)")
        let alert = NSAlert()
        alert.window.sharingType = panel.sharingType  // hidden from capture like the sheet
        alert.alertStyle = .warning
        alert.messageText = String(localized: "Leaf could not open the note")
        alert.informativeText =
            if case NoteStoreError.notUTF8 = error {
                String(localized: "This file is not UTF-8 text, so Leaf leaves it untouched.")
            } else {
                error.localizedDescription
            }
        alert.beginSheetModal(for: panel)
    }

    private func showRecoveryFailedAlert() {
        let alert = NSAlert()
        alert.window.sharingType = panel.sharingType  // hidden from capture like the sheet
        alert.alertStyle = .warning
        alert.messageText = String(localized: "Leaf could not restore unsaved text yet")
        alert.informativeText = String(
            localized:
                "Some text that had not been saved when Leaf last quit could not be written back, because the notes folder could not be read or written. It is kept safe, and Leaf will try again at the next launch."
        )
        runModalWhileHidden(alert)
    }

    private func showRecoveryAlert() {
        let alert = NSAlert()
        alert.window.sharingType = panel.sharingType  // hidden from capture like the sheet
        alert.messageText = String(localized: "Leaf recovered unsaved text")
        alert.informativeText = String(
            localized:
                "Some text had not been saved when Leaf last quit, and it has been restored. If the note had changed in the meantime, your text was saved as a separate note marked “conflict”."
        )
        runModalWhileHidden(alert)
    }

    // MARK: NSWindowDelegate

    func windowShouldClose(_ sender: NSWindow) -> Bool {
        hide()
        return false
    }
}

/// The format menu Export… puts in the save panel, as Save As has in other Mac apps: a new choice changes the name's
/// extension.
private final class ExportFormatChooser: NSStackView {
    private(set) var format = ExportFormat.markdown
    private let formats = NSPopUpButton()
    private weak var panel: NSSavePanel?

    init(panel: NSSavePanel) {
        self.panel = panel
        super.init(frame: .zero)
        for format in ExportFormat.allCases {
            let title =
                switch format {
                case .markdown: String(localized: "Markdown File")
                case .html: String(localized: "Web Page (HTML)")
                case .pdf: String(localized: "PDF Document")
                case .richText: String(localized: "Rich Text (RTF)")
                }
            formats.addItem(withTitle: title)
        }
        formats.target = self
        formats.action = #selector(choose)
        addView(NSTextField(labelWithString: String(localized: "Format:")), in: .center)
        addView(formats, in: .center)
        edgeInsets = NSEdgeInsets(top: 8, left: 16, bottom: 8, right: 16)
    }

    required init(coder: NSCoder) { fatalError("not used") }

    @objc private func choose() {
        format = ExportFormat.allCases[formats.indexOfSelectedItem]
        guard let panel else { return }
        let name = (panel.nameFieldStringValue as NSString).deletingPathExtension
        panel.nameFieldStringValue = "\(name).\(format.fileExtension)"
    }
}
