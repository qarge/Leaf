// SPDX-License-Identifier: PolyForm-Noncommercial-1.0.0
// Copyright (c) 2026 qarge

import Foundation

/// What became of the plain originals of sealed pictures (ADR-0020).
public struct PictureRemovalReport: Sendable, Equatable {
    /// Deleted for good.
    public var removed: [URL] = []
    /// Another note or file names them: they stay.
    public var namedElsewhere: [URL] = []
    /// Notes this check does not read may show them, since a folder of pictures is a link: they stay, remembered when
    /// asked, for as long as it is one.
    public var shared: [URL] = []
    /// Could not be checked, or could not be deleted: they stay, remembered when asked, for a later try.
    public var heldBack: [URL] = []
    /// The encrypted notes of older builds that keep them back: their links cannot be read until an unlock.
    public var olderNotes: [URL] = []
    /// The encrypted notes that keep them back since they link a picture that is not there, whose name may show a key:
    /// it is not in their plain list.
    public var partlyListedNotes: [URL] = []
    /// The held-back list could not take them: they stay, and nothing tries them again.
    public var unrecorded: [URL] = []
}
