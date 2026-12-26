// SPDX-License-Identifier: PolyForm-Noncommercial-1.0.0
// Copyright (c) 2026 qarge

import SwiftUI

/// An SF Symbol that turns into another like ink: the old drawing soaks away as the new one comes up through it, in
/// the same place and at the same size, whatever the two symbols' shapes. Nothing moves or scales, so the icon never
/// jumps (the owner's request, 2026-10-13). A colour change alone is no redraw: the colour blends where the caller
/// animates it.
struct InkSymbol: View {
    /// The symbol to show.
    let systemImage: String

    /// The symbol named `systemImage`.
    init(_ systemImage: String) { self.systemImage = systemImage }

    var body: some View {
        // Each symbol its own view, centred: the symbol effects' replace lined the two up by their edges, and the
        // layout button's icon slid down and left as it changed. The transition carries its own timing (DS-2.15).
        ZStack {
            Image(systemName: systemImage)
                .id(systemImage)
                .transition(.ink)
        }
    }
}

/// A drawing blurred and faded out, as ink soaks into paper.
private struct Ink: ViewModifier {
    /// How blurred a drawing is while soaked, in points.
    static let blur: CGFloat = 2.5
    /// The old drawing soaks away in this many seconds.
    static let soakTime: TimeInterval = 0.18
    /// The new one comes up in this many seconds, after this many: a moment later and a little slower.
    static let riseTime: TimeInterval = 0.26
    static let riseDelay: TimeInterval = 0.04

    let isSoaked: Bool

    func body(content: Content) -> some View {
        content.blur(radius: isSoaked ? Self.blur : 0).opacity(isSoaked ? 0 : 1)
    }
}

extension AnyTransition {
    /// The old icon soaks away quickly while the new one comes up from the same blur, a moment later and a little
    /// slower, so for a breath the one is drawn over into the other. Not private: `InkSymbol`, in this file, uses it.
    fileprivate static var ink: AnyTransition {
        let ink = AnyTransition.modifier(active: Ink(isSoaked: true), identity: Ink(isSoaked: false))
        return .asymmetric(
            insertion: ink.animation(.easeOut(duration: Ink.riseTime).delay(Ink.riseDelay)),
            removal: ink.animation(.easeIn(duration: Ink.soakTime)))
    }
}
