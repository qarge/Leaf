// SPDX-License-Identifier: PolyForm-Noncommercial-1.0.0
// Copyright (c) 2026 <OWNER>

import SwiftUI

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
    var isOn = false
    var size: CGFloat = 30
    var bordered = true
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            Image(systemName: systemImage)
                .font(.system(size: size * 0.43, weight: .semibold))
                .foregroundStyle(isOn ? AnyShapeStyle(.white) : AnyShapeStyle(.primary))
                .frame(width: size, height: size)
                .background {
                    if isOn { Circle().fill(Color.accentColor.gradient) }
                }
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
                        Image(systemName: systemImage).frame(width: 26)
                    } else {
                        Text(segment.label).padding(.horizontal, 10)
                    }
                }
                .font(.system(size: 12, weight: .semibold))
                .foregroundStyle(selected ? AnyShapeStyle(.white) : AnyShapeStyle(.secondary))
                .frame(height: 26)
                .background {
                    if selected {
                        Capsule().fill(Color.accentColor.gradient)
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

/// A custom menu of choices with a small header, shown in a popover.
struct ChoiceMenu<Value: Hashable>: View {
    let title: LocalizedStringKey
    let choices: [(value: Value, label: LocalizedStringKey)]
    @Binding var selection: Value
    let dismiss: () -> Void
    @State private var hovered: Value?

    var body: some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(title)
                .font(.caption.weight(.semibold))
                .foregroundStyle(.secondary)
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
                            .font(.caption.weight(.bold))
                            .opacity(choice.value == selection ? 1 : 0)
                        Text(choice.label)
                        Spacer(minLength: 0)
                    }
                    .padding(.horizontal, 10)
                    .padding(.vertical, 6)
                    .background {
                        if hovered == choice.value {
                            RoundedRectangle(cornerRadius: 7).fill(Color.accentColor.opacity(0.22))
                        }
                    }
                    .contentShape(Rectangle())
                }
                .buttonStyle(GlassButtonStyle(shape: RoundedRectangle(cornerRadius: 7)))
                .onHover { inside in hovered = inside ? choice.value : (hovered == choice.value ? nil : hovered) }
                .accessibilityAddTraits(choice.value == selection ? .isSelected : [])
            }
        }
        .padding(6)
        .frame(width: 200)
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
                Capsule().fill(.quaternary).frame(height: 6)
                Capsule().fill(Color.accentColor.gradient).frame(
                    width: max(0, fraction * (width - knob) + knob / 2), height: 6)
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
        .accessibilityElement()
        .accessibilityLabel(Text(label))
        .accessibilityValue(Text(value.formatted(.percent.precision(.fractionLength(0)))))
        .accessibilityAdjustableAction { direction in
            let step = (range.upperBound - range.lowerBound) / 20
            value = min(max(value + (direction == .increment ? step : -step), range.lowerBound), range.upperBound)
        }
    }
}
