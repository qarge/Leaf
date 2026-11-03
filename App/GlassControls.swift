// SPDX-License-Identifier: PolyForm-Noncommercial-1.0.0
// Copyright (c) 2026 qarge

import LeafCore
import SwiftUI

extension NoteColor {
    /// The colour a label is drawn in: the system's own, so it matches Finder and adapts to dark mode.
    var swatch: Color {
        switch self {
        case .red: .red
        case .orange: .orange
        case .yellow: .yellow
        case .green: .green
        case .blue: .blue
        case .purple: .purple
        case .gray: .gray
        }
    }

    var label: LocalizedStringKey {
        switch self {
        case .red: "Red"
        case .orange: "Orange"
        case .yellow: "Yellow"
        case .green: "Green"
        case .blue: "Blue"
        case .purple: "Purple"
        case .gray: "Gray"
        }
    }
}

/// The accent colour picked in Settings. Every view that draws it reads `choice`, so a change redraws them all.
@Observable
final class Accent {
    static let shared = Accent()

    var choice: OutlineColor {
        didSet { Preferences.store.set(choice.rawValue, forKey: Preferences.outlineColor) }
    }

    private init() {
        choice = OutlineColor(rawValue: Preferences.store.string(forKey: Preferences.outlineColor) ?? "") ?? .mint
    }
}

/// The ready-made accent gradients: the outline of the chosen note in the gallery, and the coloured controls.
enum OutlineColor: String, CaseIterable {
    case mint
    case ocean
    case sunset
    case berry
    case lime
    case gold

    var gradient: LinearGradient {
        LinearGradient(colors: colors, startPoint: .topLeading, endPoint: .bottomTrailing)
    }

    var label: LocalizedStringKey {
        switch self {
        case .mint: "Mint"
        case .ocean: "Ocean"
        case .sunset: "Sunset"
        case .berry: "Berry"
        case .lime: "Lime"
        case .gold: "Gold"
        }
    }

    /// A prominent button in this colour: lit from the top, shaded in a deeper tone of it.
    var paint: (top: Color, bottom: Color, shade: Color) {
        (colors[0], colors[1], colors[1].mix(with: .black, by: 0.55))
    }

    /// Two colours, the lighter first.
    var colors: [Color] {
        switch self {
        case .mint: [Look.mint, Look.teal]
        case .ocean: [Color(red: 0.2, green: 0.78, blue: 0.96), Color(red: 0.36, green: 0.34, blue: 0.95)]
        case .sunset: [Color(red: 1.0, green: 0.62, blue: 0.2), Color(red: 0.96, green: 0.28, blue: 0.55)]
        case .berry: [Color(red: 0.96, green: 0.36, blue: 0.72), Color(red: 0.55, green: 0.3, blue: 0.96)]
        case .lime: [Color(red: 0.78, green: 0.9, blue: 0.2), Color(red: 0.18, green: 0.74, blue: 0.4)]
        case .gold: [Color(red: 1.0, green: 0.86, blue: 0.3), Color(red: 0.95, green: 0.52, blue: 0.14)]
        }
    }
}

/// An SF Symbol that turns into another like ink: the old drawing soaks away as the new one comes up through it, in
/// the same place and at the same size, whatever the two symbols' shapes. Nothing moves or scales, so the icon never
/// jumps (the owner's request of 2026-10-13). A colour change alone is no redraw: the colour blends where the caller
/// animates it.
struct InkSymbol: View {
    let systemName: String

    init(_ systemName: String) { self.systemName = systemName }

    var body: some View {
        // Each symbol its own view, centred: the symbol effects' replace lined the two up by their edges, and the
        // layout button's icon slid down and left as it changed.
        ZStack {
            Image(systemName: systemName)
                .id(systemName)
                .transition(.ink)
        }
        .animation(.easeInOut(duration: 0.3), value: systemName)
    }
}

/// A drawing blurred and faded out, as ink soaks into paper.
private struct Ink: ViewModifier {
    let soaked: Bool

    func body(content: Content) -> some View {
        content.blur(radius: soaked ? 2.5 : 0).opacity(soaked ? 0 : 1)
    }
}

extension AnyTransition {
    /// The old icon soaks away quickly while the new one comes up from the same blur, a moment later and a little
    /// slower, so for a breath the one is drawn over into the other.
    fileprivate static var ink: AnyTransition {
        let ink = AnyTransition.modifier(active: Ink(soaked: true), identity: Ink(soaked: false))
        return .asymmetric(
            insertion: ink.animation(.easeOut(duration: 0.26).delay(0.04)),
            removal: ink.animation(.easeIn(duration: 0.18)))
    }
}

extension Notification.Name {
    /// The sheet hid: menus, bubbles and cards over its screens close, so it never comes back with one open.
    static let sheetDidHide = Notification.Name("LeafSheetDidHide")
}
