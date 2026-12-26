// SPDX-License-Identifier: PolyForm-Noncommercial-1.0.0
// Copyright (c) 2026 qarge

import Foundation
import Testing

@testable import LeafCore

@Suite struct NoteNamingTests {
    let created = Date(timeIntervalSince1970: 1_789_000_000)

    @Test(arguments: [
        ("# Shopping list\nmilk", "Shopping list"),
        ("\n\n   \n## **Bold** title", "Bold title"),
        ("- [ ] Buy `milk`", "Buy milk"),
        ("> Quote ==highlight==", "Quote highlight"),
        ("Список покупок 🛒", "Список покупок 🛒"),
        ("snake_case_name", "snake_case_name"),
        ("let a = 5 * 3", "let a = 5 * 3"), ("~/Notes is ~~old~~ ==new==", "~/Notes is old new"),
        ("===\nTitle", "Title"),
    ])
    func titleStripsMarkdown(body: String, title: String) {
        #expect(NoteNaming.title(of: body) == title)
    }

    @Test(arguments: [("a = 5 * 3", "a  5  3"), ("~/Notes", "/Notes"), ("Shopping list", "Shopping list"), ("*", "")])
    func anOlderLinkSaysTheTitleWithoutMarks(title: String, older: String) {
        #expect(NoteNaming.titleInOlderLinks(title) == older)
    }

    @Test func emptyBodyHasNoTitle() {
        #expect(NoteNaming.title(of: "") == nil)
        #expect(NoteNaming.title(of: "\n  \n# \n- ") == nil)
    }

    @Test func fileNameIsSanitized() {
        let name = NoteNaming.fileName(title: "..a/b:c\u{7}  ", created: created, untitledPrefix: "Untitled")
        #expect(name == "a-b-c.md")
    }

    @Test func untitledNameUsesCreationMinute() {
        let name = NoteNaming.fileName(title: nil, created: created, untitledPrefix: "Без названия")
        #expect(name.hasPrefix("Без названия "))
        #expect(name.wholeMatch(of: /Без названия \d{4}-\d{2}-\d{2} \d{2}\.\d{2}\.md/) != nil)
    }

    @Test func fileNameIsNFCNormalized() {
        let decomposed = "e\u{301}te\u{301}"
        #expect(NoteNaming.fileName(title: decomposed, created: created, untitledPrefix: "U") == "\u{E9}t\u{E9}.md")
    }

    @Test func longNamesAreTruncatedOnCharacterBoundaries() {
        let title = String(repeating: "👨‍👩‍👧Ж", count: 100)
        let name = NoteNaming.fileName(title: title, created: created, untitledPrefix: "U")
        #expect(name.utf8.count <= 255)
        let base = String(name.dropLast(3))
        #expect(base.allSatisfy { $0 == "👨‍👩‍👧" || $0 == "Ж" })
    }

    @Test func availableURLAddsSuffixForOtherFiles() throws {
        let folder = try TemporaryFolder()
        let first = folder.notes.appending(path: "Note.md")
        try Data("a".utf8).write(to: first)
        #expect(NoteNaming.availableURL(for: "Note.md", in: folder.notes).lastPathComponent == "Note 2.md")
        #expect(NoteNaming.availableURL(for: "Note.md", in: folder.notes, current: first) == first)
        #expect(NoteNaming.availableURL(for: "Other.md", in: folder.notes).lastPathComponent == "Other.md")
    }

    @Test(arguments: [
        ("Note.md", false, "Note 2.md"),
        ("Held-back pictures (damaged).json", false, "Held-back pictures (damaged) 2.json"),
        ("Leaf Backup 2026-09-29 14.30.05", true, "Leaf Backup 2026-09-29 14.30.05 2"), ("LICENSE", false, "LICENSE 2"),
    ])
    func aTakenNameIsNumberedBeforeItsExtension(name: String, isFolder: Bool, second: String) {
        #expect(NoteNaming.numbered(name, 1, isFolder: isFolder) == name)
        #expect(NoteNaming.numbered(name, 2, isFolder: isFolder) == second)
    }

    /// A link that leads nowhere seems to be no file, but its name is taken.
    @Test func aClaimGoesPastALinkThatLeadsNowhere() throws {
        let folder = try TemporaryFolder()
        try FileManager.default.createSymbolicLink(
            at: folder.notes.appending(path: "Été.png"), withDestinationURL: folder.url.appending(path: "gone"))
        let claimed = try NoteNaming.claim("Été.png", in: folder.notes)
        #expect(claimed.name == "Été 2.png" && claimed.name.unicodeScalars.count == 9, "spelled as it was asked for")
        #expect(try Data(contentsOf: claimed.url).isEmpty)
    }

    @Test func aCollisionSuffixStillMatchesTheTitle() {
        let url = URL(filePath: "/tmp/Title 2.md")
        #expect(NoteNaming.matches(url, fileName: "Title.md"))
        #expect(NoteNaming.matches(URL(filePath: "/tmp/Title.md"), fileName: "Title.md"))
        #expect(!NoteNaming.matches(url, fileName: "Other.md"))
        #expect(!NoteNaming.matches(URL(filePath: "/tmp/Title draft.md"), fileName: "Title.md"))
    }

    @Test func conflictURLIsFree() throws {
        let folder = try TemporaryFolder()
        let url = folder.notes.appending(path: "Note.md")
        let copy = NoteNaming.conflictURL(for: url, date: created)
        #expect(copy.lastPathComponent.hasPrefix("Note (conflict "))
        #expect(copy.pathExtension == "md")
        #expect(!exists(copy))

        try Data("an earlier copy".utf8).write(to: copy)
        let next = NoteNaming.conflictURL(for: url, date: created)
        #expect(next != copy && !exists(next), "the same minute again: \(next.lastPathComponent)")
    }
}
