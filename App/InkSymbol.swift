// SPDX-License-Identifier: PolyForm-Noncommercial-1.0.0
// Copyright (c) 2026 qarge

import SwiftUI

/// An SF Symbol that turns into another like ink: the old drawing soaks away as the new one comes up through it, in
/// the same place and at the same size, whatever the two symbols' shapes. Nothing moves or scales, so the icon never
/// jumps (the owner's request of 2026-10-13). A colour change alone is no redraw: the colour blends where the caller
/// animates it.
struct InkSymbol: View {
    let systemName: String

    init(_ systemName: String) { self.systemName = systemName }

    var body: some View {
        // Each symbol its own view, centred: the symbol effects' replace lined the two up by their edges, and the
        // layout button's icon slid down and left as it changed.
        ZStack {
            Image(systemName: systemName)
                .id(systemName)
                .transition(.ink)
        }
        .animation(.easeInOut(duration: 0.3), value: systemName)
    }
}

/// A drawing blurred and faded out, as ink soaks into paper.
private struct Ink: ViewModifier {
    let soaked: Bool

    func body(content: Content) -> some View {
        content.blur(radius: soaked ? 2.5 : 0).opacity(soaked ? 0 : 1)
    }
}

extension AnyTransition {
    /// The old icon soaks away quickly while the new one comes up from the same blur, a moment later and a little
    /// slower, so for a breath the one is drawn over into the other.
    fileprivate static var ink: AnyTransition {
        let ink = AnyTransition.modifier(active: Ink(soaked: true), identity: Ink(soaked: false))
        return .asymmetric(
            insertion: ink.animation(.easeOut(duration: 0.26).delay(0.04)),
            removal: ink.animation(.easeIn(duration: 0.18)))
    }
}
