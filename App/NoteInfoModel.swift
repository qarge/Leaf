// SPDX-License-Identifier: PolyForm-Noncommercial-1.0.0
// Copyright (c) 2026 qarge

import MarkdownEngine
import SwiftUI

/// What the sheet knows about the open note's shape: its headings and how long it is.
@Observable
final class NoteInfoModel {
    var stats = TextStats("")
    var headings: [Heading] = []
    var isOutlineOpen = false
    /// Counts jumps to a heading, so the outline button can bounce.
    var jumps = 0

    @ObservationIgnored var onJump: (Heading) -> Void = { _ in }
}
