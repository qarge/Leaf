// SPDX-License-Identifier: PolyForm-Noncommercial-1.0.0
// Copyright (c) 2026 qarge

import Foundation

/// A `leaf:` address opened from another app, a web page or a script. Any of them can open one, so none of these
/// commands deletes or overwrites anything: they open, search, start a note or add to the Inbox.
///
/// - `leaf://open?title=Plans`, `leaf://open?id=<UUID>`
/// - `leaf://new`, `leaf://new?text=Hello`
/// - `leaf://append?text=Call%20back` (to the Inbox)
/// - `leaf://search?q=%23work`
/// - `leaf://Plans`, the older form a note's own links use, opens the note titled Plans.
public enum LeafLink: Equatable, Sendable {
    case openNote(title: String)
    case openNoteID(UUID)
    case newNote(text: String)
    case appendToInbox(text: String)
    case search(String)

    public init?(_ url: URL) {
        guard url.scheme?.lowercased() == "leaf",
            let parts = URLComponents(url: url, resolvingAgainstBaseURL: false)
        else { return nil }
        func value(_ name: String) -> String? {
            parts.queryItems?.first { $0.name.lowercased() == name }?.value
        }
        let path = parts.path.drop { $0 == "/" }
        switch path.isEmpty ? parts.host?.lowercased() : nil {
        case "open":
            if let id = value("id").flatMap(UUID.init(uuidString:)) {
                self = .openNoteID(id)
            } else if let title = value("title")?.trimmingCharacters(in: .whitespaces), !title.isEmpty {
                self = .openNote(title: title)
            } else {
                return nil
            }
        case "new":
            self = .newNote(text: value("text") ?? "")
        case "append":
            guard let text = value("text"), !text.allSatisfy(\.isWhitespace) else { return nil }
            self = .appendToInbox(text: text)
        case "search":
            self = .search(value("q") ?? "")
        default:  // leaf://Note%20name or leaf:Note name
            let written = url.absoluteString.dropFirst("leaf:".count).drop { $0 == "/" }
            let name = (written.removingPercentEncoding ?? String(written)).trimmingCharacters(in: .whitespaces)
            guard !name.isEmpty else { return nil }
            self = .openNote(title: name)
        }
    }
}
