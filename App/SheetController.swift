// SPDX-License-Identifier: PolyForm-Noncommercial-1.0.0
// Copyright (c) 2026 <OWNER>

import AppKit
import Editor
import LeafCore
import SwiftUI
import os

/// The floating sheet. It never activates the app, so it can appear over any app, including full-screen ones.
final class SheetPanel: NSPanel {
    override var canBecomeKey: Bool { true }

    override func performKeyEquivalent(with event: NSEvent) -> Bool {
        // The app stays inactive, so ⌘C, ⌘V, ⌘Z… must be routed to the main menu from here.
        super.performKeyEquivalent(with: event) || (NSApp.mainMenu?.performKeyEquivalent(with: event) ?? false)
    }
}

/// The floating sheet: one note in the live Markdown editor, or the gallery of all notes, in the same window.
final class SheetController: NSObject, NSWindowDelegate {
    private enum Mode {
        case editor
        case gallery
    }

    private let panel: SheetPanel
    private let editor = MarkdownEditor()
    private let gallery = GalleryModel()
    private lazy var galleryView = NSHostingView(rootView: GalleryView(model: gallery))
    private var mode = Mode.editor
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
        panel.titleVisibility = .hidden
        panel.titlebarAppearsTransparent = true
        panel.isMovableByWindowBackground = true
        panel.hidesOnDeactivate = false
        panel.isReleasedWhenClosed = false
        panel.minSize = NSSize(width: 280, height: 200)
        panel.center()
        panel.setFrameAutosaveName("Sheet")

        editor.textView.isEditable = false  // until a note is loaded
        editor.textView.setAccessibilityIdentifier("noteEditor")
        editor.textView.setAccessibilityLabel(String(localized: "Note"))
        editor.copyLabel = String(localized: "code-block.copy", defaultValue: "Copy")
        editor.copiedLabel = String(localized: "code-block.copied", defaultValue: "Copied")
        panel.contentView = editor.scrollView
        super.init()
        editor.onTextChange = { [weak self] in self?.autosaver.noteChanged() }
        editor.onCancel = { [weak self] in self?.hide() }  // Esc
        gallery.onOpen = { [weak self] summary in Task { await self?.open(summary) } }
        gallery.onTogglePin = { [weak self] summary in Task { await self?.togglePin(summary) } }
        gallery.onHide = { [weak self] in self?.hide() }
        panel.delegate = self
    }

    // MARK: Showing and hiding

    func toggle() {
        panel.isVisible ? hide() : show()
    }

    /// Shows the sheet with the current note.
    func show() {
        present(.editor)
    }

    /// Shows the gallery, or goes back to the note if the gallery is already showing.
    func toggleGallery() async {
        if panel.isVisible, mode == .gallery {
            present(.editor)
            return
        }
        await flush(renaming: true)
        await reloadGallery(selecting: note?.url)
        present(.gallery)
    }

    private func present(_ newMode: Mode) {
        let interval = signposter.beginInterval("ShowSheet")
        if mode != newMode {
            mode = newMode
            panel.contentView = newMode == .editor ? editor.scrollView : galleryView
        }
        panel.orderFrontRegardless()
        panel.makeKey()
        switch newMode {
        case .editor:
            panel.makeFirstResponder(editor.textView)
        case .gallery:
            panel.makeFirstResponder(galleryView)
            gallery.focusRequest += 1
        }
        signposter.endInterval("ShowSheet", interval)
    }

    /// Hides at once; saving and renaming continue in the background.
    func hide() {
        guard panel.isVisible else { return }
        editor.dismissCompletion()
        panel.orderOut(nil)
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
        editor.textView.isEditable = false
        self.store = store
        do {
            let outcomes = try await store.recoverPendingSaves()
            if outcomes.contains(where: { if case .alreadySaved = $0 { false } else { true } }) {
                showRecoveryAlert()
            }
        } catch {
            Log.app.error("Recovery failed: \(error.localizedDescription, privacy: .public)")
        }
        do {
            display(try await lastNote(in: store))
        } catch {
            Log.app.error("Could not open a note: \(error.localizedDescription, privacy: .public)")
            reportSaveError(error)
        }
        watcher = FolderWatcher(folder: store.folder) { [weak self] urls in
            Task { @MainActor in await self?.handleExternalChanges(urls) }
        }
    }

    /// Saves pending text and waits for it; optionally renames the file to match the title.
    func flush(renaming: Bool = false) async {
        do {
            try await autosaver.flush()
        } catch {
            return  // reported through onError; the recovery journal still holds the text
        }
        guard renaming, let store, var note, FileManager.default.fileExists(atPath: note.url.path) else { return }
        note.body = editor.text
        do {
            self.note = try await store.renameToMatchTitle(note, untitledPrefix: String(localized: "Untitled"))
            rememberCurrentNote()
        } catch {
            Log.app.error("Rename failed: \(error.localizedDescription, privacy: .public)")
        }
    }

    var hasUnsavedChanges: Bool { autosaver.hasUnsavedChanges }

    /// Shows the sheet with a new, empty note (⌘N, the New Note shortcut). The note left behind is deleted if it
    /// holds nothing anyone wrote; an untouched new note is simply reused.
    func newNote() async {
        guard let store, let current = note else { return }
        let untouched =
            editor.text.allSatisfy(\.isWhitespace) && !FileManager.default.fileExists(atPath: current.url.path)
        guard !untouched else { return show() }
        await flush(renaming: true)
        guard !hasUnsavedChanges else { return show() }  // saving failed: keep the text in view
        do {
            await switchTo(try await store.createNote(untitledPrefix: String(localized: "Untitled")))
        } catch {
            reportSaveError(error)
        }
    }

    /// Opens a note from the gallery.
    private func open(_ summary: NoteSummary) async {
        guard let store else { return }
        if summary.url.standardizedFileURL == note?.url.standardizedFileURL { return present(.editor) }
        await flush(renaming: true)
        guard !hasUnsavedChanges else { return present(.editor) }
        do {
            await switchTo(try await store.open(summary.url))
        } catch {
            reportOpenError(error, url: summary.url)
        }
    }

    /// Shows `next` in the editor. The note left behind is deleted if it holds nothing anyone wrote.
    private func switchTo(_ next: Note) async {
        let previous = note
        display(next)
        present(.editor)
        guard let store, let previous, previous.id != next.id else { return }
        do {
            try await store.deleteIfBlank(previous)
        } catch {
            Log.app.error("Could not delete an empty note: \(error.localizedDescription, privacy: .public)")
        }
    }

    private func togglePin(_ summary: NoteSummary) async {
        guard let store else { return }
        do {
            if summary.url.standardizedFileURL == note?.url.standardizedFileURL {
                await flush()  // the open note is saved with the editor's text, so nothing typed is overwritten
                guard var current = note, !hasUnsavedChanges else { return }
                current.body = editor.text
                note = try await store.setPinned(!summary.pinned, for: current)
            } else {
                _ = try await store.setPinned(!summary.pinned, for: try await store.open(summary.url))
            }
        } catch {
            reportSaveError(error)
        }
        await reloadGallery()
    }

    private func reloadGallery(selecting url: URL? = nil) async {
        guard let store else { return }
        gallery.update(await store.summaries(), selecting: url)
    }

    private func lastNote(in store: NoteStore) async throws -> Note {
        let defaults = Preferences.noteMemory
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

    private func display(_ note: Note) {
        self.note = note
        editor.load(note.body)
        editor.textView.isEditable = true
        rememberCurrentNote()
    }

    private func rememberCurrentNote() {
        guard let note else { return }
        Preferences.noteMemory.set(note.id.uuidString, forKey: Preferences.lastNoteID)
        Preferences.noteMemory.set(note.url.path, forKey: Preferences.lastNotePath)
    }

    private func saveCurrentText() async throws {
        guard let store, var note else { return }
        note.body = editor.text
        let saved = try await store.save(note)
        if self.note?.id == saved.id { self.note = saved }
        rememberCurrentNote()
        isShowingSaveError = false
    }

    private func handleExternalChanges(_ urls: [URL]) async {
        if mode == .gallery, panel.isVisible { await reloadGallery() }
        guard let store, let note else { return }
        let path = note.url.resolvingSymlinksInPath().path
        guard urls.contains(where: { $0.resolvingSymlinksInPath().path == path }) else { return }
        if autosaver.hasUnsavedChanges {
            await flush()  // the save keeps the external version as a conflict copy
            return
        }
        guard let reloaded = try? await store.reloadIfChanged(note), self.note?.id == reloaded.id else { return }
        if autosaver.hasUnsavedChanges {  // the user typed while we were reading
            await store.forgetDiskVersion(of: reloaded.id)
            await flush()
            return
        }
        let caret = editor.textView.selectedRange().location
        self.note = reloaded
        editor.load(reloaded.body, selection: NSRange(location: caret, length: 0))
    }

    // MARK: Alerts

    private func reportSaveError(_ error: any Error) {
        Log.app.error("Save failed: \(error.localizedDescription, privacy: .public)")
        guard !isShowingSaveError else { return }
        isShowingSaveError = true
        let alert = NSAlert()
        alert.alertStyle = .warning
        alert.messageText = String(localized: "Leaf could not save your note")
        alert.informativeText = String(
            localized:
                "Your text is kept in the recovery journal, and Leaf will keep trying to save it. \(error.localizedDescription)"
        )
        if panel.isVisible {
            alert.beginSheetModal(for: panel)
        } else {
            NSApp.activate()
            alert.runModal()
        }
    }

    private func reportOpenError(_ error: any Error, url: URL) {
        Log.app.error("Open failed: \(error.localizedDescription, privacy: .public)")
        let alert = NSAlert()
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

    private func showRecoveryAlert() {
        let alert = NSAlert()
        alert.messageText = String(localized: "Leaf recovered unsaved text")
        alert.informativeText = String(
            localized:
                "Some text had not been saved when Leaf last quit, and it has been restored. If the note had changed in the meantime, your text was saved as a separate note marked “conflict”."
        )
        NSApp.activate()
        alert.runModal()
    }

    // MARK: NSWindowDelegate

    func windowShouldClose(_ sender: NSWindow) -> Bool {
        hide()
        return false
    }
}
