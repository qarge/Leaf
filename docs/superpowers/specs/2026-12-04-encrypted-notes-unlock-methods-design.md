# Encrypted notes: Touch ID by default, a password per note: design

Date: 2026-12-04. Status: approved by the owner on 2026-12-04; built on `feature/encrypted-notes-2026-12-04`
([ADR-0019](../../adr/0019-encrypted-notes-touch-id-and-own-passwords.md)). Changes [ADR-0018](../../adr/0018-encrypted-notes.md),
whose choices were Claude's, made for the owner to review; this is that review.

## Why

The owner encrypted a note with Touch ID, and when it was locked Leaf offered a password and showed a hint the owner
never set. Leaf keeps one notes password on the Mac (`NotesPassword`) and, once one is kept, every later Encrypt
silently seals the note with it and writes its hint into the note. The installed Leaf keeps such a password, from an
unknown earlier time; no note in the owner's notes folder uses it (counted 2026-12-04: no encrypted notes at all,
the trash and the archive included). Nothing in Leaf shows that a password exists, which one a note uses, or lets
anyone change or forget it. The owner wants encryption that never surprises: "works normally, like in an expensive
application".

## The owner's decisions (2026-12-04)

| Question | Answer |
|---|---|
| What protects a note by default | Touch ID only: no password to remember |
| What Settings offer | How new notes are encrypted: Touch ID, Password, or Touch ID and password |
| Whose password | Each note its own password and its own hint, set when it is encrypted |
| The cost accepted | A note under Touch ID alone opens only on the Mac that encrypted it |
| The hint | Shown only after a wrong password |
| Changing a password | Change Password… in an unlocked note's More menu |
| Other Macs on the folder | None: only this Mac runs Leaf, so one release is enough |

The owner also asked for the earlier picture of a locked note: one prominent Unlock with Touch ID, a quieter way to
type a password, and nothing else until it is needed.

## Goals

- A note opens only in the ways it was encrypted with, and the lock shows exactly those.
- Leaf never encrypts with a password the person did not type for that note.
- Touch ID encryption asks nothing: Encrypt seals the note at once.
- Every rule of ADR-0005 and ADR-0018's store rules holds: the journal and the file hold only sealed text, a note
  sealed on disk is never written plain except by Remove Encryption, two sealed bodies are never merged line by line.

## Non-goals

- One password for all notes, recovery of a lost password, a password kept in iCloud Keychain.
- Encrypting titles, frontmatter or pictures (ADR-0018 stands).
- Adding Touch ID to a note on a second Mac, or switching a note from one way to another other than by Remove
  Encryption and Encrypt again. The format leaves room for both (several openings per note); the screens do not.
- Opening encrypted notes in their own windows (still the sheet only).

## Anti-goals: a failure even if it works

- A note sealed with a password or a hint the person never set for it.
- A note lost because a readable line of its file (frontmatter) was edited or dropped by another app.
- A password change on one Mac undone by a save on another.
- Touch ID asked for by a test, or plain text in the journal or the file.

## Approaches

1. **A key per note, opened in one or more ways (chosen, Claude's call; the owner handed over the how).** Each note
   gets a random 256-bit key that seals its body. The encrypted block carries that key sealed once per way of
   opening: by this Mac's Secure Enclave (Touch ID), and/or by a key derived from the note's password. Encrypting
   with Touch ID needs only the enclave key's public half, so it asks nothing. Everything needed to open the note
   lives inside its block, and a password and a Touch ID opening are two seals of the same key.
2. **A hidden password per note.** Keep today's block (a key derived from a password). For Touch ID, Leaf makes up
   a long random password and keeps it, sealed to the enclave, in a frontmatter line. Less code, but the frontmatter
   is readable and editable: an app such as Obsidian shows it as properties, and deleting that one line loses a
   Touch ID note for good. Rejected.
3. **One notes password, Touch ID releasing it (the old design, and the owner's first pick).** Replaced by the
   owner's answer: a password per note, Touch ID by default.

## The design

### In the file

The body stays one armored block (`-----BEGIN LEAF ENCRYPTED NOTE-----`), version 2:

- a header: the version, then the openings: each one says its kind and holds the note key sealed for it;
- the body sealed with the note key (AES-256-GCM, a new nonce each save), the whole header authenticated.

Two kinds of opening:

- **Password:** PBKDF2-HMAC-SHA256 of the password in NFC (as ADR-0018: 600,000 rounds, a salt of its own), and the
  note key sealed with that.
- **This Mac (Touch ID):** a Secure Enclave P256 key made for this note (`.privateKeyUsage`, `.userPresence`; making
  it asks nothing), stored as the enclave's opaque blob with its public half; an ephemeral key's agreement with the
  public half through HKDF seals the note key, so a new note key can be sealed for it without a touch. Only this Mac's enclave, after Touch ID or the Mac's password, opens it. The opening also
  carries a Mac identifier, the Mac's hardware UUID hashed (SHA-256 of "Leaf Mac <UUID>", 16 bytes, as ADR-0019 has
  it), so the lock can tell without a touch whether this Mac can open it, and a note's file never shows the UUID. It
  lasts as long as the logic board, and with it the enclave, does. When the system does not give the UUID, Leaf tries
  the enclave anyway. (A random value kept in the defaults was planned first; wiped settings would have lost it.)

A note holds at most one of each kind in this version. The hint stays in the frontmatter (`password-hint`, one of
Leaf's own keys), present only when the note has a password opening and a hint was given.

A block of a version this Leaf does not know is sealed all the same: it shows the lock, saying the note was
encrypted by a newer Leaf, and is never treated as plain text (today's `NoteCipher.blob(of:)` accepts version 1
only, so an older Leaf would show a version 2 block as text and could rename or type into it).

Version 1 blocks (one password, ADR-0018) keep opening as today: with a typed password, or with the old kept
`NotesPassword` through Touch ID when one is kept. Nothing new is ever written as version 1. (Whether an opened
version 1 note stays version 1 on save or becomes version 2 is the builder's call; the test is that no version 1
note ever needs a password the person does not know.)

### Settings

A new card, **Encrypted Notes**, with one row:

```
Encrypt new notes with     [ Touch ID | Password | Both ]
Touch ID notes open only on this Mac. If it is erased or replaced, they cannot be opened.
```

- Default Touch ID. It changes only notes encrypted from then on; each note keeps how it was encrypted.
- On a Mac without a Secure Enclave the row shows Password alone, and says why.
- On a Mac with an enclave but no Touch ID sensor, the labels say the Mac's password instead of Touch ID, as today
  (`NotesPassword.usesTouchID`).
- Testing runs default to Password and never make or use an enclave opening (UI tests type passwords; Touch ID is
  never asked by a test).

### Encrypting (More → Encrypt…, File → Encrypt Note…)

- **Touch ID:** the note is sealed at once, nothing asked. The very first time on this Mac, a short card says
  "Touch ID opens this note on this Mac only" with Encrypt and Cancel; after that, never again.
- **Password:** the card asks for the note's password twice and an optional hint, and says that if it is lost no
  one can open the note, not even Leaf. Nothing is filled in from before: not a password, not a hint.
- **Both:** the same card, with a line that Touch ID also opens it on this Mac.
- As today, the note stays unlocked until the sheet hides, then locks.

### The locked note

Shows only what opens it:

```
        🔒  Diary
  [ Unlock with Touch ID ]      ← Return does the same
      Use Password…             ← only when it has a password; shows the field
  Wrong password.  Hint: …      ← only after a wrong try
```

- A note with only a password shows the field at once, focused.
- A Touch ID note on another Mac (the identifier does not match) says "This note opens only on the Mac that
  encrypted it" and shows Use Password… only if it has one.
- Touch ID cancelled: nothing changes, no message. The system's prompt names the note ("unlock “Diary”").
- The hint shows after the first wrong password, with "Wrong password.", and stays until the note changes.

### Change Password…

In the More menu (and File menu) of an unlocked note that has a password opening. A card asks for the new password
twice and the hint (empty, not the old one). The note gets a new note key: the body and every opening are sealed
anew (a Touch ID opening through its public half, without a touch), and the hint is rewritten. So the old password
opens only copies made before the change (Leaf's backups, Time Machine, iCloud's versions), and the card says so. The
old password is not asked: the note is already open in the sheet. (Claude's call, from the builder check: someone
changes a password because another person learned it, and keeping the note key would let that person read every
later version with an old copy of the file.)

### Saves, merges and other Macs

- An unlocked note carries its note key and its openings; every save seals the body anew under the same header.
- Merges stay as ADR-0018 has them: a version the note key opens merges as plain text; one it cannot open (its
  password changed, or the note encrypted again, somewhere else) is kept as a conflict copy, still sealed, and ours
  is written. (Planning, 2026-12-04: the call to let the version on disk win instead was dropped, because only this
  Mac runs Leaf, so another Mac's password change cannot meet a save here; nothing is dropped either way.)

### What happens to the old notes password

`NotesPassword`'s kept password is never used to encrypt again. It stays only to open version 1 notes through
Touch ID. The owner's is used by no note; leaving it costs nothing (whether to offer a way to forget it is the
builder's call).

## Where it is built

The owner's request of 2026-12-04 ("fix this system so that it works normally … and only then will we move on to
the next stage") lifts the cleanup's freeze on features for this work. It is built on its own branch from
`cleanup/2026-10-27` (the lock and the card were restyled there), merged into it at the owner's word.

## Constraints

- Ad-hoc signed: no data protection keychain (-34018); the enclave key through CryptoKit needs no entitlement.
- Swift 6 strict concurrency; slow work (PBKDF2, the enclave) off the main thread, as today.
- LeafCore cannot use the Secure Enclave in package tests: the enclave opening is reached through a small
  abstraction the tests fill with a software P256 key.
- Storage invariants and the encrypted notes rules in CLAUDE.md; a new own frontmatter key joins
  `NoteStore.ownKeys` (none is planned).
- The cleanup's code style and look (docs/standards/); the UI in English and Russian.
- A new ADR records the change and marks the parts of ADR-0018 it replaces; CLAUDE.md's encrypted notes rules are
  updated.

## Left to the builder

- The exact byte layout of version 2 and its limits (a sane count of openings, lengths, rounds) against hostile files.
- Whether opened version 1 notes are rewritten as version 2.
- Whether Settings offers to forget the old kept password.
- Names of types; how `NoteLock` grows to carry a note key and its openings.
- Which existing UI tests change, and the new ones (Password and Both through typed passwords only).
