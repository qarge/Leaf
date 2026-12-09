# ADR-0018: Encrypted notes seal the body with a password that Touch ID releases

**Status:** Accepted, 2026-10-17; "What is sealed" is changed by [ADR-0020](0020-encrypted-notes-sealed-whole.md) (2026-12-06); the one notes password and its Touch ID are replaced by
[ADR-0019](0019-encrypted-notes-touch-id-and-own-passwords.md) (2026-12-04), which keeps the store rules and opens
the version 1 blocks this one writes. The owner asked for the roadmap's encrypted notes without questions; every
choice below was Claude's call, made for them to review.

## Context
The roadmap lists "Encrypted notes with Touch ID". Notes are plain `.md` files in a folder that may sync through
iCloud Drive and is copied by Leaf's backups (ADR-0005, ADR-0013), so the text has to be protected in the file itself,
not only on screen. Leaf is ad-hoc signed (ADR-0009). A spike of 2026-10-17 showed that such a build cannot use the
data protection keychain (`SecItemAdd` with `kSecUseDataProtectionKeychain` fails with -34018, a missing
entitlement), the only keychain whose items Touch ID can guard. A CryptoKit Secure Enclave key with
`.userPresence` is created and used without an entitlement, and using it asks for Touch ID or the Mac's password.

## Decision
- **What is sealed:** the note's body. (Changed by [ADR-0020](0020-encrypted-notes-sealed-whole.md): the person's own frontmatter and the pictures are sealed too; the title stays readable.) The frontmatter (Leaf's keys and the user's own, so storage invariant 4 holds)
  and the file name, which is the title, stay readable, as in Apple Notes. Pictures in `attachments` stay plain files.
- **Format:** the body becomes one armored block,
  ```
  -----BEGIN LEAF ENCRYPTED NOTE-----
  <base64, 64 characters a line>
  -----END LEAF ENCRYPTED NOTE-----
  ```
  of version (1 byte, 1) · PBKDF2 rounds (UInt32, big-endian) · salt (16 bytes) · AES-GCM nonce (12) · ciphertext ·
  tag (16). The key is PBKDF2-HMAC-SHA256 of the password in NFC (so the same password typed on another keyboard
  opens it) over the salt, 600,000 rounds (about 0.13 s on an M1 Pro), 32 bytes; AES-256-GCM authenticates the
  version, rounds and salt too. Each save draws a new nonce and keeps the salt, so the key derived once opens every
  later version of the note. Built from CryptoKit and CommonCrypto: no dependency.
- **One password** for the notes, typed twice when a note is encrypted on a Mac that keeps none yet, with an
  optional hint (`password-hint`, one of Leaf's own frontmatter keys). There is no recovery: a forgotten password
  loses the note, and the card that asks for it says so.
- **Touch ID** (`NotesPassword`, App): the password is sealed to a Secure Enclave P256 key-agreement key
  (`.privateKeyUsage`, `.userPresence`): an ephemeral key's agreement with it, HKDF-SHA256, AES-GCM. The key's
  encrypted blob, the ephemeral public key and the sealed password are kept in `Preferences.store`; only this Mac's
  Secure Enclave, after Touch ID or the Mac's password, opens them. Typing a password that opens a note keeps it when
  none is kept yet. A Mac without a Secure Enclave, and testing runs, keep nothing: the password is typed each time.
- **Store rules** (`NoteStore`, `NoteCipher` in LeafCore): an unlocked note carries its key (`Note.lock`), and `save`
  seals its body, so the recovery journal and the file only ever hold the sealed text. A save that meets an outside
  change decrypts the other version with the note's key and merges the plain texts; one it cannot decrypt (another
  password) is kept as a conflict copy, still sealed. A note sealed on disk is never written in plain text, except by
  `removeEncryption`: one guard in `save` refuses it for every caller. A locked note keeps its file name when renamed
  or put back, since its title cannot be read. Its summary has the file name for a title and no preview or body, so
  nothing inside it reaches the gallery's search, Spotlight, tag suggestions or reminders.
- **Locking:** only the note in the sheet is ever unlocked, and it locks again when the sheet hides (Esc, a click
  outside, the shortcut). Its plain text then leaves the editor and the store; the key goes with it. Encrypted notes
  do not open in their own windows, which stay on screen while the sheet hides.

## Consequences
- Copies made before a note was encrypted (Leaf's backups, Time Machine, iCloud's versions, exports) keep their
  plain text. Encrypting protects the note from then on.
- The title, the frontmatter and the pictures of an encrypted note can be read by anyone who can read the folder.
- Reminders inside an encrypted note do not fire, and its links keep every picture (ADR-0015's sweep cannot read it).
- Changing the password and forgetting the kept one are not built yet. A Developer ID build could keep the password
  in the data protection keychain instead.
