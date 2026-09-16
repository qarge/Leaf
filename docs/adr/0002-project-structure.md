# ADR-0002: SwiftPM package for logic, XcodeGen for the app

**Status:** Accepted, 2026-09-16

## Context
Logic has to be testable without UI, and `swift test` should work without an Xcode project. The app itself needs an Xcode target for:
- the app bundle, Info.plist, entitlements and Hardened Runtime;
- XCUITest;
- the future Share Extension and App Intents metadata processing;
- code signing.

Hand-edited `project.pbxproj` files cause merge conflicts, and humans and AI sessions both edit them unreliably.

## Decision
- A single `Package.swift` at the repository root with one library target per module (`LeafCore`, later `MarkdownEngine`, `Editor`, `Search`) and Swift Testing test targets. **Modules are created only when they get code.**
- The app target (`App/`) and UI tests (`UITests/`) are described in `project.yml` and generated with **XcodeGen** (MIT, a dev tool that is not shipped). `Leaf.xcodeproj` is git-ignored.
- Swift 6 language mode with strict concurrency everywhere. UI code is `@MainActor`, and logic uses `Sendable` values and actors.
- Third-party packages used by the app are pinned to exact versions in `project.yml`.

## Consequences
- Contributors need `brew install xcodegen` and must run `xcodegen generate` after pulling changes to `project.yml`.
- Project changes are reviewable YAML diffs.
- The generated project references the root package as a local package, so edits to `Sources/` are picked up directly.
