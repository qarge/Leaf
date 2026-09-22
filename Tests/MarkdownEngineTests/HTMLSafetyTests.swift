// SPDX-License-Identifier: PolyForm-Noncommercial-1.0.0
// Copyright (c) 2026 qarge

import Foundation
import Testing

@testable import MarkdownEngine

/// An exported page is opened in a browser: nothing written in a note may run there (audit ED-1, ED-2).
@Suite struct HTMLSafetyTests {
    private func html(_ markdown: String) -> String { MarkdownDocument(markdown).htmlBody }

    @Test func aQuoteWithACombiningMarkCannotCloseAnAttribute() {
        let quote = "\"\u{301}"  // one grapheme: a quote with a combining acute accent
        let image = html("![a\(quote) onerror=alert(1) x](nope.png)")
        let imageBreaksOut = image.contains(quote + " onerror")
        #expect(!imageBreaksOut, "\(image)")
        // A literal UTF-16 search: otherwise ";" + the accent counts as one character and hides "&quot;".
        #expect((image as NSString).range(of: "&quot;", options: .literal).location != NSNotFound)

        let fence = html("```x\(quote)/onmouseover=alert(1)//\ncode\n```")
        let fenceBreaksOut = fence.contains(quote + "/onmouseover")
        #expect(!fenceBreaksOut, "\(fence)")
    }

    @Test func altTextIsPlainText() {
        let image = html("![**bold** alt](cat.png)")
        #expect(image.contains("alt=\"bold alt\"") || image.contains("alt=\"**bold** alt\""), "\(image)")
        #expect(!image.contains("alt=\"<strong>"), "no markup inside an attribute")
    }

    @Test(arguments: [
        "[x](javascript:alert(document.domain))", "<javascript:alert(1)>", "[x](JavaScript:alert(1))",
        "[x](vbscript:msgbox)", "[x](data:text/html,<script>alert(1)</script>)", "![x](javascript:alert(1))",
    ])
    func scriptURLsAreNotLinked(markdown: String) {
        let output = html(markdown).lowercased()
        #expect(!output.contains("href=\"javascript:"), "\(output)")
        #expect(!output.contains("href=\"vbscript:"))
        #expect(!output.contains("href=\"data:"))
        #expect(!output.contains("src=\"javascript:"))
    }

    @Test func ordinaryLinksStay() {
        #expect(html("[a](https://example.com/?q=1&r=2)").contains("href=\"https://example.com/?q=1&amp;r=2\""))
        #expect(html("[a](mailto:me@example.org)").contains("href=\"mailto:me@example.org\""))
        #expect(html("[a](notes/Other.md)").contains("href=\"notes/Other.md\""))
    }

    /// Audit ED-5: pasted pictures are written as `attachments/Image%202026….png`; the export must keep `%20`.
    @Test func percentEscapesAreKeptAsWritten() {
        #expect(html("![a](attachments/A%20B.png)").contains("src=\"attachments/A%20B.png\""))
        #expect(html("[q](https://x.example/?q=a%20b)").contains("href=\"https://x.example/?q=a%20b\""))
        #expect(html("[[Other note]]").contains("href=\"Other%20note.md\""), "spaces are still encoded")
    }

    @Test func thePageForbidsScripts() {
        #expect(MarkdownDocument("text").htmlPage(title: "t").contains("Content-Security-Policy"))
    }
}
