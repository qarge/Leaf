// SPDX-License-Identifier: PolyForm-Noncommercial-1.0.0
// Copyright (c) 2026 qarge

import Foundation

extension URL {
    /// Whether both name one file or one folder, however their paths are spelled: through a link, as `/var` for
    /// `/private/var`, or in other letter case where the disk makes no difference. False without `other`.
    ///
    /// The paths come first: a save puts a new file in the note's place, and one put there between the two reads of the
    /// identity would make a note another file than itself.
    public func isSameFile(as other: URL?) -> Bool {
        guard let other else { return false }
        if resolvedPath == other.resolvedPath { return true }
        guard let identity = fileIdentity, let otherIdentity = other.fileIdentity else { return false }
        return identity.isEqual(otherIdentity)
    }

    /// Whether this is `folder` or lies inside it: whole path components, links followed.
    public func isInside(_ folder: URL) -> Bool {
        let own = standardizedFileURL.resolvingSymlinksInPath().pathComponents
        let parent = folder.standardizedFileURL.resolvingSymlinksInPath().pathComponents
        return own.count >= parent.count && Array(own.prefix(parent.count)) == parent
    }

    private var resolvedPath: String { resolvingSymlinksInPath().standardizedFileURL.path }

    /// The file's identity on its disk, asked of the disk each time: a `URL` keeps the values it was once asked for,
    /// and a note's file is another one after every save.
    private var fileIdentity: (any NSCopying & NSSecureCoding & NSObjectProtocol)? {
        var url = resolvingSymlinksInPath()
        url.removeAllCachedResourceValues()
        // A file that is gone has no identity: the paths alone decide then.
        return try? url.resourceValues(forKeys: [.fileResourceIdentifierKey]).fileResourceIdentifier
    }
}
