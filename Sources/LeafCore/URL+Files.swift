// SPDX-License-Identifier: PolyForm-Noncommercial-1.0.0
// Copyright (c) 2026 qarge

import Foundation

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

    fileprivate var resolvedPath: String { resolvingSymlinksInPath().standardizedFileURL.path }
}

extension Sequence<URL> {
    /// Whether one of them names `file` (`isSameFile`). Resolves its path once, for a burst of thousands of changes.
    public func containsFile(_ file: URL) -> Bool {
        let path = file.resolvedPath
        return contains { $0.resolvedPath == path }
    }
}
