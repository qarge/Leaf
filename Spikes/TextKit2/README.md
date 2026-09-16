# TextKit 2 spike (throwaway)

Benchmark harness behind [Spike 0001](../../docs/spikes/0001-textkit2.md) and [ADR-0011](../../docs/adr/0011-live-preview-rendering.md). It is not part of the app. Delete it once the Editor module has its own benchmarks.

## Automated checks

```sh
cd Spikes/TextKit2
swift build -c release
.build/release/TextKit2Spike bench                  # both strategies, 10,000 lines
.build/release/TextKit2Spike bench display 50000    # one strategy, custom size
```

A window appears for the duration of the run, because layout needs a real viewport. The command prints Markdown result tables and exits with status 1 if any budget is missed.

## Manual checks

```sh
.build/release/TextKit2Spike display    # or: storage
```

The window title shows the processing time of the last key event and the worst so far. Check:

1. **Japanese or Chinese input.** Enable an input source (for example Japanese – Romaji), type `nihongo`, pick a candidate and press Return. The underlined composition must stay stable while you type, and the committed text must replace it exactly once.
2. **Russian layout.** Type and delete across Cyrillic text and `**bold**` markers.
3. **Emoji viewer.** Press ⌃⌘Space and insert 👨‍👩‍👧 and a flag. The caret must step over each as one character, and Delete must remove each whole.
4. **VoiceOver** (⌘F5). Read lines with hidden markers, move by word and by character. Note whether hearing "star star" is acceptable. The text VoiceOver reads is the raw Markdown.
5. **Scrolling.** Use trackpad momentum from top to bottom and back, and drag the scroller. Content must not jump under the pointer.
6. **Click a checkbox line and a heading line.** The syntax appears on that line only, and the text shift must not feel disorienting.
