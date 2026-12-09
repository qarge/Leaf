# Encrypted Notes Sealed Whole Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or
> superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** An encrypted note keeps nothing a person wrote readable apart from its title: its own frontmatter lines move
inside the sealed block (format version 3), and its pictures become sealed files whose keys live in their links.

**Architecture:** LeafCore gains the version 3 document (`NoteText.sealed`/`opened`), sealed picture files
(`SealedPicture`), the link rewriting (`PictureSealing`) and the removal of plain originals with a held-back list
(`NoteStore.removeOriginals`). The Editor reads every picture through one function that opens sealed ones. The app
runs the steps at Encrypt, at the first unlock of an older note, before a note locks, and at Remove Encryption.

**Tech Stack:** Swift 6, CryptoKit (AES-256-GCM), Swift Testing (package), XCTest (UI).

**Spec:** [docs/superpowers/specs/2026-12-06-whole-note-encryption-design.md](../specs/2026-12-06-whole-note-encryption-design.md)

## Global Constraints

- Storage invariants 1-5 (ADR-0005) and CLAUDE.md's storage and encrypted notes rules hold. A save still goes
  journal → coordinated safe write → journal entry deleted, and the journal and the file hold only sealed text.
- Frontmatter lines Leaf does not understand round-trip byte for byte, through encryption and back; only their place
  relative to Leaf's own lines may change.
- No dependency: CryptoKit and CommonCrypto only.
- Testing runs never use the Secure Enclave: tests use password openings. UI tests type passwords, never trigger Touch
  ID, never write `NSPasteboard.general`, never type non-ASCII, never open URLs.
- A plain picture is deleted only after its sealed copy was read back and matched and the sealed note was saved; for
  good, never to the macOS Trash.
- Only this Mac runs Leaf (the owner's word of 2026-12-04): a format an older Leaf cannot read is acceptable.
- Every new file starts with the SPDX header; never "open source"; comments name their source (CV-9.3); UI words in
  English and Russian (`scripts/check-translations.sh`).
- Commits: Conventional Commits, one finished step each, no Claude attribution, never push. Quit the installed Leaf
  before `xcodebuild test` (`osascript -e 'tell application id "io.github.qarge.Leaf" to quit'`), run UI tests under
  `caffeinate -d`, and `scripts/install.sh` at the end.

## Review Focus

1. **Encrypt while a pasted picture is still being written.** Its file is the empty claim of `Attachments.reserve`.
   Expected: it is never sealed empty; its link stays plain until the next step that converts links (Task 5's
   `anEmptyClaimIsNotSealed`).
2. **One file linked twice, in this note or by another note.** Expected: one sealed copy for both links; the original
   stays while another note names it (Task 5's `eachFileIsSealedOnce`, Task 6's `anOriginalAnotherNoteNamesStays`).
3. **Names with spaces, Cyrillic and percent-encoding** (`attachments/%D0%A4%D0%BE%D1%82%D0%BE%201.png`). Expected:
   found, sealed, and given back by Remove Encryption under the same name (Task 5's `oddNamesRoundTrip`).
4. **⌘Z right after Encrypt or the upgrade.** Expected: no plain link to a deleted original comes back (Task 7's
   `testUndoAfterEncryptKeepsTheSealedLink`).
5. **A failure between sealing the copies and saving the note.** Expected: every original is still on disk; only
   orphan sealed copies are left (Task 5's `sealingNeverTouchesAnOriginal`; Task 7 removes originals only after the
   save returned).

---

### Task 1: Version 3 blocks seal the whole note

**Files:**
- Modify: `Sources/LeafCore/NoteCipher.swift`
- Create: `Sources/LeafCore/SealedNote.swift`
- Test: `Tests/LeafCoreTests/SealedNoteTests.swift` (new), `Tests/LeafCoreTests/NoteCipherTests.swift`

**Interfaces:**
- Produces:
  - `NoteCipher.knownVersions = 1...3`. Every lock Leaf builds (`newLock`, `changingPassword`) writes header byte 3.
    `parse` reads 2 and 3 alike; `Block.version` keeps the byte. The openings' own AAD stays `[2, kind]`.
  - `extension NoteLock { public var version: UInt8 { get }; public var sealingWhole: NoteLock? { get } }`: version
    2 gives the same key and header with byte 3; version 3 gives itself; version 1 gives nil.
  - `extension NoteText { public func sealed(with lock: NoteLock, keepingPlain keys: Set<String>) throws -> NoteText;
    public func opened(with lock: NoteLock) throws -> NoteText }`
- Rules for `sealed` with a version 3 lock:
  - The frontmatter's lines are split by key. A key line in `keys`, with the indented or `- ` lines under it, stays
    plain. Every other line (other keys and their lines, `#` comments, blank lines) goes inside, in order.
  - The plaintext is always an inner frontmatter block, then the body: `---\n---\n` when no line goes inside. A body
    that starts with a `---` block is therefore never read as frontmatter.
  - The plain frontmatter keeps its fences only when a line is left. CRLF stays as written.
  - With a version 1 or 2 lock, only the body is sealed, as today.
- Rules for `opened`: version 1 and 2 open the body only. Version 3 parses the plaintext with `NoteText(parsing:)` and
  puts its inner lines after the plain lines, before the closing fence.

- [ ] **Step 1: Write the failing tests** in `SealedNoteTests` (`@testable import LeafCore`, a password lock of 1,000
  rounds, `keys = NoteStore.ownKeys`; a version 2 lock for tests is
  `NoteLock(key: lock.key, header: Data([2]) + lock.header.dropFirst())`):
  - `theWholeNoteIsSealedBesideLeafsOwnKeys`:
    `"---\nid: X\ntags: secret\npinned: true\n# mine\n---\nBody\n"` sealed. Expect frontmatter
    `"---\nid: X\npinned: true\n---\n"`, `NoteCipher.version(of: sealed.body) == 3`, and the body not to contain
    `"secret"`. `opened(with:)` gives `"---\nid: X\npinned: true\ntags: secret\n# mine\n---\nBody\n"`.
  - `linesUnderAKeyTravelWithIt`: `"aliases:\r\n  - a\r\n  - b\r\n"` under CRLF fences goes inside whole and comes back
    byte for byte.
  - `aBodyStartingWithAFrontmatterLikeBlockStaysBody`: frontmatter `id` only, body `"---\nkey: v\n---\nText"`. Opened
    is equal to the original.
  - `version1And2SealTheBodyOnly`: with `NoteCipher.version1Lock` and the version 2 lock, the frontmatter stays as
    given. A version 2 body starting with `"---\nkey: v\n---\n"` opens with that text still in the body.
  - `aVersion2LockSealsWholeOnceUpgraded`: `v2.sealingWhole?.version == 3`, and its seal opens with
    `NoteCipher.lock(opening:password:)` and the same password. `version1Lock(...).sealingWhole == nil`.
  - `noteTextsRoundTrip` (arguments: no frontmatter; only Leaf's keys; only the person's; mixed, Leaf's first; emoji
    and Cyrillic values): `opened(sealed(x)) == x`.
  - `NoteCipherTests.aBlockOfANewerVersionIsSealedButNeverOpens` and
    `EncryptedNoteTests.aNoteFromANewerLeafStaysLocked` use version byte 4 (they used 3).
- [ ] **Step 2: Run** `swift test --filter 'SealedNoteTests|NoteCipherTests'`. Expected: FAIL (the functions are
  missing; version 3 is unknown).
- [ ] **Step 3: Implement** the interfaces above in `NoteCipher.swift` (versions, header byte, `NoteLock` extension)
  and `SealedNote.swift` (the `NoteText` extension).
- [ ] **Step 4: Run** `swift test --filter 'SealedNoteTests|NoteCipherTests|EncryptedNoteTests'`. Expected: PASS.
- [ ] **Step 5: Commit** `feat(core): version 3 blocks seal a note's own frontmatter with its body`

### Task 2: The store reads and writes whole sealed notes

**Files:**
- Modify: `Sources/LeafCore/NoteStore.swift`: `Note.locked()`, `sealed(_:with:)`, `merge`, `reloadIfChanged`,
  `unlock`, `forgetUnlock`, `lock`.
- Test: `Tests/LeafCoreTests/EncryptedNoteTests.swift`

**Interfaces:**
- Consumes: Task 1's `sealed(with:keepingPlain:)` (always with `NoteStore.ownKeys`), `opened(with:)` and
  `sealingWhole`.
- Produces:
  - `NoteStore.unlock(_:with:)` returns the note under `key.sealingWhole ?? key`, so a version 2 note's next save
    writes version 3.
  - After `forgetUnlock` and `lock`, the store's base is the file's sealed text exactly, plain frontmatter included.
    Keep that text at `unlock` rather than rebuilding it.

- [ ] **Step 1: Write the failing tests** in `EncryptedNoteTests`:
  - `anEncryptedFileShowsOnlyLeafsKeys`: a note with `tags: x` in its frontmatter, encrypted. The file's frontmatter
    holds `id`, `created` and the hint, and the file contains no `tags`. The recovery folder is empty after the save.
  - `unlockingBringsTheOwnLinesBack`: lock, reopen, unlock. `note.text["tags"] == "x"`.
  - `aVersion2NoteBecomesVersion3AtItsNextSave`: a file sealed with a version 2 lock, with `tags: x` plain. Open,
    unlock, save. The block's version is 3 and the plain frontmatter has no `tags`.
  - `aVersion1NoteKeepsItsFrontmatterPlain`: the same with `version1Lock`. The block's version stays 1 and `tags: x`
    stays plain.
  - `aChangeOnDiskToTheInnerFrontmatterMerges`: another writer seals, under the same key, a version with
    `tags: y` and an edited last line. Our save of an edited first line merges all three.
  - `aPinOnALockedVersion3NoteKeepsTheInnerLines`: `pinned: true` set on the locked note and saved. The note unlocks
    with `tags: x` and its body.
  - `removingEncryptionWritesTheFrontmatterBack`: the plain file's frontmatter has every line it had, Leaf's first.
  - `forgetUnlockLeavesTheSealedBase`: unlock, forgetUnlock, then a pin save of the locked note writes no conflict
    copy.
  - `aConflictCopyOfAnEncryptedNoteHoldsNoOwnLines`: another writer seals a version under another key (two sealed
    bodies, never merged). Every file in the notes folder, the conflict copy included, contains no `tags`.
- [ ] **Step 2: Run** `swift test --filter EncryptedNoteTests`. Expected: FAIL.
- [ ] **Step 3: Implement** the interfaces above, replacing each body-only `NoteCipher.seal`/`open` in the listed
  functions.
- [ ] **Step 4: Run** `swift test`. Expected: PASS, every suite.
- [ ] **Step 5: Commit** `feat(core): the store keeps an encrypted note's own frontmatter inside its block`

### Task 3: Sealed picture files

**Files:**
- Create: `Sources/LeafCore/SealedPicture.swift`, `Tests/LeafCoreTests/SealedPictureTests.swift`
- Modify: `Sources/LeafCore/Attachments.swift`: `reserveSealed`, `linkPath`, `stillNamed`.
- Modify: `Sources/Editor/MarkdownEditor.swift`: `markdownPath` calls `Attachments.linkPath`. Task 4 adds the
  module dependency, so do Task 4 Step 3's `Package.swift` line here.
- Test: `Tests/LeafCoreTests/AttachmentCleanupTests.swift`

**Interfaces:**
- Produces:
  ```swift
  public enum SealedPicture {
      public static let fileExtension = "leafpic"
      public static func newKey() -> SymmetricKey                       // 256 bits
      public static func seal(_ bytes: Data, named name: String, with key: SymmetricKey) throws -> Data
      public static func open(_ file: Data, with key: SymmetricKey) throws -> (name: String, bytes: Data)
      /// `relativePath` written as a link, then `#key=` and the key in base64url without padding (43 characters).
      public static func link(to relativePath: String, key: SymmetricKey) -> String
      /// The path and key of a source; the key only from a trailing `#key=` of 43 base64url characters on a path
      /// ending in `.leafpic`. Any other source comes back whole, key nil.
      public static func parts(of source: String) -> (path: String, key: SymmetricKey?)
  }
  public enum SealedPictureError: Error, Equatable { case notSealed, cannotOpen }
  extension Attachments {
      /// `reserve` under a random name of 10 ASCII letters and digits, with `SealedPicture.fileExtension`.
      public static func reserveSealed(in notesFolder: URL) throws -> (url: URL, relativePath: String)
      /// A relative path as a note writes it: percent-encoded as `MarkdownEditor.markdownPath` did (URL path
      /// characters, parentheses encoded, so a `#` in a plain name becomes `%23`). A sealed link's `#key=` fragment
      /// (the form `parts(of:)` reads) is kept as it is.
      public static func linkPath(_ relativePath: String) -> String
  }
  ```
- `stillNamed(_:inFilesUnder:skipping:)` gains `trustingVersion3: Bool = false`. Only `removeOriginals` (Task 6)
  passes true. The delete-forever sweep keeps today's rule, where every sealed note keeps every picture (the spec's
  "What does not change").
- `files(namedIn:)` and `names(_:in:)` need no change: a sealed link holds its file's name.
- Byte layout (Claude's call, as the spec leaves it to the builder):
  - `"LEAFPIC"` (7 ASCII bytes) and version `0x01`;
  - then the AES-GCM combined box (nonce 12, ciphertext, tag 16), which authenticates those 8 bytes;
  - the plaintext is the name's UTF-8 length (UInt16, big-endian, at most 255), the name, then the bytes.
- `stillNamed` with `trustingVersion3`: a version 3 sealed note is skipped (it links no plain picture) when no file
  in `pictures` ends in `.leafpic`. Any other sealed note still answers nil.

- [ ] **Step 1: Write the failing tests:**
  - `aSealedPictureOpensWithItsKeyOnly`: the name `"Фото 1.png"` and the bytes come back; another key throws
    `.cannotOpen`.
  - `aChangedByteDoesNotOpen`: one byte flipped in the magic, the version, the nonce, the ciphertext and the tag, in
    turn; each throws.
  - `theKeyTravelsInTheLink`: `parts(of: link(to:key:))` gives the path and the same key bytes.
    `"attachments/photo#1.png"` and `"attachments/a.png#key=<43 chars>"` come back whole with key nil.
  - `aSealedFileHoldsNoPlainBytes`: the sealed file of a PNG does not contain the PNG's first 16 bytes or its name.
  - `aSealedNameIsRandomAndClaimed`: two `reserveSealed` paths match `^attachments/[A-Za-z0-9]{10}\.leafpic$`, differ,
    and both files exist.
  - `linkPathEncodesAsTheEditorDid`: `"attachments/a (1).png"` becomes `"attachments/a%20%281%29.png"`,
    `"attachments/photo#1.png"` becomes `"attachments/photo%231.png"`, and a `link(to:key:)` comes back unchanged.
  - In `AttachmentCleanupTests`:
    - `aVersion3NoteLinksNoPlainPicture`: a v3 note in the folder; with `trustingVersion3: true`,
      `stillNamed([a.png])` is `[]`.
    - `theSweepStillKeepsEverythingForAVersion3Note`: the same without the flag gives nil.
    - `aVersion2NoteStillKeepsEveryPicture`: a v2 note with the flag gives nil.
    - `aSealedPictureIsKeptWhileAnyEncryptedNoteMayNameIt`: `x.leafpic` with a v3 note and the flag gives nil.
    - `aPlainNoteLinkingASealedPictureKeepsIt`: a plain note holding `link(to: "attachments/x.leafpic", key:)` gives
      `[x.leafpic]`.
- [ ] **Step 2: Run** `swift test --filter 'SealedPictureTests|AttachmentCleanupTests|AttachmentsTests'`. Expected:
  FAIL.
- [ ] **Step 3: Implement** the interfaces above. `reserveSealed` calls `reserve` with the random name.
- [ ] **Step 4: Run** `swift test`. Expected: PASS.
- [ ] **Step 5: Commit** `feat(core): sealed picture files with their keys in their links`

### Task 4: One picture reader for the editor and the exports

**Files:**
- Modify: `Package.swift` (`Editor` depends on `MarkdownEngine` and `LeafCore`), and `docs/ARCHITECTURE.md`'s module
  table and graph line.
- Modify: `Sources/Editor/MarkdownEditor.swift`: `pictureURL`, the new `pictureData`, `load`.
- Modify: `Sources/Editor/Export.swift`: `dataAddress`, `storedPicture`, `hasStoredPictures`, `attributedText`, `pdf`.
- Test: `Tests/EditorTests/ImageTests.swift`, `Tests/EditorTests/ExportTests.swift`

**Interfaces:**
- Consumes: Task 3's `SealedPicture.parts`, `open`.
- Produces:
  ```swift
  extension MarkdownEditor {
      /// The bytes and the file name (a sealed picture's own name) of the picture `source` names; nil when missing,
      /// not a regular file, over `largestPicture`, or sealed and not opened by the link's key.
      nonisolated static func pictureData(for source: String, in folder: URL?) -> (bytes: Data, name: String)?
  }
  ```
  - `pictureURL(for:in:)` finds the file of `SealedPicture.parts(of: source).path`.
  - `load`, `dataAddress` and `storedPicture` read only through `pictureData`; the media type comes from the name.
  - `attributedText` builds its page with `htmlPage(title:webImages: false, pictureAddress:)` and `dataAddress`, as
    the HTML export does, so the importer reads no file. If AppKit's importer drops `data:` pictures (the test below
    shows it), put each picture in as an `NSTextAttachment` of the bytes instead, and record the ruling.
  - `pdf` renders into memory (`NSPrintOperation.pdfOperation(with:inside:to:printInfo:)` with `NSMutableData`) and
    writes no temporary file.

- [ ] **Step 1: Write the failing tests:**
  - `ImageTests.aSealedPictureShowsWithTheKeyInItsLink`: a sealed PNG in a temporary `attachments`.
    `pictureData(for: link, in: folder)?.bytes` is the PNG; `image(for:width:)` is non-nil once loaded (the suite's
    existing wait).
  - `ImageTests.aSealedPictureWithoutItsKeyIsMissing`: the path without the fragment gives nil.
  - `ExportTests.htmlCarriesASealedPictureAsData`: the page holds `data:image/png;base64,` plus the PNG's base64, and
    no `.leafpic`.
  - `ExportTests.richTextCarriesASealedPicture`: `hasStoredPictures` is true, and `attributedText` has an
    `.attachment`.
  - `ExportTests.aPDFLeavesNothingInTheTemporaryFolder`: the data starts with `%PDF`, the temporary folder's `.pdf`
    files are the same before and after, and a note of 300 lines still gives more than one page
    (`PDFDocument(data:)?.pageCount`).
- [ ] **Step 2: Run** `swift test --filter 'ImageTests|ExportTests'`. Expected: FAIL.
- [ ] **Step 3: Implement** the interfaces above.
- [ ] **Step 4: Run** `swift test`. Expected: PASS, the existing export and picture tests included.
- [ ] **Step 5: Commit** `feat(editor): every picture is read through one reader that opens sealed ones`

### Task 5: Sealing and unsealing a note's pictures

**Files:**
- Modify: `Package.swift` (`LeafCore` depends on `MarkdownEngine`), `docs/ARCHITECTURE.md`
- Create: `Sources/LeafCore/PictureSealing.swift`, `Tests/LeafCoreTests/PictureSealingTests.swift`

**Interfaces:**
- Consumes: Task 3's `SealedPicture`, `Attachments.reserveSealed`, `linkPath`.
- Produces:
  ```swift
  public struct SealedLinks: Sendable, Equatable {
      public var body: String
      /// Plain files in `attachments` that every link in `body` now names sealed.
      public var originals: [URL]
      /// Picture links left as written: outside `attachments`, from the web, missing, or still being written.
      public var leftPlain: Int
      /// Links that are not pictures (`.link(destination:)`) to files in `attachments`: they stay plain files and
      /// the "stays readable" message counts them (the spec's "Other files in `attachments`").
      public var otherFiles: Int
  }
  public enum PictureSealing {
      /// The plain files in the notes folder's `attachments` that `body`'s picture links name.
      public static func plainLinks(in body: String, notesFolder: URL) -> [URL]
      /// One sealed copy (new key, fsynced) of each such file. Each copy is read back and opened, and it must match
      /// the original's bytes before any link to it is rewritten. Originals are never touched.
      public static func sealLinks(in body: String, notesFolder: URL) throws -> SealedLinks
      /// Each sealed picture `body` links is written back plain under its own name, or the next free one
      /// (`NoteNaming.availableURL`). Links are rewritten with `Attachments.linkPath`. Returns the sealed files read.
      public static func unsealLinks(in body: String, notesFolder: URL) throws -> (body: String, sealedCopies: [URL])
  }
  ```
  - Links are found with `MarkdownDocument(body)`'s `.image(source:width:)` and `.link(destination:)` spans, so text
    in code blocks stays as it is.
  - Only the source is replaced; alt and `|width` stay.
  - An empty file is "still being written" and stays plain.

- [ ] **Step 1: Write the failing tests:**
  - `eachFileIsSealedOnce`: the body has `a.png` twice, `b.png`, an `https:` picture and `/tmp/c.png`.
    - 2 `.leafpic` files are written, and 3 links are rewritten (both `a.png` links name one copy).
    - `originals == [a, b]`, `leftPlain == 2`; a `[doc](attachments/doc.pdf)` link beside them gives
      `otherFiles == 1` and stays as written.
    - Each copy opens to its original's bytes.
  - `sealingNeverTouchesAnOriginal`: after `sealLinks`, `a.png` and `b.png` are unchanged on disk.
  - `anEmptyClaimIsNotSealed`: a 0-byte `a.png`. Its link stays, `leftPlain == 1`, and `plainLinks` lists it.
  - `aLinkInACodeBlockStaysText`.
  - `widthAndAltAreKept`: `![Cat|300](attachments/a.png)` becomes `![Cat|300](attachments/<10>.leafpic#key=<43>)`.
  - `oddNamesRoundTrip`:
    - `![](attachments/%D0%A4%D0%BE%D1%82%D0%BE%201.png)` is sealed, the original is deleted by the test, then
      unsealed.
    - `Фото 1.png` holds the bytes again, and the link is `attachments/%D0%A4%D0%BE%D1%82%D0%BE%201.png`.
    - When `Фото 1.png` exists meanwhile, the next free name is used and linked instead.
  - `twoLinksToOneSealedFileUnsealOnce`.
- [ ] **Step 2: Run** `swift test --filter PictureSealingTests`. Expected: FAIL.
- [ ] **Step 3: Implement** `PictureSealing`.
- [ ] **Step 4: Run** `swift test`. Expected: PASS.
- [ ] **Step 5: Commit** `feat(core): an encrypted note's pictures are sealed and given back through their links`

### Task 6: Originals removed for good, or held back until they can be

**Files:**
- Modify: `Sources/LeafCore/NoteStore.swift`: init parameter `heldBackList`, `removeOriginals`, `retryHeldBack`.
- Create: `Tests/LeafCoreTests/HeldBackPicturesTests.swift`

**Interfaces:**
- Consumes: Task 3's `stillNamed` rule.
- Produces:
  ```swift
  public struct PictureRemoval: Sendable, Equatable {
      public var removed: [URL]
      public var namedElsewhere: [URL]   // another note or file names them: they stay
      public var heldBack: [URL]         // could not be checked: remembered when asked, removed later
      public var olderNotes: [URL]       // the version 1 and 2 notes that keep them back
  }
  extension NoteStore {
      public func removeOriginals(
          _ originals: [URL], keepingThoseNamedIn texts: [String], remembering: Bool = true) -> PictureRemoval
      @discardableResult public func retryHeldBack(keepingThoseNamedIn texts: [String]) -> PictureRemoval
  }
  ```
  - The `NoteStore` init gains `heldBackList: URL? = nil`. The default is
    `recoveryFolder.deletingLastPathComponent().appending(path: "Held-back pictures.json")`, beside the recovery
    folder and never inside it, since recovery lists that folder. It holds a JSON array of paths relative to the notes
    folder. A list that is missing or cannot be read counts as empty.
  - Whether a file still names an original is `Attachments.stillNamed(…, trustingVersion3: true)`.
  - Removal is a coordinated `.forDeleting` and `FileManager.removeItem`.
  - `texts` are the open, unlocked note's text, which the files on disk cannot show.
  - `olderNotes` are the sealed notes of version 1 or 2 under the notes folder, its notebooks, the archive and
    `.trash`.

- [ ] **Step 1: Write the failing tests:**
  - `anOriginalNoOtherNoteNamesIsDeletedForGood`: the file is gone, and `removed == [a]`.
  - `anOriginalAnotherNoteNamesStays`: a plain note links `a.png`, giving `namedElsewhere == [a]`.
  - `theOpenNotesTextKeepsAnOriginal`: `texts = ["![](attachments/a.png)"]` keeps `a`.
  - `anOlderEncryptedNoteHoldsOriginalsBack`: a version 2 note in `.trash`.
    - `heldBack == [a]`, `olderNotes == [that note]`, and the list holds `attachments/a.png`.
    - After that note is deleted forever, `retryHeldBack` removes `a`, and the list is empty.
  - `sealedCopiesAreNotRemembered`: with `remembering: false`, the list stays empty.
  - `aLostListOnlyLeavesOriginals`: the list file is deleted. `retryHeldBack` removes nothing and does not trap.
- [ ] **Step 2: Run** `swift test --filter HeldBackPicturesTests`. Expected: FAIL.
- [ ] **Step 3: Implement** the interfaces above.
- [ ] **Step 4: Run** `swift test`. Expected: PASS.
- [ ] **Step 5: Commit** `feat(core): plain originals of sealed pictures are removed, or held back until they can be`

### Task 7: Encrypt and Remove Encryption seal and give back the pictures

**Files:**
- Modify: `App/SheetController+Encryption.swift`: `encrypt(with:hint:touchID:)`, `removeEncryption()`, the new
  `showStaysReadable(_ links: SealedLinks, _ removal: PictureRemoval)`.
- Modify: `App/Localizable.xcstrings`, `UITests/SheetFlowUITests.swift`.

**Interfaces:**
- Consumes: Task 5's `sealLinks`/`unsealLinks` (called through `@concurrent nonisolated static` wrappers, off the
  main thread), Task 6's `removeOriginals`.
- The order inside the existing `autosaver.inTurn`:
  1. `current.body = editor.text`.
  2. `sealLinks`, then `current.body = links.body`.
  3. `store.encrypt`.
  4. `display(encrypted)`: a fresh undo history, used in place of `showMerged` whenever the links changed.
- After the turn: `store.removeOriginals(links.originals, keepingThoseNamedIn: [])`, then `showStaysReadable`.
- Remove Encryption mirrors it: `unsealLinks`, `store.removeEncryption`, `display`, then
  `removeOriginals(sealedCopies, keepingThoseNamedIn: [], remembering: false)`.
- `showStaysReadable` presents an informational alert (`presentAlert`) only when something stays readable.
  - Title: "Some pictures stay readable".
  - One line per count above zero:
    - "%lld also shown by other notes."
    - "%lld outside Leaf’s attachments folder or not stored on this Mac."
    - "%lld wait for older encrypted notes to be unlocked: %@. Leaf removes them afterwards by itself." The titles are
      the file names without `.md`, joined by ", ".
    - "%lld could not be checked now. Leaf tries again later." Shown when held back with no older note.
    - "%lld other files the note links stay in Leaf’s attachments folder." (`links.otherFiles`)
  - The words follow DESIGN_SYSTEM.md §4; Russian forms per §4.3.

- [ ] **Step 1: Write the failing UI tests.** Fixtures are written by the test: `notes/attachments/teal.png` (a
  64×48 PNG), and a note `Photo.md` with `Photo\n![](attachments/teal.png)`. Encrypt with password `pw1`.
  - `testEncryptingSealsThePicturesAndRemovesTheOriginals`:
    - `attachments` ends with one `.leafpic` and no `teal.png`;
    - `Photo.md` holds no `teal`;
    - the editor's value holds `.leafpic#key=`.
  - `testRemovingEncryptionBringsThePictureBack`: then More → Remove Encryption. `teal.png` returns with its bytes, no
    `.leafpic` is left, and the link is `attachments/teal.png`.
  - `testUndoAfterEncryptKeepsTheSealedLink`: ⌘Z after Encrypt. The value still holds `.leafpic#key=`.
  - `testAPictureAnotherNoteShowsStaysAndLeafSaysSo`: a second, plain note links `teal.png`. After Encrypt,
    `teal.png` stays and the alert "Some pictures stay readable" shows.
- [ ] **Step 2: Run** them (quit the installed Leaf first). Expected: FAIL.
- [ ] **Step 3: Implement** the flow above, with English and Russian strings.
- [ ] **Step 4: Run** the four tests and every test with `Encrypt`, `Password`, `Lock` or `Damaged` in its name, plus
  `scripts/check-translations.sh`. Expected: PASS.
- [ ] **Step 5: The owner looks at the alert.**
  1. `scripts/install.sh`.
  2. Ask through AskUserQuestion (options «Looks right / Looks wrong / Can't get there»): encrypt a test note
     holding a picture another note shows, and look at the message.
  3. Then check that `attachments` on disk holds what the message said.
- [ ] **Step 6: Commit** `feat(app): Encrypt seals a note's pictures and Remove Encryption gives them back`

### Task 8: The upgrade, version 1 notes, later links and pastes

**Files:**
- Modify: `App/SheetController+Encryption.swift`: `unlockNote(typed:)`, `lockNoteAfterHiding()`,
  `changePassword(to:hint:)`, and a new `finishSealing(_:)` shared by them.
- Modify: `App/SheetController+Notes.swift`: `claimPicture`, `switchTo`, and the folder open that calls
  `retryHeldBack`.
- Modify: the gallery's delete forever and Empty Trash paths: `retryHeldBack` after them.
- Modify: `UITests/SheetFlowUITests.swift`.

**Interfaces:**
- Consumes: Task 2's version 3 lock from `unlock`; Tasks 5-6.
- `finishSealing(_ note: Note) async` does the following, all silent, with no alert:
  1. Runs `sealLinks` on the editor's text when `plainLinks` finds any, or when the block on disk is older than
     version 3.
  2. Saves through the autosaver's turn.
  3. Calls `removeOriginals(…, keepingThoseNamedIn: [])`, then `retryHeldBack(keepingThoseNamedIn: [])`.
- `finishSealing` runs:
  - After a successful unlock of a version 2 note.
  - After an unlock of a version 1 note with a typed password. First:
    `store.changeLock(current, to: NoteCipher.newLock(password: typed), hint: current.text[NoteCipher.hintKey])`,
    off the main thread. A version 1 note opened through the kept password is left as it is.
  - In `lockNoteAfterHiding`, before the note locks.
  - In `switchTo`, before its `settleEdits`, when the note left is unlocked. Nothing may be awaited between
    `settleEdits` and `display` (CLAUDE.md).
  - After Change Password, when the old lock was version 1.
- `MarkdownEditor` gains `public var holdsEncryptedNote = false`, which `display` sets to `note.isEncrypted`. A
  note's own window never shows an encrypted note, so its editor keeps false. Task 9 reads the same flag.
- `claimPicture`, when `editor.holdsEncryptedNote` (the editor it is given may be a window's):
  1. `Attachments.reserveSealed`.
  2. `let key = SealedPicture.newKey()`.
  3. Return `SealedPicture.link(to: reserved.relativePath, key: key)` at once, and pass that link to
     `editor.pictureSaved(at:)` once written.
  4. Off the main thread: `Attachments.write(SealedPicture.seal(picture.data(), named: "<preferredName>.<ext>",
     with: key), to: reserved.url)`.
- Every other `retryHeldBack` call passes `[editor.text]` when the sheet's note is unlocked, otherwise `[]`.

- [ ] **Step 1: Write the failing UI tests:**
  - `testAVersion2NoteIsSealedWholeWhenUnlocked`: the `sealedForBothWays` block, under plain frontmatter
    `---\ntags: secret\n---\n`.
    - Unlock with `pw1`, then wait until the file's block starts with `Aw` (version 3).
    - The file holds no `tags: secret`, and the editor shows `Both\nsecret words`.
  - `testAPictureLinkTypedLaterIsSealedBeforeTheNoteLocks`: an encrypted note with no pictures and `teal.png` in
    `attachments`.
    - Type `![](attachments/teal.png)` (ASCII), then Esc.
    - Wait until `attachments` holds one `.leafpic` and no `teal.png`, and the note's file holds no `teal`.
- [ ] **Step 2: Run** them. Expected: FAIL.
- [ ] **Step 3: Implement** the interfaces above.
- [ ] **Step 4: Run** the two tests and the encrypted notes' UI tests. Expected: PASS.
- [ ] **Step 5: The owner pastes a picture.** A paste cannot be tested without writing the general pasteboard.
  1. `scripts/install.sh`.
  2. Ask through AskUserQuestion (options «Done / The picture doesn't show / Can't get there»): paste a screenshot
     into an encrypted test note.
  3. Then check that the newest file in `attachments` is a `.leafpic` and that no new plain picture appeared.
- [ ] **Step 6: Commit** `feat(app): older notes, later links and pasted pictures are sealed whole`

### Task 9: Copies from an encrypted note are concealed

**Files:**
- Modify: `docs/standards/` first, if a standard names the copy marks. Then CLAUDE.md's "Every copy Leaf makes carries
  `org.nspasteboard.source`" bullet, which gains "and `org.nspasteboard.ConcealedType` from an encrypted note".
- Modify: `Sources/Editor/MarkdownTextView.swift`: `NSPasteboard.concealedType`, `markAsCopiedHere(concealed:)`,
  `writeSelection`.
- Modify: `Sources/Editor/MarkdownEditor.swift`: `copyCodeBlock` and the text view's copy read Task 8's
  `holdsEncryptedNote`.
- Modify: `Sources/Editor/Export.swift`: `copyAsRichText(..., concealed: Bool = false)`.
- Modify: `App/SheetController+Export.swift`: passes `concealed: note?.isEncrypted == true`.
- Test: `Tests/EditorTests/EditorTests.swift`, `Tests/EditorTests/ExportTests.swift`

**Interfaces:**
- Produces: `NSPasteboard.concealedType = PasteboardType("org.nspasteboard.ConcealedType")`, and
  `func markAsCopiedHere(concealed: Bool = false)`. The concealed type gets an empty string beside the source type.

- [ ] **Step 1: Write the failing tests.** Each uses a private `NSPasteboard(name: .init(UUID().uuidString))`.
  - `aCopyFromAnEncryptedNoteIsConcealed`: with `holdsEncryptedNote = true`, `writeSelection(to:types:)` leaves both
    marks; with false, only the source mark.
  - `aCopiedCodeBlockFromAnEncryptedNoteIsConcealed`.
  - `ExportTests.richTextCopiedConcealedCarriesTheMark`.
- [ ] **Step 2: Run** `swift test --filter 'EditorTests|ExportTests'`. Expected: FAIL.
- [ ] **Step 3: Implement** the interfaces above.
- [ ] **Step 4: Run** `swift test`. Expected: PASS.
- [ ] **Step 5: Commit** `feat(editor): copies from an encrypted note are concealed from clipboard managers`

### Task 10: Records and checks

**Files:**
- Create: `docs/adr/0020-encrypted-notes-sealed-whole.md`. It records the spec's decisions and changes ADR-0018's
  "What is sealed", which gets a line pointing at it. Add it to the `docs/adr/README.md` index.
- Modify:
  - CLAUDE.md's encrypted notes bullets: version 3, sealed pictures and their keys, the held-back list, the
    `stillNamed` rule, concealed copies.
  - `docs/ARCHITECTURE.md`'s encryption section, which still describes version 1.
  - CHANGELOG, `docs/HISTORY.md`, and README's roadmap where it lists encrypted notes.

- [ ] **Step 1:** Write the records above.
- [ ] **Step 2: Run the checks:**
  - `swift test`;
  - `swift format lint --strict --recursive Sources Tests App UITests Package.swift`;
  - `scripts/check-headers.sh`, `scripts/check-translations.sh`, `scripts/check-design.sh`;
  - `xcodebuild -scheme Leaf -destination 'platform=macOS' build` with no warnings;
  - the full UI tests (installed Leaf quit, `caffeinate -d`).

  Expected: all pass.
- [ ] **Step 3: Commit** `docs: encrypted notes are sealed whole (ADR-0020)`, then run `scripts/install.sh`.
