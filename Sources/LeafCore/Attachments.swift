// SPDX-License-Identifier: PolyForm-Noncommercial-1.0.0
// Copyright (c) 2026 qarge

import Foundation

/// Files that belong to a note — images so far — kept in an `attachments` folder inside the notes folder, so they
/// sync with the notes and stay readable by any Markdown app.
public enum Attachments {
    public static let folderName = "attachments"

    public static func folder(in notesFolder: URL) -> URL {
        notesFolder.appending(path: folderName, directoryHint: .isDirectory)
    }

    /// Writes `data` into the attachments folder under a free name and returns the path to write in the note,
    /// relative to the notes folder, so moving the folder keeps the link working.
    @discardableResult
    public static func save(
        _ data: Data, preferredName: String, fileExtension: String, in notesFolder: URL, now: Date = Date()
    ) throws -> (url: URL, relativePath: String) {
        let folder = folder(in: notesFolder)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        let base = name(from: preferredName, now: now)
        let url = free(base: base, fileExtension: fileExtension, in: folder)
        try NoteStore.safeWrite(data, to: url)  // fsynced, like notes: a note never points at a half-written picture
        return (url, "\(folderName)/\(url.lastPathComponent)")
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

    /// `name.png`, `name 2.png`, … : never overwrites a file that is already there.
    private static func free(base: String, fileExtension: String, in folder: URL) -> URL {
        var candidate = folder.appending(path: "\(base).\(fileExtension)")
        var suffix = 2
        while FileManager.default.fileExists(atPath: candidate.path) {
            candidate = folder.appending(path: "\(base) \(suffix).\(fileExtension)")
            suffix += 1
        }
        return candidate
    }
}
