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

    // MARK: A picture goes with the last note that links to it

    private func picture(_ name: String) throws -> URL { try folder.picture(name) }
    private func write(_ text: String, to path: String) throws -> URL { try folder.write(text, to: path) }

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

    /// Some editors escape the punctuation in a link: it names the picture all the same.
    @Test func aPictureNamedWithEscapesStays() async throws {
        let cat = try picture("my_cat (1)")
        let gone = try write("# Gone\n![](attachments/my_cat%20%281%29.png)", to: ".trash/Gone.md")
        _ = try write(#"![](<attachments/my\_cat \(1\).png>)"#, to: "Kept.md")
        try await store.deleteForever(gone)
        #expect(exists(cat))
    }

    /// Only what the note links goes with it: a name inside another (`data.png` holds `a.png`) is no link, and a
    /// picture no note links stays, as editing leaves it.
    @Test func aNameInsideAnotherIsNoLink() async throws {
        let a = try picture("a")
        let data = try picture("data")
        let embedded = try picture("Shot (1) 2")
        let gone = try write("# Gone\n![](attachments/data.png)\n![[Shot (1) 2.png]]", to: ".trash/Gone.md")

        try await store.deleteForever(gone)

        #expect(!exists(data) && !exists(embedded))
        #expect(exists(a), "no note links it")
    }

    /// A sealed note's links cannot be read, only its plain list: the plain pictures it names go with it.
    @Test func aSealedNoteTakesThePicturesItsListNames() async throws {
        let a = try picture("a")
        let shot = try picture("Shot (1) 2")
        let body = try NoteCipher.seal("secret", with: NoteCipher.newLock(password: "pw", rounds: 1_000))
        let outside = try write("not a picture", to: "Outside.png")
        let gone = try write(
            "---\nplain-links: Shot%20%281%29%202.png a.png ../Outside.png\n---\n" + body, to: ".trash/Secret.md")

        try await store.deleteForever(gone)

        #expect(!exists(a) && !exists(shot))
        #expect(exists(outside), "the list is text anyone can edit: only the folder's own files go")
    }

    /// A folder under the notes that cannot be read may hold a note linking to the picture: that cannot be known, so
    /// the picture stays (ADR-0015).
    @Test func aPictureStaysWhenAFolderUnderTheNotesCannotBeRead() async throws {
        let shared = try picture("Shared")
        let gone = try write("# Gone\n![](attachments/Shared.png)", to: ".trash/Gone.md")
        _ = try write("![](attachments/Shared.png)", to: "Locked/Kept.md")
        let locked = folder.notes.appending(path: "Locked").path
        try FileManager.default.setAttributes([.posixPermissions: 0o000], ofItemAtPath: locked)
        defer { restorePermissions(of: locked) }

        try await store.deleteForever(gone)

        #expect(!exists(gone))
        #expect(exists(shared), "a note in the folder that cannot be read may still link to it")
    }

    /// The folder it leads to may hold the pictures of notes Leaf never reads.
    @Test func aPictureInALinkedFolderIsNeverRemoved() async throws {
        let shared = try TemporaryFolder()
        let photo = shared.notes.appending(path: "Photo.png")
        try Data("png".utf8).write(to: photo)
        try FileManager.default.createSymbolicLink(
            at: Attachments.folder(in: folder.notes), withDestinationURL: shared.notes)
        let gone = try write("![](attachments/Photo.png)", to: ".trash/Gone.md")

        try await store.deleteForever(gone)

        #expect(!exists(gone) && exists(photo))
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

    /// An archive left holding nothing the check reads is not remembered; anything else it holds, or anything Leaf
    /// cannot look at, may name a picture.
    @Test(arguments: [
        "empty", "only Finder's file", "a note deep down", "a text file", "a note iCloud has not brought down",
        "a folder Leaf cannot list", "missing", "a file", "a note in the trash", "a link to a folder with a note",
    ])
    func onlyAnArchiveHoldingNoNoteNamesNothing(kind: String) throws {
        let archive = folder.url.appending(path: "Archive before", directoryHint: .isDirectory)
        let manager = FileManager.default
        if kind != "missing" && kind != "a file" {
            try manager.createDirectory(at: archive.appending(path: "Deep/Down"), withIntermediateDirectories: true)
        }
        switch kind {
        case "only Finder's file": try Data().write(to: archive.appending(path: ".DS_Store"))
        case "a note deep down": try Data("# Kept".utf8).write(to: archive.appending(path: "Deep/Down/Kept.md"))
        case "a text file": try Data("![](attachments/a.png)".utf8).write(to: archive.appending(path: "Kept.txt"))
        case "a note iCloud has not brought down": try Data().write(to: archive.appending(path: "Deep/.Kept.md.icloud"))
        case "a folder Leaf cannot list":
            try manager.setAttributes([.posixPermissions: 0o000], ofItemAtPath: archive.appending(path: "Deep").path)
        case "a file": try Data().write(to: folder.url.appending(path: "Archive before"))
        case "a note in the trash":
            try manager.createDirectory(at: archive.appending(path: ".trash"), withIntermediateDirectories: true)
            try Data("# Kept".utf8).write(to: archive.appending(path: ".trash/Kept.md"))
        case "a link to a folder with a note":
            let real = folder.url.appending(path: "Archive real", directoryHint: .isDirectory)
            try manager.createDirectory(at: real, withIntermediateDirectories: true)
            try Data("# Kept".utf8).write(to: real.appending(path: "Kept.md"))
            try manager.removeItem(at: archive)
            try manager.createSymbolicLink(at: archive, withDestinationURL: real)
        default: break
        }
        defer { restorePermissions(of: archive.appending(path: "Deep").path) }

        // Named as the app names it, from a stored path: no trailing slash, which would follow a link by itself.
        let named = URL(filePath: archive.path)
        #expect(Attachments.namesNothing(in: named) == ["empty", "only Finder's file"].contains(kind))
    }

    @Test func aPictureLinkedFromAnArchiveUsedBeforeStays() async throws {
        let before = folder.url.appending(path: "Archive before")
        let store = NoteStore(
            folder: folder.notes, recoveryFolder: folder.recovery, pastArchives: [before],
            readFile: { try Data(contentsOf: $0) }, discardPicture: { try FileManager.default.removeItem(at: $0) })
        let photo = try picture("Photo")
        let gone = try write("![](attachments/Photo.png)", to: ".trash/Gone.md")
        try FileManager.default.createDirectory(at: before, withIntermediateDirectories: true)
        try "![](attachments/Photo.png)".write(to: before.appending(path: "Kept.md"), atomically: true, encoding: .utf8)

        try await store.deleteForever(gone)

        #expect(exists(photo))
    }

    /// A sync may write a note in place and give it back its old date: the time its attributes changed still moves,
    /// and no program can set that back.
    @Test func aNoteWrittenInPlaceWithItsOldDateIsSeenAsChanged() throws {
        let note = try write("first", to: "Note.md")
        let skipping = Attachments.folder(in: folder.notes)
        var old = stat()
        try #require(lstat(note.path, &old) == 0)
        let before = try #require(Attachments.stamps(under: [folder.notes], skipping: skipping))

        let handle = try FileHandle(forWritingTo: note)
        try handle.write(contentsOf: Data("![](attachments/a.png)".utf8))
        try handle.close()
        var times = [old.st_atimespec, old.st_mtimespec]
        try #require(utimensat(AT_FDCWD, note.path, &times, 0) == 0)
        var now = stat()
        try #require(lstat(note.path, &now) == 0)
        #expect(now.st_mtimespec.tv_sec == old.st_mtimespec.tv_sec, "the old date, to the nanosecond")
        #expect(now.st_mtimespec.tv_nsec == old.st_mtimespec.tv_nsec)

        #expect(Attachments.stamps(under: [folder.notes], skipping: skipping) != before)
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

    /// A link is decoded once: `a%2520b.png` leads to `a%20b.png`, and `a b.png` is another picture.
    @Test func aPictureWithAnotherOnesEncodedNameStays() async throws {
        let linked = try picture("a%20b")
        let other = try picture("a b")
        try await store.deleteForever(try write("![](attachments/a%2520b.png)", to: ".trash/Gone.md"))
        #expect(!exists(linked))
        #expect(exists(other))
    }

    /// A place that is a link, pointed elsewhere while the walk reads, leads to a folder the walk did not read: every
    /// picture stays.
    @Test func aLinkPointedElsewhereDuringTheWalkKeepsEveryPicture() throws {
        let a = try picture("a")
        let manager = FileManager.default
        let first = folder.url.appending(path: "First", directoryHint: .isDirectory)
        let second = folder.url.appending(path: "Second", directoryHint: .isDirectory)
        try manager.createDirectory(at: first, withIntermediateDirectories: true)
        try manager.createDirectory(at: second, withIntermediateDirectories: true)
        try Data("![](attachments/a.png)".utf8).write(to: second.appending(path: "Kept.md"))
        let link = folder.url.appending(path: "Archive")
        try manager.createSymbolicLink(at: link, withDestinationURL: first)

        let named = Attachments.stillNamed(
            [a], inFilesUnder: [folder.notes, link], skipping: Attachments.folder(in: folder.notes),
            walking: {
                try? FileManager.default.removeItem(at: link)  // the test's own link; the expectation tells
                try? FileManager.default.createSymbolicLink(at: link, withDestinationURL: second)  // the same
            })

        #expect(named == nil)
    }

    // MARK: Version 3 notes link no plain picture (ADR-0020)

    /// A version 3 note carries `plain-links`, empty when it lists nothing, as this build writes it.
    private func sealedNote(version: UInt8, at path: String) throws {
        var lock = NoteCipher.newLock(password: "pw", rounds: 1_000)
        if version == 2 { lock = lock.asVersion2 }
        let frontmatter = version == 3 ? "---\nplain-links:\n---\n" : ""
        _ = try write(frontmatter + NoteCipher.seal("secret", with: lock), to: path)
    }

    @Test func aVersion3NoteLinksNoPlainPicture() throws {
        let a = try picture("a")
        try sealedNote(version: 3, at: "Secret.md")
        let named = Attachments.stillNamed(
            [a], inFilesUnder: [folder.notes], skipping: Attachments.folder(in: folder.notes), trustsVersion3: true)
        #expect(named == [])
    }

    @Test func theSweepStillKeepsEverythingForAVersion3Note() throws {
        let a = try picture("a")
        try sealedNote(version: 3, at: "Secret.md")
        #expect(
            Attachments.stillNamed([a], inFilesUnder: [folder.notes], skipping: Attachments.folder(in: folder.notes))
                == nil)
    }

    @Test func aVersion2NoteStillKeepsEveryPicture() throws {
        let a = try picture("a")
        try sealedNote(version: 2, at: "Secret.md")
        #expect(
            Attachments.stillNamed(
                [a], inFilesUnder: [folder.notes], skipping: Attachments.folder(in: folder.notes),
                trustsVersion3: true) == nil)
    }

    @Test func aSealedPictureIsKeptWhileAnyEncryptedNoteMayNameIt() throws {
        let x = try Attachments.reserveSealed(in: folder.notes).url
        try sealedNote(version: 3, at: "Secret.md")
        #expect(
            Attachments.stillNamed(
                [x], inFilesUnder: [folder.notes], skipping: Attachments.folder(in: folder.notes),
                trustsVersion3: true) == nil)
    }

    @Test func aPlainNoteLinkingASealedPictureKeepsIt() throws {
        let x = try Attachments.reserveSealed(in: folder.notes)
        let link = SealedPicture.link(to: x.relativePath, key: SealedPicture.newKey())
        _ = try write("![](\(link))", to: "Plain.md")
        let named = Attachments.stillNamed(
            [x.url], inFilesUnder: [folder.notes], skipping: Attachments.folder(in: folder.notes),
            trustsVersion3: true)
        #expect(named == [x.url])
    }

    /// Its plain `plain-links` names the plain files it still links: those stay, written as Leaf
    /// writes links, and only those.
    @Test func aVersion3NoteKeepsThePlainFilesItLists() throws {
        let a = try picture("a")
        let b = try picture("b")
        let shot = try picture("Shot (1) 2")
        let body = try NoteCipher.seal("secret", with: NoteCipher.newLock(password: "pw", rounds: 1_000))
        _ = try write("---\nplain-links: Shot%20%281%29%202.png a.png\n---\n" + body, to: "Secret.md")
        let named = Attachments.stillNamed(
            [a, b, shot], inFilesUnder: [folder.notes], skipping: Attachments.folder(in: folder.notes),
            trustsVersion3: true)
        #expect(named == [a, shot])
    }

    @Test func aVersion3NotesPlainFrontmatterStillNamesAPicture() throws {
        let a = try picture("a")
        let lock = NoteCipher.newLock(password: "pw", rounds: 1_000)
        let body = try NoteCipher.seal("secret", with: lock)
        _ = try write("---\npassword-hint: see attachments/a.png\nplain-links:\n---\n" + body, to: "Secret.md")
        let named = Attachments.stillNamed(
            [a], inFilesUnder: [folder.notes], skipping: Attachments.folder(in: folder.notes), trustsVersion3: true)
        #expect(named == [a])
    }

    @Test func aVersion3NoteNextToAPlainNoteThatLinksThePictureGivesIt() throws {
        let a = try picture("a")
        try sealedNote(version: 3, at: "Secret.md")
        _ = try write("![](attachments/a.png)", to: "Plain.md")
        let named = Attachments.stillNamed(
            [a], inFilesUnder: [folder.notes], skipping: Attachments.folder(in: folder.notes), trustsVersion3: true)
        #expect(named == [a])
    }
}
