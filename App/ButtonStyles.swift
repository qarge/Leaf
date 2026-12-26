// SPDX-License-Identifier: PolyForm-Noncommercial-1.0.0
// Copyright (c) 2026 qarge

import SwiftUI

/// How a soft control answers: it lifts a little under the pointer and presses in when clicked. `isRaised` draws
/// the matte surface (icon buttons, capsules); without it only the pointer highlight shows, for rows in menus.
/// `staysPressed` keeps it pressed in, e.g. while the menu it opened is showing. Disabled, it is dimmed (DS-2.5).
struct SoftButtonStyle<S: InsettableShape>: ButtonStyle {
    private struct Surface: View {
        /// How much brighter a matte control gets under the pointer, as SwiftUI's brightness change (DS-3.1).
        private static var hoverBrightness: Double { 0.012 }

        @Environment(\.isEnabled) private var isEnabled
        let configuration: Configuration
        let shape: S
        let isRaised: Bool
        let staysPressed: Bool
        let paint: (top: Color, bottom: Color, shade: Color)?
        let isLit: Bool
        @State private var isHovered = false

        var body: some View {
            let isDown = configuration.isPressed || staysPressed
            configuration.label
                .background {
                    if isRaised, let paint {
                        PaintedFill(shape: shape, paint: paint, isDown: isDown)
                    } else if isRaised {
                        if isDown {
                            InsetFill(shape: shape)
                        } else {
                            RaisedFill(shape: shape, isLifted: looksHovered)
                        }
                    } else if isDown {
                        shape.fill(Look.pressed)
                    } else if looksHovered {
                        shape.fill(Look.hover)
                    }
                }
                .brightness(looksHovered && !isDown && paint == nil ? Self.hoverBrightness : 0)
                .opacity(isEnabled ? 1 : Look.disabled)
                .animation(Look.Motion.hover, value: looksHovered)
                .animation(Look.Motion.press, value: configuration.isPressed)
                .onHover { isHovered = $0 }
        }

        /// Under the pointer, or lit as if it were.
        private var looksHovered: Bool { isHovered || isLit }
    }

    /// A painted surface, part of this style (DS-2.10). Raised, the colour is lit from the top with a glossy edge and
    /// casts a shadow of its own hue. Pressed in, the light turns round: a darker top shaded from inside, the lit edge
    /// at the bottom, no shadow outside.
    private struct PaintedFill: View {
        /// Raised: the shadow in the paint's shade, as its opacity, its blur radius and its drop, in points.
        private static var shadow: (opacity: Double, radius: CGFloat, y: CGFloat) { (0.35, 3, 2) }
        /// Raised: the glossy edge's white at the top, fading to nothing by the middle.
        private static var gloss: Color { .white.opacity(0.5) }
        /// Raised: the glossy edge's width, in points.
        private static var glossWidth: CGFloat { 1 }
        /// Pressed in: the shade inside, as an opacity of the paint's shade, its blur radius and its drop, in points.
        private static var innerShade: (opacity: Double, radius: CGFloat, y: CGFloat) { (0.75, 3.5, 2.5) }
        /// Pressed in: the lit edge at the bottom, its blur radius and its rise, in points.
        private static var innerLight: (color: Color, radius: CGFloat, y: CGFloat) { (.white.opacity(0.22), 1, -1) }

        let shape: S
        let paint: (top: Color, bottom: Color, shade: Color)
        let isDown: Bool

        var body: some View {
            if isDown {
                shape.fill(
                    LinearGradient(colors: [paint.bottom, paint.top], startPoint: .top, endPoint: .bottom)
                        .shadow(
                            .inner(
                                color: paint.shade.opacity(Self.innerShade.opacity), radius: Self.innerShade.radius,
                                x: 0, y: Self.innerShade.y)
                        )
                        .shadow(
                            .inner(
                                color: Self.innerLight.color, radius: Self.innerLight.radius, x: 0,
                                y: Self.innerLight.y)))
            } else {
                shape.fill(LinearGradient(colors: [paint.top, paint.bottom], startPoint: .top, endPoint: .bottom))
                    .shadow(
                        color: paint.shade.opacity(Self.shadow.opacity), radius: Self.shadow.radius, y: Self.shadow.y
                    )
                    .overlay(
                        shape.strokeBorder(
                            LinearGradient(
                                colors: [Self.gloss, Self.gloss.opacity(0)], startPoint: .top, endPoint: .center),
                            lineWidth: Self.glossWidth))
            }
        }
    }

    /// The surface's shape, which is also what takes the click.
    let shape: S
    /// Draws the matte surface; without it only the pointer highlight shows.
    var isRaised = true
    /// Keeps the button pressed in, as while the menu it opened shows.
    var staysPressed = false
    /// A coloured raised surface in place of the matte one, e.g. red for Delete or the accent for a prominent
    /// button, with its own colour for the shadows. It presses in like the others, but keeps still under the pointer.
    var paint: (top: Color, bottom: Color, shade: Color)?
    /// Lit as under the pointer while the pointer is on a button laid over this one, such as a menu row's pencil.
    var isLit = false

    func makeBody(configuration: Configuration) -> some View {
        Surface(
            configuration: configuration, shape: shape, isRaised: isRaised, staysPressed: staysPressed, paint: paint,
            isLit: isLit)
    }
}

/// A note in the gallery answering like a soft button: it lifts a little under the pointer, and a click presses it
/// in, smaller, with its edges shaded from inside, before it opens.
struct PressInStyle: ButtonStyle {
    private struct Pressable: View {
        /// How much wider a note grows under the pointer, in points, so a wide row of the list lifts no more than a
        /// tile of the grid (1.2% of a 160-point tile; as a share of a row's width, the row grew three times as much).
        private static let hoverGrowth: CGFloat = 2
        /// How much narrower a note gets while pressed, in points, for the same reason: 3.5% of a tile. As a share,
        /// a row of the list sank several times deeper than a tile (the owner's report, 2026-10-06).
        private static let pressDepth: CGFloat = 5.6
        /// How much darker a note gets while pressed, as SwiftUI's brightness change (−1 to 1).
        private static let pressedBrightness = -0.03
        /// The inner shadow's rim: a stroke this wide, in points, blurred and kept inside the shape.
        private static let rimWidth: CGFloat = 10
        /// The rim's blur radius, in points.
        private static let rimBlur: CGFloat = 6
        /// How far the rim is moved down and right, in points.
        private static let rimOffset = CGSize(width: 1.5, height: 2.5)

        let configuration: Configuration
        let shape: RoundedRectangle
        @State private var isHovered = false
        @State private var width = GalleryView.tileSide

        var body: some View {
            let isPressed = configuration.isPressed
            configuration.label
                .onGeometryChange(for: CGFloat.self) {
                    $0.size.width
                } action: {
                    width = max($0, 1)
                }
                .overlay {
                    if isPressed {
                        // An inner shadow: a blurred rim, offset down and right, kept inside the shape.
                        shape.stroke(Look.softShade, lineWidth: Self.rimWidth)
                            .blur(radius: Self.rimBlur)
                            .offset(Self.rimOffset)
                            .mask(shape)
                            .allowsHitTesting(false)
                    }
                }
                .scaleEffect(isPressed ? 1 - Self.pressDepth / width : isHovered ? 1 + Self.hoverGrowth / width : 1)
                .brightness(isPressed ? Self.pressedBrightness : 0)
                .animation(Look.Motion.press, value: isPressed)
                .animation(Look.Motion.hover, value: isHovered)
                .onHover { isHovered = $0 }
        }
    }

    /// The corner of the tile or row that is pressed, in points.
    let cornerRadius: CGFloat

    func makeBody(configuration: Configuration) -> some View {
        Pressable(configuration: configuration, shape: RoundedRectangle(cornerRadius: cornerRadius))
    }
}
