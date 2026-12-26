// SPDX-License-Identifier: PolyForm-Noncommercial-1.0.0
// Copyright (c) 2026 qarge

// The parsers read a line as UTF-16 units, as `NSString` counts them. One helper for each test (CV-10.6).

/// The UTF-16 unit of an ASCII character.
func ascii(_ scalar: Unicode.Scalar) -> UInt16 { UInt16(scalar.value) }

/// A space or a tab.
func isSpaceOrTab(_ unit: UInt16) -> Bool { unit == 0x20 || unit == 0x09 }

/// The first index from `start` on that holds neither, at most `end`.
func skipSpaces(_ c: [UInt16], from start: Int, end: Int) -> Int {
    var i = start
    while i < end, isSpaceOrTab(c[i]) { i += 1 }
    return i
}

/// `0` to `9`.
func isDigit(_ unit: UInt16) -> Bool { (0x30...0x39).contains(unit) }

/// `A` to `Z`.
func isASCIICapital(_ unit: UInt16) -> Bool { (0x41...0x5A).contains(unit) }

/// `A` to `Z` or `a` to `z`.
func isASCIILetter(_ unit: UInt16) -> Bool { isASCIICapital(unit) || (0x61...0x7A).contains(unit) }

/// The character two surrogate halves stand for.
func unicodeScalar(lead: UInt16, trail: UInt16) -> Unicode.Scalar? {
    Unicode.Scalar(0x10000 + ((UInt32(lead) - 0xD800) << 10) + (UInt32(trail) - 0xDC00))
}
