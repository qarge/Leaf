// SPDX-License-Identifier: PolyForm-Noncommercial-1.0.0
// Copyright (c) 2026 qarge

import SwiftUI

extension View {
    /// A glass surface: Liquid Glass on macOS 26 and later, translucent material with a thin highlight before.
    @ViewBuilder
    func glassSurface<S: Shape>(in shape: S, interactive: Bool = false) -> some View {
        if #available(macOS 26.0, *) {
            glassEffect(interactive ? .regular.interactive() : .regular, in: shape)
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

/// The soft UI's raised state (DESIGN_SYSTEM.md DS-2.10), drawn by this view only: `softSurface` and `SoftButtonStyle`
/// take it.
struct RaisedFill<S: InsettableShape>: View {
    let shape: S
    /// Lifted a little more, under the pointer.
    var isLifted = false

    var body: some View {
        shape.fill(Look.softFill)
            .shadow(color: Look.softShade, radius: isLifted ? 5 : 3, x: 1.5, y: isLifted ? 3 : 2)
            .shadow(color: Look.softLight, radius: 2, x: -1, y: -1)
            .overlay(shape.strokeBorder(Look.softLight, lineWidth: 0.5))
    }
}

/// The soft UI's inset state (DS-2.10), drawn by this view only: a track, a field, a pressed button. `softInset` and
/// `SoftButtonStyle` take it.
struct InsetFill<S: InsettableShape>: View {
    let shape: S

    var body: some View {
        shape.fill(
            Look.softBottom
                .shadow(.inner(color: Look.softShade, radius: 2, x: 1, y: 1.5))
                .shadow(.inner(color: Look.softLight, radius: 1.5, x: -1, y: -1)))
    }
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
