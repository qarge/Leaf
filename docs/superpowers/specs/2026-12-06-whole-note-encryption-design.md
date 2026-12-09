# Encrypted notes sealed whole: design

Date: 2026-12-06. Status: approved by the owner (2026-12-06). Changes the "what is sealed" part of
[ADR-0018](../../adr/0018-encrypted-notes.md); [ADR-0019](../../adr/0019-encrypted-notes-touch-id-and-own-passwords.md)'s
openings, keys and lock stand.

## Why

The owner asked (2026-12-06) to "ensure the entire note content is encrypted", following the practice of well-designed
apps. Today Leaf seals only a note's body. Three parts of an encrypted note can still be read by anyone who can
read the notes folder: in iCloud Drive, in Leaf's backups, in Time Machine, or by another account or program on the
Mac. Those parts are:

- the title, which is the file name;
- the frontmatter, both Leaf's keys and the person's own;
- the pictures, plain files in the shared `attachments` folder. A dropped picture keeps its own name there
  (`passport-scan.jpg`), and Spotlight indexes it, its text included.

## The owner's decisions (2026-12-06)

| Question | Answer |
|---|---|
| The title (the first line, the file name) | Stays readable, as in Apple Notes, Bear and Notesnook: locked notes are listed and found by their title |
| Everything else the person wrote | Sealed: the body, their own frontmatter keys, and the pictures |
| Later, not now | A separate title field inside the note, clearly marked as the title, so a secret note's first line need not be its title |
| The how | Left to Claude: "implement it properly, following established best practices" |
| Plain originals held back by older encrypted notes | Leaf finishes by itself: it remembers what it held back and removes it once the older notes are upgraded or deleted forever; the message after Encrypt names the notes holding it up |
| Copies from an encrypted note | Marked as concealed, as password managers do: they paste as usual, and Maccy and other clipboard managers keep no history of them |

## Goals

- An encrypted note holds nothing a person wrote in readable form, apart from its title. That covers its file, the
  recovery journal, its conflict copies and its pictures.
- A picture added to an encrypted note never touches the disk unsealed.
- Encrypting a note seals the pictures it shows, and removes their plain files when no other note shows them.
- Remove Encryption gives everything back as it was: the frontmatter lines and the body byte for byte, and the
  pictures as plain files under their own names.
- The notes encrypted before this change are sealed whole the first time they are unlocked, with nothing asked.
- Saving stays as fast as today: a text save never re-encrypts or rewrites a picture.

## Non-goals

- Hiding the title. It stays the file name (the owner's decision).
- Hiding Leaf's own working keys: `id`, `created`, `pinned`, `color`, `archived`, `delete-after`, `deletes`,
  `password-hint`, `plain-links`. The gallery, the pin, the colour label, the archive and Delete When Unused act on a locked note
  through them, and the hint has to show before the note opens. They say nothing a person wrote.
- Copies made before a note was encrypted: Time Machine, iCloud's versions, Leaf's older backups, exports. No app can
  reach them; ADR-0018 already says so.
- Pictures outside the notes folder's `attachments` (a link to `/Users/…/photo.png`, or a `file:` link). They are
  not Leaf's files, so Leaf never moves or deletes them; Encrypt says they stay readable (below).
- A version 1 note (ADR-0018's one notes password) unlocked through the kept password, with Touch ID. Leaf then holds
  only a key made from the password, not the password, so it cannot build a version 3 opening, and ADR-0019 never
  encrypts with a password the person did not type for that note. Such a note keeps saving as version 1 until it is
  unlocked with its typed password or its password is changed (see "Version 1 notes" below).
- Cleaning up the sealed pictures of an encrypted note deleted forever. The sweep cannot read the note's links, so
  they stay behind as files no one can open (see Consequences).
- The separate title field: a later piece of work.

## Anti-goals (a failure even if it works)

- Any picture or text lost because of encrypting, upgrading or removing encryption. A plain file is deleted only
  after its sealed copy has been read back and matches, and only after the sealed note is safely saved.
- A plain copy of a secret picture left in the macOS Trash, a temporary folder or a cache file.
- A save slower than today, or a pause in typing when a picture is pasted into an encrypted note.
- A locked note that can no longer be pinned, labelled, archived or deleted from the gallery.

## Constraints

- Storage invariants 1-5 (ADR-0005) and CLAUDE.md's storage and encrypted notes rules hold. A save still goes
  journal → coordinated safe write → journal entry deleted, and the journal and the file hold only sealed text.
  Frontmatter lines Leaf does not understand round-trip byte for byte, through encryption and back.
- No dependency: CryptoKit and CommonCrypto only, as now.
- Testing runs never use the Secure Enclave; the tests use password openings.
- Only this Mac runs Leaf (the owner's word of 2026-12-04). A format an older Leaf cannot read is acceptable.

## Approaches considered for the pictures

1. **Pictures inside the note file**, in its sealed block. Simple, and nothing is left over when the note goes.
   But a note with a few photos becomes megabytes that are re-encrypted and fsynced at every autosave, and
   iCloud syncs the whole file each time. Dropped: it breaks the responsiveness priority.
2. **Each picture a sealed file with its own random key, the key written in its link inside the sealed text.** This
   is the attachment design of Signal and WhatsApp. A picture is written once; text saves stay small. Copying a
   picture's line into another encrypted note carries its key, so it just works. Change Password re-seals the
   text, and so the keys, without touching a picture: copies from before the change held only the pictures that
   existed then. Cost: the raw link, on the caret line and in Markdown Source, shows a key of about 43 characters.
   **Chosen** (Claude's call; the owner left the how to Claude).
3. **Sealed files with their keys in a hidden list inside the sealed note.** Clean links. But a picture copied into
   another note loses its key, and every save, merge, conflict copy and undo must keep the list right. That is more
   machinery in the path that guards the data. Dropped.

## Design

### What stays readable

- The file name (the title).
- Leaf's own keys, listed under Non-goals, in a plain frontmatter block.
- The armored block's header, as in ADR-0019: the openings, the Mac identifier and the password rounds.

Everything else is inside the block.

### The sealed document (format version 3)

- The block's plaintext becomes a whole document. It is the person's own frontmatter lines, as a `---` block of
  their own, followed by the body. Leaf's keys are not in it; they live only in the plain block.
- Version 3 has the same layout as version 2 (openings, nonce, ciphertext, tag). Only the version byte differs, so a
  reader knows whether the plaintext holds an inner frontmatter. A version 2 plaintext is a body only, and a version 2
  body that happens to start with a `---` block must not be mistaken for frontmatter.
- **Unlock:** Leaf reads the inner frontmatter lines back into the note's frontmatter, after Leaf's own lines. Each
  line is byte for byte and in its order; only its place relative to Leaf's lines may change. The editor still shows
  the body alone, as now.
- **Save:** Leaf splits the frontmatter by key. Leaf's keys go into the plain block. Every other line goes into the
  inner block, with the body. Merges and conflict copies work on the whole document, as they do on the body today:
  - a version the note key opens is merged as plain text, frontmatter included;
  - two sealed versions are never merged line by line.
- **Writing:** every encrypted save writes version 3, including Encrypt and Change Password. A version 2 note becomes
  version 3 at the first save after it is unlocked (below).
- **Leaf's own keys:** `NoteStore.ownKeys` is the list of Leaf's keys, used by `isBlank`. It also becomes the list of
  plain keys. A new key that Leaf writes joins it, as the CLAUDE.md rule already says.

### Sealed pictures

- **The file:**
  - It lives in `attachments` under a random name of letters and digits, with an extension of Leaf's own that no
    other app opens.
  - It holds a magic number and a format version, then an AES-256-GCM box (nonce, ciphertext, tag). The magic and
    the version are authenticated.
  - The box holds the picture's original file name, then its bytes. Remove Encryption needs the name, and the
    picture's type follows from it.
  - Each picture has its own random 256-bit key.
- **The link:** the key is written in the picture's link, base64url, in the URL fragment. Example:
  `![alt|300](attachments/k3J9qT2mXc.leafpic#key=…)`. Alt, the width syntax and the relative path stay as for any
  picture. The fragment is not part of the file's path, so `pictureURL` drops it to find the file.
- **Reading:** one function reads a picture's bytes from its source: plain, or opened with the link's key. The
  editor, the HTML export (`data:` addresses), Copy with Formatting (RTFD) and the RTFD export all read through it,
  and none of them writes the plain bytes to disk. A sealed picture that fails to open shows as a missing picture
  does now. It never shows as text.
- **Paste or drop into an unlocked encrypted note:**
  - The name is claimed at once, as `Attachments.reserve` does now.
  - Off the main thread, the picture is converted, then sealed, then written.
  - The plain bytes never reach the disk. The link with its key goes into the text at once.
- **A sealed link in a plain note** (pasted from an encrypted note, or left by a Markdown export) shows its picture
  through the key in the link, as in the encrypted note. Nothing converts it. Its key is then readable text, as
  Consequences already says of copied text. `stillNamed` reads plain notes, so a sealed file such a note links is never
  removed. (Claude's call: converting would add a picture write to every plain save, and showing a missing picture
  would look like a lost one.)

### Encrypt, the upgrade, and links that come later

These steps run together, in order:

1. **Encrypt.** For every picture the note links from the notes folder's `attachments` that is not sealed yet:
   1. Write a sealed copy, fsynced.
   2. Read the copy back, open it, and compare it with the original's bytes.
   3. Rewrite the link to the sealed copy.
2. **Save** the note sealed (version 3), through the normal save.
3. **Remove the plain originals.** Only after that save succeeds, delete each original that no other note links, for
   good: not to the macOS Trash, where a readable copy would stay.
   - "No other note" is `Attachments.stillNamed`'s rule, reading every file under the notes folder, the archive and
     the trash.
   - One change to that rule: a version 3 sealed note counts as linking no plain picture, because Leaf converts its
     plain links (below).
   - Any other file it cannot read still keeps every original, as now. That includes every version 1 or 2 note,
     wherever it is (the notes folder, the archive, the trash): it may link the same plain picture.
   - **Held back, finished later** (the owner's choice, 2026-12-06). An original kept only because some file could
     not be read is remembered in a list of held-back pictures. The list is a cache in Leaf's own support folder,
     not in the notes folder: it holds plain picture paths, which are not secret, and losing it only leaves those
     originals in place. Whenever a note is upgraded, deleted forever or leaves the folder, Leaf runs the same
     `stillNamed` check on the list again and removes what now passes. A picture another note shows is never on it.
4. **Say what stays readable.** If any picture the note shows stays readable, Leaf says how many and why: another
   note shows it, it is outside Leaf's folder, or it waits for older encrypted notes, which the message names
   (unlocking each once lets Leaf finish). The wording and the place follow DESIGN_SYSTEM.md, in English and Russian.

The same steps run in three other cases:

- **The upgrade.** When a version 2 note is unlocked, Leaf runs steps 1-3 on it and moves its own frontmatter lines
  inside. Nothing is asked, and the note is written as version 3.
- **Links that come later.** A plain `attachments` link can appear in an unlocked encrypted note: pasted text, a
  line typed by hand, a merge. Leaf converts it before the note locks, when the sheet hides or another note opens.
  A version 3 note on disk can still link a plain file meanwhile: a seal that failed, a link to a file that is not a
  picture, a quit before the note locked. Every write of a version 3 block therefore rewrites Leaf's own plain key
  `plain-links`, which lists the names of the files in `attachments` its text links other than by a sealed link,
  percent-encoded as Leaf writes links and separated by spaces, and drops it when there are none. `stillNamed`
  reads it as it reads any plain text, so exactly the files listed stay (review of Task 8).
- **Change Password.** It re-seals the text only. Picture keys sit inside the text, so the pictures are not touched.
  On a version 1 note it also runs steps 1-3, since it makes the note version 3.

### Version 1 notes

Claude's call, from what ADR-0019 allows:

- Unlocked with its typed password, a version 1 note is upgraded at unlock like a version 2 one: a new note key,
  sealed for that same password, which the person has just typed for this note. Its pictures go through steps 1-3.
- Unlocked through the kept password (Touch ID), it saves as version 1, as today. Its frontmatter stays plain. A
  picture pasted into it is still sealed, since its link sits inside the sealed body. Its plain pictures wait for the
  upgrade.

### Remove Encryption

1. Every sealed picture the note links is written back as a plain file under its original name, the next free one if
   that is taken (`NoteNaming.availableURL`'s way), and its link is rewritten.
2. Leaf's keys and the inner frontmatter are written as one plain frontmatter block.
3. The note is saved plain, as Remove Encryption does today.
4. A sealed copy that no other note links is then deleted, by the same `stillNamed` rule. Here a sealed note counts as
   unreadable, so while any other encrypted note exists, the sealed copies stay. Another encrypted note may carry the
   same key in a copied link.

### Copies from an encrypted note

The owner's choice (2026-12-06): every copy Leaf makes from an unlocked encrypted note (⌘C, Cut, Copy with
Formatting, Copy Code Block, and any later copy path) also carries `org.nspasteboard.ConcealedType`, next to
`org.nspasteboard.source` (`NSPasteboard.markAsCopiedHere`). It pastes as usual; Maccy and other clipboard managers
that follow nspasteboard.org keep no history of it. Copies from plain notes are unchanged. An encrypted note opens only in
the sheet, never in its own window; how the sheet's editor learns that its note is encrypted is the builder's call.

### What does not change

- The lock, the openings, Touch ID and passwords (ADR-0019).
- The gallery: the title, no preview, and no search or tags from inside.
- Reminders in an encrypted note do not fire.
- Delete forever: ADR-0015's sweep still treats a sealed note as unreadable, so a note deleted forever never takes a
  picture another note may show.

## Consequences

- The sealed pictures of an encrypted note deleted forever stay in `attachments`, as files no one can open without
  the note. A later clean-up could remove them.
- The raw link of a sealed picture is long, on the caret line and in Markdown Source.
- Text copied out of an unlocked note carries the keys of its pictures. Whoever has the copy and the `attachments`
  folder can open those pictures, as they can read the copied text.
- An older Leaf, or another Markdown app, shows a version 3 block as text, and sealed pictures as missing pictures.

## Claude's calls on the builder's questions

- **Undo.** A step that rewrites the note's picture links (Encrypt, the upgrade, a later link converted, Remove
  Encryption) starts the editor's undo history afresh, as loading the note from disk does. An undo back to a removed
  plain link would show a missing picture.
- **PDF export** renders the pictures in memory, never through a temporary file.
- **The frontmatter split.** Leaf's frontmatter is only `key: value` lines (`NoteText.holdsKeyValuePairs`). A line
  that holds one of Leaf's keys goes plain; every other line goes inside, whatever it is, in its order.
- **The upgrade is a normal save.** The note's modification date moves once, as for any save.
- **Other files in `attachments`** a note links (not pictures) stay plain files, and the "stays readable" message
  counts them.

## Left to the builder

- Where the picture code lives (LeafCore, with the Editor calling it, or a reader the app hands the Editor) and the
  type names. ARCHITECTURE.md is updated for a new module dependency.
- The extension and the exact byte layout of a sealed picture, and the link fragment's name.
- How Encrypt, the upgrade and Remove Encryption stay correct across a crash or a failed step. Every step must leave
  the note readable, with its pictures linked to files that exist.
- How the "stays readable" message looks (DESIGN_SYSTEM.md).
- Tests, written first: the version 3 round trip, the frontmatter split and merges, a sealed picture's round trip
  and its tampering, Encrypt's removal rule with another note linking, the upgrade from version 2, Remove Encryption
  bringing the names back, and paste into an encrypted note leaving no plain bytes in `attachments`. UI tests use
  passwords only.
- ADR-0020, recording this decision and changing ADR-0018's "What is sealed". CLAUDE.md's encrypted notes rules,
  ARCHITECTURE.md and the CHANGELOG are updated with it.
