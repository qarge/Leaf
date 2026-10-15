# Manual checklist after the audit (about 10 minutes)

What unit tests cannot cover. Use an empty notes folder (Settings → Notes) for steps 6–8, not your real notes.

1. `scripts/run.sh`, then ⌥Space over a full-screen app and on another Space: the sheet appears; Esc hides it and the keyboard goes back to the app you were in.
2. **⌘Q (AP-3):** with the sheet open over another app, type something and press ⌘Q: the sheet hides and Leaf keeps running (its menu bar icon stays); ⌥Space shows the text. Menu bar icon → Quit Leaf quits. With the Dock icon on, click it (Leaf becomes active) and press ⌘Q: Leaf quits. Relaunch: the text is there.
3. **Links (SEC-1):** in a note, ⌘-click each:
   - `[web](https://example.com)` and `[mail](mailto:you@example.com)` open at once;
   - `[file](file:///Applications/Calculator.app)` shows Calculator in Finder and does not start it; `[missing](file:///tmp/nope.txt)` says the file is not there;
   - `[vnc](vnc://example.com)` asks first, shows the full address, and Return means Cancel;
   - `[[Some note]]` and `[note](leaf://Some%20note)` open (or start) that note in the sheet.
4. **Shortcuts (AP-7):** in Settings → Shortcuts, try to give "New note" (everywhere) the keys of "All notes": refused with a message naming it. Try ⌥B for Bold: refused (⌥ with a letter types a character). A global shortcut with ⌥ only shows a soft note but is kept. ⌥Space stays the default.
5. "Hide from screen capture" on, type `[[` so suggestions show, and record the screen (⌘⇧5): neither the sheet nor the list is in the recording.
6. ⌘F "a" in a long note, type above a match, press Replace: a real match is replaced, typing stays smooth.
7. Open a note, change another line of the same file in TextEdit and save: the change shows in Leaf within a second; typing on afterwards makes no "(conflict)" copy.
8. Trash a note, then Put Back: it is back.
9. ⌃⌥G shows the gallery at once; choose another note with the arrows: the choice stays.
10. ⌃⌥M, hide the Dock (⌥⌘D), ⌃⌥M again: the original size comes back.
11. **Paste:** in Safari, Copy Image on a picture, then ⌘V in Leaf: a picture should be inserted (RV-9, unconfirmed — report the result); cells copied from Numbers paste as text; a screenshot to the clipboard (⌃⇧⌘4) pastes as a picture.
12. A note with `[[Meeting: notes]]`, a picture of its own and a picture from the web → Export PDF: fast, no hang; in the HTML export the wiki link points at `./Meeting: notes.md`.
13. Launch at login on: Leaf appears in System Settings → Login Items; if macOS asks for approval, Settings shows the hint with a button.
14. VoiceOver (⌘F5): a pinned note's tile says "Pinned", VO-Space opens it.
15. A note whose first line is `---` followed by a sentence and another `---` shows those lines as text, not hidden (DS-9).

## Fonts (Stage 3, ADR-0012)

16. Settings → Other fonts → Choose…: the list shows each font in its own face (Webdings and Arabic fonts in the plain face), and the search narrows it. Pick one: the note uses it, headings in its bold, code still monospaced.
17. Pick a font under "From Apple": a spinner shows, and a few seconds later it is chosen and moves to "On this Mac". With Wi-Fi off, a message says it could not be downloaded within about two minutes; report it if the spinner stays longer.
18. Add Font File… with a `.ttf` or `.otf` you have: it appears under "Added to Leaf" and is chosen. Quit and relaunch Leaf: the note still uses it. Remove it with the minus button: the note falls back to the default face (unless the Mac has the same font), and the file you picked is still where it was. A file that is not a font is refused with a message.
19. Pick "Rounded" while a font from Apple is still downloading: Rounded stays chosen when the download ends.

## Audit of 2026-10-01 (about 10 minutes)

Use a scratch notes folder (Settings → Notes → Choose…, an empty folder), then switch back to your own at the end.

20. **DS-11, typing while another note opens.** Write a few lines in a note, press ⌘E and at once type `abc`: each letter is either in the new note or at the end of the archived one (gallery → Show → Archived Notes), never gone. The same with ⌘N, and with ⌘[ / ⌘] between two notes.
21. **DS-16, pin in a note's own window.** Open a note in its own window (⌥⌘O). In the gallery, pin it and give it a colour, then type a word in the window and close it: the gallery still shows the pin and the colour.
22. **DS-13, a note in another encoding.** In Terminal: `printf '# Caf\xe9\n' > "<scratch folder>/Latin.md"`. In the gallery the note shows; move it to the trash, then Put Back: it is back as `Latin.md`, byte for byte (`xxd` shows `e9`). Then move another note to the trash, make its file there unreadable (`chmod 000 "<scratch folder>/.trash/<name>.md"`; the gallery no longer lists it) and choose Restore All: it is back in the notes folder under its name (`chmod 644` it afterwards).
23. **SEC-6, Spotlight.** After a UI test run (or `scripts/run.sh` with `-recoveryFolderPath`), search Spotlight for the title of one of your real notes: it is still found, and no `LeafUITests-…` note is.
24. **LIC-3, commit check.** `git commit --allow-empty -m "test" -m "Co-Authored-By: Claude <noreply@anthropic.com>"` is refused with a message; without that line it would go through (then `git reset HEAD~` if you tried that). Since 2026-10-10 the refusal comes from the owner's Mac-wide hook, not one in this repository: `git hook list commit-msg` lists `no-claude-attribution-msg` ([ADR-0016](../adr/0016-commit-message-check.md)).
25. **DOC-1.** Read README → Getting text back and Removing Leaf: every path and setting named there exists.
26. **UI-4, font names.** Settings → Font: pick Serif, then Choose… → American Typewriter, close, then pick Default: Rounded, Serif and Mono still show their names. Do it again in a sheet as wide as your screen.
27. **UI-8, the font search.** Choose… and type a font's name at once, without clicking: it goes into the search. ⌥Space still hides the sheet while the chooser is open.
28. **Shortcut defaults.** All Shortcuts…: a shortcut that is not the default has a small round arrow inside its recorder, left of the ×, drawn like it; its tooltip names the default, and a click sets it and the arrow goes. Clear a shortcut with its ×: the arrow takes the ×'s place. Defaults show no arrow.
29. **Places menu.** Gallery → the place capsule: no checks; the chosen place's icon is coloured; a notebook's pencil is inside its row's grey highlight, which stays while the pointer is on the pencil; the pencil renames, a click elsewhere on the row opens the notebook.
30. **Narrow gallery.** Drag the sheet to its narrowest with the search open (⌘F in the gallery), then in the trash: the search and Restore All, Empty Trash stand under the toolbar, the gear stays at the right; widen again and they go back into the strip.

## The owner's requests of 2026-10-02

31. **New Notebook in the menu.** Gallery → the place capsule → New Notebook…: the row turns into an empty field with the cursor in it. Type a name and press Return: the row rises as a tile to its place in the list while the rows make room, and New Notebook… is back at the bottom, with no blink. The menu stays open and the gallery shows what it did. Esc, or Return on an empty field, gives the button back; a name a notebook already has makes nothing new. The pencil in a square still renames, and the red bin that then shows sits exactly where the pencil was.
32. **Filter icon.** Show only → Pinned: the icon's circle fills from its centre outwards like ink; Every Note: it drains back to the centre.
33. **Apple Notes import (PERF-2).** Settings → Import → Apple Notes still lists your notes as before (do not import if you only check this). Nothing to wait five minutes for.

## VoiceOver audit of 2026-10-15 (about 5 minutes)

34. **VoiceOver (⌘F5) in the sheet** ([report](VOICEOVER-2026-10-15.md)). In the gallery, a note with a colour label says its colour after its title ("Pinned, Green, …"); VO-Shift-M on it opens its menu, and a colour there sets the label. The layout button says "Layout, Grid". In Settings, Transparency says a percentage; interact with it (VO-Shift-↓) and the arrow keys move it. A shortcut's recorder is named by what the shortcut does. Open the leaf's menu in the menu bar and listen to its items: report whether VoiceOver says anything before each name (VO-14).

## Self-deleting notes (2026-10-15, about 3 minutes)

35. In a scratch notes folder: a note → More → Delete When Unused → After a Day. In TextEdit change its `deletes:` line to yesterday's date and save. Within 30 minutes (or at Leaf's next launch) it is in the trash and Put Back brings it back with `deletes:` a day ahead. The same with the note pinned, or open in its own window: it stays.

## Checklist reminders (2026-10-15, about 5 minutes)

36. Write `- [ ] Milk`, `- [ ] Test` and `- [ ] Bread` in a note, right-click `Test` → Remind Me → In an Hour: `(@…)` appears, drawn as an orange pill off the caret line. Change its time to two minutes ahead and open another note: a notification "Test" with the note's title shows then; a click opens the note with the whole `Test` line chosen, not `Milk`. Quit Leaf, let a reminder come due, click its notification in Notification Center: Leaf starts and opens the note at the item. Set a reminder ten minutes ahead, put the Mac to sleep across that time and wake it: the notification shows within seconds of waking. Tick an item: its reminder no longer shows. With notifications for Leaf off in System Settings and a reminder still to come, Leaf says once where to turn them on.
