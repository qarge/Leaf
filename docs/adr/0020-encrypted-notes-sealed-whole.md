# ADR-0020: Encrypted notes are sealed whole, apart from the title

**Status:** Accepted, 2026-12-06. The owner's decisions; the how is Claude's call, from the approved design
([spec](../superpowers/specs/2026-12-06-whole-note-encryption-design.md)). Changes "What is sealed" in
[ADR-0018](0018-encrypted-notes.md); the openings, keys and lock of [ADR-0019](0019-encrypted-notes-touch-id-and-own-passwords.md) stand.

## Context
The owner asked (2026-12-06) to "ensure the entire note content is encrypted". Leaf sealed only a note's body. The
frontmatter and the pictures (plain files in the shared `attachments` folder, Spotlight-indexed) could still be read by
anyone who could read the notes folder: in iCloud Drive, in Leaf's backups, in Time Machine, or from another account
or program on the Mac. The owner decided (2026-12-06):

- the title (the first line, the file name) stays readable, as in Apple Notes, Bear and Notesnook;
- everything else the person wrote is sealed: the body, their own frontmatter keys and the pictures;
- plain originals that older encrypted notes hold back are finished by Leaf later, and the message after Encrypt names
  the notes holding it up;
- copies from an encrypted note are marked as concealed, so clipboard managers keep no history of them;
- a separate title field inside the note is later work.

## Decision
- **Format, version 3.** The layout is version 2's (openings, nonce, ciphertext, tag); only the version byte differs.
  The sealed text is a whole document: the person's own frontmatter lines as a `---` block, then the body. A version 2
  body that starts with a `---` block is never read as frontmatter. Every encrypted save writes version 3, including
  Encrypt and Change Password. A version 2 note becomes version 3 at unlock, when its file is older.
- **What stays plain.** The file name, the block's header, and Leaf's own keys (`NoteStore.ownKeys`: `id`, `created`,
  `pinned`, `color`, `archived`, `delete-after`, `deletes`, `password-hint`, `plain-links`), which the gallery, the pin,
  the colour label, the archive and Delete When Unused act through. A line holding one of Leaf's keys goes plain; every
  other line goes inside, byte for byte and in its order. Merges and conflict copies work on the whole document when the
  note key opens the other version; two sealed versions are never merged.
- **The title holds no key** (2026-12-27). The title is the file name, in plain sight, and a note may begin with a
  picture. A link to a sealed picture becomes its description there. An encrypted note's title also ends before any word
  with 22 or more unbroken characters of `A–Z a–z 0–9 _ -`, the alphabet of a key, that hold a capital, a small letter
  and a digit, invisible characters between them not counted, so a broken link shows no part of a key; one part in 40
  lacks one of the three kinds and is not recognised. When a picture or a key leaves the first line empty, the note has
  no title and keeps its file's name: the line below may be what was encrypted. A name that already held a key is
  corrected at the first rename after an unlock.
- **Sealed pictures.** Each picture is a file in `attachments` under a random name with the extension `.leafpic`:
  `"LEAFPIC"` and a version byte, then an AES-256-GCM box that authenticates them, holding the original file name and
  the bytes (`SealedPicture`). Each has its own random key, written in its link inside the sealed text, base64url in the
  URL fragment: `![alt|300](attachments/k3J9qT2mXc.leafpic#key=…)`. The key lives nowhere else, so Change Password
  re-seals the text and touches no picture, and a picture's line copied into another encrypted note carries its key.
  One reader opens a picture's bytes from its source, plain or sealed, for the editor, the HTML export, Copy with
  Formatting and the RTFD export; none of them writes plain bytes to disk. A sealed link in a plain note shows its
  picture through the key in the link; nothing converts it. A picture pasted or dropped into an unlocked encrypted note
  is converted, sealed and written off the main thread and never reaches the disk plain.
- **Encrypt** (also the upgrade of a version 2 note at unlock, and Change Password on a version 1 note) runs in order:
  1. Seal each plain picture the note links from the notes folder's `attachments` (a copy is written, fsynced, read back
     and compared) and rewrite its link. A symlink, a file over the picture size cap or a file that is not a picture
     stays plain. If a copy fails, nothing is rewritten and the note stays as it was.
  2. Save the note as version 3.
  3. Remove the plain originals no other note links, for good, not to the macOS Trash. The check is
     `Attachments.stillNamed`, which reads every file under the notes folder, the archive and the trash, and under
     the archive folders chosen before (`NoteStore.pastArchives`: notes already archived stay where they are when
     the archive changes, 2026-12-09). Any file it cannot read, and every version 1 or 2 note, keeps the original. An
     archive folder that does not exist holds nothing only when its own folder is there and it is not under
     `/Volumes`; one Leaf cannot look at, or on a disk that may be unmounted, keeps every original (`linkPlaces`).
  4. Say how many pictures stay readable and why: another note shows them, they lie outside `attachments`, or they wait
     for older encrypted notes, which the message names.
- **`plain-links`.** A version 3 note on disk can still link a plain file: a seal that failed, a link typed later, a
  quit before the note locked. Every write of a version 3 block therefore recomputes Leaf's plain key `plain-links` from
  the sealed text and the whole text: the names in `attachments` its links name other than by a sealed link (Markdown
  links and pictures, HTML `<img>`, reference links), percent-encoded and separated by spaces, whether a file by that
  name exists or not (but see below), and the folder's files that an `attachments/…` path or a `[[…` embed anywhere in the text
  points at (`namesPointedAt`; an iCloud placeholder counts as its file). A list of one file called `true` is written
  `./true`, so it cannot be read as an older build's value. It is empty (`plain-links:`) when there are none, and every
  version 3 write carries it, except when the folder of pictures cannot be listed: the key is then left out, and the
  note is unknown. Links are read in any letter case, percent-encoded letters and HTML's entities included
  (`Attachments.readings`).
  A sealed link damaged by hand is no sealed link any more, and its name holds the picture's key, whole or in part
  (2026-12-27). A name with `.leafpic` or `#key=` in it, or one that looks like a key, is therefore listed only
  when a file has that very name. Without one, what is left of a sealed link (the first two) names no plain file and is
  left out. Any other may name a plain picture still to come from iCloud or another Mac, so `unlisted/` stands for it, a
  word no file's name can be: such a note is unknown too, and Encrypt's message names it, since only the picture's coming
  or a change of that link helps. A digest of the name was tried and dropped: a key deleted character by character left
  one digest a save in the file's history, each guessed from the last. Builds before 2026-12-27 take a list with
  `unlisted/` for a whole one. A merge
  leaves the key out and the write rebuilds it. `plain-links` is Leaf's key: a line of that name the person wrote is
  rewritten by the next version 3 write, as `id` and `created` are.
  `stillNamed` trusts a version 3 note's links only through that list: it counts the note as naming those files and
  nothing else. A note without the key, or with `true` (both from builds before the empty key), is unknown, and the
  first unlock writes it again (`finishSealing`). The key leaks, in plain text, the names of the plain files the note
  links, any name typed into an `attachments` link (Markdown, HTML or a reference), also of a file that does not exist,
  and the name of any file in `attachments` that an `attachments/…` path or a `[[…` embed points at anywhere in the
  text: in a code block, in plain words or in the person's own frontmatter lines.
- **The held-back list.** An original kept only because some file could not be read is written to a list in Leaf's
  support folder (`Held-back pictures.json`, beside the recovery folder), not in the notes folder. An entry is the
  absolute path with its links followed, the inode, the creation date, the date of the last change and the notes folder that held the original back,
  with that folder's own inode, creation date and disk, so it is found wherever it was renamed or moved to on that disk
  (2026-12-25). While that folder's `attachments` is a link, its entry stays listed, and the picture, or one of its
  name, in the folder the link leads to now stays, in the notes folder it really lies in too: that one's check does not read the first one's
  notes. Nothing is removed that is not on the list. The sealed save that unlinks the originals lists them
  (`NoteStore.save(_:holdingBack:)`): it checks the list first and writes nothing when the list cannot take entries, names them in its journal entry, so recovery lists them after a quit, and lists them once
  its text is on disk. A save that fails lists nothing, since its note may still show them, and its sealed copies are
  removed again, or wait with its journal entry. While the list cannot take entries, Encrypt seals the note with its
  pictures plain and linked and says so, and `finishSealing` leaves them so for the next unlock, switch or hide. A list
  that cannot be written holds every original back. One that reads but does not decode is set aside as
  `Held-back pictures (damaged).json` and a new one starts: left in place, it would keep every later picture plain.
  One that exists but cannot be read is never written over: removals hold everything back until it can be read. In the
  recovery folder, an entry that cannot be read keeps every picture, and a file that reads but is no entry names
  nothing, as recovery treats it. A retry
  (`retryHeldBack`) runs when a note is upgraded, deleted forever or leaves the folder; it acts only on entries inside
  the current store's `attachments`, removes one only if the file is still the one remembered, and drops it only when
  that file is on its disk no more: one moved with its notes is taken over by the folder it lies in now, once the first
  one holds nothing that may name it, the new folder itself left out when it lies inside; one copied to another disk
  under its path is known there by both of its dates, when both disks have an identifier (2026-12-26).
- **Sweeps off the typing path.** The removal and the retry read `openTexts` (the sheet's text and every open
  window's), and the walk over the notes runs off the store actor. Unlock, switch and hide (`finishSealing`) and Change
  Password's retry run the sweep in an unawaited task; Encrypt awaits it to build its message, and Remove Encryption
  awaits it without using its result. Editing comes back before the sweep in every path. The walk also reads the
  recovery folder's entries (`<id>.json` and parked `-unrecovered-` ones), whose text the next launch writes back, by
  the same rule as a file; an entry that cannot be read, or a folder that cannot be listed, keeps every original, and
  a file that reads but is no entry names nothing. A file the walk reads may be written, replaced, added or moved in
  while it runs, and then name an original the walk passed by: the files are stamped before and after the walk (their
  number and the time their attributes changed, which a sync cannot set back as it can a modification date), and when
  the stamps differ every original stays listed for a later try (2026-12-09). A save that writes its note after the
  walk passed it, and lets go of its editor before the open texts are read again, is caught by its journal entry:
  every store of the run counts the entries it writes, moves aside or removes after a save, by recovery folder (the
  folder opened again makes a new store while the old one may still save), and a count that changed between
  the walk's start and that read holds every original back too. A count, not the folder's time, which moves in whole
  seconds on HFS+. Only the newest store of a recovery folder removes originals: an older one walks the archive it
  was opened with, and a note the newer one archived into another goes unread, so it holds them back for the newer
  one's retries.
  The retries run after each sealing at an unlock, switch or hide, also one that writes nothing, and when the notes
  folder opens, so a removal waits at most for the next quiet one.
- **Remove Encryption** writes every sealed picture back as a plain file under its original name (the next free one
  if taken; the stored name is sanitized, since a crafted file's name is untrusted), rewrites the links, writes Leaf's
  keys and the inner lines as one plain block, and saves plain. A sealed copy no other note links is then deleted by
  the same rule; a sealed note counts as unreadable there, so while any other encrypted note exists the sealed copies
  stay. If the save fails, the files written back are removed only when the note is still sealed on disk and no
  journal entry exists; otherwise Leaf says they remain.
- **A version 1 note** unlocked with its typed password is upgraded at unlock like a version 2 one. Unlocked through the
  kept password (Touch ID), Leaf holds only a key made from the password, so it cannot build a version 3 opening
  (ADR-0019 never encrypts with a password the person did not type for that note). It saves as version 1 with plain
  frontmatter; a picture pasted into it is still sealed, since its link is in the sealed body.
- **Concealed copies.** Every copy from an unlocked encrypted note (⌘C, Cut, Copy with Formatting, Copy Code Block)
  also carries `org.nspasteboard.ConcealedType`, next to `org.nspasteboard.source`. It pastes as usual; clipboard
  managers that follow nspasteboard.org keep no history of it.
- **Undo.** A step that rewrites a note's picture links starts the editor's undo history afresh, as loading a note
  does: an undo back to a removed plain link would show a missing picture. The PDF export renders pictures in memory.
  ⌘Z in another note's window can still bring back a link to a removed original, since `openTexts` sees that window's
  current text, not its undo history; this is accepted.

## Consequences
- A note's title is still readable, and so are Leaf's own keys and the names in `plain-links`: the plain files the note
  links or points at anywhere in its text, frontmatter included, and any name typed into an `attachments` link even
  when no such file exists, unless it may show a picture's key.
- Copies made before a note was encrypted (Time Machine, iCloud's versions, Leaf's older backups, exports) keep
  everything. Pictures outside the notes folder's `attachments` are not Leaf's files and stay readable.
- The sealed pictures of an encrypted note deleted forever stay in `attachments` as files no one can open: the sweep
  of ADR-0015 cannot read the note's links.
- The raw link of a sealed picture is long (a key of about 43 characters) on the caret line and in Markdown Source.
  Text copied out of an unlocked note carries its pictures' keys, as the copied text itself is readable.
- An older Leaf, or another Markdown app, shows a version 3 block as text and sealed pictures as missing pictures;
  only this Mac runs Leaf.
- A version 3 note written by a build before the empty `plain-links` key keeps every original until one unlock writes
  it again.
- While an older encrypted note exists, a plain original it may link stays on disk (held back, listed) until that note
  is unlocked once, upgraded, or deleted forever.
