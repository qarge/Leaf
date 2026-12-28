# ADR-0005: Plain Markdown files, frontmatter, journaled safe saves

**Status:** Accepted, 2026-09-16

## Context
Data safety is the top priority. Notes must be ordinary `.md` files in a folder the user chooses, possibly in iCloud Drive or Dropbox, and every index must be rebuildable from those files. Leaf needs per-note metadata (identity, creation date, pinned state, color, archived state) that survives renames in Finder and syncing between Macs.

## Decision

**Metadata in frontmatter, always.**
- `id` (UUID) and `created` (ISO 8601) are always present. `pinned`, `color` and `archived` are written only when they differ from their defaults.
- Only flat `key: value` lines are interpreted. All other frontmatter lines and the whole body are preserved byte for byte.
- Leaf adds frontmatter to a file it did not create only when the user first edits that file.
- We rejected a sidecar metadata file: it gets out of sync on external renames and conflicts when synced.

**File name follows the title.**
- The title is the first non-empty line without Markdown markers. Renames happen when the sheet hides or the user switches notes, through `NSFileCoordinator`.
- Names are sanitized (`/`, `:`, a leading `.`), NFC-normalized and limited to 255 UTF-8 bytes. Collisions get ` 2`, ` 3` and so on appended.
- Links and history refer to `id`, never to the path.
- A note renamed or moved outside Leaf is followed (2026-12-27): when no file is at a known note's path, the store looks for its `id` in the notes folder, the notebooks and every archive before it writes, and saves, renames and recovers it there. The very file Leaf read or wrote last (its number on the disk and its creation date) is followed whatever was written in it since: the save merges, or refuses plain text for a note sealed there, as if the file had not moved. Any other file is known by the `id`. A copy has the same `id` and may be older, so such a file must hold the bytes Leaf read or wrote last, or, when both are plain text, the same lines, or, when it was modified later than the note's file too, every line of them in the same order (Leaf's own keys are not counted: a pin set on another Mac keeps the file's date), and it must delete itself no sooner than the note: a copy from before the note was edited, or from before Delete When Unused was changed, would take what is typed now into the trash; of several such files, and of two hard links, one that kept the note's file name comes first, unless it is older than the note and differs only in Leaf's own keys, as an old copy does; a plain note is never followed into another file that is sealed, nor the other way round. Recovery knows only the hash and takes equal bytes alone. A note in the trash is never followed, and neither is an iCloud placeholder; a note found nowhere, or replaced elsewhere by a new file that lost or changed a line, is written again at its old place, so no text is lost. A copy edited after the note's last save that still holds its every line cannot be told from the note: it is followed, and the merge loses nothing. Where a sync delivers a rename as a deletion and a later new file, a save in between still writes the old name.
- A number at the end of a file name counts as Leaf's own (` 2`) until the title is edited: then "Budget 2025" made "Budget" renames the file.

**Save pipeline.** `NoteStore` is an actor running on its own serial queue.
1. Write a recovery journal entry (JSON with the URL, the text and the base hash) to `~/Library/Application Support/Leaf/Recovery/`. This folder is local and never synced.
2. Coordinated write (`NSFileCoordinator`, `.forReplacing`):
   - if the bytes on disk differ from the last known base (SHA-256), copy them to `<name> (conflict YYYY-MM-DD HH.mm).md` with a new `id`;
   - write the new bytes to a temp file in the item-replacement directory, call `F_FULLFSYNC`, then `FileManager.replaceItemAt`.
3. Record the new base and delete the journal entry.

**Autosave.** Save 300 ms after the last change, or at most 2 s after the first unsaved change during continuous typing. A forced flush happens when the sheet hides, when the user switches notes, on sleep and on quit. Sudden termination is disabled while changes are unsaved.

**Recovery on launch.** Each journal entry is replayed:
- if the file already has the journaled text, the entry is dropped;
- if the file is unchanged since the entry's base, or missing, the text is written back;
- otherwise the journaled text becomes a conflict copy.

**Conflict rule.** Changes made on both sides are merged line by line against the last version Leaf read or wrote (Stage 3, 2026-09-18), Delete When Unused's two lines by a rule of their own ([ADR-0017](0017-self-deleting-notes-and-reminders.md)). When both changed the same lines, the version the user is looking at stays in place, and the other one becomes a copy. Nothing is discarded silently.

**iCloud's own conflicts** (2026-12-27). iCloud keeps the losing version of a file two Macs changed at once out of sight (`NSFileVersion`). When a note is opened or read again, each unresolved version is written as a conflict copy first and only then marked resolved; one that cannot be written waits for the next reading, and so does one of a note in the trash, until the note is back. A version iCloud lists again gets another copy only when its first one is gone from its place. Two Macs may each write a copy. A note nobody opens keeps its conflict, and a picture named only in that version is not seen by the check that removes pictures.

## Consequences
- Every save costs two synchronous flushes to disk. The debounce keeps this off the typing path, and the work runs on the store's own queue.
- Deleting the journal entry after the rename assumes APFS persists metadata operations in order. This is a documented assumption rather than a tested guarantee; a directory `fsync` can be added if it proves wrong.
- Files that are not valid UTF-8 are opened read-only, so decoding never loses bytes.
- The trash (Stage 3) is a hidden `.trash` folder inside the notes folder, so it syncs with the notes. Version history was built in Stage 3 and then removed at the owner's request (2026-09-19): the trash, conflict copies and the merge keep text safe without it.
