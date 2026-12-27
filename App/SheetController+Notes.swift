// SPDX-License-Identifier: PolyForm-Noncommercial-1.0.0
// Copyright (c) 2026 qarge

import AppKit
import CryptoKit
import Editor
import LeafCore
import MarkdownEngine
import SwiftUI
import os

/// The note in the sheet: opening, switching, saving and merging, new notes, back and forward.
extension SheetController {
    /// How often the daily backup and the self-deleting notes are looked at while Leaf runs, in seconds.
    private static let upkeepInterval: TimeInterval = 30 * 60
    /// The most steps Back and Forward remember, a count.
    private static let historyLimit = 100
    /// The most notes whose caret is remembered, a count.
    private static let caretsKept = 200

    // MARK: Opening and saving

    /// Switches to a notes folder: finishes saving the current note, replays interrupted saves, opens the last note.
    func start(store: NoteStore) async {
        isFolderOpen = false
        if note?.lock != nil { await finishSealing() }  // the note left is written whole, as at every switch
        // Before the first await that leaves the note: a key typed while the windows save would go into it, and
        // showing the folder's last note would drop it (audit DS-11).
        editor.textView.isEditable = false
        await flush()
        // Read before the windows close, which takes them off the list: after a restore they come back.
        let windows = Preferences.store.array(forKey: Preferences.stickyNotes) as? [[String: String]] ?? []
        for sticky in stickies { _ = await sticky.dismiss().value }  // windows belong to the folder they came from
        // The note left belongs to the old store, which saved it: nothing of it is written through the new one.
        note = nil
        editor.load("")
        self.store = store
        // The gallery's place, notes, notebooks and cards belong to the folder left: it opens on All Notes of this one,
        // and no notebook of the old folder is offered to go back to.
        gallery.source = .notes
        gallery.update([])
        gallery.notebooks = store.notebooks()
        gallery.confirmation = nil
        gallery.stackChoice = nil
        gallery.notebookPicker = nil
        editor.pictureFolder = store.folder  // where the relative paths of pictures point
        do {
            let outcomes = try await store.recoverPendingSaves()
            let notRecovered = outcomes.count { if case .notRecovered = $0 { true } else { false } }
            if notRecovered > 0 {
                Log.storage.error("Could not recover \(notRecovered) entries of the recovery journal")
                reportRecoveryError()
            } else if outcomes.contains(where: { if case .alreadySaved = $0 { false } else { true } }) {
                showRecoveryAlert()
            }
        } catch {
            // The journal could not be read: its text waits for the next launch, set aside before any save.
            Log.storage.error("Could not recover unsaved text: \(error.localizedDescription, privacy: .private)")
            reportRecoveryError()
        }
        // A second folder change may have started while this one waited: the newest one wins (audit CP-13).
        guard self.store === store else { return }
        recoveredStore = store
        do {
            let last = try await lastNote(in: store)
            guard self.store === store else { return }
            // A note opened from the gallery meanwhile stays, with what was typed into it.
            if let last, note == nil { display(last) }
            await restoreStickies(windows)
        } catch {
            reportError(String(localized: "Leaf could not open the note"), error)
        }
        guard self.store === store else { return }  // another folder chosen meanwhile: Spotlight holds its notes
        spotlight.reload(from: store)
        // A gallery in view, emptied above, shows this folder's notes.
        if mode == .gallery { await reloadGallery() }
        guard self.store === store else { return }
        isFolderOpen = true
        let links = pendingLinks
        pendingLinks = []
        for link in links { await link() }
        guard self.store === store else { return }
        _ = await emptyOldTrash()  // the held-back originals are looked at below, last
        await trashSelfDeletedNotes()
        let summaries = await store.allSummaries()
        guard self.store === store else { return }
        reminders.start(with: summaries)
        watcher = FolderWatcher(folder: store.folder) { [weak self] urls in
            Task { await self?.reloadForOutsideChanges(urls) }
        }
        backups.backUpIfDue()
        if backupTimer == nil {
            let timer = Timer(timeInterval: Self.upkeepInterval, repeats: true) { [weak self] _ in
                MainActor.assumeIsolated {
                    self?.backups.backUpIfDue()
                    Task {
                        guard let self else { return }
                        if await self.emptyOldTrash(), let store = self.store {
                            await store.retryHeldBack(keepingThoseNamedIn: { self.openTexts })
                        }
                        await self.trashSelfDeletedNotes()
                    }
                }
            }
            RunLoop.main.add(timer, forMode: .common)  // also while a menu is open or an alert waits
            backupTimer = timer
        }
        // Last, as it may read every note: plain originals held back for older encrypted notes, some of them upgraded
        // or deleted since (ADR-0020).
        await store.retryHeldBack(keepingThoseNamedIn: { openTexts })
    }

    /// Deletes for good what has been in the trash longer than Settings say: as the folder opens, and with the upkeep
    /// after that, since Leaf can run for months. The open notes are saved first: a deleted note's picture stays only
    /// when a file names it.
    /// - Returns: whether a note was deleted, so a plain original held back for it may go too (ADR-0020).
    private func emptyOldTrash() async -> Bool {
        let days = Preferences.trashDaysKept
        guard days > 0, await saveOpenNotes(renames: false), let store else { return false }
        do {
            let limit = Date(timeIntervalSinceNow: -Double(days) * TimeInterval.day)
            return try await store.emptyTrash(trashedBefore: limit) > 0
        } catch {
            Log.storage.error(
                "Could not empty old notes from the trash: \(error.localizedDescription, privacy: .private)")
            return true  // some may have gone before it
        }
    }

    /// Saves the text, what is typed while a save runs too, and waits for it; optionally renames the file to match the
    /// title. Answers false only when text could not be saved: reported (`onError`), and still in the recovery journal.
    /// A key pressed meanwhile is no failure, and stops nothing that saves the note first.
    @discardableResult
    func flush(renames: Bool = false) async -> Bool {
        if renames {
            editor.endComposition()  // the note goes out of view: what was being composed is saved with it
            rememberCaret()
        }
        guard await settleEdits() else { return false }
        // A locked note's title cannot be read, and the empty editor over it has none.
        guard renames, let store, var note, !note.isLocked, FileManager.default.fileExists(atPath: note.url.path)
        else { return true }
        note.body = editor.text
        do {
            let renamed = try await store.renameToMatchTitle(note, untitledPrefix: String(localized: "Untitled"))
            // Another note may have been opened while the file was renamed; it stays the one in view. Only the place is
            // taken: `renamed` holds the keys from before, and a pin or a colour may have come since.
            if let open = self.note, open.id == renamed.id {
                await followFile(of: open, in: store)
                rememberCurrentNote()
            }
        } catch {
            Log.storage.error("Could not rename the note: \(error.localizedDescription, privacy: .private)")
        }
        return await settleToSwitch()  // typed while the file was renamed
    }

    /// New Note as the person asks for it (⌘N, its shortcut, a button): what is typed from now on goes into it.
    func startNewNote() {
        holdKeys { await $0.newNote() }
    }

    /// Today's Note as the person asks for it: what is typed from now on goes into it.
    func startTodaysNote() {
        holdKeys { await $0.openTodaysNote() }
    }

    /// Runs `work`, which puts another note in view, and keeps the keys pressed until then for that note. If it could
    /// not come, because the text before it could not be saved, they go into the note still in view.
    private func holdKeys(while work: @escaping (SheetController) async -> Void) {
        panel.holdKeys()  // now, not as the task starts: a key may come first
        // Both hold the controller on purpose: the keys kept back are always handed on.
        guard isFolderOpen else {
            panel.leavesAtOnce = true
            let hidings = self.hidings
            return pendingLinks.append { [self] in
                panel.leavesAtOnce = false
                // Sent away meanwhile, the sheet does not come back over the app in front for an empty note. What was
                // typed goes into the note, and the sheet hides again. The last request decides.
                hidesAfterKeys = self.hidings != hidings && (!isSheetShown || hidesAfterKeys)
                if !hidesAfterKeys || panel.isHoldingKeys { await work(self) }
                panel.releaseKeys { [self] in
                    if hidesAfterKeys { hide() }
                    hidesAfterKeys = false
                }
            }
        }
        if !isSheetShown { hidesAfterKeys = false }  // not for a New Note among the keys kept: the sheet is up then
        Task {
            await work(self)
            panel.releaseKeys()
        }
    }

    /// Shows the sheet with a new note, empty but for its template. The note left behind is deleted if it holds nothing
    /// anyone wrote; an untouched new note that would come out the same is simply reused. Answers whether a new note is
    /// in view.
    @discardableResult
    func newNote() async -> Bool {
        guard let store else { return false }
        let body = NoteTemplate.expand(Preferences.template(Preferences.newNoteTemplate), at: Date())
        // From a notebook in the gallery, the new note goes into that notebook.
        let notebook = mode == .gallery ? gallery.currentNotebook : nil
        guard !isUntouched(startingWith: body, in: mode == .gallery ? notebook ?? store.folder : nil) else {
            showMode(.editor)
            return true
        }
        guard await flush(renames: true), self.store === store else {  // saving failed: keep the text in view
            show()
            return false
        }
        do {
            var fresh = try await store.createNote(untitledPrefix: String(localized: "Untitled"), in: notebook)
            fresh.body = body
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

    /// Whether the note in view is a new one, with nothing typed and no file yet, that started with `body` and, when
    /// `folder` is given, would be written there: today's note, or a new one waiting in another notebook, is not.
    private func isUntouched(startingWith body: String, in folder: URL?) -> Bool {
        guard let note, !note.isLocked, editor.text == pristineText, pristineText == body,
            !FileManager.default.fileExists(atPath: note.url.path)
        else { return false }
        return folder.map { isNote(note.url, in: $0) } ?? true
    }

    /// Shows a note Leaf has just started, caret at the end. Its starting text is not saved: a file is written only
    /// once something is typed, so a note left as it came leaves nothing behind.
    @discardableResult
    private func startUntouched(_ fresh: Note, in store: NoteStore) async -> Bool {
        guard await switchTo(fresh, in: store, selection: NSRange(location: (fresh.body as NSString).length, length: 0))
        else { return false }
        pristineText = fresh.body
        return true
    }

    /// Opens a note from the gallery.
    func open(_ summary: NoteSummary) async {
        // Opening a search hit puts the caret on the first match in the note.
        await open(summary.url, selectingMatchOf: gallery.isSearching && !gallery.query.isEmpty ? gallery.query : nil)
    }

    /// Opens the note at `url`, the caret on the first match of `query` in it.
    func open(_ url: URL, selectingMatchOf query: String? = nil) async {
        await open(url, selecting: { text in query.flatMap { FindMatches.first(of: $0, in: text) } })
    }

    /// Opens a note with what `selection` finds in its text chosen.
    func open(_ url: URL, selecting selection: (String) -> NSRange?) async {
        guard let store else { return }
        await waitWhileOpening(url)
        guard self.store === store else { return }  // another notes folder opened meanwhile
        // A note is open in one place: in its own window, it is brought forward there.
        if let sticky = sticky(showing: url) { return sticky.show() }
        if url.isSameFile(as: note?.url) {
            showMode(.editor)
            if let range = selection(editor.text) { editor.select(range) }
            return
        }
        let release = holdOpening(url)
        defer { release() }
        await readIntoSheet(url, in: store, selecting: selection)
    }

    /// Reads a note into the sheet that the caller holds (`holdOpening`) and no editor shows.
    func readIntoSheet(_ url: URL, in store: NoteStore, selecting selection: (String) -> NSRange?) async {
        guard await flush(renames: true) else { return showMode(.editor) }
        do {
            let next = try await store.open(url)
            await Preferences.testingPause(.open)
            await switchTo(next, in: store, selection: selection(next.body))
        } catch {
            reportOpenError(error, url: url)
        }
    }

    /// Marks a note as opening into the sheet or a window, until it is shown or the open failed, or as read and written
    /// by the gallery where no editor shows it (a change of its keys, the archive): call what it returns then. Set
    /// before the first await, after `waitWhileOpening` and the checks of where the note shows.
    /// - One reader at a time: every other open waits (`waitWhileOpening`), then finds the note where it shows. A
    ///   second read would move the base under the editor that shows the note, and that editor's next save would go
    ///   over an edit made elsewhere; a file without an `id` would open in two editors.
    /// - Self-deleting notes stay away from it (`trashSelfDeletedNotes`): until it is shown, neither `note` nor a
    ///   window names it. A check either sees the hold or ran first, and then the open finds no file.
    func holdOpening(_ url: URL) -> () -> Void {
        let path = url.resolvingSymlinksInPath().path
        notesOpening.append(path)
        return { [weak self] in
            guard let self else { return }
            if let index = notesOpening.firstIndex(of: path) { notesOpening.remove(at: index) }
            let waiters = openingWaiters
            openingWaiters = []
            for waiter in waiters { waiter.resume() }
        }
    }

    /// Whether `url` is held (`holdOpening`).
    func isOpening(_ url: URL) -> Bool { notesOpening.contains(url.resolvingSymlinksInPath().path) }

    /// The open notes at their files' places now. One renamed or moved outside Leaf a moment ago would not be found by
    /// its place, and would open in a second editor. What changed in it meanwhile shows too: the changes yet to be
    /// reported name the old place.
    func followOpenNotes() async {
        let manager = FileManager.default
        for sticky in stickies where !manager.fileExists(atPath: sticky.note.url.path) {
            let place = sticky.note.url
            await sticky.followFile()
            if sticky.note.url != place { Task { await sticky.reloadIfChanged([sticky.note.url]) } }
        }
        guard let store, let open = note, !manager.fileExists(atPath: open.url.path) else { return }
        await followFile(of: open, in: store)
        guard let place = note?.url, note?.id == open.id, place != open.url else { return }
        Task { [weak self] in await self?.reloadForOutsideChanges([place]) }
    }

    /// Returns once `url` is no longer held (`holdOpening`), the open notes at their places (`followOpenNotes`). Never
    /// call it while holding `url` yourself: it would wait for itself.
    func waitWhileOpening(_ url: URL) async {
        await followOpenNotes()
        while isOpening(url) {
            await withCheckedContinuation { openingWaiters.append($0) }
        }
    }

    /// Shows `next`, a note of `store`, in the editor. The note left behind is deleted if it holds nothing anyone
    /// wrote. Answers false when what was typed into the note in view could not be saved first (it stays in view), when
    /// another notes folder opened meanwhile, or when another switch was asked for meanwhile: that one shows its note,
    /// also when this one, started first, would finish last. A note read from a file is held while
    /// it opens (`holdOpening`), so no window can open it meanwhile.
    @discardableResult
    func switchTo(_ next: Note, in store: NoteStore, selection: NSRange? = nil) async -> Bool {
        switchesAsked += 1
        if !next.url.isSameFile(as: historyTarget) { switchesOutsideHistory += 1 }
        let asked = switchesAsked
        if note?.lock != nil { await finishSealing() }  // the note left is written whole before it locks
        guard await settleToSwitch(), self.store === store, asked == switchesAsked else { return false }
        let previous = note
        display(next, selection: selection)
        showMode(.editor)
        guard let previous, previous.id != next.id else { return true }
        await lockLeftNote(previous, in: store)
        do {
            try await store.deleteIfBlank(previous)
        } catch {
            Log.storage.error("Could not delete an empty note: \(error.localizedDescription, privacy: .private)")
        }
        return true
    }

    /// Saves what was typed while an await ran, right before another note takes the editor: a key pressed in that
    /// gap went into the text being replaced and was lost with it (audit DS-11). So were the letters an input method
    /// was composing, which are no edit until it ends. Nothing may be awaited between this and loading the next note.
    /// False when the text could not be saved.
    func settleToSwitch() async -> Bool {
        repeat {
            editor.endComposition()
            guard await settleEdits() else { return false }
        } while editor.textView.hasMarkedText()  // begun while it was saved
        return true
    }

    /// Saves what was typed. False when it could not be saved.
    func settleEdits() async -> Bool {
        do { try await autosaver.flush() } catch { return false }  // reported through onError
        return true
    }

    /// The note shown last, or a new one; nil when another note came into view meanwhile.
    private func lastNote(in store: NoteStore) async throws -> Note? {
        let defaults = Preferences.store
        if let id = defaults.string(forKey: Preferences.lastNoteID).flatMap(UUID.init(uuidString:)) {
            // Standardize first so a stored path with ".." cannot point outside the notes folder.
            let lastURL = defaults.string(forKey: Preferences.lastNotePath).map {
                URL(filePath: $0).standardizedFileURL
            }
            if let url = lastURL, url.isInside(store.folder), !url.isInside(store.trashFolder),
                let note = try? await openHeld(url, in: store), note.id == id  // moved since: found by its id next
            {
                return note
            }
            if let url = await Self.place(ofNoteID: id, lastAt: lastURL, in: store) {
                do {
                    return try await openHeld(url, in: store)
                } catch {  // a new note starts instead; the one that would not open stays as it is
                    Log.storage.error("Could not open the last note: \(error.localizedDescription, privacy: .private)")
                }
            }
        }
        return try await store.createNote(untitledPrefix: String(localized: "Untitled"))
    }

    /// Where a note remembered from an earlier run is now: found by its id, never in the trash. A file that holds no id
    /// gets another one at every read, so it is looked for where it was.
    static func place(ofNoteID id: UUID, lastAt url: URL?, in store: NoteStore) async -> URL? {
        if let found = await store.url(forNoteID: id) { return found }
        guard let url else { return nil }
        return await store.allSummaries().first { $0.noteID == nil && $0.url.isSameFile(as: url) }?.url
    }

    /// Opens a note kept from the self-delete check while it opens (`holdOpening`). `start` shows it with no await
    /// after this returns, so the sheet names it before the check can run again. Nil, and nothing is read, once
    /// another note is in view: it may be this very one.
    private func openHeld(_ url: URL, in store: NoteStore) async throws -> Note? {
        await waitWhileOpening(url)
        guard note == nil else { return nil }
        let release = holdOpening(url)
        defer { release() }
        return try await store.open(url)
    }

    /// Shows `note` with `selection`, or with the caret where it was last left.
    func display(_ note: Note, selection: NSRange? = nil) {
        if !note.url.isSameFile(as: historyTarget) { record(note.id) }
        self.note = note
        pristineText = ""  // a note Leaf starts sets it again once it is shown
        // A locked note's sealed block never goes into the editor: its lock stands there instead (ADR-0018).
        let isLocked = note.isLocked
        editor.load(isLocked ? "" : note.body, selection: isLocked ? nil : selection ?? savedCaret(for: note.id))
        closeOutline()
        scheduleStats(after: .zero)
        editor.textView.isEditable = !isLocked
        lockModel.password = ""
        if isLocked { prepareLock(for: note) }
        showNoteContent()
        rememberCurrentNote()
        reloadSuggestionSources()
    }

    /// The autosave: writes the editor's text to the note's file. A locked note is left alone.
    func saveCurrentText() async throws {
        guard let store, var note, !note.isLocked else { return }
        let sent = editor.text
        note.body = sent
        note.renewSelfDelete()
        await Preferences.testingPause(.save)
        let saved = try await store.save(note)
        if self.note?.id == saved.id {
            self.note = saved
            if saved.body != sent { await showMerged(saved, sent: note) }
        }
        rememberCurrentNote()
        notesNotSaved.remove(saved.id)
    }

    /// The save merged in a change made outside Leaf: show it, keeping whatever was typed while the save ran.
    func showMerged(_ saved: Note, sent: Note) async {
        await editor.showMerged(saved, sent: sent, in: store, autosaver: autosaver)
    }

    private func reloadForOutsideChanges(_ urls: [URL]) async {
        if let store {
            spotlight.reload(from: store)
            reminders.reload(from: store)
        }
        if mode == .gallery, isSheetShown { await reloadGalleryForOutsideChanges() }
        guard let store, let note else { return }
        guard urls.mayConcern(note.url) else { return }
        guard !editor.textView.hasMarkedText() else {  // loading the file would end what is being composed
            await editor.compositionEnds()
            return await reloadForOutsideChanges(urls)
        }
        // A save that is pending or still running merges the outside change itself, or keeps it as a conflict
        // copy. Loading the file into the editor meanwhile would lose what that save has not written yet, so wait
        // for it first. If nothing was typed since, the change may have landed after that save wrote: go on and
        // load it, measured against the base the save left (review RV-2).
        if !autosaver.isIdle {
            await flush()
            guard autosaver.isIdle else { return }  // typed meanwhile: the next save merges instead
        }
        await Preferences.testingPause(.reload)
        guard let current = self.note, current.id == note.id else { return }
        let reloaded: Note?
        do {
            reloaded = try await store.reloadIfChanged(current)
        } catch {
            Log.storage.error(
                "Could not read the note changed outside Leaf: \(error.localizedDescription, privacy: .private)")
            return
        }
        guard let reloaded else { return }
        // A pin, the lock or a save came while the file was read: what is in view is newer, so the file is read again.
        guard self.note == current else { return await reloadForOutsideChanges(urls) }
        guard !editor.textView.hasMarkedText() else { return await reloadForOutsideChanges(urls) }
        if !autosaver.isIdle {  // the user typed while we were reading: merge on save instead
            await flush()
            return
        }
        // Sealed, here or on another Mac: its lock shows, never the block. No longer sealed: the lock goes.
        if reloaded.isLocked || current.isLocked {
            display(reloaded)
            await store.acceptDiskVersion(of: reloaded)
            return
        }
        self.note = reloaded
        // Else only the file's place or Leaf's keys changed. Not `==`, which takes é in either Unicode form for one.
        if !(reloaded.body as NSString).isEqual(to: editor.text) {
            let caret = TextMerge.position(
                editor.textView.selectedRange().location, from: editor.text, to: reloaded.body)
            editor.load(reloaded.body, selection: NSRange(location: caret, length: 0))
        }
        rememberCurrentNote()  // renamed or moved in Finder, it is found there at the next launch
        await store.acceptDiskVersion(of: reloaded)
    }

    // MARK: New notes

    /// A new note holding the text selected in another app (the New Leaf Note service). Only the text is taken, the
    /// type the service declares: any program can call a service with a pasteboard of its own making, and a file
    /// named there must never be read and copied into the notes on its word. A pasteboard lent by a service is only
    /// valid during the call, so the text is copied at once.
    func captureNewNote(from pasteboard: NSPasteboard) {
        guard let text = pasteboard.string(forType: .string), !text.isEmpty else { return NSSound.beep() }
        Task { [weak self] in await self?.captureNewNote(copy: Self.pasteboard(holding: text)) }
    }

    /// Takes `copy` over and releases it. Before the notes folder is open it waits, as links do.
    func captureNewNote(copy: NSPasteboard) async {
        guard isFolderOpen else {
            return pendingLinks.append { [weak self] in await self?.captureNewNote(copy: copy) }
        }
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
        if note != nil, NoteNaming.title(of: editor.text, isEncrypted: note?.isEncrypted == true) == title {
            return showMode(.editor)
        }
        guard await flush(renames: true), self.store === store else { return show() }
        do {
            var fresh = try await store.createNote(untitledPrefix: String(localized: "Untitled"))
            fresh.body = NoteTemplate.dailyNote(template: Preferences.template(Preferences.dailyNoteTemplate), at: now)
            guard await startUntouched(fresh, in: store) else { return show() }
        } catch {
            reportError(String(localized: "Leaf could not create the note"), error)
        }
    }

    // MARK: Back and forward

    private func record(_ id: UUID) {
        guard history.indices.contains(historyIndex) ? history[historyIndex] != id : true else { return }
        history.removeSubrange(min(historyIndex + 1, history.count)...)
        history.append(id)
        if history.count > Self.historyLimit { history.removeFirst(history.count - Self.historyLimit) }
        historyIndex = history.count - 1
    }

    /// There is a note opened before this one (⌘[).
    var canGoBack: Bool { historyIndex > 0 }

    /// There is a note opened after this one (⌘]).
    var canGoForward: Bool { historyIndex < history.count - 1 }

    /// ⌘[ and ⌘]: the note opened before or after this one. Notes gone since (deleted, never saved) are skipped, and so
    /// are those in their own windows: brought forward there, one would leave the next press at the same step. Quick
    /// presses go one after another, each from the note the one before it opened (CV-7.7); one whose turn comes after
    /// another note was opened does nothing.
    func goInHistory(by step: Int) {
        let previous = historyWalk
        let switches = switchesOutsideHistory
        historyWalk = Task { [weak self] in
            await previous?.value
            await self?.walkHistory(by: step, unlessSwitchedSince: switches)
        }
    }

    private func walkHistory(by step: Int, unlessSwitchedSince switches: Int) async {
        guard let store, switches == switchesOutsideHistory else { return }
        var index = historyIndex + step
        while history.indices.contains(index) {
            let id = history[index]
            let url = await store.url(forNoteID: id)
            // Another note opened meanwhile is where the person is now.
            guard self.store === store, switches == switchesOutsideHistory, history.indices.contains(index),
                history[index] == id
            else { return }
            if let url, sticky(showing: url) != nil {
                index += step
                continue
            }
            if let url {
                historyTarget = url
                defer { historyTarget = nil }
                await open(url)
                if let note, note.url.isSameFile(as: url), history.indices.contains(index) {
                    history[index] = note.id
                    historyIndex = index
                }
                return
            }
            history.remove(at: index)
            if index < historyIndex { historyIndex -= 1 }
            if step > 0 { continue }
            index -= 1
        }
        NSSound.beep()
    }

    // MARK: Carets and suggestions

    /// The note titles and tags offered while typing `[[` or `#`, gathered from the notes on disk.
    private func reloadSuggestionSources() {
        guard let store else { return }
        suggestionScan?.cancel()  // switching notes quickly must not stack scans, nor let an older one win
        suggestionScan = Task { [weak self] in
            let notes = await store.allSummaries()
            guard !Task.isCancelled else { return }
            let sources = await Self.suggestionSources(in: notes)
            guard !Task.isCancelled else { return }
            self?.editor.noteTitles = sources.titles
            self?.editor.knownTags = sources.tags
        }
    }

    /// Every note's title and tags, read off the main thread: parsing all the notes takes a while.
    @concurrent nonisolated private static func suggestionSources(
        in notes: [NoteSummary]
    ) async -> (titles: [String], tags: [String]) {
        (titles: notes.map(\.title), tags: notes.flatMap { MarkdownDocument($0.body).tags })
    }

    /// Remembers where the caret is in the current note, so reopening the note continues there.
    func rememberCaret() {
        guard let note, !note.isLocked, mode == .editor || !isSheetShown else { return }
        let id = note.id.uuidString
        var positions = Preferences.store.array(forKey: Preferences.caretPositions) as? [[String: Any]] ?? []
        positions.removeAll { $0["id"] as? String == id }
        positions.insert(["id": id, "location": editor.textView.selectedRange().location], at: 0)
        Preferences.store.set(Array(positions.prefix(Self.caretsKept)), forKey: Preferences.caretPositions)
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
    func rememberCurrentNote() {
        guard let note else { return }
        let store = Preferences.store
        if store.string(forKey: Preferences.lastNoteID) != note.id.uuidString {
            store.set(note.id.uuidString, forKey: Preferences.lastNoteID)
        }
        if store.string(forKey: Preferences.lastNotePath) != note.url.path {
            store.set(note.url.path, forKey: Preferences.lastNotePath)
        }
    }

    // MARK: Pictures

    /// The editors' `onStorePicture`: the pasted or dropped picture's link, or nil, which leaves the paste to the text
    /// view, when there is no notes folder or its place could not be claimed; that failure is reported.
    func storePicture(
        _ picture: PastedPicture, preferredName: String, fileExtension: String, into editor: MarkdownEditor? = nil
    ) -> String? {
        do {
            return try claimPicture(
                picture, preferredName: preferredName, fileExtension: fileExtension, into: editor ?? self.editor)
        } catch {
            reportError(String(localized: "Leaf could not add the picture"), error)
            return nil
        }
    }

    /// A picture's name in the notes folder's `attachments` is claimed at once and written into the note as a
    /// relative link, so the note and its pictures travel together; nil without a notes folder. Reading, converting
    /// and writing the picture happen off the main thread, so a large one never stalls typing (audit CP-10). In an
    /// encrypted note it is sealed under a random name with a key of its own, which goes into the link: its plain
    /// bytes never reach the disk (ADR-0020).
    private func claimPicture(
        _ picture: PastedPicture, preferredName: String, fileExtension: String, into editor: MarkdownEditor
    ) throws -> String? {
        guard let store else { return nil }
        let key = editor.holdsEncryptedNote ? SealedPicture.newKey() : nil
        let untitled = String(localized: "Image")
        let reserved =
            try key == nil
            ? Attachments.reserve(
                preferredName: preferredName, untitledPrefix: untitled, fileExtension: fileExtension, in: store.folder)
            : Attachments.reserveSealed(in: store.folder)
        let link = key.map { SealedPicture.link(to: reserved.relativePath, key: $0) } ?? reserved.relativePath
        // Written whatever comes after: macOS does not end Leaf meanwhile, and quitting waits (`flushEverything`).
        ProcessInfo.processInfo.disableSuddenTermination()
        pictureWrites[reserved.url] = Task { [weak self] in  // whatever becomes of the controller: the write is static
            defer {
                ProcessInfo.processInfo.enableSuddenTermination()
                self?.pictureWrites[reserved.url] = nil
            }
            do {
                try await Self.write(
                    picture, to: reserved.url, sealedWith: key, preferredName: preferredName, untitledPrefix: untitled,
                    fileExtension: fileExtension)
                editor.pictureSaved(at: link)
            } catch {
                try? FileManager.default.removeItem(at: reserved.url)  // Leaf's own claim, never a plain fallback
                self?.reportError(String(localized: "Leaf could not add the picture"), error)
            }
        }
        return link
    }

    /// Waits until every picture pasted so far is written.
    func settlePictures() async {
        for write in Array(pictureWrites.values) { await write.value }
    }

    @concurrent nonisolated private static func write(
        _ picture: PastedPicture, to url: URL, sealedWith key: SymmetricKey?, preferredName: String,
        untitledPrefix: String, fileExtension: String
    ) async throws {
        let bytes = try picture.data()
        guard let key else { return try Attachments.write(bytes, to: url) }
        try Attachments.writeSealed(
            bytes, preferredName: preferredName, untitledPrefix: untitledPrefix, fileExtension: fileExtension,
            with: key,
            to: url)
    }
}
