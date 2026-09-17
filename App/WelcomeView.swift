// SPDX-License-Identifier: PolyForm-Noncommercial-1.0.0
// Copyright (c) 2026 <OWNER>

import KeyboardShortcuts
import SwiftUI

/// The first-launch tour: what Leaf does, and a chance to change the shortcuts before writing anything.
struct WelcomeView: View {
    let onStart: () -> Void

    private let insideTheSheet: [(key: String, what: LocalizedStringKey)] = [
        ("⌘N", "New note"),
        ("⌘O", "All notes"),
        ("⌘P", "Search notes"),
        ("⌘F", "Find in note"),
        ("⌘B ⌘I ⌘K", "Bold, italic, link"),
        ("Esc", "Hide the sheet"),
    ]

    var body: some View {
        VStack(spacing: 0) {
            VStack(spacing: 6) {
                Image(systemName: "leaf")
                    .font(.system(size: 34, weight: .light))
                    .foregroundStyle(Color.accentColor)
                Text("Welcome to Leaf").font(.title2.weight(.semibold))
                Text("A sheet of paper over everything else. Write in Markdown; it saves itself.")
                    .font(.callout)
                    .foregroundStyle(.secondary)
                    .multilineTextAlignment(.center)
            }
            .padding(.top, 24)
            .padding(.horizontal, 24)

            ScrollView {
                VStack(spacing: 12) {
                    card("Shortcuts") {
                        Text("Change them now, or keep them as they are. They also live in Settings.")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                        shortcut("Show or hide the sheet", .toggleSheet)
                        shortcut("New note", .newNote)
                        shortcut("All notes", .gallery)
                        shortcut("Maximize the sheet", .maximizeSheet)
                    }
                    card("Inside the sheet") {
                        ForEach(insideTheSheet, id: \.key) { item in
                            HStack {
                                Text(item.what)
                                Spacer()
                                Text(verbatim: item.key).monospaced().foregroundStyle(.secondary)
                            }
                        }
                    }
                }
                .padding(16)
            }

            Button(action: onStart) {
                Text("Start writing").fontWeight(.medium).padding(.horizontal, 22).padding(.vertical, 8)
            }
            .buttonStyle(GlassButtonStyle(shape: Capsule()))
            .glassSurface(in: Capsule(), interactive: true)
            .pointerStyle(.default)
            .accessibilityIdentifier("startWritingButton")
            .padding(.bottom, 20)
        }
        .onExitCommand(perform: onStart)
    }

    private func card(_ title: LocalizedStringKey, @ViewBuilder content: () -> some View) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            Text(title).font(.caption.weight(.semibold)).foregroundStyle(.secondary)
            content()
        }
        .padding(14)
        .frame(maxWidth: .infinity, alignment: .leading)
        .glassSurface(in: RoundedRectangle(cornerRadius: 14))
    }

    private func shortcut(_ title: LocalizedStringKey, _ name: KeyboardShortcuts.Name) -> some View {
        HStack {
            Text(title)
            Spacer()
            KeyboardShortcuts.Recorder(for: name)
        }
    }
}
