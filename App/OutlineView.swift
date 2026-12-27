// SPDX-License-Identifier: PolyForm-Noncommercial-1.0.0
// Copyright (c) 2026 qarge

import MarkdownEngine
import SwiftUI

/// The outline (DS-3.4): a menu of the note's headings, indented by level, and its length at the bottom. A click
/// jumps.
struct OutlineView: View {
    /// The menu's width, in points: a long heading is cut short rather than widening it.
    private static let width: CGFloat = 260
    /// The headings' list at its tallest, in points: a longer one scrolls.
    private static let listHeight: CGFloat = 300
    /// What stands around the list, in points: the header, the line and the length under it.
    private static let aroundList: CGFloat = 100
    /// How much farther in each heading level starts, in points.
    private static let levelIndent: CGFloat = 14

    /// The headings and where a click goes.
    let model: NoteInfoModel

    var body: some View {
        MenuPanel(title: Text("Outline")) {
            VStack(alignment: .leading, spacing: Look.Space.xxs) {
                if model.headings.isEmpty {
                    Text("No headings yet. Start a line with # to add one.")
                        .font(.leafCallout)
                        .foregroundStyle(Look.muted)
                        .fixedSize(horizontal: false, vertical: true)
                        .padding(.horizontal, Look.Space.l)
                        .padding(.vertical, Look.Space.s)
                } else {
                    ScrollView {
                        VStack(alignment: .leading, spacing: Look.Space.xxs) {
                            ForEach(Array(model.headings.enumerated()), id: \.offset) { _, heading in
                                MenuRow(
                                    title: heading.level == 1
                                        ? Text(verbatim: heading.title).fontWeight(.semibold)
                                        : Text(verbatim: heading.title),
                                    accessory: .none, keepsIconRoom: false,
                                    indent: CGFloat(heading.level - 1) * Self.levelIndent
                                ) {
                                    model.onJump(heading)
                                }
                                .accessibilityIdentifier("outlineHeading")
                            }
                        }
                    }
                    .frame(maxHeight: min(Self.listHeight, max(0, model.outlineRoom - Self.aroundList)))
                    .fixedSize(horizontal: false, vertical: true)
                }
                MenuSeparator()
                Text(summary)
                    .font(.leafCaption)
                    .foregroundStyle(Look.muted)
                    .padding(.horizontal, Look.Space.l)
                    .padding(.bottom, Look.Space.s)
                    .accessibilityIdentifier("noteStats")
            }
            .frame(width: Self.width - 2 * Look.Inset.menu, alignment: .leading)
        }
    }

    /// One line from one format (DS-4.7): each count with its own plural forms in English ("1 word", "2 words"),
    /// and non-breaking spaces inside each part, so "2 min read" wraps as a whole.
    private var summary: String {
        let stats = model.stats
        return String(
            localized: "\(stats.words) words · \(stats.characters) characters · \(stats.readingMinutes) min read",
            comment: "The outline's statistics line: words, characters and minutes of reading, each counted as a number"
        )
    }
}
