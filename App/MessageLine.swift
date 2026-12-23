// SPDX-License-Identifier: PolyForm-Noncommercial-1.0.0
// Copyright (c) 2026 qarge

import SwiftUI

/// A message (DS-3.12): a symbol and a line of small print under what it is about, no capsule, in its kind's colour.
/// It comes and goes with a quick fade (DS-2.15).
struct MessageLine: View {
    /// What a message is, which gives its symbol and colour.
    enum Kind {
        case info
        case warning
        case error
    }

    /// What the message is.
    let kind: Kind
    /// The words.
    let text: Text
    /// A symbol of its own, such as a check for an import that went well; otherwise the kind's.
    var systemImage: String?

    var body: some View {
        HStack(alignment: .firstTextBaseline, spacing: Look.Space.xs) {
            Image(systemName: systemImage ?? defaultImage)
            text.fixedSize(horizontal: false, vertical: true)
        }
        .font(.leafCaption)
        .foregroundStyle(color)
        .accessibilityElement(children: .combine)
        .transition(
            .asymmetric(
                insertion: .opacity.animation(.easeOut(duration: Look.Motion.quick)),
                removal: .opacity.animation(.easeOut(duration: Look.Motion.quick))))
    }

    private var defaultImage: String {
        switch kind {
        case .info: "info.circle.fill"
        case .warning: "exclamationmark.triangle.fill"
        case .error: "xmark.octagon.fill"
        }
    }

    private var color: Color {
        switch kind {
        case .info: Look.muted
        case .warning: Look.warning
        case .error: Look.danger
        }
    }
}
