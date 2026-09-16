// SPDX-License-Identifier: PolyForm-Noncommercial-1.0.0
// Copyright (c) 2026 <OWNER>

import AppKit
import LeafCore
import os

/// The floating sheet. It never activates the app, so it can appear over any app, including full-screen ones.
final class SheetPanel: NSPanel {
    override var canBecomeKey: Bool { true }

    override func performKeyEquivalent(with event: NSEvent) -> Bool {
        // The app stays inactive, so ⌘C, ⌘V, ⌘Z… must be routed to the main menu from here.
        super.performKeyEquivalent(with: event) || (NSApp.mainMenu?.performKeyEquivalent(with: event) ?? false)
    }
}

/// Shows one note in the sheet and keeps it saved. Stage 1 edits plain text; the live Markdown editor comes in Stage 2.
final class SheetController: NSObject, NSTextViewDelegate, NSWindowDelegate {
    private let panel: SheetPanel
    private let textView: NSTextView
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

        let scrollView = NSTextView.scrollableTextView()
        textView = scrollView.documentView as! NSTextView
        textView.isRichText = false
        textView.allowsUndo = true
        textView.isEditable = false  // until a note is loaded
        textView.font = .systemFont(ofSize: 15)
        textView.textContainerInset = NSSize(width: 16, height: 28)
        textView.isAutomaticQuoteSubstitutionEnabled = false  // Markdown needs straight quotes and dashes
        textView.isAutomaticDashSubstitutionEnabled = false
        textView.setAccessibilityIdentifier("noteEditor")
        textView.setAccessibilityLabel(String(localized: "Note"))
        panel.contentView = scrollView
        super.init()
        textView.delegate = self
        panel.delegate = self
    }

    // MARK: Showing and hiding

    func toggle() {
        panel.isVisible ? hide() : show()
    }

    func show() {
        let interval = signposter.beginInterval("ShowSheet")
        panel.orderFrontRegardless()
        panel.makeKey()
        panel.makeFirstResponder(textView)
        signposter.endInterval("ShowSheet", interval)
    }

    /// Hides at once; saving and renaming continue in the background.
    func hide() {
        guard panel.isVisible else { return }
        panel.orderOut(nil)
        Task { await flush(renaming: true) }
    }

    // MARK: Notes and saving

    /// Switches to a notes folder: finishes saving the current note, replays interrupted saves, opens the last note.
    func start(store: NoteStore) async {
        await flush()
        textView.isEditable = false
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
        note.body = textView.string
        do {
            self.note = try await store.renameToMatchTitle(note, untitledPrefix: String(localized: "Untitled"))
            rememberCurrentNote()
        } catch {
            Log.app.error("Rename failed: \(error.localizedDescription, privacy: .public)")
        }
    }

    var hasUnsavedChanges: Bool { autosaver.hasUnsavedChanges }

    private func lastNote(in store: NoteStore) async throws -> Note {
        let defaults = UserDefaults.standard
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
        textView.string = note.body
        textView.undoManager?.removeAllActions()
        textView.isEditable = true
        rememberCurrentNote()
    }

    private func rememberCurrentNote() {
        guard let note else { return }
        UserDefaults.standard.set(note.id.uuidString, forKey: Preferences.lastNoteID)
        UserDefaults.standard.set(note.url.path, forKey: Preferences.lastNotePath)
    }

    private func saveCurrentText() async throws {
        guard let store, var note else { return }
        note.body = textView.string
        let saved = try await store.save(note)
        if self.note?.id == saved.id { self.note = saved }
        rememberCurrentNote()
        isShowingSaveError = false
    }

    private func handleExternalChanges(_ urls: [URL]) async {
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
        let caret = textView.selectedRange().location
        self.note = reloaded
        textView.string = reloaded.body
        textView.setSelectedRange(NSRange(location: min(caret, (reloaded.body as NSString).length), length: 0))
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

    // MARK: NSTextViewDelegate, NSWindowDelegate

    func textDidChange(_ notification: Notification) {
        autosaver.noteChanged()
    }

    func textView(_ textView: NSTextView, doCommandBy commandSelector: Selector) -> Bool {
        guard commandSelector == #selector(NSResponder.cancelOperation(_:)) else { return false }
        hide()  // Esc
        return true
    }

    func windowShouldClose(_ sender: NSWindow) -> Bool {
        hide()
        return false
    }
}
