// SPDX-License-Identifier: PolyForm-Noncommercial-1.0.0
// Copyright (c) 2026 qarge

import CryptoKit
import Foundation
import Testing

@testable import LeafCore

@Suite struct ArchiveTests {
    let folder: TemporaryFolder
    let store: NoteStore
    let day = try! Date("2026-09-18T12:00:00Z", strategy: .iso8601)

    init() throws {
        folder = try TemporaryFolder()
        store = NoteStore(folder: folder.notes, recoveryFolder: folder.recovery)
    }

    private func savedNote(_ body: String) async throws -> Note {
        var note = try await store.createNote(untitledPrefix: "Untitled")
        note.body = body
        note = try await store.save(note)
        return try await store.renameToMatchTitle(note, untitledPrefix: "Untitled")
    }

    @Test func archivingMovesTheFileIntoArchiveWithTheDate() async throws {
        let note = try await savedNote("# Groceries\nmilk 🥛")
        let before = try Data(contentsOf: note.url)

        let archived = try await store.archive(note, now: day)

        #expect(archived.lastPathComponent == "Groceries 2026-09-18.md")
        #expect(archived.deletingLastPathComponent().lastPathComponent == "Archive")
        #expect(try Data(contentsOf: archived) == before, "the file moves byte for byte")
        #expect(try folder.markdownFiles().isEmpty, "nothing is left in the notes folder")
        #expect(await store.summaries().isEmpty)
        #expect(await store.summaries(in: store.archiveFolder).map(\.title) == ["Groceries"])
    }

    /// Audit DS-8: a journal entry left behind must follow the file when it moves, not bring a copy of the
    /// note back at its old place. Its text is still recovered, into the file where it now is.
    @Test(arguments: ["archive", "trash", "rename"])
    func aLeftoverJournalEntryFollowsTheMovedFile(move: String) async throws {
        var note = try await savedNote("# Groceries\nmilk")
        let disk = try Data(contentsOf: note.url)
        try await store.writeJournal(
            .init(
                id: note.id, url: note.url, text: String(decoding: disk, as: UTF8.self) + "\neggs",
                base: SHA256.hash(data: disk).hex))
        let moved: URL
        switch move {
        case "archive": moved = try await store.archive(note, now: day)
        case "trash": moved = try await store.moveToTrash(note.url)
        default:
            note.body = "# Shopping\nmilk"
            note = try await store.save(note)  // the save itself clears the entry, so write it again
            try await store.writeJournal(
                .init(
                    id: note.id, url: note.url, text: note.text.text + "\neggs",
                    base: SHA256.hash(data: try Data(contentsOf: note.url)).hex))
            moved = try await store.renameToMatchTitle(note, untitledPrefix: "Untitled").url
        }
        let fresh = NoteStore(folder: folder.notes, recoveryFolder: folder.recovery)
        let outcomes = try await fresh.recoverPendingSaves()
        #expect(outcomes == [.restored(moved)], "\(outcomes)")
        #expect(try String(contentsOf: moved, encoding: .utf8).hasSuffix("eggs"))
        let left = try folder.markdownFiles().filter { $0.standardizedFileURL != moved.standardizedFileURL }
        #expect(left.isEmpty, "no copy comes back at the old place: \(left)")
    }

    @Test func aSecondArchiveOfTheSameNameGetsASuffix() async throws {
        _ = try await store.archive(try await savedNote("Groceries\none"), now: day)
        let second = try await store.archive(try await savedNote("Groceries\ntwo"), now: day)
        #expect(second.lastPathComponent == "Groceries 2026-09-18 2.md")
    }

    @Test func archivedNotesKeepTheirDatedName() async throws {
        let archived = try await store.archive(try await savedNote("Groceries\nmilk"), now: day)
        var note = try await store.open(archived)
        note.body = "Shopping\nmilk"
        note = try await store.save(note)
        note = try await store.renameToMatchTitle(note, untitledPrefix: "Untitled")
        #expect(
            note.url.lastPathComponent == "Groceries 2026-09-18.md", "only notes in the notes folder follow their title"
        )
    }

    @Test func archiveCanLiveInAFolderOfItsOwn() async throws {
        let elsewhere = folder.url.appending(path: "Old notes")
        let store = NoteStore(folder: folder.notes, recoveryFolder: folder.recovery, archiveFolder: elsewhere)
        var note = try await store.createNote(untitledPrefix: "Untitled")
        note.body = "Groceries"
        note = try await store.save(note)
        let archived = try await store.archive(note, now: day)
        #expect(archived.deletingLastPathComponent().resolvingSymlinksInPath() == elsewhere.resolvingSymlinksInPath())
        #expect(try await store.unarchive(archived, untitledPrefix: "Untitled").lastPathComponent == "Groceries.md")
    }

    @Test func unarchivingMovesItBackUnderItsTitle() async throws {
        let archived = try await store.archive(try await savedNote("Groceries\nmilk"), now: day)
        let back = try await store.unarchive(archived, untitledPrefix: "Untitled")
        #expect(back.lastPathComponent == "Groceries.md")
        #expect(back.deletingLastPathComponent().resolvingSymlinksInPath() == folder.notes.resolvingSymlinksInPath())
        #expect(try readString(back).hasSuffix("Groceries\nmilk"))
        #expect(await store.summaries(in: store.archiveFolder).isEmpty)
    }
}
