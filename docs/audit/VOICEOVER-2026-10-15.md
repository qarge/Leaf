# VoiceOver audit, 2026-10-15

The Stage 0 plan's last Stage 4+ item ("Аудит VoiceOver"). Earlier audits fixed single points (A11Y-1 to A11Y-5 in
[AUDIT-2026-09-22](AUDIT-2026-09-22.md)); this pass walked every screen.

## Method

A Debug build with scratch folders (`-recoveryFolderPath`, `-notesFolderPath`, `-resetTestingSettings YES`), its
accessibility tree read through the Accessibility API on each screen: the note, the More menu, find and replace,
the outline, the gallery in both layouts with its menus, search, the trash, a confirmation card, the Move to card,
the places menu and its rename field, Settings (every card), All Shortcuts, the font chooser, a note's own window
and the welcome tour. Every control was checked for a name, a role, a value where it has a state, and a way to work
it. Fixes were checked the same way in the next build, actions included (the slider stepped, a colour label set and
cleared through Show Menu). VoiceOver's speech itself was not heard: that is the manual checklist's item 34.

## Findings

| ID | Where | Finding | Status |
|---|---|---|---|
| VO-1 | `GlassSlider` (Settings, welcome) | Transparency reached VoiceOver as an unknown element with no value and no way to move it. | fixed: `accessibilityRepresentation` with a system `Slider` (5% steps, read as a percentage) |
| VO-2 | gallery search, find, replace, font search, font size, notebook name fields | Named only by their placeholders, which go silent once there is text. | fixed: each has a label |
| VO-3 | shortcut recorders (Settings, All Shortcuts, welcome) | Nameless "Record Shortcut" fields. | fixed: each is named by its shortcut's purpose |
| VO-4 | gallery layout button | Its name was the layout in view ("Grid"); a press gave the other one. | fixed: "Layout", the layout as its value |
| VO-5 | Sort by | No value: the order was only an icon. | fixed: the order as its value |
| VO-6 | note tiles | A colour label was not read. | fixed: "Pinned, Green, …" |
| VO-7 | note tiles | Colour labels were only in the right-click menu, which VoiceOver could not open. | fixed: Show Menu (VO-Shift-M) opens it |
| VO-8 | More menu | Markdown Source, Focus Mode and Typewriter Mode gave no state while off. | fixed: On or Off as their value |
| VO-9 | find bar | The regular expression and replace buttons did not say when they were on; "All" was the Replace All button's name. | fixed: on buttons are selected (every `GlassIconButton` with `isActive`), "Replace All" |
| VO-10 | a note's own window | The window had no title and its text no name. | fixed: the note's title (not shown) and "Note" |
| VO-11 | confirmation cards, Move to, a trash stack, the font chooser, the backup list, the archive question | VoiceOver could leave a card for the screen behind it. | fixed: modal, each on its own (an empty group made modal hid the whole of Settings) |
| VO-12 | magnifiers, the replace row's arrow, the welcome's check | Decorative pictures were read ("Search", "Selected"). | fixed: hidden |
| VO-13 | `KeyCombo` | Read by key names, but as an unknown element. | fixed: static text |
| VO-14 | the leaf's menu | Each item's title starts with the icon put into it (`showImageInTitle`), an attachment character. | open: how VoiceOver reads it needs listening (checklist item 34) |
| VO-15 | the note | VoiceOver reads the Markdown as written (`- [ ] milk`), not the rendered note. | accepted: the text is the note; the table and code block commands are in the right-click menu and the Edit menu (A11Y-5) |

Not changed: three Choose… buttons in Settings and several Close buttons share their names; each sits in its row or
card, which says what it is for.
