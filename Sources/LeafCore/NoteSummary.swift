// SPDX-License-Identifier: PolyForm-Noncommercial-1.0.0
// Copyright (c) 2026 qarge

import Foundation

/// What the gallery shows about a note, read from its file.
public struct NoteSummary: Sendable, Equatable, Identifiable {
    /// How a search compares: case, accents and width do not count.
    public static let matchOptions: String.CompareOptions = [
        .caseInsensitive, .diacriticInsensitive, .widthInsensitive,
    ]
    /// The most characters of the usual preview.
    private static let previewLength = 200
    /// The most characters of a line around a match, and how many of them may stand before it.
    private static let matchLineLength = 140
    private static let lengthBeforeMatch = 40

    /// The file: one summary for each.
    public var id: URL { url }
    /// The note's file.
    public let url: URL
    /// The note's own `id`, if its file has one.
    public let noteID: UUID?
    /// What the gallery calls the note.
    public let title: String
    /// The line under the title; empty when there is none to show.
    public let preview: String
    /// When the note was made.
    public let created: Date
    /// When its file last changed.
    public let modified: Date
    /// Kept at the top of the gallery.
    public let isPinned: Bool
    /// The colour label, if the note has one Leaf knows.
    public let color: NoteColor?
    /// Delete When Unused: the days without an edit after which it goes, if it deletes itself.
    public let deleteAfter: Int?
    /// The start of the day it goes to the trash, if it deletes itself.
    public let deletes: Date?
    /// The whole body, for searching the gallery.
    public let body: String
    /// Sealed (ADR-0018): its title is the file's name, and nothing of its body shows or is searched.
    public let isEncrypted: Bool

    /// A summary from its parts.
    public init(
        url: URL, noteID: UUID?, title: String, preview: String, created: Date, modified: Date, isPinned: Bool,
        color: NoteColor? = nil, deleteAfter: Int? = nil, deletes: Date? = nil, body: String = "",
        isEncrypted: Bool = false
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
        self.isPinned = isPinned
        self.body = body
        self.isEncrypted = isEncrypted
    }

    /// A summary of a note file's text; dates come from the frontmatter or, failing that, from the file.
    init(url: URL, text: NoteText, fileCreated: Date, fileModified: Date) {
        var text = text
        let isEncrypted = NoteCipher.isSealed(text.body)
        if isEncrypted { text.body = "" }  // so search, Spotlight, tags and reminders never read the block
        let title = NoteNaming.title(of: text.body, isEncrypted: isEncrypted)
        let name = NoteNaming.plainName(of: url, isEncrypted: isEncrypted)
        let created = text[NoteStore.createdKey].flatMap(DateStamp.date(ofMoment:)) ?? fileCreated
        self.init(
            url: url,
            noteID: text[NoteStore.idKey].flatMap(UUID.init(uuidString:)),
            title: title ?? (name.isEmpty ? DateStamp.minute(created) : name),
            preview: Self.preview(of: text.body, skipsTitle: title != nil),
            created: created,
            modified: fileModified,
            isPinned: text[NoteStore.pinnedKey] == "true",
            color: text[NoteStore.colorKey].flatMap(NoteColor.init(rawValue:)),
            deleteAfter: SelfDelete.period(of: text), deletes: SelfDelete.date(of: text),
            body: text.body, isEncrypted: isEncrypted)
    }

    /// What to show under the title: a window around the match, so it stays visible however the gallery cuts the
    /// line off. Without a query, or when only the title matches, the note's usual preview.
    public func preview(matching query: String) -> String? {
        guard !query.isEmpty else { return preview.isEmpty ? nil : preview }
        return matchingLine(for: query) ?? (preview.isEmpty ? nil : preview)
    }

    /// The first place in the text where any word of `query` stands, in a line around it; nil when none does.
    private func matchingLine(for query: String) -> String? {
        let words = query.split(whereSeparator: \.isWhitespace).map(String.init)
        let body = self.body as NSString
        let found = words.compactMap { word -> NSRange? in
            let range = body.range(of: word, options: Self.matchOptions)
            return range.location == NSNotFound ? nil : range
        }
        guard let first = found.min(by: { $0.location < $1.location }) else { return nil }
        let paragraph = body.paragraphRange(for: first)
        var start = max(paragraph.location, first.location - Self.lengthBeforeMatch)
        if start > paragraph.location {
            let space = body.rangeOfCharacter(
                from: .whitespacesAndNewlines, range: NSRange(location: start, length: first.location - start))
            if space.location != NSNotFound { start = NSMaxRange(space) }
        }
        let end = min(NSMaxRange(paragraph), start + Self.matchLineLength)
        let window = body.rangeOfComposedCharacterSequences(for: NSRange(location: start, length: end - start))
        var line = body.substring(with: window).replacing(/\s+/, with: " ").trimmingCharacters(in: .whitespaces)
        if window.location > paragraph.location { line = "…" + line }
        if NSMaxRange(window) < NSMaxRange(paragraph) { line += "…" }
        return line
    }

    /// Whether every word of `query` is in the title or the body, ignoring case and accents.
    public func matches(_ query: String) -> Bool {
        query.split(whereSeparator: \.isWhitespace).allSatisfy { word in
            [title, body].contains { $0.range(of: word, options: Self.matchOptions) != nil }
        }
    }

    /// The text after the title line, with block and emphasis markers removed and lines joined, up to
    /// `previewLength`.
    static func preview(of body: String, skipsTitle: Bool) -> String {
        var lines = body.split(whereSeparator: \.isNewline).map { $0.trimmingCharacters(in: .whitespaces) }
        if skipsTitle, let first = lines.firstIndex(where: { !NoteNaming.plainTitle($0, isEncrypted: false).isEmpty }) {
            lines.removeSubrange(...first)
        }
        var words: [String] = []
        var length = 0
        for line in lines where !line.isEmpty && !line.hasPrefix("```") && !line.hasPrefix("---") {
            let plain = NoteNaming.plainTitle(line, isEncrypted: false)
            guard !plain.isEmpty else { continue }
            words.append(plain)
            length += plain.count + 1
            if length >= previewLength { break }
        }
        let joined = words.joined(separator: " ")
        return joined.count > previewLength ? String(joined.prefix(previewLength - 1)) + "…" : joined
    }
}
