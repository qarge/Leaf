// SPDX-License-Identifier: PolyForm-Noncommercial-1.0.0
// Copyright (c) 2026 qarge

import AppKit
import SwiftUI

/// A menu in a view of its own over the text: the table's, More and the outline. It comes and goes as every other menu
/// does (DS-3.6), so the view leaves only once the menu has faded out.
final class HostedMenu {
    /// The room a menu leaves around its panel, in points, inside its own view: its shadow is drawn there.
    static let shadowRoom: CGFloat = 16

    /// Where the menu is drawn; whoever shows it gives it its frame.
    let view: ArrowCursorHostingView
    private let motion = Motion()

    /// A menu holding `content`, not shown yet.
    init(_ content: some View) {
        view = ArrowCursorHostingView(rootView: AnyView(content.modifier(Moving(motion: motion))))
    }

    /// Shows it over everything in `container`.
    func show(in container: NSView) {
        motion.phase = .coming
        view.takesClicks = true
        container.addSubview(view)
        view.layoutSubtreeIfNeeded()  // laid out where it comes from, or there is nothing to move
        withAnimation(.easeOut(duration: Look.Motion.standard)) { motion.phase = .shown }
    }

    /// Fades it out, then takes its view away, unless it was shown again meanwhile. Clicks pass it by at once, so a
    /// second one never does a row's work again.
    func hide() {
        view.takesClicks = false
        withAnimation(.easeOut(duration: Look.Motion.quick)) {
            motion.phase = .gone
        } completion: { [self] in
            if motion.phase == .gone { view.removeFromSuperview() }
        }
    }

    /// How far the menu has come.
    @Observable
    fileprivate final class Motion {  // not private: its macro writes an extension beside this class
        enum Phase {
            case coming
            case shown
            case gone
        }

        var phase = Phase.coming
    }

    /// `Look.Motion.menuIn` and `menuOut`, for a menu whose view must have its size before it shows.
    private struct Moving: ViewModifier {
        let motion: Motion

        func body(content: Content) -> some View {
            content
                .opacity(motion.phase == .shown ? 1 : 0)
                .offset(y: motion.phase == .coming ? -Look.Space.xs : 0)
        }
    }
}
