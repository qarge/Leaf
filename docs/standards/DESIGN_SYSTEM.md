# Design system

Leaf's look and words: the tokens every view draws with, the rules of each component, and how the UI speaks. The owner
chose them in the interview of 2026-10-28 (phase 2 of the [cleanup](../audit/CLEANUP-2026-10-27.md)), from what the
[inventory](../audit/INVENTORY-2026-10-27.md) found; the rules of CLAUDE.md about the look moved here the same day.
Where the owner left a detail to Claude, the rule is marked **(C)**: Claude's choice, the value or word the code used
most, and on a tie the one on the scale or that changes least; a (C) rule chosen for another reason gives it. The mark
covers the sentence, row or bullet it ends (in a table's first cell, its row), or the whole rule when it is in the
rule's title. A (C) rule applies like any other until the owner changes it.

- **Where the tokens live.** `Look` and `Font.leaf…` in the app, in `App/Look.swift` ([CONVENTIONS.md
  CV-1.5](CONVENTIONS.md#1-files)); `EditorLook` in the Editor module, which cannot see the app, in
  `Sources/Editor/EditorLook.swift`.
- **The values here are the source.** A change of a value or a rule changes this document first. A literal in a view
  that this document gives a token for is a finding of `scripts/check-design.sh`, which fails CI.
- **Ids.** Each rule has an id (DS-n.m) for the drift report and the backlog: n is the section (§1 to §6), m counts the
  rules through the whole section, so DS-2.9 sits in §2.5. A subsection is cited with §, a rule with DS-. An id is never
  reused: a rule that moves to another section takes that section's next id and leaves its old one empty.
- **Visible changes.** A change that moves a value (a radius, a duration, a shadow) or how something looks or acts (a
  menu's placement, a key on a card) is named to the owner, to look at.
- **Before the cleanup.** What a value or a name was before the cleanup is in its
  [backlog](../audit/BACKLOG-2026-10-27.md) and [inventory](../audit/INVENTORY-2026-10-27.md), not here.
- **Shorthand.** In §3 a token drops `Look.` (`Radius.small` is `Look.Radius.small`) and a spacing step its group (`xs`
  is `Look.Space.xs`).
- **Scope** **(C)**. The look: every view and drawing in `App/` and `Sources/Editor/`, the AppKit windows included; not
  `Spikes/` or `UITests/`. The words: `App/Localizable.xcstrings`, `App/Services/*.lproj` and the Apple Events usage
  description in `project.yml`.
- **Risks** **(C)**. The English text is a string's key (CONVENTIONS.md CV-12.2), so a string §4 changes carries its
  Russian over, and the UI tests that find it by its label change in the same commit. A command §4 renames keeps its
  `KeyboardShortcuts.Name`, so nobody loses a shortcut.
- Code rules are in [CONVENTIONS.md](CONVENTIONS.md); storage and architecture in [CLAUDE.md](../../CLAUDE.md) and
  [ARCHITECTURE.md](../ARCHITECTURE.md).

Contents: [1. Principles](#1-principles) · [2. Tokens](#2-tokens) · [3. Components](#3-components) · [4.
Words](#4-words) · [5. Checking a screen](#5-checking-a-screen) · [6. After the cleanup](#6-after-the-cleanup)

## 1. Principles

**DS-1.1 Priorities:** data safety, then responsiveness, then features, then looks. No visual effect may make a
keystroke take more than 16 ms, or the sheet more than 100 ms to appear.

**DS-1.2 Everything stays inside the sheet.** The UI is built from the components of §3, not stock pickers, forms,
switches, popovers or separate windows. The exceptions: the system's own panels and viewers (`NSOpenPanel`,
`NSSavePanel`, `NSPrintOperation`, `NSAlert` through `presentAlert` ([CONVENTIONS.md
CV-6.5](CONVENTIONS.md#6-after-a-failure)), the emoji viewer, Touch ID); a sticky note's own window
(`StickyNoteWindow`); the editor's completion panel and its right-click menu, which holds Format and the table
commands; and the menu bar's menus (DS-3.22).

**DS-1.3 Glass floats, soft UI is touched.** Surfaces that float over the content are glass: cards, menus, bubbles, the
find bar. Controls are soft UI, matte and lit from the top left: buttons, segments, switches, fields, tracks, knobs.
Glass effects that nearly touch run into one another, so layered decorations (a stack's cards) are drawn matte.

**DS-1.5 Every visual value is a token** (§2). A view writes a bare literal only for 0, for 1 as an identity (full
opacity, no scale) and for 2 when it halves or doubles, as CONVENTIONS.md CV-10.1 has it. A value that belongs to one
component alone (its geometry, its timing, a tone of its own) is a named constant of that component ([CONVENTIONS.md
CV-10.3](CONVENTIONS.md#10-constants)), so `scripts/check-design.sh` passes a value named as a `static let` or
`static var` (the owner's choice, 2026-10-30).

**DS-1.6 One component draws each thing,** the one §3.1 lists for it. A screen does not rebuild a component with its
own modifiers; when a component lacks something a screen needs, the component gains it.

**DS-1.7 Two languages.** The UI is in English and Russian. Every string has both: `scripts/check-translations.sh`
checks the catalog, `scripts/check-design.sh` the Services strings and the Apple Events usage description.

## 2. Tokens

### 2.1 Spacing

**DS-2.1 Spacing and padding use the scale `Look.Space`.** Eight steps:

| Token | Points | Typical use |
|---|---|---|
| `xxs` | 2 | between segments, between a menu's rows, a title and its detail |
| `xs` | 4 | a menu header's bottom, above and below a menu's separator, small gaps beside a mark |
| `s` | 6 | a menu panel's inset, a menu row's vertical padding, icon and text in a segment |
| `m` | 8 | the gap between controls in a row, a toolbar's spacing, the parts of a `RoundCheck` row |
| `l` | 10 | a menu row's horizontal padding, a field's inset, icon and text in a menu row |
| `xl` | 12 | a toolbar's sides, a card's sections |
| `xxl` | 16 | a panel card's inset, the space between cards |
| `xxxl` | 24 | a question card's inset, a screen's margins |

- A padding computed from another value (indentation by heading level, a share of a control's size, the shortcut
  recorder's inset around its button) stays computed; the values it starts from are tokens. A ring's distance outside
  its shape (the segments' focus ring, 3) is the component's own geometry (DS-1.5).

**DS-2.2 Repeated insets have names on top of the scale,** `Look.Inset`. A view uses the name when one exists:

| Token | Value | For |
|---|---|---|
| `Look.Inset.dialog` | `xxxl` 24 | a question card |
| `Look.Inset.panel` | `xxl` 16 | a panel card, a card on a screen |
| `Look.Inset.menu` | `s` 6 | a menu panel around its rows |
| `Look.Inset.menuRow` | `l` 10 × `s` 6 | a menu row, horizontal × vertical |
| `Look.Inset.field` | `l` 10 | a field's text from its edge |
| `Look.Inset.toolbar` | `xl` 12 | the strip's sides |
| `Look.Inset.bubble` | `xl` 12 × `l` 10 | an `InfoMark` bubble |

- `Inset.panel` is a panel card's (DS-3.7); a `MenuPanel` takes `Inset.menu`.

### 2.2 Corner radii

**DS-2.3 Corners use `Look.Radius`,** four steps, and `Capsule()` for pill shapes:

| Token | Points | For |
|---|---|---|
| `small` | 8 | menu rows and their highlight, fields, small buttons, tile marks, the completion panel's rows |
| `medium` | 12 | menus, bubbles, the find bar, the completion panel |
| `large` | 16 | cards on a screen, panel cards, gallery tiles, Welcome's cards |
| `dialog` | 20 | question cards |

- The completion panel's radii and the editor's line widths (DS-2.13) live with the editor's other values (DS-3.23), on
  these steps; the editor cannot read `Look`.
- The gallery's list rows take `medium` **(C)**.
- A capsule is `Capsule()`, or a box of half its height, never a number written for it (the segments' 17 is half of 34).
- **Concentric corners.** A ring drawn outside a shape has the shape's radius plus the gap: the segments' focus ring, 3
  points outside a 17-point box, is 20. A shape that nearly fills another (inset by less than half the outer radius)
  has the outer radius minus the inset. Rows in menus and panel cards take `Radius.small` whatever holds them.
- A component whose corner grows with its size computes it from the size (`IconTile`: size × 0.28; `KeyCombo`: size ×
  0.42). That is its own geometry (DS-1.5).

### 2.3 Type

**DS-2.4 Text uses `Font.leaf…`,** fixed sizes in points (macOS has no Dynamic Type for these, and the system's body is
13, smaller than Leaf's):

| Token | Size | Weight | Design | For |
|---|---|---|---|---|
| `leafLargeTitle` | 30 | bold | rounded | Welcome's headlines |
| `leafTitle` | 17 | semibold | rounded | a screen's title, question cards, empty states |
| `leafHeadline` | 15 | semibold | | panel cards, sections |
| `leafBody` | 14 | regular | | rows, fields, buttons (semibold), text |
| `leafCallout` | 13 | regular | | secondary text, bubbles, segments (semibold) |
| `leafCaption` | 11.5 | medium | | small print, menu headers, messages, dates |
| `leafIcon` | 13 | semibold | | icons in rows, menus and dropdowns |
| `leafMark` | 11 | bold | | checks, chevrons and other small marks |

- A token is used as it is, with two changes allowed **(C)**: `.weight(.semibold)` for a button's text and a selected
  item, and `.monospaced()` or `.monospacedDigit()` for monospaced text and figures (`Font.leafCallout.monospaced()`
  for `TextArea`).
- Exceptions, each a named constant of its component: Welcome's hero symbols (40 bold, 42 semibold) and its subtitle;
  `SoftIconButton`'s symbol, 0.45 of the button's size; `IconTile`'s symbol, 0.5 of the tile's, and `RoundCheck`'s, 15
  **(C)**; `KeyCombo`'s keys, drawn at the combo's size; "No Label"'s symbol, as large as the swatches beside it (14).
- The editor's text has its own scale, from the font size the person chose (`EditorStyle`: base 15, headings × 1.6, 1.4,
  1.25, 1.1, 1.0, 0.95, code × 0.92 rounded, in blocks and inline alike).

### 2.4 Colour

**DS-2.5 Colours are named by meaning in `Look`.** A view never writes `.red`, `.orange`, `.secondary`, `Color.black` or
an opacity; it writes the token. Opacities live inside the tokens. A tone that belongs to one component alone (a round
button's symbol at primary 0.8, a label swatch's ring at 0.55 and "No Label" at 0.35, `KeyCombo`'s caps, an icon tile's
coloured shadow) is a named constant of it (DS-1.5) **(C)**.

| Token | What | Value |
|---|---|---|
| `Look.brand` | the accent as a gradient: selections, switches, the slider's track, the leaf mark | Settings → Accent color |
| `Look.accent` | the accent as one colour, its deeper end: checks, chosen icons, found words | Settings → Accent color |
| `Look.muted` | secondary text and icons | primary at 0.68 |
| `Look.faint` | tertiary text, an unchosen round check | primary at 0.5 |
| `Look.danger` | errors and destructive items and buttons | system red |
| `Look.accentPaint` | a painted prominent button | the accent's two colours, shaded in a deeper tone of it |
| `Look.dangerTop`, `dangerBottom`, `dangerShade` | a painted destructive button | RGB 0.95, 0.33, 0.32; 0.84, 0.19, 0.21; 0.45, 0.03, 0.07 |
| `Look.warning` | warnings, a rule's mark | system orange |
| `Look.pin` | the pin | system orange |
| `Look.hover` | a row or plain button under the pointer | primary at 0.06 |
| `Look.pressed` | the same while pressed | primary at 0.12 |
| `Look.hairline` | the toolbar's rule, separators | primary at 0.1 |
| `Look.paper` | the sheet of paper behind the text | the system's text background |
| `Look.toolbarFill` | the strip's background | `paper` at 0.5 |
| `Look.dimming` | the layer behind a card over a screen | black at 0.18 |
| `Look.focusRing` | the keyboard focus ring | accent at 0.75 |
| `Look.softTop` | a soft surface's lit top | light: white 0.985; dark: white 0.25 |
| `Look.softBottom` | its bottom, and the floor of a pressed-in track or field | light: RGB 0.90, 0.915, 0.935; dark: white 0.18 |
| `Look.softFill` | the soft surface | `softTop` to `softBottom`, top to bottom |
| `Look.softLight` | the light edge above it | white at 0.95; dark: white at 0.09 |
| `Look.softShade` | the shadow below it | light: RGB 0.45, 0.5, 0.6 at 0.32; dark: black at 0.6 |
| `Look.disabled` **(C)** | the opacity of a control that cannot act | 0.4 |

- `Look.mint` and `Look.teal` are the two ends of the mint accent and of the notes' tile. A control never uses them
  directly: it uses `Look.brand` or `Look.accent`, which follow the setting.
- Painted buttons (the accent, red) carry white text (DS-2.7).
- **Note labels** keep the system's colours (`NoteColor.swatch`), so they match Finder. With the editor's own system
  colours (DS-3.24), they are the only system hues outside `Look`.

**DS-2.6 Icon tiles take their gradient from `Look.Tile`,** named by subject:

| Token | Colours | Used by |
|---|---|---|
| `notes`, `general` | mint, teal | All Notes empty, Settings → General, Anywhere shortcuts |
| `notebook`, `storage`, `keys` | cyan, blue | notebooks, stacks, Settings → Storage, the sheet's keys |
| `trash` | red, pink | the trash, Delete Forever |
| `archive` | orange, brown | the archive question |
| `appearance` | pink, orange | Settings → Appearance, Welcome's look |
| `writing`, `fonts` | orange, red | Settings → Writing, the font chooser, Writing shortcuts |
| `sheet` | teal, blue | Settings → Sheet |
| `templates` | yellow, orange | Settings → Templates |
| `importing` | indigo, blue | Settings → Import |
| `backups` | green, teal | Settings → Backups, the backup list |
| `shortcuts`, `finding` | purple, indigo | Settings → Shortcuts, Find shortcuts, Welcome's shortcuts |
| `gallery` | pink, purple | Gallery shortcuts |
| `accent` | the accent's two colours | the lock, the restore question |

A new subject adds a row here first.

**DS-2.7 Light and dark.** Every colour token is defined for both appearances (`Look.dynamic`), is a system colour that
adapts, or is fixed by design: `mint`, `teal`, the accents and the danger paint. A fixed white or black appears only in
shadows, in `Look.dimming`, in the glass fallback's highlight, and on paint: a painted button's text, an icon tile's
symbol, a swatch's check. A template image is drawn in black: only its opacity counts.

### 2.5 Shadows and elevation

**DS-2.9 Glass has two elevations,** `Look.Shadow`:

| Token | Colour, radius, y | For |
|---|---|---|
| `menu` | black 0.18, 12, 4 | menus, bubbles, the find bar, the outline, More, the table's menu |
| `card` | black 0.2, 16, 6 | every card over a screen: questions and panels |

Welcome's hero circles take `card`. `glassSurface(in:)`'s own fallback shadow on macOS 15 is part of that
surface, not a token of its own.

**DS-2.10 Soft UI has three states, defined once each** (`softSurface`, `softInset`, `SoftButtonStyle`):

| State | Shadows (colour, blur radius at (x, y)) |
|---|---|
| raised | `softShade` 3 at (1.5, 2), `softLight` 2 at (−1, −1), a 0.5 edge of `softLight` |
| raised, under the pointer | `softShade` 5 at (1.5, 3), the rest as raised |
| inset (a track, a field, a pressed button) | inner `softShade` 2 at (1, 1.5), inner `softLight` 1.5 at (−1, −1) |

Every raised surface takes one of them: buttons, the toggle's and the slider's knobs, the new notebook's flying tile,
a stack's tile and row. A pressed button is inset. A painted button's shadows are part
of `SoftButtonStyle`'s paint, and `PressInStyle`'s blurred rim is part of that style.

### 2.6 Materials

**DS-2.11 Glass is `glassSurface(in:)`:** Liquid Glass on macOS 26; on macOS 15, `ultraThinMaterial` with a highlight.
The AppKit windows keep their `NSVisualEffectView` materials as named constants: the sheet `.hudWindow` behind the
window, a sticky note `.popover`, the completion panel `.menu`.

### 2.7 Strokes

**DS-2.13 Line widths are `Look.Stroke`** **(C)**: `thin` 0.5 (glass and soft edges, key caps), `line` 1
(separators, the toolbar's rule, a table's grid), `mark` 1.5 (a swatch's ring, a picture's hover frame), `ring` 2.5 (the
selected tile's outline, the focus ring, the chosen gradient swatch).

### 2.8 Motion

**DS-2.14 Three durations and three curves, `Look.Motion`:**

| Duration | Seconds | For |
|---|---|---|
| `quick` | 0.15 | hover, press, a fade out, a small change, the sheet sliding in and out (the owner's choice, 2026-12-03) |
| `standard` | 0.22 | menus, unfolding, a switch, a new place's notes coming in |
| `slow` | 0.35 | the sort and the filter, the new notebook's flight, Welcome's steps |

| Curve | For |
|---|---|
| ease out | something appearing, and something fading out: it fades from its first frame |
| ease in | something moving away: the sheet sliding out |
| snappy | something moving or changing size |

No other springs and no ease-in-out: `snappy` is SwiftUI's `.snappy(duration:)` with its own small bounce, and
`.spring`, `.bouncy` and `.interpolatingSpring` are not written (the owner's choice, 2026-10-29).

**DS-2.15 Animations come from `Look.Motion`.** One that several components share has a name there; any other is built
in its component from DS-2.14's durations and curves. A view never writes a duration as a number or an inline
`AnyTransition`. Where a row has two curves, the first is for coming in and the second for going; where DS-2.14 gives no
curve (a change in place), it is ease out **(C)**.

- **A hand-over overlaps.** When one view gives way to another in the same place (one place's notes to the next
  place's, one Welcome step to the next), the old one starts fading at once and the new one starts coming in while the
  old is still fading, so the two overlap briefly and there is never an empty frame. A view fading out uses ease out,
  never ease in, so it fades from its first frame (the owner's choice, 2026-11-04).

| Name | Duration | Curve | What it moves |
|---|---|---|---|
| `hover` | `quick` | ease out | a control's lift or highlight under the pointer |
| `press` | `quick` | ease out | a control pressing in, and back |
| `blend` **(C)** | `quick` | ease out | a colour or a mark changing in place: the filter's colour, the chosen icon |
| `menuIn` | `standard` | ease out | a menu: a 4-point drop and a fade |
| `menuOut` **(C)** | `quick` | ease out | a menu: a fade |
| `menu` | | | a menu's `.transition`: `menuIn` coming, `menuOut` going |
| `unfold` | `standard` | snappy | rows moving apart for what unfolds under one, which fades in |

- Built in their components from the same durations and curves, with no name of their own: a switch's knob (`standard`,
  snappy); the place switch (the old place fades out at `quick`, ease out; a third of the way into that fade the new
  one rises 10 points with a fade at `standard`, snappy, and the strip's name and width move with it; 0.27 s in all);
  the sort and the filter (`slow`, snappy: notes moving, coming and going); the new notebook's flight (`slow`, snappy);
  Welcome's step (`slow`: the next one rises 12 points with a fade, ease out, as the last one fades out at `quick`,
  ease out); the sheet's slide (`quick`, through AppKit's ease out and ease in); a `MessageLine` (`quick`, a fade
  in and out, ease out) **(C)**.

- Maximize the Sheet is the window's own resize, and AppKit times it.
- Exceptions, constants of their own components: `InkSymbol` (out 0.18 ease in, in 0.26 ease out after 0.04, blur
  2.5; nothing else animates its frame **(C)**), and Welcome's backdrop, which is
  scenery, not motion of a control (its hue drift of 0.8 s, its blobs).

**DS-2.16 Icons never move.** An icon never moves or changes size within its control in an animation. A change from one
symbol to another is an `InkSymbol` (the old one soaks away, the new one comes up in the same frame), the dropdown's
chevron included (`chevron.down` to `chevron.up`, never turned). No SF Symbols replace effects for a change of icon.
A colour change alone blends, with no redraw. The one motion allowed is the outline button's bounce after a jump
(`SoftIconButton(bounce:)`).

### 2.9 Sizes

**DS-2.18 Fixed sizes are named** **(C)**:

| Token | Points | What |
|---|---|---|
| `Look.toolbarHeight` | 46 | every screen's strip |
| `Look.controlHeight` | 30 | fields, dropdowns, the default icon button |
| `Look.segmentHeight` | 28 | a segment |
| `Look.IconButtonSize.large`, `.medium`, `.small` | 30, 26, 22 | round icon buttons |
| `Look.TileSize.small`, `.dialog`, `.hero` | 24, 40, 64 | icon tiles |
| `Look.rowIcon` | 18 × 16 | an icon's frame in a row, under the text's line |
| `Look.menuMinWidth` | 210 | a menu panel |
| `Look.Width.dialog`, `.panel` | 340, 420 | question cards, panel cards |
| `Look.panelHeight` | 520 | a panel with a list |
| `GalleryView.toolbarMinimum` | 490 | the sheet's narrowest |
| `GalleryView.tileSide` | 160 | a gallery tile |
| `GalleryView.placeWidth` | 222 | the place capsule |

## 3. Components

DS-1.6 holds for every component here.

### 3.1 The list

| Component | File | What it is |
|---|---|---|
| `glassSurface(in:)`, `softSurface(in:)`, `softInset(in:)`, `RaisedFill`, `InsetFill` | `Surfaces.swift` | the three surfaces (DS-1.3, DS-2.10); the soft fills on their own |
| `SheetToolbar` | `SheetToolbar.swift` | the strip at the top of every screen, the window's handle |
| `SoftButtonStyle`, `PressInStyle` | `ButtonStyles.swift` | how a soft control and a gallery note answer |
| `SoftIconButton` | `SoftIconButton.swift` | every round button |
| `SoftTextButton` | `SoftTextButton.swift` | every capsule button with words |
| `SoftToggle`, `SoftSlider`, `NumberField` | one file each | switch, slider, number |
| `SoftSegments` | `SoftSegments.swift` | a choice of a few, side by side or stacked |
| `SoftField`, `TextArea` | one file each | a line of text; a few lines |
| `ChoiceDropdown`, `DropdownLabel`, `dropdownMenus()` | `Dropdowns.swift` | a capsule with a menu dropping from it |
| `MenuPanel`, `MenuRow`, `MenuSeparator`, `ChoiceMenu`, `ActionMenu`, `MenuEvents` | `Menus.swift` | every menu |
| `InfoMark` | `InfoMark.swift` | a mark that shows its words in a bubble |
| `OverlayCard` | `OverlayCard.swift` | a card over a screen: a question or a panel |
| `ScreenCard` **(C)** | `ScreenCard.swift` | a card on a screen: Settings', the shortcuts', Welcome's |
| `SettingRow` | `SettingRow.swift` | a setting's name and control |
| `ShortcutRecorder` **(C)**, `ShortcutRecorderRow` | `ShortcutRecorder.swift` | every shortcut recorder; its row in Settings, the shortcuts and Welcome |
| `MessageLine`, `EmptyState` | one file each | a message; an empty screen or area |
| `IconTile`, `TileMark`, `KeyCombo`, `InkSymbol` | one file each | tile, mark on a tile, keys, a changing icon |
| `RoundCheck`, `ColorLabelRow`, `GradientSwatches` | one file each | a chosen-or-not row; label and accent swatches |

The types of one row share its file ([CONVENTIONS.md CV-1.1](CONVENTIONS.md#1-files)).

### 3.2 Buttons

**DS-3.1 `SoftButtonStyle`** is how every soft control answers. Under the pointer it lifts (the raised hover shadow) and
brightens by 0.012; pressed, or while what it opened shows (`staysPressed`, from `isActive`), it is inset. Unraised
(rows), it shows only `Look.hover` and `Look.pressed`. A painted button (`paint`: the accent for a prominent button, red
for a destructive one) presses in but keeps still and does not glow under the pointer.

**DS-3.2 Every round button is a `SoftIconButton`:** an SF Symbol at 0.45 of its size, in `large` (30, the default),
`medium` (26) or `small` (22), raised or not (`isBordered`), with hover and press. Its variants: destructive (a red
symbol, for a notebook's bin), and a text face for a short label in place of a symbol (the find bar's `.*`). A tint
draws the symbol in a token's colour (the filter button, in its label's colour) **(C)**. A button that opens a menu
stays pressed while the menu is open, and the other buttons keep working.

- Don't: a filter button, a notebook's delete, a grid of icons or a regex button drawn outside it.
- `InfoMark` and a shortcut's reset are not `SoftIconButton`s: they keep their 16 points (the reset sits inside its
  recorder, DS-3.10) and take hover and press from an unraised `SoftButtonStyle`.

**DS-3.3 Every capsule button with words is a `SoftTextButton`:** `leafBody` semibold, padding `xl` 12 by `s` 6,
raised; `prominent` paints it in the accent, `role: .destructive` in red. Welcome's Back is painted like its Next;
its Skip is plain white text over the backdrop, with no capsule (the owner's choices, 2026-12-05).

### 3.3 Menus

**DS-3.4 Every menu is a `MenuPanel` of `MenuRow`s.** The panel: glass in `Radius.medium`, `Shadow.menu`, `Inset.menu`,
at least `menuMinWidth`, rows `xxs` apart, an optional header in `leafCaption` and `Look.faint`. A row: the icon in
`leafIcon` in a `rowIcon` frame (16 high, under the text's line, so a tall symbol never makes its row taller), the title
in `leafBody`, an optional detail in `leafCaption`, `Inset.menuRow`, an unraised `SoftButtonStyle` in `Radius.small`.
This covers `ChoiceMenu`, `ActionMenu`, the places menu, the outline, the table's menu and More. The rows of the
notebook picker and of the lists inside panel cards (fonts, backups) are `MenuRow`s on the card, without a `MenuPanel`.

- **The check** is at the row's right, in `leafMark` and `Look.accent`. In a menu where any row can be checked, every
  row keeps the check's room, so the titles line up. A row with a button laid over its end (a notebook's pencil, the
  trash's …) keeps that button's room instead; in such a menu (the places menu) the chosen row shows its icon in
  `Look.accent` in place of the check.
- A destructive row is `Look.danger`, with a separator above it. A separator in a menu is a `Divider()` with `m` at the
  sides and `xs` above and below **(C)**.
- A row that cannot act is shown at `Look.disabled` and does nothing.

**DS-3.5 Placing a menu.** A menu drops 6 points under its button (`Look.Space.s`). A button in the left half of its
container opens the menu from its left edge, one in the right half from its right edge; a menu that would not fit moves
in, never closer than 8 points (`Look.Space.m`) to the edge of the screen it is drawn over **(C)**
(`DropdownMenus.x`). A menu that would
not fit under its button goes above it, or beside it when neither fits (the table's menu); More and the outline hang 4
points under the toolbar at the right **(C)**. A note's
right-click menu opens at the pointer and moves up to fit instead of flipping above it (`GalleryView.lift`). A menu
taller than the room it has (the sheet can be 200 points high) scrolls its rows under its header
(`MenuPanel.maxHeight`) **(C)**; a list on a card scrolls past 240 points.

**DS-3.6 How menus are drawn and closed.**

- A menu that drops from a control inside a stack is drawn by `dropdownMenus()` on the stack (an anchor preference),
  never as an overlay of the control: later siblings are drawn over such a menu and take its clicks (`zIndex` in a lazy
  stack does not help), and the control's accessibility label spreads to the menu's rows.
- The gallery's menus are overlays of the gallery, never children of its stack: a child placed by alignment guides
  widened the gallery and shifted it.
- While a menu is open, `MenuEvents` decides each click before any view sees it, like a Mac menu: a click in the menu
  goes to it; a right-click elsewhere closes it and goes on (so another note opens its menu); a scroll closes it and
  scrolls; a plain click beside it only closes it. Esc closes it.
- Menus come and go with `Look.Motion.menuIn` and `menuOut`, each menu with its own identity, so a note's menu opened at
  another note comes in anew. One in an AppKit view of its own over the text (the table's, More, the outline) is a
  `HostedMenu`, which moves the same way.
- The outline is the exception to the clicks: it lists the text beside it, so a plain click there closes it and also
  goes to the text, and a right-click or a scroll leaves it open.
- State set for a menu goes with the menu: a right-click outlines its note while the menu is open, read from the menu
  (`ItemMenu.target`), and never touches the selection.

The menu bar's menus are AppKit's: DS-3.22.

### 3.4 Cards over a screen

**DS-3.7 Every card over a screen is an `OverlayCard`,** in one of two layouts:

| | Question | Panel |
|---|---|---|
| For | a question before a destructive or large action | a picker or a list: notebooks, a stack, fonts, backups |
| Inset | `Inset.dialog` 24 | `Inset.panel` 16 |
| Corner | `Radius.dialog` 20 | `Radius.large` 16 |
| Width | `Width.dialog` 340 | `Width.panel` 420, `panelHeight` 520 when it scrolls |
| Title | `IconTile` 40 above a `leafTitle`, centred | `IconTile` 24 beside a `leafHeadline`, leading, a `SoftIconButton` × (26) at the right |
| Text | `leafCallout`, centred | as its content needs |
| Buttons | centred | at the right |

- Both cast `Shadow.card` and sit on `Look.dimming`, which catches every click outside the card: a click there is
  Cancel, and nothing behind the card receives it. The card alone is `.accessibilityAddTraits(.isModal)`, never the
  group with the dimming: an empty group made modal hid the whole of Settings.
- A card taller than the sheet scrolls, its dimming with it **(C)**.
- **Buttons in one order:** Cancel at the left, with `.keyboardShortcut(.cancelAction)` (Esc); the action at the right,
  painted red when it destroys. The action is `.defaultAction` (Return) only when it can be undone (trash, restore,
  archive, import, restore from a backup); on a card for an action that cannot be undone, Return does nothing (the
  owner's choice, 2026-10-29).
- Restore All, Empty Trash and every other confirmation ask on a card, wherever the gallery is.

### 3.5 Cards on a screen and settings

**DS-3.8 A card on a screen is a `ScreenCard`** **(C)**: glass in `Radius.large`, `Inset.panel`, `xl` between its parts,
an optional header (an `IconTile`, small, and a `leafHeadline` title; Welcome's cards have none), an optional detail
line in `leafCaption` and `Look.muted`: in Settings, on the shortcut screen and in Welcome.

**DS-3.9 A setting's row is a `SettingRow`:** the control beside the name while it fits, under it in a narrow sheet.
Every row with a name and a control uses it, Welcome's look rows and the templates included. A shortcut's row, the main
one's too, is a `ShortcutRecorderRow` (DS-3.10).

**DS-3.10 Every shortcut recorder is a `ShortcutRecorder`:** KeyboardShortcuts' `RecorderCocoa` at 160 points (its
SwiftUI view keeps to 130), the reset button inside it drawn like its ×, and a rule's words in an `InfoMark` beside it,
never under the row. Welcome's recorder is one too, so a rule's warning shows there.

### 3.6 Fields

**DS-3.11 Every line of text is a `SoftField`:** inset (`softInset`), `controlHeight` 30, `Inset.field`, `Radius.small`,
`leafBody`, an `accessibilityLabel` always (a placeholder alone goes silent once there is text). The bare variant sits
on glass without the inset surface: the find bar's fields. A field inside a menu row is exactly as tall as the row: it
stands on an unseen `MenuRow` (the places menu's name fields).

- Don't: a field with a surface, a height or a padding of its own.

### 3.7 Messages and empty states

**DS-3.12 A message is a `MessageLine`:** a symbol and a `leafCaption` text, no capsule, under what it is about. Its
kind sets the colour: info `Look.muted`, warning `Look.warning`, error `Look.danger`.

- Don't: a message in a capsule, or a caption coloured by hand.

**DS-3.13 An empty screen or area is an `EmptyState`:** an `IconTile` of 40, a `leafTitle` title, and one line in
`leafCallout` that says what to do ("Press ⌘N to write one."). An empty list inside a panel is one `Look.muted` line,
centred. A search or a filter that hides every note says "No matching notes", not that the place is empty.

### 3.8 Choices and marks

**DS-3.14 The chosen item has one mark per kind of control:** a menu row, the check at its right (in the places menu,
its icon in the accent, DS-3.4); a swatch, a ring (`Stroke.mark` for labels, `Stroke.ring` in the gradient for accents);
a segment, a raised pill with `Look.brand` content; a gallery tile, the accent outline at `Stroke.ring`; a row chosen or
not, a `RoundCheck` (a dash for a group partly chosen); a notebook's icon, pressed in. In Move to Notebook the place the
note is in keeps its check and is dimmed (DS-3.4), since the note cannot move there.

**DS-3.15 What only a colour or a mark shows also goes to VoiceOver** (DS-3.26): a label's colour, the pin, the current
notebook, a partly chosen group.

### 3.9 Screens, the gallery, icons and the menu bar

**DS-3.16 Every screen begins with a `SheetToolbar`** of `toolbarHeight`, `Look.toolbarFill` ruled off by a line of
`Look.hairline` at `Stroke.line`. Its empty parts drag the window. Welcome's top row is the exception: as tall, but
clear over its backdrop, with no strip and no rule (the owner's choice, 2026-12-05). A sticky note's window has its own
34-point strip, a constant of `StickyNoteWindow`.

**DS-3.17 Nothing reports a width larger than it is offered.** An overflowing child widens the whole screen, and
`NSHostingView` centres it, so everything slides past both edges. `SheetToolbar` takes `minWidth: 0`; the gallery
measures its columns from a `minWidth: 0` frame; fixed-width capsules give way through `ViewThatFits`, in which every
face but the last is `fixedSize` (the last is laid out in whatever room is left). `DropdownLabel`'s last face, the icon
alone, is `fixedSize` too, on purpose: a name squeezed there showed one clipped letter.

**DS-3.18 The sheet's narrowest is `GalleryView.toolbarMinimum`,** 490 points: the gallery's strip with its round
buttons and the place capsule at full size (`panel.minSize`). Its buttons never shrink; the search field goes under the
strip when it does not fit beside it. A new control in the strip adds to that sum, and so to the minimum. Never put into
the strip a control whose width is known only after it is laid out there: Restore All and Empty Trash did, and the
capsule swelled for a frame each time the trash opened.

**DS-3.19 The gallery.**

- Tiles are fixed `tileSide` squares, in fixed columns from the top left; a wider sheet adds a column.
- A note grows a fixed 2 points wider under the pointer and 5.6 narrower when pressed, in both layouts
  (`PressInStyle.hoverGrowth`, `pressDepth`), measured in points so a wide row moves as much as a tile.
- A list row keeps its preview line, empty for a note with nothing under its title. Dates keep a fixed width. A note's
  colour label and pin stand together: before the title in a tile's top left, at a row's left centred on its height.
- A note is outlined only while the arrow keys move a selection (`isSelectionShown`) or while
  its menu is open, never because it was opened last.
- The strip: layout, sort (the order's icon), filter (its icon alone, in its label's colour) and the place capsule at
  the left; Search, then New Note at the far right. No Settings button (the menu bar opens them, with Leaf's own nut,
  `NSImage.settingsNut`).

**DS-3.20 Text drawn in a gradient** (`Look.brand`) inside a group whose other texts change can lose its drawing once
the gradient moves on: such text gets a new identity whenever its style flips (`.id(isSelected)`, as the segments do). A
UI test can catch a blank control by its pixels (`hasInk`).

**DS-3.21 Icons the owner chose,** kept when a component changes: a notebook's rename button is `square.and.pencil` (a
pencil in a circle was tried; the owner chose the square), and the bin that replaces it while renaming sits centre on
centre with it; Show in Finder is `finder`, Move to Notebook… `arrow.forward.folder`. Both came with macOS 26: a
symbol newer than macOS 15 draws nothing there, so it is a `Look.Symbol` with an older one for it. In a menu (the menu
bar's, the sheet's or the gallery's), Settings is Leaf's own hex nut (`NSImage.settingsNut`), not the gear. The rule is
about menus only: outside them a gear may stay, such as the icon of Settings → General's card (the owner's choice,
2026-10-30).

**DS-3.22 The menu bar's menus** are AppKit's. The status menu hides `NSMenuItem.image`, so `showImageInTitle` puts each
icon into the title (13 points in a 20 × 16 box). A menu item without an icon has a nil image, not
`systemImage: ""` **(C)**.

### 3.10 The editor's drawing

**DS-3.23 The editor draws with `EditorLook`,** in the Editor module: one value per idea, on the same steps as `Look`
where a step fits. It holds the radii (a table `small` 8, a checkbox 3, a scroll bar 1.5, the completion panel
`medium` 12 and its rows `small` 8), the line widths, the room under a block that scrolls sideways (one value for tables
and pictures, 10), the copy label (11 points medium, `l` 10 from the right), the bullet, the
checkbox, the resize knob and the find highlights' opacities.

**DS-3.24 The editor follows Leaf's accent:** the app hands the Settings accent to `EditorStyle`, and the ticked
checkboxes, a picture's hover frame and tags are drawn in it. Links stay
`linkColor`; code highlighting, callout kinds, find highlights, a reminder's red and orange, the yellow
of `==highlight==` and the chosen row of the completion panel stay system colours. The editor's look in DS-3.23 and
DS-3.24 is the owner's choice of 2026-10-28, which narrows the earlier "redesign only the tables" (CLAUDE.md).

**DS-3.25 Focus mode dims by one factor** **(C)**: text through its colour's alpha, decorations through the context's
alpha, a picture's and a table's bars alike.

### 3.11 Accessibility

**DS-3.26 VoiceOver** (the audit of 2026-10-15, [report](../audit/VOICEOVER-2026-10-15.md)):

- A text field has an `accessibilityLabel`. A shortcut recorder is named by what the shortcut does.
- A control drawn by hand that has a value has a system control as its `accessibilityRepresentation` (`SoftSlider`);
  `accessibilityAdjustableAction` on a drawn view reached VoiceOver as an unknown element.
- A button's name says what a press does ("Choose Notes Folder", not "Choose…"; the trash's … button is named for what
  it unfolds); its state is its value (the layout button is "Layout", value "Grid"). A toggle-like row has On or Off as
  its value; a `RoundCheck` has On, Off or Mixed.
- What only a colour or a mark shows goes into the element's value (DS-3.15); what only a right-click reaches also
  answers VoiceOver's Show Menu (`.accessibilityAction(.showMenu)`).
- A card over a screen is modal, each card on its own (DS-3.7). A UI test reads what is behind a card only after it
  closes.
- Decorative pictures are `accessibilityHidden`: icon tiles, tile marks, a row's icon, Welcome's art.
- An `InfoMark` is named for what it marks; its words are its value.

## 4. Words

Every string is in English and Russian (DS-1.7).

### 4.1 Voice

**DS-4.1 Calm and complete.** No contractions ("cannot", "do not"); American spelling ("Centered", "Color"); curly
apostrophes (’) and quotes (“ ” in English, « » in Russian), never straight ones; the person is "you", «вы» in lower
case; an error speaks of "the note", not "your note". English uses no dashes. Russian uses an em dash (—) only where
its grammar asks for one (between subject and predicate with the verb left out) and an en dash in a range («А–Я»);
English writes a range out ("A to Z").

**DS-4.2 Full stops.** A message, a description and an empty state's line end with a full stop, sentence or not ("No
fonts match.", "Wrong password.", "Press ⌘N to write one."). A title, a button, a label, a menu item and an empty
state's title do not, sentence or not ("The trash is empty", "No notes yet"); nor do a segment, a setting's name, a placeholder
**(C)** and a file panel's prompt of one sentence ("Choose a folder for your notes"); a prompt of two has both.

**DS-4.3 Errors.** An error's title is "Leaf could not <verb> <object>" in English ("Leaf could not save the note") and
«Не удалось <действие>» in Russian, with no subject: «Не удалось сохранить заметку». A title that tells how things are,
where no action of Leaf's failed, says that ("The file is not there", "Reminders cannot show").

### 4.2 Capitals

**DS-4.4 Title Case** (Apple's HIG) for menu items, buttons, segment labels and the titles of screens, panel cards and
`ScreenCard`s; **sentence case** for setting names, descriptions, placeholders, messages, an empty state's title and
line, a Welcome step's title, what a fixed key does in the shortcut list ("Indent a list item"), and a question card's
title, which is a question ("Delete this note forever?"); a card with a field to fill in has its command's name instead
("Encrypt the Note", "Change Password"). A command's name is the same everywhere it appears, as the menu writes it: in
the shortcut list, in Welcome and to VoiceOver ("New Note", not "New note"). A note's own menus (the right-click menu,
More) and Leaf's menu in the menu bar say it in a word or two (the owner's request, 2026-10-06): "Delete" for "Delete
Note", "Sticky Note", "Markdown Source", "Today", "Quit". Two strings never differ only in capitals.

**DS-4.5 Ellipses.** One character, `…`. A command that needs more before it acts (a panel, a card, a form, a question)
has one; a command that acts at once or only shows a screen has none. The ellipsis belongs to a menu item or a button,
not to the command's name in the shortcut list or an accessibility label **(C)**.

- So Search All Notes and All Shortcuts (they only show a screen) have none, Empty… and Restore… in the trash's menu
  (they ask) have one, and Delete Notebook, an accessibility label, has none, like Edit Notebook.
- Settings… keeps its ellipsis, as in every Mac app. All Shortcuts is the button in Settings; the command it stands for
  is Keyboard Shortcuts.

### 4.3 Russian forms

**DS-4.6 A command is an infinitive** («Экспортировать…», «Найти в заметке…», «Импортировать»); the name of a submenu or
a section is a noun («Экспорт заметки», «Напоминание»); a setting is a noun («Прозрачность») or, for a switch, what Leaf
does while it is on («Показывать значок в Dock»); a request to the person (a panel's prompt, a placeholder, a
Welcome step's title) is the imperative with «вы» («Выберите папку…», «Повторите пароль»). The Format menu's style names
stay as they are («Жирный», «Курсив»).

**DS-4.7 The meaning never moves in translation:** "Restored." is «Возвращено.», not «Готово.»; "Put them back" is
«Вернуть их», not «Куда вернуть». A statistics line is one phrase with one capital («Слов: 120 · символов: 640 · чтение:
1 мин»), from one format string.

### 4.4 Verbs

**DS-4.8 One verb per action, in both languages:**

| Action | English | Russian |
|---|---|---|
| send a note or a notebook's notes to the trash | Delete (the menu bar: Delete Note) | Удалить |
| delete for good | Delete Forever… | Удалить навсегда… |
| take something off a note or out of Leaf, keeping the note and the files | Remove | Убрать (encryption: Снять шифрование) |
| bring back from the trash | Restore (Restore All…) | Вернуть (Вернуть все…) |
| bring back from the archive **(C)** | Unarchive | Вернуть из архива |
| bring back from a backup | Restore… | Восстановить… |
| unlock an encrypted note | Unlock | Открыть |
| quit Leaf | Quit Leaf (Quit in Leaf's own menu), Quit Anyway | Завершить Leaf, Всё равно завершить |
| choose | Choose (Select All and Select None stay, as macOS says them) | Выбрать; Выбрать все, Снять все |
| make something new **(C)** | New <thing> (New Note, New Notebook…) | Новая заметка, Новый блокнот… |
| add something that exists **(C)** | Add <thing> (Add Font File…, Add Row Above) | Добавить <что> (Добавить файл шрифта…, Добавить строку выше) |
| put into the text **(C)** | Insert <thing> (Insert Table) | Вставить <что> (Вставить таблицу) |
| copy | Copy | Скопировать (also `code-block.copy`) |

Not used as commands: "Move to Trash" (say Delete), "Move Back" and "Put back" (say Restore or Unarchive), and "Unarchive" for the
trash.

### 4.5 Terms

**DS-4.9 One word per thing:**

| Thing | English | Russian | Not |
|---|---|---|---|
| a note | note | заметка | |
| a folder of notes in Leaf | notebook | блокнот | folder |
| the floating window | sheet | лист | |
| the screen of notes | Gallery | Галерея | All Notes, Every Note for the screen |
| the place with every note outside the archive and the trash | All Notes | Все заметки | |
| the archive | archive (Archive) | архив | |
| the trash | trash, the Trash in a title | корзина | Bin |
| a note in its own window | sticky note | стикер | |
| a note's colour | label | метка | |
| the accent | accent color | цвет акцента | |
| a ready text for new notes | template | шаблон | |
| a pattern in find **(C)** | regular expression | выражение (регулярное выражение) | шаблон |
| a key combination | shortcut | сочетание клавиш; «сочетание» once it is clear | |
| an emoji code | shortcode | код эмодзи | |
| a backup | backup | резервная копия; «копия» only in a tight button | copy |
| Apple's notes app | Apple Notes | «Заметки»; the notebook its import makes is plain Заметки, since the report quotes it (the owner's choice, 2026-12-15) | Заметки Apple |
| an encrypted note | encrypted note | зашифрованная заметка | |
| a reminder | reminder | напоминание | |

- ⌃⌥G's command is Show Gallery.
- Russian words that would collide are split **(C)**: Layout «Раскладка» and View «Вид»; Default «Стандартный» and Normal
  «Обычный»; Title «Название» (a note's) and Header «Заголовок» (a table's).

## 5. Checking a screen

**DS-5.1 At the end of a batch of UI work,** once, not after every edit, whoever made the batch looks at each screen it
touched:

- light and dark appearance;
- the sheet's transparency at none and at full;
- at 490 points wide (the sheet's narrowest), with a live resize, and wide (1000 points or more) **(C)**;
- at the sheet's lowest, 200 points high, to see that a card taller than the sheet scrolls **(C)**;
- on macOS 15 as well as 26 (glass is the material there), or listed for the owner where no macOS 15 is at hand
  **(C)**;
- in Russian and in English (Russian runs longer);
- its accessibility tree read from a Debug run (the method of the VoiceOver report).

A check that resizes the sheet first calls `setFrameAutosaveName("")` (frame autosave writes to the standard domain,
even in testing runs). Where no Mac is at hand (a cloud session), the check is listed for the owner instead. Whether a
screen looks right is the owner's call.

## 6. After the cleanup

These rules wait until the cleanup is done (the owner's choice, 2026-10-29): no phase of it builds them. They keep the
words the owner chose; once one is built, DS-5.1 checks it too.

**DS-6.1 Increase Contrast** (was DS-2.8; new behaviour): when the system asks for it, `muted` and `faint` are darker,
`hairline` and the soft UI's edges stronger. The tokens decide this; no view checks the setting itself.

**DS-6.2 Reduce Transparency** (was DS-2.12; new behaviour): the sheet's paper is opaque whatever the transparency
setting.

**DS-6.3 Reduce Motion** (was DS-2.17; new behaviour): offsets, scales and flights become fades of the same duration;
Welcome's backdrop stands still; the bounce is off; the sheet appears without sliding (as it already does).

**DS-6.4 Reduce Motion, Reduce Transparency and Increase Contrast** (was DS-3.27) are honoured through the tokens
(DS-6.3, DS-6.2, DS-6.1), not in each view.

**DS-6.5 Contrast:** text has at least 4.5:1 against what it sits on and a mark 3:1, in both appearances; an accent
whose deeper end falls below that gets a darker shade for text. In dark, the editor's tags in Ocean and Berry (2.9:1 and
3.2:1) wait for a lighter one.

**DS-6.6 Keyboard focus:** the controls that take the keyboard's focus are listed here when it is built; each shows
`Look.focusRing` at `Stroke.ring`, with the concentric radius (DS-2.3).

**DS-6.7 Nothing needs a shortcut** (was DS-1.4; moved here because the cleanup adds no new UI, the owner's choice,
2026-10-30): the sheet never activates Leaf, so the menu bar is rarely on screen. Every command also has a place in
the sheet (Settings excepted, the owner's choice of 2026-10-14: the menu bar only), and a new command gets such a
place too. Maximize the Sheet, Back, Forward and Today's Note have none yet.
