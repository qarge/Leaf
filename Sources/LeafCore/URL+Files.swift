// SPDX-License-Identifier: PolyForm-Noncommercial-1.0.0
// Copyright (c) 2026 qarge

import Foundation

// MARK: One file or folder

extension URL {
    /// Whether both name one file or one folder, however their paths are spelled: through a link, as `/var` for
    /// `/private/var`, or in other letter case where the disk makes no difference (a path that exists is resolved to
    /// the disk's own spelling). False without `other`.
    ///
    /// Never by the file's identity: two notes hard-linked to each other share it, as a tool that replaces copies with
    /// links leaves them, and what is done to one of them must not reach the other.
    public func isSameFile(as other: URL?) -> Bool { resolvedPath == other?.resolvedPath }

    /// Whether this is `folder` or lies inside it: whole path components, links followed.
    public func isInside(_ folder: URL) -> Bool {
        let own = standardizedFileURL.resolvingSymlinksInPath().pathComponents
        let parent = folder.standardizedFileURL.resolvingSymlinksInPath().pathComponents
        return own.count >= parent.count && Array(own.prefix(parent.count)) == parent
    }

    /// The items directly in this folder, hidden ones left out unless `options` is empty: none when there is no such
    /// folder. Throws when it is there and cannot be listed, so nothing takes it for an empty one.
    ///
    /// Listed through its resolved path: a folder that is itself a link (a notes folder chosen through one) lists
    /// nothing otherwise. Listings name resolved paths anyway (`/private/var` for `/var`).
    func items(
        prefetching keys: [URLResourceKey] = [],
        options: FileManager.DirectoryEnumerationOptions = .skipsHiddenFiles
    ) throws -> [URL] {
        do {
            return try FileManager.default.contentsOfDirectory(
                at: resolvingSymlinksInPath(), includingPropertiesForKeys: keys, options: options)
        } catch CocoaError.fileReadNoSuchFile {
            return []
        }
    }

    /// The whole path, links followed; for this file's comparisons alone.
    fileprivate var resolvedPath: String { resolvingSymlinksInPath().standardizedFileURL.path }
}

// MARK: Several files

extension Sequence<URL> {
    /// Whether one of them names `file` (`isSameFile`). Resolves its path once, for a burst of thousands of changes.
    public func containsFile(_ file: URL) -> Bool {
        let path = file.resolvedPath
        // The names first: to resolve the path of each of those changes takes too long.
        let names = [file.lastPathComponent, (path as NSString).lastPathComponent]
        return contains { change in
            names.contains { $0.caseInsensitiveCompare(change.lastPathComponent) == .orderedSame }
                && change.resolvedPath == path
        }
    }

    /// Whether these changes may be about `file`: one names it, or it is gone from its place. A folder renamed around
    /// it is reported by the folder's name alone, and a path through a link no longer leads to a file that was moved.
    public func mayConcern(_ file: URL) -> Bool {
        containsFile(file) || !FileManager.default.fileExists(atPath: file.path)
    }
}
