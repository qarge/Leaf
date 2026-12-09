# Goldfish Review Report — Stage 7 (Critic Review)

**Target:** `docs/standards/DESIGN_SYSTEM.md` (lines 1-605, the full file)
**Reviewer lenses:** `design` (D) and `structural` (S) against `feature-spec-standard.md`; `style` (Y) by its persona.
**Context given:** every file the target links to, plus `App/GlassControls.swift`.
**Constraints given:** the missing `scripts/check-design.sh` is not a finding; the §3.1 files and "(new)" items describe
the code after phases 4 and 6; each finding says whether its rule is **(C)**; nothing under `~/projects/wisp` was read.
None of the three saw the Stage 5 or 6 reports.

**Raw counts:** design 0 Blocker · 15 Major · 14 Nit; structural 0 · 8 · 8; style 0 · 18 · 31.
**After merging duplicates:** **1 Blocker · 30 Major · 18 Nit.** Where reviewers disagreed on severity, the higher one is
kept. One change is mine: B1 was a Major here and the Blocker of Stage 6 (C6-B1); it stays a Blocker, because phase 4
cannot write `Look.Motion` without inventing its values. The "Sources" line maps each item to the raw findings (D-M3 =
design Major 3, S-N5 = structural Nit 5, Y-12 = style finding 12; the style reviewer numbered Majors 1-18 and Nits
19-49) and to the earlier reports (Z5 = `zoom_out_report.md`, C6 = `comprehension_report.md`).

**How the feature-spec standard fits:** the design and structural reviewers agree that the problem statement and goals
are covered by lines 3-6 and CLEANUP-2026-10-27.md:3-5, and that cost, scalability, service data flow and security do
not apply to a visual and wording standard. Three parts do apply: non-goals and risks (M9), alternatives for the **(C)**
choices and the structural choices (M5), and the mitigation for visible changes (N7). The structural reviewer applied the
Alternatives Rule only to the **(C)** rules, since the owner's rules are interview decisions whose variants the inventory
holds.

**Elephant check:** items marked **checked** were read against the code, and the claim holds. Unmarked items have not
been checked yet. Not checked at all: the contrast ratios of the mint and lime accents and of `Look.faint` (M25; I
computed only gold's deeper end, about 2.6:1 on white), and that the in-sheet New Note shortcut can be changed (N10,
ARCHITECTURE.md:343). Aside for phase 5: the question cards' "This can't be undone." (GalleryView.swift:705, :709)
breaks DS-4.1's no-contractions rule; that is drift in the code, not a finding on the document.

**Two items touch data safety (DS-1.1) and need the owner first:** M2 (the dimming) and M3 (Return on a destructive
card).

---

## Blocker

### B1. The motion names have no values — checked

**Scope:** DS-2.14 and DS-2.15, lines 218-242. The owner's.

**Problem:** DS-2.15 lists 13 names "made of a duration and a curve" and gives none of them either. Several names fit two
rows of DS-2.14 (`menuOut` is "menus", `standard`, and "a fade out", `quick`; `toggle` is "a switch" and "moving");
`hover`, `press` and a colour blend have no curve; `message` matches no row. Today menus come in at 0.14 s and go at
0.10 s on purpose (GlassControls.swift:1078-1082), and the press is 0.08 s (:324). DS-2.15's InkSymbol exception leaves
out InkSymbol's own `.easeInOut(duration: 0.3)` (:1052), a curve DS-2.14 forbids. "Take these speeds strictly" (232-233)
does not say which step each moves to. Line 11 makes this document the source, so phase 4 would invent the values.

**Change:** a table with one row per name: name, kind (`Animation` or `AnyTransition`), duration token, curve, effect,
what it becomes under Reduce Motion. Line 232-233: "the press (0.08) to `quick`; the sort and filter, the flight (0.5)
and Welcome's step (0.45) to `slow`". Add InkSymbol's 0.3 to its exception, or give it a name. Settle `slideIn`/
`slideOut` (Z5-11).

**Sources:** D-M4, Y-3 (DS-2.15 part), Y-27, D-N5, S-N5 (InkSymbol part); C6-B1, Z5-11.

---

## Major

### M1. "No springs", while the `snappy` curve is a spring — checked

**Scope:** DS-2.14, lines 226-233. The owner's (the owner's choice of 2026-10-28).

**Problem:** SwiftUI documents `snappy` as "a spring animation with a predefined duration and small amount of bounce".
The sort and filter run `.spring(duration: 0.4, bounce: 0.15)` today (GalleryView.swift:650, :668), close to
`.snappy(duration: 0.4)`, so the rule replaces the banned spring with nearly the same spring. A spring's duration is
not when it ends, so "take these speeds strictly" cannot be checked for it, and `check-design.sh` cannot tell whether
`.snappy` passes.

**Change:** ask the owner whether "no springs" meant "no overshoot". If so, the moving curve becomes `.smooth(duration:)`
or a fixed `timingCurve`, and the table names the exact SwiftUI value. If `snappy` stays, write "no `.spring`, `.bouncy`,
`.interpolatingSpring`; `snappy` with no extra bounce is the one spring allowed".

**Sources:** D-M3; C6-M1.

### M2. The dimming would stop catching clicks behind a question card — checked

**Scope:** DS-3.7, lines 369-371. The owner's.

**Problem:** "`Look.dimming` behind them (kept out of hit-testing, or it swallows the clicks)". All seven cards use the
dimming as a click target that cancels the card (GalleryView.swift:723-725, :1155-1157; SettingsView.swift:284-286;
BackupsView.swift:151-153; FontChooser.swift:147-149; TrashViews.swift:80-82; EncryptionViews.swift:131-133). The only
`allowsHitTesting(false)` in App/ is `PressInStyle`'s rim (GlassControls.swift:388). Applied as written, a click beside
"Delete forever?" would reach the tiles, menus or Settings controls behind a card VoiceOver treats as modal. The wording
matches ARCHITECTURE.md:308, where it sits in a bullet about the gallery's list rows, so it probably came from another
overlay.

**Change:** "`Look.dimming` lies behind the card and catches every click outside it; a click there is Cancel." Find which
overlay ARCHITECTURE.md:308 meant, and move or drop that sentence there too.

**Sources:** D-M1; C6-M6.

### M3. Return would confirm an action that cannot be undone — checked

**Scope:** DS-3.7, lines 372-374. The owner's.

**Problem:** no card has `.defaultAction` today, only `.cancelAction` (GalleryView.swift:746, SettingsView.swift:314,
EncryptionViews.swift:179), and the gallery leaves Return to the card while one is open (GalleryView.swift:398-402), so
Return does nothing there. DS-3.7 gives the action `.defaultAction`, red ones included. In the trash, ⌘⌫ asks Delete
Forever (GalleryView.swift:387-388), so ⌘⌫ then Return would erase notes for good; Empty Trash and a stack's deletion
say "This can't be undone." (:705, :709). This goes against DS-1.1 and against Leaf's own choice of Cancel as the default
for a risky question (`LinkPolicy`, CLAUDE.md).

**Change:** "The action is `.defaultAction` only when it can be undone (trash, restore, archive, import, restore from a
backup). On a card for an action that cannot be undone, Return does nothing." The owner confirms.

**Sources:** D-M2.

### M4. What **(C)** covers, and whether it binds

**Scope:** line 6; marks at 112, 117, 144, 212, 255, 293, 295, 332, 379, 425, 464, 478, 528, 554, 559-561, 582, 590.

**Problem:** CONVENTIONS.md:7-9 says a mark covers the sentence, row or bullet it ends, or the whole rule when it is in
the title, and that a **(C)** rule applies until the owner changes it. This document says neither, and the owner reviews
exactly these marks. Ambiguous: 112 (the mark comes before "; nothing else changes a token"), 425 (every screen's toolbar,
or "Welcome too"?), 464 (the last sentence or all of DS-3.22?), 255 (DS-2.18's title puts existing values under **(C)**:
46, 490, 160, 222), 554 and 559-561 (in a row's first cell).

**Change:** copy CONVENTIONS's two sentences into line 6 and add "a mark in a table's first cell covers its row". Line
112: "…for a button's text and a selected item **(C)**. Nothing else changes a token." Line 425: "…ruled off by a
`Look.hairline`. Welcome has one too, in place of its own row **(C)**." In DS-2.18, move the mark from the title to the
rows that are Claude's.

**Sources:** S-M3, Y-1, D-N1; C6-M15.

### M5. The **(C)** choices give no basis, and the structural choices no alternative

**Scope:** the marks of M4, notably DS-2.13 (212), DS-2.18 (262-267), DS-3.8 (379), DS-4.8 (554); the structural choices
of DS-3.7 (Return), DS-3.27 (static tokens) and DS-3.23 (a separate `EditorLook`).

**Problem:** the owner can only weigh Claude's choices if they say why that variant won. DS-2.13 takes a 2.5 ring over
the 2 it replaces; DS-2.18 takes 340, 420 and 520 over 360, 440 and 560 and leaves "24 becomes 22 or 26" open; DS-3.8
sets `xl` between a card's parts where the three cards used 14, 10 and 12 (INVENTORY-2026-10-27.md:664-666); DS-4.8 picks
Unarchive. CONVENTIONS.md:6-8 states its basis; this document does not. The three structural choices record no rejected
option.

**Change:** add the basis to line 6 ("Apple's HIG where it speaks, otherwise the variant the code used most or that
changes least; a **(C)** rule chosen for another reason gives it"), and the reason wherever a choice is not that variant.
One line per structural choice saying what was rejected.

**Sources:** S-M4, D-M15 (alternatives part).

### M6. Migration notes sit inside the rules, and their labels are undefined — checked

**Scope:** "now", "→", "becomes", "had", "were", "did", "no longer" (74, 87, 115, 128, 135, 143, 154, 185, 199, 214, 246,
262-267, 315, 317, 337, 374, 381, 388, 425, 469-471, 475, 575); "Don't:" (312, 397, 405) and "Fix:" (530); "(new)"
(108-110, 134-144, 288-297); "(new behaviour)" (175, 208, 250). Mixed **(C)**.

**Problem:** the target and the way there share sentences, in seven notations, and none of the labels is defined. After
phase 6, "Value now" and "no longer turned" are false, and a fresh session cannot tell rule from history. CONVENTIONS.md
names its cleanup notes, quotes its "don't"s at `b63dfe8` (:20) and says when they go; this document has no baseline.
"(new)" is uneven: single colours and type styles carry it, the new families (`Look.Space`, `Inset`, `Radius`, `Shadow`,
`Stroke`, `Motion`, `Tile`, the DS-2.18 sizes, `EditorLook`) do not, and neither does `GalleryView.placeWidth`, a
literal 222 today (GalleryView.swift:566). Renames are unmarked: `SoftIconButton` is `GlassIconButton`
(GlassControls.swift:403), likewise `SoftTextButton`, `SoftSegments`, `SoftSlider`; `staysPressed` is `isActive` (:276);
`isSelectionShown` is `selectionShown`. `ChoiceRow` (:1167) is missing from §3.1.

**Change:** a preamble bullet: "**Notes for the cleanup.** '(new)' marks what phase 4 adds; '(from X)' a rename of
today's X; 'was' gives today's value beside the rule's; 'Don't:' lists code as it stood at the inventory (`b63dfe8`).
These notes go when phase 6 ends." One notation ("12 (was 14)"); columns "Value" and "Colours"; every family and rename
marked the same way; "Fix:" relabelled "Don't:"; `MenuRow` "(from `ChoiceRow`)".

**Sources:** S-M6, Y-2, D-N2, S-N8 (`ChoiceRow` part); C6-N1, Z5-8.

### M7. "The values here are the source" does not hold for several tokens

**Scope:** line 11, against 135 and 143 (DS-2.5), 175-176 (DS-2.8), 468-472 (DS-3.23), 478-479 (DS-3.25, **(C)**).

**Problem:** `dangerTop`, `dangerBottom`, `dangerShade` and the five soft colours are "as now"; DS-2.8 makes `muted` and
`faint` "darker" and `hairline` "stronger" with no numbers ("darker" lowers contrast in dark mode); DS-3.23 names the
bullet, the checkbox and the resize knob with no values; DS-3.25 gives no factor. A change to `softShade` in the code
would change no line here, so the drift report cannot see it. The values exist (GlassControls.swift:21-31).

**Change:** write the values into the tables and rename the column "Value"; give DS-2.8 its opacities (phrased as "more
opaque") or say phase 4 decides them and writes them back. The least change instead: one sentence at line 11 naming the
rows whose source is `Look.swift`.

**Sources:** S-M5, Y-3; C6-M5 (the values part).

### M8. Rule ids collide with subsection numbers — checked

**Scope:** line 13 and the `###` headings of §2-§4.

**Problem:** the ids count rules through each `##` section, while the `###` headings are numbered too, so one number
names two places: DS-2.3 is corners, §2.3 is Type; DS-2.8 is Increase Contrast, §2.8 is Motion; DS-3.7 is OverlayCard,
§3.7 is Messages; DS-4.4 is Title Case, §4.4 is Verbs. CONVENTIONS.md links `#37-messages-and-empty-states` (:302),
`#34-cards-over-a-screen` (:322) and `#28-motion` (:581). A backlog line that drops the prefix points at the wrong rule.

**Change (the two reviewers differ):** either extend line 13 ("n is the section, m counts the rules through it, so DS-2.8
is in §2.4; a subsection is cited with §, a rule with DS-") and keep the anchors (S), or drop the numbers from the `###`
headings and update the three anchors in CONVENTIONS.md (Y). The first changes fewer files.

**Sources:** S-M1, Y-4.

### M9. No scope, no non-goals, no risks — partly checked

**Scope:** the preamble, lines 8-17.

**Problem:**

- **Scope.** CONVENTIONS.md:11-12 opens with one; this document never says which files its rules and the check cover
  (`App/`, `Sources/Editor/`, the AppKit windows), what is out (`Spikes/`, `UITests/`, `EmojiData.swift`), or which
  strings §4 covers (`Localizable.xcstrings`, the Services menu's string, the Info.plist usage description).
- **Non-goals.** For example: no Dynamic Type, no components beyond those named, no change to product decisions.
- **Risks the document creates.** §4 changes localization keys, because the English text is the key (CV-12.2), so
  translations must be carried over; UI tests find controls by English label (UITests/SheetFlowUITests.swift:525 "All
  Notes", :543 "Every Note", checked); renaming ⌃⌥G must keep its `KeyboardShortcuts.Name` raw value, or people lose the
  shortcut; `EditorLook` copies `Look`'s steps with nothing keeping them equal.

**Change:** a "Scope" bullet for the owner to confirm, a "Non-goals" line, and a "Risks" list with mitigations: carry the
translations over and update the UI tests in the same commit; never change a `Name`'s raw value; have the check compare
`EditorLook` with `Look`.

**Sources:** S-M2, D-M15 (non-goals and risks).

### M10. Some rules have no id

**Scope:** lines 274-275 (the §3 intro), 277-298 (the §3.1 list), 503 (the §4 intro). The owner's, except two rows of
§3.1.

**Problem:** line 13 says each rule has an id, yet "one component draws each thing … the component gains it", which
governs all of §3, has none; neither has the component list, which CV-1.5 and CV-3.3 depend on, or "every string has
both". The drift report cannot cite them.

**Change:** move the §3 intro to §1 as DS-1.6 ("One component draws each thing: the one §3.1 lists for it; …"), and line
503 to DS-1.7.

**Sources:** S-M7.

### M11. §3.1's shared files contradict CV-1.1 — checked

**Scope:** lines 283, 289, 290, against CONVENTIONS.md:39-40, :63-65, :71-72. The owner's.

**Problem:** CV-1.1 gives a type another file uses its own file, and CV-1.4 excepts only `Surfaces.swift`. §3.1 puts
two styles in `ButtonStyles.swift`, three components in `Dropdowns.swift` and five types in `Menus.swift`, three of them
used from other files (`MenuEvents` at TableControls.swift:40 and SheetController.swift:128; `ActionMenu`;
`ChoiceMenu`). The column also leaves out the rest of `GlassControls.swift` (`ViewAnchor`, `AnchorView`, `DropdownMenus`,
`Accent`, `OutlineColor`, `NoteColor.swatch`, `sheetDidHide`, `ChoiceRow`), so the split has to guess where they go.

**Change:** "a row of §3.1 is one component and one file; the types in a row share it (an exception to CV-1.1)", with
the matching exception in CV-1.1; and a home for each leftover type, here or in CV-1.5.

**Sources:** S-M8; Z5-9.

### M12. DS-1.2's exceptions are incomplete — checked

**Scope:** lines 27-29, against 206, 426, 462, 36. The owner's.

**Problem:** only the system's panels are excepted, but Leaf keeps its own surfaces outside the sheet: the sticky note's
window (a product decision), the completion panel (`NSPanel`, CompletionPanel.swift:14), the editor's AppKit right-click
menu with Format and the table commands (MarkdownTextView.swift:254), the menu bar's menus, and Settings, opened from the
menu bar. The emoji viewer and Touch ID are system UI. `NSPrintOperation` and `NSAlert` are not panels. Read literally,
phase 6 would rebuild the editor's right-click menu as a `MenuPanel`.

**Change:** "**DS-1.2 The UI is drawn inside the sheet**, from the components of §3… The exceptions: the open and save
panels, printing, `NSAlert` through `presentAlert`, a sticky note's window, the completion panel, the editor's
right-click menu and the menu bar's menus (DS-3.22), and the system's own viewers (emoji, Touch ID)."

**Sources:** D-M8, Y-5; C6-M11, Z5-11.

### M13. DS-1.5: "every value" is too broad, "its own geometry" is stretched

**Scope:** lines 39-40, against 240-242 and 303. The owner's.

**Problem:** the exception is used later for values that are not geometry (InkSymbol's timings, the backdrop's 0.8 s
drift, the 0.012 brightness), and "as a named constant" can attach to 0. The check needs the exception stated exactly.

**Change:** "**DS-1.5 Every visual value is a token** (§2). A view writes a bare literal only for 0. A value that belongs
to one component alone (its geometry, its timing, its brightness) is a named constant of that component (CV-10.3)." Z5-1
(names in `Look` that one component reads) is the other side of this rule; settle both together.

**Sources:** Y-6; related Z5-1.

### M14. The spacing rule leaves ties open and contradicts "nearer" — checked

**Scope:** DS-2.1 (59-62), DS-2.18 (262, **(C)**), the concentric example (89-91). The owner's otherwise.

**Problem:** 3, 9, 11 and 14 map to two steps with no way to choose; "18 to 24" breaks "nearer" (16 is 2 away; the 18 is
WelcomeView.swift:221), and 20 is a tie; 21.5 is the recorder's inset, which lines 61-62 keep computed; "24 becomes 22 or
26" has the same gap. The concentric example (a ring 3 outside the segments) relies on a 3-point inset that DS-2.1
removes. "The values the code used most" (line 46) leaves out 14 and 1 (9 uses each) and keeps 24 (8). The "Typical use"
column moves values without saying so (a menu header's bottom: `xs` 4, 2 today).

**Change:** a tie rule the owner picks (for example "the step the same component already uses, otherwise down"); write
"18, 20, 21.5 and 22 go to 24" as a decision, not as "nearer", and take 21.5 out; list the segments' 3 as their own
geometry; one size for each "22 or 26" site; "where Typical use differs from the code, the column wins (a visible
change)".

**Sources:** D-M6, Y-7, Y-22, S-N5 (the 18 part); C6-M2, Z5-11.

### M15. Mapping font sizes ignores role, and "nothing else changes a token" is broken next line — checked

**Scope:** DS-2.4, lines 107-119. The mapping is the owner's; the weight and monospaced bullets are **(C)**.

**Problem:** 12 is nearer `leafCaption` (11.5) than `leafCallout` (13), yet maps to `leafCallout` (12 is at
GalleryView.swift:1463, FindBarView.swift:103). "11 to `leafFootnote`" sends every 11-point use to regular, but all eight
are bold or semibold marks that belong to `leafMark`, leaving `leafFootnote` with no user, and "small print" and "the
smallest labels" cannot be told apart. "13 to `leafCallout` or `leafIcon`" gives no test. "Nothing else changes a token"
is contradicted by `.monospaced()` in the next bullet and by `NumberField`'s `.monospacedDigit()`
(GlassControls.swift:557). `IconTile`'s symbol at size × 0.5 (:641) is not among the exceptions; `RoundCheck`'s regular
15 (:1392) would turn semibold.

**Change:** map by role, then size: "marks of 9-11 → `leafMark`; symbols in rows, menus and dropdowns → `leafIcon`; text
→ the nearest text token". "A token is used as it is, except `.weight(.semibold)` (button text, a selected item) and
`.monospaced()`/`.monospacedDigit()` **(C)**." Add `IconTile`'s 0.5; name a user for `leafFootnote` or drop it.

**Sources:** Y-8, Y-9, D-N4, S-N5 (the 12 part); C6-M3, Z5-7.

### M16. Colours: opacities with no token, and three absolute rules the kept tokens break — checked

**Scope:** DS-2.5 (125-150), DS-2.7 (172-173). The owner's, except `Look.disabled` **(C)**.

**Problem:**

- **No token, no mapping rule.** A view may not write an opacity, but these have no token: `SoftIconButton`'s symbol at
  0.8 (GlassControls.swift:416), the label ring at 0.55 (:95), "No Label" at 0.35 (:85), `KeyCombo`'s 0.85, 0.92, 0.12
  (:664-673), and the shadows of `IconTile` (:648), `KeyCombo` (:670) and text on paint (:449). Spacing and type have a
  "go to the nearest" rule; colour has none.
- **"The one place a fixed white is written"** (148) and "white or black only in shadows and painted buttons" (173) are
  broken by `IconTile`'s white symbol (:642), the swatch's check (:177), the glass fallback's highlight (:213) and the
  document's own `Look.dimming`, black at 0.18.
- **"Every colour token is defined for both appearances"** (172) is broken by `mint`, `teal`, the danger paint and every
  accent, fixed colours kept "as now" (:9-10, :29-31, :151-156).
- **"The one place system hues are used outside `Look`"** (150) is broken by DS-3.24's editor colours.

**Change:** tokens for the symbol tone (0.8) and the label ring (0.55); `KeyCombo`'s values and the two shadows as their
components' own; "an opacity not listed goes to the nearest token of the same role, marked for the owner"; one list of
the allowed fixed whites and blacks in DS-2.7, deleted from 148; "the accents and the danger paint are fixed by design".

**Sources:** D-M7, Y-10; C6-M4.

### M17. The concentric-radius rule contradicts the menu and panel radii

**Scope:** DS-2.3 (90-91) against DS-3.4 (321-326) and DS-3.7 (362-364). The owner's.

**Problem:** "A shape inside another has the outer radius minus the inset." A menu is `medium` 12 with `Inset.menu` 6,
so its rows should be 6, but they are `small` 8; a panel card is 16 with an inset of 16, so its rows should be 0, but its
font and backup rows are 8. Only the segments and the completion panel follow the rule.

**Change:** limit the rule to rings drawn outside a shape and to shapes inset by less than half the outer radius; say
that rows in menus and panel cards take `Radius.small` whatever holds them.

**Sources:** D-M5.

### M18. Two names mean two things: "hairline" and "panel"

**Scope:** hairline at 139, 212-213, 424-425; panel at 52, 56, 69-70, 267, 290, 326, 359-364, 435, 537. DS-2.13 is
**(C)**.

**Problem:** the colour `Look.hairline` and the width `Look.Stroke.hairline` (0.5) share a name, and the toolbar's rule
uses the colour at `Stroke.line` (1), so "ruled off by a `Look.hairline`" reads as a 0.5 line. "Panel" means `MenuPanel`
(inset 6), the panel layout of `OverlayCard` (`Inset.panel`, 16), the completion panel, the sheet's `NSPanel` and
`NSOpenPanel`; rows 52 and 56 sit four lines apart with 6 and 16, and `Inset.panel` invites the wrong token for
`MenuPanel`.

**Change:** rename the colour (`Look.rule`, "a line of `Look.rule` at `Stroke.line`"); write "panel card" wherever the
`OverlayCard` layout is meant; under DS-2.2 add "`Inset.panel` is a panel card's; a `MenuPanel` takes `Inset.menu`".

**Sources:** Y-11.

### M19. The editor's values: `Look` rows Editor cannot read, and `EditorLook` unspecified

**Scope:** DS-2.3 (82-88), DS-2.13 (213, **(C)**), lines 8-10, DS-3.23 (468-472). The owner's otherwise.

**Problem:** DS-2.3 gives the completion panel and its rows `Look.Radius` steps, and DS-2.13 gives a table's grid and a
picture's hover frame `Look.Stroke` widths; Editor draws them and cannot see `Look`. DS-3.23 puts the same values in
`EditorLook` without saying which way the values flow or what its members are. Line 87 records the rows' change (5 to 8)
but not the panel's (8 to 12; its mask is 8 today, CompletionPanel.swift:105). Stage 5 asks whether `EditorLook` should
exist at all, since `EditorStyle` already holds the editor's metrics (Z5-4).

**Change:** settle Z5-4 first. Then either mark the editor rows "(`EditorLook`, DS-3.23)" or move them to DS-3.23, with
one line under §2 ("the editor's radii and line widths are in `EditorLook`/`EditorStyle`, on the same steps"), state the
direction of the values, and record the panel's change.

**Sources:** Y-12; C6-M12, Z5-4.

### M20. The editor changes clash with a decision CLAUDE.md says never to undo — checked

**Scope:** DS-3.23 and DS-3.24, lines 468-476. The owner's.

**Problem:** CLAUDE.md's "Product decisions (the owner's; never undo them)" ends its table bullet with "The owner asked
to redesign only the tables, not the rest of the rendering." DS-3.24 recolours the checkboxes, a picture's frame and
tags; DS-3.23 changes the room under pictures and the completion panel. A fresh session reading both will stop or pick
one.

**Change:** one line in DS-3.24 saying these change by the owner's choice of 2026-10-28, and the CLAUDE.md sentence
narrowed in the same commit (for example "…not the rest of the rendering, except the look the design system sets").

**Sources:** D-M13.

### M21. "Every menu" also covers lists inside panel cards

**Scope:** DS-3.4, lines 321-326, against DS-1.3 (33) and DS-3.7 (361). The owner's.

**Problem:** read literally, the font and backup lists become a glass `MenuPanel` inside a glass card, which DS-1.3
warns against. The notebook picker is a menu here and a panel card in DS-3.7.

**Change:** "This covers `ChoiceMenu`, `ActionMenu`, the places menu, the outline, the table's menu and More. The rows of
the notebook picker and of the lists inside panel cards (fonts, backups) are `MenuRow`s, without a `MenuPanel`."

**Sources:** Y-13; C6-N9.

### M22. The places menu would lose its chosen mark — checked

**Scope:** DS-3.4 (328-330) with DS-3.14 (414). The owner's.

**Problem:** the chosen mark is the check at the row's right, but a row with a button over its end keeps that button's
room instead. The notebook and trash rows carry the pencil and the … button, so the current notebook or the trash would
show no mark. Today no row in that menu has a check; the chosen row's icon lights up (GalleryView.swift:1327-1335, and
the accessory replaces the check at GlassControls.swift:1193-1200).

**Change:** either the accent icon is the chosen mark in a menu whose rows carry accessories, or the check goes before
the accessory; write the choice into DS-3.14.

**Sources:** D-M10.

### M23. `SoftIconButton` cannot take in the controls DS-3.2 gives it — checked

**Scope:** DS-3.2 (307-313), DS-3.10 (386-388; **(C)** in §3.1's row), DS-3.19 (449). The owner's otherwise.

**Problem:** its variants are "destructive" and "text face". `InfoMark` is tinted orange or muted and draws a 13-point
symbol in a 16-point frame (GlassControls.swift:994-996); the smallest `SoftIconButton` (22) draws a symbol of about 10.
The filter button shows its icon "in its label's colour", which no variant covers. The shortcut's reset is 16 × 16,
inside the recorder, "drawn like its ×" (the owner's request of 2026-10-02), yet DS-3.2's "Don't" makes it a
`SoftIconButton`.

**Change:** a `tint` variant that takes a token; then either a 16-point size, or take `InfoMark` and the reset out of
the "Don't" (they get hover and press from an unraised `SoftButtonStyle`).

**Sources:** D-M9; C6-M8.

### M24. The accessibility settings have no workable mechanism

**Scope:** DS-3.27 (498-499), DS-2.8 (175-176), DS-2.12 (208), DS-2.17 (250-251). The owner's.

**Problem:** static tokens cannot read `@Environment(\.accessibilityReduceMotion)`, and a static getter that reads
`NSWorkspace` redraws nothing when the setting changes. A move cannot become a fade by swapping the `Animation`: the view
has to change its transition. The paper (DS-2.12) is AppKit and the slide already checks Reduce Motion itself
(SheetController.swift:610, :629). DS-2.8 has no numbers, and "darker" is the wrong way in dark mode. Stage 5 adds that
no cleanup phase builds new behaviour (CLEANUP-2026-10-27.md:3, :124).

**Change:** decide first whether these three stay in the cleanup (Z5-2). If they do: colour tokens become dynamic
`NSColor`s that also answer the high-contrast appearances, with numbers the owner picks; "a view reads
`accessibilityReduceMotion` and passes it to `Look.Motion`"; drop "not in each view"; say what the transparency slider
shows while Reduce Transparency is on.

**Sources:** D-M11; Z5-2, C6-M5.

### M25. No contrast floor and no keyboard-focus rule — partly checked

**Scope:** DS-2.5 (131-133, 142), DS-3.24 (474-476), DS-3.26 (483-496). The owner's.

**Problem:** `Look.accent`'s deeper end is a text colour (found words, tags after DS-3.24). Gold's is about 2.6:1 on
white (computed from GlassControls.swift:156); the reviewer puts lime at about 2.5 and mint at about 3.2 (not checked),
all under 4.5:1 and lower on transparent paper. `Look.faint`, used for menu headers, is about 4:1. DS-1.2 rules out stock
controls, so keyboard reach is Leaf's own job, yet only the segments take focus and draw a ring (GlassControls.swift:
822-830), and `Look.focusRing` has no rule for which controls show it.

**Change:** a contrast floor (4.5:1 for text, 3:1 for marks, both appearances; a darker text variant for an accent below
it), and a "Keyboard" bullet in DS-3.26 listing the controls that take focus; both checked in DS-5.1.

**Sources:** D-M12.

### M26. DS-5.1 leaves out the new behaviours, macOS 15, the keyboard and a short sheet, and names no one — checked

**Scope:** lines 595-605. The owner's.

**Problem:** the list never turns on Increase Contrast, Reduce Motion or Reduce Transparency; never looks at macOS 15,
where glass is the material fallback with its own shadow (GlassControls.swift:209-215); has no keyboard pass; and checks
width, never height, though the sheet goes down to 200 high (SheetController.swift:202) and panels reach 520, so cards
must scroll (EncryptionViews.swift:124-136), which DS-3.7 never says. "Wide" has no width. The checks are in the passive,
so no one is named to run them.

**Change:** bullets for the three settings, macOS 15 (or listed for the owner), a keyboard-only pass and a 200-high
sheet; "wide" given in points; "whoever made the batch checks…; where no Mac is at hand the list goes to the owner;
whether a screen looks right is the owner's call". Add to DS-3.7: "a card scrolls with its dimming in a sheet shorter
than it".

**Sources:** D-M14, Y-18, Y-49; C6-N8.

### M27. DS-4.1's dash rule has no test

**Scope:** line 509. The owner's.

**Problem:** "where Russian needs them" cannot be checked, the rule does not name the dash (a range takes an en dash;
the strings use em dashes), and English is left to inference.

**Change:** "English uses no dashes. Russian uses an em dash (—) only where its grammar requires one (between subject and
predicate when the verb is left out) and an en dash in ranges («А–Я»). English writes a range out ("A to Z")."

**Sources:** Y-14; C6-N7.

### M28. DS-4.2's full-stop test contradicts its examples

**Scope:** lines 511-513, against 520-521. The owner's.

**Problem:** "Wrong password." is not a sentence but takes a full stop; "The trash is empty" is a sentence but takes
none. The kind of element decides, not grammar, and the kinds differ from DS-4.4's lists, which leaves placeholders,
setting names and segment labels undecided.

**Change:** "Messages, descriptions and an empty state's line end with a full stop, sentences or not; titles, buttons,
labels, menu items, segment labels and an empty state's title have none, even when they are sentences." The owner places
placeholders and setting names.

**Sources:** Y-15, D-N13 (part).

### M29. DS-4.4's Title Case for "card titles" clashes with the document's examples

**Scope:** lines 520-521, against 512-513 and 408-410. The owner's.

**Problem:** every empty state's title shown is in sentence case, and today's question titles are sentence-case
questions ("Delete this note forever?"). "Empty-state lines" could mean the title, the line or both. A reader cannot tell
whether "Delete This Note Forever?" is meant.

**Change:** "Title Case for menu items, buttons, segment labels and the titles of screens, panel cards and `ScreenCard`s;
sentence case for setting names, descriptions, placeholders, messages, an empty state's title and line, and a question
card's title."

**Sources:** Y-16, D-N13 (part).

### M30. DS-4.8 uses "…" as a placeholder right after the ellipsis rule

**Scope:** lines 559-561. **(C)**.

**Problem:** "New …", "Add …", "Insert …" are placeholders, and the Russian «Добавить…», «Вставить…» have no examples,
so they read as strings that end in an ellipsis. DS-4.3 already uses angle brackets for placeholders.

**Change:** "New <thing> (New Note, New Notebook…)", "Add <thing>", "Insert <thing>", «Добавить <что>», «Вставить <что>»,
each with its examples.

**Sources:** Y-17.

---

## Nit

- **N1. The token tables use six layouts** (48, 66, 80, 100, 128, 154, 182, 220, 226, 257, 268-270). The value column is
  Points, Value, Size, "Value now", "Colours now" or Seconds; the colour table puts the use first; the curve table names
  no tokens; DS-2.18 lists three `GalleryView` constants under "Token". *Change:* one layout, "Token | Value | For";
  name the curves or say they are not tokens; move the `GalleryView` rows under "Component constants". *Sources:* S-N1.
- **N2. §3.9's heading does not cover DS-3.20-3.22** (422, 453-464), and §3.3 Menus does not point to DS-3.22.
  *Change:* "Screens, the gallery, icons and the menu bar", and "The menu bar's menus: DS-3.22." in §3.3. *Sources:*
  S-N2.
- **N3. Four rules are stated twice:** DS-3.15 and DS-3.26's fourth bullet; DS-3.7's modality and DS-3.26's fifth;
  DS-3.11's field label and DS-3.26's first; DS-2.8, 2.12, 2.17 and DS-3.27. One breach becomes two drift findings.
  *Change:* keep one statement each; the other says "See DS-x.y". *Sources:* S-N3, Y-37.
- **N4. DS-4.9's "Not" column holds other content** (575, 582 **(C)**, 585): the ⌃⌥G rename, «выражение», a usage note;
  "Archive (Archive)" does not say when the capital applies; the split names Header «Заголовок» but not a Markdown
  heading's word. *Change:* only forbidden words in "Not"; a row for the find pattern; the rename as a bullet; the
  capital and the heading's word stated. *Sources:* S-N4, Y-48.
- **N5. Migration facts that are off — checked.** `NumberField` is a capsule (GlassControls.swift:567); only `TextArea`
  has 10 (:504). The gallery's list rows are glass at 12 (GalleryView.swift:1126-1128) and appear in no radius row.
  *Change:* drop `NumberField` from line 87; add the list rows to a row. *Sources:* S-N5 (radius part), Y-24, D-N3;
  C6-N2.
- **N6. Word examples that contradict their rules — checked (the count).** "The 14 pairs … become one string each": the
  inventory counts 12 that differ only in capitals and 2 that also differ in an ellipsis (INVENTORY-2026-10-27.md:901),
  and under DS-4.5 New Notebook… stays two strings. Line 375 writes "Restore All", line 553 "Restore All…". Open and
  Unlock are both «Открыть» under "one verb per action". "Add Row" is not "something that exists" **(C)**. «Раскладка»
  reads first as a keyboard layout **(C)**. ⌃⌥G toggles between gallery and editor (ARCHITECTURE.md:311), so "Show
  Gallery" names half of it. *Change:* fix each example or the rule. *Sources:* S-N6, Y-44, D-N11.
- **N7. "Visible changes" covers moved values only** (14-15). The three "(new behaviour)" rules, the menu placement,
  Esc on the backups and import cards, Welcome's recorder and the editor's accent change behaviour without moving a value.
  The most frequent motions also slow down: the press from 0.08 to 0.15, menus from 0.14 to 0.22 if `menuIn` is
  `standard`. *Change:* "Where a rule moves a value or changes what a person sees or how a control acts…", and mark the
  press and menu items for the owner to try. *Sources:* S-N7, D-N7.
- **N8. Four listed components have no section:** `SoftToggle`, `SoftSlider`, `NumberField`, `SoftSegments`, whose rules
  are spread over eleven ids. *Change:* a closing subsection with a DS-3.28 that lists those ids. *Sources:* S-N8.
- **N9. Menu placement covers dropdowns and the right-click menu only** (335-338): the table's menu, which flips above or
  beside its button (ARCHITECTURE.md:129), More and the outline (4 under the toolbar), vertical overflow; "container" is
  undefined; the 8 has no unit or token. *Change:* cover them, define the container, write "8 points (`Look.Space.m`)".
  Stage 6 rated this Major (C6-M10); Stage 5 adds that one function should compute it (Z5-3). *Sources:* D-N8, Y-32;
  C6-M10, Z5-3.
- **N10. Empty states write a shortcut the person can change** (408-410): "Press ⌘N…" (GalleryView.swift:973-977)
  goes wrong after a rebinding (ARCHITECTURE.md:343, not checked). *Change:* build the line from the current shortcut, or
  name the New Note button. *Sources:* D-N9.
- **N11. `ScreenCard`'s header** (379-381, **(C)**): Welcome's `glassCard` has none (WelcomeView.swift:246-252).
  *Change:* "an optional header", or "Welcome's cards gain one". *Sources:* D-N10, Y-34; C6-M7 (part).
- **N12. Ellipsis-free accessibility labels** (527-528, **(C)**) cost a second translated string per "…" command.
  *Change:* listen first (VoiceOver report, checklist item 34); if VoiceOver does not speak the "…", drop the clause.
  *Sources:* D-N12.
- **N13. A CONVENTIONS example goes stale:** CONVENTIONS.md:42-43 uses the private `SettingRow` as its "Do", but DS-3.9
  shares it. *Change:* update that example with this document. *Sources:* D-N14.
- **N14. "Icons never move" is too broad** (244-248): taken literally it forbids icons inside tiles that move in a
  reorder, and "jumps, shrinks, slides or changes size" repeats itself. *Change:* "An icon never moves or changes size
  within its control." *Sources:* D-N6, Y-28.
- **N15. Wording in §1-§2.** DS-1.1 "a look never costs a keystroke's 16 ms" (→ "no visual effect may make a keystroke
  take more than 16 ms, or the sheet more than 100 ms to appear"); DS-1.3 "nearly touch" has no measure and cards on a
  screen do not float; DS-1.4's parenthesis packs a rule, a source and a qualifier; DS-2.1 "computed … from tokens" is
  unclear; DS-2.10's three names do not map to its three states and its shadow numbers are unlabelled; DS-2.11 "with a
  highlight before" reads as "in front"; DS-2.18 mixes flat and nested names, and `dialog` where the prose says
  "question card". *Sources:* Y-19, Y-20, Y-21, Y-23, Y-25, Y-26, Y-29.
- **N16. Shorthand and one word per idea.** §3 drops `Look.` (`Radius.medium`, `xxs`) without saying so; "the accent
  outline" (416) names no token. One thing has two words: toolbar/strip, question/confirmation,
  selected/chosen/unchosen, brightens/glow, nut/hex nut, leading/at the right; "answers", "face" and "×" (close button
  and multiplication) are undefined. *Change:* one preamble line on shorthand; one word each ("toolbar", "question
  card", "selected"…). *Sources:* Y-30, Y-31.
- **N17. Wording in §3 — one item checked.** DS-3.7 "have `Shadow.card` and `Look.dimming` behind them" puts the shadow
  behind the card; DS-3.11 "every line of text" can mean any `Text`, and "six looks" lists five; DS-3.12's "Don't"
  reads like what the rule produces; DS-3.19 "lifts a fixed 2 points" is inexact, the note grows 2 points wider
  (`scaleEffect`, GlassControls.swift:368, :391); DS-3.20 is vague and its UI-test sentence is advice; DS-3.21 "the
  square looks better" (→ "the owner chose it over a pencil in a circle"); DS-3.25's title says "one way" and the body
  two means. *Sources:* Y-33, Y-35, Y-36, Y-38, Y-39, Y-40, Y-41.
- **N18. Wording in §4.** DS-4.1 "calm and complete" cannot be checked, and "cannot", "do not" read as the forbidden
  forms; DS-4.3 gives no English example; DS-4.5 "needs more" (input) and «Выберите папку…» puts an ellipsis on a
  prompt; DS-4.6 "a field's hint" is DS-4.4's "placeholder"; DS-4.7's statistics line is a format rule under a meaning
  title; DS-4.8's "Убрать; Снять шифрование" hides that the second is for encryption only, and "for the trash" attaches
  to one string or four. *Sources:* Y-42, Y-43, Y-45, Y-46, Y-47.

---

## Traceability

| Raw | Item | Raw | Item | Raw | Item |
|---|---|---|---|---|---|
| D-M1 | M2 | S-M1 | M8 | Y-1 | M4 |
| D-M2 | M3 | S-M2 | M9 | Y-2 | M6 |
| D-M3 | M1 | S-M3 | M4 | Y-3 | M7, B1 |
| D-M4 | B1 | S-M4 | M5 | Y-4 | M8 |
| D-M5 | M17 | S-M5 | M7 | Y-5 | M12 |
| D-M6 | M14 | S-M6 | M6 | Y-6 | M13 |
| D-M7 | M16 | S-M7 | M10 | Y-7 | M14 |
| D-M8 | M12 | S-M8 | M11 | Y-8, Y-9 | M15 |
| D-M9 | M23 | S-N1 | N1 | Y-10 | M16 |
| D-M10 | M22 | S-N2 | N2 | Y-11 | M18 |
| D-M11 | M24 | S-N3 | N3 | Y-12 | M19 |
| D-M12 | M25 | S-N4 | N4 | Y-13 | M21 |
| D-M13 | M20 | S-N5 | N5, M14, M15, B1 | Y-14 | M27 |
| D-M14 | M26 | S-N6 | N6 | Y-15 | M28 |
| D-M15 | M9, M5 | S-N7 | N7 | Y-16 | M29 |
| D-N1 | M4 | S-N8 | N8, M6 | Y-17 | M30 |
| D-N2 | M6 | | | Y-18 | M26 |
| D-N3 | N5 | | | Y-19-21, Y-23, Y-25, Y-26, Y-29 | N15 |
| D-N4 | M15 | | | Y-22 | M14 |
| D-N5 | B1 | | | Y-24 | N5 |
| D-N6 | N14 | | | Y-27 | B1 |
| D-N7 | N7 | | | Y-28 | N14 |
| D-N8 | N9 | | | Y-30, Y-31 | N16 |
| D-N9 | N10 | | | Y-32 | N9 |
| D-N10 | N11 | | | Y-33, Y-35, Y-36, Y-38-41 | N17 |
| D-N11 | N6 | | | Y-34 | N11 |
| D-N12 | N12 | | | Y-37 | N3 |
| D-N13 | M28, M29 | | | Y-42, Y-43, Y-45-47 | N18 |
| D-N14 | N13 | | | Y-44 | N6 |
| | | | | Y-48 | N4 |
| | | | | Y-49 | M26 |

Earlier findings this stage did not raise again, and which stay open: Z5-1, Z5-5, Z5-6, Z5-10; C6-M7 (except
`ScreenCard`), C6-M9, C6-M13, C6-M14, C6-M16, C6-N3-N6, C6-N10.
