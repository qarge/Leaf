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
            notesFolder: notesFolder?.resolvingSymlinksInPath().path)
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

    /// Whether the notes of the folder it was held back in may still show it from another one's folder of pictures: its
    /// own is a link, or cannot be looked at. Only its own check may tell, and it never does while that is so (review
    /// of 52b7cd4).
    var isPossiblyShared: Bool {
        guard let heldBackIn, !liesInOwnFolder, Attachments.mayBeShared(in: heldBackIn) else { return false }
        let attachments = Attachments.folder(in: heldBackIn)
        let file = URL(filePath: path)
        // A link that leads elsewhere now, where no picture has this name, shows it no more.
        return !FileManager.default.fileExists(atPath: attachments.path) || file.isInside(attachments)
            || FileManager.default.fileExists(atPath: attachments.appending(path: file.lastPathComponent).path)
    }

    /// Whether it lay in the notes folder's own folder of pictures, no link: by the paths as they were then, since the
    /// notes folder may be renamed or moved, and its pictures go along. Unknown, so false, for an entry an earlier
    /// build wrote.
    private var liesInOwnFolder: Bool {
        guard let notesFolder else { return false }
        let own = Attachments.folder(in: URL(filePath: notesFolder, directoryHint: .isDirectory)).pathComponents
        return URL(filePath: path).pathComponents.starts(with: own) {
            $0.caseInsensitiveCompare($1) == .orderedSame
        }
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
