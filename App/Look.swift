// SPDX-License-Identifier: PolyForm-Noncommercial-1.0.0
// Copyright (c) 2026 qarge

import LeafCore
import SwiftUI

/// Leaf's look in one place: the tokens of DESIGN_SYSTEM.md §2 that every view draws with. This body holds the
/// colours; the extensions below hold the other families, and `Font.leaf…` the type.
enum Look {
    /// The mint accent's lighter end, and the notes' tile. A control uses `brand` or `accent` instead.
    static let mint = Color(red: 0.16, green: 0.80, blue: 0.56)
    /// The mint accent's deeper end, and the notes' tile. A control uses `brand` or `accent` instead.
    static let teal = Color(red: 0.05, green: 0.60, blue: 0.86)
    /// The accent picked in Settings (mint to teal at first): selections, switches, the slider track, the leaf mark.
    static var brand: LinearGradient { AccentModel.shared.choice.gradient }
    /// The accent as one colour, its deeper end: checks, chosen icons, found words.
    static var accent: Color { AccentModel.shared.choice.colors[1] }
    /// A prominent button's paint: the accent lit from the top, shaded in a deeper tone of it.
    static var accentPaint: (top: Color, bottom: Color, shade: Color) { AccentModel.shared.choice.paint }
    /// Text tones. The system's secondary and tertiary read washed out on glass, so these are stronger.
    static let muted = Color.primary.opacity(0.68)
    /// Tertiary text, an unchosen round check.
    static let faint = Color.primary.opacity(0.5)
    /// Errors, and destructive items and buttons.
    static let danger = Color.red
    /// Warnings, a rule's mark.
    static let warning = Color.orange
    /// The pin's colour.
    static let pin = Color.orange
    /// A row or a plain button under the pointer.
    static let hover = Color.primary.opacity(0.06)
    /// A row or a plain button while it is pressed.
    static let pressed = Color.primary.opacity(0.12)
    /// The toolbar's rule and separators.
    static let hairline = Color.primary.opacity(0.1)
    /// The sheet of paper behind the text.
    static let paper = NSColor.textBackgroundColor
    /// The toolbar strip's background.
    static let toolbarFill = Color(nsColor: paper).opacity(0.5)
    /// The layer behind a card over a screen.
    static let dimming = Color.black.opacity(0.18)
    /// The keyboard focus ring.
    static var focusRing: Color { accent.opacity(0.75) }
    /// The opacity of a control that cannot act.
    static let disabled: Double = 0.4

    // Soft UI: matte controls the colour of the surface, lit from the top left.
    /// The soft surface's lit top.
    static let softTop = dynamic(light: NSColor(white: 0.985, alpha: 1), dark: NSColor(white: 0.25, alpha: 1))
    /// The soft surface's bottom, and the floor of a pressed-in track or field.
    static let softBottom = dynamic(
        light: NSColor(red: 0.90, green: 0.915, blue: 0.935, alpha: 1), dark: NSColor(white: 0.18, alpha: 1))
    /// The light edge above a soft surface.
    static let softLight = dynamic(light: NSColor(white: 1, alpha: 0.95), dark: NSColor(white: 1, alpha: 0.09))
    /// The shadow below a soft surface.
    static let softShade = dynamic(
        light: NSColor(red: 0.45, green: 0.5, blue: 0.6, alpha: 0.32), dark: NSColor(white: 0, alpha: 0.6))
    /// Delete and other destructive buttons: the soft surface in red, shaded in a deeper red rather than grey, so
    /// it stays clean red when pressed in.
    static let dangerTop = Color(red: 0.95, green: 0.33, blue: 0.32)
    /// A painted destructive button's bottom.
    static let dangerBottom = Color(red: 0.84, green: 0.19, blue: 0.21)
    /// A painted destructive button's shade.
    static let dangerShade = Color(red: 0.45, green: 0.03, blue: 0.07)
    /// The soft surface, top to bottom.
    static let softFill = LinearGradient(colors: [softTop, softBottom], startPoint: .top, endPoint: .bottom)

    private static func dynamic(light: NSColor, dark: NSColor) -> Color {
        Color(nsColor: NSColor(name: nil) { $0.bestMatch(from: [.aqua, .darkAqua]) == .darkAqua ? dark : light })
    }
}

// MARK: Spacing

extension Look {
    /// The spacing scale (DS-2.1), in points. Nonisolated, so layout code off the main actor (an alignment guide)
    /// can read it.
    nonisolated enum Space {
        /// Between segments, between a menu's rows, a title and its detail.
        static let xxs: CGFloat = 2
        /// A menu header's bottom, above and below a menu's separator, small gaps beside a mark.
        static let xs: CGFloat = 4
        /// A menu panel's inset, a menu row's vertical padding, icon and text in a segment.
        static let s: CGFloat = 6
        /// The gap between controls in a row, a toolbar's spacing, the parts of a `RoundCheck` row.
        static let m: CGFloat = 8
        /// A menu row's horizontal padding, a field's inset, icon and text in a menu row.
        static let l: CGFloat = 10
        /// A toolbar's sides, a card's sections.
        static let xl: CGFloat = 12
        /// A panel card's inset, the space between cards.
        static let xxl: CGFloat = 16
        /// A question card's inset, a screen's margins.
        static let xxxl: CGFloat = 24
    }

    /// Insets used in many places, named on top of the spacing scale (DS-2.2).
    enum Inset {
        /// A question card.
        static let dialog = Space.xxxl
        /// A panel card, a card on a screen.
        static let panel = Space.xxl
        /// A menu panel around its rows.
        static let menu = Space.s
        /// A menu row.
        static let menuRow = EdgeInsets(top: Space.s, leading: Space.l, bottom: Space.s, trailing: Space.l)
        /// A field's text from its edge.
        static let field = Space.l
        /// The toolbar strip's sides.
        static let toolbar = Space.xl
        /// An `InfoMark` bubble.
        static let bubble = EdgeInsets(top: Space.l, leading: Space.xl, bottom: Space.l, trailing: Space.xl)
    }
}

// MARK: Corners and strokes

extension Look {
    /// Corner radii (DS-2.3), in points. A pill is a `Capsule()`.
    enum Radius {
        /// Menu rows and their highlight, fields, small buttons, tile marks.
        static let small: CGFloat = 8
        /// Menus, bubbles, the find bar.
        static let medium: CGFloat = 12
        /// Cards on a screen, panel cards, gallery tiles, Welcome's cards.
        static let large: CGFloat = 16
        /// Question cards.
        static let dialog: CGFloat = 20
    }

    /// Line widths (DS-2.13), in points.
    enum Stroke {
        /// Glass and soft edges, key caps.
        static let thin: CGFloat = 0.5
        /// Separators, the toolbar's rule.
        static let line: CGFloat = 1
        /// A swatch's ring.
        static let mark: CGFloat = 1.5
        /// The selected tile's outline, the focus ring, the chosen gradient swatch.
        static let ring: CGFloat = 2.5
    }
}

// MARK: Elevation

extension Look {
    /// A glass surface's shadow (DS-2.9): its colour, its blur radius and how far it drops, in points.
    struct Shadow {
        /// Menus, bubbles, the find bar, the outline, More and the table's menu.
        static let menu = Shadow(color: .black.opacity(0.18), radius: 12, y: 4)
        /// Every card over a screen: questions and panels.
        static let card = Shadow(color: .black.opacity(0.2), radius: 16, y: 6)

        /// The shadow's colour.
        let color: Color
        /// Its blur radius, in points.
        let radius: CGFloat
        /// How far it drops, in points.
        let y: CGFloat
    }
}

// MARK: Motion

extension Look {
    /// Durations, curves and the animations several components share (DS-2.14, DS-2.15).
    enum Motion {
        /// Hover, press, a fade out, a small change, the sheet sliding in and out, in seconds.
        static let quick: TimeInterval = 0.15
        /// Menus, unfolding, a switch, a new place's notes coming in, in seconds.
        static let standard: TimeInterval = 0.22
        /// The sort and the filter, the new notebook's flight, Welcome's steps, in seconds.
        static let slow: TimeInterval = 0.35
        /// A control's lift or highlight under the pointer.
        static let hover = Animation.easeOut(duration: quick)
        /// A control pressing in, and back.
        static let press = Animation.easeOut(duration: quick)
        /// A colour or a mark changing in place: the filter's colour, the chosen icon.
        static let blend = Animation.easeOut(duration: quick)
        /// Rows moving apart for what unfolds under one.
        static let unfold = Animation.snappy(duration: standard)

        /// A menu coming in: it drops a few points into place as it fades in.
        static var menuIn: AnyTransition {
            .opacity.combined(with: .offset(y: -Space.xs)).animation(.easeOut(duration: standard))
        }

        /// A menu going: it fades out from its first frame (DS-2.15).
        static var menuOut: AnyTransition { .opacity.animation(.easeOut(duration: quick)) }

        /// A menu, a dropdown's or a note's: `menuIn` as it comes, `menuOut` as it goes.
        static var menu: AnyTransition { .asymmetric(insertion: menuIn, removal: menuOut) }
    }
}

// MARK: Icon tiles

extension Look {
    /// An icon tile's two colours, the lighter first, by subject (DS-2.6).
    enum Tile {
        /// All Notes.
        static let notes = [mint, teal]
        /// Settings → General, the shortcuts that work anywhere.
        static let general = notes
        /// Notebooks and stacks.
        static let notebook: [Color] = [.cyan, .blue]
        /// Settings → Storage.
        static let storage = notebook
        /// The sheet's keys.
        static let keys = notebook
        /// The trash, Delete Forever.
        static let trash: [Color] = [.red, .pink]
        /// The archive.
        static let archive: [Color] = [.orange, .brown]
        /// Settings → Appearance, Welcome's look.
        static let appearance: [Color] = [.pink, .orange]
        /// Settings → Writing, the writing shortcuts.
        static let writing: [Color] = [.orange, .red]
        /// The font chooser.
        static let fonts = writing
        /// Settings → Sheet.
        static let sheet: [Color] = [.teal, .blue]
        /// Settings → Templates.
        static let templates: [Color] = [.yellow, .orange]
        /// Settings → Import.
        static let importing: [Color] = [.indigo, .blue]
        /// Settings → Backups, the backup list.
        static let backups: [Color] = [.green, .teal]
        /// Settings → Shortcuts, Welcome's shortcuts.
        static let shortcuts: [Color] = [.purple, .indigo]
        /// The find shortcuts.
        static let finding = shortcuts
        /// The gallery's shortcuts.
        static let gallery: [Color] = [.pink, .purple]
        /// The lock, the restore question: the accent's two colours.
        static var accent: [Color] { AccentModel.shared.choice.colors }
    }
}

// MARK: Sizes

extension Look {
    /// Round icon buttons (DS-2.18), in points.
    enum IconButtonSize {
        /// The default.
        static let large: CGFloat = 30
        /// A card's close button, small rows.
        static let medium: CGFloat = 26
        /// A sticky note's strip.
        static let small: CGFloat = 22
    }

    /// SF Symbols newer than macOS 15, each with an older one for the systems without it: it would draw nothing there.
    enum Symbol {
        static let finder = if #available(macOS 26, *) { "finder" } else { "folder" }
        static let moveToNotebook =
            if #available(macOS 26, *) { "arrow.forward.folder" } else { "arrowshape.turn.up.right" }
    }

    /// Icon tiles (DS-2.18), in points.
    enum TileSize {
        /// A card's header, a panel's title.
        static let small: CGFloat = 24
        /// A question card, an empty state.
        static let dialog: CGFloat = 40
        /// Welcome's pages.
        static let hero: CGFloat = 64
    }

    /// Card widths (DS-2.18), in points.
    enum Width {
        /// A question card.
        static let dialog: CGFloat = 340
        /// A panel card.
        static let panel: CGFloat = 420
    }

    /// Every screen's strip, in points.
    static let toolbarHeight: CGFloat = 46
    /// Fields, dropdowns and the default icon button, in points.
    static let controlHeight: CGFloat = 30
    /// A segment, in points.
    static let segmentHeight: CGFloat = 28
    /// An icon's frame in a row, in points: under the text's line, so a tall symbol never makes its row taller.
    static let rowIcon = CGSize(width: 18, height: 16)
    /// A menu panel at its narrowest, in points.
    static let menuMinWidth: CGFloat = 210
    /// A panel card with a list, in points.
    static let panelHeight: CGFloat = 520
}

// MARK: Type

/// The type scale (DS-2.4), in points: fixed sizes, since macOS has no Dynamic Type for these.
extension Font {
    /// Welcome's headlines.
    static let leafLargeTitle = Font.system(size: 30, weight: .bold, design: .rounded)
    /// Question cards, empty states.
    static let leafTitle = Font.system(size: 17, weight: .semibold, design: .rounded)
    /// Panel cards, sections.
    static let leafHeadline = Font.system(size: 15, weight: .semibold)
    /// Rows, fields, buttons (semibold), text.
    static let leafBody = Font.system(size: 14)
    /// Secondary text, bubbles, segments (semibold).
    static let leafCallout = Font.system(size: 13)
    /// Small print, menu headers, messages, dates.
    static let leafCaption = Font.system(size: 11.5, weight: .medium)
    /// The smallest labels.
    static let leafFootnote = Font.system(size: 11)
    /// Icons in rows, menus and dropdowns.
    static let leafIcon = Font.system(size: 13, weight: .semibold)
    /// Checks, chevrons and other small marks.
    static let leafMark = Font.system(size: 11, weight: .bold)
}

// MARK: The accent and the labels

/// The accent colour picked in Settings. Every view that draws it reads `choice`, so a change redraws them all.
@Observable
final class AccentModel {
    /// The one accent of the app.
    static let shared = AccentModel()

    /// The accent in use, kept in the settings.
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

    /// The accent's two colours, from the top left corner to the bottom right.
    var gradient: LinearGradient {
        LinearGradient(colors: colors, startPoint: .topLeading, endPoint: .bottomTrailing)
    }

    /// The accent's name.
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

    /// The label's name.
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
