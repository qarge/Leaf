// SPDX-License-Identifier: PolyForm-Noncommercial-1.0.0
// Copyright (c) 2026 qarge

import Foundation

/// An original on the held-back list, which every notes folder served by one recovery folder shares: where it is, and
/// which file it is, so a file that later takes its name is never taken for it (whole-note encryption design,
/// 2026-12-06).
struct HeldBackEntry: Codable, Hashable {
    /// Absolute and standardized.
    var path: String
    /// The file's number on its disk.
    var inode: UInt64
    /// The file's creation date, in seconds since 1970.
    var created: Double

    /// The file at `path` as it is now, a link itself and never its target; nil when nothing is there.
    static func current(at path: String) throws -> HeldBackEntry? {
        var status = stat()
        guard lstat(path, &status) == 0 else {
            if errno == ENOENT { return nil }
            throw POSIXError(POSIXErrorCode(rawValue: errno) ?? .EIO)
        }
        let born = status.st_birthtimespec
        return HeldBackEntry(
            path: path, inode: status.st_ino, created: Double(born.tv_sec) + Double(born.tv_nsec) / 1_000_000_000)
    }

    /// Whether the file at `path` is still this one: false when it is gone, another, or cannot be looked at.
    func isFile(at path: String) -> Bool {
        guard let now = try? Self.current(at: path) else { return false }  // not known: it stays
        return now.inode == inode && now.created == created
    }
}
