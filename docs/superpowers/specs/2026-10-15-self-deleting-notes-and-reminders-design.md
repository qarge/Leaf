# Self-deleting notes and checklist reminders: design

Date: 2026-10-15. Status: approved by the owner on 2026-10-15; Part 1 and Part 2 built 2026-10-15; the changes made while planning are marked
"(planning)". Plan: `docs/superpowers/plans/2026-10-15-self-deleting-notes-and-reminders.md`.

The Stage 4 roadmap item "checklist reminders, self-deleting notes", chosen by the owner on 2026-10-15. Two
features that share nothing but the need to act at a time; they are built in that order, self-deleting notes first.

## The owner's decisions

| Question | Answer |
|---|---|
| What self-deleting notes are for | Tidy scratch notes: they go to the trash, where they can be put back (not sensitive text deleted for good) |
| When a note goes | After a number of days without an edit; the clock restarts with each edit |
| Where the clock lives | A date written in the note, moved forward on edits (not the file's change time) |
| Where a reminder lives | In the checklist line, as text: `(@2026-10-16 15:00)`, Obsidian Reminder's form |
| What fires reminders | Leaf's own timer (not the system's scheduled notifications) |

## Part 1: self-deleting notes

### In the file

Two of Leaf's own frontmatter keys, added to `NoteStore.ownKeys` (so a note holding only them is still blank under
storage invariant 5):

```
---
delete-after: 7
deletes: 2026-10-22
---
```

- `delete-after` is the choice, in whole days: 1, 7 or 30 from the menu; any positive number written by hand works.
- `deletes` is a local calendar date, `YYYY-MM-DD`. The note goes at the first check on or after that day.
- `deletes` without a valid `delete-after` is left alone: the note never goes. Leaf never deletes on a key it did
  not write the pair for, and a malformed value means "keep".

### The clock

- When Leaf saves an edit to a note that has `delete-after: N`, it sets `deletes` to today + N days. Only the editors'
  saves do this (the sheet's autosave and a note window's); `setPinned`, `setColor` and other own-key changes do not
  count as edits. The line changes at most once a day, since the date only moves when the day does.
- An edit made in another app does not move the date until Leaf next saves the note.
- Choosing a period writes both keys (today + N); choosing Never removes both.
- Putting a note back from the trash moves `deletes` forward (today + N), so it is not trashed again at once. A note
  Leaf cannot read as text is put back as it is (the audit's rule that a move out of the trash never needs the text);
  it has no date Leaf could act on anyway.

### The check

`SelfDelete` (LeafCore, pure): given a note's text and today's date, whether it is due. The app runs the check:

- when the notes folder opens (next to the trash clean-up that already runs then);
- every 30 minutes, on the timer backups already use;
- when the Mac wakes (`NSWorkspace.didWakeNotification`).

A due note goes through `NoteStore.moveToTrash`, like a note deleted by hand: it keeps its notebook's stack and can
be put back for the trash's usual time.

Never moved by the check:

- a note open in the sheet or in its own window (it waits for a check after it is closed);
- a pinned note;
- anything in the archive or already in the trash (the check reads the notes and notebooks only).

### In the sheet

- **Delete When Unused** in a note's More menu, its right-click menu in the gallery and File. (planning, the owner's
  choice) Its choices unfold under it inside the menu, as the trash's row unfolds Restore and Empty: Never, After a
  Day, After a Week, After a Month, the current one checked, and the date under the item's name ("Goes to the trash
  on 22 October"). A card over the note would have needed a second host. A change goes through `setOwnKey` (the file keeps its modification
  date); a note open in its own window changes through `StickyNoteWindow.change`, as pins and colours do.
- In the gallery, an hourglass beside the pin and the colour label. VoiceOver hears it in the tile's value:
  "Goes to the trash on 22 October".
- English and Russian strings.

### Risk

An old copy of a note that comes back (a backup restored, a sync) can carry a date already past and goes to the
trash at the next check. The trash keeps it, so nothing is lost; this is accepted.

## Part 2: checklist reminders

### In the text

- `(@YYYY-MM-DD HH:mm)` or `(@YYYY-MM-DD)` (9:00) anywhere in an unticked task item, `- [ ] Call Anna (@2026-10-16
  15:00)`. Local time. 24-hour `HH:mm` only.
- Anywhere else (a plain line, a ticked item, a code block) it is ordinary text.
- One rule, `ReminderSyntax` in MarkdownEngine, used by the parser and by the reminder list, as `TagSyntax` is for
  tags.

### In the editor

- The parser gives the reminder a span of its own (`SpanKind.reminder(ReminderTime)`) over the whole `(@…)`. (planning)
  Its parentheses are not syntax spans, which exports drop: the editor hides them itself.
- (planning) Off the caret line it is drawn as an orange pill holding `@2026-10-16 15:00`, its parentheses hidden;
  red once the time has passed while the item is unticked. Words such as "Tomorrow 15:00" and a bell would need a
  drawn widget, since the live preview only styles the text that is there. On the caret line the text shows as
  written.
- `PerformanceTests.pathologicalLine` gets a reminder case (PERF-1 rule), and the incremental-vs-fresh equivalence test
  stays green.
- HTML and rich text exports keep the text as written.

### Setting a reminder

- Right-click a checklist line → **Remind Me**: In an Hour, This Evening (18:00), Tomorrow Morning (9:00), Next Monday
  (9:00), and Remove Reminder when the line has one. The same items in Format in the menu bar. They write or replace
  the `(@…)` text at the line's end through `EditCommands`, as one undoable edit. Any other time: edit the text.
- "This Evening" is offered only before 18:00.

### The list and the timer

- `Reminders` (MarkdownEngine, pure): the reminders in a note's body, each with its line, its text without the marker
  and the reminder, and its date. Built on `MarkdownDocument`, so it agrees with what the editor shows.
- `ReminderClock` (App): keeps every note's reminders in memory, read from the note summaries Leaf already scans when
  the folder opens, and read again a second after any change in the notes folder (`FolderWatcher` reports Leaf's own
  saves too). One `Timer` for the next reminder, re-armed when the list changes. (planning) No separate check on
  wake: a timer whose time passed during sleep fires when the Mac wakes.
- Leaf remembers in its settings (`remindersCheckedUpTo`) the time up to which reminders were shown. Each check shows
  every reminder due after that time and up to now, then moves it. So reminders that came due while Leaf was quit or
  the Mac slept appear when Leaf next runs, and a time written in the past never fires. With no remembered time (the
  first run), it starts at now: nothing already past fires.
- Not counted: ticked items, notes in the trash and the archive.

### The notification

- A macOS notification (`UNUserNotificationCenter`, delivered at once): the item's text as the title, the note's title
  under it.
- A click opens the sheet on that note with that line chosen (the note found by its `id`, else by its path; the line
  by its text, through `open(_:selectingMatchOf:)`). (planning) No fallback to the line's number.
- Permission is asked the first time a reminder is set from the menu, or found when Leaf starts.
- **Spike first.** Leaf is not signed with a Developer ID. The first step of the plan checks that macOS lets it ask for
  and show notifications. If it does not, work on Part 2 stops and the owner chooses what to do.

### Left out

Done and Snooze buttons on the notification, repeating reminders, and a date picker (presets and the text cover it).

## Testing

- Swift Testing, before → after: `SelfDelete` (renewal, due on the day, malformed keys keep the note, pinned and
  open notes are left), `ReminderSyntax` (both forms, bad dates and times, only in unticked task items, not in code),
  `Reminders` on whole notes, the due window (after the remembered time, up to now), the Remind Me edits.
- `NoteStore`: the check moves a due note to the trash and leaves the rest; putting it back moves its date.
- A UI test for the Delete When Unused card and for Remind Me writing the text. Notifications are checked by hand
  (manual checklist).
- Debug runs with scratch folders; nothing touches the owner's notes or settings.

## Documents to update

README roadmap, CHANGELOG, CLAUDE.md, ARCHITECTURE (the dialect gains the reminder; Leaf's own keys), an ADR for the
two clocks (a date in the note, Leaf's own timer) and the manual checklist.
