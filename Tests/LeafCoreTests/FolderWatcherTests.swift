// SPDX-License-Identifier: PolyForm-Noncommercial-1.0.0
// Copyright (c) 2026 <OWNER>

import Foundation
import Testing

@testable import LeafCore

@Suite struct FolderWatcherTests {
    @Test func reportsWrittenFiles() async throws {
        let folder = try TemporaryFolder()
        let target = folder.notes.appending(path: "Watched.md")
        let (changes, continuation) = AsyncStream.makeStream(of: [URL].self)
        let watcher = try #require(FolderWatcher(folder: folder.notes) { continuation.yield($0) })

        try await Task.sleep(for: .milliseconds(200))  // FSEvents needs a moment before it reports
        try Data("hello".utf8).write(to: target)

        let reported = await withTaskGroup(of: Bool.self) { group in
            group.addTask {
                for await urls in changes where urls.contains(where: { $0.lastPathComponent == "Watched.md" }) {
                    return true
                }
                return false
            }
            group.addTask {
                try? await Task.sleep(for: .seconds(5))
                return false
            }
            let first = await group.next() ?? false
            group.cancelAll()
            continuation.finish()
            return first
        }
        #expect(reported)
        withExtendedLifetime(watcher) {}
    }
}
