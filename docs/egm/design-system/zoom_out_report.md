# Goldfish Review Report — Stage 5 (Initial Zoom Out)

**Target:** `docs/standards/DESIGN_SYSTEM.md` (lines 1-605, the full file; no implementation plan section)
**Reviewer lens:** `egm-zoom-out` (one instance), against `zoom-out-standard.md`
**Context given:** every file the target links to, plus `App/GlassControls.swift`.
**Constraints given:** the missing `scripts/check-design.sh` is not a finding (phase 4 writes it); the §3.1 files and the
"(new)" tokens and components describe the code after phases 4 and 6, so their absence is not a finding (whether they
should exist is); a rule without **(C)** is the owner's, and each finding says which kind it concerns; nothing under
`~/projects/wisp` was read.

**Verdict:** needs changes. The document passes the context check. Lines 3-17 and CLEANUP-2026-10-27.md:3-5 say what it
is for (one look: tokens, one component per thing, a check for literals) and why (the drift the inventory measured: 37
corner radii in 9 values, 236 spacings, 7 cards with no shared component). That core addresses the root problem, so
nothing is a Blocker. The problems are where the document adds a second layer on top of the first:

- `Look` gets names for values that only one component reads.
- A new `EditorLook` would sit beside the existing `EditorStyle`.
- The menu-placement rule has no single place that computes it, though pure functions for it already exist.
- Three accessibility behaviours are new features, inside a cleanup that puts new features off.
- ARCHITECTURE.md describes the same look, and already disagrees with it in two places.

**Severity count:** 0 Blocker · 5 Major · 6 Nit

**Elephant check:** I read the code behind these claims, and they hold:

- `GalleryView.dropdownX` (GalleryView.swift:495-497) and `lift` (:964-966) are pure placement functions.
- `TableControls.frame(for:under:in:)` (TableControls.swift:124) and the More and outline frames
  (SheetController+NoteTools.swift:21-25, :102-106) each compute their own placement.
- `dropdownMenus()` centres its menu on the button (GlassControls.swift:1110, `frame(width: button.midX * 2, alignment: .top)`).
- The slide reads Reduce Motion itself (SheetController.swift:610, :629), and transparency is the paper's alpha (:685).
- `Look.dynamic` matches only `.aqua` and `.darkAqua` (GlassControls.swift:34-36); `muted` and `faint` are fixed
  opacities (:16-17).
- `EditorStyle` is "Fonts and metrics of the editor" (ParagraphStyler.swift:50); `tableMargin` is 10 (:99) and `barRoom`
  is 8 (DecoratedLayoutFragment.swift:62).
- ARCHITECTURE.md:213 gives the slide out 0.18 s; :298 places strip menus from the button's left edge; :302 uses the old
  names (`GlassIconButton`, `GlassSegments`, `GlassSlider`).
- `ChoiceRow` exists (GlassControls.swift:1167); `AnyTransition.menu` too (:1078-1082); InkSymbol carries
  `.easeInOut(duration: 0.3)` (:1052); `ImportMessageCapsule` (ImportView.swift:307) is also used in Settings
  (SettingsView.swift:378).
- The only 21.5 in the code is the recorder's inset (ShortcutsView.swift:162).
- No text in App/ or Sources/ is 11 points regular: all eight 11-point fonts are bold or semibold.
- The gallery's `emptyState` is private and used once (GalleryView.swift:427, :968).
- `[.cyan, .blue]` is written at 7 places in App/.
- The cleanup puts new features off (CLEANUP-2026-10-27.md:3-4), and phase 6 must not change behaviour except for items
  marked "bug" (:124).

Not checked: that `NSVisualEffectView` and SwiftUI materials turn opaque by themselves under Reduce Transparency
(finding 2), a platform claim.

---

## Major

### Z5-1. Names in `Look` for values that only one component reads

**Scope:** DS-2.2 `Look.Inset` (lines 64-74, the owner's); DS-2.18 sizes (255-270, **(C)**); the names in DS-2.15 that
have a single caller (235-238, the owner's). Measured against DS-1.5 (39-40) and the §3 intro (274-275).

**Rationale:** §3 says one component draws each thing. After phase 6 each of these names has exactly one reader:

- `Inset.dialog`, `.menu`, `.menuRow`, `.field`, `.toolbar` and `.bubble` are read by `OverlayCard`, `MenuPanel`,
  `MenuRow`, `SoftField`, `SheetToolbar` and `InfoMark`.
- The same holds for `segmentHeight`, `menuMinWidth`, `Width.*`, `panelHeight` and `rowIcon`.
- `IconButtonSize` and `TileSize` are the parameter values of `SoftIconButton` and `IconTile`.
- In Motion: `toggle`, `flight`, `welcomeStep`, `placeSwitch`, `reorder`.

A name in `Look` that one file reads adds a layer with no reuse. It also contradicts DS-1.5 and CV-10.3 (a component's
own geometry is a named constant of that component). DS-2.18 follows that rule itself for `GalleryView.toolbarMinimum`,
`tileSide` and `placeWidth` (268-270). Every extra name is one more for phase 4 to add and phase 5 to check.

**Suggested change:** one rule: a value goes into `Look` when two or more components read it. That keeps the scales,
`toolbarHeight`, `controlHeight`, `Inset.panel` (read by `OverlayCard` and `ScreenCard`), and `hover`, `press`, `menuIn`,
`menuOut`, `unfold`. Everything else becomes a constant of its component, built from the scale
(`OverlayCard.Layout.question.inset = Look.Space.xxxl`, `SoftIconButton.Size.large`, `IconTile.Size.hero`). DS-2.18's
table keeps only the shared rows; DS-3.4 and DS-3.7 already list the per-component values.

### Z5-2. New accessibility behaviours in a cleanup without new features, and "through the tokens" cannot hold

**Scope:** DS-2.8 (175-176), DS-2.12 (208), DS-2.17 (250-251), DS-3.27 (498-499). All the owner's.

**Rationale:**

- **No phase builds them.** The cleanup puts new features off (CLEANUP-2026-10-27.md:3), and phase 6 brings the code to
  the standards "without changing behaviour" unless an item is marked "bug" (:124). These three rules say
  "(new behaviour)", but no phase is told to build them. Phase 5 will list them as drift items that no phase may do.
- **DS-3.27 cannot hold as written.** It says the settings are honoured "through the tokens, not in each view". But
  Reduce Transparency's only effect on Leaf's side is the AppKit paper's alpha (SheetController.swift:685); the slide
  already reads Reduce Motion itself (:610, :629); and the backdrop and the bounce are exceptions of their components
  (DS-2.15 at 240-242, DS-2.16 at 247-248), not tokens.
- **The platform does part of it.** System materials turn opaque under Reduce Transparency without Leaf's help (not
  checked). Increase Contrast fits inside `Look.dynamic` (GlassControls.swift:34-36): add
  `.accessibilityHighContrastAqua` and `.accessibilityHighContrastDarkAqua` to its `bestMatch`, once `muted` and `faint`
  (:16-17) are dynamic colours.

**Suggested change:** move DS-2.8, DS-2.12 and DS-2.17 to an "After the cleanup" section, or have phase 5 list them as
feature items for the owner to approve. Rewrite DS-3.27 so each setting is read in one place: contrast in `Look.dynamic`
through the appearance names; Reduce Motion in computed `Look.Motion` members that read
`NSWorkspace.shared.accessibilityDisplayShouldReduceMotion`; the paper in `SheetController`. No view reads any of them.

### Z5-3. One placement rule, four placers, and the pure functions that exist are not reused

**Scope:** DS-3.5 (335-338), DS-3.6 (340-345). The owner's.

**Rationale:** DS-3.5 states the rule but not what computes it. Today:

- `dropdownMenus()` centres the menu (GlassControls.swift:1103-1116).
- The gallery has the pure `dropdownX` (GalleryView.swift:495-497, `max(8, min(button.minX, room - width - 8))`), `lift`
  (:964-966) and `menuFrame` (:476-491).
- The table's menu has its own `frame(for:under:in:)` (TableControls.swift:124-144).
- More and the outline do the frame arithmetic inline (SheetController+NoteTools.swift:102-106, :21-25).

As written, phase 6 writes the new rule four times, which brings back the "six ways" the inventory counted
(INVENTORY-2026-10-27.md:629-634).

**Suggested change:** add to DS-3.5: "One pure function places every menu." Move `dropdownX` and `lift` out of
`GalleryView` into `Menus.swift` as, for example, `MenuPlacement.origin(button:menu:container:)`: CGRects in, a top-left
origin out. The AppKit callers convert flipped coordinates themselves. `dropdownMenus()`, the gallery's overlays,
`TableControls`, More and the outline all call it.

### Z5-4. `EditorLook` duplicates `EditorStyle` and constants that already have names

**Scope:** lines 8-10, DS-3.23 (468-472), DS-3.24 (474-476). The owner's.

**Rationale:** `EditorStyle` is already "Fonts and metrics of the editor" (ParagraphStyler.swift:50-57), with the quote
indent and table metrics (:94-99) and the code and callout colours (:128-152). The drawing values are already named
constants of the component that draws them (DecoratedLayoutFragment.swift:27, :60-67: `imageSpacing`, `barRoom`,
`barHeight`, `barGap`, `handleSide`), which is what DS-1.5 asks for. DS-3.24 already sends the accent through
`EditorStyle`. A third home in the same module adds a type and no consistency. The Editor cannot see `Look`, so "on the
same steps as `Look`" means two copies of the numbers either way.

**Suggested change:** drop `EditorLook`. DS-3.23 lists the values (the table's radius 8, one sideways room of 10, the
copy label at 11 medium and 10 from the right) where they already live: metrics on `EditorStyle`, drawing geometry as
static constants of `DecoratedLayoutFragment` and the completion panel. Merge `tableMargin` (ParagraphStyler.swift:99) and
`barRoom` (DecoratedLayoutFragment.swift:62) into one constant. Change line 8 and CV-10.3 (CONVENTIONS.md:502) to match.

### Z5-5. The look has two homes, and ARCHITECTURE.md already disagrees

**Scope:** the header (11-17), DS-1.1 (24-25), DS-1.4 (35-37), DS-2.14 (223), DS-3.5. The owner's.

**Rationale:** ARCHITECTURE.md:302-310 describes the components under their old names (`GlassIconButton`,
`GlassSegments`, `GlassSlider`) and restates InkSymbol's timings (:306), the menu transition (:307), the strip (:333),
"Nothing needs a shortcut" (:335) and the narrowest sheet (:299). Two already conflict with this document:

- ARCHITECTURE.md:213 gives the slide out 0.18 s; line 223 gives "the sheet sliding in and out" the 0.22 s `standard`.
- ARCHITECTURE.md:298 has strip menus start at the button's left edge and move left; DS-3.5 has a left-half/right-half
  rule.

Line 11 says "the values here are the source", but nothing makes the other documents defer to it, and unlike
CONVENTIONS.md:27-29 this document has no rule for renames.

**Suggested change:** add to the header: "ARCHITECTURE.md and CLAUDE.md state no look value or component rule; they
link here. A rename here renames the identifier there in the same commit." Cut ARCHITECTURE.md:302-310 to a link to this
file, and drop the slide durations at :213 and the placement at :298 in favour of DS-2.14 and DS-3.5.

---

## Nit

### Z5-6. SwiftUI and AppKit mechanics in a design system

**Scope:** DS-3.6 (342-353), DS-3.17 (428-432), DS-3.18's last sentence (436-438), DS-3.20 (453-455), DS-3.22 (462-464;
its last sentence is **(C)**), DS-3.10 (386-387, `RecorderCocoa` at 160 against 130), DS-3.11 (394-395, "an unseen
`MenuRow`"), DS-3.19 (443-447), DS-3.25 (478-479, **(C)**), DS-3.7 (369-371), DS-5.1 (603-604, which repeats CLAUDE.md).
The owner's unless marked.

**Rationale:** these passages explain how to make SwiftUI behave rather than what the person sees: anchor preferences
against overlays, `zIndex` in lazy stacks, `ViewThatFits` and `fixedSize`, `.id(isSelected)` against a gradient redraw
bug, `hasInk`, a nil image against `systemImage: ""`. Some carry history ("Restore All and Empty Trash did…"). They are
real rules, but code rules, and several are already in ARCHITECTURE.md (:286, :298-299) and CLAUDE.md.

**Suggested change:** keep the visible outcome here (menus draw over later siblings; nothing widens the sheet; a blank
control is a bug). Move the mechanics into CONVENTIONS §11 as CV-11.x rules (CV-11.2 already points at DS-3.6). Drop the
history clauses.

### Z5-7. Two "(new)" items have no second user

**Scope:** DS-3.13 (408-410) and its §3.1 row (296); `leafFootnote` (108, 114). The owner's.

**Rationale:**

- **`EmptyState`:** the only empty screen is the gallery's private `emptyState` (GalleryView.swift:968-988). The other
  empty cases are the one-line lists DS-3.13 already describes (FontChooser.swift:165, BackupsView.swift:165,
  OutlineView.swift:31-33). A shared `EmptyState.swift` for one caller goes against CV-1.1 (CONVENTIONS.md:39-40).
- **`leafFootnote`:** no code uses 11-point regular text. The 11-point bold fonts are checks, which go to `leafMark`
  (GlassControls.swift:1197, :1307; GalleryView.swift:1214; FontChooser.swift:240); the semibold ones are tile marks and a
  notebook's bin (GalleryView.swift:1435, :1569, :1584, :1599), which become `TileMark` and `SoftIconButton`.

**Suggested change:** keep DS-3.13 as a rule for the gallery's own `emptyState` and drop the `EmptyState` row. Drop
`leafFootnote` and say which token `TileMark` uses. Add either one when a second user appears.

### Z5-8. Several "(new)" components already exist under another name

**Scope:** §3.1 rows 290 and 296, DS-3.4 (321-326), DS-3.12 (402-403), DS-2.15 (235-238). The owner's.

**Rationale:** "(new)" invites phase 6 to write `MenuRow` beside `ChoiceRow` and `MessageLine` beside
`ImportMessageCapsule`. What exists:

- `ChoiceRow` (GlassControls.swift:1167) is already the shared menu row, used at :1150 and GalleryView.swift:1298, :1333,
  :1524. §3.1 does not list it.
- `ChoiceMenu` and `ActionMenu` already share one panel container (:1139-1162, :1241-1274).
- `ImportMessageCapsule` (ImportView.swift:307) is already shared with Settings (SettingsView.swift:378).
- `AnyTransition.menu` (GlassControls.swift:1078-1082) and `GalleryView.unfold`/`unfolding` (GalleryView.swift:1274-1277)
  are already named animations.

**Suggested change:** write each "(new)" as what it grows from: "`MenuRow`: `ChoiceRow` renamed, with `ActionMenu`'s
detail, destructive, disabled and unfold options"; "`MenuPanel`: the container `ChoiceMenu` and `ActionMenu` share";
"`MessageLine`: from `ImportMessageCapsule`, its `Message` gains a kind"; "`menuIn`/`menuOut` are `AnyTransition.menu`,
moved; `unfold` is `GalleryView.unfold`, moved".

### Z5-9. The §3.1 File column leaves out what else `GlassControls.swift` holds

**Scope:** lines 279-298. The `ScreenCard` and `ShortcutRecorder` rows are **(C)**, the rest the owner's.

**Rationale:** the column restates the naming rule of CV-1.1 and CV-1.5, and CV-1.4 depends on it (CONVENTIONS.md:63-65).
It leaves out the rest of `GlassControls.swift`: `ViewAnchor` and `AnchorView` (:1415-1434), `DropdownMenus`
(:1091-1099), `Accent` and `OutlineColor` (:105-159), `NoteColor.swatch` (:39-64), `sheetDidHide` (:1085-1088) and
`ChoiceRow`. The phase 6 split will have to guess where these go.

**Suggested change:** move the file map, leftovers included, into CV-1.5, the rule that asks for the split; or add the
leftovers here.

### Z5-10. `Look.Tile` has aliases

**Scope:** DS-2.6 (152-170). The owner's.

**Rationale:** 20 names for 13 gradients: `[.cyan, .blue]` is `notebook`, `storage` and `keys` at once, written at 7
places today (SettingsView.swift:184; GalleryView.swift:975, :1160; TrashViews.swift:16, :85; ShortcutsView.swift:56;
WelcomeView.swift:156). Seven names exist only in case a subject gets its own colour later.

**Suggested change:** one name per gradient, the other subjects listed under "Used by". Split a name when the owner asks
for a different colour.

### Z5-11. Small contradictions inside the document

All the owner's rules except the last point's `Divider()`, which is **(C)**.

- **`slideIn`/`slideOut`:** DS-2.15 names them as `Look.Motion` animations (236), then makes the slide's AppKit timing an
  exception (241). The slide runs through `NSAnimationContext` (SheetController.swift:619-624, :634-636), which a SwiftUI
  animation cannot drive. Drop the two names.
- **InkSymbol's ease-in-out:** its `.animation(.easeInOut(duration: 0.3))` (GlassControls.swift:1052) is a curve DS-2.14
  forbids, and DS-2.15's InkSymbol exception does not list it. Name it or remove it.
- **21.5:** DS-2.1 sends 21.5 to 24 (line 60), but lines 61-62 keep the recorder's inset computed, and that inset is the
  only 21.5 in the code (ShortcutsView.swift:162). Remove 21.5 from line 60.
- **Separate windows:** DS-1.2 (27-29) rules out separate windows, yet the document styles the sticky note's window and
  the completion panel (DS-2.11 at 205-206, DS-3.16 at 425-426). Add them to the exceptions.
- **Separators:** `Look.hairline` is listed for "separators" (139), but DS-3.4 makes a menu's separator a `Divider()`
  (331, **(C)**), which draws the system's separator colour. Pick one.
