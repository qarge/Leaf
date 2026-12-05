// SPDX-License-Identifier: PolyForm-Noncommercial-1.0.0
// Copyright (c) 2026 qarge

import Editor
import KeyboardShortcuts
import SwiftUI

/// The first-launch tour, one idea per step over a moving gradient: what Leaf is, the key that summons it, the other
/// shortcuts, the look, the keys inside the sheet, and off you go.
struct WelcomeView: View {
    let onStart: () -> Void
    /// After another notes folder was chosen, as from Settings.
    let onNotesFolderChange: (URL) -> Void

    private enum Step: Int, CaseIterable {
        case hello, summon, shortcuts, look, inside, ready
    }

    @State private var step = Step.hello
    /// Counts shortcut changes, so the rules' marks beside every recorder are worked out again.
    @State private var shortcutsChanged = 0
    /// The font chooser, over the tour while it is open.
    @State private var fontChooser: FontChooserModel?
    @FocusState private var focused: Bool
    @AppStorage(Preferences.theme, store: Preferences.store) private var theme = Theme.system.rawValue
    @AppStorage(Preferences.sheetTransparency, store: Preferences.store) private var transparency = Preferences
        .defaultTransparency
    @AppStorage(Preferences.notesFolderPath) private var notesFolderPath = Preferences.defaultNotesFolder.path

    var body: some View {
        ZStack {
            WelcomeBackdrop(hueShift: Double(step.rawValue) * 0.07)
                .opacity(1 - min(max(transparency, 0), 1))  // in place of the paper, which hides under the tour
                .gesture(WindowDragGesture())
                .allowsWindowActivationEvents(true)

            VStack(spacing: 0) {
                HStack {
                    Spacer()
                    if step != .ready {
                        Button("Skip", action: onStart)
                            .buttonStyle(SoftButtonStyle(shape: Capsule(), isRaised: false))
                            .font(.leafCallout.weight(.semibold))
                            .foregroundStyle(.white.opacity(0.9))
                            .padding(.horizontal, 10)
                            .padding(.vertical, 4)
                            .pointerStyle(.default)
                            .accessibilityIdentifier("welcomeSkip")
                    }
                }
                .frame(height: Look.toolbarHeight)
                .padding(.horizontal, 12)

                Spacer(minLength: 0)
                // A page taller than the sheet pushed the toolbar and the footer past its edges (DS-3.17): one that
                // does not fit leaves its art out, and one that still does not fit scrolls.
                ViewThatFits(in: .vertical) {
                    page(showsArt: true)
                    page(showsArt: false)
                    ScrollView { page(showsArt: false) }.scrollBounceBehavior(.basedOnSize)
                }
                .id(step)
                .transition(.asymmetric(insertion: .opacity.combined(with: .offset(y: 12)), removal: .opacity))
                .frame(maxWidth: 440)
                .padding(.horizontal, 24)
                Spacer(minLength: 0)

                footer
            }
        }
        .foregroundStyle(.white)
        .animation(.spring(duration: 0.45), value: step)
        .focusable()
        .focusEffectDisabled()
        .focused($focused)
        .onAppear { DispatchQueue.main.async { focused = true } }  // once it is there (CV-11.6)
        .overlay {
            if let fontChooser {
                FontChooser(model: fontChooser) { self.fontChooser = nil }.accessibilityAddTraits(.isModal)
            }
        }
        // Keys the chooser leaves alone never turn the page under it.
        .onKeyPress(.rightArrow) {
            guard fontChooser == nil else { return .ignored }
            go(1)
            return .handled
        }
        .onKeyPress(.leftArrow) {
            guard fontChooser == nil else { return .ignored }
            go(-1)
            return .handled
        }
        .onKeyPress(.return) {
            guard fontChooser == nil else { return .ignored }
            step == .ready ? onStart() : go(1)
            return .handled
        }
        .onExitCommand(perform: onStart)
        // What floats over the tour closes when the sheet hides, as in Settings.
        .onReceive(NotificationCenter.default.publisher(for: .sheetDidHide)) { _ in fontChooser = nil }
    }

    // MARK: Pages

    @ViewBuilder
    private func page(showsArt: Bool) -> some View {
        switch step {
        case .hello:
            heading(
                showsArt: showsArt,
                "Welcome to Leaf",
                "A sheet of paper that floats over everything. Write in Markdown; Leaf saves every keystroke."
            ) {
                ZStack {
                    Circle().fill(.white.opacity(0.18)).frame(width: 118, height: 118)
                    Circle().fill(Look.brand).frame(width: 92, height: 92)
                        .shadow(color: .black.opacity(0.25), radius: 16, y: 8)
                    Image(systemName: "leaf.fill").font(.system(size: 42, weight: .semibold))
                }
                .accessibilityHidden(true)  // a picture (DS-3.26); VoiceOver read it as "Leaf"
            }
        case .summon:
            heading(
                showsArt: showsArt,
                "Always one keystroke away",
                "Press it in any app, even a full-screen one. Press it again, or Esc, and the sheet steps aside."
            ) {
                KeyCombo(shortcut: currentShortcut(.toggleSheet), size: 24)
                    .shadow(color: .black.opacity(0.2), radius: 12, y: 6)
            } content: {
                glassCard {
                    shortcutRow("Show or hide the sheet", .toggleSheet)
                }
            }
        case .shortcuts:
            heading(
                showsArt: showsArt, "Shortcuts that work everywhere",
                "Keep them, or record your own. They also live in Settings."
            ) {
                IconTile(systemImage: "command", colors: Look.Tile.shortcuts, size: Look.TileSize.hero)
            } content: {
                glassCard {
                    shortcutRow("New note", .newNote)
                    shortcutRow("All notes", .gallery)
                    shortcutRow("Today's note", .todaysNote)
                }
            }
        case .look:
            heading(
                showsArt: showsArt, "Make it yours",
                "Light or dark, see-through or solid, and the face you like to write in."
            ) {
                IconTile(systemImage: "paintpalette.fill", colors: Look.Tile.appearance, size: Look.TileSize.hero)
            } content: {
                glassCard {  // Settings' choices (the owner's look of 2026-12-05)
                    SettingRow("Theme") {
                        SoftSegments(
                            selection: $theme,
                            segments: [
                                .init(
                                    value: Theme.system.rawValue, systemImage: "circle.lefthalf.filled",
                                    label: "System"),
                                .init(value: Theme.light.rawValue, systemImage: "sun.max", label: "Light"),
                                .init(value: Theme.dark.rawValue, systemImage: "moon", label: "Dark"),
                            ])
                    }
                    SettingRow("Accent color") { GradientSwatches() }
                    SettingRow("Font") { EditorFontPicker { fontChooser = FontChooserModel() } }
                    SettingRow("Transparency") {
                        SoftSlider(value: $transparency, label: "Transparency").frame(width: 150)
                    }
                }
            }
        case .inside:
            heading(
                showsArt: showsArt, "Inside the sheet", "A few keys go a long way. ⌘/ shows all of them at any time."
            ) {
                IconTile(systemImage: "keyboard.fill", colors: Look.Tile.keys, size: Look.TileSize.hero)
            } content: {
                glassCard {
                    Grid(alignment: .leading, horizontalSpacing: 14, verticalSpacing: 10) {
                        ForEach(Self.insideKeys, id: \.key) { item in
                            GridRow {
                                KeyCombo(shortcut: item.key)
                                Text(item.what)
                            }
                        }
                    }
                }
            }
        case .ready:
            heading(
                showsArt: showsArt,
                "You're all set", "Your notes are plain Markdown files, in a folder you choose."
            ) {
                ZStack {
                    Circle().fill(.white.opacity(0.18)).frame(width: 118, height: 118)
                    Circle().fill(Look.brand).frame(width: 92, height: 92)
                        .shadow(color: .black.opacity(0.25), radius: 16, y: 8)
                    Image(systemName: "checkmark").font(.system(size: 40, weight: .bold))
                }
                .accessibilityHidden(true)  // a picture; VoiceOver called the check "Selected"
            } content: {
                glassCard {  // the owner's look of 2026-12-05
                    FolderRow(
                        title: "Notes", path: notesFolderPath,
                        detail: "Plain Markdown files. Pick a folder in iCloud Drive to have them on every Mac.",
                        chooseName: "Choose Notes Folder", choose: chooseNotesFolder)
                }
            }
        }
    }

    private static var insideKeys: [(key: String, what: LocalizedStringKey)] {
        [
            (KeyboardShortcuts.Name.sheetNewNote.label, "New note"),
            (KeyboardShortcuts.Name.sheetGallery.label, "All notes"),
            (KeyboardShortcuts.Name.sheetSearch.label, "Search notes"),
            (KeyboardShortcuts.Name.sheetFind.label, "Find in note"),
            (KeyboardShortcuts.Name.sheetShortcuts.label, "All shortcuts"),
        ]
    }

    /// The step mark in the middle, whichever buttons stand beside it: between them, it moved with their widths.
    private var footer: some View {
        ZStack {
            stepMark
            HStack {
                if step != .hello {
                    SoftTextButton(title: "Back") { go(-1) }
                        .accessibilityIdentifier("welcomeBack")
                }
                Spacer()
                if step == .ready {
                    SoftTextButton(title: "Start writing", isProminent: true, action: onStart)
                        .accessibilityIdentifier("startWritingButton")
                } else {
                    SoftTextButton(title: "Next", isProminent: true) { go(1) }
                        .accessibilityIdentifier("welcomeNext")
                }
            }
        }
        .foregroundStyle(.primary)
        .padding(.horizontal, 20)
        .padding(.bottom, 18)
        .frame(minHeight: 64)
    }

    // MARK: Pieces

    /// A dot for each step, the current one long; VoiceOver hears which step of how many (DS-3.15).
    private var stepMark: some View {
        HStack(spacing: 6) {
            ForEach(Step.allCases, id: \.self) { item in
                Capsule()
                    .fill(.white.opacity(item == step ? 0.95 : 0.4))
                    .frame(width: item == step ? 20 : 7, height: 7)
            }
        }
        .accessibilityElement()
        .accessibilityLabel(Text("Step \(step.rawValue + 1) of \(Step.allCases.count)"))
        .accessibilityIdentifier("welcomeStep")
    }

    private func heading(
        showsArt: Bool, _ title: LocalizedStringKey, _ subtitle: LocalizedStringKey, @ViewBuilder art: () -> some View,
        @ViewBuilder content: () -> some View = { EmptyView() }
    ) -> some View {
        VStack(spacing: 16) {
            if showsArt { art() }
            VStack(spacing: 8) {
                Text(title).font(.leafLargeTitle)
                Text(subtitle)
                    .font(.system(size: 15, weight: .medium))
                    .foregroundStyle(.white.opacity(0.88))
                    .multilineTextAlignment(.center)
                    .fixedSize(horizontal: false, vertical: true)
            }
            .shadow(color: .black.opacity(0.18), radius: 8, y: 2)
            content()
        }
    }

    private func glassCard(@ViewBuilder content: () -> some View) -> some View {
        VStack(alignment: .leading, spacing: 12) { content() }
            .font(.leafBody)
            .foregroundStyle(Color(nsColor: .labelColor))  // the page's white would vanish on the light glass
            .padding(16)
            .frame(maxWidth: .infinity, alignment: .leading)
            .glassSurface(in: RoundedRectangle(cornerRadius: 18))
    }

    /// Settings' row (DS-3.10): the rules' mark and the button that puts the default back.
    private func shortcutRow(_ title: LocalizedStringResource, _ name: KeyboardShortcuts.Name) -> some View {
        let _ = shortcutsChanged  // read so the marks follow every change
        return ShortcutRecorderRow(name: name, title: title, keys: name.label, issues: name.issues()) {
            shortcutsChanged += 1
        }
    }

    private func currentShortcut(_ name: KeyboardShortcuts.Name) -> String {
        name.label
    }

    private func chooseNotesFolder() {
        guard
            let url = FolderRow.chooseFolder(
                String(localized: "Choose a folder for your notes"), from: notesFolderPath),
            url.path != notesFolderPath
        else { return }
        notesFolderPath = url.path
        onNotesFolderChange(url)
    }

    private func go(_ delta: Int) {
        guard let next = Step(rawValue: step.rawValue + delta) else { return }
        step = next
    }
}

/// Abstract wallpaper for the tour: a slowly drifting mesh gradient with soft blobs of colour. `hueShift` gives
/// every step its own palette, and the change animates.
struct WelcomeBackdrop: View {
    var hueShift: Double

    var body: some View {
        TimelineView(.animation) { timeline in
            let time = timeline.date.timeIntervalSinceReferenceDate
            ZStack {
                MeshGradient(width: 3, height: 3, points: points(at: time), colors: colors)
                ForEach(0..<3, id: \.self) { index in
                    Circle()
                        .fill(color(Self.blobHues[index], saturation: 0.85, brightness: 0.9))
                        .frame(width: 260, height: 260)
                        .blur(radius: 70)
                        .opacity(0.45)
                        .offset(blobOffset(index, at: time))
                        .blendMode(.plusLighter)
                }
                Color.black.opacity(0.12)
                // A faint wave line, for a little structure in the colour.
                Wave(phase: time * 0.35).stroke(.white.opacity(0.14), lineWidth: 1.5)
                Wave(phase: time * 0.35 + 1.7, amplitude: 22).stroke(.white.opacity(0.1), lineWidth: 1)
            }
            .drawingGroup()
        }
        .ignoresSafeArea()
        .animation(.easeInOut(duration: 0.8), value: hueShift)
    }

    private static let meshHues: [Double] = [0.42, 0.50, 0.58, 0.36, 0.47, 0.72, 0.30, 0.86, 0.95]
    private static let blobHues: [Double] = [0.55, 0.80, 0.40]

    private var colors: [Color] {
        Self.meshHues.enumerated().map { index, hue in
            color(hue, saturation: index == 4 ? 0.78 : 0.82, brightness: index == 4 ? 0.72 : 0.8)
        }
    }

    private func color(_ hue: Double, saturation: Double, brightness: Double) -> Color {
        Color(hue: (hue + hueShift).truncatingRemainder(dividingBy: 1), saturation: saturation, brightness: brightness)
    }

    /// Corners stay put, edge points slide along their edge, the centre wanders.
    private func points(at time: Double) -> [SIMD2<Float>] {
        func drift(_ phase: Double, _ speed: Double = 0.35) -> Float { Float(0.12 * sin(time * speed + phase)) }
        return [
            [0, 0], [0.5 + drift(0), 0], [1, 0],
            [0, 0.5 + drift(1.3)], [0.5 + drift(2.1, 0.27), 0.5 + drift(0.7, 0.31)], [1, 0.5 + drift(2.9)],
            [0, 1], [0.5 + drift(4.2), 1], [1, 1],
        ]
    }

    private func blobOffset(_ index: Int, at time: Double) -> CGSize {
        let phase = Double(index) * 2.1
        return CGSize(width: 150 * sin(time * 0.21 + phase), height: 110 * cos(time * 0.17 + phase * 1.3))
    }
}

/// A gentle sine line across the view.
private nonisolated struct Wave: Shape {
    var phase: Double
    var amplitude: Double = 16

    func path(in rect: CGRect) -> Path {
        var path = Path()
        let midY = rect.height * 0.68
        path.move(to: CGPoint(x: 0, y: midY))
        for x in stride(from: 0, through: rect.width, by: 4) {
            let angle = Double(x) / Double(rect.width) * .pi * 2.4 + phase
            path.addLine(to: CGPoint(x: x, y: midY + amplitude * sin(angle)))
        }
        return path
    }
}
