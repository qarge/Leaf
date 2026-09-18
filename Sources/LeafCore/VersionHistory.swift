// SPDX-License-Identifier: PolyForm-Noncommercial-1.0.0
// Copyright (c) 2026 <OWNER>

import Foundation

/// Local snapshots of every note, so an earlier text can always be brought back (docs/adr/0005-storage.md).
/// They live outside the notes folder, keyed by the note's `id`, one LZFSE-compressed file per version, and older
/// ones are thinned out: everything from the last day, then one a day for a month, then one a week.
public struct VersionHistory: Sendable {
    public struct Version: Sendable, Equatable, Identifiable {
        public var id: URL { url }
        public let url: URL
        public let date: Date
    }

    public let folder: URL
    /// A save becomes a new version only once the last version is at least this old.
    public var interval: TimeInterval = 300

    public init(folder: URL) {
        self.folder = folder
    }

    /// The versions of note `id`, newest first.
    public func versions(of id: UUID) -> [Version] {
        let files =
            (try? FileManager.default.contentsOfDirectory(at: noteFolder(id), includingPropertiesForKeys: nil))
            ?? []
        return files.compactMap { url in
            guard url.pathExtension == "lzfse", let millis = Int64(url.deletingPathExtension().lastPathComponent)
            else { return nil }
            return Version(url: url, date: Date(timeIntervalSince1970: TimeInterval(millis) / 1000))
        }
        .sorted { $0.date > $1.date }
    }

    public func text(of version: Version) throws -> String {
        let data = try (Data(contentsOf: version.url) as NSData).decompressed(using: .lzfse) as Data
        return String(decoding: data, as: UTF8.self)
    }

    /// Keeps `text` as a version of note `id`, unless the latest version is younger than `interval` (a forced
    /// version skips that check) or already holds the same text. Then thins out the old ones.
    public func record(_ text: String, for id: UUID, at date: Date = Date(), force: Bool = false) throws {
        let versions = versions(of: id)
        if let latest = versions.first {
            if !force, date.timeIntervalSince(latest.date) < interval { return }
            if (try? self.text(of: latest)) == text { return }
        }
        let folder = noteFolder(id)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        let compressed = try (Data(text.utf8) as NSData).compressed(using: .lzfse) as Data
        let millis = Int64((date.timeIntervalSince1970 * 1000).rounded())
        try compressed.write(to: folder.appending(path: "\(millis).lzfse"), options: .atomic)

        let keep = Self.versionsToKeep(versions.map(\.date) + [date], now: date)
        for version in versions where !keep.contains(version.date) {
            try? FileManager.default.removeItem(at: version.url)
        }
    }

    /// Which of `dates` to keep at `now`: all from the last 24 hours, the latest of each day for 30 days, then the
    /// latest of each week.
    static func versionsToKeep(_ dates: [Date], now: Date) -> Set<Date> {
        let calendar = Calendar.current
        var keep = Set<Date>()
        var days = Set<DateComponents>()
        var weeks = Set<DateComponents>()
        for date in dates.sorted(by: >) {
            let age = now.timeIntervalSince(date)
            if age < 86_400 {
                keep.insert(date)
            } else if age < 30 * 86_400 {
                if days.insert(calendar.dateComponents([.year, .month, .day], from: date)).inserted {
                    keep.insert(date)
                }
            } else if weeks.insert(calendar.dateComponents([.yearForWeekOfYear, .weekOfYear], from: date)).inserted {
                keep.insert(date)
            }
        }
        return keep
    }

    private func noteFolder(_ id: UUID) -> URL {
        folder.appending(path: id.uuidString, directoryHint: .isDirectory)
    }
}
