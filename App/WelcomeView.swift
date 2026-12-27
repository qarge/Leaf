// SPDX-License-Identifier: PolyForm-Noncommercial-1.0.0
// Copyright (c) 2026 qarge

import Editor
import KeyboardShortcuts
import SwiftUI

/// The first-launch tour, one idea per step over a moving gradient: what Leaf is, the key that summons it, the other
/// shortcuts, the look, the keys inside the sheet, and off you go.
struct WelcomeView: View {
    private enum Step: Int, CaseIterable {
        case hello, summon, shortcuts, look, inside, ready
    }

    /// The pages' width at most, in points, so their lines stay short in a wide sheet. Room for the five fonts
    /// beside their name in a sheet of the first size.
    private static let pageWidth: CGFloat = 480
    /// The footer's height at least, in points.
    private static let footerHeight: CGFloat = 64
    /// How far the next page rises into place, in points (DS-2.15).
    private static let stepRise: CGFloat = 12
    /// The hero symbols, over the accent's circle (DS-2.4).
    private static let leafSymbol = Font.system(size: 42, weight: .semibold)
    private static let checkSymbol = Font.system(size: 40, weight: .bold)
    /// Skip's text: plain, over the backdrop (DS-3.3).
    private static let skipInk = Color.white.opacity(0.9)
    /// The size the main shortcut's keys are drawn at, as the summon page's picture.
    private static let summonKeysSize: CGFloat = 24

    /// Keeps the folder choice waiting while a restore runs.
    let backups: BackupModel
    /// Closes the tour.
    let onStart: () -> Void
    /// After another notes folder was chosen, as from Settings.
    let onNotesFolderChange: (URL) -> Void

    @State private var step = Step.hello
    /// Counts shortcut changes, so the rules' marks beside every recorder are worked out again.
    @State private var shortcutsChanged = 0
    /// The notes folder last chosen lies in the archive, and was not taken.
    @State private var isFolderRefused = false
    /// The font chooser, over the tour while it is open.
    @State private var fontChooser: FontChooserModel?
    @FocusState private var isFocused: Bool
    @AppStorage(Preferences.notesFolderPath) private var notesFolderPath = Preferences.defaultNotesFolder.path

    var body: some View {
        ZStack {
            // Opaque, whatever the transparency setting (the owner's choice, 2026-12-05).
            WelcomeBackdrop(hueShift: Double(step.rawValue) * WelcomeBackdrop.hueStep)
                .gesture(WindowDragGesture())
                .allowsWindowActivationEvents(true)

            VStack(spacing: 0) {
                // Clear over the backdrop, not a toolbar strip (DS-3.16).
                HStack(spacing: 0) {
                    Spacer(minLength: 0)
                    if step != .ready {
                        Button("Skip", action: onStart)
                            .buttonStyle(SoftButtonStyle(shape: Capsule(), isRaised: false))
                            .font(.leafCallout.weight(.semibold))
                            .foregroundStyle(Self.skipInk)
                            .padding(.horizontal, Look.Space.l)
                            .padding(.vertical, Look.Space.xs)
                            .pointerStyle(.default)
                            .accessibilityIdentifier("welcomeSkip")
                    }
                }
                .frame(height: Look.toolbarHeight)
                .padding(.horizontal, Look.Inset.toolbar)

                Spacer(minLength: 0)
                // A page taller than the sheet pushed the toolbar and the footer past its edges (DS-3.17): one that
                // does not fit leaves its art out, and one that still does not fit scrolls.
                ViewThatFits(in: .vertical) {
                    page
                    page.environment(\.showsWelcomeArt, false)
                    ScrollView { page.environment(\.showsWelcomeArt, false) }.scrollBounceBehavior(.basedOnSize)
                }
                .id(step)
                .transition(Self.stepTransition)
                .frame(maxWidth: Self.pageWidth)
                .padding(.horizontal, Look.Space.xxxl)
                Spacer(minLength: 0)

                footer
            }
        }
        .animation(.easeOut(duration: Look.Motion.slow), value: step)
        .focusable()
        .focusEffectDisabled()
        .focused($isFocused)
        .onAppear { DispatchQueue.main.async { isFocused = true } }  // once it is there (CV-11.6)
        .overlay {
            if let fontChooser {
                FontChooserView(model: fontChooser) { self.fontChooser = nil }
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

    /// One step to the next (DS-2.15): the next page rises into place with a fade as the last one fades out.
    private static var stepTransition: AnyTransition {
        .asymmetric(
            insertion: .opacity.combined(with: .offset(y: stepRise)).animation(.easeOut(duration: Look.Motion.slow)),
            removal: .opacity.animation(.easeOut(duration: Look.Motion.quick)))
    }

    // MARK: Pages

    @ViewBuilder
    private var page: some View {
        let _ = shortcutsChanged  // read so the marks and the main shortcut's keys follow every change
        switch step {
        case .hello:
            WelcomePage(
                "Welcome to Leaf",
                "A sheet of paper that floats over everything. Write in Markdown; Leaf saves every keystroke."
            ) {
                HeroMark(systemImage: "leaf.fill", font: Self.leafSymbol)
            }
        case .summon:
            WelcomePage(
                "Always one keystroke away",
                "Press it in any app, even a full-screen one. Press it again, or Esc, and the sheet steps aside."
            ) {
                KeyCombo(shortcut: KeyboardShortcuts.Name.toggleSheet.label, size: Self.summonKeysSize)
                    .shadow(color: Look.Shadow.card.color, radius: Look.Shadow.card.radius, y: Look.Shadow.card.y)
            } content: {
                ScreenCard {
                    ShortcutRecorderRow(.toggleSheet, title: "Show or Hide the Sheet") { shortcutsChanged += 1 }
                }
            }
        case .shortcuts:
            WelcomePage("Shortcuts that work everywhere", "Keep them, or record your own. They also live in Settings.")
            {
                IconTile(systemImage: "command", colors: Look.Tile.shortcuts, size: Look.TileSize.hero)
            } content: {
                ScreenCard {
                    ShortcutRecorderRow(.newNote, title: "New Note") { shortcutsChanged += 1 }
                    ShortcutRecorderRow(.gallery, title: "Show Gallery") { shortcutsChanged += 1 }
                    ShortcutRecorderRow(.todaysNote, title: "Today’s Note") { shortcutsChanged += 1 }
                }
            }
        case .look:
            WelcomePage("Make it yours", "Light or dark, the accent you like, and the face you like to write in.") {
                IconTile(systemImage: "paintpalette.fill", colors: Look.Tile.appearance, size: Look.TileSize.hero)
            } content: {
                ScreenCard {  // Settings' choices, but the transparency (the owner's choice, 2026-12-05)
                    SettingRow("Theme") { ThemePicker() }
                    SettingRow("Accent color") { GradientSwatches() }
                    SettingRow("Font") { EditorFontPicker { fontChooser = FontChooserModel() } }
                }
            }
        case .inside:
            WelcomePage("Inside the sheet", "A few keys go a long way. The last one shows all of them at any time.") {
                IconTile(systemImage: "keyboard.fill", colors: Look.Tile.keys, size: Look.TileSize.hero)
            } content: {
                ScreenCard {
                    Grid(alignment: .leading, horizontalSpacing: Look.Space.xl, verticalSpacing: Look.Space.m) {
                        // By place: two commands without a shortcut have the same dash.
                        ForEach(Array(Self.insideKeys.enumerated()), id: \.offset) { _, item in
                            GridRow {
                                KeyCombo(shortcut: item.key)
                                Text(item.title)
                            }
                        }
                    }
                }
            }
        case .ready:
            WelcomePage("You are all set", "Your notes are plain Markdown files, in a folder you choose.") {
                HeroMark(systemImage: "checkmark", font: Self.checkSymbol)
            } content: {
                ScreenCard {  // the subtitle says what the files are (the owner's report, 2026-12-05)
                    FolderRow(
                        title: "Notes", path: notesFolderPath,
                        detail: "Pick a folder in iCloud Drive to have them on every Mac.",
                        chooseName: "Choose Notes Folder", onChoose: chooseNotesFolder
                    )
                    // A restore started in Settings opens its folder anew as it ends, over one chosen meanwhile.
                    .disabled(backups.isRestoring)
                    if isFolderRefused { ArchiveHoldsNotesLine() }
                }
            }
        }
    }

    private static var insideKeys: [(key: String, title: LocalizedStringKey)] {
        [
            (KeyboardShortcuts.Name.sheetNewNote.label, "New Note"),
            (KeyboardShortcuts.Name.sheetGallery.label, "Show Gallery"),
            (KeyboardShortcuts.Name.sheetSearch.label, "Search All Notes"),
            (KeyboardShortcuts.Name.sheetFind.label, "Find in Note"),
            (KeyboardShortcuts.Name.sheetShortcuts.label, "Keyboard Shortcuts"),
        ]
    }

    /// The step mark in the middle, whichever buttons stand beside it: between them, it moved with their widths.
    private var footer: some View {
        ZStack {
            StepMark(step: step.rawValue, count: Step.allCases.count)
            HStack(spacing: 0) {
                if step != .hello {
                    SoftTextButton(title: "Back", isProminent: true) { go(-1) }  // painted like Next (DS-3.3)
                        .accessibilityIdentifier("welcomeBack")
                }
                Spacer()
                if step == .ready {
                    SoftTextButton(title: "Start Writing", isProminent: true, action: onStart)
                        .accessibilityIdentifier("startWritingButton")
                } else {
                    SoftTextButton(title: "Next", isProminent: true) { go(1) }
                        .accessibilityIdentifier("welcomeNext")
                }
            }
        }
        .padding([.horizontal, .bottom], Look.Inset.panel)
        .frame(minHeight: Self.footerHeight)
    }

    // MARK: Actions

    private func chooseNotesFolder() {
        guard let url = OpenPanel.chooseNotesFolder(from: notesFolderPath) else { return }
        isFolderRefused = !Preferences.canKeepNotes(in: url, besideArchive: Preferences.archiveFolder?.path ?? "")
        guard !isFolderRefused else { return }
        notesFolderPath = url.path
        onNotesFolderChange(url)
    }

    private func go(_ delta: Int) {
        guard let next = Step(rawValue: step.rawValue + delta) else { return }
        step = next
    }
}

extension EnvironmentValues {
    /// Whether Welcome's pages show their pictures: off on a sheet too short for them. Not private: the
    /// views of this file use it.
    @Entry fileprivate var showsWelcomeArt = true
}

/// A step's page: its picture, its title over the backdrop, and what it offers.
private struct WelcomePage<Art: View, Content: View>: View {
    /// Text over the backdrop, with a shadow that keeps it legible on the light parts of the colour.
    private static var ink: Color { .white }
    private static var subtitleInk: Color { .white.opacity(0.88) }
    private static var inkShadow: Look.Shadow { Look.Shadow(color: .black.opacity(0.18), radius: 8, y: 2) }
    /// The subtitle's face, between the body and a headline (DS-2.4).
    private static var subtitleFont: Font { .system(size: 15, weight: .medium) }

    @Environment(\.showsWelcomeArt) private var showsArt
    let title: LocalizedStringKey
    let subtitle: LocalizedStringKey
    @ViewBuilder let art: Art
    @ViewBuilder let content: Content

    init(
        _ title: LocalizedStringKey, _ subtitle: LocalizedStringKey, @ViewBuilder art: () -> Art,
        @ViewBuilder content: () -> Content = { EmptyView() }
    ) {
        self.title = title
        self.subtitle = subtitle
        self.art = art()
        self.content = content()
    }

    var body: some View {
        VStack(spacing: Look.Space.xl) {
            if showsArt { art }
            VStack(spacing: Look.Space.m) {
                Text(title).font(.leafLargeTitle).foregroundStyle(Self.ink)
                Text(subtitle)
                    .font(Self.subtitleFont)
                    .foregroundStyle(Self.subtitleInk)
                    .multilineTextAlignment(.center)
                    .fixedSize(horizontal: false, vertical: true)
            }
            .shadow(color: Self.inkShadow.color, radius: Self.inkShadow.radius, y: Self.inkShadow.y)
            content
        }
    }
}

/// The first and last steps' picture: a white symbol on the accent's circle, in a pale ring. A picture only: VoiceOver
/// read the leaf as "Leaf" and the check as "Selected" (DS-3.26).
private struct HeroMark: View {
    /// The ring's and the circle's sides, in points.
    private static let ringSize: CGFloat = 118
    private static let circleSize: CGFloat = 92
    private static let ring = Color.white.opacity(0.18)
    private static let symbolInk = Color.white

    let systemImage: String
    let font: Font

    var body: some View {
        ZStack {
            Circle().fill(Self.ring).frame(width: Self.ringSize, height: Self.ringSize)
            Circle().fill(Look.brand).frame(width: Self.circleSize, height: Self.circleSize)
                .shadow(color: Look.Shadow.card.color, radius: Look.Shadow.card.radius, y: Look.Shadow.card.y)
            Image(systemName: systemImage).font(font).foregroundStyle(Self.symbolInk)
        }
        .accessibilityHidden(true)
    }
}

/// A dot for each step, the current one long; VoiceOver hears which step of how many (DS-3.15).
private struct StepMark: View {
    /// The dots' height, and the current one's length, in points.
    private static let dot: CGFloat = 7
    private static let currentLength: CGFloat = 20
    private static let current = Color.white.opacity(0.95)
    private static let other = Color.white.opacity(0.4)

    let step: Int
    let count: Int

    var body: some View {
        HStack(spacing: Look.Space.s) {
            ForEach(0..<count, id: \.self) { item in
                Capsule()
                    .fill(item == step ? Self.current : Self.other)
                    .frame(width: item == step ? Self.currentLength : Self.dot, height: Self.dot)
            }
        }
        .accessibilityElement()
        .accessibilityLabel(Text("Step \(step + 1) of \(count)"))
        .accessibilityIdentifier("welcomeStep")
    }
}

/// Abstract wallpaper for the tour: a slowly drifting mesh gradient with soft blobs of colour. `hueShift` gives
/// every step its own palette, and the change animates. Scenery, not a control: its values are its own (DS-2.15).
private struct WelcomeBackdrop: View {
    /// How far each step turns the hues, as a share of the colour wheel.
    static let hueStep = 0.07
    private static let hueChange = Animation.easeInOut(duration: 0.8)
    private static let meshHues: [Double] = [0.42, 0.50, 0.58, 0.36, 0.47, 0.72, 0.30, 0.86, 0.95]
    /// The mesh's middle point, a little deeper than the rest.
    private static let middle = 4
    private static let blobHues: [Double] = [0.55, 0.80, 0.40]
    /// A blob's side and blur, in points, and how much of it shows.
    private static let blobSize: CGFloat = 260
    private static let blobBlur: CGFloat = 70
    private static let blobOpacity = 0.45
    /// How far a blob wanders from the middle, in points, and how fast, across and down.
    private static let blobTravel = CGSize(width: 150, height: 110)
    private static let blobSpeed = (across: 0.21, down: 0.17)
    /// A shade over the colour, so the white text reads.
    private static let shade = Color.black.opacity(0.12)
    /// The two wave lines' ink and widths, and how fast they travel.
    private static let waveInk = Color.white.opacity(0.14)
    private static let secondWaveInk = Color.white.opacity(0.1)
    private static let waveWidth: CGFloat = 1.5
    private static let secondWaveWidth: CGFloat = 1
    private static let waveSpeed = 0.35

    var hueShift: Double

    var body: some View {
        TimelineView(.animation) { timeline in
            let time = timeline.date.timeIntervalSinceReferenceDate
            ZStack {
                MeshGradient(width: 3, height: 3, points: points(at: time), colors: colors)
                ForEach(Self.blobHues.indices, id: \.self) { index in
                    Circle()
                        .fill(color(Self.blobHues[index], saturation: 0.85, brightness: 0.9))
                        .frame(width: Self.blobSize, height: Self.blobSize)
                        .blur(radius: Self.blobBlur)
                        .opacity(Self.blobOpacity)
                        .offset(blobOffset(index, at: time))
                        .blendMode(.plusLighter)
                }
                Self.shade
                // A faint wave line, for a little structure in the colour.
                Wave(phase: time * Self.waveSpeed).stroke(Self.waveInk, lineWidth: Self.waveWidth)
                Wave(phase: time * Self.waveSpeed + 1.7, amplitude: 22)
                    .stroke(Self.secondWaveInk, lineWidth: Self.secondWaveWidth)
            }
            .drawingGroup()
        }
        .ignoresSafeArea()
        .animation(Self.hueChange, value: hueShift)
    }

    private var colors: [Color] {
        Self.meshHues.enumerated().map { index, hue in
            index == Self.middle
                ? color(hue, saturation: 0.78, brightness: 0.72) : color(hue, saturation: 0.82, brightness: 0.8)
        }
    }

    private func color(_ hue: Double, saturation: Double, brightness: Double) -> Color {
        let shifted = (hue + hueShift).truncatingRemainder(dividingBy: 1)
        return Color(hue: shifted, saturation: saturation, brightness: brightness)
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
        return CGSize(
            width: Self.blobTravel.width * sin(time * Self.blobSpeed.across + phase),
            height: Self.blobTravel.height * cos(time * Self.blobSpeed.down + phase * 1.3))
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
