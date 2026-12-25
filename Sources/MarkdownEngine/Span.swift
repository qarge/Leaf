// SPDX-License-Identifier: PolyForm-Noncommercial-1.0.0
// Copyright (c) 2026 qarge

import Foundation

/// A styled range inside one line. `range` is in UTF-16 code units, relative to the start of the line,
/// so it matches `NSString`, `NSTextStorage` and TextKit paragraphs.
public struct Span: Hashable, Sendable {
    /// What it marks.
    public var kind: SpanKind
    /// Where it is in the line.
    public var range: NSRange

    /// A span of `kind` over `range`.
    public init(_ kind: SpanKind, _ range: NSRange) {
        self.kind = kind
        self.range = range
    }
}
