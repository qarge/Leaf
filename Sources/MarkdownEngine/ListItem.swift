// SPDX-License-Identifier: PolyForm-Noncommercial-1.0.0
// Copyright (c) 2026 qarge

/// The marker of a list item, and where its text starts.
public struct ListItem: Hashable, Sendable {
    /// Columns of indentation before the marker (a tab counts up to the next multiple of 4).
    public var indent: Int
    /// The marker as written: `-`, `*`, `+`, `1.`, `2)`.
    public var marker: String
    /// The number of an ordered item.
    public var number: Int?
    /// `nil` for a plain item, otherwise whether the checkbox is ticked.
    public var isChecked: Bool?
    /// UTF-16 offset in the line where the item's text starts.
    public var contentStart: Int

    /// Numbered, rather than a bullet or a task without a number.
    public var isOrdered: Bool { number != nil }
}
