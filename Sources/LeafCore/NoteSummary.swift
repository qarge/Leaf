// SPDX-License-Identifier: PolyForm-Noncommercial-1.0.0
// Copyright (c) 2026 <OWNER>

import Foundation

/// What the gallery shows about a note, read from its file.
public struct NoteSummary: Sendable, Equatable, Identifiable {
    public var id: URL { url }
    public let url: URL
    /// The note's own `id`, if its file has one.
    public let noteID: UUID?
    public let title: String
    public let preview: String
    public let created: Date
    public let modified: Date
    public let pinned: Bool
    /// The whole body, for searching the gallery.
    public let body: String

    public init(
        url: URL, noteID: UUID?, title: String, preview: String, created: Date, modified: Date, pinned: Bool,
        body: String = ""
    ) {
        self.url = url
        self.noteID = noteID
        self.title = title
        self.preview = preview
        self.created = created
        self.modified = modified
        self.pinned = pinned
        self.body = body
    }

    /// Whether every word of `query` is in the title or the body, ignoring case and accents.
    public func matches(_ query: String) -> Bool {
        query.split(whereSeparator: \.isWhitespace).allSatisfy { word in
            [title, body].contains { $0.range(of: word, options: [.caseInsensitive, .diacriticInsensitive]) != nil }
        }
    }

    /// A summary of a note file's text; dates come from the frontmatter or, failing that, from the file.
    init(url: URL, text: NoteText, fileCreated: Date, fileModified: Date) {
        let title = NoteNaming.title(of: text.body)
        self.init(
            url: url,
            noteID: text["id"].flatMap(UUID.init(uuidString:)),
            title: title ?? url.deletingPathExtension().lastPathComponent,
            preview: Self.preview(of: text.body, skippingTitle: title != nil),
            created: text["created"].flatMap { try? Date.ISO8601FormatStyle().parse($0) } ?? fileCreated,
            modified: fileModified,
            pinned: text["pinned"] == "true",
            body: text.body)
    }

    /// The text after the title line, with block and emphasis markers removed and lines joined, up to `limit`.
    static func preview(of body: String, skippingTitle: Bool, limit: Int = 200) -> String {
        var lines = body.split(whereSeparator: \.isNewline).map { $0.trimmingCharacters(in: .whitespaces) }
        if skippingTitle, let first = lines.firstIndex(where: { !$0.isEmpty }) { lines.removeSubrange(...first) }
        var words: [String] = []
        var length = 0
        for line in lines where !line.isEmpty && !line.hasPrefix("```") && !line.hasPrefix("---") {
            var text = line[...]
            for marker in ["#", ">", "- [ ] ", "- [x] ", "- [X] ", "- ", "* ", "+ "] {
                while text.hasPrefix(marker) { text = text.dropFirst(marker.count).drop(while: \.isWhitespace) }
            }
            let cleaned = text.filter { !"*`~=".contains($0) }
            guard !cleaned.isEmpty else { continue }
            words.append(cleaned)
            length += cleaned.count + 1
            if length >= limit { break }
        }
        let joined = words.joined(separator: " ")
        return joined.count > limit ? String(joined.prefix(limit - 1)) + "…" : joined
    }
}

public enum NoteSortOrder: String, CaseIterable, Sendable {
    case modified
    case created
    case title

    /// Pinned notes first, then newest first for dates or A–Z (numbers in natural order) for titles.
    public func sorted(_ notes: [NoteSummary]) -> [NoteSummary] {
        notes.sorted { a, b in
            if a.pinned != b.pinned { return a.pinned }
            switch self {
            case .modified where a.modified != b.modified: return a.modified > b.modified
            case .created where a.created != b.created: return a.created > b.created
            default:
                let order = a.title.localizedStandardCompare(b.title)
                return order == .orderedSame ? a.url.path < b.url.path : order == .orderedAscending
            }
        }
    }
}
