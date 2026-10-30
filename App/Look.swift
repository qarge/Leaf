// SPDX-License-Identifier: PolyForm-Noncommercial-1.0.0
// Copyright (c) 2026 qarge

import SwiftUI

/// Leaf's look in one place: the brand gradient, text tones and the toolbar height.
enum Look {
    static let mint = Color(red: 0.16, green: 0.80, blue: 0.56)
    static let teal = Color(red: 0.05, green: 0.60, blue: 0.86)
    /// The accent picked in Settings (mint to teal at first): selections, switches, the slider track, the leaf mark.
    static var brand: LinearGradient { Accent.shared.choice.gradient }
    /// The accent as one colour, its deeper end: checks, chosen icons, found words.
    static var accent: Color { Accent.shared.choice.colors[1] }
    /// Text tones. The system's secondary and tertiary read washed out on glass, so these are stronger.
    static let muted = Color.primary.opacity(0.68)
    static let faint = Color.primary.opacity(0.5)
    static let toolbarHeight: CGFloat = 46

    // Soft UI: matte controls the colour of the surface, lit from the top left.
    static let softTop = dynamic(light: NSColor(white: 0.985, alpha: 1), dark: NSColor(white: 0.25, alpha: 1))
    static let softBottom = dynamic(
        light: NSColor(red: 0.90, green: 0.915, blue: 0.935, alpha: 1), dark: NSColor(white: 0.18, alpha: 1))
    static let softLight = dynamic(light: NSColor(white: 1, alpha: 0.95), dark: NSColor(white: 1, alpha: 0.09))
    static let softShade = dynamic(
        light: NSColor(red: 0.45, green: 0.5, blue: 0.6, alpha: 0.32), dark: NSColor(white: 0, alpha: 0.6))
    /// Delete and other destructive buttons: the soft surface in red, shaded in a deeper red rather than grey, so
    /// it stays clean red when pressed in.
    static let dangerTop = Color(red: 0.95, green: 0.33, blue: 0.32)
    static let dangerBottom = Color(red: 0.84, green: 0.19, blue: 0.21)
    static let dangerShade = Color(red: 0.45, green: 0.03, blue: 0.07)
    static let softFill = LinearGradient(colors: [softTop, softBottom], startPoint: .top, endPoint: .bottom)

    private static func dynamic(light: NSColor, dark: NSColor) -> Color {
        Color(nsColor: NSColor(name: nil) { $0.bestMatch(from: [.aqua, .darkAqua]) == .darkAqua ? dark : light })
    }
}

extension Font {
    static let leafLargeTitle = Font.system(size: 30, weight: .bold, design: .rounded)
    static let leafTitle = Font.system(size: 17, weight: .semibold, design: .rounded)
    static let leafHeadline = Font.system(size: 15, weight: .semibold)
    static let leafBody = Font.system(size: 14)
    static let leafCallout = Font.system(size: 13)
    static let leafCaption = Font.system(size: 11.5, weight: .medium)
}
