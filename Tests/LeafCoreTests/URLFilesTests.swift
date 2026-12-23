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

    @Test func aFileReplacedSinceItsIdentityWasReadIsComparedAsItIsNow() throws {
        let note = try file("Groceries.md")
        let other = folder.notes.appending(path: "groceries.md")
        guard FileManager.default.fileExists(atPath: other.path) else { return }  // a disk that tells the cases apart
        #expect(other.isSameFile(as: note))  // both URLs have been asked for their file's identity
        try Data("new".utf8).write(to: note, options: .atomic)
        #expect(other.isSameFile(as: note))
    }

    @Test func insideComparesWholePathComponents() {
        let notes = URL(filePath: "/tmp/Notes")
        #expect(URL(filePath: "/tmp/Notes/Backups").isInside(notes))
        #expect(notes.isInside(notes))
        #expect(!URL(filePath: "/tmp/Notes Backups").isInside(notes))
        #expect(!URL(filePath: "/tmp").isInside(notes))
    }

    private func file(_ name: String) throws -> URL {
        let url = folder.notes.appending(path: name)
        try Data(name.utf8).write(to: url)
        return url
    }
}
