// SPDX-License-Identifier: PolyForm-Noncommercial-1.0.0
// Copyright (c) 2026 <OWNER>

import LeafCore
import SwiftUI

/// State of the version history of the open note.
@Observable
final class HistoryModel {
    var versions: [VersionHistory.Version] = []
    var selection: URL?
    /// The body of the selected version.
    var preview = ""
    var focusRequest = 0

    @ObservationIgnored var load: (VersionHistory.Version) async -> String = { _ in "" }
    @ObservationIgnored var onRestore: (VersionHistory.Version) -> Void = { _ in }
    @ObservationIgnored var onBack: () -> Void = {}

    var selected: VersionHistory.Version? { versions.first { $0.url == selection } }

    func select(_ version: VersionHistory.Version?) async {
        selection = version?.url
        guard let version else {
            preview = ""
            return
        }
        let text = await load(version)
        if selection == version.url { preview = text }
    }

    func moveSelection(by step: Int) async {
        guard !versions.isEmpty else { return }
        let index = versions.firstIndex { $0.url == selection } ?? 0
        await select(versions[min(max(index + step, 0), versions.count - 1)])
    }
}

/// Earlier versions of the note: the list on the left, the text on the right, Restore at the top.
struct HistoryView: View {
    @Bindable var model: HistoryModel
    @FocusState private var focused: Bool

    var body: some View {
        VStack(spacing: 0) {
            SheetToolbar {
                GlassIconButton(systemImage: "chevron.left", label: "Back", action: model.onBack)
                    .accessibilityIdentifier("historyBackButton")
                Text("Version History").font(.leafTitle)
                Spacer()
                if let version = model.selected {
                    GlassTextButton(title: "Restore", prominent: true) { model.onRestore(version) }
                        .accessibilityIdentifier("restoreButton")
                }
            }
            if model.versions.isEmpty {
                VStack(spacing: 8) {
                    IconTile(systemImage: "clock.arrow.circlepath", colors: [.indigo, .purple], size: 44)
                    Text("No earlier versions yet").font(.leafTitle)
                    Text("Leaf keeps a version every few minutes while you write.")
                        .font(.leafBody)
                        .foregroundStyle(Look.muted)
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
            } else {
                HStack(spacing: 0) {
                    list.frame(width: 190)
                    Rectangle().fill(Color.primary.opacity(0.1)).frame(width: 1)
                    ScrollView {
                        Text(verbatim: model.preview)
                            .font(.leafBody)
                            .textSelection(.enabled)
                            .frame(maxWidth: .infinity, alignment: .topLeading)
                            .padding(16)
                    }
                }
            }
        }
        .focusable()
        .focusEffectDisabled()
        .focused($focused)
        .onAppear { focused = true }
        .onChange(of: model.focusRequest) { focused = true }
        .onKeyPress(.upArrow) {
            Task { await model.moveSelection(by: -1) }
            return .handled
        }
        .onKeyPress(.downArrow) {
            Task { await model.moveSelection(by: 1) }
            return .handled
        }
        .onExitCommand(perform: model.onBack)
    }

    private var list: some View {
        ScrollView {
            LazyVStack(spacing: 2) {
                ForEach(model.versions) { version in
                    let selected = version.url == model.selection
                    VStack(alignment: .leading, spacing: 2) {
                        Text(version.date, format: .dateTime.hour().minute()).font(.leafHeadline)
                        Text(version.date, format: .dateTime.weekday(.wide).day().month(.wide))
                            .font(.leafCaption)
                            .foregroundStyle(Look.muted)
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(.horizontal, 12)
                    .padding(.vertical, 8)
                    .background {
                        if selected { RoundedRectangle(cornerRadius: 10).fill(Look.brand.opacity(0.22)) }
                    }
                    .contentShape(Rectangle())
                    .onTapGesture { Task { await model.select(version) } }
                    .accessibilityElement(children: .combine)
                    .accessibilityAddTraits(selected ? [.isButton, .isSelected] : .isButton)
                    .accessibilityIdentifier("historyVersion")
                }
            }
            .padding(8)
        }
    }
}
