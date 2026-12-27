// SPDX-License-Identifier: PolyForm-Noncommercial-1.0.0
// Copyright (c) 2026 qarge

import AppKit
import Editor
import LeafCore
import SwiftUI

/// A note pinned to its own small floating window, beside the sheet. It has its own editor and saves like the sheet:
/// through the recovery journal, merging edits made elsewhere, never loading over text not yet saved. A note is open
/// in one place at a time; the sheet brings this window forward instead of opening the note again.
final class StickyNoteWindow: NSObject {
    /// The window's material, behind it (DS-2.11).
    private static let material = NSVisualEffectView.Material.popover
    /// The strip's height, in points: lower than a screen's toolbar, as the window is small.
    private static let stripHeight: CGFloat = 34
    /// A new window's size, in points.
    private static let firstSize = NSSize(width: 340, height: 300)
    /// The smallest the window gets, in points.
    private static let minSize = NSSize(width: 220, height: 160)

    /// The window.
    let panel: StickyPanel
    /// The note's text.
    let editor = MarkdownEditor()
    private var tableControls: TableControls?
    /// The note as last read or saved.
    private(set) var note: Note {
        didSet {
            guard note.url != oldValue.url else { return }
            if !isClosed { watchFolder() }
            onChange()
        }
    }
    private let store: NoteStore
    private let title = StickyTitleModel()
    private var watcher: FolderWatcher?
    /// What `watcher` watches.
    private var watchedFolder: URL?
    /// Closing or closed, its note handed back: an outside edit is the sheet's to read then, or it would become the
    /// base the sheet's next save goes over without a merge.
    var isClosed: Bool { dismissalsUnderway > 0 }
    /// `dismiss()` calls not given up: one whose text could not be saved leaves the others counted.
    private var dismissalsUnderway = 0
    private lazy var autosaver: Autosaver<ContinuousClock> = {
        let autosaver = Autosaver { [weak self] in try await self?.save() }
        autosaver.onError = { [weak self] error in self?.onError(error) }
        return autosaver
    }()

    /// Called once the window has closed and its note is saved.
    var onClosed: (StickyNoteWindow) -> Void = { _ in }
    /// The window moved, was resized or changed note: time to remember the windows again.
    var onChange: () -> Void = {}
    /// A save went well.
    var onSaved: (Note) -> Void = { _ in }
    /// A save failed.
    var onError: (any Error) -> Void = { _ in }
    /// Brings the note back into the sheet (and closes this window).
    var onOpenInSheet: (StickyNoteWindow) -> Void = { _ in }

    /// A window for `note`, not shown yet, where it stood before or (nil) at its first size.
    init(note: Note, store: NoteStore, frame: NSRect?) {
        self.note = note
        self.store = store
        panel = StickyPanel(
            contentRect: frame ?? NSRect(origin: .zero, size: Self.firstSize),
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
        panel.minSize = Self.minSize
        for button in [NSWindow.ButtonType.closeButton, .miniaturizeButton, .zoomButton] {
            panel.standardWindowButton(button)?.isHidden = true
        }
        panel.delegate = self
        panel.onDismiss = { [weak self] in self?.dismiss() }
        if frame == nil { panel.center() }
        buildContent()
        if let content = panel.contentView { tableControls = TableControls(editor: editor, container: content) }
        editor.textView.reminderMenu = ReminderClock.menuItem()

        editor.pictureFolder = store.folder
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

    // MARK: The window

    /// Brings the window up, the caret in the text.
    func show() {
        panel.orderFrontRegardless()
        panel.makeKey()
        panel.makeFirstResponder(editor.textView)
    }

    /// Saves, then closes. Text that could not be saved keeps the window open, so nothing typed goes away. Wait for
    /// the answer, whether it closed, before the note opens elsewhere or moves. `handingOver` is called with the note's
    /// place, which a rename as it saves may have changed, right before the window lets go of it.
    @discardableResult
    func dismiss(handingOver: ((URL) -> Void)? = nil) -> Task<Bool, Never> {
        dismissalsUnderway += 1  // at once: the sheet may open the note before this window has finished saving
        // Holds the window until it is done: its text must be saved and its note handed back, whoever let go of it.
        return Task {
            await Preferences.testingPause(.close)
            repeat {
                editor.endComposition()  // what an input method was composing is saved, too
                guard await flush() else {
                    dismissalsUnderway -= 1  // the window stays, with what was typed
                    return false
                }
            } while editor.textView.hasMarkedText()  // begun while it was saved
            watcher = nil
            panel.orderOut(nil)
            handingOver?(note.url)
            onClosed(self)
            return true
        }
    }

    /// Takes the fonts, colours and typing aids chosen in Settings, and whether screen sharing sees the window.
    func apply(style: EditorStyle, sharingType: NSWindow.SharingType, checksSpelling: Bool, completesShortcodes: Bool) {
        if editor.style != style { editor.style = style }
        panel.sharingType = sharingType
        editor.sharingType = sharingType
        editor.textView.isContinuousSpellCheckingEnabled = checksSpelling
        editor.completesShortcodes = completesShortcodes
    }

    /// Restyles after fonts changed, although the setting did not.
    func restyle(_ style: EditorStyle) { editor.style = style }

    /// In the strip, and as the window's title, which is not shown: VoiceOver names the window by it.
    private func showTitle(of text: String) {
        title.text = NoteNaming.title(of: text, isEncrypted: false) ?? ""  // an encrypted note has no window
        panel.title = title.text.isEmpty ? String(localized: "Untitled") : title.text
    }

    private func buildContent() {
        let backdrop = NSVisualEffectView()
        backdrop.material = Self.material
        backdrop.blendingMode = .behindWindow
        backdrop.state = .active
        backdrop.autoresizingMask = [.width, .height]
        let content = NSView(frame: panel.contentLayoutRect)
        backdrop.frame = content.bounds
        content.addSubview(backdrop)
        editor.scrollView.frame = NSRect(
            x: 0, y: 0, width: content.bounds.width, height: content.bounds.height - Self.stripHeight)
        editor.scrollView.autoresizingMask = [.width, .height]
        content.addSubview(editor.scrollView)
        let strip = NSHostingView(
            rootView: StickyStrip(
                title: title, onOpenInSheet: { [weak self] in self.map { $0.onOpenInSheet($0) } },
                onDismiss: { [weak self] in self?.dismiss() }))
        // The title bar is hidden under the strip; its safe area would push the title and the buttons down over the
        // text.
        strip.safeAreaRegions = []
        strip.frame = NSRect(
            x: 0, y: content.bounds.height - Self.stripHeight, width: content.bounds.width, height: Self.stripHeight)
        strip.autoresizingMask = [.width, .minYMargin]
        content.addSubview(strip)
        panel.contentView = content
    }

    // MARK: Saving

    /// Saves what was typed, renames the file after the title, and waits for every write still running, a pin from the
    /// gallery's turn too. Answers false only when text could not be saved.
    @discardableResult
    func flush() async -> Bool {
        guard await settle() else { return false }
        guard FileManager.default.fileExists(atPath: note.url.path) else { return true }
        var titled = note
        titled.body = editor.text
        do {
            _ = try await store.renameToMatchTitle(titled, untitledPrefix: String(localized: "Untitled"))
        } catch {
            Log.storage.error("Could not rename the note: \(error.localizedDescription, privacy: .private)")
            return await settle()  // the file keeps its old name; the text is saved
        }
        // Only the place is taken: a pin or a colour may have come while the file was renamed (`change`), and a note
        // the store answered with since names the new place already.
        await followFile()
        return await settle()  // typed while the file was renamed
    }

    /// Takes the place the store knows the note's file to be at, also after a move outside Leaf.
    func followFile() async {
        let open = note
        let moved = await store.current(open)
        if note == open { note = moved }
    }

    /// Everything typed is saved, and no save is running.
    var isSaved: Bool { autosaver.isIdle }

    /// Saves what was typed until nothing is left to save. False when it could not be saved.
    private func settle() async -> Bool {
        do { try await autosaver.flush() } catch { return false }  // reported through onError; the journal keeps it
        return true
    }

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

    private func save() async throws {
        var sent = note
        sent.body = editor.text
        sent.renewSelfDelete()
        let saved = try await store.save(sent)
        onSaved(saved)
        guard saved.id == note.id else { return }
        note = saved
        if saved.body != sent.body { await showMerged(saved, sent: sent) }
    }

    /// A save merged in an edit made elsewhere: show it, keeping whatever was typed while the save ran.
    private func showMerged(_ saved: Note, sent: Note) async {
        await editor.showMerged(saved, sent: sent, in: store, autosaver: autosaver)
    }

    // MARK: Changes made elsewhere

    /// Watches the notes folder when the note is in it, so that a notebook renamed around the note is seen, too; else
    /// (in an archive elsewhere) the note's own folder.
    private func watchFolder() {
        let folder = note.url.isInside(store.folder) ? store.folder : note.url.deletingLastPathComponent()
        guard folder != watchedFolder else { return }
        watchedFolder = folder
        watcher = FolderWatcher(folder: folder) { [weak self] urls in
            Task { await self?.reloadIfChanged(urls) }
        }
    }

    /// The same rules as the sheet: never load over text not yet saved; a save in flight merges instead.
    func reloadIfChanged(_ urls: [URL]) async {
        guard !isClosed, urls.mayConcern(note.url) else { return }
        guard !editor.textView.hasMarkedText() else {
            await editor.compositionEnds()
            return await reloadIfChanged(urls)
        }
        if !autosaver.isIdle {
            await flush()
            guard autosaver.isIdle, !isClosed else { return }
        }
        let current = note
        // A file that cannot be read changes nothing here: the text in view stays, and the next save reports a read
        // that fails, or keeps a file that is not UTF-8 as a conflict copy.
        guard let reloaded = try? await store.reloadIfChanged(current), !isClosed else { return }
        // A pin or a save came while the file was read: the note is newer than `reloaded`, so the file is read again.
        guard note == current else { return await reloadIfChanged(urls) }
        guard !editor.textView.hasMarkedText() else { return await reloadIfChanged(urls) }
        if !autosaver.isIdle {  // typed while the file was read: the next save merges
            await flush()
            return
        }
        guard !reloaded.isLocked else {  // encrypted elsewhere: only the sheet opens it (ADR-0018)
            dismiss()
            return
        }
        note = reloaded
        // Else only the file's place or Leaf's keys changed. Not `==`, which takes é in either Unicode form for one.
        if !(reloaded.body as NSString).isEqual(to: editor.text) {
            let caret = TextMerge.position(
                editor.textView.selectedRange().location, from: editor.text, to: reloaded.body)
            editor.load(reloaded.body, selection: NSRange(location: caret, length: 0))
        }
        await store.acceptDiskVersion(of: reloaded)
    }
}

// MARK: NSWindowDelegate

extension StickyNoteWindow: NSWindowDelegate {
    func windowDidMove(_ notification: Notification) { onChange() }
    func windowDidEndLiveResize(_ notification: Notification) { onChange() }
}

/// The strip at the top of a note's window: its title, back to the sheet, and close. It moves the window.
private struct StickyStrip: View {
    let title: StickyTitleModel
    let onOpenInSheet: () -> Void
    let onDismiss: () -> Void

    var body: some View {
        HStack(spacing: Look.Space.s) {
            Text(verbatim: title.text)
                .font(.leafCaption)
                .foregroundStyle(Look.muted)
                .lineLimit(1)
            Spacer(minLength: Look.Space.xs)
            SoftIconButton(
                systemImage: "arrow.up.backward.and.arrow.down.forward", label: "Open in the Sheet",
                size: Look.IconButtonSize.small,
                isBordered: false, action: onOpenInSheet)
            SoftIconButton(
                systemImage: "xmark", label: "Close", size: Look.IconButtonSize.small, isBordered: false,
                action: onDismiss
            )
            .accessibilityIdentifier("closeStickyButton")
        }
        .padding(.horizontal, Look.Space.l)
        .frame(maxHeight: .infinity)
    }
}
