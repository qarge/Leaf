// SPDX-License-Identifier: PolyForm-Noncommercial-1.0.0
// Copyright (c) 2026 qarge

import CryptoKit
import Foundation
import MarkdownEngine

/// Seals a note's pictures when it is encrypted and gives them back when the encryption is removed (ADR-0020). Links
/// are found as the Markdown engine reads them, so text in code blocks stays text, and only a link's source is
/// replaced.
public enum PictureSealing {
    /// A link of the note to a file, a picture or not.
    private struct FileLink {
        /// Where the source stands, in UTF-16 offsets of the body.
        var range: NSRange
        /// The address, as written.
        var source: String
        /// `![…](…)` rather than `[…](…)`.
        var isPicture: Bool
    }

    /// Leaf's own plain frontmatter key on a version 3 note whose text still links files in `attachments` plain: it
    /// lists their names, which the sweep cannot read in the block, so those files stay.
    static let plainLinksKey = "plain-links"
    /// What a digest in that list begins with.
    static let digestMark = "sha256-"

    // MARK: The list of plain links

    /// The names of the files in `attachments` that `text` links by anything but a sealed link: a picture or any other
    /// link, as the Markdown engine reads them, the file there or not. Each is percent-encoded as Leaf writes links,
    /// parentheses included (audit ED-14), so it is one word that `Attachments.names` finds; sorted, each once.
    ///
    /// A name that may show a picture's key is listed as it is only when a file has that very name, and by its digest
    /// otherwise: the list is plain, and a sealed link damaged by hand is no sealed link any more. The digest still
    /// keeps a plain file with that name, which may come later from iCloud or another Mac.
    static func plainLinkNames(in text: String, notesFolder: URL) -> [String] {
        let document = MarkdownDocument(text)
        var names: Set<String> = []
        for span in (0..<document.lineCount).flatMap({ document.spans(inLineAt: $0) }) {
            switch span.kind {
            case .image(let source, _), .link(let source):
                guard !isSealedSource(source), let url = namedInAttachments(source, notesFolder) else { continue }
                // The whole path in the folder: a `/` typed into a key leaves only its end in the name.
                let path = url.path.replacing(Attachments.folder(in: notesFolder).path, with: "")
                let mayShowKey = SealedPicture.isDamagedLink(path) || SealedPicture.beforeAnyKey(path) != path
                let name = url.lastPathComponent
                names.insert(mayShowKey && !isThere(url) ? digest(of: name) : listed(name))
            default: continue
            }
        }
        return names.sorted()
    }

    /// What stands for `name` in the list where the name may show a picture's key: `sha256-` and the digest of the
    /// name, its letter case and Unicode form left out, as names are compared. It tells nothing of a key: half of one
    /// has more values than anyone can try, and less of it leaves the rest unknown.
    static func digest(of name: String) -> String {
        digestMark + SHA256.hash(data: Data(name.precomposedStringWithCanonicalMapping.lowercased().utf8)).hex
    }

    /// Whether `url` is there, or iCloud has it to bring down.
    private static func isThere(_ url: URL) -> Bool {
        let evicted = url.deletingLastPathComponent().appending(path: ".\(url.lastPathComponent).icloud")
        return [url, evicted].contains { FileManager.default.fileExists(atPath: $0.path) }
    }

    /// The plain files in `attachments` that `text` names where it points into the folder, `attachments/…`, or embeds
    /// a file by its name, `[[…`: how HTML, a reference link, a file address or a person's own frontmatter, and
    /// Obsidian's `![[a.png]]`, link a picture the Markdown engine does not read as a link. Encoded as
    /// `plainLinkNames` lists them. Only those places are compared with the folder's names: searching the text for
    /// every file took seconds for a long note and a thousand pictures. Only files there are named, a
    /// picture iCloud has evicted (`.name.icloud`) included: what follows `attachments/` or `[[` may be any words, or
    /// another note's title, which an encrypted note's plain list must not show. Throws when the
    /// folder is there, the text points into it, and it cannot be listed.
    static func namesPointedAt(in text: String, notesFolder: URL) throws -> [String] {
        // Its punctuation may be escaped, as `Attachments.names` reads it.
        let lower = (text.contains("\\") ? text + "\n" + LinkScheme.unescaped(text) : text).lowercased()
        let places = [Attachments.folderName + "/", "[["].flatMap { lower.ranges(of: $0).map(\.upperBound) }
        guard !places.isEmpty else { return [] }  // the folder is not listed on every save for nothing
        var names: [String]
        do {
            // By path, not as `URL.items`: a URL respells accented letters, and the list keeps the disk's own bytes.
            names = try FileManager.default.contentsOfDirectory(atPath: Attachments.folder(in: notesFolder).path)
        } catch CocoaError.fileReadNoSuchFile {
            return []  // no pictures yet
        }
        let evicted = ".icloud"
        names = names.map {
            $0.hasPrefix(".") && $0.hasSuffix(evicted) ? String($0.dropFirst().dropLast(evicted.count)) : $0
        }
        names.removeAll { $0.hasPrefix(".") || $0.hasSuffix("." + SealedPicture.fileExtension) }
        guard !names.isEmpty else { return [] }
        var files: [String: String] = [:]  // by each spelling, lowercased
        for file in names { for spelling in Attachments.spellings(of: file) { files[spelling.lowercased()] = file } }
        let lengths = Set(files.keys.map(\.count)).sorted()
        var found: Set<String> = []
        for place in places {
            var end = place
            var walked = 0
            for length in lengths {
                guard let next = lower.index(end, offsetBy: length - walked, limitedBy: lower.endIndex) else { break }
                (end, walked) = (next, length)
                if let file = files[String(lower[place..<end])] { found.insert(listed(file)) }
            }
        }
        return found.sorted()
    }

    /// A file's name as the list writes it: percent-encoded as Leaf writes links, parentheses included, so it is one
    /// word that `Attachments.names` finds.
    private static func listed(_ name: String) -> String {
        name.addingPercentEncoding(withAllowedCharacters: Attachments.linkCharacters) ?? name
    }

    // MARK: Sealing and unsealing

    /// The plain files in the notes folder's `attachments` that `body`'s picture links name.
    static func plainLinks(in body: String, notesFolder: URL) -> [URL] {
        var seen: Set<String> = []
        return links(in: body).compactMap { link in
            guard link.isPicture, !isSealedSource(link.source),
                let url = fileInAttachments(link.source, notesFolder), !isSealedFile(url),
                seen.insert(url.standardizedFileURL.resolvingSymlinksInPath().path).inserted
            else { return nil }
            return url
        }
    }

    /// Seals every picture in `attachments` that `body` links, up to `Attachments.largestPicture`.
    public static func sealLinks(in body: String, notesFolder: URL) throws -> SealedLinks {
        try sealLinks(in: body, notesFolder: notesFolder, largest: Attachments.largestPicture)
    }

    /// One sealed copy (new key, fsynced) of each such file. Each copy is read back and opened, and it must match the
    /// original's bytes before any link to it is rewritten. Originals are never touched. When a copy fails, the
    /// copies this call wrote are removed and the error is thrown: the body is not rewritten.
    static func sealLinks(in body: String, notesFolder: URL, largest: Int) throws -> SealedLinks {
        var result = SealedLinks(body: body, originals: [], leftPlain: 0, otherFiles: 0)
        var copies: [String: String?] = [:]  // the sealed link to each original's copy, nil when it stays plain
        var written: [URL] = []
        var edits: [(range: NSRange, source: String)] = []
        var stillNamedPlain: Set<String> = []  // files a link left plain names: never an original
        do {
            for link in links(in: body) {
                if isSealedSource(link.source) { continue }
                let url = fileInAttachments(link.source, notesFolder)
                let named = namedInAttachments(link.source, notesFolder)
                guard link.isPicture else {
                    if let named { stillNamedPlain.insert(resolved(named)) }
                    if let url, !isSealedFile(url) { result.otherFiles += 1 }
                    continue
                }
                guard let url, !isSealedFile(url) else {
                    if let named { stillNamedPlain.insert(resolved(named)) }
                    result.leftPlain += 1
                    continue
                }
                let id = resolved(url)
                if copies[id] == nil {
                    // One whose copy would be over the cap is left plain.
                    let overhead = SealedPicture.overhead + url.lastPathComponent.utf8.count
                    let fits = size(of: url).map { $0 + overhead <= largest } ?? false
                    let bytes = fits ? try Data(contentsOf: url) : Data()
                    if bytes.isEmpty {  // too large, or still being written: stays plain
                        copies[id] = .some(nil)
                    } else {
                        let key = SealedPicture.newKey()
                        let sealed = try SealedPicture.seal(bytes, named: url.lastPathComponent, with: key)
                        let reserved = try Attachments.reserveSealed(in: notesFolder)
                        written.append(reserved.url)
                        try Attachments.write(sealed, to: reserved.url)
                        let opened = try SealedPicture.open(Data(contentsOf: reserved.url), with: key)
                        guard opened.bytes == bytes else { throw CocoaError(.fileReadCorruptFile) }
                        copies[id] = SealedPicture.link(to: reserved.relativePath, key: key)
                        result.originals.append(url)
                    }
                }
                guard let sealedLink = copies[id] ?? nil else {
                    stillNamedPlain.insert(id)
                    result.leftPlain += 1
                    continue
                }
                edits.append((link.range, Attachments.linkPath(sealedLink)))
            }
        } catch {
            for url in written { try? FileManager.default.removeItem(at: url) }
            throw error
        }
        result.originals.removeAll { stillNamedPlain.contains(resolved($0)) }
        result.copies = written
        result.body = replacing(edits, in: body)
        return result
    }

    /// Writes back plain every sealed picture `body` links, up to `Attachments.largestPicture`.
    public static func unsealLinks(in body: String, notesFolder: URL) throws -> (
        body: String, sealedCopies: [URL], written: [URL]
    ) {
        try unsealLinks(in: body, notesFolder: notesFolder, largest: Attachments.largestPicture)
    }

    /// Each sealed picture `body` links is written back plain under its own name, or the next free one (`reserve`
    /// numbers a taken name). Links are rewritten with `Attachments.linkPath`. Returns the sealed files read and the
    /// plain files written, which `NoteStore.removeWrittenBack` takes away again when the note's write fails. Nothing
    /// in a sealed file is trusted, since anyone can put one with its key into a note: the stored name is cleaned by
    /// `reserve` and its extension must be letters and digits; a file that does not open, or whose name is refused,
    /// keeps its link as written.
    static func unsealLinks(in body: String, notesFolder: URL, largest: Int) throws -> (
        body: String, sealedCopies: [URL], written: [URL]
    ) {
        var results: [String: String?] = [:]  // the plain file written for each sealed one, nil when none is
        var written: [URL] = []
        var sealedCopies: [URL] = []
        var edits: [(range: NSRange, source: String)] = []
        do {
            for link in links(in: body) {
                guard SealedPicture.parts(of: link.source).key != nil,
                    let url = fileInAttachments(link.source, notesFolder), isSealedFile(url),
                    let key = SealedPicture.parts(of: link.source).key
                else { continue }
                let id = resolved(url)
                if results[id] == nil {
                    results[id] = .some(nil)
                    // One that cannot be read or opened keeps its sealed link.
                    if let length = size(of: url), length <= largest, let file = try? Data(contentsOf: url),
                        let opened = try? SealedPicture.open(file, with: key),  // as above
                        let dot = opened.name.lastIndex(of: "."), dot != opened.name.startIndex
                    {
                        let base = String(opened.name[..<dot])
                        let fileExtension = String(opened.name[opened.name.index(after: dot)...])
                        // A name Leaf makes no file with keeps the sealed link; any other failure to make the file
                        // stops the unsealing, as a write that fails does.
                        var reserved: (url: URL, relativePath: String)?
                        do {
                            reserved =
                                fileExtension.isEmpty
                                ? nil
                                : try Attachments.reserve(
                                    preferredName: base, untitledPrefix: url.deletingPathExtension().lastPathComponent,
                                    fileExtension: fileExtension, in: notesFolder)
                        } catch CocoaError.fileWriteInvalidFileName {
                            reserved = nil
                        }
                        if let reserved {
                            written.append(reserved.url)
                            try Attachments.write(opened.bytes, to: reserved.url)
                            results[id] = reserved.relativePath
                            sealedCopies.append(url)
                        }
                    }
                }
                guard let plain = results[id] ?? nil else { continue }
                edits.append((link.range, Attachments.linkPath(plain)))
            }
        } catch {
            for url in written { try? FileManager.default.removeItem(at: url) }
            throw error
        }
        return (replacing(edits, in: body), sealedCopies, written)
    }

    /// `body` with the source of each picture link replaced by what `newSource` gives for it, as written; one it gives
    /// nil for stays.
    static func replacingPictureSources(in body: String, _ newSource: (String) -> String?) -> String {
        let edits = links(in: body).compactMap { link in
            link.isPicture ? newSource(link.source).map { (link.range, $0) } : nil
        }
        return replacing(edits, in: body)
    }

    /// The files and notes `body` embeds as Obsidian does, `![[name]]`, outside code.
    static func embeddedNames(in body: String) -> [String] {
        let document = MarkdownDocument(body)
        return (0..<document.lineCount).flatMap { index -> [String] in
            let line = document.line(at: index)
            switch line.info.block {
            case .code, .fence: return []
            default: break
            }
            let code = document.spans(inLineAt: index).filter { $0.kind == .code }.map(\.range)
            let text = (body as NSString).substring(with: line.range)
            return text.matches(of: /!\[\[([^\]|]+)/).compactMap { embed in
                let start = NSRange(embed.range, in: text).location
                return code.contains { NSLocationInRange(start, $0) } ? nil : String(embed.1)
            }
        }
    }

    private static func replacing(_ edits: [(range: NSRange, source: String)], in body: String) -> String {
        let text = NSMutableString(string: body)
        for edit in edits.sorted(by: { $0.range.location > $1.range.location }) {
            text.replaceCharacters(in: edit.range, with: edit.source)
        }
        return text as String
    }

    // MARK: Links and the files they name

    private static func links(in body: String) -> [FileLink] {
        let document = MarkdownDocument(body)
        let text = body as NSString
        var found: [FileLink] = []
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
                // The destination follows the text as `](source`, kept as written (the parser unescapes nothing, and
                // `<…>` holds it as it is), so it is found there. An empty source names no file: nothing of it stays
                // readable, and it is counted nowhere.
                let lineEnd = line.range.location + line.range.length
                let after = line.range.location + span.range.location + span.range.length
                guard after < lineEnd else { continue }
                let rest = NSRange(location: after, length: lineEnd - after)
                let open = text.range(of: "](", options: .literal, range: rest)
                guard open.location != NSNotFound else { continue }
                let tail = NSRange(location: NSMaxRange(open), length: lineEnd - NSMaxRange(open))
                let at = text.range(of: source, options: .literal, range: tail)
                guard at.location != NSNotFound, !source.isEmpty else { continue }
                found.append(FileLink(range: at, source: source, isPicture: isPicture))
            }
        }
        return found
    }

    /// The file in `attachments` a source names: a regular file inside the folder, found by the editor's own rule.
    private static func fileInAttachments(_ source: String, _ notesFolder: URL) -> URL? {
        guard let url = namedInAttachments(source, notesFolder),
            // One that cannot be looked at is left plain, or sealed, as it is.
            (try? url.resourceValues(forKeys: [.isRegularFileKey]))?.isRegularFile == true
        else { return nil }
        return url
    }

    /// What a source names inside `attachments`, of any kind (a symlink included, as the editor's rule finds it): a
    /// plain link to it still needs the file it resolves to, though Leaf never seals a symlink itself.
    private static func namedInAttachments(_ source: String, _ notesFolder: URL) -> URL? {
        guard let url = Attachments.pictureURL(for: source, in: notesFolder),
            url.isInside(Attachments.folder(in: notesFolder))
        else { return nil }
        return url
    }

    /// The file `url` is, symlinks followed: two spellings of one file give one value.
    private static func resolved(_ url: URL) -> String { url.standardizedFileURL.resolvingSymlinksInPath().path }

    private static func size(of url: URL) -> Int? {
        // Nil when it cannot be read: the picture then stays as it is.
        try? url.resourceValues(forKeys: [.fileSizeKey]).fileSize
    }

    private static func isSealedSource(_ source: String) -> Bool {
        let parts = SealedPicture.parts(of: source)
        return parts.key != nil
    }

    private static func isSealedFile(_ url: URL) -> Bool {
        url.pathExtension.lowercased() == SealedPicture.fileExtension
    }
}
