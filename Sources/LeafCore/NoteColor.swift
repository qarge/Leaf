// SPDX-License-Identifier: PolyForm-Noncommercial-1.0.0
// Copyright (c) 2026 qarge

/// A note's colour label, kept as `color: blue` in its frontmatter. The names are the ones Finder's tags use, and
/// stay in English in the file whatever the app's language. A value Leaf does not know is left in the file as it is.
public enum NoteColor: String, CaseIterable, Sendable {
    case red
    case orange
    case yellow
    case green
    case blue
    case purple
    case gray
}
