// SPDX-License-Identifier: PolyForm-Noncommercial-1.0.0
// Copyright (c) 2026 <OWNER>

import Foundation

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

/// Polls `condition` until it holds or `timeout` passes, letting other tasks run in between.
@MainActor
func eventually(timeout: Duration = .seconds(5), _ condition: () -> Bool) async -> Bool {
    let deadline = ContinuousClock.now + timeout
    while !condition() {
        guard ContinuousClock.now < deadline else { return false }
        try? await Task.sleep(for: .milliseconds(1))
    }
    return true
}

/// Gives already-woken tasks time to run, for checks that something did *not* happen.
func settle() async {
    try? await Task.sleep(for: .milliseconds(50))
}
