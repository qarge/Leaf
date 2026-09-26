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
    case confirm(URL)
}

public enum LinkPolicy {
    /// Schemes that open without asking, compared without regard to case.
    static let openAtOnce: Set<String> = ["http", "https", "mailto"]

    /// The action for a link's destination as written in the note, or `nil` when it is not something to follow
    /// (no scheme: a relative path, an anchor).
    public static func action(for destination: String) -> LinkAction? {
        let written = destination.trimmingCharacters(in: .whitespacesAndNewlines)
        guard let scheme = scheme(of: written)?.lowercased() else { return nil }
        if scheme == "leaf" {  // leaf://Note%20name or leaf:Note name
            let rest = String(written.dropFirst(scheme.count + 1).drop { $0 == "/" })
            let name = (rest.removingPercentEncoding ?? rest).trimmingCharacters(in: .whitespaces)
            return name.isEmpty ? nil : .openNote(name)
        }
        guard let url = URL(string: written, encodingInvalidCharacters: true) else { return nil }
        if scheme == "file" { return .revealInFinder(URL(filePath: url.path(percentEncoded: false))) }
        return openAtOnce.contains(scheme) ? .open(url) : .confirm(url)
    }

    /// The scheme as written: a letter, then letters, digits, `+`, `-` or `.`, up to the first colon.
    static func scheme(of text: String) -> String? {
        guard let colon = text.firstIndex(of: ":") else { return nil }
        let candidate = text[..<colon]
        guard let first = candidate.first, first.isASCII, first.isLetter,
            candidate.allSatisfy({ $0.isASCII && ($0.isLetter || $0.isNumber || "+-.".contains($0)) })
        else { return nil }
        return String(candidate)
    }
}
