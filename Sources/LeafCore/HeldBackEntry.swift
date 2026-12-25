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
    var notesFolderFile: File?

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
            notesFolderFile: notesFolder.flatMap(File.init(at:)))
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
    /// what that folder's `attachments` is now, not by where the picture lay then (review of b0afbc7). By its name, as
    /// a note links it: the folder it lies in may be renamed since, and another program may have saved it again.
    func mayBeShown(at picture: URL) -> Bool {
        let name = URL(filePath: path).lastPathComponent
        guard picture.lastPathComponent.caseInsensitiveCompare(name) == .orderedSame else { return false }
        return switch pictures {
        case .own: false
        case .shared(let folder): URL(filePath: Self.path(of: picture)).isInside(folder)
        case .gone: isFile(at: picture.path)
        case .unknown: true
        }
    }

    /// Whether the notes of the folder it was held back in may show a picture of another notes folder. Only its own
    /// check may tell, and it never does while that is so (review of 52b7cd4): the entry stays listed.
    var isPossiblyShared: Bool { pictures != .own }

    /// Where the notes folder it was held back in has its pictures now.
    private enum Pictures: Equatable {
        /// In its own `attachments`, which no other notes folder's check looks at.
        case own
        /// In the folder its `attachments` leads to.
        case shared(URL)
        /// It is not there now, and had them in its own `attachments`: they went along, or lie behind a link since, so
        /// only the file itself tells.
        case gone
        /// It is not there now, or what its `attachments` leads to is not, or it cannot be looked at.
        case unknown
    }

    private var pictures: Pictures {
        guard let heldBackIn else { return .own }
        let attachments = Attachments.folder(in: heldBackIn)
        guard Attachments.mayBeShared(in: heldBackIn) else {
            // Another folder may have its name since: its own one is elsewhere then, unless its picture lies here.
            if notesFolderFile == nil || notesFolderFile == File(at: heldBackIn) { return .own }
            guard nameInOwnFolder != nil else { return .unknown }
            return isFile(at: path) ? .own : .gone
        }
        if FileManager.default.fileExists(atPath: attachments.path) {
            return .shared(URL(filePath: Self.path(of: attachments.resolvingSymlinksInPath())))
        }
        // A link that leads nowhere now is no folder that is gone; what cannot be read as a link is none.
        let isLink = (try? FileManager.default.destinationOfSymbolicLink(atPath: attachments.path)) != nil
        return nameInOwnFolder != nil && !isLink ? .gone : .unknown
    }

    /// The entry as `folder` has it now, when that is the notes folder it was held back in, renamed or moved since, or
    /// with its pictures moved into its own `attachments`. Any other notes folder's stays as it is, a hard link to its
    /// file or not (review of b0afbc7).
    func following(_ folder: URL) -> HeldBackEntry {
        guard let notesFolderFile, notesFolderFile == File(at: folder) else { return self }
        var entry = self
        let folder = folder.resolvingSymlinksInPath()
        entry.notesFolder = folder.path
        let attachments = Attachments.folder(in: folder)
        if let nameInOwnFolder {
            if entry.notesFolder != notesFolder { entry.path = attachments.appending(path: nameInOwnFolder).path }
        } else if !FileManager.default.fileExists(atPath: path) {
            let place = attachments.appending(path: URL(filePath: path).lastPathComponent).path
            if isFile(at: place) { entry.path = place }
        }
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
    /// Which folder a notes folder is, whatever its name: its number on its disk and its creation date.
    struct File: Codable, Hashable {
        private let inode: UInt64
        private let created: Double

        /// The folder at `url`, links followed; nil when it is not there, or cannot be looked at.
        init?(at url: URL) {
            // One that cannot be looked at is not known.
            guard let now = try? HeldBackEntry.current(at: url.resolvingSymlinksInPath().path) else { return nil }
            (inode, created) = (now.inode, now.created)
        }
    }
}
