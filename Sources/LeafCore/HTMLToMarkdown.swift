// SPDX-License-Identifier: PolyForm-Noncommercial-1.0.0
// Copyright (c) 2026 qarge

import Foundation

/// The HTML Apple Notes gives for a note, as Markdown: lines (`div`, `br`), headings, bold, italic, strikethrough,
/// monospaced text, links, nested lists, tables and pictures. Anything else keeps its text and loses its tag.
/// Pictures embedded as `data:` addresses go to `picture`, which returns the path to link, or nil to drop them.
public enum HTMLToMarkdown {
    /// What stands between `<` and `>`.
    struct Tag {
        /// In lower case, without the slash.
        let name: String
        /// `</name>`.
        let isClosing: Bool
        /// The name and the attributes, as written.
        let source: Substring

        /// Reads a tag from what is between its angle brackets.
        init(_ inside: Substring) {
            isClosing = inside.first == "/"
            let body = isClosing ? inside.dropFirst() : inside
            name = String(body.prefix { $0.isLetter || $0.isNumber }).lowercased()
            source = body
        }

        /// The level of `h1` to `h6`, else nil.
        var headingLevel: Int? {
            guard name.count == 2, name.hasPrefix("h"), let level = Int(name.dropFirst()), (1...6).contains(level)
            else { return nil }
            return level
        }

        /// An attribute's value, quoted with `"` or `'`.
        func attribute(_ wanted: String) -> String? {
            guard let range = source.range(of: wanted + "=", options: .caseInsensitive) else { return nil }
            let after = source[range.upperBound...]
            guard let quote = after.first, quote == "\"" || quote == "'" else {
                return String(after.prefix { !$0.isWhitespace && $0 != ">" })
            }
            let value = after.dropFirst().prefix { $0 != quote }
            return decodeEntities(String(value))
        }
    }

    /// Puts the Markdown together, tag by tag.
    private struct Writer {
        /// The Markdown so far.
        var output = ""
        /// Anything on the current line, a list marker included.
        var hasLineStarted = false
        /// Text on the current line, beyond a list marker or a heading's hashes.
        var hasLineText = false
        /// The lists the text is inside, outermost first, with the items each has so far.
        var lists: [(isOrdered: Bool, count: Int)] = []
        /// The addresses of the links that are open; nil for an `<a>` without one.
        var links: [String?] = []
        /// The marks around text (`**`, `*`, `~~`, `` ` ``) that are open, outermost first. One is written with the
        /// first text after its tag.
        var marks: [(mark: String, isWritten: Bool)] = []
        /// Inside a table's cell, whose text stays on one line.
        var isInCell = false
        /// The cells of the current row.
        var rowCells = 0
        /// The finished rows of the current table: the delimiter row follows the first.
        var rowsInTable = 0
        /// How many of `<style>`, `<script>`, `<head>` and `<title>` the text is inside: it is not shown.
        var skipping = 0

        /// The whole Markdown, without the empty lines at its end.
        mutating func finished() -> String {
            var text = output
            while text.hasSuffix("\n\n") { text.removeLast() }
            return text.hasSuffix("\n") ? String(text.dropLast()) : text
        }

        /// Adds text to the current line, after the marks that wait for it; `isMarker` for a list's marker, a heading's
        /// hashes or a cell's edge.
        mutating func emit(_ text: String, isMarker: Bool = false) {
            hasLineStarted = true
            guard !isMarker else {
                output += text
                return
            }
            hasLineText = true
            let text = isInCell ? text.replacing("|", with: "\\|") : text
            // Spaces stay before the marks, but inside code, where they indent it.
            let words = marks.last?.mark == "`" ? text[...] : text.drop(while: \.isWhitespace)
            output += text[..<words.startIndex]
            guard !text.allSatisfy(\.isWhitespace) else {
                output += words
                return
            }
            for index in marks.indices where !marks[index].isWritten {
                output += marks[index].mark
                marks[index].isWritten = true
            }
            output += words
        }

        /// Opens or closes a mark around text; one closed before any text leaves nothing.
        mutating func toggle(_ mark: String, isClosing: Bool) {
            if !isClosing {
                marks.append((mark, false))
            } else if let index = marks.lastIndex(where: { $0.mark == mark }), marks.remove(at: index).isWritten {
                writeClosing(mark)
            }
        }

        /// Closes the marks at the end of a line or a cell; they go on with the next text.
        private mutating func endMarks() {
            for index in marks.indices.reversed() where marks[index].isWritten {
                writeClosing(marks[index].mark)
                marks[index].isWritten = false
            }
        }

        /// Writes a closing mark right after the text, the spaces at its end after the mark (code keeps its own).
        private mutating func writeClosing(_ mark: String) {
            let last = mark == "`" ? nil : output.lastIndex { !$0.isWhitespace }
            output.insert(contentsOf: mark, at: last.map(output.index(after:)) ?? output.endIndex)
        }

        /// An opening block tag starts a line, but not right after a list marker.
        mutating func startBlock() {
            if hasLineText { newline() }
        }

        /// Ends the current line, if it has one; `isForced` for a `<br>`, which may leave an empty one.
        mutating func newline(isForced: Bool = false) {
            guard !isInCell else { return }  // a cell stays on its row
            guard isForced || hasLineStarted else { return }
            endMarks()
            output += "\n"
            hasLineStarted = false
            hasLineText = false
        }

        /// Adds the text between two tags, its line breaks as spaces.
        mutating func text(_ raw: String) {
            guard skipping == 0 else { return }
            let flat = raw.replacingOccurrences(of: "\r\n", with: " ").replacingOccurrences(of: "\n", with: " ")
            if !hasLineStarted, flat.allSatisfy(\.isWhitespace) { return }  // layout between tags
            emit(flat)
        }

        /// Adds what a tag stands for.
        mutating func tag(_ tag: Tag, picture: (Data, String) -> String?, onUnreadablePicture: () -> Void) {
            if ["style", "script", "head", "title"].contains(tag.name) {
                skipping = max(0, skipping + (tag.isClosing ? -1 : 1))
                return
            }
            guard skipping == 0 else { return }
            if let level = tag.headingLevel {
                newline()
                if !tag.isClosing { emit(String(repeating: "#", count: level) + " ", isMarker: true) }
                return
            }
            switch (tag.name, tag.isClosing) {
            case ("br", _): if isInCell { emit(" ") } else { newline(isForced: true) }
            case ("div", false), ("p", false), ("blockquote", false), ("pre", false): startBlock()
            case ("div", true), ("p", true), ("blockquote", true), ("pre", true): newline()
            case ("ul", false), ("ol", false):
                startBlock()
                lists.append((tag.name == "ol", 0))
            case ("ul", true), ("ol", true):
                newline()
                _ = lists.popLast()
            case ("li", false):
                newline()
                let depth = max(lists.count, 1)
                var marker = "- "
                if var list = lists.last, list.isOrdered {
                    list.count += 1
                    lists[lists.count - 1] = list
                    marker = "\(list.count). "
                }
                emit(String(repeating: "\t", count: depth - 1) + marker, isMarker: true)
            case ("li", true): newline()
            case ("b", _), ("strong", _): toggle("**", isClosing: tag.isClosing)
            case ("i", _), ("em", _): toggle("*", isClosing: tag.isClosing)
            case ("strike", _), ("s", _), ("del", _): toggle("~~", isClosing: tag.isClosing)
            case ("tt", _), ("code", _): toggle("`", isClosing: tag.isClosing)
            case ("a", false):
                let href = tag.attribute("href")
                links.append(href)
                if href != nil { emit("[") }
            case ("a", true):
                if let href = links.popLast() ?? nil { emit("](\(href))") }
            case ("img", false):
                guard let source = tag.attribute("src"), let (data, fileExtension) = HTMLToMarkdown.dataURL(source)
                else { return onUnreadablePicture() }
                if let path = picture(data, fileExtension) { emit("![](\(path))") }
            case ("table", false):
                newline()
                rowsInTable = 0
            case ("tr", false):
                newline()
                rowCells = 0
            case ("td", false), ("th", false):
                emit(rowCells == 0 ? "| " : " ", isMarker: true)
                isInCell = true
                rowCells += 1
            case ("td", true), ("th", true):
                endMarks()
                isInCell = false
                emit(" |", isMarker: true)
            case ("tr", true):
                newline()
                rowsInTable += 1
                if rowsInTable == 1, rowCells > 0 {
                    emit("|" + String(repeating: " --- |", count: rowCells))
                    newline()
                }
            case ("table", true): newline(isForced: true)
            default: break
            }
        }
    }

    /// How many characters a `;` is looked for in, from the `&` on: the longest entity read, `&#x10FFFF;`, has 10.
    private static let longestEntity = 12

    /// Picture formats a `data:` address may hold, with their file extensions. The type becomes a file's name, so
    /// nothing else is taken: never a path, nor a file the Finder would run (`.terminal`, `.fileloc`).
    private static let pictureExtensions = [
        "png": "png", "jpeg": "jpg", "jpg": "jpg", "gif": "gif", "heic": "heic", "heif": "heif", "tiff": "tiff",
        "webp": "webp", "bmp": "bmp",
    ]

    // MARK: Converting

    /// The Markdown of `html`. `picture` saves a picture's bytes and answers with the path to link; one whose bytes
    /// cannot be had, or in a format Leaf does not take, is left out and `onUnreadablePicture` told.
    public static func convert(
        _ html: String, picture: (Data, _ fileExtension: String) -> String? = { _, _ in nil },
        onUnreadablePicture: () -> Void = {}
    ) -> String {
        var writer = Writer()
        var rest = Substring(html)
        while !rest.isEmpty {
            if rest.first == "<", let close = rest.firstIndex(of: ">") {
                writer.tag(
                    Tag(rest[rest.index(after: rest.startIndex)..<close]), picture: picture,
                    onUnreadablePicture: onUnreadablePicture)
                rest = rest[rest.index(after: close)...]
            } else {
                let end = rest.dropFirst().firstIndex(of: "<") ?? rest.endIndex
                writer.text(decodeEntities(String(rest[..<end])))
                rest = rest[end...]
            }
        }
        return writer.finished()
    }

    /// `&amp;`, `&lt;`, `&gt;`, `&quot;`, `&apos;`, `&nbsp;` and numeric references.
    static func decodeEntities(_ text: String) -> String {
        guard text.utf8.contains(UInt8(ascii: "&")) else { return text }
        var result = ""
        var rest = text.unicodeScalars[...]
        while let ampersand = rest.firstIndex(of: "&") {
            result += String(rest[..<ampersand])
            let tail = rest[ampersand...]
            guard let semicolon = tail.prefix(longestEntity).firstIndex(of: ";") else {
                result += "&"
                rest = rest[rest.index(after: ampersand)...]
                continue
            }
            let name = String(tail[..<semicolon].dropFirst())
            let named = ["amp": "&", "lt": "<", "gt": ">", "quot": "\"", "apos": "'", "nbsp": " "]
            var decoded = named[name]
            if decoded == nil, name.hasPrefix("#") {
                let digits = name.dropFirst()
                let value =
                    digits.lowercased().hasPrefix("x") ? UInt32(digits.dropFirst(), radix: 16) : UInt32(digits)
                decoded = value.flatMap(Unicode.Scalar.init).map { $0 == "\u{A0}" ? " " : String($0) }
            }
            if let decoded {
                result += decoded
                rest = rest[rest.index(after: semicolon)...]
            } else {
                result += "&"
                rest = rest[rest.index(after: ampersand)...]
            }
        }
        return result + String(rest)
    }

    // MARK: Pictures

    /// The bytes and a file extension of a base64 `data:image/…` address.
    private static func dataURL(_ source: String) -> (Data, String)? {
        let type = source.dropFirst("data:image/".count).prefix { $0 != ";" && $0 != "+" }.lowercased()
        guard source.hasPrefix("data:image/"), let fileExtension = pictureExtensions[type],
            let comma = source.firstIndex(of: ","), source[..<comma].hasSuffix(";base64"),
            let data = Data(
                base64Encoded: String(source[source.index(after: comma)...]), options: .ignoreUnknownCharacters)
        else { return nil }
        return (data, fileExtension)
    }
}
