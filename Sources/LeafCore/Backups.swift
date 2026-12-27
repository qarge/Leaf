// SPDX-License-Identifier: PolyForm-Noncommercial-1.0.0
// Copyright (c) 2026 qarge

import Foundation

/// Backups of the notes into a folder the owner chose, and a restore that loses nothing (ADR-0013).
///
/// A backup is a plain folder, `Leaf Backup YYYY-MM-DD HH.mm.ss`, holding `Notes/` (the notes folder without hidden
/// files and the trash), `Archive/` (the archive, when it lies outside the notes folder) and `Backup.json`.
public enum Backups {
    /// Why a backup was made.
    public enum Reason: String, Codable, Sendable {
        case daily
        case manual
        case beforeRestore
    }

    /// A finished backup found in the backups folder.
    public struct Backup: Sendable, Equatable {
        /// The backup's folder.
        public let url: URL
        /// When it was made.
        public let created: Date
        /// Why it was made.
        public let reason: Reason
        /// How many notes it holds.
        public let noteCount: Int
    }

    /// What a restore did.
    public struct RestoreReport: Sendable, Equatable {
        /// Files the backup held that were missing, written back.
        public var restored = 0
        /// Files that differed: the current one went to the trash, the backed-up one took its place.
        public var replaced = 0
        /// Files that are as the backup has them.
        public var unchanged = 0
    }

    private struct Manifest: Codable {
        /// The form of this file.
        var version = 1
        /// When it was made.
        var created: Date
        /// Why it was made.
        var reason: Reason
        /// How many notes the backup holds.
        var notes: Int
    }

    /// The files one backup has copied so far.
    private struct Copies {
        /// Each file's copy and the number of the file it was made from, by its place in the backup.
        var files: [String: (copy: URL, number: UInt64?)] = [:]
        /// The notes (`.md` files) among them.
        var notes = 0
        /// A file was copied, or one listed was gone, since this was last false.
        var hasChanged = false
        /// Whether a listed file that is gone waits for the next reading; the last one fails instead.
        var allowsMoves = true
    }

    /// How many backups are kept; the oldest go first.
    public static let kept = 30
    /// How often a backup reads the folders at most, while notes in them keep moving or being saved. After that it
    /// takes what it has, and a note gone at its turn fails it.
    private static let mostReadings = 5
    /// How a backup's folder name begins; the date follows.
    private static let namePrefix = "Leaf Backup "
    /// The file that says what the backup is, written last.
    private static let manifestName = "Backup.json"
    /// The folder of the notes inside a backup.
    private static let notesName = "Notes"
    /// The folder of an archive that lies outside the notes folder.
    private static let archiveName = "Archive"

    // MARK: Making backups

    /// Copies the notes and the archive into a new backup in `backups`, then keeps the newest `kept` ones and those
    /// `prune` spares. Every file is read under file coordination; one that cannot be read fails the whole backup. The
    /// backup made before a restore spares the one about to be restored (`restored`): it may be the oldest, the next to
    /// go.
    @discardableResult
    @concurrent public nonisolated static func make(
        notesFolder: URL, archiveFolder: URL, into backups: URL, reason: Reason, now: Date = Date(),
        sparing restored: Backup? = nil
    ) async throws -> Backup {
        let attachments = Attachments.folder(in: notesFolder)  // may be a link out of the notes folder
        for folder in [notesFolder, archiveFolder, attachments] where backups.isInside(folder) {
            throw BackupError.insideNotes(backups)
        }
        let now = Date(timeIntervalSince1970: now.timeIntervalSince1970.rounded(.down))  // as Backup.json keeps it
        let fileManager = FileManager.default
        try fileManager.createDirectory(at: backups, withIntermediateDirectories: true)
        removeLeftovers(in: backups)
        let name = namePrefix + DateStamp.second(now)
        // Hidden until complete, so a half-made backup is never listed or restored. Each run has its own, so two
        // runs in the same second never write into one (audit DS-14).
        let partial = hiddenURL(for: name, in: backups)
        do {
            // A note can move while the backup runs (Unarchive, a notebook), out of a folder not read yet into one
            // already read, or be gone when its turn comes. So the folders are read again until nothing changed.
            var copies = Copies()
            // Seen once, here or at any reading, an archive must be there to the end: one gone since (a disk taken out)
            // fails the backup, its notes missing, not deleted. Once apart from the notes, it stays apart: when the
            // disk an `Archive` link points to goes away, the link itself seems to be a folder there.
            var hasArchive = fileManager.fileExists(atPath: archiveFolder.path)
            var isArchiveApart = !archiveFolder.isInside(notesFolder)
            for pass in 1...mostReadings {
                copies.hasChanged = false
                copies.allowsMoves = pass < mostReadings
                let notes = partial.appending(path: notesName)
                try copyTree(notesFolder, to: notes, into: &copies)
                // The walk of the notes folder follows no link to a folder. One that cannot be looked at failed it.
                if (try? attachments.resourceValues(forKeys: [.isSymbolicLinkKey]))?.isSymbolicLink == true {
                    try copyTree(attachments, to: Attachments.folder(in: notes), into: &copies)
                }
                hasArchive = hasArchive || fileManager.fileExists(atPath: archiveFolder.path)
                isArchiveApart = isArchiveApart || !archiveFolder.isInside(notesFolder)
                if hasArchive, isArchiveApart {
                    try copyTree(archiveFolder, to: partial.appending(path: archiveName), into: &copies)
                }
                if !copies.hasChanged { break }
            }
            let notes = copies.notes
            let encoder = JSONEncoder()
            encoder.dateEncodingStrategy = .iso8601
            encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
            let manifest = Manifest(created: now, reason: reason, notes: notes)
            try encoder.encode(manifest).write(to: partial.appending(path: manifestName))
            let final = try moveToFreeName(partial, named: name, in: backups)
            prune(
                in: backups, keeping: kept,
                sparing: [notesFolder, archiveFolder, attachments] + (restored.map { [$0.url] } ?? []))
            return Backup(url: final, created: now, reason: reason, noteCount: notes)
        } catch {
            remove(partial)
            throw error
        }
    }

    /// Copies every regular file under `source` (hidden files and folders, such as the trash, left out) into
    /// `destination`, keeping the folder structure. A file already in `copies` stays as it was copied, unless another
    /// file has its place now (a save puts one there, and so can a move): that one is copied over it.
    private static func copyTree(_ source: URL, to destination: URL, into copies: inout Copies) throws {
        let fileManager = FileManager.default
        try fileManager.createDirectory(at: destination, withIntermediateDirectories: true)
        let tellsCaseApart =
            // Where letter case makes no difference, a note renamed to other case is the one already copied. Unknown,
            // the names stay apart: two notes taken for one would leave one out.
            (try? source.resolvingSymlinksInPath().resourceValues(forKeys: [.volumeSupportsCaseSensitiveNamesKey]))?
            .volumeSupportsCaseSensitiveNames ?? true
        for (file, relative) in try files(in: source) {
            let target = destination.appending(path: relative)
            let place = tellsCaseApart ? target.path : target.path.lowercased()
            // Asked before the copy: a file put in its place meanwhile is copied at the next reading. Unknown, it is
            // copied, or, copied before, taken as gone until the last reading.
            let number = (try? fileManager.attributesOfItem(atPath: file.path))?[.systemFileNumber] as? UInt64
            let earlier = copies.files[place]
            if let earlier, let number, earlier.number == number { continue }
            // Renamed to other case on a disk that tells case apart, with the backups on one that does not.
            if earlier == nil, let number, fileManager.fileExists(atPath: target.path),
                copies.files.contains(where: {
                    $0.value.number == number && $0.key.lowercased() == place.lowercased()
                })
            {
                continue
            }
            copies.hasChanged = true
            if earlier != nil, number == nil, copies.allowsMoves { continue }  // gone since it was listed
            try fileManager.createDirectory(at: target.deletingLastPathComponent(), withIntermediateDirectories: true)
            let fresh = target.deletingLastPathComponent().appending(path: ".\(UUID().uuidString)")
            do {
                try coordinated(reading: file) { try fileManager.copyItem(at: $0, to: fresh) }  // a clone on APFS
            } catch  where copies.allowsMoves && !fileManager.fileExists(atPath: file.path) {
                try? fileManager.removeItem(at: fresh)  // half made, if at all
                continue  // moved or deleted since it was listed: the next reading finds it where it is
            }
            makeOrdinary(fresh)
            if let earlier, copies.allowsMoves {
                try fileManager.removeItem(at: earlier.copy)  // Leaf's own, in the unfinished backup
            } else if let earlier {
                // No reading follows to find the replaced note where it went: both stay.
                try fileManager.moveItem(at: earlier.copy, to: spareURL(for: earlier.copy))
            }
            // Names that differ only in case on a disk that tells it apart are one name in backups on one that does
            // not.
            let copy = fileManager.fileExists(atPath: target.path) ? spareURL(for: target) : target
            try fileManager.moveItem(at: fresh, to: copy)
            copies.files[place] = (copy, number)
            if earlier == nil || !copies.allowsMoves, target.pathExtension.lowercased() == "md" { copies.notes += 1 }
        }
    }

    /// A place beside `url` that no other file has, for a copy whose own name is taken.
    private static func spareURL(for url: URL) -> URL {
        let suffix = " \(UUID().uuidString)"
        let room = NoteNaming.longestName - suffix.utf8.count - url.pathExtension.utf8.count - 1  // and the dot
        let base = NoteNaming.truncated(url.deletingPathExtension().lastPathComponent, toBytes: room)
        return url.deletingLastPathComponent().appending(path: base + suffix).appendingPathExtension(url.pathExtension)
    }

    /// Takes off what came along with a copy and would keep it from being renamed or, in time, deleted: Finder's
    /// Locked, the append-only flag and an access list. Where that fails, the rename after it does too, and says so. A
    /// link that took the file's place is copied as a link and never followed: what it points at is not Leaf's. Nor is
    /// a file with another name (a tool that replaces duplicates makes a copy and its note one): all of this is the
    /// note's too.
    private static func makeOrdinary(_ copy: URL) {
        var status = stat()
        guard lstat(copy.path, &status) == 0, status.st_mode & S_IFMT == S_IFDIR || status.st_nlink == 1 else { return }
        if status.st_flags & UInt32(UF_IMMUTABLE | UF_APPEND) != 0 {
            lchflags(copy.path, status.st_flags & ~UInt32(UF_IMMUTABLE | UF_APPEND))
        }
        guard let none = acl_init(0) else { return }
        acl_set_link_np(copy.path, ACL_TYPE_EXTENDED, none)
        acl_free(UnsafeMutableRawPointer(none))
    }

    /// Where a backup named `name` is while it is not whole: being made, or being deleted.
    private static func hiddenURL(for name: String, in backups: URL) -> URL {
        backups.appending(path: ".\(name) \(UUID().uuidString).partial", directoryHint: .isDirectory)
    }

    /// Names the finished backup `name`, or `name 2`, `name 3`… when that is taken: a rename never goes over a folder
    /// that is there, so another run at the same second gets a name of its own.
    private static func moveToFreeName(_ partial: URL, named name: String, in folder: URL) throws -> URL {
        var number = 1
        while true {
            let target = folder.appending(
                path: NoteNaming.numbered(name, number, isFolder: true), directoryHint: .isDirectory)
            do {
                try FileManager.default.moveItem(at: partial, to: target)
                return target
            } catch CocoaError.fileWriteFileExists {
                number += 1
            }
        }
    }

    // MARK: Listing, moving and deleting backups

    /// The finished backups in `backups`, newest first. Only folders Leaf made count: named `Leaf Backup …` and
    /// holding a readable `Backup.json`.
    public static func list(in backups: URL) -> [Backup] {
        let folders = (try? backups.items()) ?? []  // not listed: none to show, and none to prune
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        return
            folders
            .filter { $0.lastPathComponent.hasPrefix(namePrefix) }
            .compactMap { folder in
                // Without a manifest Leaf can read, it is not Leaf's to show or to delete.
                guard let data = try? Data(contentsOf: folder.appending(path: manifestName)),
                    let manifest = try? decoder.decode(Manifest.self, from: data)  // as above
                else { return nil }
                return Backup(
                    url: folder, created: manifest.created, reason: manifest.reason, noteCount: manifest.notes)
            }
            .sorted { $0.created > $1.created }
    }

    /// Moves Leaf's backups from `old` into `new`, made if needed, and removes `old` once nothing but Finder's
    /// `.DS_Store` is left in it. Only a rename on one volume, outside iCloud: a backup on another disk was put there
    /// to be safe from this one, and moving out of iCloud would have to download it first. A backup whose name is taken
    /// in `new` stays where it is.
    /// - Returns: whether the backups moved (false: they stay, and `old` should stay the folder in use).
    @discardableResult
    public static func move(from old: URL, to new: URL) throws -> Bool {
        let fileManager = FileManager.default
        guard fileManager.fileExists(atPath: old.path), !new.isInside(old), !old.isInside(new) else { return false }
        try fileManager.createDirectory(at: new, withIntermediateDirectories: true)
        guard let volume = volume(old), volume == self.volume(new),
            !fileManager.isUbiquitousItem(at: old.resolvingSymlinksInPath())
        else {
            return false
        }
        for backup in list(in: old) {
            let target = new.appending(path: backup.url.lastPathComponent, directoryHint: .isDirectory)
            guard !fileManager.fileExists(atPath: target.path) else { continue }
            try fileManager.moveItem(at: backup.url, to: target)
        }
        let left = try old.items(options: [])
        if left.allSatisfy({ $0.lastPathComponent == ".DS_Store" }) {
            try? fileManager.removeItem(at: old)  // left, it is an empty folder
        }
        return true
    }

    /// The volume a folder lies on, a link followed.
    private static func volume(_ url: URL) -> NSObject? {
        // Unknown: then no backup moves.
        (try? url.resolvingSymlinksInPath().resourceValues(forKeys: [.volumeIdentifierKey]))?.volumeIdentifier
            as? NSObject
    }

    /// Deletes the oldest backups beyond `count`. Only backups `list` recognizes are ever deleted, and never one that
    /// is or holds a folder in use (`live`): notes opened from inside a backup would go with it (audit DS-12), and so
    /// would the backup a restore is about to read. The newest one with files in its archive stays too: while the
    /// archive's disk is away, the backups made have none of its notes.
    static func prune(in backups: URL, keeping count: Int, sparing live: [URL]) {
        let fileManager = FileManager.default
        let all = list(in: backups)
        let archived = all.first { backup in
            let archive = backup.url.appending(path: archiveName)
            guard fileManager.fileExists(atPath: archive.path) else { return false }
            // Empty when the disk's mount point outlives it as an empty folder. One that cannot be read may hold notes.
            return (try? files(in: archive))?.isEmpty != true
        }
        for backup in all.dropFirst(count)
        where backup != archived && !live.contains(where: { $0.isInside(backup.url) }) {
            // Hidden first, as an unfinished one: what cannot be deleted now shows in no list, and the next backup
            // tries it again (`removeLeftovers`).
            makeOrdinary(backup.url)
            let hidden = hiddenURL(for: backup.url.lastPathComponent, in: backups)
            do { try fileManager.moveItem(at: backup.url, to: hidden) } catch { continue }  // stays listed, whole
            remove(hidden)
        }
    }

    /// Unfinished backups left by a crash or a failed copy: Leaf's own hidden `.partial` folders, once a day old. A
    /// younger one may still be written by another Leaf, on this Mac or on another sharing the folder (audit DS-14).
    private static func removeLeftovers(in backups: URL) {
        let items =
            // Not listed: they wait for the next backup.
            (try? backups.items(prefetching: [.creationDateKey, .contentModificationDateKey], options: [])) ?? []
        for item in items where item.lastPathComponent.hasPrefix(".\(namePrefix)") && item.pathExtension == "partial" {
            // Shares that keep no creation date have a modification date (or neither: then it is old).
            let values = try? item.resourceValues(forKeys: [.creationDateKey, .contentModificationDateKey])
            let created = values?.creationDate ?? values?.contentModificationDate ?? .distantPast
            guard Date().timeIntervalSince(created) > TimeInterval.day else { continue }
            remove(item)
        }
    }

    /// Deletes a hidden backup (`hiddenURL`), unfinished or no longer kept. One made by an earlier Leaf can hold locked
    /// copies, which would stop the deletion halfway.
    private static func remove(_ folder: URL) {
        let files = FileManager.default.enumerator(at: folder, includingPropertiesForKeys: nil)
        makeOrdinary(folder)
        while let file = files?.nextObject() as? URL { makeOrdinary(file) }
        try? FileManager.default.removeItem(at: folder)  // what stays is tried again at the next backup
    }

    // MARK: Restoring

    /// Brings the notes back from `backup` without losing anything: a note that is missing is written back; one that
    /// differs goes to Leaf's trash first; identical files and notes written since are left alone. A file behind a link
    /// out of the folder may be another folder's too: one that differs stays, and the backed-up one goes beside it.
    /// Make a backup of the current state first, and open the notes folder again afterwards.
    @concurrent public nonisolated static func restore(_ backup: Backup, into store: NoteStore) async throws
        -> RestoreReport
    {
        var report = RestoreReport()
        var sources = [(backup.url.appending(path: notesName), store.folder)]
        let archive = backup.url.appending(path: archiveName)
        if FileManager.default.fileExists(atPath: archive.path) { sources.append((archive, store.archiveFolder)) }
        for (source, targetFolder) in sources {
            for (file, relative) in try files(in: source) {
                let saved = try Data(contentsOf: file)
                var target = targetFolder.appending(path: relative)
                if let current = try existingData(at: target) {
                    if current == saved {
                        report.unchanged += 1
                        continue
                    }
                    if target.isInside(targetFolder) {
                        _ = try await store.moveToTrash(target)
                        report.replaced += 1
                    } else {
                        let (name, place) = (target.lastPathComponent, target.deletingLastPathComponent())
                        var number = 1
                        var taken: Data? = current
                        while let there = taken, there != saved {
                            number += 1
                            target = place.appending(path: NoteNaming.numbered(name, number))
                            taken = try existingData(at: target)
                        }
                        if taken != nil {  // put there by a restore before this one
                            report.unchanged += 1
                            continue
                        }
                        report.restored += 1
                    }
                } else {
                    report.restored += 1
                }
                try FileManager.default.createDirectory(
                    at: target.deletingLastPathComponent(), withIntermediateDirectories: true)
                try NoteStore.coordinated(writing: target) { try NoteStore.safeWrite(saved, to: $0) }
            }
        }
        return report
    }

    /// The bytes at `url`, or nil when there is no file. A file that is there but cannot be read throws: it must
    /// never be taken for a missing one and written over.
    private static func existingData(at url: URL) throws -> Data? {
        guard FileManager.default.fileExists(atPath: url.path) else { return nil }
        var data: Data?
        try coordinated(reading: url) { data = try Data(contentsOf: $0) }
        return data
    }

    // MARK: Reading the folders

    /// Regular files under `folder`, hidden ones skipped, with their paths relative to it; for a link to a file, the
    /// file it leads to, at the link's place. Throws when a file or a folder under it cannot be read
    /// (`BackupError.unreadable` for a folder, and for a link that leads nowhere): a backup or a restore never leaves
    /// one out without a word. A link to a folder is not followed: Leaf shows no notes behind one.
    private static func files(in folder: URL) throws -> [(URL, String)] {
        let root = folder.standardizedFileURL.resolvingSymlinksInPath().pathComponents
        var walkError: (any Error)?  // the walk stops at an error and its loop simply ends, so it is kept here
        guard
            let enumerator = FileManager.default.enumerator(
                at: folder.resolvingSymlinksInPath(),
                includingPropertiesForKeys: [.isRegularFileKey, .isSymbolicLinkKey],
                options: [.skipsHiddenFiles],  // through a link at `folder` itself, which the walk does not follow
                errorHandler: { url, _ in
                    walkError = BackupError.unreadable(url)
                    return false
                })
        else { throw CocoaError(.fileReadUnknown, userInfo: [NSURLErrorKey: folder]) }
        var files: [(URL, String)] = []
        for case let file as URL in enumerator {
            let isLink = try file.resourceValues(forKeys: [.isSymbolicLinkKey]).isSymbolicLink == true
            let source = isLink ? file.resolvingSymlinksInPath() : file
            if isLink, !FileManager.default.fileExists(atPath: source.path) {
                // Without an extension it was a folder's, such as an archive on a disk that is away.
                guard file.pathExtension.isEmpty else { throw BackupError.unreadable(file) }
                continue
            }
            guard try source.resourceValues(forKeys: [.isRegularFileKey]).isRegularFile == true else { continue }
            // Resolved up to the file's folder: the last component is the link's own name.
            let parent = file.deletingLastPathComponent().standardizedFileURL.resolvingSymlinksInPath().pathComponents
            files.append((source, (parent.dropFirst(root.count) + [file.lastPathComponent]).joined(separator: "/")))
        }
        if let walkError { throw walkError }
        return files
    }

    private static func coordinated(reading url: URL, _ body: (URL) throws -> Void) throws {
        var coordinationError: NSError?
        var bodyError: Error?
        NSFileCoordinator().coordinate(readingItemAt: url, options: [], error: &coordinationError) { url in
            do { try body(url) } catch { bodyError = error }
        }
        if let error = coordinationError ?? bodyError { throw error }
    }
}
