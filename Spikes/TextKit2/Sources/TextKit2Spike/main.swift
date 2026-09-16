// SPDX-License-Identifier: PolyForm-Noncommercial-1.0.0
// Copyright (c) 2026 <OWNER>

// swift run -c release TextKit2Spike bench [storage|display] [lines]   automated checks, prints a Markdown table
// swift run -c release TextKit2Spike [storage|display]         window for manual checks (IME, VoiceOver, scrolling)

import AppKit

let arguments = Array(CommandLine.arguments.dropFirst())
let app = NSApplication.shared
app.setActivationPolicy(.regular)

func printTable(_ strategy: Strategy, _ results: [Measurement]) {
    print("\n### Strategy: \(strategy.rawValue)\n")
    print("| Check | Result | Budget | |")
    print("|---|---|---|---|")
    for result in results {
        let mark = result.pass.map { $0 ? "✅" : "❌" } ?? "ℹ️"
        print("| \(result.check) | \(result.value) | \(result.budget) | \(mark) |")
    }
}

setvbuf(stdout, nil, _IOLBF, 0)

if arguments.first == "bench" {
    let strategies = arguments.dropFirst().compactMap(Strategy.init(rawValue:))
    let lines = arguments.compactMap(Int.init).first ?? 10_000
    DispatchQueue.main.async {
        MainActor.assumeIsolated {
            print("macOS \(ProcessInfo.processInfo.operatingSystemVersionString)")
            var failed = false
            for strategy in strategies.isEmpty ? Strategy.allCases : strategies {
                let bench = Bench(strategy: strategy)
                let results = bench.run(lines: lines)
                printTable(strategy, results)
                failed = failed || results.contains { $0.pass == false }
                bench.window.close()
            }
            exit(failed ? 1 : 0)
        }
    }
} else {
    let strategy = arguments.first.flatMap(Strategy.init(rawValue:)) ?? .display
    let editor = SpikeEditor(strategy: strategy)
    let window = NSWindow(
        contentRect: NSRect(x: 100, y: 100, width: 820, height: 900),
        styleMask: [.titled, .closable, .resizable, .miniaturizable], backing: .buffered, defer: false)
    window.contentView = editor.scrollView
    editor.load(SampleDocument.make())
    window.title = "TextKit 2 spike — \(strategy.rawValue)"
    window.makeKeyAndOrderFront(nil)
    window.makeFirstResponder(editor.textView)
    editor.textView.setSelectedRange(NSRange(location: 0, length: 0))

    // Title shows how long the last key event took to process, including layout.
    var worst = 0.0
    NSEvent.addLocalMonitorForEvents(matching: .keyDown) { event in
        let start = ContinuousClock.now
        DispatchQueue.main.async {
            MainActor.assumeIsolated {
                editor.flushLayoutAndDisplay()
                let elapsed = ContinuousClock.now - start
                let milliseconds =
                    Double(elapsed.components.attoseconds) / 1e15 + Double(elapsed.components.seconds) * 1_000
                worst = max(worst, milliseconds)
                window.title = String(
                    format: "%@ — last key %.1f ms, worst %.1f ms", strategy.rawValue, milliseconds, worst)
            }
        }
        return event
    }

    let menu = NSMenu()
    let appItem = NSMenuItem()
    appItem.submenu = NSMenu()
    appItem.submenu?.addItem(withTitle: "Quit", action: #selector(NSApplication.terminate(_:)), keyEquivalent: "q")
    let editItem = NSMenuItem()
    editItem.submenu = NSMenu(title: "Edit")
    for (title, action, key) in [
        ("Undo", "undo:", "z"), ("Redo", "redo:", "Z"), ("Cut", "cut:", "x"), ("Copy", "copy:", "c"),
        ("Paste", "paste:", "v"), ("Select All", "selectAll:", "a"),
    ] {
        editItem.submenu?.addItem(withTitle: title, action: Selector(action), keyEquivalent: key)
    }
    menu.items = [appItem, editItem]
    app.mainMenu = menu
    app.activate()
}

app.run()
