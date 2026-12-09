---
paths:
  - "UITests/**"
---

# Writing UI tests

Moved verbatim from CLAUDE.md on 2026-12-01 (the owner's choice): they load when a session touches the UI tests.
Running them (quit the installed Leaf first, `scripts/install.sh` after) stays in CLAUDE.md.

- Launch with `-resetTestingSettings YES` (except a relaunch that checks remembered state) and `-welcomeShown YES`, with the Mac's text substitutions off, and restore the clipboard;
- never press global-looking shortcuts that other apps may own, and never open URLs (`XCUIApplication.open`, `open`): LaunchServices starts extra copies of Leaf; use `-testingLinks`;
- never type non-ASCII (`typeText`): it switches on the "Unicode Hex Input" layout and leaves it in the owner's input sources; put the text on `NSPasteboard` and press ⌘V. Typing goes through the active keyboard layout: switch to ABC with `TISSelectInputSource` before a run that types, and put the owner's back after;
- open the leaf's menu only through `chooseFromStatusMenu` (its items exist while it is closed: wait for `isHittable`, click by coordinate); scope queries for menu bar items to the status item, since main-menu items get identifiers from their selector names. It only shows a hidden sheet: with the sheet up, the click on the status item hides it as an outside click and Show Sheet brings it back. Hide with Esc (a card over the note takes the first Esc);
- Settings are a lazy stack (scroll a card into view before looking for its controls), and a `Text` given an `accessibilityLabel` shows it as the static text's `value`, not its `label`;
- to act while an encryption turn runs, launch with `-testingTurnDelay <seconds>` (testing runs only): each turn then pauses with editing off, and the editor's accessibility label reads `Encryption turn` until it goes on; wait for that label, never sleep (`assertTypingIsRefused`);
- they need the owner to authenticate Automation Mode; when that times out, check flows by hand with System Events (see memory notes).
