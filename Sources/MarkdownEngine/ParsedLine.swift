// SPDX-License-Identifier: PolyForm-Noncommercial-1.0.0
// Copyright (c) 2026 qarge

/// The block-level parse of one line.
struct ParsedLine: Hashable, Sendable {
    var info: LineInfo
    var spans: [Span]
    /// Where inline syntax is parsed; `nil` for code, fences, breaks and blank lines.
    var inlineRange: Range<Int>?
    var stateAfter: BlockState
}
