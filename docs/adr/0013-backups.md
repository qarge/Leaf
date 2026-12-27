# ADR-0013: Backups into a folder the owner chooses, and a restore that loses nothing

**Status:** Accepted, 2026-09-29. The owner chose the folder and the restore behaviour. Revised 2026-10-06: Leaf
has a folder of its own in Application Support, and daily backups are off until switched on.

## Context
The notes are plain files, often in a synced folder. Sync spreads a deletion or a bad edit to every Mac, and the
trash only keeps what was deleted in Leaf, for 30 days. The roadmap asks for backup and restore.

## Decision
- **Where** (revised 2026-10-06). `~/Library/Application Support/Leaf/Backups` unless another folder is chosen in
  Settings (`backupFolderPath`), such as an external disk. Backups are data Leaf makes and manages, not documents the
  owner writes, and Apple's guidance puts such data in Application Support rather than Documents; Scrivener keeps
  its automatic backups there by default, and Obsidian keeps its file-recovery snapshots in its own app data, outside
  the vault. It is local and outside any sync, so iCloud cannot carry a deletion into the backups or fill its storage
  with them, and Time Machine still copies it. Settings show the folder in Finder, choose another, and go back to
  Leaf's own. A folder chosen before the change hands its backups over once, by a rename (`Backups.move`), when it is
  on the same disk and outside iCloud; one on another disk stays chosen, since it was put there to be safe from this
  one. A folder inside the notes folder or the archive is refused, because it would copy backups into backups and
  sync them.
- **When** (revised 2026-10-06). "Back Up Now" always works. Daily backups are a setting, off by default
  (`dailyBackups`): when on, a backup is made whenever Leaf runs and the newest is older than a day. Before a backup
  the note being written is saved. The 30 newest backups are kept; older ones are deleted. The
  newest backup with files in its `Archive/` stays beyond the 30: while the archive's disk is away, the backups made
  hold none of its notes (2026-12-25). A disk whose mount point stays behind as an empty folder looks like an emptied
  archive: that backup is made, without the archive's notes. The backup made before a restore leaves the one about to
  be read alone (2026-12-24: it deleted the oldest one, also when that was the one chosen), and no daily backup runs
  while the list of backups is open. That holds for this one restore, in this Leaf: another Mac sharing the backups
  folder may still delete the backup, and so may the next backup after a restore that failed partway.
- **What.** One plain folder per backup, `Leaf Backup YYYY-MM-DD HH.mm.ss`, readable in Finder without Leaf:
  - `Notes/`: the notes folder, subfolders included (the archive when it is inside, `attachments/`), without hidden
    files and the trash;
  - `Archive/`: the archive, when it is a folder outside the notes folder;
  - `Backup.json`: when it was made, why (daily, manual, before a restore) and how many notes it holds.

  Every file is read under file coordination, so iCloud files are downloaded first. `FileManager.copyItem` clones
  files on APFS, so a backup on the same volume takes almost no space. A backup is written as a hidden
  `.partial` folder of its own and renamed once complete, so a half-made backup is never listed or restored;
  leftovers a day old are removed by the next backup (a younger one may be another Leaf's backup in progress). A backup no longer kept is hidden the same way before it is deleted, so one that cannot be deleted whole is tried again. A file or a folder that cannot be read fails the whole backup rather than leave a gap. The folders
  are read again until nothing in them changed, five times at most, so a note moved while the backup runs is in it,
  at its old place, its new one or both. When another file has a copied one's place by then (a save, another note),
  its copy replaces the earlier one, and a note that left that place is copied where it went; in the fifth reading both copies stay, as none follows. An archive seen once, before the first reading or later, and gone after that (a disk taken out) fails the backup; one that is not there at all is left out. Names that differ only in case, from a disk that tells it apart, are both kept in backups on one that does not, one of them with a number of its own in its name: a restore brings that one back as another note. Finder's Locked, the append-only flag and access lists are taken off the copies, or the backup could not be renamed or deleted; never off a file that has another name too, which may be the note itself. A daily backup that fails says so once a day, in an alert the next time the sheet opens, naming the folder that could not be read (the owner's decision, 2026-10-30).
- **Links to other places** (2026-12-27; they were left out without a word). An `attachments` that is a link is
  copied as the folder it leads to, and a linked note or picture as the file it leads to. A link that leads nowhere
  fails the backup and is named, as does an `attachments` on a disk that is away; one whose name has no extension is
  passed over. Links to other folders are left out: Leaf shows no notes behind them. A restore never replaces a
  differing file outside the notes folder: the backed-up one goes beside the link under a free name, once, however
  often the backup is restored.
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
- **Only a folder the owner chooses, nothing until then** (the first decision): the chooser opened in Documents,
  where app-managed copies do not belong, and backups did not exist until someone went looking for them.
- **A zip file per backup:** larger (no clones), and nothing can be looked at without unpacking.
- **A restore that makes the folder exactly like the backup:** it would move notes written since into the trash.

## Consequences
- A backup on another volume is a full copy each day; 30 of them take 30 times the notes' size.
- Leaf's trash may hold images replaced by a restore; `emptyTrash` only deletes notes, so they stay until removed by
  hand.
