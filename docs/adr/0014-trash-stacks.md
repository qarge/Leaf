# ADR-0014: The trash remembers notebooks: notes from one lie together as a stack

**Status:** Accepted, 2026-09-30. The owner asked for it after a note put back from a deleted notebook landed in
All Notes; the choices below marked "owner" are theirs.

## Context
The trash is one flat folder, `.trash` in the notes folder. A note trashed from a notebook forgets where it was, so
Restore puts it into the notes folder itself, and deleting a notebook scatters its notes among the others in the
trash. Deleting a notebook also always sends its notes to the trash; there is no way to drop only the folder.

## Decision
- **On disk.** A note trashed from a notebook goes into a folder of the same name inside the trash:
  `.trash/Work/Plan.md`. Such a folder is a **stack**. Notes trashed from the notes folder itself, from the archive
  or by a backup restore outside a notebook stay loose in `.trash` as before, and so do notes already there. The
  place is plain folders, readable in Finder and carried by sync; no extended attribute is needed for it. The trash
  date stays the `io.github.qarge.Leaf.trashed` attribute of each note.
- **Every trashed note from a notebook is stacked** (owner): one deleted by itself as well as those of a deleted
  notebook, so every note remembers its notebook.
- **Deleting a notebook** asks, with two round choices, the first chosen by default (owner):
  1. *Only the notebook*: its notes move into the notes folder (All Notes), then the folder is removed;
  2. *The notebook and its notes*: the notes go to the trash as its stack, then the folder is removed.

  As today, a folder still holding other files stays, and the sheet says so.
- **In the trash** a stack is one tile (a list row in the list layout): stacked cards with the notebook's name, how
  many notes, and when the newest went in. Stacks come before loose notes, newest first.
  - A click, Return or *Choose Notes…* opens a card: the stack's notes with round checks, all checked; where to put
    them back, *“Work”* or *All Notes*; *Restore N* and *Delete Forever…* for the checked ones.
  - Its menu: *Restore Notebook*, *Choose Notes…*, *Delete Forever…*.
  - Putting notes back into a notebook that no longer exists makes it again; into one that exists adds them to it.
    Names that are taken get a number, as everywhere else.
- **Restore All** (owner) sits beside *Empty Trash*: loose notes go back into the notes folder, each stack into its
  notebook.
- **Emptying** by hand or after the chosen number of days looks into stacks too; a stack left empty is removed (a
  stack folder holding other files stays).
- **Code.** `NoteStore` in LeafCore, tested on temporary folders:
  - `moveToTrash(_:)` stacks a note whose folder is a notebook;
  - `trashStacks()` lists the stacks; `summaries(in:)` reads a stack's notes like any folder;
  - `restoreFromTrash(_:to:untitledPrefix:)` puts a note back into the notes folder (`nil`) or a notebook, made
    when missing; `restoreStack(_:untitledPrefix:)` and `restoreAll(untitledPrefix:)` build on it;
  - `deleteForever(_:)` accepts notes in a stack and removes the stack once empty; `deleteStack(_:)`;
  - `emptyTrash(trashedBefore:)` includes stacks;
  - `deleteNotebook(_:keepsNotes:)`.

  Two names are no notebook's, in any letter case: `attachments` and `Archive`, and the archive in use (2026-12-27).
  A stack with such a name goes back into the notes folder. A folder of that name that already holds notes shows as a
  notebook, so they stay in sight; it cannot be renamed, and deleting it leaves the pictures. A deleted notebook's
  folder is removed only by a call that refuses a folder that is not empty, so a note that arrives meanwhile stays.

  Every move goes through `coordinatedMove`, so journal entries follow the note (storage invariant 2).

## Rejected
- **An extended attribute or a frontmatter key naming the notebook:** attributes are not reliably synced, and a key
  would change the note's text just for being deleted.
- **A manifest file in the trash:** a second source of truth that can disagree with the files.
- **Stacks only for deleted notebooks** (owner): a note deleted by itself would still come back to the wrong place.

## Consequences
- A notebook renamed after one of its notes was trashed comes back under its old name when that note is restored
  into it, as a new notebook. The card shows the name, so the owner can choose All Notes instead.
- Finder shows the stacks as folders inside `.trash`, which is hidden anyway.
