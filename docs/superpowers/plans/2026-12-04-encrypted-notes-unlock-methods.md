# Encrypted notes with Touch ID by default and a password per note: implementation plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [x]`) syntax for tracking.

**Goal:** Encrypted notes open only in the ways they were encrypted with (Touch ID on this Mac, the note's own
password, or both), chosen in Settings, with no notes-wide password and no hint the person did not set.

**Architecture:** A version 2 armored block: each note has a random key that seals its body, and the block's header
carries that key sealed once per way of opening (a password through PBKDF2, a Secure Enclave key through ECDH and
HKDF). `NoteLock` becomes the note key plus the header, so sealing is the same for versions 1 and 2. LeafCore never
touches the enclave: the app hands it an agreement closure; tests use a software P256 key.

**Tech Stack:** Swift 6, CryptoKit, CommonCrypto (PBKDF2), LocalAuthentication, SwiftUI, Swift Testing, XCUITest.

**Spec:** `docs/superpowers/specs/2026-12-04-encrypted-notes-unlock-methods-design.md`

## Global Constraints

- Branch `feature/encrypted-notes-2026-12-04` from `cleanup/2026-10-27`; merged into it only at the owner's word.
- Every new file starts with the two SPDX lines of CLAUDE.md; never "open source"; no new dependency.
- Swift 6 strict concurrency; PBKDF2 and every enclave call run off the main thread (`@concurrent nonisolated`).
- Storage invariants and the encrypted notes rules of CLAUDE.md hold; the journal and the file only ever hold sealed
  bodies; a note sealed on disk is never written plain except by `removeEncryption`.
- Values: block version 2; PBKDF2 `defaultRounds` 600,000, `roundsLimit` 1…10,000,000; 1…4 openings; HKDF-SHA256
  with empty salt and `sharedInfo` `"Leaf note key"`, 32 bytes; a Mac identifier of 16 bytes, the hardware UUID
  hashed (`NoteEnclave.macID`, ADR-0019; a random value in the defaults was planned first).
- Testing runs never make or use an enclave opening, and no test ever triggers Touch ID.
- Every UI string has Russian in `App/Localizable.xcstrings` (`scripts/check-translations.sh`: 0 without Russian);
  strings no longer used are removed from the catalog.
- Look and copy follow `docs/standards/DESIGN_SYSTEM.md`; code follows `docs/standards/CONVENTIONS.md`.
- Each task ends green: `swift test`, the Debug build without warnings, `swift format lint --strict --recursive
  Sources Tests App UITests Package.swift`, `scripts/check-headers.sh`. Before `xcodebuild test`, quit the installed
  Leaf; run `scripts/install.sh` afterwards.
- Conventional Commits, no Claude attribution.

## Rulings made while planning

- The approved call to let a version on disk win when the note key cannot open it is dropped: only this Mac runs
  Leaf (the owner, 2026-12-04), so it cannot arise; ADR-0018's merge rule stays (the spec says so).
- An opened version 1 note stays version 1 on save (`seal` reuses its header); Change Password on it writes version 2.
- Settings do not offer to forget the old kept password: it only ever opens version 1 notes now.
- A block whose version byte is 1 keeps today's checks (absurd rounds: not sealed). Any other version byte makes the
  block sealed; it opens only if it is a well-formed version 2.

## Review Focus

- A damaged or hostile version 2 block (no openings, five, a length past the end, rounds 0xFFFFFFFF) must stay
  locked, never crash, never derive for minutes. → Task 1, `aDamagedVersion2BlockStaysSealedAndNeverOpens`.
- Edits saved many times keep the openings: Touch ID still opens after the tenth save. → Task 2,
  `aNoteSealedForTheEnclaveKeepsItsOpeningsOnEverySave`.
- Change Password on a note that also has Touch ID keeps Touch ID working and locks out the old password. → Task 1,
  `changingThePasswordLocksOutTheOldOneAndKeepsTheEnclave`.
- A version 1 note still opens with its password and stays version 1. → Task 2, `aVersion1NoteStillOpensAndStaysVersion1`.
- A note from a newer Leaf is never written plain, renamed after its title or previewed. → Task 2,
  `aNoteFromANewerLeafStaysLocked`.

---

### Task 1: The version 2 block

**Files:**
- Modify: `Sources/LeafCore/NoteCipher.swift`
- Test: `Tests/LeafCoreTests/NoteCipherTests.swift`

**Interfaces:**
- Produces:
  ```swift
  public struct NoteLock: Sendable, Equatable {   // was key + salt + rounds
      let key: SymmetricKey
      let header: Data                            // every byte before the nonce: what `seal` writes and authenticates
      public var hasPassword: Bool                // a password opening, or version 1
  }
  public struct EnclaveRecipient: Sendable {
      public init(macID: Data, publicKey: P256.KeyAgreement.PublicKey, keyBlob: Data)
  }
  public struct EnclaveOpening: Sendable, Equatable {
      public let macID: Data       // 16 bytes
      public let keyBlob: Data     // the enclave key's dataRepresentation
      public let ephemeral: Data   // P256 raw public key, 64 bytes
      let publicKey: Data          // the enclave key's public half, raw, 64 bytes
      let sealedKey: Data          // the note key, AES-GCM combined, 60 bytes
  }
  extension NoteCipher {
      static let knownVersions: ClosedRange<UInt8> = 1...2
      static func newLock(password: String?, enclave: EnclaveRecipient? = nil, rounds: UInt32 = defaultRounds) -> NoteLock
      static func lock(opening body: String, password: String) throws -> NoteLock          // versions 1 and 2
      static func lock(opening body: String, agreeing: (EnclaveOpening) throws -> SharedSecret) throws -> NoteLock
      static func changingPassword(of lock: NoteLock, to password: String, rounds: UInt32 = defaultRounds) throws -> NoteLock
      static func version(of body: String) -> UInt8?        // nil: not sealed
      static func hasPassword(_ body: String) -> Bool
      static func enclaveOpening(of body: String) -> EnclaveOpening?
      static func version1Lock(password: String, rounds: UInt32) -> NoteLock   // internal: tests make version 1 blocks
  }
  ```
  `seal(_:with:)` and `open(_:with:)` keep their signatures and work for both versions.

Layout of version 2 (every multi-byte number big-endian):

```
2 · count (UInt8, 1…4) · count × [kind (UInt8) · length (UInt16) · payload] · nonce 12 · ciphertext · tag 16
kind 1, password: rounds (UInt32) · salt 16 · note key sealed 60
kind 2, enclave:  macID 16 · publicKey 64 · ephemeral 64 · note key sealed 60 · keyBlob (the rest, 1…1024 bytes)
```

The body is AES-256-GCM under the note key with every byte before the nonce authenticated. The note key in an
opening is sealed with AES-GCM, authenticating `[2, kind]`, under PBKDF2 of the NFC password (kind 1) or under
HKDF-SHA256 of the agreement between `ephemeral` and the enclave key (kind 2). An opening of an unknown kind is
skipped. `changingPassword` draws a new note key and seals it for the new password and, through `publicKey` and a
new ephemeral key, for the old lock's enclave opening if it had one.

- [x] **Step 1: Write the failing tests.** Keep every existing test (the `newLock(password:rounds:)` calls now make
  version 2); change `theRealRoundCountIsWrittenAndRead` to read the password opening's rounds from the parsed block
  (600,000) instead of `NoteLock.rounds`, and build `anAbsurdRoundCountIsNotSealed` from `version1Lock`. Add, with a
  software enclave `let mac = P256.KeyAgreement.PrivateKey()` and `EnclaveRecipient(macID: Data(repeating: 7, count:
  16), publicKey: mac.publicKey, keyBlob: Data("blob".utf8))`, agreeing by
  `try mac.sharedSecretFromKeyAgreement(with: .init(rawRepresentation: opening.ephemeral))`:
  - `theEnclaveOpensANoteSealedForIt`: sealed for the enclave alone opens through the closure (which sees the blob
    and the mac ID); `hasPassword` false; any password throws `.cannotOpen`; another software key throws `.cannotOpen`.
  - `eitherWayOpensANoteSealedForBoth`: the password and the enclave each open it; `hasPassword` true;
    `enclaveOpening(of:)?.macID` is the recipient's.
  - `changingThePasswordLocksOutTheOldOneAndKeepsTheEnclave`: after `changingPassword(of: both, to: "new")`, a new
    seal opens with "new" and with the enclave, not with the old password; a block sealed before cannot be opened
    with the changed lock.
  - `aVersion1BlockStillOpensAndStaysVersion1`: `version1Lock` seals version 1; `lock(opening:password:)` gives an
    equal lock; sealing again gives version 1; `enclaveOpening` nil; `hasPassword` true.
  - `changingAVersion1PasswordMakesVersion2`.
  - `aBlockOfANewerVersionIsSealedButNeverOpens`: `armor(Data([3]) + Data(repeating: 0, count: 80))` is sealed,
    version 3, opens with nothing.
  - `aDamagedVersion2BlockStaysSealedAndNeverOpens(_:)` with arguments: count 0, count 5, an opening length past the
    end, a password opening with rounds `0xFFFF_FFFF`, a block cut after its openings. Each is sealed and every
    `lock(opening:…)` throws `.cannotOpen` at once.
  - In `aWrongPasswordOrAChangedByteDoesNotOpen`, also flip one byte inside the openings.
- [x] **Step 2: Run** `swift test --filter NoteCipherTests`. Expected: the new tests fail to compile or fail.
- [x] **Step 3: Implement** the interfaces above in `NoteCipher.swift`: one internal parser of the blob (version,
  header, openings, box) used by `isSealed`, `open`, both `lock(opening:)` and the readers; `blob(of:)` accepts any
  version byte, with today's checks for version 1.
- [x] **Step 4: Run** `swift test`. Expected: all pass.
- [x] **Step 5: Commit** `feat(core): a note's key sealed once per way of opening it`.

### Task 2: The store changes a note's lock

**Files:**
- Modify: `Sources/LeafCore/NoteStore.swift` (the encryption section, ~610-670)
- Test: `Tests/LeafCoreTests/EncryptedNoteTests.swift`

**Interfaces:**
- Consumes: Task 1.
- Produces: `public func changeLock(_ note: Note, to key: NoteLock, hint: String?) throws -> Note` on `NoteStore`:
  writes the note sealed with `key`, merging a version on disk through the note's old key, with the hint on one line
  (the same normalization as `encrypt`; nil or empty removes `password-hint`).

- [x] **Step 1: Write the failing tests:**
  - `aNoteSealedForTheEnclaveKeepsItsOpeningsOnEverySave`: encrypt with a software-enclave lock and no hint; save ten
    edits; a fresh `NoteStore` on the folder opens it locked; it unlocks through the closure; the file has no
    `password-hint` and `NoteCipher.hasPassword` is false.
  - `changingThePasswordRewritesTheNoteForTheNewOneAndItsHint`: encrypted with "old", hint "h1", a user key `mood:
    glad`; `changeLock(to: changingPassword(of:to: "new"), hint: "h2")`; a fresh store's copy does not open with
    "old", opens with "new" to the same body; `password-hint: h2`, `mood: glad` kept; no conflict copy.
  - `aVersion1NoteStillOpensAndStaysVersion1`: encrypted with `version1Lock`, edited and saved; the file's block is
    version 1 and opens with its password.
  - `aNoteFromANewerLeafStaysLocked`: a file holding frontmatter and a version 3 block opens locked; its summary has
    no preview; `save` of it with a plain body throws `NoteStoreError.locked`; `renameToMatchTitle` keeps its name.
- [x] **Step 2: Run** `swift test --filter EncryptedNoteTests`. Expected: `changeLock` missing; the others may pass
  already (then they guard Task 1's behaviour through the store, which is their purpose).
- [x] **Step 3: Implement** `changeLock`.
- [x] **Step 4: Run** `swift test`. Expected: all pass.
- [x] **Step 5: Commit** `feat(core): a note's password can change`.

### Task 3: Encrypting and the lock in the app

**Files:**
- Create: `App/NoteEnclave.swift`
- Modify: `App/AppDelegate.swift` (`Preferences`), `App/NotesPassword.swift`, `App/SheetController+Encryption.swift`,
  `App/SheetController.swift:208-210`, `App/LockModel.swift`, `App/LockedNoteView.swift`, `App/EncryptCardView.swift`,
  `App/Localizable.xcstrings`
- Test: `UITests/SheetFlowUITests.swift`

**Interfaces:**
- Consumes: Tasks 1 and 2.
- Produces:
  ```swift
  enum EncryptionMethod: String { case touchID, password, both }      // next to Preferences
  Preferences.encryptionMethod = "encryptionMethod"                   // in Preferences.store; default .touchID
  Preferences.touchIDNoticeShown = "touchIDNoticeShown"
  static var Preferences.effectiveEncryptionMethod: EncryptionMethod // .password when !NoteEnclave.isAvailable
  enum NoteEnclave {
      static var isAvailable: Bool        // SecureEnclave.isAvailable && !Preferences.isTestingRun
      static var usesTouchID: Bool        // moved from NotesPassword
      static let macID: Data?             // the hardware UUID hashed; nil when the system does not give it
      static func newRecipient() throws -> EnclaveRecipient   // a new enclave key (.privateKeyUsage, .userPresence), asks nothing
      static func lock(opening body: String, reason: String) async -> Result<NoteLock, any Error>   // off the main thread; asks Touch ID
  }
  enum EncryptCardPurpose: Equatable { case touchIDNotice, newPassword(alsoTouchID: Bool), changePassword }
  LockModel: canUseTouchID, hasPassword, opensElsewhere, isFromNewerLeaf, showsPasswordField: Bool;
             cardPurpose: EncryptCardPurpose; Problem: wrongPassword, keptDoesNotOpen, touchIDCannotOpen, mismatch;
             onEncrypt: (_ password: String?, _ hint: String) -> Void
  SheetController.encrypt(with password: String?, hint: String?, touchID: Bool) async
  ```
- `NotesPassword` keeps only what opens version 1 notes: `isKept`, `password(reason:)`, `forget()`. `keep` and `hint`
  go, with every call.
- `prepareLock(for:)`: `hasPassword = NoteCipher.hasPassword(body)`; `canUseTouchID` = an enclave opening, the
  enclave available and `NoteEnclave.macID` nil or equal to the opening's, or a version 1 note with a kept password;
  `opensElsewhere` = an enclave opening that cannot be used here; `isFromNewerLeaf` = a version outside
  `knownVersions`; `showsPasswordField = hasPassword && !canUseTouchID`; problem nil.
- The lock (spec "The locked note"): a newer Leaf's note shows "This note was encrypted by a newer version of Leaf."
  only; otherwise Unlock with Touch ID (or the Mac's password) when `canUseTouchID`; "Use Password…" (id
  `usePasswordButton`) when `hasPassword` and the field is hidden; "This note opens only on the Mac that encrypted
  it." when `opensElsewhere`; the field and Unlock when `showsPasswordField`; after a wrong password, "Wrong
  password." and, when the note has one, "Hint: …". Return with an empty field asks Touch ID, as today.
- Unlocking with Touch ID: version 1 goes through `NotesPassword` as today; version 2 through `NoteEnclave.lock` with
  the reason `"unlock “\(title)”"`; a cancel changes nothing; another failure shows `touchIDCannotOpen` ("Touch ID
  cannot open this note on this Mac."). A typed password that opens is never kept.
- Encrypt: `.touchID` opens the `.touchIDNotice` card until it was confirmed once, then seals at once; `.password` and
  `.both` open `.newPassword(alsoTouchID:)` with empty fields. Copy, from the spec: the notice "Touch ID opens this
  note on this Mac only. If this Mac is erased or replaced, no one can open it, not even Leaf."; the password card
  "If the password is lost, no one can open this note, not even Leaf.", plus "Touch ID also opens it on this Mac." for
  both. The old "one password for all your encrypted notes" and "Leaf keeps it on this Mac for Touch ID" lines go.

- [x] **Step 1: Write the failing UI test** `testAHintShowsOnlyAfterAWrongPassword`: encrypt with "pw1" and hint
  "first pet"; hide and show; `unlockWithTouchIDButton` absent, `unlockPasswordField` present, "Hint: first pet"
  absent; type "nope" → "Wrong password." and "Hint: first pet" appear; type "pw1" → the note opens. The existing
  two encryption tests stay as they are.
- [x] **Step 2: Run it** (quit the installed Leaf first): `xcodebuild test -scheme Leaf -destination
  'platform=macOS' -only-testing:LeafUITests/SheetFlowUITests/testAHintShowsOnlyAfterAWrongPassword`. Expected: FAIL
  (the hint shows before any try).
- [x] **Step 3: Implement** the interfaces and behaviour above; Russian for every new string.
- [x] **Step 4: Run** the new test and `testAnEncryptedNoteLocksAsTheSheetHidesAndItsPasswordOpensIt`,
  `testAnUnlockStillRunningAsTheSheetHidesLeavesTheNoteLocked`; then `swift test`, the Debug build, lint, headers,
  translations; `scripts/install.sh`. Expected: all pass, no warnings.
- [x] **Step 5: Commit** `feat(app): notes encrypted with Touch ID or their own password, and a quieter lock`.

### Task 4: Change Password

**Files:**
- Modify: `App/SheetController+Encryption.swift`, `App/SheetController+NoteTools.swift` (More menu, beside Remove
  Encryption), `App/AppDelegate.swift` (File menu item after Encrypt Note…, `validateMenuItem`),
  `App/EncryptCardView.swift`, `App/SheetController.swift` (wiring), `App/Localizable.xcstrings`
- Test: `UITests/SheetFlowUITests.swift`

**Interfaces:**
- Consumes: `NoteCipher.changingPassword`, `NoteStore.changeLock`, `NoteLock.hasPassword`, `EncryptCardPurpose`.
- Produces: `SheetController.openChangePasswordCard()`, `SheetController.changePassword(to password: String, hint:
  String?) async`; the menu item "Change Password…" (symbol `key`), shown and enabled only while the note in view is
  unlocked and `note.lock.hasPassword`.
- `changePassword` follows `encrypt`'s shape: `lockModel.isWorking`, the editor not editable, `settleEdits()`, then in
  `autosaver.inTurn`: the same note still unlocked, `current.body = editor.text`, `store.changeLock`, compare and
  assign, `showMerged` when the body differs; then close the card, and lock at once if the sheet hid meanwhile. The
  new lock is made off the main thread. The card (`.changePassword`): title "Change the password", detail "The old
  password will open only copies made before now, such as backups.", empty fields, button "Change Password" (id
  `changePasswordButton`). The card's submit calls `changePassword` for `.changePassword` and `encrypt` otherwise
  (`touchID` true for `.touchIDNotice` and `.newPassword(alsoTouchID: true)`).

- [x] **Step 1: Write the failing UI test** `testChangingThePasswordLocksOutTheOldOne`: encrypt with "pw1"; More →
  Change Password…; "pw2" twice, hint "new hint"; `changePasswordButton`; hide and show; "pw1" → "Wrong password."
  and "Hint: new hint"; "pw2" → the note opens with its text.
- [x] **Step 2: Run it.** Expected: FAIL (no menu item).
- [x] **Step 3: Implement.**
- [x] **Step 4: Run** it, the three encryption UI tests, `swift test`, build, lint, headers, translations; install.
- [x] **Step 5: Commit** `feat(app): a note's password can change`.

### Task 5: The setting

**Files:**
- Modify: `App/SettingsView.swift` (a card after Backups), `App/Localizable.xcstrings`

**Interfaces:**
- Consumes: `Preferences.encryptionMethod`, `EncryptionMethod`, `NoteEnclave.isAvailable`, `NoteEnclave.usesTouchID`.
- Produces: `card("Encrypted Notes", icon: "lock.fill", colors: Look.Tile.accent)` with one `SettingRow("Encrypt new
  notes with", detail: "Touch ID notes open only on this Mac. If it is erased or replaced, they cannot be opened.")`
  holding `SoftSegments` Touch ID (the Mac's password where there is no sensor) · Password · Both, bound with
  `@AppStorage(Preferences.encryptionMethod, store: Preferences.store)`. Without the enclave (or in a testing run) the
  row shows "Password" and the detail "Touch ID needs this Mac’s Secure Enclave, which Leaf cannot use here."

- [x] **Step 1: Implement** the card.
- [x] **Step 2: Run** the Debug build, lint, headers, translations, `swift test`; install. Expected: clean.
- [x] **Step 3: Owner check (AskUserQuestion, then verify from the defaults and the files):** Settings show the card
  with Touch ID chosen; Encrypt a test note shows the notice once, then seals with nothing asked; hide and show: one
  Unlock with Touch ID, no password, no hint; Touch ID opens it. Both: the card asks a password; locked, Touch ID and
  Use Password… both open it. Change Password on it; Touch ID still opens it.
- [x] **Step 4: Commit** `feat(app): Settings choose how new notes are encrypted`.

### Task 6: Records

**Files:**
- Create: `docs/adr/0019-encrypted-notes-touch-id-and-own-passwords.md`
- Modify: `docs/adr/0018-encrypted-notes.md` (status: partly replaced by ADR-0019), `CLAUDE.md` (encrypted notes
  rules: no notes-wide password; Touch ID is an enclave key per note sealing the note key; testing runs make no
  enclave opening), `docs/ARCHITECTURE.md` (if it names `NotesPassword`'s role), `CHANGELOG.md`, `docs/HISTORY.md`,
  `docs/audit/PROGRESS.md`, the spec's status line.

- [x] **Step 1: Write** the ADR (the decision, the format, what replaced ADR-0018 and why) and the records.
- [x] **Step 2: Run** every check of the Global Constraints once more.
- [x] **Step 3: Commit** `docs: encrypted notes open with Touch ID or their own password (ADR-0019)`.
- [x] **Step 4: Final whole-branch review** by a fresh subagent on the most capable model, with this plan, the spec
  and the Review Focus; then one fix pass, the owner's word on merging into `cleanup/2026-10-27`, and install.
