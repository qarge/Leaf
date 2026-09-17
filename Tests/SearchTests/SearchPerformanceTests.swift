// SPDX-License-Identifier: PolyForm-Noncommercial-1.0.0
// Copyright (c) 2026 <OWNER>

import Foundation
import Testing

@testable import Search

struct SearchPerformanceTests {
    @Test func twoThousandNotes() async throws {
        let root = FileManager.default.temporaryDirectory.appending(path: "SearchPerformance-\(UUID().uuidString)")
        let notes = root.appending(path: "notes")
        try FileManager.default.createDirectory(at: notes, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: root) }
        for number in 0..<2000 {
            let lines = (0..<40).map { "Line \($0) of note \(number): plain text, **bold**, кириллица и ёлка 🍃" }
            try "---\nid: \(UUID().uuidString)\n---\n# Note \(number)\n\(lines.joined(separator: "\n"))"
                .write(to: notes.appending(path: "Note \(number).md"), atomically: false, encoding: .utf8)
        }

        let clock = ContinuousClock()
        let index = try SearchIndex(url: root.appending(path: "search.sqlite"))
        let firstSync = try await clock.measure { try await index.sync(folder: notes) }
        let resync = try await clock.measure { try await index.sync(folder: notes) }
        var typing: [String: Duration] = [:]
        for query in ["", "n", "no", "ёлк", "note 1999", "кириллица ёлка", "missing"] {
            typing[query] = try await clock.measure { _ = try await index.results(for: query) }
        }
        print("Search, 2,000 notes: first sync \(firstSync), resync \(resync), queries \(typing)")
        #expect(firstSync < .seconds(10))
        #expect(resync < .seconds(1))
        #expect(typing.values.allSatisfy { $0 < .milliseconds(500) })
    }
}
