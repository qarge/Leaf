// SPDX-License-Identifier: PolyForm-Noncommercial-1.0.0
// Copyright (c) 2026 qarge

import Foundation
import Testing

@testable import LeafCore

/// Whether the app that opens a link comes to the front, from its own Info.plist (PROGRESS item 26).
@Suite struct AppBundleTests {
    let folder: TemporaryFolder

    init() throws { folder = try TemporaryFolder() }

    /// An app bundle with only an Info.plist, in a folder of its own.
    private func app(_ info: [String: Any]) throws -> URL {
        let app = folder.url.appending(path: "\(UUID().uuidString)/Fake.app")
        let contents = app.appending(path: "Contents")
        try FileManager.default.createDirectory(at: contents, withIntermediateDirectories: true)
        let plist = try PropertyListSerialization.data(
            fromPropertyList: info.merging(["CFBundleIdentifier": "test.\(UUID().uuidString)"]) { a, _ in a },
            format: .xml, options: 0)
        try plist.write(to: contents.appending(path: "Info.plist"))
        return app
    }

    @Test func anAppThatSaysItRunsInTheBackgroundNeverComesForward() throws {
        #expect(AppBundle.isBackgroundOnly(at: try app(["LSBackgroundOnly": true])))
        #expect(AppBundle.isBackgroundOnly(at: try app(["LSBackgroundOnly": "1"])), "written as a string")
    }

    @Test func anyOtherAppComesForward() throws {
        #expect(!AppBundle.isBackgroundOnly(at: try app([:])))
        #expect(!AppBundle.isBackgroundOnly(at: try app(["LSBackgroundOnly": false])))
        #expect(!AppBundle.isBackgroundOnly(at: try app(["LSUIElement": true])), "a menu bar app may show a window")
        #expect(!AppBundle.isBackgroundOnly(at: URL(filePath: "/nowhere/Gone.app")), "unknown: as before")
    }
}
