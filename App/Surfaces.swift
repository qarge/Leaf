// SPDX-License-Identifier: PolyForm-Noncommercial-1.0.0
// Copyright (c) 2026 qarge

import SwiftUI

extension View {
    /// A glass surface: Liquid Glass on macOS 26 and later, translucent material with a thin highlight before.
    @ViewBuilder
    func glassSurface<S: Shape>(in shape: S) -> some View {
        if #available(macOS 26.0, *) {
            glassEffect(.regular, in: shape)
        } else {
            background(.ultraThinMaterial, in: shape)
                .overlay(shape.stroke(GlassFallback.highlight, lineWidth: Look.Stroke.thin))
                .shadow(color: GlassFallback.shadow, radius: GlassFallback.shadowRadius, y: GlassFallback.shadowDrop)
        }
    }

    /// A raised soft-UI surface: a matte fill with a light edge above and a soft shadow below.
    func softSurface<S: InsettableShape>(in shape: S) -> some View {
        background { RaisedFill(shape: shape) }
    }

    /// A pressed-in soft-UI surface, for tracks and text fields.
    func softInset<S: InsettableShape>(in shape: S) -> some View {
        background { InsetFill(shape: shape) }
    }
}

/// The soft UI's raised state (DESIGN_SYSTEM.md DS-2.10), drawn by this view only: `softSurface`, `SoftButtonStyle` and
/// the parts a control draws itself (a knob, a stack's cards) take it.
struct RaisedFill<S: InsettableShape>: View {
    /// The surface's shape.
    let shape: S
    /// Lifted a little more, under the pointer.
    var isLifted = false

    var body: some View {
        let shade = isLifted ? SoftShadow.lifted : SoftShadow.raised
        let light = SoftShadow.raisedLight
        shape.fill(Look.softFill)
            .shadow(color: shade.color, radius: shade.radius, x: shade.x, y: shade.y)
            .shadow(color: light.color, radius: light.radius, x: light.x, y: light.y)
            .overlay(shape.strokeBorder(Look.softLight, lineWidth: Look.Stroke.thin))
    }
}

/// The soft UI's inset state (DS-2.10), drawn by this view only: a track, a field, a pressed button. `softInset`,
/// `SoftButtonStyle` and `SoftField` take it.
struct InsetFill<S: InsettableShape>: View {
    /// The surface's shape.
    let shape: S

    var body: some View {
        shape.fill(Look.softBottom.shadow(SoftShadow.insetShade.inner).shadow(SoftShadow.insetLight.inner))
    }
}

/// The soft UI's shadows (DS-2.10), each written once: its colour, its blur radius and its offset, in points.
private struct SoftShadow {
    /// Under a raised surface.
    static let raised = SoftShadow(color: Look.softShade, radius: 3, x: 1.5, y: 2)
    /// Under a raised surface lifted under the pointer.
    static let lifted = SoftShadow(color: Look.softShade, radius: 5, x: 1.5, y: 3)
    /// The light above a raised surface, to the top left.
    static let raisedLight = SoftShadow(color: Look.softLight, radius: 2, x: -1, y: -1)
    /// Inside an inset surface: the shade from the top left.
    static let insetShade = SoftShadow(color: Look.softShade, radius: 2, x: 1, y: 1.5)
    /// Inside an inset surface: the light from the bottom right.
    static let insetLight = SoftShadow(color: Look.softLight, radius: 1.5, x: -1, y: -1)

    let color: Color
    let radius: CGFloat
    let x: CGFloat
    let y: CGFloat

    /// The same shadow drawn inside a fill.
    var inner: ShadowStyle { .inner(color: color, radius: radius, x: x, y: y) }
}

/// `glassSurface`'s own look on macOS 15, where there is no Liquid Glass: a highlight around the material and a shadow
/// of its own, part of that surface rather than tokens (DS-2.9, DS-2.11).
private enum GlassFallback {
    static let highlight = Color.white.opacity(0.28)
    static let shadow = Color.black.opacity(0.12)
    /// The shadow's blur radius and drop, in points.
    static let shadowRadius: CGFloat = 6
    static let shadowDrop: CGFloat = 2
}
