// SPDX-License-Identifier: PolyForm-Noncommercial-1.0.0
// Copyright (c) 2026 qarge

import CryptoKit
import Foundation
import MarkdownEngine

/// Files that belong to a note — pictures so far — kept in an `attachments` folder inside the notes folder, so they
/// sync with the notes and stay readable by any Markdown app.
public enum Attachments {
    /// The folder's name inside the notes folder.
    public static let folderName = "attachments"

    /// Larger files are not pictures anyone pastes into a note; reading one would only stall and eat memory. The editor
    /// shows none, and sealing leaves none as it is (ADR-0020).
    public static let largestPicture = 200 * 1024 * 1024
    /// How many characters of a picture's name are kept.
    private static let nameLength = 80
    /// How many letters and digits the random name of a sealed picture has.
    private static let sealedNameLength = 10

    /// The folder of pictures of `notesFolder`, whether it exists or not.
    public static func folder(in notesFolder: URL) -> URL {
        notesFolder.appending(path: folderName, directoryHint: .isDirectory)
    }

    /// Picks a free name in the attachments folder and claims it with an empty file at once, so the note can link
    /// to it before the picture is written in the background (audit CP-10): a second paste is never handed the same
    /// name (`NoteNaming.claim`). A picture without a name is named `"<untitledPrefix> YYYY-MM-DD HH.mm"`. The path is
    /// relative to the notes folder, so moving it keeps the link.
    public static func reserve(
        preferredName: String, untitledPrefix: String, fileExtension: String, in notesFolder: URL, now: Date = Date()
    ) throws -> (url: URL, relativePath: String) {
        // The extension is part of the name and can come from outside (the type of an imported `data:` picture):
        // letters and digits only, or a separator or a dot could climb out of the folder.
        guard fileExtension.allSatisfy({ $0.isASCII && ($0.isLetter || $0.isNumber) }) else {
            throw CocoaError(.fileWriteInvalidFileName)
        }
        let folder = folder(in: notesFolder)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        let base = name(from: preferredName, untitledPrefix: untitledPrefix, now: now)
        let claimed = try NoteNaming.claim("\(base).\(fileExtension)", in: folder)
        return (claimed.url, "\(folderName)/\(claimed.name)")
    }

    /// The file a picture's source names: a `file:` URL with a full path, an absolute path or a path in `folder`. The
    /// editor, the exports and the sealing of a note's pictures find pictures by this one rule, and read the scheme as
    /// every link (`LinkScheme.of`), its escapes (`cat\(1\).png`) taken off first. A sealed picture's `#key=`
    /// fragment is not part of the file's name (ADR-0020).
    public static func pictureURL(for source: String, in folder: URL?) -> URL? {
        let source = LinkScheme.unescaped(SealedPicture.parts(of: source).path)
        switch LinkScheme.of(source) {
        case "file":
            guard let path = URL(string: source)?.path(percentEncoded: false), path.hasPrefix("/") else { return nil }
            return URL(filePath: path)
        case .some: return nil  // pictures from the web, or behind any other scheme, are not fetched
        case nil:
            let path = source.removingPercentEncoding ?? source
            return path.hasPrefix("/") ? URL(filePath: path) : folder?.appending(path: path)
        }
    }

    /// Writes a picture into the file `reserve` claimed: fsynced, like notes, so a note never points at a
    /// half-written picture.
    public static func write(_ data: Data, to reserved: URL) throws {
        try NoteStore.safeWrite(data, to: reserved)
    }

    /// A name safe on every disk: no separators, no leading dot, trimmed, and never empty.
    static func name(from preferred: String, untitledPrefix: String, now: Date) -> String {
        var name = preferred.replacingOccurrences(of: "/", with: "-").replacingOccurrences(of: ":", with: "-")
        name = name.trimmingCharacters(in: .whitespacesAndNewlines)
        while name.hasPrefix(".") { name.removeFirst() }
        if name.isEmpty { name = "\(untitledPrefix) \(DateStamp.minute(now))" }
        // In bytes too (an emoji can take 18), with 16 left for " 2" and the extension.
        return NoteNaming.truncated(String(name.prefix(nameLength)), toBytes: NoteNaming.longestName - 16)
    }
}

// MARK: Which notes link to a picture

extension Attachments {
    /// A file as the file system knows it: its number, new when the file is replaced, and the time its attributes last
    /// changed, which any write, move or change of its dates moves on and no program can set back.
    struct FileStamp: Equatable {
        /// The file's number on its disk; nil when it cannot be read.
        let number: UInt64?
        /// When its attributes last changed; nil when it cannot be read.
        let changed: Date?
    }

    /// The characters a link's path keeps as they are when Leaf writes it: a path's, less the parentheses, which ended
    /// a Markdown link early (audit ED-14).
    static let linkCharacters = CharacterSet.urlPathAllowed.subtracting(CharacterSet(charactersIn: "()"))

    /// A larger file is not read when looking for links: a note that large keeps every picture, any other is no note.
    static let largestLinkingFile = 16 * 1024 * 1024

    /// Whether `text` holds the file name `name`, however a link writes it (`readings`), in any letter case.
    static func names(_ name: String, in text: String) -> Bool { names(name, inAnyOf: foldedReadings(of: text)) }

    /// `names(_:in:)` for a text whose readings are folded already, to ask it for many names. Bytes are searched:
    /// `String`'s own search without letter case took seconds for ten pictures and a thousand notes.
    private static func names(_ name: String, inAnyOf readings: [[UInt8]]) -> Bool {
        let name = folded(name)
        return readings.contains { offset(of: name, in: $0[...]) != nil }
    }

    /// What follows each `part` in `text`.
    static func tails(after part: [UInt8], in text: [UInt8]) -> [ArraySlice<UInt8>] {
        var tails: [ArraySlice<UInt8>] = []
        var rest = text[...]
        while let next = offset(of: part, in: rest) {
            rest = rest.dropFirst(next + part.count)
            tails.append(rest)
        }
        return tails
    }

    /// Where `part` first stands in `text`, counted from its start.
    private static func offset(of part: [UInt8], in text: ArraySlice<UInt8>) -> Int? {
        text.withUnsafeBytes { text in
            guard let start = text.baseAddress, let found = memmem(start, text.count, part, part.count) else {
                return nil
            }
            return UnsafeRawPointer(found) - start
        }
    }

    /// `readings(of:)`, each `folded`.
    static func foldedReadings(of text: String) -> [[UInt8]] { readings(of: text).map(folded) }

    /// `text` without its letter case (`ẞ`, `ß` and `SS` are `ss`), with its accents apart from their letters and
    /// several on one letter in one order: a file's name and the text naming it may differ in all of these. Letter by
    /// letter: Foundation moves the rest of a text for every `ß` or `é` it takes apart, and a file of 8 MB took 26
    /// seconds.
    static func folded(_ text: String) -> [UInt8] {
        var known: [Unicode.Scalar: [(bytes: [UInt8], order: UInt8)]] = [:]  // an accent's order, 0 for a letter
        var folded: [UInt8] = []
        folded.reserveCapacity(text.utf8.count)
        var accents: [(bytes: [UInt8], order: UInt8)] = []  // of the last letter
        func endLetter() {
            guard !accents.isEmpty else { return }
            for accent in accents.sorted(by: { $0.order < $1.order }) { folded += accent.bytes }
            accents.removeAll()
        }
        for scalar in text.unicodeScalars {
            if scalar.isASCII {
                endLetter()
                let byte = UInt8(scalar.value)
                folded.append((UInt8(ascii: "A")...UInt8(ascii: "Z")).contains(byte) ? byte + 32 : byte)
                continue
            }
            let parts = known[scalar] ?? foldedParts(of: scalar)
            known[scalar] = parts
            for part in parts {
                if part.order == 0 {
                    endLetter()
                    folded += part.bytes
                } else {
                    accents.append(part)
                }
            }
        }
        endLetter()
        return folded
    }

    /// The letters and accents of one character without its letter case. `ı` stays apart from `i`, as on the disk.
    private static func foldedParts(of scalar: Unicode.Scalar) -> [(bytes: [UInt8], order: UInt8)] {
        let letter = String(scalar)
        let folded = letter == "ı" ? letter : letter.lowercased().uppercased().lowercased()
        return folded.decomposedStringWithCanonicalMapping.unicodeScalars.map {
            (Array(String($0).utf8), $0.properties.canonicalCombiningClass.rawValue)
        }
    }

    /// The ways to read the links in `text`: as it is; its punctuation unescaped, as some editors write it
    /// (`my\_cat.png`); what is percent-encoded decoded, as Leaf and other programs write a link's path, whichever
    /// characters they keep; and as HTML writes it (`Q&amp;A.png`). Each is decoded once: `a%2520b.png` leads to
    /// `a%20b.png`, never to `a b.png`.
    static func readings(of text: String) -> [String] {
        let unescaped = LinkScheme.unescaped(text)
        let html = HTMLToMarkdown.decodeEntities(unescaped)
        var readings = [text]
        // Bytes: comparing letters takes quadratic time on one with thousands of accents.
        if !unescaped.utf8.elementsEqual(text.utf8) { readings.append(unescaped) }
        if unescaped.utf8.contains(UInt8(ascii: "%")) { readings.append(percentDecoded(unescaped)) }
        if !html.utf8.elementsEqual(unescaped.utf8) { readings.append(percentDecoded(html)) }
        return readings
    }

    /// `text` with every `%` and two hexadecimal digits decoded, and any other `%` kept, where
    /// `removingPercentEncoding` gives up on the whole text.
    private static func percentDecoded(_ text: String) -> String {
        func digit(_ byte: UInt8) -> UInt8? { Character(UnicodeScalar(byte)).hexDigitValue.map(UInt8.init) }
        let bytes = Array(text.utf8)
        var decoded: [UInt8] = []
        decoded.reserveCapacity(bytes.count)
        var index = 0
        while index < bytes.count {
            if bytes[index] == UInt8(ascii: "%"), index + 2 < bytes.count,
                let high = digit(bytes[index + 1]), let low = digit(bytes[index + 2])
            {
                decoded.append(high << 4 | low)
                index += 3
            } else {
                decoded.append(bytes[index])
                index += 1
            }
        }
        return String(decoding: decoded, as: UTF8.self)
    }

    /// The files of the attachments folder that any of `texts` links: by a Markdown link or picture, a path into the
    /// folder or an embed (`PictureSealing.plainLinkNames`, `namesPointedAt`), and, for a sealed note, by its plain
    /// `plain-links` list. A name inside another, `data.png` for `a.png`, is no link: it sent a picture no note links
    /// to the Trash with a note. Only the folder's own files are taken, matched by name: the list is
    /// text anyone can edit.
    static func files(linkedFrom texts: [String], notesFolder: URL) -> [URL] {
        let joined = texts.joined(separator: "\n")
        let pointed = try? PictureSealing.namesPointedAt(in: joined, notesFolder: notesFolder)  // none to take
        let names =
            (pointed ?? [])
            + texts.flatMap { text in
                PictureSealing.plainLinkNames(in: text, notesFolder: notesFolder)
                    + (NoteText(parsing: text)[PictureSealing.plainLinksKey]?.split(separator: " ").map(String.init)
                        ?? [])
            }
        let linked = Set(names.map { ($0.removingPercentEncoding ?? $0).lowercased() })
        let folder = folder(in: notesFolder)
        guard !mayBeShared(in: notesFolder) else { return [] }
        let files = (try? folder.items(prefetching: [.isRegularFileKey])) ?? []  // not listed: none to take
        return files.filter { file in
            // One that cannot be looked at is not taken.
            (try? file.resourceValues(forKeys: [.isRegularFileKey]))?.isRegularFile == true
                && linked.contains(file.lastPathComponent.lowercased())
        }
    }

    /// Whether the folder of pictures is itself a link, or cannot be looked at: notes kept elsewhere may use it too,
    /// and no check for links reads them, so no picture a note may show is removed from it.
    static func mayBeShared(in notesFolder: URL) -> Bool {
        do {
            return try folder(in: notesFolder).resourceValues(forKeys: [.isSymbolicLinkKey]).isSymbolicLink != false
        } catch CocoaError.fileReadNoSuchFile {
            // On a disk not there now, it may be: that leaves no notes folder, or an empty mount point, a folder on the
            // startup disk under `/Volumes`.
            let volumes = URL(filePath: "/Volumes")
            return !FileManager.default.fileExists(atPath: notesFolder.path)
                || (notesFolder.isInside(volumes) && diskNumber(of: notesFolder) == diskNumber(of: volumes))
        } catch {
            return true  // unknown: it may be
        }
    }

    /// The number of the disk `folder` is on, links followed; nil when it cannot be looked at.
    private static func diskNumber(of folder: URL) -> Int? {
        // Not known: two unknown ones count as the same disk, and the picture stays.
        try? FileManager.default.attributesOfItem(atPath: folder.resolvingSymlinksInPath().path)[.systemNumber] as? Int
    }

    /// Whether `folder` certainly holds nothing `stillNamed` reads: it is there, every folder in it could be listed,
    /// and it holds no file but hidden ones and no file iCloud has not brought down. Such a folder, once the archive,
    /// is not remembered among the archives used before. `other`, a folder that may
    /// lie in it, is left out.
    public static func namesNothing(in folder: URL, besides other: URL? = nil) -> Bool {
        let folder = folder.resolvingSymlinksInPath()  // walked as the link, it is no folder
        var isFolder: ObjCBool = false
        guard FileManager.default.fileExists(atPath: folder.path, isDirectory: &isFolder), isFolder.boolValue else {
            return false
        }
        var isUnreadable = false
        guard
            let walk = FileManager.default.enumerator(
                at: folder, includingPropertiesForKeys: [.isDirectoryKey], options: [],
                errorHandler: { _, _ in
                    isUnreadable = true
                    return false
                })
        else { return false }
        for case let file as URL in walk {
            let values: URLResourceValues
            do { values = try file.resourceValues(forKeys: [.isDirectoryKey]) } catch { return false }  // may be a note
            if values.isDirectory == true, let other, file.isSameFile(as: other) {
                walk.skipDescendants()
                continue
            }
            let name = file.lastPathComponent
            if values.isDirectory != true && (name.hasSuffix(".icloud") || !name.hasPrefix(".")) { return false }
        }
        return !isUnreadable
    }

    /// Whether a note lies directly in `folder`. Throws when it cannot be listed.
    static func holdsNotes(_ folder: URL) throws -> Bool {
        try folder.items().contains { $0.pathExtension.lowercased() == "md" }
    }

    /// Which of `pictures` a file in `places` still names: every file there is read (subfolders and the trash too,
    /// not other hidden folders or `skipping`, the attachments folder), so a link in any note, or in any other file,
    /// keeps a picture. So does every entry of the recovery `journal`, whose text the next launch writes back. `nil`
    /// when that cannot be known for sure — a file, an entry or a folder could not be read, or iCloud has not
    /// downloaded a file yet — and then every picture stays. So does every picture when a file it reads was written,
    /// replaced, added or moved in while it read them: that file may now name one the walk passed by. `walking` runs as
    /// the walk starts; tests replace it.
    static func stillNamed(
        _ pictures: [URL], inFilesUnder places: [URL], journal: URL? = nil, skipping: URL,
        trustsVersion3: Bool = false, walking: () -> Void = {}
    ) -> Set<URL>? {
        // A note in the folder of pictures (`NoteStore.notebooks()`) is not read, and may name any of them.
        guard (try? holdsNotes(skipping)) == false else { return nil }
        // A place that is a link is walked where it leads, as the store lists notes: walked as the link, it is no
        // folder, and every picture would stay for good. One pointed
        // elsewhere during the walk leads to a folder it did not read (round 3).
        let given = places
        let places = places.map { $0.resolvingSymlinksInPath() }
        let before = stamps(under: places, skipping: skipping)
        walking()
        var unnamed = Set(pictures)
        let keys: [URLResourceKey] = [.isDirectoryKey, .isRegularFileKey, .fileSizeKey, .isHiddenKey]
        for place in places {
            // The walk stops at an error and its loop simply ends, so the error is noted here.
            var isUnreadable = false
            guard
                let walk = FileManager.default.enumerator(
                    at: place, includingPropertiesForKeys: keys, options: [],
                    errorHandler: { _, _ in
                        isUnreadable = true
                        return false
                    })
            else { return nil }
            for case let file as URL in walk {
                guard !unnamed.isEmpty else { break }
                let name = file.lastPathComponent
                // One that cannot be looked at leaves the answer unknown: every picture stays.
                guard let values = try? file.resourceValues(forKeys: Set(keys)) else { return nil }
                if values.isDirectory == true {
                    if isPassedBy(file, skipping: skipping) { walk.skipDescendants() }
                    continue
                }
                if name.hasSuffix(".icloud") { return nil }  // a note iCloud has not brought down: unknown
                guard values.isRegularFile == true, !name.hasPrefix(".") else { continue }
                if (values.fileSize ?? 0) > largestLinkingFile {
                    // A note too large to read may still name a picture: unknown. Any other file that large is no note.
                    if file.pathExtension.lowercased() == "md" { return nil }
                    continue
                }
                guard let data = try? Data(contentsOf: file) else { return nil }  // unknown too
                let text = String(decoding: data, as: UTF8.self)
                guard canRead(text, asking: pictures, trustsVersion3: trustsVersion3) else { return nil }
                let readings = foldedReadings(of: text)
                unnamed = unnamed.filter { !names($0.lastPathComponent, inAnyOf: readings) }
            }
            if isUnreadable { return nil }
        }
        if let journal {
            guard let texts = entryTexts(in: journal) else { return nil }
            for text in texts {
                guard canRead(text, asking: pictures, trustsVersion3: trustsVersion3) else { return nil }
                let readings = foldedReadings(of: text)
                unnamed = unnamed.filter { !names($0.lastPathComponent, inAnyOf: readings) }
            }
        }
        guard
            unnamed.isEmpty
                || (before != nil && stamps(under: places, skipping: skipping) == before
                    && given.map { $0.resolvingSymlinksInPath() } == places)
        else { return nil }
        return Set(pictures).subtracting(unnamed)
    }

    /// The stamp of every file `stillNamed` may read under `places`, by path, a large one it passes by too; nil when a
    /// folder cannot be read or iCloud has a file to bring down. Two equal answers mean no such file was written,
    /// replaced, added or moved in between.
    static func stamps(under places: [URL], skipping: URL) -> [String: FileStamp]? {
        let keys: [URLResourceKey] = [
            .isDirectoryKey, .isRegularFileKey, .fileIdentifierKey, .attributeModificationDateKey,
        ]
        var stamps: [String: FileStamp] = [:]
        for place in places {
            var isUnreadable = false
            guard
                let walk = FileManager.default.enumerator(
                    at: place, includingPropertiesForKeys: keys, options: [],
                    errorHandler: { _, _ in
                        isUnreadable = true
                        return false
                    })
            else { return nil }
            for case let file as URL in walk {
                let name = file.lastPathComponent
                // One that cannot be looked at leaves the answer unknown: every picture stays.
                guard let values = try? file.resourceValues(forKeys: Set(keys)) else { return nil }
                if values.isDirectory == true {
                    if isPassedBy(file, skipping: skipping) { walk.skipDescendants() }
                    continue
                }
                if name.hasSuffix(".icloud") { return nil }
                guard values.isRegularFile == true, !name.hasPrefix(".") else { continue }
                stamps[file.path] = FileStamp(number: values.fileIdentifier, changed: values.attributeModificationDate)
            }
            if isUnreadable { return nil }
        }
        return stamps
    }

    /// Whether the walk for links leaves out a folder: a hidden one other than the trash, or `skipping`.
    private static func isPassedBy(_ folder: URL, skipping: URL) -> Bool {
        let name = folder.lastPathComponent
        return (name.hasPrefix(".") && name != ".trash") || folder.isInside(skipping)
    }

    /// The note texts of the recovery journal's entries, a note's own and those set aside: none when there is no
    /// journal yet; nil when it cannot be listed or an entry cannot be read. As recovery reads them, an entry gone
    /// since the listing is one whose save finished, and a file that does not decode is no entry: it is never written
    /// back.
    private static func entryTexts(in journal: URL) -> [String]? {
        guard let files = try? journal.items(options: []) else { return nil }  // unknown: every picture stays
        var texts: [String] = []
        for file in files where file.pathExtension == "json" {
            let data: Data
            do {
                data = try Data(contentsOf: file)
            } catch CocoaError.fileReadNoSuchFile {
                continue
            } catch {
                return nil
            }
            // No entry: recovery never writes it back.
            guard let entry = try? JSONDecoder().decode(NoteStore.RecoveryEntry.self, from: data) else { continue }
            texts.append(entry.text)
        }
        return texts
    }

    /// Whether the links of a note's file `text` can be read. An encrypted note's cannot: it may name any picture
    /// (ADR-0018). A version 3 note links a plain file only where its plain `plain-links` lists it,
    /// so it matters only when a sealed one is asked about, and only to a caller that trusts that (ADR-0020), and only
    /// with the list as this build writes it. Its plain frontmatter is still read for names: the sealed block is base64
    /// and names nothing.
    private static func canRead(_ text: String, asking pictures: [URL], trustsVersion3: Bool) -> Bool {
        let note = NoteText(parsing: text)
        guard NoteCipher.isSealed(note.body) else { return true }
        return trustsVersion3 && listsItsPlainLinks(note)
            && !pictures.contains(where: { $0.pathExtension == SealedPicture.fileExtension })
    }

    /// Whether a sealed note's plain `plain-links` can be trusted: a version 3 note that carries the key, empty when it
    /// links no plain file. A build before the list wrote none, and an early one wrote `true`: that note may link any
    /// plain file until an unlock writes it again. So may one whose list is not whole (`PictureSealing.unlistedMark`).
    static func listsItsPlainLinks(_ note: NoteText) -> Bool {
        guard NoteCipher.version(of: note.body) == 3, let list = note[PictureSealing.plainLinksKey] else {
            return false
        }
        return !list.utf8.elementsEqual("true".utf8) && !PictureSealing.isPartial(list)
    }
}

// MARK: Pictures of encrypted notes

extension Attachments {
    /// `reserve` under a random name of ASCII letters and digits, with `SealedPicture.fileExtension`.
    public static func reserveSealed(in notesFolder: URL) throws -> (url: URL, relativePath: String) {
        let letters = Array("abcdefghijklmnopqrstuvwxyzABCDEFGHIJKLMNOPQRSTUVWXYZ0123456789")
        let name = String((0..<sealedNameLength).map { _ in letters[Int.random(in: letters.indices)] })
        return try reserve(
            preferredName: name, untitledPrefix: "", fileExtension: SealedPicture.fileExtension, in: notesFolder)
    }

    /// Writes a picture pasted into an encrypted note into the file `reserveSealed` claimed, sealed with `key` under
    /// the name a plain paste would have had, so its plain bytes never reach the disk and Remove Encryption gives it
    /// back under that name (ADR-0020). Call it off the main thread.
    public static func writeSealed(
        _ bytes: Data, preferredName: String, untitledPrefix: String, fileExtension: String, with key: SymmetricKey,
        to reserved: URL, now: Date = Date()
    ) throws {
        let name = "\(name(from: preferredName, untitledPrefix: untitledPrefix, now: now)).\(fileExtension)"
        try write(SealedPicture.seal(bytes, named: name, with: key), to: reserved)
    }

    /// A relative path as a note writes it: percent-encoded, parentheses included (audit ED-14), so a `#` in a plain
    /// name becomes `%23`. A sealed link's `#key=` fragment is kept as it is.
    public static func linkPath(_ relativePath: String) -> String {
        let parts = SealedPicture.parts(of: relativePath)
        let path = parts.key == nil ? relativePath : parts.path
        return (path.addingPercentEncoding(withAllowedCharacters: linkCharacters) ?? path)
            + relativePath.dropFirst(path.count)  // the key, after the path it ends
    }
}
