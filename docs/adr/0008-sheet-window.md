# ADR-0008: The sheet is a non-activating NSPanel

**Status:** Accepted, 2026-09-16

## Context
The sheet must appear in under 100 ms above every window, including full-screen apps and on every Space, without bringing the whole app forward, and hide just as fast when Esc is pressed.

## Decision
- An `NSPanel` subclass with style `[.nonactivatingPanel, .titled, .resizable, .fullSizeContentView]`, level `.floating`, `collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary]` and `canBecomeKey = true`.
- Created once at launch and never closed. Show is `orderFrontRegardless()` + `makeKey()`, and hide is `orderOut(nil)`. An `OSSignposter` interval `ShowSheet` measures the show time.
- Frame persistence uses `setFrameAutosaveName`.
- The app does not activate, so the main menu does not see key events. The panel forwards unhandled key equivalents to `NSApp.mainMenu`, which keeps standard editing shortcuts working.
- Esc arrives as `cancelOperation:` through `NSTextViewDelegate.textView(_:doCommandBy:)`. It flushes the autosave and hides the panel.
- Menu bar: `NSStatusItem`. Dock icon toggle: `NSApp.setActivationPolicy(.regular/.accessory)` with `LSUIElement` in Info.plist. Launch at login: `SMAppService.mainApp`.
- Settings is a plain `NSWindow` hosting a SwiftUI view, because an accessory app cannot reliably open a SwiftUI `Settings` scene from AppKit.
- The "Hide from screen sharing" option (Stage 2) sets `sharingType = .none`. The UI labels it best effort, because ScreenCaptureKit on recent macOS can ignore it.

## Amendment, 2026-09-22
- The style mask also has `.closable` (`[.nonactivatingPanel, .titled, .closable, .resizable, .fullSizeContentView]`); the close button stays hidden, and closing hides the sheet (`windowShouldClose` returns `false`).
- Settings, the keyboard cheat sheet, the gallery and the welcome tour are all views inside the sheet now, at the owner's request (everything stays in the sheet); there is no separate Settings window.
- "Hide from screen capture" also covers the suggestion list and the sheet's alerts.

## Consequences
- Emoji picker, IME, Services and VoiceOver behavior inside a non-activating panel must be checked by hand each stage.
- XCUITest cannot press a Carbon global hotkey, so UI tests use the menu bar item that triggers the same action.
