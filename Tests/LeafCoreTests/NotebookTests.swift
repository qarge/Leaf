// SPDX-License-Identifier: PolyForm-Noncommercial-1.0.0
// Copyright (c) 2026 qarge

import Foundation
import Testing

@testable import LeafCore

@Suite struct NotebookTests {
    let folder: TemporaryFolder
    let store: NoteStore

    init() throws {
        folder = try TemporaryFolder()
        store = NoteStore(folder: folder.notes, recoveryFolder: folder.recovery)
    }

    private func name(_ url: URL) -> String { url.resolvingSymlinksInPath().lastPathComponent }

    @Test func notebooksAreTheFoldersInTheNotesFolderButNotItsOwn() async throws {
        for name in ["Work", "home", ".trash", "attachments", "Archive"] {
            try FileManager.default.createDirectory(
                at: folder.notes.appending(path: name), withIntermediateDirectories: true)
        }
        try Data("not a folder".utf8).write(to: folder.notes.appending(path: "Plain.md"))
        #expect(store.notebooks().map(name) == ["home", "Work"], "sorted as Finder sorts, without Leaf's own folders")
        #expect(try await store.createNotebook(named: "Travel/2026").lastPathComponent == "Travel-2026")
        await #expect(throws: NoteStoreError.self) { try await store.createNotebook(named: "Archive") }
        await #expect(throws: NoteStoreError.self) { try await store.createNotebook(named: "attachments") }
    }

    /// Most disks do not tell letter case apart: a notebook "Attachments" would be the folder of pictures, and one
    /// called "archive" the archive, gone from the notebooks once Leaf uses it.
    @Test(arguments: ["Attachments", "ATTACHMENTS", "attachments", "archive", "Archive", "ARCHIVE"])
    func leafsOwnFoldersNameNoNotebook(name: String) async throws {
        await #expect(throws: NoteStoreError.self) { try await store.createNotebook(named: name) }
        let work = try await store.createNotebook(named: "Work")
        await #expect(throws: NoteStoreError.self) { try await store.renameNotebook(work, to: name) }
        #expect(store.notebooks().map(self.name) == ["Work"])

        let imported = try Importer.newNotebook(named: name, untitledPrefix: "Untitled", in: folder.notes)
        #expect(imported.lastPathComponent == "\(name) 2", "an import into a folder of that name takes the next one")
    }

    /// An earlier build made such a notebook, or a note was put there in Finder: it shows while a note is in it, so no
    /// note is out of reach. Renamed or removed, the folder would take the pictures along.
    @Test(arguments: ["Attachments", "attachments"])
    func notesInTheFolderOfPicturesStayInSight(name: String) async throws {
        let attachments = folder.notes.appending(path: name)
        let picture = attachments.appending(path: "photo.png")
        try FileManager.default.createDirectory(at: attachments, withIntermediateDirectories: true)
        try Data([1]).write(to: picture)
        #expect(store.notebooks().isEmpty)

        let note = attachments.appending(path: "Plans.md")
        try Data("# Plans\n![](attachments/photo.png)".utf8).write(to: note)
        #expect(store.notebooks().map(self.name) == [name])
        #expect(await store.allSummaries().map(\.title) == ["Plans"])
        let named = Attachments.stillNamed(
            [picture], inFilesUnder: [folder.notes], skipping: Attachments.folder(in: folder.notes))
        #expect(named == nil, "the search for links passes the folder by: every picture stays")
        await #expect(throws: NoteStoreError.self) { try await store.renameNotebook(attachments, to: "Pictures") }

        let trashed = try await store.moveToTrash(note)
        #expect(store.notebooks().isEmpty)
        let back = try await store.restoreFromTrash(trashed, untitledPrefix: "Untitled")
        #expect(back.deletingLastPathComponent().isSameFile(as: folder.notes), "put back, it is in the notes folder")
        let again = try await store.move(try await store.moveToTrash(back), toNotebook: nil)
        #expect(
            FileManager.default.fileExists(atPath: again.path) && FileManager.default.fileExists(atPath: picture.path))
    }

    /// Another archive is in use: `Archive` in the notes folder, where notes may still be, is a notebook as any other.
    @Test func anArchiveNoLongerInUseShowsAsANotebook() async throws {
        let archived = try await store.archive(try await store.savedNote("# Old"))
        let now = NoteStore(
            folder: folder.notes, recoveryFolder: folder.recovery, archiveFolder: folder.url.appending(path: "New"))
        #expect(now.notebooks().map(name) == ["Archive"])
        let trashed = try await now.moveToTrash(archived)
        let stack = try await now.restoreStack(trashed.deletingLastPathComponent(), untitledPrefix: "Untitled")
        #expect(stack.isSameFile(as: folder.notes))
        #expect(await now.summaries().map(\.title) == ["Old"])
    }

    /// A notes folder chosen through a link (a symlink to the real folder) lists its notes and notebooks: listed by the
    /// link's own path, a folder shows nothing.
    @Test func aNotesFolderThatIsALinkListsItsNotes() async throws {
        let work = try await store.createNotebook(named: "Work")
        _ = try await store.savedNote("# Here")
        _ = try await store.savedNote("# There", in: work)
        let link = folder.url.appending(path: "Link to notes")
        try FileManager.default.createSymbolicLink(at: link, withDestinationURL: folder.notes)
        let linked = NoteStore(folder: link, recoveryFolder: folder.recovery)
        #expect(linked.notebooks().map(name) == ["Work"])
        let titles = await linked.allSummaries().map(\.title).sorted()
        #expect(titles == ["Here", "There"])
    }

    /// Through a linked notes folder a note has two spellings: the link's, which new notes and renames take from the
    /// store's folder, and the real one, which listings give. Opened by the other, it is the same note, not a
    /// duplicate given a new id (which the next save would write into it).
    @Test func aNoteOpenedThroughTheOtherSpellingOfALinkedFolderKeepsItsID() async throws {
        let link = folder.url.appending(path: "Link to notes")
        try FileManager.default.createSymbolicLink(at: link, withDestinationURL: folder.notes)
        let linked = NoteStore(folder: link, recoveryFolder: folder.recovery)
        var note = try await linked.createNote(untitledPrefix: "Untitled")
        note.body = "# Here"
        note = try await linked.save(note)
        let listed = try #require(await linked.allSummaries().first?.url)
        #expect(listed.path != note.url.path, "the two spellings")
        #expect(try await linked.open(listed).id == note.id)
    }

    @Test func aNotebookOfAnotherNotesFolderIsNotThisStores() async throws {
        let work = try await store.createNotebook(named: "Work")
        let projects = work.appending(path: "Projects", directoryHint: .isDirectory)
        try FileManager.default.createDirectory(at: projects, withIntermediateDirectories: true)
        let inWork = NoteStore(folder: work, recoveryFolder: folder.recovery)

        #expect(store.holdsNotebook(work))
        #expect(!store.holdsNotebook(folder.notes), "the notes folder itself")
        #expect(!store.holdsNotebook(projects), "a folder in a notebook")
        #expect(inWork.holdsNotebook(projects))
        #expect(!inWork.holdsNotebook(work), "a notebook of the notes folder above")
        try FileManager.default.removeItem(at: work)
        #expect(store.holdsNotebook(work), "deleted meanwhile, it is still where this folder's notebooks are")
    }

    @Test func aNoteMovesIntoANotebookAndBackByteForByte() async throws {
        let note = try await store.savedNote("# Plans\nsea")
        let before = try Data(contentsOf: note.url)
        let work = try await store.createNotebook(named: "Work")

        let moved = try await store.move(note.url, toNotebook: work)
        #expect(name(moved.deletingLastPathComponent()) == "Work")
        #expect(try Data(contentsOf: moved) == before)
        #expect(await store.summaries().isEmpty)
        #expect(await store.summaries(in: work).map(\.title) == ["Plans"])
        #expect(await store.allSummaries().map(\.title) == ["Plans"])
        #expect(await store.url(forNoteID: note.id).map(name) == "Plans.md", "found by its id in the notebook")
        #expect(await name(store.current(note).url.deletingLastPathComponent()) == "Work", "the store knows the move")

        _ = try await store.savedNote("# Plans\nanother")  // the name is taken in the notes folder now
        let back = try await store.move(moved, toNotebook: nil)
        #expect(name(back) == "Plans 2.md")
        #expect(try Data(contentsOf: back) == before)
        await #expect(throws: NoteStoreError.self) { try await store.move(back, toNotebook: store.archiveFolder) }
    }

    @Test func aNoteInANotebookIsCreatedThereAndNamedAfterItsTitle() async throws {
        let work = try await store.createNotebook(named: "Work")
        var note = try await store.savedNote("# Draft", in: work)
        #expect(name(note.url) == "Draft.md")
        #expect(name(note.url.deletingLastPathComponent()) == "Work")
        note.body = "# Final report"
        note = try await store.save(note)
        note = try await store.renameToMatchTitle(note, untitledPrefix: "Untitled")
        #expect(name(note.url) == "Final report.md", "renamed in place, inside the notebook")
        #expect(name(note.url.deletingLastPathComponent()) == "Work")
    }

    @Test func aRenamedNotebookTakesItsNotesAndTheOpenNoteFollows() async throws {
        let work = try await store.createNotebook(named: "Work")
        var note = try await store.savedNote("# Plans\nsea", in: work)
        _ = try await store.createNotebook(named: "Home")
        await #expect(throws: CocoaError.self) { try await store.renameNotebook(work, to: "Home") }

        let renamed = try await store.renameNotebook(work, to: "Job/2026")
        #expect(name(renamed) == "Job-2026")
        #expect(!FileManager.default.fileExists(atPath: work.path))
        #expect(await store.summaries(in: renamed).map(\.title) == ["Plans"])
        note = await store.current(note)
        #expect(name(note.url.deletingLastPathComponent()) == "Job-2026", "the store knows the new place")
        note.body = "# Plans\nsea and sun"
        note = try await store.save(note)
        #expect(try readString(renamed.appending(path: "Plans.md")).contains("sun"))
        await #expect(throws: NoteStoreError.self) { try await store.renameNotebook(store.trashFolder, to: "X") }
    }

    @Test func aNotebookCanBeRenamedByLetterCaseAlone() async throws {
        let work = try await store.createNotebook(named: "Work")
        var note = try await store.savedNote("# Plans", in: work)
        let renamed = try await store.renameNotebook(work, to: "work")
        #expect(name(renamed) == "work")
        #expect(store.notebooks().map(name) == ["work"], "the folder itself is spelled the new way")
        note = await store.current(note)
        #expect(name(note.url.deletingLastPathComponent()) == "work")
        #expect(await store.summaries(in: renamed).map(\.title) == ["Plans"])
    }

    @Test func aDeletedNotebookSendsItsNotesToTheTrash() async throws {
        let work = try await store.createNotebook(named: "Work")
        _ = try await store.savedNote("# One", in: work)
        _ = try await store.savedNote("# Two", in: work)
        #expect(try await store.deleteNotebook(work, keepsNotes: false))
        #expect(!FileManager.default.fileExists(atPath: work.path))
        let stack = store.trashFolder.appending(path: "Work")
        #expect(await store.summaries(in: stack).map(\.title).sorted() == ["One", "Two"])

        let home = try await store.createNotebook(named: "Home")
        _ = try await store.savedNote("# Three", in: home)
        try Data("keep".utf8).write(to: home.appending(path: "photo.jpg"))
        #expect(
            try await store.deleteNotebook(home, keepsNotes: false) == false, "a folder holding other files stays")
        #expect(FileManager.default.fileExists(atPath: home.appending(path: "photo.jpg").path))
        #expect(await store.summaries(in: home).isEmpty)
        await #expect(throws: NoteStoreError.self) { try await store.deleteNotebook(folder.notes, keepsNotes: true) }
    }

    /// A sync puts a note into the notebook after Leaf looked and before the folder goes, while the removal waits for
    /// the others that use the folder.
    @Test func aNoteThatArrivesWhileANotebookIsDeletedStays() async throws {
        let work = try await store.createNotebook(named: "Work")
        try Data().write(to: work.appending(path: ".DS_Store"))
        let note = work.appending(path: "From another Mac.md")
        let sync = Presenter(of: work) { try? Data("new".utf8).write(to: note) }  // checked below
        NSFileCoordinator.addFilePresenter(sync)
        defer { NSFileCoordinator.removeFilePresenter(sync) }

        #expect(try await store.deleteNotebook(work, keepsNotes: false) == false)
        #expect(try readString(note) == "new")
        NSFileCoordinator.removeFilePresenter(sync)
        #expect(try await store.deleteNotebook(work, keepsNotes: true), "with only Finder's own file left it goes")
        #expect(!FileManager.default.fileExists(atPath: work.path))
    }

    /// Another program that shows a folder: `onDeletion` runs once someone waits to delete it.
    private final class Presenter: NSObject, NSFilePresenter, Sendable {
        let presentedItemURL: URL?
        let presentedItemOperationQueue = OperationQueue()
        let onDeletion: @Sendable () -> Void

        init(of folder: URL, onDeletion: @escaping @Sendable () -> Void) {
            presentedItemURL = folder
            self.onDeletion = onDeletion
        }

        func accommodatePresentedItemDeletion(completionHandler: @escaping @Sendable ((any Error)?) -> Void) {
            onDeletion()
            completionHandler(nil)
        }
    }
}
