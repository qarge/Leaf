# ADR-0015: Pictures are plain files that go with the last note linking to them

**Status:** Accepted, 2026-10-06. The owner chose the cleanup rule.

## Context
Pasted and dropped pictures are written into `attachments/` inside the notes folder and linked from the note as
`![alt](attachments/Name.png)`, relative to the notes folder. Nothing recorded which note a picture belonged to, so
deleting a note forever left its pictures behind for good. The owner asked for attachments that work like
Obsidian's: ordinary files in one clear place, whose link to their notes is tracked, cleaned up when appropriate.

## Decision
- **Where.** One folder, `attachments/` at the top of the notes folder, as before: it syncs with the notes, any
  Markdown app (Obsidian included, as a vault-absolute path) reads the links, and a backup copies it with the notes.
- **Who owns a picture.** The links themselves, read from the files whenever it matters. There is no index or
  manifest to drift out of step with the notes (storage invariant 1: the `.md` files are the truth). A picture
  belongs to every file that names it.
- **When it goes.** When notes are deleted forever — Delete Forever, a stack deleted, Empty Trash, the trash's
  automatic expiry, all of which go through `NoteStore.remove` — the pictures those notes named are collected, and
  each one that no other file still names goes to the macOS Trash. Moving a note to Leaf's trash or the archive
  touches nothing, so a note put back finds its pictures. Pictures whose link was edited out of a note stay, as in
  Obsidian (the owner's choice).
- **What counts as naming it.** Every file under the notes folder (notebooks, the archive and Leaf's trash included;
  other hidden folders and `attachments/` itself left out) and in an archive kept elsewhere (the one in use and those
  chosen before it, whose notes stay where they are; 2026-12-09), up to 16 MB, is read. A file names a picture when its
  text holds the picture's file name as it is, percent-encoded, with its punctuation escaped or with HTML's entities
  (`Attachments.readings`), in either Unicode form, ignoring case. That is deliberately loose: `![[Name.png]]`, HTML,
  reference links and other apps' files all keep a picture. A wrong guess only ever keeps a file. An archive another Mac
  sharing the notes folder keeps outside it is not known on this one (review of the past-archives fix).
- **When unsure, nothing goes.** A file that cannot be read, or a note iCloud has not downloaded yet (`.icloud`
  placeholder), keeps every picture. So does an `attachments/` that is itself a link: notes kept elsewhere may use
  that folder too, and nothing here reads them (2026-12-25). The sheet saves what is being typed (and every sticky
  note) before deleting, so a link written a moment ago counts.
- **Notes among the pictures** (2026-12-27). A `.md` file directly in `attachments/` shows in a notebook of that name
  (ADR-0014). The check does not read notes there, so while one lies there no picture is removed.
- **The macOS Trash, not a hard delete.** A picture taken by mistake can be put back from the Finder. Tests replace
  `NoteStore.discardPicture` so they never touch the real Trash.

## Rejected
- **A folder per note** (`attachments/<note id>/`): a picture copied into another note, or linked by several,
  would go with the first note deleted.
- **An index of links** kept beside the notes: one more thing to rebuild, sync and repair; the notes already say it.
- **Sweeping every unlinked picture** (also those edited out): offered, and the owner preferred to keep them.

## Consequences
- Deleting forever reads the notes folder once per action (not once per note), on the store's queue.
- A picture linked only by a file outside the notes folder and the archive (another app's project) is not seen,
  and goes to the macOS Trash with the last note that linked to it.
