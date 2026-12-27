// SPDX-License-Identifier: PolyForm-Noncommercial-1.0.0
// Copyright (c) 2026 qarge

import Foundation

/// How note titles map to file names.
public enum NoteNaming {
    /// The longest name a disk allows, in bytes of UTF-8.
    static let longestName = 255
    /// The longest name without its extension, in bytes: room is kept for ".md" and a " 999" collision suffix.
    private static let maxBaseNameBytes = longestName - 3 - 4

    /// The note title: the body's first line that says something, in plain words. A sealed picture alone says nothing.
    /// In an encrypted note, locked or not, no title shows a picture's key (`SealedPicture.beforeAnyKey`), and none is
    /// taken from below a line that only a picture or its key kept from being it: that may be what was encrypted.
    public static func title(of body: String, isEncrypted: Bool) -> String? {
        for line in body.split(whereSeparator: \.isNewline) {
            let title = plainTitle(line, isEncrypted: isEncrypted)
            if !title.isEmpty { return title }
            if isEncrypted, !withoutMarkers(String(line)).isEmpty { return nil }
        }
        return nil
    }

    /// The title as builds before 2026-12-26 made it, without any of these characters: links to the note completed then
    /// still say it so. Empty for one of nothing else, such as `=`: those builds took the note's next line.
    public static func titleInOlderLinks(_ title: String) -> String {
        title.filter { !"*`~=".contains($0) }.trimmingCharacters(in: .whitespaces)
    }

    /// A line of Markdown in plain words (`withoutMarkers`). A link to a sealed picture is its words alone, and a line
    /// of an encrypted note ends before anything that may be a key.
    static func plainTitle(_ line: some StringProtocol, isEncrypted: Bool) -> String {
        let plain = withoutMarkers(SealedPicture.withoutWholeLinks(String(line)))
        return isEncrypted ? SealedPicture.beforeAnyKey(plain).trimmingCharacters(in: .whitespaces) : plain
    }

    /// `line` without the Markdown markers it begins with (headings, list items, checkboxes, quotes) and those of
    /// inline emphasis. A lone `=` or `~`, and what stands between two spaces, is text.
    private static func withoutMarkers(_ line: String) -> String {
        // A BOM no one sees: builds before 2026-12-27 left a file's own inside the text.
        var text = line.drop { $0.isWhitespace || $0 == "\u{FEFF}" }
        for marker in ["#", ">", "- [ ] ", "- [x] ", "- [X] ", "- ", "* ", "+ "] {
            while text.hasPrefix(marker) { text = text.dropFirst(marker.count).drop(while: \.isWhitespace) }
        }
        let line = String(text)
        return line.replacing(/[*`]+|~{2,}|={2,}/) { marker in
            let before = line[..<marker.range.lowerBound].last
            let after = line[marker.range.upperBound...].first
            return before?.isWhitespace == true && after?.isWhitespace == true ? marker.output : ""
        }.trimmingCharacters(in: .whitespaces)
    }

    /// The name of `url` without its extension, for a person to read or a new name to begin with: without the key of a
    /// sealed picture, which earlier builds left in the name of an encrypted note that begins with one. Empty when
    /// nothing else is in it.
    public static func plainName(of url: URL, isEncrypted: Bool) -> String {
        let name = SealedPicture.withoutWholeLinks(url.deletingPathExtension().lastPathComponent)
        return (isEncrypted ? SealedPicture.beforeAnyKey(name) : name).trimmingCharacters(in: .whitespaces)
    }

    /// Whether the name of `url`, an encrypted note's file, holds what may be part of a picture's key.
    static func showsKey(_ url: URL) -> Bool {
        let name = url.deletingPathExtension().lastPathComponent
        return plainName(of: url, isEncrypted: true) != name.trimmingCharacters(in: .whitespaces)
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
        if name.isEmpty { name = "\(untitledPrefix) \(DateStamp.minute(created))" }
        return truncated(name.precomposedStringWithCanonicalMapping, toBytes: maxBaseNameBytes) + ".md"
    }

    /// `folder/fileName`, or `folder/<name> 2.md`, `<name> 3.md`… (each with the name's own extension) if that name
    /// belongs to another file. A name already used by `current` (the same file, by its path) counts as available.
    public static func availableURL(for fileName: String, in folder: URL, current: URL? = nil) -> URL {
        var number = 1
        while true {
            let candidate = folder.appending(path: numbered(fileName, number))
            if !FileManager.default.fileExists(atPath: candidate.path) || isEntry(candidate, of: current) {
                return candidate
            }
            number += 1
        }
    }

    /// The names a free one is looked for among, by `number` from 1: `Plans.md`, `Plans 2.md`, `Plans 3.md`… A folder's
    /// name has no extension: whatever follows its last dot stays where it is.
    static func numbered(_ name: String, _ number: Int, isFolder: Bool = false) -> String {
        guard number > 1 else { return name }
        let fileExtension = isFolder ? "" : (name as NSString).pathExtension
        guard !fileExtension.isEmpty else { return "\(name) \(number)" }
        return "\((name as NSString).deletingPathExtension) \(number).\(fileExtension)"
    }

    /// Takes `fileName` in `folder`, or the first free name after it, with an empty file at once. The claim is atomic
    /// (`O_EXCL`): another call, or another app, can never be handed the same name, and nothing is ever written over.
    /// - Returns: the file, and its name as it was asked for: a URL spells an accented letter as two characters.
    static func claim(_ fileName: String, in folder: URL) throws -> (url: URL, name: String) {
        var number = 1
        while true {
            let name = numbered(fileName, number)
            let url = folder.appending(path: name)
            let descriptor = open(url.path, O_WRONLY | O_CREAT | O_EXCL, NoteStore.newFileMode)
            if descriptor >= 0 {
                close(descriptor)
                return (url, name)
            }
            guard errno == EEXIST else { throw POSIXError(POSIXErrorCode(rawValue: errno) ?? .EIO) }
            number += 1
        }
    }

    /// A free name for a conflict copy of `url`: `"<name> (conflict YYYY-MM-DD HH.mm).md"`.
    static func conflictURL(for url: URL, date: Date, isEncrypted: Bool) -> URL {
        let suffix = " (conflict \(DateStamp.minute(date)))"
        let name =
            (truncated(plainName(of: url, isEncrypted: isEncrypted), toBytes: maxBaseNameBytes - suffix.utf8.count)
            + suffix)
            .trimmingCharacters(in: .whitespaces)
        return availableURL(for: name + ".md", in: url.deletingLastPathComponent())
    }

    /// The name of `url` once archived on `date`: "Groceries 2026-09-18.md".
    static func archivedFileName(for url: URL, date: Date, isEncrypted: Bool) -> String {
        let suffix = " " + DateStamp.day(date)
        return
            (truncated(plainName(of: url, isEncrypted: isEncrypted), toBytes: maxBaseNameBytes - suffix.utf8.count)
            + suffix)
            .trimmingCharacters(in: .whitespaces) + ".md"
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

    /// `name` cut to at most `limit` bytes of UTF-8, for a disk's longest name.
    static func truncated(_ name: String, toBytes limit: Int) -> String {
        guard name.utf8.count > limit else { return name }
        var result = ""
        for character in name {  // whole characters, so emoji and combining marks are never split
            guard result.utf8.count + character.utf8.count <= limit else { break }
            result.append(character)
        }
        return result.trimmingCharacters(in: .whitespaces)
    }

    /// Whether `candidate` is `current`'s own entry under another spelling of its name, such as other letter case. A
    /// link with the wanted name, to this very note, still takes the name, and so does another name hard-linked to it.
    private static func isEntry(_ candidate: URL, of current: URL?) -> Bool {
        guard candidate.isSameFile(as: current) else { return false }
        // One that cannot be looked at counts as taken.
        return (try? candidate.resourceValues(forKeys: [.isSymbolicLinkKey]))?.isSymbolicLink == false
    }
}
