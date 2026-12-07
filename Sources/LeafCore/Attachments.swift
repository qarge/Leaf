// SPDX-License-Identifier: PolyForm-Noncommercial-1.0.0
// Copyright (c) 2026 qarge

import Foundation
import MarkdownEngine

/// Files that belong to a note — images so far — kept in an `attachments` folder inside the notes folder, so they
/// sync with the notes and stay readable by any Markdown app.
public enum Attachments {
    public static let folderName = "attachments"

    /// Larger files are not pictures anyone pastes into a note; reading one would only stall and eat memory. The editor
    /// shows none, and sealing leaves none as it is (whole-note encryption design, 2026-12-06).
    public static let largestPicture = 200 * 1024 * 1024

    public static func folder(in notesFolder: URL) -> URL {
        notesFolder.appending(path: folderName, directoryHint: .isDirectory)
    }

    /// Writes `data` into the attachments folder under a free name and returns the path to write in the note,
    /// relative to the notes folder, so moving the folder keeps the link working.
    @discardableResult
    public static func save(
        _ data: Data, preferredName: String, fileExtension: String, in notesFolder: URL, now: Date = Date()
    ) throws -> (url: URL, relativePath: String) {
        let reserved = try reserve(
            preferredName: preferredName, fileExtension: fileExtension, in: notesFolder, now: now)
        try write(data, to: reserved.url)
        return reserved
    }

    /// Picks a free name in the attachments folder and claims it with an empty file at once, so the note can link
    /// to it before the picture is written in the background (audit CP-10). The claim is atomic (`O_EXCL`): a second
    /// paste, or another app, can never be handed the same name.
    public static func reserve(
        preferredName: String, fileExtension: String, in notesFolder: URL, now: Date = Date()
    ) throws -> (url: URL, relativePath: String) {
        // The extension is part of the name and can come from outside (the type of an imported `data:` picture):
        // letters and digits only, or a separator or a dot could climb out of the folder.
        guard fileExtension.allSatisfy({ $0.isASCII && ($0.isLetter || $0.isNumber) }) else {
            throw CocoaError(.fileWriteInvalidFileName)
        }
        let folder = folder(in: notesFolder)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        let base = name(from: preferredName, now: now)
        var suffix = 1
        while true {
            let name = suffix == 1 ? "\(base).\(fileExtension)" : "\(base) \(suffix).\(fileExtension)"
            let url = folder.appending(path: name)
            let descriptor = Darwin.open(url.path, O_WRONLY | O_CREAT | O_EXCL, 0o644)
            if descriptor >= 0 {
                close(descriptor)
                return (url, "\(folderName)/\(name)")
            }
            guard errno == EEXIST else { throw POSIXError(POSIXErrorCode(rawValue: errno) ?? .EIO) }
            suffix += 1
        }
    }

    /// The file a picture's source names: a `file:` URL with a full path, an absolute path or a path in `folder`. The
    /// editor, the exports and the sealing of a note's pictures find pictures by this one rule, and read the scheme as
    /// every link (`LinkScheme.of`). A sealed picture's `#key=` fragment is not part of the file's name (whole-note
    /// encryption design, 2026-12-06).
    public static func pictureURL(for source: String, in folder: URL?) -> URL? {
        let source = SealedPicture.parts(of: source).path
        switch LinkScheme.of(source) {
        case "file":
            guard let path = URL(string: source)?.path(percentEncoded: false), path.hasPrefix("/") else { return nil }
            return URL(filePath: path)
        case .some: return nil  // pictures from the web, or behind any other scheme, are not fetched
        case nil:
            let path = source.removingPercentEncoding ?? source
            return path.hasPrefix("/") ? URL(filePath: path) : folder?.appending(path: path)
        }
    }

    /// Writes a picture into the file `reserve` claimed: fsynced, like notes, so a note never points at a
    /// half-written picture.
    public static func write(_ data: Data, to reserved: URL) throws {
        try NoteStore.safeWrite(data, to: reserved)
    }

    /// A name safe on every disk: no separators, no leading dot, trimmed, and never empty.
    static func name(from preferred: String, now: Date) -> String {
        var name = preferred.replacingOccurrences(of: "/", with: "-").replacingOccurrences(of: ":", with: "-")
        name = name.trimmingCharacters(in: .whitespacesAndNewlines)
        while name.hasPrefix(".") { name.removeFirst() }
        if name.isEmpty { name = "Image \(stamp(now))" }
        // A disk allows 255 bytes per name (an emoji can take 18), with room for " 2" and the extension.
        return NoteNaming.truncated(String(name.prefix(80)), toBytes: 255 - 16)
    }

    private static func stamp(_ date: Date) -> String {
        date.formatted(
            Date.FormatStyle(date: .numeric, time: .shortened, locale: Locale(identifier: "en_US_POSIX"))
                .year(.defaultDigits).month(.twoDigits).day(.twoDigits).hour(.twoDigits(amPM: .omitted))
                .minute(.twoDigits)
        )
        .replacingOccurrences(of: "/", with: "-").replacingOccurrences(of: ":", with: ".")
        .replacingOccurrences(of: ",", with: "")
    }
}

// MARK: Which notes link to a picture

extension Attachments {
    /// A larger file is not read when looking for links: a note that large keeps every picture, any other is no note.
    static let largestLinkingFile = 16 * 1024 * 1024

    /// Every way a note can write `name`, from both of its Unicode forms (a file name and the text naming it may differ
    /// there; a form is chosen before encoding, which leaves no letter to change): as it is, percent-encoded as Leaf
    /// writes paths now (parentheses too, audit ED-14), and as Leaf wrote them before 2026-09-23 and Obsidian and
    /// Typora still do (parentheses kept).
    static func spellings(of name: String) -> Set<String> {
        let keepingParentheses = CharacterSet.urlPathAllowed
        let encodingParentheses = keepingParentheses.subtracting(CharacterSet(charactersIn: "()"))
        return Set(
            [name.precomposedStringWithCanonicalMapping, name.decomposedStringWithCanonicalMapping].flatMap { form in
                [
                    form, form.addingPercentEncoding(withAllowedCharacters: keepingParentheses),
                    form.addingPercentEncoding(withAllowedCharacters: encodingParentheses),
                ].compactMap(\.self)
            })
    }

    static func names(_ name: String, in text: String) -> Bool {
        spellings(of: name).contains { text.range(of: $0, options: .caseInsensitive) != nil }
    }

    /// The files of the attachments folder that any of `texts` names.
    static func files(namedIn texts: [String], notesFolder: URL) -> [URL] {
        let files =
            (try? FileManager.default.contentsOfDirectory(
                at: folder(in: notesFolder), includingPropertiesForKeys: [.isRegularFileKey],
                options: [.skipsHiddenFiles])) ?? []
        return files.filter { file in
            (try? file.resourceValues(forKeys: [.isRegularFileKey]))?.isRegularFile == true
                && texts.contains { names(file.lastPathComponent, in: $0) }
        }
    }

    /// Which of `pictures` a file in `places` still names: every file there is read (subfolders and the trash too,
    /// not other hidden folders or `skipping`, the attachments folder), so a link in any note, or in any other file,
    /// keeps a picture. `nil` when that cannot be known for sure — a file or a folder could not be read, or iCloud has
    /// not downloaded a file yet — and then every picture stays.
    static func stillNamed(
        _ pictures: [URL], inFilesUnder places: [URL], skipping: URL, trustingVersion3: Bool = false
    ) -> Set<URL>? {
        var unnamed = Set(pictures)
        let keys: [URLResourceKey] = [.isDirectoryKey, .isRegularFileKey, .fileSizeKey, .isHiddenKey]
        for place in places {
            // The walk stops at an error and its loop simply ends, so the error is noted here.
            var unreadable = false
            guard
                let walk = FileManager.default.enumerator(
                    at: place, includingPropertiesForKeys: keys, options: [],
                    errorHandler: { _, _ in
                        unreadable = true
                        return false
                    })
            else { return nil }
            for case let file as URL in walk {
                guard !unnamed.isEmpty else { break }
                let name = file.lastPathComponent
                guard let values = try? file.resourceValues(forKeys: Set(keys)) else { return nil }
                if values.isDirectory == true {
                    if (name.hasPrefix(".") && name != ".trash") || Backups.isInside(file, skipping) {
                        walk.skipDescendants()
                    }
                    continue
                }
                if name.hasSuffix(".icloud") { return nil }  // a note iCloud has not brought down: unknown
                guard values.isRegularFile == true, !name.hasPrefix(".") else { continue }
                if (values.fileSize ?? 0) > largestLinkingFile {
                    // A note too large to read may still name a picture: unknown. Any other file that large is no note.
                    if file.pathExtension.lowercased() == "md" { return nil }
                    continue
                }
                guard let data = try? Data(contentsOf: file) else { return nil }
                let text = String(decoding: data, as: UTF8.self)
                // An encrypted note's links cannot be read: it may name any picture (ADR-0018). A version 3 note
                // links no plain picture, only sealed ones, so it matters only when a sealed one is asked about and
                // only to a caller that trusts that (whole-note encryption design, 2026-12-06); one still marked as
                // linking a plain file, with any value, may name any picture (review of Task 8).
                let note = NoteText(parsing: text)
                let body = note.body
                if NoteCipher.isSealed(body) {
                    let linksOnlySealed =
                        trustingVersion3 && NoteCipher.version(of: body) == 3
                        && note[PictureSealing.plainLinksKey] == nil
                    guard linksOnlySealed,
                        !pictures.contains(where: { $0.pathExtension == SealedPicture.fileExtension })
                    else { return nil }
                    // Its plain frontmatter is still read below: the sealed block is base64 and names nothing.
                }
                unnamed = unnamed.filter { !names($0.lastPathComponent, in: text) }
            }
            if unreadable { return nil }
        }
        return Set(pictures).subtracting(unnamed)
    }
}
