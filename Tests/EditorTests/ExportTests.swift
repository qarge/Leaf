// SPDX-License-Identifier: PolyForm-Noncommercial-1.0.0
// Copyright (c) 2026 qarge

import AppKit
import Testing

@testable import Editor

@MainActor
@Suite struct ExportTests {
    static let note = """
        # Trip ideas

        **Bold** and a [link](https://example.com), #tag and [[Other note]].

        - [x] book the ferry
        - [ ] pack

        ```swift
        let x = 1 < 2
        ```
        """

    @Test func markdownIsTheTextAsWritten() throws {
        let data = try Export.data(.markdown, body: Self.note, title: "Trip ideas")
        #expect(String(decoding: data, as: UTF8.self) == Self.note)
    }

    @Test func htmlCarriesTheMarkupAndEscapesCode() throws {
        let html = String(decoding: try Export.data(.html, body: Self.note, title: "Trip ideas"), as: UTF8.self)
        #expect(html.hasPrefix("<!DOCTYPE html>"))
        #expect(html.contains("<title>Trip ideas</title>"))
        #expect(html.contains("<h1>Trip ideas</h1>"))
        #expect(html.contains("<strong>Bold</strong>"))
        #expect(html.contains("<a href=\"https://example.com\">link</a>"))
        #expect(html.contains("<span class=\"tag\">#tag</span>"))
        #expect(html.contains("<input type=\"checkbox\" disabled checked>"))
        #expect(html.contains("let x = 1 &lt; 2"), "code is escaped, not markup")
        #expect(!html.contains("**"), "no Markdown markers are left")
    }

    @Test func richTextAndPdfAreRealDocuments() throws {
        let rtf = try Export.data(.richText, body: Self.note, title: "Trip ideas")
        #expect(String(decoding: rtf.prefix(5), as: UTF8.self) == "{\\rtf")
        let pdf = try Export.data(.pdf, body: Self.note, title: "Trip ideas")
        #expect(String(decoding: pdf.prefix(4), as: UTF8.self) == "%PDF")
        #expect(pdf.count > 1_000)
    }

    /// Audit ED-6: a picture on the web must not stall PDF or rich-text export (it waited a minute, then failed).
    @Test func webPicturesDoNotStallRichTextOrPDF() throws {
        let body = "# Note\n\n![remote](http://10.255.255.1/never.png)\n\nafter"
        let clock = ContinuousClock()
        var text: NSAttributedString?
        let elapsed = try clock.measure { text = try Export.attributedText(body: body, title: "Note") }
        #expect(elapsed < .seconds(3), "took \(elapsed)")
        #expect(text?.string.contains("remote") == true, "the picture is kept as a link")
        #expect(text?.string.contains("after") == true)
    }

    @Test func copyingPutsBothRichAndPlainTextOnThePasteboard() throws {
        let pasteboard = NSPasteboard(name: .init("LeafExportTests"))
        try Export.copyAsRichText(body: Self.note, title: "Trip ideas", to: pasteboard)
        #expect(pasteboard.string(forType: .string) == Self.note)
        #expect(pasteboard.string(forType: NSPasteboard.sourceType) == Bundle.main.bundleIdentifier)
        let rich = pasteboard.data(forType: .rtf).flatMap { NSAttributedString(rtf: $0, documentAttributes: nil) }
        #expect(rich?.string.contains("Trip ideas") == true)
        #expect(rich?.string.contains("**") == false)
    }
}
