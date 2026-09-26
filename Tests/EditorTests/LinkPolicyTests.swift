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
