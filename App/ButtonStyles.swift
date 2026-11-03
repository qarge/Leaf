// SPDX-License-Identifier: PolyForm-Noncommercial-1.0.0
// Copyright (c) 2026 qarge

import SwiftUI

/// How a soft control answers: it lifts a little under the pointer and presses in when clicked. `raised` draws the
/// matte surface (icon buttons, capsules); without it only the pointer highlight shows, for rows in menus.
/// `staysPressed` keeps it pressed in, e.g. while the menu it opened is showing.
struct SoftButtonStyle<S: InsettableShape>: ButtonStyle {
    let shape: S
    var raised = true
    var staysPressed = false
    /// A coloured raised surface in place of the matte one, e.g. red for Delete or the accent for a prominent
    /// button, with its own colour for the shadows. It presses in like the others, but keeps still under the pointer.
    var paint: (top: Color, bottom: Color, shade: Color)?
    /// Lit as under the pointer while the pointer is on a button laid over this one, such as a menu row's pencil.
    var lit = false

    func makeBody(configuration: Configuration) -> some View {
        Surface(
            configuration: configuration, shape: shape, raised: raised, staysPressed: staysPressed, paint: paint,
            lit: lit)
    }

    private struct Surface: View {
        let configuration: Configuration
        let shape: S
        let raised: Bool
        let staysPressed: Bool
        let paint: (top: Color, bottom: Color, shade: Color)?
        let lit: Bool
        @State private var pointed = false
        private var hovering: Bool { pointed || lit }

        var body: some View {
            let down = configuration.isPressed || staysPressed
            configuration.label
                .background {
                    if raised, let paint {
                        painted(paint, down: down)
                    } else if raised {
                        if down { InsetFill(shape: shape) } else { RaisedFill(shape: shape, isLifted: hovering) }
                    } else if down {
                        shape.fill(Color.primary.opacity(0.12))
                    } else if hovering {
                        shape.fill(Color.primary.opacity(0.06))
                    }
                }
                .brightness(hovering && !down && paint == nil ? 0.012 : 0)
                .animation(Look.Motion.hover, value: hovering)
                .animation(Look.Motion.press, value: configuration.isPressed)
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
