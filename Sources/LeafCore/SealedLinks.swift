// SPDX-License-Identifier: PolyForm-Noncommercial-1.0.0
// Copyright (c) 2026 qarge

import Foundation

/// A note's text once its pictures are sealed, and what became of them.
public struct SealedLinks: Sendable, Equatable {
    /// The Markdown, its links naming the sealed copies.
    public var body: String
    /// Plain files in `attachments` that every link in `body` now names sealed.
    public var originals: [URL]
    /// The sealed copies written for them, which only `body` links: removed again when it is not saved.
    public var copies: [URL] = []
    /// Picture links left as written: outside `attachments`, from the web, missing, or still being written.
    public var leftPlain: Int
    /// Links that are not pictures (`.link(destination:)`) to files in `attachments`: they stay plain files and the
    /// "stays readable" message counts them (the spec's "Other files in `attachments`").
    public var otherFiles: Int

    /// `body` with nothing sealed: its pictures stay plain and linked as they are.
    public init(leavingPlain body: String) { self.init(body: body, originals: [], leftPlain: 0, otherFiles: 0) }

    /// What sealing found; the copies are added as they are written.
    init(body: String, originals: [URL], leftPlain: Int, otherFiles: Int) {
        (self.body, self.originals, self.leftPlain, self.otherFiles) = (body, originals, leftPlain, otherFiles)
    }
}
