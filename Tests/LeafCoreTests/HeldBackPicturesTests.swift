// SPDX-License-Identifier: PolyForm-Noncommercial-1.0.0
// Copyright (c) 2026 qarge

import Foundation
import Testing

@testable import LeafCore

/// The plain originals of sealed pictures are deleted for good once no other note or file names them, or held back
/// and removed later (whole-note encryption design, 2026-12-06).
@Suite struct HeldBackPicturesTests {
    let folder: TemporaryFolder
    let store: NoteStore
    var list: URL { folder.url.appending(path: "Held back.json") }

    init() throws {
        folder = try TemporaryFolder()
        // A picture a note deleted forever named is removed here, never sent to the real Trash.
        store = NoteStore(
            folder: folder.notes, recoveryFolder: folder.recovery,
            heldBackList: folder.url.appending(path: "Held back.json"), readFile: { try Data(contentsOf: $0) },
            discardPicture: { try FileManager.default.removeItem(at: $0) })
    }

    private func picture(_ name: String) throws -> URL {
        try Attachments.save(Data("png".utf8), preferredName: name, fileExtension: "png", in: folder.notes).url
    }

    @discardableResult
    private func write(_ text: String, to path: String) throws -> URL {
        let url = folder.notes.appending(path: path)
        try FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
        try text.write(to: url, atomically: true, encoding: .utf8)
        return url
    }

    /// A version 2 note: its links cannot be read, so it may name any plain picture.
    @discardableResult
    private func olderNote(at path: String) throws -> URL {
        let lock = NoteCipher.newLock(password: "pw", rounds: 1_000)
        let version2 = NoteLock(key: lock.key, header: Data([2]) + lock.header.dropFirst())
        return try write(try NoteCipher.seal("![](attachments/a.png)", with: version2), to: path)
    }

    private func exists(_ url: URL) -> Bool { FileManager.default.fileExists(atPath: url.path) }

    /// The paths the list holds, or nil when there is no list.
    private func listed() throws -> [String]? {
        guard exists(list) else { return nil }
        return try JSONDecoder().decode([String].self, from: Data(contentsOf: list))
    }

    @Test func theListLiesBesideTheRecoveryFolder() {
        let store = NoteStore(folder: folder.notes, recoveryFolder: folder.recovery)
        #expect(store.heldBackList == folder.url.appending(path: "Held-back pictures.json"))
    }

    @Test func anOriginalNoOtherNoteNamesIsDeletedForGood() async throws {
        let a = try picture("a")
        try write("# Sealed elsewhere", to: "Other.md")

        let removal = await store.removeOriginals([a], keepingThoseNamedIn: [])

        #expect(removal == PictureRemoval(removed: [a]))
        #expect(!exists(a))
        #expect(!exists(store.trashFolder), "deleted for good, not moved to any trash")
        #expect(try listed() == nil)
    }

    @Test func anOriginalAnotherNoteNamesStays() async throws {
        let a = try picture("a")
        try write("![](attachments/a.png)", to: "Work/Plain.md")

        let removal = await store.removeOriginals([a], keepingThoseNamedIn: [])

        #expect(removal == PictureRemoval(namedElsewhere: [a]))
        #expect(exists(a))
        #expect(try listed() == nil, "a picture another note shows is never on the list")
    }

    @Test func theOpenNotesTextKeepsAnOriginal() async throws {
        let a = try picture("a")

        let removal = await store.removeOriginals([a], keepingThoseNamedIn: ["![](attachments/a.png)"])

        #expect(removal == PictureRemoval(namedElsewhere: [a]))
        #expect(exists(a))
    }

    @Test func anOlderEncryptedNoteHoldsOriginalsBack() async throws {
        let a = try picture("a")
        let older = try olderNote(at: ".trash/Old.md")

        let removal = await store.removeOriginals([a], keepingThoseNamedIn: [])

        #expect(removal.removed.isEmpty && removal.namedElsewhere.isEmpty)
        #expect(removal.heldBack == [a])
        #expect(removal.olderNotes.map { $0.resolvingSymlinksInPath() } == [older.resolvingSymlinksInPath()])
        #expect(exists(a))
        #expect(try listed() == ["attachments/a.png"])

        try await store.deleteForever(older)
        let retry = await store.retryHeldBack(keepingThoseNamedIn: [])

        #expect(retry == PictureRemoval(removed: [a]))
        #expect(!exists(a))
        #expect(try listed() == nil, "an empty list is no file")
    }

    @Test func sealedCopiesAreNotRemembered() async throws {
        let copy = try Attachments.reserveSealed(in: folder.notes).url
        try olderNote(at: "Old.md")

        let removal = await store.removeOriginals([copy], keepingThoseNamedIn: [], remembering: false)

        #expect(removal.heldBack == [copy])
        #expect(exists(copy))
        #expect(try listed() == nil)
    }

    @Test(arguments: [false, true]) func aLostListOnlyLeavesOriginals(malformed: Bool) async throws {
        let a = try picture("a")
        let older = try olderNote(at: "Old.md")
        _ = await store.removeOriginals([a], keepingThoseNamedIn: [])
        try FileManager.default.removeItem(at: list)
        if malformed { try Data("not a list".utf8).write(to: list) }
        try FileManager.default.removeItem(at: older)

        let retry = await store.retryHeldBack(keepingThoseNamedIn: [])

        #expect(retry == PictureRemoval())
        #expect(exists(a))
        if malformed {
            #expect(
                try Data(contentsOf: list) == Data("not a list".utf8), "a list that cannot be read is not written over")
        } else {
            #expect(try listed() == nil)
        }
    }

    /// The list is a file anyone can edit: only a regular file in `attachments` is ever removed through it.
    @Test func aListEntryOutsideAttachmentsIsNeverRemoved() async throws {
        let a = try picture("a")
        let note = try write("A note", to: "Note.md")
        let outside = folder.url.appending(path: "outside.md")
        try Data("outside".utf8).write(to: outside)
        let link = Attachments.folder(in: folder.notes).appending(path: "link.png")
        try FileManager.default.createSymbolicLink(at: link, withDestinationURL: note)
        let inFolder = try write("b", to: "attachments/Folder/b.png")
        let entries = [
            "../outside.md", outside.path, "Note.md", "attachments/../Note.md", "attachments", "attachments/link.png",
            "attachments/Folder", "attachments/a.png",
        ]
        try JSONEncoder().encode(entries).write(to: list)

        let retry = await store.retryHeldBack(keepingThoseNamedIn: [])

        #expect(retry.removed.map(\.lastPathComponent) == ["a.png"])
        #expect(retry.namedElsewhere.isEmpty && retry.heldBack.isEmpty)
        #expect(!exists(a))
        #expect(exists(note) && exists(outside) && exists(inFolder))
        #expect((try? FileManager.default.destinationOfSymbolicLink(atPath: link.path)) != nil)
        #expect(try listed() == nil)
    }

    @Test func anOriginalThatCannotBeRemovedIsHeldBack() async throws {
        let a = try picture("a")
        let attachments = Attachments.folder(in: folder.notes).path
        try FileManager.default.setAttributes([.posixPermissions: 0o555], ofItemAtPath: attachments)
        defer { try? FileManager.default.setAttributes([.posixPermissions: 0o755], ofItemAtPath: attachments) }

        let removal = await store.removeOriginals([a], keepingThoseNamedIn: [])

        #expect(removal == PictureRemoval(heldBack: [a]))
        #expect(exists(a))
        #expect(try listed() == ["attachments/a.png"])
    }
}
