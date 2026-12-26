// SPDX-License-Identifier: PolyForm-Noncommercial-1.0.0
// Copyright (c) 2026 qarge

import CryptoKit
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

    /// The Markdown files right in the notes folder, by name.
    func markdownFiles() throws -> [URL] {
        try FileManager.default.contentsOfDirectory(at: notes, includingPropertiesForKeys: nil)
            .filter { $0.pathExtension == "md" }
            .map { $0.resolvingSymlinksInPath() }  // listings say /private/var, our URLs say /var
            .sorted { $0.lastPathComponent < $1.lastPathComponent }
    }

    /// The journal's entries, the parked ones too.
    func journalFiles() throws -> [URL] {
        try recovery.items(options: []).filter { $0.pathExtension == "json" }
    }

    /// A file at `path` in the notes folder, written with the folders it lies in.
    @discardableResult
    func write(_ text: String, to path: String) throws -> URL {
        let url = notes.appending(path: path)
        try FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
        try text.write(to: url, atomically: true, encoding: .utf8)
        return url
    }

    /// A PNG file in the notes' `attachments`, claimed and written as a paste does.
    func picture(_ name: String) throws -> URL {
        try Attachments.save(Data("png".utf8), preferredName: name, fileExtension: "png", in: notes).url
    }
}

/// Gives a file or a folder a test made unreadable its permissions back.
func restorePermissions(of path: String) {
    try? FileManager.default.setAttributes([.posixPermissions: 0o755], ofItemAtPath: path)  // else it stays in /tmp
}

/// The text of the UTF-8 file at `url`.
func readString(_ url: URL) throws -> String {
    try String(contentsOf: url, encoding: .utf8)
}

/// Whether a file or a folder is at `url`; a link counts by what it leads to.
func exists(_ url: URL) -> Bool { FileManager.default.fileExists(atPath: url.path) }

/// How a store reads note files, and the switch that makes every read fail, like an I/O error or an iCloud file that
/// cannot download.
func flakyReader() -> (read: @Sendable (URL) throws -> Data, failing: OSAllocatedUnfairLock<Bool>) {
    let failing = OSAllocatedUnfairLock(initialState: false)
    let read: @Sendable (URL) throws -> Data = { url in
        if failing.withLock({ $0 }) { throw CocoaError(.fileReadUnknown) }
        return try Data(contentsOf: url)
    }
    return (read, failing)
}

/// What the app does with the enclave key: its agreement with the opening's ephemeral key.
func agreeing(with key: P256.KeyAgreement.PrivateKey) -> (EnclaveOpening) throws -> SharedSecret {
    { opening in try key.sharedSecretFromKeyAgreement(with: .init(rawRepresentation: opening.ephemeral)) }
}

// MARK: A calendar that is the same on every Mac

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

// MARK: Tests that hold a thread

/// Lets the tests that carry it run one at a time, whichever suites they are in: each holds a thread of the shared
/// pool, or the main one, until work that needs another thread is done. The pool has one thread for each core, and on a
/// CI runner three such tests at once held every thread and never went on (2026-12-26).
struct HoldsAThread: TestTrait, TestScoping {
    private static let turns = Turns()

    func provideScope(
        for test: Test, testCase: Test.Case?, performing function: @Sendable () async throws -> Void
    ) async throws {
        await Self.turns.take()
        do {
            try await function()
        } catch {
            await Self.turns.pass()
            throw error
        }
        await Self.turns.pass()
    }

    /// Whose turn it is; a test that waits for its own holds no thread.
    private actor Turns {
        private var isTaken = false
        private var waiting: [CheckedContinuation<Void, Never>] = []

        func take() async {
            guard isTaken else {
                isTaken = true
                return
            }
            await withCheckedContinuation { waiting.append($0) }
        }

        func pass() {
            if waiting.isEmpty { isTaken = false } else { waiting.removeFirst().resume() }
        }
    }
}

extension Trait where Self == HoldsAThread {
    /// For a test that holds a thread of the shared pool, or the main one, while it waits on a semaphore or on a file
    /// presenter in this process. One that holds only a store's own queue needs no turn.
    static var holdsAThread: Self { Self() }
}

// MARK: Locks of an older version

extension NoteLock {
    /// The same key and openings under a version 2 header, which seals the body alone.
    var asVersion2: NoteLock { NoteLock(key: key, header: Data([2]) + header.dropFirst()) }
}

// The app's words for what has no name, passed in by it (CV-12.5); the tests write the English ones.

// MARK: Notes and notebooks

extension NoteStore {
    /// A note with `body`, saved in `notebook` (the notes folder unless given) under its title.
    func savedNote(_ body: String, in notebook: URL? = nil) throws -> Note {
        var note = try createNote(untitledPrefix: "Untitled", in: notebook)
        note.body = body
        return try renameToMatchTitle(try save(note), untitledPrefix: "Untitled")
    }

    /// A notebook as the app makes one.
    func createNotebook(named name: String) throws -> URL {
        try createNotebook(named: name, untitledPrefix: "Untitled")
    }

    /// The notebook renamed as the app does it.
    @discardableResult
    func renameNotebook(_ notebook: URL, to name: String) throws -> URL {
        try renameNotebook(notebook, to: name, untitledPrefix: "Untitled")
    }
}

// MARK: Pictures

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

// MARK: Imports

extension Importer {
    /// Imports the text files of one chosen folder, or only `files` of them.
    static func importFolder(_ source: URL, files: [URL]? = nil, into notesFolder: URL) throws -> Report {
        try importFiles(
            (files ?? textFiles(in: source).files).map { ($0, source) }, notebookName: source.lastPathComponent,
            into: notesFolder, untitledPrefix: "Untitled")
    }
}
