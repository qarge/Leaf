# Self-deleting notes and checklist reminders: implementation plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** Notes that go to the trash after a set number of days without an edit, and checklist items that show a
macOS notification at the time written in them.

**Architecture:** Part 1 (Tasks 1–5) adds `SelfDelete` (pure rules in LeafCore) and two store calls; the app
writes `delete-after`/`deletes` through the note menus (an item whose choices unfold) and moves due notes to the
trash on the existing 30-minute timer, at folder open and on wake. Part 2 (Tasks 6–10) starts with a throwaway
notification spike that may stop the work; then `ReminderSyntax` and `SpanKind.reminder` in MarkdownEngine, a Remind
Me command and a pill in the Editor, and `ReminderClock` in the app, a timer over the reminders read from the notes.

**Tech Stack:** Swift 6 (strict concurrency), Foundation, AppKit, SwiftUI, UserNotifications; Swift Testing for
package tests, XCTest/XCUITest for UI tests.

**Spec:** `docs/superpowers/specs/2026-10-15-self-deleting-notes-and-reminders-design.md`

## Global Constraints

- Every new file starts with `// SPDX-License-Identifier: PolyForm-Noncommercial-1.0.0` and `// Copyright (c) 2026 qarge`.
- No new dependency. LeafCore and MarkdownEngine stay Foundation only.
- Storage invariants (ADR-0005) hold: own keys go through `setOwnKey`/`changeOwnKeys` (journal, safe write, merge);
  a note leaves only through `NoteStore.moveToTrash`; nothing is deleted.
- Leaf's own keys are `delete-after` (whole days) and `deletes` (`YYYY-MM-DD`, local); both join `NoteStore.ownKeys`.
- A reminder is `(@YYYY-MM-DD HH:mm)` or `(@YYYY-MM-DD)` (9:00) in an unticked task item only.
- Every UI string in English and Russian in `App/Localizable.xcstrings` (`scripts/check-translations.sh` passes).
- Custom glass UI from `App/GlassControls.swift`; icon changes go through `InkSymbol`, never motion.
- VoiceOver rules of 2026-10-15 (CLAUDE.md): marks go into the element's value; menus' rows keep their names.
- Debug runs use `-recoveryFolderPath`, `-notesFolderPath`, `-welcomeShown YES`, `-resetTestingSettings YES` and
  scratch folders. Testing runs never call `UNUserNotificationCenter` (it is keyed by the bundle ID).
- Commits: Conventional Commits, one finished step each, no Claude attribution, never `--no-verify`, no push without
  the owner.
- After each part: `swift test`, `swift format lint --strict --recursive Sources Tests App UITests Package.swift`,
  `scripts/check-headers.sh`, `scripts/check-translations.sh`, a clean build with 0 warnings, then
  `scripts/install.sh`.

## Review Focus

- **CRLF frontmatter.** A note written on Windows keeps `\r\n` when `delete-after`/`deletes` are set or renewed
  (test in Task 1).
- **A note open in the sheet or a note's own window.** Its day passing never trashes it while open (Debug-run check in
  Task 4, with the note restored as a sticky).
- **A reminder at a time a clock change skips** (02:30 on the spring-forward night) still fires, at 03:30, instead of
  vanishing (test in Task 7).
- **Checklist items inside a quote, and `(@…)` inside fenced or inline code.** The quoted item has its reminder; code
  never does (tests in Task 7; Remind Me on a quoted item in Task 8).
- **A line full of `(@`.** Parsing stays linear (performance test in Task 7).

---

## Part 1: self-deleting notes

### Task 1: The self-delete rules (LeafCore)

**Files:**
- Create: `Sources/LeafCore/SelfDelete.swift`
- Test: `Tests/LeafCoreTests/SelfDeleteTests.swift`

**Interfaces:**
- Consumes: `NoteText` (`subscript(key:) -> String?`, settable; `init(parsing:)`; `text`).
- Produces: `SelfDelete.periodKey = "delete-after"`, `SelfDelete.dateKey = "deletes"`,
  `SelfDelete.period(of: NoteText) -> Int?`, `SelfDelete.date(of: NoteText, calendar: Calendar = .current) -> Date?`,
  `SelfDelete.renewed(_ text: NoteText, today: Date, calendar: Calendar = .current) -> NoteText`,
  `SelfDelete.setting(_ days: Int?, on text: NoteText, today: Date, calendar: Calendar = .current) -> NoteText`,
  `SelfDelete.isDue(_ text: NoteText, today: Date, calendar: Calendar = .current) -> Bool`,
  `Note.renewSelfDelete(today: Date = Date())` (mutating, public).

- [ ] **Step 1: Write the failing tests**

```swift
// SPDX-License-Identifier: PolyForm-Noncommercial-1.0.0
// Copyright (c) 2026 qarge

import Foundation
import Testing

@testable import LeafCore

@Suite struct SelfDeleteTests {
    let calendar: Calendar = {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "Europe/Moscow")!
        return calendar
    }()

    func day(_ year: Int, _ month: Int, _ day: Int, hour: Int = 12) -> Date {
        calendar.date(from: DateComponents(year: year, month: month, day: day, hour: hour))!
    }

    @Test func choosingAPeriodWritesBothKeysAndNeverRemovesThem() {
        let note = NoteText(parsing: "---\nid: 1\n---\n# Scratch\n")
        let set = SelfDelete.setting(7, on: note, today: day(2026, 10, 15), calendar: calendar)
        #expect(set.text == "---\nid: 1\ndelete-after: 7\ndeletes: 2026-10-22\n---\n# Scratch\n")
        let never = SelfDelete.setting(nil, on: set, today: day(2026, 10, 15), calendar: calendar)
        #expect(never.text == "---\nid: 1\n---\n# Scratch\n")
    }

    @Test func anEditMovesTheDayByThePeriod() {
        let note = NoteText(parsing: "---\ndelete-after: 7\ndeletes: 2026-10-22\n---\nbody")
        #expect(SelfDelete.renewed(note, today: day(2026, 10, 30), calendar: calendar)["deletes"] == "2026-11-06")
        #expect(SelfDelete.renewed(note, today: day(2026, 12, 28), calendar: calendar)["deletes"] == "2027-01-04")
    }

    @Test func anEditLeavesANoteThatDoesNotDeleteItselfAlone() {
        let note = NoteText(parsing: "---\nid: 1\n---\nbody")
        #expect(SelfDelete.renewed(note, today: day(2026, 10, 15), calendar: calendar) == note)
    }

    @Test func dueFromTheStartOfItsDay() {
        let note = NoteText(parsing: "---\ndelete-after: 1\ndeletes: 2026-10-15\n---\n")
        #expect(SelfDelete.isDue(note, today: day(2026, 10, 15, hour: 0), calendar: calendar))
        #expect(SelfDelete.isDue(note, today: day(2026, 11, 1), calendar: calendar))
        #expect(!SelfDelete.isDue(note, today: day(2026, 10, 14, hour: 23), calendar: calendar))
    }

    /// Anything Leaf did not write the pair for means "keep the note".
    @Test(arguments: [
        ("0", "2026-10-01"), ("-3", "2026-10-01"), ("week", "2026-10-01"), ("7", "2026-02-30"),
        ("7", "15.10.2026"), ("7", "2026-10-1"),
    ])
    func malformedKeysKeepTheNote(_ period: String, _ date: String) {
        let note = NoteText(parsing: "---\ndelete-after: \(period)\ndeletes: \(date)\n---\n")
        #expect(!SelfDelete.isDue(note, today: day(2027, 1, 1), calendar: calendar))
    }

    @Test func aDateAloneOrAPeriodAloneKeepsTheNote() {
        #expect(!SelfDelete.isDue(NoteText(parsing: "---\ndeletes: 2026-10-01\n---\n"), today: day(2027, 1, 1)))
        #expect(!SelfDelete.isDue(NoteText(parsing: "---\ndelete-after: 7\n---\n"), today: day(2027, 1, 1)))
    }

    @Test func aPinnedNoteIsNeverDue() {
        let note = NoteText(parsing: "---\npinned: true\ndelete-after: 1\ndeletes: 2026-10-01\n---\n")
        #expect(!SelfDelete.isDue(note, today: day(2027, 1, 1), calendar: calendar))
    }

    /// Review focus: a note written with CRLF keeps it, and everything else, byte for byte.
    @Test func crlfAndOtherKeysRoundTrip() {
        let file = "---\r\ntitle: \"Kept: as is\"\r\n---\r\nBody\r\n"
        let set = SelfDelete.setting(1, on: NoteText(parsing: file), today: day(2026, 10, 15), calendar: calendar)
        #expect(set.text == "---\r\ntitle: \"Kept: as is\"\r\ndelete-after: 1\r\ndeletes: 2026-10-16\r\n---\r\nBody\r\n")
        let renewed = SelfDelete.renewed(set, today: day(2026, 10, 20), calendar: calendar)
        #expect(renewed.text == "---\r\ntitle: \"Kept: as is\"\r\ndelete-after: 1\r\ndeletes: 2026-10-21\r\n---\r\nBody\r\n")
    }

    @Test func anEditOfANoteRenewsItsDay() {
        var note = Note(
            id: UUID(), url: URL(filePath: "/tmp/a.md"),
            text: NoteText(parsing: "---\ndelete-after: 7\ndeletes: 2000-01-01\n---\nbody"))
        note.renewSelfDelete(today: Date())
        #expect(SelfDelete.date(of: note.text).map { $0 > Date() } == true)
    }
}
```

- [ ] **Step 2: Run the tests to see them fail**

Run: `swift test --filter SelfDeleteTests`
Expected: FAIL, "cannot find 'SelfDelete' in scope".

- [ ] **Step 3: Write `SelfDelete`**

```swift
// SPDX-License-Identifier: PolyForm-Noncommercial-1.0.0
// Copyright (c) 2026 qarge

import Foundation

/// Self-deleting notes (the owner's design of 2026-10-15): a note with `delete-after: N` goes to the trash N days
/// after its last edit in Leaf. The day is written in the note as `deletes: YYYY-MM-DD` and moved forward by each
/// edit. Both keys are Leaf's own (`NoteStore.ownKeys`). Anything malformed means "keep the note".
public enum SelfDelete {
    public static let periodKey = "delete-after"
    public static let dateKey = "deletes"

    /// The period in whole days, or nil when the note does not delete itself.
    public static func period(of text: NoteText) -> Int? {
        guard let value = text[periodKey].flatMap({ Int($0.trimmingCharacters(in: .whitespaces)) }), value > 0
        else { return nil }
        return value
    }

    /// The start of the day the note goes; nil without both a valid period and a valid date.
    public static func date(of text: NoteText, calendar: Calendar = .current) -> Date? {
        guard period(of: text) != nil, let value = text[dateKey] else { return nil }
        return day(from: value.trimmingCharacters(in: .whitespaces), calendar: calendar)
    }

    /// The text after an edit made `today`: its day moves to `today` plus its period. Unchanged without a period.
    public static func renewed(_ text: NoteText, today: Date, calendar: Calendar = .current) -> NoteText {
        guard let days = period(of: text) else { return text }
        var text = text
        text[dateKey] = string(of: today, plus: days, calendar: calendar)
        return text
    }

    /// The text set to go after `days` without an edit, counted from `today`, or never (nil).
    public static func setting(_ days: Int?, on text: NoteText, today: Date, calendar: Calendar = .current)
        -> NoteText
    {
        var text = text
        guard let days, days > 0 else {
            text[periodKey] = nil
            text[dateKey] = nil
            return text
        }
        text[periodKey] = String(days)
        text[dateKey] = string(of: today, plus: days, calendar: calendar)
        return text
    }

    /// Whether the note's day has come. A pinned note is never due.
    public static func isDue(_ text: NoteText, today: Date, calendar: Calendar = .current) -> Bool {
        guard text["pinned"] != "true", let date = date(of: text, calendar: calendar) else { return false }
        return calendar.startOfDay(for: today) >= date
    }

    static func string(of today: Date, plus days: Int, calendar: Calendar) -> String {
        let day = calendar.date(byAdding: .day, value: days, to: calendar.startOfDay(for: today)) ?? today
        let parts = calendar.dateComponents([.year, .month, .day], from: day)
        return String(format: "%04d-%02d-%02d", parts.year ?? 0, parts.month ?? 0, parts.day ?? 0)
    }

    /// `YYYY-MM-DD` as the start of that day; nil for anything else, such as 2026-02-30.
    static func day(from string: String, calendar: Calendar) -> Date? {
        let parts = string.split(separator: "-", omittingEmptySubsequences: false)
        guard parts.count == 3, parts[0].count == 4, parts[1].count == 2, parts[2].count == 2,
            let year = Int(parts[0]), let month = Int(parts[1]), let day = Int(parts[2]),
            let date = calendar.date(from: DateComponents(year: year, month: month, day: day))
        else { return nil }
        let back = calendar.dateComponents([.year, .month, .day], from: date)
        return back.year == year && back.month == month && back.day == day ? date : nil
    }
}

extension Note {
    /// An edit made `today` restarts a self-deleting note's clock. The editors call it before each save; pins,
    /// colours and other own keys do not count as edits.
    public mutating func renewSelfDelete(today: Date = Date()) {
        text = SelfDelete.renewed(text, today: today)
    }
}
```

- [ ] **Step 4: Run the tests to see them pass**

Run: `swift test --filter SelfDeleteTests`
Expected: PASS, all tests.

- [ ] **Step 5: Commit**

```bash
git add Sources/LeafCore/SelfDelete.swift Tests/LeafCoreTests/SelfDeleteTests.swift
git commit -m "feat(core): the rules of self-deleting notes"
```

### Task 2: The store sets, checks and puts back self-deleting notes (LeafCore)

**Files:**
- Modify: `Sources/LeafCore/NoteStore.swift` (`ownKeys`, `setOwnKey`, new `changeOwnKeys`, `setSelfDelete`,
  `trashIfDue`, `moveOut`)
- Modify: `Sources/LeafCore/NoteSummary.swift` (two fields)
- Test: `Tests/LeafCoreTests/SelfDeleteStoreTests.swift`

**Interfaces:**
- Consumes: Task 1's `SelfDelete`.
- Produces: `NoteStore.setSelfDelete(after days: Int?, for note: Note, today: Date = Date()) throws -> Note`,
  `NoteStore.trashIfDue(_ url: URL, today: Date = Date(), calendar: Calendar = .current) throws -> URL?`,
  `NoteSummary.deleteAfter: Int?`, `NoteSummary.deletes: Date?` (init parameters `deleteAfter: Int? = nil,
  deletes: Date? = nil` after `color`).

- [ ] **Step 1: Write the failing tests**

```swift
// SPDX-License-Identifier: PolyForm-Noncommercial-1.0.0
// Copyright (c) 2026 qarge

import Foundation
import Testing

@testable import LeafCore

@Suite struct SelfDeleteStoreTests {
    let folder: TemporaryFolder
    let store: NoteStore
    let longAgo = Calendar.current.date(from: DateComponents(year: 2026, month: 1, day: 1, hour: 12))!

    init() throws {
        folder = try TemporaryFolder()
        store = NoteStore(folder: folder.notes, recoveryFolder: folder.recovery)
    }

    private func savedNote(_ body: String) async throws -> Note {
        var note = try await store.createNote(untitledPrefix: "Untitled")
        note.body = body
        note = try await store.save(note)
        return try await store.renameToMatchTitle(note, untitledPrefix: "Untitled")
    }

    @Test func choosingAPeriodKeepsTheModificationDate() async throws {
        let note = try await savedNote("# Scratch\nline")
        let old = Date(timeIntervalSince1970: 1_700_000_000)
        try FileManager.default.setAttributes([.modificationDate: old], ofItemAtPath: note.url.path)
        let changed = try await store.setSelfDelete(after: 7, for: note)
        let text = NoteText(parsing: try readString(changed.url))
        #expect(text["delete-after"] == "7")
        #expect(SelfDelete.date(of: text) != nil)
        let modified = try FileManager.default.attributesOfItem(atPath: changed.url.path)[.modificationDate] as? Date
        #expect(modified == old, "choosing is not an edit")
    }

    @Test func aDueNoteGoesToTheTrashAndTheRestStay() async throws {
        let due = try await store.setSelfDelete(after: 1, for: try await savedNote("# Due\nx"), today: longAgo)
        let fresh = try await store.setSelfDelete(after: 1, for: try await savedNote("# Fresh\nx"))
        var pinned = try await store.setSelfDelete(after: 1, for: try await savedNote("# Pinned\nx"), today: longAgo)
        pinned = try await store.setPinned(true, for: pinned)
        let plain = try await savedNote("# Plain\nx")

        #expect(try await store.trashIfDue(due.url) != nil)
        for note in [fresh, pinned, plain] { #expect(try await store.trashIfDue(note.url) == nil) }
        #expect(Set(await store.summaries().map(\.title)) == ["Fresh", "Pinned", "Plain"])
        #expect(await store.summaries(in: store.trashFolder).map(\.title) == ["Due"])
    }

    @Test func theArchiveIsNeverTouched() async throws {
        let note = try await store.setSelfDelete(after: 1, for: try await savedNote("# Old\nx"), today: longAgo)
        let archived = try await store.archive(note)
        #expect(try await store.trashIfDue(archived) == nil)
        #expect(FileManager.default.fileExists(atPath: archived.path))
    }

    @Test func puttingANoteBackGivesItItsFullPeriodAgain() async throws {
        let note = try await store.setSelfDelete(after: 7, for: try await savedNote("# Back\nx"), today: longAgo)
        let trashed = try #require(try await store.trashIfDue(note.url))
        let back = try await store.restoreFromTrash(trashed, untitledPrefix: "Untitled")
        let date = try #require(SelfDelete.date(of: NoteText(parsing: try readString(back))))
        #expect(date > Date(), "a week from now, not in the past")
        #expect(try await store.trashIfDue(back) == nil)
    }

    @Test func summariesCarryTheChoiceAndTheDay() async throws {
        _ = try await store.setSelfDelete(after: 30, for: try await savedNote("# Month\nx"))
        let summary = try #require(await store.summaries().first)
        #expect(summary.deleteAfter == 30)
        #expect(summary.deletes != nil)
    }

    @Test func aNoteHoldingOnlyLeafsKeysIsBlank() {
        let text = NoteText(parsing: "---\nid: 1\ndelete-after: 7\ndeletes: 2026-10-22\n---\n\n")
        #expect(text.isBlank(allowingKeys: NoteStore.ownKeys))
    }
}
```

- [ ] **Step 2: Run the tests to see them fail**

Run: `swift test --filter SelfDeleteStoreTests`
Expected: FAIL, "value of type 'NoteStore' has no member 'setSelfDelete'".

- [ ] **Step 3: Store changes**

In `Sources/LeafCore/NoteStore.swift`, replace `setOwnKey` and `ownKeys`:

```swift
    /// Sets or removes one of Leaf's own frontmatter keys and saves, keeping the file's modification date.
    private func setOwnKey(_ key: String, to value: String?, for note: Note) throws -> Note {
        try changeOwnKeys(of: note) { text in
            var text = text
            text[key] = value
            return text
        }
    }

    /// Changes Leaf's own frontmatter keys and saves, keeping the file's modification date.
    private func changeOwnKeys(of note: Note, _ change: (NoteText) -> NoteText) throws -> Note {
        let path = (urls[note.id] ?? note.url).path
        let modified = try? FileManager.default.attributesOfItem(atPath: path)[.modificationDate] as? Date
        var note = note
        note.text = change(note.text)
        let saved = try save(note)
        if let modified {
            try? FileManager.default.setAttributes([.modificationDate: modified], ofItemAtPath: saved.url.path)
        }
        return saved
    }

    /// Delete When Unused: the note goes to the trash after `days` without an edit, or never (nil). Like a pin, not an
    /// edit: the file keeps its modification date.
    public func setSelfDelete(after days: Int?, for note: Note, today: Date = Date()) throws -> Note {
        try changeOwnKeys(of: note) { SelfDelete.setting(days, on: $0, today: today) }
    }

    /// Moves a self-deleting note whose day has come into the trash. The file is read again here, so an edit saved
    /// since the caller looked keeps it; a pinned note, or one in the archive or the trash, stays.
    /// - Returns: where it went, or nil when it stays.
    public func trashIfDue(_ url: URL, today: Date = Date(), calendar: Calendar = .current) throws -> URL? {
        guard !Backups.isInside(url, archiveFolder), !Backups.isInside(url, trashFolder),
            let data = try? Data(contentsOf: url), let string = String(validating: data, as: UTF8.self),
            SelfDelete.isDue(NoteText(parsing: string), today: today, calendar: calendar)
        else { return nil }
        return try moveToTrash(url)
    }

    /// Frontmatter keys Leaf writes itself.
    public static let ownKeys: Set<String> = [
        "id", "created", "pinned", "color", "archived", SelfDelete.periodKey, SelfDelete.dateKey,
    ]
```

In `moveOut(_:into:untitledPrefix:)`, keep the opened note and renew its day once it has moved:

```swift
    private func moveOut(_ url: URL, into place: URL, untitledPrefix: String) throws -> URL {
        let name: String
        var opened: Note?
        do {
            let note = try open(url)
            name = NoteNaming.fileName(
                title: NoteNaming.title(of: note.body), created: note.created ?? Date(), untitledPrefix: untitledPrefix)
            opened = note
        } catch {
            // Not text Leaf can read, or not readable at all: it keeps its own name, and still moves (audit DS-13).
            name = url.lastPathComponent
        }
        let target = NoteNaming.availableURL(for: name, in: place)
        try coordinatedMove(url, to: target)
        // Out of the trash, the note forgets when it went in (review RV-6).
        removexattr(target.path, Self.trashStampAttribute, 0)
        if let opened {
            urls[opened.id] = target
            // A self-deleting note put back gets its whole period again, or the next check would trash it at once.
            if SelfDelete.period(of: opened.text) != nil {
                var moved = opened
                moved.url = target
                _ = try? changeOwnKeys(of: moved) { SelfDelete.renewed($0, today: Date()) }
            }
        }
        return target
    }
```

In `Sources/LeafCore/NoteSummary.swift`, add the fields, the init parameters and their reading:

```swift
    /// The colour label, if the note has one Leaf knows.
    public let color: NoteColor?
    /// Delete When Unused: the days without an edit after which it goes, if it deletes itself.
    public let deleteAfter: Int?
    /// The start of the day it goes to the trash, if it deletes itself.
    public let deletes: Date?
```

```swift
    public init(
        url: URL, noteID: UUID?, title: String, preview: String, created: Date, modified: Date, pinned: Bool,
        color: NoteColor? = nil, deleteAfter: Int? = nil, deletes: Date? = nil, body: String = ""
    ) {
        self.color = color
        self.deleteAfter = deleteAfter
        self.deletes = deletes
        // the rest as before
```

and in `init(url:text:fileCreated:fileModified:)` pass
`deleteAfter: SelfDelete.period(of: text), deletes: SelfDelete.date(of: text),` after `color:`.

- [ ] **Step 4: Run the tests**

Run: `swift test --filter "SelfDelete|NoteStore|Trash|Archive|NoteSummary"`
Expected: PASS, the new suite and the existing ones it touches.

- [ ] **Step 5: Commit**

```bash
git add Sources/LeafCore Tests/LeafCoreTests/SelfDeleteStoreTests.swift
git commit -m "feat(core): the store sets, checks and puts back self-deleting notes"
```

### Task 3: Delete When Unused in the note menus, the hourglass in the gallery (App)

**Files:**
- Modify: `App/GlassControls.swift` (`ActionMenu`: `unfolds`, `detail`, the row)
- Create: `App/SheetController+SelfDelete.swift`
- Modify: `App/SheetController+NoteTools.swift` (More menu item, the menu's view following its size)
- Modify: `App/SheetController+Gallery.swift` (`change` takes a URL)
- Modify: `App/SheetController.swift` (callbacks, `change(summary.url…)`)
- Modify: `App/GalleryView.swift` (callback, menu item, `HourglassMark`, spoken value)
- Modify: `App/AppDelegate.swift` (File → Delete When Unused)
- Modify: `App/Localizable.xcstrings`

**Interfaces:**
- Consumes: `NoteStore.setSelfDelete`, `NoteSummary.deleteAfter/deletes`, `SelfDelete.period/date`.
- Produces: `ActionMenu.Item.unfolds: [ActionMenu.Item]`, `ActionMenu.Item.detail: Text?`,
  `ActionMenu.Item.deleteWhenUnused(days: Int?, deletes: Date?, choose: @escaping (Int?) -> Void) -> ActionMenu.Item`,
  `SheetController.setSelfDelete(of url: URL, after days: Int?) async`,
  `SheetController.change(_ url: URL, failure: String, _ apply: (NoteStore, Note) async throws -> Note) async`,
  `GalleryModel.onSetSelfDelete: (NoteSummary, Int?) -> Void`.

- [ ] **Step 1: Choices that unfold in `ActionMenu`**

In `App/GlassControls.swift`, `ActionMenu.Item` gains two fields before `action`, which gets a default:

```swift
        /// A mode that is on or off: a check at the row's end while it is on.
        var checked: Bool?
        /// Choices that unfold under it on a click, the menu staying open (Delete When Unused, the owner's choice of
        /// 2026-10-15). A choice is drawn without an icon, its title under the item's.
        var unfolds: [Item] = []
        /// A line of small print under the title, such as the day a self-deleting note goes.
        var detail: Text?
        var action: () -> Void = {}
```

`ActionMenu` keeps which item is unfolded and draws every row through one function:

```swift
    @State private var unfolded: Int?

    var body: some View {
        VStack(alignment: .leading, spacing: 2) {
            if let colorLabel {
                ColorLabelRow(current: colorLabel.current) { color in
                    dismiss()
                    colorLabel.choose(color)
                }
                .padding(.horizontal, 6)
                .padding(.vertical, 3)
                .accessibilityIdentifier("colorLabelRow")
            }
            ForEach(items.indices, id: \.self) { index in
                let item = items[index]
                if item.separated { Divider().padding(.horizontal, 8).padding(.vertical, 3) }
                row(item, unfolded: item.unfolds.isEmpty ? nil : unfolded == index) {
                    guard item.unfolds.isEmpty else {
                        return withAnimation(.snappy(duration: 0.2)) { unfolded = unfolded == index ? nil : index }
                    }
                    dismiss()
                    item.action()
                }
                if unfolded == index {
                    ForEach(item.unfolds.indices, id: \.self) { choice in
                        row(item.unfolds[choice], indented: true) {
                            dismiss()
                            item.unfolds[choice].action()
                        }
                    }
                }
            }
        }
        .padding(6)
        .frame(minWidth: 210)
        .fixedSize()
        .pointerStyle(.default)
    }

    /// - Parameters:
    ///   - unfolded: for an item with choices, whether they show (its chevron points down); nil for any other item.
    ///   - indented: a choice under its item: no icon, its title under the item's.
    private func row(_ item: Item, unfolded: Bool? = nil, indented: Bool = false, action: @escaping () -> Void)
        -> some View
    {
        Button(action: action) {
            HStack(spacing: 10) {
                if indented {
                    Color.clear.frame(width: 18, height: 16)
                } else {
                    Image(systemName: item.systemImage)
                        .font(.system(size: 13, weight: .semibold))
                        .foregroundStyle(item.destructive ? AnyShapeStyle(.red) : AnyShapeStyle(Look.muted))
                        .frame(width: 18, height: 16)  // as in `ChoiceRow`: the pin is taller than the text
                }
                VStack(alignment: .leading, spacing: 1) {
                    Text(item.title)
                        .font(.leafBody)
                        .foregroundStyle(item.destructive ? AnyShapeStyle(.red) : AnyShapeStyle(.primary))
                    if let detail = item.detail { detail.font(.leafCaption).foregroundStyle(Look.muted) }
                }
                Spacer(minLength: 0)
                if let unfolded {
                    // Redrawn in ink, never turned: icons do not move (the owner's rule of 2026-10-13).
                    InkSymbol(unfolded ? "chevron.down" : "chevron.right")
                        .font(.system(size: 10, weight: .bold))
                        .foregroundStyle(Look.muted)
                } else if item.checked == true {
                    Image(systemName: "checkmark")
                        .font(.system(size: 11, weight: .bold))
                        .foregroundStyle(Look.accent)
                }
            }
            .padding(.horizontal, 10)
            .padding(.vertical, 7)
            .contentShape(Rectangle())
        }
        .buttonStyle(SoftButtonStyle(shape: RoundedRectangle(cornerRadius: 8), raised: false))
        .disabled(item.disabled)
        .opacity(item.disabled ? 0.4 : 1)
        .accessibilityLabel(Text(item.title))
        .accessibilityValue(item.checked.map { Text($0 ? "On" : "Off") } ?? item.detail ?? Text(verbatim: ""))
        .accessibilityIdentifier("noteMenuItem")
    }
```

Check `InkSymbol`'s initializer in `GlassControls.swift` (`InkSymbol(_ systemImage: String)` is how `GlassIconButton`
calls it); keep the call as that.

- [ ] **Step 2: The item, the setter and the More menu**

Create `App/SheetController+SelfDelete.swift`:

```swift
// SPDX-License-Identifier: PolyForm-Noncommercial-1.0.0
// Copyright (c) 2026 qarge

import AppKit
import LeafCore
import SwiftUI

extension ActionMenu.Item {
    /// Delete When Unused, its choices unfolding under it (the owner's choice of 2026-10-15): never, or after a day,
    /// a week or a month without an edit. `deletes` is the day the note goes, shown under the name.
    static func deleteWhenUnused(days: Int?, deletes: Date?, choose: @escaping (Int?) -> Void) -> Self {
        let choices: [(days: Int?, title: LocalizedStringKey)] = [
            (nil, "Never"), (1, "After a Day"), (7, "After a Week"), (30, "After a Month"),
        ]
        return .init(
            title: "Delete When Unused", systemImage: "hourglass",
            unfolds: choices.map { choice in
                .init(title: choice.title, systemImage: "", checked: choice.days == days) { choose(choice.days) }
            },
            detail: deletes.map { Text("Goes to the trash on \($0, format: .dateTime.day().month(.wide))") })
    }
}

extension SheetController {
    /// Delete When Unused for a note: in its own window, in the sheet or neither, as pins and colours change.
    func setSelfDelete(of url: URL, after days: Int?) async {
        await change(url, failure: String(localized: "Leaf could not change the note")) {
            try await $0.setSelfDelete(after: days, for: $1)
        }
    }
}
```

In `App/SheetController+Gallery.swift`, `change` takes the note's URL (its two callers pass `summary.url`):

```swift
    /// Changes one of Leaf's own frontmatter keys of a note (a pin, a colour label, Delete When Unused) and reloads
    /// the gallery.
    func change(_ url: URL, failure: String, _ apply: (NoteStore, Note) async throws -> Note) async {
        guard let store else { return }
        do {
            if let sticky = sticky(showing: url) {
                try await sticky.change { try await apply(store, $0) }  // or its next save undoes it (audit DS-16)
            } else if url.standardizedFileURL == note?.url.standardizedFileURL {
                // unchanged from here on
            } else {
                _ = try await apply(store, try await store.open(url))
            }
```

and `togglePin` calls `await change(summary.url, failure: …)`; in `App/SheetController.swift`, `onSetColor` calls
`self?.change(summary.url, failure: …)`.

In `App/SheetController+NoteTools.swift`, `moreMenuItems()` gets the item after Export…:

```swift
            .deleteWhenUnused(
                days: note.flatMap { SelfDelete.period(of: $0.text) },
                deletes: note.flatMap { SelfDelete.date(of: $0.text) }
            ) { [weak self] days in
                guard let self, let url = note?.url else { return }
                Task { await self.setSelfDelete(of: url, after: days) }
            },
```

and the menu's view grows with its choices. In `openMoreMenu()`, the root view ends with:

```swift
                .padding(room)
                .onGeometryChange(for: CGSize.self) { $0.size } action: { [weak self] in self?.fitMoreMenu(to: $0) }))
```

```swift
    /// Keeps the More menu's view as large as its menu as choices unfold, its top right corner where it was.
    private func fitMoreMenu(to size: CGSize) {
        guard let view = moreMenu, view.frame.size != size else { return }
        view.frame = NSRect(
            x: view.frame.maxX - size.width, y: view.frame.maxY - size.height, width: size.width, height: size.height)
    }
```

- [ ] **Step 3: The gallery**

In `App/GalleryView.swift`:

```swift
    @ObservationIgnored var onSetSelfDelete: (NoteSummary, Int?) -> Void = { _, _ in }
```

next to `onSetColor`; in `actions(for:)`, case `.notes, .notebook`, after Move to…:

```swift
                .deleteWhenUnused(days: note.deleteAfter, deletes: note.deletes) { model.onSetSelfDelete(note, $0) },
```

the mark, next to `PinMark`:

```swift
/// An hourglass beside the pin while the note deletes itself; nothing otherwise.
private struct HourglassMark: View {
    let deletes: Date?

    var body: some View {
        if deletes != nil {
            Image(systemName: "hourglass")
                .font(.system(size: 11, weight: .semibold))
                .foregroundStyle(Look.muted)
                .frame(width: 12)
                .accessibilityHidden(true)
        }
    }
}
```

shown after `PinMark` in `NoteTile` and `NoteRow` as `HourglassMark(deletes: note.pinned ? nil : note.deletes)`, the row's
condition becoming `if note.color != nil || note.pinned || (note.deletes != nil && !note.pinned)`. `spokenValue(of:)`
says it after the colour:

```swift
    private func spokenValue(of note: NoteSummary) -> Text {
        var value = Text(verbatim: note.preview)
        if let deletes = note.deletes, !note.pinned {
            value = Text("Goes to the trash on \(deletes, format: .dateTime.day().month(.wide))") + Text(verbatim: ", ")
                + value
        }
        if let color = note.color { value = Text(color.label) + Text(verbatim: ", ") + value }
        if note.pinned { value = Text("Pinned") + Text(verbatim: ", ") + value }
        return value
    }
```

In `App/SheetController.swift`, next to `gallery.onSetColor`:

```swift
        gallery.onSetSelfDelete = { [weak self] summary, days in
            Task { await self?.setSelfDelete(of: summary.url, after: days) }
        }
```

- [ ] **Step 4: File → Delete When Unused**

In `App/AppDelegate.swift`, before `add(String(localized: "Move Note to Trash"), …)`:

```swift
        let selfDeleteMenu = NSMenu(title: String(localized: "Delete When Unused"))
        for (title, days) in [
            (String(localized: "Never"), 0), (String(localized: "After a Day"), 1),
            (String(localized: "After a Week"), 7), (String(localized: "After a Month"), 30),
        ] {
            add(title, nil, #selector(setSelfDelete(_:)), key: "", to: selfDeleteMenu).tag = days
        }
        add(String(localized: "Delete When Unused"), "hourglass", nil, key: "", to: fileMenu).submenu = selfDeleteMenu
```

```swift
    @objc private func setSelfDelete(_ sender: NSMenuItem) {
        guard let url = sheet.note?.url else { return }
        Task { await sheet.setSelfDelete(of: url, after: sender.tag == 0 ? nil : sender.tag) }
    }
```

and in `validateMenuItem`:

```swift
        case #selector(setSelfDelete(_:)):
            menuItem.state = (sheet.note.flatMap { SelfDelete.period(of: $0.text) } ?? 0) == menuItem.tag ? .on : .off
            return sheet.note != nil
```

- [ ] **Step 5: Strings**

Add with this script (the catalogue is written sorted, Python's default separators, a final newline):

```bash
python3 - <<'EOF'
import json
p = "App/Localizable.xcstrings"
d = json.load(open(p))
for key, ru in [
    ("Delete When Unused", "Автоудаление"), ("After a Day", "Через день"), ("After a Week", "Через неделю"),
    ("After a Month", "Через месяц"), ("Goes to the trash on %@", "В корзину %@"),
    ("Leaf could not change the note", "Leaf не смог изменить заметку"),
]:
    if key not in d["strings"]:
        d["strings"][key] = {"localizations": {"ru": {"stringUnit": {"state": "translated", "value": ru}}}}
open(p, "w").write(json.dumps(d, ensure_ascii=False, indent=2, sort_keys=True) + "\n")
EOF
```

`"Never"` already exists (Settings → Trash). After building, run `scripts/check-translations.sh`; a key the compiler
wrote differently (for instance the date interpolation) shows there without Russian: give it the same translation.

- [ ] **Step 6: Build and look**

Run: `xcodebuild -scheme Leaf -configuration Debug -destination "platform=macOS,arch=$(uname -m)" -derivedDataPath build/DerivedData -quiet build`
Expected: builds, no warnings. Then a Debug run with scratch folders: More → Delete When Unused unfolds four choices,
After a Week checks it and the note's file gets `delete-after: 7` and a `deletes:` date; the gallery tile shows the
hourglass; its right-click menu shows the same item with the date under it; File → Delete When Unused has the check
on After a Week.

- [ ] **Step 7: Commit**

```bash
git add App
git commit -m "feat(app): Delete When Unused in the note menus, an hourglass in the gallery"
```

### Task 4: Due notes go to the trash; edits move the day (App)

**Files:**
- Modify: `App/SheetController+SelfDelete.swift` (the check)
- Modify: `App/SheetController+Notes.swift` (folder open, the 30-minute timer, `saveCurrentText`)
- Modify: `App/SheetController.swift` (wake observer)
- Modify: `App/StickyNoteWindow.swift` (`save()`)

**Interfaces:**
- Consumes: `NoteStore.allSummaries()`, `NoteStore.trashIfDue`, `Note.renewSelfDelete()`,
  `SheetController.sticky(showing:)`, `reloadGallery()`.
- Produces: `SheetController.trashSelfDeletedNotes() async`.

- [ ] **Step 1: The check**

Append to the `SheetController` extension in `App/SheetController+SelfDelete.swift`:

```swift
    /// Self-deleting notes whose day has come go to the trash. Run when the notes folder opens, every 30 minutes and
    /// when the Mac wakes. A note open in the sheet or in its own window waits for a later check; the store reads each
    /// file again before moving it, so an edit saved meanwhile keeps the note.
    func trashSelfDeletedNotes() async {
        guard let store else { return }
        let today = Date()
        var moved = false
        for summary in await store.allSummaries() where !summary.pinned && (summary.deletes.map { $0 <= today } ?? false) {
            guard self.store === store, sticky(showing: summary.url) == nil,
                summary.url.resolvingSymlinksInPath().path != note?.url.resolvingSymlinksInPath().path
            else { continue }
            do {
                if try await store.trashIfDue(summary.url, today: today) != nil { moved = true }
            } catch {
                Log.app.error(
                    "Could not move a self-deleting note to the trash: \(error.localizedDescription, privacy: .private)")
            }
        }
        if moved, mode == .gallery { await reloadGallery() }
    }
```

- [ ] **Step 2: When it runs**

In `App/SheetController+Notes.swift`, after the `do { … emptyTrash … } catch { … }` block of the folder opening:

```swift
        await trashSelfDeletedNotes()
```

and the 30-minute timer:

```swift
            backupTimer = Timer.scheduledTimer(withTimeInterval: 30 * 60, repeats: true) { [weak self] _ in
                MainActor.assumeIsolated {
                    self?.backups.backUpIfDue()
                    Task { await self?.trashSelfDeletedNotes() }
                }
            }
```

In `App/SheetController.swift`, after the `didActivateApplicationNotification` observer:

```swift
        // Notes whose day came while the Mac slept go when it wakes.
        NSWorkspace.shared.notificationCenter.addObserver(
            forName: NSWorkspace.didWakeNotification, object: nil, queue: .main
        ) { [weak self] _ in
            MainActor.assumeIsolated { Task { await self?.trashSelfDeletedNotes() } }
        }
```

- [ ] **Step 3: An edit moves the day**

`App/SheetController+Notes.swift`, `saveCurrentText()`:

```swift
        let sent = editor.text
        note.body = sent
        note.renewSelfDelete()
        let saved = try await store.save(note)
```

`App/StickyNoteWindow.swift`, `save()`:

```swift
        var sent = note
        sent.body = editor.text
        sent.renewSelfDelete()
        let saved = try await store.save(sent)
```

- [ ] **Step 4: Debug-run check (review focus: open notes stay)**

Build Debug as in Task 3. Make a scratch notes folder with four notes, every one `delete-after: 1` and the ids
fixed: `Old scratch.md` (`deletes: 2026-01-01`), `Pinned scratch.md` (`pinned: true`, `deletes: 2026-01-01`),
`Fresh scratch.md` (`deletes: 2099-01-01`) and `Open scratch.md` (`deletes: 2026-01-01`). Launch with the scratch
folders and `-stickyNotes '({id = "<Open scratch's id>"; frame = "{{200, 200}, {340, 300}}";})'`.
Expected: `.trash/Old scratch.md` exists; the other three are still in the notes folder; `Open scratch.md` is in its
window. Close that window, wait for nothing (the next check is on the timer), then quit: it is still there, and goes
at the next launch. Then type in `Fresh scratch.md` in the sheet: after the save its `deletes:` is tomorrow.

- [ ] **Step 5: Commit**

```bash
git add App
git commit -m "feat(app): self-deleting notes go to the trash on their day, and an edit moves the day"
```

### Task 5: Part 1 checked, documented and installed

**Files:**
- Modify: `UITests/SheetFlowUITests.swift`
- Create: `docs/adr/0017-self-deleting-notes-and-reminders.md`
- Modify: `README.md`, `CHANGELOG.md`, `CLAUDE.md`, `docs/ARCHITECTURE.md`, `docs/audit/MANUAL-CHECKLIST.md`,
  `docs/superpowers/specs/2026-10-15-self-deleting-notes-and-reminders-design.md` (status)

- [ ] **Step 1: The UI test**

```swift
    /// Delete When Unused unfolds its choices in the More menu; one writes the period and the day into the note.
    @MainActor
    func testDeleteWhenUnusedWritesThePeriod() {
        let app = launchLeaf()
        let editor = showSheet(in: app)
        editor.typeText("Scratch\nline")
        app.buttons["moreButton"].click()
        let items = app.buttons.matching(identifier: "noteMenuItem")
        let item = items.matching(NSPredicate(format: "label == %@", "Delete When Unused")).firstMatch
        XCTAssertTrue(item.waitForExistence(timeout: 5), "the More menu offers it")
        item.click()
        let week = items.matching(NSPredicate(format: "label == %@", "After a Week")).firstMatch
        XCTAssertTrue(week.waitForExistence(timeout: 5), "its choices unfold under it")
        week.click()
        let notes = folder.appending(path: "notes")
        XCTAssertTrue(
            waitUntil {
                ((try? FileManager.default.contentsOfDirectory(at: notes, includingPropertiesForKeys: nil)) ?? [])
                    .filter { $0.pathExtension == "md" }
                    .contains { (try? String(contentsOf: $0, encoding: .utf8))?.contains("delete-after: 7\ndeletes: ") == true }
            }, "the note deletes itself after a week")
        app.terminate()
    }
```

Run it alone (quit the installed Leaf first; Automation Mode needs the owner):
`osascript -e 'tell application id "io.github.qarge.Leaf" to quit'` then
`xcodebuild -scheme Leaf -destination "platform=macOS,arch=$(uname -m)" -derivedDataPath build/DerivedData -only-testing:LeafUITests/SheetFlowUITests/testDeleteWhenUnusedWritesThePeriod test`
Expected: `** TEST SUCCEEDED **`.

- [ ] **Step 2: ADR-0017**

```markdown
# 17. Self-deleting notes and reminders keep their time in the note, and Leaf's own timer acts on it

Date: 2026-10-15. Status: accepted (the owner's choices of 2026-10-15).

## Context

The Stage 4 roadmap's self-deleting notes and checklist reminders both act at a time. The owner chose tidy scratch
notes that go to the trash after days without an edit, reminders written in the checklist line, a date written in the
note rather than the file's change time, and Leaf's own timer rather than notifications scheduled with the system.

## Decision

- A self-deleting note holds `delete-after: N` and `deletes: YYYY-MM-DD`, Leaf's own frontmatter keys. Leaf's editors
  move `deletes` to today + N on each save; choosing a period goes through `setOwnKey`, which keeps the file's
  modification date. A due note goes through `NoteStore.trashIfDue`, which reads the file again and moves it with
  `moveToTrash`. Putting it back renews its day.
- A reminder is `(@YYYY-MM-DD HH:mm)` in an unticked task item (Obsidian Reminder's form). `ReminderClock` reads them
  from the notes and shows each with `UNUserNotificationCenter` when its time comes, from a `Timer`; the time up to
  which reminders were shown is remembered, so those that came due while Leaf was not running show when it starts.

## Consequences

- An edit made in another app does not move a self-deleting note's day until Leaf next saves it.
- An old copy coming back (a backup, a sync) can carry a past day and goes to the trash, where it stays recoverable.
- Reminders show only while Leaf runs; those missed show at its next start.
```

(The reminder half is written now and checked against what Part 2 builds; if Part 2 stops, Task 6 removes it.)

- [ ] **Step 3: The other documents**

- `README.md`: the line "Encrypted notes with Touch ID, notes tied to an app or a website, checklist reminders,
  self-deleting notes" loses "self-deleting notes", and a checked line goes above it:
  `- [x] Self-deleting notes: a note goes to the trash after a day, a week or a month without an edit`.
- `CHANGELOG.md`, Added: "Delete When Unused, in a note's More menu, its right-click menu in the gallery and File: the
  note goes to the trash after a day, a week or a month without an edit, and can be put back from there. The gallery
  shows an hourglass beside it."
- `CLAUDE.md`, Status: a line for 2026-10-15 naming `SelfDelete`, `NoteStore.trashIfDue`/`setSelfDelete`,
  `trashSelfDeletedNotes`, `ActionMenu.Item.unfolds`, ADR-0017, and the rule "a new own key joins `NoteStore.ownKeys`".
- `docs/ARCHITECTURE.md`: where Leaf's own frontmatter keys are listed (search `ownKeys`), add `delete-after` and
  `deletes`.
- `docs/audit/MANUAL-CHECKLIST.md`: item 35, a note set to After a Day with its `deletes:` edited to yesterday in
  TextEdit goes to the trash within 30 minutes (or at the next launch), unless it is open or pinned.
- The spec's status line: "Part 1 built" and the date it is done.

- [ ] **Step 4: Checks, commit, install**

Run: `swift test`, `swift format lint --strict --recursive Sources Tests App UITests Package.swift`,
`scripts/check-headers.sh`, `scripts/check-translations.sh`, then
`xcodebuild -scheme Leaf -destination "platform=macOS,arch=$(uname -m)" -derivedDataPath build/DerivedData clean build`.
Expected: all green, 0 warnings.

```bash
git add UITests docs README.md CHANGELOG.md CLAUDE.md
git commit -m "docs: self-deleting notes, ADR-0017 and the manual check"
scripts/install.sh
```

---

## Part 2: checklist reminders

### Task 6: Spike — may Leaf show notifications? (throwaway)

**Files:** a temporary edit of `App/AppDelegate.swift`, reverted at the end of the task.

- [ ] **Step 1: Ask the owner first.** The permission macOS records is keyed by the bundle ID, which the Debug build
  shares with the installed Leaf; the owner will see the prompt and must click Allow.

- [ ] **Step 2: Temporary code** at the end of `applicationDidFinishLaunching`:

```swift
        #if DEBUG
            if UserDefaults.standard.bool(forKey: "notificationSpike") {
                Task {
                    let center = UNUserNotificationCenter.current()
                    do {
                        let granted = try await center.requestAuthorization(options: [.alert, .sound])
                        Log.app.notice("spike: granted \(granted, privacy: .public)")
                        let content = UNMutableNotificationContent()
                        content.title = "Leaf"
                        content.body = "A test notification from a Debug build"
                        try await center.add(UNNotificationRequest(identifier: "spike", content: content, trigger: nil))
                        Log.app.notice("spike: added")
                    } catch {
                        Log.app.error("spike: \(String(describing: error), privacy: .public)")
                    }
                }
            }
        #endif
```

with `import UserNotifications` at the top.

- [ ] **Step 3: Run it.** Build Debug; launch with the scratch folders and `-notificationSpike YES`; the owner clicks
  Allow. Read `log show --last 2m --predicate 'eventMessage CONTAINS "spike:"'`.
  Expected: "spike: granted true", "spike: added" and a banner.

- [ ] **Step 4: Revert.** `git checkout App/AppDelegate.swift`. Nothing is committed.

- [ ] **Step 5: Decide.** It worked: go on with Task 7. It did not: stop Part 2, remove the reminder half of
  ADR-0017 (commit `docs: reminders wait for notifications`), and bring the owner the error and the options.

### Task 7: Reminders in the parser (MarkdownEngine)

**Files:**
- Create: `Sources/MarkdownEngine/Reminders.swift`
- Modify: `Sources/MarkdownEngine/Syntax.swift` (`SpanKind.reminder`)
- Modify: `Sources/MarkdownEngine/MarkdownDocument.swift` (`spans(inLineAt:)`)
- Modify: `Sources/MarkdownEngine/HTMLRenderer.swift` (`wrap`)
- Test: `Tests/MarkdownEngineTests/ReminderTests.swift`, `PerformanceTests.swift`, `IncrementalTests.swift`

**Interfaces:**
- Produces: `ReminderTime(year:month:day:hour:minute:)`, `ReminderTime(_ date: Date, calendar: Calendar = .current)`,
  `ReminderTime.date(in: Calendar = .current) -> Date?`, `ReminderTime.text: String` (`2026-10-16 15:00`),
  `ReminderSyntax.defaultHour = 9`, `SpanKind.reminder(ReminderTime)`,
  `Reminder { line: Int; text: String; written: String; time: ReminderTime }`, `MarkdownDocument.reminders: [Reminder]`.

- [ ] **Step 1: Write the failing tests**

```swift
// SPDX-License-Identifier: PolyForm-Noncommercial-1.0.0
// Copyright (c) 2026 qarge

import Foundation
import Testing

@testable import MarkdownEngine

@Suite struct ReminderTests {
    let time = ReminderTime(year: 2026, month: 10, day: 16, hour: 15, minute: 0)

    func reminder(_ line: String) -> Pair? {
        spans(line).first { if case .reminder = $0.kind { true } else { false } }
    }

    @Test func anUntickedItemHasItsReminder() {
        #expect(reminder("- [ ] Call Anna (@2026-10-16 15:00)") == Pair(.reminder(time), "(@2026-10-16 15:00)"))
        #expect(
            reminder("- [ ] Call (@2026-10-16)")
                == Pair(.reminder(ReminderTime(year: 2026, month: 10, day: 16, hour: 9, minute: 0)), "(@2026-10-16)"))
        #expect(reminder("> - [ ] Quoted (@2026-10-16 15:00)") != nil, "review focus: a quoted item")
        #expect(reminder("\t- [ ] Nested (@2026-10-16 15:00)") != nil)
    }

    @Test(arguments: [
        "- [x] Done (@2026-10-16 15:00)", "Plain (@2026-10-16 15:00)", "- Bullet (@2026-10-16 15:00)",
        "- [ ] In `code (@2026-10-16 15:00)`", "- [ ] (@2026-13-01)", "- [ ] (@2026-10-16 24:00)",
        "- [ ] (@2026-10-16 9:00)", "- [ ] (@26-10-16)", "- [ ] (@2026-10-16 15:00", "- [ ] @2026-10-16",
    ])
    func noReminderHere(_ line: String) {
        #expect(reminder(line) == nil)
    }

    @Test func notInFencedCode() {
        let document = MarkdownDocument("```\n- [ ] x (@2026-10-16 15:00)\n```")
        #expect(document.reminders.isEmpty, "review focus: code is never a reminder")
    }

    @Test func theFirstOneCounts() {
        #expect(reminder("- [ ] Two (@2026-10-16 15:00) (@2026-10-17 15:00)")?.text == "(@2026-10-16 15:00)")
    }

    @Test func theListOfANote() {
        let document = MarkdownDocument("# Plans\n- [ ] Call Anna (@2026-10-16 15:00) today\n- [x] Old (@2026-10-01)\n")
        #expect(
            document.reminders == [
                Reminder(
                    line: 1, text: "Call Anna today", written: "- [ ] Call Anna (@2026-10-16 15:00) today", time: time)
            ])
    }

    @Test func times() {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "Europe/Berlin")!
        #expect(time.text == "2026-10-16 15:00")
        #expect(ReminderTime(time.date(in: calendar)!, calendar: calendar) == time)
        #expect(ReminderTime(year: 2026, month: 2, day: 30, hour: 9, minute: 0).date(in: calendar) == nil)
        // Review focus: 02:30 on the night Berlin's clocks skip from 02:00 to 03:00 still fires, at 03:30.
        let skipped = ReminderTime(year: 2026, month: 3, day: 29, hour: 2, minute: 30).date(in: calendar)
        #expect(skipped.map { calendar.component(.hour, from: $0) } == 3)
    }

    @Test func exportsKeepTheTextAsWritten() {
        #expect(MarkdownDocument("- [ ] Call (@2026-10-16 15:00)").htmlBody.contains("(@2026-10-16 15:00)"))
    }
}
```

Add to `PerformanceTests` (review focus: a line full of `(@`):

```swift
    /// Reminders are found after the inline parse, on checklist lines only: each `(@` is looked at once.
    @Test(arguments: ["(@", "(@2026-10-1", "(@2026-10-16 15:0", "`(@2026-10-16)`"])
    func checklistLineFullOfReminderOpenings(_ unit: String) {
        func fastest(_ length: Int) -> Duration {
            let line = "- [ ] " + String(repeating: unit, count: length / unit.utf16.count)
            return (0..<3).map { _ in
                ContinuousClock().measure { _ = MarkdownDocument(line).spans(inLineAt: 0) }
            }.min()!
        }
        let short = fastest(8_000)
        let long = fastest(32_000)
        print("MarkdownEngine, 32,000 × \(unit.debugDescription) in a checklist item: \(long)")
        #expect(long < .milliseconds(40) || long / short < 8, "\(unit): \(long), \(long / short) times 8,000")
    }
```

and to `IncrementalTests.randomEditsMatchAFreshParse`'s `pieces`: `"(@2026-10-16 15:00)", "(@"`.

- [ ] **Step 2: Run them to see them fail**

Run: `swift test --filter "ReminderTests|PerformanceTests|IncrementalTests"`
Expected: FAIL, "cannot find 'ReminderTime' in scope".

- [ ] **Step 3: The syntax**

`Sources/MarkdownEngine/Reminders.swift`:

```swift
// SPDX-License-Identifier: PolyForm-Noncommercial-1.0.0
// Copyright (c) 2026 qarge

import Foundation

/// A reminder's time as written in a checklist item, in local time. The parser keeps the numbers; the moment depends
/// on the time zone, so it is worked out when it is needed.
public struct ReminderTime: Hashable, Sendable {
    public let year: Int
    public let month: Int
    public let day: Int
    public let hour: Int
    public let minute: Int

    public init(year: Int, month: Int, day: Int, hour: Int, minute: Int) {
        (self.year, self.month, self.day, self.hour, self.minute) = (year, month, day, hour, minute)
    }

    /// The minute `date` falls in, in `calendar`.
    public init(_ date: Date, calendar: Calendar = .current) {
        let parts = calendar.dateComponents([.year, .month, .day, .hour, .minute], from: date)
        self.init(
            year: parts.year ?? 0, month: parts.month ?? 0, day: parts.day ?? 0, hour: parts.hour ?? 0,
            minute: parts.minute ?? 0)
    }

    /// The moment in `calendar`; nil for a day that does not exist, such as 30 February. A minute the clocks skip
    /// moves on with them, so the reminder still comes.
    public func date(in calendar: Calendar = .current) -> Date? {
        guard
            let date = calendar.date(
                from: DateComponents(year: year, month: month, day: day, hour: hour, minute: minute))
        else { return nil }
        let back = calendar.dateComponents([.year, .month, .day], from: date)
        return back.year == year && back.month == month && back.day == day ? date : nil
    }

    /// As a note holds it: `2026-10-16 15:00`.
    public var text: String { String(format: "%04d-%02d-%02d %02d:%02d", year, month, day, hour, minute) }
}

/// The shape of a reminder, `(@YYYY-MM-DD HH:mm)` or `(@YYYY-MM-DD)` (9:00), as Obsidian's Reminder plugin writes it.
/// The parser and the reminder list follow this one rule.
public enum ReminderSyntax {
    /// The hour of a reminder written without one.
    public static let defaultHour = 9

    /// The first reminder in `range` of `c` that does not touch `code` (inline code ranges, sorted). Each `(@` is
    /// looked at once, a fixed number of characters on, so a line full of them stays linear (PERF-1).
    static func first(in c: [UInt16], range: Range<Int>, avoiding code: [NSRange]) -> (
        range: NSRange, time: ReminderTime
    )? {
        var codeIndex = 0
        var i = range.lowerBound
        while i + 1 < range.upperBound {
            defer { i += 1 }
            guard c[i] == 0x28, c[i + 1] == 0x40, let (end, time) = parse(c, from: i + 2, limit: range.upperBound)
            else { continue }
            while codeIndex < code.count, NSMaxRange(code[codeIndex]) <= i { codeIndex += 1 }
            if codeIndex < code.count, code[codeIndex].location < end { continue }  // inside inline code
            return (NSRange(location: i, length: end - i), time)
        }
        return nil
    }

    /// `YYYY-MM-DD)` or `YYYY-MM-DD HH:mm)` at `start`: where it ends, after the `)`, and the time.
    private static func parse(_ c: [UInt16], from start: Int, limit: Int) -> (Int, ReminderTime)? {
        func number(_ at: Int, _ count: Int) -> Int? {
            guard at + count <= limit else { return nil }
            var value = 0
            for k in at..<(at + count) {
                guard (0x30...0x39).contains(c[k]) else { return nil }
                value = value * 10 + Int(c[k] - 0x30)
            }
            return value
        }
        func unit(_ at: Int, _ expected: UInt16) -> Bool { at < limit && c[at] == expected }
        guard let year = number(start, 4), unit(start + 4, 0x2D), let month = number(start + 5, 2),
            unit(start + 7, 0x2D), let day = number(start + 8, 2), (1...12).contains(month), (1...31).contains(day)
        else { return nil }
        if unit(start + 10, 0x29) {
            return (start + 11, ReminderTime(year: year, month: month, day: day, hour: defaultHour, minute: 0))
        }
        guard unit(start + 10, 0x20), let hour = number(start + 11, 2), unit(start + 13, 0x3A),
            let minute = number(start + 14, 2), unit(start + 16, 0x29), hour < 24, minute < 60
        else { return nil }
        return (start + 17, ReminderTime(year: year, month: month, day: day, hour: hour, minute: minute))
    }
}

/// An unticked checklist item's reminder.
public struct Reminder: Hashable, Sendable {
    /// The line it is on.
    public let line: Int
    /// The item's words, without the box and the reminder.
    public let text: String
    /// The whole line as written, to find it again.
    public let written: String
    public let time: ReminderTime

    public init(line: Int, text: String, written: String, time: ReminderTime) {
        (self.line, self.text, self.written, self.time) = (line, text, written, time)
    }
}

extension MarkdownDocument {
    /// The reminders of the unticked checklist items, top to bottom.
    public var reminders: [Reminder] {
        let all = string as NSString
        return (0..<lineCount).compactMap { index in
            let spans = spans(inLineAt: index)
            guard let marker = spans.first(where: { $0.kind == .taskMarker(checked: false) }),
                let span = spans.first(where: { if case .reminder = $0.kind { true } else { false } }),
                case .reminder(let time) = span.kind
            else { return nil }
            let content = all.substring(with: line(at: index).range) as NSString
            let start = NSMaxRange(marker.range)
            let before = content.substring(with: NSRange(location: start, length: span.range.location - start))
            let after = content.substring(from: NSMaxRange(span.range))
            let words = (before + " " + after).split(whereSeparator: \.isWhitespace).joined(separator: " ")
            return Reminder(line: index, text: words, written: content as String, time: time)
        }
    }
}
```

The line's `range` is in document coordinates; spans are relative to the line's start.

`Sources/MarkdownEngine/Syntax.swift`, `SpanKind`:

```swift
    /// A reminder in an unticked checklist item, `(@2026-10-16 15:00)`, parentheses included: exports keep the text
    /// as written, and the editor hides the parentheses itself.
    case reminder(ReminderTime)
```

`Sources/MarkdownEngine/MarkdownDocument.swift`, `spans(inLineAt:)`:

```swift
        if let inline = record.parsed.inlineRange, !inline.isEmpty {
            let characters = characters(of: record)
            let inlineSpans = InlineParser.parse(characters, range: inline)
            spans += inlineSpans
            // A reminder counts only in an unticked checklist item (the owner's design of 2026-10-15).
            if record.parsed.spans.contains(where: { $0.kind == .taskMarker(checked: false) }),
                let reminder = ReminderSyntax.first(
                    in: characters, range: inline,
                    avoiding: inlineSpans.filter { $0.kind == .code }.map(\.range).sorted { $0.location < $1.location })
            {
                spans.append(Span(.reminder(reminder.time), reminder.range))
            }
        }
```

`Sources/MarkdownEngine/HTMLRenderer.swift`, `wrap`: `case .reminder: return content` next to `.heading, …`.

- [ ] **Step 4: Run them to see them pass**

Run: `swift test --filter "ReminderTests|PerformanceTests|IncrementalTests|InlineTests|HTML"`
Expected: PASS. Then `swift test -c release -Xswiftc -enable-testing --filter PerformanceTests`: the new lines print
times far under 40 ms.

- [ ] **Step 5: Commit**

```bash
git add Sources/MarkdownEngine Tests/MarkdownEngineTests
git commit -m "feat(engine): reminders in unticked checklist items"
```

### Task 8: Remind Me and the pill (Editor)

**Files:**
- Modify: `Sources/Editor/ParagraphStyler.swift` (the pill)
- Create: `Sources/Editor/ReminderPreset.swift`
- Modify: `Sources/Editor/EditCommands.swift` (`remind`)
- Modify: `Sources/Editor/MarkdownEditor.swift` (`remind`, `reminderAtCaret`)
- Modify: `Sources/Editor/MarkdownTextView.swift` (`reminderMenu`, `performReminder`, validation, right-click)
- Test: `Tests/EditorTests/EditCommandsTests.swift`, `Tests/EditorTests/ReminderPresetTests.swift`

**Interfaces:**
- Consumes: Task 7's `ReminderTime`, `SpanKind.reminder`.
- Produces: `ReminderPreset: Int, CaseIterable` (`inAnHour = 0, thisEvening, tomorrowMorning, nextMonday`),
  `ReminderPreset.time(from: Date, calendar: Calendar = .current) -> ReminderTime?`,
  `MarkdownEditor.remind(_ preset: ReminderPreset?)`, `MarkdownEditor.reminderAtCaret: Bool?`,
  `MarkdownTextView.reminderMenu: NSMenuItem?`, `MarkdownTextView.performReminder(_:)` (tag: a preset's raw value,
  or -1 to remove).

- [ ] **Step 1: Write the failing tests**

In `EditCommandsTests`:

```swift
    static func remind(_ time: ReminderTime?) -> Command {
        { EditCommands.remind(time, text: $0, document: $1, selection: $2) }
    }

    @Test func remindMeWritesReplacesAndRemoves() {
        let time = ReminderTime(year: 2026, month: 10, day: 16, hour: 15, minute: 0)
        let later = ReminderTime(year: 2026, month: 10, day: 17, hour: 9, minute: 0)
        #expect(Self.run("- [ ] Call Anna‸", Self.remind(time)) == "- [ ] Call Anna‸ (@2026-10-16 15:00)")
        #expect(Self.run("- [ ] Call Anna  ‸", Self.remind(time)) == "- [ ] Call Anna‸ (@2026-10-16 15:00)")
        #expect(
            Self.run("- [ ] Ca‸ll (@2026-10-16 15:00)", Self.remind(later)) == "- [ ] Ca‸ll (@2026-10-17 09:00)")
        #expect(Self.run("- [ ] Call (@2026-10-16 15:00)‸", Self.remind(nil)) == "- [ ] Call‸")
        #expect(
            Self.run("> - [ ] Quoted‸", Self.remind(time)) == "> - [ ] Quoted‸ (@2026-10-16 15:00)",
            "review focus: a quoted item")
        #expect(Self.run("- [x] Done‸", Self.remind(time)) == nil)
        #expect(Self.run("Plain‸", Self.remind(time)) == nil)
    }
```

`Tests/EditorTests/ReminderPresetTests.swift`:

```swift
// SPDX-License-Identifier: PolyForm-Noncommercial-1.0.0
// Copyright (c) 2026 qarge

import Foundation
import MarkdownEngine
import Testing

@testable import Editor

@Suite struct ReminderPresetTests {
    let calendar: Calendar = {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "Europe/Moscow")!
        return calendar
    }()

    func at(_ day: Int, _ hour: Int, _ minute: Int = 0) -> Date {
        // 2026-10-15 is a Thursday.
        calendar.date(from: DateComponents(year: 2026, month: 10, day: day, hour: hour, minute: minute))!
    }

    func time(_ day: Int, _ hour: Int, _ minute: Int = 0) -> ReminderTime {
        ReminderTime(year: 2026, month: 10, day: day, hour: hour, minute: minute)
    }

    @Test func eachPresetFromAThursdayAfternoon() {
        let now = at(15, 14, 20)
        #expect(ReminderPreset.inAnHour.time(from: now, calendar: calendar) == time(15, 15, 20))
        #expect(ReminderPreset.thisEvening.time(from: now, calendar: calendar) == time(15, 18))
        #expect(ReminderPreset.tomorrowMorning.time(from: now, calendar: calendar) == time(16, 9))
        #expect(ReminderPreset.nextMonday.time(from: now, calendar: calendar) == time(19, 9))
    }

    @Test func thisEveningIsGoneFromSixOClock() {
        #expect(ReminderPreset.thisEvening.time(from: at(15, 18), calendar: calendar) == nil)
    }

    @Test func nextMondayIsNeverToday() {
        #expect(ReminderPreset.nextMonday.time(from: at(19, 7), calendar: calendar) == time(26, 9))
    }
}
```

- [ ] **Step 2: Run them to see them fail**

Run: `swift test --filter "EditCommandsTests|ReminderPresetTests"`
Expected: FAIL, "type 'EditCommands' has no member 'remind'".

- [ ] **Step 3: The presets, the command and the editor**

`Sources/Editor/ReminderPreset.swift`:

```swift
// SPDX-License-Identifier: PolyForm-Noncommercial-1.0.0
// Copyright (c) 2026 qarge

import Foundation
import MarkdownEngine

/// The times Remind Me offers (the owner's design of 2026-10-15). A menu item's tag is its raw value.
public enum ReminderPreset: Int, CaseIterable, Sendable {
    case inAnHour, thisEvening, tomorrowMorning, nextMonday

    /// When the reminder is for, seen from `now`; nil when the preset does not apply (This Evening from 18:00 on).
    public func time(from now: Date, calendar: Calendar = .current) -> ReminderTime? {
        let tomorrow = calendar.date(byAdding: .day, value: 1, to: calendar.startOfDay(for: now))!
        let date: Date? =
            switch self {
            case .inAnHour: calendar.date(byAdding: .hour, value: 1, to: now)
            case .thisEvening:
                calendar.component(.hour, from: now) < 18
                    ? calendar.date(bySettingHour: 18, minute: 0, second: 0, of: now) : nil
            case .tomorrowMorning:
                calendar.date(bySettingHour: ReminderSyntax.defaultHour, minute: 0, second: 0, of: tomorrow)
            case .nextMonday:
                calendar.nextDate(
                    after: tomorrow.addingTimeInterval(-1),
                    matching: DateComponents(hour: ReminderSyntax.defaultHour, minute: 0, weekday: 2),
                    matchingPolicy: .nextTime)
            }
        return date.map { ReminderTime($0, calendar: calendar) }
    }
}
```

`Sources/Editor/EditCommands.swift`, a new section:

```swift
    // MARK: Reminders

    /// Remind Me: writes `(@time)` at the end of the unticked checklist item at the caret, in place of the one it has,
    /// or takes it away (`time` nil). The caret stays where it was in the item's words. Nil outside such an item.
    static func remind(_ time: ReminderTime?, text: NSString, document: MarkdownDocument, selection: NSRange)
        -> TextEdit?
    {
        let line = document.line(at: document.lineIndex(containing: selection.location))
        let spans = document.spans(inLineAt: line.index)
        guard spans.contains(where: { $0.kind == .taskMarker(checked: false) }) else { return nil }
        let content = text.substring(with: line.range) as NSString
        var edited = content as String
        var caret = selection.location - line.range.location
        if let existing = spans.first(where: { if case .reminder = $0.kind { true } else { false } }) {
            var start = existing.range.location
            while start > 0, content.character(at: start - 1) == 0x20 { start -= 1 }  // the spaces before it go too
            edited = content.replacingCharacters(
                in: NSRange(location: start, length: NSMaxRange(existing.range) - start), with: "")
            if caret > start { caret = max(start, caret - (NSMaxRange(existing.range) - start)) }
        }
        while edited.hasSuffix(" ") { edited.removeLast() }
        caret = min(caret, (edited as NSString).length)
        if let time { edited += " (@" + time.text + ")" }
        return TextEdit(
            range: line.range, replacement: edited, selection: NSRange(location: line.range.location + caret, length: 0))
    }
```

`Sources/Editor/MarkdownEditor.swift`, next to `perform(_ action: TableAction)`:

```swift
    /// Remind Me on the checklist item at the caret: a preset's time, or no reminder (nil).
    public func remind(_ preset: ReminderPreset?) {
        let time = preset?.time(from: Date())
        guard preset == nil || time != nil else { return }
        _ = run { EditCommands.remind(time, text: $0, document: document, selection: $1) }
    }

    /// For Remind Me: whether the unticked checklist item at the caret has a reminder; nil outside such an item.
    public var reminderAtCaret: Bool? {
        guard storage.length > 0, textView.selectedRanges.count == 1 else { return nil }
        let spans = document.spans(inLineAt: document.lineIndex(containing: clamped(textView.selectedRange()).location))
        guard spans.contains(where: { $0.kind == .taskMarker(checked: false) }) else { return nil }
        return spans.contains { if case .reminder = $0.kind { true } else { false } }
    }
```

`Sources/Editor/MarkdownTextView.swift`:

```swift
    /// Remind Me, offered at the top of the right-click menu on an unticked checklist item: items calling
    /// `performReminder(_:)`, tagged with a `ReminderPreset`'s raw value, or -1 to take the reminder away. The app sets
    /// it, in its language.
    public var reminderMenu: NSMenuItem?

    @objc public func performReminder(_ sender: Any?) {
        guard let tag = (sender as? NSMenuItem)?.tag else { return }
        editor?.remind(tag < 0 ? nil : ReminderPreset(rawValue: tag))
    }
```

in `validateUserInterfaceItem`:

```swift
        case #selector(performReminder(_:)):
            guard isEditable, let menuItem = item as? NSMenuItem, let has = editor?.reminderAtCaret else { return false }
            guard menuItem.tag >= 0 else { return has }
            let applies = ReminderPreset(rawValue: menuItem.tag)?.time(from: Date()) != nil
            menuItem.isHidden = !applies  // This Evening, from 18:00 on
            return applies
```

and in `menu(for:)`, after the table's item:

```swift
        if let reminderMenu, editor?.reminderAtCaret != nil, let item = reminderMenu.copy() as? NSMenuItem {
            top.append(item)
        }
```

- [ ] **Step 4: The pill**

`Sources/Editor/ParagraphStyler.swift`, in the span switch (it is exhaustive, so the build asks for it):

```swift
            case .reminder(let time):
                // A pill like a tag's, red once its time has passed while the item is open; off the caret line the
                // parentheses step aside as markup does, the `@` staying as its sign.
                let color = (time.date().map { $0 <= Date() } ?? false) ? NSColor.systemRed : NSColor.systemOrange
                add([.foregroundColor: color, .backgroundColor: color.withAlphaComponent(0.12)], range)
                if !active {
                    add(hidden, NSRange(location: range.location, length: 1))
                    add(hidden, NSRange(location: NSMaxRange(range) - 1, length: 1))
                }
```

- [ ] **Step 5: Run the tests**

Run: `swift test --filter "EditCommandsTests|ReminderPresetTests|EditorTests"`
Expected: PASS.

- [ ] **Step 6: Commit**

```bash
git add Sources/Editor Tests/EditorTests
git commit -m "feat(editor): Remind Me on a checklist item, its reminder drawn as a pill"
```

### Task 9: The reminder clock and its notifications (App)

**Files:**
- Create: `App/ReminderClock.swift`
- Modify: `App/AppDelegate.swift` (`Preferences.remindersCheckedUpTo`, Format → Remind Me, the notification delegate)
- Modify: `App/SheetController.swift` (`reminders`, the text view's menu), `App/SheetController+Notes.swift` (start,
  refresh on changes), `App/StickyNoteWindow.swift` (the text view's menu)
- Modify: `App/SheetController+Links.swift` (`openReminder`)
- Modify: `App/Localizable.xcstrings`

**Interfaces:**
- Consumes: `MarkdownDocument.reminders`, `ReminderTime.date(in:)`, `MarkdownTextView.reminderMenu`,
  `MarkdownTextView.performReminder(_:)`, `ReminderPreset`, `NoteStore.allSummaries()`, `NoteStore.url(forNoteID:)`,
  `SheetController.open(_:selectingMatchOf:)`.
- Produces: `ReminderClock.menuItem() -> NSMenuItem`, `ReminderClock.start(with: [NoteSummary])`,
  `ReminderClock.refresh(from: NoteStore)`, `SheetController.reminders: ReminderClock`,
  `SheetController.openReminder(noteID: UUID?, path: String?, line: String?) async`.

- [ ] **Step 1: `ReminderClock`**

```swift
// SPDX-License-Identifier: PolyForm-Noncommercial-1.0.0
// Copyright (c) 2026 qarge

import AppKit
import Editor
import LeafCore
import MarkdownEngine
import UserNotifications

/// Checklist reminders (ADR-0017): Leaf's own timer shows each as a notification when its time comes. They are read
/// from the notes; `remindersCheckedUpTo` remembers up to when they were shown, so those that came due while Leaf was
/// quit show when it starts, none shows twice, and one already past when Leaf first reads it never shows.
@MainActor
final class ReminderClock {
    private struct Due {
        let noteID: UUID?
        let path: String
        let noteTitle: String
        let reminder: Reminder
        let date: Date
    }

    private var reminders: [Due] = []
    private var timer: Timer?
    private var pending: Task<Void, Never>?
    private var askedForPermission = false

    /// Remind Me: Format in the menu bar, and at the top of the right-click menu on a checklist item.
    static func menuItem() -> NSMenuItem {
        let menu = NSMenu(title: String(localized: "Remind Me"))
        for (title, preset) in [
            (String(localized: "In an Hour"), ReminderPreset.inAnHour),
            (String(localized: "This Evening (18:00)"), .thisEvening),
            (String(localized: "Tomorrow Morning (9:00)"), .tomorrowMorning),
            (String(localized: "Next Monday (9:00)"), .nextMonday),
        ] {
            menu.addItem(withTitle: title, action: #selector(MarkdownTextView.performReminder(_:)), keyEquivalent: "")
                .tag = preset.rawValue
        }
        menu.addItem(.separator())
        menu.addItem(
            withTitle: String(localized: "Remove Reminder"), action: #selector(MarkdownTextView.performReminder(_:)),
            keyEquivalent: ""
        ).tag = -1
        let item = NSMenuItem(title: String(localized: "Remind Me"), action: nil, keyEquivalent: "")
        item.image = NSImage(systemSymbolName: "bell", accessibilityDescription: nil)
        item.submenu = menu
        return item
    }

    /// At launch: the notes' reminders, then those that came due since Leaf last checked.
    func start(with summaries: [NoteSummary]) {
        load(summaries)
        check()
    }

    /// After any change in the notes folder, Leaf's own saves included, a moment after the last one (as Spotlight
    /// does): what was due is shown first, so a time already past in the new text never fires.
    func refresh(from store: NoteStore) {
        pending?.cancel()
        pending = Task {
            try? await Task.sleep(for: .seconds(1))
            guard !Task.isCancelled else { return }
            let summaries = await store.allSummaries()
            guard !Task.isCancelled else { return }
            check()
            load(summaries)
            arm()
        }
    }

    private func load(_ summaries: [NoteSummary]) {
        reminders = summaries.filter { $0.body.contains("(@") }.flatMap { summary in
            MarkdownDocument(summary.body).reminders.compactMap { reminder in
                reminder.time.date().map {
                    Due(
                        noteID: summary.noteID, path: summary.url.path, noteTitle: summary.title, reminder: reminder,
                        date: $0)
                }
            }
        }
        if !reminders.isEmpty { askForPermission() }
    }

    /// Shows every reminder due after the remembered time and up to now, then remembers now.
    private func check(now: Date = Date()) {
        let since = Preferences.store.object(forKey: Preferences.remindersCheckedUpTo) as? Date ?? now
        for due in reminders where due.date > since && due.date <= now { notify(due) }
        Preferences.store.set(now, forKey: Preferences.remindersCheckedUpTo)
        arm()
    }

    private func arm() {
        timer?.invalidate()
        timer = nil
        let since = Preferences.store.object(forKey: Preferences.remindersCheckedUpTo) as? Date ?? Date()
        guard let next = reminders.map(\.date).filter({ $0 > since }).min() else { return }
        timer = Timer.scheduledTimer(withTimeInterval: max(1, next.timeIntervalSinceNow), repeats: false) {
            [weak self] _ in
            MainActor.assumeIsolated { self?.check() }
        }
    }

    private func notify(_ due: Due) {
        // Testing runs share the bundle ID, and with it the notification settings, with the installed Leaf.
        guard !Preferences.isTestingRun else {
            return Log.app.notice("Reminder due (testing run, not shown)")
        }
        let content = UNMutableNotificationContent()
        content.title = due.reminder.text.isEmpty ? due.noteTitle : due.reminder.text
        content.body = due.reminder.text.isEmpty ? "" : due.noteTitle
        content.sound = .default
        var info: [String: String] = ["path": due.path, "line": due.reminder.written]
        info["noteID"] = due.noteID?.uuidString
        content.userInfo = info
        UNUserNotificationCenter.current().add(
            UNNotificationRequest(identifier: UUID().uuidString, content: content, trigger: nil)
        ) { error in
            if let error { Log.app.error("Could not show a reminder: \(error.localizedDescription, privacy: .public)") }
        }
    }

    private func askForPermission() {
        guard !askedForPermission, !Preferences.isTestingRun else { return }
        askedForPermission = true
        UNUserNotificationCenter.current().requestAuthorization(options: [.alert, .sound]) { _, error in
            if let error {
                Log.app.error("Notifications were not allowed: \(error.localizedDescription, privacy: .public)")
            }
        }
    }
}
```

- [ ] **Step 2: Wiring**

`App/AppDelegate.swift`, in `Preferences`:

```swift
    /// Reminders due up to this moment have been shown (`ReminderClock`).
    static let remindersCheckedUpTo = "remindersCheckedUpTo"
```

next to `formatMenu.addItem(TableControls.menuItem())`: `formatMenu.addItem(ReminderClock.menuItem())`.

In `applicationDidFinishLaunching`, before the notes folder opens:
`if !Preferences.isTestingRun { UNUserNotificationCenter.current().delegate = self }`, and:

```swift
extension AppDelegate: UNUserNotificationCenterDelegate {
    /// Shown even while Leaf is in front, which the sheet never makes it.
    nonisolated func userNotificationCenter(
        _ center: UNUserNotificationCenter, willPresent notification: UNNotification
    ) async -> UNNotificationPresentationOptions {
        [.banner, .sound]
    }

    /// A click on a reminder: the sheet shows its note, the item's line chosen.
    nonisolated func userNotificationCenter(
        _ center: UNUserNotificationCenter, didReceive response: UNNotificationResponse
    ) async {
        let info = response.notification.request.content.userInfo
        let noteID = (info["noteID"] as? String).flatMap(UUID.init(uuidString:))
        let path = info["path"] as? String
        let line = info["line"] as? String
        await sheet.openReminder(noteID: noteID, path: path, line: line)
    }
}
```

`sheet` is a `let` of a main-actor class, so the `await` hops to the main actor. Add `import UserNotifications` to
`AppDelegate.swift`.

`App/SheetController.swift`: a stored property `let reminders = ReminderClock()`, and after the editor is made,
`editor.textView.reminderMenu = ReminderClock.menuItem()`. `App/StickyNoteWindow.swift`: the same line after
`TableControls` is made.

`App/SheetController+Notes.swift`: after `await trashSelfDeletedNotes()` at the folder opening,
`reminders.start(with: await store.allSummaries())`; in `handleExternalChanges`, after the Spotlight refresh,
`if let store { reminders.refresh(from: store) }`.

`App/SheetController+Links.swift`:

```swift
    /// A click on a reminder's notification: the sheet shows its note with the item's line chosen. The note is found
    /// by its id, else where it was.
    func openReminder(noteID: UUID?, path: String?, line: String?) async {
        guard let store else { return }
        var url = path.map { URL(filePath: $0) }
        if let noteID, let found = await store.url(forNoteID: noteID) { url = found }
        guard let url, FileManager.default.fileExists(atPath: url.path) else { return NSSound.beep() }
        await open(url, selectingMatchOf: line)
    }
```

`open(_:selectingMatchOf:)` ends in `present(.editor)`, which brings a hidden sheet up (as `leaf:` links rely on).

- [ ] **Step 3: Strings**

```bash
python3 - <<'EOF'
import json
p = "App/Localizable.xcstrings"
d = json.load(open(p))
for key, ru in [
    ("Remind Me", "Напомнить"), ("In an Hour", "Через час"), ("This Evening (18:00)", "Сегодня вечером (18:00)"),
    ("Tomorrow Morning (9:00)", "Завтра утром (9:00)"), ("Next Monday (9:00)", "В понедельник (9:00)"),
    ("Remove Reminder", "Убрать напоминание"),
]:
    if key not in d["strings"]:
        d["strings"][key] = {"localizations": {"ru": {"stringUnit": {"state": "translated", "value": ru}}}}
open(p, "w").write(json.dumps(d, ensure_ascii=False, indent=2, sort_keys=True) + "\n")
EOF
```

- [ ] **Step 4: Build and check in a Debug run**

Build Debug (Task 3's command). With the scratch folders, a note `- [ ] Call Anna` in the sheet: right-click its line →
Remind Me → In an Hour writes `(@…)` and the line shows an orange pill with `@…` off the caret line. The log says
"Reminder due (testing run, not shown)" when a reminder written one minute ahead comes due (testing runs never show
notifications). The notification itself is checked after `scripts/install.sh` in Task 10, with the owner.

- [ ] **Step 5: Commit**

```bash
git add App
git commit -m "feat(app): checklist reminders come as notifications, from Leaf's own timer"
```

### Task 10: Part 2 checked, documented and installed

**Files:**
- Modify: `UITests/SheetFlowUITests.swift`
- Modify: `README.md`, `CHANGELOG.md`, `CLAUDE.md`, `docs/ARCHITECTURE.md`, `docs/adr/0017-…`,
  `docs/audit/MANUAL-CHECKLIST.md`, the spec's status line

- [ ] **Step 1: The UI test**

```swift
    /// Remind Me in the right-click menu writes the reminder at the end of the checklist item.
    @MainActor
    func testRemindMeWritesTheReminder() {
        let app = launchLeaf()
        let editor = showSheet(in: app)
        editor.typeText("- [ ] Call Anna")
        editor.rightClick()
        let remind = app.menuItems["Remind Me"]
        XCTAssertTrue(remind.waitForExistence(timeout: 5), "a checklist item offers Remind Me")
        remind.hover()
        app.menuItems["Tomorrow Morning (9:00)"].click()
        let tomorrow = Calendar.current.date(byAdding: .day, value: 1, to: Date())!
        let day = tomorrow.formatted(.iso8601.year().month().day().dateSeparator(.dash))
        XCTAssertTrue(
            waitUntil { (editor.value as? String) == "- [ ] Call Anna (@\(day) 09:00)" }, "\(editor.value ?? "")")
        app.terminate()
    }
```

Run it alone as in Task 5. Expected: `** TEST SUCCEEDED **`.

- [ ] **Step 2: Documents**

- `README.md`: "checklist reminders" leaves the open line; a checked line:
  `- [x] Checklist reminders: \`(@2026-10-16 15:00)\` in an item, set from Remind Me, shown as a notification`.
- `CHANGELOG.md`, Added: "Checklist reminders. Right-click a checklist item → Remind Me (in an hour, this evening,
  tomorrow morning, next Monday), or write `(@2026-10-16 15:00)` in it; Leaf shows a notification then, and one that
  came due while Leaf was quit when it starts. A click opens the note at the item."
- `CLAUDE.md`, Status: `ReminderSyntax`, `SpanKind.reminder`, `ReminderClock`, `remindersCheckedUpTo`; the rule
  "testing runs never call `UNUserNotificationCenter`".
- `docs/ARCHITECTURE.md`, the dialect: reminders, and that their parentheses are text in exports.
- ADR-0017: checked against what was built.
- `docs/audit/MANUAL-CHECKLIST.md`, item 36: after `scripts/install.sh`, a reminder one minute ahead shows a banner;
  a click opens the note at the item; quit Leaf, let a reminder come due, start Leaf: it shows then.

- [ ] **Step 3: Checks, commit, install**

The same checks as Task 5, Step 4, then:

```bash
git add UITests docs README.md CHANGELOG.md CLAUDE.md
git commit -m "docs: checklist reminders, their manual check"
scripts/install.sh
```
