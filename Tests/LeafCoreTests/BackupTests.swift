// SPDX-License-Identifier: PolyForm-Noncommercial-1.0.0
// Copyright (c) 2026 qarge

import Foundation
import Testing
import os

@testable import LeafCore

@Suite struct BackupTests {
    let folder: TemporaryFolder
    var backups: URL { folder.url.appending(path: "backups") }
    /// An archive outside the notes folder, as Settings allows.
    var outsideArchive: URL { folder.url.appending(path: "archive") }

    init() throws {
        folder = try TemporaryFolder()
    }

    // MARK: The files a test writes and reads

    private func write(_ text: String, to relative: String, in base: URL? = nil) throws {
        let url = (base ?? folder.notes).appending(path: relative)
        try FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
        try Data(text.utf8).write(to: url)
    }

    private func contents(of base: URL) throws -> [String: String] {
        let root = base.resolvingSymlinksInPath().pathComponents.count
        var result: [String: String] = [:]
        let files = try #require(
            FileManager.default.enumerator(at: base, includingPropertiesForKeys: [.isRegularFileKey]))
        for case let file as URL in files {
            guard try file.resourceValues(forKeys: [.isRegularFileKey]).isRegularFile == true else { continue }
            let relative = file.resolvingSymlinksInPath().pathComponents.dropFirst(root).joined(separator: "/")
            result[relative] = String(data: try Data(contentsOf: file), encoding: .utf8) ?? "<binary>"
        }
        return result
    }

    // MARK: Making backups

    @Test func aBackupCopiesTheNotesTheArchiveAndPicturesButNotTheTrash() async throws {
        try write("# One", to: "One.md")
        try write("# Two", to: "Two.md")
        try write("png", to: "attachments/cat.png")
        try write("# Gone", to: ".trash/Gone.md")
        try write("junk", to: ".DS_Store")
        try write("# Old", to: "Old 2026-09-01.md", in: outsideArchive)
        let now = Date(timeIntervalSince1970: 1_790_000_000)

        let backup = try await Backups.make(
            notesFolder: folder.notes, archiveFolder: outsideArchive, into: backups, reason: .daily, now: now)

        #expect(backup.noteCount == 3)
        #expect(backup.reason == .daily)
        #expect(backup.url.lastPathComponent.hasPrefix("Leaf Backup "))
        let copied = try contents(of: backup.url)
        #expect(copied["Notes/One.md"] == "# One")
        #expect(copied["Notes/Two.md"] == "# Two")
        #expect(copied["Notes/attachments/cat.png"] == "png")
        #expect(copied["Archive/Old 2026-09-01.md"] == "# Old")
        #expect(!copied.keys.contains { $0.contains(".trash") || $0.contains(".DS_Store") })
        let listed = try #require(Backups.list(in: backups).first)
        #expect(listed.url.resolvingSymlinksInPath() == backup.url.resolvingSymlinksInPath())
        #expect(listed.created == backup.created && listed.reason == .daily && listed.noteCount == 3)
        #expect(try readString(folder.notes.appending(path: "One.md")) == "# One")
    }

    /// A notes folder chosen through a link (a symlink to the real folder) is backed up with its notes, not as nothing.
    @Test func aNotesFolderThatIsALinkIsBackedUpWithItsNotes() async throws {
        try write("# One", to: "One.md")
        try write("# Two", to: "Work/Two.md")
        let link = folder.url.appending(path: "Link to notes")
        try FileManager.default.createSymbolicLink(at: link, withDestinationURL: folder.notes)
        let backup = try await Backups.make(
            notesFolder: link, archiveFolder: link.appending(path: "Archive"), into: backups, reason: .manual)
        #expect(backup.noteCount == 2)
        let copied = try contents(of: backup.url)
        #expect(copied["Notes/One.md"] == "# One")
        #expect(copied["Notes/Work/Two.md"] == "# Two")
    }

    /// Pictures kept in one place for several folders of notes: the editor shows them through the link.
    @Test func aLinkedFolderOfPicturesIsInTheBackup() async throws {
        try write("![](attachments/cat.png)", to: "One.md")
        let shared = folder.url.appending(path: "Shared pictures")
        try write("png", to: "cat.png", in: shared)
        try FileManager.default.createSymbolicLink(
            at: Attachments.folder(in: folder.notes), withDestinationURL: shared)

        let backup = try await Backups.make(
            notesFolder: folder.notes, archiveFolder: outsideArchive, into: backups, reason: .manual)
        #expect(try contents(of: backup.url)["Notes/attachments/cat.png"] == "png")

        await #expect(throws: BackupError.insideNotes(shared)) {
            try await Backups.make(
                notesFolder: folder.notes, archiveFolder: outsideArchive, into: shared, reason: .manual)
        }
        try FileManager.default.moveItem(at: shared, to: folder.url.appending(path: "Unmounted"))
        await #expect(throws: BackupError.self, "a backup without the pictures says so") {
            try await Backups.make(
                notesFolder: folder.notes, archiveFolder: outsideArchive, into: backups, reason: .manual)
        }
    }

    @Test func aLinkedNoteIsInTheBackup() async throws {
        try write("# Elsewhere", to: "Real.md", in: folder.url.appending(path: "Other"))
        try FileManager.default.createDirectory(
            at: folder.notes.appending(path: "Work"), withIntermediateDirectories: true)
        let link = folder.notes.appending(path: "Work/Linked.md")
        let note = folder.url.appending(path: "Other/Real.md")
        try FileManager.default.createSymbolicLink(at: link, withDestinationURL: note)

        let backup = try await Backups.make(
            notesFolder: folder.notes, archiveFolder: outsideArchive, into: backups, reason: .manual)
        #expect(try contents(of: backup.url)["Notes/Work/Linked.md"] == "# Elsewhere")
        #expect(backup.noteCount == 1)

        try FileManager.default.removeItem(at: note)
        let error = await #expect(throws: BackupError.self) {
            try await Backups.make(
                notesFolder: folder.notes, archiveFolder: outsideArchive, into: backups, reason: .manual)
        }
        #expect(error?.errorDescription?.contains("Work/Linked.md") == true, "the words name the link")
    }

    @Test func anArchiveInsideTheNotesFolderIsCopiedWithTheNotes() async throws {
        try write("# Old", to: "Archive/Old 2026-09-01.md")
        let backup = try await Backups.make(
            notesFolder: folder.notes, archiveFolder: folder.notes.appending(path: "Archive"), into: backups,
            reason: .manual)
        let copied = try contents(of: backup.url)
        #expect(copied["Notes/Archive/Old 2026-09-01.md"] == "# Old")
        #expect(!copied.keys.contains { $0.hasPrefix("Archive/") }, "copied once, not twice")
    }

    @Test func aBackupsFolderInsideTheNotesOrTheArchiveIsRefused() async throws {
        await #expect(throws: BackupError.insideNotes(folder.notes.appending(path: "Backups"))) {
            try await Backups.make(
                notesFolder: folder.notes, archiveFolder: outsideArchive, into: folder.notes.appending(path: "Backups"),
                reason: .manual)
        }
        await #expect(throws: BackupError.self) {
            try await Backups.make(
                notesFolder: folder.notes, archiveFolder: outsideArchive, into: outsideArchive, reason: .manual)
        }
        #expect(!FileManager.default.fileExists(atPath: folder.notes.appending(path: "Backups").path))
    }

    /// A folder under the notes that cannot be read fails the backup, as a file that cannot be read does: a backup
    /// never leaves notes out without a word, and the error names the folder for the person to fix.
    @Test func aFolderThatCannotBeReadFailsTheBackup() async throws {
        try write("# One", to: "One.md")
        try write("# Hidden", to: "Locked/Hidden.md")
        let locked = folder.notes.appending(path: "Locked").path
        try FileManager.default.setAttributes([.posixPermissions: 0o000], ofItemAtPath: locked)
        defer { restorePermissions(of: locked) }

        let error = await #expect(throws: BackupError.self) {
            try await Backups.make(
                notesFolder: folder.notes, archiveFolder: outsideArchive, into: backups, reason: .manual)
        }
        #expect(error?.errorDescription?.contains("/notes/Locked") == true, "the words name the folder")
        #expect(Backups.list(in: backups).isEmpty)
    }

    @Test func anUnfinishedBackupIsNeverListedAndIsClearedByTheNextOne() async throws {
        try write("# One", to: "One.md")
        let leftover = backups.appending(path: ".Leaf Backup 2026-09-01 10.00.00.partial")
        try write("# half", to: "Notes/One.md", in: leftover)
        try FileManager.default.setAttributes(
            [.creationDate: Date(timeIntervalSinceNow: -2 * .day)], ofItemAtPath: leftover.path)
        let foreign = backups.appending(path: "Leaf Backup by hand")  // no manifest: not Leaf's
        try write("mine", to: "note.md", in: foreign)
        #expect(Backups.list(in: backups).isEmpty)

        try await Backups.make(notesFolder: folder.notes, archiveFolder: outsideArchive, into: backups, reason: .manual)

        #expect(!FileManager.default.fileExists(atPath: leftover.path))
        #expect(FileManager.default.fileExists(atPath: foreign.path), "a folder Leaf did not make is never touched")
        #expect(Backups.list(in: backups).count == 1)
    }

    @Test func twoBackupsOfOneSecondAreBothKept() async throws {
        try write("# One", to: "One.md")
        let now = Date(timeIntervalSince1970: 1_790_000_000)
        for _ in 0..<2 {
            try await Backups.make(
                notesFolder: folder.notes, archiveFolder: outsideArchive, into: backups, reason: .manual, now: now)
        }
        let names = Backups.list(in: backups).map(\.url.lastPathComponent).sorted()
        #expect(names == ["Leaf Backup \(DateStamp.second(now))", "Leaf Backup \(DateStamp.second(now)) 2"])
    }

    /// Another Leaf (a second copy, or another Mac sharing the backups folder) may be writing its backup right now. Its
    /// unfinished folder is not a leftover, and removing it would leave that backup incomplete (audit DS-14).
    @Test func anUnfinishedBackupStillBeingWrittenIsLeftAlone() async throws {
        try write("# One", to: "One.md")
        let other = backups.appending(path: ".Leaf Backup 2026-10-01 10.00.00.partial")
        try write("# being copied", to: "Notes/One.md", in: other)

        try await Backups.make(notesFolder: folder.notes, archiveFolder: outsideArchive, into: backups, reason: .manual)

        #expect(try readString(other.appending(path: "Notes/One.md")) == "# being copied")
    }

    /// Unarchive while a backup runs takes a note out of the archive, not read yet, into the notes, already read.
    @Test(.holdsAThread) func aNoteMovedWhileTheBackupRunsIsInIt() async throws {
        try write("# One", to: "One.md")
        try write("# Old", to: "Old.md", in: outsideArchive)
        let from = outsideArchive.appending(path: "Old.md")
        let to = folder.notes.appending(path: "Old.md")
        // Called as the backup reads One.md: the notes folder has been listed by then, the archive has not.
        let mover = MovesOnRead(presenting: folder.notes.appending(path: "One.md")) {
            try? FileManager.default.moveItem(at: from, to: to)  // the second reading finds it moved already
        }
        NSFileCoordinator.addFilePresenter(mover)
        defer { NSFileCoordinator.removeFilePresenter(mover) }

        let backup = try await Backups.make(
            notesFolder: folder.notes, archiveFolder: outsideArchive, into: backups, reason: .manual)

        #expect(FileManager.default.fileExists(atPath: to.path), "the note moved while the backup ran")
        #expect(try contents(of: backup.url).values.contains("# Old"))
        #expect(backup.noteCount == 2)
    }

    /// With the archive inside the notes folder there is one list, and a note on it is gone when its turn comes.
    @Test(.holdsAThread) func aNoteArchivedBeforeItsTurnIsInTheBackup() async throws {
        try write("# One", to: "One.md")
        try write("# Two", to: "Two.md")
        let archive = folder.notes.appending(path: "Archive")
        try FileManager.default.createDirectory(at: archive, withIntermediateDirectories: true)
        let hasMoved = OSAllocatedUnfairLock(initialState: false)
        // The first of the two to be read sends the other away.
        let movers = [("One.md", "Two.md"), ("Two.md", "One.md")].map { read, other in
            let from = folder.notes.appending(path: other)
            let to = archive.appending(path: other)
            return MovesOnRead(presenting: folder.notes.appending(path: read)) {
                guard
                    !hasMoved.withLock({ moved in
                        defer { moved = true }
                        return moved
                    })
                else { return }
                try? FileManager.default.moveItem(at: from, to: to)  // the count below shows whether it moved
            }
        }
        movers.forEach(NSFileCoordinator.addFilePresenter)
        defer { movers.forEach(NSFileCoordinator.removeFilePresenter) }

        let backup = try await Backups.make(
            notesFolder: folder.notes, archiveFolder: archive, into: backups, reason: .manual)

        #expect(try FileManager.default.contentsOfDirectory(atPath: archive.path).count == 1, "one moved meanwhile")
        #expect(try Set(contents(of: backup.url).values).isSuperset(of: ["# One", "# Two"]))
        #expect(backup.noteCount == 2)
    }

    @Test(.holdsAThread) func aNoteRenamedToOtherLetterCaseMeanwhileDoesNotStopTheBackup() async throws {
        try write("# One", to: "One.md")
        try write("# groceries", to: "groceries.md")
        let from = folder.notes.appending(path: "groceries.md")
        let to = folder.notes.appending(path: "Groceries.md")
        let mover = MovesOnRead(presenting: folder.notes.appending(path: "One.md")) {
            try? FileManager.default.moveItem(at: from, to: to)  // a second reading finds it renamed already
        }
        NSFileCoordinator.addFilePresenter(mover)
        defer { NSFileCoordinator.removeFilePresenter(mover) }

        let backup = try await Backups.make(
            notesFolder: folder.notes, archiveFolder: outsideArchive, into: backups, reason: .manual)

        #expect(try contents(of: backup.url).values.contains("# groceries"))
        #expect(backup.noteCount == 2)
    }

    /// The note copied goes to the archive, and an older one comes out of it to the same place.
    @Test(.holdsAThread) func anotherNoteInACopiedOnesPlaceIsInTheBackupToo() async throws {
        try write("# New", to: "Groceries.md")
        try write("# Old", to: "Groceries 2026-09-18.md", in: outsideArchive)
        let place = folder.notes.appending(path: "Groceries.md")
        let old = outsideArchive.appending(path: "Groceries 2026-09-18.md")
        let archived = outsideArchive.appending(path: "Groceries 2026-12-24.md")
        let mover = MovesOnRead(presenting: old) {
            // Only the first reading finds both where they were.
            guard !FileManager.default.fileExists(atPath: archived.path) else { return }
            try? FileManager.default.moveItem(at: place, to: archived)  // a move that fails shows in the checks below
            try? FileManager.default.moveItem(at: old, to: place)  // the same
        }
        NSFileCoordinator.addFilePresenter(mover)
        defer { NSFileCoordinator.removeFilePresenter(mover) }

        let backup = try await Backups.make(
            notesFolder: folder.notes, archiveFolder: outsideArchive, into: backups, reason: .manual)

        #expect(try Set(contents(of: backup.url).values).isSuperset(of: ["# New", "# Old"]))
        #expect(backup.noteCount == 2)
    }

    /// An archive on a disk that goes away: the notes not copied yet are missing, not deleted.
    @Test(.holdsAThread) func anArchiveThatGoesAwayFailsTheBackup() async throws {
        try write("# One", to: "One.md")
        try write("# A", to: "A.md", in: outsideArchive)
        try write("# B", to: "B.md", in: outsideArchive)
        let archive = outsideArchive
        let away = folder.url.appending(path: "Unmounted")
        let movers = ["A.md", "B.md"].map { name in
            MovesOnRead(presenting: archive.appending(path: name)) {
                try? FileManager.default.moveItem(at: archive, to: away)  // the second reader finds it gone already
            }
        }
        movers.forEach(NSFileCoordinator.addFilePresenter)
        defer { movers.forEach(NSFileCoordinator.removeFilePresenter) }

        await #expect(throws: (any Error).self) {
            try await Backups.make(notesFolder: folder.notes, archiveFolder: archive, into: backups, reason: .manual)
        }
        #expect(FileManager.default.fileExists(atPath: away.path), "it went away meanwhile")
        #expect(Backups.list(in: backups).isEmpty)
    }

    /// The archive in the notes folder can be a link to another disk; once that goes away, the link leads nowhere.
    @Test(.holdsAThread) func aLinkedArchiveThatGoesAwayFailsTheBackup() async throws {
        try write("# One", to: "One.md")
        try write("# A", to: "A.md", in: outsideArchive)
        let archive = folder.notes.appending(path: "Archive")
        try FileManager.default.createSymbolicLink(at: archive, withDestinationURL: outsideArchive)
        let (disk, away) = (outsideArchive, folder.url.appending(path: "Unmounted"))
        let note = folder.notes.appending(path: "One.md")
        let hasSaved = OSAllocatedUnfairLock(initialState: false)
        let mover = MovesOnRead(presenting: note) {
            // At the second reading: a save in the first makes one.
            let isSecond = hasSaved.withLock { saved in
                defer { saved = true }
                return saved
            }
            if isSecond {
                try? FileManager.default.moveItem(at: disk, to: away)  // one that fails shows in the checks below
            } else {
                try? Data("# One 2".utf8).write(to: note, options: .atomic)  // the same
            }
        }
        NSFileCoordinator.addFilePresenter(mover)
        defer { NSFileCoordinator.removeFilePresenter(mover) }

        await #expect(throws: (any Error).self) {
            try await Backups.make(notesFolder: folder.notes, archiveFolder: archive, into: backups, reason: .manual)
        }
        #expect(FileManager.default.fileExists(atPath: away.path), "it went away meanwhile")
    }

    /// The first reading is the longest, and the archive is copied last in it.
    @Test(.holdsAThread, arguments: [false, true])
    func anArchiveThatGoesAwayDuringTheFirstReadingFailsTheBackup(isLinked: Bool) async throws {
        try write("# One", to: "One.md")
        try write("# A", to: "A.md", in: outsideArchive)
        let archive = isLinked ? folder.notes.appending(path: "Archive") : outsideArchive
        if isLinked { try FileManager.default.createSymbolicLink(at: archive, withDestinationURL: outsideArchive) }
        let (disk, away) = (outsideArchive, folder.url.appending(path: "Unmounted"))
        let mover = MovesOnRead(presenting: folder.notes.appending(path: "One.md")) {
            try? FileManager.default.moveItem(at: disk, to: away)  // checked below
        }
        NSFileCoordinator.addFilePresenter(mover)
        defer { NSFileCoordinator.removeFilePresenter(mover) }

        await #expect(throws: (any Error).self) {
            try await Backups.make(notesFolder: folder.notes, archiveFolder: archive, into: backups, reason: .manual)
        }
        #expect(FileManager.default.fileExists(atPath: away.path), "it went away meanwhile")
        #expect(Backups.list(in: backups).isEmpty)
    }

    @Test(.holdsAThread) func aLinkedArchiveWhoseDiskComesBackMeanwhileIsInTheBackup() async throws {
        try write("# One", to: "One.md")
        try write("# A", to: "A.md", in: folder.url.appending(path: "Unmounted"))
        let archive = folder.notes.appending(path: "Archive")
        try FileManager.default.createSymbolicLink(at: archive, withDestinationURL: outsideArchive)
        let (disk, away) = (outsideArchive, folder.url.appending(path: "Unmounted"))
        let mover = MovesOnRead(presenting: folder.notes.appending(path: "One.md")) {
            try? FileManager.default.moveItem(at: away, to: disk)  // the backup shows whether it came back
        }
        NSFileCoordinator.addFilePresenter(mover)
        defer { NSFileCoordinator.removeFilePresenter(mover) }

        let backup = try await Backups.make(
            notesFolder: folder.notes, archiveFolder: archive, into: backups, reason: .manual)

        #expect(try contents(of: backup.url)["Archive/A.md"] == "# A")
    }

    /// Two notes on a disk that tells letter case apart, with the backups on one that does not.
    @Test func notesWhoseNamesDifferOnlyInCaseAreBothInTheBackup() async throws {
        let image = folder.url.appending(path: "Case.sparseimage").path
        let disk = folder.url.appending(path: "Case", directoryHint: .isDirectory)
        func hdiutil(_ arguments: String...) async throws {
            let run = try await ExternalProgram.run(
                URL(filePath: "/usr/bin/hdiutil"), arguments: arguments, timeout: .seconds(60))
            try #require(run.status == 0)
        }
        try await hdiutil(
            "create", "-size", "20m", "-type", "SPARSE", "-fs", "Case-sensitive APFS", "-volname", "Leaf test", image)
        try await hdiutil("attach", image, "-nobrowse", "-mountpoint", disk.path)
        let backup: Backups.Backup
        do {
            try write("# Small", to: "a.md", in: disk)
            try write("# Large", to: "A.md", in: disk)
            backup = try await Backups.make(
                notesFolder: disk, archiveFolder: outsideArchive, into: backups, reason: .manual)
        } catch {
            try await hdiutil("detach", disk.path, "-force")
            throw error
        }
        try await hdiutil("detach", disk.path, "-force")

        #expect(try Set(contents(of: backup.url).values).isSuperset(of: ["# Small", "# Large"]))
        #expect(backup.noteCount == 2)
    }

    /// Finder's Locked, the append-only flag and an access list go with a copy, and such a copy can be neither renamed
    /// nor deleted.
    @Test func aLockedNoteIsBackedUpAndItsBackupCanGo() async throws {
        try write("# Locked", to: "Locked.md")
        try write("# Kept", to: "Kept.md")
        try write("# Grows", to: "Grows.md")
        let locked = [("Locked.md", UInt32(UF_IMMUTABLE)), ("Grows.md", UInt32(UF_APPEND))]
            .map { (path: folder.notes.appending(path: $0).path, flag: $1) }
        for note in locked { #expect(chflags(note.path, note.flag) == 0) }
        defer { for note in locked { chflags(note.path, 0) } }
        let kept = folder.notes.appending(path: "Kept.md").path
        let rule = try await ExternalProgram.run(
            URL(filePath: "/bin/chmod"), arguments: ["+a", "everyone deny delete", kept], timeout: .seconds(60))
        #expect(rule.status == 0)

        let backup = try await Backups.make(
            notesFolder: folder.notes, archiveFolder: outsideArchive, into: backups, reason: .manual)

        #expect(try Set(contents(of: backup.url).values).isSuperset(of: ["# Locked", "# Kept", "# Grows"]))
        // As an earlier Leaf left its copies.
        #expect(chflags(backup.url.appending(path: "Notes/Kept.md").path, UInt32(UF_IMMUTABLE)) == 0)
        Backups.prune(in: backups, keeping: 0, sparing: [])
        #expect(try FileManager.default.contentsOfDirectory(atPath: backups.path).isEmpty)
    }

    /// Saves keep every reading changing, and in the last one a note leaves its place to another and lands where the
    /// backup has looked already.
    @Test(.holdsAThread, arguments: [".md", ".markdown"])
    func aNoteReplacedInTheLastReadingStaysInTheBackup(ending: String) async throws {
        try write("# Busy", to: "Busy.md")
        let name = String(repeating: "a", count: 255 - ending.count) + ending  // no room for a longer one
        try write("# First", to: name, in: outsideArchive)
        try write("# Second", to: "Second.md", in: folder.url)
        let busy = folder.notes.appending(path: "Busy.md")
        let place = outsideArchive.appending(path: name)
        let second = folder.url.appending(path: "Second.md")
        let moved = folder.notes.appending(path: "Moved.md")
        let readings = OSAllocatedUnfairLock(initialState: 0)
        let writer = MovesOnRead(presenting: busy) {
            let reading = readings.withLock {
                $0 += 1
                return $0
            }
            // Another file each time, so the next reading differs. What fails here shows in the checks below.
            try? Data("# Busy \(reading)".utf8).write(to: busy, options: .atomic)
            guard reading == 5 else { return }
            try? FileManager.default.moveItem(at: place, to: moved)  // as above
            try? FileManager.default.moveItem(at: second, to: place)  // as above
        }
        NSFileCoordinator.addFilePresenter(writer)
        defer { NSFileCoordinator.removeFilePresenter(writer) }

        let backup = try await Backups.make(
            notesFolder: folder.notes, archiveFolder: outsideArchive, into: backups, reason: .manual)

        #expect(FileManager.default.fileExists(atPath: moved.path), "five readings")
        #expect(try Set(contents(of: backup.url).values).isSuperset(of: ["# First", "# Second"]))
    }

    // MARK: Which backups are kept, and deleting the others

    @Test func onlyTheNewestBackupsAreKept() async throws {
        try write("# One", to: "One.md")
        let start = Date(timeIntervalSince1970: 1_790_000_000)
        for day in 0..<(Backups.kept + 3) {
            try await Backups.make(
                notesFolder: folder.notes, archiveFolder: outsideArchive, into: backups, reason: .daily,
                now: start.addingTimeInterval(Double(day) * .day))
        }
        let kept = Backups.list(in: backups)
        #expect(kept.count == Backups.kept)
        #expect(kept.first?.created == start.addingTimeInterval(Double(Backups.kept + 2) * .day), "newest first")
        #expect(kept.last?.created == start.addingTimeInterval(3 * .day), "the three oldest are gone")
    }

    @Test func aBackupHoldingTheNotesFolderIsNeverPruned() async throws {
        try write("# One", to: "One.md")
        let start = Date(timeIntervalSince1970: 1_790_000_000)
        let old = try await Backups.make(
            notesFolder: folder.notes, archiveFolder: outsideArchive, into: backups, reason: .manual, now: start)
        // The owner points Leaf at the old backup's notes to get them back by hand, and backups go on.
        let live = old.url.appending(path: "Notes")
        for day in 1...Backups.kept {
            try await Backups.make(
                notesFolder: live, archiveFolder: outsideArchive, into: backups, reason: .daily,
                now: start.addingTimeInterval(Double(day) * .day))
        }
        #expect(try readString(live.appending(path: "One.md")) == "# One", "the notes in use are never deleted")
        #expect(Backups.list(in: backups).count == Backups.kept + 1)
    }

    /// The backup made before a restore is one more than are kept: the one to go is never the one being restored.
    @Test func theOldestBackupStaysWhileItIsBeingRestored() async throws {
        try write("# Lost long ago", to: "Lost.md")
        let start = Date(timeIntervalSince1970: 1_790_000_000)
        let oldest = try await Backups.make(
            notesFolder: folder.notes, archiveFolder: outsideArchive, into: backups, reason: .daily, now: start)
        try FileManager.default.removeItem(at: folder.notes.appending(path: "Lost.md"))
        try write("# One", to: "One.md")
        for day in 1..<Backups.kept {
            try await Backups.make(
                notesFolder: folder.notes, archiveFolder: outsideArchive, into: backups, reason: .daily,
                now: start.addingTimeInterval(Double(day) * .day))
        }

        try await Backups.make(
            notesFolder: folder.notes, archiveFolder: outsideArchive, into: backups, reason: .beforeRestore,
            now: start.addingTimeInterval(Double(Backups.kept) * .day), sparing: oldest)
        let store = NoteStore(folder: folder.notes, recoveryFolder: folder.recovery, archiveFolder: outsideArchive)
        let report = try await Backups.restore(oldest, into: store)

        #expect(report.restored == 1)
        #expect(try readString(folder.notes.appending(path: "Lost.md")) == "# Lost long ago")
    }

    /// With the archive's disk away, the backups made meanwhile hold none of it. Such a disk leaves no folder, or its
    /// mount point as an empty one.
    @Test(arguments: [false, true])
    func theNewestBackupWithAnArchiveStays(leavesItsFolder: Bool) async throws {
        try write("# One", to: "One.md")
        try write("# A", to: "A.md", in: outsideArchive)
        let start = Date(timeIntervalSince1970: 1_790_000_000)
        for day in 0..<4 {
            if day == 2 {
                try FileManager.default.removeItem(at: outsideArchive)
                if leavesItsFolder {
                    try FileManager.default.createDirectory(at: outsideArchive, withIntermediateDirectories: true)
                }
            }
            try await Backups.make(
                notesFolder: folder.notes, archiveFolder: outsideArchive, into: backups, reason: .daily,
                now: start.addingTimeInterval(Double(day) * .day))
        }

        Backups.prune(in: backups, keeping: 1, sparing: [])

        let left = Backups.list(in: backups)
        #expect(left.map(\.created) == [3, 1].map { start.addingTimeInterval($0 * .day) })
        #expect(try left.last.map { try contents(of: $0.url)["Archive/A.md"] } == "# A")
    }

    /// A tool that replaces duplicates with hard links leaves a copy in a backup and the note itself one file, with one
    /// set of flags.
    @Test func deletingABackupLeavesALockedNoteLinkedToItsCopyLocked() async throws {
        try write("# One", to: "One.md")
        let note = folder.notes.appending(path: "One.md")
        let backup = try await Backups.make(
            notesFolder: folder.notes, archiveFolder: outsideArchive, into: backups, reason: .manual)
        let copy = backup.url.appending(path: "Notes/One.md")
        try FileManager.default.removeItem(at: copy)
        try FileManager.default.linkItem(at: note, to: copy)
        #expect(chflags(note.path, UInt32(UF_IMMUTABLE)) == 0)
        defer { chflags(note.path, 0) }

        Backups.prune(in: backups, keeping: 0, sparing: [])

        var status = stat()
        #expect(lstat(note.path, &status) == 0 && status.st_flags & UInt32(UF_IMMUTABLE) != 0)
        #expect(try readString(note) == "# One")
    }

    @Test func aBackupThatCannotBeDeletedWholeIsTriedAgain() async throws {
        try write("# One", to: "Work/One.md")
        let old = try await Backups.make(
            notesFolder: folder.notes, archiveFolder: outsideArchive, into: backups, reason: .manual)
        let shut = old.url.appending(path: "Notes/Work").path
        #expect(chmod(shut, 0o555) == 0)

        Backups.prune(in: backups, keeping: 0, sparing: [])

        let left = try #require(try FileManager.default.contentsOfDirectory(atPath: backups.path).first)
        #expect(left.hasPrefix(".") && left.hasSuffix(".partial"), "no list shows it, and the next backup finds it")
        let hidden = backups.appending(path: left)
        #expect(chmod(hidden.appending(path: "Notes/Work").path, 0o755) == 0)
        try FileManager.default.setAttributes([.creationDate: Date.distantPast], ofItemAtPath: hidden.path)
        try await Backups.make(
            notesFolder: folder.notes, archiveFolder: outsideArchive, into: backups, reason: .manual)
        #expect(!FileManager.default.fileExists(atPath: hidden.path))
    }

    // MARK: Moving the backups to another folder

    /// The backups move as a rename, and the folder they leave goes when only Finder's `.DS_Store` is left in it.
    @Test func backupsMoveToTheNewFolderAndTheEmptiedOneGoes() async throws {
        try write("# One", to: "One.md")
        let start = Date(timeIntervalSince1970: 1_790_000_000)
        for day in 0..<2 {
            try await Backups.make(
                notesFolder: folder.notes, archiveFolder: outsideArchive, into: backups, reason: .daily,
                now: start.addingTimeInterval(Double(day) * .day))
        }
        try Data().write(to: backups.appending(path: ".DS_Store"))
        let moved = folder.url.appending(path: "Application Support/Leaf/Backups")

        #expect(try Backups.move(from: backups, to: moved))

        #expect(Backups.list(in: moved).count == 2)
        #expect(!FileManager.default.fileExists(atPath: backups.path), "only Finder's file was left in it")
        #expect(try !Backups.move(from: backups, to: moved), "nothing is left to move")
    }

    /// The disk that counts is the one the backups lie on. `/dev` is a volume of its own on every Mac.
    @Test func aBackupsFolderThatLinksToAnotherDiskStays() throws {
        let link = folder.url.appending(path: "Linked backups")
        try FileManager.default.createSymbolicLink(at: link, withDestinationURL: URL(filePath: "/dev"))

        #expect(try !Backups.move(from: link, to: folder.url.appending(path: "moved")))
    }

    @Test func aFolderHoldingOtherFilesStaysAfterTheMove() async throws {
        try write("# One", to: "One.md")
        try await Backups.make(notesFolder: folder.notes, archiveFolder: outsideArchive, into: backups, reason: .manual)
        try write("mine", to: "Notes to self.txt", in: backups)
        let moved = folder.url.appending(path: "moved")

        #expect(try Backups.move(from: backups, to: moved))

        #expect(Backups.list(in: moved).count == 1)
        #expect(try readString(backups.appending(path: "Notes to self.txt")) == "mine")
    }

    // MARK: Restoring

    @Test func aRestoreBringsNotesBackAndLosesNothing() async throws {
        try write("# Kept\nsame", to: "Kept.md")
        try write("# Changed\nold text", to: "Changed.md")
        try write("# Deleted\ngone later", to: "Deleted.md")
        try write("png", to: "attachments/cat.png")
        try write("# Old", to: "Old 2026-09-01.md", in: outsideArchive)
        let store = NoteStore(folder: folder.notes, recoveryFolder: folder.recovery, archiveFolder: outsideArchive)
        let backup = try await Backups.make(
            notesFolder: folder.notes, archiveFolder: outsideArchive, into: backups, reason: .manual)

        // Later: one note changes, one is deleted, the picture and the archived note are gone, a new note appears.
        try write("# Changed\nnew text", to: "Changed.md")
        try FileManager.default.removeItem(at: folder.notes.appending(path: "Deleted.md"))
        try FileManager.default.removeItem(at: folder.notes.appending(path: "attachments/cat.png"))
        try FileManager.default.removeItem(at: outsideArchive.appending(path: "Old 2026-09-01.md"))
        try write("# Written since", to: "Written since.md")

        let report = try await Backups.restore(backup, into: store)

        #expect(report == Backups.RestoreReport(restored: 3, replaced: 1, unchanged: 1))
        let notes = try contents(of: folder.notes)
        #expect(notes["Kept.md"] == "# Kept\nsame")
        #expect(notes["Changed.md"] == "# Changed\nold text", "the backed-up text is back")
        #expect(notes[".trash/Changed.md"] == "# Changed\nnew text", "and the newer text waits in the trash")
        #expect(notes["Deleted.md"] == "# Deleted\ngone later")
        #expect(notes["attachments/cat.png"] == "png")
        #expect(notes["Written since.md"] == "# Written since", "a note written since stays")
        #expect(try contents(of: outsideArchive)["Old 2026-09-01.md"] == "# Old")
        #expect(await store.summaries(in: store.trashFolder).map(\.title) == ["Changed"])
    }

    /// What lies outside the notes folder, behind a link, may be another folder's too: it stays as it is now.
    @Test func aRestoreReplacesNothingBehindALink() async throws {
        let shared = folder.url.appending(path: "Shared")
        try write("old cat", to: "cat.png", in: shared)
        try write("dog", to: "dog.png", in: shared)
        try write("# Old", to: "Real.md", in: shared)
        try write("# One", to: "One.md")
        try FileManager.default.createSymbolicLink(
            at: Attachments.folder(in: folder.notes), withDestinationURL: shared)
        try FileManager.default.createSymbolicLink(
            at: folder.notes.appending(path: "Linked.md"), withDestinationURL: shared.appending(path: "Real.md"))
        let store = NoteStore(folder: folder.notes, recoveryFolder: folder.recovery)
        let backup = try await Backups.make(
            notesFolder: folder.notes, archiveFolder: store.archiveFolder, into: backups, reason: .manual)

        try write("new cat", to: "cat.png", in: shared)
        try FileManager.default.removeItem(at: shared.appending(path: "dog.png"))
        try write("# New", to: "Real.md", in: shared)
        try FileManager.default.removeItem(at: folder.notes.appending(path: "One.md"))
        _ = try await Backups.restore(backup, into: store)

        #expect(
            try contents(of: shared) == [
                "cat.png": "new cat", "cat 2.png": "old cat", "dog.png": "dog", "Real.md": "# New",
                "Real 2.md": "# Old",
            ])
        #expect(try contents(of: folder.notes) == ["One.md": "# One", "Linked 2.md": "# Old"])

        // Restored again, what is there already is enough, also under a number of its own.
        try write("another", to: "cat 2.png", in: shared)
        _ = try await Backups.restore(backup, into: store)
        let restored = try contents(of: shared)
        #expect(restored["cat 2.png"] == "another" && restored["cat 3.png"] == "old cat")
        let report = try await Backups.restore(backup, into: store)
        #expect(try contents(of: shared) == restored)
        #expect(try contents(of: folder.notes) == ["One.md": "# One", "Linked 2.md": "# Old"])
        #expect(report.restored == 0 && report.replaced == 0)
    }

    @Test func aFileThatCannotBeReadStopsTheRestore() async throws {
        try write("# Locked\nold", to: "Locked.md")
        let store = NoteStore(folder: folder.notes, recoveryFolder: folder.recovery)
        let backup = try await Backups.make(
            notesFolder: folder.notes, archiveFolder: outsideArchive, into: backups, reason: .manual)
        let locked = folder.notes.appending(path: "Locked.md")
        try write("# Locked\nnewer", to: "Locked.md")
        try FileManager.default.setAttributes([.posixPermissions: 0o000], ofItemAtPath: locked.path)
        defer { restorePermissions(of: locked.path) }

        await #expect(throws: (any Error).self) { try await Backups.restore(backup, into: store) }

        try FileManager.default.setAttributes([.posixPermissions: 0o644], ofItemAtPath: locked.path)
        #expect(try readString(locked) == "# Locked\nnewer", "never written over unseen")
    }
}

/// Does something as soon as another reads its file under coordination, before the read goes on.
private final class MovesOnRead: NSObject, NSFilePresenter {
    let presentedItemURL: URL?
    let presentedItemOperationQueue = OperationQueue()
    private let act: @Sendable () -> Void

    init(presenting url: URL, act: @escaping @Sendable () -> Void) {
        presentedItemURL = url
        self.act = act
    }

    func relinquishPresentedItem(toReader reader: @escaping @Sendable ((@Sendable () -> Void)?) -> Void) {
        act()
        reader(nil)
    }
}
