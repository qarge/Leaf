// SPDX-License-Identifier: PolyForm-Noncommercial-1.0.0
// Copyright (c) 2026 qarge

import SwiftUI

/// Every font beyond the four in the Font row, on a panel over Settings, inside the sheet (ADR-0012, DS-3.7): a
/// search, the families in three groups, each written in its own face, and Add Font File… at the end.
struct FontChooserView: View {
    /// The families and what choosing one does.
    @Bindable var model: FontChooserModel
    /// Closes the chooser.
    let dismiss: () -> Void
    @FocusState private var isSearching: Bool

    var body: some View {
        OverlayCard(panel: Text("Fonts"), systemImage: "textformat", colors: Look.Tile.fonts, onCancel: dismiss) {
            SoftField(title: "Search fonts", systemImage: "magnifyingglass") {
                TextField("Search fonts", text: $model.query)
                    .focused($isSearching)
                    .onExitCommand(perform: dismiss)
                    .accessibilityIdentifier("fontSearchField")
            }
            .onAppear { DispatchQueue.main.async { isSearching = true } }  // once the field is there (CV-11.6)
            ScrollView {
                LazyVStack(alignment: .leading, spacing: Look.Space.xxs) {
                    FontSection(title: "Added to Leaf", model: model, source: .added)
                    FontSection(title: "On this Mac", model: model, source: .installed)
                    FontSection(
                        title: "From Apple", detail: "Downloaded when you choose one.", model: model,
                        source: .downloadable)
                    if model.matchesNothing {
                        Text("No fonts match.")
                            .foregroundStyle(Look.muted)
                            .frame(maxWidth: .infinity)
                            .padding(.vertical, Look.Space.xxxl)
                    }
                }
            }
            if let message = model.message {
                MessageLine(kind: .warning, text: Text(verbatim: message))
            }
            HStack(spacing: Look.Space.l) {
                Text("A font file you add is copied, and only Leaf uses it.")
                    .font(.leafCaption)
                    .foregroundStyle(Look.muted)
                    .fixedSize(horizontal: false, vertical: true)
                Spacer(minLength: Look.Space.m)
                SoftTextButton(title: "Add Font File…", action: model.addFiles)
                    .accessibilityIdentifier("addFontFileButton")
            }
        }
        .task { await model.load() }
    }
}

/// One group of the list under its heading, left out while it has no family to show.
private struct FontSection: View {
    let title: LocalizedStringKey
    var detail: LocalizedStringKey?
    let model: FontChooserModel
    let source: FontChooserModel.Source

    var body: some View {
        let families = model.families(source)
        if !families.isEmpty {
            VStack(alignment: .leading, spacing: Look.Space.xxs) {
                Text(title).font(.leafCaption.weight(.semibold))
                if let detail { Text(detail).font(.leafCaption) }
            }
            .foregroundStyle(Look.faint)
            .padding(.horizontal, Look.Inset.menuRow.leading)
            .padding(.top, Look.Space.m)
            .padding(.bottom, Look.Space.xxs)
            ForEach(families, id: \.self) { FontRow(model: model, family: $0, source: source) }
        }
    }
}

/// One family on the list (DS-3.4), written in its own face once it is on this Mac; a press chooses it, and the
/// chosen one has the check. A family from Apple shows its download at the row's end; one added to Leaf has Remove
/// from Leaf there, before its check.
private struct FontRow: View {
    /// The room the row keeps at its end beside an added family or one from Apple, in points: Remove from Leaf (22, the
    /// download's mark is narrower), the gap (4) and the check (12), less the row's own gap before its end (10). The
    /// check then stands where every other row's does.
    private static let endRoom: CGFloat = 28

    let model: FontChooserModel
    let family: String
    let source: FontChooserModel.Source
    /// The pointer is on Remove from Leaf, so the row stays lit around it.
    @State private var isButtonHovered = false

    var body: some View {
        let isSelected = model.chosen == family
        MenuRow(
            title: Text(verbatim: family).font(source == .downloadable ? .leafBody : model.preview(family)),
            isSelected: isSelected, accessory: source == .installed ? .check : .room(Self.endRoom),
            isLit: isButtonHovered, keepsIconRoom: false
        ) {
            model.choose(family)
        }
        .overlay(alignment: .trailing) {
            if source != .installed {
                HStack(spacing: Look.Space.xs) {
                    if source == .added {
                        SoftIconButton(
                            systemImage: "minus.circle", label: "Remove from Leaf", size: Look.IconButtonSize.small,
                            isBordered: false
                        ) {
                            model.remove(family)
                        }
                        .onHover { isButtonHovered = $0 }
                    } else if model.downloading.contains(family) {
                        ProgressView().controlSize(.small).allowsHitTesting(false)
                    } else {
                        Image(systemName: "icloud.and.arrow.down")
                            .font(.leafIcon)
                            .foregroundStyle(Look.muted)
                            .allowsHitTesting(false)  // a click on it chooses the row, which downloads
                            .accessibilityLabel(Text("Download from Apple"))
                    }
                    // The check, drawn here since the room stands in its place.
                    Image(systemName: "checkmark")
                        .font(.leafMark)
                        .foregroundStyle(Look.accent)
                        .opacity(isSelected ? 1 : 0)
                        .allowsHitTesting(false)
                        .accessibilityHidden(true)
                }
                .padding(.trailing, Look.Inset.menuRow.trailing)
            }
        }
    }
}
