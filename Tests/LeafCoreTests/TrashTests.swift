// SPDX-License-Identifier: PolyForm-Noncommercial-1.0.0
// Copyright (c) 2026 <OWNER>

import Foundation
import Testing

@testable import LeafCore

@Suite struct TrashTests {
    let folder: TemporaryFolder
    let store: NoteStore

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

    @Test func trashedNotesMoveIntoTheHiddenTrashFolder() async throws {
        let note = try await savedNote("# Old plan\nsteps")
        let before = try Data(contentsOf: note.url)

        let trashed = try await store.moveToTrash(note.url)

        #expect(trashed.deletingLastPathComponent().lastPathComponent == ".trash")
        #expect(try Data(contentsOf: trashed) == before, "the file moves byte for byte")
        #expect(await store.summaries().isEmpty)
        #expect(await store.summaries(in: store.trashFolder).map(\.title) == ["Old plan"])
    }

    @Test func putBackReturnsTheNoteUnderItsTitle() async throws {
        let trashed = try await store.moveToTrash(try await savedNote("Old plan\nsteps").url)
        let back = try await store.restoreFromTrash(trashed, untitledPrefix: "Untitled")
        #expect(back.lastPathComponent == "Old plan.md")
        #expect(await store.summaries(in: store.trashFolder).isEmpty)
    }

    @Test func deletingForeverOnlyWorksInsideTheTrash() async throws {
        let note = try await savedNote("Keep me")
        await #expect(throws: NoteStoreError.notInTrash(note.url)) { try await store.deleteForever(note.url) }
        #expect(FileManager.default.fileExists(atPath: note.url.path), "a note outside the trash is never deleted")

        let trashed = try await store.moveToTrash(note.url)
        try await store.deleteForever(trashed)
        #expect(!FileManager.default.fileExists(atPath: trashed.path))
    }

    @Test func emptyingTheTrashRemovesOnlyWhatIsOldEnough() async throws {
        _ = try await store.moveToTrash(try await savedNote("One").url)
        _ = try await store.moveToTrash(try await savedNote("Two").url)

        #expect(try await store.emptyTrash(trashedBefore: Date(timeIntervalSinceNow: -3600)) == 0)
        #expect(await store.summaries(in: store.trashFolder).count == 2)
        #expect(try await store.emptyTrash() == 2)
        #expect(await store.summaries(in: store.trashFolder).isEmpty)
    }
}
