// SPDX-License-Identifier: PolyForm-Noncommercial-1.0.0
// Copyright (c) 2026 qarge

import Foundation
import MarkdownEngine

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

public enum LinkPolicy {
    /// The action for a link's destination as written in the note, or `nil` when it is not something to follow
    /// (no scheme: a relative path, an anchor).
    public static func action(for destination: String) -> LinkAction? {
        let written = destination.trimmingCharacters(in: .whitespacesAndNewlines)
        guard let scheme = LinkScheme.of(written) else { return nil }
        if scheme == "leaf" {  // leaf://open?title=Plans and the other commands, or leaf://Note%20name
            if let command = leafCommand(written) { return command }
            let rest = String(written.dropFirst(scheme.count + 1).drop { $0 == "/" })
            let name = (rest.removingPercentEncoding ?? rest).trimmingCharacters(in: .whitespaces)
            return name.isEmpty ? nil : .openNote(name)
        }
        guard let url = URL(string: written, encodingInvalidCharacters: true) else { return nil }
        if scheme == "file" { return .revealInFinder(URL(filePath: url.path(percentEncoded: false))) }
        return LinkScheme.safe.contains(scheme) ? .open(url) : .confirm(url)
    }

    /// `leaf://open?…`, `leaf://search…`, `leaf://new…` or `leaf://append?…`, read as `LeafLink` reads them. A bare
    /// `leaf://open` stays the name of a note.
    static func leafCommand(_ written: String) -> LinkAction? {
        guard let parts = URLComponents(string: written), let url = parts.url, parts.path.allSatisfy({ $0 == "/" }),
            let host = parts.host?.lowercased(), ["open", "search", "new", "append"].contains(host),
            parts.query != nil || host == "new" || host == "search"
        else { return nil }
        return .leafCommand(url, asksFirst: host == "new" || host == "append")
    }
}
