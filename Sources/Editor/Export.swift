// SPDX-License-Identifier: PolyForm-Noncommercial-1.0.0
// Copyright (c) 2026 qarge

import AppKit
import MarkdownEngine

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
    /// - Parameter baseURL: the notes folder, so pictures stored there are found. PDF embeds them; RTF and rich
    ///   text drop pictures, and HTML keeps the relative links, which work while the page sits beside the notes.
    public static func data(_ format: ExportFormat, body: String, title: String, baseURL: URL? = nil) throws -> Data {
        switch format {
        case .markdown:
            return Data(body.utf8)
        case .html:
            return Data(MarkdownDocument(body).htmlPage(title: title).utf8)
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

    /// Copies the note to the pasteboard as rich text, with the Markdown as the plain-text fallback.
    public static func copyAsRichText(
        body: String, title: String, baseURL: URL? = nil, to pasteboard: NSPasteboard = .general
    ) throws {
        let text = try attributedText(body: body, title: title, baseURL: baseURL)
        let rtf = text.rtf(from: NSRange(location: 0, length: text.length), documentAttributes: [:])
        pasteboard.clearContents()
        pasteboard.setString(body, forType: .string)
        if let rtf { pasteboard.setData(rtf, forType: .rtf) }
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
