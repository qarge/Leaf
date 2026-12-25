// SPDX-License-Identifier: PolyForm-Noncommercial-1.0.0
// Copyright (c) 2026 qarge

import Foundation
import Testing

@testable import LeafCore

@Suite struct SealedNoteTests {
    let lock = NoteCipher.newLock(password: "pw", rounds: 1_000)
    let keys = NoteStore.ownKeys
    var version2: NoteLock { NoteLock(key: lock.key, header: Data([2]) + lock.header.dropFirst()) }

    @Test func theWholeNoteIsSealedBesideLeafsOwnKeys() throws {
        let note = NoteText(parsing: "---\nid: X\ntags: secret\npinned: true\n# mine\n---\nBody\n")
        let sealed = try note.sealed(with: lock, keepingPlain: keys)
        #expect(sealed.frontmatter == "---\nid: X\npinned: true\n---\n")
        #expect(NoteCipher.version(of: sealed.body) == 3)
        #expect(!sealed.body.contains("secret"))
        #expect(try sealed.opened(with: lock).text == "---\nid: X\npinned: true\ntags: secret\n# mine\n---\nBody\n")
    }

    @Test func linesUnderAKeyTravelWithIt() throws {
        let text = "---\r\naliases:\r\n  - a\r\n  - b\r\n---\r\nBody"
        let sealed = try NoteText(parsing: text).sealed(with: lock, keepingPlain: keys)
        #expect(sealed.frontmatter.isEmpty)
        #expect(try sealed.opened(with: lock).text == text)
    }

    @Test func aBodyStartingWithAFrontmatterLikeBlockStaysBody() throws {
        let note = NoteText(parsing: "---\nid: X\n---\n---\nkey: v\n---\nText")
        let sealed = try note.sealed(with: lock, keepingPlain: keys)
        #expect(try sealed.opened(with: lock) == note)
    }

    @Test(arguments: [1, 2]) func anOlderVersionSealsTheBodyOnly(version: Int) throws {
        let note = NoteText(parsing: "---\nid: X\ntags: t\n---\n---\nkey: v\n---\nText")
        let old = version == 1 ? NoteCipher.version1Lock(password: "pw", rounds: 1_000) : version2
        let sealed = try note.sealed(with: old, keepingPlain: keys)
        #expect(sealed.frontmatter == note.frontmatter)
        let opened = try sealed.opened(with: old)
        #expect(opened == note)
        #expect(opened.body.hasPrefix("---\nkey: v\n---\n"))
    }

    @Test func aVersion2LockSealsWholeOnceUpgraded() throws {
        let upgraded = try #require(version2.sealingWhole)
        #expect(upgraded.version == 3)
        let sealed = try NoteText(body: "x").sealed(with: upgraded, keepingPlain: keys)
        #expect(try NoteCipher.lock(opening: sealed.body, password: "pw") == upgraded)
        #expect(lock.sealingWhole == lock)
        #expect(NoteCipher.version1Lock(password: "pw", rounds: 1_000).sealingWhole == nil)
    }

    @Test(arguments: [
        "Body only\n",
        "---\nid: X\npinned: true\n---\nBody\n",
        "---\ntags: a\ncolor-note: b\n---\nBody\n",
        "---\nid: X\ntags: a\n---\nBody\n",
        "---\nid: X\ntitle: Привет 🌿\n---\nТекст 🌿\n",
    ])
    func noteTextsRoundTrip(text: String) throws {
        let note = NoteText(parsing: text)
        #expect(try note.sealed(with: lock, keepingPlain: keys).opened(with: lock) == note)
    }

    @Test(arguments: [
        ("---\nid: X\n# c\n  - a\ntags: t\n---\nBody", "  - a\n"),
        ("---\nid: X\n\n  note\ntags: t\n---\nBody", "  note\n"),
    ])
    func aContinuationAfterACommentOrBlankStaysWithItsPlainKey(text: String, continuation: String) throws {
        let sealed = try NoteText(parsing: text).sealed(with: lock, keepingPlain: keys)
        #expect(sealed.frontmatter.hasPrefix("---\nid: X\n  "), "the continuation stays plain with its key")
        let opened = try sealed.opened(with: lock)
        #expect(opened.body == "Body")
        #expect(opened["id"] == "X" && opened["tags"] == "t")
        #expect(opened.text.contains(continuation))
    }

    @Test func aContinuationAfterACommentUnderAnInsideKeyGoesInside() throws {
        let text = "---\ntags: t\n# c\n  - a\nid: X\n---\nBody"
        let sealed = try NoteText(parsing: text).sealed(with: lock, keepingPlain: keys)
        #expect(sealed.frontmatter == "---\nid: X\n---\n")
        let opened = try sealed.opened(with: lock)
        #expect(opened.body == "Body" && opened["tags"] == "t")
        #expect(opened.text == "---\nid: X\ntags: t\n# c\n  - a\n---\nBody")
    }

    @Test(arguments: ["---\nid: X\r\ntags: a\n---\nBody", "---\r\nid: X\ntags: a\r\n---\r\nBody"])
    func everyLineKeepsItsOwnEnding(text: String) throws {
        let sealed = try NoteText(parsing: text).sealed(with: lock, keepingPlain: keys)
        #expect(try sealed.opened(with: lock).text == text)
    }

    @Test(arguments: ["\u{FEFF}---\nid: X\ntags: a\n---\nBody", "\u{FEFF}---\ntags: a\n---\nBody"])
    func aByteOrderMarkTravelsWithTheOpeningFence(text: String) throws {
        let sealed = try NoteText(parsing: text).sealed(with: lock, keepingPlain: keys)
        #expect(try sealed.opened(with: lock).text == text)
    }
}
