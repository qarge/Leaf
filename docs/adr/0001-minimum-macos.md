# ADR-0001: Minimum macOS 15 Sequoia

**Status:** Accepted, 2026-09-16

## Context
Leaf needs `@Observable` (macOS 14+), a mature TextKit 2 in `NSTextView`, `SMAppService` (macOS 13+) and a recent SwiftUI for the gallery and settings. The owner suggested macOS 14+. Development happens on macOS 27 with Xcode 27. The MVP is expected in 2027.

## Decision
The deployment target is **macOS 15.0**.

## Consequences
- By the MVP, Apple no longer ships security updates for macOS 14, and GitHub retires the oldest macOS runners first. Supporting 14 would add a CI job and a TextKit 2 behavior matrix for few users. The only Macs that run 14 but not 15 are the MacBook Air 2018–2019.
- Available without `#available` checks: `NSAttributedString.Key.textHighlight`, which suits `==highlight==`, Writing Tools integration in `NSTextView` and the current SwiftUI window APIs.
- Lowering the target to 14 later is cheap as long as we avoid 15-only APIs in core paths, or wrap them in `#available`.
