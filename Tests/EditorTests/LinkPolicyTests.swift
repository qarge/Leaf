// SPDX-License-Identifier: PolyForm-Noncommercial-1.0.0
// Copyright (c) 2026 qarge

import Foundation
import Testing

@testable import Editor

/// What a ⌘-click on a link does (audit SEC-1, the owner's decision of 2026-09-26).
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
    func webAndMailLinksOpenAtOnce(destination: String, opened: String) {
        #expect(action(destination) == .open(URL(string: opened)!))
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

    /// Audit ED-15 (the owner's choice): the commands of the `leaf:` scheme do in a note what they do from another
    /// app; the ones that only look go at once, the ones that write (`new`, `append`) ask first.
    @Test func leafCommandsAreCarriedOutAndTheOnesThatWriteAskFirst() {
        let id = "D6F3A1B2-0000-4000-8000-000000000001"
        #expect(action("leaf://open?id=\(id)") == .leafCommand(URL(string: "leaf://open?id=\(id)")!, asksFirst: false))
        #expect(
            action("leaf://open?title=Plans") == .leafCommand(URL(string: "leaf://open?title=Plans")!, asksFirst: false)
        )
        #expect(
            action("leaf://search?q=%23work") == .leafCommand(URL(string: "leaf://search?q=%23work")!, asksFirst: false)
        )
        #expect(action("leaf://new?text=Hi") == .leafCommand(URL(string: "leaf://new?text=Hi")!, asksFirst: true))
        #expect(action("LEAF://Append?text=x") == .leafCommand(URL(string: "LEAF://Append?text=x")!, asksFirst: true))
        #expect(action("leaf://open") == .openNote("open"), "a note's name without a query stays a name")
    }

    @Test(arguments: [
        "javascript:alert(1)", "JavaScript:alert(1)", "smb://server/share", "vnc://host",
        "x-apple.systempreferences:com.apple.preference.security", "ftp://example.com/file", "data:text/html,hi",
        "someapp://do?thing=1%202",
    ])
    func everyOtherSchemeAsksFirst(destination: String) {
        guard case .confirm(let url) = action(destination) else {
            return #expect(Bool(false), "\(destination) → \(String(describing: action(destination)))")
        }
        #expect(url.absoluteString == destination, "the dialog shows the full address as written")
    }

    @Test(arguments: ["notes.md", "../Other.md", "", "   ", "#heading"])
    func linksWithoutASchemeAreNotFollowed(destination: String) {
        #expect(action(destination) == nil)
    }
}
