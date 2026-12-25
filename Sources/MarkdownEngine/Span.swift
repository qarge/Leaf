// SPDX-License-Identifier: PolyForm-Noncommercial-1.0.0
// Copyright (c) 2026 qarge

import Foundation

/// A styled range inside one line. `range` is in UTF-16 code units, relative to the start of the line,
/// so it matches `NSString`, `NSTextStorage` and TextKit paragraphs.
public struct Span: Hashable, Sendable {
    public var kind: SpanKind
    public var range: NSRange

    public init(_ kind: SpanKind, _ range: NSRange) {
        self.kind = kind
        self.range = range
    }
}
