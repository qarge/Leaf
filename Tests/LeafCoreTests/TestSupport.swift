// SPDX-License-Identifier: PolyForm-Noncommercial-1.0.0
// Copyright (c) 2026 qarge

import Foundation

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
        try? FileManager.default.setAttributes([.posixPermissions: 0o755], ofItemAtPath: notes.path)
        try? FileManager.default.removeItem(at: url)
    }

    func markdownFiles() throws -> [URL] {
        try FileManager.default.contentsOfDirectory(at: notes, includingPropertiesForKeys: nil)
            .filter { $0.pathExtension == "md" }
            .map { $0.resolvingSymlinksInPath() }  // listings say /private/var, our URLs say /var
            .sorted { $0.lastPathComponent < $1.lastPathComponent }
    }

    func journalFiles() -> [URL] {
        ((try? FileManager.default.contentsOfDirectory(at: recovery, includingPropertiesForKeys: nil)) ?? [])
            .filter { $0.pathExtension == "json" }
    }
}

/// Gives a folder a test made unreadable its permissions back.
func restorePermissions(of path: String) {
    try? FileManager.default.setAttributes([.posixPermissions: 0o755], ofItemAtPath: path)  // else it stays in /tmp
}

func readString(_ url: URL) throws -> String {
    try String(contentsOf: url, encoding: .utf8)
}

/// A clock whose time moves only when a test calls `advance(by:)`.
final class TestClock: Clock, @unchecked Sendable {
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

    private let lock = NSLock()
    private var current = Instant(offset: .zero)
    private var sleepers: [UUID: Sleeper] = [:]

    var now: Instant { lock.withLock { current } }
    var minimumResolution: Duration { .zero }

    func sleep(until deadline: Instant, tolerance: Duration?) async throws {
        let id = UUID()
        try await withTaskCancellationHandler {
            try await withCheckedThrowingContinuation { continuation in
                let wakeNow = lock.withLock {
                    guard deadline > current else { return true }
                    sleepers[id] = Sleeper(deadline: deadline, continuation: continuation)
                    return false
                }
                if wakeNow { continuation.resume() }
            }
        } onCancel: {
            lock.withLock { sleepers.removeValue(forKey: id) }?.continuation.resume(throwing: CancellationError())
        }
    }

    /// Moves time forward and wakes every sleeper whose deadline has passed.
    func advance(by duration: Duration) {
        let due = lock.withLock {
            current = current.advanced(by: duration)
            let due = sleepers.filter { $0.value.deadline <= current }
            for id in due.keys { sleepers.removeValue(forKey: id) }
            return due.values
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
        try? await Task.sleep(for: .milliseconds(1))
    }
    return condition()
}

/// Gives already-woken tasks time to run, for checks that something did *not* happen.
func settle() async {
    try? await Task.sleep(for: .milliseconds(50))
}

// The app's words for what has no name, passed in by it (CV-12.5); the tests write the English ones.

extension NoteStore {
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
            (files ?? textFiles(in: source)).map { ($0, source) }, notebookName: source.lastPathComponent,
            into: notesFolder, untitledPrefix: "Untitled")
    }
}
