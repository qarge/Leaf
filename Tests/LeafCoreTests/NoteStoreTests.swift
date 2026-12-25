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

    // MARK: Unreadable files (audit DS-2)

    /// A store whose reads of note files fail while `failing` is set, like an I/O error or an iCloud file that
    /// cannot download.
    private static func storeWithFlakyReads(_ folder: TemporaryFolder) -> (NoteStore, OSAllocatedUnfairLock<Bool>) {
        let failing = OSAllocatedUnfairLock(initialState: false)
        let store = NoteStore(folder: folder.notes, recoveryFolder: folder.recovery) { [failing] url in
            if failing.withLock({ $0 }) { throw CocoaError(.fileReadUnknown) }
            return try Data(contentsOf: url)
        }
        return (store, failing)
    }

    @Test func aFileThatCannotBeReadIsNeverWrittenOver() async throws {
        let (store, failing) = Self.storeWithFlakyReads(folder)
        var note = try await store.createNote(untitledPrefix: "Untitled")
        note.body = "mine"
        note = try await store.save(note)
        try Data("theirs".utf8).write(to: note.url)  // a newer version from another Mac…
        failing.withLock { $0 = true }  // …that cannot be read right now

        note.body = "mine, edited"
        await #expect(throws: (any Error).self) { try await store.save(note) }
        #expect(try String(contentsOf: note.url, encoding: .utf8) == "theirs", "the version we never saw is kept")
        let journal = try Data(contentsOf: await store.journalURL(for: note.id))
        #expect(String(decoding: journal, as: UTF8.self).contains("mine, edited"), "and our text is in the journal")

        failing.withLock { $0 = false }
        note = try await store.save(note)  // once it reads again, the usual conflict handling runs
        #expect(try folder.markdownFiles().count == 2, "the other version is kept as a conflict copy")
    }

    @Test func recoveryDoesNotWriteOverAFileItCannotRead() async throws {
        let (store, failing) = Self.storeWithFlakyReads(folder)
        var note = try await store.createNote(untitledPrefix: "Untitled")
        note.body = "saved"
        note = try await store.save(note)
        try await store.writeJournal(.init(id: note.id, url: note.url, text: "journaled", base: nil))
        try Data("theirs".utf8).write(to: note.url)
        failing.withLock { $0 = true }

        let outcomes = try await store.recoverPendingSaves()
        #expect(outcomes.count == 1)
        guard case .notRecovered = outcomes.first else {
            Issue.record("\(outcomes)")
            return
        }
        #expect(try String(contentsOf: note.url, encoding: .utf8) == "theirs")
        #expect(try journaledTexts().contains { $0.contains("journaled") }, "the entry waits for the next launch")
    }

    /// One entry that cannot be recovered must not stop the others, nor be written over later (audit DS-3).
    @Test func aFailedRecoveryEntryIsKeptAndTheOthersStillRecover() async throws {
        let (store, failing) = Self.storeWithFlakyReads(folder)
        var stuck = try await store.createNote(untitledPrefix: "Untitled")
        stuck.body = "first"
        stuck = try await store.save(stuck)
        let other = folder.notes.appending(path: "Other.md")
        try await store.writeJournal(.init(id: stuck.id, url: stuck.url, text: "journaled", base: nil))
        try await store.writeJournal(.init(id: UUID(), url: other, text: "other text", base: nil))
        try Data("theirs".utf8).write(to: stuck.url)
        failing.withLock { $0 = true }  // the stuck note's file cannot be read; Other.md does not exist yet

        let outcomes = try await store.recoverPendingSaves()
        #expect(outcomes.contains(.restored(other)), "the other entry is recovered")
        #expect(try String(contentsOf: other, encoding: .utf8) == "other text")

        stuck.body = "typed after launch"
        await #expect(throws: (any Error).self) { try await store.save(stuck) }  // journals the new text
        let texts = try journaledTexts()
        #expect(texts.contains { $0.contains("journaled") }, "the unrecovered text is not written over")
        #expect(texts.contains { $0.contains("typed after launch") })
    }

    /// An entry that could not be recovered, nor parked under its own name, is still not written over by the note's
    /// next save.
    @Test func anEntryThatCouldNotBeParkedIsNotWrittenOver() async throws {
        let (store, failing) = Self.storeWithFlakyReads(folder)
        var note = try await store.createNote(untitledPrefix: "Untitled")
        note.body = "saved"
        note = try await store.save(note)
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
        var note = try await store.createNote(untitledPrefix: "Untitled")
        note.body = "saved"
        note = try await store.save(note)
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
        var note = try await store.createNote(untitledPrefix: "Untitled")
        note.body = "saved"
        note = try await store.save(note)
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
        var note = try await store.createNote(untitledPrefix: "Untitled")
        note.body = "saved"
        note = try await store.save(note)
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
        #expect(try String(contentsOf: note.url, encoding: .utf8) == "journaled")
    }

    /// When a note's newest entry cannot be read, its older parked ones wait with it: an older text never wins the
    /// note while the newest is out of reach.
    @Test func olderEntriesWaitWhenTheNewestCannotBeRead() async throws {
        var note = try await store.createNote(untitledPrefix: "Untitled")
        note.body = "on disk"
        note = try await store.save(note)
        let base = SHA256.hash(data: try Data(contentsOf: note.url)).hex
        try await store.writeJournal(.init(id: note.id, url: note.url, text: "older", base: base))
        let parked = folder.recovery.appending(path: "\(note.id.uuidString)-unrecovered-A.json")
        try FileManager.default.moveItem(at: await store.journalURL(for: note.id), to: parked)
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
        var note = try await store.createNote(untitledPrefix: "Untitled")
        note.body = "saved"
        note = try await store.save(note)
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
        var note = try await store.createNote(untitledPrefix: "Untitled")
        note.body = "saved"
        note = try await store.save(note)
        try await store.writeJournal(.init(id: note.id, url: note.url, text: "journaled", base: nil))
        let entry = await store.journalURL(for: note.id)
        try FileManager.default.setAttributes([.posixPermissions: 0o000], ofItemAtPath: entry.path)
        defer { restorePermissions(of: entry.path) }

        do {
            _ = try await store.archive(note)
            Issue.record("the note moved")
        } catch {
            #expect(error.localizedDescription.contains(entry.path), "\(error.localizedDescription)")
        }
        #expect(FileManager.default.fileExists(atPath: note.url.path))
    }

    /// When an entry was parked and the note was typed in afterwards, the newer text wins the note and the parked one
    /// is kept beside it, never the other way round (review RV-3).
    @Test func theNewestJournaledTextWinsOverAParkedOne() async throws {
        let (store, failing) = Self.storeWithFlakyReads(folder)
        var note = try await store.createNote(untitledPrefix: "Untitled")
        note.body = "on disk"
        note = try await store.save(note)
        let base = SHA256.hash(data: try Data(contentsOf: note.url)).hex
        try await store.writeJournal(.init(id: note.id, url: note.url, text: "older", base: base))
        failing.withLock { $0 = true }
        _ = try await store.recoverPendingSaves()  // parks "older"
        try await store.writeJournal(.init(id: note.id, url: note.url, text: "newer", base: base))

        let outcomes = try await NoteStore(folder: folder.notes, recoveryFolder: folder.recovery).recoverPendingSaves()
        #expect(try String(contentsOf: note.url, encoding: .utf8) == "newer", "\(outcomes)")
        let copies = try folder.markdownFiles().filter { $0 != note.url }
        #expect(copies.count == 1, "the older text is kept as a copy")
        #expect(try copies.first.map { try String(contentsOf: $0, encoding: .utf8) }?.contains("older") == true)
    }

    /// Review RV-3, continued: of several parked entries for one note, the newest wins the note; their names are
    /// random, so their order must come from their dates.
    @Test func theNewestOfSeveralParkedEntriesWins() async throws {
        var note = try await store.createNote(untitledPrefix: "Untitled")
        note.body = "on disk"
        note = try await store.save(note)
        let base = SHA256.hash(data: try Data(contentsOf: note.url)).hex
        func park(_ text: String, as name: String, secondsAgo: Double) async throws {
            try await store.writeJournal(.init(id: note.id, url: note.url, text: text, base: base))
            let parked = folder.recovery.appending(path: "\(note.id.uuidString)-unrecovered-\(name).json")
            try FileManager.default.moveItem(at: await store.journalURL(for: note.id), to: parked)
            try FileManager.default.setAttributes(
                [.modificationDate: Date(timeIntervalSinceNow: -secondsAgo)], ofItemAtPath: parked.path)
        }
        try await park("newer", as: "B", secondsAgo: 10)  // "A" sorts first by name, but is older
        try await park("older", as: "A", secondsAgo: 100)

        _ = try await NoteStore(folder: folder.notes, recoveryFolder: folder.recovery).recoverPendingSaves()
        #expect(try String(contentsOf: note.url, encoding: .utf8) == "newer")
    }

    /// When a parked entry's date cannot be read, which entry is newest is unknown: none is taken by a guess, so an
    /// older text never wins the note. They wait for the next launch.
    @Test func parkedEntriesWithoutADateWaitForTheNextLaunch() async throws {
        var note = try await store.createNote(untitledPrefix: "Untitled")
        note.body = "on disk"
        note = try await store.save(note)
        let base = SHA256.hash(data: try Data(contentsOf: note.url)).hex
        func park(_ text: String, as name: String, secondsAgo: Double) async throws {
            try await store.writeJournal(.init(id: note.id, url: note.url, text: text, base: base))
            let parked = folder.recovery.appending(path: "\(note.id.uuidString)-unrecovered-\(name).json")
            try FileManager.default.moveItem(at: await store.journalURL(for: note.id), to: parked)
            try FileManager.default.setAttributes(
                [.modificationDate: Date(timeIntervalSinceNow: -secondsAgo)], ofItemAtPath: parked.path)
        }
        try await park("newer", as: "B", secondsAgo: 10)
        try await park("older", as: "A", secondsAgo: 100)
        let before = try Data(contentsOf: note.url)

        let relaunched = NoteStore(
            folder: folder.notes, recoveryFolder: folder.recovery, readFile: { try Data(contentsOf: $0) },
            entryDate: { url in
                if url.lastPathComponent.hasSuffix("-B.json") { throw CocoaError(.fileReadUnknown) }
                return try NoteStore.modificationDate(url)
            })
        await #expect(throws: (any Error).self) { try await relaunched.recoverPendingSaves() }
        #expect(try Data(contentsOf: note.url) == before, "no text won the note on a guess")
        #expect(try folder.journalFiles().count == 2, "both entries wait")
    }

    private func journaledTexts() throws -> [String] {
        try folder.recovery.items(options: []).map { String(decoding: try Data(contentsOf: $0), as: UTF8.self) }
    }

    // MARK: Basics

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
        var note = try await store.createNote(untitledPrefix: "Untitled")
        note.body = "v1"
        note = try await store.save(note)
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
        var note = try await store.createNote(untitledPrefix: "Untitled")
        note.body = "# Plan\none\ntwo\nthree"
        note = try await store.save(note)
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
        var note = try await store.createNote(untitledPrefix: "Untitled")
        note.body = "one\ntwo\nthree"
        note = try await store.save(note)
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
        var note = try await store.createNote(untitledPrefix: "Untitled")
        note.body = "mine"
        note = try await store.save(note)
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
        try FileManager.default.removeItem(at: try folder.markdownFiles().first { $0 != note.url }!)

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
        var note = try await store.createNote(untitledPrefix: "Untitled")
        note.body = "mine"
        note = try await store.save(note)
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
        var note = try await store.createNote(untitledPrefix: "Untitled")
        note.body = "mine"
        note = try await store.save(note)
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
        var note = try await store.createNote(untitledPrefix: "Untitled")
        note.body = "draft"
        note = try await store.save(note)
        note.body = " \n"
        note = try await store.save(note)
        #expect(try await store.deleteIfBlank(note))
        #expect(try folder.markdownFiles().isEmpty)
        #expect(try folder.journalFiles().isEmpty)
        #expect(await store.url(forNoteID: note.id) == nil)
    }

    @Test func notesWithAnythingWrittenAreKept() async throws {
        var note = try await store.createNote(untitledPrefix: "Untitled")
        note.body = "keep me"
        note = try await store.save(note)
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

    /// Another program may write the id in small letters: it is the same id.
    @Test func aNoteIsFoundByAnIDInSmallLetters() async throws {
        let id = UUID()
        let url = folder.notes.appending(path: "Plans.md")
        try Data("---\nid: \(id.uuidString.lowercased())\n---\n# Plans".utf8).write(to: url)

        #expect(await store.url(forNoteID: id)?.lastPathComponent == "Plans.md")
    }

    // MARK: Failures and recovery

    @Test func failedWriteKeepsJournalAndRecoveryRestoresText() async throws {
        var note = try await store.createNote(untitledPrefix: "Untitled")
        note.body = "saved"
        note = try await store.save(note)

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

    /// Audit DS-15 (the owner's choice): a notebook deleted or renamed outside Leaf while a note in it is open comes
    /// back with the note at the next save, instead of every save failing.
    @Test func aSaveMakesTheNotesFolderAgainWhenItWasRemoved() async throws {
        let notebook = try await store.createNotebook(named: "Work")
        var note = try await store.createNote(untitledPrefix: "Untitled", in: notebook)
        note.body = "first"
        note = try await store.save(note)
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
        var note = try await store.createNote(untitledPrefix: "Untitled")
        note.body = "done"
        note = try await store.save(note)
        try await store.writeJournal(.init(id: note.id, url: note.url, text: note.text.text, base: nil))

        let outcomes = try await store.recoverPendingSaves()
        #expect(outcomes == [.alreadySaved(note.url)])
        #expect(try folder.journalFiles().isEmpty)
    }

    @Test func recoveryKeepsBothVersionsWhenTheFileChangedElsewhere() async throws {
        var note = try await store.createNote(untitledPrefix: "Untitled")
        note.body = "base"
        note = try await store.save(note)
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
}
