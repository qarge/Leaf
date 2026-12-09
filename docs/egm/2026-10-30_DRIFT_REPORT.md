# Drift report, 2026-10-30

Code at `07cb88e` (branch `cleanup/2026-10-27`, after cleanup phase 4) against `docs/standards/`. Phase 6 has not
started, so most "Don't" examples in the standards are still in the code. They are listed below with what they look
like today. Sources: `scripts/check-design.sh` (1864 findings, grouped below by rule; `file: count [lines]`), plus the
rules a script cannot check, verified by reading and grep. Clean builds of the package and the app have 0 warnings
(CV-15.2 holds). DS-1.1, DS-5 and DS-6 are not checkable here or are deferred until after the cleanup.

Script false positives (not drift): CV-3.1 on `for:` (`GalleryView.swift:355`), `of:` (`FolderWatcherTests.swift:19`)
and AppKit's own `flag` (`AppDelegate.swift:426`); CV-11.8 on `MenuEvents` itself (`GlassControls.swift:1416`);
DS-1.6 on the stock fields inside `TextArea`, `NumberField` and `GlassSlider`'s `accessibilityRepresentation`
(`GlassControls.swift:456`, `:513`, `:1326`); CV-14.12 on `availableFontFamilies` (`FontLibrary.swift:22`). Drift the
script misses is marked "(not found by the script)".

## CONVENTIONS.md

- **CV-1.1 One main type per file.** Files that hold types other files use:
  - `AppDelegate.swift`: `Preferences`, `Theme`, `Log`, `SheetEdge`, `SheetOpening`, `SheetPlacement`.
  - `ImportView.swift`: `ImportModel`, `AppleNotes`, `ImportChooser`, `ImportMessageCapsule`.
  - `FindBarView.swift`: `FindModel`, `EditorToolbar`, `EditorToolbarModel`.
  - `GalleryView.swift`: `GalleryModel`, `RelativeDateText`.
  - `TrashViews.swift`: `StackTile`, `StackRow`, `StackCard` (used by GalleryView). The file is named after no type.
  - `SheetController.swift`: `ArrowCursorHostingView` (used by three parts and TableControls), `SheetPanel` (used by
    StickyNoteWindow).
  - `BackupsView.swift`: `BackupModel`, `NotSavedFirst`, `BackupList`. `EncryptionViews.swift`: `LockModel`,
    `LockedNoteView`, `EncryptCard`; its name matches no type. `OutlineView.swift`: `NoteInfoModel`.
    `ShortcutsView.swift`: `ShortcutRecorderRow`. `StickyNoteWindow.swift`: `StickyPanel`.
  - Package modules: `Syntax.swift` (`Span`, `SpanKind`, `LineInfo`, `TableAlignment`, `TableInfo`, `ListItem`; no
    `Syntax` type), `Reminders.swift` (`ReminderTime`, `ReminderSyntax`, `Reminder`), `Outline.swift` (`Heading`,
    `TextStats`), `Tags.swift` (holds `TagSyntax`), `BlockParser.swift` (`BlockState`, `ParsedLine`),
    `CodeLexer.swift` (`CodeToken`), `ParagraphStyler.swift` (`EditorFont`, `EditorStyle`, `Decorations`),
    `EditCommands.swift` (`TextEdit`, `TableAction`), `CompletionPanel.swift` (`Suggestion`), `MarkdownEditor.swift`
    (`PastedPicture`), `Export.swift` (`ExportFormat`, `ExportError`), `LinkPolicy.swift` (`LinkAction`),
    `FontLibrary.swift` (`FontLibraryError`), `NoteStore.swift` (`Note`, `NoteStoreError`, `TrashStack`,
    `RecoveryOutcome`), `NoteSummary.swift` (`NoteSortOrder`), `NoteCipher.swift` (`NoteLock`, `NoteCipherError`),
    `ShortcutRules.swift` (`ShortcutKeys`, `ShortcutScope`, `ShortcutIssue`).
- **CV-1.2 `@Observable` models have no file of their own.** No `…Model.swift` file exists. 11 models live inside view
  files: `GalleryModel`, `FindModel`, `EditorToolbarModel`, `LockModel`, `NoteInfoModel`, `ImportModel`,
  `FontChooserModel`, `BackupModel`, `StickyTitle` (`StickyNoteWindow.swift:241`), `Accent` (`GlassControls.swift:74`),
  `TableControls.Model` (`TableControls.swift:16`).
- **CV-1.3** `SheetController+SelfDelete.swift:8` starts with an `ActionMenu.Item` extension, and its `SheetController`
  extension (:24) has no `///`.
- **CV-1.4 Extensions:**
  - `KeyboardShortcuts.Name` is extended in two files (`AppDelegate.swift:14`, `ShortcutChecks.swift:11`).
  - `extension View` is in three blocks of `GlassControls.swift` (:164, :178, :1060), plus a fourth in
    `EncryptionViews.swift:37` (`fieldSurface()`).
- **CV-1.5 `GlassControls.swift` is not split** (1447 lines, 29 types). Only `Look` and `Font` have moved, to
  `Look.swift`. None of the component files DESIGN_SYSTEM.md §3.1 names exist. `Accent`, `OutlineColor` and
  `NoteColor.swatch` are still in GlassControls rather than `Look.swift`. `DropdownMenus` is not in `Dropdowns.swift`,
  and `ViewAnchor`/`AnchorView` are not in `Menus.swift`. `sheetDidHide` is in `GlassControls.swift:1044`, not in
  `Notification.Name+Sheet.swift`.
- **CV-2.1 Member order:**
  - `SheetController.slidingOut` (:597) sits among the methods.
  - `SettingsView`: `@State archivedCount` (:26) sits between `@AppStorage` lines, and `@State launchAtLogin` (:51)
    follows them.
  - `HTMLToMarkdown`'s nested types sit at the end.
  - `MarkdownEditor`'s stored properties are spread across its sections.
- **CV-2.2 MARK groups.**
  - Type bodies over 150 lines with no MARK:
    - `GalleryView` (738 lines, `GalleryView.swift:267`), `PlacesMenu` (320, :1242), `GalleryModel` (235, :9).
    - `Preferences` (167, `AppDelegate.swift:160`), `ImportModel` (164).
    - `CompletionPanel` (169), `DecoratedLayoutFragment` (270), `ParagraphStyler` (281, `ParagraphStyler.swift:226`).
    - `HTMLToMarkdown` (210), `HTML` (290, `HTMLRenderer.swift:39`).
    - Tests: `SheetFlowUITests` (1132), `ImageTests` (307), `TableEditingTests` (287, `TagTests.swift:147`),
      `EncryptedNoteTests` (200), `ScrollTests` (196), `NoteSummaryTests` (156), `TrashStackTests` (152).
  - Files with several extensions but no MARK above each:
    - `AppDelegate.swift`: 5 extensions (:14, :825, :852, :877, :916).
    - `GlassControls.swift`: 6 (:7, :164, :178, :1024, :1044, :1060).
    - `ShortcutChecks.swift`: 3 (:11, :60, :80).
    - `SheetController+SelfDelete.swift`: 2 (:8, :24).
  - Members under the wrong heading: `fontChoices` under "Backups" (`SettingsView.swift:481`); the "Emphasis" MARK
    above `imageSize` (`InlineParser.swift:195`).
- **CV-2.3 Roles in the type's header:** `SheetController: NSObject, NSWindowDelegate` (`SheetController.swift:78`),
  `StickyNoteWindow: NSObject, NSWindowDelegate` (:29), `AppDelegate: NSObject, NSApplicationDelegate` (:353), and
  `MarkdownEditor: NSObject, NSTextViewDelegate, NSTextStorageDelegate, NSTextContentStorageDelegate, …` (:13).
- **CV-3.1 Booleans (151 script findings):**
  - App: `GlassControls.swift` 27, `GalleryView.swift` 17, `SettingsView.swift` 14 (the `@AppStorage` names:
    `archiveEnabled`, `hideOnOutsideClick`, `showDockIcon`, `spellChecking`, `focusMode`, `typewriterMode`,
    `emojiShortcodes`, `dailyBackups`…), `SheetController.swift` 7 (`sheetShown`, `slidingOut`, `walkingHistory`…).
  - Editor: `MarkdownEditor.swift` 10 (`focusMode`, `imageHovered`…), `ParagraphStyler.swift` 8 (`dimmed`,
    `checked`, `bold`…).
  - LeafCore and MarkdownEngine: `HTMLToMarkdown.swift` 7, `HTMLRenderer.swift` 6, `NoteStore.swift` 5,
    `NoteSummary.swift` 5 (`pinned`, `encrypted`), `CodeLexer.swift` 5, and 26 more files.
  - The examples CV-3.1 names (`pinned`, `sheetShown`, `busy`, `raised`, `dimmed`, `selectionShown`,
    `walkingHistory`, `focusMode`, `NoteSummary.encrypted`) are all still there.
- **CV-3.2 One word per idea (47):**
  - `isActive` for `staysPressed` ×16; `onHide` ×7 and `onClose` ×6 for `onDismiss`.
  - `isHere` ×5 and `isChosen` ×3 for `isSelected`; `close()` for `dismiss()` ×4.
  - `icon`/`symbol` for `systemImage` ×3, e.g. `ShortcutsView.Group.icon`; `menuEvent`/`dropdownDecision` for
    `decide(_:)` ×3.
  - Files: GalleryView 15, GlassControls 7, FindBarView 6, StickyNoteWindow 6, TrashViews 4, and others.
  - Also `label:` used for a control's title: `ChoiceMenu.Choice.label`, `GlassIconButton(label:)`, `TextArea.label`.
- **CV-3.3 Type names (113):**
  - Soft controls still use the Glass names: `GlassTextButton` ×35, `GlassIconButton` ×32, `GlassSegments` ×14,
    `GlassSlider` ×3.
  - `Accent` ×11 should be `AccentModel`, `StickyTitle` ×3 `StickyTitleModel`, and `TableControls.Model` is nested.
  - Screens still lack the `View` suffix: `FontChooser`, `BackupList`, `EncryptCard`, `ImportChooser`.
  - Names that shadow system types: `private enum Menu` (`GalleryView.swift:270`), `ExternalProgram.Result`,
    `DropdownMenus.Menu`.
- **CV-3.4** `enum HTML` is still not `HTMLRenderer` (`HTMLRenderer.swift:39`).
- **CV-3.5 Verbs:**
  - `carryOut(_:)` is still the name in `LeafIntents.swift` (4 places) and `SheetController+Links.swift` (:102, :108).
  - `restore` names both the trash's restore and a backup's (`SheetController+Gallery.swift:302`, `:383`).
  - `FontChooserModel.refresh()` (`FontChooser.swift:127`) and `ReminderClock.refresh(from:)` read again but are not
    named `reload`.
  - `EditCommands.replacing(_:with emoji:)` (:219) is not `completing(_:with:)`; `imageWidth` is not `pictureWidth`
    (:574).
  - `showRecoveryFailedAlert()` presents a failure but is named `show…Alert` rather than `report…Error`.
- **CV-3.6 Positions (22):** `forLineAt:` and similar labels remain in `MarkdownEditor.swift` (11:
  `tableColumns(forLineAt:)`, `currentCopyLabel(forLineAt:)`, `sidewaysExtent(ofLineAt:)`…), `EditorTests.swift` (10)
  and `TagTests.swift:308`.
- **CV-3.7** `Preferences.welcomeWasShown` (`AppDelegate.swift:254`) is not `isWelcomeShown`.
- **CV-3.8 Abbreviations:** `fd` (`NoteStore.swift:967-973`); `b`, `o`, `t` (`TextMerge.swift:20-22`).
- **CV-4.1 Access:**
  - `presentAlert` is `private` (`SheetController+Alerts.swift:34`), though CV-4.1 and CV-6.5 want it internal. As a
    result, the Export and Links parts run alerts by hand.
  - `showInFinder` is `private` (`SheetController.swift:356`), and Links shows files in Finder itself (CV-14.17).
  - `topAligned`, `openEncryptCard` and `openWikiLink` are internal but used only in their own file.
  - `WelcomeBackdrop` is internal but used only in `WelcomeView.swift`.
- **CV-4.2** These are settable from outside: `FindModel.current`, `total` and `isBroken`
  (`FindBarView.swift:15-17`), and `LockModel.problem` (`EncryptionViews.swift:22`).
- **CV-4.4 Helpers at two levels:** `ascii`, `isSpaceOrTab` and `isDigit` are internal in `BlockParser.swift:348-351`
  but private copies in `InlineParser.swift:432-434`; `isDigit` is copied again in `CodeLexer.swift:413`.
- **CV-4.5** These test helpers are not private: `AutosaverTests.makeAutosaver` (:25), `SelfDeleteTests.day` (:16),
  `CrashRecoveryTests.iteration`/`writerExecutable` (:58, :73), `ReminderPresetTests.at`/`time` (:17, :22).
- **CV-5.1** `storeImage` returns `String?`, so a failed write comes back as nil
  (`SheetController+Notes.swift:460-462`).
- **CV-5.2 Error types:**
  - Nested or wrongly named: `Backups.BackupError` (`Backups.swift:34`), `ExternalProgram.TimedOut` (:17),
    `ImportView.ScriptFailed` (:190), `NotSavedFirst` (`BackupsView.swift:143`), `SaveFailed`
    (`AutosaverTests.swift:11`).
  - Missing `Sendable`: `NoteStoreError`, `NoteCipherError`, `FontLibraryError`, `ExportError`, `BackupError`.
  - A `CocoaError` stands for a case of Leaf's own: "no store" (`SheetController+Gallery.swift:374`, `:384`),
    `featureUnsupported` (`BackupsView.swift:28`, `:31`) and an invalid password (`NotesPassword.swift:97`).
  - A raw `CFError` is thrown from `FontLibrary.swift:100`.
  - `Explanation` is nested in SheetController and carries notices that are not failures ("The notes are in All
    Notes", `SheetController+Gallery.swift:146-151`).
- **CV-5.3 `try?` (102 without a reason comment):**
  - LeafCore: `NoteStore.swift` 28, `Importer.swift` 9, `Backups.swift` 7, `Attachments.swift` 4, and others.
  - Tests: `SheetFlowUITests.swift` 19, `LeafCoreTests/TestSupport.swift` 4, and others.
  - App and Editor: `SheetController+Notes.swift` 3, `Export.swift` 2, `MarkdownEditor.swift` 2, and others.
  - The script flags only the ones without a comment. CV-5.3 has phase 6 read every `try?`.
- **CV-5.5 Force unwraps and traps.** About 92 lines use `!`, `as!`, `try!` or `T!`:
  - App and modules:
    - `NoteStore.swift` ×7 (`id!`, :156-166), `MarkdownEditor.swift` ×6 (:114-116, :1563-1565).
    - `FolderWatcher.swift` ×3 (one is `as! [String]`, :26), `HTMLToMarkdown.swift` ×3, `TextMerge.swift:26-27`.
    - `NoteCipher.swift:62`, `NotesPassword.swift:57`, `ReminderPreset.swift:13`, `Export.swift:130` (`as!`),
      `MarkdownTextView.swift:60`.
  - Tests:
    - `EditorTests.swift` ×27, `LinkPolicyTests.swift` ×6, `ImageTests.swift` ×4, and about 15 more.
    - `try!` at `ArchiveTests.swift:13` and `NoteSummaryTests.swift:22-23`.
    - IUOs: `SheetFlowUITests.folder: URL!` (:11) and `PerformanceTests.swift:28`.
- **CV-5.7 Coordinated helpers:**
  - `Backups.coordinated(writing:)` (:262) repeats `NoteStore.coordinatedWrite` (:1045); there is no shared
    `coordinated(writing:options:)`.
  - The four `.forDeleting` sites are still written by hand (`NoteStore.swift:119`, `:409`, `:502`, `:798`).
- **CV-6.1/6.3 Beeps for failed operations:** a `leaf:` link, or a reminder's note that no longer exists, beeps
  instead of reporting (`SheetController+Links.swift:117`, `:134`, `:150`).
- **CV-6.4 Never silent, logged once:**
  - `SheetController+Notes.swift:49` logs and then calls `reportError` (:50), which logs again.
  - `StickyNoteWindow.change` (:167-169) still drops a change silently while the autosaver is busy.
- **CV-6.5 Alerts:**
  - Run by hand: `beginSheetModal(for: panel)` in `SheetController+Export.swift:60` and `SheetController+Links.swift:27`,
    `:49`, `:63`.
  - `runModal()` inside `Task {}` for the quit alert (`AppDelegate.swift:454-469`).
  - `presentAlert` cannot ask a question and return the answer.
  - `NSApp.hide` at `SheetController.swift:763`.
- **CV-7.1 `@MainActor` written again (22):**
  - On models: `BackupModel`, `LockModel`, `FontChooserModel`, `ImportModel`, `StickyTitle`, plus `ReminderClock` and
    `TableControls`.
  - `Task { @MainActor in … }` at `SheetController+Notes.swift:65` and `StickyNoteWindow.swift:209`.
  - 12 EditorTests suites.
- **CV-7.2 Work off the main thread:**
  - `@concurrent` without `nonisolated`: `ImportView.swift` ×4, `SheetController+Notes.swift:485`,
    `NotesPassword.swift:88`, `Backups.swift:58`, `:198`.
  - `Task.detached` at `SheetController+NoteTools.swift:70`, `SheetController+Notes.swift:415` and
    `MarkdownEditor.swift:572`.
  - A plain `async static` that blocks (`ExternalProgram.swift:46`).
- **CV-7.3 Scheduling:**
  - `DispatchQueue.main.asyncAfter` at `AppDelegate.swift:414` and `MarkdownEditor.swift:1455`.
  - `Timer.scheduledTimer` at `SheetController+Notes.swift:69`.
  - `DispatchQueue.main.async` with no comment saying why (not found by the script): `SheetController.swift:496`,
    `EncryptionViews.swift:60`, `:138`.
- **CV-7.4 Strong `self` in a class's `Task` or escaping closure, with no comment (not found by the script):**
  - `SheetController.swift`: :376-378, :392, :537, :540, :698, :766.
  - `SheetController+Notes.swift:339`, `:473`; `SheetController+Links.swift:33`, `:37`, `:100`, and the
    `pendingLinks` closure at `:130`.
  - `StickyNoteWindow.close()` (:145), `ReminderClock.swift:65`, `:123`, `:135`, `SpotlightIndex.swift:21`.
  - `BackupModel` (:73, :88, :105), `ImportModel` (:131, :147).
  - `AppDelegate.swift`: :410, :444, :450, :454, :477, :481.
  - `SheetController+NoteTools.swift:178` (`self.setSelfDelete`).
- **CV-7.5 Observer tokens thrown away (the script found 1 of 7):** `SheetController.swift:326`, `:336`, `:345` (two
  names) and `AppDelegate.swift:388`, `:394`, `:404`. The selector observer in `MarkdownEditor.swift:136-137` is still
  there. TableControls now keeps its token.
- **CV-7.6 Assignments after an await without a check:** `SettingsView.swift:273-275` and `:322-325`, a bare `Task`
  started from a view. The new notebook in `GalleryView.swift:1494-1505` assigns after an await. The view also starts
  a bare `Task` at `GalleryView.swift:1232`.
- **CV-7.7** Guard flags before `DispatchQueue.main.async`: `centeringScheduled` (`MarkdownEditor.swift:452`) and
  `tableButtonScheduled` (:878).
- **CV-7.8** `NSLock` in `TestClock` (`LeafCoreTests/TestSupport.swift:53`). An `@unchecked Sendable` has no comment
  (`FolderWatcher.swift:15`).
- **CV-8.2 Loggers.** `enum Log` has only `Log.app` (`AppDelegate.swift:349`). `storage`, `sheet`, `reminders`,
  `spotlight`, `encryption` and `backups` are missing, so all 19 log lines go to `App`, including Spotlight, reminders,
  encryption, export and storage work.
- **CV-8.3 Log wording:**
  - "Save failed", "Open failed", "Recovery failed", "Rename failed", "Export failed" and "Spotlight indexing failed"
    (`SheetController+Alerts.swift:56`, `:70`, `SheetController+Notes.swift:35`, `:97`, `SheetController+Export.swift:54`,
    `SpotlightIndex.swift:31`).
  - The alert's title is logged as the message (`SheetController+Alerts.swift:22`).
  - `String(describing: error)` at `SheetController+Notes.swift:58`.
  - "Notifications are not allowed" (`ReminderClock.swift:142`) and "The kept notes password is unusable"
    (`NotesPassword.swift:81`).
- **CV-8.4 Privacy:** the Touch ID error code is `.public` (`NotesPassword.swift:78`), and so is the alert title
  (`SheetController+Alerts.swift:22`).
- **CV-9.1 Doc comments.** About 780 types and non-private members have no `///` (a rough script count). Largest:
  GlassControls 110, AppDelegate 79 (mostly `Preferences` keys), GalleryView 58, SheetController 35, ParagraphStyler 32,
  ShortcutsView 28, FindBarView 25, ImportView 22, NoteStore 21.
- **CV-9.2 Comments:**
  - Two summaries stacked on `focusMode` (`MarkdownEditor.swift:72-73`).
  - A stale "warnings under the shortcut" (`SettingsView.swift:55`).
  - The same sentence twice (`MarkdownEditor.swift:189`, `FindMatches.swift:25`).
  - A comment that restates the code (`ImportView.swift:97`).
- **CV-9.3 Sources (85):**
  - 81 are not in the forms CV-9.3 allows, e.g. "(the owner's request of 2026-…)" (`AppDelegate.swift:16`).
  - 4 sit inside `#expect` messages (`ReminderTests.swift:21` and others).
  - App: GalleryView 14, GlassControls 7. Tests: ImageTests 9, SheetFlowUITests 7, TagTests 5, and 20 more files.
- **CV-9.5 Comment width and placement:**
  - Lines over 120 columns: `AppDelegate.swift:218`, `GalleryView.swift:1331`, `GlassControls.swift:1171`,
    `Backups.swift:122`.
  - Trailing `//` on stored properties: `AppDelegate.swift:162`, `:169`, `MarkdownDocument.swift:26`,
    `InlineParser.swift:13-15`, `HTMLToMarkdown.swift:96`.
- **CV-10.1 Unnamed numbers** (not found by the script):
  - `30 * 60` (`SheetController+Notes.swift:69`).
  - The history cap of 100 (:378), the caret cap of 200 (:431) and 400 ms (`SheetController+NoteTools.swift:64`).
  - 1.5 s at `AppDelegate.swift:414` and `MarkdownEditor.swift:1455`.
  - `maxHeight` 520 and `max(40, …)` (`MarkdownEditor.swift:593`, `:596`).
  - `0o644` three times (`Importer.swift:122`, `NoteStore.swift:967`, `Attachments.swift:45`).
  - `7 * 86_400` (`GalleryView.swift:1626`).
- **CV-10.2 A day in seconds** is still written out as `86_400` in `BackupsView.swift:71`,
  `SheetController+Notes.swift:55`, `GalleryView.swift:1626` and `Backups.swift:173`, with no LeafCore constant.
- **CV-10.4 Settings:**
  - `NotesPassword.preferencesKey` lives outside `Preferences` (`NotesPassword.swift:15`).
  - `"resetTestingSettings"` and `"testingLinks"` are written inline (`AppDelegate.swift:286`, `:418`).
  - A testing run is detected by `recoveryFolderPath != nil`, not `Preferences.isTestingRun` (`AppDelegate.swift:417`).
  - 18 `@AppStorage` declarations have literal defaults (`SettingsView.swift` 16, including `0.25` and `30`;
    `GalleryView.swift` 2).
  - Welcome repeats Settings' defaults (`Theme.system.rawValue`, `EditorFont.system.rawValue`, `WelcomeView.swift:19-20`).
- **CV-10.5 Frontmatter keys (20 literals):** `NoteStore.swift` ×15, `NoteSummary.swift` ×4, `SelfDelete.swift:55`.
- **CV-10.6 "Space or tab":**
  - MarkdownEngine has two helpers (BlockParser, InlineParser) plus inline spellings (`Outline.swift:23`).
  - Editor has no helper and spells it out inline (`EditCommands.swift:329`, `:450`, `MarkdownEditor.swift:389`,
    `:401`).
- **CV-10.7** The `"gallery"` coordinate space is a literal four times (`GalleryView.swift:367`, `:578`, `:591`, `:620`).
- **CV-11.1 Functions returning `some View` (23):** `GalleryView.swift` ×12 (`row`, `notebookChoice`,
  `confirmationCard`, `menu`…), `BackupsView.swift` ×2, `GlassControls.swift` ×2 (`painted`, `DropdownLabel.label`),
  `WelcomeView.swift` ×2, and one each in EncryptionViews, FontChooser, SettingsView, ShortcutsView and TrashViews.
- **CV-11.2 Shared styling:**
  - `GalleryItem` is a `ViewModifier` that is not a transition (`GalleryView.swift:1008`).
  - `fieldSurface()` is a `View` extension that is not a listed surface (`EncryptionViews.swift:37-39`).
- **CV-11.3 Model access:**
  - `Binding(get:set:)` is built in views at `TrashViews.swift:111` and `GalleryView.swift:667` (both not found by the
    script), and at `TableControls.swift:192`.
  - Views read `Accent.shared` directly: `GalleryView.swift:730`, `EncryptionViews.swift:66`, `:143`,
    `GlassControls.swift:134`, `:136`, `:398`.
- **CV-11.4 Model callbacks:** `TableControls.Model.toggle` is an observed closure (`TableControls.swift:18`). Views
  await async closures instead of calling a model method: `SettingsView`'s `onCountArchived` and
  `onMoveArchivedBack` (:274, :323), and `GalleryModel.onCreateNotebook` (`GalleryView.swift:1232`, :1495).
- **CV-11.5** `editorFont` is read through `Preferences.store` by `FontChooserModel` (`FontChooser.swift:32`, `:134`)
  and through `@AppStorage` by its view (:142).
- **CV-11.6 Focus asked in the same pass:** `GalleryView.swift:372`, `:1686`, `FindBarView.swift:171`,
  `WelcomeView.swift:64`.
- **CV-11.7** Esc is compared as `keyCode != 53` (`GlassControls.swift:1417`).
- **CV-11.8 Local monitors outside `MenuEvents`:** the near-copies in `TextArea` and `NumberField`
  (`GlassControls.swift:484`, `:558`), and the outline's monitor (`SheetController+NoteTools.swift:29`). The gallery's
  own `menuEvent` decider is still there.
- **CV-11.9** The gallery closes its menu and cards on a `focusRequest` change (`GalleryView.swift:373-378`), not on
  `.sheetDidHide`.
- **CV-11.10:**
  - `Binding.animation` and `withAnimation` are used in one function (`GalleryView.swift:652`, `:665-669`).
  - Animations are not built from `Look.Motion`; see DS-2.15.
- **CV-11.11** A second click-through `NSView` exists (`GalleryView.swift:1702-1712`).
- **CV-12.1** `LocalizedStringKey(String(localized:))` at `TableControls.swift:200` and `:208`. `ShortcutsView.Group`
  mixes `LocalizedStringKey` and `LocalizedStringResource` (:17-24).
- **CV-12.3 Glued sentences:**
  - `", "` in `GalleryView.swift:848-853` and `GlassControls.swift:1287`; `" · "` in `OutlineView.swift:87` and
    `BackupsView.swift:239`.
  - `"\(current)/\(total)"` at `FindBarView.swift:179`.
  - A key made from a runtime string (`SettingsView.swift:459`).
  - Sentences glued from pieces: `ImportView.swift:104-108`, `ShortcutsView.swift:119`, `GalleryView.swift:1055`.
  - Not found by the script: FindBarView:179, SettingsView:459, ImportView:104-108 and BackupsView:239.
- **CV-12.4 Translator comments:** 287 catalog entries of one or two words, or with an argument, have no comment
  (`App/Localizable.xcstrings`, e.g. "Archive", "All", "%lld note").
- **CV-12.5 Untranslated text:**
  - The key names "Esc", "Tab", "⇧Tab" and "Return" are drawn unlocalized (`ShortcutsView.swift:56-70`).
  - The import notebook is named `"Apple Notes"` (`ImportView.swift:174`).
  - LeafCore writes its own words into names: "Imported" (`Importer.swift:35`, `:99`), "Untitled" defaults (:63,
    :85), "Notebook" (`NoteStore.swift:633`, `:649`), "Image …" (`Attachments.swift:66`).
  - Editor writes "Suggestions" twice (`CompletionPanel.swift:80`, `MarkdownEditor.swift:64`).
- **CV-13.2 Suites without `@Suite` (9):** `LeafLinkTests`, `TextMergeTests`, `OutlineTests`, three in
  `ImporterTests.swift` and three in `FindTests.swift`.
- **CV-13.3 Test names:**
  - Bare nouns: `commands`, `swift`, `links`, `blankNotes`, `tenThousandLines`, and others named by one word
    (`autolinks`, `headings`, `images`, `numbers`, `summary`, `tasks`, `times`).
  - No subject: `splitsFrontmatterFromBody`.
  - Negatives: `notHeadings`, `noReminderHere`, `nothingToDoIsNoLink`.
  - `testNotebooksLabelsFiltersAndHistory`.
  - The script found 9 display names or negatives (`BlockTests.swift` ×4, and others).
- **CV-13.4 Inputs and randomness:**
  - Loops over independent cases: `AttachmentsTests.swift:61`, `ImporterTests.swift:52`, `InlineTests.swift:105`.
  - `SplitMix` in EditorTests (`EditorTests.swift:203`, `:382`).
  - An unseeded generator (`TextMergeTests.swift:46`) and random sleeps (`CrashRecoveryTests.swift:30`).
  - `SeededGenerator` exists only in MarkdownEngineTests.
  - Script: TagTests ×2, EmojiTests, IncrementalTests.
- **CV-13.5 Waits on the clock (32):**
  - Package tests (21): ImageTests ×7, ScrollTests ×3, FindTests ×2, FolderWatcherTests ×2, `settle()`
    (`LeafCoreTests/TestSupport.swift:102-103`), EditorTests, EmojiTests, CrashRecoveryTests, NoteSummaryTests and
    EditorPerformanceTests.
  - UI tests (11): `Thread.sleep` and `waitUntil` for a non-existence (`SheetFlowUITests.swift:243`, `:353`, `:513`,
    `:650`…).
- **CV-13.6 Helpers and fixtures:**
  - `EditorTests` has no `TestSupport.swift`. `makeEditor()` is defined in EmojiTests and used by five files.
  - `savedNote(_:)` is defined five times (TrashTests, SelfDeleteStoreTests, ArchiveTests, TrashStackTests,
    NotebookTests).
  - Temporary folders use five prefixes besides `LeafTests-` (`ImporterTests-`, `LeafExportTests-`, `LeafFontTests-`,
    `LeafImageTests-` ×3) and are made without `TemporaryFolder`.
  - Fixed pasteboard names: EditorTests ×4, ImageTests, ExportTests.
- **CV-13.7 Checks:**
  - `try! #require` at `NoteSummaryTests.swift:22-23`.
  - `return #expect(Bool(false), …)` at `NoteStoreTests.swift:63`, `:105` and `LinkPolicyTests.swift:83`.
  - `now - start` at `NoteSummaryTests.swift:42`, `:50` and `ImporterTests.swift:196`.
  - `XCTAssertTrue(a == b && …)` at `SheetFlowUITests.swift:651`.
  - Force unwraps in tests (CV-5.5).
- **CV-13.8** In `SheetFlowUITests`, `waitUntil` (:1111), `noteNames` (:1075) and `notesText` (:957) lack `@MainActor`.
  12 EditorTests suites carry a redundant `@MainActor` (CV-7.1).
- **CV-13.9** Text-view positions are found with `range(of:)` (`TagTests.swift:278`, 8 such uses) or hard-coded
  (`EditorTests.swift:407`; 47 `NSRange(location: <number>` in EditorTests).
- **CV-14 One helper per task.** Missing helpers, with their copies still in place:
  - CV-14.1: no `URL.isSameFile(as:)`. Private copies sit in `NoteNaming.swift:99` and `NoteStore.swift:1036`/`:1041`,
    and the app compares paths by hand 14 times (`SheetController+Gallery.swift:28`, `:59`, `:93`, `:235`, `:259`,
    `:290`, `SheetController+Stickies.swift:15`, `:47`, `SheetController+Notes.swift:162`, `:304`,
    `StickyNoteWindow.swift:216`, `SheetController+Links.swift:150`, `GalleryView.swift:1171`, `:1177`).
  - CV-14.2: no `URL.isInside(_:)`; only `Backups.isInside` (:149). A bare `hasPrefix` sits at
    `SheetController+Notes.swift:227`.
  - CV-14.3: `availableURL` exists, but the loops in Backups, Importer (:122) and Attachments still make their own
    names.
  - CV-14.4: no `DateStamp`; formatters remain in `Backups.swift:273` and `NoteNaming.swift:63`.
  - CV-14.5: no `NoteNaming.plainTitle(_:)`.
  - CV-14.6: picture files are read three ways (`MarkdownEditor.swift:618-625`, `:1579`, `Export.swift:97`, `:153`).
  - CV-14.7: suggestions are still ranked twice (MarkdownEditor, `EmojiShortcodes.swift:43`).
  - CV-14.8: no table-walking helper.
  - CV-14.9: the inline copy of `isInCode` remains (`EditCommands.swift:243-248`).
  - CV-14.10: `clamped()` is bypassed 5 times (`MarkdownEditor.swift:362`, `:944`, `:1251`, `EditCommands.swift:690`,
    `ParagraphStyler.swift:242`).
  - CV-14.11: no line-and-break helper.
  - CV-14.12: `EditorStyle.face` is private; bold faces come from `NSFontManager` in `MarkdownEditor.swift:771` and
    `ParagraphStyler.swift:462`.
  - CV-14.13: a span's kind is tested by hand 11 times (`MarkdownEditor.swift` ×4, `EditCommands.swift` ×3, …). Only
    `isOrdered` exists.
  - CV-14.14: three `NSOpenPanel` set-ups (`SettingsView.swift:606`, `FontChooser.swift:74`, `ImportView.swift:54`).
  - CV-14.15: the tilde path is built twice (`SettingsView.swift:403`, `:571`) plus once in Welcome.
  - CV-14.16: the archive-path ternary appears three times (`SettingsView.swift:196`, `:467`, `:597`).
  - CV-14.17: no `stepAside()`. Links calls `activateFileViewerSelecting` itself (`SheetController+Links.swift:30`), and
    `BackupModel.onReveal`'s default does too (`BackupsView.swift:34`).
  - CV-14.18: no `TileMark`; `PinMark`, `LockMark` and `HourglassMark` remain (`GalleryView.swift:1077-1113`).
  - CV-14.19: see CV-11.7 and CV-11.8.
  - CV-14.20: 18 listings use `try? contentsOfDirectory`, with no throwing helper (NoteStore ×5, Backups ×2,
    FontLibrary, Attachments, LeafCore TestSupport, SheetFlowUITests ×8).

## DESIGN_SYSTEM.md

- **Tokens added but unused.**
  - Phase 4 added every token, but no view uses the new ones: `Look.Space`, `Inset`, `Radius`, `Stroke`, `Shadow`,
    `Motion` (durations and named animations), `Tile`, `IconButtonSize`, `TileSize`, `Width`, the colours `danger`,
    `warning`, `hover`, `pressed`, `hairline`, `toolbarFill`, `dimming`, `focusRing`, `disabled`, the sizes
    `controlHeight`, `segmentHeight`, `rowIcon`, `menuMinWidth`, `panelHeight`, and the fonts `leafFootnote`,
    `leafIcon`, `leafMark`.
  - `EditorLook` (`Sources/Editor/EditorLook.swift`) is referenced nowhere.
  - In use: the six old `Font.leaf…`, `toolbarHeight`, `muted`, `faint`, `accent`, `brand`, `soft*`, `danger*`,
    `mint`/`teal`.
- **DS-1.2** No stock pickers, popovers or separate windows were found. DS-1.2 holds.
- **DS-1.5 Literal sizes, positions and effects (36):** `DecoratedLayoutFragment.swift` 8, `AppDelegate.swift` 4,
  `CompletionPanel.swift` 4, `GlassControls.swift` 3, `TrashViews.swift` 3, `WelcomeView.swift` 3,
  `MarkdownEditor.swift` 3, `SheetController.swift` 2 (the panel's 520 × 440 and minimum height 200),
  `StickyNoteWindow.swift` 2, and 4 more.
- **DS-1.6 Components rebuilt outside §3:**
  - Stock fields with their own modifiers instead of `SoftField`: the encryption card's password, verify and hint
    fields (`EncryptionViews.swift:78`, `:154`, `:160`, `:166`), the find bar (`FindBarView.swift:88`, `:148`), the font
    search (`FontChooser.swift:199`), and the gallery's new notebook, rename and search fields (`GalleryView.swift:1183`,
    `:1533`, `:1664`).
  - For the buttons, see DS-3.2 and DS-3.3.
- **DS-1.7** The Apple Events usage description has no Russian (`project.yml:55`).
- **DS-2.1/2.2 Literal spacing (221):** GlassControls 49, GalleryView 46, TrashViews 19, FontChooser 17, SettingsView
  17, OutlineView 13, WelcomeView 13, BackupsView 10, EncryptionViews 10, ImportView 8, ShortcutsView 7, TableControls
  6, FindBarView 4, StickyNoteWindow 2. No view uses `Look.Inset`.
- **DS-2.3 Literal corner radii (40):** GalleryView 10, GlassControls 8, TrashViews 4, and 2 or fewer in 13 more files.
  Off-scale values remain:
  - `TextArea` 10 (`GlassControls.swift:463`), the find bar 14 (`FindBarView.swift:167`), Welcome's cards 18
    (`WelcomeView.swift:252`).
  - The completion panel 8 and its rows 5 (`CompletionPanel.swift:28`, `:105`).
  - The editor's table 6 (`DecoratedLayoutFragment.swift:267`).
  - The segments' 17 is written as a number (`GlassControls.swift:780`, `:783`).
- **DS-2.4 Literal font sizes (28):** GlassControls 13, GalleryView 7, WelcomeView 3, and one each in FindBarView (the
  `.*` at 12), FontChooser, ShortcutsView, `CompletionPanel.swift:29` and `ParagraphStyler.swift:230`.
- **DS-2.5 Colours (182):**
  - 93 system colours or tones, 66 literal opacities, 11 colours from numbers, 7 AppKit colours in views, and 5 uses
    of `Look.mint`/`teal` in controls.
  - By file: GlassControls 54, WelcomeView 31, GalleryView 20, SettingsView 15, TrashViews 8, ParagraphStyler 8,
    ShortcutsView 7, and others.
  - The new colour tokens are not used. For example, `SheetToolbar` writes its fill and rule as literals
    (`GlassControls.swift:218-220`), and the dimming behind cards is `Color.black.opacity(0.18)`
    (`GalleryView.swift:725`).
- **DS-2.6 Icon tiles do not take `Look.Tile`.** Every `IconTile` passes literal colour pairs (`[.cyan, .blue]`,
  `[.orange, .brown]`, `[.purple, .indigo]`… at `TrashViews.swift:16`, `:85`, `SettingsView.swift:288`,
  `WelcomeView.swift:111`, `:121`, `:156`, `BackupsView.swift:156`, `FontChooser.swift:152`, `GalleryView.swift:732`,
  `:1162`, `ShortcutsView.swift:53`…). `Accent.shared.choice.colors` is used instead of `Tile.accent`
  (`GalleryView.swift:730`, `EncryptionViews.swift:66`, `:143`).
- **DS-2.9 Literal shadows (38):** GlassControls 18, GalleryView 5, WelcomeView 4, TrashViews 2, and one each in
  BackupsView, EncryptionViews, FindBarView, FontChooser, ImportView, OutlineView, SettingsView, NoteTools and
  TableControls. Question cards still cast 0.2, 20, 8 (`GalleryView.swift:763`).
- **DS-2.11** The AppKit materials are written inline, not as named constants: `.hudWindow` (`SheetController.swift:219`),
  `.popover` (`StickyNoteWindow.swift:98`), `.menu` (`CompletionPanel.swift:102`).
- **DS-2.13 Literal line widths (22):** GlassControls 9, DecoratedLayoutFragment 5, TrashViews 3, GalleryView 2,
  WelcomeView 2, AppDelegate 1.
- **DS-2.14 Curves not on the list (11):**
  - ease-in-out and springs: GalleryView 5 (:609, :652, :670, :1470, :1498 `.spring(duration: 0.5, bounce: 0.15)`),
    GlassControls 3, WelcomeView 2, SettingsView 1.
  - The press still takes 0.08 (`GlassControls.swift:283`), the sort and filter spring 0.4 (`GalleryView.swift:652`,
    `:670`), the flight 0.5 (:1498) and Welcome's step 0.45 (`WelcomeView.swift:60`).
- **DS-2.15 Animations:**
  - 29 literal durations and 3 inline transitions: GalleryView 14, GlassControls 11, WelcomeView 3, SettingsView 2,
    SheetController 2.
  - Menus use `AnyTransition.menu` (in 0.14 s ease out, out 0.1 s ease out, `GlassControls.swift:1037`), not
    `Look.Motion.menuIn`/`menuOut` (0.22 s / 0.15 s ease in) (`GlassControls.swift:1071`, `GalleryView.swift:364-365`).
  - The filter icon's colour change is `.easeInOut(duration: 0.3)` (`GalleryView.swift:609`), not `blend`.
- **DS-2.16 Icons never move.** The dropdown's chevron turns (`.rotationEffect(.degrees(isOpen ? 180 : 0))`,
  `GlassControls.swift:875`) rather than inking from `chevron.down` to `chevron.up`.
- **DS-2.18 Literal frame sizes (63):** GlassControls 20, GalleryView 14, WelcomeView 8, FindBarView 4, SettingsView 4,
  EncryptionViews 3, and others. Off-scale values remain:
  - Icon buttons at 24 (`NumberField`, `GlassControls.swift:512`).
  - Tiles at 22 and 44 (`TrashViews.swift:16`, `GalleryView.swift:985`, `EncryptionViews.swift:66`).
  - Card widths written as literals: the gallery's question card at 340 (`GalleryView.swift:761`), Settings' archive
    question at 360 (`SettingsView.swift:304`), and panels at 360 (`GalleryView.swift:1198`) and 440
    (`BackupsView.swift:178`).
- **DS-3.1 Components and files.**
  - Missing: `SoftIconButton`, `SoftTextButton`, `SoftSlider`, `SoftSegments`, `SoftField`, `MenuPanel`, `MenuRow`,
    `OverlayCard`, `ScreenCard`, `ShortcutRecorder`, `MessageLine`, `EmptyState`, `TileMark`.
  - None of the listed files exist (`Surfaces.swift`, `SheetToolbar.swift`, `ButtonStyles.swift`, `Dropdowns.swift`,
    `Menus.swift`, `InfoMark.swift`…). Everything sits in `GlassControls.swift`, and `SettingRow` in
    `SettingsView.swift`.
- **DS-3.2 Round buttons drawn outside the component:**
  - The filter button (`GalleryView.swift:600-618`, its own `Button` + `SoftButtonStyle`) and the regex button
    (`FindBarView.swift:98-114`, its own 12-point label in a 26 × 22 capsule).
  - A notebook's delete (`GalleryView.swift:1433-1446`, a 24-point circle in red) and the notebook icon grid
    (`GalleryView.swift:1454-1456`).
  - `InfoMark` is `.buttonStyle(.plain)` with no hover or press (`GlassControls.swift:958`). It should take an unraised
    `SoftButtonStyle`.
- **DS-3.3 Capsule buttons:**
  - `GlassTextButton` pads 14 × 6, not 12 × 6 (`GlassControls.swift:408-409`).
  - Welcome's Skip is its own button (`WelcomeView.swift:35-42`, 10 × 4 padding, `leafCallout`).
- **DS-3.4 Menus:**
  - There is no `MenuPanel`/`MenuRow`; `ChoiceRow` remains (`GlassControls.swift:1109`, `:1126`,
    `GalleryView.swift:1300`, `:1335`, `:1526`).
  - Row spacing and paddings are literals.
  - `ChoiceMenu.minWidth` is a literal 210 (`GlassControls.swift:1094`).
- **DS-3.5 Placing a menu.** `dropdownMenus()` centres every menu under its button (`GlassControls.swift:1059-1072`,
  `.frame(width: button.midX * 2)`). Nothing opens a menu from the button's nearer edge or keeps it 8 points from the
  screen edge, and the drop is a literal 6.
- **DS-3.6** Menus come and go with `AnyTransition.menu`, not `Look.Motion.menuIn`/`menuOut` (see DS-2.15).
- **DS-3.7 Cards over a screen:**
  - There is no `OverlayCard`. The gallery's question card uses padding 22, text in `leafBody` rather than
    `leafCallout`, shadow 0.2/20/8, and a literal dimming (`GalleryView.swift:724-764`).
  - Restore All and the other undoable actions have no `.defaultAction` (none exists in the app).
  - Only three cards bind Esc (`SettingsView.swift:314`, `GalleryView.swift:748`, `EncryptionViews.swift:179`). The
    backups and import confirmations have none.
  - The backup confirmation is drawn inside its panel (`BackupsView.swift:162-163`, `:196`), not on a question card.
- **DS-3.8** There is no `ScreenCard`. Settings' `card()`, the shortcut screen's cards (`CardColumns`) and Welcome's
  `glassCard` (`WelcomeView.swift:246`) are each their own.
- **DS-3.9** Welcome uses no `SettingRow`: its look rows and its recorder rows (`shortcutRow`, `WelcomeView.swift:255`)
  are its own.
- **DS-3.10 Recorders:**
  - `WideRecorder` is private to `ShortcutsView.swift:172` and not a shared `ShortcutRecorder`.
  - Welcome uses the stock `KeyboardShortcuts.Recorder` (`WelcomeView.swift:259`), so a rule's warning cannot show
    there.
  - The shortcut list's reset button is `.buttonStyle(.plain)`, with no hover or press, and `.secondary`
    (`ShortcutsView.swift:146-160`).
- **DS-3.11 Fields.** There is no `SoftField`. The encryption card's fields use `fieldSurface()` with padding 12
  (`EncryptionViews.swift:39-43`), the gallery's search and the notebook fields have their own looks, and the font
  search uses inline modifiers.
- **DS-3.12 Messages.** There is no `MessageLine`. `ImportMessageCapsule` is still used (`ImportView.swift:307`,
  `SettingsView.swift:378`), and the font chooser, Settings and the encryption card keep their own coloured captions.
- **DS-3.13 Empty states.** There is no `EmptyState`. The gallery's empty view uses an `IconTile` of 44, not 40
  (`GalleryView.swift:985`).
- **DS-3.16** Welcome has no `SheetToolbar`. `SheetToolbar`'s fill and rule are literals, not
  `toolbarFill`/`hairline`/`Stroke.line`.
- **DS-3.19** The outline-while-selecting flag is still `selectionShown` (`GalleryView.swift:136`), not
  `isSelectionShown`.
- **DS-3.21 Icons.** Settings → General shows the gear (`gearshape.fill`, `SettingsView.swift:212`), not Leaf's nut.
- **DS-3.22** A self-delete menu item passes `systemImage: ""` (`SheetController+SelfDelete.swift:18`).
- **DS-3.23 The editor's drawing.** `EditorLook` is unused:
  - The table radius is 6 (`DecoratedLayoutFragment.swift:267`), the checkbox 3, and the completion panel's radii are
    8/5.
  - The find highlights' opacities are written as 0.55/0.3 (`MarkdownEditor.swift:1158`).
  - The copy label's font, line widths and the room under wide blocks are literals in `DecoratedLayoutFragment.swift`,
    `CompletionPanel.swift` and `MarkdownEditor.swift`.
- **DS-3.24 The editor's accent.** Tags are drawn in `NSColor.systemTeal` (`ParagraphStyler.swift:322-323`), and
  ticked checkboxes and the picture's hover frame use `NSColor.controlAccentColor` (:388). The app does not hand
  Leaf's accent to `EditorStyle`.
- **DS-3.26 Accessibility.** `InfoMark` is labelled with its words (`GlassControls.swift:964`), not named for what it
  marks with its words as the value.
- **DS-4.1 Voice (16):**
  - Straight apostrophes: "Today's Note", "Leaf's own folder", "a notebook's notes", "This can't be undone" and 8 more.
  - Contractions: "can't", "don’t", "You're".
  - British spelling: "Centred on the screen with the pointer".
  - "your note" in an error: "Leaf could not save your note" (`SheetController+Alerts.swift:61`).
  - Russian em dashes outside the grammar DS-4.1 allows: «Несколько клавиш — и всё под рукой», «Пишите в Markdown —
    Leaf сохраняет…», «…прозрачный или плотный — и шрифт…», «…в папке архива — их не будет видно…», «…или Esc — и лист
    уйдёт», «…а если её нет — ищет его», «…не успела сохраниться — теперь…», «Наберите :heart: — получится…».
- **DS-4.3 Error titles (25).** 24 Russian titles have a subject («Leaf не смог…», «Leaf не удалось…»). One English
  title lacks "Leaf could not" ("Could not change the login item: %@").
- **DS-4.4 Capitals (24 strings in 12 pairs).** These pairs differ only in capitals: All Notes/All notes, Copy with
  Formatting/formatting, Find in Note/note, Focus Mode/mode, Hide the Sheet/sheet, Maximize the Sheet/sheet, New
  Note/note, Outline of Headings/headings, Search Notes/notes, Today's Note/note, Typewriter Mode/mode, Encrypt the
  note/encrypt the note. The ⌃⌥N command reads "New note" in the shortcut list (`AppDelegate.swift:64`).
- **DS-4.5 Ellipses:**
  - "Search All Notes…" and "All Shortcuts…" keep theirs.
  - "Empty" and "Restore" in the trash's menu, and "Edit Notebook", have none.
  - "Delete Notebook…" keeps its ellipsis as an accessibility label.
- **DS-4.6 Russian commands that are nouns:** "Export…" → «Экспорт…» (should be «Экспортировать…»); the Import button
  shares «Импорт» with the section's name (`SettingsView.swift:356`, `:369`).
- **DS-4.7 Meaning moved:** "Restored. …" → «Готово. …»; "Put them back" → «Куда вернуть».
- **DS-4.8 Verbs:**
  - "Move to Trash" (`ShortcutsView.swift:70`) and "Move Back" (`SettingsView.swift:320`) remain.
  - "Unarchive" → «Из архива», not «Вернуть из архива».
  - "Restore All" → «Восстановить всё», and the trash's "Restore" → «Восстановить». Both should be «Вернуть (все…)».
  - "Restore All" also lacks the ellipsis DS-4.8 gives it.
- **DS-4.9 Terms:**
  - "Every Note" is still a string.
  - «Заметки Apple» in a message.
  - The regular expression's error is «Неверный шаблон», not «выражение».
  - «копия» stands alone for a backup outside tight buttons («Последняя копия», «Папка для копий», «В этой папке пока
    нет копий.», «Восстановление из копии»…).
  - ⌃⌥G's command is "All notes" (`AppDelegate.swift:64`, `WelcomeView.swift:115`), not Show Gallery.
  - The Russian collisions are not split: Layout and View are both «Вид»; Default and Normal both «Обычный»; Title is
    «Заголовок».
