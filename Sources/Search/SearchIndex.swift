// SPDX-License-Identifier: PolyForm-Noncommercial-1.0.0
// Copyright (c) 2026 <OWNER>

import Foundation
import LeafCore
import SQLite3

/// A note found by `SearchIndex.results(for:)`.
public struct SearchResult: Sendable, Equatable, Identifiable {
    public var id: URL { url }
    public let url: URL
    public let title: String
    /// UTF-16 ranges of `title` that match the query.
    public let titleMatches: [Range<Int>]
    /// For notes found by their text: one line around the first match, and the UTF-16 ranges of the matches in it.
    public let snippet: String?
    public let snippetMatches: [Range<Int>]
    public let modified: Date
}

public struct SearchIndexError: Error, CustomStringConvertible {
    public let description: String
}

/// A full-text index of the notes folder: SQLite FTS5 with the trigram tokenizer, over text folded in Swift.
/// It is only a cache. The files stay the source of truth, and the index is rebuilt whenever it is missing or damaged
/// (docs/adr/0006-search.md).
public actor SearchIndex {
    private static let schemaVersion: Int32 = 1
    /// Only used from the actor; `nonisolated(unsafe)` so `deinit` can close it.
    private nonisolated(unsafe) let db: OpaquePointer
    private var folder: URL?

    /// Opens the index at `url`, starting a new one if the file is missing, damaged or from another schema.
    public init(url: URL) throws {
        try FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
        if let db = try? Self.open(url) {
            self.db = db
        } else {
            for suffix in ["", "-journal", "-wal", "-shm"] {
                try? FileManager.default.removeItem(atPath: url.path + suffix)
            }
            db = try Self.open(url)
        }
    }

    deinit {
        sqlite3_close(db)
    }

    // MARK: Keeping up with the folder

    /// Brings the index in line with the notes in `folder`: new and changed files are read, missing ones dropped.
    public func sync(folder: URL) throws {
        let folder = folder.resolvingSymlinksInPath()
        self.folder = folder
        var known = [String: Stamp]()
        for (path, stamp) in try Self.rows(
            db, "SELECT path, modified, size FROM files", [],
            { row in
                (
                    Self.string(row, 0),
                    Stamp(modified: sqlite3_column_double(row, 1), size: sqlite3_column_int64(row, 2))
                )
            })
        {
            known[path] = stamp
        }
        try transaction {
            for file in NoteStore.noteFiles(in: folder, prefetching: [.contentModificationDateKey, .fileSizeKey]) {
                let url = folder.appending(path: file.lastPathComponent)
                if let stamp = known.removeValue(forKey: url.path), stamp == Stamp(of: url) { continue }
                try index(url)
            }
            for path in known.keys { try remove(path) }
        }
    }

    /// Re-reads the files FolderWatcher reported. An event for the folder itself (FSEvents dropped the details)
    /// resyncs the whole folder.
    public func update(_ urls: [URL]) throws {
        guard let folder else { return }
        if urls.contains(where: { $0.resolvingSymlinksInPath().path == folder.path }) {
            return try sync(folder: folder)
        }
        // Paths are kept as `folder/name`: FSEvents reports /private/var/… where the folder may read /var/….
        let names = urls.filter { $0.deletingLastPathComponent().resolvingSymlinksInPath().path == folder.path }
            .map(\.lastPathComponent)
        try transaction {
            for name in Set(names) where (name as NSString).pathExtension.lowercased() == "md" {
                let url = folder.appending(path: name)
                let isNote =
                    !url.lastPathComponent.hasPrefix(".")
                    && (try? url.resourceValues(forKeys: [.isRegularFileKey]))?.isRegularFile == true
                try isNote ? index(url) : remove(url.path)
            }
        }
    }

    private func index(_ url: URL) throws {
        // The stamp is taken before reading, so a write in between makes the next sync read the file again.
        guard let stamp = Stamp(of: url), let data = try? Data(contentsOf: url),
            let string = String(validating: data, as: UTF8.self)
        else { return try remove(url.path) }
        let body = NoteText(parsing: string).body
        let title = NoteNaming.title(of: body) ?? url.deletingPathExtension().lastPathComponent
        try remove(url.path)
        try Self.rows(
            db, "INSERT INTO files (path, modified, size, title, body) VALUES (?, ?, ?, ?, ?)",
            [.text(url.path), .real(stamp.modified), .integer(stamp.size), .text(title), .text(body)], { _ in })
        try Self.rows(
            db, "INSERT INTO note_text (rowid, folded) VALUES (?, ?)",
            [.integer(sqlite3_last_insert_rowid(db)), .text(Folding.fold(body))], { _ in })
    }

    private func remove(_ path: String) throws {
        for id in try Self.rows(
            db, "SELECT id FROM files WHERE path = ?", [.text(path)], { sqlite3_column_int64($0, 0) })
        {
            try Self.rows(db, "DELETE FROM note_text WHERE rowid = ?", [.integer(id)], { _ in })
            try Self.rows(db, "DELETE FROM files WHERE id = ?", [.integer(id)], { _ in })
        }
    }

    private func transaction(_ body: () throws -> Void) throws {
        try Self.execute(db, "BEGIN")
        do {
            try body()
            try Self.execute(db, "COMMIT")
        } catch {
            try? Self.execute(db, "ROLLBACK")
            throw error
        }
    }

    // MARK: Searching

    /// Notes for the ⌘P switcher. With an empty query: every note, most recently modified first. Otherwise, notes
    /// whose title matches (best first), then notes whose text contains every word of the query (newest first).
    public func results(for query: String, limit: Int = 50) throws -> [SearchResult] {
        let folded = Folding.fold(query).trimmingCharacters(in: .whitespacesAndNewlines)
        let notes = try Self.rows(db, "SELECT path, title, modified FROM files ORDER BY modified DESC", []) { row in
            (path: Self.string(row, 0), title: Self.string(row, 1), modified: sqlite3_column_double(row, 2))
        }
        func result(_ path: String, _ title: String, _ modified: Double) -> SearchResult {
            SearchResult(
                url: URL(filePath: path), title: title, titleMatches: [], snippet: nil, snippetMatches: [],
                modified: Date(timeIntervalSinceReferenceDate: modified))
        }
        guard !folded.isEmpty else { return notes.prefix(limit).map { result($0.path, $0.title, $0.modified) } }

        let titleHits = notes.compactMap { note in FuzzyMatch.match(folded, in: note.title).map { (note, $0) } }
            .sorted { $0.1.score != $1.1.score ? $0.1.score > $1.1.score : $0.0.modified > $1.0.modified }
            .prefix(limit)
        var results = titleHits.map { note, match in
            SearchResult(
                url: URL(filePath: note.path), title: note.title, titleMatches: match.ranges, snippet: nil,
                snippetMatches: [], modified: Date(timeIntervalSinceReferenceDate: note.modified))
        }
        let listed = Set(titleHits.map(\.0.path))
        guard results.count < limit else { return results }

        // Words of three characters or more go through the trigram index; shorter ones are checked on the rows.
        let terms = folded.split(whereSeparator: \.isWhitespace).map(String.init)
        let indexed = terms.filter { $0.unicodeScalars.count >= 3 }
        let match = indexed.map { "\"" + $0.replacing("\"", with: "\"\"") + "\"" }.joined(separator: " AND ")
        let rows = try Self.rows(
            db,
            """
            SELECT files.path, files.title, files.body, files.modified, note_text.folded
            FROM files JOIN note_text ON note_text.rowid = files.id
            \(indexed.isEmpty ? "" : "WHERE note_text MATCH ?")
            ORDER BY files.modified DESC
            \(indexed.count == terms.count ? "LIMIT \(limit + listed.count)" : "")
            """,
            indexed.isEmpty ? [] : [.text(match)]
        ) { row in
            (
                path: Self.string(row, 0), title: Self.string(row, 1), body: Self.string(row, 2),
                modified: sqlite3_column_double(row, 3), folded: Self.string(row, 4)
            )
        }
        for row in rows where results.count < limit && !listed.contains(row.path) {
            guard terms.allSatisfy({ row.folded.contains($0) }) else { continue }
            let snippet = Self.snippet(of: row.body, around: terms)
            results.append(
                SearchResult(
                    url: URL(filePath: row.path), title: row.title, titleMatches: [], snippet: snippet?.text,
                    snippetMatches: snippet?.matches ?? [], modified: Date(timeIntervalSinceReferenceDate: row.modified)
                ))
        }
        return results
    }

    /// The earliest place in `text` where a word of `query` appears, ignoring case and diacritics.
    public static func firstMatch(of query: String, in text: String) -> NSRange? {
        let text = text as NSString
        return Folding.fold(query).split(whereSeparator: \.isWhitespace)
            .map { text.range(of: String($0), options: Folding.options) }
            .filter { $0.location != NSNotFound }
            .min { $0.location < $1.location }
    }

    /// Part of the paragraph around the earliest match in `body`, on one line, with the matches in it.
    static func snippet(of body: String, around terms: [String]) -> (text: String, matches: [Range<Int>])? {
        guard let first = firstMatch(of: terms.joined(separator: " "), in: body) else { return nil }
        let text = body as NSString
        let paragraph = text.paragraphRange(for: first)
        var start = max(paragraph.location, first.location - 40)
        if start > paragraph.location {
            // Start at a word.
            let space = text.rangeOfCharacter(
                from: .whitespacesAndNewlines, range: NSRange(location: start, length: first.location - start))
            if space.location != NSNotFound { start = NSMaxRange(space) }
        }
        let end = min(NSMaxRange(paragraph), NSMaxRange(first) + 100)
        let window = text.rangeOfComposedCharacterSequences(for: NSRange(location: start, length: end - start))
        var line = text.substring(with: window).replacing(/\s+/, with: " ").trimmingCharacters(in: .whitespaces)
        if window.location > paragraph.location { line = "…" + line }
        if NSMaxRange(window) < NSMaxRange(paragraph) { line += "…" }

        let nsLine = line as NSString
        var matches: [Range<Int>] = []
        for term in terms {
            var searchRange = NSRange(location: 0, length: nsLine.length)
            while true {
                let found = nsLine.range(of: term, options: Folding.options, range: searchRange)
                guard found.location != NSNotFound, found.length > 0 else { break }
                matches.append(found.location..<NSMaxRange(found))
                searchRange = NSRange(location: NSMaxRange(found), length: nsLine.length - NSMaxRange(found))
            }
        }
        return (line, matches.sorted { $0.lowerBound < $1.lowerBound })
    }

    // MARK: SQLite

    private struct Stamp: Equatable {
        let modified: Double
        let size: Int64

        init(modified: Double, size: Int64) {
            self.modified = modified
            self.size = size
        }

        init?(of url: URL) {
            guard let values = try? url.resourceValues(forKeys: [.contentModificationDateKey, .fileSizeKey]),
                let modified = values.contentModificationDate, let size = values.fileSize
            else { return nil }
            self.init(modified: modified.timeIntervalSinceReferenceDate, size: Int64(size))
        }
    }

    private enum Value {
        case text(String)
        case real(Double)
        case integer(Int64)
    }

    private static func open(_ url: URL) throws -> OpaquePointer {
        var handle: OpaquePointer?
        guard sqlite3_open_v2(url.path, &handle, SQLITE_OPEN_READWRITE | SQLITE_OPEN_CREATE, nil) == SQLITE_OK,
            let db = handle
        else {
            defer { sqlite3_close(handle) }
            throw SearchIndexError(description: handle.map { String(cString: sqlite3_errmsg($0)) } ?? "out of memory")
        }
        do {
            let version = try rows(db, "PRAGMA user_version", [], { sqlite3_column_int($0, 0) }).first
            if version != schemaVersion {
                try execute(
                    db,
                    """
                    DROP TABLE IF EXISTS note_text;
                    DROP TABLE IF EXISTS files;
                    CREATE TABLE files (
                        id INTEGER PRIMARY KEY, path TEXT NOT NULL UNIQUE, modified REAL NOT NULL,
                        size INTEGER NOT NULL, title TEXT NOT NULL, body TEXT NOT NULL);
                    CREATE VIRTUAL TABLE note_text USING fts5(folded, tokenize = 'trigram');
                    PRAGMA user_version = \(schemaVersion);
                    """)
            }
        } catch {
            sqlite3_close(db)
            throw error
        }
        return db
    }

    private static func execute(_ db: OpaquePointer, _ sql: String) throws {
        guard sqlite3_exec(db, sql, nil, nil, nil) == SQLITE_OK else { throw failure(db) }
    }

    @discardableResult
    private static func rows<T>(
        _ db: OpaquePointer, _ sql: String, _ values: [Value], _ read: (OpaquePointer) -> T
    ) throws -> [T] {
        var prepared: OpaquePointer?
        guard sqlite3_prepare_v2(db, sql, -1, &prepared, nil) == SQLITE_OK, let statement = prepared else {
            throw failure(db)
        }
        defer { sqlite3_finalize(statement) }
        let transient = unsafeBitCast(-1, to: sqlite3_destructor_type.self)  // SQLite copies the text
        for (offset, value) in values.enumerated() {
            let index = Int32(offset + 1)
            switch value {
            case .text(let text): sqlite3_bind_text(statement, index, text, -1, transient)
            case .real(let number): sqlite3_bind_double(statement, index, number)
            case .integer(let number): sqlite3_bind_int64(statement, index, number)
            }
        }
        var result: [T] = []
        while true {
            switch sqlite3_step(statement) {
            case SQLITE_ROW: result.append(read(statement))
            case SQLITE_DONE: return result
            default: throw failure(db)
            }
        }
    }

    private static func string(_ statement: OpaquePointer, _ column: Int32) -> String {
        guard let bytes = sqlite3_column_text(statement, column) else { return "" }
        let count = Int(sqlite3_column_bytes(statement, column))
        return String(decoding: UnsafeBufferPointer(start: bytes, count: count), as: UTF8.self)
    }

    private static func failure(_ db: OpaquePointer) -> SearchIndexError {
        SearchIndexError(description: String(cString: sqlite3_errmsg(db)))
    }
}
