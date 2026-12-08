// SPDX-License-Identifier: PolyForm-Noncommercial-1.0.0
// Copyright (c) 2026 qarge

import CryptoKit
import Foundation

public enum SealedPictureError: Error, Equatable {
    /// The file is not one of ours: its prefix or version differs.
    case notSealed
    /// The key does not open it, or it was changed.
    case cannotOpen
}

/// A picture of an encrypted note, sealed in its own file with its own key; the key travels in the note's link
/// (whole-note encryption design, 2026-12-06). Layout (Claude's call): `"LEAFPIC"` and a version byte, then an AES-GCM
/// combined box that authenticates those 8 bytes; its plaintext is the name's UTF-8 length (UInt16, big-endian, at
/// most 255), the name, then the picture's bytes.
public enum SealedPicture {
    public static let fileExtension = "leafpic"

    private static let prefix = Data("LEAFPIC".utf8) + Data([1])
    private static let keyMarker = "#key="

    public static func newKey() -> SymmetricKey { SymmetricKey(size: .bits256) }

    public static func seal(_ bytes: Data, named name: String, with key: SymmetricKey) throws -> Data {
        guard key.bitCount == 256 else { throw CryptoKitError.incorrectKeySize }  // as `newKey` and a link make it
        let nameBytes = Data(name.utf8)
        guard nameBytes.count <= 255 else { throw CocoaError(.fileWriteInvalidFileName) }
        let plain = Data([0, UInt8(nameBytes.count)]) + nameBytes + bytes
        let box = try AES.GCM.seal(plain, using: key, authenticating: prefix)
        guard let combined = box.combined else {
            preconditionFailure("a default 12-byte nonce gives the combined form")
        }
        return prefix + combined
    }

    public static func open(_ file: Data, with key: SymmetricKey) throws -> (name: String, bytes: Data) {
        guard file.starts(with: prefix) else { throw SealedPictureError.notSealed }
        // Any failure here is the one answer: this key does not open it.
        guard key.bitCount == 256,
            let box = try? AES.GCM.SealedBox(combined: file.dropFirst(prefix.count)),  // too short
            let plain = try? AES.GCM.open(box, using: key, authenticating: prefix),  // another key, or changed
            plain.count >= 2
        else { throw SealedPictureError.cannotOpen }
        let plainBytes = [UInt8](plain)
        let length = Int(plainBytes[0]) << 8 | Int(plainBytes[1])
        guard length <= 255, plainBytes.count >= 2 + length,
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

    /// The path and key of a source; the key only from a trailing `#key=` of 43 base64url characters on a path ending
    /// in `.leafpic`. Any other source comes back whole, key nil.
    public static func parts(of source: String) -> (path: String, key: SymmetricKey?) {
        guard let marker = source.range(of: keyMarker, options: .backwards) else { return (source, nil) }
        let path = String(source[..<marker.lowerBound])
        let text = source[marker.upperBound...]
        guard path.hasSuffix("." + fileExtension), text.utf8.count == 43,
            text.allSatisfy({ $0.isASCII && ($0.isLetter || $0.isNumber || $0 == "-" || $0 == "_") }),
            let data = Data(
                base64Encoded: text.replacingOccurrences(of: "-", with: "+").replacingOccurrences(of: "_", with: "/")
                    + "="),
            data.count == 32
        else { return (source, nil) }
        return (path, SymmetricKey(data: data))
    }
}

extension Attachments {
    /// `reserve` under a random name of 10 ASCII letters and digits, with `SealedPicture.fileExtension`.
    public static func reserveSealed(in notesFolder: URL) throws -> (url: URL, relativePath: String) {
        let letters = Array("abcdefghijklmnopqrstuvwxyzABCDEFGHIJKLMNOPQRSTUVWXYZ0123456789")
        let name = String((0..<10).map { _ in letters.randomElement()! })
        return try reserve(preferredName: name, fileExtension: SealedPicture.fileExtension, in: notesFolder)
    }

    /// Writes a picture pasted into an encrypted note into the file `reserveSealed` claimed, sealed with `key` under the
    /// name a plain paste would have had, so its plain bytes never reach the disk and Remove Encryption gives it back
    /// under that name (whole-note encryption design, 2026-12-06). Call it off the main thread.
    public static func writeSealed(
        _ bytes: Data, preferredName: String, fileExtension: String, with key: SymmetricKey, to reserved: URL,
        now: Date = Date()
    ) throws {
        let name = "\(name(from: preferredName, now: now)).\(fileExtension)"
        try write(SealedPicture.seal(bytes, named: name, with: key), to: reserved)
    }

    /// A relative path as a note writes it: percent-encoded, parentheses included (audit ED-14), so a `#` in a plain
    /// name becomes `%23`. A sealed link's `#key=` fragment is kept as it is.
    public static func linkPath(_ relativePath: String) -> String {
        let pathCharacters = CharacterSet.urlPathAllowed.subtracting(CharacterSet(charactersIn: "()"))
        func encode(_ text: String) -> String {
            text.addingPercentEncoding(withAllowedCharacters: pathCharacters) ?? text
        }
        let parts = SealedPicture.parts(of: relativePath)
        guard parts.key != nil, let marker = relativePath.range(of: "#key=", options: .backwards) else {
            return encode(relativePath)
        }
        return encode(parts.path) + relativePath[marker.lowerBound...]
    }
}
