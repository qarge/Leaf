// SPDX-License-Identifier: PolyForm-Noncommercial-1.0.0
// Copyright (c) 2026 qarge

import Foundation

/// What a note can be exported as.
public enum ExportFormat: String, CaseIterable, Sendable {
    case markdown
    case html
    case pdf
    case richText

    /// The extension of the exported file; rich text with pictures takes `fileExtension(withPictures:)`.
    public var fileExtension: String {
        switch self {
        case .markdown: "md"
        case .html: "html"
        case .pdf: "pdf"
        case .richText: "rtf"
        }
    }

    /// Rich text with pictures is an RTFD package: RTF cannot carry them.
    public func fileExtension(withPictures hasPictures: Bool) -> String {
        self == .richText && hasPictures ? "rtfd" : fileExtension
    }
}
