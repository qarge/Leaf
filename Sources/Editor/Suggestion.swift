// SPDX-License-Identifier: PolyForm-Noncommercial-1.0.0
// Copyright (c) 2026 qarge

import Foundation

/// One suggestion: the row the list shows and the text it types.
struct Suggestion: Equatable, Sendable {
    /// How an entry fits what is typed so far.
    enum Fit {
        case starts
        case contains
    }

    /// The most a list offers.
    static let limit = 8

    /// The row's text.
    let label: String
    /// What it types.
    let replacement: String

    /// What starts with the typed text, sorted by `areInOrder` when there is one, then what only contains it, in the
    /// order found; `limit` at most.
    static func ranked<Entry>(
        _ found: [(entry: Entry, fit: Fit)], by areInOrder: ((Entry, Entry) -> Bool)? = nil
    ) -> [Entry] {
        var starting = found.filter { $0.fit == .starts }.map(\.entry)
        if let areInOrder { starting.sort(by: areInOrder) }
        return Array((starting + found.filter { $0.fit == .contains }.map(\.entry)).prefix(limit))
    }
}
