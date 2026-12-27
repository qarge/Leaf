// SPDX-License-Identifier: PolyForm-Noncommercial-1.0.0
// Copyright (c) 2026 qarge

import CryptoKit
import Foundation

/// Why a sealed picture does not open.
enum SealedPictureError: Error, Equatable, Sendable {
    /// The file is not one of ours: its prefix or version differs.
    case notSealed
    /// The key does not open it, or it was changed.
    case cannotOpen
}

/// A picture of an encrypted note, sealed in its own file with its own key; the key travels in the note's link. The
/// file is `"LEAFPIC"` and a version byte, then an AES-GCM combined box that authenticates those 8 bytes; its plaintext
/// is the name's UTF-8 length (UInt16, big-endian, at most 255), the name, then the picture's bytes (ADR-0020).
public enum SealedPicture {
    /// The extension of a sealed picture's file.
    public static let fileExtension = "leafpic"

    private static let prefix = Data("LEAFPIC".utf8) + Data([1])
    private static let keyMarker = "#key="
    /// The bytes of a picture's key.
    private static let keyLength = 32
    /// The characters of a key in a link: base64url without padding.
    private static let linkKeyLength = 43
    /// The bytes a picture's name may have.
    private static let longestName = 255
    /// What a sealed file holds beside the name and the picture, in bytes: the prefix, the nonce and the tag, and the
    /// name's length.
    static let overhead = prefix.count + NoteCipher.boxOverhead + 2

    /// A key for one picture.
    public static func newKey() -> SymmetricKey { SymmetricKey(size: .bits256) }

    /// The sealed file for a picture's `bytes` and the name it had.
    public static func seal(_ bytes: Data, named name: String, with key: SymmetricKey) throws -> Data {
        // Both throw the system's own error, whose words the person reads: no caller tells them apart. The key is as
        // long as `newKey` and a link make it.
        guard key.bitCount == SymmetricKeySize.bits256.bitCount else { throw CryptoKitError.incorrectKeySize }
        let nameBytes = Data(name.utf8)
        guard nameBytes.count <= longestName else { throw CocoaError(.fileWriteInvalidFileName) }
        let plain = Data([0, UInt8(nameBytes.count)]) + nameBytes + bytes
        let box = try AES.GCM.seal(plain, using: key, authenticating: prefix)
        guard let combined = box.combined else {
            preconditionFailure("a default 12-byte nonce gives the combined form")
        }
        return prefix + combined
    }

    /// The picture in a sealed file, with its name.
    public static func open(_ file: Data, with key: SymmetricKey) throws -> (name: String, bytes: Data) {
        guard file.starts(with: prefix) else { throw SealedPictureError.notSealed }
        // Any failure here is the one answer: this key does not open it.
        guard key.bitCount == SymmetricKeySize.bits256.bitCount,
            let box = try? AES.GCM.SealedBox(combined: file.dropFirst(prefix.count)),  // too short
            let plain = try? AES.GCM.open(box, using: key, authenticating: prefix),  // another key, or changed
            plain.count >= 2
        else { throw SealedPictureError.cannotOpen }
        let plainBytes = [UInt8](plain)
        let length = Int(plainBytes[0]) << 8 | Int(plainBytes[1])
        guard length <= longestName, plainBytes.count >= 2 + length,
            let name = String(validating: plainBytes[2..<2 + length], as: UTF8.self)
        else { throw SealedPictureError.cannotOpen }
        return (name, Data(plainBytes[(2 + length)...]))
    }

    /// `relativePath` written as a link, then `#key=` and the key in base64url without padding (43 characters).
    public static func link(to relativePath: String, key: SymmetricKey) -> String {
        let encoded = key.withUnsafeBytes { Data($0) }.base64EncodedString()
            .replacingOccurrences(of: "+", with: "-").replacingOccurrences(of: "/", with: "_")
            .replacingOccurrences(of: "=", with: "")
        return relativePath + keyMarker + encoded
    }

    /// `line` without any sealed picture's key, for a title or a file's name: the key lives in its link alone
    /// (ADR-0020). A whole link leaves its words. A line with any other trace of one ends before the first word that may
    /// hold a part of the key, and one that begins with the rest of a key is dropped, so what a person breaks by hand
    /// loses its title rather than show the key. A space ends what is left, so a list marker before it stays one.
    static func withoutKeys(_ line: String) -> String {
        guard !beginsWithKeyEnd(line) else { return "" }
        let trace = /leafpic|(#|%23)key=|^k?e?y?=[A-Za-z0-9_-]{16}/.ignoresCase()
        guard line.utf8.contains(UInt8(ascii: "=")), line.contains(trace) else { return line }
        let unlinked = withoutWholeLinks(line)
        let words = unlinked.split(whereSeparator: \.isWhitespace)
        let isBroken = unlinked.contains(trace)
        return words.prefix { !isBroken || !$0.contains(/(#|%23)key=|[A-Za-z0-9_-]{16}/.ignoresCase()) }
            .joined(separator: " ") + " "
    }

    /// Whether `line`, which says no title, holds a link to a sealed picture that is not whole: the rest of its key may
    /// stand on any line after it.
    static func holdsBrokenLink(_ line: String) -> Bool {
        withoutWholeLinks(line).filter(\.isLetter).contains(/key|leafpic/.ignoresCase())
    }

    /// `line` with each whole link to a sealed picture replaced by its words, a picture's without the width.
    private static func withoutWholeLinks(_ line: String) -> String {
        line.replacing(/!?\[([^\[\]]*)\]\(<?[^()<>]*#key=[A-Za-z0-9_-]{43}>?\)/) { link in
            link.output.1.replacing(/\|\d+(x\d+)?$/, with: "")
        }
    }

    /// Whether `line` begins with the end of a key and of the link that held it, or is a whole key alone. Fewer than 16
    /// of its 43 characters leave 168 bits of it unknown, and may be any word before a bracket.
    private static func beginsWithKeyEnd(_ line: String) -> Bool {
        let run = line.prefix { $0.isASCII && ($0.isLetter || $0.isNumber) || $0 == "-" || $0 == "_" }
        guard run.count >= 16 else { return false }
        let rest = line[run.endIndex...]
        return [")", ">)", "]]"].contains { rest.hasPrefix($0) }
            || run.count == linkKeyLength && rest.allSatisfy(\.isWhitespace)
    }

    /// The path and key of a source; the key only from a trailing `#key=` of 43 base64url characters on a path ending
    /// in `.leafpic`. Any other source comes back whole, key nil.
    public static func parts(of source: String) -> (path: String, key: SymmetricKey?) {
        guard let marker = source.range(of: keyMarker, options: .backwards) else { return (source, nil) }
        let path = String(source[..<marker.lowerBound])
        let text = source[marker.upperBound...]
        guard path.hasSuffix("." + fileExtension), text.utf8.count == linkKeyLength,
            text.allSatisfy({ $0.isASCII && ($0.isLetter || $0.isNumber || $0 == "-" || $0 == "_") }),
            let data = Data(
                base64Encoded: text.replacingOccurrences(of: "-", with: "+").replacingOccurrences(of: "_", with: "/")
                    + "="),
            data.count == keyLength
        else { return (source, nil) }
        return (path, SymmetricKey(data: data))
    }
}
