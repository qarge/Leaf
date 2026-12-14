# ADR-0007: Global hotkeys with KeyboardShortcuts

**Status:** Accepted, 2026-09-16

## Context
Leaf needs several user-configurable global shortcuts, a recorder UI in Settings and correct key names for non-US layouts, Russian in particular. The sheet must appear instantly.

## Decision
Use [KeyboardShortcuts](https://github.com/sindresorhus/KeyboardShortcuts) (MIT), pinned to 3.1.0 by its commit (`772133d`, since 2026-12-14, so a moved tag cannot change it). It uses Carbon `RegisterEventHotKey`, which needs no Accessibility permission, provides a SwiftUI recorder and stores shortcuts in `UserDefaults`.

The default for "Show/Hide Sheet" is **⌥Space** (changed from ⇧⌘Space at the owner's request, 2026-09-19). It avoids the macOS defaults ⌘Space (Spotlight), ⌥⌘Space (Finder search), ⌃Space and ⌃⌥Space (input sources) and ⌃⌘Space (emoji viewer). It takes ⌥Space away from typing a non-breaking space in apps.

## Consequences
- One bundled dependency, listed in THIRD_PARTY_NOTICES.md.
- Writing our own would take more than 300 lines for registration, the recorder and keyboard-layout handling. That is not worth it.
- Some apps use ⌥Space themselves. Users can rebind it.
