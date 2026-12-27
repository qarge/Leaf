// SPDX-License-Identifier: PolyForm-Noncommercial-1.0.0
// Copyright (c) 2026 qarge

import Foundation
import MarkdownEngine

/// What a ⌘-click on a link may do, decided by its scheme: web and mail links open, a file is shown in Finder and never
/// opened, a `leaf:` link opens a note or a search. Anything else asks first, and so does the `leaf:` command that
/// writes a note (`new`).
public enum LinkPolicy {
    /// The action for a link's destination, a Markdown link's without its escapes (`LinkScheme.unescaped`), which could
    /// hide its scheme; or `nil` when it is not something to follow (no scheme: a relative path, an anchor).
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

    /// `leaf://open?…`, `leaf://search…` or `leaf://new…`, read as `LeafLink` reads them. A bare `leaf://open` stays
    /// the name of a note. `append` was removed on 2026-10-06: an old link with it is still a command, which Leaf
    /// cannot read, and no note's name.
    static func leafCommand(_ written: String) -> LinkAction? {
        guard let parts = URLComponents(string: written), let url = parts.url, parts.path.allSatisfy({ $0 == "/" }),
            let host = parts.host?.lowercased(), ["open", "search", "new", "append"].contains(host),
            parts.query != nil || host == "new" || host == "search"
        else { return nil }
        return .leafCommand(url, asksFirst: host == "new" || host == "append")
    }
}
