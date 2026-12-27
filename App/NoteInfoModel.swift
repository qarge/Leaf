// SPDX-License-Identifier: PolyForm-Noncommercial-1.0.0
// Copyright (c) 2026 qarge

import MarkdownEngine
import SwiftUI

/// What the sheet knows about the open note's shape: its headings and how long it is.
@Observable
final class NoteInfoModel {
    /// The note's words and characters, counted a moment after typing stops.
    var stats = TextStats("")
    /// The note's headings, from the top.
    var headings: [Heading] = []
    /// The outline shows.
    var isOutlineOpen = false
    /// The room the outline has under the strip, in points.
    var outlineRoom = CGFloat.infinity
    /// Counts jumps to a heading, so the outline button can bounce.
    var jumps = 0

    /// Takes the caret to a heading.
    @ObservationIgnored var onJump: (Heading) -> Void = { _ in }
}
