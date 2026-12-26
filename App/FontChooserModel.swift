// SPDX-License-Identifier: PolyForm-Noncommercial-1.0.0
// Copyright (c) 2026 qarge

import AppKit
import CoreText
import Editor
import SwiftUI

/// What the font chooser lists and does (ADR-0012): font files added to Leaf, the families on this Mac and the ones
/// Apple offers to download. A choice goes straight into the `editorFont` setting.
@Observable
final class FontChooserModel {
    /// Where a family comes from; each is a section of the list.
    enum Source {
        case added
        case installed
        case downloadable
    }

    /// The size a family's name is written in, in points: `leafBody`'s.
    private static let previewSize: CGFloat = 14
    /// `NSFontManager`'s weight of a regular face, from 0 to 15.
    private static let regularWeight = 5
    /// The family asked for last, in any chooser, and the setting it replaces. A download that ends later is chosen
    /// only if it is still the last asked for and the setting is still that one: nothing else was chosen since, and a
    /// Font segment chosen meanwhile forgets it (`segmentChoice`), also when a later one goes back to the setting it
    /// replaced. Shared, so a closed chooser's download never wins over a later choice.
    private static var requested: (family: String, replacing: String?)?

    /// The families of the font files added to Leaf.
    private(set) var added: [String] = []
    /// The families on this Mac.
    private(set) var installed: [String] = []
    /// Read in the background: the catalogue takes a moment.
    private(set) var downloadable: [String] = []
    /// The families being downloaded.
    private(set) var downloading: Set<String> = []
    /// Narrows every section to the families whose names contain it.
    var query = ""
    /// What went wrong last, shown under the list.
    private(set) var message: String?
    @ObservationIgnored private var previews: [String: Font] = [:]
    /// The family in use, as the `editorFont` setting holds it; the chooser reads and writes the setting only here
    /// (CV-11.5). Read again at every reload, so a download that ends later sees a Font segment chosen since.
    private(set) var chosen = FontChooserModel.storedChoice

    // MARK: The setting

    /// The `editorFont` setting as the Font segments choose it: a face chosen there wins over a family still
    /// downloading, which no longer becomes the choice when it ends.
    static func segmentChoice(of setting: Binding<String>) -> Binding<String> {
        Binding(
            get: { setting.wrappedValue },
            set: {
                if $0 != setting.wrappedValue { requested = nil }  // an arrow at the end, or VoiceOver's press
                setting.wrappedValue = $0
            })
    }

    private static var storedChoice: String? { Preferences.store.string(forKey: Preferences.editorFont) }

    private func select(_ family: String) {
        Preferences.store.set(family, forKey: Preferences.editorFont)
        chosen = family
    }

    // MARK: The list

    /// Reads what there is; the ones to download come a moment later.
    func load() async {
        reload()
        downloadable = await FontLibrary.downloadableFamilies()
    }

    /// The families from `source` that the search lets through.
    func families(_ source: Source) -> [String] {
        let all =
            switch source {
            case .added: added
            case .installed: installed
            case .downloadable: downloadable
            }
        return query.isEmpty ? all : all.filter { $0.localizedStandardContains(query) }
    }

    /// The search leaves every section empty.
    var matchesNothing: Bool {
        !query.isEmpty && [Source.added, .installed, .downloadable].allSatisfy { families($0).isEmpty }
    }

    /// The family's own face for its name, unless the face cannot spell it: symbol fonts, scripts without Latin
    /// letters.
    func preview(_ family: String) -> Font {
        if let preview = previews[family] { return preview }
        var preview = Font.leafBody
        if let font = NSFontManager.shared.font(
            withFamily: family, traits: [], weight: Self.regularWeight, size: Self.previewSize)
        {
            let face = font as CTFont
            let isSymbolic =
                CTFontGetSymbolicTraits(face).rawValue & CTFontSymbolicTraits.traitClassMask.rawValue
                == CTFontStylisticClass.symbolicClass.rawValue
            let characters = Array(family.utf16)
            var glyphs = [CGGlyph](repeating: 0, count: characters.count)
            if !isSymbolic, CTFontGetGlyphsForCharacters(face, characters, &glyphs, characters.count) {
                preview = Font(face)
            }
        }
        previews[family] = preview
        return preview
    }

    private func reload() {
        do {
            added = try FontLibrary.addedFonts(in: Preferences.fontsFolder).keys
                .sorted { $0.localizedStandardCompare($1) == .orderedAscending }
        } catch {
            added = []
            Log.app.error("Could not read the added fonts: \(error.localizedDescription, privacy: .private)")
            message = String(localized: "Leaf could not read the added fonts: \(error.localizedDescription)")
        }
        installed = FontLibrary.installedFamilies().filter { !added.contains($0) }
        chosen = Self.storedChoice
    }

    // MARK: Choosing

    /// Uses the family at once, or once the system has downloaded it.
    func choose(_ family: String) {
        chosen = Self.storedChoice  // another chooser's download may have chosen a family since this one opened
        Self.requested = (family, chosen)
        message = nil
        guard downloadable.contains(family) else { return select(family) }
        guard downloading.insert(family).inserted else { return }
        // Holds the model past the chooser's closing: a download that ends then still chooses its family (CV-7.4).
        Task {
            defer { downloading.remove(family) }
            do {
                try await FontLibrary.download(family)
                downloadable.removeAll { $0 == family }
                reload()
                if let requested = Self.requested, requested.family == family, requested.replacing == chosen {
                    select(family)
                }
            } catch {
                Log.app.error("Could not download a font: \(error.localizedDescription, privacy: .private)")
                message = String(
                    localized: "“\(family)” could not be downloaded. Check the internet connection and try again.")
            }
        }
    }

    // MARK: Added files

    /// Asks for font files, keeps a copy of each and uses the first family in them, by name.
    func addFiles() {
        let files = OpenPanel.chooseFiles(
            String(localized: "Choose font files. Leaf keeps a copy and uses it only in Leaf."), of: [.font])
        guard !files.isEmpty else { return }
        do {
            let families = try FontLibrary.add(files, to: Preferences.fontsFolder)
            message = nil
            reload()
            if let family = families.first {
                Self.requested = (family, chosen)
                select(family)
            }
        } catch FontLibraryError.notAFont(let file) {
            reportAddError(String(localized: "“\(file.lastPathComponent)” is not a font file."))
        } catch FontLibraryError.refused(_, let reason) {
            reportAddError(String(localized: "Leaf could not add the font: \(reason)"))
        } catch {
            reportAddError(String(localized: "Leaf could not add the font: \(error.localizedDescription)"))
        }
    }

    private func reportAddError(_ words: String) {
        Log.app.error("Could not add a font: \(words, privacy: .private)")
        reload()  // the files before the one that failed are in
        message = words
    }

    /// Deletes the added font files of `family`.
    func remove(_ family: String) {
        do {
            try FontLibrary.remove(family: family, from: Preferences.fontsFolder)
            message = nil
        } catch {
            Log.app.error("Could not remove a font: \(error.localizedDescription, privacy: .private)")
            message = String(localized: "Leaf could not remove the font: \(error.localizedDescription)")
        }
        reload()
        // The Mac may have the same family, or a file could not be deleted; only one that is gone gives way to the
        // default face.
        if chosen == family, !installed.contains(family), !added.contains(family) { select(EditorFont.system.rawValue) }
    }
}
