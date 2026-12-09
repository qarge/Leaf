// SPDX-License-Identifier: PolyForm-Noncommercial-1.0.0
// Copyright (c) 2026 qarge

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
    /// The colour label, if the note has one Leaf knows.
    public let color: NoteColor?
    /// Delete When Unused: the days without an edit after which it goes, if it deletes itself.
    public let deleteAfter: Int?
    /// The start of the day it goes to the trash, if it deletes itself.
    public let deletes: Date?
    /// The whole body, for searching the gallery.
    public let body: String
    /// Sealed (ADR-0018): its title is the file's name, and nothing of its body shows or is searched.
    public let encrypted: Bool

    public init(
        url: URL, noteID: UUID?, title: String, preview: String, created: Date, modified: Date, pinned: Bool,
        color: NoteColor? = nil, deleteAfter: Int? = nil, deletes: Date? = nil, body: String = "",
        encrypted: Bool = false
    ) {
        self.color = color
        self.deleteAfter = deleteAfter
        self.deletes = deletes
        self.url = url
        self.noteID = noteID
        self.title = title
        self.preview = preview
        self.created = created
        self.modified = modified
        self.pinned = pinned
        self.body = body
        self.encrypted = encrypted
    }

    /// What to show under the title: a window around the match, so it stays visible however the gallery cuts the
    /// line off. Without a query, or when only the title matches, the note's usual preview.
    public func preview(matching query: String) -> String? {
        guard !query.isEmpty else { return preview.isEmpty ? nil : preview }
        return matchingLine(for: query) ?? (preview.isEmpty ? nil : preview)
    }

    /// Where `query` first appears in the text, and a line around it, when the preview does not show the match.
    public func matchingLine(for query: String, limit: Int = 140) -> String? {
        let words = query.split(whereSeparator: \.isWhitespace).map(String.init)
        let body = self.body as NSString
        let found = words.compactMap { word -> NSRange? in
            let range = body.range(of: word, options: Self.matchOptions)
            return range.location == NSNotFound ? nil : range
        }
        guard let first = found.min(by: { $0.location < $1.location }) else { return nil }
        let paragraph = body.paragraphRange(for: first)
        var start = max(paragraph.location, first.location - 40)
        if start > paragraph.location {
            let space = body.rangeOfCharacter(
                from: .whitespacesAndNewlines, range: NSRange(location: start, length: first.location - start))
            if space.location != NSNotFound { start = NSMaxRange(space) }
        }
        let end = min(NSMaxRange(paragraph), start + limit)
        let window = body.rangeOfComposedCharacterSequences(for: NSRange(location: start, length: end - start))
        var line = body.substring(with: window).replacing(/\s+/, with: " ").trimmingCharacters(in: .whitespaces)
        if window.location > paragraph.location { line = "…" + line }
        if NSMaxRange(window) < NSMaxRange(paragraph) { line += "…" }
        return line
    }

    public static let matchOptions: String.CompareOptions = [
        .caseInsensitive, .diacriticInsensitive, .widthInsensitive,
    ]

    /// Whether every word of `query` is in the title or the body, ignoring case and accents.
    public func matches(_ query: String) -> Bool {
        query.split(whereSeparator: \.isWhitespace).allSatisfy { word in
            [title, body].contains { $0.range(of: word, options: Self.matchOptions) != nil }
        }
    }

    /// A summary of a note file's text; dates come from the frontmatter or, failing that, from the file.
    init(url: URL, text: NoteText, fileCreated: Date, fileModified: Date) {
        var text = text
        let encrypted = NoteCipher.isSealed(text.body)
        if encrypted { text.body = "" }  // so search, Spotlight, tags and reminders never read the block
        let title = NoteNaming.title(of: text.body)
        self.init(
            url: url,
            noteID: text["id"].flatMap(UUID.init(uuidString:)),
            title: title ?? url.deletingPathExtension().lastPathComponent,
            preview: Self.preview(of: text.body, skippingTitle: title != nil),
            created: text["created"].flatMap { try? Date.ISO8601FormatStyle().parse($0) } ?? fileCreated,
            modified: fileModified,
            pinned: text["pinned"] == "true",
            color: text["color"].flatMap(NoteColor.init(rawValue:)),
            deleteAfter: SelfDelete.period(of: text), deletes: SelfDelete.date(of: text),
            body: text.body, encrypted: encrypted)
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
