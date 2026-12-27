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
        ("\u{FEFF}# Plans", "Plans"),  // as builds before 2026-12-27 left a file's BOM in the text
    ])
    func titleStripsMarkdown(body: String, title: String) {
        #expect(NoteNaming.title(of: body, isEncrypted: false) == title)
    }

    @Test(arguments: [("a = 5 * 3", "a  5  3"), ("~/Notes", "/Notes"), ("Shopping list", "Shopping list"), ("*", "")])
    func anOlderLinkSaysTheTitleWithoutMarks(title: String, older: String) {
        #expect(NoteNaming.titleInOlderLinks(title) == older)
    }

    @Test func emptyBodyHasNoTitle() {
        #expect(NoteNaming.title(of: "", isEncrypted: false) == nil)
        #expect(NoteNaming.title(of: "\n  \n# \n- ", isEncrypted: false) == nil)
    }

    /// A sealed picture's key, 43 characters of base64url.
    private static let key = "Q7f-kZ_3mXvB9rTdLw2NcYpHs8uGaJe5oWiKq1CyRtU"

    /// The key of a sealed picture lives in its link alone (ADR-0020): a title becomes a file's name, which stays
    /// plain. A whole link leaves its words. With any other, the title ends before the first word that may hold half a
    /// key. A line left with nothing gives no title: the next one may be what the note was encrypted for.
    @Test(arguments: [
        ("![](attachments/x.leafpic#key=\(key))\n\nShopping list", nil),
        ("![Our cat|300](attachments/x.leafpic#key=\(key))\nShopping", "Our cat"),
        ("[the **scan**](attachments/x.leafpic#key=\(key))", "the scan"),
        ("Look: ![](attachments/x.leafpic#key=\(key)) here", "Look: here"),
        ("- [ ] ![](<attachments/x.leafpic#key=\(key)>)\nMilk", nil),
        ("**![](attachments/x.leafpic#key=\(key))**\nMilk", nil),
        ("![[x.leafpic#key=\(key)]]\nMilk", nil),
        ("![](attachments/x.leafpic#key= \(key))\nMilk", "![](attachments/x.leafpic#key="),
        ("![](attachments/x.leafpic#key\(key))\nMilk", nil),
        ("![](attachments/x.leafpic#key%3D\(key))\nMilk", nil),
        ("![](attachments/x.leafpic%23key=\(key))\nMilk", nil),
        ("```\n===\n- [x] \nMilk", "Milk"),
        ("Look: \(key.suffix(22)))", "Look:"),
        ("1. \(key.suffix(22))", "1."),
        ("Look: \(key.suffix(21)))", "Look: \(key.suffix(21)))"),
        ("credentials-for-production-db\npassword: hunter2", "credentials-for-production-db"),
        ("Donaudampfschifffahrtsgesellschaft", "Donaudampfschifffahrtsgesellschaft"),
        ("IBAN DE89370400440532013000", "IBAN DE89370400440532013000"),
        ("credentials-for-production-db \(key)", "credentials-for-production-db"),
        (
            String(repeating: "long ", count: 45) + "x.leafpic#key=\(key)",
            String(repeating: "long ", count: 44) + "long"
        ),
    ])
    func aTitleNeverHoldsAPicturesKey(body: String, title: String?) {
        #expect(NoteNaming.title(of: body, isEncrypted: true) == title)
    }

    /// A raw link, which the caret's line shows, broken in two by hand at any place in any way, or with one half
    /// deleted: no title holds 22 characters of the key in a row. The 22 left unknown are 128 bits and more.
    @Test(arguments: [
        "![](attachments/x.leafpic#key=\(key))", "![](<attachments/x.leafpic#key=\(key)>)",
        "![Cat](attachments/x.leafpic#key=\(key))", "![[x.leafpic#key=\(key)]]", "x.leafpic#key=\(key)",
        "![](attachments/x.leafpic#key\(key))", "![](attachments/x.leafpic#key%3D\(key))",
    ])
    func aBrokenLinkLeavesNoKeyInTheTitle(link: String) {
        let breaks = ["", "\n", "\t\r\n", "\n- \n", "\n**\n", "\n> ", " ", ")", "**", "==", "`"]
        let parts = (0...Self.key.count - 22).map { Self.key.dropFirst($0).prefix(22) }
        for cut in link.indices {
            for marker in ["", "- ", "# ", "**", "1. ", "Look: "] {
                let (first, second) = (link[..<cut], link[cut...])
                for body in breaks.map({ first + $0 + second }) + [String(first), String(second)] {
                    let title = NoteNaming.title(of: "\(marker)\(body)\nMilk", isEncrypted: true) ?? ""
                    #expect(!parts.contains { title.contains($0) }, "\(marker)\(body) → \(title)")
                }
            }
        }
    }

    /// Only the text of an encrypted note holds a key: every other line keeps the title it had, which its file is named
    /// after.
    @Test(arguments: [
        "![](attachments/photo.png)", "![Cat|300](attachments/photo.png)", "key = 5  and monkey=3",
        "[docs](https://example.com/#keys)", "https://example.com/a-long-slug-of-more-than-22-characters  today",
        "ed25519 AAAAC3NzaC1lZDI1NTE5AAAAIOMqqnkVzrm0SdG6UOoqKLsabgH5C9",
    ])
    func aNoteThatIsNotEncryptedKeepsItsTitle(line: String) {
        #expect(NoteNaming.title(of: line, isEncrypted: false) == line)
    }

    /// Characters nobody sees do not hide a key, and those a file's name leaves out would join it again there.
    @Test(arguments: ["\u{7}", "\t", "\u{200B}", "\u{200D}", "\u{AD}", "\u{2060}", "\u{FE0F}", "\u{FEFF}"])
    func invisibleCharactersHideNoKey(character: String) {
        let hidden = Self.key.map(String.init).joined(separator: character)
        #expect(NoteNaming.title(of: "Look: x.leafpic# key=\(hidden)", isEncrypted: true) == "Look: x.leafpic#")
        #expect(NoteNaming.title(of: "👨‍👩‍👧 at home", isEncrypted: true) == "👨‍👩‍👧 at home")
    }

    /// Notes an earlier build named after such a line: a name made from theirs leaves the key out.
    @Test func aNameMadeFromAFilesNameLeavesTheKeyOut() {
        let url = URL(filePath: "/tmp/![Cat](attachments-x.leafpic#key=\(Self.key)).md")
        let archived = NoteNaming.archivedFileName(for: url, date: created, isEncrypted: true)
        #expect(archived.wholeMatch(of: /Cat \d{4}-\d{2}-\d{2}\.md/) != nil)
        let copy = NoteNaming.conflictURL(for: url, date: created, isEncrypted: true)
        #expect(copy.lastPathComponent.hasPrefix("Cat (conflict "))
        let nameless = URL(filePath: "/tmp/![](attachments-x.leafpic#key=\(Self.key.prefix(30)).md")
        #expect(
            NoteNaming.archivedFileName(for: nameless, date: created, isEncrypted: true)
                .wholeMatch(of: /\d{4}-\d{2}-\d{2}\.md/) != nil)
        #expect(
            NoteNaming.conflictURL(for: nameless, date: created, isEncrypted: true).lastPathComponent
                .hasPrefix("(conflict "))
        let slug = URL(filePath: "/tmp/a-long-slug-of-more-than-22-characters.md")
        for isEncrypted in [true, false] {
            #expect(
                NoteNaming.archivedFileName(for: slug, date: created, isEncrypted: isEncrypted)
                    .hasPrefix("a-long-slug-of-more-than-22-characters "))
        }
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
        let copy = NoteNaming.conflictURL(for: url, date: created, isEncrypted: false)
        #expect(copy.lastPathComponent.hasPrefix("Note (conflict "))
        #expect(copy.pathExtension == "md")
        #expect(!exists(copy))

        try Data("an earlier copy".utf8).write(to: copy)
        let next = NoteNaming.conflictURL(for: url, date: created, isEncrypted: false)
        #expect(next != copy && !exists(next), "the same minute again: \(next.lastPathComponent)")
    }
}
