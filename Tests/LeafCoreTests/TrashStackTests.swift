// SPDX-License-Identifier: PolyForm-Noncommercial-1.0.0
// Copyright (c) 2026 qarge

import Foundation
import Testing

@testable import LeafCore

/// ADR-0014: a note trashed from a notebook lies in a folder of that name in the trash, a stack, and goes back there.
@Suite struct TrashStackTests {
    let folder: TemporaryFolder
    let store: NoteStore

    init() throws {
        folder = try TemporaryFolder()
        store = NoteStore(folder: folder.notes, recoveryFolder: folder.recovery)
    }

    private func savedNote(_ body: String, in notebook: URL? = nil) async throws -> Note {
        var note = try await store.createNote(untitledPrefix: "Untitled", in: notebook)
        note.body = body
        note = try await store.save(note)
        return try await store.renameToMatchTitle(note, untitledPrefix: "Untitled")
    }

    private func name(_ url: URL) -> String { url.resolvingSymlinksInPath().lastPathComponent }
    private func place(_ url: URL) -> String { name(url.deletingLastPathComponent()) }
    private func exists(_ url: URL) -> Bool { FileManager.default.fileExists(atPath: url.path) }

    @Test func aNoteFromANotebookGoesIntoItsStack() async throws {
        let work = try await store.createNotebook(named: "Work")
        let note = try await savedNote("# Plan", in: work)
        let before = try Data(contentsOf: note.url)

        let trashed = try await store.moveToTrash(note.url)
        #expect(place(trashed) == "Work")
        #expect(place(trashed.deletingLastPathComponent()) == ".trash")
        #expect(try Data(contentsOf: trashed) == before, "the file moves byte for byte")
        #expect(NoteStore.trashStamp(of: trashed) != nil)
        #expect(await name(store.current(note).url) == "Plan.md", "the store knows where it went")

        let loose = try await store.moveToTrash(try await savedNote("# Loose").url)
        #expect(place(loose) == ".trash", "a note from the notes folder itself stays loose")
        #expect(store.trashStacks().map { name($0.url) } == ["Work"])
        #expect(await store.summaries(in: store.trashFolder).map(\.title) == ["Loose"], "stacks are not loose notes")
        #expect(await store.summaries(in: store.trashStacks()[0].url).map(\.title) == ["Plan"])
        #expect(store.notebooks().map(name) == ["Work"], "the notebook itself stays")
    }

    @Test func stacksComeNewestFirst() async throws {
        let work = try await store.createNotebook(named: "Work")
        let home = try await store.createNotebook(named: "Home")
        let old = try await store.moveToTrash(try await savedNote("# Old", in: home).url)
        _ = try await store.moveToTrash(try await savedNote("# New", in: work).url)
        NoteStore.stampTrashDate(on: old, now: Date(timeIntervalSinceNow: -86_400))
        #expect(store.trashStacks().map { name($0.url) } == ["Work", "Home"])
    }

    @Test func aStackedNoteGoesBackToItsNotebookMadeAgainOrToAllNotes() async throws {
        let work = try await store.createNotebook(named: "Work")
        let one = try await store.moveToTrash(try await savedNote("# One", in: work).url)
        let two = try await store.moveToTrash(try await savedNote("# Two", in: work).url)
        let stack = one.deletingLastPathComponent()
        try FileManager.default.removeItem(at: work)  // the notebook is gone meanwhile

        let back = try await store.restoreFromTrash(one, untitledPrefix: "Untitled")
        #expect(place(back) == "Work", "into its notebook, made again")
        #expect(NoteStore.trashStamp(of: back) == nil)
        #expect(store.notebooks().map(name) == ["Work"])
        #expect(exists(stack), "the stack still holds Two")

        let loose = try await store.restoreFromTrash(two, returnsToNotebook: false, untitledPrefix: "Untitled")
        #expect(place(loose) == name(folder.notes), "into the notes folder itself")
        #expect(!exists(stack), "an emptied stack is removed")
    }

    @Test func aWholeStackGoesBackIntoANotebookThatStillExists() async throws {
        let work = try await store.createNotebook(named: "Work")
        _ = try await savedNote("# One", in: work)
        _ = try await store.moveToTrash(try await savedNote("# One", in: work).url)  // a second "One"
        _ = try await store.moveToTrash(try await savedNote("# Two", in: work).url)
        let stack = try #require(store.trashStacks().first)

        let notebook = try await store.restoreStack(stack.url, untitledPrefix: "Untitled")
        #expect(name(notebook) == "Work")
        #expect(await store.summaries(in: work).map { name($0.url) }.sorted() == ["One 2.md", "One.md", "Two.md"])
        #expect(store.trashStacks().isEmpty)
    }

    @Test func restoreAllPutsEveryNoteBackWhereItCameFrom() async throws {
        let work = try await store.createNotebook(named: "Work")
        _ = try await store.moveToTrash(try await savedNote("# Stacked", in: work).url)
        _ = try await store.moveToTrash(try await savedNote("# Loose").url)

        #expect(try await store.restoreAll(untitledPrefix: "Untitled") == 2)
        #expect(await store.summaries().map(\.title) == ["Loose"])
        #expect(await store.summaries(in: work).map(\.title) == ["Stacked"])
        #expect(await store.summaries(in: store.trashFolder).isEmpty)
        #expect(store.trashStacks().isEmpty)
    }

    @Test func notesInAStackAreDeletedForeverOneByOneOrTogether() async throws {
        let work = try await store.createNotebook(named: "Work")
        let one = try await store.moveToTrash(try await savedNote("# One", in: work).url)
        let two = try await store.moveToTrash(try await savedNote("# Two", in: work).url)
        try await store.deleteForever(one)
        #expect(!exists(one))
        #expect(exists(two))

        let home = try await store.createNotebook(named: "Home")
        _ = try await store.moveToTrash(try await savedNote("# Three", in: home).url)
        let homeStack = try #require(store.trashStacks().first { name($0.url) == "Home" })
        try Data("keep".utf8).write(to: homeStack.url.appending(path: "photo.jpg"))
        try await store.deleteStack(homeStack.url)
        #expect(await store.summaries(in: homeStack.url).isEmpty)
        #expect(exists(homeStack.url.appending(path: "photo.jpg")), "a file that is not a note stays, with its folder")

        try await store.deleteForever(two)
        #expect(store.trashStacks().map { name($0.url) } == ["Home"], "the emptied Work stack is gone")
        let note = try await savedNote("# Outside", in: work)
        await #expect(throws: NoteStoreError.notInTrash(note.url)) { try await store.deleteForever(note.url) }
        await #expect(throws: NoteStoreError.self) { try await store.deleteStack(work) }
    }

    @Test func emptyingTheTrashLooksIntoStacks() async throws {
        let work = try await store.createNotebook(named: "Work")
        _ = try await store.moveToTrash(try await savedNote("# One", in: work).url)
        _ = try await store.moveToTrash(try await savedNote("# Two").url)

        #expect(try await store.emptyTrash(trashedBefore: Date(timeIntervalSinceNow: -3600)) == 0)
        #expect(store.trashStacks().count == 1)
        #expect(try await store.emptyTrash() == 2)
        #expect(store.trashStacks().isEmpty)
        #expect(exists(work), "the notebook itself is left alone")
    }

    /// Nothing was done, so none of them may answer as if it was.
    @Test func aFolderThatCannotBeListedIsAnErrorNotAnEmptyOne() async throws {
        let work = try await store.createNotebook(named: "Work")
        let note = try await store.moveToTrash(try await savedNote("# One", in: work).url)
        let stack = note.deletingLastPathComponent()
        for locked in [stack, store.trashFolder] {
            try FileManager.default.setAttributes([.posixPermissions: 0o300], ofItemAtPath: locked.path)
            await #expect(throws: CocoaError.self) { try await store.emptyTrash() }
            await #expect(throws: CocoaError.self) { try await store.restoreAll(untitledPrefix: "Untitled") }
            if locked == stack {
                await #expect(throws: CocoaError.self) { try await store.deleteStack(stack) }
                await #expect(throws: CocoaError.self) {
                    try await store.restoreStack(stack, untitledPrefix: "Untitled")
                }
            }
            try FileManager.default.setAttributes([.posixPermissions: 0o755], ofItemAtPath: locked.path)
        }
        #expect(exists(note))
        #expect(try await store.emptyTrash() == 1)
        #expect(try await store.emptyTrash() == 0, "no trash, or an empty one, is no error")
    }

    @Test func aStackThatCannotBeListedMakesNoNotebook() async throws {
        let work = try await store.createNotebook(named: "Work")
        let note = try await store.moveToTrash(try await savedNote("# One", in: work).url)
        let stack = note.deletingLastPathComponent()
        try FileManager.default.removeItem(at: work)
        try FileManager.default.setAttributes([.posixPermissions: 0o300], ofItemAtPath: stack.path)
        defer { restorePermissions(of: stack.path) }

        await #expect(throws: CocoaError.self) { try await store.restoreStack(stack, untitledPrefix: "Untitled") }

        #expect(!exists(work))
    }

    /// Whatever lies there is not Leaf's to delete, as `coordinatedMove` moves nothing out of it.
    @Test func nothingIsDeletedThroughATrashThatIsALinkOutOfTheNotes() async throws {
        let outside = try TemporaryFolder()
        let loose = outside.notes.appending(path: "Loose.md")
        let stacked = outside.notes.appending(path: "Work/Plan.md")
        try FileManager.default.createDirectory(
            at: stacked.deletingLastPathComponent(), withIntermediateDirectories: true)
        for file in [loose, stacked] { try Data("# Mine".utf8).write(to: file) }
        try FileManager.default.createSymbolicLink(at: store.trashFolder, withDestinationURL: outside.notes)

        await #expect(throws: NoteStoreError.self) { try await store.emptyTrash() }
        await #expect(throws: NoteStoreError.self) { try await store.deleteForever(loose) }
        await #expect(throws: NoteStoreError.self) { try await store.deleteStack(stacked.deletingLastPathComponent()) }
        #expect(exists(loose) && exists(stacked))
    }

    @Test func deletingOnlyANotebookKeepsItsNotesInAllNotes() async throws {
        let work = try await store.createNotebook(named: "Work")
        let note = try await savedNote("# Plan\nsea", in: work)
        let before = try Data(contentsOf: note.url)
        _ = try await savedNote("# Plan\nanother")  // the name is taken in the notes folder

        #expect(try await store.deleteNotebook(work, keepsNotes: true))
        #expect(!exists(work))
        #expect(await store.summaries().map { name($0.url) }.sorted() == ["Plan 2.md", "Plan.md"])
        #expect(
            try await Data(contentsOf: store.current(note).url) == before, "moved byte for byte, and the store knows")
        #expect(await store.summaries(in: store.trashFolder).isEmpty)
        #expect(store.trashStacks().isEmpty)
    }

    @Test func deletingANotebookWithItsNotesStacksThemInTheTrash() async throws {
        let work = try await store.createNotebook(named: "Work")
        _ = try await savedNote("# One", in: work)
        _ = try await savedNote("# Two", in: work)
        #expect(try await store.deleteNotebook(work, keepsNotes: false))
        #expect(!exists(work))
        let stack = try #require(store.trashStacks().first)
        #expect(name(stack.url) == "Work")
        #expect(await store.summaries(in: stack.url).map(\.title).sorted() == ["One", "Two"])
    }
}
