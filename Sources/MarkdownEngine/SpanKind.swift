// SPDX-License-Identifier: PolyForm-Noncommercial-1.0.0
// Copyright (c) 2026 qarge

import Foundation

/// What a span marks.
public enum SpanKind: Hashable, Sendable {
    /// Markdown syntax the live preview hides outside the caret line: `#`, `**`, backticks, `](url)`, `\`…
    case syntax
    case heading(level: Int)
    case strong
    case emphasis
    case strikethrough
    case highlight
    /// Inline code content (without the backticks).
    case code
    /// Link text; the destination is not part of the span.
    case link(destination: String)
    /// A picture's alt text (`image` is Markdown's own word). `width` is the size closing it, `![alt|300](file)`, in
    /// points, as Obsidian writes it; the `|300` is a syntax span of its own.
    case image(source: String, width: Int? = nil)
    /// An autolink (`<https://…>`) or a bare URL, shown as is and clickable.
    case url(String)
    /// A `#tag`, without the hash.
    case tag(String)
    /// The name inside a `[[wiki link]]`.
    case wikiLink(String)
    /// `-`, `*`, `+` or `1.` / `1)`.
    case listMarker(isOrdered: Bool)
    /// `[ ]` or `[x]`.
    case taskMarker(isChecked: Bool)
    /// A reminder in an unticked checklist item, `(@2026-10-16 15:00)`, parentheses included: exports keep the text
    /// as written, and the editor hides the parentheses itself.
    case reminder(ReminderTime)
    /// `>` plus one following space.
    case quoteMarker
    /// `[!type]` plus an optional `+` / `-` fold marker.
    case calloutMarker(type: String)
    /// A whole ``` or ~~~ fence line.
    case fence(language: String?)
    /// A whole line inside a fenced code block.
    case codeBlock(language: String?)
    /// A highlighted token inside a fenced code block with a known language.
    case codeToken(CodeToken)
    /// A whole `---` / `***` / `___` line.
    case thematicBreak
    /// A `|` between the cells of a table row, and the whole delimiter row (`|---|:--:|`).
    case tableRule
}

/// What a span is, whatever values it holds.
extension SpanKind {
    /// A picture's alt text.
    public var isImage: Bool { if case .image = self { true } else { false } }
    /// A reminder of a checklist item.
    public var isReminder: Bool { if case .reminder = self { true } else { false } }
    /// The marker of a list item, a task's included.
    public var isListMarker: Bool { if case .listMarker = self { true } else { false } }
    /// A checkbox, ticked or not.
    public var isTaskMarker: Bool { if case .taskMarker = self { true } else { false } }
    /// The checkbox of a task still to do.
    public var isUntickedTask: Bool { self == .taskMarker(isChecked: false) }
    /// The `[!type]` a callout starts with.
    public var isCalloutMarker: Bool { if case .calloutMarker = self { true } else { false } }
    /// A line inside a fenced code block.
    public var isCodeBlock: Bool { if case .codeBlock = self { true } else { false } }
    /// Code of any kind, fences included, where markup means nothing.
    public var isCode: Bool {
        switch self {
        case .code, .codeBlock, .fence: true
        default: false
        }
    }
}
