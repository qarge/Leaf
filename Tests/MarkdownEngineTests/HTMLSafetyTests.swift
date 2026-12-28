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

    @Test func aPictureKeepsItsWidth() {
        #expect(html("![a cat|300](cat.png)").contains("<img src=\"cat.png\" alt=\"a cat\" width=\"300\">"))
    }

    @Test(arguments: [
        // One `Character` with the colon before it.
        "[x](javascript:\u{FF9E}=alert\\(1\\))", "[x](javascript:\u{0E33}=alert\\(1\\))",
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

    /// Pasted pictures are written as `attachments/Image%202026….png`; the export must keep `%20` (audit ED-5).
    @Test func percentEscapesAreKeptAsWritten() {
        #expect(html("![a](attachments/A%20B.png)").contains("src=\"attachments/A%20B.png\""))
        #expect(html("[q](https://x.example/?q=a%20b)").contains("href=\"https://x.example/?q=a%20b\""))
        #expect(html("[[Other note]]").contains("href=\"./Other%20note.md\""), "spaces are still encoded")
    }

    /// The `#` of a fragment stays one; in the name of a note or a picture beside the page it is encoded.
    @Test(arguments: [
        ("[a](https://example.com/docs#install)", "href=\"https://example.com/docs#install\""),
        ("https://example.com/#/a#b", "href=\"https://example.com/#/a#b\""),
        ("[a](Other.md#install)", "href=\"Other.md#install\""), ("[a](#install)", "href=\"#install\""),
        ("![a](https://example.com/a.svg#b)", "src=\"https://example.com/a.svg#b\""),
        ("[a](C#.md)", "href=\"C%23.md\""), ("[a](C%23.md#install)", "href=\"C%23.md#install\""),
        ("[[C#]]", "href=\"./C%23.md\""), ("[[v1.x#2]]", "href=\"./v1.x%232.md\""),
        ("![a](attachments/a.b#1.png)", "src=\"attachments/a.b%231.png\""),
    ])
    func aFragmentStaysAndANameIsEncoded(markdown: String, address: String) {
        #expect(html(markdown).contains(address), "\(html(markdown))")
    }

    /// A backslash in a link's address escapes the punctuation after it and is not part of the address; an escape
    /// cannot hide a scheme either. An address by itself has no escapes.
    @Test func anEscapeInALinksAddressIsLeftOut() {
        #expect(
            html("[a](https://example.com/Foo_\\(bar\\))").contains("href=\"https://example.com/Foo_(bar)\""))
        #expect(html("[a](javascript\\:alert(1))").contains("href=\"#\""))
        #expect(html("https://example.com/a\\_b").contains("href=\"https://example.com/a%5C_b\""))
    }

    /// AppKit's HTML import downloads pictures, blocking for up to a minute; without web pictures they become links to
    /// them (audit ED-6).
    @Test func webPicturesCanBeLeftOutAsLinks() {
        let note = "![logo](https://example.com/logo.png)\n\n![local](attachments/a.png)"
        let offline = MarkdownDocument(note).htmlPage(title: "t", showsWebPictures: false)
        #expect(!offline.contains("<img src=\"https:"), "\(offline)")
        #expect(offline.contains("<a href=\"https://example.com/logo.png\">logo</a>"))
        #expect(offline.contains("<img src=\"attachments/a.png\""), "pictures beside the notes stay")
        #expect(
            MarkdownDocument(note).htmlPage(title: "t").contains("<img src=\"https:"), "a page for a browser keeps them"
        )
    }

    /// A wiki link is a relative path; a colon in the note's name is not a scheme (review RV-8).
    @Test func aWikiLinkWithAColonStaysALink() {
        let link = html("[[Meeting: notes]]")
        #expect(!link.contains("href=\"#\""), "\(link)")
        #expect(link.contains("href=\"./Meeting:%20notes.md\""), "\(link)")
    }

    /// A literal `%` is encoded; an escape that is already there is kept (review RV-7).
    @Test func aLiteralPercentIsEncodedAndEscapesAreKept() {
        #expect(html("[x](100%.md)").contains("href=\"100%25.md\""))
        #expect(html("[x](a%2x.md)").contains("href=\"a%252x.md\""))
        #expect(html("![a](attachments/A%20B.png)").contains("src=\"attachments/A%20B.png\""))
    }

    @Test func thePageForbidsScripts() {
        #expect(MarkdownDocument("text").htmlPage(title: "t").contains("Content-Security-Policy"))
    }
}
