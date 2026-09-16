// swift-tools-version: 6.2
// SPDX-License-Identifier: PolyForm-Noncommercial-1.0.0
// Copyright (c) 2026 <OWNER>

import PackageDescription

let package = Package(
    name: "Leaf",
    platforms: [.macOS(.v15)],
    products: [
        .library(name: "LeafCore", targets: ["LeafCore"])
    ],
    targets: [
        .target(name: "LeafCore"),
        .testTarget(name: "LeafCoreTests", dependencies: ["LeafCore"]),
    ]
)
