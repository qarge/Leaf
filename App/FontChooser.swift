// SPDX-License-Identifier: PolyForm-Noncommercial-1.0.0
// Copyright (c) 2026 qarge

import AppKit
import CoreText
import Editor
import SwiftUI

/// What the font chooser lists and does (ADR-0012): font files added to Leaf, the families on this Mac and the ones
/// Apple offers to download. A choice goes straight into the `editorFont` setting.
@MainActor @Observable
final class FontChooserModel {
    enum Source {
        case added
        case installed
        case downloadable
    }

    private(set) var added: [String] = []
    private(set) var installed: [String] = []
    /// Read in the background: the catalogue takes a moment.
    private(set) var downloadable: [String] = []
    private(set) var downloading: Set<String> = []
    var query = ""
    /// What went wrong last, shown under the list.
    var message: String?
    /// The family asked for last, and the setting it replaces. A download that ends later is chosen only if the
    /// setting is still that one: nothing else, not even a Font segment, was chosen since.
    @ObservationIgnored private var requested: (family: String, replacing: String?)?
    @ObservationIgnored private var previews: [String: Font] = [:]

    private var chosen: String? { Preferences.store.string(forKey: Preferences.editorFont) }

    func load() async {
        refresh()
        downloadable = await FontLibrary.downloadableFamilies()
    }

    func families(_ source: Source) -> [String] {
        let all =
            switch source {
            case .added: added
            case .installed: installed
            case .downloadable: downloadable
            }
        return query.isEmpty ? all : all.filter { $0.localizedStandardContains(query) }
    }

    var nothingMatches: Bool {
        !query.isEmpty && [Source.added, .installed, .downloadable].allSatisfy { families($0).isEmpty }
    }

    /// Uses the family at once, or once the system has downloaded it.
    func choose(_ family: String) {
        requested = (family, chosen)
        message = nil
        guard downloadable.contains(family) else { return select(family) }
        guard downloading.insert(family).inserted else { return }
        Task {
            defer { downloading.remove(family) }
            do {
                try await FontLibrary.download(family)
                downloadable.removeAll { $0 == family }
                refresh()
                if let requested, requested.family == family, requested.replacing == chosen { select(family) }
            } catch {
                message = String(
                    localized: "“\(family)” could not be downloaded. Check the internet connection and try again.")
            }
        }
    }

    func addFiles() {
        let panel = NSOpenPanel()
        panel.allowedContentTypes = [.font]
        panel.allowsMultipleSelection = true
        panel.message = String(localized: "Choose font files. Leaf keeps a copy and uses it only in Leaf.")
        NSApp.activate()  // the sheet never activates the app, but a modal open panel needs it
        guard panel.runModal() == .OK else { return }
        do {
            let families = try FontLibrary.add(panel.urls, to: Preferences.fontsFolder)
            message = nil
            refresh()
            if let family = families.first {
                requested = (family, chosen)
                select(family)
            }
        } catch FontLibraryError.notAFont(let file) {
            message = String(localized: "“\(file.lastPathComponent)” is not a font file.")
        } catch {
            message = String(localized: "The font could not be added: \(error.localizedDescription)")
        }
    }

    func remove(_ family: String) {
        do {
            try FontLibrary.remove(family: family, from: Preferences.fontsFolder)
            message = nil
        } catch {
            message = String(localized: "The font could not be removed: \(error.localizedDescription)")
        }
        refresh()
        // The Mac may have the same family; only one that is gone gives way to the default face.
        if chosen == family, !installed.contains(family) { select(EditorFont.system.rawValue) }
    }

    /// The family's own face for its name, unless the face cannot spell it: symbol fonts, scripts without Latin
    /// letters.
    func preview(_ family: String) -> Font {
        if let preview = previews[family] { return preview }
        var preview = Font.leafBody
        if let font = NSFontManager.shared.font(withFamily: family, traits: [], weight: 5, size: 14) {
            let face = font as CTFont
            let symbolic =
                CTFontGetSymbolicTraits(face).rawValue & CTFontSymbolicTraits.traitClassMask.rawValue
                == CTFontStylisticClass.symbolicClass.rawValue
            let characters = Array(family.utf16)
            var glyphs = [CGGlyph](repeating: 0, count: characters.count)
            if !symbolic, CTFontGetGlyphsForCharacters(face, characters, &glyphs, characters.count) {
                preview = Font(face)
            }
        }
        previews[family] = preview
        return preview
    }

    private func refresh() {
        added = FontLibrary.addedFonts(in: Preferences.fontsFolder).keys
            .sorted { $0.localizedStandardCompare($1) == .orderedAscending }
        installed = FontLibrary.installedFamilies().filter { !added.contains($0) }
    }

    private func select(_ family: String) {
        Preferences.store.set(family, forKey: Preferences.editorFont)
    }
}

/// Every font beyond the four in the Font row, in a card over Settings, inside the sheet (ADR-0012).
struct FontChooser: View {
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
