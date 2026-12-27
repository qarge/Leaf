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

    /// `line` with each whole link to a sealed picture replaced by its words, a picture's without the width, for a
    /// title or a file's name: the key lives in its link alone (ADR-0020).
    static func withoutWholeLinks(_ line: String) -> String {
        guard line.contains("=") else { return line }
        return line.replacing(/!?\[([^\[\]]*)\]\(<?[^()<>]*#key=[A-Za-z0-9_-]{43}>?\)( ?)/) { link in
            let words = link.output.1.replacing(/\|\d+(x\d+)?$/, with: "")
            return words.isEmpty ? "" : words + link.output.2
        }
    }

    /// `line` of an encrypted note up to the first word that may show the key of a sealed picture whose link was broken
    /// by hand (ADR-0020). However a key of 43 characters is broken in two, one part has 22 of them or more, and the
    /// other leaves over 128 bits of it unknown. A long word, a slug or an account number is no such part: it lacks
    /// capitals, small letters or digits. So does one random part of 22 characters in 40, and one whole key in 1,500.
    static func beforeAnyKey(_ line: String) -> String {
        // Counted past control and invisible characters, which hide a key from the eye, or join it again when a file's
        // name leaves them out.
        let half = /(?:[A-Za-z0-9_-][\p{C}\p{Default_Ignorable_Code_Point}]*){22,}/
        let run = line.ranges(of: half.matchingSemantics(.unicodeScalar)).first { run in
            let kinds: [ClosedRange<Unicode.Scalar>] = ["A"..."Z", "a"..."z", "0"..."9"]
            return kinds.allSatisfy { line[run].unicodeScalars.contains(where: $0.contains) }
        }
        guard let run else { return line }
        return String(line[..<(line[..<run.lowerBound].lastIndex(where: \.isWhitespace) ?? line.startIndex)])
    }

    /// Whether `path`, which a link that is not sealed leads to, is what is left of a sealed one changed by hand: a
    /// character typed into it or deleted leaves the extension or the key's mark.
    static func isDamagedLink(_ path: String) -> Bool {
        path.contains("." + fileExtension) || path.contains(keyMarker)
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
