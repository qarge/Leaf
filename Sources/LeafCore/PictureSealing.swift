// SPDX-License-Identifier: PolyForm-Noncommercial-1.0.0
// Copyright (c) 2026 qarge

import Foundation
import MarkdownEngine

public struct SealedLinks: Sendable, Equatable {
    public var body: String
    /// Plain files in `attachments` that every link in `body` now names sealed.
    public var originals: [URL]
    /// Picture links left as written: outside `attachments`, from the web, missing, or still being written.
    public var leftPlain: Int
    /// Links that are not pictures (`.link(destination:)`) to files in `attachments`: they stay plain files and the
    /// "stays readable" message counts them (the spec's "Other files in `attachments`").
    public var otherFiles: Int
}

/// Seals a note's pictures when it is encrypted and gives them back when the encryption is removed (whole-note
/// encryption design, 2026-12-06). Links are found as the Markdown engine reads them, so text in code blocks stays
/// text, and only a link's source is replaced.
public enum PictureSealing {
    private struct Link {
        var range: NSRange  // the source, in UTF-16 offsets of the body
        var source: String
        var isPicture: Bool
    }

    private static func links(in body: String) -> [Link] {
        let document = MarkdownDocument(body)
        let text = body as NSString
        var found: [Link] = []
        for index in 0..<document.lineCount {
            let line = document.line(at: index)
            for span in document.spans(inLineAt: index) {
                let source: String
                let isPicture: Bool
                switch span.kind {
                case .image(let value, _): (source, isPicture) = (value, true)
                case .link(let value): (source, isPicture) = (value, false)
                default: continue
                }
                // The destination follows the text as `](source`; it is found where it is written, so a source the
                // parser unescaped, or one inside `<…>`, that is not written the same way is left alone.
                let lineEnd = line.range.location + line.range.length
                let after = line.range.location + span.range.location + span.range.length
                guard after < lineEnd else { continue }
                let rest = NSRange(location: after, length: lineEnd - after)
                let open = text.range(of: "](", range: rest)
                guard open.location != NSNotFound else { continue }
                let tail = NSRange(location: NSMaxRange(open), length: lineEnd - NSMaxRange(open))
                let at = text.range(of: source, range: tail)
                guard at.location != NSNotFound, !source.isEmpty else { continue }
                found.append(Link(range: at, source: source, isPicture: isPicture))
            }
        }
        return found
    }

    /// The file in `attachments` a source names: a regular file inside the folder, found by the editor's own rule.
    private static func fileInAttachments(_ source: String, _ notesFolder: URL) -> URL? {
        guard let url = Attachments.pictureURL(for: source, in: notesFolder),
            Backups.isInside(url, Attachments.folder(in: notesFolder)),
            (try? url.resourceValues(forKeys: [.isRegularFileKey]))?.isRegularFile == true
        else { return nil }
        return url
    }

    private static func isSealedSource(_ source: String) -> Bool {
        let parts = SealedPicture.parts(of: source)
        return parts.key != nil
    }

    private static func isSealedFile(_ url: URL) -> Bool {
        url.pathExtension.lowercased() == SealedPicture.fileExtension
    }

    /// The plain files in the notes folder's `attachments` that `body`'s picture links name.
    public static func plainLinks(in body: String, notesFolder: URL) -> [URL] {
        var seen: Set<String> = []
        return links(in: body).compactMap { link in
            guard link.isPicture, !isSealedSource(link.source),
                let url = fileInAttachments(link.source, notesFolder), !isSealedFile(url),
                seen.insert(url.standardizedFileURL.resolvingSymlinksInPath().path).inserted
            else { return nil }
            return url
        }
    }

    /// One sealed copy (new key, fsynced) of each such file. Each copy is read back and opened, and it must match the
    /// original's bytes before any link to it is rewritten. Originals are never touched. When a copy fails, the
    /// copies this call wrote are removed and the error is thrown: the body is not rewritten.
    public static func sealLinks(in body: String, notesFolder: URL) throws -> SealedLinks {
        var result = SealedLinks(body: body, originals: [], leftPlain: 0, otherFiles: 0)
        var copies: [String: (relativePath: String, key: String)?] = [:]  // by the original's path
        var written: [URL] = []
        var edits: [(range: NSRange, source: String)] = []
        do {
            for link in links(in: body) {
                if isSealedSource(link.source) { continue }
                let url = fileInAttachments(link.source, notesFolder)
                guard link.isPicture else {
                    if let url, !isSealedFile(url) { result.otherFiles += 1 }
                    continue
                }
                guard let url, !isSealedFile(url) else {
                    result.leftPlain += 1
                    continue
                }
                let id = url.standardizedFileURL.resolvingSymlinksInPath().path
                if copies[id] == nil {
                    let bytes = try Data(contentsOf: url)
                    if bytes.isEmpty {
                        copies[id] = .some(nil)  // being written: stays plain
                    } else {
                        let key = SealedPicture.newKey()
                        let sealed = try SealedPicture.seal(bytes, named: url.lastPathComponent, with: key)
                        let reserved = try Attachments.reserveSealed(in: notesFolder)
                        written.append(reserved.url)
                        try Attachments.write(sealed, to: reserved.url)
                        let opened = try SealedPicture.open(Data(contentsOf: reserved.url), with: key)
                        guard opened.bytes == bytes else { throw CocoaError(.fileReadCorruptFile) }
                        copies[id] = (reserved.relativePath, SealedPicture.link(to: reserved.relativePath, key: key))
                        result.originals.append(url)
                    }
                }
                guard let copy = copies[id] ?? nil else {
                    result.leftPlain += 1
                    continue
                }
                edits.append((link.range, Attachments.linkPath(copy.key)))
            }
        } catch {
            for url in written { try? FileManager.default.removeItem(at: url) }
            throw error
        }
        result.body = replacing(edits, in: body)
        return result
    }

    /// Each sealed picture `body` links is written back plain under its own name, or the next free one (`reserve`
    /// numbers a taken name). Links are rewritten with `Attachments.linkPath`. Returns the sealed files read. Nothing in
    /// a sealed file is trusted, since anyone can put one with its key into a note: the stored name is cleaned by
    /// `reserve` and its extension must be letters and digits; a file that does not open, or whose name is refused,
    /// keeps its link as written.
    public static func unsealLinks(in body: String, notesFolder: URL) throws -> (body: String, sealedCopies: [URL]) {
        var results: [String: (relativePath: String, sealed: URL)?] = [:]
        var written: [URL] = []
        var sealedCopies: [URL] = []
        var edits: [(range: NSRange, source: String)] = []
        do {
            for link in links(in: body) {
                guard SealedPicture.parts(of: link.source).key != nil,
                    let url = fileInAttachments(link.source, notesFolder), isSealedFile(url),
                    let key = SealedPicture.parts(of: link.source).key
                else { continue }
                let id = url.standardizedFileURL.resolvingSymlinksInPath().path
                if results[id] == nil {
                    results[id] = .some(nil)
                    if let file = try? Data(contentsOf: url), let opened = try? SealedPicture.open(file, with: key),
                        let dot = opened.name.lastIndex(of: "."), dot != opened.name.startIndex
                    {
                        let base = String(opened.name[..<dot])
                        let ext = String(opened.name[opened.name.index(after: dot)...])
                        if !ext.isEmpty,
                            let reserved = try? Attachments.reserve(
                                preferredName: base, fileExtension: ext, in: notesFolder)
                        {
                            written.append(reserved.url)
                            try Attachments.write(opened.bytes, to: reserved.url)
                            results[id] = (reserved.relativePath, url)
                            sealedCopies.append(url)
                        }
                    }
                }
                guard let plain = results[id] ?? nil else { continue }
                edits.append((link.range, Attachments.linkPath(plain.relativePath)))
            }
        } catch {
            for url in written { try? FileManager.default.removeItem(at: url) }
            throw error
        }
        return (replacing(edits, in: body), sealedCopies)
    }

    private static func replacing(_ edits: [(range: NSRange, source: String)], in body: String) -> String {
        let text = NSMutableString(string: body)
        for edit in edits.sorted(by: { $0.range.location > $1.range.location }) {
            text.replaceCharacters(in: edit.range, with: edit.source)
        }
        return text as String
    }
}
