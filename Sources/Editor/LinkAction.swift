// SPDX-License-Identifier: PolyForm-Noncommercial-1.0.0
// Copyright (c) 2026 qarge

import Foundation

/// What following a ⌘-clicked link does. The owner's rules (audit SEC-1): web and mail links open at once; a file
/// link is only shown in Finder, never opened or run; `leaf:` links and wiki links open a note inside the sheet;
/// anything else asks first, showing the full address.
public enum LinkAction: Equatable, Sendable {
    case open(URL)
    case revealInFinder(URL)
    case openNote(String)
    /// A command of the `leaf:` scheme (`open`, `search`, `new`, `append`), carried out as from another app; the ones
    /// that write a note ask first (audit ED-15).
    case leafCommand(URL, asksFirst: Bool)
    case confirm(URL)
}
