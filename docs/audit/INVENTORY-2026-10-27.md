# Inventory, 2026-10-27

Phase 1 of the [cleanup](CLEANUP-2026-10-27.md): how the code, the look and the words are today. Facts only, no
proposals; the owner decides in phase 2 which variant becomes the rule. Code at `b63dfe8`: the baseline `606a1e8` plus the
cleanup plan, with no code changes.

**How it was made.** Counts come from regular expressions over `Sources/`, `App/`, `Tests/` and `UITests/`, comment lines
left out where a count is about code. `Sources/Editor/EmojiData.swift` is generated data and is left out of the counts.
Seven read-only agents read every Swift file in full, one per part: the app's views (two parts), the app's controllers,
Editor, LeafCore with MarkdownEngine and LeafCrashWriter, the tests, and the 515 UI strings of
`App/Localizable.xcstrings`. The rule breaks in section 3 were checked against the code; the others are as the
readers reported them. "About" marks a count made by reading, not by a regular expression. File names are unique in the
repository except `TestSupport.swift`, which is written with its folder; every other place is `File.swift:line`.
Formatting that `swift format` decides is left out.

Contents: [1. Code](#1-code) · [2. Look](#2-look) · [3. Written rules](#3-written-rules) · [4. Words](#4-words) ·
[5. The ten largest inconsistencies](#5-the-ten-largest-inconsistencies).

**Data safety.** Section 3.1 lists three things in LeafCore that worked against the storage rules: a journal entry
that was dropped, one that could be overwritten, and a note sealed on another Mac that could be written back in plain
text (its sealed version kept as a conflict copy). They were fixed on 2026-10-28 on `fix/storage-2026-10-28`, with the
Copied label of section 3.3, under the plan's rule for bugs found on the way.

## 1. Code

### 1.1 Naming

- **Booleans: three forms.** About 55 names have an `is`/`has`/`can` prefix (`isOpen` GlassControls.swift:888,
  `isSearching` GalleryView.swift:107, `hasUnsavedChanges` SheetController+Notes.swift:99, `isLoading`
  MarkdownEditor.swift:109). About 70 are a bare adjective, participle or noun (`raised` GlassControls.swift:275,
  `selectionShown` GalleryView.swift:119, `sheetShown` SheetController.swift:737, `walkingHistory` :179, `focusMode`
  MarkdownEditor.swift:74, `dimmed` ParagraphStyler.swift:172, `pinned` NoteSummary.swift:16, `busy`
  EncryptionViews.swift:23). About 8 are a verb in `-s` (`showsMarkdownSource` MarkdownEditor.swift:91, `asksFirst`
  LinkPolicy.swift:16, `keepsPassword` EncryptionViews.swift:28, `holdsKeyValuePairs` NoteText.swift:98). By part: app
  views about 26 prefixed / 42 bare, app controllers 15 / 12, Editor 14 / 22, LeafCore and MarkdownEngine 6 / 6.
- **One idea, several names.**
  - Chosen: `chosen` (GlassControls.swift:1171), `selected` (GalleryView.swift:1013), `isActive` (GlassControls.swift:408),
    `isHere` (GalleryView.swift:1204), `isChosen` (TrashViews.swift:147), `current` (GlassControls.swift:68).
  - Hover: `pointed` (GlassControls.swift:295), `hovering` (:296, :363), `hovered` (:758), `accessoryHovered`
    (GalleryView.swift:1257).
  - An icon parameter: `systemImage` (GlassControls.swift:404, :1125), `icon` (:1381, GalleryView.swift:1204), `symbol`
    (TableControls.swift:22, GalleryView.swift:82), `systemName` (GlassControls.swift:1040).
  - Display text: `label: LocalizedStringKey` (GlassControls.swift:405, :742, :1124), `title: LocalizedStringKey` (:432,
    :1216), `title: Text` (:887, :1168, :1378), `words: String` (:982), `name: Text` (GalleryView.swift:257).
  - Dismissing: `dismiss` (GlassControls.swift:1136, GalleryView.swift:1244, FontChooser.swift:141), `close`
    (TrashViews.swift:159, GalleryView.swift:1233), `onClose` (FindBarView.swift:26), `onHide` (GalleryView.swift:143),
    `onBack`, `onCancelEncrypting`.
  - Work in progress: `isWorking` (ImportView.swift:47, BackupsView.swift:20) vs `busy` (EncryptionViews.swift:23).
  - Encrypted: `Note.isEncrypted` (NoteStore.swift:17) vs `NoteSummary.encrypted` (NoteSummary.swift:26). Ordered:
    `ListItem.isOrdered` (Syntax.swift:126) vs `listMarker(ordered:)` (Syntax.swift:40). Opening:
    `.fence(isOpening:)` (Syntax.swift:69) vs `Tag.closing` (HTMLToMarkdown.swift:63).
  - The sheet on screen: `isVisible` returns `sheetShown` (SheetController.swift:734); AppDelegate uses both
    (AppDelegate.swift:492, :600).
  - The outside-click decider: `menuEvent` (GalleryView.swift:457), `decide` (GlassControls.swift:972),
    `dropdownDecision` (:1476).
- **Verbs.**
  - Alert helpers: `report…` (`reportError`, `reportSaveError`, `reportOpenError` SheetController+Alerts.swift:21, :55,
    :69; `reportExportError` SheetController+Export.swift:53) vs `show…Alert` (SheetController+Alerts.swift:85, :95, :106).
  - A menu action and the sheet method it calls: `showGallery` → `toggleGallery` (AppDelegate.swift:541), `findInNote` →
    `toggleFind` (:571), `showShortcuts` → `toggleShortcuts` (:563), `searchNotes` → `searchGallery` (:583).
  - Putting something on screen: `present(_:)` (SheetController.swift:546), `show()` (:383), `show(_:)` (:665),
    `display(_:)` (SheetController+Notes.swift:238), `showNoteContent` (SheetController+Encryption.swift:17).
  - Loading: `reload()` (BackupsView.swift:56), `load()` and `refresh()` (FontChooser.swift:34, :127).
  - One name, unrelated jobs: `carryOut(_:)` (LeafIntents.swift:11, SheetController+Links.swift:108); `restore`
    (SheetController+Gallery.swift:294 the trash, :375 a backup).
  - Getters named as nouns (`image(for:)` MarkdownEditor.swift:558, `tableCaret(at:)` :976) vs verbs
    (`placeTableButton` :880); `handle…` returning `Bool` (:1196, :1202, :1242, :1369, DirectScrolling.swift:30). In
    `EditCommands`, nouns (`newline`, `tableRow`, `imageWidth`) beside verbs (`insertTable`, `toggleWrap`, `remind`).
  - `EditCommands.replacing(_:with emoji:)` (EditCommands.swift:219) also inserts wiki links and tags
    (MarkdownEditor.swift:1390).
- **Argument labels for a line.** `inLineAt:` (MarkdownEditor.swift:649, :652, :1026, :1472, EditCommands.swift:574),
  `forLineAt:` (MarkdownEditor.swift:759, :1414), `ofLineAt:` (:923), `openingFenceAt:` (:1401, :1442), `containing:`
  (:747), `fenceLine:` (:1456), unlabelled (:785), `ofTableAt:in:` (EditCommands.swift:509).
- **Settings accessors vs their keys.** `opening` for `sheetOpening` (AppDelegate.swift:238), `transparency` for
  `sheetTransparency` (:258), `trashDaysKept` for `trashDays` (:246), `welcomeWasShown` for `welcomeShown` (:254).
- **Type names.**
  - Views with and without `View`: `SettingsView`, `LockedNoteView` vs `FontChooser`, `BackupList`, `EncryptCard`,
    `StickyStrip`.
  - Models with and without `Model`: `GalleryModel`, `FindModel`, `NoteInfoModel`, `EditorToolbarModel`, `LockModel`
    vs `StickyTitle` (StickyNoteWindow.swift:242). Top-level model classes vs a nested `TableControls.Model`
    (TableControls.swift:16).
  - `Glass…` controls drawn as soft UI (`GlassIconButton`, `GlassTextButton`, `GlassSegments`, `GlassSlider`:
    GlassControls.swift:421, :454, :821, :1345) beside `Soft…` names (`SoftToggle`, `SoftButtonStyle` :460, :273).
  - `private enum Menu` (GalleryView.swift:270) shadows SwiftUI's `Menu`; there is also `DropdownMenus.Menu`
    (GlassControls.swift:1092).
  - Parsing: initialisers in LeafCore (`NoteText(parsing:)` NoteText.swift:21, `LeafLink.init?(_:)` LeafLink.swift:19),
    verb statics (`HTMLToMarkdown.convert` :10, `TextMerge.merge`), statics on caseless enums in MarkdownEngine
    (`BlockParser.parse` BlockParser.swift:44, `CodeLexer.tokenize` CodeLexer.swift:233, `ReminderSyntax.first(in:)`
    Reminders.swift:50, `LinkScheme.of` LinkScheme.swift:14).
  - Namespaces: `-Parser`/`-Lexer`, `-Syntax` (Tags.swift:7, Reminders.swift:44), bare `HTML` (HTMLRenderer.swift:39),
    plurals (`Attachments`, `Backups`), `NoteNaming`, `Importer`, `SelfDelete`.
  - Results: `Importer.Report` (:23), `Backups.RestoreReport` (:26), `ExternalProgram.Result` (:10, shadows
    `Swift.Result`), `RecoveryOutcome` (NoteStore.swift:50).
  - Abbreviations: `fd` (NoteStore.swift:943) vs `descriptor` (Attachments.swift:45, Importer.swift:122); `b`/`o`/`t`
    (TextMerge.swift:20-22); `c` for the UTF-16 buffer in every MarkdownEngine parser.
- **Files that name no type in them.** GlassControls.swift, ImportView.swift (ImportModel, AppleNotes, ImportChooser,
  ImportMessageCapsule), BackupsView.swift (BackupModel, NotSavedFirst, BackupList), EncryptionViews.swift,
  TrashViews.swift (`Stack…` views), ShortcutChecks.swift, Syntax.swift, Outline.swift (Heading, TextStats), Tags.swift
  (TagSyntax), Reminders.swift, HTMLRenderer.swift (`enum HTML`), FindTests.swift, TagTests.swift. Files that hold an
  unrelated type beside their own: FindBarView.swift (EditorToolbar, EditorToolbarModel :32, :40), OutlineView.swift
  (NoteInfoModel :9), AppDelegate.swift (12 top-level declarations, among them `Preferences`, `Theme`, `Log`),
  SheetController.swift (4 classes, :13, :52, :60, :78), NoteStore.swift (5 types). Every other LeafCore file names its
  type.

### 1.2 Access control

- `private` is the rule almost everywhere. `fileprivate` 4 times, all in the app: AppDelegate.swift:829, :854,
  GlassControls.swift:1068, EncryptionViews.swift:39.
- Restricted setters: `private(set)` 12 in the app, 8 in Editor (`public private(set)` MarkdownEditor.swift:18), 2 in
  LeafCore (`public internal(set)` NoteStore.swift:10-13, `public private(set)` NoteText.swift:13, Autosaver.swift:11).
  MarkdownEngine has none: plain `public var` (Syntax.swift:9, :74, :116). `LockModel` has none, every property settable
  (EncryptionViews.swift:17-29); the other four app models use `private(set)`.
- CLAUDE.md: in `SheetController`'s parts, "a member another part uses is internal, the rest private". Internal but used
  only in its own file: `openEncryptCard` (SheetController+Encryption.swift:157), `openWikiLink`
  (SheetController+Links.swift:72), `topAligned` (SheetController.swift:362). `presentAlert`
  (SheetController+Alerts.swift:34) and `showInFinder` (SheetController.swift:356) are private, so the Export and Links
  parts build their own alerts and Finder reveals (section 3).
- Helper types: `private` (SettingRow SettingsView.swift:649, WideRecorder ShortcutsView.swift:172, StickyStrip
  StickyNoteWindow.swift:247) vs internal and used in one file (WelcomeBackdrop WelcomeView.swift:277).
- The same helpers at two levels: internal `ascii`/`isSpaceOrTab`/`isDigit` (BlockParser.swift:348-351) and `private`
  copies (InlineParser.swift:432-434).
- Public structs with an explicit public `init` (Syntax.swift:12, :105, Reminders.swift:15, NoteSummary.swift:28,
  Importer.swift:16) vs none (ListItem, LineInfo, Heading, TrashStack, Backups.Backup, Importer.Report,
  ExternalProgram.Result).
- Extension members carry their own `public`; no `public extension` anywhere (consistent).
- Tests: helpers `private func` (most) vs internal (SelfDeleteTests.swift:16, ReminderPresetTests.swift:17,
  ReminderTests.swift:12, AutosaverTests.swift:25); constants `private static let` (FontTests.swift:13,
  ScrollTests.swift:58) vs `static let` (CrashRecoveryTests.swift:12, ExportTests.swift:11).

### 1.3 File and type layout

- **`// MARK:`** 121 in all (LeafCore 9, MarkdownEngine 10, Editor 33, App 33, Tests 36), always `// MARK: Title`,
  never `// MARK: -`. None in 16 files of the app: GlassControls, GalleryView, TrashViews, OutlineView, FindBarView,
  TableControls, ShortcutsView, FontChooser, ImportView, BackupsView, EncryptionViews and the parts
  SheetController+Alerts, +Links, +Stickies, +SelfDelete, +Export. Under the wrong heading: `fontChoices` under
  "Backups" (SettingsView.swift:479), `archiveDefaultPath` under "Pieces" (:582), the "Emphasis" MARK above `imageSize`
  (InlineParser.swift:195). One MARK at file scope (Attachments.swift:82).
- **Several types per file** is common in every module; models and their views share a file in FontChooser, ImportView,
  BackupsView, EncryptionViews, FindBarView and OutlineView.
- **Stored properties.** `SheetController`'s sit together (SheetController.swift:87-187) except `slidingOut` (:597) and
  `spotlightWasOn` (:707), and in `ArrowCursorHostingView` `arrowArea` (:23) comes after the methods. `MarkdownEditor`
  spreads stored properties and static constants among its sections
  (MarkdownEditor.swift:85, :89, :368, :607, :744, :904, :1108-1109, :1284). A `@State` in the middle of the `@AppStorage` list (SettingsView.swift:26).
- **Nested types** first (GlassControls.swift:738, :1122, CodeLexer.swift:22, WelcomeView.swift:13), between stored
  properties (GalleryView.swift:270, :285, EncryptionViews.swift:120) or last (HTMLToMarkdown.swift:61-85,
  NoteStore.swift:886). Small helper types nested (`TableAtCaret` MarkdownEditor.swift:805, `Row`
  CompletionPanel.swift:15) or top-level (`Suggestion` CompletionPanel.swift:7, `TextEdit` EditCommands.swift:8).
- **Static constants** at the top (GalleryView.swift:311-316, NoteCipher.swift:27-36), between methods
  (GalleryView.swift:555, :624-637, TableControls.swift:120, DecoratedLayoutFragment.swift:60-67, NoteStore.swift:296,
  :760), after `body` (WelcomeView.swift:305) or after `init` (CompletionPanel.swift:44).
- **Protocol conformances.** One extension per protocol (AppDelegate.swift:877, :916) vs in the class header with a
  `// MARK: NSWindowDelegate` section (SheetController.swift:772).
- **Split declarations.** `extension View` in three blocks of one file (GlassControls.swift:205, :219, :1101); the
  `KeyboardShortcuts.Name` extension across two files (AppDelegate.swift:14-111, ShortcutChecks.swift:11-58);
  `MarkdownDocument` features in extensions in four files (HTMLRenderer.swift:6, Outline.swift:15, Tags.swift:40,
  Reminders.swift:112).
- **Imports.** Most `SheetController` parts import the same six modules; the Encryption (:4-8) and SelfDelete (:4-6)
  parts import other sets. SelfDelete is the one part without a doc comment on its extension (:24) and puts an
  `ActionMenu.Item` extension before it (:8).
- **Helpers in tests** at the top of a suite, in the middle (NoteStoreTests.swift:132, EditCommandsTests.swift:160,
  TagTests.swift:369, SheetFlowUITests.swift:957) or at the bottom (EmojiTests.swift:126, TextMergeTests.swift:61).

### 1.4 Errors

- **How a function says it failed.** `throws` (LeafCore 76, Editor 9, App 20; MarkdownEngine 0, which uses
  `precondition` and optionals), an optional (`trashIfDue` NoteStore.swift:751, `NotesPassword.password` :73,
  `storeImage` SheetController+Notes.swift:450, every `EditCommands` command), a `Bool` (`settleEdits`, `switchTo`,
  `newNote`; MarkdownEditor.swift:195, :683, :1073), `throws` and a `Bool` together (`deleteIfBlank`
  NoteStore.swift:768, `removeIfEmpty` :488, `Backups.move` :127), or a `Result` (NotesPassword.swift:88,
  NoteStore.swift:965).
- **Error types.** Top-level `…Error` enums (NoteStore.swift:29, NoteCipher.swift:16, Export.swift:30,
  FontLibrary.swift:9), a nested `Backups.BackupError` (:34), structs without the suffix (`ExternalProgram.TimedOut`
  :17, `NotSavedFirst` BackupsView.swift:143, `ScriptFailed` ImportView.swift:190, `SaveFailed` in
  AutosaverTests.swift:11), system errors thrown as they are (`CocoaError` Attachments.swift:36,
  MarkdownEditor.swift:1577, SheetController+Gallery.swift:366 meaning "no store"; `POSIXError` NoteStore.swift:944,
  Attachments.swift:50, Importer.swift:127; a raw `CFError` FontLibrary.swift:100). `LocalizedError`: only
  `ScriptFailed` and the app's `Explanation` (SheetController+Alerts.swift:14), which also carries notices that are
  not errors ("The notes are in All Notes", SheetController+Gallery.swift:138-143).
- **`try?`** 88: LeafCore 65 (NoteStore 34, Backups 11, Importer 9), Editor 8, App 15. `try!` only in tests (3).
- **What the app does after a failed operation.**
  - `do`/`catch` then `reportError` (an alert): about 22 (all of SheetController+Gallery.swift,
    SheetController+Encryption.swift:132, :151, SheetController+Notes.swift:48, :130, :358, :460, :469,
    SheetController+Links.swift:91).
  - `do`/`catch` then a log line only: about 11 (SheetController+Notes.swift:33, :56, :95, :202,
    SheetController+Encryption.swift:79, SheetController+SelfDelete.swift:48, NotesPassword.swift:62,
    ReminderClock.swift:127, :142, SpotlightIndex.swift:31).
  - A message in the view: `String?` (BackupsView.swift:22, FontChooser.swift:26, SettingsView.swift:54), a `Message`
    struct with `isError` (ImportView.swift:41), an enum `Problem` (EncryptionViews.swift:9), `lockModel.problem`
    (SheetController+Encryption.swift:53, :64).
  - `NSSound.beep()`: 13.
  - Nothing (SheetController+Notes.swift:81, :212, StickyNoteWindow.swift:134). `StickyNoteWindow.change` drops the
    change without a word while the autosaver is busy (:169).
  - Logged twice: SheetController+Notes.swift:47 logs, then `reportError` (:48) logs again
    (SheetController+Alerts.swift:22).
- **Alerts, four ways.** `presentAlert` (6 calls, all in SheetController+Alerts.swift); an `NSAlert` with
  `beginSheetModal` directly (SheetController+Export.swift:55-60, SheetController+Links.swift:22-27, :41-52, :54-67);
  `runModal` inside a `Task` (AppDelegate.swift:454-469); in-sheet confirmation cards (GalleryView.swift:690,
  SettingsView.swift:282, BackupsView.swift:213, ImportView.swift:293, the encrypt card). `alertStyle` is `.warning`,
  `.informational` (SheetController+Links.swift:24) or unset (SheetController+Alerts.swift:86, :107).
  `window.sharingType` is set in `presentAlert` (:35), again by hand in Export:56 and Links:23, :42, :55, and not on the
  quit alert (AppDelegate.swift:460).
- **Typed catches, three forms:** `catch FontLibraryError.notAFont` (FontChooser.swift:88), `catch is
  ExternalProgram.TimedOut` (ImportView.swift:221), `error is` / `case … = error` (BackupsView.swift:132-135); also
  `catch CocoaError.fileWriteFileExists` (SheetController+Gallery.swift:113).
- **File coordination errors** are carried out of the block by hand 8 times (`coordinationError` plus `trashError`,
  `deleteError`, `moveError` or `bodyError`: NoteStore.swift:114, :398, :491, :780, :974, :1022, Backups.swift:254,
  :263), once with a `Result` preset to a failure (NoteStore.swift:965).
- **Two `existingData(at:)`:** NoteStore reads first and asks whether the file exists only when the read fails
  (NoteStore.swift:908-915); Backups asks first, then reads (Backups.swift:228-233).
- **Traps.** `fatalError` (CompletionPanel.swift:42, DecoratedLayoutFragment.swift:24, SheetController+Export.swift:93),
  `preconditionFailure` (MarkdownEditor.swift:122), `precondition` (MarkdownDocument.swift:51, :97), `assert`
  (MarkdownEditor.swift:346). Force unwraps: MarkdownEditor.swift:1557-1559, ReminderPreset.swift:13, Export.swift:130
  (`as!`), NotesPassword.swift:57.
- **Return documentation:** `- Returns:` (NoteStore.swift:361, :371, :431, :486, :660, :750, Backups.swift:125) vs prose
  ("Returns whether…" NoteStore.swift:766, "Answers…" Backups.swift:179).

### 1.5 Concurrency

- **Default isolation.** The app target (project.yml:62) and Editor (Package.swift:23) default to the main actor;
  LeafCore and MarkdownEngine set none. In the app, `@MainActor` is still written 15 times (ReminderClock.swift:13,
  LeafIntents.swift:10, :21, :34, :46, five `@MainActor @Observable` model classes, TableControls.swift:14,
  `Task { @MainActor in }` SheetController+Notes.swift:63, StickyNoteWindow.swift:209); Editor writes none.
- **LeafCore's kinds:** an `actor NoteStore` on its own `DispatchSerialQueue` executor (NoteStore.swift:66, :81-82), a
  `@MainActor final class Autosaver` (:9), a `Sendable` class with `nonisolated(unsafe)` state and a `DispatchQueue`
  (FolderWatcher.swift:9, :15-16). `MarkdownDocument` has no isolation and is not `Sendable` (:11).
- **Work off the main thread, five ways.** `@concurrent nonisolated` (SheetController+Encryption.swift:83, :87,
  NoteStore.swift:530, :544); `@concurrent` without `nonisolated` (SheetController+Notes.swift:475,
  NotesPassword.swift:88, Backups.swift:58, :198, ImportView.swift:153, :157, :163, :216, FontLibrary.swift:26);
  `Task.detached` (SheetController+Notes.swift:405, SheetController+NoteTools.swift:70, MarkdownEditor.swift:564-566
  inside a `Task {}`); a continuation over `DispatchQueue.global()` (ExternalProgram.swift:45-46,
  FontLibrary.swift:44, :110); a plain `async static` (ExternalProgram.swift:19).
- **Work started on the main thread.** `Task {}` 89 (App 84, LeafCore 3, Editor 2), `DispatchQueue.main.async` 15 (App
  11, Editor 4) plus `asyncAfter` 2 (AppDelegate.swift:414, MarkdownEditor.swift:1449), `RunLoop.main.perform` 1
  (SheetController+Alerts.swift:41), `.task` 1 (FontChooser.swift:193). Timers: `Timer.scheduledTimer`
  (SheetController+Notes.swift:67) vs `Timer` added to `RunLoop.main` in `.common` (ReminderClock.swift:103-106).
- **Back to the main actor.** `MainActor.assumeIsolated` 14 (observers on `.main`, timers, event monitors, an animation
  completion SheetController.swift:640); completion closures (SheetController+Links.swift:49, :63,
  SheetController+Notes.swift:62).
- **Observers.** `addObserver(forName:object:queue:)` with the token thrown away (6 in the controllers,
  TableControls.swift:53); SwiftUI `.onReceive` (GlassControls.swift:962, :1019); a selector-based observer
  (MarkdownEditor.swift:136-137).
- **Is it still the same note after an `await`?** `self.store === store` about 20 (SheetController+Encryption.swift:57,
  SheetController+Gallery.swift:216, SheetController+Notes.swift:36, :193, SheetController+Stickies.swift:62);
  `note?.id == x.id` about 12 (SheetController+Encryption.swift:60, :76, :125, SheetController+Gallery.swift:33,
  SheetController+Notes.swift:91, :261, :304); `autosaver.isIdle` again (SheetController+Encryption.swift:76,
  SheetController+Notes.swift:301, :306, SheetController+Gallery.swift:379, SheetController+Stickies.swift:36); a request
  or ticket (FontChooser.swift:65, `sourceSwitches` SheetController+Gallery.swift:174, :192); an id in the window
  (StickyNoteWindow.swift:173, :185, :222, ImportView.swift:149); nothing (SettingsView.swift:274-275, :323-324,
  BackupsView.swift:76-79, the picture load MarkdownEditor.swift:567); only `listedBefore` after the new notebook's
  await (GalleryView.swift:1492-1503).
- **One at a time.** A chained task (`linkInProgress` SheetController+Links.swift:99-105), two flags
  (`galleryReloading`/`galleryReloadAgain` SheetController+Gallery.swift:155-166), a ticket (:174), cancel the previous
  task then check `Task.isCancelled` (SheetController+Notes.swift:401, SheetController+NoteTools.swift:65,
  ReminderClock.swift:64, SpotlightIndex.swift:20), a `Bool` guard flag before `DispatchQueue.main.async`
  (MarkdownEditor.swift:447, :873) or none (:528).
- **Cancellation.** Views start tasks with no cancellation (SettingsView, FontChooser, ImportView, BackupsView,
  GalleryView.swift:1230, :1492); `catch` then `Task.isCancelled` (Autosaver.swift:73-74); a deadline's result
  (ExternalProgram.swift:37-39); `return false` (FontLibrary.swift:66).
- **Capturing `self`.** `[weak self]` 102 times in the controllers; strong in the `pendingLinks` closures
  (SheetController+Links.swift:98, :130, :148) and in `StickyNoteWindow.close()`'s task (:145); `_ = Task`
  (SheetController.swift:340).
- **Locks and `Sendable`.** `OSAllocatedUnfairLock` (FontLibrary.swift:42, NoteStoreTests.swift:25) vs `NSLock`
  (LeafCoreTests/TestSupport.swift:53). `@unchecked Sendable` 2 (MarkdownEditor.swift:550, ParagraphStyler.swift:206).
  MarkdownEngine's public values are `Hashable, Sendable`; LeafCore's are `Sendable, Equatable`, and its error enums do
  not say `Sendable`.

### 1.6 Logging

- One `Logger`, `Log.app` (subsystem "Leaf", category "App", AppDelegate.swift:349), and one `OSSignposter` (category
  "Sheet", SheetController.swift:161). Only the app target logs. LeafCore, MarkdownEngine and Editor do not: errors go
  to the caller (`throws`, `Autosaver.onError` Autosaver.swift:29) or into state (`failedImages`
  MarkdownEditor.swift:570, `FindMatches.isBroken` FindMatches.swift:22).
- Levels: `error` 16, `notice` 2 (AppDelegate.swift:315, ReminderClock.swift:113), `info` 1 (NotesPassword.swift:78).
- Message forms: "X failed: …" (SheetController+Notes.swift:33, :95, SheetController+Alerts.swift:56, :70,
  SheetController+Export.swift:54, SpotlightIndex.swift:31), "Could not …: …" (SheetController+Encryption.swift:79,
  SheetController+Notes.swift:47, :56, :202, SheetController+SelfDelete.swift:49, NotesPassword.swift:62,
  ReminderClock.swift:127), a sentence (NotesPassword.swift:81, ReminderClock.swift:142), the alert's title
  (SheetController+Alerts.swift:22).
- The error as `error.localizedDescription` everywhere except `String(describing: error)` (SheetController+Notes.swift:56).
  `privacy: .private` 16, `.public` 2 (section 3).
- `print` only in LeafCrashWriter (main.swift:14, :24) and the performance tests (EditorPerformanceTests.swift:64,
  PerformanceTests.swift:47).

### 1.7 Comments

- **Amounts.** Lines of `///`: LeafCore 336, MarkdownEngine 159, Editor 420, App 751, Tests 156, UITests 42. Lines of
  `//` on their own: 70, 45, 87, 248, 123, 37. Trailing `//`: 21, 27, 31, 100, 58, 18.
- **Which members have a doc comment.** Most do. Without one: about 35 in the `SheetController` parts
  (SheetController.swift:351, :546, SheetController+Alerts.swift:55, :69, SheetController+Gallery.swift:280, :307,
  :317, :340, :351, SheetController+NoteTools.swift:42, :127, :240, :246), about a dozen in Editor
  (MarkdownEditor.swift:243, :267, :1202, :1212, DecoratedLayoutFragment.swift:27, :60, CompletionPanel.swift:88,
  :165, Export.swift:15, :30, LinkPolicy.swift:20, EmojiShortcodes.swift:31), some private members of Settings
  (SettingsView.swift:462, :588, :617 without, :264, :632 with). In tests, 71 of 406 have a `///` in place of a display
  name.
- **Fields:** `///` above (HTMLToMarkdown.swift:87-90) or `//` after, sometimes in one struct (:96,
  InlineParser.swift:13-15, MarkdownDocument.swift:26).
- **Where a decision came from, spelled about eight ways:** "(audit CP-6)" (MarkdownEditor.swift:286), "Audit DS-7:"
  (TrashTests.swift:37), "(review RV-4)" (MarkdownEditor.swift:181), "(review)" (SelfDeleteTests.swift:86), "(ADR-0012)"
  (FontChooser.swift:9), "(the owner's choice, 2026-09-29)" (DirectScrolling.swift:6), "(the owner's choice of
  2026-10-14)" (EditCommands.swift:314), "(the owner's report of 2026-10-06)" (MarkdownEditor.swift:366), "Review
  focus:" inside an `#expect` message (ReminderTests.swift:21). GlassControls and GalleryView carry 26 dated owner notes;
  LeafCore and MarkdownEngine 39 audit, review or ADR ids.
- **Tone.** Present-tense description almost everywhere; history in a few ("SwiftUI lost the text…",
  GlassControls.swift:791).
- **Comments that do not match their code.** Misplaced or two summaries stacked: MarkdownEditor.swift:72-73 (on
  `focusMode`), :1484-1485, :1514-1519 (`containerRect`'s doc on `caretLineMiddle`), EditCommands.swift:525-527,
  :532-534, GalleryView.swift:502 (`closeMenu` described as the strip). Pointing at the wrong code:
  GlassControls.swift:1436 (`MenuEvents` refers to `GalleryView.menuEvent`, which has its own decider). Stale:
  "warnings under the shortcut" (SettingsView.swift:56, ShortcutsView.swift:13) against ShortcutsView.swift:127-129.
  The same sentence twice: MarkdownEditor.swift:189, FindMatches.swift:25. Restating the code: ImportView.swift:97,
  :114, ShortcutsView.swift:21, :23, StickyNoteWindow.swift:240.
- **Other forms.** One DocC `- Parameters:` block (GlassControls.swift:1277). `ponytail:` notes (NoteStore.swift:529,
  :813, MarkdownDocument.swift:115, SpotlightIndex.swift:15). Comment lines over 120 columns: GlassControls.swift:1212
  (148), GalleryView.swift:1329, :1485.

### 1.8 Constants

- **Where tunables live:** `static let` in the type or an enum (NoteCipher.swift:27-36, SelfDelete.swift:10-14,
  DecoratedLayoutFragment.swift:60-67, GalleryView.swift:311-315, GlassControls.swift:368-371), an instance `let`
  (GalleryView.swift:316, :555, GlassControls.swift:1338, SettingsView.swift:651-654), a style struct
  (`EditorStyle` ParagraphStyler.swift:53-57, :95-97), a default argument (Autosaver.swift:41-42, repeated at :106-107,
  NoteSummary.swift:55, :109, FolderWatcher.swift:19, GlassControls.swift:406, :637, :891), or a literal at the call.
- **Literals at the call, among them:** `86_400` three times (BackupsView.swift:71, SheetController+Notes.swift:53,
  Backups.swift:173), `30 * 60` (SheetController+Notes.swift:67), a history cap of 100 (:368), a caret cap of 200
  (:421), 400 ms (SheetController+NoteTools.swift:64), 1 s (ReminderClock.swift:66), 3 s (SpotlightIndex.swift:22),
  1.5 s (AppDelegate.swift:414, MarkdownEditor.swift:1449), 6 s (ImportView.swift:148), the place button's 222
  (GalleryView.swift:566), sticky window sizes 340×300 and 220×160 (StickyNoteWindow.swift:55, :66), the recorder's
  160 (ShortcutsView.swift:199), the largest picture 520 and 2000 px (MarkdownEditor.swift:590, :626), `max(40, …)`
  although `smallestPicture = 40` exists (:587, :1108), `80` and `255 - 16` (Attachments.swift:68), `220`
  (Outline.swift:39), `32` (InlineParser.swift:356), `0o644` three times.
- **Setting defaults:** `Preferences.default…` (AppDelegate.swift:226, :228) beside literals in the same enum (`0.25`
  :234, `30` :246); `@AppStorage` declarations with `Preferences.default…` (SettingsView.swift:36, :41) or a literal
  (:42, :49); WelcomeView repeats Settings' defaults (WelcomeView.swift:19-23).
- **Keys.** Settings keys in `Preferences`, one beside it (`NotesPassword.preferencesKey` NotesPassword.swift:15) and
  three written inline ("resetTestingSettings" AppDelegate.swift:286, "testingLinks" :418,
  "NSDisabledCharacterPaletteMenuItem" :371). Frontmatter keys as literals ("id", "created", "pinned", "color":
  NoteStore.swift:130-131, :711, :717, NoteSummary.swift:97-103, SelfDelete.swift:55) vs constants
  (`SelfDelete.periodKey`/`dateKey`, `NoteCipher.hintKey` :36). The coordinate space `"gallery"` as a literal 4 times
  (GalleryView.swift:365, :576, :589, :618) vs a computed name (GlassControls.swift:865).
- **Characters:** `ascii("x")` (BlockParser, InlineParser), UTF-16 hex (CodeLexer.swift:267 on, Reminders.swift:57,
  :72, MarkdownEditor.swift:1000, EditCommands.swift:211, :262), string literals (MarkdownTextView.swift:60,
  EditCommands.swift:329). Space or tab tested four ways: `$0 == " " || $0 == "\t"` (MarkdownEditor.swift:383, :395,
  EditCommands.swift:450), `[0x20, 0x09].contains` (EditCommands.swift:549, :690), `== 0x20 || == 0x09` (:432, :467),
  `CharacterSet.whitespaces` (MarkdownEditor.swift:667).

### 1.9 SwiftUI composition

- **Pieces of a view, three forms, often in one view:** 52 `struct …: View`, 74 computed `var …: some View`, 29
  `func …() -> some View`, with `@ViewBuilder` 15 times. SettingsView, GalleryView, WelcomeView, ShortcutsView,
  FontChooser and EncryptionViews use all three or two of them.
- **Shared styling:** `ViewModifier` 2 (GalleryView.swift:1006, GlassControls.swift:1057), `View` extensions
  (GlassControls.swift:208, :221, :231, :1103, a `fileprivate` one EncryptionViews.swift:39), `ButtonStyle` 2
  (GlassControls.swift:273, :353), or the same modifier chain copied (section 2.11).
- **Models.** 11 `@Observable` classes (5 written `@MainActor @Observable`), no `ObservableObject`. A model reaches a
  view as `@Bindable` (9: GalleryView.swift:268, :1654, FindBarView.swift:76, FontChooser.swift:140, ImportView.swift:244,
  BackupsView.swift:147, EncryptionViews.swift:50, :119, SettingsView.swift:20), a `@State` that owns it
  (SettingsView.swift:59) or holds an optional (:58), a plain `let` (StickyNoteWindow.swift:248), a `let` with
  `Binding(get:set:)` built in the view (TrashViews.swift:111, TableControls.swift:192, GalleryView.swift:665), or the
  `Accent.shared` singleton read in the view (GlassControls.swift:166, :439, GalleryView.swift:728,
  EncryptionViews.swift:66, :143).
- **Callbacks on models:** `@ObservationIgnored var on…` (GalleryView.swift:139-167, FindBarView.swift:21-26,
  OutlineView.swift:16) vs an observed `var toggle` (TableControls.swift:18); async closures (BackupsView.swift:27, :30,
  SettingsView.swift:18-19) vs plain ones (EncryptionViews.swift:32-34).
- **Settings in views:** `@AppStorage` (31, all with `store: Preferences.store` but `notesFolderPath`) vs `Preferences.store` in a `didSet` or a model
  (GalleryView.swift:72, :124, :129, GlassControls.swift:111). The same key through both: `editorFont` is read and
  written by `FontChooserModel` through `Preferences.store` (FontChooser.swift:32, :134) and by its view through
  `@AppStorage` (:142). `notesFolderPath` uses the standard store on purpose (AppDelegate.swift:268).
- **Reference helpers** held in `@State` (GlassControls.swift:931-933, :984-986, GalleryView.swift:296, :299, :1020) or
  a stored `let` (TableControls.swift:40-42).
- **Animating a choice:** `Binding.animation` (GalleryView.swift:650) and `withAnimation` in a setter (:665-669) in one
  function.
- **Closing when the sheet hides:** `.sheetDidHide` (GlassControls.swift:962, :1019) vs a `focusRequest` change
  (GalleryView.swift:371-376).
- **Where a view is on screen:** an anchor preference (GlassControls.swift:949, :1002), `onGeometryChange` in a named
  space (GalleryView.swift:575, :588, :617), an `NSView` anchor (GlassControls.swift:1415, TableControls.swift:41).
- **Esc:** `.onExitCommand` 7 times (GalleryView.swift:404, :1201, :1536, :1675, TrashViews.swift:140,
  FindBarView.swift:173, GlassControls.swift:506) vs key code 53 (GlassControls.swift:1458).
- **A click outside, six monitors:** TextArea and NumberField, near copies (GlassControls.swift:523-538, :597-612),
  `MenuEvents` (:1454), the gallery's `menuEvent` (GalleryView.swift:457), a local monitor
  (SheetController+NoteTools.swift:29), a global monitor (SheetController.swift:721).
- **Click-through `NSView`s:** two (GlassControls.swift:1430, GalleryView.swift:1702).

### 1.10 Localized strings

- **APIs in the app:** `String(localized:)` 207, `Text("…")` and `LocalizedStringKey` (32 declarations of the type),
  `LocalizedStringResource` 14 (AppDelegate.swift:63-89, LeafIntents.swift:16, :28, :41, ShortcutsView.swift:22, :24,
  :108, :175, TableControls.swift:22, turned back into `LocalizedStringKey(String(localized:))` at :200, :208),
  `Text(verbatim:)` 36. No translator comments (`comment:` 0). One struct mixes `LocalizedStringKey` and
  `LocalizedStringResource` (ShortcutsView.swift:17-18 vs :22, :24).
- **Keys:** 494 are the English text; 21 are identifiers with a `defaultValue` (`note-menu.archive`,
  `trash-menu.restore`, `code-block.copy`, `code-block.copied` and 17 `key.*`).
- **Built at run time:** a key from a runtime string (SettingsView.swift:459); sentences put together from pieces
  (ImportView.swift:104-108, BackupsView.swift:239, ShortcutsView.swift:119); joiners that are not localized (", "
  GalleryView.swift:846-851, GlassControls.swift:1328; " · " OutlineView.swift:87; "\(current)/\(total)"
  FindBarView.swift:179).
- **Not localized:** "Esc", "Tab", "Return" (ShortcutsView.swift:56, :61, :70), "Apple Notes" (ImportView.swift:174),
  "Leaf" (SheetController.swift:196, AppDelegate.swift:617). Editor has no localization of its own: its English
  defaults are replaced by the app (MarkdownEditor.swift:59-64, CompletionPanel.swift:80, which defaults "Suggestions"
  a second time). LeafCore writes English into file names ("Notebook" NoteStore.swift:624, :640; "Imported"
  Importer.swift:35, :99; "Untitled" :63, :85; "Image …" Attachments.swift:66; "Leaf Backup " Backups.swift:41;
  " (conflict …)" NoteNaming.swift:55), while a new note's name prefix comes from the caller (NoteStore.swift:125).
- UI tests find controls by their English labels (SheetFlowUITests.swift:1011, :1066) and set no language.

### 1.11 Tests

- **Frameworks.** Package tests: Swift Testing only (406 tests, 1354 `#expect`, 45 `#require`). UI tests: XCTest only
  (33 `test…` methods, 168 `XCTAssertTrue`, 21 `XCTAssertEqual`, 9 `XCTAssertFalse`, 3 `XCTUnwrap`, 1 `XCTFail`), with
  equality also written `XCTAssertTrue(a == b)` (SheetFlowUITests.swift:651) and `XCTAssertEqual(x, true)` (:656).
- **Suites:** 51, all structs; 42 `@Suite`, none named; 9 bare structs (LeafLinkTests.swift:8, TextMergeTests.swift:9,
  ImporterTests.swift:9, :72, :178, FindTests.swift:9, :48, :112, OutlineTests.swift:9).
- **Test names.** No display names (`@Test("…")` 0) and no backticks. Forms: the subject and a verb
  (`saveKeepsCreationDate` NoteStoreTests.swift:196; 115 start with an article: `aDueNoteGoesToTheTrashAndTheRestStay`
  SelfDeleteStoreTests.swift:38), a verb with the subject left out (`splitsFrontmatterFromBody` NoteTextTests.swift:73,
  `reportsWrittenFiles` FolderWatcherTests.swift:10), a bare noun (`commands` LeafLinkTests.swift:11, `blankNotes`
  NoteTextTests.swift:82, `swift` CodeLexerTests.swift:24, `links` EditCommandsTests.swift:142, `tenThousandLines`
  PerformanceTests.swift:25), the passive (`invalidUTF8IsRefused` NoteStoreTests.swift:178), and three spellings of a
  negative case (`notHeadings` BlockTests.swift:18, `noReminderHere` ReminderTests.swift:30, `nothingToDoIsNoLink`
  LeafLinkTests.swift:28). UI tests mix sentences (`testCommandEArchivesTheNoteAndStartsANewOne`
  SheetFlowUITests.swift:806) with lists of nouns (`testNotebooksLabelsFiltersAndHistory` :486).
- **Many inputs:** `@Test(arguments:)` 33 (about 11 with unlabelled parameters, 22 labelled; tuples cast `as [(String,
  String?)]` TagTests.swift:35, :51, EmojiTests.swift:53) vs a loop inside one test (AttachmentsTests.swift:61,
  ImporterTests.swift:52, :61, InlineTests.swift:105, :159, FontTests.swift:34, WritingModeTests.swift:63,
  EditorTests.swift:407, :413, TagTests.swift:315). Random input: seeds as arguments (IncrementalTests.swift:64), a fixed
  seed in a loop (EditorTests.swift:203), an unseeded generator (TextMergeTests.swift:46).
- **Temporary folders.** `TemporaryFolder`, removed in `deinit` (LeafCoreTests/TestSupport.swift:7-20), held by the suite
  (9 suites, e.g. NoteStoreTests.swift:16) or made in each test (NoteSummaryTests.swift:33, AttachmentsTests.swift:11,
  NoteNamingTests.swift:54, CrashRecoveryTests.swift:19, FolderWatcherTests.swift:11); helpers per file that return a
  URL and `defer` its removal (ImporterTests.swift:73, ExportTests.swift:62, ImageTests.swift:13, with copies at :231,
  :261); folders never removed (FontTests.swift:15, ImageTests.swift:246). The root as
  `FileManager.default.temporaryDirectory` (LeafCoreTests/TestSupport.swift:13, ExportTests.swift:63,
  SheetFlowUITests.swift:21) or `URL.temporaryDirectory` (ImageTests.swift:14, FontTests.swift:16), with six prefixes
  (`LeafTests-`, `ImporterTests-`, `LeafImageTests-`, `LeafFontTests-`, `LeafExportTests-`, `LeafUITests-`).
- **Helpers copied between files.** `savedNote(_:)` five times (SelfDeleteStoreTests.swift:19, TrashTests.swift:18,
  ArchiveTests.swift:20, TrashStackTests.swift:19, NotebookTests.swift:18); `name(_:)` twice, `exists(_:)` three times,
  `write(_:to:)` twice, a Moscow `calendar` twice (SelfDeleteTests.swift:10, ReminderPresetTests.swift:11), the same
  random generator twice (`SplitMix` EditorTests.swift:382, `SeededGenerator` MarkdownEngineTests/TestSupport.swift:36),
  a red PNG drawn six times (ImageTests.swift:13, :73, :204, :263, ExportTests.swift:66, SheetFlowUITests.swift:387).
  `settle` means a 50 ms sleep (LeafCoreTests/TestSupport.swift:102) in one module and forced layout
  (EditorPerformanceTests.swift:33) in another. `EmojiTests.makeEditor()` (EmojiTests.swift:126) is the shared editor
  set-up for five other files; EditorTests builds its own window (EditorTests.swift:15, never closed), others use a
  window-less editor (FindTests.swift:113, TagTests.swift:89).
- **Before → after notation.** `‸` and `«…»` through `EditCommandsTests.run` (EditCommandsTests.swift:15), also used by
  TagTests and EmojiTests; a variant rewrites the query as `<query>` (TagTests.swift:14-27, EmojiTests.swift:36-48);
  `nil` as the "after" means "not handled" (EditCommandsTests.swift:87-90). Elsewhere positions are an `NSRange` given
  to the text view (EditorTests.swift:61, :113, :320, FindTests.swift:120, TagTests.swift:349, WritingModeTests.swift:25),
  found with `range(of:)` (TagTests.swift:278) or hard-coded (EditorTests.swift:407). The selection is set three ways:
  `editor.select` (ImageTests.swift:196), `textView.setSelectedRange` (FindTests.swift:117), `load(_:selection:)`
  (TagTests.swift:272).
- **Waiting.** `eventually`, counting 1 ms polls (6, all in AutosaverTests.swift:49-109); `settle()`, a fixed 50 ms
  sleep (AutosaverTests.swift:45, :61, :95); own loops of 100 polls × 20 ms (ImageTests.swift:48, :95, :117, :144,
  :243, :252, :273); `RunLoop.main.run(until: +0.1 s)` (ScrollTests.swift:168, :174, :197); one run-loop pass to close
  an undo group (EmojiTests.swift:118, FindTests.swift:165, :181, EditorTests.swift:306); fixed sleeps off the main
  actor (FolderWatcherTests.swift:16, :26, NoteSummaryTests.swift:47, CrashRecoveryTests.swift:30); a `TestClock`
  (LeafCoreTests/TestSupport.swift:40), an `AsyncStream` (CrashRecoveryTests.swift:26), a held continuation
  (AutosaverTests.swift:19). UI tests: `waitUntil` with a wall-clock deadline (96), `waitForExistence` (54),
  `waitForNonExistence` (5) and `waitUntil { !x.exists }` in its place (SheetFlowUITests.swift:243, :513, :734),
  `Thread.sleep` (:353, :650).
- **`@MainActor`** on the suite in package tests (14 suites, never on one test); on each method in UI tests (37), not on
  three helpers (`waitUntil`, `noteNames`, `notesText`).
- **Unwrapping and failing.** `try #require` 45 vs `try! #require` (NoteSummaryTests.swift:22-23); force unwraps
  (EditorTests.swift:90, NoteStoreTests.swift:299, NoteCipherTests.swift:46, ArchiveTests.swift:13). An unreachable
  branch: `return #expect(Bool(false), …)` (NoteStoreTests.swift:63, LinkPolicyTests.swift:83, TableTests.swift:42) vs
  `Issue.record` (6, e.g. NoteStoreTests.swift:467). `#expect(throws:)` with an error value (10), a type (8) or
  `(any Error).self` (6).
- **Other.** `@testable import` everywhere except LeafLinkTests.swift:5 and LinkPolicyTests.swift:5. Pasteboards for
  tests: named with a UUID and released (EditorTests.swift:154, :174) or fixed names never released
  (ExportTests.swift:108, :121, ImageTests.swift:62, :182, :202). Elapsed time: `clock.measure` (ExportTests.swift:55,
  InlineTests.swift:164) vs `now - start` (NoteSummaryTests.swift:42, ImporterTests.swift:196). UI tests reach the
  gallery through the status menu or the gallery button (SheetFlowUITests.swift:257), and Settings through ⌘, (:97) or
  the status menu (:693).

### 1.12 Other things done more than one way

- **Is it the same file?** The app compares paths five ways: `resolvingSymlinksInPath().path ==`
  (SheetController+Notes.swift:160, SheetController+Gallery.swift:227, SheetController+Stickies.swift:15,
  SheetController+SelfDelete.swift:41), `standardizedFileURL ==` (SheetController+Gallery.swift:28, :51), `url.path ==`
  (SheetController+Links.swift:150), `hasPrefix` (SheetController+Notes.swift:225), the parent folder (`isNote`
  SheetController+Gallery.swift:84). LeafCore four ways: `isSameFile` and `isSameFolder` with one body
  (NoteStore.swift:1012-1019), `fileResourceIdentifier` (NoteNaming.swift:99), `Backups.isInside` (Backups.swift:149),
  `standardizedFileURL` (NoteStore.swift:146). `.path` vs `.path(percentEncoded: false)` (SheetController+Links.swift:21,
  :26).
- **Finding a free name, five ways:** NoteNaming.swift:42, Backups.swift:280, an `O_EXCL` loop (Attachments.swift:42-52),
  Importer.swift:119, `createDirectory` until it succeeds (Importer.swift:37-47).
- **Reading and writing files.** Coordinated reads (NoteStore.swift:963, Backups.swift:253) vs `Data(contentsOf:)`
  (NoteStore.swift:534, :783, :818, Importer.swift:68); coordinated deletes (NoteStore.swift:400, :493, :782) vs
  `removeItem` (Backups.swift:159, :174); listing with `try? contentsOfDirectory ?? []` (8) vs an enumerator
  (Attachments.swift:124, Backups.swift:241, Importer.swift:54); `Darwin.open` (NoteStore.swift:943,
  Attachments.swift:45) vs `open` (Importer.swift:122); bytes to text with `String(validating:)` (10) vs the lossy
  `String(decoding:)` (NoteStore.swift:397, Attachments.swift:142). A picture file read three ways: checked as a
  regular file of a size, then mapped (MarkdownEditor.swift:611-619); size only, then read (Export.swift:97, :104-110);
  read with no check (MarkdownEditor.swift:1573).
- **Dates as text, four ways:** `DateFormatter` (NoteNaming.swift:63, :83, Backups.swift:273), a format style with
  characters replaced (Attachments.swift:72-78), `String(format:)` (NoteTemplate.swift:31, SelfDelete.swift:65,
  Reminders.swift:39); the ISO 8601 parse of `created` twice (NoteStore.swift:25, NoteSummary.swift:100).
- **Logic written twice.** Stripping Markdown markers for a title (NoteNaming.swift:16-21, NoteSummary.swift:116-119,
  Outline.swift:26); walking a table's lines (MarkdownEditor.swift:747-800, EditCommands.swift:491-523); "is this offset
  in code" (EditCommands.swift:641-648 and inline at :243-248); "prefix first, then contains, 8 at most" ranking
  (MarkdownEditor.swift:1348, EmojiShortcodes.swift:37); "hide after opening elsewhere" (SheetController.swift:358,
  SheetController+Links.swift:19, :31, :66); an `NSOpenPanel` with `NSApp.activate()` (SettingsView.swift:605,
  FontChooser.swift:74, ImportView.swift:54); the archive path ternary (SettingsView.swift:196, :467, :597);
  `abbreviatingWithTildeInPath` (SettingsView.swift:403, :571, WelcomeView.swift:172); `HourglassMark`, `LockMark` and
  `PinMark`, three identical structs (GalleryView.swift:1563-1605).
- **Small forms.** Matching text five ways (FindMatches.swift:9 case, diacritic and width insensitive; :21 case only;
  MarkdownEditor.swift:1353 case and diacritic; :1336 `caseInsensitiveCompare`; EmojiShortcodes.swift:32
  `lowercased()`). Testing a span's kind: `if case … { true } else { false }` (9, e.g. MarkdownEditor.swift:656), `==`
  (:660), `switch` (:1489). Keeping a position inside the text: `clamped()` (:475) vs `min(x, storage.length)` (:938,
  :963, :979, :1045, :1245, :1422). "A line and its break" written out 6 times (:643, :955, :1012, :1068, :1091,
  :1105). A bold face through `NSFontManager` (:765, ParagraphStyler.swift:462) vs `face(size:bold:)`
  (ParagraphStyler.swift:72-81). Surrogate pairs combined to an optional (InlineParser.swift:482) vs `?? "?"`
  (Tags.swift:28). Ranges as `NSRange` (Syntax.swift:10) and `Range<Int>` (BlockParser.swift:33) in one module. Results
  as labelled tuples (CodeLexer.swift:233, Attachments.swift:20) vs structs.
- **Settings.** `Preferences.isOn` (on unless set) vs `Preferences.store.bool` (off unless set) side by side
  (SheetController.swift:689, :691); the testing-run test written out (AppDelegate.swift:417) instead of
  `Preferences.isTestingRun`.
- **Callbacks in Editor:** closure properties (MarkdownEditor.swift:21, :29, :33, :45, CompletionPanel.swift:17), a
  selector observer, delegates and a weak back-reference (MarkdownTextView.swift:12). The pasteboard injected
  (MarkdownEditor.swift:68) vs a parameter defaulting to `.general` (Export.swift:117).
- **Shortcut recorders:** `KeyboardShortcuts.Recorder` (WelcomeView.swift:259) vs a wrapped `RecorderCocoa`
  (ShortcutsView.swift:184). Accessibility identifiers `welcomeSkip`, `…Button` and `resetShortcut-\(name)`
  (ShortcutsView.swift:165). A menu item without an icon: a `nil` image (AppDelegate.swift:792) vs `systemImage: ""`
  (SheetController+SelfDelete.swift:18).
- **Dead code:** FindMatches.swift:44, :47 (`let full` / `_ = full`).

## 2. Look

Counted by a regex script over `App/*.swift` and `Sources/Editor/*.swift` (without `EmojiData.swift`), comment lines left out. "Token" means a name from `Look` or `Font.leaf*` (App/GlassControls.swift:8-37, :197-202); everything else is a literal. `Sources/Editor` uses no token at all: `Look` and `Font.leaf*` live in the app target.

### 2.1 Tokens in use

| Token | Uses | | Token | Uses |
|---|---|---|---|---|
| `Look.muted` | 51 | | `Font.leafBody` | 28 |
| `Look.accent` | 12 | | `Font.leafCaption` | 23 |
| `Look.toolbarHeight` | 9 | | `Font.leafHeadline` | 11 |
| `Look.softShade` | 9 | | `Font.leafCallout` | 10 |
| `Look.brand` | 8 | | `Font.leafTitle` | 8 |
| `Look.softLight` | 7 | | `Font.leafLargeTitle` | 1 |
| `Look.faint` | 6 | | | |
| `Look.softFill` | 6 | | | |
| `Look.teal` | 5 | | | |
| `Look.mint` | 4 | | | |
| `Look.softBottom` | 2 | | | |
| `Look.dangerTop`, `dangerBottom`, `dangerShade` | 1 each | | | |

`Look.softTop` is used only inside `Look.softFill`. There is no token for a corner radius, a padding, a spacing, a shadow, an opacity, a duration or a curve.

### 2.2 Corner radii: 37 literals, 9 values, 0 tokens

| Value | Uses | Where (first ones) |
|---|---|---|
| 5 | 1 | CompletionPanel.swift:28 (AppKit) |
| 8 | 7 | FontChooser.swift:259, GalleryView.swift:1221, :1343, GlassControls.swift:1206, :1315, :1408 |
| 10 | 1 | GlassControls.swift:504 |
| 12 | 12 | GalleryView.swift:674, :948, :1126, :1128, GlassControls.swift:967, :1029 |
| 14 | 1 | FindBarView.swift:167 |
| 16 | 9 | BackupsView.swift:180, FontChooser.swift:188, GalleryView.swift:1088, :1090, :1197, SettingsView.swift:545 |
| 17 | 1 | GlassControls.swift:821 |
| 18 | 1 | WelcomeView.swift:252 |
| 20 | 4 | EncryptionViews.swift:188, GalleryView.swift:760, GlassControls.swift:824, SettingsView.swift:305 |

Near-equal groups: {8, 10}, {12, 14}, {16, 17, 18}, {20}.

### 2.3 Spacing and padding

- **Stack `spacing:`** 106 literals, 14 values: 8 ×21, 2 ×15, 6 ×13, 12 ×12, 10 ×11, 1 ×8, 9 ×6, 0 ×6, 4 ×4, 5 ×3, 14 ×2, 7 ×2, 3 ×2, 16 ×1. Near-equal: {1, 2, 3}, {4, 5}, {6, 7}, {8, 9, 10}, {12, 14}, {16}.
- **`.padding`** 130 calls in 51 different forms; the numbers in them take 21 values: 4 ×17, 6 ×14, 8 ×12, 10 ×24, 12 ×9, 14 ×7, 16 ×9, 24 ×8, 3 ×6, 2 ×4, 7 ×3, 22 ×3, 5 ×2, 11 ×2, and once each 0.5, 1, 4.5, 18, 20, 21.5, -3. Commonest forms: `.horizontal, 10` ×15 (BackupsView.swift:209, FontChooser.swift:206, :226, :255, GalleryView.swift:1184), `16` ×7, `.horizontal, 8` ×7, `24` ×6, `.vertical, 6` ×6, `.horizontal, 14` ×5. Near-equal: {10, 11, 12}, {14, 16}, {20, 22, 24}, {4, 4.5, 5}, {6, 7, 8}.
- Computed paddings: GalleryView.swift:326 and :432 (`spacing`), GlassControls.swift:665 (`size * 0.5`), OutlineView.swift:48 (by heading level), ShortcutsView.swift:162 (`shortcut == nil ? 4.5 : 21.5`), TableControls.swift:99 (`Self.shadowRoom`).

### 2.4 Frames: 68 literals, 52 different forms

Repeated: `width: 18, height: 16` ×5 (GalleryView.swift:1210, :1530, GlassControls.swift:1190, :1286, :1291), `minHeight: 30` ×4 (EncryptionViews.swift:43, FontChooser.swift:207, GalleryView.swift:1185, GlassControls.swift:919), `width: 12` ×3, `width: 16, height: 16` ×2, `width: 18` ×2, `minWidth: 60` ×2, `118×118` and `92×92` ×2 each (WelcomeView). Card widths: `maxWidth:` 320 (EncryptionViews.swift:88), 340 ×2 (EncryptionViews.swift:187, GalleryView.swift:759), 360 ×2 (GalleryView.swift:1196, SettingsView.swift:304), 420 (TrashViews.swift:135), 420×560 (FontChooser.swift:187), 440 (WelcomeView.swift:52), 440×520 (BackupsView.swift:178). Trailing label columns: 150 (SettingsView.swift:94, :407), 170 (SettingsView.swift:575). Control heights: 26 (GalleryView.swift:1538), 28 (GlassControls.swift:796), 30 ×4.

### 2.5 Type

- **`Font.system(size:)`** 32 literals in 13 sizes: 9, 10 ×2, 11 ×8, 11.5, 12 ×2, 12.5, 13 ×8, 14 ×2, 15 ×3, 17, 30, 40, 42. Six of them are the `Font.leaf*` definitions themselves (GlassControls.swift:197-202); 26 are uses beside the tokens. Same size as a token but written as a literal: 13 (= `leafCallout`) at GalleryView.swift:1528, GlassControls.swift:498, :908, :994, :1183; 14 (= `leafBody`) at GlassControls.swift:81; 15 (= `leafHeadline` size) at GlassControls.swift:1392, WelcomeView.swift:236. Near-equal: {11, 11.5, 12, 12.5}.
- **No text styles** (`.body`, `.caption`, `.headline`…): 0 uses; every size is fixed in points.
- **Weights** (in `weight:` or `.fontWeight`): semibold ×17, bold ×9, medium ×4, regular ×3, heavy ×1. Font design `.rounded` only in `leafLargeTitle` and `leafTitle`.
- **AppKit**: `NSFont.systemFont(ofSize: 0)` (AppDelegate.swift:872), `ofSize: 0.01` (ParagraphStyler.swift:230, hidden text).

### 2.6 Colour and opacity

- **RGB literals**: 26, all in GlassControls.swift: the `Look` palette (:9-31) and the ten accent choices' gradients (:151-156). None outside it.
- **Named colours** 103: `.black` ×23 (shadows), `.white` ×16, `.red` ×13, `.orange` ×12, `.blue` ×10, `.primary` ×6, `.clear` ×6, `.pink` ×5, `.purple` ×5, `.green` ×3, `.yellow` ×2, `.gray` ×1, `.secondary` ×1 (ShortcutsView.swift:155, the only system text tone beside 51 `Look.muted`). The hues are icon-tile gradients (for example SettingsView.swift:137, :184, GalleryView.swift:975-980, ShortcutsView.swift:66-69), the red of errors and destructive items (EncryptionViews.swift:103, :175, SettingsView.swift:218, FindBarView.swift:91, GalleryView.swift:1436, GlassControls.swift:1290, :1296) and the orange of warnings (FontChooser.swift:172, GalleryView.swift:1600, ShortcutsView.swift:134).
- **`Look.teal`/`Look.mint` written out** 5 times: GalleryView.swift:973, GlassControls.swift:151, SettingsView.swift:212, ShortcutsView.swift:53 (icon tile gradients `[Look.mint, Look.teal]`), TrashViews.swift:51 (a folder icon).
- **`.opacity()`** 59 literals, 24 values: 0.18 ×18 (card shadows ×9, the dimming layer behind a card `Color.black.opacity(0.18)` ×7: BackupsView.swift:151, EncryptionViews.swift:131, FontChooser.swift:147, GalleryView.swift:723, :1155, SettingsView.swift:284, TrashViews.swift:80; white circles ×2), 0.2 ×9 (card shadows), 0.12 ×4, 0.5 ×3, 0.35 ×3, 0.1 ×2, 0.75 ×2, 0.25 ×2, and once each 0.06, 0.07, 0.08, 0.14, 0.15, 0.22, 0.28, 0.45, 0.55, 0.68, 0.8, 0.85, 0.88, 0.9, 0.92, 0. Near-equal: {0.06, 0.07, 0.08}, {0.1, 0.12, 0.14, 0.15}, {0.18, 0.2, 0.22, 0.25, 0.28}, {0.85, 0.88, 0.9, 0.92}.
- **AppKit (Editor)**: system colours only (`tertiaryLabelColor` ×9, `secondaryLabelColor` ×6, `quaternarySystemFill` ×4, `clear` ×4, `systemTeal` ×2, and `labelColor`, `linkColor`, `systemYellow`, `systemRed`, `systemOrange`, `controlAccentColor`, `separatorColor` once each, ParagraphStyler.swift:280-432), with `withAlphaComponent` 0.5 ×2, 0.12 ×2, 0.1 ×2, 0.35 ×1. The editor's tint is `systemTeal` (ParagraphStyler.swift:322-323) and `controlAccentColor` (:388); the sheet's is `Look.accent`.

### 2.7 Shadows: 40, 22 forms

- Card shadows `color: .black.opacity(0.2 …` ×9 (BackupsView.swift:181, EncryptionViews.swift:189, FontChooser.swift:189, GalleryView.swift:761, :1198) and `.black.opacity(0.18 …` ×9 (FindBarView.swift:168, GalleryView.swift:675, :949, GlassControls.swift:968, :1030, OutlineView.swift); `.black.opacity(0.25)` ×2 (WelcomeView.swift:93, :177), `0.15` (ImportView.swift:320), `0.12` (GlassControls.swift:214).
- Soft UI shadows use `Look.softShade`/`Look.softLight` with seven different radius/offset pairs: (3, 1.5, 2), (5, 1.5, 3), (2, 0.5, 1.5), (2.5, 1, 1.5), (3, 0, 1.5), hover (5/3, 1.5, 3/2) and inner (2, 1, 1.5), (3, 1.5, 2), (1.5, -1, -1), (2, -1, -1) — GlassControls.swift:224-236, :308-313, :473, :1349-1350, GalleryView.swift:1345, TrashViews.swift:169.

### 2.8 Materials and glass

`NSVisualEffectView` ×3 with three materials: `.hudWindow` (SheetController.swift:219), `.popover` (StickyNoteWindow.swift:98), `.menu` (CompletionPanel.swift:102). SwiftUI: `.ultraThinMaterial` once (GlassControls.swift:212, the macOS 15 fallback of `glassSurface`).

### 2.9 Strokes

`lineWidth:` 16 literals, 6 values: 2.5 ×5 (selection rings: GalleryView.swift:1090, :1128, GlassControls.swift:824, TrashViews.swift:38, :64), 0.5 ×5 (hairlines), 1.5 ×2, 1 ×2, 2 ×1, 10 ×1.

### 2.10 Motion

- **Curves**: `easeOut` ×14, `spring` ×6 (three forms: `spring(response:dampingFraction:)` GlassControls.swift:393; `spring(duration:)` :466, WelcomeView.swift:60; `spring(duration:bounce: 0.15)` GalleryView.swift:650, :668, :1496), `easeInOut` ×5, `snappy` ×4, `easeIn` ×2, and AppKit `CAMediaTimingFunction` easeOut/easeIn (SheetController.swift:620-636).
- **Durations** (s): 0.08, 0.1 ×2, 0.12, 0.13, 0.14 ×2, 0.15 ×4, 0.18 ×2, 0.2 ×2, 0.22 ×2, 0.25 ×2, 0.26, 0.3 ×4, 0.35, 0.4 ×2, 0.45, 0.5, 0.8 — 18 values for 33 animations. Near-equal: {0.12, 0.13, 0.14, 0.15}, {0.18, 0.2, 0.22}, {0.25, 0.26}, {0.3, 0.35}, {0.4, 0.45, 0.5}.
- **Named animations**: only `GalleryView.unfold` (`snappy(duration: 0.22)`, GalleryView.swift:1274), used 3 times. Everything else is written at the call.
- **Transitions** 14, 10 forms: `AnyTransition.menu` ×3, `filtered` ×2, `Self.unfolding` ×2, `.ink` (InkSymbol), and inline `.opacity.combined(with: .scale(scale: 0.95))` (SettingsView.swift:378), `.asymmetric(insertion: .opacity.combined(with: .offset(y: 12)) …)` (WelcomeView.swift:51), `.opacity.animation(.easeOut(duration: 0.12))` (GalleryView.swift:1313).
- **Other motion literals**: `.blur(radius:)` 2.5 (InkSymbol), 6, 70 (WelcomeView backdrop); `.offset` 12 forms; `scaleEffect` once, from `PressInStyle.pressDepth`/`hoverGrowth`.

### 2.11 Components that draw the same thing in different ways

`App/GlassControls.swift` has the soft controls (`SoftButtonStyle`, `GlassIconButton`, `GlassTextButton`,
`GlassSegments`, `GlassSlider`, `SoftToggle`), the menus (`ChoiceMenu`, `ChoiceRow`, `ChoiceDropdown`, `ActionMenu`,
`dropdownMenus()`), `IconTile`, `KeyCombo`, `InfoMark`, `InkSymbol` and `glassSurface(in:)`. It has no card, no
single-line text field and no setting row: `SettingRow` is a private `Layout` in SettingsView.swift:649.

- **Menu rows.** `ChoiceRow` (GlassControls.swift:1167) and `ActionMenu`'s row (:1280) share one layout (spacing 10, icon
  13 semibold in 18×16, `leafBody`, padding 10/7, unraised `SoftButtonStyle` at radius 8) but place the check
  differently: always laid out at opacity 0 (:1199) or added only when checked (:1305). Built by hand instead: the
  notebook picker's rows (GalleryView.swift:1204: the icon in `leafBody`, the check only on the current one), the
  outline's rows (OutlineView.swift:42, vertical padding 6), the rename field's row (GalleryView.swift:1526, spacing 6),
  the font rows (FontChooser.swift:235, the check leading, padding 10/6), backup rows (BackupsView.swift:197, 10/6).
- **Menu containers.** `ChoiceMenu` (GlassControls.swift:1121) and `ActionMenu` (:1214) share one container (VStack 2,
  padding 6, min width 210). `ChoiceMenu`'s small header is copied in OutlineView.swift:25-30; the table menu's header
  has its own padding, 16 and 12 (TableControls.swift:167-175).
- **Menu chrome.** `glassSurface(in: RoundedRectangle(cornerRadius: 12))`, most of them with
  `shadow(color: .black.opacity(0.18), radius: 12, y: 4)`, written out 8 times: GlassControls.swift:967, :1029,
  GalleryView.swift:674, :948, :1126, OutlineView.swift:72, TableControls.swift:97, SheetController+NoteTools.swift:93
  (in an AppKit file). The find bar uses radius 14 (FindBarView.swift:167).
- **Placing a menu, six ways.** `dropdownMenus()`: centred under the button, 6 below (GlassControls.swift:1103-1116).
  The gallery's overlays: left edge kept 8 from the side, 6 below, their own hit test (GalleryView.swift:476-497,
  :640-686, :945-966). The table menu: an AppKit subview, right-aligned, 4 below, margins 4, no transition
  (TableControls.swift:88-144). Over the note: the More menu with 16 of room for its shadow, 4 from the edges and 4
  under the toolbar (SheetController+NoteTools.swift:86-107); the outline 8 from the right, 4 under the toolbar
  (:21-26); the find bar by Auto Layout, 8 and `Look.toolbarHeight + 4` (:227-230).
- **A dropdown button built twice.** The gallery's place button rebuilds the button, label and style itself, 222 wide
  (GalleryView.swift:559-580), beside `ChoiceDropdown` (GlassControls.swift:926, 200 by default).
- **Round icon buttons outside `GlassIconButton`.** The filter button (GalleryView.swift:598-622, a tinted icon, no
  bounce, no selected state), a notebook's delete (:1431-1444, red, 11 semibold, 24), the notebook icon grid
  (:1459-1477, 12 medium, 26), the regex button (FindBarView.swift:98-114, text in a 26×22 capsule), `InfoMark`
  (GlassControls.swift:989-999, plain style: no hover, no press), a shortcut's reset (ShortcutsView.swift:149, plain
  style, 16×16, `.secondary`). Icon button sizes in use: 22 (StickyNoteWindow.swift:259), 24 (FontChooser.swift:262), 26
  (SettingsView.swift:409, BackupsView.swift:159, :203), 30 (the default). `GlassIconButton` sizes its symbol as 0.45 of
  the button (GlassControls.swift:415); the others use fixed points.
- **Text buttons.** "Skip" (WelcomeView.swift:35: a capsule, unraised, `leafCallout` semibold, padding 10/4, white at
  0.9) vs `GlassTextButton` (`leafBody`, padding 14/6, raised).
- **Swatches.** `ColorLabelRow` (GlassControls.swift:67: spacing 5, 14 points, unraised, a ring of primary at 0.55,
  1.5 wide) vs `GradientSwatches` (:162: spacing 8, 20 points, raised, a white heavy check and a gradient ring 2 wide).
- **Cards over a screen: seven, in two families, no shared component.**

  | Card | Padding | Radius | Shadow (opacity/radius/y) | Width | Title | Close | Buttons |
  |---|---|---|---|---|---|---|---|
  | Confirmation, GalleryView.swift:722-763 | 22 | 20 | 0.2/20/8 | ≤340 | `IconTile` 40, `leafTitle`, centred | none | centred |
  | Archive question, SettingsView.swift:283 | 22 | 20 | 0.2/20/8 | ≤360 | `IconTile` 40, `leafTitle`, centred | none | centred, Cancel is `.cancelAction` |
  | Encrypt card, EncryptionViews.swift:141 | 22 | 20 | 0.2/20/8 | ≤340 | `IconTile` 40, `leafTitle`, centred | none | centred, `.cancelAction` |
  | Notebook picker, GalleryView.swift:1154-1200 | 16 | 16 | 0.2/16/6 | ≤360 | `IconTile` 24, `leafHeadline`, leading | × 26 | — |
  | Stack, TrashViews.swift:79-139 | 16 | 16 | 0.2/16/6 | ≤420 | the same | × 26 | — |
  | Fonts, FontChooser.swift:150 | 16 | 16 | 0.2/16/6 | 420×560 | the same | × 26 | — |
  | Backups, BackupsView.swift:154 | 16 | 16 | 0.2/16/6 | 440×520 | the same | × 26 | trailing, no `.cancelAction` (:223) |

  The import confirmation is trailing without `.cancelAction` (ImportView.swift:293). The dimming layer
  `Color.black.opacity(0.18)` is written 7 times (section 2.6); the picker's and the stack's header rows are copies
  (GalleryView.swift:1159-1164, TrashViews.swift:84-89). `.isModal` goes on the whole overlay, dimming included
  (SettingsView.swift:246-249), or on the card alone (EncryptionViews.swift:190).
- **Cards on a screen.** Settings' `card()` (SettingsView.swift:532: spacing 14, radius 16, tile and title), the
  shortcuts' `card` (ShortcutsView.swift:74: spacing 10, radius 16, adds a detail line), Welcome's `glassCard`
  (WelcomeView.swift:246: spacing 12, radius 18, no header, `labelColor` text), `PaperCard` (TrashViews.swift:163).
- **Raised soft surfaces built by hand, each with its own shadows:** `softSurface` (GlassControls.swift:221, one user at
  :799), `SoftButtonStyle` raised (:311-314), `PaperCard` (TrashViews.swift:163, no light shadow, a primary stroke at
  0.08), the new notebook's flying tile (GalleryView.swift:1343-1345), the toggle's knob (GlassControls.swift:472), the
  slider's knob (:1347-1350).
- **Pressed in, three techniques:** `softInset` with an inner shadow of radius 2 (GlassControls.swift:233),
  `SoftButtonStyle` held down with radius 3 (:306), `PressInStyle`'s blurred rim (:384-388).
- **Hover:** a primary fill at 0.06, 0.12 pressed (GlassControls.swift:317-319) vs 0.07 in `GlassSegments` (:801);
  `PressInStyle` grows (:391) while `SoftButtonStyle` brightens by 0.012 (:322).
- **Text fields: six looks.** The gallery's search (GalleryView.swift:1660-1683: inset, 30 high, padding 10 and 4), the
  new notebook's name (:1181-1186: padding 10, 30 high), the rename field (:1531-1539: padding 8, 26 high, min width
  100), the find bar's fields, bare on the glass (FindBarView.swift:88-97, :148-156), the font search (inline modifiers,
  padding 10, FontChooser.swift:206-208), `fieldSurface()` (padding 12, EncryptionViews.swift:39-42).
- **The chosen one, six marks:** an 11-point bold check (GlassControls.swift:1196, :1306, GalleryView.swift:1214), a
  round check (GlassControls.swift:1388), a ring (:95, :182), pressed in (GalleryView.swift:1472), a raised capsule with
  brand text (GlassControls.swift:790-799), an accent icon alone (GalleryView.swift:1335).
- **Separators, six forms:** `Divider` with padding 8 and 3 (GlassControls.swift:1253, GalleryView.swift:1295), with 4
  (OutlineView.swift:62), with 8 only (TrashViews.swift:97), bare (GalleryView.swift:1179), and a 1-point rectangle of
  primary at 0.1 (GlassControls.swift:261).
- **Screen headers:** `SheetToolbar` with a back button (SettingsView.swift:65, ShortcutsView.swift:32) vs Welcome's own
  row at `Look.toolbarHeight` (WelcomeView.swift:32-46) vs the sticky note's 34-point strip with a `leafCaption` title
  (StickyNoteWindow.swift:102).
- **Rows built without a component:** Welcome's look rows (WelcomeView.swift:124-151), the main shortcut's row
  (ShortcutsView.swift:116), templates (SettingsView.swift:337-349). Key rows put the text first (ShortcutsView.swift:89)
  or the keys first, in a grid (WelcomeView.swift:159).
- **Messages, five looks:** a capsule filled with the brand or orange (ImportView.swift:319), a muted caption
  (SettingsView.swift:444), an orange caption (FontChooser.swift:172), a red caption (SettingsView.swift:218), a red
  callout (EncryptionViews.swift:103, :175).
- **Shortcut recorders:** 160 wide with `InfoMark` and a reset (ShortcutsView.swift:199) vs the stock recorder with
  neither (WelcomeView.swift:259).
- **Small differences:** the transparency slider 150 wide in Settings (SettingsView.swift:94), unframed in Welcome
  (WelcomeView.swift:150); the font segments 5 in Settings (:481), 3 in Welcome (:143). The outline drawn round a
  selected tile written 4 times (GalleryView.swift:1090, :1128, TrashViews.swift:38, :64). A stack's row draws a plain
  teal folder (TrashViews.swift:51) while its tile draws an `IconTile` in cyan and blue (:16). Icon tile colours as
  literals: the folder `[.cyan, .blue]` 4 times (GalleryView.swift:975, :1160, TrashViews.swift:16, :85), the trash
  `[.red, .pink]` twice (GalleryView.swift:730, :980); `Look.teal` (SettingsView.swift:212, ShortcutsView.swift:53) beside
  SwiftUI's `.teal` (SettingsView.swift:137, :387, BackupsView.swift:156).
- **Token exists, literal used:** `Look.danger…` exists, `.red` is used for destructive items (GlassControls.swift:1290,
  :1296, GalleryView.swift:1436, FindBarView.swift:91); a menu icon is "13 semibold" four times with no token
  (GlassControls.swift:908, :1183, :1289, GalleryView.swift:1528); font sizes equal to a token in section 2.5.
- **Menu bar icons.** Every item uses an SF Symbol except Settings, a nut drawn by hand (AppDelegate.swift:830-848). The
  status menu puts each icon into the title (13 points in a 20×16 box, AppDelegate.swift:857-872).

### 2.12 The editor's drawing (AppKit, `Sources/Editor`)

- **Literals.** In `DecoratedLayoutFragment`: the copy label 11 medium, 10 from the right (:27, :34); the room under a
  sideways block and its bar 8, 8, 3, 3, a resize hit square of 18 (:60-67); the quote bar at x + 2, 3 wide (:104); a
  rule inset 4, 1 high (:110); the picture clip −2/+4 (:129); a bullet 5×5 (:169); the checkbox at `min(14, h)`, radius
  3, inset 0.75, a white check 1.8 wide or an outline 1.2 wide (:173-194); a table at radius 6, inset 0.5, clip −1/+2,
  1-point lines (:212-248); a scroll bar at least 24 long, radius 1.5 (:262-267); the resize knob 10×10, stroke 2,
  outline 1.5 (:275-281). In `ParagraphStyler`: base size 15, line spacing 0.25, quote indent 16 (:53-57); heading
  scale 1.6, 1.4, 1.25, 1.1, 1.0, 0.95 (:66); table cell padding × 0.35, inset × 0.7, margin 10, header + 4 (:95-112).
  In `MarkdownEditor`: insets 16×28 (:85), focus dimming 0.3 (:89), find highlights orange at 0.55 and yellow at 0.3
  (:1150-1152), picture height at most 520 (:590), hit slop −3 and −6/−4 (:1275, :1467). In `CompletionPanel`: rows 24
  high, font 13, insets 8, radius 5 (:28-44); the panel 260 wide, its mask radius 8, insets 4, 4 from its anchor (:92,
  :105, :110, :153).
- **One value written two ways.** The code font is `(fontSize * 0.92).rounded()` in blocks (ParagraphStyler.swift:63)
  and `pointSize * 0.92`, not rounded, inline (:314). The room under a sideways-scrolling block is `tableMargin` 10 for
  tables (:99) and `barRoom` 8 for pictures (DecoratedLayoutFragment.swift:62). The completion panel writes its 2 × 4
  insets as 8 (CompletionPanel.swift:147, :152).
- **Rounded corners through three APIs** (`CGPath(roundedRect:)` DecoratedLayoutFragment.swift:176, :220, :267; a layer's
  `cornerRadius` CompletionPanel.swift:28; an `NSBezierPath` mask :127) at radii 1.5, 3, 5, 6 and 8. Half-point insets:
  0.5 for a 1-point stroke, 0.75 for 1.2 and for 1.5.
- **Colours.** System colours, resolved for the appearance in some places (`performAsCurrentDrawingAppearance`
  ParagraphStyler.swift:386, :430, CompletionPanel.swift:70) and fixed grey or white `CGColor`s in others
  (DecoratedLayoutFragment.swift:182, :266, :278). The editor's tint is `systemTeal` (ParagraphStyler.swift:322-323)
  and `controlAccentColor` (:388); the sheet's is `Look.accent`. 1-point lines: the table grid in
  `tertiaryLabelColor` (:431), a rule in `separatorColor` (:391).
- **Dimming (focus mode):** text by its colour's alpha (MarkdownEditor.swift:1136-1142), decorations by
  `context.setAlpha` (DecoratedLayoutFragment.swift:95, :123, :227, :236). A picture's bar is dimmed (:141), a table's is
  not (:250-253).
- **Backgrounds, four ways:** a code block and the active table row fill the width (DecoratedLayoutFragment.swift:96-98,
  `quaternarySystemFill` ParagraphStyler.swift:390, :393); a table header fills a radius-6 path clipped to the row
  (DecoratedLayoutFragment.swift:225-232); inline code is a `.backgroundColor` run (ParagraphStyler.swift:316); a callout
  at 0.1 of its colour (:398). The reminder's comment says "a pill like a tag's" (:362); both are flat background runs.
- **Bars:** a quote bar (square, 3 wide, `tertiaryLabelColor` ParagraphStyler.swift:403), a callout bar (the same in the
  callout's colour, one bar at any depth, :399-400), a scroll bar (rounded, 3 high, fixed grey).
- **Frames and sideways scrolling:** a table has a rounded outline and 1-point lines; a picture has none until hovered,
  then a square 1.5 accent stroke (DecoratedLayoutFragment.swift:276). Pictures move by the frame's x (:86) and clip
  −2/+4 (:129); tables move by `translateBy` (:224) and clip −1/+2 (:223).
- **Buttons on the text:** the copy label is text only, drawn and hit-tested in one frame (DecoratedLayoutFragment.swift:30,
  MarkdownEditor.swift:1463); the checkbox is drawn 14 square but hit-tested on the marker's text ±3
  (MarkdownEditor.swift:1271-1276); the resize knob is drawn as a 10-point circle but hit-tested on an 18-point square
  (:1055-1056); the table button is an `NSView` the app supplies (:861-899).

### 2.13 Literals a regular expression misses

- Welcome's backdrop: a 3×3 `MeshGradient` (WelcomeView.swift:284), hue arrays (:305-306), saturation and brightness
  0.85/0.9, 0.78/0.82, 0.72/0.8 (:287, :310), blobs blurred by 70 and moved by 150 and 110 with `.plusLighter`
  (:289-299), wave lines of white at 0.14 and 0.1 (:296-297). The page: hero circles 118 and 92 (:91-94, :175-178),
  symbols 42 semibold and 40 bold, a subtitle `.system(size: 15, weight: .medium)` (:236), step dots 20/7 at 0.95/0.4
  (:205-206).
- Elsewhere: rotations of 180° (GlassControls.swift:916) and ±4°/−3° (TrashViews.swift:34-35); a 0.85 scale transition
  (GalleryView.swift:812); brightness 0.012 and −0.03 (GlassControls.swift:322, :392); a bounce effect (:417) and
  `.contentTransition(.interpolate)` (:911); a white rim gradient (:342-344); `mix(with: .black, by: 0.55)` (:145); white
  at 0.28, 0.22, 0.5 (:213, :336, :343); `textBackgroundColor` at 0.5 and 0.92 (:259, :669); `labelColor` at 0.85
  (:664); the focus ring in the accent at 0.75, 2.5 wide, radius 20 (:824); `contentShape(Rectangle())` under buttons
  drawn at radius 8 (:1204, :1313, :1406, GalleryView.swift:1219, OutlineView.swift:52); `NSFontManager` weight 5 at
  size 14 (FontChooser.swift:112).
- The sheet's panel: 520×440 at first (SheetController.swift:191), at least 200 high (:202), slide in 0.22 s ease out
  and out 0.18 s ease in (:620, :635), 8 from the screen's edge (AppDelegate.swift:139). The sticky note's strip is 34
  high (StickyNoteWindow.swift:102), the export panel's accessory inset 8 and 16 (SheetController+Export.swift:90).

## 3. Written rules

Rules from CLAUDE.md, `docs/ARCHITECTURE.md` and the ADRs that the code does not keep. Each one was checked in the code;
"borderline" marks a case the rule's words leave open.

### 3.1 Storage rules (data safety)

The first three rows were fixed on 2026-10-28 (003431a, 5b798f9, ce663bf); the line numbers are those of `b63dfe8`.

| Where | Rule | What the code does |
|---|---|---|
| NoteStore.swift:771-777 | "Never drop a journal entry, it can hold text newer than the file." | `deleteIfBlank` removes the note's journal entry in a `defer` on every exit after the in-memory blank check: also when the file on disk is kept because it is not blank (:783-785) and when the delete throws (:793). |
| NoteStore.swift:857-860 | The same. | A recovery that fails parks its entry under an `-unrecovered-` name with `try? moveItem`. If that move fails, the entry stays at `<id>.json`, and the next `writeJournal` for the note overwrites it (:898-900). |
| NoteStore.swift:171-173, :505-523 | "`NoteStore.save` refuses plain text for a note sealed on disk." | The guard reads `encrypted`, the state last read or written. `reloadIfChanged` records a newly sealed disk version only in `pendingDisk` (:521); until `acceptDiskVersion` (:804-808) runs, a plain save passes the guard, `merge` returns nil for one sealed and one plain side (:235-236), the sealed file goes to a conflict copy and the plain text replaces it. Nothing is lost; the file ends plain. The sticky window saves on this path when typed text waits (StickyNoteWindow.swift:223-225). |
| Importer.swift:111-112 | Borderline: a save goes journal → coordinated write. | New note files are written with `safeWrite`, without coordination or a journal, after an `O_EXCL` claim; an import makes new files and does not save an existing note. |
| Backups.swift:206-220 | Borderline: the same. | A restore writes notes without a journal, in three separate coordinations (read :208, to the trash :213, write :220); the differing file goes to the trash first. |
| Backups.swift:86, :137 | Borderline: "Moves go through `coordinatedMove`." | Plain `moveItem` on backup folders, which hold copies, not the notes. |

### 3.2 App

| Where | Rule | What the code does |
|---|---|---|
| SheetController+Export.swift:55-60; SheetController+Links.swift:22-27, :41-52, :54-67 | Alerts from `SheetController` go through `presentAlert`. | `NSAlert` with `beginSheetModal(for: panel)` directly. `follow` is also called from sticky windows (SheetController+Stickies.swift:73), so those alerts go to the sheet's panel, which may be hidden. |
| AppDelegate.swift:454-469 | Never run a modal alert inside a main-actor task. | The quit alert's `runModal()` runs inside `Task {}`. Borderline: `exportNote` runs an `NSSavePanel` modally (SheetController+Export.swift:31) from `DispatchQueue.main.async` (SheetController+NoteTools.swift:161). |
| SheetController.swift:763 | Never step aside with `NSApp.hide`. | `NSApp.hide(nil)` when no other app is known and no main window is visible (:759-764). Borderline: the guard keeps the notes' windows from hiding. |
| SheetController+Gallery.swift:59, :109, :134 | After an `await`, check the note or store is still the one the call started with before assigning `self.note`. | Fixed on 2026-10-28 (3480303). `if self.store === store, let open = note { note = await store.current(open) }`: checked before the `await`, not after it. |
| SheetController+Notes.swift:17-40 | Nothing awaited between `settleEdits()` and `display`; note switches go through `switchTo` or call `settleEdits()` right before `display`. | Fixed on 2026-10-28 (839313c): editing stops before the first await. `start` awaits `flush` and the windows' flushes while the editor is editable (:17-20), turns editing off (:22), and calls `display(last)` (:40) without `settleEdits()`. |
| SheetController+Stickies.swift:35-38; SheetController+Notes.swift:226, :230 | A path that opens a note into the sheet or a window calls `holdOpening` before its first `await`. | `lastNote` fixed on 2026-10-28 (553bed8); the window path is safe, its note stays `note` until it moves. `openCurrentNoteInWindow` awaits `flush` and `store.current` before `holdOpening`; `lastNote`, called from `start`, opens a note with `store.open` and never holds it. |
| NotesPassword.swift:78 | Log error descriptions as `.private`; only fixed text is `.public`. | The Touch ID error's code is `.public`. Borderline: SheetController+Alerts.swift:22 logs the alert's title, a localized literal, as `.public`. |
| SheetController+Links.swift:30 | Show in Finder goes through `SheetController.showInFinder`. | ⌘-click on a `file:` link calls `NSWorkspace.shared.activateFileViewerSelecting` itself. (BackupsView.swift:34 does too, but SheetController.swift:305 replaces it with `showInFinder`.) |
| AppDelegate.swift:757, :761-762, :785 | Every command also has a place in the sheet (Settings excepted). | Maximize the Sheet, Back and Forward are in the main menu only; Today's Note is in the main menu and the status menu, not in the sheet. |
| GalleryView.swift:370, :1684; FindBarView.swift:139, :171; WelcomeView.swift:64 | A view that takes the keyboard as it appears asks on the next pass. | `.onAppear { focused = true }` and `focus = …` in the same pass; FindBarView.swift:139 sets the focus in the pass that inserts the field (:145). |
| GlassControls.swift:899 | Borderline: in `ViewThatFits`, every face but the last is `fixedSize`; nothing reports a width larger than it is offered. | The last face, the icon alone, is `fixedSize` too. The comment above it (:894-895) says this is on purpose. |
| GlassControls.swift:902, :916 | Icons never move or change size in an animation. | The dropdown's chevron turns 180° with an animation. |
| GlassControls.swift:993, :1388-1391; ShortcutsView.swift:133; ImportView.swift:312 | An icon that changes into another is an `InkSymbol`. | A plain `Image` swaps `x` and `x.fill` (`InfoMark`), the round check's three symbols, the rule mark's warning and info symbols, the import message's symbol. |
| TrashViews.swift:51 | Never hard-code `Look.teal` in a control. | A stack's row, which can be pressed, draws its folder in `Look.teal`. (The other four uses are icon tiles.) |
| WelcomeView.swift:124-151; ShortcutsView.swift:116-124; SettingsView.swift:337-349 | A setting's row is a `SettingRow`. | `HStack`s with a `Spacer` (Welcome's theme, font and transparency; the main shortcut's row, also shown in Settings :501) and `VStack`s (templates), which never stack in a narrow sheet. `SettingRow` is private to SettingsView.swift (:649). |
| WelcomeView.swift:259 | A rule's words sit in a mark beside the recorder. | The stock recorder has no mark, so a rule's warning never shows there. |
| GlassControls.swift:425 (and every `isActive` user: GalleryView.swift:538, :1368, FindBarView.swift:57, :61, :67, :134, TableControls.swift:152); FontChooser.swift:260; GlassControls.swift:1409 | VoiceOver: a button's state is its value; a toggle-like row has On or Off as its value. | The state is the `.isSelected` trait only; `RoundCheck` gives no On/Off and no "some" for a partly chosen folder (ImportView.swift:263, :275). |
| SettingsView.swift:361, :423, :577; GalleryView.swift:1369; GlassControls.swift:1005 | VoiceOver: a button's name says what a press does. | Four buttons named "Choose…"; "Restore or Empty the Trash" only unfolds two buttons; `InfoMark` is named by its bubble's text. |
| GalleryView.swift:1213-1215; GlassControls.swift:1390 | VoiceOver: what is shown only by a mark goes into the value. | The notebook picker's current notebook is only a check; the round check's partial state is only a dash. |
| WelcomeView.swift:90-95; GalleryView.swift:1210, :1214, :1527; GlassControls.swift:1388, :1394 | Decorative pictures are `accessibilityHidden`. | Not hidden (the same Welcome art at :180 is). The label dot is labelled for VoiceOver (GalleryView.swift:1142). |
| SheetController+Encryption.swift:157; SheetController+Links.swift:72; SheetController.swift:362 | A member of a `SheetController` part is internal only when another part uses it. | Internal, used only in its own file. |
| StickyNoteWindow.swift:227 | Encrypted notes never open in their own windows. | A reloaded note closes the window when `isLocked`; the opener refuses `isEncrypted` (SheetController+Stickies.swift:32, :62), which is wider (`lock != nil || isLocked`, NoteStore.swift:17). |
| SettingsView.swift:606; FontChooser.swift:74; ImportView.swift:54 | Borderline: everything stays inside the sheet, no separate windows. | `NSOpenPanel` runs modally (a system panel). |

### 3.3 Editor

| Where | Rule | What the code does |
|---|---|---|
| EditCommands.swift:185; MarkdownEditor.swift:599-600 | A link's scheme is read by `LinkScheme.of` alone. | `URL(string:)?.scheme != nil` to decide whether a selection is a link; `url.scheme == "file"` and `contains("://")` in `pictureURL`. |
| MarkdownEditor.swift:287, :564-575 | Per-note caches are reset in `load()`. | Pictures are filtered, not reset; `imagesBeingLoaded` is kept; a picture load started for the previous note writes `images` or `failedImages` after `load()` (it checks only `guard let self`). |
| MarkdownEditor.swift:331, :1449-1452 | What a fragment draws from `Decorations` changes only through `invalidateDisplay`. | Fixed on 2026-10-28 (7890087). An edit sets `copiedFence = nil` without redrawing the fence line; the 1.5 s timer then finds `copiedFence != fence` and skips its redraw, so "Copied" can stay on screen until the line is drawn again (read, not run). |
| MarkdownEditor.swift:1026-1040, :1456-1468 | On-screen geometry comes from `containerRect(of:)`, which lays out the viewport first. | Picture frames and the copy button's hit test read `layoutFragmentFrame` directly. |
| MarkdownEditor.swift:195-225, :370-402, :691-695, :1472-1482; MarkdownTextView.swift:56-65 | New editing commands go into `EditCommands` as pure functions. | Replace (find and replace), removing an emptied table row (2026-10-07), the text of a pasted picture (2026-09-21), ticking a task (2026-09-17) and ⌘⌫ to the line's start (2026-09-18) edit the text outside `EditCommands`, all added after it existed. |
| MarkdownEditor.swift:202, :220, :263, :291, :1230 | Borderline: never write styling into `NSTextStorage`. | The base font, `labelColor` and paragraph style are written into the storage; no span styling is. |
| MarkdownEditor.swift:466-468 (and `scrollRangeToVisible`/`scrollToVisible` at :254, :298, :307, :315, :320, :459, :1235) | Borderline: scrolling is Leaf's own, through `DirectScrolling`. | Centring the caret line moves the clip view itself, repeating DirectScrolling.swift:110-112 and borrowing only `DirectScrolling.travel`. The rule is written about scroll-wheel events. |

### 3.4 LeafCore and MarkdownEngine, other

| Where | Rule | What the code does |
|---|---|---|
| InlineParser.swift:88-90, :315-327 | Inline parsing stays linear: nothing scans to the line's end once per marker. | Every unmatched backtick run scans to the line's end for its closing run. Unmatched runs have different lengths, so the cost is bounded by about n·√n, not n. |
| NoteCipher.swift:4-5; NoteStore.swift:4; FolderWatcher.swift:4 | Borderline: LeafCore is "Foundation only". | No AppKit or SwiftUI; CryptoKit, CommonCrypto and CoreServices are imported. |

### 3.5 Tests

| Where | Rule | What the code does |
|---|---|---|
| ScrollTests.swift:168, :174, :197; LeafCoreTests/TestSupport.swift:102-104 (used at AutosaverTests.swift:45, :61, :95) | A package test never waits on the clock for main-actor work; `eventually` counts polls. | `RunLoop.main.run(until: +0.1 s)` waits for layout; `settle()` sleeps 50 ms for main-actor tasks. Borderline: ImageTests.swift:48, :95, :117, :144, :243, :252, :273 count polls in loops of their own instead of `eventually`. |
| EditorTests.swift:59-69, :281-286, :303-329; TagTests.swift:344-367 | Borderline: editing commands get before → after tests with `‸` and `«…»`. | These state positions as `NSRange`s. They drive the text view rather than `EditCommands`. |
| SheetFlowUITests.swift:44 on | Borderline: switch to the ABC layout before UI tests type. | No code switches the layout; CLAUDE.md leaves it to whoever runs the tests. |
| SheetFlowUITests.swift:168 | Borderline: never press shortcuts other apps may own. | Presses ⇧⌘O (Leaf's outline), the only ⇧⌘ combination in the file. |

### 3.6 Documented exceptions and kept rules

- Documented exceptions, not breaks: EmojiData.swift:1 reads `PolyForm-Noncommercial-1.0.0 AND MIT` (gemoji's data,
  THIRD_PARTY_NOTICES.md:34, ARCHITECTURE.md:367; `check-headers.sh` passes); Package.swift starts with
  `// swift-tools-version`, which SwiftPM requires first; `lastNote` compares paths by `hasPrefix` with a trailing `/`
  (SheetController+Notes.swift:225), which CLAUDE.md calls safe; `slideIn` reads `panel.isVisible` (SheetController.swift:615)
  to tell a panel off screen from one sliding out.
- Checked and kept: the SPDX header in every file; "open source" is never claimed; no AppKit in LeafCore or
  MarkdownEngine; `existingData` before every overwrite; `summaries` is `@concurrent nonisolated`; only
  `ExternalProgram` starts a `Process`; `NoteStore.ownKeys` covers every key LeafCore writes; frontmatter only through
  `holdsKeyValuePairs`; `Attachments.reserve` checks extensions; no `NSTextView.layoutManager`, no `NSTextAttachment`, no
  `NSIntersectionRange` on a caret, no `invalidateLayout`; every copy calls `markAsCopiedHere`; locked notes are never
  copied out of the editor; own-key changes for windowed notes go through `StickyNoteWindow.change`; testing runs never
  call `UNUserNotificationCenter`; what other programs hand Leaf is text only; four global shortcuts; UI tests reset
  their settings, restore the clipboard, type ASCII only, record no shortcut, open no URL and open the status menu only
  through `chooseFromStatusMenu`; no `spec.txt`.

## 4. Words

515 strings in `App/Localizable.xcstrings`, English and Russian, and the Services menu's one string.

### 4.1 Verbs

- **Delete, Move to Trash, Remove.** "Delete" means "move to the trash" on the note menu
  (SheetController+NoteTools.swift:193), the gallery's note menu (GalleryView.swift:904) and a notebook's confirmation
  (:748), while the menu bar says "Move Note to Trash" (AppDelegate.swift:796) and the shortcut list "Move to Trash"
  (ShortcutsView.swift:70); all are "Переместить (заметку) в корзину" in Russian. "Delete" also means "delete forever" in
  7 strings (Delete Forever…, "Delete %lld notes forever?", "Delete this note forever?", "Delete everything in the trash
  forever?", "Delete “%@” and its notes forever?", "Leaf could not delete the note" for both, SheetController+Gallery.swift:335,
  :346). "Remove" becomes Снять (Remove Encryption) or Убрать (Remove Reminder, Remove from Leaf, "The font could not be
  removed"); Убрать also hides the sheet ("sends the sheet away" → убирает лист). "Delete When Unused" is a noun,
  Автоудаление.
- **Restore, Put Back, Move Back, Unarchive.** About 14 English strings say Restore and 7 say put back, Move Back,
  Unarchive or "move the note out of the archive". In Russian the trash mixes Восстановить (Restore, Restore All,
  "Restore %lld Notes", Restore Some…) and Вернуть (`trash-menu.restore`, "Restore or Empty the Trash" → "Вернуть или
  очистить", "Put everything in the trash back?" → "Вернуть всё…"); "Restored." is "Готово."; the archive's way back is
  "Из архива", "Вернуть" and "вернуть из архива".
- **Open and unlock.** Unlock, Unlock with Touch ID, Unlock with Your Mac’s Password and "unlock the note" are all
  Открыть (4 strings, no Разблокировать). In one alert family "Follow Link" is "Выполнить ссылку" and "Open Link"
  "Открыть ссылку" (SheetController+Links.swift:47, :60).
- **Cancel and Undo** are both Отменить. **Quit** is Выйти, but Quit Leaf and Quit Anyway are Завершить, and "when Leaf
  last quit" is both "при прошлом завершении" and "при прошлом выходе".
- **Create, make, add, insert.** English errors say "could not create the note" and "could not make the notebook / the
  backup / the daily backup" (all создать). Add Link…, Add Font File…, Add Row and Add Column beside Insert Table;
  "Insert" is Вставить, as is "Paste". Back Up Now is "Создать копию".
- **Choose, select, pick.** Choose in 13 strings, Pick once ("Pick a folder in iCloud Drive"), Select twice (Select All,
  Select None); Russian Выбрать everywhere except Select None, "Снять все".
- **Copy** is Скопировать, but `code-block.copy` is Копировать.
- **Russian forms on controls.** Buttons and menu items use the infinitive (Удалить, Открыть, Выбрать); the imperative
  appears in a field ("Verify" → "Повторите пароль", EncryptionViews.swift:160), a heading ("Make it yours" → "Настройте
  под себя") and five panel prompts ("Выберите папку…"). A noun or a verb for one kind of command: Export → Экспорт but
  Export Note → Экспортировать заметку; Find in Note… → Найти but "Find in note" → Поиск в заметке; Search Notes →
  Искать в заметках but "Search notes" → Поиск заметок; "Sort by" → Сортировка but "Sort notes by" → Сортировать
  (GalleryView.swift:525, :648); Import → Импорт but "Import %lld Notes" → Импортировать. The Format menu mixes
  adjectives and nouns (Жирный, Курсив, Зачёркнутый, Выделение цветом).

### 4.2 Capitals

- **14 English pairs that differ only in capitals** (12) or in capitals and an ellipsis (2), 28 strings: All Notes,
  Copy with Formatting, Encrypt the note (and "encrypt the note"), Find in Note, Focus Mode, Hide the Sheet, Maximize the Sheet, New Note,
  Outline of Headings, Search Notes, Today's Note, Typewriter Mode, All Shortcuts…, New Notebook…. Menus use Title Case;
  the shortcut lists (AppDelegate.swift:63-89), Welcome, Settings and placeholders use sentence case. Eleven pairs share
  one Russian string; Find in Note/note and Search Notes/notes do not.
- **Mixed inside one place.** The sentence-case shortcut list holds "Find Next", "Find Previous", "Show Markdown Source"
  and "Emoji & Symbols"; the shortcut screen shows "Choose a note" and "Open it" beside "Move to Trash"
  (ShortcutsView.swift:70); the find bar's buttons are "All notes" and "Find in Note" (FindBarView.swift:52, :58). Icon
  labels: "Use Leaf's Own Folder", "Edit Notebook" vs "Remove from Leaf", "Download from Apple". Buttons: "Back Up Now",
  "Leave Them", "Move Back", "Quit Anyway" vs "Start writing", "Open it". Headings: "Restore from a Backup", "Move to
  Notebook", "Keyboard Shortcuts" vs "Encrypt the note", "Choose what to import", "Put them back", "Inside the sheet".
  Choices: "Last Edited", "Date Created", "Every Note", "No Label", "No Notebook" vs "Where you left it", "The last
  note", "Its notebook".
- **Russian.** One statistics line capitalizes its first count only ("Слов: %lld", "символов: %lld", "чтение: %lld мин",
  OutlineView.swift:82-84); "Column" is capitalized in English and lower case in Russian ("Header · Column %lld", "Row
  %lld · Column %lld"); macOS's settings are "Системных настройках", Leaf's "в настройках".

### 4.3 Ellipses

- All 20 are `…`, none `...`, the same in both languages.
- **One command with and without:** Find in Note… (menu) and Find in Note (find bar); Settings… and Settings (shortcut
  name); All Shortcuts… (Settings), Keyboard Shortcuts (Help menu, the same screen) and All shortcuts; Export… (note menu)
  and Export (submenu); Markdown File…, PDF Document…, Rich Text (RTF)…, Web Page (HTML)… in the menu and without `…` as
  format names.
- **A further step without `…`:** Empty and `trash-menu.restore` open a confirmation (GalleryView.swift:1386-1393); Edit
  Notebook opens a form; Delete on a notebook leads to a choice.
- **`…` without a further step:** Search All Notes… shows the gallery's search; All Shortcuts… opens a screen to read;
  Encrypt Note… encrypts after Touch ID alone when a password is kept; Delete Notebook… is an accessibility label
  (GalleryView.swift:1442).

### 4.4 Terms

| English | Russian | Differences |
|---|---|---|
| note | заметка | consistent |
| notebook | блокнот | also "folder" in English ("A notebook or folder with that name…", "The folder stays in the notes folder…") |
| place | — | no UI string; the code's place picker is labelled "Show" (GalleryView.swift:557, :571) |
| sheet | лист | hiding it: "hide", "sends the sheet away", "steps aside" |
| gallery | галерея | the same screen is "Gallery" (menus), "All Notes", "All notes" (shortcut lists) and "Every Note", all "Все заметки" |
| archive | архив | "Archive" is Архив, but `note-menu.archive` is "В архив"; "Move Note to Archive", "move to the archive" → переместить / отправить в архив |
| trash | корзина | "Trash" capitalized in 4 strings, "the trash" in 14; no "Bin" |
| sticky note | стикер | "Sticky Note" (note menus) vs "Open as Sticky Note" (menu bar) |
| label | метка | 7 label colours are adjectives (Красный … Серый); the 6 accent colours are nouns (Мята, Океан, Закат, Ягода, Лайм, Золото) |
| template | шаблон | "Bad pattern" (regular expressions) is also "Неверный шаблон" |
| shortcut | сочетание | "Shortcuts" and "Keyboard Shortcuts" are both "Сочетания клавиш"; "Emoji shortcodes" → "Коды эмодзи" |
| backup | резервная копия (3), копия (about 16) | English also says "copy" ("A copy of every note") |
| encrypt, unlock | зашифровать, открыть | "Remove Encryption" → "Снять шифрование" |
| reminder | напоминание | consistent |

Other Russian collisions: Layout and View are both Вид; Default and Normal both Обычный (elsewhere "default" is
стандартное); Title, Header and headings are all Заголовок, while "Title, A to Z" and "Untitled" use название. "Apple
Notes" stays in English twice and is "Заметки Apple" once.

### 4.5 Punctuation and tone

- **Full stops on one-line messages.** With: "Wrong password.", "The passwords don’t match.", "No fonts match.", "No
  backups in this folder yet.", "None yet.", "This note is encrypted.", "Backup made: %@.". Without: "No matches", "No
  matching notes", "No notes yet", "The trash is empty", "This notebook is empty", "Bad pattern", "Reminders cannot
  show", "The file is not there", and the 30 strings that say "could not".
- **Quotes:** “ ” in English and « » in Russian throughout; no straight `"`. **Apostrophes:** straight `'` in 12 strings
  (Today's, Leaf's, can't, You're), curly `’` in 2 (don’t, Mac’s).
- **Dashes:** none in English; Russian adds "—" in about 10 strings and writes "А–Я" for "A to Z".
- **Contractions:** can't, don’t and You're once each, beside "cannot", 30 "could not" and 8 "is/does/did/had not".
- **You:** 30 English strings say you or your; Russian uses вы 12 times and ты never, and drops "your" in places
  ("Leaf could not save your note", where every other error says "the note").
- **Spelling:** British "Centred" beside American "Center", "Accent color", "Gray" and "Maximize".
- **Russian error titles:** the 25 "Leaf could not …" titles are "Leaf не смог …" 15 times and "Leaf не удалось …" 10
  times.

### 4.6 Odd entries

- Russian equal to English: 10 (Apple Notes and 9 `key.*`: command, control, delete, escape, forward-delete, option,
  return, shift, tab; space, comma and others are translated).
- No Russian: `%@ · %@`, marked not to translate. 21 entries are `manual` (the 17 `key.*`, `code-block.copy`,
  `code-block.copied`, `note-menu.archive`, `trash-menu.restore`); none `stale`. No unused keys.
- The meaning moves in Russian: "Put them back" → "Куда вернуть", "Verify" → "Повторите пароль", "Restored." →
  "Готово.", "Leaf may not read Apple Notes" → "Leaf не разрешено…".

## 5. The ten largest inconsistencies

Ranked by the number of places that take one side or another.

| # | Inconsistency | Places | The split |
|---|---|---|---|
| 1 | Spacing and padding (2.3) | 236 | 130 paddings in 51 forms and 21 values, 106 stack spacings in 14 values; no token |
| 2 | Pieces of a SwiftUI view (1.9) | 155 | 52 structs, 74 computed properties, 29 functions (15 with `@ViewBuilder`), mixed within one view |
| 3 | What a failure does (1.4) | about 150 | `try?` 88, an alert about 22 (through `presentAlert` or not, four alert paths), `beep` 13, a log line only about 11, a message in the view (four models), nothing |
| 4 | Boolean names (1.1) | about 133 | about 70 bare, about 55 with `is`/`has`/`can`, about 8 in `-s` |
| 5 | Starting and returning async work (1.5) | about 125 | `Task {}` 89, `DispatchQueue.main` 17, `MainActor.assumeIsolated` 14, `Task.detached` 3, `RunLoop.main.perform` 1; off the main thread five ways |
| 6 | Font sizes (2.5) | 107 | 81 token uses beside 26 literal sizes in 13 values; some literals equal a token |
| 7 | Shadows and opacities (2.6, 2.7) | 99 | 40 shadows in 22 forms, 59 opacities in 24 values; no token |
| 8 | Motion (2.10) | 47 | 33 animations in 18 durations and 5 curves (one named), 14 transitions in 10 forms |
| 9 | Menus, cards, buttons and fields drawn by hand (2.11) | about 41 | menu chrome 8 times, 7 cards in two families, the dimming layer 7 times, 6 round buttons outside `GlassIconButton`, 6 field looks, 6 hand-built menu rows |
| 10 | Waiting in tests (1.11) | about 40 | `eventually` 6, a fixed sleep 3, own polling loops 7, run-loop waits 7, sleeps off the main actor 4; in UI tests `waitUntil { !exists }` beside `waitForNonExistence` |

Next by count: corner radii (37 in 9 values, no token), English Title Case vs sentence case (14 pairs, 28 strings),
Russian "не смог" vs "не удалось" (25 titles), the provenance notes in comments (about eight spellings), and Delete vs
Move to Trash vs Remove (about 20 strings).
