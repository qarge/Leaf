// SPDX-License-Identifier: PolyForm-Noncommercial-1.0.0
// Copyright (c) 2026 qarge

import Foundation

/// Inline syntax within one line: code spans, backslash escapes, autolinks and bare URLs, links and pictures,
/// and emphasis via the CommonMark delimiter-run algorithm (`*`, `_`), plus `~~strikethrough~~`,
/// `==highlight==` (exactly two characters), `#tags` and `[[wiki links]]`.
/// Inline syntax never spans a line break (documented deviation).
enum InlineParser {
    /// A run of `*`, `_`, `~` or `=`.
    private struct Delimiter {
        /// The character it is made of.
        var character: UInt16
        /// The first character of the run not used yet.
        var start: Int
        /// The characters of the run not used yet.
        var count: Int
        /// Where the run began: it tells runs apart, since they never overlap.
        let originalStart: Int
        /// How long the run was.
        let originalCount: Int
        /// It may begin emphasis.
        let canOpen: Bool
        /// It may end emphasis.
        let canClose: Bool
    }

    /// A `[` or `![` that may open a link or a picture.
    private struct Bracket {
        /// Where it is; for a picture, where its `!` is.
        let start: Int
        /// A `![`, rather than a `[`.
        let isPicture: Bool
        /// How many delimiters came before it: emphasis inside the link pairs only the later ones.
        let delimiterBottom: Int
    }

    /// The last search for a title's closing character, per character. Each search runs to the line's end, so one
    /// that starts inside a stretch already searched has the same answer; without this, a line of `[a](x (` took time
    /// quadratic in its length (audit PERF-1).
    private struct TitleSearches {
        private var last: [UInt16: (from: Int, close: Int?)] = [:]

        /// Where the next unescaped `closing` from `start` on is.
        mutating func close(_ closing: UInt16, in c: [UInt16], from start: Int, end: Int) -> Int? {
            if let (from, close) = last[closing], from <= start, start <= (close ?? end) { return close }
            let close = (start..<end).first { c[$0] == closing && c[$0 - 1] != ascii("\\") }
            last[closing] = (start, close)
            return close
        }
    }

    /// The backtick runs of the line after the first opening one, read once, by length: a code span closes at the next
    /// run as long as its opening one. Searched from the opening run each time, unmatched runs of different lengths
    /// took time n·√n.
    private struct BacktickRuns {
        private var starts: [Int: [Int]]?
        /// Per length, the first run in `starts` not yet passed: openings only move forward along the line.
        private var passed: [Int: Int] = [:]

        /// Where the next run of `length` backticks from `start` on is.
        mutating func close(length: Int, from start: Int, in c: [UInt16], end: Int) -> Int? {
            let starts = self.starts ?? Self.runs(in: c, from: start, end: end)
            self.starts = starts
            guard let runs = starts[length] else { return nil }
            var next = passed[length, default: 0]
            while next < runs.count, runs[next] < start { next += 1 }
            passed[length] = next
            return next < runs.count ? runs[next] : nil
        }

        private static func runs(in c: [UInt16], from start: Int, end: Int) -> [Int: [Int]] {
            var runs: [Int: [Int]] = [:]
            var i = start
            while i < end {
                guard c[i] == ascii("`") else {
                    i += 1
                    continue
                }
                let length = runLength(c, from: i, end: end)
                runs[length, default: []].append(i)
                i += length
            }
            return runs
        }
    }

    /// The most digits read of a number in a picture's size.
    private static let mostSizeDigits = 5

    // MARK: Parsing

    /// The inline spans of one line, in the order they are found. `c` is the line's UTF-16 units, here and in the
    /// helpers; only `range` of it is read as inline syntax. In a table row, an address ends at a pipe between cells.
    static func parse(_ c: [UInt16], range: Range<Int>, isTableRow: Bool = false) -> [Span] {
        var spans: [Span] = []
        var delimiters: [Delimiter] = []
        var brackets: [Bracket] = []
        // Brackets below this index cannot open a link: a link closed after them, and links cannot contain links.
        var inactiveBelow = 0
        func push(_ bracket: Bracket) {
            inactiveBelow = min(inactiveBelow, brackets.count)
            brackets.append(bracket)
        }
        // Addresses, as indices in `spans`: those no link holds yet, and those that are part of a link's text.
        var addresses: [Int] = []
        var linked: Set<Int> = []
        var titles = TitleSearches()
        var backtickRuns = BacktickRuns()
        let end = range.upperBound
        var i = range.lowerBound

        while i < end {
            let unit = c[i]
            switch unit {
            case ascii("\\"):
                if i + 1 < end, isASCIIPunctuation(c[i + 1]) {
                    spans.append(Span(.syntax, NSRange(location: i, length: 1)))
                    i += 2
                } else {
                    i += 1
                }

            case ascii("`"):
                let run = runLength(c, from: i, end: end)
                if let close = backtickRuns.close(length: run, from: i + run, in: c, end: end) {
                    spans.append(Span(.syntax, NSRange(location: i, length: run)))
                    spans.append(Span(.code, NSRange(location: i + run, length: close - i - run)))
                    if isTableRow {  // the backslash that keeps a pipe in its cell is not part of the code
                        for pipe in (i + run)..<close where c[pipe] == ascii("|") && c[pipe - 1] == ascii("\\") {
                            spans.append(Span(.syntax, NSRange(location: pipe - 1, length: 1)))
                        }
                    }
                    spans.append(Span(.syntax, NSRange(location: close, length: run)))
                    i = close + run
                } else {
                    i += run  // an unmatched run is literal text
                }

            case ascii("<"):
                if let close = autolinkEnd(c, from: i, end: end) {
                    let url = String(decoding: c[(i + 1)..<close], as: UTF16.self)
                    spans.append(Span(.syntax, NSRange(location: i, length: 1)))
                    addresses.append(spans.count)
                    spans.append(Span(.url(url), NSRange(location: i + 1, length: close - i - 1)))
                    spans.append(Span(.syntax, NSRange(location: close, length: 1)))
                    i = close + 1
                } else {
                    i += 1
                }

            case ascii("*"), ascii("_"), ascii("~"), ascii("="):
                let run = runLength(c, from: i, end: end)
                if unit == ascii("*") || unit == ascii("_") || run == 2 {
                    let (canOpen, canClose) = flanking(c, runStart: i, runEnd: i + run, range: range, character: unit)
                    if canOpen || canClose {
                        delimiters.append(
                            Delimiter(
                                character: unit, start: i, count: run, originalStart: i, originalCount: run,
                                canOpen: canOpen,
                                canClose: canClose))
                    }
                }
                i += run

            case ascii("!") where i + 1 < end && c[i + 1] == ascii("["):
                push(Bracket(start: i, isPicture: true, delimiterBottom: delimiters.count))
                i += 2

            case ascii("[") where i + 1 < end && c[i + 1] == ascii("["):
                if let close = wikiLinkEnd(c, from: i + 2, end: end) {
                    let name = String(decoding: c[(i + 2)..<close], as: UTF16.self)
                    spans.append(Span(.syntax, NSRange(location: i, length: 2)))
                    spans.append(Span(.wikiLink(name), NSRange(location: i + 2, length: close - i - 2)))
                    spans.append(Span(.syntax, NSRange(location: close, length: 2)))
                    i = close + 2
                } else {
                    push(Bracket(start: i, isPicture: false, delimiterBottom: delimiters.count))
                    i += 1
                }

            case ascii("["):
                push(Bracket(start: i, isPicture: false, delimiterBottom: delimiters.count))
                i += 1

            case ascii("#"):
                if let tagEnd = tagEnd(c, from: i, range: range) {
                    let name = String(decoding: c[(i + 1)..<tagEnd], as: UTF16.self)
                    spans.append(Span(.tag(name), NSRange(location: i, length: tagEnd - i)))
                    i = tagEnd
                } else {
                    i += 1
                }

            case ascii("]"):
                guard let opener = brackets.popLast(), opener.isPicture || brackets.count >= inactiveBelow,
                    let destination = inlineDestination(c, from: i + 1, end: end, titles: &titles)
                else {
                    i += 1
                    continue
                }
                let openerLength = opener.isPicture ? 2 : 1
                var textRange = NSRange(location: opener.start + openerLength, length: i - opener.start - openerLength)
                let size = opener.isPicture ? pictureSize(c, closing: textRange) : nil
                if let size { textRange.length = size.start - textRange.location }
                spans.append(Span(.syntax, NSRange(location: opener.start, length: openerLength)))
                spans.append(
                    Span(
                        opener.isPicture
                            ? .image(source: destination.url, width: size?.width)
                            : .link(destination: destination.url),
                        textRange))
                if let size { spans.append(Span(.syntax, NSRange(location: size.start, length: i - size.start))) }
                spans.append(Span(.syntax, NSRange(location: i, length: destination.end - i)))
                processEmphasis(&delimiters, bottom: opener.delimiterBottom, into: &spans)
                if !opener.isPicture { inactiveBelow = brackets.count }
                while let address = addresses.last, spans[address].range.location > opener.start {
                    linked.insert(address)
                    addresses.removeLast()
                }
                i = destination.end

            case ascii("h"), ascii("w"):
                if let urlEnd = bareURLEnd(
                    c, from: i, range: range, isInBrackets: !brackets.isEmpty, isTableRow: isTableRow)
                {
                    var url = String(decoding: c[i..<urlEnd], as: UTF16.self)
                    if unit == ascii("w") { url = "http://" + url }
                    addresses.append(spans.count)
                    spans.append(Span(.url(url), NSRange(location: i, length: urlEnd - i)))
                    i = urlEnd
                } else {
                    i += 1
                }

            default:
                i += 1
            }
        }
        processEmphasis(&delimiters, bottom: 0, into: &spans)
        return linked.isEmpty ? spans : spans.indices.filter { !linked.contains($0) }.map { spans[$0] }
    }

    // MARK: Emphasis (CommonMark "process emphasis")

    /// Pairs the delimiters from `bottom` on, adds their spans, and takes them off the list.
    private static func processEmphasis(_ delimiters: inout [Delimiter], bottom: Int, into spans: inout [Span]) {
        // Per closer kind, the run where a previous opener search failed: searching below it again is pointless,
        // which keeps pathological lines linear. Keyed by text position.
        var openersBottom: [Int: Int] = [:]
        // The runs left of the closer that may still open, in order. A match pops the runs above its opener, so no run
        // is removed from the middle of an array: shifting the rest made long lines quadratic (audit PERF-1).
        var openers: [Delimiter] = []
        let bottom = min(bottom, delimiters.count)
        for var closer in delimiters[bottom...] {
            guard closer.canClose else {
                openers.append(closer)
                continue
            }
            let key = Int(closer.character) * 8 + (closer.canOpen ? 4 : 0) + closer.originalCount % 3
            while closer.count > 0 {
                var found: Int?
                var candidate = openers.count - 1
                while candidate >= 0, openers[candidate].originalStart >= openersBottom[key, default: 0] {
                    let opener = openers[candidate]
                    if opener.character == closer.character, opener.canOpen, matches(opener, closer) {
                        found = candidate
                        break
                    }
                    candidate -= 1
                }
                guard let found else {
                    openersBottom[key] = closer.originalStart
                    if closer.canOpen { openers.append(closer) }
                    break
                }

                let isEmphasisCharacter = closer.character == ascii("*") || closer.character == ascii("_")
                let used = isEmphasisCharacter && (openers[found].count < 2 || closer.count < 2) ? 1 : 2
                let kind: SpanKind
                switch closer.character {
                case ascii("~"): kind = .strikethrough
                case ascii("="): kind = .highlight
                default: kind = used == 2 ? .strong : .emphasis
                }
                let openerMarker = openers[found].start + openers[found].count - used
                let closerMarker = closer.start
                spans.append(Span(.syntax, NSRange(location: openerMarker, length: used)))
                spans.append(
                    Span(kind, NSRange(location: openerMarker + used, length: closerMarker - openerMarker - used)))
                spans.append(Span(.syntax, NSRange(location: closerMarker, length: used)))

                openers[found].count -= used
                closer.count -= used
                closer.start += used
                openers.removeSubrange((found + 1)...)
                if openers[found].count == 0 { openers.removeLast() }
            }
        }
        delimiters.removeSubrange(bottom...)
    }

    /// Whether two runs of one character may pair.
    private static func matches(_ opener: Delimiter, _ closer: Delimiter) -> Bool {
        guard opener.character == ascii("*") || opener.character == ascii("_") else {
            return opener.originalCount == 2 && closer.originalCount == 2
        }
        // "Rule of 3": a run that can both open and close does not pair with one whose combined
        // length is a multiple of 3, unless both lengths are multiples of 3.
        if opener.canClose || closer.canOpen,
            (opener.originalCount + closer.originalCount) % 3 == 0,
            !(opener.originalCount % 3 == 0 && closer.originalCount % 3 == 0)
        {
            return false
        }
        return true
    }

    /// Whether a run may open and may close emphasis, by the characters around it (CommonMark).
    private static func flanking(_ c: [UInt16], runStart: Int, runEnd: Int, range: Range<Int>, character: UInt16)
        -> (canOpen: Bool, canClose: Bool)
    {
        let before = runStart > range.lowerBound ? scalar(c, endingAt: runStart) : nil
        let after = runEnd < range.upperBound ? scalar(c, startingAt: runEnd) : nil
        let beforeIsSpace = before.map(isUnicodeWhitespace) ?? true
        let afterIsSpace = after.map(isUnicodeWhitespace) ?? true
        let beforeIsPunctuation = before.map(isUnicodePunctuation) ?? false
        let afterIsPunctuation = after.map(isUnicodePunctuation) ?? false
        let isLeftFlanking = !afterIsSpace && (!afterIsPunctuation || beforeIsSpace || beforeIsPunctuation)
        let isRightFlanking = !beforeIsSpace && (!beforeIsPunctuation || afterIsSpace || afterIsPunctuation)
        if character == ascii("_") {  // no intraword emphasis with underscores
            return (
                isLeftFlanking && (!isRightFlanking || beforeIsPunctuation),
                isRightFlanking && (!isLeftFlanking || afterIsPunctuation)
            )
        }
        return (isLeftFlanking, isRightFlanking)
    }

    // MARK: Links, pictures, tags and addresses

    /// The `]]` that closes a wiki link opened at `start`, or nil when there is none or the name is empty.
    private static func wikiLinkEnd(_ c: [UInt16], from start: Int, end: Int) -> Int? {
        var i = start
        while i + 1 < end {
            if c[i] == ascii("]") && c[i + 1] == ascii("]") { return i > start ? i : nil }
            if c[i] == ascii("[") { return nil }
            i += 1
        }
        return nil
    }

    /// The end of a `#tag` starting at `start`: letters, digits, `_`, `-` and `/`, after a boundary, and never
    /// starting with a digit, so `#1` and `x#y` are plain text.
    private static func tagEnd(_ c: [UInt16], from start: Int, range: Range<Int>) -> Int? {
        func isName(_ index: Int) -> Bool { TagSyntax.isNameCharacter(at: index, count: c.count) { c[$0] } }
        if start > range.lowerBound, isName(start - 1) { return nil }
        var i = start + 1
        guard i < range.upperBound, isName(i), !isDigit(c[i]) else { return nil }
        while i < range.upperBound, isName(i) { i += 1 }
        return i
    }

    /// `(destination "optional title")` right after `]`; returns the URL and the index after `)`. Parentheses in a
    /// destination nest at most 32 deep, as CommonMark allows and cmark does: each `](` scanned past every later one
    /// to the line's end (audit PERF-1).
    private static func inlineDestination(
        _ c: [UInt16], from start: Int, end: Int, titles: inout TitleSearches
    ) -> (url: String, end: Int)? {
        guard start < end, c[start] == ascii("(") else { return nil }
        var i = skipSpaces(c, from: start + 1, end: end)
        let urlStart: Int
        let urlEnd: Int
        if i < end, c[i] == ascii("<") {
            urlStart = i + 1
            guard let close = (urlStart..<end).first(where: { c[$0] == ascii(">") || c[$0] == ascii("<") }),
                c[close] == ascii(">")
            else { return nil }
            urlEnd = close
            i = close + 1
        } else {
            urlStart = i
            var depth = 0
            while i < end, !isSpaceOrTab(c[i]) {
                if c[i] == ascii("\\"), i + 1 < end {
                    i += 2
                    continue
                }
                if c[i] == ascii("(") {
                    depth += 1
                    if depth > 32 { return nil }
                }
                if c[i] == ascii(")") {
                    if depth == 0 { break }
                    depth -= 1
                }
                i += 1
            }
            urlEnd = i
        }
        let afterURL = skipSpaces(c, from: i, end: end)
        i = afterURL
        if i < end, afterURL > urlEnd, c[i] == ascii("\"") || c[i] == ascii("'") || c[i] == ascii("(") {
            let closing = c[i] == ascii("(") ? ascii(")") : c[i]
            guard let close = titles.close(closing, in: c, from: i + 1, end: end) else { return nil }
            i = skipSpaces(c, from: close + 1, end: end)
        }
        guard i < end, c[i] == ascii(")") else { return nil }
        return (String(decoding: c[urlStart..<urlEnd], as: UTF16.self), i + 1)
    }

    /// `|300` or `|300x200` closing a picture's alt text, its size as Obsidian writes it: where the `|` is, and the
    /// width in points. The height is left out: a picture keeps its own proportions.
    private static func pictureSize(_ c: [UInt16], closing alt: NSRange) -> (start: Int, width: Int)? {
        var i = NSMaxRange(alt)
        // Read backwards.
        func number() -> Int? {
            var value = 0
            var scale = 1
            let end = i
            while i > alt.location, end - i < mostSizeDigits, isDigit(c[i - 1]) {
                value += Int(c[i - 1] - ascii("0")) * scale
                scale *= 10
                i -= 1
            }
            return i < end ? value : nil
        }
        guard var width = number() else { return nil }
        if i > alt.location, c[i - 1] == ascii("x") {
            i -= 1
            guard let first = number() else { return nil }
            width = first
        }
        guard i > alt.location, c[i - 1] == ascii("|"), width > 0 else { return nil }
        return (i - 1, width)
    }

    /// `<scheme:...>` with a 2–32 character scheme and no spaces; returns the index of `>`.
    private static func autolinkEnd(_ c: [UInt16], from start: Int, end: Int) -> Int? {
        var i = start + 1
        let schemeStart = i
        while i < end,
            isASCIILetter(c[i]) || isDigit(c[i]) || c[i] == ascii("+") || c[i] == ascii(".") || c[i] == ascii("-")
        {
            i += 1
        }
        guard (2...32).contains(i - schemeStart), isASCIILetter(c[schemeStart]), i < end, c[i] == ascii(":") else {
            return nil
        }
        while i < end, c[i] != ascii(">") {
            if c[i] <= ascii(" ") || c[i] == ascii("<") { return nil }
            i += 1
        }
        return i < end ? i : nil
    }

    /// A GFM-style bare URL starting with `http://`, `https://` or `www.` at a word boundary. It ends before the `]` of
    /// a bracket open around it, and before the pipe that ends its cell.
    private static func bareURLEnd(
        _ c: [UInt16], from start: Int, range: Range<Int>, isInBrackets: Bool, isTableRow: Bool
    ) -> Int? {
        if start > range.lowerBound {
            let previous = c[start - 1]
            guard
                isSpaceOrTab(previous) || [ascii("("), ascii("*"), ascii("_"), ascii("~")].contains(previous)
                    || isTableRow && previous == ascii("|")
            else { return nil }
        }
        let prefixes = ["https://", "http://", "www."].map { Array($0.utf16) }
        guard let prefix = prefixes.first(where: { hasPrefix(c, $0, at: start, end: range.upperBound) }) else {
            return nil
        }
        var end = start + prefix.count
        var openBrackets = 0  // of its own
        var isEscaped = false
        while end < range.upperBound, c[end] > ascii(" "), c[end] != ascii("<") {
            if !isEscaped {
                if isTableRow, c[end] == ascii("|") { break }
                if c[end] == ascii("[") { openBrackets += 1 }
                if c[end] == ascii("]") {
                    if isInBrackets, openBrackets == 0 { break }
                    openBrackets -= 1
                }
            }
            isEscaped = !isEscaped && c[end] == ascii("\\")
            end += 1
        }
        // Trailing punctuation and unbalanced closing parentheses are not part of the URL. The parentheses are counted
        // once: counted again for each one trimmed, a URL ending in many took quadratic time (audit PERF-1).
        var unbalanced = c[start..<end].reduce(0) { $0 + ($1 == ascii(")") ? 1 : $1 == ascii("(") ? -1 : 0) }
        while end > start + prefix.count {
            let last = c[end - 1]
            if [
                ascii("?"), ascii("!"), ascii("."), ascii(","), ascii(":"), ascii("*"), ascii("_"), ascii("~"),
                ascii("'"), ascii("\""), ascii(";"),
            ].contains(last) {
                end -= 1
            } else if last == ascii(")"), unbalanced > 0 {
                end -= 1
                unbalanced -= 1
            } else {
                break
            }
        }
        return end > start + prefix.count ? end : nil
    }

    // MARK: Reading characters

    private static func isASCIIPunctuation(_ unit: UInt16) -> Bool {
        (0x21...0x2F).contains(unit) || (0x3A...0x40).contains(unit) || (0x5B...0x60).contains(unit)
            || (0x7B...0x7E).contains(unit)
    }

    private static func runLength(_ c: [UInt16], from start: Int, end: Int) -> Int {
        var i = start
        while i < end, c[i] == c[start] { i += 1 }
        return i - start
    }

    private static func hasPrefix(_ c: [UInt16], _ prefix: [UInt16], at start: Int, end: Int) -> Bool {
        guard start + prefix.count <= end else { return false }
        for (offset, unit) in prefix.enumerated() {
            let character = c[start + offset]
            let lowered = isASCIICapital(character) ? character + (ascii("a") - ascii("A")) : character
            if lowered != unit { return false }
        }
        return true
    }

    private static func scalar(_ c: [UInt16], endingAt index: Int) -> Unicode.Scalar? {
        let last = c[index - 1]
        if UTF16.isTrailSurrogate(last), index >= 2, UTF16.isLeadSurrogate(c[index - 2]) {
            return unicodeScalar(lead: c[index - 2], trail: last)
        }
        return Unicode.Scalar(last)
    }

    private static func scalar(_ c: [UInt16], startingAt index: Int) -> Unicode.Scalar? {
        let first = c[index]
        if UTF16.isLeadSurrogate(first), index + 1 < c.count, UTF16.isTrailSurrogate(c[index + 1]) {
            return unicodeScalar(lead: first, trail: c[index + 1])
        }
        return Unicode.Scalar(first)
    }

    /// CommonMark: Unicode Zs, tab, line feed, form feed, carriage return.
    private static func isUnicodeWhitespace(_ scalar: Unicode.Scalar) -> Bool {
        [0x09, 0x0A, 0x0C, 0x0D].contains(scalar.value) || scalar.properties.generalCategory == .spaceSeparator
    }

    /// CommonMark 0.31: Unicode general categories P (punctuation) and S (symbols).
    private static func isUnicodePunctuation(_ scalar: Unicode.Scalar) -> Bool {
        switch scalar.properties.generalCategory {
        case .connectorPunctuation, .dashPunctuation, .openPunctuation, .closePunctuation, .initialPunctuation,
            .finalPunctuation, .otherPunctuation, .mathSymbol, .currencySymbol, .modifierSymbol, .otherSymbol:
            true
        default:
            false
        }
    }
}
