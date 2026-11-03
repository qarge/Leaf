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

/// A row of colour labels, the chosen one ringed, and a crossed-out one that takes the label away.
struct ColorLabelRow: View {
    let current: NoteColor?
    let choose: (NoteColor?) -> Void

    var body: some View {
        HStack(spacing: 5) {
            ForEach(NoteColor.allCases, id: \.self) { color in
                button(color.label, chosen: current == color) {
                    Circle().fill(color.swatch).frame(width: 14, height: 14)
                } action: {
                    choose(current == color ? nil : color)
                }
            }
            button("No Label", chosen: false) {
                Image(systemName: "circle.slash").font(.system(size: 14)).foregroundStyle(Look.muted)
            } action: {
                choose(nil)
            }
            .opacity(current == nil ? 0.35 : 1)
        }
    }

    private func button(
        _ label: LocalizedStringKey, chosen: Bool, @ViewBuilder content: () -> some View, action: @escaping () -> Void
    ) -> some View {
        Button(action: action) {
            content()
                .padding(4)
                .overlay { if chosen { Circle().strokeBorder(Color.primary.opacity(0.55), lineWidth: 1.5) } }
                .contentShape(Circle())
        }
        .buttonStyle(SoftButtonStyle(shape: Circle(), raised: false))
        .help(Text(label))
        .accessibilityLabel(Text(label))
        .accessibilityAddTraits(chosen ? .isSelected : [])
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

/// Round gradient swatches, one of which is chosen: raised like the other soft buttons, the chosen one ringed.
struct GradientSwatches: View {
    var body: some View {
        HStack(spacing: 8) {
            ForEach(OutlineColor.allCases, id: \.self) { color in
                let chosen = color == Accent.shared.choice
                Button {
                    Accent.shared.choice = color
                } label: {
                    Circle()
                        .fill(color.gradient)
                        .frame(width: 20, height: 20)
                        .overlay {
                            if chosen {
                                Image(systemName: "checkmark")
                                    .font(.system(size: 9, weight: .heavy))
                                    .foregroundStyle(.white)
                            }
                        }
                        .padding(4)
                        .overlay {
                            if chosen { Circle().strokeBorder(color.gradient, lineWidth: 2) }
                        }
                        .contentShape(Circle())
                }
                .buttonStyle(SoftButtonStyle(shape: Circle()))
                .pointerStyle(.default)
                .help(Text(color.label))
                .accessibilityLabel(Text(color.label))
                .accessibilityAddTraits(chosen ? .isSelected : [])
            }
        }
    }
}

/// A small rounded square in a gradient with a white symbol, like the icons in System Settings.
struct IconTile: View {
    let systemImage: String
    let colors: [Color]
    var size: CGFloat = 24

    var body: some View {
        Image(systemName: systemImage)
            .font(.system(size: size * 0.5, weight: .semibold))
            .foregroundStyle(.white)
            .frame(width: size, height: size)
            .background(
                RoundedRectangle(cornerRadius: size * 0.28)
                    .fill(LinearGradient(colors: colors, startPoint: .top, endPoint: .bottom))
            )
            .shadow(color: (colors.last ?? .clear).opacity(0.35), radius: 3, y: 1)
            .accessibilityHidden(true)
    }
}

/// A shortcut drawn as keyboard keys: "⇧⌘G" becomes ⇧ ⌘ G.
struct KeyCombo: View {
    let shortcut: String
    var size: CGFloat = 12

    var body: some View {
        HStack(spacing: 3) {
            ForEach(Array(Self.keys(of: shortcut).enumerated()), id: \.offset) { _, key in
                Text(verbatim: key)
                    .font(.system(size: size, weight: .semibold, design: .rounded))
                    // Dark on the light key, whatever colour the text around it has.
                    .foregroundStyle(Color(nsColor: .labelColor).opacity(0.85))
                    .padding(.horizontal, size * 0.5)
                    .frame(minWidth: size * 1.9, minHeight: size * 1.9)
                    .background {
                        RoundedRectangle(cornerRadius: size * 0.42)
                            .fill(Color(nsColor: .textBackgroundColor).opacity(0.92))
                            .shadow(color: .black.opacity(0.2), radius: 0, y: 1.5)
                            .overlay(
                                RoundedRectangle(cornerRadius: size * 0.42)
                                    .strokeBorder(Color.primary.opacity(0.12), lineWidth: 0.5))
                    }
            }
        }
        .accessibilityElement()
        .accessibilityAddTraits(.isStaticText)
        .accessibilityLabel(Text(verbatim: Self.spoken(shortcut)))
    }

    /// What VoiceOver says: the keys by name, "Command Shift O", not the symbols (audit A11Y-4).
    static func spoken(_ shortcut: String) -> String {
        keys(of: shortcut).map(spokenKey).joined(separator: " ")
    }

    private static func spokenKey(_ key: String) -> String {
        switch key {
        case "⌘": String(localized: "key.command", defaultValue: "Command")
        case "⌥": String(localized: "key.option", defaultValue: "Option")
        case "⌃": String(localized: "key.control", defaultValue: "Control")
        case "⇧": String(localized: "key.shift", defaultValue: "Shift")
        case "⌫": String(localized: "key.delete", defaultValue: "Delete")
        case "⌦": String(localized: "key.forward-delete", defaultValue: "Forward Delete")
        case "↩", "⏎", "Return": String(localized: "key.return", defaultValue: "Return")
        case "⎋", "Esc": String(localized: "key.escape", defaultValue: "Escape")
        case "⇥", "Tab": String(localized: "key.tab", defaultValue: "Tab")
        case "Space", "␣": String(localized: "key.space", defaultValue: "Space")
        case "←": String(localized: "key.left", defaultValue: "Left Arrow")
        case "→": String(localized: "key.right", defaultValue: "Right Arrow")
        case "↑": String(localized: "key.up", defaultValue: "Up Arrow")
        case "↓": String(localized: "key.down", defaultValue: "Down Arrow")
        case ",": String(localized: "key.comma", defaultValue: "Comma")
        case ".": String(localized: "key.period", defaultValue: "Period")
        case "/": String(localized: "key.slash", defaultValue: "Slash")
        default:
            // "⇧Tab" and the like: a modifier glued to a named key.
            if let first = key.first, "⌃⌥⇧⌘".contains(first), key.count > 1 {
                spokenKey(String(first)) + " " + spokenKey(String(key.dropFirst()))
            } else {
                key
            }
        }
    }

    /// Modifier symbols become keys of their own; the rest is one key.
    static func keys(of shortcut: String) -> [String] {
        var keys: [String] = []
        var rest = ""
        for character in shortcut {
            if "⌃⌥⇧⌘".contains(character), rest.isEmpty {
                keys.append(String(character))
            } else if character == " " {
                if !rest.isEmpty { keys.append(rest) }
                rest = ""
            } else {
                rest.append(character)
            }
        }
        if !rest.isEmpty { keys.append(rest) }
        return keys
    }
}

/// A mark beside a control whose words show in a bubble under it on a click, and go on the next click anywhere or
/// Esc (the owner's request of 2026-10-06: on hover they came late and went as soon as the pointer moved).
struct InfoMark: View {
    let systemImage: String
    let tint: AnyShapeStyle
    let words: String
    @State private var isOpen = false
    @State private var events = MenuEvents()
    @State private var button = ViewAnchor()
    @State private var bubble = ViewAnchor()

    var body: some View {
        Button {
            isOpen.toggle()
        } label: {
            // Filled while its bubble shows, as a menu's button stays pressed in while the menu is open.
            Image(systemName: isOpen && !systemImage.hasSuffix(".fill") ? systemImage + ".fill" : systemImage)
                .font(.system(size: 13))
                .foregroundStyle(tint)
                .frame(width: 16, height: 16)
                .contentShape(Circle())
        }
        .buttonStyle(.plain)
        .pointerStyle(.default)
        .background(AnchorView(anchor: button))
        .anchorPreference(key: DropdownMenus.self, value: .bounds) { bounds in
            isOpen ? [DropdownMenus.Entry(button: bounds, content: AnyView(bubbleView))] : []
        }
        .accessibilityLabel(Text(verbatim: words))
        .onChange(of: isOpen) { _, open in
            if open {
                events.start(escape: true) {
                    MenuEvents.dropdownDecision($0, inside: [bubble, button]) { isOpen = false }
                }
            } else {
                events.stop()
            }
        }
        .onDisappear {
            events.stop()
            isOpen = false
        }
        .onReceive(NotificationCenter.default.publisher(for: .sheetDidHide)) { _ in isOpen = false }
    }

    private var bubbleView: some View {
        Text(verbatim: words)
            .font(.leafCallout)
            .fixedSize(horizontal: false, vertical: true)
            .frame(width: 240, alignment: .leading)
            .padding(.horizontal, 14)
            .padding(.vertical, 10)
            .glassSurface(in: RoundedRectangle(cornerRadius: 12))
            .shadow(color: .black.opacity(0.18), radius: 12, y: 4)
            .background(AnchorView(anchor: bubble))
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

/// A row that is chosen or not: a round check, an icon and a title, like the notes to import or the places to put
/// notes back. A group whose rows are only partly chosen shows a dash.
struct RoundCheck: View {
    enum State { case all, some, none }

    let title: Text
    /// A line under the title, for a choice that needs saying what it does.
    var detail: Text?
    var icon: String?
    let state: State
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            HStack(alignment: detail == nil ? .center : .firstTextBaseline, spacing: 8) {
                Image(
                    systemName: state == .all
                        ? "checkmark.circle.fill" : state == .some ? "minus.circle.fill" : "circle"
                )
                .font(.system(size: 15))
                .foregroundStyle(state == .none ? AnyShapeStyle(Look.faint) : AnyShapeStyle(Look.accent))
                if let icon { Image(systemName: icon).foregroundStyle(Look.muted).frame(width: 16) }
                VStack(alignment: .leading, spacing: 1) {
                    title.font(.leafBody).lineLimit(1)
                    if let detail {
                        detail.font(.leafCaption).foregroundStyle(Look.muted).fixedSize(
                            horizontal: false, vertical: true)
                    }
                }
                Spacer(minLength: 0)
            }
            .padding(.horizontal, 8)
            .padding(.vertical, 5)
            .contentShape(Rectangle())
        }
        .buttonStyle(SoftButtonStyle(shape: RoundedRectangle(cornerRadius: 8), raised: false))
        .accessibilityAddTraits(state == .all ? .isSelected : [])
    }
}
