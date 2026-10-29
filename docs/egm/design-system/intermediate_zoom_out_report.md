# Goldfish Review Report — Stage 8 (Intermediate Zoom Out)

Status: resolved

**Resolution (2026-10-29, the owner: "fix both Stage 8 Majors the simplest way … decline the Stage 8 Nits unless they
fix a real ambiguity"):**

| # | Suggestion | What was done |
|---|---|---|
| Z8-1 | Fixed | The literal-to-token mappings of DS-2.1 and DS-2.4 moved to the cleanup plan's phase 5; "the column wins" is gone. DS-2.1's examples now name a menu's separator (`xs`, as DS-3.4) and a `RoundCheck` row (`m`, as the code); the notes' word list gained "was", "were", "no longer", "moves to" |
| Z8-2 | Fixed | The eight single-reader names folded into DS-2.14's durations and curves: `Look.Motion` keeps the six shared names, and the rest are listed with their values and built in their components. CV-11.10 follows |
| Z8-3 | Fixed by Z8-2 | `slideIn`/`slideOut` are gone; the slide uses `standard` with AppKit's curves |
| Z8-4 | Declined | Each use now states its own curve |
| Z8-5 | Fixed (an ambiguity) | DS-1.7 says what the script checks and what is read; the Russian usage description is a phase 5 item |
| Z8-6 | Declined | |
| Z8-7 | Fixed (an ambiguity) | DS-3.7: a card taller than the sheet scrolls, its dimming with it **(C)** |
| Z8-8 | Fixed (an ambiguity) | DS-1.5 allows 1 as an identity and 2 to halve or double, as CV-10.1 |
| Z8-9 | Declined | Z5-4 (`EditorLook` against `EditorStyle`) is still open |

The Stage 5 findings the table below lists as holding were not raised again, and stay as they are.

**Target:** `docs/standards/DESIGN_SYSTEM.md` (lines 1-681, the full file, after the 34 fixes of Stage 7, commit `13cab54`)
**Reviewer lens:** `egm-zoom-out` (one instance), against `zoom-out-standard.md`, with `zoom_out_report.md` (Stage 5)
**Context given:** every file the target links to, plus `App/GlassControls.swift`.
**Constraints given:** as in Stage 5; also, the seven open escalations (E1-E7 of `goldfish_review_report.md`) need no
finding. The reviewer did not read the Stage 6 and 7 reports.

**Verdict:** needs changes, with no Blocker. The document still passes the context check, and its core still addresses
the root problem. Most of the fixes were cheap and helped: the notes for the cleanup, the scope bullet and DS-1.6 help a
fresh reader; four of Z5-11's five contradictions are gone; `MenuRow` and `MessageLine` say what they grow from. Two fixes
added weight:

- **The role-based mappings** (DS-2.1, DS-2.4) put a one-time migration procedure into the standing standard, and make an
  example column decide values.
- **The motion table** (DS-2.15) names every animation in `Look`, which now contradicts DS-1.5 outright, so the problem
  behind Z5-1 grew.

The rest are small contradictions the fixes created or exposed.

**Severity count (new or changed):** 0 Blocker · 2 Major · 7 Nit

**Elephant check:** I read the code behind these claims, and they hold:

- A menu's separator has a vertical padding of 3 today (GlassControls.swift:1253).
- `RoundCheck` calls itself "a row that is chosen or not" (:1373) and spaces its parts by 8 (:1387).
- The only 0.4 in App/ is the menu row's disabled state (GlassControls.swift:1317).
- `SheetToolbar` alone fills with the text background at 0.5 (:259).
- `check-translations.sh` reads `App/Localizable.xcstrings` only (scripts/check-translations.sh:10).
- Printing shows no panel (Sources/Editor/Export.swift:149).
- CV-10.1 allows 0, 1 and 2 (CONVENTIONS.md:489), where DS-1.5 now allows only 0.

The reviewer could not diff against the 605-line version, so "added by the fixes" is its judgement. I checked it against
the commit: finding 8's "only for 0" came from F10 (the old text was "only for 0 or for its own geometry"), and finding
1's "the column wins" came from F11.

---

## Major

### Z8-1. The role-based mappings are migration steps that stay in the standard, and an example column now decides values

**Scope:** DS-2.1's "Typical use" column (77-86) and first bullet (88-91); DS-2.4's second bullet (152-155); "Notes for
the cleanup" (22-26). "Otherwise the smaller" and "the column wins" came from F11 (**(C)** and "reads your rule"); DS-2.4's
mapping is the owner's, reworded by F12.

**Rationale:**

- **One-time steps.** "3 to 2 or 4…" and "text of 11 to `leafFootnote`…" tell phase 6 how to move today's literals.
  Once phase 6 ends there is nothing left to move, but "Notes for the cleanup" does not list them, so they stay as dead
  text.
- **The notes miss other migration words too:** "no longer centre" (398), "moves to `quick`" (275), "goes **(C)**"
  (299), "(they were the macOS accent and teal)" (539), "follow it too" (436-437).
- **"The column wins" gives values a third home, and the homes already disagree.**
  - A menu's separator: DS-2.1 sends its 3 to 2 (the column names no separator, so the smaller step wins), while DS-3.4
    says `xs` 4 (390-391, **(C)**).
  - `RoundCheck` gets an unchosen change: the column's `l` 10 for "icon and text in a row" turns its 8 into 10.
- **"Text of 11 to `leafFootnote`" fits nothing.** Every 11-point font in App/ is bold or semibold, and DS-2.4's own
  mapping sends these to `leafMark` (this is Z5-7 again).

**Suggested change:** move DS-2.1's first bullet and DS-2.4's second bullet under "Notes for the cleanup" (or into phase 5
of CLEANUP), so they go when phase 6 ends. Rename the column "For example" and drop "the column wins": each component's
value is written once, in DS-2.2 or §3, and any other literal goes to the nearest step, the smaller on a tie. Widen the
notes' word list ("no longer", "moves to", "goes", "was/were"), or mark every migration sentence the same way.

### Z8-2. Z5-1, changed: "every animation has a name in `Look.Motion`" contradicts DS-1.5, and the colours add more single-reader names

**Scope:** DS-2.15's rule (278-280) and table (282-296); DS-2.5's `toolbarFill` (181), `dimming` (182), `disabled` (185,
**(C)**); against DS-1.5 (61-63) and DS-2.5's own sentence (165-167). The DS-2.15 rule, `toolbarFill` and `dimming` are
the owner's; `blend`, `menuOut` and `message` are **(C)**.

**Rationale:** DS-1.5 makes a value that belongs to one component, "its timing" included, a named constant of that
component, as CV-10.3 does. DS-2.15 names every animation in `Look.Motion`, and it covers the clash for `InkSymbol` with an
exception, though `InkSymbol` is only the general case of DS-1.5. Eight of the fourteen names have one reader: `toggle`
(`SoftToggle`), `placeSwitch`, `reorder`, `flight` (all in GalleryView), `welcomeStep`, `message`, `slideIn`, `slideOut`.
Only `hover`, `press`, `blend`, `menuIn`, `menuOut` and `unfold` are shared. The colour table repeats the pattern against
its own new sentence ("a tone that belongs to one component alone … is a named constant of it"): `toolbarFill` is read by
`SheetToolbar` alone, `dimming` will be read by `OverlayCard` alone, and `disabled` by the menu row alone.

**Suggested change:** DS-2.15 opens "An animation two components share has a name in `Look.Motion`; a component's own is
a named constant of it, built from DS-2.14's durations and curves." Keep the six shared rows, and move the others to their
components' rules (`SoftToggle`, DS-3.19, Welcome, DS-3.12). `toolbarFill`, `dimming` and `disabled` become constants of
`SheetToolbar`, `OverlayCard` and `MenuRow`. Z5-1's earlier part (DS-2.2's single-reader insets, DS-2.18's sizes) still
holds.

---

## Nit

- **Z8-3. Z5-11's slide point, changed** (DS-2.15 row 290, the owner's). The fix kept `slideIn`/`slideOut` "through
  AppKit's timing functions", so `Look.Motion` must adapt to both SwiftUI and `NSAnimationContext` for one AppKit caller.
  The slide out also goes from 0.18 to 0.22 without a "had", and ARCHITECTURE.md:213 still says 0.18. *Change:* drop the
  two names; expose DS-2.14's durations as `TimeInterval`s for `SheetController` to use with AppKit's own curves; add "(the
  slide out had 0.18)".
- **Z8-4. Appearing and moving at once** (DS-2.14's curves, 269-273; rows `menuIn`, `placeSwitch`, `welcomeStep`; the
  owner's). A 4-point drop with a fade is ease out, a 10-point rise with a fade snappy, a 12-point rise with a fade ease
  out: each keeps today's curve, because "appearing" and "moving" cannot decide between them. *Change:* one line in
  DS-2.14, "something that appears as it moves takes ease out", applied to all three.
- **Z8-5. The scope bullet makes DS-1.7 untrue** (Scope 29-31, **(C)**; DS-1.7 68-69, the owner's). The check reads only
  the catalog, and the Apple Events usage description is an English literal in `project.yml:55`, with no Russian.
  *Change:* "check-translations.sh checks the catalog; the Services strings and the usage description are checked by
  reading", and phase 5 lists the missing Russian usage description for the owner.
- **Z8-6. DS-1.2 lists system APIs one by one** (46-51, the owner's, extended by F9). `NSPrintOperation` never shows
  anything (Export.swift:149-150), and every new piece of system UI would need another edit. *Change:* two categories,
  "what the system draws (its panels, `NSAlert` through `presentAlert`, menus, the emoji viewer, Touch ID)" and "the
  windows that are not the sheet (a sticky note, the completion panel)"; drop `NSPrintOperation`.
- **Z8-7. DS-5.1 checks a card rule no component rule states** (673 **(C)**; DS-3.7, the owner's). The gallery's question
  card does not scroll today, the encryption card does with its dimming (EncryptionViews.swift:124-136), and DS-3.7 does
  not say which is right, so whoever builds `OverlayCard` will not know. *Change:* DS-3.7 gains "an `OverlayCard` taller
  than the sheet scrolls, its dimming with it"; DS-5.1 gains "each item is a pass of its own".
- **Z8-8. "A bare literal only for 0"** (DS-1.5, 61-63, from F10) contradicts CV-10.1 (0, 1 and 2) and the document's own
  `.opacity(disabled ? Look.disabled : 1)`; a check built from it flags every identity value. *Change:* "only for 0, and
  for 1 as an identity (full opacity, no scale)", as CV-10.1 has it.
- **Z8-9. Z5-4, extended** (DS-2.3's first bullet 121-123; DS-2.13 255-257, **(C)**; DS-3.23, the owner's). F16 put the
  completion panel's radii and the editor's line widths "on these steps" because "the editor cannot read `Look`". The
  dependency runs App → Editor (ARCHITECTURE.md:39), so `Look` can read the Editor's values instead. *Change:* if
  `EditorLook` stays (Z5-4 argues against it), make its radius and stroke steps public and build `Look.Radius` and
  `Look.Stroke` on them, so each number is written once; otherwise drop "on these steps".

---

## Earlier findings (Stage 5)

| Id | Status |
|---|---|
| Z5-1 | Holds for DS-2.2 and DS-2.18; widened (Z8-2) |
| Z5-2 | DS-3.27's half holds (the paper's alpha, the slide's own Reduce Motion check, the backdrop and bounce are components'); the rest is E6 |
| Z5-3 | Holds and grew: DS-3.5 gained the above, beside and under-the-toolbar cases, still with no one function |
| Z5-4 | Holds; extended (Z8-9) |
| Z5-5 | Holds: ARCHITECTURE.md:213, :298 and :302 still conflict; CONVENTIONS' renames bullet does not cover this document's renames (`ChoiceRow` → `MenuRow`, `WideRecorder` → `ShortcutRecorder`) |
| Z5-6 | Holds, slightly grown (the Risks bullet's UI tests, DS-1.2's `presentAlert`) |
| Z5-7 | Holds, both halves (`leafFootnote` has no user; `EmptyState` has one caller) |
| Z5-8 | Partly fixed: `menuIn`/`menuOut` and `unfold` do not yet say they are `AnyTransition.menu` and `GalleryView.unfold`, moved |
| Z5-9 | Closed (E3 decides the grouping) |
| Z5-10 | Holds (`Look.Tile`'s aliases) |
| Z5-11 | Only the separator point holds (`Look.hairline` for separators against DS-3.4's `Divider()`); the slide point changed (Z8-3); the rest are fixed |
