// SPDX-License-Identifier: PolyForm-Noncommercial-1.0.0
// Copyright (c) 2026 qarge

import MarkdownEngine

/// What the table menu does to the table the caret is in.
public enum TableAction: Hashable, Sendable {
    case rowAbove
    case rowBelow
    case columnBefore
    case columnAfter
    case align(TableAlignment)
    case deleteRow
    case deleteColumn
    case deleteTable

    /// Every action, in the order of the menus; a menu item's tag is its place here.
    public static let all: [TableAction] = [
        .rowAbove, .rowBelow, .columnBefore, .columnAfter, .align(.none), .align(.center), .align(.right),
        .deleteRow, .deleteColumn, .deleteTable,
    ]
}
