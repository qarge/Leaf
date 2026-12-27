// SPDX-License-Identifier: PolyForm-Noncommercial-1.0.0
// Copyright (c) 2026 qarge

import Foundation

extension MarkdownDocument {
    /// The note as a standalone HTML page: the same document the editor shows, with a small stylesheet.
    /// - Parameters:
    ///   - showsWebPictures: `false` turns pictures from the web into links to them. AppKit's HTML import, which makes
    ///     PDF and rich text, downloads pictures on the main thread and can block for a minute.
    ///   - pictureAddress: the address to put in place of a picture's source, such as a `data:` address that carries
    ///     the picture inside the page; `nil` keeps the source as written.
    public func htmlPage(
        title: String, showsWebPictures: Bool = true, pictureAddress: @escaping (String) -> String? = { _ in nil }
    ) -> String {
        """
        <!DOCTYPE html>
        <html>
        <head>
        <meta charset="utf-8">
        <meta http-equiv="Content-Security-Policy" content="script-src 'none'; object-src 'none'">
        <title>\(HTMLRenderer.escape(title))</title>
        <style>
        \(HTMLRenderer.style)
        </style>
        </head>
        <body>
        \(HTMLRenderer.body(of: self, pictures: HTMLRenderer.Pictures(showsWeb: showsWebPictures, address: pictureAddress)))</body>
        </html>
        """
    }

    /// The note's markup without the page around it, for the pasteboard and for RTF and PDF.
    var htmlBody: String { HTMLRenderer.body(of: self) }
}

/// Markdown to HTML. Blocks come from the line facts, inline markup from the spans of each line, so the export
/// matches what the editor shows. A list item is one line: the parser classifies every line on its own.
enum HTMLRenderer {
    /// How the page shows pictures: see `htmlPage`.
    struct Pictures {
        /// False turns a picture from the web into a link to it.
        var showsWeb = true
        /// The address to put in place of a picture's source; nil keeps the source.
        var address: (String) -> String? = { _ in nil }
    }

    /// The page's stylesheet.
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

    /// Schemes an exported link or picture may use: the safe ones, files and FTP. Anything else — `javascript:`,
    /// `data:`, `vbscript:` — would run in the browser that opens the page, so it becomes a dead link (audit ED-2).
    private static let allowedSchemes = LinkScheme.safe.union(["file", "ftp"])

    // MARK: Blocks

    /// The markup of the whole note, without the page around it.
    static func body(of document: MarkdownDocument, pictures: Pictures = Pictures()) -> String {
        var out = ""
        var quotes: [String?] = []  // the callout each open <blockquote> is drawn as, the outermost first
        var hasLeftQuotes = false  // a line of code outside them came, which the block of code goes on past
        var lists: [(indent: Int, isOrdered: Bool)] = []
        var isInParagraph = false
        var isInCode = false
        var isInTable = false
        let text = document.string as NSString

        func closeTable() {
            if isInTable { out += "</table>\n" }
            isInTable = false
        }

        func closeParagraph() {
            if isInParagraph { out += "</p>\n" }
            isInParagraph = false
        }

        func closeLists(downTo indent: Int = -1) {
            closeParagraph()
            closeTable()
            while let last = lists.last, last.indent > indent {
                out += "</li>\n" + (last.isOrdered ? "</ol>\n" : "</ul>\n")
                lists.removeLast()
            }
        }

        /// Closes and opens quotes down to `depth`. A line that `starts` a callout where one of another kind is open
        /// gets a box of its own, in the quotes around it; any other line stays in the box it returns to, or in a plain
        /// quote.
        func setQuotes(_ depth: Int, callout: String?, starts: Bool = false) {
            var kept = hasLeftQuotes ? 0 : min(depth, quotes.count)
            hasLeftQuotes = false
            if starts, kept == depth, quotes[depth - 1] != callout { kept -= 1 }
            guard kept != depth || depth != quotes.count else { return }
            closeLists()
            while quotes.count > kept {
                out += "</blockquote>\n"
                quotes.removeLast()
            }
            while quotes.count < depth {
                let box = starts && quotes.count == depth - 1 ? callout : nil
                out += "<blockquote class=\"quote\(box.map { " callout \(escape($0))" } ?? "")\">\n"
                quotes.append(box)
            }
        }

        func openItem(_ item: ListItem) {
            closeLists(downTo: item.indent)
            if let last = lists.last, last == (item.indent, !item.isOrdered) {
                closeLists(downTo: item.indent - 1)  // an item of the other kind starts its own list
            }
            if lists.last?.indent != item.indent {
                // Counted from the first item's number, as a blank line in a list ends it here.
                let start = item.number.flatMap { $0 == 1 ? nil : " start=\"\($0)\"" } ?? ""
                out += item.isOrdered ? "<ol\(start)>\n" : "<ul>\n"
                lists.append((item.indent, item.isOrdered))
            } else {
                out += "</li>\n"
            }
            let box = item.isChecked.map {
                "<input type=\"checkbox\" disabled\($0 ? " checked" : "")> "
            }
            out += "<li\(box == nil ? "" : " class=\"task\"")>\(box ?? "")"
        }

        for index in 0..<document.lineCount {
            let line = document.line(at: index)
            let info = line.info
            let spans = document.spans(inLineAt: index)

            if isInCode, info.quoteDepth == 0 { hasLeftQuotes = true }
            if isInCode, case .code = info.block {
                out += escape(codeText(of: line, spans: spans, in: text)) + "\n"
                continue
            }
            switch info.block {
            case .fence(let language, let isOpening):
                if isOpening {
                    if info.listItem == nil { closeLists() }
                    setQuotes(info.quoteDepth, callout: info.callout)
                    if let item = info.listItem { openItem(item) }
                    let attribute = language.map { " class=\"language-\(escape($0))\"" } ?? ""
                    out += "<pre><code\(attribute)>"
                    isInCode = true
                } else {
                    out += "</code></pre>\n"
                    isInCode = false
                }
            case .code:
                out += escape(codeText(of: line, spans: spans, in: text)) + "\n"
            case .table(let info):
                guard info.row != .delimiter else { continue }  // the delimiter row is markup, not text
                if !isInTable {
                    closeLists()
                    setQuotes(0, callout: nil)  // the parser only reads tables outside quotes
                    out += "<table>\n"
                    isInTable = true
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
                // ">" alone is a line of its quote.
                setQuotes(hasLeftQuotes ? 0 : min(quotes.count, info.quoteDepth), callout: info.callout)
            case .thematicBreak:
                closeLists()
                setQuotes(info.quoteDepth, callout: info.callout)
                out += "<hr>\n"
            case .heading(let level):
                closeLists()
                setQuotes(info.quoteDepth, callout: info.callout)
                out += "<h\(level)>\(inline(spans, of: line, in: text, pictures: pictures))</h\(level)>\n"
            case .paragraph:
                closeTable()
                let startsCallout = spans.contains(where: \.kind.isCalloutMarker)
                setQuotes(info.quoteDepth, callout: info.callout, starts: startsCallout)
                let content = inline(spans, of: line, in: text, pictures: pictures)
                if let item = info.listItem {
                    openItem(item)
                    out += content
                } else if !lists.isEmpty {
                    out += "<br>\n" + content  // a wrapped line of the item above
                } else if isInParagraph {
                    out += "<br>\n" + content
                } else {
                    out += "<p>" + content
                    isInParagraph = true
                }
            }
        }
        if isInCode { out += "</code></pre>\n" }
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
        guard let code = spans.first(where: \.kind.isCodeBlock) else { return text.substring(with: line.range) }
        return text.substring(
            with: NSRange(location: line.range.location + code.range.location, length: code.range.length))
    }

    // MARK: Inline markup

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

    /// The element a span stands for, around its content; nothing for markup.
    private static func wrap(_ span: Span, content: String, pictures: Pictures) -> String {
        switch span.kind {
        case .syntax, .listMarker, .taskMarker, .quoteMarker, .calloutMarker, .fence, .thematicBreak, .tableRule:
            return ""  // markup, not text
        case .strong: return "<strong>\(content)</strong>"
        case .emphasis: return "<em>\(content)</em>"
        case .strikethrough: return "<del>\(content)</del>"
        case .highlight: return "<mark>\(content)</mark>"
        case .code: return "<code>\(content)</code>"
        case .link(let destination):
            return "<a href=\"\(url(LinkScheme.unescaped(destination)))\">\(content)</a>"
        case .url(let destination): return "<a href=\"\(url(destination))\">\(content)</a>"
        case .image(let source, let width):
            // Alt text is plain text: our own tags are dropped (every `<` from the note is already escaped).
            let alt = content.replacing(/<[^>]*>/, with: "")
            if !pictures.showsWeb, isWeb(source) { return "<a href=\"\(url(source))\">\(alt)</a>" }
            let size = width.map { " width=\"\($0)\"" } ?? ""
            let address = pictures.address(source).map(escape) ?? url(source, isFile: true)
            return "<img src=\"\(address)\" alt=\"\(alt)\"\(size)>"
        case .tag: return "<span class=\"tag\">\(content)</span>"
        case .wikiLink(let name):
            // Always a note beside this one: `./` keeps a colon in its name from reading as a scheme (review RV-8).
            return "<a class=\"wiki\" href=\"\(url("./" + name + ".md", isFile: true))\">\(content)</a>"
        case .heading, .codeBlock, .codeToken, .reminder: return content
        }
    }

    // MARK: Text and addresses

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

    /// The scheme a browser reads: it ignores whitespace and control characters inside one ("java\tscript:").
    private static func scheme(of destination: String) -> String? {
        let squeezed = destination.unicodeScalars.filter { $0.value > 0x20 && $0.value != 0x7F }
        return LinkScheme.of(String(String.UnicodeScalarView(squeezed)))
    }

    /// Whether a source has a scheme other than `file:`.
    private static func isWeb(_ source: String) -> Bool { scheme(of: source).map { $0 != "file" } ?? false }

    /// Whether a destination may stay in the page; one without a scheme is a relative path and stays.
    private static func isAllowed(_ destination: String) -> Bool {
        scheme(of: destination).map(allowedSchemes.contains) ?? true
    }

    /// A destination fit for an attribute: percent-encoded where it has to be, then escaped. `isFile` says that a
    /// relative one names a file and no place in it.
    private static func url(_ destination: String, isFile: Bool = false) -> String {
        guard isAllowed(destination) else { return "#" }
        // A `#` begins a fragment, but a relative path may have one in a name ("C#.md"): there it does so only at the
        // start or after a file's extension.
        let path = String(destination.unicodeScalars.prefix { $0 != "#" })
        let hasFragment =
            isWeb(destination) || !isFile && (path.isEmpty || !(path as NSString).pathExtension.isEmpty)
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
            } else if scalar == "%" || scalar == "#" && hasFragment {
                text.unicodeScalars.append(scalar)
            } else {
                text += String(scalar).addingPercentEncoding(withAllowedCharacters: .urlFragmentAllowed) ?? ""
            }
        }
        return escape(text)
    }
}
