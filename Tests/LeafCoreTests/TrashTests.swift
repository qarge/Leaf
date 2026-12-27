// SPDX-License-Identifier: PolyForm-Noncommercial-1.0.0
// Copyright (c) 2026 qarge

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

    /// A note of another notes folder (a gallery still showing the folder left in Settings) is never moved into this
    /// store's trash, archive or notebooks: the trash empties itself, and the note would be gone from both folders.
    @Test func aNoteOfAnotherFolderIsNeverMovedIntoThisOne() async throws {
        let note = try await store.savedNote("# Elsewhere\nkept")
        let other = try TemporaryFolder()
        let otherStore = NoteStore(folder: other.notes, recoveryFolder: other.recovery)
        let notebook = try await otherStore.createNotebook(named: "Work")

        await #expect(throws: NoteStoreError.notInStore(note.url)) { try await otherStore.moveToTrash(note.url) }
        await #expect(throws: NoteStoreError.notInStore(note.url)) {
            try await otherStore.move(note.url, toNotebook: notebook)
        }
        await #expect(throws: NoteStoreError.notInStore(note.url)) { try await otherStore.archive(note) }
        #expect(FileManager.default.fileExists(atPath: note.url.path), "the note stays where it is")

        // Put back from this folder's trash by the other store: refused before the file is opened or written, though
        // a self-deleting note put back is renewed, which writes it.
        let trashed = try await store.moveToTrash(note.url)
        try Data("---\nid: \(note.id.uuidString)\ndelete-after: 7\ndeletes: 2026-01-02\n---\n# Elsewhere\nkept".utf8)
            .write(to: trashed)
        let before = try Data(contentsOf: trashed)
        await #expect(throws: NoteStoreError.notInStore(trashed)) {
            try await otherStore.restoreFromTrash(trashed, untitledPrefix: "Untitled")
        }
        await #expect(throws: NoteStoreError.notInStore(trashed)) {
            try await otherStore.unarchive(trashed, untitledPrefix: "Untitled")
        }
        #expect(try Data(contentsOf: trashed) == before, "nothing is written into it")
    }

    @Test func trashedNotesMoveIntoTheHiddenTrashFolder() async throws {
        let note = try await store.savedNote("# Old plan\nsteps")
        let before = try Data(contentsOf: note.url)

        let trashed = try await store.moveToTrash(note.url)

        #expect(trashed.deletingLastPathComponent().lastPathComponent == ".trash")
        #expect(try Data(contentsOf: trashed) == before, "the file moves byte for byte")
        #expect(await store.summaries().isEmpty)
        #expect(await store.summaries(in: store.trashFolder).map(\.title) == ["Old plan"])
    }

    /// Back, a reminder's click and a link open what this finds: opened from the trash, a note would be written there and
    /// go with it.
    @Test func aNoteInTheTrashIsNotFoundByItsID() async throws {
        let loose = try await store.savedNote("# One")
        let stacked = try await store.savedNote("# Two", in: try await store.createNotebook(named: "Work"))
        for note in [loose, stacked] {
            let trashed = try await store.moveToTrash(note.url)
            #expect(await store.url(forNoteID: note.id) == nil)
            let back = try await store.restoreFromTrash(trashed, untitledPrefix: "Untitled")
            #expect(await store.url(forNoteID: note.id)?.isSameFile(as: back) == true, "found again once it is back")
        }
    }

    /// Some volumes (network shares, some external disks) keep no "added to folder" date, and the modification date of
    /// an old note would make it look trashed long ago. The trash date is stamped on the file (audit DS-7).
    @Test func theTrashDateIsStampedWhenANoteIsTrashed() async throws {
        let note = try await store.savedNote("an old note")
        let old = Date(timeIntervalSinceNow: -40 * .day)
        try FileManager.default.setAttributes([.modificationDate: old], ofItemAtPath: note.url.path)
        let start = Date(timeIntervalSinceNow: -1)
        let trashed = try await store.moveToTrash(note.url)

        let stamp = try #require(NoteStore.trashStamp(of: trashed), "the date is stamped")
        #expect(stamp >= start)
        #expect(NoteStore.trashedDate(stamp: stamp, added: nil, modified: old) == stamp, "the stamp wins")
        #expect(
            NoteStore.trashedDate(stamp: nil, added: nil, modified: old) == old,
            "files trashed before stay as they were")
        let modified = try FileManager.default.attributesOfItem(atPath: trashed.path)[.modificationDate] as? Date
        #expect(modified.map { abs($0.timeIntervalSince(old)) < 1 } == true, "the note's own date is untouched")
        #expect(try await store.emptyTrash(trashedBefore: Date(timeIntervalSinceNow: -30 * .day)) == 0)
    }

    /// A note in another encoding has no title Leaf can read, but it must still come out of the trash (and the
    /// archive), under its own name and byte for byte, instead of waiting there until the trash is emptied
    /// (audit DS-13).
    @Test func aFileThatIsNotUTF8TextComesBackUnderItsOwnName() async throws {
        let latin1 = Data([0x23, 0x20, 0x43, 0x61, 0x66, 0xE9, 0x0A])  // "# Café" in Latin-1
        let file = folder.notes.appending(path: "Café notes.md")
        try latin1.write(to: file)
        let other = try await store.savedNote("# Other\ntext")
        let trashed = try await store.moveToTrash(file)
        _ = try await store.moveToTrash(other.url)

        #expect(try await store.restoreAll(untitledPrefix: "Untitled") == 2, "every note goes back")

        let back = folder.notes.appending(path: "Café notes.md")
        #expect(try Data(contentsOf: back) == latin1)
        #expect(!FileManager.default.fileExists(atPath: trashed.path))
        #expect(try folder.markdownFiles().map(\.lastPathComponent) == ["Café notes.md", "Other.md"])
    }

    /// Review of 2026-10-01: naming a note after its title must not stop it from moving. A file that cannot be read at
    /// all (no permission, an iCloud file that will not download) comes back too, under its own name.
    @Test func aFileThatCannotBeReadComesBackUnderItsOwnName() async throws {
        let file = folder.notes.appending(path: "Locked.md")
        try Data("# Locked".utf8).write(to: file)
        let trashed = try await store.moveToTrash(file)
        try FileManager.default.setAttributes([.posixPermissions: 0o000], ofItemAtPath: trashed.path)
        let back = folder.notes.appending(path: "Locked.md")
        defer { restorePermissions(of: back.path) }

        _ = try await store.restoreFromTrash(trashed, untitledPrefix: "Untitled")

        try FileManager.default.setAttributes([.posixPermissions: 0o644], ofItemAtPath: back.path)
        #expect(try readString(back) == "# Locked")
    }

    /// A note put back loses its trash date, so a later trip into the trash by another way (another Mac with an older
    /// Leaf) is not taken for an old one and deleted at once (review RV-6).
    @Test func puttingANoteBackRemovesItsTrashDate() async throws {
        let note = try await store.savedNote("# Back again")
        let trashed = try await store.moveToTrash(note.url)
        #expect(NoteStore.trashStamp(of: trashed) != nil)
        let back = try await store.restoreFromTrash(trashed, untitledPrefix: "Untitled")
        #expect(NoteStore.trashStamp(of: back) == nil)
    }

    @Test func putBackReturnsTheNoteUnderItsTitle() async throws {
        let trashed = try await store.moveToTrash(try await store.savedNote("Old plan\nsteps").url)
        let back = try await store.restoreFromTrash(trashed, untitledPrefix: "Untitled")
        #expect(back.lastPathComponent == "Old plan.md")
        #expect(await store.summaries(in: store.trashFolder).isEmpty)
    }

    @Test func deletingForeverOnlyWorksInsideTheTrash() async throws {
        let note = try await store.savedNote("Keep me")
        await #expect(throws: NoteStoreError.notInTrash(note.url)) { try await store.deleteForever(note.url) }
        #expect(FileManager.default.fileExists(atPath: note.url.path), "a note outside the trash is never deleted")

        let trashed = try await store.moveToTrash(note.url)
        try await store.deleteForever(trashed)
        #expect(!FileManager.default.fileExists(atPath: trashed.path))
    }

    @Test func emptyingTheTrashRemovesOnlyWhatIsOldEnough() async throws {
        _ = try await store.moveToTrash(try await store.savedNote("One").url)
        _ = try await store.moveToTrash(try await store.savedNote("Two").url)

        #expect(try await store.emptyTrash(trashedBefore: Date(timeIntervalSinceNow: -3600)) == 0)
        #expect(await store.summaries(in: store.trashFolder).count == 2)
        #expect(try await store.emptyTrash() == 2)
        #expect(await store.summaries(in: store.trashFolder).isEmpty)
    }
}
