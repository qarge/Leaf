// SPDX-License-Identifier: PolyForm-Noncommercial-1.0.0
// Copyright (c) 2026 qarge

import AppKit

/// The face of the note text: one of the four system designs, or a font family by name (ADR-0012). No font files
/// are bundled.
public enum EditorFont: Hashable, Sendable, RawRepresentable {
    case system
    case rounded
    case serif
    case monospaced
    /// A family on this Mac, one downloaded from Apple, or one the user added. While it is missing, the text draws
    /// in the system face.
    case family(String)

    /// The four designs keep the values older versions stored; any other value is a family name.
    public init?(rawValue: String) {
        switch rawValue {
        case "": return nil
        case "system": self = .system
        case "rounded": self = .rounded
        case "serif": self = .serif
        case "monospaced": self = .monospaced
        default: self = .family(rawValue)
        }
    }

    /// What the `editorFont` setting stores.
    public var rawValue: String {
        switch self {
        case .system: "system"
        case .rounded: "rounded"
        case .serif: "serif"
        case .monospaced: "monospaced"
        case .family(let name): name
        }
    }

    /// The system design that draws it; a family's stand-in is the default one.
    var design: NSFontDescriptor.SystemDesign {
        switch self {
        case .system, .family: .default
        case .rounded: .rounded
        case .serif: .serif
        case .monospaced: .monospaced
        }
    }
}
