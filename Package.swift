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
    ],
    targets: [
        .target(name: "LeafCore"),
        // Writes a note in a loop; the crash tests kill it with SIGKILL. Not shipped.
        .executableTarget(name: "LeafCrashWriter", dependencies: ["LeafCore"]),
        .testTarget(name: "LeafCoreTests", dependencies: ["LeafCore", "LeafCrashWriter"]),
        .target(name: "MarkdownEngine"),
        .testTarget(name: "MarkdownEngineTests", dependencies: ["MarkdownEngine"]),
    ]
)
