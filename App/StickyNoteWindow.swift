// SPDX-License-Identifier: PolyForm-Noncommercial-1.0.0
// Copyright (c) 2026 qarge

import AppKit
import Editor
import LeafCore
import SwiftUI

/// The panel of a note in its own window: ⌘W closes it, and so does ⌘Q while Leaf is not the active app, as ⌘Q hides
/// the sheet then (audit AP-10); every other key goes where it goes in the sheet.
final class StickyPanel: SheetPanel {
    var onClose: () -> Void = {}

    override func performKeyEquivalent(with event: NSEvent) -> Bool {
        let keys = event.modifierFlags.intersection(.deviceIndependentFlagsMask)
        if keys == .command,
            event.charactersIgnoringModifiers == "w" || (event.charactersIgnoringModifiers == "q" && !NSApp.isActive)
        {
            onClose()
            return true
        }
        return super.performKeyEquivalent(with: event)
    }
}

/// A note pinned to its own small floating window, beside the sheet. It has its own editor and saves like the sheet:
/// through the recovery journal, merging edits made elsewhere, never loading over text not yet saved. A note is open
/// in one place at a time; the sheet brings this window forward instead of opening the note again.
final class StickyNoteWindow: NSObject, NSWindowDelegate {
    let panel: StickyPanel
    let editor = MarkdownEditor()
    private var tableControls: TableControls?
    private(set) var note: Note
    private let store: NoteStore
    private let title = StickyTitle()
    private var watcher: FolderWatcher?
    /// Closing or closed, its note handed back: an outside edit is the sheet's to read then, or it would become the
    /// base the sheet's next save goes over without a merge.
    var isClosed: Bool { closesUnderway > 0 }
    /// `close()` calls not given up: one whose text could not be saved leaves the others counted.
    private var closesUnderway = 0
    private lazy var autosaver: Autosaver<ContinuousClock> = {
        let autosaver = Autosaver { [weak self] in try await self?.save() }
        autosaver.onError = { [weak self] error in self?.onError(error) }
        return autosaver
    }()

    /// Called once the window has closed and its note is saved.
    var onClosed: (StickyNoteWindow) -> Void = { _ in }
    /// The window moved, was resized or changed note: time to remember the windows again.
    var onChange: () -> Void = {}
    var onError: (any Error) -> Void = { _ in }
    /// Brings the note back into the sheet (and closes this window).
    var onOpenInSheet: (StickyNoteWindow) -> Void = { _ in }

    init(note: Note, store: NoteStore, frame: NSRect?) {
        self.note = note
        self.store = store
        panel = StickyPanel(
            contentRect: frame ?? NSRect(x: 0, y: 0, width: 340, height: 300),
            styleMask: [.nonactivatingPanel, .titled, .resizable, .fullSizeContentView],
            backing: .buffered, defer: false)
        super.init()
        panel.level = .floating
        panel.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary]
        panel.titleVisibility = .hidden
        panel.titlebarAppearsTransparent = true
        panel.isMovableByWindowBackground = true
        panel.isReleasedWhenClosed = false
        panel.hidesOnDeactivate = false
        panel.minSize = NSSize(width: 220, height: 160)
        for button in [NSWindow.ButtonType.closeButton, .miniaturizeButton, .zoomButton] {
            panel.standardWindowButton(button)?.isHidden = true
        }
        panel.delegate = self
        panel.onClose = { [weak self] in self?.close() }
        if frame == nil { panel.center() }
        buildContent()
        if let content = panel.contentView { tableControls = TableControls(editor: editor, container: content) }
        editor.textView.reminderMenu = ReminderClock.menuItem()

        editor.imageFolder = store.folder
        editor.textView.setAccessibilityIdentifier("stickyEditor")
        editor.textView.setAccessibilityLabel(String(localized: "Note"))
        editor.onTextChange = { [weak self] in
            guard let self else { return }
            autosaver.noteChanged()
            showTitle(of: editor.text)
        }
        editor.load(note.body, selection: NSRange(location: (note.body as NSString).length, length: 0))
        showTitle(of: note.body)
        watchFolder()
    }

    /// In the strip, and as the window's title, which is not shown: VoiceOver names the window by it.
    private func showTitle(of text: String) {
        title.text = NoteNaming.title(of: text) ?? ""
        panel.title = title.text.isEmpty ? String(localized: "Untitled") : title.text
    }

    private func buildContent() {
        let backdrop = NSVisualEffectView()
        backdrop.material = .popover
        backdrop.blendingMode = .behindWindow
        backdrop.state = .active
        backdrop.autoresizingMask = [.width, .height]
        let bar: CGFloat = 34
        let content = NSView(frame: panel.contentLayoutRect)
        backdrop.frame = content.bounds
        content.addSubview(backdrop)
        editor.scrollView.frame = NSRect(
            x: 0, y: 0, width: content.bounds.width, height: content.bounds.height - bar)
        editor.scrollView.autoresizingMask = [.width, .height]
        content.addSubview(editor.scrollView)
        let strip = NSHostingView(
            rootView: StickyStrip(
                title: title, onOpenInSheet: { [weak self] in self.map { $0.onOpenInSheet($0) } },
                onClose: { [weak self] in self?.close() }))
        // The title bar is hidden under the strip; its safe area would push the title and the buttons down over the
        // text.
        strip.safeAreaRegions = []
        strip.frame = NSRect(x: 0, y: content.bounds.height - bar, width: content.bounds.width, height: bar)
        strip.autoresizingMask = [.width, .minYMargin]
        content.addSubview(strip)
        panel.contentView = content
    }

    func show() {
        panel.orderFrontRegardless()
        panel.makeKey()
        panel.makeFirstResponder(editor.textView)
    }

    var hasUnsavedChanges: Bool { autosaver.hasUnsavedChanges }

    /// Saves what was typed, and renames the file after the title.
    func flush() async {
        do { try await autosaver.flush() } catch { return }  // reported through onError; the journal keeps it
        guard FileManager.default.fileExists(atPath: note.url.path) else { return }
        var titled = note
        titled.body = editor.text
        guard (try? await store.renameToMatchTitle(titled, untitledPrefix: String(localized: "Untitled"))) != nil
        else { return }
        // Only the place is taken: a pin or a colour may have come while the file was renamed (`change`), and a note
        // the store answered with since names the new place already.
        let open = note
        let moved = await store.current(open)
        guard note == open else { return }
        note = moved
        onChange()
    }

    /// Saves what was typed and waits for every write still running, a pin from the gallery's turn too. False when
    /// the text could not be saved.
    func settle() async -> Bool {
        repeat {
            await flush()
            await Task.yield()  // a save that failed marks its text unsaved again only once the main actor runs it
        } while !autosaver.isIdle && !autosaver.hasUnsavedChanges
        return autosaver.isIdle
    }

    /// Saves, then closes. Text that could not be saved keeps the window open, so nothing typed goes away. Wait for
    /// the answer, whether it closed, before the note opens elsewhere or moves. `handingOver` is called with the note's
    /// place, which a rename as it saves may have changed, right before the window lets go of it.
    @discardableResult
    func close(handingOver: ((URL) -> Void)? = nil) -> Task<Bool, Never> {
        closesUnderway += 1  // at once: the sheet may open the note before this window has finished saving
        return Task {
            await Preferences.testingPause("testingCloseDelay")
            guard await settle() else {
                closesUnderway -= 1  // the window stays, with what was typed
                return false
            }
            watcher = nil
            panel.orderOut(nil)
            handingOver?(note.url)
            onClosed(self)
            return true
        }
    }

    func apply(style: EditorStyle, sharingType: NSWindow.SharingType, spellChecking: Bool, shortcodes: Bool) {
        if editor.style != style { editor.style = style }
        panel.sharingType = sharingType
        editor.sharingType = sharingType
        editor.textView.isContinuousSpellCheckingEnabled = spellChecking
        editor.emojiShortcodes = shortcodes
    }

    /// Restyles after fonts changed, although the setting did not.
    func restyle(_ style: EditorStyle) { editor.style = style }

    /// Sets one of Leaf's own frontmatter keys (a pin, a colour) through this window's note, so the window's next save
    /// keeps it instead of writing its older copy over it (audit DS-16). In turn with the saves: one asked for
    /// meanwhile reads the changed note, and the change writes what was typed.
    func change(_ apply: (Note) async throws -> Note) async throws {
        try await autosaver.inTurn {
            var current = note
            current.body = editor.text
            let changed = try await apply(current)
            guard changed.id == note.id else { return }
            note = changed
            if changed.body != current.body { await showMerged(changed, sent: current) }
        }
    }

    // MARK: Saving

    private func save() async throws {
        var sent = note
        sent.body = editor.text
        sent.renewSelfDelete()
        let saved = try await store.save(sent)
        guard saved.id == note.id else { return }
        note = saved
        if saved.body != sent.body { await showMerged(saved, sent: sent) }
    }

    /// A save merged in an edit made elsewhere: show it, keeping whatever was typed while the save ran.
    private func showMerged(_ saved: Note, sent: Note) async {
        let current = editor.text
        guard
            let text = current == sent.body
                ? saved.body : TextMerge.merge(base: sent.body, ours: current, theirs: saved.body)
        else {
            await store.setBase(sent)  // the next save keeps the file as a conflict copy
            return
        }
        let caret = TextMerge.position(editor.textView.selectedRange().location, from: current, to: text)
        editor.load(text, selection: NSRange(location: caret, length: 0))
        if text != saved.body { autosaver.noteChanged() }
    }

    // MARK: Changes made elsewhere

    private func watchFolder() {
        watcher = FolderWatcher(folder: note.url.deletingLastPathComponent()) { [weak self] urls in
            Task { @MainActor in await self?.reloadIfChanged(urls) }
        }
    }

    /// The same rules as the sheet: never load over text not yet saved; a save in flight merges instead.
    private func reloadIfChanged(_ urls: [URL]) async {
        let path = note.url.resolvingSymlinksInPath().path
        guard !isClosed, urls.contains(where: { $0.resolvingSymlinksInPath().path == path }) else { return }
        if !autosaver.isIdle {
            await flush()
            guard autosaver.isIdle, !isClosed else { return }
        }
        let current = note
        guard let reloaded = try? await store.reloadIfChanged(current), !isClosed else { return }
        // A pin or a save came while the file was read: the note is newer than `reloaded`, so the file is read again.
        guard note == current else { return await reloadIfChanged(urls) }
        if !autosaver.isIdle {  // typed while the file was read: the next save merges
            await flush()
            return
        }
        guard !reloaded.isLocked else {  // encrypted elsewhere: only the sheet opens it (ADR-0018)
            close()
            return
        }
        let caret = TextMerge.position(editor.textView.selectedRange().location, from: editor.text, to: reloaded.body)
        note = reloaded
        editor.load(reloaded.body, selection: NSRange(location: caret, length: 0))
        await store.acceptDiskVersion(of: reloaded)
    }

    // MARK: Window

    func windowDidMove(_ notification: Notification) { onChange() }
    func windowDidEndLiveResize(_ notification: Notification) { onChange() }
}

/// The note's title, shown in the window's strip.
@MainActor @Observable
final class StickyTitle {
    var text = ""
}

/// The strip at the top of a note's window: its title, back to the sheet, and close. It moves the window.
private struct StickyStrip: View {
    let title: StickyTitle
    let onOpenInSheet: () -> Void
    let onClose: () -> Void

    var body: some View {
        HStack(spacing: 6) {
            Text(verbatim: title.text)
                .font(.leafCaption)
                .foregroundStyle(Look.muted)
                .lineLimit(1)
            Spacer(minLength: 4)
            SoftIconButton(
                systemImage: "arrow.up.backward.and.arrow.down.forward", label: "Open in the Sheet",
                size: Look.IconButtonSize.small,
                isBordered: false, action: onOpenInSheet)
            SoftIconButton(
                systemImage: "xmark", label: "Close", size: Look.IconButtonSize.small, isBordered: false,
                action: onClose
            )
            .accessibilityIdentifier("closeStickyButton")
        }
        .padding(.horizontal, 10)
        .frame(maxHeight: .infinity)
    }
}
