// SPDX-License-Identifier: PolyForm-Noncommercial-1.0.0
// Copyright (c) 2026 qarge

import LeafCore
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

extension Font {
    static let leafLargeTitle = Font.system(size: 30, weight: .bold, design: .rounded)
    static let leafTitle = Font.system(size: 17, weight: .semibold, design: .rounded)
    static let leafHeadline = Font.system(size: 15, weight: .semibold)
    static let leafBody = Font.system(size: 14)
    static let leafCallout = Font.system(size: 13)
    static let leafCaption = Font.system(size: 11.5, weight: .medium)
}

extension View {
    /// A glass surface: Liquid Glass on macOS 26 and later, translucent material with a thin highlight before.
    @ViewBuilder
    func glassSurface<S: Shape>(in shape: S, interactive: Bool = false) -> some View {
        if #available(macOS 26.0, *) {
            glassEffect(interactive ? .regular.interactive() : .regular, in: shape)
        } else {
            background(.ultraThinMaterial, in: shape)
                .overlay(shape.stroke(.white.opacity(0.28), lineWidth: 0.5))
                .shadow(color: .black.opacity(0.12), radius: 6, y: 2)
        }
    }
}

extension View {
    /// A raised soft-UI surface: a matte fill with a light edge above and a soft shadow below.
    func softSurface<S: InsettableShape>(in shape: S) -> some View {
        background {
            shape.fill(Look.softFill)
                .shadow(color: Look.softShade, radius: 3, x: 1.5, y: 2)
                .shadow(color: Look.softLight, radius: 2, x: -1, y: -1)
                .overlay(shape.strokeBorder(Look.softLight, lineWidth: 0.5))
        }
    }

    /// A pressed-in soft-UI surface, for tracks and text fields.
    func softInset<S: InsettableShape>(in shape: S) -> some View {
        background {
            shape.fill(
                Look.softBottom
                    .shadow(.inner(color: Look.softShade, radius: 2, x: 1, y: 1.5))
                    .shadow(.inner(color: Look.softLight, radius: 1.5, x: -1, y: -1)))
        }
    }
}

/// The strip of buttons at the top of every screen of the sheet. It is slightly translucent, ruled off from the
/// content below, and it is the handle to drag the window by.
struct SheetToolbar<Content: View>: View {
    /// A click on the strip itself, next to the buttons: it closes an open menu.
    var onBackgroundTap: (() -> Void)?
    @ViewBuilder let content: Content

    var body: some View {
        HStack(spacing: 8) { content }
            .padding(.horizontal, 12)
            // Never wider than the sheet: a toolbar that did not fit widened the whole screen, and the window centred
            // it, so the toolbar and everything under it slid past both edges. What still does not fit goes right.
            .frame(
                minWidth: 0, maxWidth: .infinity, minHeight: Look.toolbarHeight, maxHeight: Look.toolbarHeight,
                alignment: .leading
            )
            .background {
                Rectangle()
                    .fill(Color(nsColor: .textBackgroundColor).opacity(0.5))
                    .overlay(alignment: .bottom) {
                        Rectangle().fill(Color.primary.opacity(0.1)).frame(height: 1)
                    }
                    .gesture(WindowDragGesture())
                    .simultaneousGesture(TapGesture().onEnded { onBackgroundTap?() })
            }
            .allowsWindowActivationEvents(true)
    }
}

/// How a soft control answers: it lifts a little under the pointer and presses in when clicked. `raised` draws the
/// matte surface (icon buttons, capsules); without it only the pointer highlight shows, for rows in menus.
/// `isActive` keeps it pressed in, e.g. while the menu it opened is showing.
struct SoftButtonStyle<S: InsettableShape>: ButtonStyle {
    let shape: S
    var raised = true
    var isActive = false
    /// A coloured raised surface in place of the matte one, e.g. red for Delete or the accent for a prominent
    /// button, with its own colour for the shadows. It presses in like the others, but keeps still under the pointer.
    var paint: (top: Color, bottom: Color, shade: Color)?
    /// Lit as under the pointer while the pointer is on a button laid over this one, such as a menu row's pencil.
    var lit = false

    func makeBody(configuration: Configuration) -> some View {
        Surface(
            configuration: configuration, shape: shape, raised: raised, isActive: isActive, paint: paint, lit: lit)
    }

    private struct Surface: View {
        let configuration: Configuration
        let shape: S
        let raised: Bool
        let isActive: Bool
        let paint: (top: Color, bottom: Color, shade: Color)?
        let lit: Bool
        @State private var pointed = false
        private var hovering: Bool { pointed || lit }

        var body: some View {
            let down = configuration.isPressed || isActive
            configuration.label
                .background {
                    if raised, let paint {
                        painted(paint, down: down)
                    } else if raised {
                        if down {
                            shape.fill(
                                Look.softBottom
                                    .shadow(.inner(color: Look.softShade, radius: 3, x: 1.5, y: 2))
                                    .shadow(.inner(color: Look.softLight, radius: 2, x: -1, y: -1)))
                        } else {
                            shape.fill(Look.softFill)
                                .shadow(color: Look.softShade, radius: hovering ? 5 : 3, x: 1.5, y: hovering ? 3 : 2)
                                .shadow(color: Look.softLight, radius: 2, x: -1, y: -1)
                                .overlay(shape.strokeBorder(Look.softLight, lineWidth: 0.5))
                        }
                    } else if down {
                        shape.fill(Color.primary.opacity(0.12))
                    } else if hovering {
                        shape.fill(Color.primary.opacity(0.06))
                    }
                }
                .brightness(hovering && !down && paint == nil ? 0.012 : 0)
                .animation(.easeOut(duration: 0.13), value: hovering)
                .animation(.easeOut(duration: 0.08), value: configuration.isPressed)
                .onHover { pointed = $0 }
        }

        /// Raised, the colour is lit from the top with a glossy edge and casts a shadow of its own hue. Pressed in,
        /// the light turns round: a darker top shaded from inside, the lit edge at the bottom, no shadow outside.
        @ViewBuilder
        private func painted(_ paint: (top: Color, bottom: Color, shade: Color), down: Bool) -> some View {
            if down {
                shape.fill(
                    LinearGradient(colors: [paint.bottom, paint.top], startPoint: .top, endPoint: .bottom)
                        .shadow(.inner(color: paint.shade.opacity(0.75), radius: 3.5, x: 0, y: 2.5))
                        .shadow(.inner(color: .white.opacity(0.22), radius: 1, x: 0, y: -1)))
            } else {
                shape.fill(LinearGradient(colors: [paint.top, paint.bottom], startPoint: .top, endPoint: .bottom))
                    .shadow(color: paint.shade.opacity(0.35), radius: 3, y: 2)
                    .overlay(
                        shape.strokeBorder(
                            LinearGradient(
                                colors: [.white.opacity(0.5), .white.opacity(0)], startPoint: .top,
                                endPoint: .center),
                            lineWidth: 1))
            }
        }
    }
}

/// A note in the gallery answering like a soft button: it lifts a little under the pointer, and a click presses it
/// in, smaller, with its edges shaded from inside, before it opens.
struct PressInStyle: ButtonStyle {
    let cornerRadius: CGFloat

    func makeBody(configuration: Configuration) -> some View {
        Pressable(configuration: configuration, shape: RoundedRectangle(cornerRadius: cornerRadius))
    }

    private struct Pressable: View {
        let configuration: Configuration
        let shape: RoundedRectangle
        @State private var hovering = false
        @State private var width: CGFloat = 160

        /// How much wider a note grows under the pointer, in points, so a wide row of the list lifts no more than a
        /// tile of the grid (1.2% of a 160-point tile; as a share of a row's width, the row grew three times as much).
        private static let hoverGrowth: CGFloat = 2
        /// How much narrower a note gets while pressed, in points, for the same reason: 3.5% of a tile. As a share,
        /// a row of the list sank several times deeper than a tile (the owner's report of 2026-10-06).
        private static let pressDepth: CGFloat = 5.6

        var body: some View {
            let pressed = configuration.isPressed
            configuration.label
                .onGeometryChange(for: CGFloat.self) {
                    $0.size.width
                } action: {
                    width = max($0, 1)
                }
                .overlay {
                    if pressed {
                        // An inner shadow: a blurred rim, offset down and right, kept inside the shape.
                        shape.stroke(Look.softShade, lineWidth: 10)
                            .blur(radius: 6)
                            .offset(x: 1.5, y: 2.5)
                            .mask(shape)
                            .allowsHitTesting(false)
                    }
                }
                .scaleEffect(pressed ? 1 - Self.pressDepth / width : hovering ? 1 + Self.hoverGrowth / width : 1)
                .brightness(pressed ? -0.03 : 0)
                .animation(.spring(response: 0.22, dampingFraction: 0.72), value: pressed)
                .animation(.easeOut(duration: 0.15), value: hovering)
                .onHover { hovering = $0 }
        }
    }
}

/// A round button with an SF Symbol. `bordered` gives it a raised soft disc; without it only the pointer highlight
/// shows. `isActive` keeps it dimmed while what it opened is showing; a change of `bounce` makes the symbol bounce.
/// Another symbol, such as the other layout's or the sort order's, is redrawn in ink (`InkSymbol`).
struct GlassIconButton: View {
    let systemImage: String
    let label: LocalizedStringKey
    var size: CGFloat = 30
    var bordered = true
    var isActive = false
    var bounce: AnyHashable?
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            InkSymbol(systemImage)
                .font(.system(size: size * 0.45, weight: .semibold))
                .foregroundStyle(.primary.opacity(0.8))
                .symbolEffect(.bounce, value: bounce)
                .frame(width: size, height: size)
                .contentShape(Circle())
        }
        .buttonStyle(SoftButtonStyle(shape: Circle(), raised: bordered, isActive: isActive))
        .pointerStyle(.default)
        .help(Text(label))
        .accessibilityLabel(Text(label))
        .accessibilityAddTraits(isActive ? .isSelected : [])
    }
}

/// A capsule button with a text label, for actions such as "Choose…" or "Next". Prominent, it is raised in the
/// accent colour; destructive, in red.
struct GlassTextButton: View {
    let title: LocalizedStringKey
    var prominent = false
    var role: ButtonRole?
    let action: () -> Void

    private var paint: (top: Color, bottom: Color, shade: Color)? {
        if role == .destructive { return (Look.dangerTop, Look.dangerBottom, Look.dangerShade) }
        return prominent ? Accent.shared.choice.paint : nil
    }

    var body: some View {
        let paint = paint
        Button(action: action) {
            Text(title)
                .font(.leafBody.weight(.semibold))
                .foregroundStyle(paint != nil ? AnyShapeStyle(.white) : AnyShapeStyle(.primary))
                // White on the light end of a yellow accent needs a little shade to read.
                .shadow(color: paint.map { $0.shade.opacity(0.35) } ?? .clear, radius: 0.5, y: 0.5)
                .padding(.horizontal, 14)
                .padding(.vertical, 6)
                .contentShape(Capsule())
        }
        .buttonStyle(SoftButtonStyle(shape: Capsule(), paint: paint))
        .pointerStyle(.default)
    }
}

/// A soft switch: a pressed-in track with a raised knob, filled with the brand colour when on.
struct SoftToggle: View {
    @Binding var isOn: Bool
    let label: LocalizedStringKey

    var body: some View {
        Button {
            withAnimation(.spring(duration: 0.25)) { isOn.toggle() }
        } label: {
            ZStack(alignment: isOn ? .trailing : .leading) {
                Capsule().fill(isOn ? AnyShapeStyle(Look.brand) : AnyShapeStyle(Color.clear))
                    .softInset(in: Capsule())
                Circle()
                    .fill(Look.softFill)
                    .shadow(color: Look.softShade, radius: 2, x: 0.5, y: 1.5)
                    .padding(3)
            }
            .frame(width: 42, height: 24)
            .contentShape(Capsule())
        }
        .buttonStyle(SoftButtonStyle(shape: Capsule(), raised: false))
        .pointerStyle(.default)
        .accessibilityLabel(Text(label))
        .accessibilityValue(Text(isOn ? "On" : "Off"))
        .accessibilityAddTraits(.isToggle)
    }
}

/// A few lines of text in a soft, pressed-in field, such as a template. A click anywhere outside it, or Esc, lets
/// the keyboard go, so no caret is left blinking in it.
struct TextArea: View {
    @Binding var text: String
    let label: LocalizedStringKey
    var height: CGFloat = 76
    @State private var clicks: Any?
    @FocusState private var editing: Bool

    var body: some View {
        TextEditor(text: $text)
            .font(.system(size: 13, design: .monospaced))
            .scrollContentBackground(.hidden)
            .focused($editing)
            .padding(.horizontal, 8)
            .padding(.vertical, 6)
            .frame(height: height)
            .softInset(in: RoundedRectangle(cornerRadius: 10))
            .accessibilityLabel(Text(label))
            .onExitCommand { release() }
            .onChange(of: editing) { _, isEditing in isEditing ? watchClicks() : stopWatchingClicks() }
            .onDisappear(perform: stopWatchingClicks)
    }

    private func editorView() -> NSTextView? {
        guard let view = NSApp.keyWindow?.firstResponder as? NSTextView, !view.isFieldEditor else { return nil }
        return view
    }

    private func release() {
        let window = editorView()?.window
        editing = false
        window?.makeFirstResponder(nil)
    }

    /// The click goes on to whatever it was aimed at, so it also presses the button under it.
    private func watchClicks() {
        guard clicks == nil else { return }
        clicks = NSEvent.addLocalMonitorForEvents(matching: [.leftMouseDown, .rightMouseDown]) { event in
            if let area = editorView()?.enclosingScrollView,
                !area.bounds.contains(area.convert(event.locationInWindow, from: nil))
            {
                release()
            }
            return event
        }
    }

    private func stopWatchingClicks() {
        if let clicks { NSEvent.removeMonitor(clicks) }
        clicks = nil
    }
}

/// A small number field with − and + on either side, for a value such as the text size. The text can be cleared and
/// anything typed into it; it settles into the range when you press Return or click away.
struct NumberField: View {
    @Binding var value: Double
    let range: ClosedRange<Double>
    let label: LocalizedStringKey
    @State private var text = ""
    @State private var clicks: Any?
    @FocusState private var editing: Bool

    var body: some View {
        HStack(spacing: 2) {
            GlassIconButton(systemImage: "minus", label: "Smaller", size: 24, bordered: false) { step(-1) }
            TextField(label, text: $text)
                .textFieldStyle(.plain)
                .multilineTextAlignment(.center)
                .monospacedDigit()
                .frame(width: 40)
                .focused($editing)
                .onSubmit { releaseKeyboard() }
                .accessibilityLabel(Text(label))
                .accessibilityIdentifier("fontSizeField")
            GlassIconButton(systemImage: "plus", label: "Larger", size: 24, bordered: false) { step(1) }
        }
        .padding(.horizontal, 3)
        .padding(.vertical, 2)
        .softInset(in: Capsule())
        .onAppear { text = format(value) }
        .onChange(of: value) { _, new in if !editing { text = format(new) } }
        .onChange(of: editing) { _, isEditing in
            if isEditing {
                watchClicks()
            } else {
                commit()
                stopWatchingClicks()
            }
        }
        .onDisappear(perform: stopWatchingClicks)
    }

    /// Return keeps SwiftUI's focus, and AppKit then selects the whole number; a click on a button outside the
    /// field leaves the caret blinking in it. Both are the window's field editor, so the window has to let it go.
    private func releaseKeyboard() {
        let window = fieldEditor()?.window
        commit()
        editing = false
        window?.makeFirstResponder(nil)
    }

    private func fieldEditor() -> NSTextView? {
        guard let editor = NSApp.keyWindow?.firstResponder as? NSTextView, editor.isFieldEditor else { return nil }
        return editor
    }

    /// A click anywhere but inside the field ends the editing. The event goes on to whatever was clicked, so the
    /// same click also presses the button under it.
    private func watchClicks() {
        guard clicks == nil else { return }
        clicks = NSEvent.addLocalMonitorForEvents(matching: [.leftMouseDown, .rightMouseDown]) { event in
            if let editor = fieldEditor(),
                !editor.bounds.contains(editor.convert(event.locationInWindow, from: nil))
            {
                releaseKeyboard()
            }
            return event
        }
    }

    private func stopWatchingClicks() {
        if let clicks { NSEvent.removeMonitor(clicks) }
        clicks = nil
    }

    private func step(_ delta: Double) {
        value = clamped((Double(text) ?? value).rounded() + delta)
        text = format(value)
    }

    /// Takes what was typed, or puts the current value back when it is not a number.
    private func commit() {
        guard let number = Double(text.replacingOccurrences(of: ",", with: ".")) else {
            text = format(value)
            return
        }
        value = clamped(number)
        text = format(value)
    }

    private func clamped(_ number: Double) -> Double { min(max(number, range.lowerBound), range.upperBound) }
    private func format(_ number: Double) -> String { number.formatted(.number.precision(.fractionLength(0))) }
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

/// A capsule of segments, one of which is selected. The selection follows the pointer while it is dragged across,
/// like a native segmented control. Vertical, the segments stand one under another, for choices with long labels.
struct GlassSegments<Value: Hashable>: View {
    struct Segment {
        let value: Value
        /// An SF Symbol, or nil to show the label itself.
        var systemImage: String?
        let label: LocalizedStringKey
        /// A name that is not translated, such as a font's; `label` is then ignored.
        var verbatim: String?
        /// A segment that opens something, such as Choose…, instead of being chosen by a click or a drag. It shows as
        /// selected while `value` is the selection.
        var action: (() -> Void)?
        var identifier: String?

        var text: Text { verbatim.map { Text(verbatim: $0) } ?? Text(label) }
    }

    @Binding var selection: Value
    let segments: [Segment]
    /// The label beside each symbol, not only in the tooltip.
    var showsLabels = false
    var axis = Axis.horizontal
    @State private var hovered: Value?
    @State private var frames: [CGRect] = []
    /// Tab reaches the segments when keyboard navigation is on; the arrow keys then choose (audit A11Y-3).
    @FocusState private var focused: Bool

    var body: some View {
        let layout =
            axis == .horizontal
            ? AnyLayout(HStackLayout(spacing: 2)) : AnyLayout(VStackLayout(alignment: .leading, spacing: 2))
        layout {
            ForEach(segments.indices, id: \.self) { index in
                let segment = segments[index]
                let selected = segment.value == selection
                Group {
                    if let systemImage = segment.systemImage, showsLabels {
                        HStack(spacing: 6) {
                            Image(systemName: systemImage).frame(width: 18)
                            segment.text
                        }
                        .padding(.leading, 8)
                        .padding(.trailing, 12)
                    } else if let systemImage = segment.systemImage {
                        Image(systemName: systemImage).frame(width: 28)
                    } else if segment.verbatim != nil {
                        // A name of the user's, such as a font's, gives way first, cut short in the middle.
                        segment.text.lineLimit(1).truncationMode(.middle).padding(.horizontal, 11)
                            .frame(idealWidth: 110, maxWidth: 170)  // what it asks for, so a narrow row can tell
                    } else {
                        segment.text.lineLimit(1).fixedSize().padding(.horizontal, 11)  // the fixed choices stay whole
                    }
                }
                .font(.system(size: 12.5, weight: .semibold))
                .foregroundStyle(selected ? AnyShapeStyle(Look.brand) : AnyShapeStyle(Look.muted))
                // A new view each time the gradient comes or goes. With one view throughout, SwiftUI lost the text of
                // a segment once drawn in the gradient when another took it as the font's segment changed its name,
                // and the segment stayed blank until clicked (the owner's report of 2026-10-01).
                .id(selected)
                .frame(maxWidth: axis == .vertical ? .infinity : nil, alignment: .leading)
                .frame(height: 28)
                .background {
                    if selected {
                        Capsule().fill(.clear).softSurface(in: Capsule())
                    } else if hovered == segment.value {
                        Capsule().fill(.primary.opacity(0.07))
                    }
                }
                .contentShape(Capsule())
                .onGeometryChange(for: CGRect.self) { [space] in  // the name only: the closure is Sendable
                    $0.frame(in: .named(space))
                } action: { frame in
                    if frames.count != segments.count { frames = Array(repeating: .zero, count: segments.count) }
                    frames[index] = frame
                }
                .accessibilityAddTraits(selected ? [.isButton, .isSelected] : .isButton)
                .accessibilityLabel(segment.text)
                .accessibilityIdentifier(segment.identifier ?? "")
                .accessibilityAction { choose(segment) }
                .help(segment.text)
                .layoutPriority(segment.verbatim == nil ? 0 : -1)
            }
        }
        .padding(3)
        // A capsule while the segments are side by side (34 points high), a rounded box when they are stacked.
        .softInset(in: RoundedRectangle(cornerRadius: 17))
        .overlay {
            if focused {
                RoundedRectangle(cornerRadius: 20).strokeBorder(Look.accent.opacity(0.75), lineWidth: 2.5)
                    .padding(-3)
            }
        }
        .focusable(interactions: .activate)
        .focused($focused)
        .focusEffectDisabled()
        .onKeyPress(axis == .horizontal ? .leftArrow : .upArrow) { step(-1) }
        .onKeyPress(axis == .horizontal ? .rightArrow : .downArrow) { step(1) }
        .pointerStyle(.default)
        .coordinateSpace(.named(space))
        .gesture(
            DragGesture(minimumDistance: 0)
                .onChanged { drag in
                    guard let index = segmentIndex(at: drag.location) else { return }
                    hovered = segments[index].value
                    if segments[index].action == nil, selection != segments[index].value {
                        selection = segments[index].value
                    }
                }
                .onEnded { drag in
                    hovered = nil
                    if let index = segmentIndex(at: drag.location) { segments[index].action?() }
                }
        )
        .onContinuousHover { phase in
            guard case .active(let point) = phase else {
                hovered = nil
                return
            }
            hovered = segmentIndex(at: point).map { segments[$0].value }
        }
    }

    /// The segment under a point, along the axis only: a drag that strays above or beside the capsule still chooses.
    private func segmentIndex(at point: CGPoint) -> Int? {
        frames.firstIndex {
            axis == .horizontal ? $0.minX <= point.x && point.x <= $0.maxX : $0.minY <= point.y && point.y <= $0.maxY
        }
    }

    private var space: String { "segments" }

    private func choose(_ segment: Segment) {
        if let action = segment.action { action() } else { selection = segment.value }
    }

    /// The arrow keys go through the segments that are chosen, not those that open something.
    private func step(_ offset: Int) -> KeyPress.Result {
        let choices = segments.filter { $0.action == nil }
        guard let index = choices.firstIndex(where: { $0.value == selection }) else {
            if let first = choices.first { selection = first.value }
            return .handled
        }
        selection = choices[min(max(index + offset, 0), choices.count - 1)].value
        return .handled
    }
}

/// A button's face for a menu that drops from it: the choice's icon and name, and a chevron that turns over while
/// the menu is open.
struct DropdownLabel: View {
    let systemImage: String
    let title: Text
    let isOpen: Bool
    /// As wide as the menu under it, at least while there is room; in a narrow sheet it gives way: as wide as its
    /// name, then its icon alone (the name is in the menu, and VoiceOver hears it from the button).
    var width: CGFloat = 200

    var body: some View {
        // Each face fits whole or not at all: the last face is laid out in whatever room is left, and a name squeezed
        // there showed one clipped letter.
        ViewThatFits(in: .horizontal) {
            label(named: true).frame(minWidth: width, maxWidth: width + 38).fixedSize()
            label(named: true).fixedSize()
            label(named: false).fixedSize()
        }
        .contentShape(Capsule())
        .animation(.easeOut(duration: 0.15), value: isOpen)
    }

    private func label(named: Bool) -> some View {
        HStack(spacing: 8) {
            InkSymbol(systemImage)  // a new choice's icon is redrawn in ink as its name morphs into the new one
                .font(.system(size: 13, weight: .semibold))
                .foregroundStyle(Look.accent)
                .frame(width: 18)
            if named { title.font(.leafBody.weight(.semibold)).lineLimit(1).contentTransition(.interpolate) }
            Spacer(minLength: 4)
            Image(systemName: "chevron.down")
                .font(.system(size: 10, weight: .bold))
                .foregroundStyle(Look.muted)
                .rotationEffect(.degrees(isOpen ? 180 : 0))
        }
        .padding(.horizontal, 12)
        .frame(minHeight: 30)
    }
}

/// A capsule naming the current choice, with the menu of choices dropping from it, as the gallery's places do. The
/// menu is drawn by `dropdownMenus()` on the view that holds the dropdown, over everything in it, and closes like a Mac
/// menu: on a choice, on a click anywhere else, which does nothing more, or on a scroll, which goes on.
struct ChoiceDropdown<Value: Hashable>: View {
    let label: LocalizedStringKey
    let choices: [ChoiceMenu<Value>.Choice]
    @Binding var selection: Value
    @Binding var isOpen: Bool
    @State private var events = MenuEvents()
    @State private var button = ViewAnchor()
    @State private var menu = ViewAnchor()

    var body: some View {
        let current = choices.first { $0.value == selection }
        Button {
            isOpen.toggle()
        } label: {
            DropdownLabel(
                systemImage: current?.systemImage ?? "questionmark", title: Text(current?.label ?? ""),
                isOpen: isOpen)
        }
        .buttonStyle(SoftButtonStyle(shape: Capsule(), isActive: isOpen))
        .pointerStyle(.default)
        .background(AnchorView(anchor: button))
        // Not an overlay of the button: the rows and cards after it were drawn over such a menu and took its clicks,
        // and its rows took the button's name for their own (the owner's report of 2026-10-01).
        .anchorPreference(key: DropdownMenus.self, value: .bounds) { bounds in
            isOpen ? [DropdownMenus.Menu(button: bounds, content: AnyView(menuView))] : []
        }
        .help(Text(label))
        .accessibilityLabel(Text(label))
        .accessibilityValue(Text(current?.label ?? ""))
        .onChange(of: isOpen) { _, open in
            if open { events.start(escape: true, decide) } else { events.stop() }
        }
        .onDisappear {
            events.stop()
            isOpen = false
        }
        .onReceive(NotificationCenter.default.publisher(for: .sheetDidHide)) { _ in isOpen = false }
    }

    private var menuView: some View {
        ChoiceMenu(title: nil, choices: choices, selection: $selection) { isOpen = false }
            .glassSurface(in: RoundedRectangle(cornerRadius: 12))
            .shadow(color: .black.opacity(0.18), radius: 12, y: 4)
            .background(AnchorView(anchor: menu))
    }

    private func decide(_ event: MenuEvents.Event) -> Bool {
        MenuEvents.dropdownDecision(event, inside: [menu, button]) { isOpen = false }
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
            isOpen ? [DropdownMenus.Menu(button: bounds, content: AnyView(bubbleView))] : []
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

    /// How a menu, a dropdown's or a note's, comes and goes in the sheet: it drops a few points into place as it fades
    /// in, and fades out faster, so neither opening nor closing holds anything up. A move from the pointer would need
    /// the menu's own frame, which the gallery's full-size overlays do not have.
    static var menu: AnyTransition {
        .asymmetric(
            insertion: .opacity.combined(with: .offset(y: -4)).animation(.easeOut(duration: 0.14)),
            removal: .opacity.animation(.easeOut(duration: 0.1)))
    }
}

extension Notification.Name {
    /// The sheet hid: menus, bubbles and cards over its screens close, so it never comes back with one open.
    static let sheetDidHide = Notification.Name("LeafSheetDidHide")
}

/// The open dropdowns' menus, handed up to the view that draws them with `dropdownMenus()`.
struct DropdownMenus: PreferenceKey {
    struct Menu {
        let button: Anchor<CGRect>
        let content: AnyView
    }

    static let defaultValue: [Menu] = []
    static func reduce(value: inout [Menu], nextValue: () -> [Menu]) { value += nextValue() }
}

extension View {
    /// Draws the menus of the dropdowns inside this view over all of it, each centred under its button.
    func dropdownMenus() -> some View {
        overlayPreferenceValue(DropdownMenus.self, alignment: .topLeading) { menus in
            GeometryReader { proxy in
                ForEach(menus.indices, id: \.self) { index in
                    let button = proxy[menus[index].button]
                    menus[index].content
                        .fixedSize()
                        .frame(width: button.midX * 2, alignment: .top)
                        .offset(y: button.maxY + 6)
                        .transition(.menu)
                }
            }
        }
    }
}

/// A menu of choices under a small header, drawn like `ActionMenu`: an icon beside each choice, a grey highlight
/// under the pointer that deepens while pressed, and a check at the right of the chosen one.
struct ChoiceMenu<Value: Hashable>: View {
    struct Choice {
        let value: Value
        let label: LocalizedStringKey
        let systemImage: String
        /// A colour of its own for the icon, such as a label's; otherwise the accent when chosen, muted when not.
        var tint: Color?
    }

    /// A small header; none for a menu that drops from a button already naming the choice.
    let title: LocalizedStringKey?
    let choices: [Choice]
    @Binding var selection: Value
    /// At least as wide as the button it drops from.
    var minWidth: CGFloat = 210
    let dismiss: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 2) {
            if let title {
                Text(title)
                    .font(.leafCaption)
                    .foregroundStyle(Look.faint)
                    .padding(.horizontal, 10)
                    .padding(.top, 6)
                    .padding(.bottom, 2)
            }
            ForEach(choices.indices, id: \.self) { index in
                let choice = choices[index]
                ChoiceRow(
                    title: Text(choice.label), systemImage: choice.systemImage, tint: choice.tint,
                    chosen: choice.value == selection
                ) {
                    selection = choice.value
                    dismiss()
                }
            }
        }
        .padding(6)
        .frame(minWidth: minWidth)
        .fixedSize()
        .pointerStyle(.default)
    }
}

/// One row of a menu of choices: an icon, the name, and a check at the right when it is the chosen one.
struct ChoiceRow: View {
    let title: Text
    let systemImage: String
    var tint: Color?
    let chosen: Bool
    /// In place of the check, room at the right end for a button laid over the row, such as a notebook's pencil, or
    /// 0 for neither: a menu whose icons light up for the chosen row needs no check.
    var accessoryWidth: CGFloat?
    /// Lit while the pointer is on that button, so the row stays highlighted around it.
    var lit = false
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            HStack(spacing: 10) {
                Image(systemName: systemImage)
                    .font(.system(size: 13, weight: .semibold))
                    .foregroundStyle(
                        tint.map { AnyShapeStyle($0) }
                            ?? (chosen ? AnyShapeStyle(Look.accent) : AnyShapeStyle(Look.muted))
                    )
                    // Lower than the text's line, so the text alone sets the row's height: a light bulb or a hammer
                    // is up to 19 points tall, and its row grew past the others (the owner's report of 2026-10-12).
                    .frame(width: 18, height: 16)
                title.font(.leafBody).lineLimit(1)
                Spacer(minLength: 12)
                if let accessoryWidth {
                    Color.clear.frame(width: accessoryWidth, height: 1)
                } else {
                    Image(systemName: "checkmark")
                        .font(.system(size: 11, weight: .bold))
                        .foregroundStyle(Look.accent)
                        .opacity(chosen ? 1 : 0)
                }
            }
            .padding(.horizontal, 10)
            .padding(.vertical, 7)
            .contentShape(Rectangle())
        }
        .buttonStyle(SoftButtonStyle(shape: RoundedRectangle(cornerRadius: 8), raised: false, lit: lit))
        .accessibilityLabel(title)
        .accessibilityAddTraits(chosen ? .isSelected : [])
    }
}

/// A menu of actions, each with an icon: a note's right-click menu, the table's and the note's More menus. Rows light up grey under the pointer and
/// darker while pressed, like every menu in the sheet; a destructive action is red, set apart by a line.
struct ActionMenu: View {
    struct Item {
        let title: LocalizedStringKey
        let systemImage: String
        var destructive = false
        /// A line above it.
        var separated = false
        /// Shown dimmed, and does nothing: it cannot apply here.
        var disabled = false
        /// A mode that is on or off: a check at the row's end while it is on.
        var checked: Bool?
        /// Choices that unfold under it on a click, the menu staying open (Delete When Unused, the owner's choice of
        /// 2026-10-15). A choice is drawn without an icon, its title under the item's.
        var unfolds: [Item] = []
        /// A line of small print under the title, such as the day a self-deleting note goes.
        var detail: Text?
        var action: () -> Void = {}
    }

    let items: [Item]
    /// A note's colour label, chosen from a row of swatches above the actions.
    var colorLabel: (current: NoteColor?, choose: (NoteColor?) -> Void)?
    let dismiss: () -> Void
    /// The item whose choices show.
    @State private var unfolded: Int?

    var body: some View {
        VStack(alignment: .leading, spacing: 2) {
            if let colorLabel {
                ColorLabelRow(current: colorLabel.current) { color in
                    dismiss()
                    colorLabel.choose(color)
                }
                .padding(.horizontal, 6)
                .padding(.vertical, 3)
                .accessibilityIdentifier("colorLabelRow")
            }
            ForEach(items.indices, id: \.self) { index in
                let item = items[index]
                if item.separated { Divider().padding(.horizontal, 8).padding(.vertical, 3) }
                row(item, unfolded: item.unfolds.isEmpty ? nil : unfolded == index) {
                    guard item.unfolds.isEmpty else {
                        return withAnimation(.snappy(duration: 0.2)) { unfolded = unfolded == index ? nil : index }
                    }
                    dismiss()
                    item.action()
                }
                if unfolded == index {
                    ForEach(item.unfolds.indices, id: \.self) { choice in
                        row(item.unfolds[choice], indented: true) {
                            dismiss()
                            item.unfolds[choice].action()
                        }
                    }
                }
            }
        }
        .padding(6)
        .frame(minWidth: 210)
        .fixedSize()
        .pointerStyle(.default)
    }

    /// - Parameters:
    ///   - unfolded: for an item with choices, whether they show (its chevron points down); nil for any other item.
    ///   - indented: a choice under its item: no icon, its title under the item's.
    private func row(_ item: Item, unfolded: Bool? = nil, indented: Bool = false, action: @escaping () -> Void)
        -> some View
    {
        Button(action: action) {
            HStack(spacing: 10) {
                if indented {
                    Color.clear.frame(width: 18, height: 16)
                } else {
                    Image(systemName: item.systemImage)
                        .font(.system(size: 13, weight: .semibold))
                        .foregroundStyle(item.destructive ? AnyShapeStyle(.red) : AnyShapeStyle(Look.muted))
                        .frame(width: 18, height: 16)  // as in `ChoiceRow`: the pin is taller than the text
                }
                VStack(alignment: .leading, spacing: 1) {
                    Text(item.title)
                        .font(.leafBody)
                        .foregroundStyle(item.destructive ? AnyShapeStyle(.red) : AnyShapeStyle(.primary))
                    if let detail = item.detail { detail.font(.leafCaption).foregroundStyle(Look.muted) }
                }
                Spacer(minLength: 0)
                if let unfolded {
                    // Redrawn in ink, never turned: icons do not move (the owner's rule of 2026-10-13).
                    InkSymbol(unfolded ? "chevron.down" : "chevron.right")
                        .font(.system(size: 10, weight: .bold))
                        .foregroundStyle(Look.muted)
                } else if item.checked == true {
                    Image(systemName: "checkmark")
                        .font(.system(size: 11, weight: .bold))
                        .foregroundStyle(Look.accent)
                }
            }
            .padding(.horizontal, 10)
            .padding(.vertical, 7)
            .contentShape(Rectangle())
        }
        .buttonStyle(SoftButtonStyle(shape: RoundedRectangle(cornerRadius: 8), raised: false))
        .disabled(item.disabled)
        .opacity(item.disabled ? 0.4 : 1)
        .accessibilityLabel(Text(item.title))
        .accessibilityValue(spokenValue(of: item, unfolded: unfolded))
        .accessibilityIdentifier("noteMenuItem")
    }

    /// On or Off for a mode; for an item with choices, whether they show, as its chevron does; then the small print.
    private func spokenValue(of item: Item, unfolded: Bool?) -> Text {
        if let checked = item.checked { return Text(checked ? "On" : "Off") }
        guard let unfolded else { return item.detail ?? Text(verbatim: "") }
        let state = Text(unfolded ? "Expanded" : "Collapsed")
        return item.detail.map { state + Text(verbatim: ", ") + $0 } ?? state
    }
}

/// A glass track with a round knob, dragged or clicked to set a value.
struct GlassSlider: View {
    @Binding var value: Double
    var range: ClosedRange<Double> = 0...1
    let label: LocalizedStringKey

    private let knob: CGFloat = 18

    var body: some View {
        GeometryReader { geometry in
            let width = geometry.size.width
            let fraction = (value - range.lowerBound) / (range.upperBound - range.lowerBound)
            ZStack(alignment: .leading) {
                Capsule().fill(.clear).frame(height: 8).softInset(in: Capsule())
                Capsule().fill(Look.brand).frame(width: max(0, fraction * (width - knob) + knob / 2), height: 8)
                Circle()
                    .fill(Look.softFill)
                    .shadow(color: Look.softShade, radius: 2.5, x: 1, y: 1.5)
                    .shadow(color: Look.softLight, radius: 1.5, x: -1, y: -1)
                    .frame(width: knob, height: knob)
                    .offset(x: fraction * (width - knob))
            }
            .frame(height: knob)
            .contentShape(Rectangle())
            .gesture(
                DragGesture(minimumDistance: 0).onChanged { drag in
                    let position = min(max(drag.location.x - knob / 2, 0), width - knob) / (width - knob)
                    value = range.lowerBound + position * (range.upperBound - range.lowerBound)
                })
        }
        .frame(height: knob)
        .pointerStyle(.default)
        // VoiceOver gets a system slider in its place: the drawn one reached it as an unknown element, with no value
        // and nothing to move.
        .accessibilityRepresentation {
            Slider(value: $value, in: range, step: (range.upperBound - range.lowerBound) / 20) { Text(label) }
                .accessibilityValue(Text(value.formatted(.percent.precision(.fractionLength(0)))))
        }
    }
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

/// Holds a SwiftUI view's AppKit view, found by `AnchorView`, to turn a click's window position into its
/// coordinates.
final class ViewAnchor {
    weak var view: NSView?
}

struct AnchorView: NSViewRepresentable {
    let anchor: ViewAnchor

    func makeNSView(context: Context) -> NSView {
        let view = PassThroughView()
        anchor.view = view
        return view
    }

    func updateNSView(_ view: NSView, context: Context) { anchor.view = view }

    private final class PassThroughView: NSView {
        override var isFlipped: Bool { true }  // top-left origin, like SwiftUI
        override func hitTest(_ point: NSPoint) -> NSView? { nil }
    }
}

/// Watches the sheet's clicks and scrolls while a menu is open (see `GalleryView.menuEvent`). A local monitor sees each
/// event before any view does, so a right-click can close one menu and still open the next.
final class MenuEvents {
    /// The facts of an event that the decision needs; the event itself stays on its own path.
    struct Event {
        let type: NSEvent.EventType
        let locationInWindow: NSPoint
        let windowNumber: Int
        let isSecondary: Bool
        /// Esc, when the monitor watches the keys too.
        let isEscape: Bool
    }

    /// Measured as the menu is laid out; kept out of SwiftUI's state, so it never redraws the gallery.
    var menuSize = CGSize.zero
    private var monitor: Any?

    /// `escape` also hands over Esc, for a menu whose view never holds the keyboard.
    func start(escape: Bool = false, _ decide: @escaping @MainActor (Event) -> Bool) {
        stop()
        let clicks: NSEvent.EventTypeMask = [.leftMouseDown, .rightMouseDown, .otherMouseDown, .scrollWheel]
        monitor = NSEvent.addLocalMonitorForEvents(matching: escape ? clicks.union(.keyDown) : clicks) { event in
            if event.type == .keyDown, event.keyCode != 53 { return event }  // only Esc
            let facts = Event(
                type: event.type, locationInWindow: event.locationInWindow, windowNumber: event.windowNumber,
                isSecondary: event.type == .rightMouseDown
                    || (event.type == .leftMouseDown && event.modifierFlags.contains(.control)),
                isEscape: event.type == .keyDown)
            let goesOn = MainActor.assumeIsolated { decide(facts) }
            return goesOn ? event : nil
        }
    }

    func stop() {
        if let monitor { NSEvent.removeMonitor(monitor) }
        monitor = nil
    }

    /// The answer for a menu or a bubble dropping from a button: clicks on it and on the button go on; anything else,
    /// or Esc, closes it, and only a scroll or a right-click goes on after that.
    static func dropdownDecision(_ event: Event, inside anchors: [ViewAnchor], close: () -> Void) -> Bool {
        if event.isEscape {
            close()
            return false
        }
        for anchor in anchors {
            guard let view = anchor.view, view.window?.windowNumber == event.windowNumber else { continue }
            if view.bounds.contains(view.convert(event.locationInWindow, from: nil)) { return true }
        }
        close()
        return event.type == .scrollWheel || event.isSecondary
    }
}
