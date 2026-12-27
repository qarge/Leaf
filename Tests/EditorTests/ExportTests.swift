// SPDX-License-Identifier: PolyForm-Noncommercial-1.0.0
// Copyright (c) 2026 qarge

import AppKit
import LeafCore
import PDFKit
import Testing

@testable import Editor

@Suite struct ExportTests {
    private static let note = """
        # Trip ideas

        **Bold** and a [link](https://example.com), #tag and [[Other note]].

        - [x] book the ferry
        - [ ] pack

        ```swift
        let x = 1 < 2
        ```
        """

    private let folder: TemporaryFolder

    /// A notes folder that holds `attachments/dot.png`.
    init() throws {
        folder = try TemporaryFolder()
        try redPNG(width: 2, height: 2).write(to: folder.attachments.appending(path: "dot.png"))
    }

    // MARK: Formats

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

    @Test func richTextAndPDFAreRealDocuments() throws {
        let rtf = try Export.data(.richText, body: Self.note, title: "Trip ideas")
        #expect(String(decoding: rtf.prefix(5), as: UTF8.self) == "{\\rtf")
        let pdf = try Export.data(.pdf, body: Self.note, title: "Trip ideas")
        #expect(String(decoding: pdf.prefix(4), as: UTF8.self) == "%PDF")
        #expect(pdf.count > 1_000)
    }

    /// A picture on the web must not stall PDF or rich-text export: waiting for one takes a minute, then fails
    /// (audit ED-6).
    @Test func webPicturesDoNotStallRichTextOrPDF() throws {
        let body = "# Note\n\n![remote](http://10.255.255.1/never.png)\n\nafter"
        var text: NSAttributedString?
        let elapsed = try ContinuousClock().measure { text = try Export.attributedText(body: body, title: "Note") }
        #expect(elapsed < .seconds(3), "took \(elapsed)")
        #expect(text?.string.contains("remote") == true, "the picture is kept as a link")
        #expect(text?.string.contains("after") == true)
    }

    // MARK: Pictures

    @Test func htmlCarriesPicturesStoredWithTheNotes() throws {
        let body = "![dot](attachments/dot.png) ![gone](attachments/gone.png) ![web](https://example.com/a.png)"
        let html = String(decoding: try Export.data(.html, body: body, title: "t", baseURL: folder.url), as: UTF8.self)
        #expect(html.contains("<img src=\"data:image/png;base64,"), "the stored picture is inside the page")
        #expect(!html.contains("attachments/dot.png"))
        #expect(html.contains("src=\"attachments/gone.png\""), "a missing picture keeps its address")
        #expect(html.contains("src=\"https://example.com/a.png\""), "a web picture stays on the web")
    }

    @Test func richTextWithPicturesIsAnRTFDPackage() throws {
        let body = "Look ![dot](attachments/dot.png)"
        #expect(Export.hasStoredPictures(body: body, baseURL: folder.url))
        #expect(!Export.hasStoredPictures(body: Self.note, baseURL: folder.url))
        #expect(!Export.hasStoredPictures(body: "![gone](attachments/gone.png)", baseURL: folder.url))
        #expect(ExportFormat.richText.fileExtension(withPictures: true) == "rtfd")
        #expect(ExportFormat.richText.fileExtension(withPictures: false) == "rtf")
        #expect(ExportFormat.html.fileExtension(withPictures: true) == "html")

        let url = folder.url.appending(path: "Look.rtfd")
        for _ in 1...2 {  // the second time over the first, as after the save panel's Replace
            try Export.write(.richText, body: body, title: "Look", baseURL: folder.url, to: url)
        }
        let text = try NSAttributedString(url: url, options: [:], documentAttributes: nil)
        #expect(text.string.contains("Look"))
        #expect(text.containsAttachments(in: NSRange(location: 0, length: text.length)))
    }

    @Test func copyingCarriesPicturesAsRTFD() throws {
        let pasteboard = makePasteboard()
        defer { pasteboard.releaseGlobally() }
        try Export.copyAsRichText(
            body: "Look ![dot](attachments/dot.png)", title: "t", baseURL: folder.url, to: pasteboard)
        let rich = pasteboard.data(forType: .rtfd).flatMap { NSAttributedString(rtfd: $0, documentAttributes: nil) }
        var pictures = 0
        rich?.enumerateAttribute(.attachment, in: NSRange(location: 0, length: rich?.length ?? 0)) { value, _, _ in
            if let attachment = value as? NSTextAttachment, attachment.fileWrapper?.regularFileContents != nil {
                pictures += 1
            }
        }
        #expect(pictures == 1)
    }

    /// Adds a sealed copy of the dot picture; its link and the PNG.
    private func sealPicture() throws -> (link: String, png: Data) {
        let png = try Data(contentsOf: folder.attachments.appending(path: "dot.png"))
        let key = SealedPicture.newKey()
        try SealedPicture.seal(png, named: "dot.png", with: key).write(
            to: folder.attachments.appending(path: "sealed.leafpic"))
        return (SealedPicture.link(to: "attachments/sealed.leafpic", key: key), png)
    }

    @Test func htmlCarriesASealedPictureAsData() throws {
        let (link, png) = try sealPicture()
        let html = String(
            decoding: try Export.data(.html, body: "![s](\(link))", title: "t", baseURL: folder.url), as: UTF8.self)
        #expect(html.contains("data:image/png;base64," + png.base64EncodedString()))
        #expect(!html.contains(".leafpic"))
    }

    @Test func richTextCarriesASealedPicture() throws {
        let link = try sealPicture().link
        let body = "Look ![s](\(link))"
        #expect(Export.hasStoredPictures(body: body, baseURL: folder.url))
        let text = try Export.attributedText(body: body, title: "t", baseURL: folder.url)
        var carried: [Data] = []
        text.enumerateAttribute(.attachment, in: NSRange(location: 0, length: text.length)) { value, _, _ in
            if let contents = (value as? NSTextAttachment)?.fileWrapper?.regularFileContents {
                carried.append(contents)
            }
        }
        #expect(carried.count == 1, "the import makes an attachment even for a broken picture, so look at its bytes")
        #expect(carried.first.map { NSBitmapImageRep(data: $0)?.pixelsWide } == 2)
    }

    /// Reading no bytes: a sealed link counts when its file is a regular file, even one that cannot be opened.
    @Test func storedPicturesAreFoundWithoutReadingThem() throws {
        let link = try sealPicture().link
        try Data("not a sealed picture".utf8).write(to: folder.attachments.appending(path: "sealed.leafpic"))
        #expect(Export.hasStoredPictures(body: "![s](\(link))", baseURL: folder.url))
        #expect(!Export.hasStoredPictures(body: "![s](attachments/sealed.leafpic)", baseURL: folder.url), "no key")
        #expect(Export.hasStoredPictures(body: "![d](attachments/dot.png)", baseURL: folder.url))
    }

    // MARK: PDF pages

    /// No page of a PDF goes through a file, pictures included: one from an encrypted note is never written plain
    /// (ADR-0020). Other tests write their own folders there meanwhile, so only PDFs
    /// are compared.
    @Test func aPDFLeavesNothingInTheTemporaryFolder() throws {
        func pdfs() throws -> Set<String> {
            let names = try FileManager.default.contentsOfDirectory(atPath: NSTemporaryDirectory())
            return Set(names.filter { $0.hasSuffix(".pdf") })
        }
        let link = try sealPicture().link
        let before = try pdfs()
        let lines = (1...300).map { "Line \($0) of the note" }.joined(separator: "\n\n")
        let data = try Export.data(.pdf, body: "![s](\(link))\n\n" + lines, title: "t", baseURL: folder.url)
        #expect(String(decoding: data.prefix(4), as: UTF8.self) == "%PDF")
        #expect(try pdfs() == before)
        // The 2 by 2 dot, not the 48 by 48 icon a picture that cannot be found gets.
        #expect(data.range(of: Data("/Width 2 /Height 2 ".utf8)) != nil, "the picture is in the PDF")
        #expect((PDFDocument(data: data)?.pageCount ?? 0) > 1)
        #expect(PDFDocument(data: data)?.string?.contains("Line 300 of the note") == true, "the text is drawn")
    }

    /// A picture taller than a page is one line no page can hold: AppKit moves the cut back to the line's top, and the
    /// pages would never advance. It is cut through, as the print machinery does.
    @Test func aLineTallerThanAPageEnds() throws {
        try redPNG(width: 100, height: 3000).write(to: folder.attachments.appending(path: "tall.png"))

        let data = try Export.data(
            .pdf, body: "Above\n\n![tall](attachments/tall.png)\n\nBelow", title: "t", baseURL: folder.url)

        let document = try #require(PDFDocument(data: data))
        #expect((2...10).contains(document.pageCount), "\(document.pageCount) pages")
        #expect(document.string?.contains("Below") == true, "the text after the picture is drawn")
    }

    /// Each page holds only the lines it shows: with a whole paragraph drawn and what falls outside the page hidden, a
    /// search in Preview would find a page's neighbouring lines on it.
    @Test(arguments: [" ", "\n\n"]) func eachWordIsOnOnePage(apart space: String) throws {
        let words = (1...1500).map { String(format: "w%04d", $0) }
        let data = try Export.data(.pdf, body: words.joined(separator: space), title: "t")
        let document = try #require(PDFDocument(data: data))
        #expect(document.pageCount > 1)
        var pages: [String: [Int]] = [:]
        for index in 0..<document.pageCount {
            for word in document.page(at: index)?.string?.split(whereSeparator: { $0.isWhitespace }) ?? [] {
                pages[String(word), default: []].append(index)
            }
        }
        let misplaced = words.filter { pages[$0]?.count != 1 }
        #expect(misplaced.isEmpty, "\(misplaced.prefix(5)): \(misplaced.prefix(5).map { pages[$0] ?? [] })")
    }

    /// No line is cut in half at a page break: the content area's first and last pixel rows hold no ink.
    @Test func aPDFBreaksPagesBetweenLines() throws {
        let body = (1...300).map { "Line \($0) of the note" }.joined(separator: "\n\n")
        let data = try Export.data(.pdf, body: body, title: "t")
        let document = try #require(PDFDocument(data: data))
        var cut: [Int] = []
        for index in 0..<document.pageCount {
            let page = try #require(document.page(at: index))
            let box = page.bounds(for: .mediaBox)
            let width = Int(box.width) * 2
            let height = Int(box.height) * 2
            let context = try #require(
                CGContext(
                    data: nil, width: width, height: height, bitsPerComponent: 8, bytesPerRow: width * 4,
                    space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue))
            context.setFillColor(.white)
            context.fill(CGRect(x: 0, y: 0, width: width, height: height))
            context.scaleBy(x: 2, y: 2)
            page.draw(with: .mediaBox, to: context)
            let pixels = try #require(context.data).assumingMemoryBound(to: UInt8.self)
            func ink(_ row: Int) -> Bool {
                (0..<width).contains {
                    let offset = row * width * 4 + $0 * 4
                    return Int(pixels[offset]) + Int(pixels[offset + 1]) + Int(pixels[offset + 2]) < 3 * 160
                }
            }
            if ink(56 * 2) || ink((Int(box.height) - 56) * 2 - 1) { cut.append(index) }
        }
        #expect(cut.isEmpty, "lines cut at the edge of pages \(cut)")
    }

    /// Paper is white whatever the app looks like: Dark Mode drew the dark text on a dark page.
    @Test func darkModeChangesNeitherPaperNorCopiedText() throws {
        _ = NSApplication.shared
        let appearance = NSApp.appearance
        defer { NSApp.appearance = appearance }
        func export(in name: NSAppearance.Name) throws -> (page: Data?, rich: Data) {
            NSApp.appearance = NSAppearance(named: name)
            let document = PDFDocument(data: try Export.data(.pdf, body: Self.note, title: "t"))
            let page = document?.page(at: 0)?.thumbnail(of: CGSize(width: 600, height: 800), for: .mediaBox)
            return (page?.tiffRepresentation, try Export.data(.richText, body: Self.note, title: "t"))
        }
        let light = try export(in: .aqua)
        let dark = try export(in: .darkAqua)
        #expect(light.page != nil)
        #expect(dark.page == light.page)
        #expect(dark.rich == light.rich)
    }

    // MARK: Copying

    @Test func copyingPutsBothRichAndPlainTextOnThePasteboard() throws {
        let pasteboard = makePasteboard()
        defer { pasteboard.releaseGlobally() }
        try Export.copyAsRichText(body: Self.note, title: "Trip ideas", to: pasteboard)
        #expect(pasteboard.string(forType: .string) == Self.note)
        #expect(pasteboard.string(forType: NSPasteboard.sourceType) == Bundle.main.bundleIdentifier)
        let rich = pasteboard.data(forType: .rtf).flatMap { NSAttributedString(rtf: $0, documentAttributes: nil) }
        #expect(rich?.string.contains("Trip ideas") == true)
        #expect(rich?.string.contains("**") == false)
    }

    @Test func richTextCopiedConcealedCarriesTheMark() throws {
        let pasteboard = makePasteboard()
        defer { pasteboard.releaseGlobally() }
        let before = pasteboard.changeCount
        try Export.copyAsRichText(body: Self.note, title: "t", to: pasteboard, isConcealed: true)
        #expect(pasteboard.changeCount == before + 1, "one declaration")
        #expect(pasteboard.types?.first == NSPasteboard.concealedType, "declared with the content, before it")
        #expect(pasteboard.string(forType: .string) == Self.note)
        #expect(pasteboard.data(forType: .rtf) != nil && pasteboard.data(forType: .rtfd) != nil)
        #expect(pasteboard.string(forType: NSPasteboard.sourceType) == Bundle.main.bundleIdentifier)
        try Export.copyAsRichText(body: Self.note, title: "t", to: pasteboard)
        #expect(pasteboard.types?.contains(NSPasteboard.concealedType) == false)
    }
}
