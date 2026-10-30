// SPDX-License-Identifier: PolyForm-Noncommercial-1.0.0
// Copyright (c) 2026 qarge

import Foundation
import Testing

@testable import LeafCore

/// ADR-0015: a picture goes when the last note linking to it is deleted forever, and only then.
@Suite struct AttachmentCleanupTests {
    let folder: TemporaryFolder
    let store: NoteStore

    init() throws {
        folder = try TemporaryFolder()
        // Pictures are deleted here instead of going to the real Trash.
        store = NoteStore(
            folder: folder.notes, recoveryFolder: folder.recovery, readFile: { try Data(contentsOf: $0) },
            discardPicture: { try FileManager.default.removeItem(at: $0) })
    }

    private func picture(_ name: String) throws -> URL {
        let url = try Attachments.save(Data("png".utf8), preferredName: name, fileExtension: "png", in: folder.notes)
            .url
        return url
    }

    private func write(_ text: String, to path: String) throws -> URL {
        let url = folder.notes.appending(path: path)
        try FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
        try text.write(to: url, atomically: true, encoding: .utf8)
        return url
    }

    private func exists(_ url: URL) -> Bool { FileManager.default.fileExists(atPath: url.path) }

    @Test func aPictureGoesWithTheLastNoteThatLinksToIt() async throws {
        let own = try picture("Cat")
        let shared = try picture("Shared Dog")
        let archived = try picture("Bird")
        let trashedToo = try picture("Fish")
        let unrelated = try picture("Lonely")
        let gone = try write(
            "# Gone\n![](attachments/Cat.png)\n![](attachments/Shared%20Dog.png)\n![](attachments/Bird.png)\n"
                + "![](attachments/Fish.png)",
            to: ".trash/Gone.md")
        _ = try write("![[Shared Dog.png]]", to: "Work/Kept.md")  // a notebook's note, Obsidian's form
        _ = try write("![](attachments/bird.png)", to: "Archive/Old 2026-01-01.md")  // another case still finds it
        _ = try write("![](attachments/Fish.png)", to: ".trash/Also gone.md")

        try await store.deleteForever(gone)

        #expect(!exists(gone))
        #expect(!exists(own), "only the deleted note linked to it")
        #expect(exists(shared), "a note in a notebook still links to it")
        #expect(exists(archived), "an archived note still links to it")
        #expect(exists(trashedToo), "a note still in the trash can come back with it")
        #expect(exists(unrelated), "a picture the deleted note never named stays")
    }

    /// A folder under the notes that cannot be read may hold a note linking to the picture: that cannot be known, so
    /// the picture stays (ADR-0015).
    @Test func aPictureStaysWhenAFolderUnderTheNotesCannotBeRead() async throws {
        let shared = try picture("Shared")
        let gone = try write("# Gone\n![](attachments/Shared.png)", to: ".trash/Gone.md")
        _ = try write("![](attachments/Shared.png)", to: "Locked/Kept.md")
        let locked = folder.notes.appending(path: "Locked").path
        try FileManager.default.setAttributes([.posixPermissions: 0o000], ofItemAtPath: locked)
        defer { try? FileManager.default.setAttributes([.posixPermissions: 0o755], ofItemAtPath: locked) }

        try await store.deleteForever(gone)

        #expect(!exists(gone))
        #expect(exists(shared), "a note in the folder that cannot be read may still link to it")
    }

    @Test func emptyingTheTrashTakesThePicturesOnlyItsNotesLinkedTo() async throws {
        let first = try picture("One")
        let second = try picture("Two")
        let kept = try picture("Three")
        _ = try write("![](attachments/One.png)", to: ".trash/A.md")
        _ = try write("![](attachments/Two.png) ![](attachments/Three.png)", to: ".trash/Stack/B.md")
        _ = try write("Still here: ![](attachments/Three.png)", to: "C.md")

        #expect(try await store.emptyTrash() == 2)

        #expect(!exists(first) && !exists(second))
        #expect(exists(kept))
    }

    @Test func aPictureLinkedFromAnArchiveElsewhereStays() async throws {
        let elsewhere = folder.url.appending(path: "Elsewhere")
        let store = NoteStore(
            folder: folder.notes, recoveryFolder: folder.recovery, archiveFolder: elsewhere,
            readFile: { try Data(contentsOf: $0) }, discardPicture: { try FileManager.default.removeItem(at: $0) })
        let photo = try picture("Photo")
        let gone = try write("![](attachments/Photo.png)", to: ".trash/Gone.md")
        try FileManager.default.createDirectory(at: elsewhere, withIntermediateDirectories: true)
        try "![](attachments/Photo.png)".write(
            to: elsewhere.appending(path: "Kept.md"), atomically: true, encoding: .utf8)

        try await store.deleteForever(gone)

        #expect(exists(photo))
    }

    /// A note iCloud has not downloaded yet could link to the picture: nothing is removed until that is known.
    @Test func everyPictureStaysWhileANoteCannotBeRead() async throws {
        let photo = try picture("Photo")
        let gone = try write("![](attachments/Photo.png)", to: ".trash/Gone.md")
        _ = try write("", to: ".Unread.md.icloud")

        try await store.deleteForever(gone)

        #expect(!exists(gone))
        #expect(exists(photo))
    }
}
