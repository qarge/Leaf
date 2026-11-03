// SPDX-License-Identifier: PolyForm-Noncommercial-1.0.0
// Copyright (c) 2026 qarge

import SwiftUI

/// A capsule of segments, one of which is selected. The selection follows the pointer while it is dragged across,
/// like a native segmented control. Vertical, the segments stand one under another, for choices with long labels.
struct SoftSegments<Value: Hashable>: View {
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
