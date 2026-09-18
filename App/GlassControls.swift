// SPDX-License-Identifier: PolyForm-Noncommercial-1.0.0
// Copyright (c) 2026 <OWNER>

import SwiftUI

/// Leaf's look in one place: the brand gradient, text tones and the toolbar height.
enum Look {
    static let mint = Color(red: 0.16, green: 0.80, blue: 0.56)
    static let teal = Color(red: 0.05, green: 0.60, blue: 0.86)
    /// Mint to teal: selections, the slider track, the leaf mark.
    static let brand = LinearGradient(colors: [mint, teal], startPoint: .topLeading, endPoint: .bottomTrailing)
    /// Text tones. The system's secondary and tertiary read washed out on glass, so these are stronger.
    static let muted = Color.primary.opacity(0.68)
    static let faint = Color.primary.opacity(0.5)
    static let toolbarHeight: CGFloat = 46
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

/// The strip of buttons at the top of every screen of the sheet. It is slightly translucent, ruled off from the
/// content below, and it is the handle to drag the window by.
struct SheetToolbar<Content: View>: View {
    @ViewBuilder let content: Content

    var body: some View {
        HStack(spacing: 8) { content }
            .padding(.horizontal, 12)
            .frame(maxWidth: .infinity, minHeight: Look.toolbarHeight, maxHeight: Look.toolbarHeight)
            .background {
                Rectangle()
                    .fill(Color(nsColor: .textBackgroundColor).opacity(0.5))
                    .overlay(alignment: .bottom) {
                        Rectangle().fill(Color.primary.opacity(0.1)).frame(height: 1)
                    }
                    .gesture(WindowDragGesture())
            }
            .allowsWindowActivationEvents(true)
    }
}

/// Dims a control under the pointer, and dims it more while it is pressed — the way most Mac apps answer a click.
struct GlassButtonStyle<S: Shape>: ButtonStyle {
    let shape: S

    func makeBody(configuration: Configuration) -> some View {
        Dimmed(configuration: configuration, shape: shape)
    }

    private struct Dimmed: View {
        let configuration: Configuration
        let shape: S
        @State private var hovering = false

        var body: some View {
            configuration.label
                .overlay(
                    shape
                        .fill(Color.primary.opacity(configuration.isPressed ? 0.26 : hovering ? 0.12 : 0))
                        .allowsHitTesting(false)
                )
                .onHover { hovering = $0 }
                .animation(.easeOut(duration: 0.1), value: hovering)
                .animation(.easeOut(duration: 0.06), value: configuration.isPressed)
        }
    }
}

/// A round button with an SF Symbol. `bordered` gives it the glass disc; without it only the pointer highlight shows.
struct GlassIconButton: View {
    let systemImage: String
    let label: LocalizedStringKey
    var size: CGFloat = 30
    var bordered = true
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            Image(systemName: systemImage)
                .font(.system(size: size * 0.45, weight: .semibold))
                .foregroundStyle(.primary)
                .contentTransition(.symbolEffect(.replace))
                .frame(width: size, height: size)
                .contentShape(Circle())
        }
        .buttonStyle(GlassButtonStyle(shape: Circle()))
        .modifier(Bordered(bordered: bordered))
        .pointerStyle(.default)
        .help(Text(label))
        .accessibilityLabel(Text(label))
    }

    private struct Bordered: ViewModifier {
        let bordered: Bool

        func body(content: Content) -> some View {
            if bordered {
                content.glassSurface(in: Circle(), interactive: true)
            } else {
                content
            }
        }
    }
}

/// A capsule button with a text label, for actions such as "Choose…" or "Next".
struct GlassTextButton: View {
    let title: LocalizedStringKey
    var prominent = false
    var role: ButtonRole?
    let action: () -> Void

    private var filled: Bool { prominent || role == .destructive }

    var body: some View {
        Button(action: action) {
            Text(title)
                .font(.leafBody.weight(.semibold))
                .foregroundStyle(filled ? AnyShapeStyle(.white) : AnyShapeStyle(.primary))
                .padding(.horizontal, filled ? 22 : 14)
                .padding(.vertical, filled ? 9 : 6)
                .background {
                    if role == .destructive {
                        Capsule().fill(
                            LinearGradient(colors: [.red, .pink], startPoint: .leading, endPoint: .trailing))
                    } else if prominent {
                        Capsule().fill(Look.brand)
                    }
                }
                .contentShape(Capsule())
        }
        .buttonStyle(GlassButtonStyle(shape: Capsule()))
        .glassSurface(in: Capsule(), interactive: true)
        .pointerStyle(.default)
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

/// A shortcut drawn as keyboard keys: "⇧⌘Space" becomes ⇧ ⌘ Space.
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
        .accessibilityLabel(Text(verbatim: shortcut))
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
/// like a native segmented control.
struct GlassSegments<Value: Hashable>: View {
    struct Segment {
        let value: Value
        /// An SF Symbol, or nil to show the label itself.
        var systemImage: String?
        let label: LocalizedStringKey
    }

    @Binding var selection: Value
    let segments: [Segment]
    @State private var hovered: Value?
    @State private var frames: [CGRect] = []

    var body: some View {
        HStack(spacing: 2) {
            ForEach(segments.indices, id: \.self) { index in
                let segment = segments[index]
                let selected = segment.value == selection
                Group {
                    if let systemImage = segment.systemImage {
                        Image(systemName: systemImage).frame(width: 28)
                    } else {
                        Text(segment.label).padding(.horizontal, 11)
                    }
                }
                .font(.system(size: 12.5, weight: .semibold))
                .foregroundStyle(selected ? AnyShapeStyle(.white) : AnyShapeStyle(Look.muted))
                .frame(height: 28)
                .background {
                    if selected {
                        Capsule().fill(Look.brand)
                    } else if hovered == segment.value {
                        Capsule().fill(.primary.opacity(0.10))
                    }
                }
                .contentShape(Capsule())
                .onGeometryChange(for: CGRect.self) {
                    $0.frame(in: .named(space))
                } action: { frame in
                    if frames.count != segments.count { frames = Array(repeating: .zero, count: segments.count) }
                    frames[index] = frame
                }
                .accessibilityAddTraits(selected ? [.isButton, .isSelected] : .isButton)
                .accessibilityLabel(Text(segment.label))
                .accessibilityAction { selection = segment.value }
                .help(Text(segment.label))
            }
        }
        .padding(2)
        .glassSurface(in: Capsule())
        .pointerStyle(.default)
        .coordinateSpace(.named(space))
        .gesture(
            DragGesture(minimumDistance: 0)
                .onChanged { drag in
                    guard
                        let index = frames.firstIndex(where: {
                            $0.minX <= drag.location.x && drag.location.x <= $0.maxX
                        })
                    else { return }
                    hovered = segments[index].value
                    if selection != segments[index].value { selection = segments[index].value }
                }
                .onEnded { _ in hovered = nil }
        )
        .onContinuousHover { phase in
            guard case .active(let point) = phase else {
                hovered = nil
                return
            }
            hovered = frames.firstIndex { $0.minX <= point.x && point.x <= $0.maxX }.map { segments[$0].value }
        }
    }

    private var space: String { "segments" }
}

/// A custom menu of choices with a small header.
struct ChoiceMenu<Value: Hashable>: View {
    let title: LocalizedStringKey
    let choices: [(value: Value, label: LocalizedStringKey)]
    @Binding var selection: Value
    let dismiss: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(title)
                .font(.leafCaption)
                .foregroundStyle(Look.faint)
                .padding(.horizontal, 10)
                .padding(.top, 6)
                .padding(.bottom, 2)
            ForEach(choices.indices, id: \.self) { index in
                let choice = choices[index]
                Button {
                    selection = choice.value
                    dismiss()
                } label: {
                    HStack(spacing: 8) {
                        Image(systemName: "checkmark")
                            .font(.system(size: 11, weight: .bold))
                            .foregroundStyle(Look.teal)
                            .opacity(choice.value == selection ? 1 : 0)
                        Text(choice.label).font(.leafBody)
                        Spacer(minLength: 0)
                    }
                    .padding(.horizontal, 10)
                    .padding(.vertical, 7)
                    .contentShape(Rectangle())
                }
                .buttonStyle(GlassButtonStyle(shape: RoundedRectangle(cornerRadius: 8)))
                .accessibilityAddTraits(choice.value == selection ? .isSelected : [])
            }
        }
        .padding(6)
        .frame(width: 210)
        .pointerStyle(.default)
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
                Capsule().fill(.primary.opacity(0.12)).frame(height: 6)
                Capsule().fill(Look.brand).frame(width: max(0, fraction * (width - knob) + knob / 2), height: 6)
                Circle()
                    .fill(.white)
                    .shadow(color: .black.opacity(0.25), radius: 2, y: 1)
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
        .accessibilityElement()
        .accessibilityLabel(Text(label))
        .accessibilityValue(Text(value.formatted(.percent.precision(.fractionLength(0)))))
        .accessibilityAdjustableAction { direction in
            let step = (range.upperBound - range.lowerBound) / 20
            value = min(max(value + (direction == .increment ? step : -step), range.lowerBound), range.upperBound)
        }
    }
}
