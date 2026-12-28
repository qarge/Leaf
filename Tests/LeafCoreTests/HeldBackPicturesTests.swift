// SPDX-License-Identifier: PolyForm-Noncommercial-1.0.0
// Copyright (c) 2026 qarge

import Foundation
import Testing
import os

@testable import LeafCore

/// The plain originals of sealed pictures are deleted for good once no other note or file names them, or held back
/// and removed later (ADR-0020).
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

    // MARK: The notes, the pictures and the stores a test makes

    private func picture(_ name: String) throws -> URL { try folder.picture(name) }

    @discardableResult
    private func write(_ text: String, to path: String) throws -> URL { try folder.write(text, to: path) }

    /// A version 2 note: its links cannot be read, so it may name any plain picture.
    @discardableResult
    private func olderNote(at path: String) throws -> URL {
        let version2 = NoteCipher.newLock(password: "pw", rounds: 1_000).asVersion2
        return try write(try NoteCipher.seal("![](attachments/a.png)", with: version2), to: path)
    }

    /// A version 3 note, unlocked in memory, saved with `body`.
    private func sealedNote(_ body: String) async throws -> Note {
        try await store.encrypt(
            try await store.savedNote(body), with: NoteCipher.newLock(password: "pw", rounds: 1_000), hint: nil)
    }

    /// A store with this suite's list, opened now, for this suite's notes and recovery folders unless given others. Of
    /// the stores of one recovery folder only the newest removes originals. What it would send to the Trash is removed.
    private func openStore(
        folder notesFolder: URL? = nil, recoveryFolder: URL? = nil, archiveFolder: URL? = nil,
        pastArchives: [URL] = [], heldBackList: URL? = nil,
        readFile: @escaping @Sendable (URL) throws -> Data = { try Data(contentsOf: $0) },
        beforeRemovingOriginal: @escaping @Sendable (URL) -> Void = { _ in },
        lookingForLinks: @escaping @Sendable () -> Void = {}
    ) -> NoteStore {
        NoteStore(
            folder: notesFolder ?? folder.notes, recoveryFolder: recoveryFolder ?? folder.recovery,
            archiveFolder: archiveFolder, pastArchives: pastArchives, heldBackList: heldBackList ?? list,
            readFile: readFile, discardPicture: { try FileManager.default.removeItem(at: $0) },
            beforeRemovingOriginal: beforeRemovingOriginal, lookingForLinks: lookingForLinks)
    }

    /// What the list holds, or nil when there is no list.
    private func listed() throws -> [HeldBackEntry]? {
        guard exists(list) else { return nil }
        return try JSONDecoder().decode([HeldBackEntry].self, from: Data(contentsOf: list))
    }

    /// The list's entry for the file at `path` as it is now, or as earlier builds wrote it. Kept out of line: inlined
    /// into `aListEntryOutsideAttachmentsIsNeverRemoved`, it crashed the optimizer's coroutine split in `-c release`
    /// builds (Swift 6.4, `emitSetAndGetSwiftErrorValueAround`), which `PerformanceTests` need.
    @inline(never)
    private func entry(_ path: String, isOlder: Bool = false) throws -> HeldBackEntry {
        try #require(try HeldBackEntry.current(at: path, heldBackIn: isOlder ? nil : folder.notes))
    }

    // MARK: Which originals are removed

    @Test func theListLiesBesideTheRecoveryFolder() {
        let store = NoteStore(folder: folder.notes, recoveryFolder: folder.recovery)
        #expect(store.heldBackList == folder.url.appending(path: "Held-back pictures.json"))
    }

    @Test func anOriginalNoOtherNoteNamesIsDeletedForGood() async throws {
        let a = try picture("a")
        try write("# Sealed elsewhere", to: "Other.md")

        let removal = await store.removeOriginals([a], keepingThoseNamedIn: { [] })

        #expect(removal == PictureRemovalReport(removed: [a]))
        #expect(!exists(a))
        #expect(!exists(store.trashFolder), "deleted for good, not moved to any trash")
        #expect(try listed() == nil)
    }

    @Test func anOriginalAnotherNoteNamesStays() async throws {
        let a = try picture("a")
        try write("![](attachments/a.png)", to: "Work/Plain.md")

        let removal = await store.removeOriginals([a], keepingThoseNamedIn: { [] })

        #expect(removal == PictureRemovalReport(namedElsewhere: [a]))
        #expect(exists(a))
        #expect(try listed() == nil, "a picture another note shows is never on the list")
    }

    // MARK: Folders of pictures shared through a link, and notes folders renamed or moved

    /// A folder of pictures that is a link may be shared with notes kept elsewhere, which the check never reads.
    @Test func anOriginalInASharedFolderOfPicturesStays() async throws {
        let shared = folder.url.appending(path: "Shared pictures", directoryHint: .isDirectory)
        try FileManager.default.createDirectory(at: shared, withIntermediateDirectories: true)
        try FileManager.default.createSymbolicLink(
            at: folder.notes.appending(path: Attachments.folderName), withDestinationURL: shared)
        let a = try picture("a")

        let removal = await store.removeOriginals([a], keepingThoseNamedIn: { [] })

        #expect(removal == PictureRemovalReport(shared: [a]))
        #expect(exists(a))
    }

    /// Held back through a link in one notes folder, then the folder that really holds the pictures is opened: the
    /// first folder's notes, which this store never reads, may still show it. The entry is as
    /// earlier builds wrote it: it names no notes folder.
    @Test func anOriginalHeldBackThroughALinkStaysWhenItsRealFolderIsOpened() async throws {
        let other = try TemporaryFolder()
        let real = Attachments.folder(in: other.notes)
        try FileManager.default.createDirectory(at: real, withIntermediateDirectories: true)
        try FileManager.default.createSymbolicLink(
            at: folder.notes.appending(path: Attachments.folderName), withDestinationURL: real)
        let a = try picture("a")
        try write("![](attachments/a.png)", to: "Plain.md")
        try JSONEncoder().encode([try entry(a.standardizedFileURL.path, isOlder: true)]).write(to: list)
        let next = store(of: other)

        let removal = await next.retryHeldBack(keepingThoseNamedIn: { [] })

        #expect(removal == PictureRemovalReport(shared: [a.standardizedFileURL]))
        #expect(exists(a))
        #expect(try listed()?.count == 1, "it stays listed")
    }

    /// Another notes folder, whose real folder of pictures this one's `attachments` is a link to, with a picture.
    private func folderSharingItsPictures() throws -> (folder: TemporaryFolder, picture: URL) {
        let other = try TemporaryFolder()
        let picture = try other.picture("a")
        try FileManager.default.createSymbolicLink(
            at: folder.notes.appending(path: Attachments.folderName),
            withDestinationURL: Attachments.folder(in: other.notes))
        return (other, picture)
    }

    /// A store of another notes folder that shares this one's list, opened now: the newest one removes originals.
    private func store(of other: TemporaryFolder) -> NoteStore { openStore(folder: other.notes) }

    /// A note may write a picture's path in full, or in other letter case: the link it was held back through is known
    /// all the same.
    @Test(arguments: ["attachments/a.png", "Attachments/a.png", "in full"])
    func anOriginalHeldBackThroughALinkStaysHoweverItsPathIsWritten(path: String) async throws {
        let (other, real) = try folderSharingItsPictures()
        let original = path == "in full" ? real : folder.notes.appending(path: path)
        guard exists(original) else { return }  // a disk that tells letter case apart

        #expect(await store.removeOriginals([original], keepingThoseNamedIn: { [] }).shared == [original])
        let removal = await store(of: other).retryHeldBack(keepingThoseNamedIn: { [] })

        #expect(removal.removed.isEmpty && removal.shared.count == 1)
        #expect(exists(real))
        #expect(try listed()?.count == 1, "it stays listed")
    }

    /// Held back in both notes folders, a picture stays, and stays listed for both, while either may show it.
    @Test(arguments: [true, false])
    func aPictureTwoNotesFoldersHoldBackStaysListedForBoth(isLinkedOneFirst: Bool) async throws {
        let (other, real) = try folderSharingItsPictures()
        let linked = folder.notes.appending(path: "attachments/a.png")
        let older = other.notes.appending(path: "Old.md")
        try FileManager.default.moveItem(at: olderNote(at: "Old.md"), to: older)
        for isLinked in [isLinkedOneFirst, !isLinkedOneFirst] {
            let store = isLinked ? store(of: folder) : store(of: other)
            _ = await store.removeOriginals([isLinked ? linked : real], keepingThoseNamedIn: { [] })
        }
        #expect(try listed()?.count == 2)
        _ = await store(of: folder).retryHeldBack(keepingThoseNamedIn: { [] })
        #expect(try listed()?.count == 2, "a retry in the folder with the link drops neither")

        try FileManager.default.removeItem(at: older)
        let removal = await store(of: other).retryHeldBack(keepingThoseNamedIn: { [] })

        #expect(removal.removed.isEmpty && removal.shared.count == 1)
        #expect(exists(real))
        #expect(try listed()?.count == 2)
    }

    /// Sealed or deleted in the notes folder that really holds it, a picture another one holds back stays: that one's
    /// notes may show it.
    @Test func aPictureAnotherNotesFolderHoldsBackStays() async throws {
        let (other, real) = try folderSharingItsPictures()
        let linked = folder.notes.appending(path: "attachments/a.png")
        _ = await store.removeOriginals([linked], keepingThoseNamedIn: { [] })
        let next = store(of: other)

        #expect(await next.removeOriginals([real], keepingThoseNamedIn: { [] }) == PictureRemovalReport(shared: [real]))
        let note = other.notes.appending(path: ".trash/Plain.md")
        try FileManager.default.createDirectory(at: note.deletingLastPathComponent(), withIntermediateDirectories: true)
        try "![](attachments/a.png)".write(to: note, atomically: true, encoding: .utf8)
        _ = await next.retryHeldBack(keepingThoseNamedIn: { [] })
        try await next.deleteForever(note)

        #expect(exists(real))
        #expect(try listed()?.contains { $0.notesFolder == folder.notes.resolvingSymlinksInPath().path } == true)
    }

    /// Once a folder of its own stands in the link's place, a picture held back through the link is judged by the notes
    /// folder it lies in, whichever is opened first.
    @Test func aPictureNoLinkLeadsToAnyMoreIsRemoved() async throws {
        let (other, real) = try folderSharingItsPictures()
        let link = folder.notes.appending(path: Attachments.folderName)
        _ = await store.removeOriginals([link.appending(path: "a.png")], keepingThoseNamedIn: { [] })
        try FileManager.default.removeItem(at: link)
        try FileManager.default.createDirectory(at: link, withIntermediateDirectories: true)

        _ = await store(of: folder).retryHeldBack(keepingThoseNamedIn: { [] })
        let removal = await store(of: other).retryHeldBack(keepingThoseNamedIn: { [] })

        #expect(removal.removed.count == 1)
        #expect(!exists(real))
        #expect(try listed() == nil)
    }

    /// A link that leads to another folder since, where no picture has that name, shows it no more.
    @Test func aPictureTheLinkNoLongerLeadsToIsRemoved() async throws {
        let (other, real) = try folderSharingItsPictures()
        let link = folder.notes.appending(path: Attachments.folderName)
        _ = await store.removeOriginals([link.appending(path: "a.png")], keepingThoseNamedIn: { [] })
        let elsewhere = folder.url.appending(path: "Elsewhere", directoryHint: .isDirectory)
        try FileManager.default.createDirectory(at: elsewhere, withIntermediateDirectories: true)
        try FileManager.default.removeItem(at: link)
        try FileManager.default.createSymbolicLink(at: link, withDestinationURL: elsewhere)

        let removal = await store(of: other).removeOriginals([real], keepingThoseNamedIn: { [] })

        #expect(removal == PictureRemovalReport(removed: [real]))
        #expect(!exists(real))
    }

    /// A disk not mounted can leave its folder empty: a notes folder there without its pictures may still show this
    /// one.
    @Test func aPictureHeldBackOnADiskNotMountedStays() async throws {
        let a = try picture("a")
        let entry = try #require(try HeldBackEntry.current(at: a.path, heldBackIn: URL(filePath: "/Volumes")))
        try JSONEncoder().encode([entry]).write(to: list)

        #expect(await store.retryHeldBack(keepingThoseNamedIn: { [] }) == PictureRemovalReport(shared: [a]))
        #expect(await store.removeOriginals([a], keepingThoseNamedIn: { [] }) == PictureRemovalReport(shared: [a]))
        #expect(exists(a))
        #expect(try listed()?.contains(entry) == true)
    }

    /// Another program that saves a shared picture again makes another file of it: the notes that show it through the
    /// link show that one.
    @Test func aSharedPictureSavedAgainStays() async throws {
        let (other, real) = try folderSharingItsPictures()
        let linked = folder.notes.appending(path: "attachments/a.png")
        _ = await store.removeOriginals([linked], keepingThoseNamedIn: { [] })
        try Data("png, edited".utf8).write(to: real, options: .atomic)
        let next = store(of: other)

        _ = await next.retryHeldBack(keepingThoseNamedIn: { [] })
        #expect(try listed()?.count == 1, "it stays listed")
        #expect(await next.removeOriginals([real], keepingThoseNamedIn: { [] }) == PictureRemovalReport(shared: [real]))
        #expect(exists(real))
    }

    /// An open note that names a shared picture in the folder it lies in takes no other folder's entry off the list.
    @Test func aNoteThatNamesASharedPictureLeavesItListed() async throws {
        let (other, _) = try folderSharingItsPictures()
        let linked = folder.notes.appending(path: "attachments/a.png")
        _ = await store.removeOriginals([linked], keepingThoseNamedIn: { [] })

        let removal = await store(of: other).retryHeldBack(keepingThoseNamedIn: { ["![](attachments/a.png)"] })

        #expect(removal.namedElsewhere.count == 1)
        #expect(try listed()?.count == 1)
    }

    /// A notes folder renamed since takes the originals it holds back along: they are its own, shared with no other.
    @Test(arguments: [true, false]) func anOriginalInARenamedNotesFolderIsRemoved(isRetried: Bool) async throws {
        let a = try picture("a")
        try olderNote(at: "Old.md")
        #expect(await store.removeOriginals([a], keepingThoseNamedIn: { [] }).heldBack == [a])
        let renamed = folder.url.appending(path: "Renamed", directoryHint: .isDirectory)
        try FileManager.default.moveItem(at: folder.notes, to: renamed)
        try FileManager.default.removeItem(at: renamed.appending(path: "Old.md"))
        let moved = renamed.appending(path: "attachments/a.png")
        let next = openStore(folder: renamed)

        let removal =
            isRetried
            ? await next.retryHeldBack(keepingThoseNamedIn: { [] })
            : await next.removeOriginals([moved], keepingThoseNamedIn: { [] })

        #expect(removal == PictureRemovalReport(removed: [moved]))
        #expect(!exists(moved))
        if isRetried { #expect(try listed() == nil) }
    }

    /// The folder a link led to, moved into the link's place, still holds what was held back through it.
    @Test func anOriginalInAFolderMovedIntoTheLinksPlaceIsRemoved() async throws {
        let pictures = folder.url.appending(path: "Pictures", directoryHint: .isDirectory)
        try FileManager.default.createDirectory(at: pictures, withIntermediateDirectories: true)
        try Data("png".utf8).write(to: pictures.appending(path: "a.png"))
        let attachments = folder.notes.appending(path: Attachments.folderName)
        try FileManager.default.createSymbolicLink(at: attachments, withDestinationURL: pictures)
        let a = attachments.appending(path: "a.png")
        #expect(await store.removeOriginals([a], keepingThoseNamedIn: { [] }) == PictureRemovalReport(shared: [a]))
        try FileManager.default.removeItem(at: attachments)
        try FileManager.default.moveItem(at: pictures, to: attachments)

        #expect(await store.retryHeldBack(keepingThoseNamedIn: { [] }) == PictureRemovalReport(removed: [a]))
        #expect(!exists(a))
        #expect(try listed() == nil)
    }

    /// Pictures moved to another notes folder, with a link to it left in their place, are that folder's now, and the
    /// first one's notes show them through the link.
    @Test func aPictureMovedBehindALinkStays() async throws {
        let a = try picture("a")
        try olderNote(at: "Old.md")
        #expect(await store.removeOriginals([a], keepingThoseNamedIn: { [] }).heldBack == [a])
        let other = try TemporaryFolder()
        let attachments = Attachments.folder(in: folder.notes)
        try FileManager.default.moveItem(at: attachments, to: Attachments.folder(in: other.notes))
        try FileManager.default.createSymbolicLink(
            at: attachments, withDestinationURL: Attachments.folder(in: other.notes))
        let real = other.notes.appending(path: "attachments/a.png")
        let next = store(of: other)

        #expect(await next.retryHeldBack(keepingThoseNamedIn: { [] }).removed.isEmpty)
        #expect(await next.removeOriginals([real], keepingThoseNamedIn: { [] }) == PictureRemovalReport(shared: [real]))
        #expect(exists(real))
    }

    /// The notes folder that holds the pictures renamed, and the link pointed at it again: what it shows stays, in a
    /// folder among the pictures or saved again by another program too.
    @Test(arguments: ["a.png", "Sub/a.png"], [true, false])
    func aSharedPictureInARenamedNotesFolderStays(name: String, isSavedAgain: Bool) async throws {
        let (other, _) = try folderSharingItsPictures()
        let link = Attachments.folder(in: folder.notes)
        let linked = link.appending(path: name)
        try FileManager.default.createDirectory(
            at: linked.deletingLastPathComponent(), withIntermediateDirectories: true)
        try Data("png".utf8).write(to: linked)
        #expect(await store.removeOriginals([linked], keepingThoseNamedIn: { [] }).shared == [linked])
        let renamed = other.url.appending(path: "Renamed", directoryHint: .isDirectory)
        try FileManager.default.moveItem(at: other.notes, to: renamed)
        try FileManager.default.removeItem(at: link)
        try FileManager.default.createSymbolicLink(at: link, withDestinationURL: Attachments.folder(in: renamed))
        let real = Attachments.folder(in: renamed).appending(path: name)
        if isSavedAgain { try Data("png, edited".utf8).write(to: real, options: .atomic) }
        let next = openStore(folder: renamed)

        #expect(await next.removeOriginals([real], keepingThoseNamedIn: { [] }) == PictureRemovalReport(shared: [real]))
        #expect(exists(real))
    }

    /// A hard link to an original in another notes folder, as a tool that removes duplicates leaves, is that folder's
    /// own file, never the original moved there.
    @Test func aHardLinkInAnotherNotesFolderIsNoMovedOriginal() async throws {
        let a = try picture("a")
        try olderNote(at: "Old.md")
        _ = await store.removeOriginals([a], keepingThoseNamedIn: { [] })
        let other = try TemporaryFolder()
        let linked = other.notes.appending(path: "attachments/a.png")
        try FileManager.default.createDirectory(
            at: linked.deletingLastPathComponent(), withIntermediateDirectories: true)
        try FileManager.default.linkItem(at: a, to: linked)

        #expect(await store(of: other).retryHeldBack(keepingThoseNamedIn: { [] }) == PictureRemovalReport())
        #expect(exists(linked))
        #expect(try listed()?.count == 1, "the first folder's entry waits for its own check")
    }

    /// Opened again under its old path, which is made anew, a renamed notes folder's new namesake keeps its entries for
    /// it.
    @Test func aFolderMadeAnewKeepsTheRenamedOnesEntries() async throws {
        let a = try picture("a")
        try olderNote(at: "Old.md")
        _ = await store.removeOriginals([a], keepingThoseNamedIn: { [] })
        let renamed = folder.url.appending(path: "Renamed", directoryHint: .isDirectory)
        try FileManager.default.moveItem(at: folder.notes, to: renamed)
        try write("# New", to: "New.md")

        _ = await store(of: folder).retryHeldBack(keepingThoseNamedIn: { [] })
        #expect(try listed()?.count == 1, "the picture is still on the disk")
        try FileManager.default.removeItem(at: renamed.appending(path: "Old.md"))
        let next = openStore(folder: renamed)

        #expect(await next.retryHeldBack(keepingThoseNamedIn: { [] }).removed.count == 1)
        #expect(try listed() == nil)
    }

    /// The old notes folder opened once more, left empty, does not drop the entry of a picture moved out with the
    /// notes.
    @Test(arguments: [true, false]) func anOriginalMovedAwayStaysListed(isOldOneDeleted: Bool) async throws {
        let a = try picture("a")
        let older = try olderNote(at: "Old.md")
        _ = await store.removeOriginals([a], keepingThoseNamedIn: { [] })
        let other = try TemporaryFolder()
        try FileManager.default.moveItem(
            at: Attachments.folder(in: folder.notes), to: Attachments.folder(in: other.notes))
        try FileManager.default.removeItem(at: isOldOneDeleted ? folder.notes : older)

        _ = await store(of: folder).retryHeldBack(keepingThoseNamedIn: { [] })
        #expect(try listed()?.count == 1, "the picture is still on the disk")

        #expect(await store(of: other).retryHeldBack(keepingThoseNamedIn: { [] }).removed.count == 1)
        #expect(try listed() == nil)
    }

    /// Pictures moved to another notes folder before their notes: a note left behind may name them, and that folder's
    /// check never reads it.
    @Test func anOriginalMovedBeforeItsNotesStays() async throws {
        let a = try picture("a")
        try olderNote(at: "Old.md")
        _ = await store.removeOriginals([a], keepingThoseNamedIn: { [] })
        let other = try TemporaryFolder()
        try FileManager.default.moveItem(
            at: Attachments.folder(in: folder.notes), to: Attachments.folder(in: other.notes))

        #expect(await store(of: other).retryHeldBack(keepingThoseNamedIn: { [] }) == PictureRemovalReport())
        #expect(exists(other.notes.appending(path: "attachments/a.png")))
        #expect(try listed()?.count == 1)
    }

    /// The notes folder on another disk under the same path, as on a new Mac: its own entries never stand in the way of
    /// its own removals.
    @Test(arguments: [true, false], [true, false])
    func anEntryOfTheSameFolderOnAnotherDiskIsItsOwn(isRetried: Bool, isCloned: Bool) async throws {
        let a = try picture("a")
        let older = try olderNote(at: "Old.md")
        _ = await store.removeOriginals([a], keepingThoseNamedIn: { [] })
        try FileManager.default.removeItem(at: older)
        var entry = try #require(try listed()?.first)
        entry.notesFolderIdentity?.disk = UUID().uuidString
        if !isCloned { entry.inode += 1 }  // a copy has a number of its own, unless the whole disk was copied
        try JSONEncoder().encode([entry]).write(to: list)

        let removal =
            isRetried
            ? await store.retryHeldBack(keepingThoseNamedIn: { [] })
            : await store.removeOriginals([a], keepingThoseNamedIn: { [] })

        #expect(removal.removed.count == 1 && removal.shared.isEmpty)
        #expect(!exists(a))
        _ = await store.retryHeldBack(keepingThoseNamedIn: { [] })
        #expect(try listed() == nil, "the picture is gone: its entry leaves the list")
    }

    /// A copy of the notes folder on another disk whose picture is not there yet, or is another file: the entry waits,
    /// and is taken over once the picture is there.
    @Test func anEntryOnAnotherDiskWaitsForItsPicture() async throws {
        let a = try picture("a")
        let older = try olderNote(at: "Old.md")
        _ = await store.removeOriginals([a], keepingThoseNamedIn: { [] })
        try FileManager.default.removeItem(at: older)
        var entry = try #require(try listed()?.first)
        entry.notesFolderIdentity?.disk = UUID().uuidString
        entry.inode += 1
        try JSONEncoder().encode([entry]).write(to: list)
        let aside = folder.url.appending(path: "a.png")
        try FileManager.default.moveItem(at: a, to: aside)

        _ = await store.retryHeldBack(keepingThoseNamedIn: { [] })
        #expect(try listed()?.count == 1, "not there")

        try Data([9]).write(to: a)
        _ = await store.retryHeldBack(keepingThoseNamedIn: { [] })
        #expect(try listed()?.count == 1, "another file")
        #expect(exists(a))

        try FileManager.default.removeItem(at: a)
        try FileManager.default.moveItem(at: aside, to: a)
        #expect(await store.retryHeldBack(keepingThoseNamedIn: { [] }).removed.count == 1)
        #expect(!exists(a))
    }

    /// A copy on another disk that another program saved again is no longer the picture held back, though it kept its
    /// creation date.
    @Test func aCopySavedAgainOnAnotherDiskStays() async throws {
        let a = try picture("a")
        let older = try olderNote(at: "Old.md")
        _ = await store.removeOriginals([a], keepingThoseNamedIn: { [] })
        try FileManager.default.removeItem(at: older)
        var entry = try #require(try listed()?.first)
        entry.notesFolderIdentity?.disk = UUID().uuidString
        entry.inode += 1
        try JSONEncoder().encode([entry]).write(to: list)
        try Data("png, edited".utf8).write(to: a)  // in place: the creation date stays, as a safe save keeps it

        #expect(await store.retryHeldBack(keepingThoseNamedIn: { [] }).removed.isEmpty)
        #expect(exists(a))
    }

    /// Once Leaf has seen a folder's pictures behind a link, a folder that takes its place, link and all, still shows
    /// them.
    @Test func aPictureSeenBehindALinkStaysWhenItsNotesMoveOn() async throws {
        let a = try picture("a")
        try olderNote(at: "Old.md")
        _ = await store.removeOriginals([a], keepingThoseNamedIn: { [] })
        let other = try TemporaryFolder()
        let link = Attachments.folder(in: folder.notes)
        try FileManager.default.moveItem(at: link, to: Attachments.folder(in: other.notes))
        try FileManager.default.createSymbolicLink(at: link, withDestinationURL: Attachments.folder(in: other.notes))
        _ = await store(of: folder).retryHeldBack(keepingThoseNamedIn: { [] })
        try FileManager.default.copyItem(at: folder.notes, to: folder.url.appending(path: "Restored"))
        try FileManager.default.removeItem(at: folder.notes)

        #expect(await store(of: other).retryHeldBack(keepingThoseNamedIn: { [] }).removed.isEmpty)
        #expect(exists(other.notes.appending(path: "attachments/a.png")))
        #expect(try listed()?.count == 1)
    }

    /// A shared picture deleted and put back is shown by the same notes again: a retry in between keeps its entry.
    @Test func aSharedPicturePutBackStays() async throws {
        let (other, real) = try folderSharingItsPictures()
        let linked = folder.notes.appending(path: "attachments/a.png")
        _ = await store.removeOriginals([linked], keepingThoseNamedIn: { [] })
        try FileManager.default.removeItem(at: real)
        let next = store(of: other)
        _ = await next.retryHeldBack(keepingThoseNamedIn: { [] })
        try Data("png".utf8).write(to: real)

        #expect(await next.removeOriginals([real], keepingThoseNamedIn: { [] }) == PictureRemovalReport(shared: [real]))
        #expect(exists(real))
    }

    /// Another folder made under the name of a notes folder renamed since says nothing of what that one's notes show;
    /// its own next check brings the entry along.
    @Test(arguments: [true, false])
    func aPictureARenamedNotesFolderSharesStays(isRetriedThere: Bool) async throws {
        let (other, real) = try folderSharingItsPictures()
        _ = await store.removeOriginals(
            [folder.notes.appending(path: "attachments/a.png")], keepingThoseNamedIn: { [] })
        let renamed = folder.url.appending(path: "Renamed", directoryHint: .isDirectory)
        try FileManager.default.moveItem(at: folder.notes, to: renamed)
        try FileManager.default.createDirectory(at: folder.notes, withIntermediateDirectories: true)
        if isRetriedThere {
            let there = openStore(folder: renamed)
            _ = await there.retryHeldBack(keepingThoseNamedIn: { [] })
            #expect(try listed()?.map(\.notesFolder) == [renamed.resolvingSymlinksInPath().path])
        }

        let removal = await store(of: other).removeOriginals([real], keepingThoseNamedIn: { [] })

        #expect(removal == PictureRemovalReport(shared: [real]))
        #expect(exists(real))
    }

    /// Pointed at a copy of the pictures, the link shows the copy: that one stays, and the first one is judged by the
    /// notes folder it lies in.
    @Test func aLinkPointedAtACopySharesOnlyTheCopy() async throws {
        let (other, real) = try folderSharingItsPictures()
        let link = Attachments.folder(in: folder.notes)
        _ = await store.removeOriginals([link.appending(path: "a.png")], keepingThoseNamedIn: { [] })
        let third = try TemporaryFolder()
        let copy = Attachments.folder(in: third.notes)
        try FileManager.default.copyItem(at: Attachments.folder(in: other.notes), to: copy)
        try FileManager.default.removeItem(at: link)
        try FileManager.default.createSymbolicLink(at: link, withDestinationURL: copy)
        let copied = copy.appending(path: "a.png")

        #expect(
            await store(of: other).removeOriginals([real], keepingThoseNamedIn: { [] })
                == PictureRemovalReport(removed: [real]))
        #expect(
            await store(of: third).removeOriginals([copied], keepingThoseNamedIn: { [] })
                == PictureRemovalReport(shared: [copied]))
        #expect(!exists(real) && exists(copied))
    }

    /// An original in a folder among the pictures goes along with a renamed notes folder too.
    @Test func anOriginalDeepInARenamedNotesFolderIsRemoved() async throws {
        let b = folder.notes.appending(path: "attachments/Sub/b.png")
        try FileManager.default.createDirectory(at: b.deletingLastPathComponent(), withIntermediateDirectories: true)
        try Data("png".utf8).write(to: b)
        try olderNote(at: "Old.md")
        #expect(await store.removeOriginals([b], keepingThoseNamedIn: { [] }).heldBack == [b])
        let renamed = folder.url.appending(path: "Renamed", directoryHint: .isDirectory)
        try FileManager.default.moveItem(at: folder.notes, to: renamed)
        try FileManager.default.removeItem(at: renamed.appending(path: "Old.md"))
        let next = openStore(folder: renamed)

        #expect(await next.retryHeldBack(keepingThoseNamedIn: { [] }).removed.count == 1)
        #expect(!exists(renamed.appending(path: "attachments/Sub/b.png")))
        #expect(try listed() == nil)
    }

    /// The notes moved into another folder take their originals along, whether the old one is left empty or deleted,
    /// and the new one's check removes them.
    @Test(arguments: [true, false], [true, false])
    func anOriginalMovedToANewNotesFolderIsRemoved(isOldOneDeleted: Bool, isRetried: Bool) async throws {
        let a = try picture("a")
        try olderNote(at: "Old.md")
        #expect(await store.removeOriginals([a], keepingThoseNamedIn: { [] }).heldBack == [a])
        let other = try TemporaryFolder()
        let moved = other.notes.appending(path: "attachments/a.png")
        try FileManager.default.moveItem(
            at: Attachments.folder(in: folder.notes), to: Attachments.folder(in: other.notes))
        try FileManager.default.removeItem(
            at: isOldOneDeleted ? folder.notes : folder.notes.appending(path: "Old.md"))
        let next = store(of: other)

        let removal =
            isRetried
            ? await next.retryHeldBack(keepingThoseNamedIn: { [] })
            : await next.removeOriginals([moved], keepingThoseNamedIn: { [] })

        #expect(removal.removed.count == 1 && removal.shared.isEmpty)
        #expect(!exists(moved))
        #expect(try listed() == nil)
    }

    /// So do notes moved into a folder inside the old one: the new notes folder is read by its own check, and does not
    /// count as notes left behind.
    @Test func anOriginalMovedIntoAFolderInsideTheOldOneIsRemoved() async throws {
        let a = try picture("a")
        try olderNote(at: "Old.md")
        _ = await store.removeOriginals([a], keepingThoseNamedIn: { [] })
        let inner = folder.notes.appending(path: "Leaf", directoryHint: .isDirectory)
        try FileManager.default.createDirectory(at: inner, withIntermediateDirectories: true)
        try FileManager.default.moveItem(at: Attachments.folder(in: folder.notes), to: Attachments.folder(in: inner))
        try FileManager.default.removeItem(at: folder.notes.appending(path: "Old.md"))
        try Data("# Plain".utf8).write(to: inner.appending(path: "Plain.md"))
        let next = openStore(folder: inner)

        #expect(await next.retryHeldBack(keepingThoseNamedIn: { [] }).removed.count == 1)
        #expect(!exists(inner.appending(path: "attachments/a.png")))
    }

    /// So does one in a notes folder made anew under the old path, as by hand from what was in it.
    @Test func anOriginalInAFolderMadeAnewIsRemoved() async throws {
        let a = try picture("a")
        try olderNote(at: "Old.md")
        _ = await store.removeOriginals([a], keepingThoseNamedIn: { [] })
        let attachments = Attachments.folder(in: folder.notes)
        let aside = folder.url.appending(path: "Aside", directoryHint: .isDirectory)
        try FileManager.default.moveItem(at: attachments, to: aside)
        try FileManager.default.removeItem(at: folder.notes)
        try FileManager.default.createDirectory(at: folder.notes, withIntermediateDirectories: true)
        try FileManager.default.moveItem(at: aside, to: attachments)

        #expect(await store(of: folder).retryHeldBack(keepingThoseNamedIn: { [] }).removed.count == 1)
        #expect(!exists(a))
    }

    /// A folder made anew under the old path is another one while the old one still holds a note that may name the
    /// picture: brought over later, that note shows it again.
    @Test func aPictureOfNotesLeftInTheRenamedFolderStays() async throws {
        let a = try picture("a")
        try olderNote(at: "Old.md")
        _ = await store.removeOriginals([a], keepingThoseNamedIn: { [] })
        let old = folder.url.appending(path: "Notes old", directoryHint: .isDirectory)
        try FileManager.default.moveItem(at: folder.notes, to: old)
        try FileManager.default.createDirectory(at: folder.notes, withIntermediateDirectories: true)
        try FileManager.default.moveItem(at: Attachments.folder(in: old), to: Attachments.folder(in: folder.notes))

        #expect(await store(of: folder).retryHeldBack(keepingThoseNamedIn: { [] }) == PictureRemovalReport())
        #expect(exists(a))
        #expect(try listed()?.count == 1)
    }

    /// The same on a disk that has no identifier, such as a server's, with the pictures moved or copied: where the
    /// first folder went is not known there.
    @Test(arguments: [true, false]) func aPictureOfNotesLeftOnADiskWithNoIdentifierStays(isMoved: Bool) async throws {
        let a = try picture("a")
        try olderNote(at: "Old.md")
        _ = await store.removeOriginals([a], keepingThoseNamedIn: { [] })
        var entry = try #require(try listed()?.first)
        entry.notesFolderIdentity?.disk = nil
        try JSONEncoder().encode([entry]).write(to: list)
        let old = folder.url.appending(path: "Notes old", directoryHint: .isDirectory)
        try FileManager.default.moveItem(at: folder.notes, to: old)
        try FileManager.default.createDirectory(at: folder.notes, withIntermediateDirectories: true)
        let (from, to) = (Attachments.folder(in: old), Attachments.folder(in: folder.notes))
        if isMoved {
            try FileManager.default.moveItem(at: from, to: to)
        } else {
            try FileManager.default.copyItem(at: from, to: to)
        }

        #expect(await openStore().retryHeldBack(keepingThoseNamedIn: { [] }) == PictureRemovalReport())
        #expect(exists(a))
        #expect(try listed()?.count == 1)
    }

    /// The notes folder deleted with its pictures and made anew under its path: no other store judges the entry of the
    /// first one, so this one lets it go.
    @Test func anEntryOfADeletedNotesFolderLeavesTheListWithItsPicture() async throws {
        let a = try picture("a")
        try olderNote(at: "Old.md")
        _ = await store.removeOriginals([a], keepingThoseNamedIn: { [] })
        try FileManager.default.removeItem(at: folder.notes)
        try FileManager.default.createDirectory(at: folder.notes, withIntermediateDirectories: true)

        #expect(await openStore().retryHeldBack(keepingThoseNamedIn: { [] }) == PictureRemovalReport())
        #expect(try listed() == nil)
    }

    /// The notes moved into another folder take their originals along also when a link to it, or a folder of the same
    /// name in other letters, stands at the old path.
    @Test(arguments: ["New", "NOTES"]) func anOriginalMovedFromUnderAPathStillInUseIsRemoved(name: String) async throws
    {
        let a = try picture("a")
        try olderNote(at: "Old.md")
        _ = await store.removeOriginals([a], keepingThoseNamedIn: { [] })
        let aside = folder.url.appending(path: "Aside", directoryHint: .isDirectory)
        try FileManager.default.moveItem(at: Attachments.folder(in: folder.notes), to: aside)
        try FileManager.default.removeItem(at: folder.notes)
        let new = folder.url.appending(path: name, directoryHint: .isDirectory)
        try FileManager.default.createDirectory(at: new, withIntermediateDirectories: true)
        try FileManager.default.moveItem(at: aside, to: Attachments.folder(in: new))
        if name == "New" { try FileManager.default.createSymbolicLink(at: folder.notes, withDestinationURL: new) }
        let next = NoteStore(folder: new, recoveryFolder: folder.recovery, heldBackList: list)

        #expect(await next.retryHeldBack(keepingThoseNamedIn: { [] }).removed.count == 1)
        #expect(!exists(a))
        #expect(try listed() == nil)
    }

    /// Pictures copied to another notes folder, with a link to them left in their place: the notes there still show the
    /// copy, with their folder renamed since or on a disk not there now.
    @Test(arguments: [true, false]) func aPictureCopiedBehindALinkStays(isRenamed: Bool) async throws {
        let a = try picture("a")
        try olderNote(at: "Old.md")
        _ = await store.removeOriginals([a], keepingThoseNamedIn: { [] })
        let other = try TemporaryFolder()
        let attachments = Attachments.folder(in: folder.notes)
        try FileManager.default.copyItem(at: attachments, to: Attachments.folder(in: other.notes))
        try FileManager.default.removeItem(at: attachments)
        try FileManager.default.createSymbolicLink(
            at: attachments, withDestinationURL: Attachments.folder(in: other.notes))
        if isRenamed {
            try FileManager.default.moveItem(at: folder.notes, to: folder.url.appending(path: "Renamed"))
        } else {
            var entry = try #require(try listed()?.first)
            (entry.notesFolder, entry.path) = ("/Volumes/Gone/Notes", "/Volumes/Gone/Notes/attachments/a.png")
            entry.notesFolderIdentity?.disk = UUID().uuidString
            try JSONEncoder().encode([entry]).write(to: list)
        }
        let copy = other.notes.appending(path: "attachments/a.png")

        let removal = await store(of: other).removeOriginals([copy], keepingThoseNamedIn: { [] })

        #expect(removal == PictureRemovalReport(shared: [copy]))
        #expect(exists(copy))
    }

    /// The other notes folder renamed, the link pointed at it again and the folder with the link opened, then renamed
    /// too: a picture saved again meanwhile is still shown through the link.
    @Test func anEntryFollowedThroughALinkStaysShared() async throws {
        let (other, _) = try folderSharingItsPictures()
        let link = Attachments.folder(in: folder.notes)
        _ = await store.removeOriginals([link.appending(path: "a.png")], keepingThoseNamedIn: { [] })
        let renamed = other.url.appending(path: "Renamed", directoryHint: .isDirectory)
        try FileManager.default.moveItem(at: other.notes, to: renamed)
        try FileManager.default.removeItem(at: link)
        try FileManager.default.createSymbolicLink(at: link, withDestinationURL: Attachments.folder(in: renamed))
        _ = await store(of: folder).retryHeldBack(keepingThoseNamedIn: { [] })
        try FileManager.default.moveItem(at: folder.notes, to: folder.url.appending(path: "Moved"))
        let real = Attachments.folder(in: renamed).appending(path: "a.png")
        try Data("png, edited".utf8).write(to: real, options: .atomic)
        let next = openStore(folder: renamed)

        #expect(await next.removeOriginals([real], keepingThoseNamedIn: { [] }) == PictureRemovalReport(shared: [real]))
        #expect(exists(real))
    }

    /// A new notes folder under the old one's name, with the old one's pictures and a link to them left in the old one,
    /// is not the old one: its notes still show them.
    @Test func aNewFolderUnderTheOldNameIsAnotherNotesFolder() async throws {
        let a = try picture("a")
        try olderNote(at: "Old.md")
        _ = await store.removeOriginals([a], keepingThoseNamedIn: { [] })
        let old = folder.url.appending(path: "Notes old", directoryHint: .isDirectory)
        try FileManager.default.moveItem(at: folder.notes, to: old)
        try FileManager.default.createDirectory(at: folder.notes, withIntermediateDirectories: true)
        let attachments = Attachments.folder(in: folder.notes)
        try FileManager.default.moveItem(at: Attachments.folder(in: old), to: attachments)
        try FileManager.default.createSymbolicLink(at: Attachments.folder(in: old), withDestinationURL: attachments)

        #expect(await store(of: folder).retryHeldBack(keepingThoseNamedIn: { [] }).removed.isEmpty)
        #expect(exists(a))
        #expect(try listed()?.count == 1)
    }

    /// A notes folder left with no `attachments` after its notes showed pictures through a link may have been emptied
    /// into another one, link and all.
    @Test func aPictureSharedByNotesMovedAwayStays() async throws {
        let (other, real) = try folderSharingItsPictures()
        let link = Attachments.folder(in: folder.notes)
        _ = await store.removeOriginals([link.appending(path: "a.png")], keepingThoseNamedIn: { [] })
        let next = try TemporaryFolder()
        try FileManager.default.moveItem(at: link, to: Attachments.folder(in: next.notes))
        _ = await store(of: next).retryHeldBack(keepingThoseNamedIn: { [] })

        let removal = await store(of: other).removeOriginals([real], keepingThoseNamedIn: { [] })

        #expect(removal == PictureRemovalReport(shared: [real]))
        #expect(exists(real))
    }

    /// A shared picture renamed where it lies is the same file, which the other notes may show by its new name.
    @Test func aSharedPictureRenamedStays() async throws {
        let (other, real) = try folderSharingItsPictures()
        _ = await store.removeOriginals(
            [folder.notes.appending(path: "attachments/a.png")], keepingThoseNamedIn: { [] })
        let renamed = other.notes.appending(path: "attachments/photo.png")
        try FileManager.default.moveItem(at: real, to: renamed)
        let next = store(of: other)
        _ = await next.retryHeldBack(keepingThoseNamedIn: { [] })

        #expect(
            await next.removeOriginals([renamed], keepingThoseNamedIn: { [] })
                == PictureRemovalReport(shared: [renamed]))
        #expect(exists(renamed))
    }

    /// Only a notes folder's own folder of pictures counts, not a link of that name above the notes folder.
    @Test func aLinkCalledAttachmentsAboveTheNotesHoldsNothingBack() async throws {
        let disk = folder.url.appending(path: "Disk", directoryHint: .isDirectory)
        try FileManager.default.createDirectory(at: disk.appending(path: "Notes"), withIntermediateDirectories: true)
        let link = folder.url.appending(path: Attachments.folderName)
        try FileManager.default.createSymbolicLink(at: link, withDestinationURL: disk)
        let notes = link.appending(path: "Notes", directoryHint: .isDirectory)
        let a = try Attachments.save(Data("png".utf8), preferredName: "a", fileExtension: "png", in: notes).url
        let store = openStore(folder: notes)

        #expect(await store.removeOriginals([a], keepingThoseNamedIn: { [] }) == PictureRemovalReport(removed: [a]))
        #expect(!exists(a))
    }

    /// The folder of pictures is moved away and a link put in its place while the notes are read.
    @Test func anOriginalStaysWhenItsFolderBecomesALinkDuringTheWalk() async throws {
        let a = try picture("a")
        let attachments = Attachments.folder(in: folder.notes)
        let moved = folder.url.appending(path: "Moved pictures", directoryHint: .isDirectory)
        let store = openStore(beforeRemovingOriginal: { _ in
            // One that fails shows below: the picture is then removed.
            try? FileManager.default.moveItem(at: attachments, to: moved)
            // The same.
            try? FileManager.default.createSymbolicLink(at: attachments, withDestinationURL: moved)
        })

        let removal = await store.removeOriginals([a], keepingThoseNamedIn: { [] })

        #expect(removal == PictureRemovalReport(heldBack: [a]))
        #expect(exists(a))
    }

    // MARK: What holds an original back, and what the list then says

    @Test func theOpenNotesTextKeepsAnOriginal() async throws {
        let a = try picture("a")

        let removal = await store.removeOriginals([a], keepingThoseNamedIn: { ["![](attachments/a.png)"] })

        #expect(removal == PictureRemovalReport(namedElsewhere: [a]))
        #expect(exists(a))
    }

    @Test func anOlderEncryptedNoteHoldsOriginalsBack() async throws {
        let a = try picture("a")
        let older = try olderNote(at: ".trash/Old.md")

        let removal = await store.removeOriginals([a], keepingThoseNamedIn: { [] })

        #expect(removal.removed.isEmpty && removal.namedElsewhere.isEmpty)
        #expect(removal.heldBack == [a])
        #expect(removal.olderNotes.map { $0.resolvingSymlinksInPath() } == [older.resolvingSymlinksInPath()])
        #expect(exists(a))
        #expect(try listed() == [entry(a.standardizedFileURL.path)])

        try await store.deleteForever(older)
        let retry = await store.retryHeldBack(keepingThoseNamedIn: { [] })

        #expect(retry == PictureRemovalReport(removed: [a]))
        #expect(!exists(a))
        #expect(try listed() == nil, "an empty list is no file")
    }

    /// An original held back twice, by two Encrypts or a retry, is listed once.
    @Test func anOriginalHeldBackTwiceIsListedOnce() async throws {
        let a = try picture("a")
        try olderNote(at: "Old.md")

        _ = await store.removeOriginals([a], keepingThoseNamedIn: { [] })
        _ = await store.removeOriginals([a], keepingThoseNamedIn: { [] })

        #expect(try listed() == [entry(a.standardizedFileURL.path)])
    }

    /// An original a note has linked since it was held back is that note's picture now: the retry keeps the file and
    /// takes it off the list, so no later retry removes it.
    @Test func aRetryDropsAnEntryANoteNowNames() async throws {
        let a = try picture("a")
        let older = try olderNote(at: "Old.md")
        _ = await store.removeOriginals([a], keepingThoseNamedIn: { [] })
        try FileManager.default.removeItem(at: older)
        try write("![](attachments/a.png)", to: "Plain.md")

        let retry = await store.retryHeldBack(keepingThoseNamedIn: { [] })

        #expect(retry == PictureRemovalReport(namedElsewhere: [a]))
        #expect(exists(a))
        #expect(try listed() == nil)
    }

    @Test func sealedCopiesAreNotRemembered() async throws {
        let copy = try Attachments.reserveSealed(in: folder.notes).url
        try olderNote(at: "Old.md")

        let removal = await store.removeOriginals([copy], keepingThoseNamedIn: { [] }, remembers: false)

        #expect(removal.heldBack == [copy])
        #expect(exists(copy))
        #expect(try listed() == nil)
    }

    @Test(arguments: [false, true]) func aLostListOnlyLeavesOriginals(isMalformed: Bool) async throws {
        let a = try picture("a")
        let older = try olderNote(at: "Old.md")
        _ = await store.removeOriginals([a], keepingThoseNamedIn: { [] })
        try FileManager.default.removeItem(at: list)
        if isMalformed { try Data("not a list".utf8).write(to: list) }
        try FileManager.default.removeItem(at: older)

        let retry = await store.retryHeldBack(keepingThoseNamedIn: { [] })

        #expect(retry == PictureRemovalReport())
        #expect(exists(a))
        #expect(try listed() == nil)
        if isMalformed {
            let aside = folder.url.appending(path: "Held back (damaged).json")
            #expect(try Data(contentsOf: aside) == Data("not a list".utf8), "set aside, never written over")
        }
    }

    /// The list is a file anyone can edit: only a regular file in this folder's `attachments` is ever removed through
    /// it, and an entry outside it is another notes folder's, kept as it is.
    @Test func aListEntryOutsideAttachmentsIsNeverRemoved() async throws {
        let a = try picture("a")
        let note = try write("A note", to: "Note.md")
        let outside = folder.url.appending(path: "outside.md")
        try Data("outside".utf8).write(to: outside)
        let attachments = Attachments.folder(in: folder.notes)
        let link = attachments.appending(path: "link.png")
        try FileManager.default.createSymbolicLink(at: link, withDestinationURL: note)
        let inFolder = try write("b", to: "attachments/Folder/b.png")
        let notes = folder.notes.path
        let elsewhere = try [
            "\(notes)/../outside.md", outside.path, note.path, "\(notes)/attachments/../Note.md", link.path,
        ].map { try entry($0) }
        let entries =
            try elsewhere + [attachments.path, inFolder.deletingLastPathComponent().path, a.path].map { try entry($0) }
        try JSONEncoder().encode(entries).write(to: list)

        let retry = await store.retryHeldBack(keepingThoseNamedIn: { [] })

        #expect(retry.removed.map(\.lastPathComponent) == ["a.png"])
        #expect(retry.namedElsewhere.isEmpty && retry.heldBack.isEmpty)
        #expect(!exists(a))
        #expect(exists(note) && exists(outside) && exists(inFolder))
        #expect(throws: Never.self) { try FileManager.default.destinationOfSymbolicLink(atPath: link.path) }
        #expect(try listed() == elsewhere, "only this folder's entries are settled")
    }

    @Test func anOriginalThatCannotBeRemovedIsHeldBack() async throws {
        let a = try picture("a")
        let attachments = Attachments.folder(in: folder.notes).path
        try FileManager.default.setAttributes([.posixPermissions: 0o555], ofItemAtPath: attachments)
        defer { restorePermissions(of: attachments) }

        let removal = await store.removeOriginals([a], keepingThoseNamedIn: { [] })

        #expect(removal == PictureRemovalReport(heldBack: [a]))
        #expect(exists(a))
        #expect(try listed() == [entry(a.standardizedFileURL.path)])
    }

    // MARK: Every spelling a note may name a picture by

    /// Leaf kept parentheses in links before 2026-09-23, and Obsidian and Typora still do.
    @Test func anOldSpellingOfTheLinkKeepsThePicture() async throws {
        let picture = try picture("image (1)")
        try write("![](attachments/image%20(1).png)", to: "Plain.md")

        let removal = await store.removeOriginals([picture], keepingThoseNamedIn: { [] })

        #expect(removal == PictureRemovalReport(namedElsewhere: [picture]))
        #expect(exists(picture))
    }

    @Test(arguments: [true, false]) func theOtherUnicodeFormOfANameKeepsThePicture(isDecomposed: Bool) async throws {
        let name = "Café.png"
        let picture = Attachments.folder(in: folder.notes).appending(
            path: isDecomposed
                ? name.decomposedStringWithCanonicalMapping : name.precomposedStringWithCanonicalMapping)
        try FileManager.default.createDirectory(
            at: picture.deletingLastPathComponent(), withIntermediateDirectories: true)
        try Data("png".utf8).write(to: picture)
        try write("![](attachments/\(isDecomposed ? "Caf%C3%A9.png" : "Cafe%CC%81.png"))", to: "Plain.md")

        let removal = await store.removeOriginals([picture], keepingThoseNamedIn: { [] })

        #expect(removal == PictureRemovalReport(namedElsewhere: [picture]))
        #expect(exists(picture))
    }

    /// A sparse file: over the limit without 16 MB written.
    @Test func aNoteTooLargeToReadHoldsThePictureBack() async throws {
        let a = try picture("a")
        let large = try write("![](attachments/a.png)", to: "Large.md")
        let handle = try FileHandle(forWritingTo: large)
        try handle.truncate(atOffset: UInt64(Attachments.largestLinkingFile + 1))
        try handle.close()

        let removal = await store.removeOriginals([a], keepingThoseNamedIn: { [] })

        #expect(removal.heldBack == [a])
        #expect(exists(a))
    }

    // MARK: The list names files, not paths alone

    /// The list is shared by every notes folder: one store never acts on another folder's entries.
    @Test func anEntryFromAnotherNotesFolderIsKeptAndNotActedOn() async throws {
        let a = try picture("a")
        let older = try olderNote(at: "Old.md")
        _ = await store.removeOriginals([a], keepingThoseNamedIn: { [] })
        try FileManager.default.removeItem(at: older)
        let otherFolder = folder.url.appending(path: "Other notes")
        let theirs = try Attachments.save(Data("png".utf8), preferredName: "a", fileExtension: "png", in: otherFolder)
            .url
        // Its own recovery folder: a store opened after this one for the same folder would hold this one's retries
        // back.
        let other = openStore(folder: otherFolder, recoveryFolder: folder.url.appending(path: "Other recovery"))

        let retried = await other.retryHeldBack(keepingThoseNamedIn: { [] })
        let ours = await store.retryHeldBack(keepingThoseNamedIn: { [] })

        #expect(retried == PictureRemovalReport())
        #expect(exists(theirs), "the other folder's picture was never held back")
        #expect(ours.removed.map(\.lastPathComponent) == ["a.png"], "the entry stayed for its own folder")
        #expect(!exists(a))
    }

    @Test func aNewFileUnderAHeldBackNameIsNeverRemoved() async throws {
        let a = try picture("a")
        let older = try olderNote(at: "Old.md")
        _ = await store.removeOriginals([a], keepingThoseNamedIn: { [] })
        try FileManager.default.removeItem(at: a)
        try Data("someone else's".utf8).write(to: a)
        try FileManager.default.removeItem(at: older)

        let retry = await store.retryHeldBack(keepingThoseNamedIn: { [] })

        #expect(retry == PictureRemovalReport())
        #expect(try Data(contentsOf: a) == Data("someone else's".utf8))
        #expect(!exists(list), "the original is gone: its entry leaves the list")
    }

    /// The same, while the folder is read for links: the file is looked at again right before it is removed.
    @Test func aFileReplacedWhileTheFolderIsReadIsNeverRemoved() async throws {
        let a = try picture("a")
        let older = try olderNote(at: "Old.md")
        _ = await store.removeOriginals([a], keepingThoseNamedIn: { [] })
        try FileManager.default.removeItem(at: older)
        let replacing = openStore(beforeRemovingOriginal: { url in
            try? FileManager.default.removeItem(at: url)  // what fails here shows in the checks below
            try? Data("someone else's".utf8).write(to: url)  // the same
        })

        let retry = await replacing.retryHeldBack(keepingThoseNamedIn: { [] })

        #expect(retry == PictureRemovalReport())
        #expect(try Data(contentsOf: a) == Data("someone else's".utf8))
        #expect(!exists(list), "the original is gone: its entry leaves the list")
    }

    @Test func anUnreachableEntryIsKept() async throws {
        let b = try write("b", to: "attachments/Locked/b.png")
        let older = try olderNote(at: "Old.md")
        _ = await store.removeOriginals([b], keepingThoseNamedIn: { [] })
        try FileManager.default.removeItem(at: older)
        let locked = b.deletingLastPathComponent().path
        try FileManager.default.setAttributes([.posixPermissions: 0o000], ofItemAtPath: locked)
        defer { restorePermissions(of: locked) }

        let unreachable = await store.retryHeldBack(keepingThoseNamedIn: { [] })
        try FileManager.default.setAttributes([.posixPermissions: 0o755], ofItemAtPath: locked)
        let reached = await store.retryHeldBack(keepingThoseNamedIn: { [] })

        #expect(unreachable == PictureRemovalReport())
        #expect(reached.removed.map(\.lastPathComponent) == ["b.png"], "the entry waited until it could be reached")
        #expect(!exists(b))
    }

    // MARK: The sweep

    /// A quit between the check and a removal leaves every original on the list, for the next retry to finish.
    @Test func everyOriginalIsListedBeforeAnyIsRemoved() async throws {
        let a = try picture("a")
        let b = try picture("b")
        let expected = try Set([a, b].map { try entry($0.standardizedFileURL.path) })
        let seen = OSAllocatedUnfairLock<[Set<HeldBackEntry>]>(initialState: [])
        let list = self.list
        let watching = openStore(beforeRemovingOriginal: { _ in
            // A list that cannot be read counts as empty, which the check below refuses.
            let entries = (try? JSONDecoder().decode([HeldBackEntry].self, from: Data(contentsOf: list))) ?? []
            seen.withLock { $0.append(Set(entries)) }
        })

        let removal = await watching.removeOriginals([a, b], keepingThoseNamedIn: { [] })

        #expect(Set(removal.removed.map(\.lastPathComponent)) == ["a.png", "b.png"])
        #expect(seen.withLock { $0 }.first == expected, "both listed before the first removal")
        #expect(try listed() == nil, "and off the list once removed")
    }

    /// One list, and a store for each notes folder, as when the folder changes during a sweep: neither writes over
    /// the other's entries.
    @Test func twoStoresSharingTheListLoseNoEntry() async throws {
        let other = try TemporaryFolder()
        let stores = [store, openStore(folder: other.notes, recoveryFolder: other.recovery)]
        var pictures: [(NoteStore, URL)] = []
        for (index, notes) in [folder.notes, other.notes].enumerated() {
            // Sealed without a list: it may name any picture, so each is held back and stays listed.
            try NoteCipher.seal("", with: NoteCipher.newLock(password: "pw", rounds: 1_000))
                .write(to: notes.appending(path: "Old.md"), atomically: true, encoding: .utf8)
            for name in 0..<40 {
                let url = try Attachments.save(Data([1]), preferredName: "\(name)", fileExtension: "png", in: notes).url
                pictures.append((stores[index], url))
            }
        }

        await withTaskGroup { group in
            for (store, picture) in pictures {
                group.addTask { _ = await store.removeOriginals([picture], keepingThoseNamedIn: { [] }) }
            }
        }

        let held = try Set((listed() ?? []).map(\.path))
        #expect(held.count == 80)
        #expect(held == Set(pictures.map(\.1.standardizedFileURL.path)))
    }

    // MARK: An original is removed only once it is on the list

    /// A store whose list lies in `folder`, a folder of its own.
    private func store(listIn folder: URL) throws -> (store: NoteStore, list: URL) {
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        let list = folder.appending(path: "Held back.json")
        return (openStore(heldBackList: list), list)
    }

    /// Not on the list, an original is never removed, and nothing would try again: it is said as unrecorded.
    @Test func aListThatCannotBeWrittenRemovesNothing() async throws {
        let a = try picture("a")
        let readOnly = folder.url.appending(path: "Read only")
        let (store, list) = try store(listIn: readOnly)
        try FileManager.default.setAttributes([.posixPermissions: 0o555], ofItemAtPath: readOnly.path)
        defer { restorePermissions(of: readOnly.path) }

        let removal = await store.removeOriginals([a], keepingThoseNamedIn: { [] })

        #expect(removal == PictureRemovalReport(unrecorded: [a]))
        #expect(exists(a), "not on the list, so not removed")
        #expect(!exists(list))
    }

    /// A list that does not decode is set aside, whole, beside it, and a new one is started: kept in place, it would
    /// stop every later picture from being sealed.
    @Test func aDamagedListIsSetAsideAndANewOneIsStarted() async throws {
        let a = try picture("a")
        let damaged = Data("[{\"path\": \"half a list".utf8)
        try damaged.write(to: list)

        let removal = await store.removeOriginals([a], keepingThoseNamedIn: { [] })

        #expect(removal == PictureRemovalReport(removed: [a]))
        let aside = try FileManager.default.contentsOfDirectory(at: folder.url, includingPropertiesForKeys: nil)
            .filter { $0.lastPathComponent.hasPrefix("Held back (damaged") }
        #expect(try aside.map { try Data(contentsOf: $0) } == [damaged])
        #expect(try listed() == nil)
    }

    /// A list that cannot be read now (not a decoding problem) is left in place and takes nothing.
    @Test func aListThatCannotBeReadIsLeftInPlace() async throws {
        let a = try picture("a")
        try FileManager.default.createDirectory(at: list, withIntermediateDirectories: true)  // not a file

        let removal = await store.removeOriginals([a], keepingThoseNamedIn: { [] })

        #expect(removal == PictureRemovalReport(unrecorded: [a]))
        #expect(exists(a))
        var isFolder: ObjCBool = false
        #expect(FileManager.default.fileExists(atPath: list.path, isDirectory: &isFolder) && isFolder.boolValue)
    }

    /// A sealed save whose originals the list cannot take writes nothing: a picture is never unlinked unrecorded.
    @Test func aSealedSaveStopsBeforeAnythingIsWrittenWhenTheListCannotBeWritten() async throws {
        let a = try picture("a")
        let readOnly = folder.url.appending(path: "Read only")
        let (store, list) = try store(listIn: readOnly)
        var note = try await store.savedNote("# Photo\n![](attachments/a.png)")
        let before = try Data(contentsOf: note.url)
        try FileManager.default.setAttributes([.posixPermissions: 0o555], ofItemAtPath: readOnly.path)
        defer { restorePermissions(of: readOnly.path) }

        note.body = "# Photo\n![](attachments/sealed.leafpic#key=x)"
        await #expect(throws: NoteStoreError.heldBackListUnavailable) {
            try await store.encrypt(
                note, with: NoteCipher.newLock(password: "pw", rounds: 1_000), hint: nil, holdingBack: [a])
        }
        #expect(try Data(contentsOf: note.url) == before)
        #expect(!exists(folder.recovery.appending(path: "\(note.id.uuidString).json")), "no journal entry either")
        #expect(!exists(list))
    }

    /// Encrypt and `finishSealing` hand the originals to the sealed save, which lists them once the note is on disk:
    /// a quit before the removal leaves them on the list, and the next retry finishes.
    @Test func originalsListedWithTheSealedSaveOutliveAQuit() async throws {
        let a = try picture("a")
        var note = try await store.savedNote("# Photo\n![](attachments/a.png)")
        let sealed = try PictureSealing.sealLinks(in: note.body, notesFolder: folder.notes)
        #expect(sealed.originals == [a])

        note.body = sealed.body
        _ = try await store.encrypt(
            note, with: NoteCipher.newLock(password: "pw", rounds: 1_000), hint: nil, holdingBack: sealed.originals)
        #expect(try listed() == [entry(a.standardizedFileURL.path)], "listed with the sealed save")
        // Leaf quits here, before `removeOriginals`.

        let list = self.list
        let listedAtRemoval = OSAllocatedUnfairLock<Data?>(initialState: nil)
        let next = openStore(beforeRemovingOriginal: { _ in
            listedAtRemoval.withLock { $0 = try? Data(contentsOf: list) }  // nil is refused below
        })
        #expect(await next.retryHeldBack(keepingThoseNamedIn: { [] }) == PictureRemovalReport(removed: [a]))
        let atRemoval = try #require(listedAtRemoval.withLock { $0 })
        #expect(
            try JSONDecoder().decode([HeldBackEntry].self, from: atRemoval).map(\.path) == [a.standardizedFileURL.path])
        #expect(!exists(a))
        #expect(try listed() == nil)
    }

    /// A store whose reads of note files fail while `failing` is set, so a save stops after its journal entry.
    private func storeFailingReads() -> (store: NoteStore, failing: OSAllocatedUnfairLock<Bool>) {
        let (read, failing) = flakyReader()
        return (openStore(readFile: read), failing)
    }

    /// A plain note linking `a.png`, saved by `store`, and a sealed save of it that fails after its journal entry: the
    /// person may then delete the link, so nothing is listed.
    private func failedSealedSave(of a: URL) async throws -> Note {
        let (store, failing) = storeFailingReads()
        let note = try await store.savedNote("# Photo\n![](attachments/a.png)")
        let sealed = try PictureSealing.sealLinks(in: note.body, notesFolder: folder.notes)
        var sealing = note
        sealing.body = sealed.body
        failing.withLock { $0 = true }
        await #expect(throws: CocoaError(.fileReadUnknown)) {
            try await store.encrypt(
                sealing, with: NoteCipher.newLock(password: "pw", rounds: 1_000), hint: nil, holdingBack: [a])
        }
        return note
    }

    @Test func aSealedSaveThatFailsListsNothing() async throws {
        let a = try picture("a")
        let note = try await failedSealedSave(of: a)

        #expect(try listed() == nil)
        // The person deletes the link; a retry then has nothing to act on.
        try "# Photo".write(to: note.url, atomically: true, encoding: .utf8)
        #expect(await store.retryHeldBack(keepingThoseNamedIn: { [] }) == PictureRemovalReport())
        #expect(exists(a))
    }

    /// The failed save's journal entry is written back at the next launch: its originals go on the list with it.
    @Test func recoveryListsTheOriginalsOfTheSaveItWritesBack() async throws {
        let a = try picture("a")
        let note = try await failedSealedSave(of: a)
        let nextLaunch = openStore()

        let outcomes = try await nextLaunch.recoverPendingSaves()

        #expect(outcomes == [.restored(note.url)])
        #expect(try listed() == [entry(a.standardizedFileURL.path)])
        #expect(await nextLaunch.retryHeldBack(keepingThoseNamedIn: { [] }) == PictureRemovalReport(removed: [a]))
    }

    /// A quit between the sealed write and the list's: the entry is found already saved, and its originals listed.
    @Test func recoveryListsTheOriginalsOfASaveItFindsWritten() async throws {
        let a = try picture("a")
        let url = try write("sealed", to: "Photo.md")
        try await store.writeJournal(
            NoteStore.RecoveryEntry(
                id: UUID(), url: url, text: "sealed", base: nil, held: [entry(a.standardizedFileURL.path)]))

        #expect(try await store.recoverPendingSaves() == [.alreadySaved(url)])
        #expect(try listed() == [entry(a.standardizedFileURL.path)])
    }

    // MARK: The sealed copies of a save that failed

    @Test func theCopiesOfAFailedSealedSaveGoWhenNothingCanWriteItBack() async throws {
        let copy = try Attachments.save(Data("x".utf8), preferredName: "c", fileExtension: "leafpic", in: folder.notes)
        let note = try await store.createNote(untitledPrefix: "Untitled")

        await store.discardSealedCopies([copy.url], of: note)

        #expect(!exists(copy.url))
    }

    /// The failed save's journal entry may be written back at the next launch, and links them: they wait until a
    /// later save of the note takes its place.
    @Test func theCopiesOfAFailedSealedSaveWaitForItsJournalEntry() async throws {
        let a = try picture("a")
        let (store, failing) = storeFailingReads()
        var note = try await store.savedNote("# Photo\n![](attachments/a.png)")
        let sealed = try PictureSealing.sealLinks(in: note.body, notesFolder: folder.notes)
        var sealing = note
        sealing.body = sealed.body
        failing.withLock { $0 = true }
        await #expect(throws: CocoaError(.fileReadUnknown)) {
            try await store.encrypt(
                sealing, with: NoteCipher.newLock(password: "pw", rounds: 1_000), hint: nil, holdingBack: [a])
        }

        await store.discardSealedCopies(sealed.copies, of: note)
        #expect(sealed.copies.allSatisfy(exists), "the journal entry links them")

        failing.withLock { $0 = false }
        note.body = "# Photo, edited"
        _ = try await store.save(note)
        #expect(!sealed.copies.contains(where: exists), "gone with the entry")
        #expect(exists(a))
    }

    // MARK: The walk, and what changes meanwhile

    /// The open notes are read again after the walk, right before anything is removed: a link pasted meanwhile keeps
    /// the picture.
    @Test func aLinkPastedDuringTheWalkKeepsThePicture() async throws {
        let a = try picture("a")
        let pasted = OSAllocatedUnfairLock(initialState: "")
        let store = openStore(lookingForLinks: { pasted.withLock { $0 = "![](attachments/a.png)" } })

        let removal = await store.removeOriginals([a], keepingThoseNamedIn: { [pasted.withLock { $0 }] })

        #expect(removal == PictureRemovalReport(namedElsewhere: [a]))
        #expect(exists(a))
        #expect(try listed() == nil, "named in an open note, it is that note’s picture now")
    }

    /// The walk reads every note and file: a save goes on meanwhile.
    @Test(.holdsAThread) func aSaveIsNotHeldUpByTheWalk() async throws {
        let a = try picture("a")
        let walking = OSAllocatedUnfairLock(initialState: false)
        let released = OSAllocatedUnfairLock(initialState: false)
        let release = DispatchSemaphore(value: 0)
        let slow = openStore(lookingForLinks: {
            walking.withLock { $0 = true }
            _ = release.wait(timeout: .now() + 60)
            released.withLock { $0 = true }
        })
        var note = try await slow.createNote(untitledPrefix: "Untitled")
        let sweep = Task { await slow.removeOriginals([a], keepingThoseNamedIn: { [] }) }
        try #require(await eventually { walking.withLock { $0 } }, "the walk began")

        note.body = "typed during the walk"
        _ = try await slow.save(note)

        #expect(!released.withLock { $0 }, "the save did not wait for the walk")
        release.signal()
        #expect(await sweep.value == PictureRemovalReport(heldBack: [a]), "a note saved during the walk: a later try")
    }

    /// A note written or moved in while the folders are read may link a picture after the walk passed it: the picture
    /// stays on the list, and a later try with nothing changing removes it.
    @Test func aNoteWrittenDuringTheWalkHoldsThePictureBackUntilAQuietTry() async throws {
        let a = try picture("a")
        let other = folder.notes.appending(path: "Other.md")
        let first = OSAllocatedUnfairLock(initialState: true)
        let store = openStore(lookingForLinks: {
            guard
                first.withLock({ isFirst in
                    defer { isFirst = false }
                    return isFirst
                })
            else { return }
            _ = FileManager.default.createFile(atPath: other.path, contents: Data("saved during the walk".utf8))
        })

        let removal = await store.removeOriginals([a], keepingThoseNamedIn: { [] })

        #expect(exists(other))
        #expect(removal == PictureRemovalReport(heldBack: [a]))
        #expect(exists(a))
        #expect(try listed()?.map(\.path) == [a.standardizedFileURL.path])
        #expect(await store.retryHeldBack(keepingThoseNamedIn: { [] }) == PictureRemovalReport(removed: [a]))
        #expect(!exists(a))
    }

    /// A save that ends after the walk passed its note, and lets go of its editor before the open texts are read again:
    /// the picture waits for a later try.
    @Test(.holdsAThread) func aSaveEndingAfterTheWalkHoldsThePictureBack() async throws {
        let a = try picture("a")
        let store = store
        var other = try await store.createNote(untitledPrefix: "Untitled")
        other.body = "![](attachments/a.png)"
        let reads = OSAllocatedUnfairLock(initialState: 0)
        let (reading, readingAgain) = AsyncStream.makeStream(of: Void.self)
        let saved = DispatchSemaphore(value: 0)
        let sweep = Task {
            await store.removeOriginals(
                [a],
                keepingThoseNamedIn: {
                    guard
                        reads.withLock({ count in
                            count += 1
                            return count
                        }) == 2
                    else { return [] }
                    readingAgain.yield()
                    // A sticky note's save ends, and its editor is gone.
                    #expect(saved.wait(timeout: .now() + 60) == .success, "the save ended")
                    return []
                })
        }
        var waiting = reading.makeAsyncIterator()
        await waiting.next()

        _ = try await store.save(other)
        saved.signal()

        #expect(await sweep.value == PictureRemovalReport(heldBack: [a]))
        #expect(exists(a))
        #expect(await store.retryHeldBack(keepingThoseNamedIn: { [] }) == PictureRemovalReport(namedElsewhere: [a]))
        #expect(exists(a))
    }

    /// The same, saved by a store opened before the one that sweeps (the folder opened again while a sticky note still
    /// saves through the store it was opened with): every store of a recovery folder counts its journal.
    @Test(.holdsAThread) func anOlderStoresSaveEndingAfterTheWalkHoldsThePictureBack() async throws {
        let a = try picture("a")
        let older = store
        let store = openStore()
        var other = try await older.createNote(untitledPrefix: "Untitled")
        other.body = "![](attachments/a.png)"
        let reads = OSAllocatedUnfairLock(initialState: 0)
        let (reading, readingAgain) = AsyncStream.makeStream(of: Void.self)
        let saved = DispatchSemaphore(value: 0)
        let sweep = Task {
            await store.removeOriginals(
                [a],
                keepingThoseNamedIn: {
                    guard
                        reads.withLock({ count in
                            count += 1
                            return count
                        }) == 2
                    else { return [] }
                    readingAgain.yield()
                    #expect(saved.wait(timeout: .now() + 60) == .success, "the save ended")
                    return []
                })
        }
        var waiting = reading.makeAsyncIterator()
        await waiting.next()

        _ = try await older.save(other)
        saved.signal()

        #expect(await sweep.value == PictureRemovalReport(heldBack: [a]))
        #expect(exists(a))
    }

    /// A store opened again with another archive: the older store still walks the archive it was opened with, and a
    /// note the newer one moved into its own goes unread. Only the newest store of a recovery folder removes pictures;
    /// the older one leaves them listed for the newer one's retries.
    @Test func anOlderStoreHoldsThePicturesBack() async throws {
        let a = try picture("a")
        let older = store
        let store = openStore(archiveFolder: folder.url.appending(path: "Elsewhere", directoryHint: .isDirectory))
        _ = try await store.archive(try await store.savedNote("![](attachments/a.png)"))

        #expect(await older.removeOriginals([a], keepingThoseNamedIn: { [] }) == PictureRemovalReport(heldBack: [a]))
        #expect(exists(a))
        #expect(await store.retryHeldBack(keepingThoseNamedIn: { [] }) == PictureRemovalReport(namedElsewhere: [a]))
        #expect(exists(a))
    }

    /// The same, with the newer store opened while the older one walks: the check comes after the walk.
    @Test func aStoreOpenedDuringTheWalkHoldsThePicturesBack() async throws {
        let a = try picture("a")
        let (notes, recovery, list) = (folder.notes, folder.recovery, list)
        let elsewhere = folder.url.appending(path: "Elsewhere", directoryHint: .isDirectory)
        try FileManager.default.createDirectory(at: elsewhere, withIntermediateDirectories: true)
        try "![](attachments/a.png)".write(
            to: elsewhere.appending(path: "Archived.md"), atomically: true, encoding: .utf8)
        let newer = OSAllocatedUnfairLock<NoteStore?>(initialState: nil)
        let older = openStore(lookingForLinks: {
            newer.withLock { store in
                store =
                    store
                    ?? NoteStore(folder: notes, recoveryFolder: recovery, archiveFolder: elsewhere, heldBackList: list)
            }
        })

        #expect(await older.removeOriginals([a], keepingThoseNamedIn: { [] }) == PictureRemovalReport(heldBack: [a]))
        #expect(exists(a))
        let store = try #require(newer.withLock { $0 })
        #expect(await store.retryHeldBack(keepingThoseNamedIn: { [] }) == PictureRemovalReport(namedElsewhere: [a]))
        #expect(exists(a))
    }

    /// Files no note is read from, Finder's and the pictures', may change during the walk: they hold nothing back.
    @Test func filesTheWalkDoesNotReadMayChangeMeanwhile() async throws {
        let a = try picture("a")
        let finder = folder.notes.appending(path: ".DS_Store")
        let pasted = Attachments.folder(in: folder.notes).appending(path: "b.png")
        let store = openStore(lookingForLinks: {
            _ = FileManager.default.createFile(atPath: finder.path, contents: Data("view".utf8))
            _ = FileManager.default.createFile(atPath: pasted.path, contents: Data("png".utf8))
        })

        let removal = await store.removeOriginals([a], keepingThoseNamedIn: { [] })

        #expect(exists(finder) && exists(pasted))
        #expect(removal == PictureRemovalReport(removed: [a]))
    }

    // MARK: A version 3 note lists the plain files it still links

    /// The `plain-links` lines of the note's file, which are plain.
    private func marks(in note: Note) throws -> [String] {
        try readString(note.url).split(separator: "\n").map(String.init)
            .filter { $0.hasPrefix(PictureSealing.plainLinksKey + ":") }
    }

    @Test func aVersion3NoteKeepsThePlainFilesItLinksAndNoOther() async throws {
        let a = try picture("a")
        let b = try picture("b")
        let doc = try Attachments.save(Data("pdf".utf8), preferredName: "doc", fileExtension: "pdf", in: folder.notes)
            .url
        var note = try await sealedNote("# Photo\n![](attachments/a.png)\n[dl](attachments/doc.pdf)")
        #expect(try marks(in: note) == ["plain-links: a.png doc.pdf"])

        let removal = await store.removeOriginals([a, b, doc], keepingThoseNamedIn: { [] })
        #expect(removal.namedElsewhere.map(\.lastPathComponent) == ["a.png", "doc.pdf"])
        #expect(
            removal.removed.map(\.lastPathComponent) == ["b.png"],
            "another note's Encrypt takes what this one does not link")
        #expect(removal.heldBack.isEmpty)
        #expect(exists(a) && exists(doc) && !exists(b))

        let sealed = try PictureSealing.sealLinks(in: note.body, notesFolder: folder.notes)
        note.body = sealed.body
        note = try await store.save(note)
        #expect(try marks(in: note) == ["plain-links: doc.pdf"])
        #expect(note.text[PictureSealing.plainLinksKey] == "doc.pdf", "the note in memory as it was written")
        let after = await store.removeOriginals([a], keepingThoseNamedIn: { [] })
        #expect(after.removed.map(\.lastPathComponent) == ["a.png"])
    }

    /// A frontmatter value's continuation line can open a code fence that the whole file never closes, which turns
    /// the body into code; the editor reads the body alone and shows the picture.
    @Test func aFenceOpenedInTheFrontmatterDoesNotHideTheBodysLinks() async throws {
        let a = try picture("a")
        var note = try await store.createNote(untitledPrefix: "Untitled")
        note.text = NoteText(parsing: "---\nnotes: |\n  ```\n---\n# Photo\n![](attachments/a.png)")
        note = try await store.save(note)
        note = try await store.encrypt(note, with: NoteCipher.newLock(password: "pw", rounds: 1_000), hint: nil)
        #expect(try marks(in: note) == ["plain-links: a.png"])

        let removal = await store.removeOriginals([a], keepingThoseNamedIn: { [] })
        #expect(removal.namedElsewhere == [a])
        #expect(exists(a))
    }

    /// Listed as Leaf writes links: a name with spaces and parentheses is one word, and the sweep finds it.
    @Test func aNameWithSpacesAndParenthesesIsKept() async throws {
        let shot = try picture("Shot (1) 2")
        #expect(shot.lastPathComponent == "Shot (1) 2.png")
        let note = try await sealedNote("# Shot\n![](attachments/Shot%20%281%29%202.png)")
        #expect(try marks(in: note) == ["plain-links: Shot%20%281%29%202.png"])

        let removal = await store.removeOriginals([shot], keepingThoseNamedIn: { [] })
        #expect(removal.namedElsewhere == [shot])
        #expect(exists(shot))
    }

    /// Another app's way to link a picture keeps it as a plain note's mention would: an Obsidian embed, HTML, a
    /// reference link, a person's own frontmatter. A word that only starts like a name lists nothing.
    @Test func everyWayToLinkAPictureIsListed() async throws {
        let pictures = try ["a", "b", "c", "d", "e", "f", "my_cat"].map { try picture($0) }
        let note = try await sealedNote(
            """
            ---
            cover: attachments/d.png
            ---
            # Linked
            ![[a.png|300]]
            <img src="attachments/b.png">
            ![shot][ref]

            [ref]: ./attachments/c.png
            [[e.p]]
            [escaped]: attachments/my\\_cat.png
            """)
        #expect(try marks(in: note) == ["plain-links: a.png b.png c.png d.png my_cat.png"])

        let removal = await store.removeOriginals(pictures, keepingThoseNamedIn: { [] })

        #expect(removal.removed.map(\.lastPathComponent) == ["e.png", "f.png"])
    }

    /// A folder of pictures that cannot be listed leaves the list out: no one can tell what the note names, so every
    /// picture stays until a write can list it again.
    @Test func aFolderOfPicturesThatCannotBeListedLeavesTheListOut() async throws {
        let a = try picture("a")
        let path = Attachments.folder(in: folder.notes).path
        try FileManager.default.setAttributes([.posixPermissions: 0o300], ofItemAtPath: path)
        defer { restorePermissions(of: path) }  // tidying
        let note = try await sealedNote("# Linked\n![[a.png]]")
        try FileManager.default.setAttributes([.posixPermissions: 0o755], ofItemAtPath: path)
        #expect(try marks(in: note).isEmpty)

        let removal = await store.removeOriginals([a], keepingThoseNamedIn: { [] })

        #expect(removal.heldBack == [a])
        #expect(exists(a))
    }

    /// The key of a sealed picture, as its link writes it.
    private static let linkKey = "AAECAwQFBgcICQoLDA0ODxAREhMUFRYXGBkaGxwdHh8"

    /// One character typed into a sealed link, or deleted from it, leaves a link to no sealed picture: its key, or a
    /// part of it, must not come out in the plain list. The next unlock has nothing to write again.
    @Test(arguments: [
        "![](attachments/x.leafpic#key=\(linkKey)x)", "![](attachments/x.leafpic#key=\(linkKey.dropLast()))",
        "![](attachments/x.leafpic\\#key=\(linkKey))", "![](attachments/x.leafpic#key=\\_\(linkKey.dropFirst()))",
        "![](attachments/x.leafpi#key=\(linkKey))", "![](attachments/x.leafpic#ke=\(linkKey))",
        "![](attachments/x.leafpic%23key=\(linkKey)x)", "![](attachments/x.leafpic#key=\(linkKey.dropLast(9))/Gxw1Hh8)",
        "![](attachments/x.leafpi#key=\(linkKey.dropLast(9))/Gxw1Hh8)", "[x](<attachments/x.leafpic#key=\(linkKey) >)",
        "![x][x]\n\n[x]: attachments/x.leafpic#key=\(linkKey)x", "![[attachments/x.leafpic#key=\(linkKey)x]]",
    ])
    func aDamagedSealedLinkKeepsItsKeyOutOfTheList(link: String) async throws {
        try Data("sealed".utf8).write(to: try Attachments.reserveSealed(in: folder.notes).url)
        let a = try picture("a")
        let note = try await sealedNote("# Photo\n![](attachments/a.png)\n\(link)")
        #expect(try marks(in: note) == ["plain-links: a.png"])
        #expect(note.plainLinksAreCurrent(notesFolder: folder.notes))
        #expect(await store.removeOriginals([a], keepingThoseNamedIn: { [] }).namedElsewhere == [a])
    }

    /// A plain picture's own name can look like a key: it is listed while a file has that very name, one iCloud took
    /// off this Mac included. When none has, no one can tell a picture still to come from a key: the list says
    /// so and nothing of the name, every original waits, and the report names the note that holds them back.
    @Test(arguments: ["aZ3xK9mQ7vB2nT5wR8yL1cF6", "Screenshot_2026-12-01_at_Home"])
    func aPictureNamedLikeAKeyIsKept(name: String) async throws {
        let a = try picture("a")
        let random = try picture(name)
        var note = try await sealedNote("# Photo\n![](attachments/\(name).png)")
        #expect(try marks(in: note) == ["plain-links: \(name).png"])
        #expect(await store.removeOriginals([random], keepingThoseNamedIn: { [] }).namedElsewhere == [random])

        let evicted = random.deletingLastPathComponent().appending(path: ".\(name).png.icloud")
        try FileManager.default.moveItem(at: random, to: evicted)
        note.body += "\nmore"
        note = try await store.save(note)
        #expect(try marks(in: note) == ["plain-links: \(name).png"])

        try FileManager.default.removeItem(at: evicted)
        #expect(note.plainLinksAreCurrent(notesFolder: folder.notes) == false)
        note.body += "\nand more"
        note = try await store.save(note)
        #expect(try marks(in: note) == ["plain-links: unlisted/"])
        #expect(
            note.plainLinksAreCurrent(notesFolder: folder.notes), "nothing to write again until the picture is there")
        let removal = await store.removeOriginals([a], keepingThoseNamedIn: { [] })
        #expect(removal.heldBack == [a] && removal.removed.isEmpty && removal.olderNotes.isEmpty)
        #expect(removal.partlyListedNotes.map(\.lastPathComponent) == [note.url.lastPathComponent])

        let late = try picture(name)
        #expect(note.plainLinksAreCurrent(notesFolder: folder.notes) == false)
        note.body += "\nand more again"
        note = try await store.save(note)
        #expect(
            await store.removeOriginals([a, late], keepingThoseNamedIn: { [] })
                == PictureRemovalReport(removed: [a], namedElsewhere: [late]))
    }

    /// A name is found in every letter case and Unicode form, and only where the disk would find it: `ı` and `i` are
    /// two letters to it.
    @Test func aNameIsFoundInEveryForm() {
        let same = [
            ("Straße", "STRASSE"), ("a\u{301}\u{323}", "A\u{323}\u{301}"), ("\u{1EA1}\u{301}", "\u{E1}\u{323}"),
            ("Й", "и\u{306}"),
        ]
        for (name, written) in same { #expect(Attachments.names(name, in: "](attachments/\(written).png)")) }
        #expect(!Attachments.names("sınır", in: "](attachments/sinir.png)"))
    }

    /// HTML writes some characters of an address as entities, and so may any program that writes HTML into a note.
    @Test(arguments: [
        ("Q&A", "<img src=\"attachments/Q&amp;A.png\">"), ("a b", "<img src=\"attachments/a&#32;b.png\">"),
        ("a &lt; b", "![](attachments/a%20&lt;%20b.png)"),
    ])
    func aLinkWithHTMLEntitiesKeepsItsPicture(name: String, link: String) async throws {
        let linked = try picture(name)
        try write(link, to: "Photo.md")
        #expect(await store.removeOriginals([linked], keepingThoseNamedIn: { [] }).namedElsewhere == [linked])
    }

    /// A file renamed in Finder in its letter case only is the same file on this disk. A letter other than ASCII has
    /// other digits as a capital, so a link that writes them percent-encoded names it only once they are decoded.
    @Test(
        arguments: [
            "![](attachments/%D1%81%D0%BD%D0%B8%D0%BC%D0%BE%D0%BA.png)",
            "<img src=\"attachments/%d1%81%D0%BD%D0%B8%D0%BC%D0%BE%D0%BA.png\">",
            "100% ![](attachments/%D1%81%D0%BD%D0%B8%D0%BC%D0%BE%D0%BA\\.png)",
        ], [true, false])
    func aLinkInAnotherLetterCaseKeepsItsPicture(link: String, isEncrypted: Bool) async throws {
        let other = try picture("other")
        let capital = try picture("Снимок")
        if isEncrypted { _ = try await sealedNote("# Photo\n\(link)") } else { try write(link, to: "Photo.md") }
        #expect(
            await store.removeOriginals([other, capital], keepingThoseNamedIn: { [] })
                == PictureRemovalReport(removed: [other], namedElsewhere: [capital]))
    }

    /// A list naming only a file called `true` is not an early build's `true`: the sweep trusts it, and an unlock has
    /// nothing to write again.
    @Test func aListNamingAFileCalledTrueIsTrusted() async throws {
        let b = try picture("b")
        let odd = folder.notes.appending(path: "attachments/true")
        try Data("t".utf8).write(to: odd)
        let note = try await sealedNote("# Odd\n[t](attachments/true)")
        #expect(try marks(in: note) == ["plain-links: ./true"])
        #expect(note.plainLinksAreCurrent(notesFolder: folder.notes))

        let removal = await store.removeOriginals([b, odd], keepingThoseNamedIn: { [] })

        #expect(removal == PictureRemovalReport(removed: [b], namedElsewhere: [odd]))
    }

    @Test(arguments: zip(["[dl](attachments/doc.pdf)", "![](attachments/missing.png)"], ["doc.pdf", "missing.png"]))
    func anyPlainLinkIntoAttachmentsIsListed(link: String, name: String) async throws {
        let note = try await sealedNote("# Photo\n\(link)")
        #expect(try marks(in: note) == ["plain-links: \(name)"])
    }

    /// The key stays, empty: a version 3 note without it is one an older build wrote.
    @Test func aSealedLinkOrALinkToTheWebIsNotListed() async throws {
        let x = try Attachments.reserveSealed(in: folder.notes)
        let sealed = SealedPicture.link(to: x.relativePath, key: SealedPicture.newKey())
        let note = try await sealedNote("# Photo\n![](\(sealed))\n![](https://example.com/a.png)")
        #expect(try marks(in: note) == ["plain-links:"])
    }

    /// The list is written again on every write, never added to: one line, naming what the text links now.
    @Test func theListIsRewrittenAcrossUnlockAndSave() async throws {
        let note = try await sealedNote("# Photo\n![](attachments/a.png)")
        let key = try #require(note.lock)
        let locked = try await store.lock(note)
        #expect(locked.text[PictureSealing.plainLinksKey] == "a.png")

        var unlocked = try await store.unlock(try await store.open(note.url), with: key)
        #expect(unlocked.text.text.components(separatedBy: "plain-links:").count == 2)
        unlocked.body += "\n![](attachments/b.png)"
        let saved = try await store.save(unlocked)

        #expect(try marks(in: saved) == ["plain-links: a.png b.png"])
        #expect(saved.text.text.components(separatedBy: "plain-links:").count == 2)
        var again = try await store.unlock(try await store.open(note.url), with: key)
        #expect(again.text.text.components(separatedBy: "plain-links:").count == 2)
        #expect(again.body == "# Photo\n![](attachments/a.png)\n![](attachments/b.png)")

        again.body = "# Photo"
        #expect(try marks(in: try await store.save(again)) == ["plain-links:"])
    }

    /// A version 2 note unlocked is sealed whole when it locks again, with no write between (a seal that failed): a pin
    /// then writes that block.
    @Test func aNoteLockedWithoutAWriteListsItsLinks() async throws {
        var note = try await sealedNote("# Photo")
        note.body += "\n![](attachments/a.png)"
        #expect(try note.locked(notesFolder: folder.notes).text[PictureSealing.plainLinksKey] == "a.png")
        note.body = "# Photo"
        #expect(try note.locked(notesFolder: folder.notes).text[PictureSealing.plainLinksKey] == "")
    }

    /// Ours took a link away, theirs added another: the list names what the merge links, not what the side that last
    /// changed its line did.
    @Test func aMergedNoteListsWhatItLinks() async throws {
        var note = try await sealedNote("# Photo\n![](attachments/a.png)\nmiddle\nend")
        let key = try #require(note.lock)
        let other = openStore(recoveryFolder: folder.url.appending(path: "other"))
        var theirs = try await other.unlock(try await other.open(note.url), with: key)
        theirs.body += "\n![](attachments/b.png)"
        _ = try await other.save(theirs)

        note.body = "# Photo\nmiddle\nend"
        let merged = try await store.save(note)

        #expect(merged.body == "# Photo\nmiddle\nend\n![](attachments/b.png)")
        #expect(try marks(in: merged) == ["plain-links: b.png"])
    }

    @Test func removingTheEncryptionDropsTheList() async throws {
        let note = try await sealedNote("# Photo\n![](attachments/a.png)")
        let plain = try await store.removeEncryption(note)
        #expect(try marks(in: plain).isEmpty)
        #expect(plain.text[PictureSealing.plainLinksKey] == nil)
    }

    // MARK: Version 3 notes an older build wrote

    /// A version 3 file as builds before the `plain-links` list wrote it (no key), or with the `true` an early one
    /// wrote: its block links `attachments/a.png` plain.
    @discardableResult
    private func olderVersion3Note(listing stored: String?, at path: String) throws -> (url: URL, lock: NoteLock) {
        let lock = NoteCipher.newLock(password: "pw", rounds: 1_000)
        let frontmatter = stored.map { "---\nplain-links:\($0.isEmpty ? "" : " \($0)")\n---\n" } ?? ""
        let url = try write(frontmatter + NoteCipher.seal("![](attachments/a.png)", with: lock), to: path)
        return (url, lock)
    }

    @Test(arguments: [nil, "true"]) func anOlderVersion3NoteKeepsEveryOriginal(stored: String?) async throws {
        let a = try picture("a")
        let older = try olderVersion3Note(listing: stored, at: "Old.md").url

        let removal = await store.removeOriginals([a], keepingThoseNamedIn: { [] })

        #expect(exists(a), "its links cannot be known: the original stays")
        #expect(removal.removed.isEmpty && removal.heldBack == [a])
        #expect(
            removal.olderNotes.map { $0.resolvingSymlinksInPath() } == [older.resolvingSymlinksInPath()],
            "named, as unlocking it once lets Leaf finish")
    }

    /// The key is always there on a version 3 note, empty when it lists nothing: a pin of the locked note and an
    /// unlock carry it as it is.
    @Test func aCurrentNoteKeepsTheEmptyKeyAcrossSaveLockPinAndUnlock() async throws {
        let note = try await sealedNote("# Photo")
        #expect(try marks(in: note) == ["plain-links:"])
        #expect(note.text[PictureSealing.plainLinksKey] == "")
        let key = try #require(note.lock)

        let locked = try await store.lock(note)
        #expect(locked.text[PictureSealing.plainLinksKey] == "")
        let pinned = try await store.setPinned(true, for: locked)
        #expect(try marks(in: pinned) == ["plain-links:"])

        let unlocked = try await store.unlock(try await store.open(note.url), with: key)
        #expect(unlocked.text[PictureSealing.plainLinksKey] == "")
        #expect(unlocked.plainLinksAreCurrent(notesFolder: folder.notes))
        #expect(try marks(in: try await store.save(unlocked)) == ["plain-links:"])
    }

    /// `finishSealing` writes a note at unlock when its stored list is not what its text gives: one unlock migrates an
    /// older note, and a current one is left alone.
    @Test(arguments: [nil, "true", ""]) func anOlderNoteIsWrittenAgainAtUnlock(stored: String?) async throws {
        let older = try olderVersion3Note(listing: stored, at: "Old.md")
        let a = try picture("a")
        let unlocked = try await store.unlock(try await store.open(older.url), with: older.lock)

        #expect(unlocked.plainLinksAreCurrent(notesFolder: folder.notes) == false)
        let saved = try await store.save(unlocked)
        #expect(saved.plainLinksAreCurrent(notesFolder: folder.notes))
        #expect(try marks(in: saved) == ["plain-links: a.png"])
        #expect(await store.removeOriginals([a], keepingThoseNamedIn: { [] }).namedElsewhere == [a])
    }

    // MARK: The recovery journal is read too

    /// A journal entry holding `text` (or bytes that are no entry), under a note's own name or a parked one.
    private func journal(_ text: String?, isParked: Bool = false) throws {
        try FileManager.default.createDirectory(at: folder.recovery, withIntermediateDirectories: true)
        let id = UUID()
        let entry = NoteStore.RecoveryEntry(id: id, url: folder.notes.appending(path: "Gone.md"), text: text ?? "")
        let data = try text.map { _ in try JSONEncoder().encode(entry) } ?? Data("not an entry".utf8)
        let name = isParked ? "\(id.uuidString)-unrecovered-\(UUID().uuidString)" : id.uuidString
        try data.write(to: folder.recovery.appending(path: "\(name).json"))
    }

    /// Its text comes back at the next launch, with the link in it.
    @Test func aParkedJournalEntryKeepsThePicturesItLinks() async throws {
        let a = try picture("a")
        try journal("# Gone\n![](attachments/a.png)", isParked: true)

        let removal = await store.removeOriginals([a], keepingThoseNamedIn: { [] })

        #expect(removal == PictureRemovalReport(namedElsewhere: [a]))
        #expect(exists(a))
    }

    @Test(arguments: ["unreadable", "version 2", "version 3 without the list"])
    func aJournalEntryWhoseLinksCannotBeReadKeepsEveryOriginal(kind: String) async throws {
        let a = try picture("a")
        let lock = NoteCipher.newLock(password: "pw", rounds: 1_000)
        switch kind {
        case "unreadable":
            try journal("![](attachments/a.png)")
            let entry = try #require(
                FileManager.default.contentsOfDirectory(at: folder.recovery, includingPropertiesForKeys: nil).first)
            try FileManager.default.setAttributes([.posixPermissions: 0o000], ofItemAtPath: entry.path)
        case "version 2":
            try journal(try NoteCipher.seal("![](attachments/a.png)", with: lock.asVersion2))
        default: try journal(try NoteCipher.seal("![](attachments/a.png)", with: lock))
        }

        let removal = await store.removeOriginals([a], keepingThoseNamedIn: { [] })

        #expect(removal.heldBack == [a])
        #expect(exists(a))
    }

    /// A file in the journal that does not decode is no entry of Leaf's: recovery leaves it alone and never writes it
    /// back, so it names nothing.
    @Test func aFileInTheJournalThatIsNoEntryNamesNothing() async throws {
        let a = try picture("a")
        try journal(nil)

        let removal = await store.removeOriginals([a], keepingThoseNamedIn: { [] })

        #expect(removal == PictureRemovalReport(removed: [a]))
        #expect(try await store.recoverPendingSaves() == [], "recovery leaves it alone too")
    }

    @Test func aVersion3JournalEntryIsTrustedThroughItsList() async throws {
        let a = try picture("a")
        let b = try picture("b")
        let lock = NoteCipher.newLock(password: "pw", rounds: 1_000)
        try journal("---\nplain-links: a.png\n---\n" + NoteCipher.seal("![](attachments/a.png)", with: lock))
        try journal("---\nplain-links:\n---\n" + NoteCipher.seal("![](attachments/b.png)", with: lock))

        let removal = await store.removeOriginals([a, b], keepingThoseNamedIn: { [] })

        #expect(removal.namedElsewhere == [a])
        #expect(removal.removed == [b], "a sealed entry with an empty list links no plain file")
    }

    @Test func aJournalThatCannotBeListedKeepsEveryOriginal() async throws {
        let a = try picture("a")
        try journal("# Gone")
        try FileManager.default.setAttributes([.posixPermissions: 0o000], ofItemAtPath: folder.recovery.path)
        defer { restorePermissions(of: folder.recovery.path) }

        let removal = await store.removeOriginals([a], keepingThoseNamedIn: { [] })

        #expect(removal.heldBack == [a])
        #expect(exists(a))
    }

    // MARK: The archive folders, the one in use and those used before

    /// An archive folder chosen but not made yet holds no note; one on a disk that is not there now may, and so may one
    /// Leaf cannot look at: a disk not mounted, or a folder Leaf may not search.
    @Test(arguments: [
        "not made yet", "on a disk not there", "linked to a disk not there", "in a folder Leaf cannot search",
        "a disk not mounted",
    ])
    func anArchiveNotMadeYetHoldsNothing(kind: String) async throws {
        let a = try picture("a")
        let disk = folder.url.appending(path: "Disk")
        if kind != "on a disk not there" {
            try FileManager.default.createDirectory(at: disk, withIntermediateDirectories: true)
        }
        if kind == "linked to a disk not there" {
            try FileManager.default.createSymbolicLink(
                at: disk.appending(path: "Archive"), withDestinationURL: URL(filePath: "/Volumes/Not There/Archive"))
        }
        var archive = disk.appending(path: "Archive")
        if kind == "in a folder Leaf cannot search" {
            try FileManager.default.createDirectory(at: archive, withIntermediateDirectories: true)
            try FileManager.default.setAttributes([.posixPermissions: 0o000], ofItemAtPath: disk.path)
        }
        defer { restorePermissions(of: disk.path) }
        if kind == "a disk not mounted" { archive = URL(filePath: "/Volumes/Leaf Test \(UUID().uuidString)") }
        let store = openStore(archiveFolder: archive)

        let removal = await store.removeOriginals([a], keepingThoseNamedIn: { [] })

        #expect(
            removal
                == (kind == "not made yet" ? PictureRemovalReport(removed: [a]) : PictureRemovalReport(heldBack: [a])))
    }

    /// Notes archived before the archive folder changed stay where they were: their links keep a picture.
    @Test func aNoteInAnArchiveUsedBeforeKeepsItsPicture() async throws {
        let a = try picture("a")
        let before = folder.url.appending(path: "Archive before", directoryHint: .isDirectory)
        try FileManager.default.createDirectory(at: before, withIntermediateDirectories: true)
        try "![](attachments/a.png)".write(to: before.appending(path: "Archived.md"), atomically: true, encoding: .utf8)
        let store = openStore(
            archiveFolder: folder.url.appending(path: "Archive now", directoryHint: .isDirectory),
            pastArchives: [before])

        #expect(
            await store.removeOriginals([a], keepingThoseNamedIn: { [] }) == PictureRemovalReport(namedElsewhere: [a]))
        #expect(exists(a))
    }

    /// An archive folder that is a link to a folder is read through the link, as the store lists notes: the link
    /// itself is no folder, and walking it would hold every picture back for good.
    @Test func aNoteInAnArchiveReachedThroughALinkKeepsItsPicture() async throws {
        let a = try picture("a")
        let real = folder.url.appending(path: "Archive real", directoryHint: .isDirectory)
        try FileManager.default.createDirectory(at: real, withIntermediateDirectories: true)
        try "![](attachments/a.png)".write(to: real.appending(path: "Archived.md"), atomically: true, encoding: .utf8)
        let link = folder.url.appending(path: "Archive link")
        try FileManager.default.createSymbolicLink(at: link, withDestinationURL: real)
        let store = openStore(archiveFolder: link)

        let removal = await store.removeOriginals([a], keepingThoseNamedIn: { [] })

        #expect(removal == PictureRemovalReport(namedElsewhere: [a]))
        #expect(exists(a))
    }

    /// An older encrypted note in an archive used before holds the originals back like one in the archive in use, and
    /// Encrypt names it.
    @Test func anOlderEncryptedNoteInAnArchiveUsedBeforeIsNamed() async throws {
        let a = try picture("a")
        let before = folder.url.appending(path: "Archive before", directoryHint: .isDirectory)
        _ = try olderNote(at: "../Archive before/Old.md")
        let store = openStore(pastArchives: [before])

        let removal = await store.removeOriginals([a], keepingThoseNamedIn: { [] })

        #expect(removal.heldBack == [a])
        #expect(
            removal.olderNotes.map { $0.resolvingSymlinksInPath() }
                == [before.appending(path: "Old.md").resolvingSymlinksInPath()])
    }

    /// An archive used before follows the rules of the one in use: gone from a folder that is there, it holds nothing;
    /// on a disk not mounted, it may hold notes.
    @Test(arguments: ["gone", "on a disk not mounted"])
    func anArchiveUsedBeforeFollowsTheArchiveRules(kind: String) async throws {
        let a = try picture("a")
        let before =
            kind == "gone"
            ? folder.url.appending(path: "Archive before") : URL(filePath: "/Volumes/Leaf Test \(UUID().uuidString)")
        let store = openStore(pastArchives: [before])

        let removal = await store.removeOriginals([a], keepingThoseNamedIn: { [] })

        #expect(removal == (kind == "gone" ? PictureRemovalReport(removed: [a]) : PictureRemovalReport(heldBack: [a])))
    }

    // MARK: Pictures written back by a Remove Encryption that failed

    @Test func picturesWrittenBackForANoteStillSealedAreRemovedForGood() async throws {
        let note = try await sealedNote("# Photo")
        let a = try picture("a")

        #expect(await store.removeWrittenBack([a], of: note) == [], "none kept")
        #expect(!exists(a))
        #expect(!exists(store.trashFolder), "deleted for good, not moved to any trash")
    }

    /// The note's plain text waits in the journal, and the next launch puts it back: it links them by name.
    @Test(arguments: ["", "-unrecovered-0D5F7E2A-4B8C-4A39-9E61-5C2B7D1F3A40"])
    func aJournalEntryOfTheNoteKeepsThem(suffix: String) async throws {
        let note = try await sealedNote("# Photo")
        let a = try picture("a")
        try FileManager.default.createDirectory(at: folder.recovery, withIntermediateDirectories: true)
        try Data("{}".utf8).write(to: folder.recovery.appending(path: "\(note.id.uuidString)\(suffix).json"))

        #expect(await store.removeWrittenBack([a], of: note) == [a])
        #expect(exists(a))
    }

    /// An entry that cannot be read may be the note's, whatever its name: recovery reads the id it holds.
    @Test func aJournalEntryThatCannotBeReadKeepsThem() async throws {
        let note = try await sealedNote("# Photo")
        let a = try picture("a")
        try FileManager.default.createDirectory(at: folder.recovery, withIntermediateDirectories: true)
        let entry = folder.recovery.appending(path: "\(UUID().uuidString).json")
        try JSONEncoder().encode(NoteStore.RecoveryEntry(id: note.id, url: note.url, text: "![](attachments/a.png)"))
            .write(to: entry)
        let path = entry.path
        try FileManager.default.setAttributes([.posixPermissions: 0o000], ofItemAtPath: path)
        defer { restorePermissions(of: path) }  // tidying

        #expect(await store.removeWrittenBack([a], of: note) == [a])
        #expect(exists(a))
    }

    /// The note is read through file coordination, as iCloud would leave it: a presenter that has it plain saves first.
    @Test func aNoteAnotherAppHoldsPlainKeepsThem() async throws {
        let note = try await sealedNote("# Photo")
        let a = try picture("a")
        let other = UnsavedPlainText(at: note.url, text: "# Photo\n![](attachments/a.png)\n")
        NSFileCoordinator.addFilePresenter(other)
        defer { NSFileCoordinator.removeFilePresenter(other) }

        #expect(await store.removeWrittenBack([a], of: note) == [a])
        #expect(exists(a))
    }

    @Test func aPlainNoteOnDiskKeepsThem() async throws {
        let note = try await sealedNote("# Photo")
        let a = try picture("a")
        try "# Photo\n![](attachments/a.png)\n".write(to: note.url, atomically: true, encoding: .utf8)

        #expect(await store.removeWrittenBack([a], of: note) == [a])
        #expect(exists(a))
    }
}

/// Another app holding a note's text it has not saved yet: it saves it when a coordinated read asks.
private final class UnsavedPlainText: NSObject, NSFilePresenter, @unchecked Sendable {
    let presentedItemURL: URL?
    let presentedItemOperationQueue = OperationQueue()
    let text: String

    init(at url: URL, text: String) {
        presentedItemURL = url
        self.text = text
    }

    func savePresentedItemChanges(completionHandler: @escaping (Error?) -> Void) {
        do {
            try presentedItemURL.map { try text.write(to: $0, atomically: true, encoding: .utf8) }
            completionHandler(nil)
        } catch {
            completionHandler(error)
        }
    }
}
