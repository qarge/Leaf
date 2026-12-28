# ADR-0017: Self-deleting notes and reminders keep their time in the note, and Leaf's own timer acts on it

**Status:** Accepted, 2026-10-15. The owner's choices of 2026-10-15; design in
`docs/superpowers/specs/2026-10-15-self-deleting-notes-and-reminders-design.md`.

## Context
The Stage 4 roadmap's self-deleting notes and checklist reminders both act at a time. The owner chose tidy scratch
notes that go to the trash after days without an edit (not sensitive text deleted for good), reminders written in the
checklist line, a date written in the note rather than the file's change time, and Leaf's own timer rather than
notifications scheduled with the system.

## Decision
- A self-deleting note holds `delete-after: N` and `deletes: YYYY-MM-DD`, Leaf's own frontmatter keys
  (`NoteStore.ownKeys`; rules in `SelfDelete`). The editors move `deletes` to today + N on each save
  (`Note.renewSelfDelete`); choosing a period goes through `setOwnKey`'s path, which keeps the file's modification
  date. A due note leaves through `NoteStore.trashIfDue`, which reads the file again and moves it with `moveToTrash`;
  a pinned note, a note open in the sheet or its own window or on its way there, and every archive, the one in use and
  those chosen before it, are left (a folder that is or holds the notes folder archives nothing in there). Putting a
  note back from the trash renews its day; a conflict copy loses both keys, so it is kept for good. The check runs
  when the notes folder opens, every 30 minutes and when the Mac wakes.
- Two Macs that edit such a note on different days both write its day, which is no conflict (2026-12-28): a merge
  settles the two keys first (`SelfDelete.settled`). A period changed on one side only stands, Never included, and its
  days count from the later of the two last edits: a short period chosen on the other Mac days ago does not take what
  was typed here today. Two different new periods are a conflict, and both versions are kept. A line a person
  wrote themselves is left to the merge by lines.
- A reminder is `(@YYYY-MM-DD HH:mm)` in an unticked task item (Obsidian Reminder's form). Leaf reads the reminders
  from the notes and shows each as a notification when its time comes, from a `Timer`; the time up to which reminders
  were shown is remembered (`Reminder.isDue`), so those that came due while Leaf was not running show when it starts.
  A timer stands still while the Mac sleeps, so the reminders are looked at again on waking and when the clock or the
  time zone changes. A click on a notification opens the note with the item's line chosen, found by its whole text
  (`FindMatches.line`), and waits for the notes folder when it starts Leaf.

## Consequences
- An edit made in another app does not move a self-deleting note's day until Leaf next saves it.
- An old copy coming back (a backup, a sync) can carry a past day and goes to the trash, where it stays recoverable.
- Reminders show only while Leaf runs; those missed show at its next start.
- An ad-hoc signed Leaf gets no notification prompt from macOS: requesting authorization fails at once until
  notifications are turned on for Leaf in System Settings → Notifications (the spike of 2026-10-15). Leaf says so
  once per run. A Developer ID build should get the usual prompt.
