// SPDX-License-Identifier: PolyForm-Noncommercial-1.0.0
// Copyright (c) 2026 qarge

import Foundation
import Testing

@testable import LeafCore

@Suite struct URLFilesTests {
    private let folder: TemporaryFolder

    init() throws { folder = try TemporaryFolder() }

    @Test func aFileIsTheSameThroughALinkToItsFolder() throws {
        let note = try file("Groceries.md")
        let link = folder.url.appending(path: "Link")
        try FileManager.default.createSymbolicLink(at: link, withDestinationURL: folder.notes)
        #expect(link.appending(path: "Groceries.md").isSameFile(as: note))
        #expect(link.isSameFile(as: folder.notes))
    }

    @Test func aFileIsTheSameInOtherLetterCaseOnlyWhereTheDiskSaysSo() throws {
        let note = try file("Groceries.md")
        let other = folder.notes.appending(path: "groceries.md")
        #expect(other.isSameFile(as: note) == FileManager.default.fileExists(atPath: other.path))
    }

    @Test func twoFilesAreNeverTheSame() throws {
        let note = try file("A.md")
        #expect(try !file("B.md").isSameFile(as: note))
        #expect(!folder.notes.appending(path: "Gone.md").isSameFile(as: note))
        #expect(!note.isSameFile(as: nil))
    }

    @Test func aPathNamesTheSameFileWhetherOrNotItExists() {
        let gone = folder.notes.appending(path: "Gone.md")
        #expect(gone.isSameFile(as: folder.notes.appending(path: "./Gone.md")))
    }

    /// A tool that replaces copies with hard links leaves two notes with one identity.
    @Test func twoNotesHardLinkedToEachOtherAreTwoFiles() throws {
        let note = try file("A.md")
        let linked = folder.notes.appending(path: "B.md")
        try FileManager.default.linkItem(at: note, to: linked)
        #expect(!linked.isSameFile(as: note))
    }

    @Test func aFileIsFoundAmongChangedOnes() throws {
        let note = try file("Groceries.md")
        let link = folder.url.appending(path: "Link")
        try FileManager.default.createSymbolicLink(at: link, withDestinationURL: folder.notes)
        #expect([folder.notes, link.appending(path: "Groceries.md")].containsFile(note))
        #expect(try ![folder.notes, file("B.md")].containsFile(note))
    }

    /// A renamed folder is reported by its name alone, not by its files.
    @Test func aChangeMayConcernAFileThatIsGoneFromItsPlace() throws {
        let note = try file("Groceries.md")
        #expect(![folder.notes].mayConcern(note))
        #expect([note].mayConcern(note))
        try FileManager.default.moveItem(at: note, to: folder.notes.appending(path: "Shopping.md"))
        #expect([folder.notes].mayConcern(note))
    }

    @Test func aLinkWithTheWantedNameTakesIt() throws {
        let note = try file("Groceries.md")
        let link = folder.notes.appending(path: "Todo.md")
        try FileManager.default.createSymbolicLink(at: link, withDestinationURL: note)
        let free = NoteNaming.availableURL(for: "Todo.md", in: folder.notes, current: note)
        #expect(free.lastPathComponent == "Todo 2.md")
    }

    @Test func insideComparesWholePathComponents() {
        let notes = URL(filePath: "/tmp/Notes")
        #expect(URL(filePath: "/tmp/Notes/Backups").isInside(notes))
        #expect(notes.isInside(notes))
        #expect(!URL(filePath: "/tmp/Notes Backups").isInside(notes))
        #expect(!URL(filePath: "/tmp").isInside(notes))
    }

    @Test func anotherNameHardLinkedToTheNoteIsTaken() throws {
        let note = try file("Copy of Shopping.md")
        try FileManager.default.linkItem(at: note, to: folder.notes.appending(path: "Shopping.md"))
        let free = NoteNaming.availableURL(for: "Shopping.md", in: folder.notes, current: note)
        #expect(free.lastPathComponent == "Shopping 2.md")
    }

    /// A `URL` keeps the file's identity it was once asked for, and another program may put a new file there since.
    @Test func aNoteReplacedOnDiskKeepsItsNameInOtherLetterCase() throws {
        let note = try file("Groceries.md")
        let other = folder.notes.appending(path: "GROCERIES.md")
        guard FileManager.default.fileExists(atPath: other.path) else { return }  // a disk that tells the cases apart
        _ = try note.resourceValues(forKeys: [.fileResourceIdentifierKey])
        try Data("new".utf8).write(to: folder.notes.appending(path: "Groceries.md"), options: .atomic)
        let free = NoteNaming.availableURL(for: "GROCERIES.md", in: folder.notes, current: note)
        #expect(free.lastPathComponent == "GROCERIES.md")
    }

    private func file(_ name: String) throws -> URL {
        let url = folder.notes.appending(path: name)
        try Data(name.utf8).write(to: url)
        return url
    }
}
