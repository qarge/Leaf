// SPDX-License-Identifier: PolyForm-Noncommercial-1.0.0
// Copyright (c) 2026 qarge

import Foundation

/// What became of the plain originals of sealed pictures (whole-note encryption design, 2026-12-06).
public struct PictureRemoval: Sendable, Equatable {
    /// Deleted for good.
    public var removed: [URL] = []
    /// Another note or file names them: they stay.
    public var namedElsewhere: [URL] = []
    /// Notes this check does not read may show them, since a folder of pictures is a link: they stay, remembered when
    /// asked, for as long as it is one.
    public var shared: [URL] = []
    /// Could not be checked, or could not be deleted: they stay, remembered when asked, for a later try.
    public var heldBack: [URL] = []
    /// The version 1 and 2 notes that keep them back: their links cannot be read.
    public var olderNotes: [URL] = []
    /// The held-back list could not take them: they stay, and nothing tries them again (final review, residual 1).
    public var unrecorded: [URL] = []
}
