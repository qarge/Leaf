// SPDX-License-Identifier: PolyForm-Noncommercial-1.0.0
// Copyright (c) 2026 qarge

import AppKit
import MarkdownEngine
import Testing

@testable import Editor

// MARK: Marked text

/// A text with the caret written as `‸` or the selection as `«…»` (CV-13.9).
struct MarkedText {
    let text: String
    let selection: NSRange

    init(_ marked: String) {
        let caret = (marked as NSString).range(of: "‸").location
        let open = (marked as NSString).range(of: "«").location
        text = marked.filter { !"‸«»".contains($0) }
        if caret != NSNotFound {
            selection = NSRange(location: caret, length: 0)
        } else {
            precondition(open != NSNotFound, "neither a caret nor a selection in \(marked)")
            let close = (marked as NSString).range(of: "»").location - 1
            selection = NSRange(location: open, length: close - open)
        }
    }

    /// `text` with `selection` marked in it: a caret when it is empty.
    static func marking(_ selection: NSRange, in text: String) -> String {
        let text = text as NSString
        let selected = text.substring(with: selection)
        return text.replacingCharacters(in: selection, with: selection.length == 0 ? "‸" : "«\(selected)»")
    }
}

// MARK: The editor by its marked text

extension MarkdownEditor {
    /// The text with its caret or its selection marked.
    var marked: String { MarkedText.marking(textView.selectedRange(), in: text) }

    /// Loads a note with its caret or its selection where `marked` has it.
    func load(marked: String) {
        let marked = MarkedText(marked)
        load(marked.text, selection: marked.selection)
    }

    /// Where `piece`, a part of the text that is in it once, has its caret or its selection.
    func range(marked piece: String) throws -> NSRange {
        let piece = MarkedText(piece)
        let found = (text as NSString).range(of: piece.text, options: .literal)
        try #require(found.location != NSNotFound, "\(piece.text) is not in the text")
        let last = (text as NSString).range(of: piece.text, options: [.literal, .backwards])
        try #require(found == last, "\(piece.text) is in the text more than once")
        return NSRange(location: found.location + piece.selection.location, length: piece.selection.length)
    }

    /// Puts the caret or the selection where `piece` has it, without scrolling there.
    func select(marked piece: String) throws {
        textView.setSelectedRange(try range(marked: piece))
    }

    /// The spans of the line `piece` is in, and how far into that line its caret is.
    func spans(at piece: String) throws -> (spans: [Span], offset: Int) {
        let location = try range(marked: piece).location
        let index = document.lineIndex(containing: location)
        return (document.spans(inLineAt: index), location - document.line(at: index).range.location)
    }
}

// MARK: The editor on screen

/// An editor in a window of its own, never shown.
func makeEditor(size: NSSize = NSSize(width: 500, height: 400)) -> (MarkdownEditor, NSWindow) {
    let editor = MarkdownEditor()
    return (editor, makeWindow(size: size, showing: editor.scrollView))
}

/// A window with `view` as its content, never shown.
func makeWindow(size: NSSize, showing view: NSView) -> NSWindow {
    _ = NSApplication.shared
    let window = NSWindow(
        contentRect: NSRect(origin: .zero, size: size), styleMask: [.titled], backing: .buffered, defer: false)
    window.isReleasedWhenClosed = false
    window.contentView = view
    return window
}

/// Closes the undo group, as the end of each key press does: the run loop turns once.
func endUndoGroup() {
    RunLoop.current.run(until: Date())
}

/// Polls `condition` until it holds, letting other tasks run in between, for `timeout` counted in polls a
/// millisecond apart. Time the main actor spends on other suites does not count: on a busy runner they held it for
/// seconds, a deadline on the clock ran out while the awaited save still waited for its turn, and CI failed
/// (2026-09-21 to 2026-10-01).
func eventually(timeout: Duration = .seconds(5), _ condition: () -> Bool) async -> Bool {
    for _ in 0..<Int(timeout / .milliseconds(1)) {
        if condition() { return true }
        try? await Task.sleep(for: .milliseconds(1))  // cut short only when the test itself is cancelled
    }
    return condition()
}

// MARK: What is typed and what is shown

extension MarkdownEditor {
    /// Types `text` one character at a time, as the keys do.
    func type(_ text: String) {
        for character in text {
            textView.insertText(String(character), replacementRange: textView.selectedRange())
        }
    }

    /// The line at `index` as it is shown, styled; nil while the note shows its plain Markdown.
    func shownLine(_ index: Int) throws -> NSAttributedString? {
        let storage = try #require(textView.textContentStorage)
        return textContentStorage(storage, textParagraphWith: document.line(at: index).rangeWithBreak)?
            .attributedString
    }

    /// An attribute of the text as it is shown, at the caret of `piece`.
    func shown<Value>(_ key: NSAttributedString.Key, at piece: String) throws -> Value? {
        let location = try range(marked: piece).location
        let index = document.lineIndex(containing: location)
        let line = try #require(try shownLine(index), "the line is styled")
        return line.attribute(key, at: location - document.line(at: index).range.location, effectiveRange: nil)
            as? Value
    }
}

// MARK: Fixtures

/// A fresh temporary folder, removed on deinit.
final class TemporaryFolder {
    let url: URL
    var attachments: URL { url.appending(path: "attachments") }

    init() throws {
        url = FileManager.default.temporaryDirectory.appending(path: "LeafTests-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: attachments, withIntermediateDirectories: true)
    }

    deinit {
        try? FileManager.default.removeItem(at: url)  // at worst it stays in the temporary folder
    }
}

/// Gives a file or a folder a test made unreadable its permissions back.
func restorePermissions(of path: String) {
    try? FileManager.default.setAttributes([.posixPermissions: 0o755], ofItemAtPath: path)  // else it stays in /tmp
}

/// A red picture of `width` by `height` pixels.
func redPicture(width: Int, height: Int) throws -> NSBitmapImageRep {
    let context = try #require(
        CGContext(
            data: nil, width: width, height: height, bitsPerComponent: 8, bytesPerRow: 0,
            space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue))
    context.setFillColor(red: 1, green: 0, blue: 0, alpha: 1)
    context.fill(CGRect(x: 0, y: 0, width: width, height: height))
    return NSBitmapImageRep(cgImage: try #require(context.makeImage()))
}

/// The PNG file of a red picture.
func redPNG(width: Int = 80, height: Int = 40) throws -> Data {
    try #require(try redPicture(width: width, height: height).representation(using: .png, properties: [:]))
}

/// A pasteboard of the test's own, which it releases: tests run side by side, and none touches the clipboard.
func makePasteboard() -> NSPasteboard {
    NSPasteboard(name: NSPasteboard.Name("LeafTests-\(UUID().uuidString)"))
}

// MARK: A calendar that is the same on every Mac

extension Calendar {
    /// The Gregorian calendar in Moscow, three hours ahead of UTC all year, so no test depends on the Mac's settings.
    static func moscow() throws -> Calendar {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = try #require(TimeZone(identifier: "Europe/Moscow"))
        return calendar
    }
}

/// Deterministic pseudo-random numbers (SplitMix64), so a failing random edit sequence can be replayed.
struct SeededGenerator: RandomNumberGenerator {
    var state: UInt64

    mutating func next() -> UInt64 {
        state &+= 0x9E37_79B9_7F4A_7C15
        var z = state
        z = (z ^ (z >> 30)) &* 0xBF58_476D_1CE4_E5B9
        z = (z ^ (z >> 27)) &* 0x94D0_49BB_1331_11EB
        return z ^ (z >> 31)
    }
}
