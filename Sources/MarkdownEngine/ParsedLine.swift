// SPDX-License-Identifier: PolyForm-Noncommercial-1.0.0
// Copyright (c) 2026 qarge

/// The block-level parse of one line.
struct ParsedLine: Hashable, Sendable {
    /// What the line is.
    var info: LineInfo
    /// The spans of its block syntax.
    var spans: [Span]
    /// Where inline syntax is parsed; `nil` for code, fences, breaks and blank lines.
    var inlineRange: Range<Int>?
    /// What it hands to the next line.
    var stateAfter: BlockState
}
