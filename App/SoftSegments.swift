// SPDX-License-Identifier: PolyForm-Noncommercial-1.0.0
// Copyright (c) 2026 qarge

import SwiftUI

/// A capsule of segments, one of which is selected. The selection follows the pointer while it is dragged across,
/// like a native segmented control. Vertical, the segments stand one under another, for choices with long labels.
struct SoftSegments<Value: Hashable>: View {
    /// One choice of the capsule.
    struct Segment {
        /// What the segment selects.
        let value: Value
        /// An SF Symbol, or nil to show the label itself.
        var systemImage: String?
        /// The segment's name.
        let label: Text
        /// What VoiceOver calls it, when the label alone does not say what a press does (Choose…, DS-3.26).
        var name: Text?
        /// The label is a name of the user's, such as a font's: it gives way first in a narrow row.
        var isName = false
        /// A segment that opens something, such as Choose…, instead of being chosen by a click or a drag. It shows as
        /// selected while `value` is the selection.
        var action: (() -> Void)?
        /// What the UI tests find it by.
        var identifier: String?
    }

    /// Between the segments and the capsule's edge, in points: the capsule is a segment and this on each side high.
    private static var inset: CGFloat { 3 }
    /// The focus ring's distance outside the capsule, in points (DS-2.1).
    private static var ringGap: CGFloat { 3 }
    /// A name of the user's, such as a font's: the width it asks for, so a narrow row can tell, and the most it takes,
    /// in points.
    private static var nameWidth: CGFloat { 110 }
    private static var nameMaxWidth: CGFloat { 170 }
    /// The capsule's coordinate space, which the segments' frames are measured in.
    private static var space: String { "segments" }
    /// Half a row's height, in points: a capsule while the segments are side by side, a rounded box when they are
    /// stacked (DS-2.3).
    private static var cornerRadius: CGFloat { (Look.segmentHeight + 2 * inset) / 2 }

    /// The current choice.
    @Binding var selection: Value
    /// The choices, from the left or from the top.
    let segments: [Segment]
    /// The label beside each symbol, not only in the tooltip.
    var showsLabels = false
    /// Side by side, or one under another.
    var axis = Axis.horizontal
    @State private var hovered: Value?
    @State private var frames: [CGRect] = []
    /// Tab reaches the segments when keyboard navigation is on; the arrow keys then choose (audit A11Y-3).
    @FocusState private var isFocused: Bool

    var body: some View {
        let layout =
            axis == .horizontal
            ? AnyLayout(HStackLayout(spacing: Look.Space.xxs))
            : AnyLayout(VStackLayout(alignment: .leading, spacing: Look.Space.xxs))
        layout {
            ForEach(segments.indices, id: \.self) { index in
                let segment = segments[index]
                let isSelected = segment.value == selection
                Group {
                    if let systemImage = segment.systemImage, showsLabels {
                        HStack(spacing: Look.Space.s) {
                            Image(systemName: systemImage).frame(width: Look.rowIcon.width)
                            segment.label
                        }
                        .padding(.leading, Look.Space.m)
                        .padding(.trailing, Look.Space.xl)
                    } else if let systemImage = segment.systemImage {
                        Image(systemName: systemImage).frame(width: Look.segmentHeight)  // a square
                    } else if segment.isName {
                        // A name of the user's, such as a font's, gives way first, cut short in the middle.
                        segment.label.lineLimit(1).truncationMode(.middle).padding(.horizontal, Look.Space.xl)
                            .frame(idealWidth: Self.nameWidth, maxWidth: Self.nameMaxWidth)
                    } else {
                        // The fixed choices stay whole.
                        segment.label.lineLimit(1).fixedSize().padding(.horizontal, Look.Space.xl)
                    }
                }
                .font(.leafCallout.weight(.semibold))
                .foregroundStyle(isSelected ? AnyShapeStyle(Look.brand) : AnyShapeStyle(Look.muted))
                // A new view each time the gradient comes or goes. With one view throughout, SwiftUI lost the text of
                // a segment once drawn in the gradient when another took it as the font's segment changed its name,
                // and the segment stayed blank until clicked (the owner's report, 2026-10-01).
                .id(isSelected)
                .frame(maxWidth: axis == .vertical ? .infinity : nil, alignment: .leading)
                .frame(height: Look.segmentHeight)
                .background {
                    if isSelected {
                        Capsule().fill(.clear).softSurface(in: Capsule())
                    } else if hovered == segment.value {
                        Capsule().fill(Look.hover)
                    }
                }
                .contentShape(Capsule())
                .onGeometryChange(for: CGRect.self) { [space = Self.space] in  // the name only: the closure is Sendable
                    $0.frame(in: .named(space))
                } action: { frame in
                    if frames.count != segments.count { frames = Array(repeating: .zero, count: segments.count) }
                    frames[index] = frame
                }
                .accessibilityAddTraits(isSelected ? [.isButton, .isSelected] : .isButton)
                .accessibilityLabel(segment.name ?? segment.label)
                .accessibilityIdentifier(segment.identifier ?? "")
                .accessibilityAction { choose(segment) }
                .help(segment.label)
                .layoutPriority(segment.isName ? -1 : 0)
            }
        }
        .padding(Self.inset)
        .softInset(in: RoundedRectangle(cornerRadius: Self.cornerRadius))
        .overlay {
            // Concentric with the capsule (DS-2.3).
            if isFocused {
                RoundedRectangle(cornerRadius: Self.cornerRadius + Self.ringGap)
                    .strokeBorder(Look.focusRing, lineWidth: Look.Stroke.ring)
                    .padding(-Self.ringGap)
            }
        }
        .focusable(interactions: .activate)
        .focused($isFocused)
        .focusEffectDisabled()
        .onKeyPress(axis == .horizontal ? .leftArrow : .upArrow) { step(-1) }
        .onKeyPress(axis == .horizontal ? .rightArrow : .downArrow) { step(1) }
        .pointerStyle(.default)
        .coordinateSpace(.named(Self.space))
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

    // MARK: Choosing

    /// The segment under a point, along the axis only: a drag that strays above or beside the capsule still chooses.
    private func segmentIndex(at point: CGPoint) -> Int? {
        frames.firstIndex {
            axis == .horizontal ? $0.minX <= point.x && point.x <= $0.maxX : $0.minY <= point.y && point.y <= $0.maxY
        }
    }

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

extension SoftSegments.Segment {
    /// A segment whose label is a string of the catalog, as most are.
    init(
        value: Value, systemImage: String? = nil, label: LocalizedStringKey, action: (() -> Void)? = nil,
        identifier: String? = nil
    ) {
        self.init(value: value, systemImage: systemImage, label: Text(label), action: action, identifier: identifier)
    }
}
