// SPDX-License-Identifier: PolyForm-Noncommercial-1.0.0
// Copyright (c) 2026 <OWNER>

import Foundation

/// Emoji shortcodes (`:heart:` → ❤️) from the gemoji table.
enum EmojiShortcodes {
    struct Entry: Equatable, Sendable {
        let emoji: String
        let shortcode: String
    }

    private struct Record: Sendable {
        let emoji: String
        let shortcodes: [String]
        let tags: [String]
    }

    private static let records: [Record] = EmojiData.table.split(separator: "\n").map { line in
        let fields = line.split(separator: "\t", omittingEmptySubsequences: false)
        func list(_ index: Int) -> [String] {
            index < fields.count ? fields[index].split(separator: ",").map(String.init) : []
        }
        return Record(emoji: String(fields[0]), shortcodes: list(1), tags: list(2))
    }

    private static let byShortcode: [String: String] = records.reduce(into: [:]) { table, record in
        for shortcode in record.shortcodes where table[shortcode] == nil { table[shortcode] = record.emoji }
    }

    static func emoji(for shortcode: String) -> String? {
        byShortcode[shortcode.lowercased()]
    }

    /// Suggestions for a partial shortcode: shortcodes starting with it (shortest first), then shortcodes and
    /// tags containing it. One entry per emoji.
    static func suggestions(for query: String, limit: Int = 8) -> [Entry] {
        let query = query.lowercased()
        guard !query.isEmpty else { return [] }
        var prefix: [Entry] = []
        var other: [Entry] = []
        for record in records {
            if let shortcode = record.shortcodes.filter({ $0.hasPrefix(query) }).min(by: { $0.count < $1.count }) {
                prefix.append(Entry(emoji: record.emoji, shortcode: shortcode))
            } else if let shortcode = record.shortcodes.first(where: { $0.contains(query) })
                ?? (record.tags.contains { $0.hasPrefix(query) } ? record.shortcodes.first : nil)
            {
                other.append(Entry(emoji: record.emoji, shortcode: shortcode))
            }
        }
        prefix.sort { ($0.shortcode.count, $0.shortcode) < ($1.shortcode.count, $1.shortcode) }
        return Array((prefix + other).prefix(limit))
    }
}
