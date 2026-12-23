// SPDX-License-Identifier: PolyForm-Noncommercial-1.0.0
// Copyright (c) 2026 qarge

import Foundation

/// How note titles map to file names.
public enum NoteNaming {
    /// APFS allows 255 UTF-8 bytes per name. Keep room for ".md" and a " 999" collision suffix.
    static let maxBaseNameBytes = 255 - 3 - 4

    /// The note title: the first non-empty line of the body with leading Markdown markers
    /// (headings, list items, checkboxes, quotes) and inline emphasis characters removed.
    public static func title(of body: String) -> String? {
        for rawLine in body.split(whereSeparator: \.isNewline) {
            var line = rawLine.drop(while: \.isWhitespace)
            for marker in ["#", ">", "- [ ] ", "- [x] ", "- [X] ", "- ", "* ", "+ "] {
                while line.hasPrefix(marker) {
                    line = line.dropFirst(marker.count).drop(while: \.isWhitespace)
                }
            }
            let title = line.filter { !"*`~=".contains($0) }.trimmingCharacters(in: .whitespaces)
            if !title.isEmpty { return title }
        }
        return nil
    }

    /// A safe file name (with the `.md` extension) for a note title. Untitled notes are named
    /// `"<untitledPrefix> YYYY-MM-DD HH.mm"` using their creation date.
    public static func fileName(title: String?, created: Date, untitledPrefix: String) -> String {
        var name = (title ?? "").unicodeScalars
            .filter { $0.properties.generalCategory != .control }  // not Cf: ZWJ holds emoji sequences together
            .map { $0 == "/" || $0 == ":" ? "-" : String($0) }
            .joined()
            .trimmingCharacters(in: .whitespaces)
        while name.hasPrefix(".") { name = String(name.dropFirst()).trimmingCharacters(in: .whitespaces) }
        if name.isEmpty { name = "\(untitledPrefix) \(minuteStamp(created))" }
        return truncated(name.precomposedStringWithCanonicalMapping, toBytes: maxBaseNameBytes) + ".md"
    }

    /// `folder/fileName`, or `folder/<name> 2.md`, `<name> 3.md`… if that name belongs to another file.
    /// A name already used by `current` (the same file, compared by identity) counts as available.
    public static func availableURL(for fileName: String, in folder: URL, current: URL? = nil) -> URL {
        let base = (fileName as NSString).deletingPathExtension
        var candidate = folder.appending(path: fileName)
        var suffix = 2
        while FileManager.default.fileExists(atPath: candidate.path), !isEntry(candidate, of: current) {
            candidate = folder.appending(path: "\(base) \(suffix).md")
            suffix += 1
        }
        return candidate
    }

    /// A free name for a conflict copy of `url`: `"<name> (conflict YYYY-MM-DD HH.mm).md"`.
    public static func conflictURL(for url: URL, date: Date) -> URL {
        let suffix = " (conflict \(minuteStamp(date)))"
        let base = truncated(
            url.deletingPathExtension().lastPathComponent, toBytes: maxBaseNameBytes - suffix.utf8.count)
        return availableURL(for: base + suffix + ".md", in: url.deletingLastPathComponent())
    }

    /// The name of `url` once archived on `date`: "Groceries 2026-09-18.md".
    static func archivedFileName(for url: URL, date: Date) -> String {
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.dateFormat = "yyyy-MM-dd"
        let suffix = " " + formatter.string(from: date)
        let base = truncated(
            url.deletingPathExtension().lastPathComponent, toBytes: maxBaseNameBytes - suffix.utf8.count)
        return base + suffix + ".md"
    }

    /// Whether `url` is already the right file for `fileName`, allowing for a collision suffix.
    static func matches(_ url: URL, fileName: String) -> Bool {
        let current = url.deletingPathExtension().lastPathComponent
        let wanted = (fileName as NSString).deletingPathExtension
        if current == wanted { return true }
        guard current.hasPrefix(wanted + " ") else { return false }
        let suffix = current.dropFirst(wanted.count + 1)
        return !suffix.isEmpty && suffix.allSatisfy(\.isASCII) && suffix.allSatisfy(\.isNumber)
    }

    private static func minuteStamp(_ date: Date) -> String {
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.dateFormat = "yyyy-MM-dd HH.mm"
        return formatter.string(from: date)
    }

    static func truncated(_ name: String, toBytes limit: Int) -> String {
        guard name.utf8.count > limit else { return name }
        var result = ""
        for character in name {  // whole characters, so emoji and combining marks are never split
            guard result.utf8.count + character.utf8.count <= limit else { break }
            result.append(character)
        }
        return result.trimmingCharacters(in: .whitespaces)
    }

    /// Whether `candidate` is `current`'s own file under another spelling of its name, such as other letter case. By the
    /// file's identity, and never through a link: a link with the wanted name, to this very note, still takes the name.
    private static func isEntry(_ candidate: URL, of current: URL?) -> Bool {
        guard let current, let own = identity(of: current), let found = identity(of: candidate) else { return false }
        return own.isEqual(found)
    }

    private static func identity(of url: URL) -> (any NSObjectProtocol)? {
        // A file that is gone or cannot be looked at is not the note's: its name counts as taken.
        try? url.resourceValues(forKeys: [.fileResourceIdentifierKey]).fileResourceIdentifier
    }
}
