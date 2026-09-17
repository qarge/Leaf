// SPDX-License-Identifier: PolyForm-Noncommercial-1.0.0
// Copyright (c) 2026 <OWNER>

import SwiftUI

/// State of the find bar (⌘F) that floats over the note.
@Observable
final class FindModel {
    var query = ""
    var current = 0
    var total = 0
    /// Bumped each time the bar is shown, so the field takes keyboard focus again.
    var focusRequest = 0

    @ObservationIgnored var onQuery: (String) -> Void = { _ in }
    @ObservationIgnored var onStep: (Int) -> Void = { _ in }
    @ObservationIgnored var onClose: () -> Void = {}
}

struct FindBarView: View {
    @Bindable var model: FindModel
    @FocusState private var focused: Bool

    var body: some View {
        HStack(spacing: 6) {
            Image(systemName: "magnifyingglass").foregroundStyle(.secondary)
            TextField("Find in note", text: $model.query)
                .textFieldStyle(.plain)
                .focused($focused)
                .onSubmit { model.onStep(1) }
                .accessibilityIdentifier("findField")
            HStack(spacing: 0) {
                GlassIconButton(
                    systemImage: "chevron.left", label: "Find Previous", size: 22, bordered: false
                ) { model.onStep(-1) }
                GlassIconButton(
                    systemImage: "chevron.right", label: "Find Next", size: 22, bordered: false
                ) { model.onStep(1) }
            }
            if !model.query.isEmpty {
                Text(counter)
                    .font(.caption)
                    .monospacedDigit()
                    .foregroundStyle(.secondary)
                    .accessibilityIdentifier("findCounter")
            }
            GlassIconButton(systemImage: "xmark", label: "Close", size: 22, bordered: false, action: model.onClose)
                .accessibilityIdentifier("findCloseButton")
        }
        .padding(.horizontal, 10)
        .padding(.vertical, 4)
        .glassSurface(in: Capsule())
        .pointerStyle(.default)
        .onChange(of: model.query) { model.onQuery(model.query) }
        .onAppear { focused = true }
        .onChange(of: model.focusRequest) { focused = true }
        .onExitCommand(perform: model.onClose)
    }

    private var counter: String {
        model.total == 0 ? String(localized: "No matches") : "\(model.current)/\(model.total)"
    }
}
