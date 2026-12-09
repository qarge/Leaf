// SPDX-License-Identifier: PolyForm-Noncommercial-1.0.0
// Copyright (c) 2026 qarge

import SwiftUI

/// State of the find bar (⌘F) that floats over the note.
@Observable
final class FindModel {
    var isVisible = false
    var query = ""
    var replacement = ""
    var isReplacing = false
    var isRegularExpression = false
    /// The query was meant as a regular expression but could not be understood.
    private(set) var isBroken = false
    /// The match at the caret, counted from 1.
    private(set) var current = 0
    /// How many matches there are.
    private(set) var total = 0
    /// Bumped each time the bar is shown, so the field takes keyboard focus again.
    var focusRequest = 0

    @ObservationIgnored var onQuery: (String) -> Void = { _ in }
    @ObservationIgnored var onStep: (Int) -> Void = { _ in }
    @ObservationIgnored var onToggleReplace: () -> Void = {}
    @ObservationIgnored var onReplace: () -> Void = {}
    @ObservationIgnored var onReplaceAll: () -> Void = {}
    @ObservationIgnored var onDismiss: () -> Void = {}

    /// Shows where the find is: the match at the caret and how many there are.
    func showProgress(_ progress: (current: Int, total: Int)) {
        (current, total) = progress
    }

    /// Shows whether the query, meant as a regular expression, could be understood.
    func showPattern(isBroken: Bool) {
        self.isBroken = isBroken
    }
}
