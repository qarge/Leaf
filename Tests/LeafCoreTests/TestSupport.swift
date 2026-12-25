// SPDX-License-Identifier: PolyForm-Noncommercial-1.0.0
// Copyright (c) 2026 qarge

import Foundation
import Testing
import os

@testable import LeafCore

/// A fresh temporary folder with `notes/` and `recovery/` subfolders, removed on deinit.
final class TemporaryFolder {
    let url: URL
    var notes: URL { url.appending(path: "notes") }
    var recovery: URL { url.appending(path: "recovery") }

    init() throws {
        url = FileManager.default.temporaryDirectory.appending(path: "LeafTests-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: notes, withIntermediateDirectories: true)
    }

    deinit {
        restorePermissions(of: notes.path)
        try? FileManager.default.removeItem(at: url)
    }

    func markdownFiles() throws -> [URL] {
        try FileManager.default.contentsOfDirectory(at: notes, includingPropertiesForKeys: nil)
            .filter { $0.pathExtension == "md" }
            .map { $0.resolvingSymlinksInPath() }  // listings say /private/var, our URLs say /var
            .sorted { $0.lastPathComponent < $1.lastPathComponent }
    }

    func journalFiles() throws -> [URL] {
        try recovery.items(options: []).filter { $0.pathExtension == "json" }
    }
}

/// Gives a file or a folder a test made unreadable its permissions back.
func restorePermissions(of path: String) {
    try? FileManager.default.setAttributes([.posixPermissions: 0o755], ofItemAtPath: path)  // else it stays in /tmp
}

func readString(_ url: URL) throws -> String {
    try String(contentsOf: url, encoding: .utf8)
}

extension Calendar {
    /// The Gregorian calendar in Moscow, three hours ahead of UTC all year, so no test depends on the Mac's settings.
    static func moscow() throws -> Calendar {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = try #require(TimeZone(identifier: "Europe/Moscow"))
        return calendar
    }
}

/// Deterministic pseudo-random numbers (SplitMix64), so a failing random edit sequence can be replayed.
struct SeededGenerator: RandomNumberGenerator {
    var state: UInt64

    mutating func next() -> UInt64 {
        state &+= 0x9E37_79B9_7F4A_7C15
        var z = state
        z = (z ^ (z >> 30)) &* 0xBF58_476D_1CE4_E5B9
        z = (z ^ (z >> 27)) &* 0x94D0_49BB_1331_11EB
        return z ^ (z >> 31)
    }
}

/// A clock whose time moves only when a test calls `advance(by:)`.
final class TestClock: Clock, Sendable {
    struct Instant: InstantProtocol {
        var offset: Duration
        func advanced(by duration: Duration) -> Instant { Instant(offset: offset + duration) }
        func duration(to other: Instant) -> Duration { other.offset - offset }
        static func < (lhs: Instant, rhs: Instant) -> Bool { lhs.offset < rhs.offset }
    }

    private struct Sleeper {
        let deadline: Instant
        let continuation: CheckedContinuation<Void, any Error>
    }

    private struct State {
        var now = Instant(offset: .zero)
        var sleepers: [UUID: Sleeper] = [:]
    }

    private let state = OSAllocatedUnfairLock(initialState: State())

    var now: Instant { state.withLock { $0.now } }
    var minimumResolution: Duration { .zero }
    /// How many tasks wait for the time to move: the sign that the code a test watches has run up to its wait.
    var sleeperCount: Int { state.withLock { $0.sleepers.count } }

    func sleep(until deadline: Instant, tolerance: Duration?) async throws {
        let id = UUID()
        try await withTaskCancellationHandler {
            try await withCheckedThrowingContinuation { continuation in
                let end: Result<Void, any Error>? = state.withLock { state in
                    // Cancelled before it came here: `onCancel` has run and found nobody to wake.
                    if Task.isCancelled { return .failure(CancellationError()) }
                    guard deadline > state.now else { return .success(()) }
                    state.sleepers[id] = Sleeper(deadline: deadline, continuation: continuation)
                    return nil
                }
                if let end { continuation.resume(with: end) }
            }
        } onCancel: {
            state.withLock { $0.sleepers.removeValue(forKey: id) }?
                .continuation.resume(throwing: CancellationError())
        }
    }

    /// Moves time forward and wakes every sleeper whose deadline has passed.
    func advance(by duration: Duration) {
        let due = state.withLock { state in
            state.now = state.now.advanced(by: duration)
            let due = state.sleepers.filter { $0.value.deadline <= state.now }
            for id in due.keys { state.sleepers.removeValue(forKey: id) }
            return Array(due.values)
        }
        for sleeper in due { sleeper.continuation.resume() }
    }
}

/// Polls `condition` until it holds, letting other tasks run in between, for `timeout` counted in polls a
/// millisecond apart. Time the main actor spends on other suites does not count: on a busy runner they held it for
/// seconds, a deadline on the clock ran out while the awaited save still waited for its turn, and CI failed
/// (2026-09-21 to 2026-10-01).
@MainActor
func eventually(timeout: Duration = .seconds(5), _ condition: () -> Bool) async -> Bool {
    for _ in 0..<Int(timeout / .milliseconds(1)) {
        if condition() { return true }
        try? await Task.sleep(for: .milliseconds(1))  // cut short only when the test itself is cancelled
    }
    return condition()
}

// The app's words for what has no name, passed in by it (CV-12.5); the tests write the English ones.

extension NoteStore {
    /// A note with `body`, saved in `notebook` (the notes folder unless given) under its title.
    func savedNote(_ body: String, in notebook: URL? = nil) throws -> Note {
        var note = try createNote(untitledPrefix: "Untitled", in: notebook)
        note.body = body
        return try renameToMatchTitle(try save(note), untitledPrefix: "Untitled")
    }

    func createNotebook(named name: String) throws -> URL {
        try createNotebook(named: name, untitledPrefix: "Untitled")
    }

    @discardableResult
    func renameNotebook(_ notebook: URL, to name: String) throws -> URL {
        try renameNotebook(notebook, to: name, untitledPrefix: "Untitled")
    }
}

extension Attachments {
    /// A picture in the attachments folder, claimed and written as a paste does.
    @discardableResult
    static func save(
        _ data: Data, preferredName: String, fileExtension: String, in notesFolder: URL
    ) throws -> (url: URL, relativePath: String) {
        let reserved = try reserve(
            preferredName: preferredName, untitledPrefix: "Image", fileExtension: fileExtension, in: notesFolder)
        try write(data, to: reserved.url)
        return reserved
    }
}

extension Importer {
    /// Imports the text files of one chosen folder, or only `files` of them.
    static func importFolder(_ source: URL, files: [URL]? = nil, into notesFolder: URL) throws -> Report {
        try importFiles(
            (files ?? textFiles(in: source).files).map { ($0, source) }, notebookName: source.lastPathComponent,
            into: notesFolder, untitledPrefix: "Untitled")
    }
}
