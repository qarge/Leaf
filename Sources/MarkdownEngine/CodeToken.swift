// SPDX-License-Identifier: PolyForm-Noncommercial-1.0.0
// Copyright (c) 2026 qarge

/// A lexical category inside a fenced code block.
public enum CodeToken: Hashable, Sendable {
    case keyword
    case type
    case string
    case number
    case comment
    case function
    case property
}
