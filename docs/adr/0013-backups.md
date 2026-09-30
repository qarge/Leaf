# ADR-0013: Backups into a folder the owner chooses, and a restore that loses nothing

**Status:** Accepted, 2026-09-29. The owner chose the folder and the restore behaviour.

## Context
The notes are plain files, often in a synced folder. Sync spreads a deletion or a bad edit to every Mac, and the
trash only keeps what was deleted in Leaf, for 30 days. The roadmap asks for backup and restore.

## Decision
- **Where.** A folder the owner chooses in Settings (`backupFolderPath`): another disk, another cloud, or a local
  folder. There are no backups until a folder is chosen. A folder inside the notes folder or the archive is refused,
  because it would copy backups into backups and sync them.
- **When.** Once a day, whenever Leaf runs and the newest backup is older than a day, and on "Back Up Now". Before a
  backup the note being written is saved. The 30 newest backups are kept; older ones are deleted.
- **What.** One plain folder per backup, `Leaf Backup YYYY-MM-DD HH.mm.ss`, readable in Finder without Leaf:
  - `Notes/`: the notes folder, subfolders included (the archive when it is inside, `attachments/`), without hidden
    files and the trash;
  - `Archive/`: the archive, when it is a folder outside the notes folder;
  - `Backup.json`: when it was made, why (daily, manual, before a restore) and how many notes it holds.

  Every file is read under file coordination, so iCloud files are downloaded first. `FileManager.copyItem` clones
  files on APFS, so a backup on the same volume takes almost no space. A backup is written as a hidden
  `.partial` folder of its own and renamed once complete, so a half-made backup is never listed or restored;
  leftovers a day old are removed by the next backup (a younger one may be another Leaf's backup in progress). A file that cannot be read fails the whole backup rather than leave a gap.
- **Restore** (the owner's choice: nothing lost). Leaf saves the note being written, then:
  1. backs up the notes as they are now ("before restore");
  2. writes back every note the backup holds that is missing now;
  3. for a note that differs, moves the current file into Leaf's trash, then writes the backed-up one in its place;
  4. leaves identical files, and notes written after the backup, untouched.

  Files are written with the same safe write as notes (temp file, `F_FULLFSYNC`, `replaceItemAt`) under
  coordination. A file that exists but cannot be read stops the restore, as it stops a save. The sheet then opens the
  notes folder again, so no note in view keeps pointing at a file that went to the trash.
- The logic is `Backups` in LeafCore (Foundation only), tested on temporary folders; the app holds the schedule and
  the Settings card.

## Rejected
- **Backups inside Application Support by default:** the owner wanted to pick the place.
- **A zip file per backup:** larger (no clones), and nothing can be looked at without unpacking.
- **A restore that makes the folder exactly like the backup:** it would move notes written since into the trash.

## Consequences
- A backup on another volume is a full copy each day; 30 of them take 30 times the notes' size.
- Leaf's trash may hold images replaced by a restore; `emptyTrash` only deletes notes, so they stay until removed by
  hand.
