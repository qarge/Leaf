// SPDX-License-Identifier: PolyForm-Noncommercial-1.0.0
// Copyright (c) 2026 qarge

import Foundation

/// How the gallery orders its notes.
public enum NoteSortOrder: String, CaseIterable, Sendable {
    case modified
    case created
    case title

    /// Pinned notes first, then newest first for dates or A–Z (numbers in natural order) for titles.
    public func sorted(_ notes: [NoteSummary]) -> [NoteSummary] {
        notes.sorted { a, b in
            if a.isPinned != b.isPinned { return a.isPinned }
            switch self {
            case .modified where a.modified != b.modified: return a.modified > b.modified
            case .created where a.created != b.created: return a.created > b.created
            default:
                let order = a.title.localizedStandardCompare(b.title)
                return order == .orderedSame ? a.url.path < b.url.path : order == .orderedAscending
            }
        }
    }
}
