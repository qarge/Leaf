// SPDX-License-Identifier: PolyForm-Noncommercial-1.0.0
// Copyright (c) 2026 qarge

import AppKit
import CryptoKit
import LeafCore
import MarkdownEngine
import Testing

@testable import Editor

@MainActor
@Suite struct ImageTests {
    /// A tiny red PNG, written to a temporary folder.
    private static func pngFolder(named name: String = "pic.png", width: CGFloat = 40, height: CGFloat = 20) throws
        -> URL
    {
        let folder = URL.temporaryDirectory.appending(path: "LeafImageTests-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        let image = NSImage(size: NSSize(width: width, height: height))
        image.lockFocus()
        NSColor.red.setFill()
        NSRect(x: 0, y: 0, width: width, height: height).fill()
        image.unlockFocus()
        let data = try #require(
            NSBitmapImageRep(data: image.tiffRepresentation!)?.representation(using: .png, properties: [:]))
        try data.write(to: folder.appending(path: name))
        return folder
    }

    /// A picture's source is read like any link (`LinkScheme.of`): `file:`, in any case, names a file; any other scheme
    /// names none, so `data:` and `https:host` are not looked for in the notes folder.
    @Test func aPictureSourceNamesAFileOnlyWithoutASchemeOrThroughFile() {
        let folder = URL(filePath: "/tmp/notes")
        #expect(MarkdownEditor.pictureURL(for: "FILE:///tmp/x.png", in: folder)?.path == "/tmp/x.png")
        #expect(MarkdownEditor.pictureURL(for: "data:image/png;base64,AAAA", in: folder) == nil)
        #expect(MarkdownEditor.pictureURL(for: "https:example.com/x.png", in: folder) == nil)
        #expect(MarkdownEditor.pictureURL(for: "pictures/x.png", in: folder)?.path == "/tmp/notes/pictures/x.png")
        #expect(MarkdownEditor.pictureURL(for: "/tmp/x.png", in: folder)?.path == "/tmp/x.png")
    }

    @Test func onlyALineThatHoldsNothingButThePictureShowsIt() throws {
        let (editor, window) = EmojiTests.makeEditor()
        defer { window.close() }
        editor.load("![cat](cat.png)\n  ![cat](cat.png)  \ntext ![cat](cat.png)\n- ![cat](cat.png)")
        #expect(editor.pictureSource(inLineAt: 0) == "cat.png")
        #expect(editor.pictureSource(inLineAt: 1) == "cat.png", "spaces around it are fine")
        #expect(editor.pictureSource(inLineAt: 2) == nil, "text beside it keeps the markup as text")
        #expect(editor.pictureSource(inLineAt: 3) == nil, "a list item is not a picture line")
        editor.load("![cat](cat.png) 😀")
        #expect(editor.pictureSource(inLineAt: 0) == nil, "an emoji beside it is text too (audit ED-12)")
    }

    @Test func aPictureNextToTheNotesIsLoadedAndDrawn() async throws {
        let folder = try Self.pngFolder()
        defer { try? FileManager.default.removeItem(at: folder) }
        let (editor, window) = EmojiTests.makeEditor()
        defer { window.close() }
        editor.pictureFolder = folder
        editor.load("![](pic.png)")
        #expect(editor.picture(for: "pic.png", width: 300) == nil, "the file is read off the main thread")
        var picture: Decorations.Picture?
        for _ in 0..<100 where picture == nil {
            try await Task.sleep(for: .milliseconds(20))
            picture = editor.picture(for: "pic.png", width: 300)
        }
        let shown = try #require(picture, "the picture arrives and is kept")
        #expect(shown.size.width > 0 && shown.size.height > 0)
        #expect(shown.size.width <= 300)
        #expect(editor.picture(for: "missing.png", width: 300) == nil)
        #expect(editor.picture(for: "https://example.com/a.png", width: 300) == nil, "the web is not fetched")
    }

    /// A sealed picture in `attachments`, and the link that carries its key (whole-note encryption design, 2026-12-06).
    private static func sealedFolder() throws -> (folder: URL, link: String, bare: String, png: Data) {
        let plain = try pngFolder()
        let png = try Data(contentsOf: plain.appending(path: "pic.png"))
        let key = SealedPicture.newKey()
        try FileManager.default.createDirectory(
            at: plain.appending(path: "attachments"), withIntermediateDirectories: true)
        try SealedPicture.seal(png, named: "pic.png", with: key).write(
            to: plain.appending(path: "attachments/abc.leafpic"))
        let bare = "attachments/abc.leafpic"
        return (plain, SealedPicture.link(to: bare, key: key), bare, png)
    }

    @Test func aSealedPictureShowsWithTheKeyInItsLink() async throws {
        let (folder, link, _, png) = try Self.sealedFolder()
        defer { try? FileManager.default.removeItem(at: folder) }
        #expect(MarkdownEditor.pictureData(for: link, in: folder)?.bytes == png)
        #expect(MarkdownEditor.pictureData(for: link, in: folder)?.name == "pic.png")
        let (editor, window) = EmojiTests.makeEditor()
        defer { window.close() }
        editor.pictureFolder = folder
        editor.load("![](\(link))")
        var picture: Decorations.Picture?
        for _ in 0..<100 where picture == nil {
            try await Task.sleep(for: .milliseconds(20))
            picture = editor.picture(for: link, width: 300)
        }
        #expect(picture != nil)
    }

    @Test func aSealedPictureWithoutItsKeyIsMissing() throws {
        let (folder, _, bare, _) = try Self.sealedFolder()
        defer { try? FileManager.default.removeItem(at: folder) }
        #expect(MarkdownEditor.pictureData(for: bare, in: folder) == nil)
    }

    /// A picture read for another notes folder is dropped when it arrives: the same name there is another file.
    @Test func aPictureReadForTheFolderBeforeIsNotShown() async throws {
        let wide = try Self.pngFolder(width: 40, height: 20)
        let tall = try Self.pngFolder(width: 20, height: 40)
        defer { for folder in [wide, tall] { try? FileManager.default.removeItem(at: folder) } }
        let (editor, window) = EmojiTests.makeEditor()
        defer { window.close() }
        editor.pictureFolder = wide
        editor.load("![](pic.png)")
        #expect(editor.picture(for: "pic.png", width: 300) == nil, "read for the first folder")
        editor.pictureFolder = tall
        editor.load("![](pic.png)")
        let shown = try await Self.picture(of: editor)
        #expect(shown.size.height > shown.size.width, "the second folder's picture")
    }

    /// A picture read for the note before is dropped when it arrives: decoded pictures are large (audit CP-6).
    @Test func aPictureReadForTheNoteBeforeIsNotKept() async throws {
        let folder = try Self.pngFolder()
        defer { try? FileManager.default.removeItem(at: folder) }
        let (editor, window) = EmojiTests.makeEditor()
        defer { window.close() }
        editor.pictureFolder = folder
        editor.load("![](pic.png)")
        #expect(editor.picture(for: "pic.png", width: 300) == nil, "read for the first note")
        editor.load("no pictures")
        try await Task.sleep(for: .milliseconds(500))
        editor.load("![](pic.png)")
        #expect(editor.picture(for: "pic.png", width: 300) == nil, "not kept for a note that did not show it")
        _ = try await Self.picture(of: editor)
    }

    private static func picture(of editor: MarkdownEditor, source: String = "pic.png") async throws
        -> Decorations.Picture
    {
        for _ in 0..<100 {
            if let picture = editor.picture(for: source, width: 300) { return picture }
            try await Task.sleep(for: .milliseconds(20))
        }
        return try #require(editor.picture(for: source, width: 300), "the picture arrives")
    }

    /// Audit ED-7: a copied web link is text, not a file to download on the main thread; copied spreadsheet
    /// cells carry a picture of themselves as well, but they are text too.
    @Test func webLinksAndCopiedCellsArePastedAsText() {
        let link = NSPasteboard(name: .init("LeafImagePasteWebLink"))
        link.clearContents()
        link.writeObjects([URL(string: "http://10.255.255.1/picture.png")! as NSURL])  // an address that never answers
        let clock = ContinuousClock()
        var found: (picture: PastedPicture, name: String, fileExtension: String)?
        let elapsed = clock.measure { found = MarkdownEditor.picture(on: link) }
        #expect(found == nil)
        #expect(elapsed < .seconds(1), "nothing is downloaded: took \(elapsed)")

        let cells = NSPasteboard(name: .init("LeafImagePasteCells"))
        cells.clearContents()
        let image = NSImage(size: NSSize(width: 4, height: 4))
        image.lockFocus()
        NSColor.green.setFill()
        NSRect(x: 0, y: 0, width: 4, height: 4).fill()
        image.unlockFocus()
        cells.declareTypes([.string, .tiff], owner: nil)
        cells.setString("a\tb", forType: .string)
        cells.setData(image.tiffRepresentation, forType: .tiff)
        #expect(MarkdownEditor.picture(on: cells) == nil)
    }

    /// Audit CP-6: decoded pictures (up to 16 MB each) are let go when a note without them is loaded, and kept
    /// when the same note comes back, so reloading an outside edit does not make them blink.
    @Test func picturesOfANoteThatIsGoneAreReleased() async throws {
        let folder = try Self.pngFolder()
        defer { try? FileManager.default.removeItem(at: folder) }
        let (editor, window) = EmojiTests.makeEditor()
        defer { window.close() }
        editor.pictureFolder = folder
        editor.load("![](pic.png)")
        _ = editor.picture(for: "pic.png", width: 300)
        var loaded = false
        for _ in 0..<100 where !loaded {
            try await Task.sleep(for: .milliseconds(20))
            loaded = editor.picture(for: "pic.png", width: 300) != nil
        }
        #expect(loaded)

        editor.load("![](pic.png)\nedited outside")
        #expect(editor.picture(for: "pic.png", width: 300) != nil, "still shown: the note still has it")
        editor.load("another note")
        #expect(editor.picture(for: "pic.png", width: 300) == nil, "released")
    }

    /// A drag on a picture's lower right corner resizes it along its diagonal only, so it keeps its proportions,
    /// and writes the width into the note as one undoable edit (the owner's request, 2026-10-06).
    @Test func aPictureIsResizedByItsCornerInItsOwnProportions() async throws {
        let folder = try Self.pngFolder()
        defer { try? FileManager.default.removeItem(at: folder) }
        let (editor, window) = EmojiTests.makeEditor()
        defer { window.close() }
        editor.pictureFolder = folder
        editor.load("![](pic.png)", selection: NSRange(location: 0, length: 0))
        _ = editor.picture(for: "pic.png", width: 300)
        for _ in 0..<100 where editor.pictureFrames(inLineAt: 0) == nil {
            try await Task.sleep(for: .milliseconds(20))
            editor.textView.layoutSubtreeIfNeeded()
        }
        let picture = try #require(editor.pictureFrames(inLineAt: 0)?.picture)
        let corner = NSPoint(x: picture.maxX - 2, y: picture.maxY - 2)
        #expect(editor.isOnPictureCorner(corner))
        #expect(!editor.isOnPictureCorner(NSPoint(x: picture.minX + 2, y: picture.minY + 2)), "only the corner")
        #expect(editor.beginPictureResize(at: corner))
        // Twice the picture's own diagonal further along it: three times as wide. A move across it changes nothing.
        let (width, height) = (picture.width, picture.height)
        editor.resizePicture(to: NSPoint(x: corner.x + 2 * width - height, y: corner.y + 2 * height + width))
        editor.endPictureResize()
        #expect(editor.text == "![|\(Int((3 * width).rounded()))](pic.png)")
        editor.textView.undoManager?.undo()
        #expect(editor.text == "![](pic.png)")
    }

    /// A click reads where things are now: lines typed above a picture move it before the view draws again, and the
    /// corner where it was no longer starts a resize. TextKit reports the old place until the viewport is laid out;
    /// the hit tests rely on `characterIndexForInsertion(at:)`, which they call first, to lay it out.
    @Test func aResizeStartsOnlyWhereThePictureIsAfterAnEditAboveIt() async throws {
        let folder = try Self.pngFolder()
        defer { try? FileManager.default.removeItem(at: folder) }
        let (editor, window) = EmojiTests.makeEditor()
        defer { window.close() }
        editor.pictureFolder = folder
        editor.load("text\n![](pic.png)", selection: NSRange(location: 0, length: 0))
        _ = editor.picture(for: "pic.png", width: 300)
        for _ in 0..<100 where editor.pictureFrames(inLineAt: 1) == nil {
            try await Task.sleep(for: .milliseconds(20))
            editor.textView.layoutSubtreeIfNeeded()
        }
        let before = try #require(editor.pictureFrames(inLineAt: 1)?.picture)
        editor.textView.insertText("a\nb\nc\nd\ne\nf\n", replacementRange: NSRange(location: 0, length: 0))
        #expect(!editor.beginPictureResize(at: NSPoint(x: before.maxX - 2, y: before.maxY - 2)), "it moved down")
        let after = try #require(editor.pictureFrames(inLineAt: 7)?.picture)
        #expect(after.minY > before.maxY - 1)
        #expect(editor.beginPictureResize(at: NSPoint(x: after.maxX - 2, y: after.maxY - 2)))
    }

    /// Audit CP-7: a picture that cannot be read is not read again on every layout pass.
    @Test func aMissingPictureIsNotReadAgainAndAgain() async throws {
        let folder = try Self.pngFolder()
        defer { try? FileManager.default.removeItem(at: folder) }
        let (editor, window) = EmojiTests.makeEditor()
        defer { window.close() }
        editor.pictureFolder = folder
        editor.load("![](missing.png)")
        _ = editor.picture(for: "missing.png", width: 300)
        for _ in 0..<100 where !editor.failedPictures.contains("missing.png") {
            try await Task.sleep(for: .milliseconds(20))
        }
        #expect(editor.failedPictures.contains("missing.png"))
        #expect(editor.picture(for: "missing.png", width: 300) == nil)
        #expect(editor.picturesBeingLoaded["missing.png"] == nil, "no second read")

        editor.load("![](missing.png)")  // opening the note again tries once more: the file may exist by now
        #expect(!editor.failedPictures.contains("missing.png"))
    }

    /// Audit SEC-4: a picture path may name a device (`/dev/zero`, whose read never ends) or a pipe. Only
    /// regular files of a sane size are read; the check only looks at the file, it never reads it.
    @Test func onlyRegularFilesOfASaneSizeAreReadAsPictures() throws {
        let folder = try Self.pngFolder()
        defer { try? FileManager.default.removeItem(at: folder) }
        #expect(MarkdownEditor.isReadablePicture(folder.appending(path: "pic.png")))
        #expect(!MarkdownEditor.isReadablePicture(URL(filePath: "/dev/zero")))
        #expect(mkfifo(folder.appending(path: "pipe.png").path, 0o600) == 0)
        #expect(!MarkdownEditor.isReadablePicture(folder.appending(path: "pipe.png")))
        #expect(!MarkdownEditor.isReadablePicture(folder))
        #expect(!MarkdownEditor.isReadablePicture(folder.appending(path: "missing.png")))
        let big = folder.appending(path: "big.png")
        FileManager.default.createFile(atPath: big.path, contents: nil)
        let handle = try FileHandle(forWritingTo: big)
        try handle.truncate(atOffset: UInt64(MarkdownEditor.largestPicture) + 1)  // sparse: no disk used
        try handle.close()
        #expect(!MarkdownEditor.isReadablePicture(big))
    }

    /// Audit ED-14: brackets and parentheses in a pasted file's name must not break the picture's markup.
    @Test func aFileNameWithBracketsStillMakesOnePicture() throws {
        let folder = try Self.pngFolder(named: "a]b (1).png")
        defer { try? FileManager.default.removeItem(at: folder) }
        let (editor, window) = EmojiTests.makeEditor()
        defer { window.close() }
        editor.load("")
        editor.storeImage = { _, name, fileExtension in "attachments/\(name).\(fileExtension)" }
        let pasteboard = NSPasteboard(name: .init("LeafImagePasteBrackets"))
        pasteboard.clearContents()
        pasteboard.writeObjects([folder.appending(path: "a]b (1).png") as NSURL])
        #expect(editor.insertPicture(from: pasteboard))
        let spans = MarkdownDocument(editor.text).spans(inLineAt: 0)
        let sources = spans.compactMap { if case .image(let source, _) = $0.kind { source } else { nil } }
        #expect(sources.count == 1, "\(editor.text)")
        #expect(sources.first?.removingPercentEncoding == "attachments/a]b (1).png", "\(editor.text)")
    }

    @Test func pastingAnImageStoresItAndWritesTheMarkdown() throws {
        let (editor, window) = EmojiTests.makeEditor()
        defer { window.close() }
        editor.load("note ")
        editor.select(NSRange(location: 5, length: 0))
        var stored: (name: String, fileExtension: String, picture: PastedPicture)?
        editor.storeImage = { picture, name, fileExtension in
            stored = (name, fileExtension, picture)
            return "attachments/Shot 2.png"
        }
        let pasteboard = NSPasteboard(name: .init("LeafImagePasteTests"))
        pasteboard.clearContents()
        let image = NSImage(size: NSSize(width: 10, height: 10))
        image.lockFocus()
        NSColor.blue.setFill()
        NSRect(x: 0, y: 0, width: 10, height: 10).fill()
        image.unlockFocus()
        pasteboard.setData(image.tiffRepresentation, forType: .tiff)

        #expect(editor.insertPicture(from: pasteboard))
        #expect(editor.text == "note ![](attachments/Shot%202.png)")
        #expect(stored?.fileExtension == "png", "a copied picture is stored as PNG")
        guard case .tiff = stored?.picture else {
            Issue.record("the TIFF is handed over unconverted, to be turned into PNG off the main thread")
            return
        }
        let png = try #require(try stored?.picture.data())
        #expect(NSBitmapImageRep(data: png) != nil)
        #expect(png.starts(with: [0x89, 0x50, 0x4E, 0x47]), "PNG bytes")

        let empty = NSPasteboard(name: .init("LeafImagePasteTestsEmpty"))
        empty.clearContents()
        empty.setString("plain", forType: .string)
        #expect(!editor.insertPicture(from: empty), "text is pasted as text")
    }

    /// Audit CP-10: the note links to a picture before its file is written. A load that found it still empty is
    /// forgotten once it is saved, and the picture shows.
    @Test func aPictureSavedAfterItsLinkShowsOnceItIsThere() async throws {
        let folder = URL.temporaryDirectory.appending(path: "LeafImageTests-\(UUID().uuidString)")
        try FileManager.default.createDirectory(
            at: folder.appending(path: "attachments"), withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: folder) }
        let file = folder.appending(path: "attachments/Shot 2.png")
        try Data().write(to: file)  // claimed, not written yet
        let (editor, window) = EmojiTests.makeEditor()
        defer { window.close() }
        editor.pictureFolder = folder
        editor.load("![](attachments/Shot%202.png)")
        let source = "attachments/Shot%202.png"
        _ = editor.picture(for: source, width: 300)
        for _ in 0..<100 where !editor.failedPictures.contains(source) { try await Task.sleep(for: .milliseconds(20)) }
        #expect(editor.failedPictures.contains(source), "an empty file is no picture")

        let picture = try Data(contentsOf: Self.pngFolder().appending(path: "pic.png"))
        try picture.write(to: file)
        editor.pictureSaved(at: "attachments/Shot 2.png")
        #expect(!editor.failedPictures.contains(source))
        _ = editor.picture(for: source, width: 300)
        var shown: Decorations.Picture?
        for _ in 0..<100 where shown == nil {
            try await Task.sleep(for: .milliseconds(20))
            shown = editor.picture(for: source, width: 300)
        }
        #expect(shown != nil, "the picture shows once it is saved")
    }

    /// A read under way when the picture is saved may have found the file empty: it is not the one to wait for.
    @Test func aPictureSavedWhileItIsBeingReadIsReadAgain() async throws {
        let folder = URL.temporaryDirectory.appending(path: "LeafImageTests-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: folder) }
        let file = folder.appending(path: "Shot.png")
        try Data().write(to: file)  // claimed, not written yet
        let (editor, window) = EmojiTests.makeEditor()
        defer { window.close() }
        editor.pictureFolder = folder
        editor.load("![](Shot.png)")
        #expect(editor.picture(for: "Shot.png", width: 300) == nil, "being read")
        try Data(contentsOf: Self.pngFolder().appending(path: "pic.png")).write(to: file)
        editor.pictureSaved(at: "Shot.png")
        #expect(editor.picturesBeingLoaded["Shot.png"] == nil, "the read under way is forgotten")
        _ = try await Self.picture(of: editor, source: "Shot.png")
    }

    /// A picture 200 × 100 next to the notes, loaded into `editor` showing `text`.
    private func showPicture(_ text: String, in editor: MarkdownEditor) async throws -> URL {
        let folder = URL.temporaryDirectory.appending(path: "LeafImageTests-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        let image = NSImage(size: NSSize(width: 200, height: 100))
        image.lockFocus()
        NSColor.red.setFill()
        NSRect(x: 0, y: 0, width: 200, height: 100).fill()
        image.unlockFocus()
        let data = try #require(
            NSBitmapImageRep(data: image.tiffRepresentation!)?.representation(using: .png, properties: [:]))
        try data.write(to: folder.appending(path: "pic.png"))
        editor.pictureFolder = folder
        editor.load(text)
        for _ in 0..<100 where editor.picture(for: "pic.png", width: 300) == nil {
            try await Task.sleep(for: .milliseconds(20))
        }
        return folder
    }

    /// Where the caret is drawn, in the text view.
    private func caretRect(_ editor: MarkdownEditor) -> NSRect {
        let screen = editor.textView.firstRect(forCharacterRange: editor.textView.selectedRange(), actualRange: nil)
        return editor.textView.convert(editor.textView.window!.convertFromScreen(screen), from: nil)
    }

    /// Return at the end of a picture's markup: the new line, and the caret on it, come under the picture, not over
    /// it (the owner's report, 2026-10-06: TextKit put the empty last line straight under the hidden markup).
    @Test func returnAfterAPictureLeavesTheCaretUnderIt() async throws {
        let (editor, window) = EmojiTests.makeEditor()
        defer { window.close() }
        let folder = try await showPicture("![](pic.png)", in: editor)
        defer { try? FileManager.default.removeItem(at: folder) }
        editor.select(NSRange(location: (editor.text as NSString).length, length: 0))
        editor.textView.insertNewline(nil)
        #expect(editor.text == "![](pic.png)\n")
        editor.textView.layoutSubtreeIfNeeded()
        let picture = try #require(editor.pictureFrames(inLineAt: 0)).picture
        #expect(caretRect(editor).minY >= picture.maxY, "caret \(caretRect(editor)), picture \(picture)")
        editor.textView.insertNewline(nil)
        editor.textView.layoutSubtreeIfNeeded()
        #expect(caretRect(editor).minY > picture.maxY + 10, "the next Return makes the next line below")
    }

    /// The markup of the caret's picture line can wrap: the picture goes under its last line.
    @Test func thePictureNeverCoversItsWrappedMarkup() async throws {
        let (editor, window) = EmojiTests.makeEditor()
        defer { window.close() }
        let markup = "![a long description that wraps over more than one line of the editor, for sure](pic.png)"
        let folder = try await showPicture(markup, in: editor)
        defer { try? FileManager.default.removeItem(at: folder) }
        editor.select(NSRange(location: 0, length: 0))  // the markup shows
        let end = try #require(editor.containerRect(of: NSRange(location: (markup as NSString).length - 1, length: 1)))
        let start = try #require(editor.containerRect(of: NSRange(location: 0, length: 1)))
        #expect(end.minY > start.minY, "the markup wraps")
        let picture = try #require(editor.pictureFrames(inLineAt: 0)).picture
        let origin = editor.textView.textContainerOrigin
        #expect(picture.minY >= end.maxY + origin.y, "picture \(picture), last markup line \(end)")
    }
}
