// SPDX-License-Identifier: PolyForm-Noncommercial-1.0.0
// Copyright (c) 2026 qarge

import SwiftUI

/// The strip of buttons at the top of every screen of the sheet. It is slightly translucent, ruled off from the
/// content below, and it is the handle to drag the window by.
struct SheetToolbar<Content: View>: View {
    /// A click on the strip itself, next to the buttons: it closes an open menu.
    var onBackgroundTap: (() -> Void)?
    /// The strip's buttons and names, from the left.
    @ViewBuilder let content: Content

    var body: some View {
        HStack(spacing: Look.Space.m) { content }
            .padding(.horizontal, Look.Inset.toolbar)
            // Never wider than the sheet: a toolbar that did not fit widened the whole screen, and the window centred
            // it, so the toolbar and everything under it slid past both edges. What still does not fit goes right.
            .frame(
                minWidth: 0, maxWidth: .infinity, minHeight: Look.toolbarHeight, maxHeight: Look.toolbarHeight,
                alignment: .leading
            )
            .background {
                Rectangle()
                    .fill(Look.toolbarFill)
                    .overlay(alignment: .bottom) {
                        Rectangle().fill(Look.hairline).frame(height: Look.Stroke.line)
                    }
                    .gesture(WindowDragGesture())
                    .simultaneousGesture(TapGesture().onEnded { onBackgroundTap?() })
            }
            .allowsWindowActivationEvents(true)
    }
}
