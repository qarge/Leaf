// SPDX-License-Identifier: PolyForm-Noncommercial-1.0.0
// Copyright (c) 2026 qarge

import AppKit
import LeafCore
import MarkdownEngine
import UniformTypeIdentifiers

/// What a note can be exported as.
public enum ExportFormat: String, CaseIterable, Sendable {
    case markdown
    case html
    case pdf
    case richText

    public var fileExtension: String {
        switch self {
        case .markdown: "md"
        case .html: "html"
        case .pdf: "pdf"
        case .richText: "rtf"
        }
    }

    /// Rich text with pictures is an RTFD package: RTF cannot carry them.
    public func fileExtension(withPictures pictures: Bool) -> String {
        self == .richText && pictures ? "rtfd" : fileExtension
    }
}

public enum ExportError: Error {
    /// The print machinery refused to write the PDF.
    case couldNotRender
}

/// Turns a note into a file. Markdown is the text as written; the other formats go through the same HTML the
/// live preview shows, so an export looks like the note.
public enum Export {
    /// Writes the note to `url`. Rich text goes as an RTFD package, pictures and all, when `url` ends in `.rtfd`.
    public static func write(_ format: ExportFormat, body: String, title: String, baseURL: URL?, to url: URL) throws {
        guard format == .richText, url.pathExtension.lowercased() == "rtfd" else {
            return try data(format, body: body, title: title, baseURL: baseURL).write(to: url, options: .atomic)
        }
        let text = try attributedText(body: body, title: title, baseURL: baseURL)
        try text.fileWrapper(
            from: NSRange(location: 0, length: text.length),
            documentAttributes: [.documentType: NSAttributedString.DocumentType.rtfd]
        ).write(to: url, options: .atomic, originalContentsURL: nil)
    }

    /// - Parameter baseURL: the notes folder, so pictures stored there are found. PDF and HTML carry them inside;
    ///   RTF drops them (`write` makes RTFD for a note with pictures, and copied rich text includes RTFD).
    public static func data(_ format: ExportFormat, body: String, title: String, baseURL: URL? = nil) throws -> Data {
        switch format {
        case .markdown:
            return Data(body.utf8)
        case .html:
            let page = MarkdownDocument(body).htmlPage(title: title) { dataAddress(of: $0, in: baseURL) }
            return Data(page.utf8)
        case .richText:
            let text = try attributedText(body: body, title: title, baseURL: baseURL)
            guard let rtf = text.rtf(from: NSRange(location: 0, length: text.length), documentAttributes: [:]) else {
                throw ExportError.couldNotRender
            }
            return rtf
        case .pdf:
            return try pdf(attributedText(body: body, title: title, baseURL: baseURL))
        }
    }

    /// The note as styled text, for the pasteboard and for PDF and RTF.
    /// - Parameter baseURL: the note's folder, so pictures stored next to the notes are found.
    public static func attributedText(body: String, title: String, baseURL: URL? = nil) throws -> NSAttributedString {
        let options: [NSAttributedString.DocumentReadingOptionKey: Any] = [
            .documentType: NSAttributedString.DocumentType.html, .characterEncoding: String.Encoding.utf8.rawValue,
        ]
        // No web pictures: the import would download them on the main thread (audit ED-6). Stored ones come inside the
        // page as `data:` addresses, so the import reads no file and a sealed picture is never written plain.
        let page = MarkdownDocument(body).htmlPage(title: title, webImages: false) { dataAddress(of: $0, in: baseURL) }
        return try NSAttributedString(data: Data(page.utf8), options: options, documentAttributes: nil)
    }

    /// Whether the note shows a picture stored on this Mac, so rich text has to be RTFD to carry it.
    public static func hasStoredPictures(body: String, baseURL: URL?) -> Bool {
        let document = MarkdownDocument(body)
        return (0..<document.lineCount).contains { line in
            document.spans(inLineAt: line).contains {
                guard case .image(let source, _) = $0.kind else { return false }
                return isStoredPicture(source, in: baseURL)
            }
        }
    }

    /// `storedPicture` without reading a byte, for the main thread: a plain file by its type and size, a sealed one by
    /// its link's key and size (an evicted iCloud file is not downloaded, a sealed one not decrypted).
    private static func isStoredPicture(_ source: String, in folder: URL?) -> Bool {
        guard let url = MarkdownEditor.pictureURL(for: source, in: folder), MarkdownEditor.isReadablePicture(url)
        else { return false }
        if url.pathExtension.lowercased() == SealedPicture.fileExtension {
            return SealedPicture.parts(of: source).key != nil
        }
        return UTType(filenameExtension: url.pathExtension)?.conforms(to: .image) == true
    }

    /// A picture stored on this Mac as a `data:` address, so the page carries it. `nil` leaves the source as written:
    /// a picture from the web, a missing or oversized file, or a file that is not a picture.
    static func dataAddress(of source: String, in folder: URL?) -> String? {
        guard let (data, mime) = storedPicture(source, in: folder) else { return nil }
        return "data:\(mime);base64,\(data.base64EncodedString())"
    }

    /// The bytes and media type when `source` names a picture stored on this Mac, no larger than the editor shows;
    /// read through the editor's own reader, which opens sealed pictures (whole-note encryption design, 2026-12-06).
    private static func storedPicture(_ source: String, in folder: URL?) -> (data: Data, mime: String)? {
        guard let (data, name) = MarkdownEditor.pictureData(for: source, in: folder),
            let type = UTType(filenameExtension: (name as NSString).pathExtension), type.conforms(to: .image),
            let mime = type.preferredMIMEType
        else { return nil }
        return (data, mime)
    }

    /// Copies the note to the pasteboard as rich text, pictures included (RTFD), with the Markdown as the plain-text
    /// fallback.
    public static func copyAsRichText(
        body: String, title: String, baseURL: URL? = nil, to pasteboard: NSPasteboard = .general,
        concealed: Bool = false
    ) throws {
        let text = try attributedText(body: body, title: title, baseURL: baseURL)
        let all = NSRange(location: 0, length: text.length)
        let rich = [
            (NSPasteboard.PasteboardType.rtfd, text.rtfd(from: all, documentAttributes: [:])),
            (.rtf, text.rtf(from: all, documentAttributes: [:])),
        ].compactMap { type, data in data.map { (type, $0) } }
        // Every type in one declaration with Leaf's marks, which go first (final review, item 5).
        pasteboard.markAsCopiedHere(declaring: [.string] + rich.map(\.0), concealed: concealed)
        pasteboard.setString(body, forType: .string)
        for (type, data) in rich { pasteboard.setData(data, forType: type) }
    }

    /// Laid out on paper in memory, one slice of the text view per page: a PDF print operation into memory makes one
    /// page of its rectangle, and the print job that paginates writes a file, which a picture must never be put in
    /// (whole-note encryption design, 2026-12-06).
    private static func pdf(_ text: NSAttributedString) throws -> Data {
        let margin: CGFloat = 56
        var paper = CGRect(origin: .zero, size: NSPrintInfo.shared.paperSize)
        let content = CGSize(width: paper.width - 2 * margin, height: paper.height - 2 * margin)
        // TextKit 1 draws the lines a page shows; TextKit 2 drew whole paragraphs, the clip only hid the lines a page
        // does not show, and a search in Preview found them on it (review of task 4).
        let view = NSTextView(usingTextLayoutManager: false)
        view.frame = NSRect(x: 0, y: 0, width: content.width, height: 1)
        view.textContainerInset = .zero
        view.textContainer?.lineFragmentPadding = 0
        view.textStorage?.setAttributedString(text)
        view.sizeToFit()

        let data = NSMutableData()
        guard let consumer = CGDataConsumer(data: data as CFMutableData),
            let context = CGContext(consumer: consumer, mediaBox: &paper, nil)
        else { throw ExportError.couldNotRender }
        // Each page ends where a line ends: the view moves a cut that would split one up to the line's top, as the
        // print machinery does. A line taller than a page (a tall picture) has its top at or above the page's: the
        // page is then cut through it, or the pages would never advance (final review, item 6).
        var top: CGFloat = 0
        repeat {
            var bottom = min(top + content.height, view.frame.height)
            if bottom < view.frame.height {
                var cut = bottom
                view.adjustPageHeightNew(&cut, top: top, bottom: bottom, limit: top + content.height * 0.8)
                if cut > top { bottom = cut }
            }
            let slice = CGRect(x: 0, y: top, width: content.width, height: bottom - top)
            context.beginPDFPage(nil)
            context.saveGState()
            // The view is flipped: its origin is the content's top left corner.
            context.translateBy(x: margin, y: paper.height - margin)
            context.scaleBy(x: 1, y: -1)
            context.clip(to: slice.offsetBy(dx: 0, dy: -top))
            context.translateBy(x: 0, y: -top)
            view.displayIgnoringOpacity(slice, in: NSGraphicsContext(cgContext: context, flipped: true))
            context.restoreGState()
            context.endPDFPage()
            top = bottom
        } while top < view.frame.height
        context.closePDF()
        return data as Data
    }
}
