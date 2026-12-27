// SPDX-License-Identifier: PolyForm-Noncommercial-1.0.0
// Copyright (c) 2026 qarge

import AppKit
import Editor
import LeafCore
import MarkdownEngine
import SwiftUI
import os

/// What the gallery does to notes and notebooks: pins, labels, notebooks, archive, trash and backups.
extension SheetController {
    // MARK: Pins, labels and notebooks

    /// Pins a note, or takes its pin away.
    func togglePin(_ summary: NoteSummary) async {
        await change(summary.url, failure: String(localized: "Leaf could not pin the note")) {
            try await $0.setPinned(!summary.isPinned, for: $1)
        }
    }

    /// Changes one of Leaf's own frontmatter keys of a note (a pin, a colour label, Delete When Unused) and reloads
    /// the gallery.
    func change(_ url: URL, failure: String, _ apply: (NoteStore, Note) async throws -> Note) async {
        // A note opening into the sheet or a window was read before this change writes: changed beside it, the file
        // would take an edit made elsewhere meanwhile as the base, under the older text the opening then shows, and
        // that text's next save would go over the edit. It is changed where it shows, once it does.
        guard let store else { return }
        await waitWhileOpening(url)
        guard self.store === store else { return }  // another notes folder opened meanwhile
        do {
            if let sticky = sticky(showing: url) {
                try await sticky.change { try await apply(store, $0) }  // or its next save undoes it (audit DS-16)
            } else if let inView = note, url.isSameFile(as: inView.url) {
                // In turn with the editor's saves and the lock: a save asked for meanwhile reads the changed note
                // rather than writing the older keys over it, and the change writes what was typed.
                try await autosaver.inTurn {
                    guard var current = note, current.id == inView.id else {
                        _ = try await apply(store, try await store.open(url))  // another note came while it waited
                        return
                    }
                    if !current.isLocked { current.body = editor.text }  // a locked note keeps its sealed body
                    let changed = try await apply(store, current)
                    if current.isLocked, let shown = note, shown.id == changed.id, let key = shown.lock {
                        // Unlocked while the change was written (`unlockNote`): the changed version opens with the
                        // same key. Taking the sealed one would leave its plain text in an editor whose saves skip it.
                        let opened = try await store.unlock(changed, with: key)
                        if note == shown {
                            note = opened
                            // An edit made elsewhere that the change's save merged in: shown, as below.
                            if opened.body != shown.body { await showMerged(opened, sent: shown) }
                        } else if note?.id != changed.id || note?.lock == nil {
                            await store.forgetUnlock(of: changed)  // gone from view or locked meanwhile: so is its text
                        }  // saved meanwhile, still open: that save left the base right
                    } else if note?.id == changed.id {
                        note = changed
                        // The change saves, and a save can merge in an edit made elsewhere: show it, or the next save
                        // would write the editor's older text over it.
                        if !changed.isLocked, changed.body != current.body { await showMerged(changed, sent: current) }
                    }
                }
            } else {
                let release = holdOpening(url)  // read and written before anyone else reads it
                defer { release() }
                let opened = try await store.open(url)
                await Preferences.testingPause(.change)
                _ = try await apply(store, opened)
            }
        } catch {
            reportError(failure, error)
        }
        await reloadGallery()
    }

    /// The open note at the place the store moved its file to. Another note may have opened while the store
    /// answered: only the same note, unchanged meanwhile, takes the answer (a newer one came from the store already).
    func followFile(of open: Note, in store: NoteStore) async {
        let moved = await store.current(open)
        guard self.store === store, note == open else { return }
        note = moved
    }

    /// Moves a note into a notebook, or out of one, and says whether it did. The open note is saved first and follows
    /// its file; a note whose window will not close, or whose text could not be saved, stays where it is.
    @discardableResult
    func move(_ summary: NoteSummary, toNotebook notebook: URL?) async -> Bool {
        guard let store, let url = await closeSticky(showing: summary.url) else { return false }
        let isOpen = url.isSameFile(as: note?.url)
        if isOpen {
            guard await flush(renames: true) else { return false }
        }
        do {
            let source = isOpen ? note?.url ?? url : url
            let moved = try await store.move(source, toNotebook: notebook)
            if isOpen, self.store === store, let open = note { await followFile(of: open, in: store) }
            rememberCurrentNote()
            await reloadGallery(selecting: moved)
            return true
        } catch {
            reportError(String(localized: "Leaf could not move the note"), error)
            return false
        }
    }

    /// Makes a notebook and moves the note into it; with no note (named in the places menu), the gallery stays where
    /// it is and only its list of notebooks takes the new one.
    func createNotebook(named name: String, moving summary: NoteSummary?) async {
        guard let store else { return }
        do {
            let notebook = try await store.createNotebook(named: name, untitledPrefix: String(localized: "Untitled"))
            // Another notes folder opened meanwhile: the note and the notebook belong to the old one.
            guard self.store === store else { return }
            // A move reads the list again once the note is in; one that stops leaves that to this.
            if let summary, await move(summary, toNotebook: notebook) { return }
            await reloadGallery()
        } catch NoteStoreError.notANotebook {
            reportError(String(localized: "Leaf could not create the notebook"), SheetError.notebookNameReserved)
        } catch {
            reportError(String(localized: "Leaf could not create the notebook"), error)
        }
    }

    /// Whether `url` is a note directly inside `notebook`.
    func isNote(_ url: URL?, in notebook: URL) -> Bool {
        url?.deletingLastPathComponent().isSameFile(as: notebook) ?? false
    }

    /// Saves and closes the windows of the notebook's notes, and saves the open note if it is one of them. A note still
    /// opening is settled where it shows. False when some text could not be saved: then the notebook stays as it is.
    private func settleNotes(in notebook: URL) async -> Bool {
        await followOpenNotes()
        while true {
            if let opening = notesOpening.map({ URL(filePath: $0) }).first(where: { isNote($0, in: notebook) }) {
                await waitWhileOpening(opening)
            } else if let sticky = stickies.first(where: { isNote($0.note.url, in: notebook) }) {
                guard await closeSticky(showing: sticky.note.url) != nil else { return false }
            } else {
                break
            }
        }
        if isNote(note?.url, in: notebook) {
            guard await flush(renames: true) else { return false }
        }
        return true
    }

    /// Renames a notebook; the open note follows its file.
    func renameNotebook(_ notebook: URL, to name: String) async {
        guard let store, await settleNotes(in: notebook) else { return }
        do {
            let renamed = try await store.renameNotebook(
                notebook, to: name, untitledPrefix: String(localized: "Untitled"))
            if let icon = gallery.notebookIcons.removeValue(forKey: notebook.lastPathComponent) {
                gallery.notebookIcons[renamed.lastPathComponent] = icon  // the icon goes with the name
            }
            if self.store === store, let open = note { await followFile(of: open, in: store) }
            rememberCurrentNote()
            // The notebook in view keeps showing under its new name; any other place stays as it is.
            await reloadGallery(showing: gallery.source == .notebook(notebook) ? .notebook(renamed) : nil)
        } catch CocoaError.fileWriteFileExists {
            reportError(String(localized: "Leaf could not rename the notebook"), SheetError.notebookNameTaken)
        } catch NoteStoreError.notANotebook(let refused) where !refused.isSameFile(as: notebook) {
            reportError(String(localized: "Leaf could not rename the notebook"), SheetError.notebookNameReserved)
        } catch {
            reportError(String(localized: "Leaf could not rename the notebook"), error)
        }
    }

    /// Deletes a notebook: its notes move into All Notes, or go to the trash as its stack. There, the open note, if
    /// it is one of them, goes first, and the sheet starts a new note in its place; kept, it follows its file.
    func deleteNotebook(_ notebook: URL, keepsNotes: Bool) async {
        guard let store, await settleNotes(in: notebook) else { return }
        if !keepsNotes, isNote(note?.url, in: notebook) {
            await trashNote()
            guard !isNote(note?.url, in: notebook) else { return }
        }
        do {
            let isFolderGone = try await store.deleteNotebook(notebook, keepsNotes: keepsNotes)
            if isFolderGone { gallery.notebookIcons[notebook.lastPathComponent] = nil }
            if keepsNotes, self.store === store, let open = note {
                await followFile(of: open, in: store)
                rememberCurrentNote()
            }
            if !isFolderGone { showFolderKeptAlert(hasTrashedNotes: !keepsNotes) }
        } catch {
            reportError(String(localized: "Leaf could not delete the notebook"), error)
        }
        await reloadGallery(showing: gallery.source == .notebook(notebook) ? .notes : nil)
    }

    // MARK: Reloading

    /// A sync can bring changes in quick bursts. While one reload runs, the next ones collapse into a single
    /// reload after it, instead of a full folder scan per burst (audit CP-12).
    func reloadGalleryForOutsideChanges() async {
        guard !isGalleryReloading else {
            shouldReloadGalleryAgain = true
            return
        }
        isGalleryReloading = true
        defer { isGalleryReloading = false }
        repeat {
            shouldReloadGalleryAgain = false
            await reloadGallery()
        } while shouldReloadGalleryAgain
    }

    /// Reads the notes of the place shown, or of `source`, into the gallery. Another place is switched to only once
    /// its notes are read, so the gallery never shows one place's notes, or its "empty" card, under another's name
    /// for a moment. A read that ends after the gallery moved on is dropped; one that ends after another notes folder
    /// opened reads that folder instead, from the place the gallery holds now. One that overlapped the replay of the
    /// folder's interrupted saves reads again; one that ends before the replay shows for now, and `start` reads the
    /// gallery in view again after it.
    func reloadGallery(selecting url: URL? = nil, showing source: GalleryModel.Source? = nil) async {
        guard let store else { return }
        let isRecovered = recoveredStore === store
        var wanted = source ?? gallery.source
        // A notebook of another notes folder (a place worked out before a folder switch) is never read through this
        // store: its notes would be offered for deleting into this folder's trash. All Notes is read instead. A
        // notebook's place decides, not a path prefix: the two folders may be nested.
        if case .notebook(let notebook) = wanted, !store.holdsNotebook(notebook) { wanted = .notes }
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
        // Another notes folder opened meanwhile: the gallery, reset to its All Notes, must not stay empty.
        guard self.store === store else { return await reloadGallery() }
        gallery.notebooks = store.notebooks()
        if source != nil {
            guard ticket == sourceSwitches else { return }  // a later choice wins
        } else if gallery.source != wanted {
            return
        }
        if !isRecovered, recoveredStore === store { return await reloadGallery(selecting: url, showing: source) }
        if source != nil { gallery.source = wanted }
        gallery.stacks = stacks
        gallery.update(summaries, selecting: url)
    }

    // MARK: File's commands

    /// The note is in view, for File's commands to act on: behind the gallery or Settings it is out of sight.
    var showsNote: Bool { isSheetShown && mode == .editor }

    /// The note the arrows outlined in the gallery, while the gallery is in view.
    private var outlinedNote: NoteSummary? { isSheetShown && mode == .gallery ? gallery.outlinedNote : nil }

    /// The open note is in the archive already: archived again, it got a second day in its name.
    var isNoteArchived: Bool { store.map { isNote(note?.url, in: $0.archiveFolder) } ?? false }

    /// Whether File → Move Note to Archive has a note to act on: one not archived yet.
    var canArchiveInView: Bool {
        showsNote ? !isNoteArchived : outlinedNote != nil && gallery.source != .archive
    }

    /// Whether File → Delete Note has a note to act on.
    var canTrashInView: Bool { showsNote || outlinedNote != nil }

    /// File → Move Note to Archive (⌘E): the note in view, or the one outlined in the gallery.
    func archiveInView() async {
        guard canArchiveInView else { return NSSound.beep() }
        if let outlinedNote { await archive(outlinedNote) } else { await archiveNote() }
    }

    /// File → Delete Note: the note in view, or the one outlined in the gallery.
    func trashInView() async {
        guard canTrashInView else { return NSSound.beep() }
        if let outlinedNote { await trash(outlinedNote) } else { await trashNote() }
    }

    // MARK: Archive

    /// Moves the note in the sheet to the Archive folder and starts a new one (⌘E). A note with nothing saved yet
    /// has nothing to archive.
    func archiveNote() async {
        guard Preferences.isOn(Preferences.archiveEnabled, byDefault: Preferences.isArchiveEnabledByDefault),
            !isNoteArchived
        else { return NSSound.beep() }
        guard let store else { return }
        if note?.lock != nil { await finishSealing() }  // written whole before it goes, as at every switch
        guard await flush(renames: true), let current = note, FileManager.default.fileExists(atPath: current.url.path),
            current.isLocked || !editor.text.allSatisfy(\.isWhitespace)
        else { return NSSound.beep() }
        do {
            _ = try await store.archive(current)
            let fresh = try await store.createNote(untitledPrefix: String(localized: "Untitled"))
            // Typed meanwhile: saved into the archived note first. Another note or folder in view by now stays.
            guard await settleToSwitch(), self.store === store, note?.id == current.id else { return }
            display(fresh)
            await lockLeftNote(current, in: store)
            if mode == .gallery { await reloadGallery() } else { showMode(.editor) }
        } catch {
            reportError(String(localized: "Leaf could not archive the note"), error)
        }
    }

    /// Archives a note from the gallery; the gallery stays on screen. One gone meanwhile, as when ⌘E is pressed twice,
    /// is no failure.
    func archive(_ summary: NoteSummary) async {
        guard let store, let url = await closeSticky(showing: summary.url) else { return }
        await waitWhileOpening(url)  // it began to open elsewhere as its window closed
        guard self.store === store, sticky(showing: url) == nil else { return }
        if url.isSameFile(as: note?.url) {
            return await archiveNote()
        }
        let release = holdOpening(url)  // read and moved before anyone else reads it
        defer { release() }
        do {
            _ = try await store.archive(try await store.open(url))
        } catch {
            if FileManager.default.fileExists(atPath: url.path) {
                reportError(String(localized: "Leaf could not archive the note"), error)
            }
        }
        await reloadGallery()
    }

    /// The notes in the archive folder, for the question Settings ask before the archive is switched off.
    func archivedNotes() async -> [NoteSummary] {
        guard let store else { return [] }
        return await store.summaries(in: store.archiveFolder)
    }

    /// Every archived note back into the notes folder, before the archive is switched off.
    func moveArchivedBack() async {
        for summary in await archivedNotes() { await unarchive(summary.url) }
    }

    /// Moves a note from the archive back into the notes folder. The open note is saved first and follows its file; one
    /// whose text could not be saved stays where it is, and one gone meanwhile, chosen twice, is no failure.
    func unarchive(_ archived: URL) async {
        guard let store, let url = await closeSticky(showing: archived) else { return }
        if url.isSameFile(as: note?.url) {
            guard await flush() else { return }
        }
        do {
            // In turn with the editor's saves: one of them would put the open note back where it was.
            try await autosaver.inTurn {
                guard let open = note, url.isSameFile(as: open.url) else {
                    _ = try await store.unarchive(url, untitledPrefix: String(localized: "Untitled"))
                    return
                }
                let moved = try await store.unarchive(open, untitledPrefix: String(localized: "Untitled"))
                guard self.store === store, let current = note, current.id == moved.id else { return }
                guard current == open else { return await followFile(of: current, in: store) }
                note = moved
                // Renewing a self-deleting note saves it, and that can merge in an edit made elsewhere.
                if !moved.isLocked, moved.body != open.body { await showMerged(moved, sent: open) }
            }
            rememberCurrentNote()
        } catch {
            if FileManager.default.fileExists(atPath: url.path) {
                reportError(String(localized: "Leaf could not unarchive the note"), error)
            }
        }
        await reloadGallery()
    }

    // MARK: Trash

    /// Moves the note in the sheet to the trash and starts a new one. An unsaved empty note is simply replaced.
    func trashNote() async {
        guard let store else { return }
        if note?.lock != nil { await finishSealing() }  // written whole before it goes, as at every switch
        guard await flush(renames: true), let current = note else { return }
        do {
            if FileManager.default.fileExists(atPath: current.url.path) { _ = try await store.moveToTrash(current.url) }
            let fresh = try await store.createNote(untitledPrefix: String(localized: "Untitled"))
            // Typed meanwhile: saved first, into the trashed note (or a new file, when the note had none yet).
            // Another note or folder in view by now stays.
            guard await settleToSwitch(), self.store === store, note?.id == current.id else { return }
            display(fresh)
            await lockLeftNote(current, in: store)
            if mode == .gallery { await reloadGallery() } else { showMode(.editor) }
        } catch {
            reportError(String(localized: "Leaf could not delete the note"), error)
        }
    }

    /// Moves a note to the trash, once its window has closed; the one in view as ⌘⌫ does. One gone meanwhile, as when
    /// ⌘⌫ is pressed twice, is no failure.
    func trash(_ summary: NoteSummary) async {
        guard let store, let url = await closeSticky(showing: summary.url) else { return }
        if url.isSameFile(as: note?.url) {
            return await trashNote()
        }
        do {
            _ = try await store.moveToTrash(url)
        } catch {
            if FileManager.default.fileExists(atPath: url.path) {
                reportError(String(localized: "Leaf could not delete the note"), error)
            }
        }
        await reloadGallery()
    }

    /// Puts notes back from the trash: a stack's into their notebook (made again when it is gone) or into All Notes.
    func restoreFromTrash(_ notes: [NoteSummary], returnsToNotebook: Bool) async {
        guard let store else { return }
        do {
            for summary in notes {
                _ = try await store.restoreFromTrash(
                    summary.url, returnsToNotebook: returnsToNotebook, untitledPrefix: String(localized: "Untitled"))
            }
        } catch {
            reportError(String(localized: "Leaf could not restore the note"), error)
        }
        await reloadGallery()
    }

    /// Puts a stack's notes back into their notebook, made again when it is gone.
    func restoreStack(_ stack: TrashStack) async {
        guard let store else { return }
        do {
            _ = try await store.restoreStack(stack.url, untitledPrefix: String(localized: "Untitled"))
        } catch {
            reportError(String(localized: "Leaf could not restore the note"), error)
        }
        await reloadGallery()
    }

    /// Puts everything in the trash back: each stack into its notebook, any other note into the notes folder.
    func restoreAll() async {
        guard let store else { return }
        do {
            try await store.restoreAll(untitledPrefix: String(localized: "Untitled"))
        } catch {
            reportError(String(localized: "Leaf could not restore the note"), error)
        }
        await reloadGallery()
    }

    /// A picture goes with the last note that links to it (ADR-0015), so whatever is typed is saved first: a link
    /// written a moment ago keeps its picture.
    func deleteForever(_ notes: [NoteSummary]) async {
        guard let store else { return }
        await flushEverything(renames: false)
        do {
            for summary in notes { try await store.deleteForever(summary.url) }
        } catch {
            reportError(String(localized: "Leaf could not delete the note"), error)
        }
        await reloadGallery()
        // A note gone may have held a plain original back.
        await store.retryHeldBack(keepingThoseNamedIn: { openTexts })
    }

    /// Deletes a stack's notes for good, their pictures as `deleteForever` does.
    func deleteStack(_ stack: TrashStack) async {
        guard let store else { return }
        await flushEverything(renames: false)
        do {
            try await store.deleteStack(stack.url)
        } catch {
            reportError(String(localized: "Leaf could not delete the note"), error)
        }
        await reloadGallery()
        await store.retryHeldBack(keepingThoseNamedIn: { openTexts })
    }

    /// Deletes everything in the trash for good, the pictures as `deleteForever` does.
    func emptyTrash() async {
        guard let store else { return }
        await flushEverything(renames: false)
        do {
            try await store.emptyTrash()
        } catch {
            reportError(String(localized: "Leaf could not empty the trash"), error)
        }
        await reloadGallery()
        await store.retryHeldBack(keepingThoseNamedIn: { openTexts })
    }

    // MARK: Backups

    /// A backup of the notes as they are now, the note being written saved first (ADR-0013).
    func backUp(_ reason: Backups.Reason) async throws -> Backups.Backup {
        guard let store else { throw SheetError.noNotesFolder }
        await flush()
        await settlePictures()  // a picture just pasted is an empty file until it is written
        return try await Backups.make(
            notesFolder: store.folder, archiveFolder: store.archiveFolder, into: backups.folder, reason: reason)
    }

    /// Brings notes back from `backup` without losing anything (ADR-0013). The note being written is saved first,
    /// and a restore never starts over text that could not be saved; the notes as they are now are backed up; then
    /// the notes folder is opened again, so the note in view reads its file anew instead of one moved to the trash.
    func restoreBackup(_ backup: Backups.Backup) async throws -> Backups.RestoreReport {
        guard let store else { throw SheetError.noNotesFolder }
        let folder = backups.folder
        await flush(renames: true)
        await settlePictures()  // as in `backUp`
        guard autosaver.isIdle, self.store === store else { throw BackupError.notSavedFirst }
        try await Backups.make(
            notesFolder: store.folder, archiveFolder: store.archiveFolder, into: folder, reason: .beforeRestore,
            sparing: backup)
        // From here notes may have gone to the trash, so the folder opens anew also when the restore fails partway:
        // the store would otherwise save the note in view into its copy in the trash, where emptying it deletes it.
        defer { if self.store === store { onNotesFolderChange?(store.folder) } }
        return try await Backups.restore(backup, into: store)
    }
}
