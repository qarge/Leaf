// SPDX-License-Identifier: PolyForm-Noncommercial-1.0.0
// Copyright (c) 2026 qarge

import Foundation
import Testing
import os

@testable import LeafCore

@Suite struct FolderWatcherTests {
    @Test func aWrittenFileIsReported() async throws {
        let folder = try TemporaryFolder()
        let reported = OSAllocatedUnfairLock(initialState: Set<String>())
        let watcher = try #require(
            FolderWatcher(folder: folder.notes) { urls in
                reported.withLock { $0.formUnion(urls.map(\.lastPathComponent)) }
            })

        try Data("hello".utf8).write(to: folder.notes.appending(path: "Watched.md"))

        #expect(await eventually { reported.withLock { $0.contains("Watched.md") } })
        withExtendedLifetime(watcher) {}
    }
}
