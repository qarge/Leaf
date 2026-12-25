// SPDX-License-Identifier: PolyForm-Noncommercial-1.0.0
// Copyright (c) 2026 qarge

import Foundation

/// An original on the held-back list, which every notes folder served by one recovery folder shares: where it is, and
/// which file it is, so a file that later takes its name is never taken for it (whole-note encryption design,
/// 2026-12-06).
struct HeldBackEntry: Codable, Hashable {
    /// Absolute, its links followed; one an earlier build wrote is standardized only.
    var path: String
    /// The file's number on its disk.
    var inode: UInt64
    /// The file's creation date, in seconds since 1970.
    var created: Double
    /// The notes folder it was held back in, as a path with its links followed; nil in an entry an earlier build wrote.
    var notesFolder: String?
    /// Which folder that is, so it is known again when it is renamed or moved; nil as above.
    var notesFolderIdentity: FolderIdentity?

    /// The file at `path` as it is now, a link itself and never its target; nil when nothing is there.
    static func current(at path: String, heldBackIn notesFolder: URL? = nil) throws -> HeldBackEntry? {
        var status = stat()
        guard lstat(path, &status) == 0 else {
            if errno == ENOENT { return nil }
            throw POSIXError(POSIXErrorCode(rawValue: errno) ?? .EIO)
        }
        let born = status.st_birthtimespec
        return HeldBackEntry(
            path: path, inode: status.st_ino, created: Double(born.tv_sec) + Double(born.tv_nsec) / 1_000_000_000,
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

    /// Whether the file at `path` is still this one: false when it is gone, another, or cannot be looked at.
    func isFile(at path: String) -> Bool {
        guard let now = try? Self.current(at: path) else { return false }  // not known: it stays
        return isSameFile(as: now)
    }

    /// Whether the notes of the folder it was held back in may show `picture`, which lies in another notes folder: by
    /// where that folder and its `attachments` are now, not by where the picture lay then (review of b0afbc7). By its
    /// name, since another program may have saved it again, or by the file, since it may be renamed (review of
    /// a8b90ff).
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
    /// check may tell, and it never does while that is so (review of 52b7cd4): the entry stays listed.
    var isPossiblyShared: Bool { pictures != .own }

    /// Where the notes folder it was held back in has its pictures now.
    private enum Pictures: Equatable {
        /// In its own `attachments`, or nowhere, deleted with the notes or moved out of the folder with them: no other
        /// notes folder's picture is shown there.
        case own
        /// In the folder its `attachments` leads to.
        case shared(URL)
        /// Not known: the notes folder, or what its `attachments` leads to, is on a disk not there now or cannot be
        /// looked at. Or its notes showed pictures through a link, and it is deleted or has no `attachments` now: the
        /// link may have moved on with them (review of a8b90ff).
        case unknown
    }

    private var pictures: Pictures {
        guard let heldBackIn else { return .own }
        var folder: URL? = heldBackIn
        if let notesFolderIdentity {
            do { folder = try notesFolderIdentity.place(lastSeenAt: heldBackIn) } catch { return .unknown }
        }
        let hadItsOwn = nameInOwnFolder != nil
        guard let folder else { return hadItsOwn ? .own : .unknown }
        let attachments = Attachments.folder(in: folder)
        let isThere = FileManager.default.fileExists(atPath: attachments.path)
        guard Attachments.mayBeShared(in: folder) else { return hadItsOwn || isThere ? .own : .unknown }
        return isThere ? .shared(URL(filePath: Self.path(of: attachments.resolvingSymlinksInPath()))) : .unknown
    }

    /// The entry as the notes folder `folder` has it: with where it is now when it is the one the entry names, renamed
    /// or moved since, and as its own when the picture was moved into its `attachments` from the one the entry names,
    /// which has it no more (review of a8b90ff). A hard link to a picture still in its place is no such picture (review
    /// of b0afbc7).
    func following(_ folder: URL) -> HeldBackEntry {
        guard let identity = FolderIdentity(at: folder) else { return self }
        let folder = folder.resolvingSymlinksInPath()
        let attachments = Attachments.folder(in: folder)
        var entry = self
        if identity == notesFolderIdentity, folder.path != notesFolder {
            entry.notesFolder = folder.path
            if let nameInOwnFolder { entry.path = attachments.appending(path: nameInOwnFolder).path }
        }
        guard identity == notesFolderIdentity || (nameInOwnFolder != nil && pictures == .own),
            !FileManager.default.fileExists(atPath: entry.path), !Attachments.mayBeShared(in: folder)
        else { return entry }
        let name = nameInOwnFolder ?? URL(filePath: path).lastPathComponent
        let place = attachments.appending(path: name).path
        guard isFile(at: place) else { return entry }
        (entry.path, entry.notesFolder, entry.notesFolderIdentity) = (place, folder.path, identity)
        return entry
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

extension HeldBackEntry {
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
            var onDisk = url
            while !FileManager.default.fileExists(atPath: onDisk.path), onDisk.pathComponents.count > 1 {
                onDisk.deleteLastPathComponent()
            }
            var disk = statfs()
            guard let known = self.disk, Self.disk(of: onDisk) == known, statfs(onDisk.path, &disk) == 0 else {
                throw CocoaError(.fileReadUnknown)
            }
            var path = [CChar](repeating: 0, count: Int(MAXPATHLEN))
            guard fsgetpath(&path, path.count, &disk.f_fsid, inode) > 0 else {
                if errno == ENOENT { return nil }
                throw POSIXError(POSIXErrorCode(rawValue: errno) ?? .EIO)
            }
            let place = URL(
                filePath: String(decoding: path.prefix { $0 != 0 }.map(UInt8.init(bitPattern:)), as: UTF8.self),
                directoryHint: .isDirectory)
            return Self(at: place) == self ? place : nil
        }

        private static func disk(of url: URL) -> String? {
            // Not known, as one with no identifier: nothing is concluded from it.
            try? url.resourceValues(forKeys: [.volumeUUIDStringKey]).volumeUUIDString
        }
    }
}
