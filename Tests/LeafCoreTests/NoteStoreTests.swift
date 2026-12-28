// SPDX-License-Identifier: PolyForm-Noncommercial-1.0.0
// Copyright (c) 2026 qarge

import CryptoKit
import Foundation
import Testing
import os

@testable import LeafCore

@Suite struct NoteStoreTests {
    let folder: TemporaryFolder
    let store: NoteStore

    init() throws {
        folder = try TemporaryFolder()
        store = NoteStore(folder: folder.notes, recoveryFolder: folder.recovery)
    }

    // MARK: Files and journal entries that cannot be read (audit DS-2)

    /// A store whose reads of note files fail while `failing` is set.
    private func storeWithFlakyReads() -> (store: NoteStore, failing: OSAllocatedUnfairLock<Bool>) {
        let (read, failing) = flakyReader()
        return (NoteStore(folder: folder.notes, recoveryFolder: folder.recovery, readFile: read), failing)
    }

    @Test func aFileThatCannotBeReadIsNeverWrittenOver() async throws {
        let (store, failing) = storeWithFlakyReads()
        var note = try await store.savedNote("mine")
        try Data("theirs".utf8).write(to: note.url)  // a newer version from another Mac…
        failing.withLock { $0 = true }  // …that cannot be read right now

        note.body = "mine, edited"
        await #expect(throws: CocoaError(.fileReadUnknown)) { try await store.save(note) }
        #expect(try readString(note.url) == "theirs", "the version we never saw is kept")
        let journal = try Data(contentsOf: await store.journalURL(for: note.id))
        #expect(String(decoding: journal, as: UTF8.self).contains("mine, edited"), "and our text is in the journal")

        failing.withLock { $0 = false }
        note = try await store.save(note)  // once it reads again, the usual conflict handling runs
        #expect(try folder.markdownFiles().count == 2, "the other version is kept as a conflict copy")
    }

    @Test func recoveryDoesNotWriteOverAFileItCannotRead() async throws {
        let (store, failing) = storeWithFlakyReads()
        let note = try await store.savedNote("saved")
        try await store.writeJournal(.init(id: note.id, url: note.url, text: "journaled", base: nil))
        try Data("theirs".utf8).write(to: note.url)
        failing.withLock { $0 = true }

        let outcomes = try await store.recoverPendingSaves()
        #expect(outcomes.count == 1)
        guard case .notRecovered = outcomes.first else {
            Issue.record("\(outcomes)")
            return
        }
        #expect(try readString(note.url) == "theirs")
        #expect(try journaledTexts().contains { $0.contains("journaled") }, "the entry waits for the next launch")
    }

    /// One entry that cannot be recovered must not stop the others, nor be written over later (audit DS-3).
    @Test func aFailedRecoveryEntryIsKeptAndTheOthersStillRecover() async throws {
        let (store, failing) = storeWithFlakyReads()
        var stuck = try await store.savedNote("first")
        let other = folder.notes.appending(path: "Other.md")
        try await store.writeJournal(.init(id: stuck.id, url: stuck.url, text: "journaled", base: nil))
        try await store.writeJournal(.init(id: UUID(), url: other, text: "other text", base: nil))
        try Data("theirs".utf8).write(to: stuck.url)
        failing.withLock { $0 = true }  // the stuck note's file cannot be read; Other.md does not exist yet

        let outcomes = try await store.recoverPendingSaves()
        #expect(outcomes.contains(.restored(other)), "the other entry is recovered")
        #expect(try readString(other) == "other text")

        stuck.body = "typed after launch"
        await #expect(throws: CocoaError(.fileReadUnknown)) { try await store.save(stuck) }  // journals the new text
        let texts = try journaledTexts()
        #expect(texts.contains { $0.contains("journaled") }, "the unrecovered text is not written over")
        #expect(texts.contains { $0.contains("typed after launch") })
    }

    /// An entry that could not be recovered, nor parked under its own name, is still not written over by the note's
    /// next save.
    @Test func anEntryThatCouldNotBeParkedIsNotWrittenOver() async throws {
        let (store, failing) = storeWithFlakyReads()
        var note = try await store.savedNote("saved")
        try await store.writeJournal(.init(id: note.id, url: note.url, text: "journaled", base: nil))
        failing.withLock { $0 = true }  // the note's file cannot be read…
        let recovery = folder.recovery.path
        // …nor the entry moved
        try FileManager.default.setAttributes([.posixPermissions: 0o555], ofItemAtPath: recovery)
        let outcomes = try await store.recoverPendingSaves()
        try FileManager.default.setAttributes([.posixPermissions: 0o755], ofItemAtPath: recovery)
        guard case .notRecovered = outcomes.first else {
            Issue.record("\(outcomes)")
            return
        }

        failing.withLock { $0 = false }
        note.body = "typed after launch"
        _ = try await store.save(note)
        #expect(try journaledTexts().contains { $0.contains("journaled") }, "the entry waits for the next launch")
    }

    /// A journal folder that cannot be listed at launch is not taken for an empty one: the recovery says it could not
    /// run, and the note's next save sets the old entry aside instead of writing over it.
    @Test func anEntryInAJournalThatCannotBeListedIsNotWrittenOver() async throws {
        let note = try await store.savedNote("saved")
        try await store.writeJournal(.init(id: note.id, url: note.url, text: "journaled", base: nil))

        let relaunched = NoteStore(folder: folder.notes, recoveryFolder: folder.recovery)
        let recovery = folder.recovery.path
        try FileManager.default.setAttributes([.posixPermissions: 0o333], ofItemAtPath: recovery)  // not listable
        defer { restorePermissions(of: recovery) }
        await #expect(throws: (any Error).self) { try await relaunched.recoverPendingSaves() }
        try FileManager.default.setAttributes([.posixPermissions: 0o755], ofItemAtPath: recovery)

        var reopened = try await relaunched.open(note.url)
        reopened.body = "typed after launch"
        _ = try await relaunched.save(reopened)
        #expect(try journaledTexts().contains { $0.contains("journaled") }, "the entry waits for the next launch")
    }

    /// An entry that cannot be read at launch (an I/O error, not a malformed file) is not taken for one that is not
    /// ours: it is not recovered this time, and the note's next save never writes over it.
    @Test func anEntryThatCannotBeReadIsNotWrittenOver() async throws {
        let note = try await store.savedNote("saved")
        try await store.writeJournal(.init(id: note.id, url: note.url, text: "journaled", base: nil))
        let entry = await store.journalURL(for: note.id)

        let relaunched = NoteStore(folder: folder.notes, recoveryFolder: folder.recovery)
        try FileManager.default.setAttributes([.posixPermissions: 0o000], ofItemAtPath: entry.path)
        let outcomes = try await relaunched.recoverPendingSaves()
        for file in try folder.journalFiles() {  // readable again, as after a passing I/O error
            try FileManager.default.setAttributes([.posixPermissions: 0o644], ofItemAtPath: file.path)
        }
        #expect(outcomes.contains { if case .notRecovered = $0 { true } else { false } }, "\(outcomes)")

        var reopened = try await relaunched.open(note.url)
        reopened.body = "typed after launch"
        _ = try await relaunched.save(reopened)
        #expect(try journaledTexts().contains { $0.contains("journaled") }, "the entry waits for the next launch")
    }

    /// A note whose journal entry cannot be pointed at its new place does not move: recovery then writes the text into
    /// the note where it is, never into a second note at the place it left (audit DS-8).
    @Test func aNoteWhoseEntryCannotFollowItStaysWhereItIs() async throws {
        let note = try await store.savedNote("saved")
        let base = SHA256.hash(data: try Data(contentsOf: note.url)).hex
        try await store.writeJournal(.init(id: note.id, url: note.url, text: "journaled", base: base))
        let recovery = folder.recovery.path
        try FileManager.default.setAttributes([.posixPermissions: 0o555], ofItemAtPath: recovery)  // not rewritable
        defer { restorePermissions(of: recovery) }

        await #expect(throws: (any Error).self) { try await store.archive(note) }
        try FileManager.default.setAttributes([.posixPermissions: 0o755], ofItemAtPath: recovery)
        _ = try await NoteStore(folder: folder.notes, recoveryFolder: folder.recovery).recoverPendingSaves()

        let notes =
            (FileManager.default.enumerator(at: folder.notes, includingPropertiesForKeys: nil)?.allObjects ?? [])
            .compactMap { $0 as? URL }.filter { $0.pathExtension == "md" }
        #expect(notes.count == 1, "\(notes.map(\.lastPathComponent))")
        #expect(try readString(note.url) == "journaled")
    }

    /// When a note's newest entry cannot be read, its older parked ones wait with it: an older text never wins the
    /// note while the newest is out of reach.
    @Test func olderEntriesWaitWhenTheNewestCannotBeRead() async throws {
        let note = try await store.savedNote("on disk")
        let base = SHA256.hash(data: try Data(contentsOf: note.url)).hex
        let parked = try await park("older", of: note, over: base, as: "A", secondsAgo: 100)
        try await store.writeJournal(.init(id: note.id, url: note.url, text: "newest", base: base))
        let newest = await store.journalURL(for: note.id)
        try FileManager.default.setAttributes([.posixPermissions: 0o000], ofItemAtPath: newest.path)
        defer { restorePermissions(of: newest.path) }
        let before = try Data(contentsOf: note.url)

        let outcomes = try await NoteStore(folder: folder.notes, recoveryFolder: folder.recovery).recoverPendingSaves()
        #expect(try Data(contentsOf: note.url) == before, "\(outcomes)")
        #expect(FileManager.default.fileExists(atPath: parked.path), "the older entry waits too")
    }

    /// An entry gone by the time it is read (another store finished its save and removed it) is not taken for an
    /// unreadable one: recovery has nothing to report about it, and notes still move.
    @Test func anEntryGoneBeforeItIsReadIsNotTakenForAnUnreadableOne() async throws {
        let note = try await store.savedNote("saved")
        // Listed, but not there to read: a link to nothing stands for an entry removed in between.
        let gone = folder.recovery.appending(path: "\(UUID().uuidString).json")
        try FileManager.default.createSymbolicLink(at: gone, withDestinationURL: folder.url.appending(path: "nothing"))

        let outcomes = try await NoteStore(folder: folder.notes, recoveryFolder: folder.recovery).recoverPendingSaves()
        #expect(outcomes.isEmpty, "\(outcomes)")
        let archived = try await store.archive(note)
        #expect(FileManager.default.fileExists(atPath: archived.path))
    }

    /// A journal entry that stays unreadable keeps every note where it is, so the error names the file, with its
    /// folder, for the person to move it away.
    @Test func aMoveStoppedByAnUnreadableEntryNamesTheFile() async throws {
        let note = try await store.savedNote("saved")
        try await store.writeJournal(.init(id: note.id, url: note.url, text: "journaled", base: nil))
        let entry = await store.journalURL(for: note.id)
        try FileManager.default.setAttributes([.posixPermissions: 0o000], ofItemAtPath: entry.path)
        defer { restorePermissions(of: entry.path) }

        let error = await #expect(throws: NoteStoreError.self) { try await store.archive(note) }
        let message = try #require(error?.localizedDescription)
        #expect(message.contains(entry.path), "\(message)")
        #expect(FileManager.default.fileExists(atPath: note.url.path))
    }

    /// When a parked entry's date cannot be read, which entry is newest is unknown: none is taken by a guess, so an
    /// older text never wins the note. They wait for the next launch.
    @Test func parkedEntriesWithoutADateWaitForTheNextLaunch() async throws {
        let note = try await store.savedNote("on disk")
        let base = SHA256.hash(data: try Data(contentsOf: note.url)).hex
        try await park("newer", of: note, over: base, as: "B", secondsAgo: 10)
        try await park("older", of: note, over: base, as: "A", secondsAgo: 100)
        let before = try Data(contentsOf: note.url)

        let relaunched = NoteStore(
            folder: folder.notes, recoveryFolder: folder.recovery, readFile: { try Data(contentsOf: $0) },
            entryDate: { url in
                if url.lastPathComponent.hasSuffix("-B.json") { throw CocoaError(.fileReadUnknown) }
                return try NoteStore.modificationDate(url)
            })
        await #expect(throws: CocoaError(.fileReadUnknown)) { try await relaunched.recoverPendingSaves() }
        #expect(try Data(contentsOf: note.url) == before, "no text won the note on a guess")
        #expect(try folder.journalFiles().count == 2, "both entries wait")
    }

    /// An entry with `text` for `note`, parked by an earlier launch under a name that ends in `name`.
    @discardableResult
    private func park(
        _ text: String, of note: Note, over base: String, as name: String, secondsAgo: Double
    ) async throws -> URL {
        try await store.writeJournal(.init(id: note.id, url: note.url, text: text, base: base))
        let parked = folder.recovery.appending(path: "\(note.id.uuidString)-unrecovered-\(name).json")
        try FileManager.default.moveItem(at: await store.journalURL(for: note.id), to: parked)
        try FileManager.default.setAttributes(
            [.modificationDate: Date(timeIntervalSinceNow: -secondsAgo)], ofItemAtPath: parked.path)
        return parked
    }

    private func journaledTexts() throws -> [String] {
        try folder.recovery.items(options: []).map { String(decoding: try Data(contentsOf: $0), as: UTF8.self) }
    }

    // MARK: Creating, opening and saving

    @Test func newNoteIsWrittenOnlyOnSave() async throws {
        var note = try await store.createNote(untitledPrefix: "Untitled")
        #expect(try folder.markdownFiles().isEmpty)
        #expect(note.text["id"] == note.id.uuidString)
        #expect(note.created != nil)

        note.body = "# Hello 👋\nМир"
        note = try await store.save(note)
        #expect(try folder.markdownFiles() == [note.url])
        let reopened = try await NoteStore(folder: folder.notes, recoveryFolder: folder.recovery).open(note.url)
        #expect(reopened.id == note.id)
        #expect(reopened.body == "# Hello 👋\nМир")
        #expect(try folder.journalFiles().isEmpty)
    }

    @Test func savePreservesUnknownFrontmatterAndBytes() async throws {
        let url = folder.notes.appending(path: "Existing.md")
        let original =
            "\u{FEFF}---\r\nid: 6F9619FF-8B86-D011-B42D-00CF4FC964FF\r\ncreated: 2026-01-01T00:00:00Z\r\ntags:\r\n  - x\r\n---\r\nBody\r\n"
        try Data(original.utf8).write(to: url)
        let note = try await store.open(url)
        try await store.save(note)
        #expect(try Data(contentsOf: url) == Data(original.utf8))
    }

    @Test func openingAFileWithoutFrontmatterDoesNotModifyIt() async throws {
        let url = folder.notes.appending(path: "Plain.md")
        try Data("# Plain\n".utf8).write(to: url)
        var note = try await store.open(url)
        #expect(try readString(url) == "# Plain\n")

        note.body += "more\n"
        try await store.save(note)
        let saved = NoteText(parsing: try readString(url))
        #expect(saved["id"] == note.id.uuidString)
        #expect(saved["created"] != nil)
        #expect(saved.body == "# Plain\nmore\n")
    }

    @Test func aFileKeepsItsBOMAtItsStartAndOutOfItsName() async throws {
        let url = folder.notes.appending(path: "Windows.md")
        try Data("\u{FEFF}# Plans\n\nmilk\n".utf8).write(to: url)
        var note = try await store.open(url)
        #expect(note.body == "# Plans\n\nmilk\n")
        #expect(await store.summaries().map(\.title) == ["Plans"])
        note.body += "bread\n"
        note = try await store.renameToMatchTitle(try await store.save(note), untitledPrefix: "Untitled")
        #expect(Array(note.url.lastPathComponent.unicodeScalars) == Array("Plans.md".unicodeScalars))
        let saved = String(decoding: try Data(contentsOf: note.url), as: UTF8.self)  // `readString` leaves a BOM out
        #expect(saved.hasPrefix("\u{FEFF}---\nid: ") && saved.hasSuffix("\n---\n# Plans\n\nmilk\nbread\n"))
    }

    @Test func invalidUTF8IsRefused() async throws {
        let url = folder.notes.appending(path: "Legacy.md")
        let bytes = Data([0x23, 0x20, 0xCF, 0xF0, 0xE8])  // "# " + Windows-1251 text
        try bytes.write(to: url)
        await #expect(throws: NoteStoreError.notUTF8(url)) { try await store.open(url) }
        #expect(try Data(contentsOf: url) == bytes)
    }

    @Test func finderDuplicateGetsItsOwnID() async throws {
        let original = folder.notes.appending(path: "A.md")
        try Data("---\nid: 6F9619FF-8B86-D011-B42D-00CF4FC964FF\n---\nA".utf8).write(to: original)
        let duplicate = folder.notes.appending(path: "A copy.md")
        try FileManager.default.copyItem(at: original, to: duplicate)
        let first = try await store.open(original)
        let second = try await store.open(duplicate)
        #expect(first.id != second.id)
    }

    @Test func saveKeepsCreationDate() async throws {
        let url = folder.notes.appending(path: "Dated.md")
        try Data("x".utf8).write(to: url)
        let past = Date(timeIntervalSince1970: 1_000_000_000)
        try FileManager.default.setAttributes([.creationDate: past], ofItemAtPath: url.path)
        var note = try await store.open(url)
        note.body = "changed"
        try await store.save(note)
        let created = try FileManager.default.attributesOfItem(atPath: url.path)[.creationDate] as? Date
        #expect(created == past)
    }

    // MARK: Conflicts

    @Test func externalChangeIsKeptAsConflictCopyBeforeOverwriting() async throws {
        var note = try await store.savedNote("v1")
        try Data("---\nid: \(note.id.uuidString)\n---\nedited on another Mac".utf8).write(to: note.url)

        note.body = "v2"
        note = try await store.save(note)

        #expect(NoteText(parsing: try readString(note.url)).body == "v2")
        let copies = try folder.markdownFiles().filter { $0 != note.url }
        #expect(copies.count == 1)
        let copy = NoteText(parsing: try readString(copies[0]))
        #expect(copy.body == "edited on another Mac")
        #expect(copy["id"] != note.id.uuidString)
        #expect(copies[0].lastPathComponent.contains("(conflict "))
    }

    @Test func externalEditsToOtherLinesAreMergedWithoutACopy() async throws {
        var note = try await store.savedNote("# Plan\none\ntwo\nthree")
        let onDisk = try readString(note.url)
        try Data(onDisk.replacingOccurrences(of: "three", with: "three (from the phone)").utf8).write(to: note.url)

        note.body = "# Plan\nONE\ntwo\nthree"
        note = try await store.save(note)

        #expect(note.body == "# Plan\nONE\ntwo\nthree (from the phone)", "the saved note carries both edits")
        #expect(NoteText(parsing: try readString(note.url)).body == note.body)
        #expect(try folder.markdownFiles().count == 1, "no conflict copy")

        note.body += "\nfour"
        note = try await store.save(note)
        #expect(try folder.markdownFiles().count == 1, "the merged text is the new base")
    }

    @Test func aNoteSetBackAsTheBaseKeepsTheMergedFileAsACopy() async throws {
        var note = try await store.savedNote("one\ntwo\nthree")
        let sent = note
        try Data(try readString(note.url).replacingOccurrences(of: "three", with: "THREE").utf8).write(to: note.url)
        note.body = "ONE\ntwo\nthree"
        note = try await store.save(note)
        #expect(note.body == "ONE\ntwo\nTHREE")

        // The sheet could not show the merge (typed into the same lines meanwhile) and sets the sent text back.
        await store.setBase(sent)
        var typed = sent
        typed.body = "ONE!\ntwo\nthree!"
        try await store.save(typed)

        let files = try folder.markdownFiles()
        #expect(files.count == 2, "the merged file is kept as a conflict copy")
        #expect(try files.contains { try readString($0).hasSuffix("ONE\ntwo\nTHREE") })
    }

    @Test func newNoteDoesNotOverwriteAnUnrelatedFileWithTheSameName() async throws {
        var note = try await store.createNote(untitledPrefix: "Untitled")
        try Data("someone else's file".utf8).write(to: note.url)
        let taken = note.url
        note.body = "mine"
        note = try await store.save(note)
        #expect(note.url != taken)
        #expect(try readString(taken) == "someone else's file")
        #expect(try folder.markdownFiles().count == 2)
    }

    @Test func reloadIfChangedIgnoresOwnWritesAndSeesExternalOnes() async throws {
        let note = try await store.savedNote("mine")
        #expect(try await store.reloadIfChanged(note) == nil)

        try Data("external".utf8).write(to: note.url)
        let reloaded = try #require(try await store.reloadIfChanged(note))
        #expect(reloaded.body == "external")
        #expect(reloaded.id == note.id)
        await store.acceptDiskVersion(of: reloaded)
        #expect(try await store.reloadIfChanged(reloaded) == nil)

        // If the editor could not take the reloaded text after all, the external version must not be lost.
        try Data("external again".utf8).write(to: note.url)
        _ = try await store.reloadIfChanged(reloaded)
        var typedMeanwhile = reloaded
        typedMeanwhile.body = "typed during the reload"
        try await store.save(typedMeanwhile)
        #expect(try folder.markdownFiles().count == 2)
        let conflictCopy = try #require(try folder.markdownFiles().first { $0 != note.url })
        try FileManager.default.removeItem(at: conflictCopy)

        // After a reload the next save is not treated as a conflict.
        var edited = reloaded
        edited.body = "external + mine"
        try await store.save(edited)
        #expect(try folder.markdownFiles().count == 1)
    }

    /// The note's file as another app or Mac writes it: the same frontmatter (its id), another body.
    private func writeOutside(_ body: String, over note: Note) throws {
        var outside = note.text
        outside.body = body
        try Data(outside.text.utf8).write(to: note.url)
    }

    @Test func anOpenBetweenAReadAndItsAcceptLeavesTheReadVersionTheBase() async throws {
        let note = try await store.savedNote("mine")
        try writeOutside("read by a reload", over: note)
        let shown = try #require(try await store.reloadIfChanged(note))
        try writeOutside("read by an open", over: note)
        #expect(try await store.open(note.url).id == note.id)  // an open that is not shown (a window that gave up)

        // The editor shows what the reload read: the newer file is still a change made outside, merged at the next
        // save, never written over as if it were in view.
        await store.acceptDiskVersion(of: shown)
        #expect(try await store.reloadIfChanged(shown)?.body == "read by an open")
    }

    @Test func aReaderTakesOnlyTheVersionItRead() async throws {
        let note = try await store.savedNote("mine")
        try writeOutside("first edit", over: note)
        let first = try #require(try await store.reloadIfChanged(note))
        try writeOutside("second edit", over: note)
        _ = try #require(try await store.reloadIfChanged(note))  // a second reader, while the first one runs

        // The first reader shows its version: the second edit is not in view, so it stays a change made outside.
        await store.acceptDiskVersion(of: first)
        #expect(try await store.reloadIfChanged(first)?.body == "second edit")
    }

    @Test func concurrentSavesNeverInterleaveOrConflict() async throws {
        let note = try await store.createNote(untitledPrefix: "Untitled")
        let bodies = (0..<40).map { "save \($0) " + String(repeating: "🍃", count: 5_000) }
        let store = store
        let saved = try await withThrowingTaskGroup(of: Note.self) { group in
            for body in bodies {
                var copy = note
                copy.body = body
                group.addTask { [copy] in try await store.save(copy) }
            }
            return try await group.reduce(into: [Note]()) { $0.append($1) }
        }
        #expect(saved.count == bodies.count)
        #expect(try folder.markdownFiles() == [note.url])
        #expect(bodies.contains(NoteText(parsing: try readString(note.url)).body))
        #expect(try folder.journalFiles().isEmpty)
    }

    // MARK: Deleting emptied notes

    @Test func blankNoteFileIsDeleted() async throws {
        var note = try await store.savedNote("draft")
        note.body = " \n"
        note = try await store.save(note)
        #expect(try await store.deleteIfBlank(note))
        #expect(try folder.markdownFiles().isEmpty)
        #expect(try folder.journalFiles().isEmpty)
        #expect(await store.url(forNoteID: note.id) == nil)
    }

    @Test func notesWithAnythingWrittenAreKept() async throws {
        let note = try await store.savedNote("keep me")
        #expect(try await !store.deleteIfBlank(note))

        let tagged = folder.notes.appending(path: "Tagged.md")
        try Data("---\nid: 6F9619FF-8B86-D011-B42D-00CF4FC964FF\ntags: work\n---\n".utf8).write(to: tagged)
        #expect(try await !store.deleteIfBlank(try await store.open(tagged)), "foreign frontmatter is kept")

        #expect(try folder.markdownFiles().count == 2)
    }

    @Test func textAddedOnDiskMeanwhileIsKept() async throws {
        var note = try await store.createNote(untitledPrefix: "Untitled")
        note.body = ""
        note = try await store.save(note)
        try Data("---\nid: \(note.id.uuidString)\n---\nwritten on another Mac".utf8).write(to: note.url)
        #expect(try await !store.deleteIfBlank(note))
        #expect(try readString(note.url).contains("written on another Mac"))
    }

    @Test func unsavedBlankNoteHasNoFileToDelete() async throws {
        let note = try await store.createNote(untitledPrefix: "Untitled")
        #expect(try await !store.deleteIfBlank(note))
    }

    /// A journal entry holds text a save did not write; it outlives the emptied note and comes back at the next
    /// launch.
    @Test func journaledTextOutlivesTheEmptiedNote() async throws {
        var note = try await store.createNote(untitledPrefix: "Untitled")
        note.body = " "
        note = try await store.save(note)
        try await store.writeJournal(.init(id: note.id, url: note.url, text: "never written", base: nil))
        #expect(try await store.deleteIfBlank(note))

        _ = try await NoteStore(folder: folder.notes, recoveryFolder: folder.recovery).recoverPendingSaves()
        #expect(try readString(note.url) == "never written")
    }

    /// Leaf's own blank text in the journal goes with the note, or the next launch would bring back an empty file.
    @Test func aBlankJournalEntryGoesWithTheEmptiedNote() async throws {
        var note = try await store.createNote(untitledPrefix: "Untitled")
        note.body = " "
        note = try await store.save(note)
        try await store.writeJournal(.init(id: note.id, url: note.url, text: note.text.text, base: nil))
        #expect(try await store.deleteIfBlank(note))
        #expect(try folder.journalFiles().isEmpty)
    }

    // MARK: Renaming

    @Test func renameFollowsTitleAndResolvesCollisions() async throws {
        try Data("other".utf8).write(to: folder.notes.appending(path: "Groceries.md"))
        var note = try await store.createNote(untitledPrefix: "Untitled")
        note.body = "# Groceries\n- milk"
        note = try await store.save(note)
        note = try await store.renameToMatchTitle(note, untitledPrefix: "Untitled")
        #expect(note.url.lastPathComponent == "Groceries 2.md")
        #expect(NoteText(parsing: try readString(note.url)).body == "# Groceries\n- milk")

        // A save still carrying the old URL (e.g. queued before the rename) goes to the renamed file.
        var stale = note
        stale.url = folder.notes.appending(path: "Untitled.md")
        stale.body = "# Groceries\n- milk\n- bread"
        let saved = try await store.save(stale)
        #expect(saved.url == note.url)
        #expect(try folder.markdownFiles().count == 2)

        let unchanged = try await store.renameToMatchTitle(note, untitledPrefix: "Untitled")
        #expect(unchanged.url == note.url)
        #expect(await store.url(forNoteID: note.id) == note.url)
    }

    /// A number at the end of a file's name was the title's own, or Leaf's for a name that was taken.
    @Test func anEditedTitleThatLosesItsNumberRenamesTheFile() async throws {
        var note = try await store.savedNote("# Budget 2025\n\nrent")
        #expect(note.url.lastPathComponent == "Budget 2025.md")
        note.body = "# Budget\n\nrent"
        note = try await store.save(note)
        note.body += "\nfood"  // saved once more before the file is renamed
        note = try await store.renameToMatchTitle(try await store.save(note), untitledPrefix: "Untitled")
        #expect(note.url.lastPathComponent == "Budget.md")

        var other = try await store.savedNote("# Budget 2026")
        other.body = "# Budget"
        other = try await store.renameToMatchTitle(try await store.save(other), untitledPrefix: "Untitled")
        #expect(other.url.lastPathComponent == "Budget 2.md", "the plain name is taken")

        // The other one is gone, and nobody edits this one's title: links from elsewhere may name its file.
        _ = try await store.moveToTrash(note.url)
        let next = NoteStore(folder: folder.notes, recoveryFolder: folder.recovery)
        other = try await next.open(other.url)
        #expect(try await next.renameToMatchTitle(other, untitledPrefix: "Untitled").url == other.url)
        other.body += "\n\ntext"
        other = try await next.renameToMatchTitle(try await next.save(other), untitledPrefix: "Untitled")
        #expect(other.url.lastPathComponent == "Budget 2.md")
    }

    // MARK: Conflict versions iCloud keeps

    /// iCloud's side of a conflict: the versions it lists until each is resolved, and how many conflict copies were on
    /// disk as each one was.
    private struct Conflicts {
        let versions = OSAllocatedUnfairLock<[URL]>(initialState: [])
        let copiesWhenResolved = OSAllocatedUnfairLock<[Int]>(initialState: [])
        let folder: TemporaryFolder
        var listed: [URL] { versions.withLock { $0 } }
        var counts: [Int] { copiesWhenResolved.withLock { $0 } }

        /// A version with `text`, or one that cannot be read.
        func add(_ text: String?) throws {
            let url = folder.url.appending(path: UUID().uuidString)
            if let text { try Data(text.utf8).write(to: url) }
            versions.withLock { $0.append(url) }
        }

        func copies() throws -> [URL] {
            try folder.markdownFiles().filter { $0.lastPathComponent.contains("(conflict ") }
        }

        /// A store that asks this one. With `forgets` false, iCloud lists a version again after it was resolved.
        func store(forgets: Bool = true) -> NoteStore {
            let (versions, copiesWhenResolved, notes) = (versions, copiesWhenResolved, folder.notes)
            return NoteStore(
                folder: folder.notes, recoveryFolder: folder.recovery, readFile: { try Data(contentsOf: $0) },
                conflictVersions: { _ in
                    versions.withLock(\.self).map { url in
                        NoteStore.ConflictVersion(url: url) {
                            if forgets { versions.withLock { $0.removeAll { $0 == url } } }
                            let files = (try? notes.items()) ?? []  // not listed: no copy counts, and the test fails
                            let count = files.count { $0.lastPathComponent.contains("(conflict ") }
                            copiesWhenResolved.withLock { $0.append(count) }
                        }
                    }
                })
        }
    }

    /// Two Macs wrote the note apart: iCloud keeps one text as the file, and the others where nobody sees them.
    @Test func iCloudsConflictVersionsAreKeptAsCopiesBeforeTheyAreResolved() async throws {
        let note = try await store.savedNote("# Trip\n\nmine")
        let file = try readString(note.url)
        let conflicts = Conflicts(folder: folder)
        for text in ["theirs", "the iPad's"] { try conflicts.add(file.replacing("mine", with: text)) }
        try conflicts.add(file)

        let opened = try await conflicts.store().open(note.url)
        #expect(opened.body == "# Trip\n\nmine")
        let copies = try conflicts.copies().map { NoteText(parsing: try readString($0)) }
        #expect(Set(copies.map(\.body)) == ["# Trip\n\ntheirs", "# Trip\n\nthe iPad's"], "none for the same text")
        #expect(Set(copies.map { $0["id"] } + [note.id.uuidString]).count == 3, "each is a note of its own")
        #expect(
            conflicts.counts == [1, 2, 2], "each copy is there before its version goes")
        #expect(conflicts.listed.isEmpty)
    }

    @Test func aConflictVersionThatCannotBeKeptWaitsForTheNextReading() async throws {
        let conflicts = Conflicts(folder: folder)
        let note = try await store.savedNote("mine")
        let store = conflicts.store()
        let opened = try await store.open(note.url)

        try conflicts.add(nil)
        #expect(try await store.reloadIfChanged(opened) == nil)
        #expect(conflicts.listed.count == 1, "it cannot be read")

        try Data("theirs".utf8).write(to: try #require(conflicts.listed.first))
        try FileManager.default.setAttributes([.posixPermissions: 0o555], ofItemAtPath: folder.notes.path)
        #expect(try await store.reloadIfChanged(opened) == nil)
        restorePermissions(of: folder.notes.path)
        #expect(conflicts.listed.count == 1, "its copy cannot be written")
        #expect(try conflicts.copies().isEmpty)

        #expect(try await store.reloadIfChanged(opened) == nil, "the note's own file is as it was")
        #expect(try conflicts.copies().map(readString) == ["theirs"])
        #expect(conflicts.listed.isEmpty)
    }

    /// Should iCloud list a version again after it was resolved, the copy, itself a change in the folder that has the
    /// note read again, would make another without end.
    @Test func aConflictVersionListedAgainIsCopiedOnce() async throws {
        let conflicts = Conflicts(folder: folder)
        let note = try await store.savedNote("mine")
        try conflicts.add("theirs")
        let store = conflicts.store(forgets: false)
        let opened = try await store.open(note.url)
        _ = try await store.reloadIfChanged(opened)
        #expect(try conflicts.copies().count == 1)
        #expect(conflicts.counts == [1, 1])
    }

    /// Kept once is kept for one note, and only while the copy is there.
    @Test func aConflictVersionIsCopiedForEachNoteAndAgainWhenItsCopyIsGone() async throws {
        let conflicts = Conflicts(folder: folder)
        let store = conflicts.store(forgets: false)
        let (one, two) = (try await store.savedNote("# One"), try await store.savedNote("# Two"))
        try conflicts.add("theirs")
        for note in [one, two] { _ = try await store.reloadIfChanged(note) }
        var copies = try conflicts.copies()
        #expect(copies.map { $0.lastPathComponent.prefix(4) } == ["One ", "Two "])

        try FileManager.default.removeItem(at: try #require(copies.first))
        for note in [one, two] { _ = try await store.reloadIfChanged(note) }
        copies = try conflicts.copies()
        #expect(copies.map { $0.lastPathComponent.prefix(4) } == ["One ", "Two "])
    }

    /// A copy written into the trash would go with it: the version waits until the note is read where it goes back to.
    @Test func aConflictVersionOfANoteInTheTrashWaitsUntilItIsBack() async throws {
        let conflicts = Conflicts(folder: folder)
        let store = conflicts.store()
        let trashed = try await store.moveToTrash(try await store.savedNote("# Trip\nmine").url)
        try conflicts.add("theirs")

        let back = try await store.restoreFromTrash(trashed, untitledPrefix: "Untitled")
        #expect(conflicts.listed.count == 1)
        #expect(try store.trashFolder.items(options: []).isEmpty)

        _ = try await store.open(back)
        #expect(try conflicts.copies().map(readString) == ["theirs"])
        #expect(conflicts.listed.isEmpty)
    }

    @Test func anEncryptedConflictVersionStaysSealed() async throws {
        let lock = NoteCipher.newLock(password: "pw", rounds: 1_000)
        var note = try await store.encrypt(try await store.savedNote("# Diary\nfirst"), with: lock, hint: nil)
        let conflicts = Conflicts(folder: folder)
        let theirs = try readString(note.url)
        try conflicts.add(theirs)
        note.body = "# Diary\nsecond"
        note = try await store.save(note)

        _ = try await conflicts.store().open(note.url)
        let copy = NoteText(parsing: try readString(try #require(try conflicts.copies().first)))
        #expect(copy.body == NoteText(parsing: theirs).body)
        #expect(try copy.opened(with: lock).body == "# Diary\nfirst")
    }

    /// Another program may write the id in small letters: it is the same id.
    @Test func aNoteIsFoundByAnIDInSmallLetters() async throws {
        let id = UUID()
        let url = folder.notes.appending(path: "Plans.md")
        try Data("---\nid: \(id.uuidString.lowercased())\n---\n# Plans".utf8).write(to: url)

        #expect(await store.url(forNoteID: id)?.lastPathComponent == "Plans.md")
    }

    // MARK: Notes moved outside Leaf

    /// The file of `note` renamed or moved by Finder, or by a sync that brings what another Mac did.
    private func moveOutside(_ note: Note, to path: String) throws -> URL {
        let target = folder.notes.appending(path: path)
        try FileManager.default.createDirectory(
            at: target.deletingLastPathComponent(), withIntermediateDirectories: true)
        try FileManager.default.moveItem(at: note.url, to: target)
        return target
    }

    /// Every Markdown file under the notes folder, by its path there.
    private func allMarkdownFiles() throws -> Set<String> {
        Set(try FileManager.default.subpathsOfDirectory(atPath: folder.notes.path).filter { $0.hasSuffix(".md") })
    }

    @Test(arguments: ["Renamed.md", "Work/Plan.md", "Archive/Plan 2026-12-27.md", "Old archive/Plan.md"])
    func aNoteMovedOutsideIsSavedWhereItIsNow(path: String) async throws {
        let store = NoteStore(
            folder: folder.notes, recoveryFolder: folder.recovery,
            pastArchives: [folder.notes.appending(path: "Old archive")])
        var note = try await store.savedNote("# Plan\none\n\ntwo")
        let place = try moveOutside(note, to: path)
        try Data(try readString(place).appending("\nthree").utf8).write(to: place, options: .atomic)  // a new file

        note.body = "# Plan\nONE\n\ntwo"
        note = try await store.save(note)

        #expect(note.url.isSameFile(as: place))
        #expect(note.body == "# Plan\nONE\n\ntwo\nthree", "merged with what the file says now")
        #expect(try allMarkdownFiles() == [path], "the note is not doubled under its old name")
        #expect(await store.current(note).url == note.url)
        #expect(try folder.journalFiles().isEmpty)
    }

    @Test func aNoteMovedWhileItsSaveWaitsIsSavedWhereItIsNow() async throws {
        let target = folder.notes.appending(path: "Renamed.md")
        let isMoving = OSAllocatedUnfairLock(initialState: false)
        let store = NoteStore(folder: folder.notes, recoveryFolder: folder.recovery) { url in
            if isMoving.withLock({
                let was = $0
                $0 = false
                return was
            }) {
                try FileManager.default.moveItem(at: url, to: target)
            }
            return try Data(contentsOf: url)
        }
        var note = try await store.savedNote("one")
        isMoving.withLock { $0 = true }
        note.body = "two"
        note = try await store.save(note)
        #expect(note.url.isSameFile(as: target))
        #expect(try allMarkdownFiles() == ["Renamed.md"])
        #expect(NoteText(parsing: try readString(target)).body == "two")
        #expect(try folder.journalFiles().isEmpty)
    }

    /// A copy made in Finder holds the same id: it is not the note while the note's file is in its place, and the file
    /// Leaf wrote last is the note when it is not.
    @Test func aCopyWithTheSameIDIsNotTakenForTheNote() async throws {
        var note = try await store.savedNote("one")
        let copy = folder.notes.appending(path: "A copy.md")
        try Data(try readString(note.url).replacing("one", with: "another").utf8).write(to: copy)
        let copied = try Data(contentsOf: copy)
        note.body = "two"
        #expect(try await store.save(note).url == note.url)
        #expect(try Data(contentsOf: copy) == copied)

        let place = try moveOutside(note, to: "Work/Two.md")
        note.body = "three"
        #expect(try await store.save(note).url.isSameFile(as: place))
        #expect(try Data(contentsOf: copy) == copied)
    }

    /// The note's file was deleted, and a copy of it from before its last lines is still there: a save merged with that
    /// would take them out as if the copy had deleted them.
    @Test(arguments: ["# Plan\none", "# Plan\ntwo\none\nthree", "# Plan\nONE\ntwo\nthree"])
    func anOlderCopyIsNotTakenForTheNote(copied: String) async throws {
        var note = try await store.savedNote("# Plan\none\ntwo")
        let copy = folder.notes.appending(path: "Plan copy.md")
        try Data(try readString(note.url).replacing("# Plan\none\ntwo", with: copied).utf8).write(to: copy)
        try FileManager.default.removeItem(at: note.url)
        #expect(try await store.reloadIfChanged(note) == nil)

        note.body += "\nthree"
        let saved = try await store.save(note)
        #expect(saved.url == note.url)
        #expect(saved.body == "# Plan\none\ntwo\nthree")
        #expect(NoteText(parsing: try readString(copy)).body == copied)
    }

    /// A copy from before lines were taken out of the note holds all that is left in it: a save into it would bring
    /// those lines back. It was written before the note was, whatever date the copying gave it.
    @Test(arguments: [true, false])
    func aCopyFromBeforeLinesWereDeletedIsNotTakenForTheNote(keepsTheDate: Bool) async throws {
        var note = try await store.savedNote("# Plan\none\ntwo\nthree")
        let copy = folder.notes.appending(path: "Plan copy.md")
        if keepsTheDate {
            try FileManager.default.copyItem(at: note.url, to: copy)
        } else {
            try Data(contentsOf: note.url).write(to: copy)
        }
        note.body = "# Plan\none\nthree"
        note = try await store.save(note)
        try FileManager.default.removeItem(at: note.url)

        note.body += "\nfour"
        let saved = try await store.save(note)
        #expect(saved.url == note.url)
        #expect(saved.body == "# Plan\none\nthree\nfour")
        #expect(NoteText(parsing: try readString(copy)).body == "# Plan\none\ntwo\nthree")
    }

    /// A line of the person's own above the body counts as well.
    @Test func aCopyWithoutTheNotesOwnFrontmatterIsNotTakenForTheNote() async throws {
        var note = try await store.savedNote("one")
        let copy = folder.notes.appending(path: "A copy.md")
        let untagged = try readString(note.url)
        note.text["tags"] = "trip"
        note = try await store.save(note)
        try Data(untagged.appending("\ntwo").utf8).write(to: copy)
        try FileManager.default.removeItem(at: note.url)
        note.body = "one, more"
        #expect(try await store.save(note).text["tags"] == "trip")
        #expect(NoteText(parsing: try readString(copy)).body == "one\ntwo")
    }

    /// A pin or a colour set elsewhere is no line a person wrote: the note is still the same.
    @Test func aNoteMovedAndPinnedOutsideIsFollowed() async throws {
        var note = try await store.setColor(.blue, for: try await store.savedNote("one"))
        let place = try moveOutside(note, to: "Work/One.md")
        try Data(try readString(place).replacing("color: blue", with: "color: red\npinned: true").utf8)
            .write(to: place, options: .atomic)
        note.body = "one\ntwo"
        note = try await store.save(note)
        #expect(note.url.isSameFile(as: place))
        #expect(note.text["color"] == "red" && note.text["pinned"] == "true")
    }

    /// Leaf pins on another Mac too, and keeps the file's date there; a sync may cut it to whole seconds.
    @Test(arguments: [true, false]) func aNoteLeafPinnedAndMovedOnAnotherMacIsFollowed(cutsTheDate: Bool) async throws {
        var note = try await store.savedNote("one")
        let other = NoteStore(folder: folder.notes, recoveryFolder: folder.url.appending(path: "Other Mac"))
        let pinned = try await other.setPinned(true, for: try await other.open(note.url))
        let place = try moveOutside(pinned, to: "Work/One.md")
        if cutsTheDate {
            let date = try #require(
                try FileManager.default.attributesOfItem(atPath: place.path)[.modificationDate] as? Date)
            let whole = Date(timeIntervalSinceReferenceDate: date.timeIntervalSinceReferenceDate.rounded(.down))
            try FileManager.default.setAttributes([.modificationDate: whole], ofItemAtPath: place.path)
        }
        note.body = "one\ntwo"
        note = try await store.save(note)
        #expect(note.url.isSameFile(as: place))
        #expect(note.text["pinned"] == "true")
        #expect(try allMarkdownFiles() == ["Work/One.md"])
    }

    /// Two hard links to one file are two notes: each is saved where it is itself.
    @Test func aMovedNoteIsNotSavedIntoItsHardLink() async throws {
        var note = try await store.savedNote("one")
        let twin = folder.notes.appending(path: "A twin.md")
        try FileManager.default.linkItem(at: note.url, to: twin)
        _ = try await store.open(twin)
        let place = try moveOutside(note, to: "Work/One.md")
        note.body = "one\ntwo"
        #expect(try await store.save(note).url.isSameFile(as: place))
        #expect(NoteText(parsing: try readString(twin)).body == "one")
    }

    /// Never opened, a second hard link is told from the note by its name: the note kept its own when it was moved.
    @Test func aMovedNoteIsNotSavedIntoALinkNeverOpened() async throws {
        var note = try await store.savedNote("# Plan\none")
        let twin = folder.notes.appending(path: "A twin.md")
        try FileManager.default.linkItem(at: note.url, to: twin)
        let place = try moveOutside(note, to: "Work/Plan.md")
        note.body = "# Plan\none\ntwo"
        #expect(try await store.save(note).url.isSameFile(as: place))
    }

    /// A copy made in Finder before Delete When Unused was set to Never would bring it back with its keys, and the note
    /// would go to the trash with what was typed since. One written later is no better.
    @Test(arguments: [true, false]) func aCopyThatStillDeletesItselfIsNotTakenForTheNote(isLater: Bool) async throws {
        var note = try await store.savedNote("# Plan\none")
        note.text = SelfDelete.setting(1, on: note.text, today: Date())
        note = try await store.save(note)
        let copy = folder.notes.appending(path: "A copy.md")
        try FileManager.default.copyItem(at: note.url, to: copy)
        note.text = SelfDelete.setting(nil, on: note.text, today: Date())
        note = try await store.save(note)
        if isLater { try Data(try readString(copy).appending("\ntwo").utf8).write(to: copy) }
        try FileManager.default.removeItem(at: note.url)

        note.body = "# Plan\none, more"
        note = try await store.save(note)

        #expect(note.url.lastPathComponent == "Plan.md")
        #expect(SelfDelete.period(of: note.text) == nil)
        #expect(NoteText(parsing: try readString(copy)).body.hasPrefix("# Plan\none"))
    }

    /// Moved and added to on another Mac, the note is the file that kept its name, not a copy beside it that is found
    /// first, whether the copy has the bytes Leaf wrote last or other keys of Leaf's own.
    @Test(arguments: [true, false]) func aMovedNoteIsNotSavedIntoACopyBesideIt(isPinned: Bool) async throws {
        var note = try await store.savedNote("# Plan\none\n\ntwo")
        let copy = folder.notes.appending(path: "A copy.md")
        try FileManager.default.copyItem(at: note.url, to: copy)
        if isPinned { note = try await store.setPinned(true, for: note) }
        let place = try moveOutside(note, to: "Work/Plan.md")
        try Data(try readString(place).appending("\nthree").utf8).write(to: place, options: .atomic)

        note.body = "# Plan\nONE\n\ntwo"
        note = try await store.save(note)

        #expect(note.url.isSameFile(as: place))
        #expect(note.body == "# Plan\nONE\n\ntwo\nthree")
        #expect(NoteText(parsing: try readString(copy)).body == "# Plan\none\n\ntwo")
    }

    /// Moved and pinned on another Mac, whose file keeps its date, the note is not the copy beside it either, though
    /// that has the very bytes Leaf wrote last.
    @Test func aNotePinnedAndMovedIsNotSavedIntoACopyBesideIt() async throws {
        var note = try await store.savedNote("# Plan\none")
        let copy = folder.notes.appending(path: "A copy.md")
        try FileManager.default.copyItem(at: note.url, to: copy)
        let date = try #require(FileManager.default.attributesOfItem(atPath: note.url.path)[.modificationDate] as? Date)
        let place = try moveOutside(note, to: "Work/Plan.md")
        var pinned = NoteText(parsing: try readString(place))
        pinned["pinned"] = "true"
        try Data(pinned.text.utf8).write(to: place, options: .atomic)  // a new file, as iCloud brings it
        // Setting a date rounds it, now and then to a later one: a millisecond keeps it clear of that.
        try FileManager.default.setAttributes([.modificationDate: date - 0.001], ofItemAtPath: place.path)

        note.body = "# Plan\none\ntwo"
        note = try await store.save(note)

        #expect(note.url.isSameFile(as: place))
        #expect(NoteText(parsing: try readString(place))["pinned"] == "true")
        #expect(NoteText(parsing: try readString(copy)).body == "# Plan\none")
    }

    /// Renamed outside and brought here as a new file, the note is not an older copy that kept its name, though a pin
    /// is all that tells their lines apart.
    @Test func aRenamedNoteIsNotSavedIntoAnOldCopyWithItsName() async throws {
        var note = try await store.savedNote("# Plan\none")
        let text = try readString(note.url)
        let copy = try folder.write(text.replacing("id: ", with: "pinned: true\nid: "), to: "Old/Plan.md")
        try FileManager.default.setAttributes([.modificationDate: Date() - 60], ofItemAtPath: copy.path)
        try FileManager.default.removeItem(at: note.url)
        let place = try folder.write(text, to: "Plan for May.md")

        note.body = "# Plan\none\ntwo"
        note = try await store.save(note)

        #expect(note.url.isSameFile(as: place))
        #expect(NoteText(parsing: try readString(copy)).body == "# Plan\none")
    }

    /// A pin set here keeps the file's date too: the note, moved and coloured on another Mac, is still told from the
    /// copy beside it, which has the very bytes Leaf wrote last.
    @Test func aNotePinnedHereAndMovedIsNotSavedIntoACopyBesideIt() async throws {
        var note = try await store.savedNote("# Plan\none")
        let date = Date(timeIntervalSinceNow: -600)
        try FileManager.default.setAttributes([.modificationDate: date], ofItemAtPath: note.url.path)
        note = try await store.setPinned(true, for: note)
        try FileManager.default.copyItem(at: note.url, to: folder.notes.appending(path: "Plan copy.md"))
        let text = try readString(note.url)
        try FileManager.default.removeItem(at: note.url)
        let place = try folder.write(text.replacing("id: ", with: "color: red\nid: "), to: "Work/Plan.md")
        try FileManager.default.setAttributes([.modificationDate: date], ofItemAtPath: place.path)

        note.body = "# Plan\none\ntwo"
        note = try await store.save(note)

        #expect(note.url.isSameFile(as: place))
        #expect(NoteText(parsing: try readString(place))["color"] == "red")
    }

    /// Two Macs that edit a self-deleting note on different days both write the day it goes: that is no conflict. A new
    /// choice made on one of them stands, and its days count from the later edit.
    @Test(
        arguments: [
            ("delete-after: 7\ndeletes: 2030-10-25\n", "delete-after: 7\ndeletes: 2030-10-25\n"),
            ("delete-after: 7\ndeletes: 2030-10-23\n", "delete-after: 7\ndeletes: 2030-10-24\n"),
            ("delete-after: 1\ndeletes: 2030-10-20\n", "delete-after: 1\ndeletes: 2030-10-20\n"),
            (
                "delete-after: 7\ndeletes: 2030-10-24\npinned: true\n",
                "delete-after: 7\ndeletes: 2030-10-24\npinned: true\n"
            ), ("", ""),
        ], [true, false])
    func theDayANoteGoesIsNoConflict(keys: (theirs: String, merged: String), isTheChoiceMadeHere: Bool) async throws {
        func text(_ keys: String, _ body: String) -> String {
            "---\nid: 0A0A0A0A-0000-4000-8000-000000000001\n\(keys)---\n\(body)"
        }
        let url = try folder.write(text("delete-after: 7\ndeletes: 2030-10-22\n", "one\n\ntwo"), to: "Plan.md")
        var note = try await store.open(url)
        var sides = [
            text("delete-after: 7\ndeletes: 2030-10-24\n", "ONE\n\ntwo"), text(keys.theirs, "one\n\nTWO"),
        ]
        if isTheChoiceMadeHere { sides.reverse() }
        try folder.write(sides[1], to: "Plan.md")

        note.text = NoteText(parsing: sides[0])
        note = try await store.save(note)

        #expect(try folder.markdownFiles().count == 1, "no conflict copy")
        #expect(try readString(note.url) == text(keys.merged, "ONE\n\nTWO"))
    }

    /// Lines like Leaf's own that Leaf did not write are merged as any other: a day without a period stays, and two
    /// that Leaf cannot read are a conflict, which keeps both.
    @Test(arguments: [
        ("deletes: old mail", "deletes: old mail", 1),
        ("delete-after: 7\ndeletes: ", "delete-after: 7\ndeletes: soon", 2),
        // A character that ends a line elsewhere, but not in a note.
        ("delete-after: 7\u{2028}\ndeletes: ", "delete-after: 7\u{2028}\ndeletes: 1\u{2028}2", 2),
        ("delete-after: 7\ndeletes: 1\r2", "delete-after: 7\ndeletes: 1\r2", 1),
        ("delete-after: 7\u{2028}8\ndeletes: 1", "delete-after: 7\u{2028}8\ndeletes: 1", 1),
    ])
    func linesLikeTheDayANoteGoesAreNotLost(base: String, ours: String, files: Int) async throws {
        func text(_ keys: String, _ body: String) -> String { "---\nid: \(UUID().uuidString)\n\(keys)\n---\n\(body)" }
        let original = text(base, "one\n\ntwo")
        var note = try await store.open(try folder.write(original, to: "Plan.md"))
        let theirs = original.replacing("two", with: "TWO")
        try folder.write(files == 1 ? theirs : theirs.replacing("deletes: ", with: "deletes: later"), to: "Plan.md")

        note.text = NoteText(parsing: original.replacing(base, with: ours).replacing("one", with: "ONE"))
        note = try await store.save(note)

        #expect(try readString(note.url).contains(ours + "\n---"))
        #expect(try folder.markdownFiles().count == files)
    }

    /// Another program may write any character into a key's value but a line's end: Leaf writes it again as it read it.
    @Test(arguments: ["2026\u{2028}12", "2026\r12", "2026\u{85}12"])
    func aKeyThatHoldsAnOddCharacterStays(created: String) async throws {
        let text = "---\nid: \(UUID().uuidString)\ncreated: \(created)\n---\none"
        let note = try await store.open(try folder.write(text, to: "Plan.md"))
        try folder.write(text.replacing("created: \(created)\n", with: "").replacing("one", with: "two"), to: "Plan.md")

        let changed = try #require(try await store.reloadIfChanged(note))

        #expect(changed.text["created"] == created)
        #expect(changed.body == "two")
    }

    /// Set to Never and moved on another Mac, the note is followed: left at its old place with its old day, it would go
    /// to the trash with what was typed since.
    @Test func aNoteThatStoppedDeletingItselfAndMovedIsFollowed() async throws {
        var note = try await store.savedNote("# Plan\none")
        note.text = SelfDelete.setting(1, on: note.text, today: Date())
        note = try await store.save(note)
        let place = try moveOutside(note, to: "Work/Plan.md")
        let never = SelfDelete.setting(nil, on: NoteText(parsing: try readString(place)), today: Date())
        try Data(never.text.utf8).write(to: place, options: .atomic)

        note.body = "# Plan\none\ntwo"
        note = try await store.save(note)

        #expect(note.url.isSameFile(as: place))
        #expect(SelfDelete.period(of: note.text) == nil)
        #expect(try allMarkdownFiles() == ["Work/Plan.md"])
    }

    /// A copy whose day comes sooner is from before the note was edited: what is typed now would go with it.
    @Test func aCopyThatDeletesItselfSoonerIsNotTakenForTheNote() async throws {
        var note = try await store.savedNote("# Plan\none")
        note.text = SelfDelete.setting(1, on: note.text, today: Date(timeIntervalSinceNow: -5 * 86_400))
        note = try await store.save(note)
        let copy = folder.notes.appending(path: "A copy.md")
        try FileManager.default.copyItem(at: note.url, to: copy)
        note.text = SelfDelete.renewed(note.text, today: Date())
        note = try await store.save(note)
        try FileManager.default.removeItem(at: note.url)
        note.body = "# Plan\none, more"
        #expect(try await store.save(note).url.lastPathComponent == "Plan.md")
        #expect(NoteText(parsing: try readString(copy)).body == "# Plan\none")
    }

    /// The very file Leaf wrote is the note whatever another program did in it: a line deleted there is merged, not
    /// brought back by a second file under the old name.
    @Test func aNoteMovedAndShortenedOutsideIsFollowed() async throws {
        var note = try await store.savedNote("# Plan\none\n\ntwo\n\nthree")
        let place = try moveOutside(note, to: "Work/Plan.md")
        try Data(try readString(place).replacing("one\n\n", with: "").utf8).write(to: place)
        note.body += "\nfour"
        note = try await store.save(note)
        #expect(note.url.isSameFile(as: place))
        #expect(note.body == "# Plan\ntwo\n\nthree\nfour")
        #expect(try allMarkdownFiles() == ["Work/Plan.md"])
    }

    /// A note opened before, whose file is gone now, does not keep another from being found in the place it had.
    @Test func aNoteMovedToAPlaceAnotherOneHadIsFollowed() async throws {
        var note = try await store.savedNote("# Plan\none")
        let other = try await store.savedNote("# Other", in: try await store.createNotebook(named: "Work"))
        try FileManager.default.removeItem(at: other.url)
        let place = try moveOutside(note, to: "Work/Other.md")
        note.body = "# Plan\ntwo"
        #expect(try await store.save(note).url.isSameFile(as: place))
        #expect(try allMarkdownFiles() == ["Work/Other.md"])
    }

    /// A copy made in Finder is open as a note of its own, though its file holds the first one's id until it is saved.
    @Test func aCopyOpenAsANoteOfItsOwnIsNotTakenForTheNote() async throws {
        var note = try await store.savedNote("one")
        let copy = folder.notes.appending(path: "A copy.md")
        try FileManager.default.copyItem(at: note.url, to: copy)
        let opened = try await store.open(copy)
        #expect(opened.id != note.id)
        try FileManager.default.removeItem(at: note.url)
        note.body = "two"
        #expect(try await store.save(note).url == note.url)
        #expect(await store.current(opened).url == copy)
    }

    /// A file from another program has no id until its first save, nor has a copy one of its own: the file is known by
    /// its number, also after the other program wrote it again.
    @Test(arguments: [nil, "one\ntwo"])
    func aFileWithoutAnIDIsFollowed(rewritten: String?) async throws {
        let url = try folder.write("one", to: "Todo.md")
        var note = try await store.open(url)
        if let rewritten {
            try folder.write(rewritten, to: "Todo.md")
            note = try #require(try await store.reloadIfChanged(note))
            await store.acceptDiskVersion(of: note)
        }
        try folder.write("one", to: "Another.md")
        let place = try moveOutside(note, to: "Work/Renamed.md")
        note.body = "typed"
        note = try await store.save(note)
        #expect(note.url.isSameFile(as: place))
        #expect(try allMarkdownFiles() == ["Another.md", "Work/Renamed.md"])

        let next = try moveOutside(note, to: "Todo.md")
        note.body = "typed again"
        #expect(try await store.save(note).url.isSameFile(as: next), "it has its id now")
    }

    /// Opened again, as at a launch or after a look at another note, a file without an id is another note each time:
    /// whichever of them an editor shows is followed.
    @Test(arguments: [0, 1])
    func aFileWithoutAnIDOpenedAgainIsFollowed(shown: Int) async throws {
        let url = try folder.write("one", to: "Todo.md")
        var note = try await [store.open(url), store.open(url)][shown]
        let place = try moveOutside(note, to: "Work/Renamed.md")
        note.body = "two"
        #expect(try await store.save(note).url.isSameFile(as: place))
        #expect(try allMarkdownFiles() == ["Work/Renamed.md"])
    }

    /// The first note is gone, so its copy, opened again, is the note with that id now.
    @Test func aCopyOpenedAgainAfterTheFirstNoteIsGoneIsFollowed() async throws {
        let first = try await store.savedNote("one")
        let copy = folder.notes.appending(path: "A copy.md")
        try FileManager.default.copyItem(at: first.url, to: copy)
        #expect(try await store.open(copy).id != first.id)
        try FileManager.default.removeItem(at: first.url)
        var note = try await store.open(copy)
        #expect(note.id == first.id)
        let place = try moveOutside(note, to: "Work/Renamed.md")
        note.body = "two"
        #expect(try await store.save(note).url.isSameFile(as: place))
        #expect(try allMarkdownFiles() == ["Work/Renamed.md"])
    }

    /// An archive used before may be another notes folder's, and a gallery still showing it must not send its notes to
    /// this one's trash. A note moved into it while open is saved there under the name it has, and stays there.
    @Test func aNoteInAnEarlierArchiveIsSavedThereAndNotMovedOut() async throws {
        let archive = folder.url.appending(path: "Old archive")
        try FileManager.default.createDirectory(at: archive, withIntermediateDirectories: true)
        let store = NoteStore(folder: folder.notes, recoveryFolder: folder.recovery, pastArchives: [archive])
        var note = try await store.savedNote("# Plan\none")
        let place = archive.appending(path: "Plan.md")
        try FileManager.default.moveItem(at: note.url, to: place)
        note.body = "# Trip\ntwo"
        let saved = try await store.save(note)
        #expect(saved.url.isSameFile(as: place))
        #expect(try await store.renameToMatchTitle(saved, untitledPrefix: "Untitled").url == saved.url)
        await #expect(throws: NoteStoreError.notInStore(saved.url)) { try await store.moveToTrash(saved.url) }
        await #expect(throws: NoteStoreError.notInStore(saved.url)) { try await store.archive(saved) }
        #expect(NoteText(parsing: try readString(place)).body == "# Trip\ntwo")
        #expect(try allMarkdownFiles().isEmpty)
    }

    @Test func aNoteICloudTookOffThisMacHasNotMoved() async throws {
        var note = try await store.savedNote("one")
        let copy = folder.notes.appending(path: "A copy.md")
        try FileManager.default.moveItem(at: note.url, to: copy)
        try Data().write(to: folder.notes.appending(path: ".\(note.url.lastPathComponent).icloud"))
        note.body = "two"
        #expect(try await store.save(note).url == note.url)
        #expect(NoteText(parsing: try readString(copy)).body == "one")
    }

    @Test func aNoteInTheTrashIsNotFollowed() async throws {
        var note = try await store.savedNote("one")
        let trashed = try moveOutside(note, to: ".trash/One.md")  // another Mac deleted it
        note.body = "two"
        let saved = try await store.save(note)
        #expect(saved.url == note.url, "what is typed comes back where it was")
        #expect(NoteText(parsing: try readString(trashed)).body == "one")
    }

    @Test func aReloadFindsANoteMovedOutside() async throws {
        let note = try await store.savedNote("# Plan\none")
        let place = try moveOutside(note, to: "Work/Renamed.md")
        let moved = try #require(try await store.reloadIfChanged(note), "only its place changed")
        #expect(moved.url.isSameFile(as: place))
        #expect(moved.text == note.text)
        await store.acceptDiskVersion(of: moved)
        #expect(try await store.reloadIfChanged(moved) == nil)

        _ = try moveOutside(moved, to: "Plan.md")
        try Data(try readString(note.url).appending("\ntwo").utf8).write(to: note.url)
        #expect(try await store.reloadIfChanged(moved)?.body == "# Plan\none\ntwo")

        try FileManager.default.removeItem(at: note.url)
        #expect(try await store.reloadIfChanged(note) == nil, "deleted, it is nowhere")
    }

    /// Asked before anything is saved, the store already says where the file went.
    @Test func theStoreSaysWhereANoteMovedOutsideIsNow() async throws {
        let note = try await store.savedNote("# Plan\none")
        #expect(await store.current(note).url == note.url)
        let place = try moveOutside(note, to: "Work/Renamed.md")
        #expect(await store.current(note).url.isSameFile(as: place))
        try FileManager.default.removeItem(at: place)
        #expect(await store.current(note).url.lastPathComponent == "Renamed.md", "deleted, it is where it was last")
    }

    /// Nothing typed since it moved: the name goes to the file, not to a place where there is none.
    @Test func aNoteMovedOutsideIsRenamedWhereItIsNow() async throws {
        let note = try await store.savedNote("# Plan\none")
        _ = try moveOutside(note, to: "Work/Renamed.md")
        let renamed = try await store.renameToMatchTitle(note, untitledPrefix: "Untitled")
        #expect(try allMarkdownFiles() == ["Work/Plan.md"])
        #expect(try readString(renamed.url) == note.text.text)
    }

    /// The journal names the file where it is now, and an entry written before the file moved finds it there.
    @Test(arguments: [true, false])
    func recoveryFollowsANoteMovedOutside(movesBeforeTheSave: Bool) async throws {
        let (store, failing) = storeWithFlakyReads()
        var note = try await store.savedNote("one")
        note.body = "two"
        var place = note.url
        if movesBeforeTheSave { place = try moveOutside(note, to: "Work/Renamed.md") }
        failing.withLock { $0 = true }
        await #expect(throws: CocoaError(.fileReadUnknown)) { try await store.save(note) }
        if movesBeforeTheSave {
            let entry = try JSONDecoder().decode(
                NoteStore.RecoveryEntry.self, from: Data(contentsOf: await store.journalURL(for: note.id)))
            #expect(entry.url.isSameFile(as: place))
        } else {
            place = try moveOutside(note, to: "Work/Renamed.md")
        }

        let outcomes = try await NoteStore(folder: folder.notes, recoveryFolder: folder.recovery).recoverPendingSaves()
        #expect(outcomes.count == 1)
        #expect(try allMarkdownFiles() == ["Work/Renamed.md"], "\(outcomes)")
        #expect(NoteText(parsing: try readString(place)).body == "two")
    }

    // MARK: Failures and recovery

    @Test func failedWriteKeepsJournalAndRecoveryRestoresText() async throws {
        var note = try await store.savedNote("saved")

        try FileManager.default.setAttributes([.posixPermissions: 0o555], ofItemAtPath: folder.notes.path)
        note.body = "typed while the folder was read-only"
        await #expect(throws: (any Error).self) { try await store.save(note) }
        #expect(try folder.journalFiles().count == 1)
        #expect(NoteText(parsing: try readString(note.url)).body == "saved")

        try FileManager.default.setAttributes([.posixPermissions: 0o755], ofItemAtPath: folder.notes.path)
        let outcomes = try await NoteStore(folder: folder.notes, recoveryFolder: folder.recovery).recoverPendingSaves()
        #expect(outcomes == [.restored(note.url)])
        #expect(NoteText(parsing: try readString(note.url)).body == "typed while the folder was read-only")
        #expect(try folder.journalFiles().isEmpty)
    }

    /// When an entry was parked and the note was typed in afterwards, the newer text wins the note and the parked one
    /// is kept beside it, never the other way round (review RV-3).
    @Test func theNewestJournaledTextWinsOverAParkedOne() async throws {
        let (store, failing) = storeWithFlakyReads()
        let note = try await store.savedNote("on disk")
        let base = SHA256.hash(data: try Data(contentsOf: note.url)).hex
        try await store.writeJournal(.init(id: note.id, url: note.url, text: "older", base: base))
        failing.withLock { $0 = true }
        _ = try await store.recoverPendingSaves()  // parks "older"
        try await store.writeJournal(.init(id: note.id, url: note.url, text: "newer", base: base))

        let outcomes = try await NoteStore(folder: folder.notes, recoveryFolder: folder.recovery).recoverPendingSaves()
        #expect(try readString(note.url) == "newer", "\(outcomes)")
        let copies = try folder.markdownFiles().filter { $0 != note.url }
        #expect(copies.count == 1, "the older text is kept as a copy")
        #expect(try copies.first.map { try readString($0) }?.contains("older") == true)
    }

    /// Review RV-3, continued: of several parked entries for one note, the newest wins the note; their names are
    /// random, so their order must come from their dates.
    @Test func theNewestOfSeveralParkedEntriesWins() async throws {
        let note = try await store.savedNote("on disk")
        let base = SHA256.hash(data: try Data(contentsOf: note.url)).hex
        try await park("newer", of: note, over: base, as: "B", secondsAgo: 10)  // "A" sorts first by name, but is older
        try await park("older", of: note, over: base, as: "A", secondsAgo: 100)

        _ = try await NoteStore(folder: folder.notes, recoveryFolder: folder.recovery).recoverPendingSaves()
        #expect(try readString(note.url) == "newer")
    }

    /// A notebook deleted outside Leaf while a note in it is open comes back with the note at the next save (the
    /// owner's choice, 2026-10-01), instead of every save failing (audit DS-15).
    @Test func aSaveMakesTheNotesFolderAgainWhenItWasRemoved() async throws {
        let notebook = try await store.createNotebook(named: "Work")
        var note = try await store.savedNote("first", in: notebook)
        try FileManager.default.removeItem(at: notebook)

        note.body = "typed after the folder went"
        note = try await store.save(note)

        #expect(NoteText(parsing: try readString(note.url)).body == "typed after the folder went")
        #expect(try folder.journalFiles().isEmpty)
    }

    /// Recovery writes text whose folder is gone into that folder made again, instead of parking it at every launch
    /// where no screen shows it (audit DS-15).
    @Test func recoveryMakesTheFolderAgainForTextWhoseFolderIsGone() async throws {
        let gone = folder.notes.appending(path: "Gone notebook")
        var text = NoteText(body: "kept safe")
        let id = UUID()
        text["id"] = id.uuidString
        let url = gone.appending(path: "Kept.md")
        try await store.writeJournal(.init(id: id, url: url, text: text.text, base: nil))

        let outcomes = try await NoteStore(folder: folder.notes, recoveryFolder: folder.recovery).recoverPendingSaves()

        #expect(outcomes == [.restored(url)])
        #expect(NoteText(parsing: try readString(url)).body == "kept safe")
        #expect(try folder.journalFiles().isEmpty)
    }

    @Test func recoveryOfACompletedSaveOnlyDropsTheEntry() async throws {
        let note = try await store.savedNote("done")
        try await store.writeJournal(.init(id: note.id, url: note.url, text: note.text.text, base: nil))

        let outcomes = try await store.recoverPendingSaves()
        #expect(outcomes == [.alreadySaved(note.url)])
        #expect(try folder.journalFiles().isEmpty)
    }

    @Test func recoveryKeepsBothVersionsWhenTheFileChangedElsewhere() async throws {
        let note = try await store.savedNote("base")
        let baseHex = "0000"  // not the hash of what is on disk after the external edit below
        var unsaved = note
        unsaved.body = "journaled"
        try await store.writeJournal(.init(id: note.id, url: note.url, text: unsaved.text.text, base: baseHex))
        try Data("changed elsewhere".utf8).write(to: note.url)

        let outcomes = try await store.recoverPendingSaves()
        guard case .savedAsConflictCopy(let copy) = try #require(outcomes.first) else {
            Issue.record("expected a conflict copy, got \(outcomes)")
            return
        }
        #expect(try readString(note.url) == "changed elsewhere")
        #expect(NoteText(parsing: try readString(copy)).body == "journaled")
        #expect(try folder.journalFiles().isEmpty)
    }

    /// The copy recovery makes is kept for good, as any conflict copy is: its day may have passed since the crash, and
    /// the text typed before it would go to the trash unseen.
    @Test func aCopyMadeByRecoveryDoesNotDeleteItself() async throws {
        let note = try await store.savedNote("base")
        let text = "---\nid: \(note.id)\ndelete-after: 1\ndeletes: 2026-10-01\n---\njournaled"
        try await store.writeJournal(.init(id: note.id, url: note.url, text: text, base: "0000"))
        try Data("changed elsewhere".utf8).write(to: note.url)

        guard case .savedAsConflictCopy(let copy) = try #require(try await store.recoverPendingSaves().first) else {
            Issue.record("expected a conflict copy")
            return
        }
        let kept = NoteText(parsing: try readString(copy))
        #expect(kept.body == "journaled")
        #expect(kept["delete-after"] == nil)
        #expect(kept["deletes"] == nil)
        #expect(kept["id"] != note.id.uuidString)
    }
}
