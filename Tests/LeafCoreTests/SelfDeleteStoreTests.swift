// SPDX-License-Identifier: PolyForm-Noncommercial-1.0.0
// Copyright (c) 2026 qarge

import Foundation
import Testing

@testable import LeafCore

@Suite struct SelfDeleteStoreTests {
    let folder: TemporaryFolder
    let store: NoteStore
    let longAgo: Date

    init() throws {
        folder = try TemporaryFolder()
        store = NoteStore(folder: folder.notes, recoveryFolder: folder.recovery)
        longAgo = try #require(Calendar.current.date(from: DateComponents(year: 2026, month: 1, day: 1, hour: 12)))
    }

    @Test func choosingAPeriodKeepsTheModificationDate() async throws {
        let note = try await store.savedNote("# Scratch\nline")
        let old = Date(timeIntervalSince1970: 1_700_000_000)
        try FileManager.default.setAttributes([.modificationDate: old], ofItemAtPath: note.url.path)
        let changed = try await store.setSelfDelete(after: 7, for: note)
        let text = NoteText(parsing: try readString(changed.url))
        #expect(text["delete-after"] == "7")
        #expect(SelfDelete.date(of: text) != nil)
        let modified = try FileManager.default.attributesOfItem(atPath: changed.url.path)[.modificationDate] as? Date
        #expect(modified == old, "choosing is not an edit")
    }

    @Test func aDueNoteGoesToTheTrashAndTheRestStay() async throws {
        let due = try await store.setSelfDelete(after: 1, for: try await store.savedNote("# Due\nx"), today: longAgo)
        let fresh = try await store.setSelfDelete(after: 1, for: try await store.savedNote("# Fresh\nx"))
        var pinned = try await store.setSelfDelete(
            after: 1, for: try await store.savedNote("# Pinned\nx"), today: longAgo)
        pinned = try await store.setPinned(true, for: pinned)
        let plain = try await store.savedNote("# Plain\nx")

        #expect(try await store.trashIfDue(due.url) != nil)
        for note in [fresh, pinned, plain] { #expect(try await store.trashIfDue(note.url) == nil) }
        #expect(Set(await store.summaries().map(\.title)) == ["Fresh", "Pinned", "Plain"])
        #expect(await store.summaries(in: store.trashFolder).map(\.title) == ["Due"])
    }

    @Test func theArchiveIsNeverTouched() async throws {
        let note = try await store.setSelfDelete(after: 1, for: try await store.savedNote("# Old\nx"), today: longAgo)
        let archived = try await store.archive(note)
        #expect(try await store.trashIfDue(archived) == nil)
        #expect(FileManager.default.fileExists(atPath: archived.path))
    }

    /// Another archive was chosen since: the notes stay where they were archived, inside the notes folder a notebook as
    /// any other in the gallery.
    @Test(arguments: ["Archive", "Old archive"])
    func anArchiveUsedBeforeIsNeverTouched(name: String) async throws {
        let before = NoteStore(
            folder: folder.notes, recoveryFolder: folder.recovery, archiveFolder: folder.notes.appending(path: name))
        let note = try await before.setSelfDelete(after: 1, for: try await before.savedNote("# Old\nx"), today: longAgo)
        let archived = try await before.archive(note)
        let now = NoteStore(
            folder: folder.notes, recoveryFolder: folder.recovery, archiveFolder: folder.url.appending(path: "New"),
            pastArchives: name == "Archive" ? [] : [before.archiveFolder])
        #expect(await now.allSummaries().map(\.title) == ["Old"], "it shows, so the check comes to it")
        #expect(try await now.trashIfDue(archived) == nil)
        #expect(FileManager.default.fileExists(atPath: archived.path))
    }

    /// An archive chosen once that is the notes folder, or holds it, makes no note in there an archived one.
    @Test(arguments: ["notes", "."])
    func anArchiveAroundTheNotesKeepsNoNote(path: String) async throws {
        let around = folder.url.appending(path: path, directoryHint: .isDirectory)
        let store = NoteStore(
            folder: folder.notes, recoveryFolder: folder.recovery, archiveFolder: folder.notes.appending(path: "New"),
            pastArchives: [around, folder.notes.appending(path: "Old archive")])
        let work = try await store.createNotebook(named: "Work")
        for notebook in [folder.notes, work, folder.notes.appending(path: "Old archive")] {
            let note = try await store.setSelfDelete(
                after: 1, for: try await store.savedNote("# Old\nx", in: notebook), today: longAgo)
            let isArchived = notebook.lastPathComponent == "Old archive"
            let trashed = try await store.trashIfDue(note.url)
            #expect((trashed == nil) == isArchived, "\(notebook.lastPathComponent)")
        }
        guard path == "." else { return }
        let beside = try await store.setSelfDelete(
            after: 1, for: try await store.savedNote("# Old\nx", in: around), today: longAgo)
        #expect(try await store.trashIfDue(beside.url) == nil, "archived beside the notes folder")
    }

    @Test func puttingANoteBackGivesItItsFullPeriodAgain() async throws {
        let note = try await store.setSelfDelete(after: 7, for: try await store.savedNote("# Back\nx"), today: longAgo)
        let trashed = try #require(try await store.trashIfDue(note.url))
        let back = try await store.restoreFromTrash(trashed, untitledPrefix: "Untitled")
        let date = try #require(SelfDelete.date(of: NoteText(parsing: try readString(back))))
        #expect(date > Date(), "a week from now, not in the past")
        #expect(try await store.trashIfDue(back) == nil)
    }

    /// A note put back whose new period cannot be written stays in the trash, and the caller hears why: it never
    /// comes back still due, for the next check to send it to the trash again.
    @Test func aNoteThatCannotBeRenewedStaysInTheTrash() async throws {
        let note = try await store.setSelfDelete(after: 7, for: try await store.savedNote("# Back\nx"), today: longAgo)
        let trashed = try #require(try await store.trashIfDue(note.url))
        let recovery = folder.recovery.path
        try FileManager.default.setAttributes([.posixPermissions: 0o555], ofItemAtPath: recovery)  // no save can write
        defer { restorePermissions(of: recovery) }

        await #expect(throws: (any Error).self) {
            try await store.restoreFromTrash(trashed, untitledPrefix: "Untitled")
        }
        try FileManager.default.setAttributes([.posixPermissions: 0o755], ofItemAtPath: recovery)
        #expect(FileManager.default.fileExists(atPath: trashed.path), "it stays in the trash")
        #expect(await store.summaries().isEmpty, "nothing still due came back")
    }

    @Test func summariesCarryTheChoiceAndTheDay() async throws {
        _ = try await store.setSelfDelete(after: 30, for: try await store.savedNote("# Month\nx"))
        let summary = try #require(await store.summaries().first)
        #expect(summary.deleteAfter == 30)
        #expect(summary.deletes != nil)
    }

    @Test func aNoteHoldingOnlyLeafsKeysIsBlank() {
        let text = NoteText(parsing: "---\nid: 1\ndelete-after: 7\ndeletes: 2026-10-22\n---\n\n")
        #expect(text.isBlank(allowingKeys: NoteStore.ownKeys))
    }

    /// The other version kept as a conflict copy is kept for good: it never trashes itself.
    @Test func aConflictCopyDoesNotDeleteItself() async throws {
        var note = try await store.setSelfDelete(after: 1, for: try await store.savedNote("# Scratch\nv1"))
        try Data("---\nid: \(note.id.uuidString)\ndelete-after: 1\ndeletes: 2026-01-02\n---\n# Scratch\nother".utf8)
            .write(to: note.url)
        note.body = "# Scratch\nv2"
        note = try await store.save(note)
        let copies = try folder.markdownFiles().filter { $0.lastPathComponent.contains("(conflict ") }
        #expect(copies.count == 1)
        let copy = NoteText(parsing: try readString(copies[0]))
        #expect(copy.body == "# Scratch\nother")
        #expect(copy["delete-after"] == nil && copy["deletes"] == nil)
    }
}
