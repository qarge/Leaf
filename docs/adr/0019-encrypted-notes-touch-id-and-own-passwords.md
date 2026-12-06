# ADR-0019: Encrypted notes open with Touch ID or their own password

**Status:** Accepted, 2026-12-04. The owner's decisions; the how is Claude's call, from the approved design
([spec](../superpowers/specs/2026-12-04-encrypted-notes-unlock-methods-design.md)). Replaces the password and Touch ID
parts of [ADR-0018](0018-encrypted-notes.md); its store rules stand.

## Context
Under ADR-0018 Leaf kept one notes password on the Mac, and once one was kept every later Encrypt sealed the note
with it, through Touch ID, and wrote its hint into the note. The owner encrypted a note "with Touch ID" and was then
shown a password field and a hint they had never set: the installed Leaf had kept a password from an earlier,
forgotten time. Nothing showed that a password existed, which one a note used, or let anyone change it. The owner
asked for encryption that never surprises, and decided (2026-12-04):

- by default a note is encrypted with Touch ID only, nothing to remember;
- Settings choose how new notes are encrypted: Touch ID, Password, or both;
- with a password, each note has its own password and its own hint, typed when it is encrypted;
- a Touch ID note opens only on the Mac that encrypted it, which they accept;
- the hint shows only after a wrong password;
- an unlocked note's More menu has Change Password…;
- only this Mac runs Leaf.

## Decision
- **A key per note.** A random 256-bit note key seals the body (AES-256-GCM, a new nonce each save). The block's
  header carries that key sealed once per way of opening it (an *opening*), and the whole header is authenticated
  with the body, so a changed or swapped opening does not open.
- **Format, version 2.** The body is still one armored `-----BEGIN LEAF ENCRYPTED NOTE-----` block, of
  `2 · count (1…4) · count × [kind · length (UInt16 BE) · payload] · nonce (12) · ciphertext · tag (16)`.
  - Kind 1, password: rounds (UInt32 BE, 1…10,000,000) · salt (16) · the note key sealed with PBKDF2-HMAC-SHA256 of
    the password in NFC (600,000 rounds).
  - Kind 2, this Mac: the Mac's identifier (16) · the enclave key's public half (64) · an ephemeral public key (64) ·
    the note key sealed with HKDF-SHA256 (info "Leaf note key") of the two keys' agreement · the enclave key's blob
    (1…1,024 bytes).
  - Each sealed note key is AES-GCM with the bytes `[2, kind]` authenticated. Openings of an unknown kind are
    skipped; a damaged count, length or round count leaves the note sealed and unopened, never read as text. The
    writer refuses an enclave key the reader would skip (`NoteCipherError.unusableEnclaveKey`), so a note is never
    sealed for a way in that cannot open it.
- **Touch ID** (`NoteEnclave`, App): each note encrypted for Touch ID gets a Secure Enclave P256 key of its own
  (`.privateKeyUsage`, `.userPresence`). Making it, and sealing for its public half, ask nothing, so Encrypt seals at
  once; opening asks for Touch ID or the Mac's password, and the system's prompt names the note. A cancel changes
  nothing. The Mac's identifier is its hardware UUID hashed (SHA-256 of "Leaf Mac <UUID>", 16 bytes), so the lock can
  tell without a touch whether this Mac can open the note, and wiped settings do not change it; where it cannot be
  read, the enclave is tried. Testing runs never make or use an enclave opening, so no test asks for Touch ID.
- **The lock shows only the ways the note opens:** Unlock with Touch ID (Return does the same) when this Mac can;
  Use Password… when the note also has a password; the field at once when the password is the only way; "opens only
  on the Mac that encrypted it" for a Touch ID note from another Mac; "encrypted by a newer version of Leaf" for a
  block of an unknown version; "the encrypted text is damaged" when the key opens but the text does not (said only of
  the version in view, and never of a version 1 note, whose password cannot be told from its text). The hint shows
  after the first wrong password.
- **Encrypting** follows Settings → Encrypted Notes (Touch ID by default; Password where there is no Secure
  Enclave). Touch ID seals at once, after a one-time card saying the note opens on this Mac only. Password and Both
  ask for the note's password twice and an optional hint; nothing is filled in from before.
- **Change Password…** (More, File; an unlocked note with a password) makes a new note key: the body and every
  opening are sealed anew, every Touch ID one (this Mac's and other Macs') through its public half without a touch, and
  the hint is rewritten. The
  old password then opens only copies made before (backups, Time Machine). The old password is not asked: the note is
  already open in the sheet.
- **Version 1** (ADR-0018) notes still open, with their password or the password an earlier Leaf kept
  (`NotesPassword`, now only for this), and stay version 1 when saved; Change Password on one writes version 2.
  Nothing new is written as version 1, and the kept password is never used to encrypt again.
- **Merges** stay as ADR-0018 has them: a version the note key opens merges as plain text; one it cannot open is kept
  as a conflict copy, still sealed, and ours is written.

## Consequences
- A note encrypted with Touch ID alone is lost if this Mac is erased or replaced; Settings and the one-time card say
  so. Both (Touch ID and a password) keeps a way in from anywhere.
- A Touch ID opening takes about 630 bytes of the block (the enclave key's blob is 427 on the owner's Mac), some 850
  characters of base64 in the file.
- An older Leaf shows a version 2 block as text (ADR-0018's reader takes version 1 only); only this Mac runs Leaf.
- Adding Touch ID to a note on a second Mac, and switching a note from one way to another other than by Remove
  Encryption and Encrypt, are not built; the format has room for both.
- The password an earlier Leaf kept stays in the defaults (the owner's opens no note); there is no setting to forget
  it.
