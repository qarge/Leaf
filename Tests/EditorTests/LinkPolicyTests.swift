// SPDX-License-Identifier: PolyForm-Noncommercial-1.0.0
// Copyright (c) 2026 qarge

import Editor
import Foundation
import LeafCore
import Testing

/// What a ⌘-click on a link does (audit SEC-1).
@Suite struct LinkPolicyTests {
    private func action(_ destination: String) -> LinkAction? { LinkPolicy.action(for: destination) }

    @Test(arguments: [
        ("https://example.com", "https://example.com"),
        ("HTTPS://Example.com/Path", "HTTPS://Example.com/Path"),
        ("HtTp://example.org", "HtTp://example.org"),
        ("mailto:me@example.org", "mailto:me@example.org"),
        ("MAILTO:me@example.org", "MAILTO:me@example.org"),
        ("  https://example.com  ", "https://example.com"),
        ("https://example.com/a b", "https://example.com/a%20b"),
        ("https://example.com/a%20b?q=1%262", "https://example.com/a%20b?q=1%262"),
    ])
    func webAndMailLinksOpenAtOnce(destination: String, opened: String) throws {
        #expect(action(destination) == .open(try #require(URL(string: opened))))
    }

    @Test func fileLinksAreOnlyShownInFinderNeverOpened() {
        #expect(action("file:///tmp/My%20File.txt") == .revealInFinder(URL(filePath: "/tmp/My File.txt")))
        #expect(
            action("FILE:///Applications/Calculator.app")
                == .revealInFinder(URL(filePath: "/Applications/Calculator.app")))
        #expect(action("file:///tmp/run.command") == .revealInFinder(URL(filePath: "/tmp/run.command")))
        #expect(action("File://localhost/tmp/a%2Bb.txt") == .revealInFinder(URL(filePath: "/tmp/a+b.txt")))
    }

    @Test func leafLinksOpenANoteInside() {
        #expect(action("leaf://Meeting%20notes") == .openNote("Meeting notes"))
        #expect(action("LEAF://Groceries") == .openNote("Groceries"))
        #expect(action("leaf:Plans") == .openNote("Plans"))
        #expect(action("leaf://Путешествие%20🍃") == .openNote("Путешествие 🍃"))
        #expect(action("leaf://") == nil, "no note named: nothing to open")
    }

    /// The commands of the `leaf:` scheme do in a note what they do from another app; the ones that only look go at
    /// once, and `new`, which writes, asks first (audit ED-15). So does `append`, which Leaf cannot read: it is still a
    /// command, never a note's name.
    @Test(arguments: [
        ("leaf://open?id=D6F3A1B2-0000-4000-8000-000000000001", false),
        ("leaf://open?title=Plans", false),
        ("leaf://search?q=%23work", false),
        ("leaf://new?text=Hi", true),
        ("LEAF://Append?text=x", true),
    ])
    func leafCommandsAreCarriedOutAndTheOnesThatWriteAskFirst(destination: String, asksFirst: Bool) throws {
        let url = try #require(URL(string: destination))
        #expect(action(destination) == .leafCommand(url, asksFirst: asksFirst))
    }

    @Test func aCommandsNameWithoutAQueryIsANotesName() {
        #expect(action("leaf://open") == .openNote("open"))
    }

    /// Telegram Desktop's CVE-2026-107181: a delimiter in a link made a harmless-looking command carry out another.
    /// Here the link a ⌘-click follows without asking is the one `LeafLink` carries out, and it never writes, whatever
    /// it smuggles in after the command.
    @Test(arguments: [
        "leaf://search?q=x;new?text=pwned", "leaf://search?q=x%3Bnew%3Ftext%3Dpwned",
        "leaf://search?q=x&host=new&text=pwned", "leaf://open?title=x#new?text=pwned", "leaf://new@search?q=x",
        "leaf://search:80?q=x", "leaf://SEARCH?q=x%0Anew?text=pwned", "leaf://open?title=x%00&text=pwned",
        "leaf://open?id=x&title=new&text=pwned", "leaf://search;new?text=pwned", "leaf://search/../new?text=pwned",
        "leaf://search/%2E%2E/new?text=pwned", "leaf://search%2Fnew?text=pwned", "leaf://%6Eew?text=pwned",
    ])
    func aLinkThatDoesNotAskNeverWrites(destination: String) {
        guard case .leafCommand(let url, asksFirst: false) = action(destination) else { return }
        if case .newNote = LeafLink(url) { Issue.record("\(destination) starts a note without asking") }
    }

    @Test(arguments: [
        "javascript:alert(1)", "JavaScript:alert(1)", "smb://server/share", "vnc://host",
        "x-apple.systempreferences:com.apple.preference.security", "ftp://example.com/file", "data:text/html,hi",
        "someapp://do?thing=1%202",
    ])
    func everyOtherSchemeAsksFirst(destination: String) {
        guard case .confirm(let url) = action(destination) else {
            Issue.record("\(destination) → \(String(describing: action(destination)))")
            return
        }
        #expect(url.absoluteString == destination, "the dialog shows the full address as written")
    }

    /// The colon and the mark after it are one `Character`, and still end the scheme.
    @Test func aSchemeWithAMarkAfterItsColonAsksFirst() {
        guard case .confirm = action("javascript:\u{FF9E}=alert(1)") else {
            Issue.record("read as a link without a scheme")
            return
        }
    }

    @Test(arguments: ["notes.md", "../Other.md", "", "   ", "#heading"])
    func linksWithoutASchemeAreNotFollowed(destination: String) {
        #expect(action(destination) == nil)
    }
}
