// swift-tools-version: 6.2
// SPDX-License-Identifier: PolyForm-Noncommercial-1.0.0
// Copyright (c) 2026 <OWNER>

// Throwaway spike for ADR-0003. Not part of the app; delete once the Editor module has its own benchmarks.

import PackageDescription

let package = Package(
    name: "TextKit2Spike",
    platforms: [.macOS(.v15)],
    targets: [
        .executableTarget(name: "TextKit2Spike", swiftSettings: [.defaultIsolation(MainActor.self)])
    ]
)
