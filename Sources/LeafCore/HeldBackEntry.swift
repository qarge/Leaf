// SPDX-License-Identifier: PolyForm-Noncommercial-1.0.0
// Copyright (c) 2026 qarge

import Foundation

/// An original on the held-back list, which every notes folder served by one recovery folder shares: where it is, and
/// which file it is, so a file that later takes its name is never taken for it (ADR-0020).
struct HeldBackEntry: Codable, Hashable {
    /// Where the notes folder it was held back in has its pictures now.
    private enum Pictures: Equatable {
        /// In its own `attachments`, or nowhere, deleted with the notes or moved out of the folder with them: no other
        /// notes folder's picture is shown there.
        case own
        /// In the folder its `attachments` leads to.
        case shared(URL)
        /// Not known: the notes folder, or what its `attachments` leads to, is on a disk not there now or cannot be
        /// looked at. Or its notes showed pictures through a link, and it is deleted or has no `attachments` now: the
        /// link may have moved on with them.
        case unknown
    }

    /// Which folder a notes folder is, whatever its name and place: its number on its disk, its creation date and the
    /// disk.
    struct FolderIdentity: Codable, Hashable {
        private var inode: UInt64
        private var created: Double
        /// The disk's own identifier; nil when it has none, as a server's.
        var disk: String?

        /// The folder at `url`, links followed; nil when it is not there, or cannot be looked at.
        init?(at url: URL) {
            let url = url.resolvingSymlinksInPath()
            // One that cannot be looked at is not known.
            guard let now = try? HeldBackEntry.current(at: url.path) else { return nil }
            (inode, created, disk) = (now.inode, now.created, Self.disk(of: url))
        }

        /// Where the folder is now: at `url`, or wherever it was renamed or moved to on its disk; nil when it was
        /// deleted. Throws when that cannot be told, as when its disk is not there.
        func place(lastSeenAt url: URL) throws -> URL? {
            if Self(at: url) == self { return url }
            // The system's error, as `path(ofNumber:onDiskOf:)` throws: every caller asks only whether one came.
            guard let disk, Self.disk(of: Self.nearest(to: url)) == disk else { throw CocoaError(.fileReadUnknown) }
            guard let path = try Self.path(ofNumber: inode, onDiskOf: url) else { return nil }
            let place = URL(filePath: path, directoryHint: .isDirectory)
            return Self(at: place) == self ? place : nil
        }

        /// Where the file or folder with the number `inode` is on the disk `url` lies on, or would; nil when no such
        /// one is there. Throws when the disk does not tell.
        static func path(ofNumber inode: UInt64, onDiskOf url: URL) throws -> String? {
            var disk = statfs()
            var path = [CChar](repeating: 0, count: Int(MAXPATHLEN))
            let isDiskKnown = statfs(nearest(to: url).path, &disk) == 0
            guard isDiskKnown, fsgetpath(&path, path.count, &disk.f_fsid, inode) > 0 else {
                if isDiskKnown, errno == ENOENT { return nil }
                throw POSIXError(POSIXErrorCode(rawValue: errno) ?? .EIO)
            }
            return String(decoding: path.prefix { $0 != 0 }.map(UInt8.init(bitPattern:)), as: UTF8.self)
        }

        /// `url`, or the nearest folder above it that is there.
        private static func nearest(to url: URL) -> URL {
            var place = url
            while !FileManager.default.fileExists(atPath: place.path), place.pathComponents.count > 1 {
                place.deleteLastPathComponent()
            }
            return place
        }

        private static func disk(of url: URL) -> String? {
            // Not known, as one with no identifier: nothing is concluded from it.
            try? url.resourceValues(forKeys: [.volumeUUIDStringKey]).volumeUUIDString
        }
    }

    /// Absolute, its links followed; one an earlier build wrote is standardized only.
    var path: String
    /// The file's number on its disk.
    var inode: UInt64
    /// The file's creation date, in seconds since 1970.
    var created: Double
    /// When the file was last changed, in seconds since 1970; nil in an entry an earlier build wrote.
    var changed: Double?
    /// The notes folder it was held back in, as a path with its links followed; nil in an entry an earlier build wrote.
    var notesFolder: String?
    /// Which folder that is, so it is known again when it is renamed or moved; nil as above.
    var notesFolderIdentity: FolderIdentity?

    // MARK: Which file it is

    /// The file at `path` as it is now, a link itself and never its target; nil when nothing is there.
    static func current(at path: String, heldBackIn notesFolder: URL? = nil) throws -> HeldBackEntry? {
        var status = stat()
        guard lstat(path, &status) == 0 else {
            if errno == ENOENT { return nil }
            throw POSIXError(POSIXErrorCode(rawValue: errno) ?? .EIO)
        }
        let seconds = { (time: timespec) in Double(time.tv_sec) + Double(time.tv_nsec) / Double(NSEC_PER_SEC) }
        return HeldBackEntry(
            path: path, inode: status.st_ino, created: seconds(status.st_birthtimespec),
            changed: seconds(status.st_mtimespec),
            notesFolder: notesFolder?.resolvingSymlinksInPath().path,
            notesFolderIdentity: notesFolder.flatMap(FolderIdentity.init(at:)))
    }

    /// The one spelling a file is listed by, however a note writes its path: links followed, letter case as on disk.
    static func path(of file: URL) -> String {
        // One that cannot be looked at keeps the case it was given.
        let path = (try? file.resourceValues(forKeys: [.canonicalPathKey]))?.canonicalPath
        return (path.map { URL(filePath: $0) } ?? file.resolvingSymlinksInPath()).standardizedFileURL.path
    }

    /// Whether `other` is the same file, whatever its path and whichever notes folder holds it back.
    func isSameFile(as other: HeldBackEntry) -> Bool { other.inode == inode && other.created == created }

    /// Whether the file is nowhere on its disk any more: false when it was only renamed or moved, as into the Trash, or
    /// when that cannot be told.
    var isDeleted: Bool {
        do {
            guard let place = try FolderIdentity.path(ofNumber: inode, onDiskOf: URL(filePath: path)),
                let now = try Self.current(at: place)
            else { return true }
            return !isSameFile(as: now)
        } catch {
            return false
        }
    }

    /// Whether the file at `path` is still this one: false when it is gone, another, or cannot be looked at.
    func isFile(at path: String) -> Bool {
        guard let now = try? Self.current(at: path) else { return false }  // not known: it stays
        return isSameFile(as: now)
    }

    // MARK: The notes folder it was held back in

    /// Whether the notes of the folder it was held back in may show `picture`, which lies in another notes folder: by
    /// where that folder and its `attachments` are now, not by where the picture lay then. By its
    /// name, since another program may have saved it again, or by the file, since it may be renamed.
    func mayBeShown(at picture: URL) -> Bool {
        let name = URL(filePath: path).lastPathComponent
        guard picture.lastPathComponent.caseInsensitiveCompare(name) == .orderedSame || isFile(at: picture.path)
        else { return false }
        return switch pictures {
        case .own: false
        case .shared(let folder): URL(filePath: Self.path(of: picture)).isInside(folder)
        case .unknown: true
        }
    }

    /// Whether the notes of the folder it was held back in may show a picture of another notes folder. Only its own
    /// check may tell, and it never does while that is so: the entry stays listed.
    var isPossiblyShared: Bool { pictures != .own }

    private var pictures: Pictures {
        guard heldBackIn != nil else { return .own }
        let hadItsOwn = nameInOwnFolder != nil
        let now: URL?
        do { now = try notesFolderNow } catch { return .unknown }
        guard let folder = now else { return hadItsOwn ? .own : .unknown }
        let attachments = Attachments.folder(in: folder)
        let isThere = FileManager.default.fileExists(atPath: attachments.path)
        guard Attachments.mayBeShared(in: folder) else { return hadItsOwn || isThere ? .own : .unknown }
        return isThere ? .shared(URL(filePath: Self.path(of: attachments.resolvingSymlinksInPath()))) : .unknown
    }

    /// The entry as the notes folder `folder` has it: with where it is now when it is the one the entry names, renamed
    /// or moved since, and as its own when the picture was moved into its `attachments` from the one the entry names,
    /// once that one holds no note that may show it. A hard link to a picture still in
    /// its place is no such picture.
    func following(_ folder: URL) -> HeldBackEntry {
        guard let identity = FolderIdentity(at: folder) else { return self }
        let folder = folder.resolvingSymlinksInPath()
        let attachments = Attachments.folder(in: folder)
        var entry = self
        if identity == notesFolderIdentity, folder.path != notesFolder {
            entry.notesFolder = folder.path
            if let nameInOwnFolder { entry.path = attachments.appending(path: nameInOwnFolder).path }
        } else if folder.path == notesFolder, nameInOwnFolder != nil, isNotesFolderUnknown,
            // Not read, it is not known yet, and the entry waits.
            let copy = try? Self.current(at: path), copy.inode != inode, copy.created == created,
            copy.changed == changed
        {
            // Copied to another disk under its path, as to a new Mac: the copy there is known by its dates; one saved
            // again since is another file, and a copy that did not keep them waits. The very file held back is no copy:
            // it was moved here, and the notes it came from may still show it. The folder and the picture are taken
            // together: by its old number alone the picture would count as deleted.
            (entry.notesFolderIdentity, entry.inode) = (identity, copy.inode)
        }
        let isNamed = identity == entry.notesFolderIdentity
        if isNamed, entry.nameInOwnFolder != nil, Attachments.mayBeShared(in: folder) {
            // Its pictures lie behind a link now: from here on the entry says so, wherever the notes go next.
            let real = Self.path(of: URL(filePath: entry.path))
            if isFile(at: real) { entry.path = real }
        }
        let name = nameInOwnFolder ?? URL(filePath: path).lastPathComponent
        let place = attachments.appending(path: name)
        // This folder is asked first: the other one's disk may be a server that does not answer.
        guard isFile(at: place.path),
            !FileManager.default.fileExists(atPath: entry.path)
                // Or its old path leads here, through a link or in other letters.
                || URL(filePath: entry.path).deletingLastPathComponent()
                    .isSameFile(as: place.deletingLastPathComponent()),
            !Attachments.mayBeShared(in: folder), isNamed || isLeft(for: folder)
        else { return entry }
        (entry.path, entry.notesFolder, entry.notesFolderIdentity) = (place.path, folder.path, identity)
        return entry
    }

    /// Whether the notes folder it was held back in had its own pictures and is deleted now, or holds nothing that may
    /// show one beside the notes folder `newFolder`, which may lie in it and is read by its own check.
    private func isLeft(for newFolder: URL) -> Bool {
        guard nameInOwnFolder != nil, pictures == .own else { return false }
        do {
            return try notesFolderNow.map { Attachments.namesNothing(in: $0, besides: newFolder) } ?? true
        } catch {
            return false  // not known
        }
    }

    /// Whether it is another notes folder's own, which that folder's store judges: told without its disk, which may be
    /// a server that does not answer. A folder made anew under its path is another one too, until `following` has
    /// found that the first one left the picture to it, or the first one is deleted: no store judges its entries then.
    func isOwn(ofAnotherThan folder: URL) -> Bool {
        guard let notesFolder, nameInOwnFolder != nil else { return false }
        guard notesFolder == folder.resolvingSymlinksInPath().path else { return true }
        guard let notesFolderIdentity, let identity = FolderIdentity(at: folder), identity != notesFolderIdentity
        else { return false }
        do { return try notesFolderNow != nil } catch { return true }  // not known: it waits
    }

    /// Whether it cannot be told where the notes folder it was held back in is.
    private var isNotesFolderUnknown: Bool {
        do {
            _ = try notesFolderNow
            return false
        } catch {
            return true
        }
    }

    /// Where the notes folder it was held back in is now; nil when it was deleted. Throws when that cannot be told.
    private var notesFolderNow: URL? {
        get throws {
            guard let heldBackIn, let notesFolderIdentity else { return heldBackIn }
            return try notesFolderIdentity.place(lastSeenAt: heldBackIn)
        }
    }

    /// Its path inside the notes folder's own folder of pictures, when it lay there and that was no link: by the paths
    /// as they were then. Nil, as for one held back through a link, in an entry an earlier build wrote.
    private var nameInOwnFolder: String? {
        guard let notesFolder else { return nil }
        let own = Attachments.folder(in: URL(filePath: notesFolder, directoryHint: .isDirectory)).pathComponents
        let components = URL(filePath: path).pathComponents
        guard components.starts(with: own, by: { $0.caseInsensitiveCompare($1) == .orderedSame }) else { return nil }
        return components.dropFirst(own.count).joined(separator: "/")
    }

    /// The notes folder it was held back in; for an entry an earlier build wrote, the one its path goes through.
    private var heldBackIn: URL? {
        if let notesFolder { return URL(filePath: notesFolder, directoryHint: .isDirectory) }
        var place = URL(filePath: path).deletingLastPathComponent()
        while place.pathComponents.count > 1 {
            let above = place.deletingLastPathComponent()
            if place.lastPathComponent.caseInsensitiveCompare(Attachments.folderName) == .orderedSame { return above }
            place = above
        }
        return nil
    }
}
