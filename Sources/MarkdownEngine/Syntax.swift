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
    /// Image alt text. `width` is the size closing it, `![alt|300](file)`, in points, as Obsidian writes it; the
    /// `|300` is a syntax span of its own.
    case image(source: String, width: Int? = nil)
    /// An autolink (`<https://…>`) or a bare URL, shown as is and clickable.
    case url(String)
    /// A `#tag`, without the hash.
    case tag(String)
    /// The name inside a `[[wiki link]]`.
    case wikiLink(String)
    /// `-`, `*`, `+` or `1.` / `1)`.
    case listMarker(ordered: Bool)
    /// `[ ]` or `[x]`.
    case taskMarker(checked: Bool)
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
    public var isUntickedTask: Bool { self == .taskMarker(checked: false) }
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

/// Block-level facts about one line.
public struct LineInfo: Hashable, Sendable {
    public enum Block: Hashable, Sendable {
        case blank
        case paragraph
        case heading(level: Int)
        case thematicBreak
        case fence(language: String?, isOpening: Bool)
        case code(language: String?)
        case table(TableInfo)
    }

    public var block: Block
    /// Number of leading `>` markers.
    public var quoteDepth: Int
    /// The type of the callout this line belongs to (`note`, `warning`…), lowercased.
    public var callout: String?
    public var listItem: ListItem?

    /// Whether the line is part of a table, its delimiter row included.
    public var isTable: Bool { if case .table = block { true } else { false } }
}

/// How a table column lines its cells up, from the delimiter row (`:---`, `:---:`, `---:`).
public enum TableAlignment: Hashable, Sendable {
    case none
    case left
    case center
    case right
}

/// One line of a GFM table: which row it is, the columns of the table, and where its cells are.
public struct TableInfo: Hashable, Sendable {
    public enum Row: Hashable, Sendable {
        /// The first line, the one above the delimiter.
        case header
        /// `|---|:--:|`, which sets the alignments and is not text.
        case delimiter
        case body
    }

    public var row: Row
    public var alignments: [TableAlignment]
    /// The text of each cell, trimmed, in line coordinates. A row may hold fewer cells than there are columns.
    public var cells: [NSRange]

    public init(row: Row, alignments: [TableAlignment], cells: [NSRange]) {
        self.row = row
        self.alignments = alignments
        self.cells = cells
    }

    public var columns: Int { alignments.count }
}

public struct ListItem: Hashable, Sendable {
    /// Columns of indentation before the marker (a tab counts up to the next multiple of 4).
    public var indent: Int
    /// The marker as written: `-`, `*`, `+`, `1.`, `2)`.
    public var marker: String
    /// The number of an ordered item.
    public var number: Int?
    /// `nil` for a plain item, otherwise whether the checkbox is ticked.
    public var checked: Bool?
    /// UTF-16 offset in the line where the item's text starts.
    public var contentStart: Int

    public var isOrdered: Bool { number != nil }
}
