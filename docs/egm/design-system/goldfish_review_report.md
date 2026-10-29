# Goldfish Annotated Review Report — Stage 7 resolution

**Target:** `docs/standards/DESIGN_SYSTEM.md` (lines 1-605)
**Findings:** `docs/egm/design-system/critic_report.md` (1 Blocker · 30 Major · 18 Nit)
Status: resolved

**Resolution (2026-10-29, the owner: "auto accept"):** all 34 PROPOSE FIX edits (F1-F34) applied to the target. Three
changes from the proposals:
- **F29:** the second new sentence (a menu that does not fit; More and the outline) also carries **(C)**, since it is
  Claude's text, like the first.
- **F20:** the two new check bullets carry **(C)**. The 200-high one now reads "to see that a card taller than the sheet
  scrolls", because only the encryption card is known to scroll today.
- **F3, F30:** two lines rewrapped to stay within 120 characters.

The contested point and the declined Nits are unchanged. Line numbers below are from before the edits; the target grew
from 605 to 680 lines.

**The owner's decisions on the escalations (2026-10-29), applied:** E1 (a), `snappy` is the one spring allowed; E2 (a),
Return confirms only an action that can be undone; E3 (a), §3.1's grouped files stay, settling the CONVENTIONS review's
E3 too (CV-1.1, and CV-1.5 places the leftover types; `ViewAnchor` and `AnchorView` go to `Menus.swift` and
`NoteColor.swatch` to `Look.swift`, not as E3 proposed, because their users are the menus and the gallery); E4 (a), the
editor's look is the owner's choice of 2026-10-28 and CLAUDE.md's sentence narrows; E5 (a), `InfoMark` and the reset
keep 16 points with an unraised `SoftButtonStyle`; E6 (a), DS-2.8, DS-2.12, DS-2.17 and DS-3.27 moved to §6 "After the
cleanup" as DS-6.1 to DS-6.4, unchanged; E7, the contrast floor and keyboard focus joined §6 as DS-6.5 and DS-6.6.

## How each finding was sorted

These are the owner's instructions for the CONVENTIONS review (`docs/egm/goldfish_review_report.md`), applied again
here:

- **PROPOSE FIX:** the Blocker, and every fix that makes a rule clearer or removes a contradiction.
- **ESCALATE:** anything that would change a choice the owner made in the phase 2 interview. The document is the record of
  that interview: a rule without **(C)** is the owner's, a rule with **(C)** is Claude's (line 6).
- **CONTEST:** the finding is wrong, with evidence the reviewer could read.
- **DECLINE:** a Nit that is only wording taste, or that neither clarifies a rule nor removes a contradiction.

A fix marked **reads your rule** changes no choice. It settles which reading of an owner's rule the text means, chosen to
fit that rule's own examples, or the code where the rule is silent. Reject it if it is not what you meant. New text that
is Claude's own carries **(C)**.

**Facts checked for this report:**

- **The dimming sentence came from somewhere else.** DS-3.7's "kept out of hit-testing, or it swallows the clicks" first
  appears in commit `8c1af7c` (2026-09-18), about `hoverable(in:)`, an overlay that dimmed a control under the pointer:
  "the overlay must stay out of hit-testing, or it swallows the clicks". `hoverable` no longer exists in App/, and the
  sentence lives on in ARCHITECTURE.md:308. It was never about the cards' dimming, and all seven of those catch clicks.
- **Return on a card does nothing today.** No card has `.defaultAction`, and the gallery leaves Return to the card while
  one is open (GalleryView.swift:398-402).
- **Most-used values behind the (C) choices.** Question cards are 340 wide twice and 360 once (GalleryView.swift:759,
  EncryptionViews.swift:187; SettingsView.swift:304). Panel cards are 420 twice, 440 once and 360 once. Rings are 2.5 five
  times and 2 once (GlassControls.swift:182, :824; GalleryView.swift:1090, :1128; TrashViews.swift:38, :64). "Unarchive"
  and "Move Back" are both strings today, once each.
- **Anchors into this document.** CONVENTIONS.md links `#28-motion`, `#34-cards-over-a-screen` and
  `#37-messages-and-empty-states`. No file links `#39-…`, so renaming §3.9 breaks nothing.
- **Russian strings that exist.** «Добавить файл шрифта…», «Добавить строку выше», «Вставить таблицу», «Регулярное
  выражение». There is no "Add Row", only "Add Row Above" and "Add Row Below".
- **The usage description.** The Apple Events usage description is set in `project.yml` (`INFOPLIST_KEY_…`); the
  Services menu's strings are in `App/Services/en.lproj` and `ru.lproj`.

## Summary

| # | Finding | Sev. | Suggestion |
|---|---|---|---|
| B1 | Motion names have no values | Blocker | PROPOSE FIX (F1, reads your rule) |
| M1 | "No springs" against `snappy` | Major | **ESCALATE (E1)** |
| M2 | Dimming out of hit-testing | Major | PROPOSE FIX (F2): the sentence came from another overlay |
| M3 | Return confirms a destructive card | Major | **ESCALATE (E2)** |
| M4 | What (C) covers, and whether it binds | Major | PROPOSE FIX (F3) |
| M5 | No basis for (C) choices, no alternatives | Major | PROPOSE FIX (F3) for the (C) basis; the owner's structural choices are in E2, E6 and Z5-4 |
| M6 | Migration notes inside the rules | Major | PROPOSE FIX (F4) |
| M7 | "The values here are the source" | Major | PROPOSE FIX (F5) |
| M8 | Rule ids against subsection numbers | Major | PROPOSE FIX (F6) |
| M9 | No scope, non-goals, risks | Major | PROPOSE FIX (F7) for scope and risks; non-goals wait for E4 and E6 |
| M10 | Rules without ids | Major | PROPOSE FIX (F8) |
| M11 | §3.1 files against CV-1.1 | Major | **ESCALATE (E3)**, the CONVENTIONS review's open E3 |
| M12 | DS-1.2 exceptions incomplete | Major | PROPOSE FIX (F9, reads your rule) |
| M13 | DS-1.5 "every value", "own geometry" | Major | PROPOSE FIX (F10, reads your rule) |
| M14 | Spacing ties, 18, 21.5 | Major | PROPOSE FIX (F11, reads your rule) |
| M15 | Type mapping by size alone | Major | PROPOSE FIX (F12, reads your rule) |
| M16 | Colours with no token; absolute rules broken | Major | PROPOSE FIX (F13, reads your rule) |
| M17 | Concentric rule against menu radii | Major | PROPOSE FIX (F14, reads your rule) |
| M18 | "hairline" and "panel" clash | Major | PROPOSE FIX (F15) |
| M19 | Editor rows in `Look` tables | Major | PROPOSE FIX (F16); whether `EditorLook` exists is Z5-4 |
| M20 | Editor changes against CLAUDE.md's "never undo" | Major | **ESCALATE (E4)** |
| M21 | Lists inside panel cards as menus | Major | PROPOSE FIX (F17, reads your rule) |
| M22 | Places menu loses its chosen mark | Major | PROPOSE FIX (F18, reads your rule) |
| M23 | `SoftIconButton` cannot take in its controls | Major | PROPOSE FIX (F19) for the tint; **ESCALATE (E5)** for `InfoMark` and the reset |
| M24 | Accessibility settings: no mechanism | Major | **ESCALATE (E6)**, with Z5-2 |
| M25 | No contrast floor, no keyboard focus | Major | **ESCALATE (E7)** |
| M26 | DS-5.1 gaps | Major | PROPOSE FIX (F20); the settings and keyboard checks wait for E6 and E7 |
| M27 | Dash rule has no test | Major | PROPOSE FIX (F21, reads your rule) |
| M28 | Full-stop test against its examples | Major | PROPOSE FIX (F22, reads your rule) |
| M29 | Title Case for card titles | Major | PROPOSE FIX (F23, reads your rule) |
| M30 | "…" as a placeholder | Major | PROPOSE FIX (F24) |
| N1 | Table layouts | Nit | DECLINE |
| N2 | §3.9 heading | Nit | PROPOSE FIX (F25) |
| N3 | Rules stated twice | Nit | DECLINE |
| N4 | DS-4.9's "Not" column | Nit | PROPOSE FIX (F26) |
| N5 | Migration facts | Nit | PROPOSE FIX (in F16) |
| N6 | Word examples | Nit | PROPOSE FIX (F27) for the 14 pairs; CONTEST for Restore All; DECLINE the rest |
| N7 | "Visible changes" covers values only | Nit | PROPOSE FIX (F28) |
| N8 | Components without a section | Nit | DECLINE |
| N9 | Menu placement coverage | Nit | PROPOSE FIX (F29, reads your rule) |
| N10 | ⌘N in empty states | Nit | DECLINE (a code item for phase 5) |
| N11 | `ScreenCard`'s header | Nit | PROPOSE FIX (F30) |
| N12 | Ellipsis in accessibility labels | Nit | DECLINE (a (C) rule you review anyway) |
| N13 | CONVENTIONS' `SettingRow` example | Nit | DECLINE here (CONVENTIONS, outside this target) |
| N14 | "Icons never move" too broad | Nit | PROPOSE FIX (F31) |
| N15 | Wording in §1-§2 | Nit | PROPOSE FIX (F32) for four; DECLINE the rest |
| N16 | Shorthand, one word per idea | Nit | PROPOSE FIX (F4) for shorthand; DECLINE the rest |
| N17 | Wording in §3 | Nit | PROPOSE FIX (F33) for five; DECLINE the rest |
| N18 | Wording in §4 | Nit | PROPOSE FIX (F34) for three; DECLINE the rest |

**Count:** 34 PROPOSE FIX edits (F1-F34) covering 1 Blocker, 24 Majors and 12 Nits; 7 escalations; 1 contested
sub-point; 6 Nits declined whole and parts of 5 others (N6, N15-N18).

---

## Escalations (need your decision)

### E1 = M1. "No springs", while `snappy` is a spring [`design`] - Severity: Major
* **Affected Scope:** DS-2.14, lines 226-233 (your choice of 2026-10-28)
* **Discrepancy Description:** SwiftUI's `snappy` is a spring with a small bounce. The sort's `.spring(duration: 0.4,
  bounce: 0.15)` (GalleryView.swift:650) is nearly `.snappy(duration: 0.4)`, so the rule bans a spring and keeps the
  same spring. `check-design.sh` cannot tell whether `.snappy` passes.
* ***AI Suggestion:*** ESCALATE
* ***Justification:*** only you know whether "no springs" meant "only the three named curves", "no bounce" or "no
  springs at all".
* ***Proposed Edit:*** three ways:
    * (a) Recommended, the least change: "only the named curves". Line 232 becomes "No other springs and no
      ease-in-out: …". `snappy` is SwiftUI's `.snappy(duration:)` with its own small bounce; `.spring`, `.bouncy` and
      `.interpolatingSpring` are not written. The sort feels as it does now.
    * (b) "No bounce": the moving curve is `.smooth(duration:)`, a spring that never overshoots.
    * (c) "No springs at all": the moving curve is a fixed `.timingCurve(…, duration:)`, chosen with you.

### E2 = M3. Return confirms a destructive card [`design`] - Severity: Major
* **Affected Scope:** DS-3.7, lines 372-374
* **Discrepancy Description:** today Return does nothing on a card. The rule gives the action `.defaultAction`, red ones
  too. In the trash, ⌘⌫ asks Delete Forever (GalleryView.swift:387-388), so ⌘⌫ then Return would erase notes for good.
  That goes against DS-1.1.
* ***AI Suggestion:*** ESCALATE
* ***Justification:*** the button order and the keys are your choice. Changing them is yours to decide.
* ***Proposed Edit:*** two ways:
    * (a) Recommended: "the action at the right, with `.defaultAction` (Return) when it can be undone (trash, restore,
      archive, import, restore from a backup); on a card for an action that cannot be undone, Return does nothing, and
      the action is painted red."
    * (b) Keep the rule as written. Return confirms every card, Delete Forever and Empty Trash included.

### E3 = M11. §3.1's file grouping against CV-1.1 [`structural`] - Severity: Major
* **Affected Scope:** §3.1 (lines 283, 289, 290); CONVENTIONS.md CV-1.1 and CV-1.5
* **Discrepancy Description:** CV-1.1 gives a type another file uses its own file; §3.1 puts five types in `Menus.swift`,
  three in `Dropdowns.swift` and two in `ButtonStyles.swift`. The leftover types of `GlassControls.swift` (`ViewAnchor`,
  `AnchorView`, `DropdownMenus`, `Accent`, `OutlineColor`, `NoteColor.swatch`, `sheetDidHide`) have no home.
* ***AI Suggestion:*** ESCALATE. This is the CONVENTIONS review's E3, still open; one answer settles both.
* ***Justification:*** both rules are yours; either fix changes one of them.
* ***Proposed Edit:*** as in the CONVENTIONS review: (a) recommended, §3.1's File column wins and CV-1.1 gains "a family
  of components that DESIGN_SYSTEM.md §3.1 lists in one file stays in that file"; (b) CV-1.1 wins and §3.1 gives each
  shared type its own file. Either way, the leftovers go to the file of the component that uses them (`ViewAnchor`,
  `AnchorView`, `DropdownMenus` to `Dropdowns.swift`; `Accent`, `OutlineColor` to `Look.swift`; `NoteColor.swatch` to
  `ColorLabelRow.swift`) **(C)**.

### E4 = M20. The editor's new look against "redesign only the tables" [`design`] - Severity: Major
* **Affected Scope:** DS-3.23 and DS-3.24 (lines 468-476); CLAUDE.md, Product decisions ("The owner asked to redesign
  only the tables, not the rest of the rendering.")
* **Discrepancy Description:** both are your words, and a fresh session reading both will stop or pick one.
* ***AI Suggestion:*** ESCALATE
* ***Justification:*** only you know whether the interview of 2026-10-28 narrows the older decision.
* ***Proposed Edit:*** (a) recommended: the design system wins for the values it names. DS-3.24 gains "(the owner's
  choice of 2026-10-28, which narrows the earlier "only the tables")", and CLAUDE.md's sentence becomes "…not the rest of
  the rendering, beyond the values DESIGN_SYSTEM.md sets". (b) The old decision wins: DS-3.23 keeps only the table and
  completion-panel values, and DS-3.24 goes.

### E5 = M23 (part). `InfoMark` and the shortcut's reset as `SoftIconButton`s [`design`] - Severity: Major
* **Affected Scope:** DS-3.2's "Don't" (312-313), DS-3.10 (386-388)
* **Discrepancy Description:** the smallest `SoftIconButton` is 22. `InfoMark` is 16 × 16 (GlassControls.swift:994-996).
  The reset sits inside the recorder, 16 × 16, "drawn like its ×" (your request of 2026-10-02). DS-3.2 makes both
  `SoftIconButton`s.
* ***AI Suggestion:*** ESCALATE
* ***Justification:*** both statements are yours, and each fix keeps one of them.
* ***Proposed Edit:*** (a) recommended: both keep their 16-point size and take hover and press from an unraised
  `SoftButtonStyle`; DS-3.2's "Don't" drops them and says so. (b) `SoftIconButton` gains a 16-point size for these two.

### E6 = M24 with Z5-2. The three accessibility behaviours [`design`; Stage 5 `zoom-out`] - Severity: Major
* **Affected Scope:** DS-2.8, DS-2.12, DS-2.17, DS-3.27; CLEANUP-2026-10-27.md:3, :124
* **Discrepancy Description:** Increase Contrast, Reduce Transparency and Reduce Motion are marked "(new behaviour)", but
  the cleanup puts new features off and phase 6 must not change behaviour, so no phase builds them. If they stay, "through
  the tokens, not in each view" cannot work as written: static tokens cannot see a setting change, a move cannot become a
  fade by swapping the `Animation`, and DS-2.8 has no numbers ("darker" is the wrong way in dark mode).
* ***AI Suggestion:*** ESCALATE
* ***Justification:*** whether a feature joins the cleanup is your call (CLEANUP-2026-10-27.md:3).
* ***Proposed Edit:*** (a) recommended: they move to an "After the cleanup" section with their rules unchanged, and
  DS-5.1 checks them once they are built. (b) They stay, phase 5 lists them as feature items, and the rules change:
  colour tokens become dynamic colours that also answer the high-contrast appearances (numbers you pick, for example
  `muted` 0.8, `faint` 0.65, `hairline` 0.2, as "more opaque"); "a view reads `accessibilityReduceMotion` and passes it
  to `Look.Motion`"; "not in each view" goes.

### E7 = M25. A contrast floor and keyboard focus [`design`] - Severity: Major
* **Affected Scope:** DS-2.5 (131-133, 142), DS-3.24, DS-3.26
* **Discrepancy Description:** the accent's deeper end is a text colour. Gold's is about 2.6:1 on white (computed);
  lime's and mint's are lower than 4.5:1 by the reviewer's figures. Only the segments take keyboard focus, and
  `Look.focusRing` has no rule for which controls show it.
* ***AI Suggestion:*** ESCALATE
* ***Justification:*** a floor changes your accent colours where they are text; focus on every control is new behaviour.
* ***Proposed Edit:*** (a) a floor of 4.5:1 for text and 3:1 for marks, in both appearances, with a darker text shade
  of an accent that falls below it; (b) a "Keyboard" bullet in DS-3.26 listing the controls that take focus. Either or
  both, now or after the cleanup.

---

## Proposed edits

Each edit quotes the new text in full. Line numbers are from before the edits.

### F1 = B1. The motion table — reads your rule

Lines 232-233 become:

> No springs and no ease-in-out: the press (0.08) moves to `quick`; the sort and filter (a spring of 0.4), the flight
> (0.5) and Welcome's step (0.45) move to `slow` (the owner's choice, 2026-10-28).

(E1 may change its first words.) Lines 235-238 (DS-2.15) become:

> **DS-2.15 Every animation and transition has a name in `Look.Motion`,** made of a duration and a curve. A view writes
> the name, never `.easeOut(duration:)` or an inline `AnyTransition`. Where a row has two curves, the first is for
> coming in and the second for going; where DS-2.14 gives no curve (a change in place), it is ease out **(C)**.
>
> | Name | Duration | Curve | What it moves |
> |---|---|---|---|
> | `hover` | `quick` | ease out | a control's lift or highlight under the pointer |
> | `press` | `quick` | ease out | a control pressing in, and back |
> | `blend` (new) **(C)** | `quick` | ease out | a colour or a mark changing in place: the filter's colour, the chosen icon |
> | `menuIn` | `standard` | ease out | a menu: a 4-point drop and a fade |
> | `menuOut` **(C)** | `quick` | ease in | a menu: a fade |
> | `unfold` | `standard` | snappy | rows moving apart for what unfolds under one, which fades in |
> | `slideIn`, `slideOut` | `standard` | ease out, ease in | the sheet's frame and alpha, through AppKit's timing functions |
> | `toggle` | `standard` | snappy | a switch's knob |
> | `placeSwitch` | `slow` | snappy, ease in | the new place rising 10 points with a fade; the old one fading |
> | `reorder` | `slow` | snappy | the sort and the filter: notes moving, coming and going |
> | `flight` | `slow` | snappy | the new notebook's tile flying to its place |
> | `welcomeStep` | `slow` | ease out, ease in | Welcome's next step rising 12 points with a fade; the last one fading |
> | `message` **(C)** | `quick` | ease out, ease in | a `MessageLine`: a fade |

Lines 240-242 become:

> - Exceptions, constants of their own components: `InkSymbol` (out 0.18 ease in, in 0.26 ease out after 0.04, blur
>   2.5; nothing else animates its frame, so the 0.3 ease-in-out around it goes **(C)**), and Welcome's backdrop, which is
>   scenery, not motion of a control (its hue drift of 0.8 s, its blobs).

*Why these values:* each duration is the row of DS-2.14 its subject names. `menuOut` takes "a fade out" (`quick`) over
"menus", because today's menus close faster than they open on purpose (GlassControls.swift:1075-1077). `slideIn` and
`slideOut` stay names, and the slide's exception goes: AppKit reads the same duration and curve. `blend` gathers the
colour and mark changes that had no name (GalleryView.swift:607, :1468).

### F2 = M2. The dimming catches clicks

Lines 369-371 become:

> - Both cast `Shadow.card` and sit on `Look.dimming`, which catches every click outside the card: a click there is
>   Cancel, and nothing behind the card receives it. The card alone is `.accessibilityAddTraits(.isModal)`, never the
>   group with the dimming: an empty group made modal hid the whole of Settings.

*Why not an escalation:* the sentence it replaces was about `hoverable(in:)`'s overlay, not the cards' dimming (commit
`8c1af7c`), and the fix keeps the behaviour every card has. Follow-up outside this target: ARCHITECTURE.md:308 carries
the same stale sentence.

### F3 = M4, M5. What (C) covers, its basis

Line 6 becomes:

> Where the owner left a detail to Claude, the rule is marked **(C)**: Claude's choice, the value or word the code used
> most, and on a tie the one on the scale or that changes least; a (C) rule chosen for another reason gives it. The mark
> covers the sentence, row or bullet it ends (in a table's first cell, its row), or the whole rule when it is in the
> rule's title. A (C) rule applies like any other until the owner changes it; the owner reviews them in phase 3.

Line 255 becomes `**DS-2.18 Fixed sizes are named** **(C)**; a value with no "becomes" is the code's:`.
Lines 424-425 become:

> **DS-3.16 Every screen begins with a `SheetToolbar`** of `toolbarHeight`, `Look.toolbarFill` ruled off by a line of
> `Look.hairline` at `Stroke.line`. Welcome has one too, in place of its own row **(C)**. Its empty parts drag the window.

Line 112 is rewritten in F12. *Basis checked* for the widths, the ring and Unarchive (see Facts); the owner's structural
choices (Return, static tokens, `EditorLook`) are in E2, E6 and Z5-4.

### F4 = M6, N16. Notes for the cleanup, and shorthand

After line 15, two bullets:

> - **Notes for the cleanup.** "(new)" marks a token, component or family that phase 4 or 6 adds; "(from X)" a rename of
>   today's X; "becomes", "→", "had" and "as now" give today's value beside the rule's; "Don't:" and "Fix:" list code as
>   it stood at the inventory (`b63dfe8`). These notes go when phase 6 ends. Of §2, only `toolbarHeight`, the colours not
>   marked (new), the first six `Font.leaf…`, `GalleryView.toolbarMinimum` and `tileSide` exist today; every other token
>   family, `EditorLook` and `GalleryView.placeWidth` are new.
> - **Shorthand.** In §3 a token drops `Look.` (`Radius.small` is `Look.Radius.small`) and a spacing step its group (`xs`
>   is `Look.Space.xs`).

In §3.1: `SoftIconButton` (from `GlassIconButton`); `SoftTextButton` (from `GlassTextButton`); `SoftSlider` (from
`GlassSlider`); `SoftSegments` (from `GlassSegments`); `MenuRow` (new, from `ChoiceRow`); `MessageLine` (new, from
`ImportMessageCapsule`). Line 303 "(`staysPressed`)" becomes "(`staysPressed`, from `isActive`)"; line 447
"(`isSelectionShown`)" becomes "(`isSelectionShown`, from `selectionShown`)".

### F5 = M7. Values the code still holds

Lines 11-12 gain:

> Where a row says "as now", the value in `Look` is the source until this document writes it out; a change to it is
> written out here first **(C)**.

### F6 = M8. Ids and subsections

Line 13 becomes:

> - **Ids.** Each rule has an id (DS-n.m) for the drift report and the backlog: n is the section (§1 to §5), m counts the
>   rules through the whole section, so DS-2.8 sits in §2.4. A subsection is cited with §, a rule with DS-.

### F7 = M9. Scope and risks

Before line 16, two bullets:

> - **Scope** **(C)**. The look: every view and drawing in `App/` and `Sources/Editor/`, the AppKit windows included; not
>   `Spikes/` or `UITests/`. The words: `App/Localizable.xcstrings`, `App/Services/*.lproj` and the Apple Events usage
>   description in `project.yml`.
> - **Risks** **(C)**. The English text is a string's key (CONVENTIONS.md CV-12.2), so a string §4 changes carries its
>   Russian over, and the UI tests that find it by its label change in the same commit. A command §4 renames keeps its
>   `KeyboardShortcuts.Name`, so nobody loses a shortcut.

### F8 = M10. Ids for the two section rules

After DS-1.5:

> **DS-1.6 One component draws each thing,** the one §3.1 lists for it. A screen does not rebuild a component with its
> own modifiers; when a component lacks something a screen needs, the component gains it.
>
> **DS-1.7 Two languages.** The UI is in English and Russian. Every string has both, and `scripts/check-translations.sh`
> checks it.

Lines 274-275 become "DS-1.6 holds for every component here." Line 503 becomes "Every string is in English and Russian
(DS-1.7)."

### F9 = M12. DS-1.2's exceptions — reads your rule

Lines 27-29 become:

> **DS-1.2 Everything stays inside the sheet.** The UI is built from the components of §3, not stock pickers, forms,
> switches, popovers or separate windows. The exceptions: the system's own panels and viewers (`NSOpenPanel`,
> `NSSavePanel`, `NSPrintOperation`, `NSAlert` through `presentAlert` ([CONVENTIONS.md
> CV-6.5](CONVENTIONS.md#6-after-a-failure)), the emoji viewer, Touch ID); a sticky note's own window
> (`StickyNoteWindow`); the editor's completion panel and its right-click menu, which holds Format and the table
> commands; and the menu bar's menus (DS-3.22).

### F10 = M13. DS-1.5 — reads your rule

Lines 39-40 become:

> **DS-1.5 Every visual value is a token** (§2). A view writes a bare literal only for 0. A value that belongs to one
> component alone (its geometry, its timing, a tone of its own) is a named constant of that component ([CONVENTIONS.md
> CV-10.3](CONVENTIONS.md#10-constants)).

### F11 = M14. Spacing — reads your rule

Line 46: "Eight steps, the values the code used most:" becomes "Eight steps:". Lines 59-62 become:

> - 0 stays 0. Values between steps go to a step next to them: 1 to 2, 3 to 2 or 4, 5 and 7 to 6, 9 to 8 or 10, 11 to 10
>   or 12, 14 to 12 or 16; 18, 20 and 22 go to 24 (the owner's choice). Where two steps are given, the value takes the
>   step the Typical use column names for that place, otherwise the smaller **(C)**. Where the column differs from the
>   code, the column wins, as a visible change.
> - A padding computed from another value (indentation by heading level, a share of a control's size, the shortcut
>   recorder's inset around its button) stays computed; the values it starts from are tokens. A ring's distance outside
>   its shape (the segments' focus ring, 3) is the component's own geometry (DS-1.5).

### F12 = M15. Type by role — reads your rule

Lines 112-117 become:

> - A token is used as it is, with two changes allowed **(C)**: `.weight(.semibold)` for a button's text and a selected
>   item, and `.monospaced()` or `.monospacedDigit()` for monospaced text and figures (`Font.leafCallout.monospaced()`
>   for `TextArea`).
> - Literal sizes go to the token of their role, then of their size: a check, a chevron or another small mark of 9 to 11
>   points to `leafMark`; a symbol in a row, a menu or a dropdown to `leafIcon`; text of 11 to `leafFootnote`, 12 and
>   12.5 to `leafCallout` (the segments become 13), 13 to `leafCallout`, 14 to `leafBody`, 15 to `leafHeadline`, 17 to
>   `leafTitle`.

Lines 118-119 gain, before `KeyCombo`: "`IconTile`'s symbol, 0.5 of the tile's, and `RoundCheck`'s, 15 **(C)**;".

### F13 = M16. Colours — reads your rule

Lines 125-126 gain:

> A tone that belongs to one component alone (a round button's symbol at primary 0.8, a label swatch's ring at 0.55 and
> "No Label" at 0.35, `KeyCombo`'s caps, an icon tile's coloured shadow) is a named constant of it (DS-1.5) **(C)**.

Line 148 becomes "- Painted buttons (the accent, red) carry white text (DS-2.7)." Lines 149-150 end "…so they match
Finder. With the editor's own system colours (DS-3.24), they are the only system hues outside `Look`." Lines 172-173
become:

> **DS-2.7 Light and dark.** Every colour token is defined for both appearances (`Look.dynamic`), is a system colour that
> adapts, or is fixed by design: `mint`, `teal`, the accents and the danger paint. A fixed white or black appears only in
> shadows, in `Look.dimming`, in the glass fallback's highlight, and on paint: a painted button's text, an icon tile's
> symbol, a swatch's check.

### F14 = M17. Concentric corners — reads your rule

Lines 90-91 become:

> - **Concentric corners.** A ring drawn outside a shape has the shape's radius plus the gap: the segments' focus ring, 3
>   points outside a 17-point box, is 20. A shape that nearly fills another (inset by less than half the outer radius)
>   has the outer radius minus the inset. Rows in menus and panel cards take `Radius.small` whatever holds them.

### F15 = M18. "hairline" and "panel"

DS-2.13 (line 212): `hairline` 0.5 becomes `thin` 0.5 (the line widths are **(C)**; the colour `Look.hairline` is yours
and keeps its name). After line 74: "- `Inset.panel` is a panel card's (DS-3.7); a `MenuPanel` takes `Inset.menu`."
DS-3.16's wording is in F3.

### F16 = M19, N5. The editor's rows and two radius facts

Lines 87-88 become:

> - 10 (`TextArea`'s field) becomes 8, 14 (the find bar) 12, 18 (Welcome's cards) 16, 5 (the completion panel's rows) 8,
>   8 (the completion panel) 12. The completion panel's radii and the editor's line widths (DS-2.13) live with the
>   editor's other values (DS-3.23), on these steps; the editor cannot read `Look`.
> - The gallery's list rows keep 12, `medium` **(C)**.

### F17 = M21. Lists inside panel cards — reads your rule

Lines 325-326 become:

> This covers `ChoiceMenu`, `ActionMenu`, the places menu, the outline, the table's menu and More. The rows of the
> notebook picker and of the lists inside panel cards (fonts, backups) are `MenuRow`s on the card, without a `MenuPanel`.

### F18 = M22. The places menu's chosen mark — reads your rule

Line 330 ends: "…keeps that button's room instead; in such a menu (the places menu) the chosen row shows its icon in
`Look.accent` in place of the check, as it does now." Line 414's "a menu row, the check at its right;" becomes "a menu
row, the check at its right (in the places menu, its icon in the accent, DS-3.4);".

### F19 = M23 (part). A tint for `SoftIconButton`

Line 310 gains: "A tint draws the symbol in a token's colour (the filter button, in its label's colour) **(C)**."

### F20 = M26. Checking a screen

Line 595 becomes "**DS-5.1 At the end of a batch of UI work,** once, not after every edit, whoever made the batch looks at
each screen it touched:". The list gains:

> - on macOS 15 as well as 26 (glass is the material there), or listed for the owner where no macOS 15 is at hand;
> - at the sheet's lowest, 200 points high, where a card taller than the sheet scrolls;

Line 599's "and wide" becomes "and wide (1000 points or more) **(C)**". Line 605's "The owner looks at the looks
themselves." becomes "Whether a screen looks right is the owner's call." The settings and keyboard checks join after E6
and E7.

### F21 = M27. Dashes — reads your rule

Line 509's "Dashes only where Russian needs them; ranges "A to Z", «А–Я»." becomes:

> English uses no dashes. Russian uses an em dash (—) only where its grammar asks for one (between subject and predicate
> with the verb left out) and an en dash in a range («А–Я»); English writes a range out ("A to Z").

### F22 = M28. Full stops — reads your rule

Lines 511-513 become:

> **DS-4.2 Full stops.** A message, a description and an empty state's line end with a full stop, sentence or not ("No
> fonts match.", "Wrong password.", "Press ⌘N to write one."). A title, a button, a label, a menu item and an empty
> state's title do not, sentence or not ("The trash is empty", "No notes yet"); nor do a segment, a setting's name and a
> placeholder **(C)**.

### F23 = M29. Title Case — reads your rule

Lines 520-521 become:

> **DS-4.4 Title Case** (Apple's HIG) for menu items, buttons, segment labels and the titles of screens, panel cards and
> `ScreenCard`s; **sentence case** for setting names, descriptions, placeholders, messages, an empty state's title and
> line, and a question card's title, which is a question ("Delete this note forever?").

### F24 = M30. Placeholders in DS-4.8

Lines 559-561 become:

> | make something new **(C)** | New <thing> (New Note, New Notebook…) | Новая заметка, Новый блокнот… |
> | add something that exists **(C)** | Add <thing> (Add Font File…, Add Row Above) | Добавить <что> (Добавить файл шрифта…, Добавить строку выше) |
> | put into the text **(C)** | Insert <thing> (Insert Table) | Вставить <что> (Вставить таблицу) |

### F25 = N2. §3.9's heading

Line 422 becomes "### 3.9 Screens, the gallery, icons and the menu bar". At the end of §3.3: "The menu bar's menus are
AppKit's: DS-3.22."

### F26 = N4. DS-4.9's "Not" column

Line 575's last cell becomes "All Notes, Every Note for the screen", and a bullet under the table: "- ⌃⌥G's command
becomes Show Gallery." Line 582's last cell is emptied, and a row follows it:

> | a pattern in find **(C)** | regular expression | выражение (регулярное выражение) | шаблон |

### F27 = N6 (part). The 14 pairs

Lines 523-524's last sentence becomes "The 12 pairs that differ only in capitals become one string each; the 2 that also
differ in an ellipsis (All Shortcuts…, New Notebook…) follow DS-4.5."

### F28 = N7. Visible changes

Lines 14-15 become:

> - **Visible changes.** Where a rule moves a value (a radius, a duration, a shadow) or changes how something looks or
>   acts (a "new behaviour", a menu's placement, a key on a card), the backlog item that applies it is marked for the
>   owner to look at.

### F29 = N9. Menu placement — reads your rule

Lines 336-337's "a menu that would not fit moves in, never closer than 8 to the container's edge" becomes:

> a menu that would not fit moves in, never closer than 8 points (`Look.Space.m`) to the edge of the screen it is drawn
> over **(C)**. A menu that would not fit under its button goes above it, or beside it when neither fits (the table's
> menu); More and the outline hang 4 points under the toolbar at the right.

### F30 = N11. `ScreenCard`'s header

Line 380's "an `IconTile` (small) and a `leafHeadline` title" becomes "an optional header (an `IconTile`, small, and a
`leafHeadline` title; Welcome's cards have none)".

### F31 = N14. Icons

Line 244's "An icon never jumps, shrinks, slides or changes size in an animation." becomes "An icon never moves or changes
size within its control in an animation."

### F32 = N15 (part). Wording in §1-§2

- Lines 24-25: "A look never costs a keystroke's 16 ms or the sheet's 100 ms." → "No visual effect may make a keystroke
  take more than 16 ms, or the sheet more than 100 ms to appear."
- Line 192: "| State | Shadows |" → "| State | Shadows (colour, blur radius at (x, y)) |".
- Line 204: "`ultraThinMaterial` with a highlight before" → "on macOS 15, `ultraThinMaterial` with a highlight".
- Lines 61-62: done in F11.

### F33 = N17 (part). Wording in §3

- DS-3.7's shadow wording: done in F2.
- Line 397: "the six looks of today" → "the looks of today".
- Lines 443-444: "A note lifts a fixed 2 points under the pointer and presses in by 5.6 in both layouts" → "A note grows a
  fixed 2 points wider under the pointer and 5.6 narrower when pressed, in both layouts".
- Line 458: "(a pencil in a circle was tried, and the square looks better)" → "(a pencil in a circle was tried; the owner
  chose the square)".
- Lines 478-479: "**DS-3.25 Focus mode dims one way** **(C)**: text by its colour's alpha and decorations by the
  context's alpha, with the same factor, a picture's and a table's bars alike." → "**DS-3.25 Focus mode dims by one
  factor** **(C)**: text through its colour's alpha, decorations through the context's alpha, a picture's and a table's
  bars alike."

### F34 = N18 (part). Wording in §4

- Line 515: after "Leaf could not <verb> <object>" add ' ("Leaf could not save the note")'.
- Line 536: "a field's hint" → "a placeholder".
- Line 552: "Убрать; Снять шифрование" → "Убрать (encryption: Снять шифрование)". Line 564 becomes 'Not used: "Move to
  Trash" (say Delete), "Move Back" and "Put back" (say Restore or Unarchive), and "Unarchive" for the trash.'

---

## Contested

- **N6, "Restore All" against "Restore All…"** (S-N6). Line 375 names the command in prose, and DS-4.5 (lines 527-528)
  says the ellipsis belongs to the menu item or button, not to the command's name. Line 553's "Restore All…" is the item.
  Both lines follow the rule.

## Declined

N1 (table layouts), N3 (rules stated twice, already cross-referenced), N8 (components without a section), N10 (⌘N
written into the empty states: a code item for phase 5), N12 (the ellipsis clause is a (C) rule the owner reviews in
phase 3), N13 (CONVENTIONS.md's `SettingRow` example: outside this target, to fix with CONVENTIONS once DS-3.9 is
settled), and these parts: N6 (Open and Unlock share «Открыть», one verb may serve two actions; "Add Row"; «Раскладка»
**(C)**; Show Gallery), N15 (DS-1.3, DS-1.4, DS-2.18's names), N16 (one word per idea), N17 (DS-3.12's "Don't",
DS-3.20), N18 (DS-4.1's examples, DS-4.5's "needs more", DS-4.7's statistics line).

## Earlier-stage findings not in this list

Stage 7's reviewers did not raise these again, and they stay open for a later pass: Z5-1 (names in `Look` with one
reader), Z5-3 (one function places every menu), Z5-4 (`EditorLook` against `EditorStyle`), Z5-5 (ARCHITECTURE.md
restates the look), Z5-6 (SwiftUI mechanics in the design system), Z5-10 (`Look.Tile` aliases); C6-M7 (component parts,
except `ScreenCard`), C6-M9 (a click beside a menu), C6-M13 (what the check reads), C6-M14 (token types), C6-M16 (the
strip's sum), C6-N3-N6, C6-N10.
