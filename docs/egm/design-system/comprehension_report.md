# Goldfish Review Report — Stage 6 (Comprehension Test)

**Target:** `docs/standards/DESIGN_SYSTEM.md` (lines 1-605, the full file; no implementation plan section)
**Reviewer lens:** `egm-comprehension` (one instance), against `re-implementation-standard.md`
**Context given:** every file the target links to, plus `App/GlassControls.swift`.
**Constraints given:** the missing `scripts/check-design.sh` is not a finding (whether the document says enough to write
it is); the §3.1 files and "(new)" items describe the code after phases 4 and 6; each finding says whether its rule is
**(C)**; nothing under `~/projects/wisp` was read. The reviewer did not see the Stage 5 report.

**Verdict:** the document is well organised and most rules are concrete, but it does not yet pass the re-implementation
standard. Its first job is to let phase 4 add the tokens, and for motion that cannot be done without guessing: the named
motions have no duration, curve or effect. Several mapping rules leave ties open or leave values in use unplaced
(spacing, type, colour). A few rules contradict each other or the code they govern: the dimming's hit-testing, the
shortcut's reset button, a click beside a menu, and "no springs" next to "snappy". What `scripts/check-design.sh` reads,
and what the **(C)** and "(new)" marks mean, are never stated.

**Severity count:** 1 Blocker · 16 Major · 10 Nit

**Elephant check:** I read the code behind these claims, and they hold:

- The animations B1 lists: the import message (SettingsView.swift:378, :381), the filter blend (GalleryView.swift:607),
  the icon grid (:1468), the naming field (:1303), the end of the flight (:1501), the unfolding fade (:1278),
  `DropdownLabel` (GlassControls.swift:902), InkSymbol's outer `easeInOut(0.3)` (:1052).
- `snappy` is in use (GalleryView.swift:1274, GlassControls.swift:1256); SwiftUI documents `Animation.snappy` as a spring
  with a small bounce.
- The menu header's bottom padding is 2 (GlassControls.swift:1146); the focus ring's padding is -3 (:825).
- `RoundCheck`'s symbol is 15 regular (GlassControls.swift:1392); `IconTile`'s symbol is `size * 0.5` semibold, in white
  (:641-642).
- The uncovered opacities: 0.8 (:416), 0.35 (:85), 0.55 (:95), `KeyCombo`'s 0.85, 0.92, 0.12 and black 0.2 (:664-673), the
  tile's shadow 0.35 (:648), the swatch's white check (:177), the brightness -0.03 (:392).
- **All seven dimming layers take a tap that closes their card** (GalleryView.swift:723-725, :1155-1157;
  SettingsView.swift:284-286; BackupsView.swift:151-153; FontChooser.swift:147-149; TrashViews.swift:80-82;
  EncryptionViews.swift:131-133). The only `allowsHitTesting(false)` in App/ is inside `PressInStyle`
  (GlassControls.swift:388). ARCHITECTURE.md:309 carries the same "out of hit-testing" sentence, so the rule's origin
  needs the owner (M6).
- The question card today: `VStack(spacing: 12)`, buttons 10 apart, 4 above them, its text `leafBody` in `Look.muted`
  (GalleryView.swift:726, :734, :744, :756). The import message goes after 6 s (ImportView.swift:148). Welcome's
  `glassCard` has no header and a radius of 18 (WelcomeView.swift:246-252).
- `InfoMark` is 16 × 16 (GlassControls.swift:996); the reset button lives inside the recorder (ShortcutsView.swift:142-146).
- A dropdown swallows a plain click beside its menu (GlassControls.swift:1483-1486); the gallery lets a click on the strip
  go on (GalleryView.swift:467-470).
- The table's menu goes under, above or beside its button (ARCHITECTURE.md:129).
- `CompletionPanel` is an `NSPanel` (CompletionPanel.swift:14); the editor builds its own right-click menu
  (MarkdownTextView.swift:254).
- CONVENTIONS.md:7-9 defines what a **(C)** covers and that it binds; this document does not.
- The strip's minimum leaves 38 points to spare with five buttons (GalleryView.swift:306-311).
- `NumberField` is a capsule (GlassControls.swift:567); only `TextArea` has 10 (:504).
- The current names `isActive` (GlassControls.swift:276) and `selectionShown` differ from the document's `staysPressed`
  and `isSelectionShown`.

**Overlap with Stage 5** (`zoom_out_report.md`; neither reviewer saw the other's report): B1 contains Z5-11's first two
points (`slideIn`/`slideOut`, InkSymbol's curve); M2's 21.5 = Z5-11's third point; M3's `leafFootnote` = Z5-7; M5
overlaps Z5-2; M10 overlaps Z5-3; M11 extends Z5-11's fourth point; M12 overlaps Z5-4; N1's `ChoiceRow` = Z5-8.

---

## Blocker

### B1. The named motions are never defined

**Scope:** DS-2.14 and DS-2.15, lines 218-242. The owner's (line 233).

**Description:** DS-2.15 lists 13 names and says a view writes only these, but no name is given a duration, a curve or
an effect. The reader has to derive them from DS-2.14's two "For" tables, and the tables do not settle it:

- `menuOut` is both "menus" (`standard`, 0.22) and "a fade out" (`quick`, 0.15).
- `hover`, `press` and a colour blend are neither appearing, leaving nor moving, so they have no curve.
- `message` is never described. Today the import's message uses `.opacity.combined(with: .scale(scale: 0.95))` with
  `easeInOut(0.35)` (SettingsView.swift:378, :381).
- `slideIn` and `slideOut` are `Look.Motion` names (line 236) and AppKit timing exceptions (line 241) at once; a SwiftUI
  `Animation` cannot drive `NSAnimationContext`.
- Many animations in use map to no name: the filter's colour blend `easeInOut(0.3)` (GalleryView.swift:607), the notebook
  icon grid `easeInOut(0.2)` (:1468), the naming field `easeOut(0.15)` (:1303), the end of the flight `easeOut(0.25)`
  (:1501), the unfolding fade `easeOut(0.14).delay(0.08)` (:1278), `DropdownLabel`'s `easeOut(0.15)`
  (GlassControls.swift:902).
- InkSymbol's outer `easeInOut(0.3)` (GlassControls.swift:1052) is not in the exception at line 240.

Two engineers would build two different `Look.Motion` sets.

**Suggested change:** replace the list at line 235 with a table: Name | Kind (`Animation` or `AnyTransition`) | Duration
token | Curve | Effect (for example `menuIn`: a 4-point drop and a fade) | Replaces (file:line). Add a curve row for "a
state change in place (hover, press, colour)". Decide `menuOut`. Define `message`. Say whether `slideIn`/`slideOut` are
`Look.Motion` values or `SheetController` constants that only reuse `standard`. List InkSymbol's 0.3 ease-in-out in its
exception, or remove it.

---

## Major

### M1. "No springs" contradicts the "snappy" curve

**Scope:** lines 226-233. The owner's.

**Description:** SwiftUI's `Animation.snappy` is a spring with a small bounce, and the code uses it
(`snappy(duration: 0.22)` at GalleryView.swift:1274, `.snappy(duration: 0.2)` at GlassControls.swift:1256). Line 232
forbids springs, so whoever writes `check-design.sh` cannot tell whether `.snappy` passes.

**Suggested change:** "No `.spring`, `.bouncy`, `.interpolatingSpring` and no `.easeInOut`. `snappy` is SwiftUI's
`.snappy(duration:)` with no extra bounce, the one spring allowed."

### M2. The spacing rule leaves ties open and contradicts itself

**Scope:** DS-2.1, lines 46-62. The owner's.

**Description:**

- "Values between steps go to the nearer step", but 3, 9, 11, 14 and 20 sit halfway, and the text says "2 or 4", "8 or
  10", "10 or 12", "12 or 16" without choosing.
- "18 to 24" breaks "nearer": 18 is 2 from 16 and 6 from 24.
- Line 60 sends 21.5 to 24, but 21.5 is the shortcut recorder's reset inset (ShortcutsView.swift:162), which lines 61-62
  keep computed.
- The "Typical use" column moves values without saying so: "a menu header's bottom" is `xs` 4, but that padding is 2
  today (GlassControls.swift:1146). The focus ring's -3 (GlassControls.swift:825) has no rule.

**Suggested change:** a tie rule (for example "a tie goes to the smaller step, except a card's or a screen's inset");
write 18 as its own decision ("18 goes to 24, the owner's choice"); drop 21.5 from line 60; add "where Typical use
differs from the code, the column wins (a visible change)".

### M3. Mapping font sizes ignores weight and role

**Scope:** DS-2.4, lines 97-121. The mapping bullet (114-116) is the owner's; the weight bullet (112-113) and the
monospaced bullet (117) are **(C)**.

**Description:**

- "11 to `leafFootnote`" sends every 11-point use to a regular weight, but all eight are bold or semibold marks: the
  checks (GlassControls.swift:1197, :1307; GalleryView.swift:1214; FontChooser.swift:240), the tile marks
  (GalleryView.swift:1569, :1584, :1599) and the bin (:1435). DS-2.4's own table puts checks in `leafMark`, and
  `leafFootnote` ("the smallest labels") is left with no known user.
- "13 to `leafCallout` or `leafIcon`" gives no way to choose.
- "15 to `leafHeadline`" makes `RoundCheck`'s regular symbol (GlassControls.swift:1392) semibold, and "nothing else
  changes a token" forbids keeping it regular.
- `IconTile`'s symbol at `size * 0.5` (GlassControls.swift:641) is not among the exceptions (lines 118-119).
- "Small print" (`leafCaption`) and "the smallest labels" (`leafFootnote`) are never told apart.

**Suggested change:** map by role first, then size: "symbols in rows, menus and dropdowns → `leafIcon`; checks, chevrons
and tile marks → `leafMark`; text → the nearest text token". Name a user for `leafFootnote`, or drop it. Add `IconTile`'s
0.5 to the exceptions. Say whether `RoundCheck`'s symbol turns semibold.

### M4. Colours and opacities in use that no token covers

**Scope:** DS-2.5 (125-150), DS-2.7 (172-173). The owner's, except the `Look.disabled` row **(C)**.

**Description:** "A view never writes … an opacity", yet these have no token and no exception:

- `SoftIconButton`'s symbol, primary at 0.8 (GlassControls.swift:416);
- `ColorLabelRow`'s ring at 0.55 (:95) and its "No Label" at 0.35 (:85), near `Look.disabled`'s 0.4 but not tied to it;
- `KeyCombo`: `labelColor` at 0.85, `textBackgroundColor` at 0.92, a stroke at 0.12, a shadow of black 0.2 (:664-673);
- `IconTile`'s coloured shadow at 0.35 (:648); `SoftTextButton`'s text shadow (:449); `PressInStyle`'s brightness -0.03
  (:392).

Lines 148 and 173 allow a fixed white only on painted buttons and a fixed black only in shadows. That contradicts
`IconTile`'s white symbol (:642), the swatch's white check (:177) and the document's own `Look.dimming`, black at 0.18
(line 141).

**Suggested change:** add rows, or a named exception each, for the symbol tone, the key caps, the swatch ring and the
tile's shadow; say whether 0.35 becomes `Look.disabled`. Rewrite the white/black rule: "fixed white: painted buttons,
icon tiles' symbols, swatch checks; fixed black: shadows and `Look.dimming`".

### M5. The new accessibility behaviours have no values or scope

**Scope:** DS-2.8 (175-176), DS-2.17 (250-251), DS-3.27 (498-499). The owner's.

**Description:**

- Increase Contrast makes `muted` and `faint` "darker" and edges "stronger", with no amounts. In dark mode the primary
  colour is white, so "darker" lowers contrast.
- Reduce Motion turns "offsets, scales and flights" into fades. Read literally, that includes the gallery note's lift
  and press (`scaleEffect`, GlassControls.swift:391), and it does not say whether a reorder's movement counts.
- DS-3.27 says "through the tokens, not in each view", but the still backdrop and the bounce live in components.

**Suggested change:** give the values (for example `muted` 0.68 → 0.8, `faint` 0.5 → 0.65, `hairline` 0.1 → 0.25, soft
edges 0.5 → 1), as "more opaque", not "darker". List what Reduce Motion changes and what it keeps (the press). Reword
DS-3.27: "through the tokens and in the two named components (Welcome's backdrop, `SoftIconButton(bounce:)`)".

### M6. The dimming's hit-testing rule contradicts all seven cards

**Scope:** DS-3.7, lines 369-371. The owner's.

**Description:** "`Look.dimming` behind them (kept out of hit-testing, or it swallows the clicks)". All seven dimming
layers today take a tap that closes the card (GalleryView.swift:723-725, :1155-1157; SettingsView.swift:284-286;
BackupsView.swift:151-153; FontChooser.swift:147-149; TrashViews.swift:80-82; EncryptionViews.swift:131-133). Taking it
out of hit-testing would let clicks reach the screen behind a modal card. The reader cannot tell whether a click outside
an `OverlayCard` closes it.

**Suggested change:** "A click on the dimming closes the card, as Cancel or × does; nothing behind the card receives it."
If the sentence was about another overlay, name it and move the sentence there.

### M7. The new components have parts the document does not state

**Scope:** `OverlayCard` (357-367), `ScreenCard` (379-381, **(C)**), `MessageLine` (402-406), `EmptyState` (408-410),
`MenuRow` (321-333), `SoftIconButton` (307-310). The owner's except `ScreenCard`.

**Description:**

- `OverlayCard`: the spacing between tile, title, text and buttons, and the text's colour, are missing. Today: a VStack of
  12, buttons 10 apart, 4 above them, and `leafBody` in `Look.muted` (GalleryView.swift:726, :734, :744, :756). The table
  says `leafCallout` without marking the change.
- `MessageLine`: which symbol goes with info, warning and error, and whether a message goes away by itself (the import's
  goes after 6 s, ImportView.swift:148).
- `EmptyState`: its spacing, and the font of the empty list's line inside a panel.
- `ScreenCard`: whether the tile and title are optional. Welcome's `glassCard`, which "becomes it", has neither
  (WelcomeView.swift:246-252).
- `MenuRow`: the detail's colour; the unfold rows, indented rows and colour-label header that `ActionMenu` has
  (GlassControls.swift:1227, :1242, :1285-1287).
- `SoftIconButton`: how a caller asks for the destructive and text-face variants.

**Suggested change:** one line of "parts and spacing" per component and the parameters a caller passes; for
`MessageLine`, the three SF Symbols and the lifetime.

### M8. The round-button rules contradict each other

**Scope:** DS-3.2 (307-313, the owner's), DS-3.10 (386-388; **(C)** in §3.1's row, not in its title), DS-2.18 (262,
**(C)**).

**Description:**

- DS-3.2's "Don't" makes a shortcut's reset a `SoftIconButton`. DS-3.10 puts the reset inside the recorder, "drawn like
  its ×", where it is 16 × 16 today (ShortcutsView.swift:142-162); the smallest `SoftIconButton` is 22.
- `InfoMark` is 16 × 16 (GlassControls.swift:996). As a `SoftIconButton` it would be 22 at least, which the document does
  not say.
- "24 becomes 22 or 26" does not decide `NumberField`'s − and + (GlassControls.swift:553, :563) or FontChooser.swift:262.

**Suggested change:** decide the reset (a `SoftIconButton` sized for the recorder, or an exception) and `InfoMark`'s size;
replace "22 or 26" with the size for each site.

### M9. A click beside a menu: swallowed or passed on?

**Scope:** DS-3.2 (310), DS-3.6 (347-349). The owner's.

**Description:** DS-3.6: "a plain click beside it only closes it". DS-3.2: while a menu is open "the other buttons keep
working". Dropdowns swallow the click (GlassControls.swift:1483-1486); the gallery lets a click on the strip go on
(GalleryView.swift:467-470). With one `MenuPanel` for every menu, the reader has to pick one.

**Suggested change:** one rule, for example: "a click on another control in the same strip or screen closes the menu and
also works; a click on content only closes it".

### M10. Menu placement leaves out vertical fit and does not define "container"

**Scope:** DS-3.5, lines 335-338. The owner's.

**Description:** "Container" is not defined (the view with `dropdownMenus()`, the gallery, the window). Only horizontal
fit is covered, so a dropdown near the bottom of Settings' lazy stack has no rule. It does not say whether More, the
outline and the table's menu follow it; today the table's menu goes under, above or beside its button
(ARCHITECTURE.md:129). The "8" from the edge is a literal, though it is `m`.

**Suggested change:** define the container, add the vertical rule, list which menus follow DS-3.5, and write
`Look.Space.m`.

### M11. DS-1.2's exceptions are incomplete

**Scope:** lines 27-29. The owner's.

**Description:** only the system's panels are excepted. Leaf also has the sticky note's windows (`StickyNoteWindow`),
the completion panel (`CompletionPanel: NSPanel`, CompletionPanel.swift:14), the editor's AppKit right-click menu
(MarkdownTextView.swift:254), the menu bar's menus (DS-3.22) and KeyboardShortcuts' `RecorderCocoa` (DS-3.10). A reader
applying DS-1.2 would replace the editor's right-click menu.

**Suggested change:** add the five to the exceptions, each with its reason.

### M12. `EditorLook` is not specified

**Scope:** lines 8-10, 212-214, 468-472. The owner's (DS-2.13, which it borrows from, is **(C)**).

**Description:**

- `EditorLook` does not exist yet and is not marked "(new)". No member names are given.
- "On the same steps as `Look` where a step fits" does not say whether Editor copies the values or `Look` builds on
  `EditorLook`. The app depends on Editor (ARCHITECTURE.md:39), so the second is possible.
- "Where a step fits" does not decide the checkbox's strokes of 1.2 and 1.8, the quote's 3-point bar or the 5 × 5 bullet.
- DS-2.13 gives "a picture's hover frame" to `Look.Stroke.mark`, which Editor cannot see.

**Suggested change:** mark it "(new)"; give its members and values in a table; state the direction ("`Look` reads
`EditorLook`'s steps", or "the values are written twice and kept equal"); say "every other editor value keeps its value".

### M13. Not enough to write `check-design.sh`

**Scope:** lines 11-12, 39-40. The owner's.

**Description:** "A literal in a view that this document gives a token for" leaves open:

- which paths are read (`App/` alone, or `Sources/Editor/` too);
- which files are exempt (`Look.swift`, `EditorLook`'s file, `NoteColor.swatch`);
- which call forms count (padding, spacing, `cornerRadius`, frame, `.font(.system(size:))`, opacity, shadow, `lineWidth`,
  curves, `AnyTransition`, named colours);
- how a component's "own geometry" constant is told apart (for example: any literal on a `static let` of the component).

**Suggested change:** a short subsection "What the check reads": paths, exempt files, patterns, and the form an
exception takes.

### M14. The tokens' types are not stated

**Scope:** DS-2.2, 2.6, 2.9, 2.13, 2.15, 2.18 (lines 64-74, 152-170, 180-185, 212-214, 235-238, 255-270). DS-2.13 and
DS-2.18 are **(C)**, the others the owner's.

**Description:** the reader cannot tell whether `Inset.menuRow` and `Inset.bubble` (two values each) are `EdgeInsets`, a
`CGSize` or two members; how a view applies `Look.Shadow.menu` (SwiftUI has no `.shadow(_ token:)`); whether `Look.Tile`
entries are `[Color]` (what `IconTile` takes, GlassControls.swift:636) or gradients; whether `IconButtonSize` is an enum
or a `CGFloat`; whether `rowIcon` is a `CGSize`. The check's patterns depend on these call forms.

**Suggested change:** a "Type" column, or one line per family, with the call form a view writes (for example
`.shadow(Look.Shadow.menu)` through a `View` extension in `Look.swift`).

### M15. What **(C)** covers, and whether it binds

**Scope:** line 6.

**Description:** CONVENTIONS.md:7-9 says a mark covers the sentence, row or bullet it ends, or the whole rule when it is
in the title, and that a **(C)** rule applies until the owner changes it. This document says neither, so some marks are
ambiguous: mid-sentence at line 112, at the end of a three-sentence rule at 528, after the title at 212 and 255, on
"Welcome too" at 425. A reader might hold **(C)** rules back until the owner has looked at them.

**Suggested change:** copy CONVENTIONS.md's two sentences into the introduction.

### M16. How the strip's minimum grows

**Scope:** DS-3.18, lines 434-438. The owner's.

**Description:** "A new control in the strip adds to that sum, and so to the minimum", but the sum is not given. The code
says five buttons leave 38 points to spare (GalleryView.swift:306-311). A reader adding a 30-point button cannot tell
whether 490 must change.

**Suggested change:** give the sum (sides, buttons, the capsule's 222, gaps) and the spare room; say "the minimum grows
only once the spare room is used up".

---

## Nit

- **N1. "(new)" and renames** (lines 8-10, 108-144, 279-298). "(new)" is never defined. Whole families that do not exist
  yet carry no mark (`Look.Space`, `Radius`, `Inset`, `Shadow`, `Stroke`, `Motion`, `Tile`, the sizes, `EditorLook`).
  Renamed names appear without the current one: `SoftIconButton`, `SoftTextButton`, `SoftSegments`, `SoftSlider`,
  `staysPressed` (today `isActive`, GlassControls.swift:276), `isSelectionShown` (today `selectionShown`). `ChoiceRow`
  (GalleryView.swift:1298, :1333, :1524) is not in §3.1. *Change:* define "(new)" once, write "(today `GlassIconButton`)"
  beside renames, and say `MenuRow` replaces `ChoiceRow`.
- **N2. `NumberField`'s radius** (line 87). "10 (`NumberField`'s and `TextArea`'s fields) becomes 8", but `NumberField` is
  a capsule (GlassControls.swift:567); only `TextArea` has 10 (:504). *Change:* drop `NumberField`.
- **N3. Notation** (lines 74, 194-196, 262-266, 315, 365, 386-387, 469). "14 →" means "was 14"; "3 at (1.5, 2)" means a
  radius at (x, y); "×" means both "by" and the close glyph ("a `SoftIconButton` × (26)"); "its SwiftUI view keeps to
  130" is unclear. *Change:* a one-line key, and "a close button (`xmark`, medium)".
- **N4. Terms with no definition or link:** "the sheet's 100 ms" (line 24; ARCHITECTURE.md:8); place, stack; "the
  outline", which means both the headings panel and the selection ring (lines 184, 247, 352, 447); More, the flight, the
  lock, the restore and archive questions, "the sheet's keys" (157-168), "toggle-like row" (489). *Change:* a short
  glossary, or links to ARCHITECTURE.md's sections.
- **N5. DS-3.11** (392-398) says "six looks" and lists five; "stands on an unseen `MenuRow`" is not explained (a row with
  a blank title behind the field, GalleryView.swift:1524).
- **N6. Which teal** (lines 156, 162, 165): "teal" means both `Look.teal` (SettingsView.swift:212) and SwiftUI's `.teal`
  (SettingsView.swift:137, :387; BackupsView.swift:156). *Change:* write `Look.teal` or `Color.teal`.
- **N7. Words (§4).** "Dashes only where Russian needs them" is vague (509). The infinitive rule (DS-4.6) clashes with
  «Новая заметка» and «В архив» (the "New" row of DS-4.8 is **(C)**). "Encrypt Note…" is not decided under DS-4.5
  (inventory §4.3; DS-4.5's last sentence is **(C)**). DS-4.4 does not give the case of tooltips, accessibility labels
  and alert titles.
- **N8. §5** (595-605) leaves out the three display settings the document introduces (DS-2.8, 2.12, 2.17), does not say
  how a manual check "calls" `setFrameAutosaveName("")`, or how wide "wide" is.
- **N9. Lists inside panels** (325-326). "This covers … the lists inside panels" reads as a glass `MenuPanel` inside a
  glass card, which DS-1.3 warns against. *Change:* "their rows are `MenuRow`s; the panel is the card".
- **N10. "The Settings accent" in the editor** (474-475) does not say which of its two colours; `Look.accent` is the
  deeper one (GlassControls.swift:14). *Change:* "the accent's deeper colour (`Look.accent`), as an `NSColor`".
