// SPDX-License-Identifier: PolyForm-Noncommercial-1.0.0
// Copyright (c) 2026 qarge

import SwiftUI

/// A folder setting (DS-3.9), in Settings and in Welcome: the folder in use, shortened with a tilde, and Choose….
struct FolderRow: View {
    /// A path shown to a person, shortened with a tilde and cut in the middle when long; the whole path is its help
    /// (CV-14.15).
    struct PathLabel: View {
        /// The whole path.
        let path: String
        /// The most it takes, in points.
        let maxWidth: CGFloat

        /// The label for `path`, at most `maxWidth` points wide.
        init(_ path: String, maxWidth: CGFloat) {
            self.path = path
            self.maxWidth = maxWidth
        }

        var body: some View {
            Text((path as NSString).abbreviatingWithTildeInPath)
                .foregroundStyle(Look.muted)
                .lineLimit(1)
                .truncationMode(.middle)
                .frame(maxWidth: maxWidth, alignment: .trailing)
                .help(path)
        }
    }

    /// The most the path takes beside the button, in points: a long one is cut in the middle.
    private static let pathMaxWidth: CGFloat = 170

    /// The setting's name.
    let title: LocalizedStringKey
    /// The folder in use, as a whole path.
    let path: String
    /// What the folder is for.
    let detail: LocalizedStringKey
    /// What VoiceOver calls Choose…: what a press does (DS-3.26).
    let chooseName: LocalizedStringKey
    /// Asks for another folder.
    let onChoose: () -> Void

    var body: some View {
        SettingRow(title, detail: detail) {
            HStack(spacing: Look.Space.m) {
                PathLabel(path, maxWidth: Self.pathMaxWidth)
                SoftTextButton(title: "Choose…", action: onChoose).accessibilityLabel(chooseName)
            }
        }
    }
}

/// Under a folder's row: the folder chosen would put the notes into the archive (`Preferences.canKeepNotes`).
struct ArchiveHoldsNotesLine: View {
    var body: some View {
        MessageLine(
            kind: .error,
            text: Text("The archive cannot be the notes folder or a folder around it. Choose another folder."))
    }
}
