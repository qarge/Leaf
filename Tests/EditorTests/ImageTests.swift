// SPDX-License-Identifier: PolyForm-Noncommercial-1.0.0
// Copyright (c) 2026 qarge

import AppKit
import CryptoKit
import LeafCore
import MarkdownEngine
import Testing

@testable import Editor

@Suite struct ImageTests {
    private let folder: TemporaryFolder
    private let editor: MarkdownEditor
    private let window: NSWindow

    /// An editor of notes whose folder holds one red picture, `pic.png`.
    init() throws {
        folder = try TemporaryFolder()
        (editor, window) = makeEditor()
        try redPNG().write(to: folder.url.appending(path: "pic.png"))
        editor.pictureFolder = folder.url
    }

    /// The picture the editor shows for `source`, once it is read.
    private func picture(_ source: String = "pic.png") async throws -> Decorations.Picture {
        _ = await eventually { editor.picture(for: source, width: 300) != nil }
        return try #require(editor.picture(for: source, width: 300), "the picture arrives")
    }

    /// Where the picture of the line at `index` is drawn, once it is read.
    private func pictureFrame(inLineAt index: Int) async throws -> NSRect {
        _ = editor.picture(for: "pic.png", width: 300)
        _ = await eventually {
            editor.textView.layoutSubtreeIfNeeded()
            return editor.pictureFrames(inLineAt: index) != nil
        }
        return try #require(editor.pictureFrames(inLineAt: index)?.picture)
    }

    // MARK: Which file a picture is

    /// A picture's source is read like any link (`LinkScheme.of`): `file:`, in any case, names a file; any other scheme
    /// names none, so `data:` and `https:host` are not looked for in the notes folder.
    @Test func aPictureSourceNamesAFileOnlyWithoutASchemeOrThroughFile() {
        let folder = URL(filePath: "/tmp/notes")
        #expect(MarkdownEditor.pictureURL(for: "FILE:///tmp/x.png", in: folder)?.path == "/tmp/x.png")
        #expect(MarkdownEditor.pictureURL(for: "data:image/png;base64,AAAA", in: folder) == nil)
        #expect(MarkdownEditor.pictureURL(for: "https:example.com/x.png", in: folder) == nil)
        #expect(MarkdownEditor.pictureURL(for: "pictures/x.png", in: folder)?.path == "/tmp/notes/pictures/x.png")
        #expect(MarkdownEditor.pictureURL(for: "/tmp/x.png", in: folder)?.path == "/tmp/x.png")
        #expect(MarkdownEditor.pictureURL(for: #"my\_cat\(1\).png"#, in: folder)?.path == "/tmp/notes/my_cat(1).png")
        #expect(MarkdownEditor.pictureURL(for: #"https\://example.com/x.png"#, in: folder) == nil, "no scheme hides")
    }

    /// An emoji beside it is text too (audit ED-12).
    @Test func onlyALineThatHoldsNothingButThePictureShowsIt() {
        editor.load("![cat](cat.png)\n  ![cat](cat.png)  \ntext ![cat](cat.png)\n- ![cat](cat.png)\n![cat](cat.png) 😀")
        #expect(editor.pictureSource(inLineAt: 0) == "cat.png")
        #expect(editor.pictureSource(inLineAt: 1) == "cat.png", "spaces around it are fine")
        #expect(editor.pictureSource(inLineAt: 2) == nil, "text beside it keeps the markup as text")
        #expect(editor.pictureSource(inLineAt: 3) == nil, "a list item is not a picture line")
        #expect(editor.pictureSource(inLineAt: 4) == nil, "an emoji is text")
    }

    /// A picture path may name a device (`/dev/zero`, whose read never ends) or a pipe. Only regular files of a sane
    /// size are read; the check only looks at the file, it never reads it (audit SEC-4).
    @Test func onlyRegularFilesOfASaneSizeAreReadAsPictures() throws {
        #expect(MarkdownEditor.isReadablePicture(folder.url.appending(path: "pic.png")))
        #expect(!MarkdownEditor.isReadablePicture(URL(filePath: "/dev/zero")))
        #expect(mkfifo(folder.url.appending(path: "pipe.png").path, 0o600) == 0)
        #expect(!MarkdownEditor.isReadablePicture(folder.url.appending(path: "pipe.png")))
        #expect(!MarkdownEditor.isReadablePicture(folder.url))
        #expect(!MarkdownEditor.isReadablePicture(folder.url.appending(path: "missing.png")))
        let big = folder.url.appending(path: "big.png")
        #expect(FileManager.default.createFile(atPath: big.path, contents: nil))
        let handle = try FileHandle(forWritingTo: big)
        try handle.truncate(atOffset: UInt64(MarkdownEditor.largestPicture) + 1)  // sparse: no disk used
        try handle.close()
        #expect(!MarkdownEditor.isReadablePicture(big))
    }

    // MARK: Reading

    @Test func aPictureNextToTheNotesIsLoadedAndDrawn() async throws {
        editor.load("![](pic.png)")
        #expect(editor.picture(for: "pic.png", width: 300) == nil, "the file is read off the main thread")
        let shown = try await picture()
        #expect(shown.size.width > 0 && shown.size.height > 0)
        #expect(shown.size.width <= 300)
        #expect(editor.picture(for: "missing.png", width: 300) == nil)
        #expect(editor.picture(for: "https://example.com/a.png", width: 300) == nil, "the web is not fetched")
    }

    /// A sealed copy of the picture in `attachments` (ADR-0020).
    private func sealPicture() throws -> (path: String, key: SymmetricKey, png: Data) {
        let png = try Data(contentsOf: folder.url.appending(path: "pic.png"))
        let key = SealedPicture.newKey()
        try SealedPicture.seal(png, named: "pic.png", with: key).write(
            to: folder.attachments.appending(path: "abc.leafpic"))
        return ("attachments/abc.leafpic", key, png)
    }

    @Test func aSealedPictureShowsWithTheKeyInItsLink() async throws {
        let sealed = try sealPicture()
        let link = SealedPicture.link(to: sealed.path, key: sealed.key)
        #expect(MarkdownEditor.pictureData(for: link, in: folder.url)?.bytes == sealed.png)
        #expect(MarkdownEditor.pictureData(for: link, in: folder.url)?.name == "pic.png")
        editor.load("![](\(link))")
        _ = try await picture(link)
    }

    @Test func aSealedPictureWithoutItsKeyIsMissing() throws {
        #expect(MarkdownEditor.pictureData(for: try sealPicture().path, in: folder.url) == nil)
    }

    /// A picture read for another notes folder is dropped when it arrives: the same name there is another file.
    @Test func aPictureOfTheSameNameInTheNextFolderIsTheOneShown() async throws {
        let next = try TemporaryFolder()
        try redPNG(width: 40, height: 80).write(to: next.url.appending(path: "pic.png"))
        editor.load("![](pic.png)")
        #expect(editor.picture(for: "pic.png", width: 300) == nil, "read for the first folder")
        editor.pictureFolder = next.url
        editor.load("![](pic.png)")
        let shown = try await picture()
        #expect(shown.size.height > shown.size.width, "the second folder's picture")
    }

    /// A picture read for the note before is dropped when it arrives: decoded pictures are large (audit CP-6).
    @Test func aPictureReadForTheNoteBeforeIsDropped() async throws {
        editor.load("![](pic.png)")
        #expect(editor.picture(for: "pic.png", width: 300) == nil, "read for the first note")
        let read = try #require(editor.picturesBeingLoaded["pic.png"]?.read)
        editor.load("no pictures")
        await read.value
        editor.load("![](pic.png)")
        #expect(editor.picture(for: "pic.png", width: 300) == nil, "not kept for a note that did not show it")
        _ = try await picture()
    }

    /// Decoded pictures (up to 16 MB each) are let go when a note without them is loaded, and kept when the same note
    /// comes back, so reloading an outside edit does not make them blink (audit CP-6).
    @Test func picturesOfANoteThatIsGoneAreReleased() async throws {
        editor.load("![](pic.png)")
        _ = try await picture()

        editor.load("![](pic.png)\nedited outside")
        #expect(editor.picture(for: "pic.png", width: 300) != nil, "still shown: the note still has it")
        editor.load("another note")
        #expect(editor.picture(for: "pic.png", width: 300) == nil, "released")
    }

    /// A picture that cannot be read is not read again on every layout pass (audit CP-7).
    @Test func aMissingPictureIsReadOnlyOnce() async throws {
        editor.load("![](missing.png)")
        _ = editor.picture(for: "missing.png", width: 300)
        #expect(await eventually { editor.failedPictures.contains("missing.png") })
        #expect(editor.picture(for: "missing.png", width: 300) == nil)
        #expect(editor.picturesBeingLoaded["missing.png"] == nil, "no second read")

        editor.load("![](missing.png)")  // opening the note again tries once more: the file may exist by now
        #expect(!editor.failedPictures.contains("missing.png"))
    }

    /// The note links to a picture before its file is written. A load that found it still empty is forgotten once it is
    /// saved, and the picture shows (audit CP-10).
    @Test func aPictureSavedAfterItsLinkShowsOnceItIsThere() async throws {
        let file = folder.attachments.appending(path: "Shot 2.png")
        try Data().write(to: file)  // claimed, not written yet
        editor.load("![](attachments/Shot%202.png)")
        let source = "attachments/Shot%202.png"
        _ = editor.picture(for: source, width: 300)
        #expect(await eventually { editor.failedPictures.contains(source) }, "an empty file is no picture")

        try redPNG().write(to: file)
        editor.pictureSaved(at: "attachments/Shot 2.png")
        #expect(!editor.failedPictures.contains(source))
        _ = try await picture(source)
    }

    /// A read under way when the picture is saved may have found the file empty: it is not the one to wait for.
    @Test func aPictureSavedWhileItIsBeingReadIsReadAgain() async throws {
        let file = folder.url.appending(path: "Shot.png")
        try Data().write(to: file)  // claimed, not written yet
        editor.load("![](Shot.png)")
        #expect(editor.picture(for: "Shot.png", width: 300) == nil, "being read")
        try redPNG().write(to: file)
        editor.pictureSaved(at: "Shot.png")
        #expect(editor.picturesBeingLoaded["Shot.png"] == nil, "the read under way is forgotten")
        _ = try await picture("Shot.png")
    }

    // MARK: Pasting

    /// A copied web link is text, not a file to download on the main thread (audit ED-7).
    @Test func aCopiedWebLinkIsPastedAsText() throws {
        let pasteboard = makePasteboard()
        defer { pasteboard.releaseGlobally() }
        let link = try #require(URL(string: "http://10.255.255.1/picture.png"))  // an address that never answers
        pasteboard.clearContents()
        pasteboard.writeObjects([link as NSURL])
        var found: (picture: PastedPicture, name: String, fileExtension: String)?
        let elapsed = ContinuousClock().measure { found = MarkdownEditor.picture(on: pasteboard) }
        #expect(found == nil)
        #expect(elapsed < .seconds(1), "nothing is downloaded: took \(elapsed)")
    }

    /// Copied spreadsheet cells carry a picture of themselves as well, but they are text (audit ED-7).
    @Test func copiedCellsArePastedAsText() throws {
        let pasteboard = makePasteboard()
        defer { pasteboard.releaseGlobally() }
        pasteboard.declareTypes([.string, .tiff], owner: nil)
        pasteboard.setString("a\tb", forType: .string)
        pasteboard.setData(try redPicture(width: 4, height: 4).tiffRepresentation, forType: .tiff)
        #expect(MarkdownEditor.picture(on: pasteboard) == nil)
    }

    /// Brackets and parentheses in a pasted file's name must not break the picture's markup (audit ED-14).
    @Test func aFileNameWithBracketsStillMakesOnePicture() throws {
        let file = folder.url.appending(path: "a]b (1).png")
        try redPNG().write(to: file)
        editor.load("")
        editor.onStorePicture = { _, name, fileExtension in "attachments/\(name).\(fileExtension)" }
        let pasteboard = makePasteboard()
        defer { pasteboard.releaseGlobally() }
        pasteboard.clearContents()
        pasteboard.writeObjects([file as NSURL])
        #expect(editor.insertPicture(from: pasteboard))
        let spans = MarkdownDocument(editor.text).spans(inLineAt: 0)
        let sources = spans.compactMap { if case .image(let source, _) = $0.kind { source } else { nil } }
        #expect(sources.count == 1, "\(editor.text)")
        #expect(sources.first?.removingPercentEncoding == "attachments/a]b (1).png", "\(editor.text)")
    }

    @Test func aPastedImageIsStoredAndItsMarkdownWritten() throws {
        editor.load(marked: "note ‸")
        var stored: (name: String, fileExtension: String, picture: PastedPicture)?
        editor.onStorePicture = { picture, name, fileExtension in
            stored = (name, fileExtension, picture)
            return "attachments/Shot 2.png"
        }
        let pasteboard = makePasteboard()
        defer { pasteboard.releaseGlobally() }
        pasteboard.clearContents()
        pasteboard.setData(try redPicture(width: 10, height: 10).tiffRepresentation, forType: .tiff)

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
    }

    @Test func copiedTextIsNoPicture() {
        let pasteboard = makePasteboard()
        defer { pasteboard.releaseGlobally() }
        pasteboard.clearContents()
        pasteboard.setString("plain", forType: .string)
        #expect(!editor.insertPicture(from: pasteboard), "text is pasted as text")
    }

    // MARK: Resizing

    /// A drag on a picture's lower right corner resizes it along its diagonal only, so it keeps its proportions,
    /// and writes the width into the note as one undoable edit (the owner's request, 2026-10-06).
    @Test func aPictureIsResizedByItsCornerInItsOwnProportions() async throws {
        editor.load(marked: "‸![](pic.png)")
        let picture = try await pictureFrame(inLineAt: 0)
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

    /// A note that loads while a picture is being resized (another Mac saved it) ends the drag: the line it was on
    /// belongs to the old text.
    @Test(arguments: ["new\n![](pic.png)", "short"]) func loadEndsAResize(text: String) async throws {
        editor.load(marked: "‸text\n![](pic.png)")
        let picture = try await pictureFrame(inLineAt: 1)
        let corner = NSPoint(x: picture.maxX - 2, y: picture.maxY - 2)
        #expect(editor.beginPictureResize(at: corner))
        editor.load(text)
        editor.resizePicture(to: NSPoint(x: corner.x + 50, y: corner.y + 50))
        editor.endPictureResize()
        #expect(editor.text == text)
    }

    /// A click reads where things are now: lines typed above a picture move it before the view draws again, and the
    /// corner where it was no longer starts a resize. TextKit reports the old place until the viewport is laid out;
    /// the hit tests rely on `characterIndexForInsertion(at:)`, which they call first, to lay it out.
    @Test func aResizeStartsOnlyWhereThePictureIsAfterAnEditAboveIt() async throws {
        editor.load(marked: "‸text\n![](pic.png)")
        let before = try await pictureFrame(inLineAt: 1)
        editor.textView.insertText("a\nb\nc\nd\ne\nf\n", replacementRange: editor.textView.selectedRange())
        #expect(!editor.beginPictureResize(at: NSPoint(x: before.maxX - 2, y: before.maxY - 2)), "it moved down")
        let after = try #require(editor.pictureFrames(inLineAt: 7)?.picture)
        #expect(after.minY > before.maxY - 1)
        #expect(editor.beginPictureResize(at: NSPoint(x: after.maxX - 2, y: after.maxY - 2)))
    }

    // MARK: The caret beside a picture

    /// Where the caret is drawn, in the text view.
    private func caretRect() throws -> NSRect {
        let screen = editor.textView.firstRect(forCharacterRange: editor.textView.selectedRange(), actualRange: nil)
        return editor.textView.convert(window.convertFromScreen(screen), from: nil)
    }

    /// Return at the end of a picture's markup: the new line, and the caret on it, come under the picture, not over
    /// it (the owner's report, 2026-10-06). TextKit puts the empty last line straight under the hidden markup.
    @Test func returnAfterAPictureLeavesTheCaretUnderIt() async throws {
        try redPNG(width: 400, height: 200).write(to: folder.url.appending(path: "pic.png"))
        editor.load(marked: "![](pic.png)‸")
        _ = try await pictureFrame(inLineAt: 0)
        editor.textView.insertNewline(nil)
        #expect(editor.marked == "![](pic.png)\n‸")
        editor.textView.layoutSubtreeIfNeeded()
        let picture = try #require(editor.pictureFrames(inLineAt: 0)).picture
        let caret = try caretRect()
        #expect(caret.minY >= picture.maxY, "caret \(caret), picture \(picture)")
        editor.textView.insertNewline(nil)
        editor.textView.layoutSubtreeIfNeeded()
        #expect(try caretRect().minY > picture.maxY + 10, "the next Return makes the next line below")
    }

    /// The markup of the caret's picture line can wrap: the picture goes under its last line.
    @Test func thePictureNeverCoversItsWrappedMarkup() async throws {
        try redPNG(width: 400, height: 200).write(to: folder.url.appending(path: "pic.png"))
        editor.load(
            marked: "‸![a long description that wraps over more than one line of the editor, for sure](pic.png)")
        let picture = try await pictureFrame(inLineAt: 0)
        let end = try #require(editor.containerRect(of: try editor.range(marked: "pic.png«)»")))
        let start = try #require(editor.containerRect(of: try editor.range(marked: "«!»[a long")))
        #expect(end.minY > start.minY, "the markup wraps")
        let origin = editor.textView.textContainerOrigin
        #expect(picture.minY >= end.maxY + origin.y, "picture \(picture), last markup line \(end)")
    }
}
