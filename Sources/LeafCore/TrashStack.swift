// SPDX-License-Identifier: PolyForm-Noncommercial-1.0.0
// Copyright (c) 2026 qarge

import Foundation

/// A notebook's notes in the trash: a folder of the notebook's name inside it (ADR-0014).
public struct TrashStack: Sendable, Equatable {
    /// The folder in the trash.
    public let url: URL
    /// When the newest of its notes went into the trash.
    public let trashed: Date
    /// The notebook its notes came from, and go back to.
    public var name: String { url.lastPathComponent }
}
