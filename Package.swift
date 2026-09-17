// swift-tools-version: 6.2
// SPDX-License-Identifier: PolyForm-Noncommercial-1.0.0
// Copyright (c) 2026 <OWNER>

import PackageDescription

let package = Package(
    name: "Leaf",
    platforms: [.macOS(.v15)],
    products: [
        .library(name: "LeafCore", targets: ["LeafCore"]),
        .library(name: "MarkdownEngine", targets: ["MarkdownEngine"]),
        .library(name: "Editor", targets: ["Editor"]),
        .library(name: "Search", targets: ["Search"]),
    ],
    targets: [
        .target(name: "LeafCore"),
        // Writes a note in a loop; the crash tests kill it with SIGKILL. Not shipped.
        .executableTarget(name: "LeafCrashWriter", dependencies: ["LeafCore"]),
        .testTarget(name: "LeafCoreTests", dependencies: ["LeafCore", "LeafCrashWriter"]),
        .target(name: "MarkdownEngine"),
        .testTarget(name: "MarkdownEngineTests", dependencies: ["MarkdownEngine"]),
        .target(
            name: "Editor", dependencies: ["MarkdownEngine"], swiftSettings: [.defaultIsolation(MainActor.self)]),
        .testTarget(
            name: "EditorTests", dependencies: ["Editor", "MarkdownEngine"],
            swiftSettings: [.defaultIsolation(MainActor.self)]),
        .target(name: "Search", dependencies: ["LeafCore"]),
        .testTarget(name: "SearchTests", dependencies: ["Search"]),
    ]
)
