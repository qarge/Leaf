// SPDX-License-Identifier: PolyForm-Noncommercial-1.0.0
// Copyright (c) 2026 qarge

import Foundation

extension MarkdownDocument {
    /// The note as a standalone HTML page: the same document the editor shows, with a small stylesheet.
    /// - Parameters:
    ///   - webImages: `false` turns pictures from the web into links to them. AppKit's HTML import, which makes PDF
    ///     and rich text, downloads pictures on the main thread and can block for a minute.
    ///   - pictureAddress: the address to put in place of a picture's source, such as a `data:` address that carries
    ///     the picture inside the page; `nil` keeps the source as written.
    public func htmlPage(
        title: String, webImages: Bool = true, pictureAddress: @escaping (String) -> String? = { _ in nil }
    ) -> String {
        """
        <!DOCTYPE html>
        <html>
        <head>
        <meta charset="utf-8">
        <meta http-equiv="Content-Security-Policy" content="script-src 'none'; object-src 'none'">
        <title>\(HTML.escape(title))</title>
        <style>
        \(HTML.style)
        </style>
        </head>
        <body>
        \(HTML.body(of: self, pictures: HTML.Pictures(web: webImages, address: pictureAddress)))</body>
        </html>
        """
    }

    /// The note's markup without the page around it, for the pasteboard and for RTF and PDF.
    public var htmlBody: String { HTML.body(of: self) }
}

/// Markdown to HTML. Blocks come from the line facts, inline markup from the spans of each line, so the export
/// matches what the editor shows. A list item is one line: the parser classifies every line on its own.
enum HTML {
    /// How the page shows pictures: see `htmlPage`.
    struct Pictures {
        var web = true
        var address: (String) -> String? = { _ in nil }
    }

    static let style = """
        body { font: 16px/1.6 -apple-system, BlinkMacSystemFont, "Helvetica Neue", sans-serif;
               max-width: 44em; margin: 3em auto; padding: 0 1.5em; color: #1c1c1e; }
        h1, h2, h3, h4, h5, h6 { line-height: 1.25; margin: 1.6em 0 0.5em; }
        h1 { font-size: 1.9em; } h2 { font-size: 1.5em; } h3 { font-size: 1.25em; }
        code { font: 0.9em ui-monospace, SFMono-Regular, Menlo, monospace;
               background: rgba(128,128,128,0.14); border-radius: 4px; padding: 0.1em 0.3em; }
        pre { background: rgba(128,128,128,0.12); border-radius: 8px; padding: 0.8em 1em; overflow-x: auto; }
        pre code { background: none; padding: 0; }
        blockquote { border-left: 3px solid rgba(128,128,128,0.4); margin: 1em 0; padding: 0.1em 1em; color: #444; }
        blockquote.callout { border-left-width: 4px; }
        hr { border: none; border-top: 1px solid rgba(128,128,128,0.35); margin: 2em 0; }
        mark { background: rgba(255, 214, 10, 0.45); }
        a { color: #0a6fd8; }
        .tag { color: #0f8a72; }
        li.task { list-style: none; margin-left: -1.2em; }
        li.task input { margin-right: 0.4em; }
        @media (prefers-color-scheme: dark) {
          body { background: #1c1c1e; color: #eceff2; } blockquote { color: #b9bfc6; } a { color: #63b3ff; }
        }
        """

    static func body(of document: MarkdownDocument, pictures: Pictures = Pictures()) -> String {
        var out = ""
        var quotes = 0  // open <blockquote> elements
        var lists: [(indent: Int, ordered: Bool)] = []
        var paragraph = false
        var code = false
        var table = false

        func closeTable() {
            if table { out += "</table>\n" }
            table = false
        }

        func closeParagraph() {
            if paragraph { out += "</p>\n" }
            paragraph = false
        }
        func closeLists(downTo indent: Int = -1) {
            closeParagraph()
            closeTable()
            while let last = lists.last, last.indent > indent {
                out += "</li>\n" + (last.ordered ? "</ol>\n" : "</ul>\n")
                lists.removeLast()
            }
        }
        func setQuotes(_ depth: Int, callout: String?) {
            guard depth != quotes else { return }
            closeLists()
            while quotes > depth {
                out += "</blockquote>\n"
                quotes -= 1
            }
            while quotes < depth {
                let type = callout.map { " callout \(escape($0))" } ?? ""
                out += "<blockquote class=\"quote\(type)\">\n"
                quotes += 1
            }
        }

        for index in 0..<document.lineCount {
            let line = document.line(at: index)
            let info = line.info
            let spans = document.spans(inLineAt: index)
            let text = document.string as NSString

            if code, case .code = info.block {
                out += escape(codeText(of: line, spans: spans, in: text)) + "\n"
                continue
            }
            switch info.block {
            case .fence(let language, let isOpening):
                if isOpening {
                    closeLists()
                    setQuotes(info.quoteDepth, callout: info.callout)
                    let attribute = language.map { " class=\"language-\(escape($0))\"" } ?? ""
                    out += "<pre><code\(attribute)>"
                    code = true
                } else {
                    out += "</code></pre>\n"
                    code = false
                }
            case .code:
                out += escape(codeText(of: line, spans: spans, in: text)) + "\n"
            case .table(let info):
                guard info.row != .delimiter else { continue }  // the delimiter row is markup, not text
                if !table {
                    closeLists()
                    setQuotes(0, callout: nil)  // the parser only reads tables outside quotes
                    out += "<table>\n"
                    table = true
                }
                let tag = info.row == .header ? "th" : "td"
                out += "<tr>"
                for (column, cell) in info.cells.enumerated() {
                    let inside = spans.filter {
                        $0.range.location >= cell.location && NSMaxRange($0.range) <= NSMaxRange(cell)
                    }
                    let content = render(inside[...], in: cell, of: line, text: text, pictures: pictures)
                    out += "<\(tag)\(Self.style(of: info.alignments, at: column))>\(content)</\(tag)>"
                }
                out += "</tr>\n"
            case .blank:
                closeLists()
                setQuotes(0, callout: nil)
            case .thematicBreak:
                closeLists()
                setQuotes(info.quoteDepth, callout: info.callout)
                out += "<hr>\n"
            case .heading(let level):
                closeLists()
                setQuotes(info.quoteDepth, callout: info.callout)
                out += "<h\(level)>\(inline(spans, of: line, in: text, pictures: pictures))</h\(level)>\n"
            case .paragraph:
                setQuotes(info.quoteDepth, callout: info.callout)
                let content = inline(spans, of: line, in: text, pictures: pictures)
                if let item = info.listItem {
                    closeLists(downTo: item.indent)
                    if lists.last?.indent != item.indent {
                        out += item.isOrdered ? "<ol>\n" : "<ul>\n"
                        lists.append((item.indent, item.isOrdered))
                    } else {
                        out += "</li>\n"
                    }
                    let box = item.checked.map {
                        "<input type=\"checkbox\" disabled\($0 ? " checked" : "")> "
                    }
                    out += "<li\(box == nil ? "" : " class=\"task\"")>\(box ?? "")\(content)"
                } else if !lists.isEmpty {
                    out += "<br>\n" + content  // a wrapped line of the item above
                } else if paragraph {
                    out += "<br>\n" + content
                } else {
                    out += "<p>" + content
                    paragraph = true
                }
            }
        }
        if code { out += "</code></pre>\n" }
        closeLists()
        setQuotes(0, callout: nil)
        return out
    }

    /// `align="…"` for a column, when the delimiter row asked for one.
    private static func style(of alignments: [TableAlignment], at column: Int) -> String {
        switch column < alignments.count ? alignments[column] : TableAlignment.none {
        case .none: ""
        case .left: " style=\"text-align: left\""
        case .center: " style=\"text-align: center\""
        case .right: " style=\"text-align: right\""
        }
    }

    /// The code of a line inside a fenced block, without any quote markers before it.
    private static func codeText(of line: MarkdownDocument.Line, spans: [Span], in text: NSString) -> String {
        let code = spans.first { if case .codeBlock = $0.kind { true } else { false } }
        guard let code else { return text.substring(with: line.range) }
        return text.substring(
            with: NSRange(location: line.range.location + code.range.location, length: code.range.length))
    }

    /// One line's inline markup. Syntax and the markers of blocks are dropped, so only the text is left.
    private static func inline(
        _ spans: [Span], of line: MarkdownDocument.Line, in text: NSString, pictures: Pictures
    ) -> String {
        let relative = NSRange(location: 0, length: line.range.length)
        let html = render(spans[...], in: relative, of: line, text: text, pictures: pictures)
        return html.trimmingCharacters(in: .whitespaces)
    }

    /// Spans come sorted by location, longer first, so a span is followed by the spans inside it.
    private static func render(
        _ spans: ArraySlice<Span>, in range: NSRange, of line: MarkdownDocument.Line, text: NSString,
        pictures: Pictures
    ) -> String {
        func plain(_ from: Int, _ to: Int) -> String {
            guard to > from else { return "" }
            return escape(text.substring(with: NSRange(location: line.range.location + from, length: to - from)))
        }
        var out = ""
        var cursor = range.location
        var index = spans.startIndex
        while index < spans.endIndex {
            let span = spans[index]
            guard span.range.location >= cursor, NSMaxRange(span.range) <= NSMaxRange(range) else {
                index += 1
                continue
            }
            var next = index + 1
            while next < spans.endIndex, NSMaxRange(spans[next].range) <= NSMaxRange(span.range) { next += 1 }
            out += plain(cursor, span.range.location)
            let content = render(
                spans[(index + 1)..<next], in: span.range, of: line, text: text, pictures: pictures)
            out += wrap(span, content: content, pictures: pictures)
            cursor = NSMaxRange(span.range)
            index = next
        }
        return out + plain(cursor, NSMaxRange(range))
    }

    private static func wrap(_ span: Span, content: String, pictures: Pictures) -> String {
        switch span.kind {
        case .syntax, .listMarker, .taskMarker, .quoteMarker, .calloutMarker, .fence, .thematicBreak, .tableRule:
            return ""  // markup, not text
        case .strong: return "<strong>\(content)</strong>"
        case .emphasis: return "<em>\(content)</em>"
        case .strikethrough: return "<del>\(content)</del>"
        case .highlight: return "<mark>\(content)</mark>"
        case .code: return "<code>\(content)</code>"
        case .link(let destination): return "<a href=\"\(url(destination))\">\(content)</a>"
        case .url(let destination): return "<a href=\"\(url(destination))\">\(content)</a>"
        case .image(let source, let width):
            // Alt text is plain text: our own tags are dropped (every `<` from the note is already escaped).
            let alt = content.replacing(/<[^>]*>/, with: "")
            if !pictures.web, isWeb(source) { return "<a href=\"\(url(source))\">\(alt)</a>" }
            let size = width.map { " width=\"\($0)\"" } ?? ""
            let address = pictures.address(source).map(escape) ?? url(source)
            return "<img src=\"\(address)\" alt=\"\(alt)\"\(size)>"
        case .tag: return "<span class=\"tag\">\(content)</span>"
        case .wikiLink(let name):
            // Always a note beside this one: `./` keeps a colon in its name from reading as a scheme (review RV-8).
            return "<a class=\"wiki\" href=\"\(url("./" + name + ".md"))\">\(content)</a>"
        case .heading, .codeBlock, .codeToken, .reminder: return content
        }
    }

    /// Escapes by Unicode scalar, not by Character: a quote followed by a combining mark is one Character, and
    /// escaping Characters would let it close an attribute in the exported page (audit ED-1).
    static func escape(_ text: String) -> String {
        var out = String.UnicodeScalarView()
        for scalar in text.unicodeScalars {
            switch scalar {
            case "&": out.append(contentsOf: "&amp;".unicodeScalars)
            case "<": out.append(contentsOf: "&lt;".unicodeScalars)
            case ">": out.append(contentsOf: "&gt;".unicodeScalars)
            case "\"": out.append(contentsOf: "&quot;".unicodeScalars)
            case "'": out.append(contentsOf: "&#39;".unicodeScalars)
            default: out.append(scalar)
            }
        }
        return String(out)
    }

    /// Schemes an exported link or picture may use: the safe ones, files and FTP. Anything else — `javascript:`,
    /// `data:`, `vbscript:` — would run in the browser that opens the page, so it becomes a dead link (audit ED-2).
    private static let allowedSchemes = LinkScheme.safe.union(["file", "ftp"])

    /// The scheme a browser reads: it ignores whitespace and control characters inside one ("java\tscript:").
    private static func scheme(of destination: String) -> String? {
        let squeezed = destination.unicodeScalars.filter { $0.value > 0x20 && $0.value != 0x7F }
        return LinkScheme.of(String(String.UnicodeScalarView(squeezed)))
    }

    private static func isWeb(_ source: String) -> Bool { scheme(of: source).map { $0 != "file" } ?? false }

    /// Whether a destination may stay in the page; one without a scheme is a relative path and stays.
    static func isAllowed(_ destination: String) -> Bool {
        scheme(of: destination).map(allowedSchemes.contains) ?? true
    }

    /// A destination fit for an attribute: percent-encoded where it has to be, then escaped.
    private static func url(_ destination: String) -> String {
        guard isAllowed(destination) else { return "#" }
        // An escape already written (`A%20B.png`) stays as it is; any other `%` is a literal one and is encoded
        // (review RV-7). Everything else outside the allowed set is encoded as usual.
        var text = ""
        let scalars = Array(destination.unicodeScalars)
        for (index, scalar) in scalars.enumerated() {
            let isEscape =
                scalar == "%" && index + 2 < scalars.count && scalars[index + 1].properties.isASCIIHexDigit
                && scalars[index + 2].properties.isASCIIHexDigit
            if scalar == "%", !isEscape {
                text += "%25"
            } else if scalar == "%" {
                text += "%"
            } else {
                text += String(scalar).addingPercentEncoding(withAllowedCharacters: .urlFragmentAllowed) ?? ""
            }
        }
        return escape(text)
    }
}
