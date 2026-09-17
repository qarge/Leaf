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

/// A round glass button with an SF Symbol, used for the sheet's toolbars.
struct GlassIconButton: View {
    let systemImage: String
    let label: LocalizedStringKey
    var isOn = false
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            Image(systemName: systemImage)
                .font(.system(size: 13, weight: .semibold))
                .foregroundStyle(isOn ? AnyShapeStyle(.white) : AnyShapeStyle(.primary))
                .frame(width: 30, height: 30)
                .background {
                    if isOn { Circle().fill(Color.accentColor.gradient) }
                }
                .contentShape(Circle())
        }
        .buttonStyle(.plain)
        .glassSurface(in: Circle(), interactive: true)
        .help(Text(label))
        .accessibilityLabel(Text(label))
    }
}

/// A capsule of round icon segments, one of which is selected.
struct GlassSegments<Value: Hashable>: View {
    struct Segment {
        let value: Value
        /// An SF Symbol, or nil to show the label itself.
        var systemImage: String?
        let label: LocalizedStringKey
    }

    @Binding var selection: Value
    let segments: [Segment]

    var body: some View {
        HStack(spacing: 2) {
            ForEach(segments.indices, id: \.self) { index in
                let segment = segments[index]
                let selected = segment.value == selection
                Button {
                    selection = segment.value
                } label: {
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
                        if selected { Capsule().fill(Color.accentColor.gradient) }
                    }
                    .contentShape(Capsule())
                }
                .buttonStyle(.plain)
                .help(Text(segment.label))
                .accessibilityLabel(Text(segment.label))
                .accessibilityAddTraits(selected ? .isSelected : [])
            }
        }
        .padding(2)
        .glassSurface(in: Capsule())
    }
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
                .buttonStyle(.plain)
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
