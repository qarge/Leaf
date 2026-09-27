// SPDX-License-Identifier: PolyForm-Noncommercial-1.0.0
// Copyright (c) 2026 qarge

import MarkdownEngine
import SwiftUI

/// What the sheet knows about the open note's shape: its headings and how long it is.
@Observable
final class NoteInfoModel {
    var stats = TextStats("")
    var headings: [Heading] = []
    var isOutlineOpen = false
    /// Counts jumps to a heading, so the outline button can bounce.
    var jumps = 0

    @ObservationIgnored var onJump: (Heading) -> Void = { _ in }
}

/// The outline panel: the note's headings, indented by level, and its length at the bottom. A click jumps.
struct OutlineView: View {
    let model: NoteInfoModel

    var body: some View {
        VStack(alignment: .leading, spacing: 2) {
            Text("Outline")
                .font(.leafCaption)
                .foregroundStyle(Look.faint)
                .padding(.horizontal, 10)
                .padding(.top, 6)
                .padding(.bottom, 2)
            if model.headings.isEmpty {
                Text("No headings yet. Start a line with # to add one.")
                    .font(.leafCallout)
                    .foregroundStyle(Look.muted)
                    .fixedSize(horizontal: false, vertical: true)
                    .padding(.horizontal, 10)
                    .padding(.vertical, 6)
            } else {
                ScrollView {
                    VStack(alignment: .leading, spacing: 1) {
                        ForEach(Array(model.headings.enumerated()), id: \.offset) { _, heading in
                            Button {
                                model.onJump(heading)
                            } label: {
                                Text(verbatim: heading.title)
                                    .font(heading.level == 1 ? .leafBody.weight(.semibold) : .leafBody)
                                    .lineLimit(1)
                                    .padding(.leading, CGFloat(heading.level - 1) * 14 + 10)
                                    .padding(.trailing, 10)
                                    .padding(.vertical, 6)
                                    .frame(maxWidth: .infinity, alignment: .leading)
                                    .contentShape(Rectangle())
                            }
                            .buttonStyle(SoftButtonStyle(shape: RoundedRectangle(cornerRadius: 8), raised: false))
                            .accessibilityIdentifier("outlineHeading")
                        }
                    }
                    .fixedScrolling()
                }
                .frame(maxHeight: 300)
                .fixedSize(horizontal: false, vertical: true)
            }
            Divider().padding(.horizontal, 8).padding(.vertical, 4)
            Text(summary)
                .font(.leafCaption)
                .foregroundStyle(Look.muted)
                .padding(.horizontal, 10)
                .padding(.bottom, 6)
                .accessibilityIdentifier("noteStats")
        }
        .padding(6)
        .frame(width: 260)
        .glassSurface(in: RoundedRectangle(cornerRadius: 12))
        .shadow(color: .black.opacity(0.18), radius: 12, y: 4)
        .pointerStyle(.default)
    }

    /// Three parts, each with its own plural forms ("1 word", "2 words"), and non-breaking spaces inside each, so
    /// "2 min read" wraps as a whole.
    private var summary: String {
        let stats = model.stats
        return [
            String(localized: "\(stats.words) words"),
            String(localized: "\(stats.characters) characters"),
            String(localized: "\(stats.readingMinutes) min read"),
        ]
        .map { $0.replacingOccurrences(of: " ", with: "\u{00A0}") }
        .joined(separator: " · ")
    }
}
