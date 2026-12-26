// SPDX-License-Identifier: PolyForm-Noncommercial-1.0.0
// Copyright (c) 2026 qarge

import Foundation

@testable import MarkdownEngine

/// Spans of a one-line document as (kind, covered text) pairs, which read better in expectations than ranges.
func spans(_ line: String) -> [Pair] {
    let document = MarkdownDocument(line)
    return document.spans(inLineAt: 0).map { Pair($0.kind, (line as NSString).substring(with: $0.range)) }
}

/// Only the non-syntax spans, for tests that care about meaning rather than markers.
func styled(_ line: String) -> [Pair] {
    spans(line).filter { $0.kind != .syntax }
}

/// What the parser says of one line of `text`.
func info(_ text: String, line: Int = 0) -> LineInfo {
    MarkdownDocument(text).line(at: line).info
}

/// A span's kind and the text it covers.
struct Pair: Equatable, CustomStringConvertible {
    let kind: SpanKind
    let text: String

    init(_ kind: SpanKind, _ text: String) {
        self.kind = kind
        self.text = text
    }

    var description: String { "\(kind) \"\(text)\"" }
}

/// Deterministic pseudo-random numbers (SplitMix64), so a failing random edit sequence can be replayed.
struct SeededGenerator: RandomNumberGenerator {
    var state: UInt64

    mutating func next() -> UInt64 {
        state &+= 0x9E37_79B9_7F4A_7C15
        var z = state
        z = (z ^ (z >> 30)) &* 0xBF58_476D_1CE4_E5B9
        z = (z ^ (z >> 27)) &* 0x94D0_49BB_1331_11EB
        return z ^ (z >> 31)
    }
}
