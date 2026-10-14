// SPDX-License-Identifier: PolyForm-Noncommercial-1.0.0
// Copyright (c) 2026 qarge

import AppKit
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
}

public enum ExportError: Error {
    /// The print machinery refused to write the PDF.
    case couldNotRender
}

/// Turns a note into a file. Markdown is the text as written; the other formats go through the same HTML the
/// live preview shows, so an export looks like the note.
public enum Export {
    /// - Parameter baseURL: the notes folder, so pictures stored there are found. PDF and HTML carry them inside;
    ///   an RTF file drops them (copied rich text keeps them as RTFD).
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
        var options: [NSAttributedString.DocumentReadingOptionKey: Any] = [
            .documentType: NSAttributedString.DocumentType.html, .characterEncoding: String.Encoding.utf8.rawValue,
        ]
        if let baseURL { options[.baseURL] = baseURL }
        return try NSAttributedString(
            // No web pictures: the import would download them on the main thread (audit ED-6).
            data: Data(MarkdownDocument(body).htmlPage(title: title, webImages: false).utf8), options: options,
            documentAttributes: nil)
    }

    /// A picture stored on this Mac as a `data:` address, so the page carries it. `nil` leaves the source as written:
    /// a picture from the web, a missing or oversized file, or a file that is not a picture.
    static func dataAddress(of source: String, in folder: URL?) -> String? {
        guard let url = MarkdownEditor.pictureURL(for: source, in: folder),
            let type = UTType(filenameExtension: url.pathExtension), type.conforms(to: .image),
            let mime = type.preferredMIMEType,
            let size = try? url.resourceValues(forKeys: [.fileSizeKey]).fileSize,
            size <= MarkdownEditor.largestPicture, let data = try? Data(contentsOf: url)
        else { return nil }
        return "data:\(mime);base64,\(data.base64EncodedString())"
    }

    /// Copies the note to the pasteboard as rich text, pictures included (RTFD), with the Markdown as the plain-text
    /// fallback.
    public static func copyAsRichText(
        body: String, title: String, baseURL: URL? = nil, to pasteboard: NSPasteboard = .general
    ) throws {
        let text = try attributedText(body: body, title: title, baseURL: baseURL)
        let all = NSRange(location: 0, length: text.length)
        pasteboard.clearContents()
        pasteboard.setString(body, forType: .string)
        if let rtfd = text.rtfd(from: all, documentAttributes: [:]) { pasteboard.setData(rtfd, forType: .rtfd) }
        if let rtf = text.rtf(from: all, documentAttributes: [:]) { pasteboard.setData(rtf, forType: .rtf) }
        pasteboard.markAsCopiedHere()
    }

    /// Laid out on paper by the print machinery, which paginates the text for us.
    private static func pdf(_ text: NSAttributedString) throws -> Data {
        let info = NSPrintInfo.shared.copy() as! NSPrintInfo
        for margin in [\NSPrintInfo.topMargin, \.bottomMargin, \.leftMargin, \.rightMargin] {
            info[keyPath: margin] = 56
        }
        info.horizontalPagination = .fit
        info.verticalPagination = .automatic
        info.isHorizontallyCentered = false
        info.isVerticallyCentered = false
        let width = info.paperSize.width - info.leftMargin - info.rightMargin
        let view = NSTextView(frame: NSRect(x: 0, y: 0, width: width, height: 1))
        view.textContainerInset = .zero
        view.textContainer?.lineFragmentPadding = 0
        view.textStorage?.setAttributedString(text)
        view.sizeToFit()

        let url = FileManager.default.temporaryDirectory.appending(path: "\(UUID().uuidString).pdf")
        info.jobDisposition = .save
        info.dictionary()[NSPrintInfo.AttributeKey.jobSavingURL] = url
        let operation = NSPrintOperation(view: view, printInfo: info)
        operation.showsPrintPanel = false
        operation.showsProgressPanel = false
        guard operation.run() else { throw ExportError.couldNotRender }
        defer { try? FileManager.default.removeItem(at: url) }
        return try Data(contentsOf: url)
    }
}
