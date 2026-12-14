// SPDX-License-Identifier: PolyForm-Noncommercial-1.0.0
// Copyright (c) 2026 qarge

import Editor
import SwiftUI

/// Every font beyond the four in the Font row, in a card over Settings, inside the sheet (ADR-0012).
struct FontChooserView: View {
    @Bindable var model: FontChooserModel
    let dismiss: () -> Void
    @AppStorage(Preferences.editorFont, store: Preferences.store) private var chosen = EditorFont.system.rawValue
    @FocusState private var searching: Bool

    var body: some View {
        ZStack {
            Color.black.opacity(0.18)
                .contentShape(Rectangle())
                .onTapGesture(perform: dismiss)
            VStack(alignment: .leading, spacing: 12) {
                HStack(spacing: 9) {
                    IconTile(systemImage: "textformat", colors: Look.Tile.fonts)
                    Text("Fonts").font(.leafHeadline)
                    Spacer()
                    SoftIconButton(
                        systemImage: "xmark", label: "Close", size: Look.IconButtonSize.medium, action: dismiss
                    )
                    .accessibilityIdentifier("closeFontsButton")
                }
                searchField
                ScrollView {
                    LazyVStack(alignment: .leading, spacing: 2) {
                        section("Added to Leaf", .added)
                        section("On this Mac", .installed)
                        section("From Apple", .downloadable, detail: "Downloaded when you choose one.")
                        if model.nothingMatches {
                            Text("No fonts match.").foregroundStyle(Look.muted).padding(10)
                        }
                    }
                }
                if let message = model.message {
                    Text(verbatim: message)
                        .font(.leafCaption)
                        .foregroundStyle(.orange)
                        .fixedSize(horizontal: false, vertical: true)
                }
                HStack(spacing: 10) {
                    Text("A font file you add is copied, and only Leaf uses it.")
                        .font(.leafCaption)
                        .foregroundStyle(Look.muted)
                        .fixedSize(horizontal: false, vertical: true)
                    Spacer(minLength: 8)
                    SoftTextButton(title: "Add Font File…", action: model.addFiles)
                        .accessibilityIdentifier("addFontFileButton")
                }
            }
            .font(.leafBody)
            .padding(16)
            .frame(maxWidth: 420, maxHeight: 560)
            .glassSurface(in: RoundedRectangle(cornerRadius: 16))
            .shadow(color: .black.opacity(0.2), radius: 16, y: 6)
            .padding(24)
        }
        .onExitCommand(perform: dismiss)
        .task { await model.load() }
    }

    private var searchField: some View {
        HStack(spacing: 6) {
            Image(systemName: "magnifyingglass").foregroundStyle(Look.muted).accessibilityHidden(true)
            TextField("Search fonts", text: $model.query)
                .textFieldStyle(.plain)
                .focused($searching)
                .onExitCommand(perform: dismiss)
                .accessibilityLabel(Text("Search fonts"))
                .accessibilityIdentifier("fontSearchField")
        }
        .padding(.horizontal, 10)
        .frame(minHeight: 30)
        .softInset(in: Capsule())
        // On the next pass, as the gallery's naming card does: asked at once, the field was not ready, and AppKit gave
        // the keyboard to the first field in the window instead, the main shortcut's recorder, which then recorded
        // the next keys pressed and held every Leaf shortcut off.
        .onAppear { DispatchQueue.main.async { searching = true } }
    }

    @ViewBuilder
    private func section(
        _ title: LocalizedStringKey, _ source: FontChooserModel.Source, detail: LocalizedStringKey? = nil
    ) -> some View {
        let families = model.families(source)
        if !families.isEmpty {
            VStack(alignment: .leading, spacing: 1) {
                Text(title).font(.leafCaption.weight(.semibold))
                if let detail { Text(detail).font(.leafCaption) }
            }
            .foregroundStyle(Look.faint)
            .padding(.horizontal, 10)
            .padding(.top, 8)
            .padding(.bottom, 2)
            ForEach(families, id: \.self) { row($0, source) }
        }
    }

    private func row(_ family: String, _ source: FontChooserModel.Source) -> some View {
        HStack(spacing: 4) {
            Button {
                model.choose(family)
            } label: {
                HStack(spacing: 8) {
                    Image(systemName: "checkmark")
                        .font(.system(size: 11, weight: .bold))
                        .foregroundStyle(Look.accent)
                        .opacity(chosen == family ? 1 : 0)
                    Text(verbatim: family)
                        .font(source == .downloadable ? .leafBody : model.preview(family))
                        .lineLimit(1)
                    Spacer(minLength: 0)
                    if model.downloading.contains(family) {
                        ProgressView().controlSize(.small)
                    } else if source == .downloadable {
                        Image(systemName: "icloud.and.arrow.down")
                            .foregroundStyle(Look.muted)
                            .accessibilityLabel(Text("Download from Apple"))
                    }
                }
                .padding(.horizontal, 10)
                .padding(.vertical, 6)
                .contentShape(Rectangle())
            }
            .buttonStyle(SoftButtonStyle(shape: RoundedRectangle(cornerRadius: 8), isRaised: false))
            .accessibilityAddTraits(chosen == family ? .isSelected : [])
            if source == .added {
                SoftIconButton(
                    systemImage: "minus.circle", label: "Remove from Leaf", size: Look.IconButtonSize.small,
                    isBordered: false
                ) {
                    model.remove(family)
                }
            }
        }
    }
}
