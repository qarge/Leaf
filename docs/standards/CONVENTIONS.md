# Code conventions

How Leaf's Swift is written: one way for each kind of task. The owner chose these rules in the interview of 2026-10-28
(phase 2 of the [cleanup](../audit/CLEANUP-2026-10-27.md)), from the variants the
[inventory](../audit/INVENTORY-2026-10-27.md) found. Where the owner left the detail to Claude, the rule is marked
**(C)**: it is Claude's choice, made by the Swift API Design Guidelines where they speak and otherwise by the variant
that changes the least code, and a (C) rule chosen for another reason gives it. The mark covers the sentence, row or
bullet it ends, or the whole rule when it is in the rule's title. A (C) rule applies like any other until the owner
changes it.

- **Scope.** `Sources/`, `App/`, `Tests/`, `UITests/` and `Package.swift`. Not `Sources/Editor/EmojiData.swift`
  (generated) or `Spikes/` (throwaway).
- **Other documents.** Formatting is swift-format's (`.swift-format`, linted `--strict` in CI) and is not repeated here.
  The look, the components and the UI's words are in [DESIGN_SYSTEM.md](DESIGN_SYSTEM.md). Storage invariants and the
  rules of the editor's architecture are in [CLAUDE.md](../../CLAUDE.md) and [ARCHITECTURE.md](../ARCHITECTURE.md);
  nothing here weakens them.
- **Ids.** Each rule has an id (CV-n.m) for the drift report and the backlog. A rule is checked by reading the code;
  `scripts/check-design.sh` checks the ones a script can, names the rule in each finding and fails CI on any; four
  swift-format rules check others (CV-15.1).
- **Examples.** "Do" and "Don't" come from this code base. A "Don't" is quoted as the code stood before the cleanup
  (`b63dfe8`, its files and lines too), and so are the copies in §14's last column.
- **Changing a rule** changes this document first, then the code.
- **Renames.** A rename this document asks for also renames the identifier where CLAUDE.md, ARCHITECTURE.md or an ADR
  names it, in the same commit, so their rules keep pointing at the code (`sheetShown`, `Backups.isInside`,
  `GlassSegments`, `Accent`).

Contents: [1. Files](#1-files) · [2. Inside a type](#2-inside-a-type) · [3. Naming](#3-naming) · [4. Access
control](#4-access-control) · [5. Errors](#5-errors) · [6. After a failure](#6-after-a-failure) · [7.
Concurrency](#7-concurrency) · [8. Logging](#8-logging) · [9. Comments](#9-comments) · [10. Constants](#10-constants) ·
[11. SwiftUI](#11-swiftui) · [12. Localized strings](#12-localized-strings) · [13. Tests](#13-tests) · [14. One helper
per task](#14-one-helper-per-task) · [15. Lint](#15-lint)

## 1. Files

**CV-1.1 A file is named after its main type and holds it.** Private helpers used only by that type (small views,
extensions, enums) live beside it. A type that another file uses has its own file, unless DESIGN_SYSTEM.md §3.1 lists
it with others in one file: such a family stays in that file (the owner's choice, 2026-10-29). A test file may hold
several suites on its one subject **(C)**.

- Do: `NoteNaming.swift` holds `enum NoteNaming`; `InkSymbol.swift` holds `InkSymbol` and its private `Ink`, which
  nothing else uses.
- Don't: `ImportView.swift` holding `ImportModel`, `AppleNotes`, `ImportChooser` and `ImportMessageCapsule`;
  `AppDelegate.swift` holding `Preferences`, `Theme`, `Log`, `SheetEdge`, `SheetOpening` and `SheetPlacement`;
  `FindBarView.swift` holding `EditorToolbar` and `EditorToolbarModel`.

**CV-1.2 An `@Observable` model has its own file, `…Model.swift`,** even when one view uses it.

- Do: `GalleryModel.swift` with `final class GalleryModel`.
- Don't: `GalleryModel` inside `GalleryView.swift`; `LockModel` inside `EncryptionViews.swift`; `NoteInfoModel` inside
  `OutlineView.swift`.

**CV-1.3 A type split by part** lives in `Type+Part.swift` files, one `extension` of the type per file (plus the
conformances that part needs, CV-2.3) with a `///` that says what the part does. Stored properties stay in the type's
body, which Swift requires. A member another part uses is internal, the rest private (CV-4.1).

- Do: `SheetController+Notes.swift`, with `/// The note in the sheet: opening, switching, saving and merging, new notes,
  back and forward.` above its extension.
- Don't: `SheetController+SelfDelete.swift` without a doc comment on its extension, and with an `ActionMenu.Item`
  extension in front of it.

**CV-1.4 One extension of a type for one concern, in one file.** An extension of a type Leaf does not own lives in the
file of the one component that uses it; when several files use it, in `Type+Topic.swift` **(C)**, unless
DESIGN_SYSTEM.md §3.1 names its file (`Surfaces.swift`). `Font`'s extension lives with `Look` in `Look.swift`.

- Do: the `KeyboardShortcuts.Name` names and their rules in one file.
- Don't: `KeyboardShortcuts.Name` extended in `AppDelegate.swift` (:14-111) and again in `ShortcutChecks.swift`
  (:11-58); `extension View` in three blocks of `GlassControls.swift`.

**CV-1.5 `App/GlassControls.swift` is split by component,** one file per row of [DESIGN_SYSTEM.md
§3.1](DESIGN_SYSTEM.md#31-the-list), with `Look` and `Font` in `Look.swift`. The rest goes where its users are **(C)**:
`DropdownMenus` into `Dropdowns.swift`; `ViewAnchor` and `AnchorView`, which place the menus of More, the outline and a
note, into `Menus.swift`; `Accent`, `OutlineColor` and `NoteColor.swatch` into `Look.swift`; `sheetDidHide` into
`Notification.Name+Sheet.swift` (CV-1.4).

## 2. Inside a type

**CV-2.1 Members come in a fixed order:**

1. nested types, private ones too;
2. static constants, private ones too;
3. stored properties, all together: in a view, `@Environment` first, then the inputs (`let`, plain `var`, `@Binding`,
   `@Bindable`) in any order, since their order is the memberwise initializer's, then `@State`, `@FocusState` and
   `@AppStorage` in that order;
4. `init`;
5. `body`, then the rest of the type's API (its non-private members);
6. private members.

A computed property sits with the members it serves, even a private one (the one exception to step 6). In a type with
MARK groups (CV-2.2), steps 5 and 6 are grouped by topic instead, each group holding its topic's members; steps 1 to 4
stay at the top.

- Do: `SoftSegments`: its `Segment` type, then the stored properties, then `body`, then the private helpers.
- Don't: `SheetController.slidingOut` (:597) and `spotlightWasOn` (:707) among the methods; a `@State` in the middle of
  the `@AppStorage` list (`SettingsView.swift:26`); `MarkdownEditor`'s stored properties and static constants spread
  over its sections; `HTMLToMarkdown`'s nested types at the end.

**CV-2.2 `// MARK: Title` heads each group** of a type whose body is longer than 150 lines, and each extension in a
file that has more than one. Never `// MARK: -`. The title says what the group does ("Toolbar", "Menus", "Pictures"),
and a member sits under the heading that names it.

- Do: `// MARK: Tables`, `// MARK: Resizing pictures` and `// MARK: Code blocks` in `MarkdownEditor`.
- Don't: no MARK in `GalleryView.swift` (1716 lines); `fontChoices` under "Backups" (`SettingsView.swift:479`); the
  "Emphasis" MARK above a picture's size in `InlineParser.swift`.

**CV-2.3 A role the type plays for another type is its own extension,** headed by a MARK with the protocol's name: a
delegate, a data source, `NSMenuItemValidation`. A protocol that says what the type is or what its values are (`View`,
`ButtonStyle`, `Error`, `Sendable`, `Codable`, a raw type) stays in the declaration.

```swift
// MARK: NSWindowDelegate

extension SheetController: NSWindowDelegate { … }
```

- Don't: `NSWindowDelegate` in `SheetController`'s class header with a MARK section inside the class.

## 3. Naming

**CV-3.1 A Boolean reads as an assertion about its subject:** `is`, `has`, `can` or `should`, or a verb in `-s` for a
behaviour. This holds for properties, parameters, locals and labelled tuple elements. A stored key (user defaults,
frontmatter, a Codable field on disk: the journal's `RecoveryEntry`, a backup's `Manifest`) keeps its string: renaming
a property never renames its key, and a Codable one keeps it through `CodingKeys`.

- Do: `isOpen`, `hasUnsavedChanges`, `showsMarkdownSource`, `asksFirst`, `holdsKeyValuePairs`.
- Don't: `pinned` → `isPinned`, `sheetShown` → `isSheetShown`, `busy` → `isWorking` (CV-3.2), `raised` → `isRaised`,
  `dimmed` → `isDimmed`, `selectionShown` → `isSelectionShown`, `focusMode` →
  `isFocusModeOn`, `NoteSummary.encrypted` → `isEncrypted`.

**CV-3.2 One word per idea:** SwiftUI's word where it has one, otherwise the word in this table.

| Idea | Name | Not |
|---|---|---|
| the chosen one | `isSelected`; a binding of the choice `selection` | `chosen`, `selected`, `isHere`, `isChosen`, `current` (as a flag) |
| kept pressed while what it opened shows **(C)** | `staysPressed` | `isActive` |
| under the pointer | `isHovered` | `pointed`, `hovering`, `hovered`, `accessoryHovered` → `isAccessoryHovered` |
| an SF Symbol parameter | `systemImage` | `icon`, `symbol`, `systemName` (also in `InkSymbol`) |
| the text a control shows | `title` (`LocalizedStringKey` or `Text`) | `words`, `name` |
| what VoiceOver says of a control or an item that shows no text, or needs other words than it shows **(C)** | `label` | `name`, `hint` |
| a line under it | `detail` | |
| a callback the caller passes | `on<Event>`: `onDismiss`, `onBack`, `onCancel` | `close`, `onClose`, `onHide` |
| the method that closes it | `dismiss()` | `close()` |
| work in progress | `isWorking` | `busy` |
| a note's picture (`![…](…)`) **(C)** | `picture` | `image` (that is the decoded `NSImage` or `CGImage`) |
| the outside-click decider **(C)** | `decide(_:)` | `menuEvent`, `dropdownDecision` |

**CV-3.3 Type names say what the type is.**

- A screen, a mode of the sheet, or a card over one ends in `View`: `FontChooser` → `FontChooserView`, `BackupList` →
  `BackupListView`, `EncryptCard` → `EncryptCardView`, `ImportChooser` → `ImportChooserView`.
- A small reusable control or mark has no suffix: `KeyCombo`, `IconTile`, `InkSymbol`, `RoundCheck`.
- An `@Observable` class ends in `Model`: `StickyTitle` → `StickyTitleModel`, `Accent` → `AccentModel`. A model is
  top-level, not nested: `TableControls.Model` → `TableControlsModel` **(C)**.
- Soft UI controls start with `Soft`: `GlassIconButton` → `SoftIconButton`, `GlassTextButton` → `SoftTextButton`,
  `GlassSegments` → `SoftSegments`, `GlassSlider` → `SoftSlider`. The names DESIGN_SYSTEM.md §3.1 keeps stay:
  `NumberField`, `TextArea`, `ChoiceDropdown`, `RoundCheck`. `Glass` names only glass: `glassSurface(in:)`.
- Don't shadow a system name **(C)**: `private enum Menu` (GalleryView) → `MenuKind`; `ExternalProgram.Result` →
  `ExternalProgram.Output`; `DropdownMenus.Menu` → `DropdownMenus.Entry`.

**CV-3.4 Namespaces and results (C).**

- A caseless enum that groups static functions on one subject is named for it as a noun: `Attachments`, `Backups`,
  `NoteNaming`, `SelfDelete`. The rules of one Markdown construct are `…Syntax` (`TagSyntax`, `ReminderSyntax`); a
  parser or lexer is `…Parser` or `…Lexer`. `enum HTML` → `HTMLRenderer`, as its file is named.
- A value read from text is made by an initialiser (`NoteText(parsing:)`, `LeafLink(_:)`); a caseless enum offers a
  static verb (`BlockParser.parse`, `HTMLToMarkdown.convert`).
- The summary of a batch operation is a `…Report` (`Importer.Report`, `Backups.RestoreReport`); an enum of how something
  ended is an `…Outcome` (`RecoveryOutcome`).

**CV-3.5 Verbs (C).**

- `show…` puts a screen or a mode into the sheet; `display(_:)` loads a note into the editor; `present…` puts an alert
  or a card over the sheet; `toggle…` switches between two states.
- `report…Error` presents a failure (through `presentAlert`). Two names keep the verb `show`: `show…Alert` for a notice
  that is not a failure (`showNotificationsOffAlert`), and `showInFinder`, Finder's own command.
- `load()` reads for the first time, `reload()` reads again; no `refresh()` for a read (`FontChooserModel.refresh()` →
  `reload()`).
- A member without side effects is a noun phrase (`pictureURL(for:in:)`, `tableCaret(at:)`); a command is a verb phrase
  (`placeTableButton()`); `handle…(_:) -> Bool` returns whether it handled the event. `EditCommands` functions are pure
  but named for the key or command they answer (below).
- A menu action is named as the menu shows the command (`showGallery()`): its selector is also the menu item's
  accessibility identifier, which UI tests use, so menu actions are never renamed for style. The `SheetController`
  method it calls is named for what it does (`toggleGallery()`).
- One name, one job: `carryOut(_:)` in `LeafIntents` and in `SheetController+Links` → `carryOutIntent(_:)` and
  `followLink(_:)`; `restore` for the trash and for a backup → `restoreFromTrash(_:)` and `restoreBackup(_:)`.
- An `EditCommands` function is named for the key or command it answers: `newline` (Return), `indent` (Tab), `tableTab`
  (Tab in a table), `tableRow` (Return in a table), `tableSplit` (⇧Return in a table), `toggleWrap` (⌘B, ⌘I, ⌘⇧X, ⌘⇧H),
  `insertLink` (⌘K), `remind` (Remind Me). One that only reads ends in `Query` (`shortcodeQuery`, `tagQuery`).
  `replacing(_:with emoji:)`, which also completes wiki links and tags, → `completing(_:with:)`; `imageWidth` →
  `pictureWidth` (CV-3.2).

**CV-3.6 A position in the text (C).** A line's index is labelled `inLineAt:`, whatever the function returns about that
line; one that must be a particular line names that line: `openingFenceAt:`. A UTF-16 location that picks a line is
labelled `containing:`.

- Do: `pictureFrames(inLineAt:)`, `toggleTask(inLineAt:)`, `codeBlockText(openingFenceAt:)`, `line(containing:)`.
- Don't: `tableColumns(forLineAt:)`, `currentCopyLabel(forLineAt:)`, `sidewaysExtent(ofLineAt:)`, `fenceLine:`.

**CV-3.7 A setting's Boolean accessor takes its prefix** (CV-3.1) **(C)**. Other accessors keep their names: each
reads its key, so a search for the key finds it.

- Do: `isWelcomeShown` for the key `welcomeShown`.
- Don't: `welcomeWasShown`.

**CV-3.8 No abbreviations** except `url`, `id`, `x`, `y`, acronyms that are words of their own (`HTML`, `PNG`, `PDF`,
`UTF8`, `UTF16`), a loop's `i` and `j`, and the two sides of a comparison or an operator (`lhs`, `rhs`, `a`, `b`) **(C)**.

- Don't: `fd` → `descriptor`; `b`, `o`, `t` in `TextMerge` → `base`, `ours`, `theirs`.
- The one exception: `c`, the UTF-16 buffer in MarkdownEngine's parsers, declared once per parser with a comment that
  says what it is.

## 4. Access control

**CV-4.1 Every declaration has the narrowest access that compiles.** `private` by default; `fileprivate` only where
another declaration in the same file needs the member and `private` cannot reach it, with a comment that says so;
`internal` only when another file uses it; `public` only for what another module uses. In `SheetController`'s parts,
internal means another part uses it.

- Do: `presentAlert` and `showInFinder` internal, so the Export and Links parts use them (CV-6.5, CV-14).
- Don't: `openEncryptCard` (SheetController+Encryption), `openWikiLink` (SheetController+Links) and `topAligned`
  (SheetController) internal though only their own file uses them; `WelcomeBackdrop` internal though only
  `WelcomeView.swift` uses it.

**CV-4.2 What a model works out itself is `private(set)`,** changed through the model's methods: results, counts,
errors. State a view edits through a binding (a text field, a toggle) may be `var` (the owner's choice, 2026-10-30).
Checked by reading: a script cannot tell the two apart.

- Do: `FindModel`'s `query`, `replacement`, `isReplacing` and `isRegularExpression` stay `var`, bound to the find bar's
  fields and toggles; its `current`, `total` and `isBroken` are `private(set)`.
- Don't: `FindModel`'s `current`, `total` and `isBroken` settable (`FindBarView.swift:14-16`); `LockModel`'s `problem`,
  set by its view (`EncryptionViews.swift:199`).

**CV-4.3 In the package modules (C),** a reference type's read-only state is `public private(set)`; a value type's
stored properties may be `public var` (a caller changes only its own copy). A public struct that other modules make has
an explicit `public init`; one they only read has none.

- Do: `public private(set)` in `MarkdownEditor` and `Autosaver`.

**CV-4.4 Helpers have one level.** The same helper is not written internal in one file and private in another.

- Don't: internal `ascii`, `isSpaceOrTab`, `isDigit` (`BlockParser.swift:348-351`) beside private copies
  (`InlineParser.swift:432-434`).

**CV-4.5 In tests,** helpers are `private`, except the shared ones of CV-13.6. A suite's fixtures (its stored properties)
and its `@Test` functions need no access word: nothing else can reach them in any sense that matters **(C)**.

## 5. Errors

**CV-5.1 A function says how it ended by what it returns.**

- `throws` when a failure has a reason the caller shows or logs (I/O, a bad password, a refused save).
- An optional when "nothing" is a normal answer with no reason: not found, not applicable. An `EditCommands` command
  returns nil when it does not handle the key pressed.
- `Bool` when the answer is whether it acted, not whether it failed: `deleteIfBlank` returns whether it deleted and
  throws when it could not.
- `Result` only where a callback cannot throw **(C)**.
- Don't: an optional that hides an I/O failure (`storePicture` in SheetController+Notes returns nil for a failed write).

**CV-5.2 Error types.** An error is an `enum …Error: Error, Sendable` at the top level of its module; one the user can
see also conforms to `LocalizedError`. A system error passes through unchanged and never stands for a case of Leaf's
own.

- Do: `NoteStoreError`, `NoteCipherError`, `ExportError`, `FontLibraryError`.
- Don't: the nested `Backups.BackupError` → `BackupError`; structs without the suffix: `ExternalProgram.TimedOut` →
  `ExternalProgramError.timedOut`, `ScriptFailed` → `AppleNotesError.scriptFailed`, `NotSavedFirst` →
  `BackupError.notSavedFirst`, `SaveFailed` in AutosaverTests → `TestError.saveFailed`; a `CocoaError` thrown to mean
  "no store" (SheetController+Gallery); a raw `CFError` (FontLibrary). LeafCore's error enums without `Sendable`.
- The app's `SheetError` carries failures only. A notice that is not one ("The notes are in All Notes") is its own type
  **(C)**.

**CV-5.3 `try?` only where a failure changes nothing** for the notes or the person: removing Leaf's own temporary or
leftover files, an optional cache, a file attribute. Unless it removes Leaf's own temporary or leftover files, a
comment after it or right above it says why the failure is harmless. Never on a read that decides whether to overwrite
(`NoteStore.existingData`), never on a write of typed text, never in an action the person started.

```swift
try? FileManager.default.removeItem(at: partial)  // our own unfinished backup; the next run retries
```

**CV-5.4 Catching a specific error (C):** `catch FontLibraryError.notAFont` for a case, `catch is ExternalProgramError`
for a type, `catch let error as BackupError` to use it. Not `error is` or `case … = error` after a general catch.

**CV-5.5 Traps and unwraps.** `preconditionFailure("…")` with the reason for a state the code makes impossible;
`fatalError` only in an `init(coder:)` that is never called. No `!` force unwrap, no `as!`, no `try!`, in the app, the
modules or the tests: a `guard` that returns, throws or reports, or `preconditionFailure` with the reason; in tests
`try #require`. A declared `T!` (an implicitly unwrapped optional) counts as a force unwrap, with the same exceptions as
`!` (the owner's choice, 2026-10-29). swift-format checks both outside the tests (CV-15.1); it skips
every file that imports `Testing` or `XCTest`, so in the tests they are checked by reading.

- Don't: `MarkdownEditor.swift:1557-1559`, `ReminderPreset.swift:13`, `Export.swift:130` (`as!`),
  `NotesPassword.swift:57`.

**CV-5.6 Return values** are documented as CV-9.6 says, never twice: not a summary that says "Returns whether…" or
"Answers…" and a `- Returns:` that says it again **(C)**.

**CV-5.7 A coordinated file operation carries its errors out through a helper (C),** not by hand: reading through
`NoteStore.coordinatedRead` and `Backups.coordinated(reading:)`, moving through `coordinatedMove`, writing and deleting
through one `coordinated(writing:options:)` in LeafCore that NoteStore and Backups share.

- Do: `NoteStore.coordinated(writing:options:)` for every write and every delete, in `Backups` too.

## 6. After a failure

What the person sees when something did not work. The owner's ladder:

**CV-6.1 An action the person started fails → an alert,** through `presentAlert` (the `report…Error` helpers). On a
screen that has its own message line for that action (Settings, backups, import, encryption, the font chooser), a
`MessageLine` there instead ([DESIGN_SYSTEM.md](DESIGN_SYSTEM.md#37-messages-and-empty-states)).

**CV-6.2 Background work fails → a log line** (CV-8). Background work is what runs without the person asking (a click,
a key, a menu item): Spotlight, reminders, self-deleting notes, folder watching, the daily backup. It shows an alert
only when typed text is at risk (an autosave that cannot write), with one exception.

- Do: a reminder that cannot be shown is logged, nothing more (`ReminderClock.swift:127`).
- The exception (the owner's, 2026-10-30): a daily backup that fails is logged and also said once a day, in an alert
  the next time the sheet opens, naming the folder that could not be read and saying no backup was made
  (`BackupModel.failureToShow`). A backup is whole or none, so one folder Leaf cannot read stops every one; a log line
  alone would leave the person trusting backups that are not there.

**CV-6.3 `NSSound.beep()` only when a key does nothing where it was pressed,** as macOS does: no next match, no command
applies at the caret. Never for an operation that failed.

**CV-6.4 Never silent, logged once.** A change Leaf drops is logged and reported as CV-6.1 and CV-6.2 say. A failure is
logged where it is reported: `reportError` logs, so its caller does not.

- Don't: `StickyNoteWindow.change` dropping a pin or colour change without a word while the autosaver is busy; the log
  line in SheetController+Notes (:47) right before `reportError` (:48), which logs again.

**CV-6.5 Alerts and questions.**

- A question before a destructive or large action is a card in the sheet (`OverlayCard`,
  [DESIGN_SYSTEM.md](DESIGN_SYSTEM.md#34-cards-over-a-screen)).
- A failure, or a question while the sheet is hidden (a link followed from a sticky note, quitting), is an `NSAlert`
  through `presentAlert`, with `alertStyle = .warning`. `presentAlert` puts it on the sheet while the sheet is up,
  otherwise on its own, one at a time, started from `RunLoop.main.perform`; it sets `sharingType`, so no caller does. A
  question goes through `presentAlert` too, which hands back the answer **(C)**.
- Never run a modal alert inside a main-queue block or a main-actor task: it holds the main actor until answered. Never
  step aside (give the keyboard back to another app) with `NSApp.hide`: it hides the notes' own windows. The sheet
  activates `lastOtherApp`, the last other app that was active; an alert activates the app that was in front when it
  appeared.
- Don't: `NSAlert.beginSheetModal(for: panel)` in SheetController+Export and SheetController+Links (alerts of a sticky
  note's link go to the hidden sheet); `runModal()` inside `Task {}` for the quit alert (AppDelegate).

## 7. Concurrency

**CV-7.1 Default isolation is not written again.** The app target, Editor and EditorTests are main-actor by default, so
`@MainActor` is written there only where the compiler asks for it. LeafCore and MarkdownEngine set no default; their
actors and `Sendable` values are as [ARCHITECTURE.md](../ARCHITECTURE.md#concurrency-model) says.

- Don't: `@MainActor @Observable final class BackupModel` (and four more models), `@MainActor` on `ReminderClock`, `Task
  { @MainActor in … }` (SheetController+Notes, StickyNoteWindow).

**CV-7.2 Work off the main thread is a `@concurrent nonisolated func`,** both words written: with approachable
concurrency, on in the app only, a plain `nonisolated async` runs on the caller's actor. No `Task.detached`. A blocking
system call that needs a thread of its own (reading a process's pipes, CoreText's download callbacks) runs in a
continuation over `DispatchQueue.global()`, with a comment that says why.

- Do: `@concurrent nonisolated func summaries()` (NoteStore).
- Don't: `@concurrent` alone (SheetController+Notes, NotesPassword, Backups, ImportView, FontLibrary); `Task.detached`
  (SheetController+Notes, SheetController+NoteTools, MarkdownEditor); a plain `async static` that blocks
  (ExternalProgram).

**CV-7.3 Work started on the main thread, one way per purpose.**

| Purpose | Way |
|---|---|
| async work | `Task { … }` |
| on the next pass (a focus request, a layout pass), with a comment | `DispatchQueue.main.async` |
| after a delay | `Task { try await Task.sleep(for: …) … }`, never `asyncAfter` |
| what may wait inside the call for main-actor work: a modal alert, quitting | `RunLoop.main.perform` (in `presentAlert` and `SheetPanel.releaseKeys` only) |
| back on the main actor in a system callback that arrives on the main thread (observers on `.main`, timers, event monitors, animation completions) | `MainActor.assumeIsolated` |
| a repeating timer **(C)** | a `Timer` added to `RunLoop.main` in `.common` mode, so it also fires while a menu tracks |

- Don't: `DispatchQueue.main.asyncAfter` (AppDelegate.swift:414, MarkdownEditor.swift:1449); `Timer.scheduledTimer`
  (SheetController+Notes).

**CV-7.4 `[weak self]` in every escaping closure and every `Task` of a class** (controllers, windows, models). A strong
capture is allowed only with a comment that says why it must keep the object alive.

- Do: `Task { [weak self] in … }`.
- Don't: the `pendingLinks` closures (SheetController+Links) and `StickyNoteWindow.close()`'s task without a comment; a
  sticky note that must finish saving while it closes says so.

**CV-7.5 Observers keep their token (C).** A block-based `NotificationCenter` observer is stored and removed when the
object that holds it goes; a SwiftUI view uses `.onReceive`. No selector-based observers.

- Don't: `addObserver(forName:object:queue:)` with the token thrown away (six in the controllers,
  `TableControls.swift:53`); the selector observer in `MarkdownEditor` (:136-137).
- An `NSObject` subclass that can be freed off the main thread removes it in a plain `deinit`, the token
  `nonisolated(unsafe)` (`MarkdownEditor`): built with Xcode 26, its `isolated deinit` stops the program there.

**CV-7.6 After an `await`, check exactly what is about to be assigned.**

- In `SheetController`: the rules of CLAUDE.md (the store is still `self.store`, the note is still `note`,
  `autosaver.isIdle`), each check commented with the case it prevents.
- In a view: work that starts with the view runs in `.task(id:)`, so it is cancelled when the view goes or the id
  changes. A button's work is a method of the model; when it assigns after an `await`, it picks its way by CV-7.7 and
  checks before it assigns. Work that writes is never cancelled (the owner's choice, 2026-10-29). A view never starts a
  bare `Task` whose result it assigns.
- Don't: `SettingsView.swift:274-275`, `:323-324`, `BackupsView.swift:76-79` and the new notebook in
  `GalleryView.swift:1492-1503`, which assign after an await without a check.

**CV-7.7 One at a time (C).** What a newer request means picks the way:

- The newest wins (a newer request makes the running work useless): the object that runs the work keeps the running
  `Task`, cancels it before starting the next and checks `Task.isCancelled` after each await (as `SpotlightIndex`
  does).
- Every request runs, in order (each carries something that must not be lost: a `leaf:` link, a Shortcuts action,
  anything that writes): each new `Task` awaits the one before it, as `perform(_:)` does with `linkInProgress`. Never
  cancel one: a cancelled link's text never gets in.
- A burst becomes one rerun (a newer request asks for the same work again: reloads for outside changes): one flag for
  the running work and one for "again", as `reloadGalleryForOutsideChanges` does with `isGalleryReloading` and
  `shouldReloadGalleryAgain` (audit CP-12). Cancelling instead would start a folder scan per change.
- Don't: a guard flag before `DispatchQueue.main.async`.

**CV-7.8 Locks and `Sendable` (C).** State shared between threads is guarded by `OSAllocatedUnfairLock`, not `NSLock`:
it is the lock the code already uses, and unlike `Mutex` an escaping closure can capture it, as CoreText's callbacks
need. `@unchecked Sendable` and `nonisolated(unsafe)` only with a comment that says what keeps the value safe.

- Do: `FontLibrary.download` (:42).
- Don't: `NSLock` in `TestClock` (`LeafCoreTests/TestSupport.swift:53`).

## 8. Logging

**CV-8.1 Only the app logs.** LeafCore, MarkdownEngine and Editor return errors or state (`throws`, `Autosaver.onError`,
`failedPictures`, `FindMatches.isBroken`) and never write a log line.

**CV-8.2 One `Logger` per part of the app,** subsystem `"Leaf"`, in `enum Log`:

| Logger | Category | For |
|---|---|---|
| `Log.storage` | Storage | notes, saves, the journal, the folder, trash, archive, notebooks, import |
| `Log.sheet` | Sheet | the window, its modes, links, sticky notes, export, alerts |
| `Log.reminders` | Reminders | `ReminderClock`, notifications |
| `Log.spotlight` | Spotlight | `SpotlightIndex` |
| `Log.encryption` | Encryption | `NotesPassword`, Touch ID, sealing and opening notes |
| `Log.backups` | Backups | backups and restores |
| `Log.app` | App | launch, settings, shortcuts, services |

A line goes to the logger of the part that did the work. The signposts stay `OSSignposter(subsystem: "Leaf", category:
"Sheet")`. In zsh, `log` is a builtin: read the unified log with `/usr/bin/log`.

**CV-8.3 Wording and levels.** A failure is `error`, worded "Could not <verb> <object>: <error>". An event is `notice`,
one short sentence. `info` and `debug` only for what a check needs.

```swift
Log.storage.error("Could not save the note: \(error.localizedDescription, privacy: .private)")
```

- A step the person cancelled (Touch ID, a panel) is `info`, not `error` **(C)**.
- Don't: "Save failed: …", "Recovery failed: …"; the alert's title as the message (SheetController+Alerts);
  `String(describing: error)`.

**CV-8.4 Privacy.** Error descriptions, and anything that can hold a file name or text, are `privacy: .private`: file
names are note titles. Only fixed text is `.public`.

- Don't: the Touch ID error's code as `.public` (NotesPassword.swift:78).

**CV-8.5 `print`** only in LeafCrashWriter and the performance tests.

## 9. Comments

**CV-9.1 Every type and every non-private member has a `///`.** What a system protocol asks for (`body`,
`makeBody`, `makeNSView`, `errorDescription`, a delegate's method) needs none, and neither does an enum's case whose
name says it. A private member has one when its reason is not plain from its name. The first sentence says what it is or
does; the next say why, when that is not obvious. `AllPublicDeclarationsHaveDocumentation` checks the public ones
(CV-15.1), a delegate's methods too: a public one says what Leaf does there. In the tests, a suite, its fixtures and a
test whose name says all of it need none **(C)**.

- Don't: about 35 members of the `SheetController` parts without one (`SheetController.swift:546`,
  `SheetController+Gallery.swift:280`, `SheetController+NoteTools.swift:42`…), about a dozen in Editor
  (`MarkdownEditor.swift:243`, `DecoratedLayoutFragment.swift:27`, `Export.swift:15`…).

**CV-9.2 A comment describes the code as it is, in the present tense,** right above the code (or after it on the same
line). History only to say why it is not done another way. A comment never restates the code, and it changes in the same
commit as its code.

- Do: "Each symbol its own view, centred: the symbol effects' replace lined the two up by their edges, and the layout
  button's icon slid down and left as it changed." (InkSymbol)
- Don't: two summaries stacked or on the wrong member (`MarkdownEditor.swift:72-73` on `focusMode`, `containerRect`'s
  doc on `caretLineMiddle`), a stale one ("warnings under the shortcut", `SettingsView.swift:56`), the same sentence
  twice (`MarkdownEditor.swift:189`, `FindMatches.swift:25`), one that restates the code (`ImportView.swift:97`).

**CV-9.3 Where a decision came from** goes at the end of the sentence, in parentheses, in one of these forms: "(audit
CP-6)", "(review RV-4)", "(ADR-0012)", "(the owner's choice, 2026-09-29)", "(the owner's report, 2026-10-06)", "(the
owner's request, 2026-10-06)". Only the owner's choices, reports and requests carry a date. A review without an id, a
plan's task and a commit are not named: `git blame` leads to them, and the comment gives the reason itself **(C)**. A
design document is named by its ADR. Never in an `#expect` message.

- Don't: "Audit DS-7:" at the start, "(review)", "(review of Task 8)", "(the owner's choice of 2026-10-14)", "Review focus:" inside an
  `#expect` (`ReminderTests.swift:21`).

**CV-9.4 A deliberate shortcut is a `// ponytail:` note** that says what would replace it if it shows. No `TODO` or
`FIXME`.

**CV-9.5 Comment lines stay within 120 columns** like the code. A stored property's comment is a `///` above it, not a
trailing `//` **(C)**.

- Don't: `Menus.swift:100` (148 columns); `HTMLToMarkdown.swift:96` and `InlineParser.swift:13-15`, which mix
  both forms in one struct.

**CV-9.6 DocC fields** (`- Parameters:`, `- Returns:`, `- Throws:`) only when the summary does not already say it.

## 10. Constants

**CV-10.1 A number is named,** except 0, 1, 2 when it halves or doubles, and arithmetic on named values
(`width - knob`). Values of the look are tokens instead (CV-10.3). The name is a `static let` in the type that uses it
(a computed `static var` in a generic type, where Swift allows no stored one), with a `///` that gives the unit
(seconds, points, pixels, bytes, a count).

- Numbers that need no name **(C)**: one the Markdown grammar or a file format fixes, with a comment beside it that says
  so; the coordinates of a one-off drawing (Welcome's backdrop and pictures); the inputs and expected values of a test.
- Do: `SelfDelete.longestPeriod`, `PressInStyle.pressDepth`, `NoteCipher.defaultRounds`.
- Don't: `30 * 60` (SheetController+Notes), the history cap of 100 and the caret cap of 200, 400 ms
  (SheetController+NoteTools), the 1.5 s of the Copied label (MarkdownEditor) and of AppDelegate, the largest picture's
  520 and 2000, `max(40, …)` beside `smallestPicture = 40`, `0o644` three times.

**CV-10.2 A value several types share has one home** **(C)**: a day is one constant in LeafCore, not `86_400` in
BackupsView, SheetController+Notes and Backups.

**CV-10.3 Values of the look are tokens,** `Look`, `Font.leaf…` and `EditorLook`
([DESIGN_SYSTEM.md](DESIGN_SYSTEM.md#2-tokens)), not constants of a type. The exception is a component's own geometry
(the gallery's 160-point tile, `InkSymbol`'s timings, `IconTile`'s radius as a share of its size), which is a named
constant of that component.

**CV-10.4 Settings.** A key exists only as a `Preferences` constant; a default only as `Preferences.default…`, used
by every reader (`@AppStorage`, `Preferences`, Welcome).

- Don't: `NotesPassword.preferencesKey` outside `Preferences`; `"resetTestingSettings"` and `"testingLinks"` written
  inline (AppDelegate); `0.25` and `30` as literals beside `Preferences.default…`; `@AppStorage` declarations with
  literal defaults (`SettingsView.swift:42`, `:49`); Welcome repeating Settings' defaults (`WelcomeView.swift:19-23`).
- Testing arguments are named once, in `Preferences` **(C)**, and read through `Preferences.isTestingRun`, not written
  out again (`AppDelegate.swift:417`).

**CV-10.5 Frontmatter keys are constants in LeafCore** beside `NoteStore.ownKeys` **(C)**: no literal `"id"`,
`"created"`, `"pinned"`, `"color"` in NoteStore, NoteSummary or SelfDelete.

**CV-10.6 Characters (C).** MarkdownEngine's parsers test UTF-16 units with `ascii("x")`; other code compares
`Character`s or strings. "Space or tab" is one helper per module, not four spellings.

**CV-10.7 A coordinate space's name is a `static let`** of the view that names it (a computed `static var` in a generic
view), not the literal `"gallery"` four times **(C)**.

## 11. SwiftUI

**CV-11.1 A piece of a view's `body` is a `struct` or a computed property, never a function.** A `struct` when it has
its own state, takes parameters, or is used in more than one place; a computed `var … : some View` (with `@ViewBuilder`
when it branches) for a one-off piece without parameters. No `func … -> some View` for such a piece. A `View` extension
follows CV-11.2, and a protocol's own requirement (`makeBody`, `body(content:)`) is not a piece.

- Do: `MenuRow`, `KeyCombo`; `private var header: some View`.
- Don't: `ActionMenu.row(_:unfolded:indented:action:)`, `ColorLabelRow.button(_:chosen:content:action:)`,
  `DropdownLabel.label(named:)`.

**CV-11.2 Shared styling, one way per kind (C):** a `ButtonStyle` for how a button answers (`SoftButtonStyle`,
`PressInStyle`); a component `struct` for a drawn piece; a `View` extension only for a surface (`glassSurface(in:)`,
`softSurface(in:)`, `softInset(in:)`) or for the overlay that draws dropdown menus (`dropdownMenus()`, DESIGN_SYSTEM.md
DS-3.6); a `ViewModifier` only for a transition's states. A chain of modifiers written out twice becomes a component.

**CV-11.3 A model reaches a view one way for each case.** `@Bindable` when the view binds to it (`$model.query`); a plain
`let` when it only reads it, assigns to it or calls its methods; `@State` in the view that owns it. No `Binding(get:set:)` built in a view: the model offers the
binding or a method. Views and components read the accent through `Look`; only the accent chooser (`GradientSwatches`)
reaches the model, to change it **(C)**.

- Don't: `Binding(get:set:)` in TrashViews (:111), TableControls (:192) and GalleryView (:665); `AccentModel.shared`
  read in `SoftTextButton` (`SoftTextButton.swift:16`).

**CV-11.4 A model's callbacks** are `@ObservationIgnored var on<Event>: (…) -> Void` **(C)**; work that awaits is a
method of the model (CV-7.6), not an async closure the view awaits. Not an observed closure property (`TableControls`'
`var toggle`).

**CV-11.5 Settings in views** are `@AppStorage(Preferences.key, store: Preferences.store)`; models and controllers
read and write through `Preferences`. One key is read and written one way in a feature: when a view and its model both
need it, through the model, which reads and writes `Preferences` **(C)**. `notesFolderPath` uses the standard domain on
purpose: launch arguments land there (CLAUDE.md, "Working on the owner's Mac").

- Don't: `editorFont` read by `FontChooserModel` through `Preferences.store` and by its view through `@AppStorage`.

**CV-11.6 A view that takes the keyboard as it appears asks on the next pass** (`DispatchQueue.main.async` in
`onAppear`). Asked at once, the field is not ready and AppKit hands the keyboard to the first key view in the window,
which in Settings is the main shortcut's recorder: recording holds every Leaf shortcut off and takes the next ⌘ key as
the shortcut.

- Don't: `.onAppear { focused = true }` in the same pass (`GalleryView.swift:370`, `:1684`, `FindBarView.swift:171`,
  `WelcomeView.swift:64`).

**CV-11.7 Esc is `.onExitCommand`.** An event monitor compares `event.keyCode` with a named constant, not `53`.

**CV-11.8 A click outside a menu, a bubble or a field goes through `MenuEvents`** **(C)**, the one local monitor type.
The sheet's global monitor for clicks outside the window (SheetController) is the other, separate one.

- Don't: the near copies in `TextArea` and `NumberField` (`TextArea.swift:42-52`, `NumberField.swift:62-72`), the
  gallery's own `menuEvent`, the outline's local monitor (SheetController+NoteTools).

**CV-11.9 A view closes what floats over it when the sheet hides** through `.onReceive` of `.sheetDidHide` **(C)**, not
through a change of `focusRequest`.

**CV-11.10 One change, one animation.** A change animates either with `withAnimation(Look.Motion.…)` in the action that
makes it, or with `.animation(Look.Motion.…, value:)` on the view that shows it, never both. Animations and transitions
come from `Look.Motion`: a shared one by its name, any other built from its durations and curves ([DESIGN_SYSTEM.md
DS-2.15](DESIGN_SYSTEM.md#28-motion)).

- Don't: `Binding.animation` and `withAnimation` in one function (`GalleryView.swift:650`, `:665-669`).

**CV-11.11 A click-through `NSView`** is the one in `AnchorView` **(C)**, not a second copy (`GalleryView.swift:1702`).

## 12. Localized strings

The words themselves follow [DESIGN_SYSTEM.md §4](DESIGN_SYSTEM.md#4-words). This section is the code.

**CV-12.1 The type follows the place.** Views and components take `LocalizedStringKey` (or `Text`); models, controllers
and AppKit code use `String(localized:)`; `LocalizedStringResource` only where an API asks for it (App Intents,
`KeyboardShortcuts.Name`). Never `LocalizedStringKey(String(localized:))`.

- Don't: `TableControls.swift:200`, `:208`; `ShortcutsView.swift:17-24`, one struct mixing `LocalizedStringKey` and
  `LocalizedStringResource`.

**CV-12.2 The key is the English text.** An identifier with a `defaultValue` only when one English text needs two
translations (`note-menu.archive`: Russian says the place, Архив, and the action, В архив, differently) and for the
names of keyboard keys (`key.*`).

**CV-12.3 A sentence is one string with arguments.** Pieces are never glued together, a runtime string is never a key,
and separators come from a localized format (`"%@ · %@"`) or a list format (`.formatted(.list(type: .and))`).

- Don't: `ImportView.swift:104-108`, `BackupsView.swift:239`, `ShortcutsView.swift:119` (sentences from pieces); `", "`
  in `GalleryView.swift:846-851` and `Menus.swift:216`; `" · "` in `OutlineView.swift:87`;
  `"\(current)/\(total)"` in `FindBarView.swift:179`; a key from a runtime string (`SettingsView.swift:459`).

**CV-12.4 A `comment:` for the translator** on every string of one or two words (Archive, Open, Restore, Copy, Empty)
and on every string with an argument. A string passed as a `LocalizedStringKey`, which has no `comment:`, gets its
comment in `App/Localizable.xcstrings`: Xcode keeps a comment there when it extracts the strings again, and a comment
in code replaces it **(C)**.

**CV-12.5 Untranslated text** is only a product name that is the same in every language (Leaf, Markdown, iCloud) or the
person's own data in `Text(verbatim:)`. The names of keyboard keys (Esc, Tab, Return) are localized like the `key.*`
names.

- Don't: "Esc", "Tab", "Return" unlocalized (`ShortcutsView.swift:56-70`); "Apple Notes" (`ImportView.swift:174`; it is
  «Заметки» in Russian, DESIGN_SYSTEM.md DS-4.9).
- LeafCore writes no words of its own into what a person sees **(C)**: a new notebook's name, the import folder's and
  a picture's come from the app, as a new note's prefix already does (`NoteStore.swift:125`). A name that code reads
  back or an ADR fixes stays the same in every language: a backup's (`Backups.namePrefix`, ADR-0013) and a conflict
  copy's suffix (ADR-0005). So the names of new files are in the person's language.
- Editor has no localization of its own: the app hands it every word (`MarkdownEditor`'s labels), and Editor's English
  defaults are written once.

## 13. Tests

**CV-13.1 Frameworks.** Package tests use Swift Testing; UI tests use XCTest.

**CV-13.2 Every suite is a `@Suite struct …Tests`,** without a display name.

- Don't: the nine bare structs (`LeafLinkTests`, `TextMergeTests`, three in `ImporterTests.swift`, three in
  `FindTests.swift`, `OutlineTests`).

**CV-13.3 A test's name is a sentence in the present tense** that starts with what it is about, the code tested or the
input it gets: active when that acts (`saveKeepsCreationDate`), passive when something is done to it
(`invalidUTF8IsRefused`). A negative case says `Never`, `IsNot`, `DoesNot` or `Cannot`, or has No or Nothing as its
subject, as long as it has a verb (`nothingIsWrittenForABlankNote`) **(C)**. A UI test is `test` and the same
sentence. No display names, no backticks.

- Do: `saveKeepsCreationDate`, `aDueNoteGoesToTheTrashAndTheRestStay`, `invalidUTF8IsRefused`,
  `testCommandEArchivesTheNoteAndStartsANewOne`.
- Don't: `commands`, `swift`, `links`, `blankNotes`, `tenThousandLines` (bare nouns); `splitsFrontmatterFromBody` (no
  subject); `notHeadings`, `noReminderHere`, `nothingToDoIsNoLink` (three negatives);
  `testNotebooksLabelsFiltersAndHistory`.

**CV-13.4 Many inputs are `@Test(arguments:)`** with labelled parameters. A loop inside a test only when each step
depends on the one before (random edits, undo). Random input comes from `SeededGenerator` in the module's
TestSupport.swift, with the seed as an argument.

- Don't: loops over independent cases (`AttachmentsTests.swift:61`, `ImporterTests.swift:52`, `InlineTests.swift:105`
  …); `SplitMix` (EditorTests) beside `SeededGenerator`; an unseeded generator (`TextMergeTests.swift:46`); tuples cast
  `as [(String, String?)]`.

**CV-13.5 Waiting.** A package test waits only through `eventually` (it counts polls, never the clock) or a `TestClock`:
no `Task.sleep`, no `settle()` that sleeps, no polling loop of its own, no `RunLoop.main.run(until:)`. On GitHub's
runners the editor's suites hold the main actor for seconds, so a wait on the clock fails there. A UI test waits with
`waitForExistence`, `waitForNonExistence` or `waitUntil`, never `Thread.sleep` outside `waitUntil`; `waitUntil {
!x.exists }` is `waitForNonExistence`. A UI test that checks something does *not* happen watches for it as long as the bug
would take to show: `XCTAssertFalse(waitUntil(timeout: 5) { … })`.

- One exception **(C)**: an undo group closes only when the run loop turns, so a test that checks undo calls one
  TestSupport helper, `endUndoGroup()`, which runs the loop once.
- Another **(C)**: CrashRecoveryTests sleeps a seeded time before it kills the writer. The moment of the kill is that
  test's input, not a wait for something to happen.
- A check that something did *not* happen first waits through `eventually` for a sign that the code it watches has run
  (for the autosaver, the count of the `TestClock`'s sleepers), so it cannot pass before that code ran **(C)**.
- A LeafCore test that holds a thread of the shared pool, or the main one, until another one has done its work (a
  semaphore, a file presenter in this process) carries `.holdsAThread`, so such tests run one at a time: on a CI
  runner's three cores they once held every thread and never went on. One that holds only a store's own queue needs no turn.
- A program a test starts ends by itself within minutes, whatever happens to the test: a run that is killed
  (`pkill`, `alarm`, a CI time limit) ends nothing it started. Three endless shell loops left by killed runs once
  kept three cores of the owner's Mac busy for ten hours.
- Don't: a `settle()` that sleeps, a loop of 100 × 20 ms, `Thread.sleep(forTimeInterval: 1)` before a check.

**CV-13.6 Helpers and fixtures.** A helper more than one file uses lives in the module's `TestSupport.swift`: the saved
note, the red PNG, the Moscow calendar, the seeded generator, the editor set-up. A test target cannot depend on another,
and a support target for these few helpers is not worth it **(C)**, so a helper two test modules need is the same copy
in each one's TestSupport.swift (an exception to §14); the UI tests keep theirs in their own target. A temporary folder
is a `TemporaryFolder` (removed in `deinit`), with the one prefix `LeafTests-` (`LeafUITests-` in the UI tests). A test
pasteboard is named with a UUID and released.

- Don't: `savedNote(_:)` five times; a red PNG drawn six times; `EmojiTests.makeEditor()` as the shared editor set-up of
  five other files; `FontTests` and `ImageTests` folders never removed; the six folder prefixes; fixed pasteboard names
  never released (ExportTests, ImageTests).

**CV-13.7 Checks.** `try #require` to unwrap; `Issue.record("…")` for a branch that must not be reached;
`#expect(throws: SomeError.case)` when the case matters, the type when any case will do, `(any Error).self` only when
any error is right; `ContinuousClock().measure` for elapsed time. In UI tests, `XCTAssertEqual` for equality and
`XCTAssertTrue`/`XCTAssertFalse` for a Boolean.

- Don't: `try! #require` (`NoteSummaryTests.swift:22-23`); force unwraps in tests; `return #expect(Bool(false), …)`;
  `XCTAssertTrue(a == b)`, `XCTAssertEqual(x, true)`; `now - start`.

**CV-13.8 `@MainActor`** goes on a package suite that needs it outside EditorTests (never on one test), and on every
method and helper of a UI test class that touches the app, `waitUntil`, `noteNames` and `notesText` included.

**CV-13.9 Editing commands are tested before → after,** through `EditCommandsTests.run`: `‸` is the caret, `«…»` the
selection, nil as the "after" means the command does not handle that key. A test that drives the text view states its
positions in the same notation **(C)**, not as `NSRange`s, `range(of:)` or hard-coded offsets.

- Do: `EditCommandsTests.run`.
- Don't: positions found with `range(of:)` (`TagTests.swift:278`) or hard-coded (`EditorTests.swift:407`).

**CV-13.10 `@testable import`,** except in a test of the public API (`LeafLinkTests`, `LinkPolicyTests`).

## 14. One helper per task

For each task the code does in several places, one helper does it, and every place calls it **(C)**.

| Id | Task | The one helper | Replaces |
|---|---|---|---|
| CV-14.1 | Is it the same file? | `URL.isSameFile(as:)` in LeafCore: the resolved paths, never the file's identity, which two hard-linked notes share; `containsFile(_:)` for many | `NoteNaming.isSameFile`, `NoteStore.isSameFile`/`isSameFolder`, five path comparisons in the app |
| CV-14.2 | Is it inside a folder? | `URL.isInside(_:)` in LeafCore, `Backups.isInside`'s rule: whole path components, links followed | `Backups.isInside`, bare `hasPrefix` on paths |
| CV-14.3 | A free name | `NoteNaming.availableURL(for:in:current:)`, for any extension; a claim that must be atomic (`Attachments.reserve`, `O_EXCL`) takes its candidates | the loops in Backups, Importer and Attachments, `createDirectory` until it succeeds |
| CV-14.4 | A date in Leaf's own text (file names, frontmatter, reminders, backup folders) | one `DateStamp` enum in LeafCore: one POSIX, Gregorian formatter per format; `created` parsed in one place. `ReminderTime.text` writes its own: MarkdownEngine cannot use LeafCore | three `DateFormatter`s, a format style with characters replaced, three `String(format:)`, two ISO 8601 parses of `created` |
| CV-14.5 | A title from Markdown | `NoteNaming.plainTitle(_:)` in LeafCore (MarkdownEngine's headings keep their spans) | the copies in NoteNaming and NoteSummary |
| CV-14.6 | Reading a picture file | one function in Editor: a regular file, under the size limit, read mapped | three ways in MarkdownEditor and Export |
| CV-14.7 | Suggestions ranked | one function: prefix first, then contains, 8 at most | MarkdownEditor (:1348) and EmojiShortcodes (:37) |
| CV-14.8 | Walking a table's lines | one helper in Editor | MarkdownEditor (:747-800) and EditCommands (:491-523) |
| CV-14.9 | Is this offset in code? | `EditCommands.isInCode` | the copy inline in EditCommands (:243-248) |
| CV-14.10 | A position kept inside the text | `clamped()` | `min(x, storage.length)` six times |
| CV-14.11 | A line and its break | one helper in MarkdownEditor | written out six times |
| CV-14.12 | A bold face | `EditorStyle.face(size:bold:)`; a trait added to a font that is there is `NSFontManager.convert` | `NSFontManager` in MarkdownEditor and ParagraphStyler |
| CV-14.13 | A span's kind | a computed `is…` on `SpanKind` | `if case … { true } else { false }`, `==` and `switch` |
| CV-14.14 | Choosing a folder or file | one helper that activates Leaf and runs `NSOpenPanel` | SettingsView, FontChooser, ImportView |
| CV-14.15 | A path shown to a person | one helper with `abbreviatingWithTildeInPath` | SettingsView ×2, WelcomeView |
| CV-14.16 | The archive folder's path | one property of `Preferences` | the ternary three times in SettingsView |
| CV-14.17 | Hiding the sheet after opening something elsewhere | `SheetController.showInFinder` and one `stepAside()` | the copies in SheetController+Links (:19, :31, :66) |
| CV-14.18 | A mark on a tile (pin, lock, hourglass) | one `TileMark(systemImage:)` | `PinMark`, `LockMark`, `HourglassMark` |
| CV-14.19 | A click outside, Esc | `MenuEvents`, `.onExitCommand` (CV-11.7, CV-11.8) | six monitors, key code 53 |
| CV-14.20 | Listing a folder | one throwing helper per module (`URL.items(prefetching:options:)` in LeafCore) | `try? contentsOfDirectory ?? []` eight times beside enumerators |
| CV-14.21 | Showing a save's merge | `MarkdownEditor.showMerged(_:sent:in:autosaver:)` in the app | the copies in SheetController+Notes and StickyNoteWindow |
| CV-14.22 | The periods of Delete When Unused | `SelfDelete.choices` in the app | the lists in AppDelegate and Menus |
| CV-14.23 | The note with a title | `SheetController.note(titled:in:)` | two searches in SheetController+Links |
| CV-14.24 | Choosing the notes folder | `OpenPanel.chooseNotesFolder(from:)` | SettingsView, WelcomeView |
| CV-14.25 | The editor's font | `EditorFontModel` | SettingsView's picker and the font chooser |
| CV-14.26 | Tab between the fields of a card or a bar | `tabGoesRound(_:focus:)` beside `SoftField` | nothing: Tab stayed in its field |

## 15. Lint

**CV-15.1 swift-format** runs as in CLAUDE.md (`swift format lint --strict`). Beyond its default rules,
`.swift-format` turns on `AllPublicDeclarationsHaveDocumentation`, `NeverForceUnwrap` and `NeverUseForceTry` (the
owner's choice, 2026-10-28) and `NeverUseImplicitlyUnwrappedOptionals` (2026-10-29, for CV-5.5's `T!`).

**CV-15.2 Clean builds have no compiler warnings.**
