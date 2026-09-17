// SPDX-License-Identifier: PolyForm-Noncommercial-1.0.0
// Copyright (c) 2026 <OWNER>

import Foundation
import Testing

@testable import Search

struct FoldingTests {
    @Test func foldsCaseDiacriticsAndYo() {
        #expect(Folding.fold("Ёлка Café ÅNGSTRÖM Straße") == "елка cafe angstrom strasse")
    }

    @Test func keepsShortIAndEmoji() {
        #expect(Folding.fold("Йогурт МОЙ 🎉 👨‍👩‍👧") == "йогурт мой 🎉 👨‍👩‍👧")
    }

    @Test func characterFoldingAgreesWithStringFolding() {
        let text = "Ёж и Йод — Café 👍🏽 ÅNGSTRÖM\r\nx"
        #expect(String(Folding.characters(of: text).map(\.character)) == Folding.fold(text))
    }
}

struct FuzzyMatchTests {
    @Test func aWholeWordBeatsScatteredLetters() throws {
        let word = try #require(FuzzyMatch.match("note", in: "Meeting notes"))
        #expect(word.ranges == [8..<12])
        let scattered = try #require(FuzzyMatch.match("mtng", in: "Meeting notes"))
        #expect(scattered.ranges == [0..<1, 3..<4, 5..<7])
        #expect(scattered.score < word.score)
        #expect(FuzzyMatch.match("xyz", in: "Meeting notes") == nil)
    }

    @Test func prefersTheStartOfAWord() throws {
        #expect(try #require(FuzzyMatch.match("on", in: "Bonbon online")).ranges == [7..<9])
    }

    @Test func rangesPointIntoTheOriginalTitle() throws {
        // 🎄 is two UTF-16 units; "Ё" folds to "е".
        #expect(try #require(FuzzyMatch.match("елка", in: "🎄 Ёлка")).ranges == [3..<7])
    }
}

struct SearchIndexTests {
    let root = FileManager.default.temporaryDirectory.appending(path: "SearchTests-\(UUID().uuidString)")
    var notes: URL { root.appending(path: "notes") }
    var indexURL: URL { root.appending(path: "cache/search.sqlite") }

    init() throws {
        try FileManager.default.createDirectory(at: root.appending(path: "notes"), withIntermediateDirectories: true)
    }

    @discardableResult
    func write(_ name: String, _ body: String, modified: Date? = nil) throws -> URL {
        let url = notes.appending(path: name)
        try "---\nid: \(UUID().uuidString)\ncreated: 2026-09-17T10:00:00Z\n---\n\(body)"
            .write(to: url, atomically: true, encoding: .utf8)
        if let modified { try FileManager.default.setAttributes([.modificationDate: modified], ofItemAtPath: url.path) }
        return url
    }

    func sampleIndex() async throws -> SearchIndex {
        try write("Groceries.md", "# Groceries\nmilk, coffee beans", modified: Date(timeIntervalSinceNow: -30))
        try write(
            "Coffee.md", "Coffee\nBeans from Ёлкино, roasted on Monday", modified: Date(timeIntervalSinceNow: -20))
        try write("Trip ideas.md", "Trip ideas\nMountains in October", modified: Date(timeIntervalSinceNow: -10))
        let index = try SearchIndex(url: indexURL)
        try await index.sync(folder: notes)
        return index
    }

    @Test func emptyQueryListsNotesNewestFirst() async throws {
        let index = try await sampleIndex()
        #expect(try await index.results(for: "  ").map(\.title) == ["Trip ideas", "Coffee", "Groceries"])
    }

    @Test func titlesComeBeforeText() async throws {
        let results = try await sampleIndex().results(for: "coffee")
        #expect(results.map(\.title) == ["Coffee", "Groceries"])
        #expect(results[0].titleMatches == [0..<6] && results[0].snippet == nil)
        let snippet = try #require(results[1].snippet)
        #expect(snippet == "milk, coffee beans")
        #expect(results[1].snippetMatches.map { (snippet as NSString).substring(with: NSRange($0)) } == ["coffee"])
    }

    @Test func textMatchesIgnoreCaseAndDiacritics() async throws {
        let index = try await sampleIndex()
        for query in ["елкино", "ЁЛКИНО", "Ёлкино"] {
            let results = try await index.results(for: query)
            #expect(results.map(\.title) == ["Coffee"], "\(query)")
            let snippet = try #require(results.first?.snippet)
            #expect(results[0].snippetMatches.map { (snippet as NSString).substring(with: NSRange($0)) } == ["Ёлкино"])
        }
    }

    @Test func shortWordsAndSeveralWords() async throws {
        let index = try await sampleIndex()
        #expect(try await index.results(for: "oc").map(\.title) == ["Groceries", "Trip ideas"])
        #expect(try await index.results(for: "october mountains").map(\.title) == ["Trip ideas"])
        #expect(try await index.results(for: "october paris").isEmpty)
    }

    @Test func followsChangesOnDisk() async throws {
        let index = try await sampleIndex()
        let trip = try write("Trip ideas.md", "Trip ideas\nThe sea in September")
        try await index.update([trip])
        #expect(try await index.results(for: "september").map(\.title) == ["Trip ideas"])

        try FileManager.default.removeItem(at: notes.appending(path: "Coffee.md"))
        try await index.update([notes.appending(path: "Coffee.md")])
        #expect(try await index.results(for: "roasted").isEmpty)

        // Changes made while Leaf was not watching are found by the next sync.
        try write("Books.md", "Books\nA Philosophy of Software Design")
        try FileManager.default.removeItem(at: trip)
        try await index.sync(folder: notes)
        #expect(try await index.results(for: "").map(\.title).sorted() == ["Books", "Groceries"])
    }

    @Test func aDamagedIndexIsRebuilt() async throws {
        try FileManager.default.createDirectory(
            at: indexURL.deletingLastPathComponent(), withIntermediateDirectories: true)
        try Data("not a database".utf8).write(to: indexURL)
        let index = try await sampleIndex()
        #expect(try await index.results(for: "milk").map(\.title) == ["Groceries"])
    }

    @Test func snippetsStayInTheMatchingParagraph() throws {
        let body =
            "Title\n" + String(repeating: "word ", count: 20) + "needle " + String(repeating: "tail ", count: 30)
            + "\nNext"
        let snippet = try #require(SearchIndex.snippet(of: body, around: ["needle"]))
        #expect(snippet.text.hasPrefix("…word ") && snippet.text.hasSuffix("tail…"))
        #expect(!snippet.text.contains("Title") && !snippet.text.contains("Next"))
        #expect(snippet.matches.map { (snippet.text as NSString).substring(with: NSRange($0)) } == ["needle"])
    }

    @Test func firstMatchIgnoresCaseAndDiacritics() {
        #expect(SearchIndex.firstMatch(of: "lait CAFE", in: "Un café au lait") == NSRange(location: 3, length: 4))
        #expect(SearchIndex.firstMatch(of: "tea", in: "Un café au lait") == nil)
    }
}
