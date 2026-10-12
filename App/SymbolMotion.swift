// SPDX-License-Identifier: PolyForm-Noncommercial-1.0.0
// Copyright (c) 2026 qarge

import SwiftUI

extension View {
    /// Plays the icon's own short motion each time `trigger` changes while `active`: a notebook's icon as it is picked
    /// or its notebook shown, a place's as it is switched to, the sort order's and the filter's as they are chosen.
    /// Only the drawing moves, so nothing around the icon is laid out again. An icon without a motion of its own
    /// bounces; with Reduce Motion on, none plays.
    func symbolMotion(_ symbol: String, trigger: some Equatable, active: Bool = true) -> some View {
        modifier(SymbolMotion(symbol: symbol, trigger: trigger, active: active))
    }
}

extension ContentTransition {
    /// An icon giving way to the one just chosen: quickly down and up, so the new icon's own motion is what shows.
    /// The plain replace draws the old icon off and the new one on in macOS 26, and the new one came half a second
    /// after its name.
    static var chosenSymbol: ContentTransition { .symbolEffect(.replace.downUp.wholeSymbol) }
}

private struct SymbolMotion<Trigger: Equatable>: ViewModifier {
    let symbol: String
    let trigger: Trigger
    let active: Bool
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    /// How many times each kind has played. Each built-in effect plays when its own count changes, so one never sets
    /// off another, and the modifiers stay the same whatever the icon: a symbol swapped for another still morphs.
    @State private var plays: [Motion.Kind: Int] = [:]
    /// The icon whose motion plays, kept so that an icon changing during it never reads another's steps.
    @State private var playing = ""

    func body(content: Content) -> some View {
        let motion = Motion.of(playing)
        content
            .symbolEffect(.bounce, value: plays[.bounce, default: 0])
            .symbolEffect(.bounce.up.byLayer, value: plays[.lift, default: 0])
            .symbolEffect(.bounce.down.byLayer, value: plays[.drop, default: 0])
            .symbolEffect(.wiggle.forward, value: plays[.wiggle, default: 0])
            .phaseAnimator(motion.steps.indices, trigger: plays[.steps, default: 0]) { view, step in
                view.posed(motion.steps.indices.contains(step) ? motion.steps[step].pose : Pose(), in: motion)
            } animation: { step in
                motion.steps.indices.contains(step) ? motion.steps[step].animation : nil
            }
            .onChange(of: trigger) {
                guard active, !reduceMotion else { return }
                playing = symbol
                plays[Motion.of(symbol).kind, default: 0] += 1
            }
    }
}

/// Where a moving icon is at one step: moved, turned in the plane or about an axis (`Motion.axis`), grown, squashed
/// or stretched upright, faded, glowing in its own colour.
private struct Pose {
    var x: CGFloat = 0
    var y: CGFloat = 0
    var angle: Double = 0
    var scale: CGFloat = 1
    var stretch: CGFloat = 1
    var flip: Double = 0
    var opacity: Double = 1
    var glow: Double = 0
}

extension View {
    fileprivate func posed(_ pose: Pose, in motion: Motion) -> some View {
        background { blur(radius: 3).opacity(pose.glow).accessibilityHidden(true) }
            .scaleEffect(x: pose.scale, y: pose.scale * pose.stretch, anchor: motion.anchor)
            .rotation3DEffect(.degrees(pose.flip), axis: motion.axis, anchor: motion.anchor, perspective: 0.4)
            .rotationEffect(.degrees(pose.angle), anchor: motion.anchor)
            .offset(x: pose.x, y: pose.y)
            .opacity(pose.opacity)
    }
}

/// One icon's motion: one of SF Symbols' own effects, or steps of Leaf's from rest back to rest.
private struct Motion {
    enum Kind { case bounce, lift, drop, wiggle, steps }

    struct Step {
        let pose: Pose
        /// How the icon gets to this step; nil jumps, for a step that looks the same as the one before it.
        let animation: Animation?
    }

    var kind = Kind.steps
    /// At rest first and last; the last step's animation brings the icon back.
    var steps = [Step(pose: Pose(), animation: nil)]
    /// What the icon turns, grows and squashes about: a flag's pole, a briefcase's handle, a hammer's grip.
    var anchor = UnitPoint.center
    var axis: (x: CGFloat, y: CGFloat, z: CGFloat) = (0, 1, 0)

    init(kind: Kind) { self.kind = kind }

    init(
        anchor: UnitPoint = .center, axis: (x: CGFloat, y: CGFloat, z: CGFloat) = (0, 1, 0), back: Animation?,
        _ moves: [(Pose, Animation?)]
    ) {
        self.anchor = anchor
        self.axis = axis
        steps =
            [Step(pose: Pose(), animation: nil)] + moves.map { Step(pose: $0.0, animation: $0.1) }
            + [Step(pose: Pose(), animation: back)]
    }

    // Each a fraction of a second, so a choice never waits for its icon.
    static func of(_ symbol: String) -> Motion {
        switch symbol {
        // SF Symbols' own, layer by layer: the trash's lid lifts, the checks tick one after another, the papers and
        // the archive's lid settle.
        case "trash", "checklist", "textformat": Motion(kind: .lift)
        case "tray.full", "archivebox": Motion(kind: .drop)
        case "flag": Motion(kind: .wiggle)

        // A notebook's icons.
        case "book.closed":  // the cover opens a little and falls shut
            Motion(
                anchor: .leading, back: .spring(duration: 0.35, bounce: 0.35),
                [(Pose(flip: -55), .easeOut(duration: 0.16))])
        case "bookmark":  // a ribbon pulled up that drops back
            Motion(
                anchor: .top, back: .spring(duration: 0.35, bounce: 0.55),
                [(Pose(y: -4, stretch: 1.15), .easeOut(duration: 0.1))])
        case "briefcase":  // swings from its handle
            Motion(
                anchor: .top, back: .spring(duration: 0.3, bounce: 0.4),
                [
                    (Pose(angle: -12), .easeOut(duration: 0.1)), (Pose(angle: 9), .easeInOut(duration: 0.14)),
                    (Pose(angle: -4), .easeInOut(duration: 0.1)),
                ])
        case "house":  // settles on its ground
            Motion(
                anchor: .bottom, back: .spring(duration: 0.3, bounce: 0.5),
                [
                    (Pose(stretch: 1.12), .easeOut(duration: 0.1)),
                    (Pose(scale: 1.04, stretch: 0.86), .easeIn(duration: 0.08)),
                ])
        case "person":  // crouches and hops
            Motion(
                anchor: .bottom, back: .spring(duration: 0.3, bounce: 0.5),
                [
                    (Pose(stretch: 0.86), .easeOut(duration: 0.07)),
                    (Pose(y: -5, stretch: 1.06), .easeOut(duration: 0.13)),
                ])
        case "heart":  // beats twice, the second softer
            Motion(
                back: .spring(duration: 0.25, bounce: 0.3),
                [
                    (Pose(scale: 1.28), .easeOut(duration: 0.1)), (Pose(scale: 0.94), .easeIn(duration: 0.09)),
                    (Pose(scale: 1.14), .easeOut(duration: 0.08)),
                ])
        case "star":  // two fifths of a turn, which looks as it began, so the way back is a jump
            Motion(
                back: nil,
                [
                    (Pose(angle: 144, scale: 1.25), .easeInOut(duration: 0.3)),
                    (Pose(angle: 144), .spring(duration: 0.2)),
                ])
        case "lightbulb":  // flickers on and glows
            Motion(
                back: .easeOut(duration: 0.3),
                [
                    (Pose(scale: 1.12, glow: 1), .easeOut(duration: 0.08)), (Pose(glow: 0.3), .easeIn(duration: 0.06)),
                    (Pose(scale: 1.08, glow: 1), .easeOut(duration: 0.08)),
                ])
        case "graduationcap":  // tossed up, tumbling a little
            Motion(back: .spring(duration: 0.35, bounce: 0.45), [(Pose(y: -7, angle: -16), .easeOut(duration: 0.16))])
        case "paintpalette":  // a swirl of the brush
            Motion(
                back: .spring(duration: 0.3, bounce: 0.4),
                [
                    (Pose(angle: -22, scale: 1.08), .easeOut(duration: 0.12)),
                    (Pose(angle: 12, scale: 1.08), .easeInOut(duration: 0.14)),
                ])
        case "music.note":  // dances to a beat
            Motion(
                anchor: .bottom, back: .spring(duration: 0.25, bounce: 0.4),
                [
                    (Pose(y: -4, angle: -10), .easeOut(duration: 0.1)), (Pose(angle: 8), .easeInOut(duration: 0.1)),
                    (Pose(y: -3, angle: -5), .easeOut(duration: 0.1)),
                ])
        case "camera":  // the shutter clicks, with a flash
            Motion(
                back: .easeOut(duration: 0.2),
                [(Pose(scale: 0.82), .easeIn(duration: 0.06)), (Pose(scale: 1.1, glow: 0.9), .easeOut(duration: 0.1))])
        case "airplane":  // flies off and comes back in from the other side
            Motion(
                back: .spring(duration: 0.3, bounce: 0.2),
                [(Pose(x: 14, y: -3, opacity: 0), .easeIn(duration: 0.16)), (Pose(x: -14, y: 3, opacity: 0), nil)])
        case "cart":  // rolls forward and back
            Motion(
                anchor: .bottom, back: .spring(duration: 0.3, bounce: 0.4),
                [
                    (Pose(x: 5, angle: -6), .easeOut(duration: 0.12)),
                    (Pose(x: -2, angle: 3), .easeInOut(duration: 0.12)),
                ])
        case "dollarsign.circle":  // a coin tossed and turned over
            Motion(
                back: nil,
                [(Pose(y: -5, flip: 180), .easeOut(duration: 0.18)), (Pose(flip: 360), .easeIn(duration: 0.16))]
            )
        case "calendar":  // a page lifts and falls back
            Motion(
                anchor: .top, axis: (1, 0, 0), back: .spring(duration: 0.3, bounce: 0.35),
                [(Pose(flip: 70), .easeIn(duration: 0.13))])
        case "leaf":  // sways in the wind
            Motion(
                anchor: .bottom, back: .easeInOut(duration: 0.12),
                [
                    (Pose(x: 1, angle: 14), .easeOut(duration: 0.12)), (Pose(angle: -9), .easeInOut(duration: 0.14)),
                    (Pose(angle: 4), .easeInOut(duration: 0.12)),
                ])
        case "pawprint":  // steps left, then right
            Motion(
                back: .spring(duration: 0.25, bounce: 0.3),
                [
                    (Pose(x: -2.5, y: -3, angle: -12), .easeOut(duration: 0.1)),
                    (Pose(y: 0.5, stretch: 0.92), .easeIn(duration: 0.08)),
                    (Pose(x: 2.5, y: -3, angle: 12), .easeOut(duration: 0.1)),
                ])
        case "fork.knife":  // a clink
            Motion(
                back: .spring(duration: 0.25, bounce: 0.4),
                [
                    (Pose(scale: 0.86), .easeIn(duration: 0.06)),
                    (Pose(angle: -10, scale: 1.18), .easeOut(duration: 0.1)),
                    (Pose(angle: 8, scale: 1.08), .easeInOut(duration: 0.08)),
                ])
        case "dumbbell":  // lifted slowly, dropped with a thud
            Motion(
                anchor: .bottom, back: .spring(duration: 0.3, bounce: 0.3),
                [(Pose(y: -6), .easeOut(duration: 0.2)), (Pose(y: 1, stretch: 0.84), .easeIn(duration: 0.08))])
        case "gamecontroller":  // rumbles
            Motion(
                back: .linear(duration: 0.04),
                [
                    (Pose(x: -1.5), .linear(duration: 0.04)), (Pose(x: 1.5), .linear(duration: 0.05)),
                    (Pose(x: -1.5, angle: -3), .linear(duration: 0.05)),
                    (Pose(x: 1.5, angle: 3), .linear(duration: 0.05)),
                ])
        case "hammer":  // raised and struck, swung from its grip at the lower left
            Motion(
                anchor: .bottomLeading, back: .spring(duration: 0.3, bounce: 0.45),
                [
                    (Pose(angle: -24), .easeOut(duration: 0.14)),
                    (Pose(angle: 10, stretch: 0.95), .easeIn(duration: 0.07)),
                ])
        case "globe":  // turns half round, to the same face from the other side
            Motion(back: nil, [(Pose(flip: 180), .easeInOut(duration: 0.4))])
        case "gift":  // shaken to guess what is inside
            Motion(
                back: .spring(duration: 0.25, bounce: 0.4),
                [
                    (Pose(angle: -10, scale: 1.06), .easeOut(duration: 0.06)),
                    (Pose(angle: 10, scale: 1.06), .easeInOut(duration: 0.08)),
                    (Pose(angle: -7, scale: 1.06), .easeInOut(duration: 0.07)),
                    (Pose(angle: 5), .easeInOut(duration: 0.06)),
                ])
        case "cross.case":  // a pulse of light
            Motion(
                back: .easeOut(duration: 0.25),
                [
                    (Pose(scale: 1.14, glow: 0.8), .easeOut(duration: 0.12)), (Pose(glow: 0.2), .easeIn(duration: 0.1)),
                    (Pose(scale: 1.08, glow: 0.7), .easeOut(duration: 0.1)),
                ])

        // The sort orders and the filters in the gallery's strip.
        case "clock.arrow.circlepath":  // winds back a whole turn
            Motion(back: nil, [(Pose(angle: -360), .easeInOut(duration: 0.4))])
        case "circle.grid.2x2":  // the grid turns a quarter, which looks as it began
            Motion(
                back: nil,
                [
                    (Pose(angle: 45, scale: 0.8), .easeIn(duration: 0.1)),
                    (Pose(angle: 90, scale: 1.06), .easeOut(duration: 0.12)),
                    (Pose(angle: 90), .easeOut(duration: 0.08)),
                ])
        case "pin.fill":  // pushed in from above
            Motion(
                anchor: .bottom, back: .spring(duration: 0.3, bounce: 0.45),
                [
                    (Pose(y: -6, angle: -20), .easeOut(duration: 0.12)),
                    (Pose(y: 1, stretch: 0.85), .easeIn(duration: 0.08)),
                ])
        case "circle.fill":  // a drop of ink that spreads in its colour
            Motion(
                back: .spring(duration: 0.3, bounce: 0.35),
                [(Pose(scale: 0.55), .easeIn(duration: 0.07)), (Pose(scale: 1.3, glow: 1), .easeOut(duration: 0.14))])

        default: Motion(kind: .bounce)
        }
    }
}
