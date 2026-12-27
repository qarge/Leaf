// SPDX-License-Identifier: PolyForm-Noncommercial-1.0.0
// Copyright (c) 2026 qarge

import AppKit
import Editor
import LeafCore
import MarkdownEngine
import SwiftUI
import os

/// Notes in their own windows beside the sheet.
extension SheetController {
    /// How long quitting waits for a new note that keys are kept for, and how often it looks.
    private static let heldKeysPatience = Duration.seconds(5)
    private static let heldKeysPause = Duration.milliseconds(50)

    /// The window that shows the note at `url`, if one does.
    func sticky(showing url: URL) -> StickyNoteWindow? {
        stickies.first { $0.note.url.isSameFile(as: url) }
    }

    /// Saves and closes the window of a note before the gallery moves it, and answers where the note is then: as the
    /// window closes, the file is renamed after a title typed in it. Nil when its text could not be saved: then the
    /// note stays where it is.
    func closeSticky(showing url: URL) async -> URL? {
        await waitWhileOpening(url)  // a note still opening is moved from where it shows
        guard let sticky = sticky(showing: url) else { return url }
        return await sticky.dismiss().value ? sticky.note.url : nil
    }

    /// File → Open as Sticky Note: the note in the sheet moves to a window, and the sheet starts a new
    /// one. A note with nothing in it stays: a new note would delete its empty file from under the window. So does one
    /// just started, which has no file yet.
    func openCurrentNoteInWindow() async {
        // An encrypted note stays in the sheet, which locks it as it hides (ADR-0018).
        guard let current = note, !current.isEncrypted, !editor.text.allSatisfy(\.isWhitespace) else {
            return NSSound.beep()
        }
        // A failed save skipped the rename: a later save would rename the file after its place is taken below. The
        // failure is reported; the text stays in view.
        guard await flush(renames: true) else { return }
        await Preferences.testingPause(.settle)
        // It waits for a pin from the gallery, too, that started while the file was renamed.
        guard await settleToSwitch(), let store, note?.id == current.id else { return }
        let url = await store.current(note ?? current).url
        guard FileManager.default.fileExists(atPath: url.path) else { return NSSound.beep() }
        guard !isOpening(url) else { return }  // chosen twice: the first one moves it
        let release = holdOpening(url)  // between the sheet and the window, neither names it
        defer { release() }
        guard await newNote() else { return }
        await openInWindow(url, frame: nil)
    }

    /// The gallery's Open as Sticky Note. The note in the sheet leaves it first, as with the menu command.
    func openInWindow(_ summary: NoteSummary) async {
        let store = store
        await waitWhileOpening(summary.url)  // one reader at a time (`holdOpening`): then it is found where it shows
        guard self.store === store else { return }  // another notes folder opened meanwhile
        if let sticky = sticky(showing: summary.url) { return sticky.show() }
        if summary.url.isSameFile(as: note?.url) {
            let isFromGallery = mode == .gallery
            await openCurrentNoteInWindow()
            if isFromGallery { await toggleGallery() }
            return
        }
        await openInWindow(summary.url, frame: nil)
    }

    /// Reads a note into a new window. The caller waited while it opened elsewhere and found it shown nowhere, or holds
    /// it.
    func openInWindow(_ url: URL, frame: NSRect?) async {
        guard let store else { return }
        let release = holdOpening(url)
        defer { release() }
        do {
            await Preferences.testingPause(.windowRead)
            let opened = try await store.open(url)
            guard self.store === store, note?.id != opened.id, !opened.isEncrypted,
                !url.isSameFile(as: note?.url),  // a file with no id
                sticky(showing: url) == nil, !stickies.contains(where: { $0.note.id == opened.id })
            else { return }
            let sticky = StickyNoteWindow(note: opened, store: store, frame: frame)
            sticky.onClosed = { [weak self] closed in
                self?.stickies.removeAll { $0 === closed }
                self?.rememberStickies()
            }
            sticky.onChange = { [weak self] in self?.rememberStickies() }
            sticky.onSaved = { [weak self] saved in self?.notesNotSaved.remove(saved.id) }
            sticky.onError = { [weak self, weak sticky] error in self?.reportSaveError(error, of: sticky?.note.id) }
            sticky.onOpenInSheet = { [weak self] sticky in Task { await self?.moveToSheet(sticky) } }
            sticky.editor.onOpenLink = { [weak self] action in self?.follow(action) }
            sticky.editor.onOpenTag = { [weak self] name in Task { await self?.searchGallery(for: "#" + name) } }
            sticky.editor.onStorePicture = { [weak self, weak sticky] picture, name, fileExtension in
                guard let sticky else { return nil }
                return self?.storePicture(
                    picture, preferredName: name, fileExtension: fileExtension, into: sticky.editor)
            }
            stickies.append(sticky)
            applyAppearance(to: sticky)
            sticky.show()
            rememberStickies()
        } catch {
            reportOpenError(error, url: url)
        }
    }

    /// Gives a note's window the fonts, colours and typing aids chosen in Settings.
    func applyAppearance(to sticky: StickyNoteWindow) {
        sticky.apply(
            style: Preferences.editorStyle, sharingType: panel.sharingType,
            checksSpelling: Preferences.isOn(Preferences.spellChecking, byDefault: Preferences.checksSpellingByDefault),
            completesShortcodes: Preferences.isOn(
                Preferences.emojiShortcodes, byDefault: Preferences.completesEmojiShortcodesByDefault))
    }

    /// The windows open at the last quit, or as the notes folder opened anew (`rememberStickies`), each on its note,
    /// where it was; a note gone since is skipped.
    func restoreStickies(_ entries: [[String: String]]) async {
        guard let store else { return }
        for entry in entries {
            guard let id = entry["id"].flatMap(UUID.init(uuidString:)), note?.id != id,
                let url = await Self.place(ofNoteID: id, lastAt: entry["path"].map { URL(filePath: $0) }, in: store)
            else { continue }
            await waitWhileOpening(url)
            guard self.store === store, sticky(showing: url) == nil,
                !url.isSameFile(as: note?.url)
            else { continue }
            let frame = entry["frame"].map(NSRectFromString)
            let isVisible =
                frame.map { frame in NSScreen.screens.contains { $0.visibleFrame.intersects(frame) } } ?? false
            await openInWindow(url, frame: isVisible ? frame : nil)
        }
        rememberStickies()
    }

    /// Saves everything typed, in the sheet and in every window, and waits for the pictures pasted: for quitting and
    /// for sleep. What comes while the others are saved is saved too. Answers false when some of the text could not be
    /// saved; a picture that could not says so itself.
    @discardableResult
    func flushEverything(renames: Bool) async -> Bool {
        repeat {
            await settlePictures()
            guard await saveOpenNotes(renames: renames) else { return false }
        } while !(autosaver.isIdle && stickies.allSatisfy(\.isSaved) && pictureWrites.isEmpty)
        return true
    }

    /// Before Leaf quits: the keys kept for a new note go into it (`holdKeys`), then everything is saved. Answers false
    /// when some text could not be saved, or is still kept: a notes folder that never opens, on a disk that does not
    /// answer, must not keep Leaf from quitting, so the person is asked.
    func saveBeforeQuitting() async -> Bool {
        // Twice: when the first save had to wait for a slow disk, the new note comes only after it.
        for _ in 1...2 {
            await finishTyping()
            guard await flushEverything(renames: true) else { return false }
            if !panel.isHoldingKeys { return true }
        }
        return false
    }

    /// Waits until the keys kept for a new note went into it, for so long.
    private func finishTyping() async {
        let limit = ContinuousClock.now + Self.heldKeysPatience
        // Cut short, the pause only looks sooner.
        while panel.isHoldingKeys, .now < limit { try? await Task.sleep(for: Self.heldKeysPause) }
    }

    /// Saves the note in the sheet and those in windows. Answers false when some of the text could not be saved.
    func saveOpenNotes(renames: Bool) async -> Bool {
        var isSaved = await flush(renames: renames)
        for sticky in stickies {
            if renames { sticky.editor.endComposition() }  // before Leaf quits
            if await !sticky.flush() { isSaved = false }
        }
        return isSaved
    }

    /// The window's Open in the Sheet: the window closes, saved, and the sheet shows the note. Only once it closed: a
    /// key typed there meanwhile whose save failed keeps it open, and the note is open in one place only.
    private func moveToSheet(_ sticky: StickyNoteWindow) async {
        // Pressed again as the window closes, it would read the note into the sheet a second time.
        guard !sticky.isClosed, let store else { return }
        // Held from the window to the sheet: once the window has closed, neither names the note. A rename as the
        // window saves moves the hold to the new place before the window lets go.
        var release = holdOpening(sticky.note.url)
        defer { release() }
        let hasClosed = await sticky.dismiss(handingOver: { [weak self] url in
            guard let self else { return }
            release()
            release = holdOpening(url)
        }).value
        guard hasClosed, self.store === store else { return }  // `onClosed` took it out of `stickies`
        await readIntoSheet(sticky.note.url, in: store, selecting: { _ in nil })
    }

    /// Which notes are in windows, and where, so they come back at the next launch.
    private func rememberStickies() {
        let entries = stickies.map {
            ["id": $0.note.id.uuidString, "path": $0.note.url.path, "frame": NSStringFromRect($0.panel.frame)]
        }
        Preferences.store.set(entries, forKey: Preferences.stickyNotes)
    }
}
