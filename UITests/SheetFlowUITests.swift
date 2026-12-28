// SPDX-License-Identifier: PolyForm-Noncommercial-1.0.0
// Copyright (c) 2026 qarge

import AppKit
import XCTest

/// Leaf's flows as a person goes through them, from typing in the sheet to the gallery, the settings and encryption,
/// each in a testing run with its own folders. The sheet is opened from the menu bar item: XCUITest cannot reliably
/// press a global Carbon hotkey, and the menu item calls the same action.
final class SheetFlowUITests: XCTestCase {
    /// "Both\nsecret words", sealed for the password pw1 and another Mac's enclave key.
    private static let sealedForBothWays = [
        "-----BEGIN LEAF ENCRYPTED NOTE-----",
        "AgIBAFAAAAPohwVIWnYuuE8xZ9zvBUD5pScv7t8IKf2jr9V4w26dKWraLhha+7YV",
        "/ThZvXkagn1uvUFhCGsJn4ymrAXEznmPZRG15QAPZLQ7MyQlsgIA0AcHBwcHBwcH",
        "BwcHBwcHBwegWA19UF1i/cwynGFC8TI+q+07NsIBQ2PjZOHjxP1VgWX7KnkZflPc",
        "wDwnFNP2Pw3ATl4SgfvrxFyp22i5gskoZHC4JeUX5IjTHJTeJIrgACx+euNRl17g",
        "p8bz+v31NgsZBJa6u0DDdR5zKpRT3QU0NCJ5aqXYTD27mppMFmpw3oQe/Yo3SJtf",
        "2EE1om48fYoZfKvN34wIkNE0v9aIaGGK0+0+sEBXI1Uox194yMpBDZ8lcDSxDN9p",
        "iiDoeWJsb2Lr5cvhxKdjS/R8ME/cHEiy8V6VMVw8w++C1PNrHu7uWYYEfJD4Yp6F",
        "gv1vFT4=",
        "-----END LEAF ENCRYPTED NOTE-----",
    ]

    /// "Old\nsecret words", sealed as version 1 for the password pw1.
    private static let sealedVersion1 = [
        "-----BEGIN LEAF ENCRYPTED NOTE-----",
        "AQAAA+jYh20MQRI82WcU/KjA7VuqKhYE6ZQ3saCnSJHKn7MmiL3vIh46cxbRVLG6",
        "xlZLgWWwpDXAvfbfE1H1TYk=",
        "-----END LEAF ENCRYPTED NOTE-----",
    ]

    /// This test's own folder, removed after it: Leaf's notes, recovery and backup folders lie in it.
    private let folder = FileManager.default.temporaryDirectory.appending(path: "LeafUITests-\(UUID().uuidString)")
    /// The owner's clipboard, put back after each test: the tests paste through it.
    private var savedClipboard: [[NSPasteboard.PasteboardType: Data]] = []

    /// The notes folder Leaf is launched with.
    private var notes: URL { folder.appending(path: "notes") }

    /// A run stopped before tearDown (a crash, a timeout, a cancelled run) leaves its folders: the next removes them.
    override class func setUp() {
        super.setUp()
        // Not listed, they wait for a later run.
        let files = (try? items(in: FileManager.default.temporaryDirectory)) ?? []
        for leftover in files where leftover.lastPathComponent.hasPrefix("LeafUITests-") { removeWhole(leftover) }
    }

    /// Removes a test's folder whole: `removeItem` stops at a folder a test made read-only and did not give its
    /// permissions back, failing first, and the rest stays in the runner's container. Links are never followed.
    private static func removeWhole(_ url: URL) {
        let manager = FileManager.default
        func makeWritable(_ url: URL) throws {
            guard try manager.attributesOfItem(atPath: url.path)[.type] as? FileAttributeType == .typeDirectory else {
                return
            }
            try manager.setAttributes([.posixPermissions: 0o755], ofItemAtPath: url.path)
            for child in try items(in: url) { try makeWritable(child) }
        }
        // What stays is left for a later run, which tries again.
        try? makeWritable(url)
        // Also tried again then.
        try? manager.removeItem(at: url)
    }

    /// Everything in a folder, hidden files too.
    private static func items(in folder: URL) throws -> [URL] {
        try FileManager.default.contentsOfDirectory(at: folder, includingPropertiesForKeys: nil)
    }

    override func setUpWithError() throws {
        continueAfterFailure = false
        savedClipboard = (NSPasteboard.general.pasteboardItems ?? []).map { item in
            Dictionary(
                uniqueKeysWithValues: item.types.compactMap { type in item.data(forType: type).map { (type, $0) } })
        }
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
    }

    override func tearDownWithError() throws {
        Self.removeWhole(folder)
        NSPasteboard.general.clearContents()
        NSPasteboard.general.writeObjects(
            savedClipboard.map { saved in
                let item = NSPasteboardItem()
                for (type, data) in saved { item.setData(data, forType: type) }
                return item
            })
    }

    // MARK: The sheet

    @MainActor
    func testTypedTextSurvivesHideAndRelaunch() {
        let typed = "# UI test "
        let pasted = "🍃\nПривет from XCUITest"
        let text = typed + pasted

        let app = launchLeaf()
        let editor = showSheet(in: app)
        editor.typeText(typed)
        // Typing non-ASCII makes XCUITest switch on the "Unicode Hex Input" keyboard layout and leave it in the
        // owner's input sources. Pasting reaches the same text without touching their system.
        NSPasteboard.general.clearContents()
        NSPasteboard.general.setString(pasted, forType: .string)
        editor.typeKey("v", modifierFlags: .command)
        editor.typeKey(.escape, modifierFlags: [])
        XCTAssertTrue(editor.waitForNonExistence(timeout: 5), "Esc should hide the sheet")

        // Hiding saves at once and renames the file after the title.
        let saved = notes.appending(path: "UI test 🍃.md")
        XCTAssertTrue(
            waitUntil { savedText(of: saved).contains("Привет from XCUITest") })
        app.terminate()

        let relaunched = launchLeaf(resetsSettings: false)  // the last note is remembered in them
        let reopened = showSheet(in: relaunched)
        XCTAssertEqual(reopened.value as? String, text)
        relaunched.terminate()
    }

    @MainActor
    func testNewNoteKeepsWrittenNotesAndDropsEmptiedOnes() {
        let app = launchLeaf()
        let editor = showSheet(in: app)
        editor.typeText("First note")
        startNewNote(in: app, editor)
        chooseFromStatusMenu("newNote", in: app)  // an untouched new note is reused, not piled up
        editor.typeText("Second")
        editor.typeKey(.escape, modifierFlags: [])
        XCTAssertTrue(waitUntil { noteNames() == ["First note.md", "Second.md"] }, "\(noteNames())")

        // Emptying a note and starting another one removes the empty file.
        let reopened = showSheet(in: app)
        reopened.typeKey("a", modifierFlags: .command)
        reopened.typeKey(.delete, modifierFlags: [])
        chooseFromStatusMenu("newNote", in: app)
        XCTAssertTrue(waitUntil { noteNames() == ["First note.md"] }, "\(noteNames())")
        app.terminate()
    }

    /// Keys pressed while the note before is still being saved go into the new note, in their order and with what is
    /// pasted among them: New Note never stops for them, and none lands in the note before.
    @MainActor
    func testWhatIsTypedRightAfterNewNoteGoesIntoIt() {
        let app = launchLeaf(arguments: ["-testingSaveDelay", "3"])
        let editor = showSheet(in: app)
        NSPasteboard.general.clearContents()
        NSPasteboard.general.setString("pasted", forType: .string)
        editor.typeText("First")
        editor.typeKey("n", modifierFlags: .command)
        editor.typeText("Second ")
        editor.typeKey("v", modifierFlags: .command)
        editor.typeText(" last")

        XCTAssertTrue(
            waitUntil(timeout: 20) { (editor.value as? String) == "Second pasted last" },
            "shows: \(editor.value ?? "nothing")")
        editor.typeKey(.escape, modifierFlags: [])  // the file takes its title's name as the sheet hides
        XCTAssertTrue(
            waitUntil(timeout: 20) { noteNames() == ["First.md", "Second pasted last.md"] }, "notes: \(noteNames())")
        XCTAssertTrue(savedText(of: notes.appending(path: "First.md")).hasSuffix("First"), "and nothing more")
        app.terminate()
    }

    /// The sheet slides in against the right edge of the screen with the pointer, and away again.
    @MainActor
    func testTheSheetSlidesInFromTheEdge() throws {
        // Scroll bars that always show, as on GitHub's runners, where they made the note narrower than the sheet.
        let app = launchLeaf(arguments: [
            "-sheetPlacement", "edge", "-sheetEdge", "right", "-AppleShowScrollBars", "Always",
        ])
        let editor = showSheet(in: app)
        let pointer = NSEvent.mouseLocation
        let screen = try XCTUnwrap(
            NSScreen.screens.first { NSMouseInRect(pointer, $0.frame, false) } ?? NSScreen.main)
        // The sheet's own frame (a Dialog to XCUITest): the note inside is narrower where scroll bars always show,
        // as on GitHub's runners.
        let sheet = app.dialogs.matching(NSPredicate(format: "title == %@", "Leaf")).firstMatch
        let rightEdge = screen.visibleFrame.maxX - 8
        XCTAssertTrue(
            waitUntil { abs(sheet.frame.maxX - rightEdge) < 2 },
            "against the right edge: \(sheet.frame) on \(screen.visibleFrame)")

        editor.typeKey(.escape, modifierFlags: [])
        XCTAssertTrue(editor.waitForNonExistence(timeout: 5), "slid away")
        chooseFromStatusMenu("toggleSheet", in: app)
        XCTAssertTrue(waitUntil { editor.isHittable }, "shown again")
        XCTAssertTrue(waitUntil { abs(sheet.frame.maxX - rightEdge) < 2 }, "and back: \(sheet.frame)")
        app.terminate()
    }

    // MARK: The gallery

    @MainActor
    func testGalleryShowsNotesAndOpensOne() {
        let app = launchLeaf()
        let editor = showSheet(in: app)
        editor.typeText("Alpha note\nfirst body")
        startNewNote(in: app, editor)
        editor.typeText("Beta note")
        chooseFromStatusMenu("gallery", in: app)

        let tiles = app.buttons.matching(identifier: "noteTile")
        XCTAssertTrue(waitUntil { tiles.count == 2 }, "tiles: \(tiles.count)")

        app.typeKey(",", modifierFlags: .command)  // Settings
        XCTAssertTrue(app.buttons["backButton"].waitForExistence(timeout: 5), "settings open inside the sheet")
        app.buttons["backButton"].click()
        XCTAssertTrue(waitUntil { tiles.count == 2 }, "Back returns to the gallery")

        let alpha = tiles.matching(NSPredicate(format: "label == %@", "Alpha note")).firstMatch
        alpha.click()
        XCTAssertTrue(
            waitUntil { (app.textViews["noteEditor"].value as? String)?.hasPrefix("Alpha note") == true },
            "the clicked note opens in the editor")

        // The caret comes back where it was left, not at the end.
        editor.typeKey(.upArrow, modifierFlags: .command)
        chooseFromStatusMenu("gallery", in: app)
        tiles.matching(NSPredicate(format: "label == %@", "Beta note")).firstMatch.click()
        XCTAssertTrue(waitUntil { editor.exists && (editor.value as? String) == "Beta note" }, "the other note opens")
        chooseFromStatusMenu("gallery", in: app)
        alpha.click()
        XCTAssertTrue(
            waitUntil { editor.exists && (editor.value as? String)?.hasPrefix("Alpha note") == true },
            "the first note opens again")
        editor.typeText("X")
        XCTAssertTrue(
            waitUntil { (app.textViews["noteEditor"].value as? String)?.hasPrefix("XAlpha note") == true },
            "typing continues at the remembered caret")
        app.terminate()
    }

    @MainActor
    func testCommandFInTheGallerySearchesTheNotes() {
        let app = launchLeaf()
        let editor = showSheet(in: app)
        editor.typeText("Alpha note\nfirst body")
        startNewNote(in: app, editor)
        editor.typeText("Beta note")
        chooseFromStatusMenu("gallery", in: app)
        let tiles = app.buttons.matching(identifier: "noteTile")
        XCTAssertTrue(waitUntil { tiles.count == 2 }, "tiles: \(tiles.count)")

        app.typeKey("f", modifierFlags: .command)
        let field = app.textFields["gallerySearchField"]
        XCTAssertTrue(field.waitForExistence(timeout: 5), "⌘F in the gallery searches the gallery")
        field.typeText("first")
        XCTAssertTrue(
            waitUntil { tiles.count == 1 && tiles.firstMatch.label == "Alpha note" }, "the text counts, not just titles"
        )
        field.typeKey(.escape, modifierFlags: [])
        XCTAssertTrue(waitUntil { tiles.count == 2 }, "Esc shows every note again")
        XCTAssertTrue(field.waitForNonExistence(timeout: 5))
        app.typeKey(.return, modifierFlags: [])
        XCTAssertTrue(editor.waitForExistence(timeout: 5), "the notes have the keyboard again: Return opens one")
        app.terminate()
    }

    /// The gallery has the keyboard again once a card that took it closes: typed into, the card's field had it, and
    /// after the card nothing did, so Return and the arrows did nothing until a click.
    @MainActor
    func testTheGalleryHasTheKeysAgainAfterACard() {
        let app = launchLeaf()
        let editor = showSheet(in: app)
        editor.typeText("Alpha note")
        startNewNote(in: app, editor)
        editor.typeText("Beta note")
        chooseFromStatusMenu("gallery", in: app)
        let tiles = app.buttons.matching(identifier: "noteTile")
        XCTAssertTrue(waitUntil { tiles.count == 2 }, "tiles: \(tiles.count)")
        app.typeKey("f", modifierFlags: .command)
        let field = app.textFields["gallerySearchField"]
        XCTAssertTrue(field.waitForExistence(timeout: 5))
        field.typeText("Alph")  // the one note shown is selected
        XCTAssertTrue(waitUntil { tiles.count == 1 })

        tiles.firstMatch.rightClick()
        let move = menuItem("Move to…", in: app)
        XCTAssertTrue(move.waitForExistence(timeout: 5), "the note's menu opens")
        move.click()
        let name = app.textFields["notebookNameField"]
        XCTAssertTrue(name.waitForExistence(timeout: 5), "the card asks where to")
        name.click()
        name.typeText("Wo")
        app.typeKey(.escape, modifierFlags: [])
        XCTAssertTrue(name.waitForNonExistence(timeout: 5), "Esc closes the card")

        app.typeKey(.return, modifierFlags: [])
        let opened = app.textViews["noteEditor"]
        XCTAssertTrue(
            waitUntil { opened.exists && (opened.value as? String) == "Alpha note" }, "Return opens the selected note")
        app.terminate()
    }

    /// Tiles stand in fixed columns from the top left of the gallery, not centred (the owner's report, 2026-10-01).
    @MainActor
    func testGridTilesStartAtTheLeftOfTheGallery() {
        let app = launchLeaf(arguments: ["-testingLinks", "leaf://new?text=First%20tile leaf://new?text=Second%20tile"])
        let editor = app.textViews["noteEditor"]
        XCTAssertTrue(waitUntil { editor.exists && (editor.value as? String)?.contains("Second tile") == true })
        app.buttons["galleryButton"].click()
        let tiles = app.descendants(matching: .any).matching(identifier: "noteTile")
        XCTAssertTrue(waitUntil { tiles.count == 2 })
        let sheet = app.dialogs.matching(NSPredicate(format: "title == %@", "Leaf")).firstMatch
        let left = tiles.allElementsBoundByIndex.map(\.frame.minX).min() ?? .infinity
        XCTAssertEqual(left - sheet.frame.minX, 12, accuracy: 4, "the first tile is at the left edge, one gap in")
        app.terminate()
    }

    /// Notebooks, colour labels, the filter, moving a note, and back and forward between notes.
    @MainActor
    func testNotebooksAndLabelsNarrowTheGalleryAndHistoryGoesBackAndForward() throws {
        let app = launchLeaf()
        let editor = showSheet(in: app)
        editor.typeText("Plan A")
        startNewNote(in: app, editor)
        editor.typeText("Plan B")
        chooseFromStatusMenu("gallery", in: app)
        let tiles = app.buttons.matching(identifier: "noteTile")
        XCTAssertTrue(waitUntil { tiles.count == 2 }, "tiles: \(tiles.count)")
        func exists(_ path: String) -> Bool { FileManager.default.fileExists(atPath: notes.appending(path: path).path) }

        // A new notebook, named in the menu, which stays open with it in its place; and a note written in it.
        app.buttons["sourceButton"].click()
        menuItem("New Notebook…", in: app).click()
        let name = app.textFields["newNotebookField"]
        XCTAssertTrue(name.waitForExistence(timeout: 5), "New Notebook… turns into a field")
        name.typeText("Work\r")
        let workRow = app.buttons["Work"]
        XCTAssertTrue(waitUntil { exists("Work") && workRow.isHittable }, "the notebook is made and listed")
        // The row flies to its place: a click while it moves lands on whatever row is under that point by then.
        _ = settled { workRow.frame }
        XCTAssertTrue(name.waitForNonExistence(timeout: 5), "the field is New Notebook… again")
        XCTAssertEqual(tiles.count, 2, "the gallery stays where it was")
        workRow.click()
        XCTAssertTrue(
            waitUntil { tiles.count == 0 && app.buttons["sourceButton"].value as? String == "Work" },
            "the new notebook shows, empty")
        startNewNote(in: app, editor)
        editor.typeText("Inside")
        chooseFromStatusMenu("gallery", in: app)
        XCTAssertTrue(waitUntil { exists("Work/Inside.md") }, "a note started from a notebook is written there")
        XCTAssertTrue(waitUntil { tiles.count == 1 }, "the gallery comes back to the notebook the note is in")
        app.buttons["sourceButton"].click()
        app.buttons["All Notes"].click()
        XCTAssertTrue(waitUntil { tiles.count == 3 }, "All Notes shows the notebook's notes too")

        // A colour label, and the filter.
        let planA = tiles.matching(NSPredicate(format: "label == %@", "Plan A")).firstMatch
        planA.rightClick()
        let blue = app.buttons.matching(NSPredicate(format: "label == %@", "Blue")).firstMatch
        XCTAssertTrue(blue.waitForExistence(timeout: 5))
        blue.click()
        XCTAssertTrue(
            waitUntil { savedText(of: notes.appending(path: "Plan A.md")).contains("color: blue") },
            "the label is in the note's frontmatter")
        app.buttons["filterButton"].click()
        app.buttons.matching(NSPredicate(format: "label == %@", "Blue")).firstMatch.click()
        XCTAssertTrue(waitUntil { tiles.count == 1 && tiles.firstMatch.label == "Plan A" }, "only the blue note")
        app.buttons["filterButton"].click()
        app.buttons.matching(NSPredicate(format: "label == %@", "All")).firstMatch.click()
        XCTAssertTrue(waitUntil { tiles.count == 3 })

        // Moving a note into the notebook.
        tiles.matching(NSPredicate(format: "label == %@", "Plan B")).firstMatch.rightClick()
        menuItem("Move to…", in: app).click()
        let work = app.buttons.matching(identifier: "notebookDestination").matching(
            NSPredicate(format: "label CONTAINS %@", "Work")
        ).firstMatch
        XCTAssertTrue(work.waitForExistence(timeout: 5))
        work.click()
        XCTAssertTrue(waitUntil { exists("Work/Plan B.md") && !exists("Plan B.md") }, "moved byte for byte")

        // Back and forward.
        planA.click()
        XCTAssertTrue(waitUntil { (editor.value as? String)?.hasSuffix("Plan A") == true })
        chooseFromStatusMenu("gallery", in: app)
        tiles.matching(NSPredicate(format: "label == %@", "Inside")).firstMatch.click()
        XCTAssertTrue(waitUntil { (editor.value as? String)?.hasSuffix("Inside") == true })
        editor.typeKey("[", modifierFlags: .command)
        XCTAssertTrue(
            waitUntil { (editor.value as? String)?.hasSuffix("Plan A") == true },
            "⌘[ goes back: \(String(describing: editor.value))")
        editor.typeKey("]", modifierFlags: .command)
        XCTAssertTrue(waitUntil { (editor.value as? String)?.hasSuffix("Inside") == true }, "⌘] goes forward")

        // Renaming the notebook from its row in the menu.
        chooseFromStatusMenu("gallery", in: app)
        app.buttons["sourceButton"].click()
        let archiveRow = app.buttons.matching(NSPredicate(format: "label == %@", "Archive")).firstMatch
        XCTAssertTrue(archiveRow.waitForExistence(timeout: 5))
        let archiveFrame = archiveRow.frame
        app.buttons["renameNotebookButton"].click()
        let rename = app.textFields["notebookRenameField"]
        XCTAssertTrue(rename.waitForExistence(timeout: 5), "the pencil turns the row into a field")
        // The field takes the row's place exactly: it was a point shorter than the row, and the menu moved under it
        // (the owner's report, 2026-10-02). The icons under it push the rows below down by their own height alone.
        let icons = app.buttons.matching(identifier: "notebookIconButton")
        XCTAssertTrue(waitUntil { icons.count == 28 }, "every icon is offered, unfolded under the field")
        _ = settled { archiveRow.frame }
        let grid = icons.element(boundBy: icons.count - 1).frame.maxY - icons.element(boundBy: 0).frame.minY
        XCTAssertEqual(archiveRow.frame.minX, archiveFrame.minX)
        XCTAssertEqual(archiveRow.frame.height, archiveFrame.height)
        XCTAssertEqual(
            archiveRow.frame.minY - archiveFrame.minY, grid + 8, "the rows under the field move by the icons")
        XCTAssertEqual(archiveRow.frame.width, archiveFrame.width, "and never widen the menu")
        XCTAssertEqual(
            icons.element(boundBy: 0).frame.minX, archiveFrame.minX, accuracy: 4,
            "they start at the rows' left edge, not past the name")
        // The symbols taller than the text's line moved the rows under them (the owner's report, 2026-10-12).
        let opened = archiveRow.frame
        for label in ["Idea", "Study", "Food", "Tools"] {
            let icon = icons.matching(NSPredicate(format: "label == %@", label)).firstMatch
            icon.click()
            XCTAssertTrue(waitUntil { icon.isSelected }, "\(label) is chosen")
            XCTAssertEqual(archiveRow.frame, opened, "\(label) moves nothing")
        }
        let briefcase = icons.element(boundBy: 3)
        briefcase.click()
        XCTAssertTrue(waitUntil { briefcase.isSelected }, "a click chooses the icon")
        rename.click()
        rename.typeKey("a", modifierFlags: .command)
        rename.typeText("Projects\r")
        XCTAssertTrue(
            waitUntil { exists("Projects/Inside.md") && exists("Projects/Plan B.md") && !exists("Work") },
            "the notebook is renamed with its notes")
        app.buttons["renameNotebookButton"].click()
        XCTAssertTrue(waitUntil { icons.count == 28 && icons.element(boundBy: 3).isSelected }, "the icon goes with it")
        app.terminate()
    }

    @MainActor
    func testARightClickMovesTheMenuToAnotherNote() {
        let app = launchLeaf()
        let editor = showSheet(in: app)
        editor.typeText("First")
        startNewNote(in: app, editor)
        editor.typeText("Second")
        chooseFromStatusMenu("gallery", in: app)
        let tiles = app.buttons.matching(identifier: "noteTile")
        XCTAssertTrue(waitUntil { tiles.count == 2 }, "tiles: \(tiles.count)")
        let first = tiles.matching(NSPredicate(format: "label == %@", "First")).firstMatch
        let second = tiles.matching(NSPredicate(format: "label == %@", "Second")).firstMatch
        let menuItems = app.buttons.matching(identifier: "noteMenuItem")
        let pin = menuItem("Pin", in: app)

        first.rightClick()
        XCTAssertTrue(pin.waitForExistence(timeout: 5), "the first note's menu opens")
        second.rightClick()
        XCTAssertTrue(pin.waitForExistence(timeout: 5), "a right-click on another note opens that note's menu")
        pin.click()
        let secondFile = notes.appending(path: "Second.md")
        let firstFile = notes.appending(path: "First.md")
        XCTAssertTrue(
            waitUntil { savedText(of: secondFile).contains("pinned: true") },
            "the menu acted on the note right-clicked last")
        XCTAssertFalse(try String(contentsOf: firstFile, encoding: .utf8).contains("pinned"), "and on no other")

        // A plain click beside an open menu only closes it, as on the Mac: the note under it does not open.
        first.rightClick()
        XCTAssertTrue(pin.waitForExistence(timeout: 5))
        second.click()
        XCTAssertTrue(menuItems.firstMatch.waitForNonExistence(timeout: 5), "the click closes the menu")
        XCTAssertTrue(app.buttons["sortButton"].exists, "and the gallery stays")
        app.terminate()
    }

    /// A right-click outlines its note only while the menu is open: closed by Esc, by an action or by a click beside
    /// it, the menu takes the outline with it. It stayed (the owner's report, 2026-10-12).
    @MainActor
    func testARightClickOutlinesTheNoteOnlyWhileItsMenuIsOpen() {
        let app = launchLeaf()
        let editor = showSheet(in: app)
        editor.typeText("First")
        startNewNote(in: app, editor)
        editor.typeText("Second")
        chooseFromStatusMenu("gallery", in: app)
        let tiles = app.buttons.matching(identifier: "noteTile")
        XCTAssertTrue(waitUntil { tiles.count == 2 }, "tiles: \(tiles.count)")
        let first = tiles.matching(NSPredicate(format: "label == %@", "First")).firstMatch
        let second = tiles.matching(NSPredicate(format: "label == %@", "Second")).firstMatch
        let menuItems = app.buttons.matching(identifier: "noteMenuItem")

        first.rightClick()
        XCTAssertTrue(menuItems.firstMatch.waitForExistence(timeout: 5))
        XCTAssertTrue(first.isSelected, "the menu's note is outlined")
        first.typeKey(.escape, modifierFlags: [])
        XCTAssertTrue(menuItems.firstMatch.waitForNonExistence(timeout: 5), "Esc closes the menu")
        XCTAssertFalse(first.isSelected, "and takes the outline with it")

        first.rightClick()
        XCTAssertTrue(menuItems.firstMatch.waitForExistence(timeout: 5))
        menuItem("Pin", in: app).click()
        XCTAssertTrue(menuItems.firstMatch.waitForNonExistence(timeout: 5))
        XCTAssertFalse(first.isSelected, "an action takes it too")

        second.rightClick()
        XCTAssertTrue(menuItems.firstMatch.waitForExistence(timeout: 5))
        XCTAssertTrue(second.isSelected)
        first.click()
        XCTAssertTrue(menuItems.firstMatch.waitForNonExistence(timeout: 5))
        XCTAssertFalse(second.isSelected, "so does a click beside the menu")
        XCTAssertFalse(first.isSelected)
        app.terminate()
    }

    /// A menu or a card left open in the gallery is gone when the gallery comes back after another screen: it could
    /// act on notes that changed meanwhile.
    @MainActor
    func testAMenuOrCardLeftOpenIsGoneWhenTheGalleryComesBack() {
        let app = launchLeaf()
        let editor = showSheet(in: app)
        editor.typeText("First")
        chooseFromStatusMenu("gallery", in: app)
        let tiles = app.buttons.matching(identifier: "noteTile")
        XCTAssertTrue(waitUntil { tiles.count == 1 }, "tiles: \(tiles.count)")
        let menuItems = app.buttons.matching(identifier: "noteMenuItem")
        // A new note and back with the sheet's own shortcuts, so the sheet never hides on the way.
        func leaveAndComeBack() {
            app.typeKey("n", modifierFlags: .command)
            XCTAssertTrue(tiles.firstMatch.waitForNonExistence(timeout: 5), "a new note takes the gallery's place")
            app.typeKey("o", modifierFlags: .command)
            XCTAssertTrue(tiles.firstMatch.waitForExistence(timeout: 5), "the gallery comes back")
        }

        tiles.firstMatch.rightClick()
        XCTAssertTrue(menuItems.firstMatch.waitForExistence(timeout: 5), "the note's menu opens")
        leaveAndComeBack()
        XCTAssertFalse(
            waitUntil(timeout: 5) { menuItems.firstMatch.exists }, "the menu does not come back with the gallery")

        tiles.firstMatch.rightClick()
        menuItem("Move to…", in: app).click()
        let destinations = app.buttons.matching(identifier: "notebookDestination")
        XCTAssertTrue(destinations.firstMatch.waitForExistence(timeout: 5), "the notebook picker opens")
        leaveAndComeBack()
        XCTAssertFalse(waitUntil(timeout: 5) { destinations.firstMatch.exists }, "nor does the card")
        app.terminate()
    }

    /// A search that hides every note in the trash says so; it used to call the trash empty.
    @MainActor
    func testASearchThatHidesTheTrashSaysNothingMatches() throws {
        let trash = notes.appending(path: ".trash")
        try FileManager.default.createDirectory(at: trash, withIntermediateDirectories: true)
        try Data("Old\n".utf8).write(to: trash.appending(path: "Old.md"))
        let app = launchLeaf(arguments: ["-testingLinks", "leaf://search?q=zzz"])
        let source = app.buttons["sourceButton"]
        XCTAssertTrue(source.waitForExistence(timeout: 10))
        source.click()
        app.buttons.matching(NSPredicate(format: "label == %@", "Trash")).firstMatch.click()
        let text = { (words: String) in
            app.staticTexts.matching(NSPredicate(format: "label == %@ OR value == %@", words, words)).firstMatch
        }
        XCTAssertTrue(text("No matching notes").waitForExistence(timeout: 5))
        XCTAssertFalse(text("The trash is empty").exists)
        app.terminate()
    }

    @MainActor
    func testTrashKeepsANoteUntilItIsEmptied() {
        let app = launchLeaf()
        let editor = showSheet(in: app)
        editor.typeText("Old plan\nsteps")
        startNewNote(in: app, editor)
        editor.typeText("Keep me")
        chooseFromStatusMenu("gallery", in: app)

        let tiles = app.buttons.matching(identifier: "noteTile")
        XCTAssertTrue(waitUntil { tiles.count == 2 }, "tiles: \(tiles.count)")
        // The sheet's own menu, not a system one: its rows are buttons.
        let menuItems = app.buttons.matching(identifier: "noteMenuItem")
        let keep = tiles.matching(NSPredicate(format: "label == %@", "Keep me")).firstMatch
        keep.rightClick()
        XCTAssertTrue(menuItem("Pin", in: app).waitForExistence(timeout: 5), "a right-click opens the note's menu")
        menuItem("Pin", in: app).click()
        let keepFile = notes.appending(path: "Keep me.md")
        XCTAssertTrue(
            waitUntil { savedText(of: keepFile).contains("pinned: true") },
            "the note is pinned")
        XCTAssertTrue(menuItems.firstMatch.waitForNonExistence(timeout: 5), "choosing closes the menu")

        let oldPlan = tiles.matching(NSPredicate(format: "label == %@", "Old plan")).firstMatch
        _ = settled { oldPlan.frame }  // the pinned note glides to the front
        oldPlan.rightClick()
        menuItem("Delete", in: app).click()
        let trash = notes.appending(path: ".trash")
        XCTAssertTrue(
            waitUntil { names(in: trash) == ["Old plan.md"] }, "the note waits in the trash")
        XCTAssertTrue(waitUntil { tiles.count == 1 }, "and leaves the gallery")

        app.buttons["sourceButton"].click()
        app.buttons["Trash"].click()
        XCTAssertTrue(waitUntil { tiles.count == 1 && tiles.firstMatch.label == "Old plan" }, "the trash shows it")
        tiles.firstMatch.rightClick()
        XCTAssertTrue(menuItem("Restore", in: app).waitForExistence(timeout: 5), "the trash offers its own actions")
        XCTAssertTrue(menuItem("Delete Forever…", in: app).exists)
        app.typeKey(.escape, modifierFlags: [])
        XCTAssertTrue(menuItems.firstMatch.waitForNonExistence(timeout: 5), "Esc closes the menu")
        XCTAssertTrue(tiles.firstMatch.exists, "and leaves the sheet open")
        app.buttons["sourceButton"].click()
        app.buttons["trashActionsButton"].click()  // Restore and Empty unfold under the trash's row
        app.buttons["emptyTrashButton"].click()
        app.buttons["confirmDeleteButton"].click()
        XCTAssertTrue(
            waitUntil { names(in: trash).isEmpty }, "emptying the trash deletes it for good")
        XCTAssertEqual(noteNames(), ["Keep me.md"])
        app.terminate()
    }

    // MARK: Inside a note

    @MainActor
    func testFindBarOpensOverTheNoteAndCloses() {
        let app = launchLeaf()
        let editor = showSheet(in: app)
        editor.typeText("one two\ntwo three")

        editor.typeKey("f", modifierFlags: .command)
        let field = app.textFields["findField"]
        XCTAssertTrue(field.waitForExistence(timeout: 5), "⌘F opens the find bar")
        field.typeText("two")
        XCTAssertEqual(field.value as? String, "two", "typing goes to the find bar, not the note")
        XCTAssertEqual(editor.value as? String, "one two\ntwo three", "the note is untouched")

        field.typeKey(.escape, modifierFlags: [])
        XCTAssertTrue(field.waitForNonExistence(timeout: 5), "Esc closes the find bar")
        app.terminate()
    }

    @MainActor
    func testOutlineListsHeadingsAndAClickJumpsAndCloses() {
        let app = launchLeaf()
        let editor = showSheet(in: app)
        editor.typeText("# One\ntext\n## Two\nmore")

        editor.typeKey("o", modifierFlags: [.command, .shift])
        let headings = app.buttons.matching(identifier: "outlineHeading")
        XCTAssertTrue(waitUntil { headings.count == 2 }, "headings: \(headings.count)")
        // One line from one format: each count with its plural, the words of each part held together.
        let stats = app.staticTexts["noteStats"]
        let expected = "4\u{00A0}words · 19\u{00A0}characters · 1\u{00A0}min\u{00A0}read"
        XCTAssertTrue(waitUntil { stats.value as? String == expected }, "\(stats.value ?? "")")
        headings.element(boundBy: 0).click()
        XCTAssertTrue(headings.firstMatch.waitForNonExistence(timeout: 10), "a click jumps and closes the outline")
        editor.typeText("Title: ")
        XCTAssertTrue(
            waitUntil { (editor.value as? String)?.hasPrefix("Title: # One") == true }, "the caret went to the heading")
        app.terminate()
    }

    @MainActor
    func testFindAndReplaceChangesEveryMatch() {
        let app = launchLeaf()
        let editor = showSheet(in: app)
        editor.typeText("one two\ntwo three")

        editor.typeKey("f", modifierFlags: .command)
        let field = app.textFields["findField"]
        XCTAssertTrue(field.waitForExistence(timeout: 5))
        field.typeText("one")
        app.buttons["replaceToggleButton"].click()
        let replacement = app.textFields["replaceField"]
        XCTAssertTrue(replacement.waitForExistence(timeout: 5), "the replace row appears")
        replacement.click()
        replacement.typeText("2")
        replacement.typeKey(.tab, modifierFlags: [])
        field.typeText("two")  // over what was there, which Tab selected
        app.buttons["replaceAllButton"].click()
        XCTAssertTrue(waitUntil { editor.value as? String == "one 2\n2 three" }, "\(editor.value ?? "")")
        app.terminate()
    }

    @MainActor
    func testCheatSheetOpensAndGoesBack() {
        let app = launchLeaf()
        let editor = showSheet(in: app)
        editor.typeKey("/", modifierFlags: .command)
        let back = app.buttons["shortcutsBackButton"]
        XCTAssertTrue(back.waitForExistence(timeout: 5), "⌘/ opens the shortcuts")
        // VoiceOver hears the keys by name, not the symbols, with the action they belong to (audit A11Y-4). Both are
        // static texts, which give their words as the value.
        let spoken = app.descendants(matching: .any).matching(
            NSPredicate(format: "label ENDSWITH %@ OR value ENDSWITH %@", ", Command Slash", ", Command Slash"))
        XCTAssertTrue(spoken.firstMatch.exists, "⌘/ is read as Command Slash")
        let fixed = app.descendants(matching: .any).matching(
            NSPredicate(format: "label == %@ OR value == %@", "Shift Tab", "Shift Tab"))
        XCTAssertTrue(fixed.firstMatch.exists, "fixed keys are read by name too")
        back.click()
        XCTAssertTrue(editor.waitForExistence(timeout: 5), "Back returns to the note")
        app.terminate()
    }

    /// A pasted picture's link is in the note at once, and its file is written in the background (audit CP-10).
    @MainActor
    func testAPastedPictureIsLinkedAndWritten() throws {
        let app = launchLeaf()
        let editor = showSheet(in: app)
        editor.typeText("Photo\n")
        let png = try tealPicture()
        NSPasteboard.general.clearContents()
        NSPasteboard.general.setData(png, forType: .png)
        editor.typeKey("v", modifierFlags: .command)

        XCTAssertTrue(
            waitUntil { (editor.value as? String)?.contains("](attachments/") == true }, "the link is in the note")
        let attachments = notes.appending(path: "attachments")
        XCTAssertTrue(
            waitUntil { attachmentNames().map { savedData(of: attachments.appending(path: $0)) } == [png] },
            "and the whole picture is written, once")
        app.terminate()
    }

    /// The code block's Copy button is drawn in the text; Edit → Copy Code Block reaches it from the keyboard while
    /// the caret is in the block (audit A11Y-5). The shortcut itself is not pressed here: clipboard managers such as
    /// Maccy may own global shortcuts and take it first. Copying is covered by the editor's unit tests.
    @MainActor
    func testCopyCodeBlockIsOfferedInsideACodeBlock() {
        let app = launchLeaf()
        let editor = showSheet(in: app)
        NSPasteboard.general.clearContents()
        NSPasteboard.general.setString("Snippet\n```\nsecret code\n```", forType: .string)
        editor.typeKey("v", modifierFlags: .command)  // the caret ends on the closing fence
        XCTAssertTrue(waitUntil { (editor.value as? String)?.hasSuffix("```") == true })
        let item = app.menuItems.matching(NSPredicate(format: "title == %@", "Copy Code Block")).firstMatch
        XCTAssertTrue(item.exists)
        XCTAssertTrue(item.isEnabled, "offered while the caret is in a code block")
        app.terminate()
    }

    /// Real scroll events, through the window server: the note moves, and pushing on at the end moves nothing.
    @MainActor
    func testTheNoteScrollsAndStopsAtItsEnd() {
        let app = launchLeaf()
        let editor = showSheet(in: app)
        NSPasteboard.general.clearContents()
        NSPasteboard.general.setString(
            (1...300).map { "Line \($0) of a long note" }.joined(separator: "\n"), forType: .string)
        editor.typeKey("v", modifierFlags: .command)
        editor.typeKey(.upArrow, modifierFlags: .command)  // to the top
        let scroller = app.scrollBars.firstMatch
        XCTAssertTrue(scroller.waitForExistence(timeout: 5))
        let position = { (scroller.value as? NSNumber)?.doubleValue ?? -1 }
        XCTAssertTrue(waitUntil { position() < 0.01 }, "starts at the top: \(position())")

        editor.scroll(byDeltaX: 0, deltaY: -600)
        XCTAssertTrue(waitUntil { position() > 0.01 }, "a scroll moves the note: \(position())")
        // Near the end TextKit lays out the last lines and the note grows a little, so push until the true end.
        for _ in 0..<20 where position() < 1 { editor.scroll(byDeltaX: 0, deltaY: -3000) }
        XCTAssertEqual(position(), 1, accuracy: 0.0001, "it reaches the end")
        for _ in 0..<3 { editor.scroll(byDeltaX: 0, deltaY: -3000) }
        XCTAssertEqual(position(), 1, accuracy: 0.0001, "and pushing on moves nothing")
        editor.scroll(byDeltaX: 0, deltaY: 400)
        XCTAssertTrue(waitUntil { position() < 1 }, "it scrolls back up at once")
        app.terminate()
    }

    @MainActor
    func testCommandEArchivesTheNoteAndStartsANewOne() {
        let app = launchLeaf()
        let editor = showSheet(in: app)
        editor.typeText("Groceries\nmilk")
        editor.typeKey("e", modifierFlags: .command)

        let archive = notes.appending(path: "Archive")
        XCTAssertTrue(
            waitUntil {
                names(in: archive).contains { $0.hasPrefix("Groceries ") && $0.hasSuffix(".md") }
            }, "the note moves to Archive with the date in its name")
        XCTAssertTrue(waitUntil { (editor.value as? String) == "" }, "the sheet starts a new note")
        XCTAssertEqual(noteNames(), [], "nothing is left in the notes folder")
        app.terminate()
    }

    /// In the gallery ⌘E archives the note with the outline, and nothing while there is none: it used to archive the
    /// note left in the editor, out of sight.
    @MainActor
    func testCommandEInTheGalleryArchivesTheOutlinedNote() {
        let app = launchLeaf()
        let editor = showSheet(in: app)
        editor.typeText("Alpha")
        startNewNote(in: app, editor)
        editor.typeText("Beta")
        chooseFromStatusMenu("gallery", in: app)
        let tiles = app.buttons.matching(identifier: "noteTile")
        XCTAssertTrue(waitUntil { tiles.count == 2 }, "tiles: \(tiles.count)")
        let archive = notes.appending(path: "Archive")

        app.typeKey("e", modifierFlags: .command)  // no note is chosen: Beta, left in the editor, stays
        app.typeKey(.rightArrow, modifierFlags: [])  // shows the outline, on the note open last
        app.typeKey(.rightArrow, modifierFlags: [])
        app.typeKey("e", modifierFlags: .command)
        XCTAssertTrue(waitUntil { noteNames() == ["Beta.md"] }, "notes: \(noteNames())")
        XCTAssertTrue(names(in: archive).contains { $0.hasPrefix("Alpha ") }, "archive: \(names(in: archive))")
        app.terminate()
    }

    /// An archived note opened from the archive offers Unarchive in the More menu, and stays open as it goes back to
    /// the notes; ⌘E leaves it where it is, with one date in its name.
    @MainActor
    func testAnArchivedNoteGoesBackFromTheMoreMenu() throws {
        let archive = notes.appending(path: "Archive")
        try FileManager.default.createDirectory(at: archive, withIntermediateDirectories: true)
        try Data("Groceries\nmilk".utf8).write(to: archive.appending(path: "Groceries 2026-12-01.md"))
        let app = launchLeaf(arguments: ["-testingLinks", "leaf://search?q=nothing"])
        let source = app.buttons["sourceButton"]
        XCTAssertTrue(source.waitForExistence(timeout: 10))
        source.click()
        app.buttons.matching(NSPredicate(format: "label == %@", "Archive")).firstMatch.click()
        // Closes the search, whose field the menu took the keyboard from.
        app.textFields["gallerySearchField"].click()
        app.typeKey(.escape, modifierFlags: [])
        let tile = app.buttons.matching(identifier: "noteTile").firstMatch
        XCTAssertTrue(tile.waitForExistence(timeout: 5), "the archive shows its note")
        tile.click()
        let editor = app.textViews["noteEditor"]
        XCTAssertTrue(waitUntil { editor.exists && (editor.value as? String) == "Groceries\nmilk" })

        // Archived already, it stays: moved again, its name would end in a second date.
        editor.typeKey("e", modifierFlags: .command)
        app.buttons["moreButton"].click()
        XCTAssertTrue(menuItem("Unarchive", in: app).waitForExistence(timeout: 5))
        XCTAssertEqual(names(in: archive), ["Groceries 2026-12-01.md"])
        XCTAssertFalse(menuItem("Archive", in: app).exists)
        menuItem("Unarchive", in: app).click()
        XCTAssertTrue(waitUntil { noteNames() == ["Groceries.md"] }, "notes: \(noteNames())")
        XCTAssertEqual(editor.value as? String, "Groceries\nmilk", "it stays open")
        app.terminate()
    }

    /// What the shortcuts do is also a click away: find, the More menu, a new note and the Format menu.
    @MainActor
    func testTheNotesCommandsNeedNoShortcuts() {
        let app = launchLeaf()
        let editor = showSheet(in: app)
        editor.typeText("Groceries\nmilk")

        app.buttons["findButton"].click()
        let field = app.textFields["findField"]
        XCTAssertTrue(field.waitForExistence(timeout: 5), "the find button opens the find bar")
        app.buttons["findButton"].click()
        XCTAssertTrue(field.waitForNonExistence(timeout: 5), "and closes it")

        editor.rightClick()
        XCTAssertTrue(app.menuItems["Format"].waitForExistence(timeout: 5), "Format tops the right-click menu")
        app.typeKey(.escape, modifierFlags: [])

        app.buttons["moreButton"].click()
        let archive = menuItem("Archive", in: app)
        XCTAssertTrue(archive.waitForExistence(timeout: 5), "the More menu offers the archive")
        archive.click()
        let archiveFolder = notes.appending(path: "Archive")
        XCTAssertTrue(
            waitUntil { names(in: archiveFolder).contains { $0.hasPrefix("Groceries ") } },
            "Archive in the More menu archives the note")
        XCTAssertTrue(waitUntil { (editor.value as? String) == "" }, "and a new note starts")

        editor.typeText("Second")
        app.buttons["newNoteButton"].click()
        XCTAssertTrue(waitUntil { (editor.value as? String) == "" }, "the new note button starts a note")
        XCTAssertTrue(waitUntil { noteNames() == ["Second.md"] }, "and keeps the one written: \(noteNames())")
        app.terminate()
    }

    /// Delete When Unused unfolds its choices in the More menu; one writes the period and the day into the note.
    @MainActor
    func testDeleteWhenUnusedWritesThePeriod() {
        let app = launchLeaf()
        let editor = showSheet(in: app)
        editor.typeText("Scratch\nline")
        app.buttons["moreButton"].click()
        let item = menuItem("Delete When Unused", in: app)
        XCTAssertTrue(item.waitForExistence(timeout: 5), "the More menu offers it")
        item.click()
        let week = menuItem("After a Week", in: app)
        XCTAssertTrue(week.waitForExistence(timeout: 5), "its choices unfold under it")
        week.click()
        XCTAssertTrue(
            waitUntil { notesText().contains("delete-after: 7\ndeletes: ") }, "the note deletes itself after a week")
        app.terminate()
    }

    /// Remind Me in the right-click menu writes the reminder at the end of the checklist item.
    @MainActor
    func testRemindMeWritesTheReminder() throws {
        let app = launchLeaf()
        let editor = showSheet(in: app)
        editor.typeText("- [ ] Call Anna")
        editor.rightClick()
        // The Format menu holds one too; the one on screen tops the right-click menu.
        let reminds = app.menuItems.matching(NSPredicate(format: "title == %@", "Remind Me"))
        XCTAssertTrue(
            waitUntil { reminds.allElementsBoundByIndex.contains { $0.isHittable } },
            "a checklist item offers Remind Me")
        guard let remind = reminds.allElementsBoundByIndex.first(where: { $0.isHittable }) else { return }
        // By coordinate, as `chooseFromStatusMenu` does: XCUITest's own hover waits for a menu-open notification that
        // a submenu of a context menu does not always send.
        remind.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5)).hover()
        let tomorrowMorning = remind.menuItems["Tomorrow Morning (9:00)"]
        XCTAssertTrue(waitUntil { tomorrowMorning.isHittable }, "Remind Me opens its times")
        tomorrowMorning.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5)).click()
        let day = stamp(of: try XCTUnwrap(Calendar.current.date(byAdding: .day, value: 1, to: Date())))
        XCTAssertTrue(
            waitUntil { (editor.value as? String) == "- [ ] Call Anna (@\(day) 09:00)" }, "\(editor.value ?? "")")
        app.terminate()
    }

    // MARK: Links and templates

    /// `leaf:` links from outside, in the order they came: a new note with text, a note opened by its title, a
    /// search. They arrive before the notes folder is open, so they wait for it. They are
    /// handed over as a launch argument: opening a URL through LaunchServices starts more copies of Leaf.
    @MainActor
    func testLeafLinksStartOpenAndSearch() throws {
        try FileManager.default.createDirectory(at: notes, withIntermediateDirectories: true)
        try "Plans for today".write(to: notes.appending(path: "Plans for today.md"), atomically: true, encoding: .utf8)
        let app = launchLeaf(arguments: [
            "-testingLinks",
            "leaf://new?text=From%20a%20link leaf://open?title=plans%20for%20today leaf://search?q=link",
        ])
        let tiles = app.buttons.matching(identifier: "noteTile")
        XCTAssertTrue(
            waitUntil { tiles.count == 1 && tiles.firstMatch.label == "From a link" },
            "the search shows last: \(tiles.count)")
        XCTAssertTrue(
            waitUntil { savedText(of: notes.appending(path: "From a link.md")).hasSuffix("From a link") },
            "files: \(noteNames())")
        XCTAssertTrue(
            savedText(of: notes.appending(path: "Plans for today.md")).hasSuffix("Plans for today"),
            "the note opened by title stays")
        app.terminate()
    }

    /// Today's note: started from the daily template under today's date, found again the next time, and written only
    /// once something is typed. A new note starts from its own template.
    @MainActor
    func testTodaysNoteAndANewNoteStartFromTheirTemplates() throws {
        // One line each: a launch argument ends at a line break.
        let app = launchLeaf(arguments: [
            "-dailyNoteTemplate", "Plans: ", "-newNoteTemplate", "Idea: ",
        ])
        let editor = showSheet(in: app)
        editor.typeText("Something first")
        let today = stamp(of: Date())

        chooseFromStatusMenu("todaysNote", in: app)
        XCTAssertTrue(
            waitUntil { (editor.value as? String) == "# \(today)\n\nPlans: " },
            "today's note: \(String(describing: editor.value))")
        XCTAssertFalse(noteNames().contains("\(today).md"), "nothing written before anything is typed")
        chooseFromStatusMenu("newNote", in: app)
        XCTAssertTrue(waitUntil { (editor.value as? String) == "Idea: " }, "New Note is never today's note")
        chooseFromStatusMenu("todaysNote", in: app)
        XCTAssertTrue(waitUntil { (editor.value as? String) == "# \(today)\n\nPlans: " }, "today's note again")
        editor.typeText("call Anna")
        chooseFromStatusMenu("newNote", in: app)
        XCTAssertTrue(waitUntil { (editor.value as? String) == "Idea: " }, "a new note starts from its template")
        XCTAssertTrue(waitUntil { noteNames().contains("\(today).md") }, "files: \(noteNames())")

        chooseFromStatusMenu("todaysNote", in: app)
        XCTAssertTrue(
            waitUntil { (editor.value as? String)?.hasSuffix("Plans: call Anna") == true },
            "the same note opens again: \(String(describing: editor.value))")
        XCTAssertEqual(noteNames().filter { $0.hasPrefix(today) }, ["\(today).md"])
        app.terminate()
    }

    // MARK: Settings

    @MainActor
    func testFontChooserPicksAFamilyAndCloses() {
        let app = launchLeaf()
        _ = showSheet(in: app)
        chooseFromStatusMenu("gallery", in: app)
        app.typeKey(",", modifierFlags: .command)  // Settings
        let other = app.buttons["otherFontsButton"]
        XCTAssertTrue(other.waitForExistence(timeout: 5))
        other.click()

        let search = app.textFields["fontSearchField"]
        XCTAssertTrue(search.waitForExistence(timeout: 5), "the chooser opens over Settings")
        // Typed straight away, with no click: the search has the keyboard, not the main shortcut's recorder, which
        // took it before and would have recorded the keys.
        guard waitUntil(timeout: 5, { hasKeyboard(search) }) else {
            XCTFail("the search takes the keyboard as the chooser opens")
            return
        }
        app.typeText("Georgia")
        let georgia = app.buttons.matching(NSPredicate(format: "label CONTAINS %@", "Georgia")).firstMatch
        XCTAssertTrue(georgia.waitForExistence(timeout: 5), "the search finds a font every Mac has")
        georgia.click()

        search.typeKey(.escape, modifierFlags: [])
        XCTAssertTrue(search.waitForNonExistence(timeout: 5), "Esc closes the chooser")
        XCTAssertTrue(app.buttons["backButton"].exists, "and leaves Settings open")
        // Read once the chooser is closed: while it is open, Settings behind it are out of VoiceOver's reach.
        XCTAssertTrue(waitUntil { other.label == "Georgia" }, "the Choose… segment names the chosen family")
        app.terminate()
    }

    /// Once a family is chosen, the four built-in faces still show their names. The name of a choice once drawn in the
    /// accent gradient vanished when another took the gradient as the family's segment changed (the owner's report,
    /// 2026-10-01).
    @MainActor
    func testFontChoicesKeepTheirNamesAfterAFamilyIsChosen() {
        let app = launchLeaf(arguments: ["-testingLinks", "leaf://new"])
        XCTAssertTrue(app.textViews["noteEditor"].waitForExistence(timeout: 10))
        app.buttons["galleryButton"].click()
        app.typeKey(",", modifierFlags: .command)  // Settings
        let other = app.buttons["otherFontsButton"]
        XCTAssertTrue(other.waitForExistence(timeout: 5))
        app.buttons["Serif"].click()
        other.click()
        let family = app.buttons["American Typewriter"]
        XCTAssertTrue(family.waitForExistence(timeout: 5), "the chooser lists a font every Mac has")
        family.click()
        app.buttons["Close"].firstMatch.click()  // the panel's ×
        XCTAssertTrue(app.textFields["fontSearchField"].waitForNonExistence(timeout: 5), "the × closes the chooser")
        app.buttons["Default"].click()
        for name in ["Default", "Rounded", "Serif", "Mono"] {
            XCTAssertTrue(hasInk(app.buttons[name]), "\(name) is still written on its segment")
        }
        app.terminate()
    }

    /// The menu of what the main shortcut opens drops over the cards below its own, and every choice in it takes a
    /// click, not only the first two (the owner's report, 2026-10-01).
    @MainActor
    func testEveryChoiceOfWhatTheMainShortcutOpensTakesAClick() {
        let app = launchLeaf(arguments: ["-testingLinks", "leaf://new"])  // the sheet without the menu bar
        let editor = app.textViews["noteEditor"]
        XCTAssertTrue(editor.waitForExistence(timeout: 10))
        app.buttons["galleryButton"].click()
        app.typeKey(",", modifierFlags: .command)  // Settings
        let dropdown = app.buttons["mainShortcutOpensButton"]
        XCTAssertTrue(dropdown.waitForExistence(timeout: 5))
        dropdown.click()
        XCTAssertTrue(
            app.buttons.matching(NSPredicate(format: "label == %@", "The Last Note")).firstMatch.waitForExistence(
                timeout: 5), "the menu opens")
        dropdown.click()
        for choice in ["Search", "A New Note", "Where You Left Off"] {
            dropdown.click()
            let row = app.buttons.matching(NSPredicate(format: "label == %@", choice)).firstMatch
            XCTAssertTrue(row.waitForExistence(timeout: 5), "\(choice) is in the menu")
            row.click()
            XCTAssertTrue(
                waitUntil { dropdown.value as? String == choice }, "\(choice) is chosen: \(dropdown.value ?? "")")
        }
        app.terminate()
    }

    @MainActor
    func testAccentColorIsChosenInSettings() {
        let app = launchLeaf()
        _ = showSheet(in: app)
        chooseFromStatusMenu("gallery", in: app)
        app.typeKey(",", modifierFlags: .command)  // Settings
        let ocean = app.buttons["Ocean"]
        XCTAssertTrue(ocean.waitForExistence(timeout: 5))
        XCTAssertTrue(app.buttons["Mint"].isSelected, "mint is the default")
        ocean.click()
        XCTAssertTrue(waitUntil { ocean.isSelected && !app.buttons["Mint"].isSelected }, "one swatch is chosen")
        app.terminate()
    }

    /// A card that comes over Settings on its own takes the keys from the field under it.
    /// The archive's count ends while a template is being typed in, and "Turn off the archive?" comes over the field:
    /// what was typed then went into the template under the dimming (a shortcut being recorded kept the keys too).
    @MainActor
    func testACardThatComesOnItsOwnTakesTheKeysFromTheFieldUnderIt() throws {
        let archive = notes.appending(path: "Archive")
        try FileManager.default.createDirectory(at: archive, withIntermediateDirectories: true)
        try Data("# Old\n".utf8).write(to: archive.appending(path: "Old 2026-01-01.md"))
        // Longer than a CI runner needs to scroll to the Size field below: at 6 seconds the question came first.
        let app = launchLeaf(arguments: ["-testingCountDelay", "20"])
        _ = showSheet(in: app)
        chooseFromStatusMenu("gallery", in: app)
        app.typeKey(",", modifierFlags: .command)  // Settings
        let archiveSwitch = app.descendants(matching: .any)["archiveSwitch"].firstMatch
        let template = app.textViews["newNoteTemplateField"]
        // Settings are a lazy stack: the cards exist once they are scrolled into view.
        let settings = app.scrollViews.firstMatch
        XCTAssertTrue(settings.waitForExistence(timeout: 5))
        for _ in 0..<10 where !archiveSwitch.isHittable { settings.scroll(byDeltaX: 0, deltaY: -200) }
        XCTAssertTrue(archiveSwitch.isHittable, "the Storage card shows")

        archiveSwitch.click()  // off: the archived note is counted first
        // One after the other: a scroll can pass the place where both are in view.
        for _ in 0..<10 where !template.isHittable { settings.scroll(byDeltaX: 0, deltaY: -100) }
        XCTAssertTrue(template.isHittable, "the Templates card shows")
        template.click()
        template.typeText("Idea")
        let leave = app.buttons["leaveArchivedButton"]
        XCTAssertTrue(leave.waitForExistence(timeout: 30), "Settings ask what becomes of the archived note")
        app.typeText("zz")
        app.typeKey(.escape, modifierFlags: [])  // the question's Cancel: the archive stays on

        XCTAssertTrue(leave.waitForNonExistence(timeout: 5), "Esc answers the question")
        XCTAssertEqual(template.value as? String, "Idea", "nothing typed over the question reaches the template")

        // A size half typed as the question comes is put back, not settled at 8.
        let size = app.textFields["fontSizeField"]
        for _ in 0..<10 where !archiveSwitch.isHittable { settings.scroll(byDeltaX: 0, deltaY: 100) }
        archiveSwitch.click()  // counted again, while the Writing card scrolls into view
        settings.scroll(byDeltaX: 0, deltaY: 5000)  // to the top at once: each scroll takes a second of the count
        for _ in 0..<10 where !size.isHittable { settings.scroll(byDeltaX: 0, deltaY: -150) }
        XCTAssertTrue(size.isHittable, "the Size field shows")
        let sizeBefore = size.value as? String
        size.click()
        size.typeKey("a", modifierFlags: .command)
        size.typeText("1")  // of 16
        XCTAssertTrue(leave.waitForExistence(timeout: 30), "Settings ask again")
        app.typeKey(.escape, modifierFlags: [])
        XCTAssertTrue(leave.waitForNonExistence(timeout: 5))
        XCTAssertEqual(size.value as? String, sizeBefore, "the size stays as it was")
        app.terminate()
    }

    /// Settings' Choose… buttons are named for what a press does, for VoiceOver (DS-3.26): five of them read
    /// "Choose…" alone.
    @MainActor
    func testSettingsChooseButtonsSayWhatTheyChoose() {
        let app = launchLeaf()
        _ = showSheet(in: app)
        chooseFromStatusMenu("settings", in: app)
        let settings = app.scrollViews.firstMatch
        XCTAssertTrue(settings.waitForExistence(timeout: 5))
        var missing = [
            "Choose Notes Folder", "Choose Archive Folder", "Choose Font", "Choose Backup Folder",
            "Choose Files to Import",
        ]
        // A lazy stack: each card is there only while it is scrolled into view.
        for _ in 0..<15 where !missing.isEmpty {
            missing.removeAll { app.buttons[$0].exists }
            settings.scroll(byDeltaX: 0, deltaY: -300)
        }
        XCTAssertEqual(missing, [], "not found by these names")
        app.terminate()
    }

    /// The theme follows the setting at once, in a testing run too: there every read of the settings made a new
    /// store, and the app listened to one Settings never wrote to (the owner's report, 2026-12-05).
    @MainActor
    func testTheThemeFollowsTheSetting() {
        let app = launchLeaf()
        _ = showSheet(in: app)
        chooseFromStatusMenu("settings", in: app)
        let settings = app.scrollViews.firstMatch
        XCTAssertTrue(settings.waitForExistence(timeout: 5))
        let sheet = app.dialogs.firstMatch
        let light = app.buttons["Light"]
        let dark = app.buttons["Dark"]
        for _ in 0..<5 where !dark.isHittable { settings.scroll(byDeltaX: 0, deltaY: -150) }
        light.click()
        XCTAssertTrue(waitUntil { light.isSelected })
        let inLight = settled { topBrightness(of: sheet) }
        dark.click()
        XCTAssertTrue(waitUntil(timeout: 5) { topBrightness(of: sheet) < inLight - 60 }, "the sheet goes dark")
        light.click()
        app.terminate()
    }

    @MainActor
    func testSettingsFromTheMenuBarGoBackToTheGallery() {
        let app = launchLeaf()
        let editor = showSheet(in: app)
        editor.typeText("A note")
        chooseFromStatusMenu("settings", in: app)
        let back = app.buttons["backButton"]
        XCTAssertTrue(back.waitForExistence(timeout: 5), "Settings open over the note")
        back.click()
        XCTAssertTrue(app.buttons["sortButton"].waitForExistence(timeout: 5), "Back leads to the gallery")
        let tiles = app.buttons.matching(identifier: "noteTile")
        XCTAssertTrue(waitUntil { tiles.count == 1 && tiles.firstMatch.label == "A note" }, "with the note saved")
        app.terminate()
    }

    // MARK: Welcome

    /// Welcome takes the keyboard as it shows, so the arrow keys turn its pages (CV-11.6). Only the first page's:
    /// the next one holds a shortcut recorder, which must never record in a test.
    @MainActor
    func testWelcomeTurnsAPageWithTheArrowKey() {
        let app = launchLeaf(arguments: ["-welcomeShown", "NO"])
        let hello = app.staticTexts["Welcome to Leaf"]
        XCTAssertTrue(hello.waitForExistence(timeout: 5), "the tour shows at launch")
        chooseFromStatusMenu("toggleSheet", in: app)  // hidden by the click on the status item, then shown again
        XCTAssertTrue(waitUntil { hello.isHittable }, "the tour shows again")
        app.typeKey(.rightArrow, modifierFlags: [])
        XCTAssertTrue(app.staticTexts["Always one keystroke away"].waitForExistence(timeout: 5), "→ turns the page")
        app.terminate()
    }

    /// Welcome's art is a picture, hidden from VoiceOver (DS-3.26). None on any page.
    @MainActor
    func testWelcomeShowsVoiceOverNoPictures() {
        let app = launchLeaf(arguments: ["-welcomeShown", "NO"])
        XCTAssertTrue(app.staticTexts["Welcome to Leaf"].waitForExistence(timeout: 5), "the tour shows at launch")
        var shown: [String] = []
        for page in 1...6 {
            if page > 1 { turnWelcome(to: page, in: app) }
            let images = app.dialogs.images  // the sheet is a panel: a dialog to XCUI, not a window
            // Watched for a while: the page fades in after its step shows.
            if waitUntil(timeout: 1, { images.count > 0 }) {
                shown.append("page \(page): \(images.allElementsBoundByIndex.map(\.label))")
            }
        }
        XCTAssertEqual(shown, [], "pictures VoiceOver reads")
        app.terminate()
    }

    /// Welcome's recorders say what the rules say about a shortcut, as Settings' do (DS-3.10). The main shortcut is
    /// its default ⌥Space, which the rules note, set for this run only in the argument domain: nothing is recorded or
    /// written to the defaults, and the owner's own shortcut cannot change the test.
    @MainActor
    func testWelcomeFlagsAShortcutTheRulesFlag() {
        let app = launchLeaf(arguments: [
            "-welcomeShown", "NO", "-KeyboardShortcuts_toggleSheet",
            // A quoted plist string: bare, the JSON is read as a broken plist and dropped.
            #""{\"carbonKeyCode\":49,\"carbonModifiers\":2048}""#,
        ])
        XCTAssertTrue(app.staticTexts["Welcome to Leaf"].waitForExistence(timeout: 5), "the tour shows at launch")
        turnWelcome(to: 2, in: app)
        let mark = app.dialogs.buttons.matching(NSPredicate(format: "label == %@", "Show or Hide the Sheet")).firstMatch
        XCTAssertTrue(mark.waitForExistence(timeout: 5), "the rule's mark shows beside the recorder")
        XCTAssertTrue(
            (mark.value as? String)?.hasPrefix("⌥ keys also type") == true, "with its words: \(mark.value ?? "")")
        app.terminate()
    }

    /// A global shortcut that repeats another global one is flagged, though an in-sheet action has the other's title
    /// too ("Show Gallery"): the others were kept by title, and the in-sheet one took the global one's place. Both are
    /// ⌃⌥G for this run only, in the argument domain.
    @MainActor
    func testAShortcutRepeatingAnotherGlobalOneIsFlagged() {
        let sameKeys = #""{\"carbonKeyCode\":5,\"carbonModifiers\":6144}""#  // ⌃⌥G, a quoted plist string
        let app = launchLeaf(arguments: [
            "-welcomeShown", "NO", "-KeyboardShortcuts_newNote", sameKeys, "-KeyboardShortcuts_gallery", sameKeys,
        ])
        XCTAssertTrue(app.staticTexts["Welcome to Leaf"].waitForExistence(timeout: 5), "the tour shows at launch")
        for page in 2...3 { turnWelcome(to: page, in: app) }
        let mark = app.dialogs.buttons.matching(
            NSPredicate(format: "label == %@ AND value BEGINSWITH %@", "New Note", "Already used")
        ).firstMatch
        XCTAssertTrue(mark.waitForExistence(timeout: 5), "New Note says Show Gallery has its keys")
        app.terminate()
    }

    /// Welcome's step mark stays in the middle of the footer whichever buttons stand beside it, and VoiceOver reads
    /// it; Back's name shows (it was white on its white capsule).
    @MainActor
    func testWelcomeFooterKeepsItsPlace() {
        let app = launchLeaf(arguments: ["-welcomeShown", "NO"])
        XCTAssertTrue(app.staticTexts["Welcome to Leaf"].waitForExistence(timeout: 5), "the tour shows at launch")
        let sheet = app.dialogs.firstMatch
        let mark = sheet.descendants(matching: .any)["welcomeStep"]
        XCTAssertEqual(mark.label, "Step 1 of 6")
        var wrong: [String] = []
        for page in 1...6 {
            if page > 1 { turnWelcome(to: page, in: app) }
            let middle = settled { mark.frame.midX }
            if abs(middle - sheet.frame.midX) > 1 {
                wrong.append("page \(page): at \(middle), the sheet's middle \(sheet.frame.midX)")
            }
            if page == 2 {
                XCTAssertTrue(
                    waitUntil(timeout: 3) { hasInk(app.buttons["welcomeBack"], isMiddleOnly: true) },
                    "Back's name shows")
            }
        }
        XCTAssertEqual(wrong, [])
        app.terminate()
    }

    /// Every Welcome page fits the sheet: Skip and Next stay where the first page has them. The fifth page was taller
    /// than the sheet and pushed them past its edges.
    @MainActor
    func testWelcomePagesFitTheSheet() {
        let app = launchLeaf(arguments: ["-welcomeShown", "NO"])
        XCTAssertTrue(app.staticTexts["Welcome to Leaf"].waitForExistence(timeout: 5), "the tour shows at launch")
        let skip = app.buttons["welcomeSkip"]
        let next = app.buttons["welcomeNext"]
        let first = (skip: skip.frame, next: next.frame)
        var moved: [String] = []
        for page in 2...5 {  // the last page has neither
            turnWelcome(to: page, in: app)
            let frames = settled { [skip.frame, next.frame] }
            if frames != [first.skip, first.next] { moved.append("page \(page): Skip, Next \(frames)") }
        }
        XCTAssertEqual(moved, [], "on the first page: Skip \(first.skip), Next \(first.next)")
        app.terminate()
    }

    /// Welcome's look page offers what Settings does: the accent colour and all five font choices, Choose… opening
    /// the font chooser over the tour.
    @MainActor
    func testWelcomeLookOffersSettingsChoices() {
        let app = launchLeaf(arguments: ["-welcomeShown", "NO"])
        XCTAssertTrue(app.staticTexts["Welcome to Leaf"].waitForExistence(timeout: 5), "the tour shows at launch")
        for page in 2...4 { turnWelcome(to: page, in: app) }
        XCTAssertTrue(app.staticTexts["Make it yours"].exists, "the look page")
        let sheet = app.dialogs.firstMatch
        _ = settled { sheet.buttons["Default"].frame }
        XCTAssertEqual(["Ocean", "Gold", "Mono", "Choose Font"].filter { !sheet.buttons[$0].exists }, [], "missing")
        // In a row beside the name, as in Settings (the owner's report, 2026-12-05): they stood in a column, then
        // under the name.
        XCTAssertEqual(sheet.buttons["Default"].frame.midY, sheet.buttons["Mono"].frame.midY, "the fonts in a row")
        XCTAssertEqual(
            sheet.buttons["Default"].frame.midY, sheet.staticTexts["Font"].frame.midY, accuracy: 4,
            "beside their name")
        // The tour is always opaque, so its transparency setting showed nothing: it lives in Settings alone.
        XCTAssertFalse(sheet.descendants(matching: .any)["Transparency"].exists, "no transparency in the tour")
        sheet.buttons["Choose Font"].click()
        XCTAssertTrue(app.textFields["fontSearchField"].waitForExistence(timeout: 5), "the chooser opens over Welcome")
        app.terminate()
    }

    /// Every page with a picture keeps it in a sheet of the first size (the owner's report, 2026-12-05): the look page
    /// and the keys page left theirs out, short of room. A page that shows its picture has the toolbar, the picture
    /// and a gap above its title.
    @MainActor
    func testWelcomePagesShowTheirPictures() {
        let app = launchLeaf(arguments: ["-welcomeShown", "NO"])
        XCTAssertTrue(app.staticTexts["Welcome to Leaf"].waitForExistence(timeout: 5), "the tour shows at launch")
        let sheet = app.dialogs.firstMatch
        let titles = [
            "Welcome to Leaf", nil, "Shortcuts that work everywhere", "Make it yours", "Inside the sheet",
            "You are all set",
        ]
        var bare: [String] = []
        for (index, title) in titles.enumerated() {
            if index > 0 { turnWelcome(to: index + 1, in: app) }
            guard let title else { continue }
            let text = sheet.staticTexts[title]
            XCTAssertTrue(text.waitForExistence(timeout: 3), title)
            if settled({ text.frame.minY }) - sheet.frame.minY < 44 + 64 + 8 { bare.append(title) }
        }
        XCTAssertEqual(bare, [], "pages without their picture")
        app.terminate()
    }

    /// Welcome's last page shows the notes folder and offers to choose another (the owner's report, 2026-12-05). Not
    /// pressed: it opens a modal panel.
    @MainActor
    func testWelcomeOffersTheNotesFolder() {
        let app = launchLeaf(arguments: ["-welcomeShown", "NO"])
        XCTAssertTrue(app.staticTexts["Welcome to Leaf"].waitForExistence(timeout: 5), "the tour shows at launch")
        for page in 2...6 { turnWelcome(to: page, in: app) }
        let sheet = app.dialogs.firstMatch
        XCTAssertTrue(sheet.buttons["startWritingButton"].exists, "the last page")
        XCTAssertTrue(sheet.buttons["Choose Notes Folder"].exists, "a folder can be chosen")
        let path = sheet.staticTexts.matching(NSPredicate(format: "value ENDSWITH %@", "/notes")).firstMatch
        XCTAssertTrue(path.exists, "the folder in use is named")
        app.terminate()
    }

    // MARK: Backups and failed saves

    /// A backup by hand, a note changed outside, a restore: the backed-up text is back and the newer one waits in the
    /// trash, with a backup made just before the restore.
    @MainActor
    func testARestoreBringsTheBackedUpTextBackAndKeepsTheNewer() throws {
        let backups = folder.appending(path: "backups")
        let app = launchLeaf(arguments: ["-backupFolderPath", backups.path, "-dailyBackups", "YES"])
        let editor = showSheet(in: app)
        editor.typeText("Plan\nfirst version")
        chooseFromStatusMenu("gallery", in: app)
        app.typeKey(",", modifierFlags: .command)  // Settings
        let backUp = app.buttons["backUpNowButton"]
        // Settings are a lazy stack: the backups card exists once it is scrolled into view.
        let settings = app.scrollViews.firstMatch
        XCTAssertTrue(settings.waitForExistence(timeout: 5))
        for _ in 0..<10 where !backUp.exists { settings.scroll(byDeltaX: 0, deltaY: -600) }
        XCTAssertTrue(backUp.waitForExistence(timeout: 5))
        func madeBackups() -> [String] { names(in: backups).filter { $0.hasPrefix("Leaf Backup ") } }
        XCTAssertTrue(waitUntil { madeBackups().count == 1 }, "the daily backup is made at once")
        // The daily one may predate the note's text; one by hand holds it for sure.
        XCTAssertTrue(waitUntil { backUp.isEnabled })
        let seen = Date()
        _ = waitUntil { Date().timeIntervalSince(seen) > 1.1 }  // backups are named to the second
        backUp.click()
        XCTAssertTrue(waitUntil { madeBackups().count == 2 }, "Back Up Now makes another: \(madeBackups())")

        let note = notes.appending(path: "Plan.md")
        let original = try String(contentsOf: note, encoding: .utf8)
        XCTAssertTrue(original.hasSuffix("Plan\nfirst version"))
        try original.replacingOccurrences(of: "first version", with: "changed outside").write(
            to: note, atomically: true, encoding: .utf8)

        let openRestore = app.buttons["openRestoreButton"]
        XCTAssertTrue(waitUntil { openRestore.isEnabled })
        openRestore.click()
        let restoreButtons = app.buttons.matching(identifier: "restoreBackupButton")
        XCTAssertTrue(restoreButtons.firstMatch.waitForExistence(timeout: 5))
        restoreButtons.firstMatch.click()  // the newest: the one made by hand
        app.buttons["confirmRestoreButton"].click()

        XCTAssertTrue(
            waitUntil { savedText(of: note) == original }, "the backed-up text is back")
        let trashed = notes.appending(path: ".trash/Plan.md")
        XCTAssertTrue(
            try String(contentsOf: trashed, encoding: .utf8).hasSuffix("changed outside"),
            "the newer text waits in the trash")
        XCTAssertEqual(madeBackups().count, 3, "a backup was made just before the restore")
        app.terminate()
    }

    /// Quitting with text that could not be saved asks first, and Leaf goes on working while it asks: run inside a
    /// task, the question held the main queue, and a save tried again meanwhile waited for the answer.
    @MainActor
    func testTheQuitQuestionLetsSavesGoOn() throws {
        let app = launchLeaf()
        let editor = showSheet(in: app)
        editor.typeText("Kept")
        XCTAssertTrue(waitUntil { notesText().hasSuffix("Kept") }, "saved: \(noteNames())")
        let file = try XCTUnwrap(noteNames().first.map { notes.appending(path: $0) })
        try FileManager.default.setAttributes([.posixPermissions: 0o555], ofItemAtPath: notes.path)
        let writable: [FileAttributeKey: Any] = [.posixPermissions: 0o755]
        editor.typeText("\nmore")
        let ok = app.sheets.firstMatch.buttons["OK"]
        XCTAssertTrue(ok.waitForExistence(timeout: 10), "the save fails and says so")
        ok.click()

        chooseFromStatusMenu("quit", in: app)
        let quitAnyway = app.dialogs.buttons["Quit Anyway"]  // not its Touch Bar copy
        XCTAssertTrue(quitAnyway.waitForExistence(timeout: 10), "quitting asks")
        try FileManager.default.setAttributes(writable, ofItemAtPath: notes.path)
        XCTAssertTrue(
            waitUntil(timeout: 10) { savedText(of: file).hasSuffix("Kept\nmore") }, "saved while it asks")
        XCTAssertTrue(quitAnyway.exists, "still asking")
        quitAnyway.typeKey(.escape, modifierFlags: [])  // Cancel
        XCTAssertTrue(quitAnyway.waitForNonExistence(timeout: 5))
        chooseFromStatusMenu("quit", in: app)
        XCTAssertTrue(app.wait(for: .notRunning, timeout: 10), "nothing unsaved: it quits without asking")
    }

    /// Sticky Note on a note whose save fails does nothing until the text is saved, then opens it under its title's
    /// name. The command went on once a save tried again went through, unrenamed: the next save renamed the file after
    /// its place was taken, and the window looked for it where it no longer was.
    @MainActor
    func testStickyNoteAfterAFailedSaveOpensTheNote() throws {
        let app = launchLeaf(arguments: ["-testingSettleDelay", "4"])
        let editor = showSheet(in: app)
        editor.typeText("Kept")
        XCTAssertTrue(waitUntil { notesText().hasSuffix("Kept") }, "saved: \(noteNames())")
        try FileManager.default.setAttributes([.posixPermissions: 0o555], ofItemAtPath: notes.path)
        let writable: [FileAttributeKey: Any] = [.posixPermissions: 0o755]
        editor.typeText(" more")
        let ok = app.sheets.firstMatch.buttons["OK"]
        XCTAssertTrue(ok.waitForExistence(timeout: 10), "the save fails and says so")
        ok.click()
        let stickyNote = menuItem("Sticky Note", in: app)

        app.buttons["moreButton"].click()
        stickyNote.click()
        let sticky = app.textViews["stickyEditor"]
        XCTAssertFalse(sticky.waitForExistence(timeout: 2), "its save fails as well")
        try FileManager.default.setAttributes(writable, ofItemAtPath: notes.path)
        XCTAssertFalse(sticky.waitForExistence(timeout: 8), "nothing opens before the text is saved")
        XCTAssertFalse(app.sheets.firstMatch.exists, "and nothing fails")
        XCTAssertEqual(editor.value as? String, "Kept more", "the note stays in the sheet")

        app.buttons["moreButton"].click()
        stickyNote.click()
        XCTAssertTrue(sticky.waitForExistence(timeout: 15), "chosen again once saved, it opens")
        XCTAssertEqual(sticky.value as? String, "Kept more")
        XCTAssertEqual(noteNames(), ["Kept more.md"], "named after its title")
        app.terminate()
    }

    /// A daily backup that fails says so as the sheet opens, naming the folder it could not read, and once a day only:
    /// the next launch fails again without a word (CV-6.2).
    @MainActor
    func testAFailedDailyBackupIsSaidOnceADayAsTheSheetOpens() throws {
        let locked = notes.appending(path: "Locked")
        try FileManager.default.createDirectory(at: locked, withIntermediateDirectories: true)
        try FileManager.default.setAttributes([.posixPermissions: 0o000], ofItemAtPath: locked.path)
        let backups = folder.appending(path: "backups")
        let arguments = ["-backupFolderPath", backups.path, "-dailyBackups", "YES"]
        // The backup makes its folder first, then stops at the locked one at once: the sign it has been tried.
        let isTried = { FileManager.default.fileExists(atPath: backups.path) }

        var app = launchLeaf(arguments: arguments)
        XCTAssertTrue(waitUntil(isTried), "the daily backup is tried as the notes folder opens")
        _ = showSheet(in: app)
        let alert = app.sheets.firstMatch
        XCTAssertTrue(alert.waitForExistence(timeout: 5), "the sheet says the backup failed")
        let naming = NSPredicate(format: "value CONTAINS %@ AND value CONTAINS %@", "No backup was made", "Locked")
        XCTAssertTrue(alert.staticTexts.matching(naming).firstMatch.exists, "it names the folder")
        alert.buttons["OK"].click()
        app.terminate()

        try FileManager.default.removeItem(at: backups)
        app = launchLeaf(resetsSettings: false, arguments: arguments)
        XCTAssertTrue(waitUntil(isTried), "and fails again at the next launch")
        _ = showSheet(in: app)
        XCTAssertFalse(app.sheets.firstMatch.waitForExistence(timeout: 3), "not again the same day")
        // Opened again seconds later, when the failure has surely come in: still nothing.
        chooseFromStatusMenu("toggleSheet", in: app)
        _ = showSheet(in: app)
        XCTAssertFalse(app.sheets.firstMatch.waitForExistence(timeout: 3), "nor at the next opening")
        app.terminate()
    }

    // MARK: One editor at a time

    /// A note pinned into its own window: typing there saves the file, the gallery brings the window forward instead
    /// of opening the note twice, and the window comes back after a relaunch.
    @MainActor
    func testANoteOpensInItsOwnWindowAndComesBack() throws {
        var app = launchLeaf()
        let editor = showSheet(in: app)
        editor.typeText("Pinned")
        startNewNote(in: app, editor)
        editor.typeText("Other")
        chooseFromStatusMenu("gallery", in: app)
        let tiles = app.buttons.matching(identifier: "noteTile")
        XCTAssertTrue(waitUntil { tiles.count == 2 })
        tiles.matching(NSPredicate(format: "label == %@", "Pinned")).firstMatch.rightClick()
        menuItem("Sticky Note", in: app).click()
        let sticky = app.textViews["stickyEditor"]
        XCTAssertTrue(sticky.waitForExistence(timeout: 5))
        sticky.typeText(" note")
        let file = notes.appending(path: "Pinned.md")
        XCTAssertTrue(
            waitUntil { savedText(of: file).hasSuffix("Pinned note") },
            "typing in the window saves the note")

        // The gallery brings the window forward: the sheet does not open the note a second time.
        chooseFromStatusMenu("gallery", in: app)
        let pinned = tiles.matching(NSPredicate(format: "label BEGINSWITH %@", "Pinned")).firstMatch
        XCTAssertTrue(pinned.waitForExistence(timeout: 5), "the gallery lists the note again")  // it reloads first
        pinned.click()
        XCTAssertTrue(waitUntil { hasKeyboard(sticky) }, "the window comes forward")
        XCTAssertFalse(app.textViews["noteEditor"].waitForExistence(timeout: 1), "the sheet does not open the note")
        XCTAssertEqual(tiles.count, 2, "it stays in the gallery")
        XCTAssertTrue(sticky.exists, "and the window stays open")
        app.terminate()

        app = launchLeaf(resetsSettings: false)
        XCTAssertTrue(app.textViews["stickyEditor"].waitForExistence(timeout: 10), "the window is back")
        XCTAssertTrue((app.textViews["stickyEditor"].value as? String)?.hasSuffix("Pinned note") == true)
        app.buttons["closeStickyButton"].click()
        XCTAssertTrue(app.textViews["stickyEditor"].waitForNonExistence(timeout: 5), "the close button closes it")
        app.terminate()
    }

    /// Archived from the gallery, a note in its own window goes with its new title: the window closes first and renames
    /// the file, which the gallery then missed.
    @MainActor
    func testANoteInItsOwnWindowIsArchivedFromTheGallery() {
        let app = launchLeaf()
        let editor = showSheet(in: app)
        editor.typeText("Pinned")
        startNewNote(in: app, editor)
        editor.typeText("Other")
        chooseFromStatusMenu("gallery", in: app)
        let tiles = app.buttons.matching(identifier: "noteTile")
        XCTAssertTrue(waitUntil { tiles.count == 2 })
        let pinned = tiles.matching(NSPredicate(format: "label BEGINSWITH %@", "Pinned")).firstMatch
        pinned.rightClick()
        menuItem("Sticky Note", in: app).click()
        let sticky = app.textViews["stickyEditor"]
        XCTAssertTrue(sticky.waitForExistence(timeout: 5))
        sticky.typeText(" note")

        chooseFromStatusMenu("gallery", in: app)
        XCTAssertTrue(pinned.waitForExistence(timeout: 5))
        pinned.rightClick()
        menuItem("Archive", in: app).click()
        XCTAssertTrue(sticky.waitForNonExistence(timeout: 5), "its window closes")
        XCTAssertTrue(waitUntil { noteNames() == ["Other.md"] }, "notes: \(noteNames())")
        let archive = notes.appending(path: "Archive")
        XCTAssertTrue(names(in: archive).contains { $0.hasPrefix("Pinned note ") }, "archive: \(names(in: archive))")
        app.terminate()
    }

    @MainActor
    func testAChangeMadeOutsideShowsUpAndLaterTypingNeedsNoConflictCopy() throws {
        let app = launchLeaf()
        let editor = showSheet(in: app)
        editor.typeText("Plan\none\ntwo")
        XCTAssertTrue(waitUntil { notesText().hasSuffix("two") }, "the note is saved")

        // Another app or Mac edits the file.
        let file = notes.appending(path: "\(try XCTUnwrap(noteNames().first))")
        let onDisk = try String(contentsOf: file, encoding: .utf8)
        try onDisk.replacingOccurrences(of: "two", with: "two (outside)").write(
            to: file, atomically: true, encoding: .utf8)
        XCTAssertTrue(
            waitUntil { (editor.value as? String) == "Plan\none\ntwo (outside)" }, "\(editor.value ?? "")")

        editor.typeKey(.downArrow, modifierFlags: .command)
        editor.typeText("\nthree")
        XCTAssertTrue(waitUntil { notesText().hasSuffix("two (outside)\nthree") }, "typing goes on after it")
        XCTAssertEqual(noteNames().count, 1, "no conflict copy")
        app.terminate()
    }

    /// A pin from the gallery of a note still opening into the sheet waits for it to show. Changed beside it, the file
    /// took an edit made elsewhere as the base while the sheet showed the older text, and the sheet's next save went
    /// over that edit.
    @MainActor
    func testAPinOfANoteStillOpeningKeepsAnEditMadeElsewhere() throws {
        let app = launchLeaf(arguments: ["-testingOpenDelay", "6"])
        let editor = showSheet(in: app)
        editor.typeText("First\none")
        startNewNote(in: app, editor)
        editor.typeText("Second")
        chooseFromStatusMenu("gallery", in: app)
        let tiles = app.buttons.matching(identifier: "noteTile")
        XCTAssertTrue(waitUntil { tiles.count == 2 }, "tiles: \(tiles.count)")
        let first = tiles.matching(NSPredicate(format: "label BEGINSWITH %@", "First")).firstMatch

        first.click()  // it opens, slowly
        // Another Mac edits the file while it opens, then the note is pinned from the gallery.
        let file = notes.appending(path: "First.md")
        let onDisk = try String(contentsOf: file, encoding: .utf8)
        try onDisk.replacingOccurrences(of: "\none", with: "\none (outside)").write(
            to: file, atomically: true, encoding: .utf8)
        first.rightClick()
        let pin = menuItem("Pin", in: app)
        XCTAssertTrue(pin.waitForExistence(timeout: 5))
        pin.click()

        XCTAssertTrue(
            waitUntil { editor.exists && (editor.value as? String) == "First\none (outside)" },
            "the note shows, with the edit made elsewhere merged in by the pin")
        editor.typeKey(.downArrow, modifierFlags: .command)
        editor.typeText("\ntwo")
        XCTAssertTrue(
            waitUntil { savedText(of: file).hasSuffix("one (outside)\ntwo") },
            "the edit made elsewhere stays: \(notesText())")
        XCTAssertTrue(try String(contentsOf: file, encoding: .utf8).contains("pinned: true"), "and so does the pin")
        app.terminate()
    }

    /// A note chosen for its own window while it still opens into the sheet ends in the window only, once the sheet has
    /// shown it (one reader at a time). Open in both, the two editors had one base between them: either one's next save
    /// could go over the other's text.
    @MainActor
    func testANoteOpenedInAWindowWhileItOpensIntoTheSheetStaysThere() {
        let app = launchLeaf(arguments: ["-testingOpenDelay", "6"])
        let editor = showSheet(in: app)
        editor.typeText("Windowed")
        startNewNote(in: app, editor)
        editor.typeText("Other")
        chooseFromStatusMenu("gallery", in: app)
        let tiles = app.buttons.matching(identifier: "noteTile")
        XCTAssertTrue(waitUntil { tiles.count == 2 })
        let windowed = tiles.matching(NSPredicate(format: "label == %@", "Windowed")).firstMatch

        windowed.click()  // it opens into the sheet, slowly
        windowed.rightClick()
        menuItem("Sticky Note", in: app).click()
        let sticky = app.textViews["stickyEditor"]
        XCTAssertTrue(sticky.waitForExistence(timeout: 15), "it opens in its own window")
        XCTAssertFalse(
            waitUntil(timeout: 6) { editor.exists && (editor.value as? String) == "Windowed" },
            "the sheet does not open the note as well")
        XCTAssertTrue(sticky.exists, "the window stays")
        app.terminate()
    }

    /// Open in the Sheet opens the note there only once its window has closed, saved: a note is open in one place only.
    /// Opened beside a window still closing, a key typed there whose save then failed kept the window open, unknown to
    /// the sheet, with one base between two editors: either one's next save could go over the other's text.
    @MainActor
    func testOpenInTheSheetWaitsForTheWindowToClose() {
        let app = launchLeaf(arguments: ["-testingCloseDelay", "4"])
        let editor = showSheet(in: app)
        editor.typeText("Windowed")
        startNewNote(in: app, editor)
        editor.typeText("Other")
        chooseFromStatusMenu("gallery", in: app)
        let tiles = app.buttons.matching(identifier: "noteTile")
        XCTAssertTrue(waitUntil { tiles.count == 2 })
        tiles.matching(NSPredicate(format: "label == %@", "Windowed")).firstMatch.rightClick()
        menuItem("Sticky Note", in: app).click()
        let sticky = app.textViews["stickyEditor"]
        XCTAssertTrue(sticky.waitForExistence(timeout: 5))

        app.buttons.matching(NSPredicate(format: "label == %@", "Open in the Sheet")).firstMatch.click()
        func sheetShowsTheNote() -> Bool { editor.exists && (editor.value as? String)?.hasPrefix("Windowed") == true }
        XCTAssertTrue(waitUntil { sheetShowsTheNote() }, "the sheet shows the note")
        XCTAssertFalse(sticky.exists, "only once the window has closed")
        app.terminate()
    }

    /// Open in the Sheet pressed again while the window closed read the note into the sheet a second time: what was
    /// typed in the sheet before that read showed was saved, then left the view, and the next save went over it.
    @MainActor
    func testOpenInTheSheetPressedTwiceKeepsWhatIsTyped() {
        let app = launchLeaf(arguments: ["-testingCloseDelay", "4", "-testingOpenDelay", "4"])
        let editor = showSheet(in: app)
        editor.typeText("Windowed")
        startNewNote(in: app, editor)
        editor.typeText("Other")
        chooseFromStatusMenu("gallery", in: app)
        let tiles = app.buttons.matching(identifier: "noteTile")
        XCTAssertTrue(waitUntil { tiles.count == 2 })
        tiles.matching(NSPredicate(format: "label == %@", "Windowed")).firstMatch.rightClick()
        menuItem("Sticky Note", in: app).click()
        let sticky = app.textViews["stickyEditor"]
        XCTAssertTrue(sticky.waitForExistence(timeout: 5))

        let openInSheet = app.buttons.matching(NSPredicate(format: "label == %@", "Open in the Sheet")).firstMatch
        openInSheet.click()
        XCTAssertFalse(sticky.waitForNonExistence(timeout: 3), "the window is still closing")
        openInSheet.click()
        XCTAssertTrue(
            waitUntil(timeout: 15) { editor.exists && (editor.value as? String) == "Windowed" }, "the sheet shows it")
        editor.typeText("\nkept")
        XCTAssertTrue(waitUntil { editor.value as? String == "Windowed\nkept" })
        XCTAssertFalse(
            waitUntil(timeout: 5) { editor.value as? String != "Windowed\nkept" }, "no second read takes its place")
        editor.typeKey(.downArrow, modifierFlags: .command)
        editor.typeText("\nmore")
        let file = notes.appending(path: "Windowed.md")
        XCTAssertTrue(
            waitUntil { savedText(of: file).hasSuffix("more") },
            "saved: \(notesText())")
        XCTAssertTrue(
            savedText(of: file).hasSuffix("Windowed\nkept\nmore"),
            "what was typed stays: \(notesText())")
        app.terminate()
    }

    /// A pin from the gallery reads the note, then writes it. An open of the same note in between read it too, and
    /// showed it unpinned over the pinned file: the sheet's next save took the pin away.
    @MainActor
    func testAPinMadeAsTheNoteOpensStays() throws {
        let app = launchLeaf(arguments: ["-testingChangeDelay", "4"])
        let editor = showSheet(in: app)
        let file = notes.appending(path: "Pinned later.md")
        try "Pinned later\none".write(to: file, atomically: true, encoding: .utf8)
        try "Other".write(to: notes.appending(path: "Other.md"), atomically: true, encoding: .utf8)
        chooseFromStatusMenu("gallery", in: app)
        let tiles = app.buttons.matching(identifier: "noteTile")
        XCTAssertTrue(waitUntil { tiles.count == 2 }, "tiles: \(tiles.count)")
        let tile = tiles.matching(NSPredicate(format: "label BEGINSWITH %@", "Pinned later")).firstMatch
        tile.rightClick()
        let menuItems = app.buttons.matching(identifier: "noteMenuItem")
        XCTAssertTrue(menuItems.firstMatch.waitForExistence(timeout: 5))
        menuItem("Pin", in: app).click()
        tile.click()  // opens it while the pin is written

        XCTAssertTrue(
            waitUntil(timeout: 15) { editor.exists && (editor.value as? String) == "Pinned later\none" },
            "the sheet shows the note")
        editor.typeKey(.downArrow, modifierFlags: .command)
        editor.typeText("\ntwo")
        XCTAssertTrue(
            waitUntil { savedText(of: file).hasSuffix("one\ntwo") },
            "saved: \(notesText())")
        XCTAssertTrue(
            savedText(of: file).contains("pinned: true"),
            "the pin stays: \(notesText())")
        app.terminate()
    }

    /// With the notes folder chosen through a link, a pin made in the gallery on the sheet's own note stays. It
    /// took the note's listed path (the real one) for another note's than the sheet's (through the link), and wrote the
    /// pin beside the editor, whose next save could go over it.
    @MainActor
    func testAPinOfTheSheetsNoteStaysInALinkedNotesFolder() throws {
        try FileManager.default.createDirectory(at: notes, withIntermediateDirectories: true)
        let link = folder.appending(path: "Notes link")
        try FileManager.default.createSymbolicLink(at: link, withDestinationURL: notes)
        let app = launchLeaf(notesFolder: link)
        let editor = showSheet(in: app)
        editor.typeText("Pinned\none")
        XCTAssertTrue(waitUntil { notesText().hasSuffix("Pinned\none") }, "saved: \(noteNames())")
        chooseFromStatusMenu("gallery", in: app)
        let tile = app.buttons.matching(identifier: "noteTile").firstMatch
        XCTAssertTrue(tile.waitForExistence(timeout: 5))
        tile.rightClick()
        let menuItems = app.buttons.matching(identifier: "noteMenuItem")
        XCTAssertTrue(menuItems.firstMatch.waitForExistence(timeout: 5))
        menuItem("Pin", in: app).click()
        XCTAssertTrue(waitUntil { notesText().contains("pinned: true") }, "pinned: \(notesText())")
        tile.click()

        XCTAssertTrue(waitUntil { editor.exists && (editor.value as? String) == "Pinned\none" }, "the sheet shows it")
        editor.typeKey(.downArrow, modifierFlags: .command)
        editor.typeText("\ntwo")
        XCTAssertTrue(waitUntil { notesText().hasSuffix("one\ntwo") }, "saved: \(notesText())")
        XCTAssertTrue(notesText().contains("pinned: true"), "the pin stays: \(notesText())")
        XCTAssertEqual(noteNames().count, 1, "no conflict copy: \(noteNames())")
        app.terminate()
    }

    /// A note is read for one editor at a time. Sticky Note chosen while the note still opened into the sheet read it
    /// a second time, after the sheet showed it: an edit made elsewhere in between became the base under the sheet's
    /// older text, and the sheet's next save went over it.
    @MainActor
    func testANoteReadForAWindowAsTheSheetShowsItKeepsAnEditMadeElsewhere() throws {
        try checkOneReaderAtATime(frontmatter: "---\nid: \(UUID().uuidString)\n---\n")
    }

    /// The same with a file that has no id, which takes a new one at every read: it opened in the sheet and in a
    /// window.
    @MainActor
    func testANoteWithNoIDOpensInOnePlaceOnly() throws {
        try checkOneReaderAtATime(frontmatter: "")
    }

    /// Opens a note into the sheet, slowly, chooses Sticky Note on it meanwhile, and edits its file as the sheet shows
    /// it: one editor ends up with the note, the edit made elsewhere in view, and keeps it when it saves.
    @MainActor
    private func checkOneReaderAtATime(frontmatter: String) throws {
        let app = launchLeaf(arguments: [
            "-testingOpenDelay", "3", "-testingWindowReadDelay", "8", "-testingReloadDelay", "12",
        ])
        let editor = showSheet(in: app)
        let file = notes.appending(path: "Shared.md")
        try (frontmatter + "Shared\none").write(to: file, atomically: true, encoding: .utf8)
        try "Other".write(to: notes.appending(path: "Other.md"), atomically: true, encoding: .utf8)
        chooseFromStatusMenu("gallery", in: app)
        let tiles = app.buttons.matching(identifier: "noteTile")
        XCTAssertTrue(waitUntil { tiles.count == 2 }, "tiles: \(tiles.count)")
        let shared = tiles.matching(NSPredicate(format: "label BEGINSWITH %@", "Shared")).firstMatch

        shared.click()  // it opens into the sheet, slowly
        shared.rightClick()
        menuItem("Sticky Note", in: app).click()
        XCTAssertTrue(
            waitUntil(timeout: 7) { editor.exists && ["", "Shared\none"].contains(editor.value as? String) },
            "the sheet has shown the note; a window's read of it is still to come")
        try String(contentsOf: file, encoding: .utf8).replacingOccurrences(of: "\none", with: "\none (outside)")
            .write(to: file, atomically: true, encoding: .utf8)

        let sticky = app.textViews["stickyEditor"]
        func showsTheEdit(_ view: XCUIElement) -> Bool {
            view.exists && (view.value as? String) == "Shared\none (outside)"
        }
        XCTAssertTrue(
            waitUntil(timeout: 25) { showsTheEdit(sticky) || showsTheEdit(editor) },
            "the note shows, with the edit made elsewhere")
        let isInWindow = showsTheEdit(sticky)
        let shown = isInWindow ? sticky : editor
        shown.typeKey(.downArrow, modifierFlags: .command)
        shown.typeText("\ntwo")
        XCTAssertTrue(
            waitUntil { savedText(of: file).hasSuffix("one (outside)\ntwo") },
            "the edit made elsewhere stays: \(notesText())")
        if isInWindow {  // the sheet hides as the window comes forward: it is brought back to look
            if !editor.exists { chooseFromStatusMenu("toggleSheet", in: app) }
            XCTAssertTrue(editor.waitForExistence(timeout: 5))
            XCTAssertFalse(
                (editor.value as? String)?.hasPrefix("Shared") == true, "the sheet does not show the note as well")
        }
        app.terminate()
    }

    // MARK: Encrypted notes

    /// Encrypt… in the More menu seals the note under a typed password; the note locks as the sheet hides, and only
    /// its password opens it again (ADR-0018). Testing runs keep no password, so Touch ID never asks.
    @MainActor
    func testAnEncryptedNoteLocksAsTheSheetHidesAndItsPasswordOpensIt() {
        let app = launchLeaf()
        let editor = showSheet(in: app)
        editor.typeText("Diary\nsecret words")
        app.buttons["moreButton"].click()
        let encrypt = menuItem("Encrypt…", in: app)
        XCTAssertTrue(encrypt.waitForExistence(timeout: 5), "the More menu offers it")
        encrypt.click()
        let password = app.secureTextFields["encryptPasswordField"]
        XCTAssertTrue(password.waitForExistence(timeout: 5), "the card asks for a password")
        let plain = "The title stays unencrypted."  // the pictures are sealed too (ADR-0020)
        XCTAssertTrue(
            app.staticTexts.matching(NSPredicate(format: "label == %@ OR value == %@", plain, plain)).firstMatch.exists,
            "the card says what stays plain")
        password.click()
        password.typeText("pw1")
        let verify = app.secureTextFields["encryptVerifyField"]
        verify.click()
        verify.typeText("pw1")
        app.buttons["encryptButton"].click()
        XCTAssertTrue(
            waitUntil {
                notesText().contains("BEGIN LEAF ENCRYPTED NOTE") && !notesText().contains("secret")
            },
            "the file holds only the sealed text")
        XCTAssertEqual(editor.value as? String, "Diary\nsecret words", "it stays open while the sheet is up")

        editor.typeKey(.escape, modifierFlags: [])
        XCTAssertTrue(editor.waitForNonExistence(timeout: 5))
        chooseFromStatusMenu("toggleSheet", in: app)
        let field = app.secureTextFields["unlockPasswordField"]
        XCTAssertTrue(field.waitForExistence(timeout: 5), "it locked as the sheet hid")
        XCTAssertFalse(app.textViews["noteEditor"].exists)
        XCTAssertTrue(waitUntil { noteNames() == ["Diary.md"] }, "named after its title: \(noteNames())")
        field.click()
        field.typeText("wrong\r")
        XCTAssertTrue(app.staticTexts["Wrong password."].waitForExistence(timeout: 5))
        field.typeKey("a", modifierFlags: .command)
        field.typeText("pw1\r")
        let reopened = app.textViews["noteEditor"]
        XCTAssertTrue(reopened.waitForExistence(timeout: 5), "its password opens it")
        XCTAssertEqual(reopened.value as? String, "Diary\nsecret words")
        app.terminate()
    }

    /// A sealed note whose block is damaged says so under its lock: it had nothing to press and no word why.
    @MainActor
    func testADamagedEncryptedNoteSaysSo() throws {
        try FileManager.default.createDirectory(at: notes, withIntermediateDirectories: true)
        let damaged = "-----BEGIN LEAF ENCRYPTED NOTE-----\nAgA=\n-----END LEAF ENCRYPTED NOTE-----\n"  // no opening
        try damaged.write(to: notes.appending(path: "Broken.md"), atomically: true, encoding: .utf8)
        let app = launchLeaf()
        _ = showSheet(in: app)
        chooseFromStatusMenu("gallery", in: app)
        let tile = app.buttons.matching(identifier: "noteTile").firstMatch
        XCTAssertTrue(tile.waitForExistence(timeout: 5))
        tile.click()
        let saying = NSPredicate(format: "label CONTAINS %@ OR value CONTAINS %@", "is damaged", "is damaged")
        XCTAssertTrue(app.staticTexts.matching(saying).firstMatch.waitForExistence(timeout: 5), "the lock says why")
        XCTAssertFalse(app.textViews["noteEditor"].exists)
        app.terminate()
    }

    /// A note sealed for a password and for Touch ID on another Mac opens here with its password, and the lock does not
    /// say it opens only on that Mac. (A testing run takes every Touch ID opening as another Mac's.)
    @MainActor
    func testANoteForBothWaysFromAnotherMacOpensWithItsPassword() throws {
        try FileManager.default.createDirectory(at: notes, withIntermediateDirectories: true)
        try (Self.sealedForBothWays.joined(separator: "\n") + "\n").write(
            to: notes.appending(path: "Both.md"), atomically: true, encoding: .utf8)
        let app = launchLeaf()
        _ = showSheet(in: app)
        chooseFromStatusMenu("gallery", in: app)
        let tile = app.buttons.matching(identifier: "noteTile").firstMatch
        XCTAssertTrue(tile.waitForExistence(timeout: 5))
        tile.click()
        let field = app.secureTextFields["unlockPasswordField"]
        XCTAssertTrue(field.waitForExistence(timeout: 5), "the lock asks for the password")
        let elsewhere = NSPredicate(
            format: "label CONTAINS %@ OR value CONTAINS %@", "only on the Mac", "only on the Mac")
        XCTAssertFalse(app.staticTexts.matching(elsewhere).firstMatch.exists, "it opens here too")
        field.click()
        field.typeText("pw1\r")
        let editor = app.textViews["noteEditor"]
        XCTAssertTrue(editor.waitForExistence(timeout: 5), "its password opens it")
        XCTAssertEqual(editor.value as? String, "Both\nsecret words")
        app.terminate()
    }

    /// The right password over a body changed after sealing (a byte a sync flipped) says the note is damaged: it said
    /// "Wrong password.", and the person could think the password forgotten.
    @MainActor
    func testTheRightPasswordOverADamagedNoteSaysItIsDamaged() throws {
        try FileManager.default.createDirectory(at: notes, withIntermediateDirectories: true)
        var damaged = Self.sealedForBothWays
        damaged[damaged.count - 2] = "hv1vFT4="  // a byte of the body's tag; the openings stay as they were
        try (damaged.joined(separator: "\n") + "\n").write(
            to: notes.appending(path: "Both.md"), atomically: true, encoding: .utf8)
        let app = launchLeaf()
        _ = showSheet(in: app)
        chooseFromStatusMenu("gallery", in: app)
        let tile = app.buttons.matching(identifier: "noteTile").firstMatch
        XCTAssertTrue(tile.waitForExistence(timeout: 5))
        tile.click()
        let field = app.secureTextFields["unlockPasswordField"]
        XCTAssertTrue(field.waitForExistence(timeout: 5), "only the body is damaged: the lock asks for the password")
        field.click()
        field.typeText("pw1\r")
        let saying = NSPredicate(format: "label CONTAINS %@ OR value CONTAINS %@", "is damaged", "is damaged")
        XCTAssertTrue(app.staticTexts.matching(saying).firstMatch.waitForExistence(timeout: 5), "the lock says why")
        XCTAssertFalse(app.staticTexts["Wrong password."].exists)
        XCTAssertFalse(app.textViews["noteEditor"].exists)
        app.terminate()
    }

    /// A good version that arrives while the right password is tried over a damaged one gets a lock of its own: the
    /// old try's "damaged" hid the field over a note that opens.
    @MainActor
    func testADamagedVersionReplacedDuringAnUnlockDoesNotHideTheNewLock() throws {
        try FileManager.default.createDirectory(at: notes, withIntermediateDirectories: true)
        let file = notes.appending(path: "Both.md")
        var damaged = Self.sealedForBothWays
        damaged[damaged.count - 2] = "hv1vFT4="  // a byte of the body's tag
        try (damaged.joined(separator: "\n") + "\n").write(to: file, atomically: true, encoding: .utf8)
        let app = launchLeaf(arguments: ["-testingPasswordDelay", "8"])
        _ = showSheet(in: app)
        chooseFromStatusMenu("gallery", in: app)
        let tile = app.buttons.matching(identifier: "noteTile").firstMatch
        XCTAssertTrue(tile.waitForExistence(timeout: 5))
        tile.click()
        let field = app.secureTextFields["unlockPasswordField"]
        XCTAssertTrue(field.waitForExistence(timeout: 5))
        field.click()
        field.typeText("pw1\r")
        try (Self.sealedForBothWays.joined(separator: "\n") + "\n").write(to: file, atomically: true, encoding: .utf8)
        let saying = NSPredicate(format: "label CONTAINS %@ OR value CONTAINS %@", "is damaged", "is damaged")
        // The old try ends about 8 s after Return; with the bug it says "damaged" then.
        XCTAssertFalse(
            app.staticTexts.matching(saying).firstMatch.waitForExistence(timeout: 15), "the new version opens")
        XCTAssertTrue(field.exists)
        field.click()
        field.typeKey("a", modifierFlags: .command)
        field.typeText("pw1\r")
        let editor = app.textViews["noteEditor"]
        XCTAssertTrue(editor.waitForExistence(timeout: 20), "its password opens it")
        XCTAssertEqual(editor.value as? String, "Both\nsecret words")
        app.terminate()
    }

    /// An unlock still running as the sheet hides leaves the note locked: it locks as the sheet hides, and a password
    /// tried meanwhile must not open it behind the hidden sheet (ADR-0018).
    @MainActor
    func testAnUnlockStillRunningAsTheSheetHidesLeavesTheNoteLocked() {
        let app = launchLeaf(arguments: ["-testingPasswordDelay", "8"])
        let editor = showSheet(in: app)
        editor.typeText("Diary\nsecret words")
        encryptNote(in: app)
        XCTAssertTrue(waitUntil { notesText().contains("BEGIN LEAF ENCRYPTED NOTE") })

        editor.typeKey(.escape, modifierFlags: [])
        XCTAssertTrue(editor.waitForNonExistence(timeout: 5))
        chooseFromStatusMenu("toggleSheet", in: app)
        let field = app.secureTextFields["unlockPasswordField"]
        XCTAssertTrue(field.waitForExistence(timeout: 5), "it locked as the sheet hid")
        field.click()
        field.typeText("pw1\r")
        field.typeKey(.escape, modifierFlags: [])  // hidden while the password is tried
        XCTAssertTrue(field.waitForNonExistence(timeout: 5), "the sheet hid")
        XCTAssertFalse(app.textViews["noteEditor"].waitForExistence(timeout: 10), "nothing opens behind it")
        chooseFromStatusMenu("toggleSheet", in: app)
        XCTAssertTrue(field.waitForExistence(timeout: 5), "shown again, the note is still locked")
        XCTAssertFalse(app.textViews["noteEditor"].exists)
        app.terminate()
    }

    /// A note with only a password shows its field at once, and nothing else: no Touch ID button, and its hint only
    /// after a wrong password (ADR-0019).
    @MainActor
    func testAHintShowsOnlyAfterAWrongPassword() {
        let app = launchLeaf()
        let editor = showSheet(in: app)
        editor.typeText("Diary\nsecret words")
        app.buttons["moreButton"].click()
        menuItem("Encrypt…", in: app).click()
        let password = app.secureTextFields["encryptPasswordField"]
        XCTAssertTrue(password.waitForExistence(timeout: 5))
        XCTAssertEqual(password.value as? String ?? "", "", "nothing filled in from before")
        password.click()
        password.typeText("pw1")
        password.typeKey(.tab, modifierFlags: [])  // Tab goes from field to field, never to the note under the card
        app.secureTextFields["encryptVerifyField"].typeText("pw1")
        app.typeKey(.tab, modifierFlags: [])
        app.textFields["encryptHintField"].typeText("first pet")
        app.buttons["encryptButton"].click()
        XCTAssertTrue(waitUntil { notesText().contains("BEGIN LEAF ENCRYPTED NOTE") })

        editor.typeKey(.escape, modifierFlags: [])
        XCTAssertTrue(editor.waitForNonExistence(timeout: 5))
        chooseFromStatusMenu("toggleSheet", in: app)
        let field = app.secureTextFields["unlockPasswordField"]
        XCTAssertTrue(field.waitForExistence(timeout: 5), "a password-only note shows its field at once")
        XCTAssertFalse(app.buttons["unlockWithTouchIDButton"].exists, "Touch ID cannot open it")
        XCTAssertFalse(app.staticTexts["Hint: first pet"].exists, "no hint before a wrong password")
        field.click()
        field.typeText("nope\r")
        XCTAssertTrue(app.staticTexts["Wrong password."].waitForExistence(timeout: 5))
        XCTAssertTrue(app.staticTexts["Hint: first pet"].waitForExistence(timeout: 5), "the hint after a wrong one")
        field.typeKey("a", modifierFlags: .command)
        field.typeText("pw1\r")
        let reopened = app.textViews["noteEditor"]
        XCTAssertTrue(reopened.waitForExistence(timeout: 5), "its password opens it")
        XCTAssertEqual(reopened.value as? String, "Diary\nsecret words")
        app.terminate()
    }

    /// Change Password… in the More menu seals the note for a new password and hint: the old one opens it no more
    /// (ADR-0019).
    @MainActor
    func testChangingThePasswordLocksOutTheOldOne() {
        let app = launchLeaf()
        let editor = showSheet(in: app)
        editor.typeText("Diary\nsecret words")
        let password = encryptNote(in: app)
        XCTAssertTrue(waitUntil { notesText().contains("BEGIN LEAF ENCRYPTED NOTE") })
        XCTAssertTrue(password.waitForNonExistence(timeout: 5), "the card closed")

        app.buttons["moreButton"].click()
        let change = menuItem("Change Password…", in: app)
        XCTAssertTrue(change.waitForExistence(timeout: 5), "the More menu offers it for a note with a password")
        change.click()
        XCTAssertTrue(password.waitForExistence(timeout: 5), "the card asks for the new password")
        XCTAssertEqual(password.value as? String ?? "", "", "nothing filled in")
        password.click()
        password.typeText("pw2")
        let verify = app.secureTextFields["encryptVerifyField"]
        verify.click()
        verify.typeText("pw2")
        let hint = app.textFields["encryptHintField"]
        hint.click()
        hint.typeText("new hint")
        let before = notesText()
        app.buttons["changePasswordButton"].click()
        XCTAssertTrue(waitUntil { notesText() != before }, "the note was written again")
        XCTAssertTrue(password.waitForNonExistence(timeout: 5), "the card closed")

        editor.typeKey(.escape, modifierFlags: [])
        XCTAssertTrue(editor.waitForNonExistence(timeout: 5))
        chooseFromStatusMenu("toggleSheet", in: app)
        let field = app.secureTextFields["unlockPasswordField"]
        XCTAssertTrue(field.waitForExistence(timeout: 5), "it locked as the sheet hid")
        field.click()
        field.typeText("pw1\r")
        XCTAssertTrue(
            app.staticTexts["Wrong password."].waitForExistence(timeout: 5), "the old password opens it no more")
        XCTAssertTrue(app.staticTexts["Hint: new hint"].waitForExistence(timeout: 5))
        field.typeKey("a", modifierFlags: .command)
        field.typeText("pw2\r")
        let reopened = app.textViews["noteEditor"]
        XCTAssertTrue(reopened.waitForExistence(timeout: 5), "the new password opens it")
        XCTAssertEqual(reopened.value as? String, "Diary\nsecret words")
        app.terminate()
    }

    /// A password change still running as the sheet hides is written all the same, and the note locks after it: the
    /// new password opens it (ADR-0019).
    @MainActor
    func testAPasswordChangeRunningAsTheSheetHidesIsStillWritten() {
        let app = launchLeaf(arguments: ["-testingPasswordDelay", "4"])
        let editor = showSheet(in: app)
        editor.typeText("Diary\nsecret words")
        let password = encryptNote(in: app)
        XCTAssertTrue(waitUntil { notesText().contains("BEGIN LEAF ENCRYPTED NOTE") })
        XCTAssertTrue(password.waitForNonExistence(timeout: 5), "the card closed")

        app.buttons["moreButton"].click()
        menuItem("Change Password…", in: app).click()
        XCTAssertTrue(password.waitForExistence(timeout: 5))
        password.click()
        password.typeText("pw2")
        let verify = app.secureTextFields["encryptVerifyField"]
        verify.click()
        verify.typeText("pw2")
        let before = notesText()
        app.buttons["changePasswordButton"].click()
        app.typeKey(.escape, modifierFlags: [])  // the card closes; the change goes on
        XCTAssertTrue(password.waitForNonExistence(timeout: 3), "the card closed")
        app.typeKey(.escape, modifierFlags: [])  // hidden while the new password is made
        XCTAssertTrue(editor.waitForNonExistence(timeout: 3), "the sheet hid")
        XCTAssertTrue(waitUntil(timeout: 15) { notesText() != before }, "the change was written all the same")

        chooseFromStatusMenu("toggleSheet", in: app)
        let field = app.secureTextFields["unlockPasswordField"]
        XCTAssertTrue(field.waitForExistence(timeout: 5), "it locked once the change was written")
        field.click()
        field.typeText("pw2\r")
        XCTAssertTrue(app.textViews["noteEditor"].waitForExistence(timeout: 15), "the new password opens it")
        app.terminate()
    }

    /// Encrypt seals the pictures a note shows and removes their plain originals for good (ADR-0020).
    @MainActor
    func testEncryptingSealsThePicturesAndRemovesTheOriginals() throws {
        _ = try writePhotoNote()
        let app = launchLeaf()
        let editor = encryptPhoto(in: app)
        XCTAssertTrue(
            waitUntil { holdsOneSealedCopy() },
            "one sealed copy and no original: \(attachmentNames())")
        let file = try String(contentsOf: notes.appending(path: "Photo.md"), encoding: .utf8)
        XCTAssertFalse(file.contains("teal"), "the note names no plain picture")
        XCTAssertTrue((editor.value as? String)?.contains(".leafpic#key=") == true, "\(editor.value ?? "")")
        app.terminate()
    }

    /// Remove Encryption writes the picture back under its own name and removes the sealed copy.
    @MainActor
    func testRemovingEncryptionBringsThePictureBack() throws {
        let png = try writePhotoNote()
        let app = launchLeaf()
        let editor = encryptPhoto(in: app)
        removeEncryption(in: app)
        let teal = notes.appending(path: "attachments/teal.png")
        XCTAssertTrue(
            waitUntil { attachmentNames() == ["teal.png"] && savedData(of: teal) == png },
            "the picture is back with its bytes, and no sealed copy is left: \(attachmentNames())")
        XCTAssertTrue(
            waitUntil { savedText(of: notes.appending(path: "Photo.md")).contains("![](attachments/teal.png)") },
            "the note links it again")
        XCTAssertEqual(editor.value as? String, "Photo\n![](attachments/teal.png)")
        app.terminate()
    }

    /// A Remove Encryption whose note cannot be journaled leaves no readable picture behind: nothing can bring the
    /// plain text back, so the pictures it wrote back plain go again.
    @MainActor
    func testARemoveEncryptionThatFailsLeavesNoPlainPicture() throws {
        _ = try writePhotoNote()
        let app = launchLeaf()
        _ = encryptPhoto(in: app)
        let recovery = folder.appending(path: "recovery")
        try FileManager.default.setAttributes([.posixPermissions: 0o555], ofItemAtPath: recovery.path)
        removeEncryption(in: app)
        let alert = app.sheets.firstMatch
        XCTAssertTrue(alert.waitForExistence(timeout: 10), "Leaf says it could not")
        XCTAssertFalse(alert.staticTexts.matching(Self.writtenBack).firstMatch.exists, "nothing was left plain")
        XCTAssertTrue(holdsOneSealedCopy(), "\(attachmentNames())")
        alert.buttons["OK"].click()
        app.terminate()
    }

    /// When the note's plain text waits in the journal, the pictures written back stay with it, and Leaf says they are
    /// plain files now.
    @MainActor
    func testARemoveEncryptionThatFailsSaysThePicturesWereWrittenBack() throws {
        _ = try writePhotoNote()
        let app = launchLeaf()
        _ = encryptPhoto(in: app)
        try FileManager.default.setAttributes([.posixPermissions: 0o555], ofItemAtPath: notes.path)
        removeEncryption(in: app)
        let alert = app.sheets.firstMatch
        XCTAssertTrue(alert.waitForExistence(timeout: 10), "Leaf says it could not")
        XCTAssertTrue(alert.staticTexts.matching(Self.writtenBack).firstMatch.exists, "and that the pictures are plain")
        XCTAssertTrue(attachmentNames().contains("teal.png"), "the journal's text links it: \(attachmentNames())")
        alert.buttons["OK"].click()
        app.terminate()
    }

    private static var writtenBack: NSPredicate {
        NSPredicate(format: "value CONTAINS %@", "written back as plain files")
    }

    /// Remove Encryption reads and replaces the note's text with editing off: a key pressed meanwhile goes nowhere,
    /// rather than into a text about to be replaced.
    @MainActor
    func testTypingWhileEncryptionIsRemovedChangesNothing() throws {
        _ = try writePhotoNote()
        let app = launchLeaf(arguments: ["-testingTurnDelay", "6"])
        let editor = encryptPhoto(in: app)
        removeEncryption(in: app)
        assertTypingIsRefused(in: editor)
        XCTAssertTrue(waitUntil { notesText().contains("![](attachments/teal.png)") }, "the note is written plain")
        XCTAssertEqual(editor.value as? String, "Photo\n![](attachments/teal.png)")
        XCTAssertFalse(notesText().contains("zzz"), "nothing typed during the turn was written")
        app.terminate()
    }

    /// A new note seals the encrypted note it leaves in a turn with editing off: keys pressed meanwhile stay out of
    /// that note and wait for the new one.
    @MainActor
    func testWhatIsTypedWhileAnEncryptedNoteIsLeftGoesIntoTheNewNote() throws {
        _ = try writePhotoNote()
        let app = launchLeaf(arguments: ["-testingTurnDelay", "6"])
        let editor = encryptPhoto(in: app)
        app.typeKey("n", modifierFlags: .command)
        assertTypingIsRefused(in: editor)
        XCTAssertTrue(waitUntil { editor.value as? String == "zzz" }, "the new note opens and holds what was typed")
        app.terminate()
    }

    /// Types into `editor` once an encryption turn held open by `-testingTurnDelay` says it has begun: its text stays
    /// as it was.
    @MainActor
    private func assertTypingIsRefused(in editor: XCUIElement, line: UInt = #line) {
        XCTAssertTrue(waitUntil { editor.label == "Encryption turn" }, "the turn has begun", line: line)
        let before = editor.value as? String
        editor.typeText("zzz")
        XCTAssertEqual(editor.value as? String, before, "keys pressed during the turn changed nothing", line: line)
        XCTAssertEqual(editor.label, "Encryption turn", "typed while the turn still ran", line: line)
    }

    /// An original held back by an earlier, busy check goes at the next hide, also when the note has nothing new to
    /// seal.
    @MainActor
    func testAHeldBackOriginalGoesAtTheNextHide() throws {
        struct Entry: Encodable {  // `HeldBackEntry`, as the list holds it
            let path: String
            let inode: UInt64
            let created: Double
        }
        _ = try writePhotoNote()
        let list = folder.appending(path: "Held-back pictures.json")
        let app = launchLeaf()
        let editor = encryptPhoto(in: app)
        XCTAssertTrue(
            waitUntil {
                holdsOneSealedCopy() && !savedText(of: list).contains("teal")
            }, "Encrypt removed the original and settled the list")
        let stray = notes.appending(path: "attachments/stray.png")
        try Data("png".utf8).write(to: stray)
        var status = stat()
        XCTAssertEqual(lstat(stray.path, &status), 0)
        let born = status.st_birthtimespec
        let entry = Entry(
            path: stray.standardizedFileURL.path, inode: status.st_ino,
            created: Double(born.tv_sec) + Double(born.tv_nsec) / 1_000_000_000)
        try JSONEncoder().encode([entry]).write(to: list)
        editor.typeKey(.escape, modifierFlags: [])
        XCTAssertTrue(
            waitUntil { attachmentNames().count == 1 }, "removed at the hide: \(attachmentNames())")
        app.terminate()
    }

    /// More → Remove Encryption, once the note's picture is sealed.
    @MainActor
    private func removeEncryption(in app: XCUIApplication) {
        XCTAssertTrue(
            waitUntil { holdsOneSealedCopy() })
        app.buttons["moreButton"].click()
        let remove = menuItem("Remove Encryption", in: app)
        XCTAssertTrue(remove.waitForExistence(timeout: 5), "the More menu offers it")
        remove.click()
    }

    /// Encrypt starts the editor's undo history afresh: an undo back to the removed plain link would show a missing
    /// picture.
    @MainActor
    func testUndoAfterEncryptKeepsTheSealedLink() throws {
        _ = try writePhotoNote()
        let app = launchLeaf()
        let editor = encryptPhoto(in: app, typingFirst: "\nmore")
        XCTAssertTrue(waitUntil { (editor.value as? String)?.contains(".leafpic#key=") == true })
        editor.typeText("x")
        editor.typeKey("z", modifierFlags: .command)
        XCTAssertTrue(waitUntil { (editor.value as? String)?.hasSuffix("x") == false }, "⌘Z reaches the editor")
        editor.typeKey("z", modifierFlags: .command)
        let value = editor.value as? String ?? ""
        XCTAssertTrue(value.contains(".leafpic#key="), value)
        XCTAssertTrue(value.hasSuffix("\nmore"), "what was typed before stays: \(value)")
        app.terminate()
    }

    /// A picture another note shows stays a plain file, and Leaf says so.
    @MainActor
    func testAPictureAnotherNoteShowsStaysAndLeafSaysSo() throws {
        _ = try writePhotoNote(others: ["Other": "Other\n![](attachments/teal.png)"])
        let app = launchLeaf()
        _ = encryptPhoto(in: app)
        let alert = app.sheets.firstMatch
        XCTAssertTrue(alert.waitForExistence(timeout: 10), "Leaf says what stays readable")
        let title = NSPredicate(
            format: "label == %@ OR value == %@", "Some pictures stay readable", "Some pictures stay readable")
        XCTAssertTrue(alert.staticTexts.matching(title).firstMatch.exists)
        let reason = NSPredicate(format: "value CONTAINS %@", "also shown by other notes")
        XCTAssertTrue(alert.staticTexts.matching(reason).firstMatch.exists, "and why")
        XCTAssertTrue(attachmentNames().contains("teal.png"), "\(attachmentNames())")
        XCTAssertTrue(attachmentNames().contains { $0.hasSuffix(".leafpic") }, "\(attachmentNames())")
        alert.buttons["OK"].click()
        app.terminate()
    }

    /// A version 2 note is written whole (version 3) once it is unlocked: its own frontmatter goes inside the seal
    /// (ADR-0020).
    @MainActor
    func testAVersion2NoteIsSealedWholeWhenUnlocked() throws {
        try FileManager.default.createDirectory(at: notes, withIntermediateDirectories: true)
        let file = notes.appending(path: "Both.md")
        try ("---\ntags: secret\n---\n" + Self.sealedForBothWays.joined(separator: "\n") + "\n").write(
            to: file, atomically: true, encoding: .utf8)
        let app = launchLeaf()
        _ = showSheet(in: app)
        chooseFromStatusMenu("gallery", in: app)
        let tile = app.buttons.matching(identifier: "noteTile").firstMatch
        XCTAssertTrue(tile.waitForExistence(timeout: 5))
        tile.click()
        let field = app.secureTextFields["unlockPasswordField"]
        XCTAssertTrue(field.waitForExistence(timeout: 5), "the lock asks for the password")
        field.click()
        field.typeText("pw1\r")
        let editor = app.textViews["noteEditor"]
        XCTAssertTrue(editor.waitForExistence(timeout: 5), "its password opens it")
        XCTAssertTrue(
            waitUntil { firstBlockLine(of: file).hasPrefix("Aw") },
            "written as version 3: \(firstBlockLine(of: file))")
        let text = try String(contentsOf: file, encoding: .utf8)
        XCTAssertFalse(text.contains("tags: secret"), text)
        XCTAssertEqual(editor.value as? String, "Both\nsecret words")
        app.terminate()
    }

    /// A picture link typed into an unlocked encrypted note is sealed before the note locks, and its plain original
    /// goes (ADR-0020).
    @MainActor
    func testAPictureLinkTypedLaterIsSealedBeforeTheNoteLocks() throws {
        _ = try writePhotoNote(others: ["Photo": "Photo\nno pictures yet"])
        let app = launchLeaf()
        let editor = encryptPhoto(in: app)
        XCTAssertEqual(attachmentNames(), ["teal.png"], "no note showed it")
        editor.typeKey(.downArrow, modifierFlags: .command)
        editor.typeText("\n![](attachments/teal.png)")
        editor.typeKey(.escape, modifierFlags: [])
        XCTAssertTrue(editor.waitForNonExistence(timeout: 5), "the sheet hid")
        XCTAssertTrue(
            waitUntil { holdsOneSealedCopy() },
            "one sealed copy and no original: \(attachmentNames())")
        let unlocked = unlock(in: app)
        XCTAssertTrue((unlocked.value as? String)?.contains(".leafpic#key=") == true, "\(unlocked.value ?? "")")
        XCTAssertFalse((unlocked.value as? String)?.contains("attachments/teal.png") == true, "no plain link is left")
        app.terminate()
    }

    /// A picture link typed into an unlocked encrypted note is sealed when another note takes the sheet (`switchTo`),
    /// before the note locks (ADR-0020).
    @MainActor
    func testAPictureLinkTypedLaterIsSealedWhenAnotherNoteOpens() throws {
        _ = try writePhotoNote(others: ["Photo": "Photo\nno pictures yet", "Other": "Other\nplain"])
        let app = launchLeaf()
        let editor = encryptPhoto(in: app)
        editor.typeKey(.downArrow, modifierFlags: .command)
        editor.typeText("\n![](attachments/teal.png)")
        app.buttons["galleryButton"].click()
        let other = app.buttons.matching(identifier: "noteTile")
            .matching(NSPredicate(format: "label BEGINSWITH %@", "Other")).firstMatch
        XCTAssertTrue(other.waitForExistence(timeout: 5))
        other.click()
        XCTAssertTrue(waitUntil { (editor.value as? String)?.hasPrefix("Other\n") == true }, "Other opens")
        XCTAssertTrue(
            waitUntil { holdsOneSealedCopy() },
            "one sealed copy and no original: \(attachmentNames())")
        app.terminate()
    }

    /// Hiding the sheet over an encrypted note with nothing new to seal locks it without writing it: every hide and
    /// switch would otherwise write the whole note again.
    @MainActor
    func testHidingAnEncryptedNoteWithNothingToSealWritesNothing() throws {
        _ = try writePhotoNote()
        let app = launchLeaf()
        let editor = encryptPhoto(in: app)
        XCTAssertTrue(
            waitUntil { holdsOneSealedCopy() })
        let file = notes.appending(path: "Photo.md")
        let written = try Data(contentsOf: file)
        editor.typeKey(.escape, modifierFlags: [])
        XCTAssertTrue(editor.waitForNonExistence(timeout: 5), "the sheet hid")
        chooseFromStatusMenu("toggleSheet", in: app)
        XCTAssertTrue(app.secureTextFields["unlockPasswordField"].waitForExistence(timeout: 5), "it locked")
        XCTAssertEqual(try Data(contentsOf: file), written, "the file is as Encrypt wrote it")
        app.terminate()
    }

    /// A picture that cannot be sealed as the note locks (its folder takes no new file) stays plain and linked, with
    /// nothing said: the note locks all the same, and the next unlock tries again.
    @MainActor
    func testAPictureThatCannotBeSealedAtHideStaysLinked() throws {
        _ = try writePhotoNote(others: ["Photo": "Photo\nno pictures yet"])
        let app = launchLeaf()
        let editor = encryptPhoto(in: app)
        editor.typeKey(.downArrow, modifierFlags: .command)
        editor.typeText("\n![](attachments/teal.png)")
        XCTAssertTrue(waitUntil { notesText().contains("plain-links: teal.png") }, "the typed link is saved")
        let attachments = notes.appending(path: "attachments")
        try FileManager.default.setAttributes([.posixPermissions: 0o555], ofItemAtPath: attachments.path)
        editor.typeKey(.escape, modifierFlags: [])
        XCTAssertTrue(editor.waitForNonExistence(timeout: 5), "the sheet hid")
        let unlocked = unlock(in: app)
        XCTAssertFalse(waitUntil(timeout: 5) { app.sheets.firstMatch.exists }, "nothing is said")
        XCTAssertEqual(unlocked.value as? String, "Photo\nno pictures yet\n![](attachments/teal.png)")
        XCTAssertEqual(attachmentNames(), ["teal.png"], "no sealed copy is left")
        app.terminate()
    }

    /// A copy that cannot be written stops Encrypt: the note stays plain, its picture with it, and Leaf says so.
    @MainActor
    func testAnEncryptWhosePictureCannotBeSealedLeavesTheNotePlain() throws {
        _ = try writePhotoNote()
        let attachments = notes.appending(path: "attachments")
        try FileManager.default.setAttributes([.posixPermissions: 0o555], ofItemAtPath: attachments.path)
        let app = launchLeaf()
        _ = showSheet(in: app)
        chooseFromStatusMenu("gallery", in: app)
        let tile = app.buttons.matching(identifier: "noteTile").firstMatch
        XCTAssertTrue(tile.waitForExistence(timeout: 5))
        tile.click()
        let editor = app.textViews["noteEditor"]
        XCTAssertTrue(waitUntil { (editor.value as? String)?.hasPrefix("Photo\n") == true }, "Photo opens")
        encryptNote(in: app)
        let alert = app.sheets.firstMatch
        XCTAssertTrue(alert.waitForExistence(timeout: 10), "Leaf says it could not")
        let title = NSPredicate(
            format: "label == %@ OR value == %@", "Leaf could not encrypt the note", "Leaf could not encrypt the note")
        XCTAssertTrue(alert.staticTexts.matching(title).firstMatch.exists)
        XCTAssertEqual(
            try String(contentsOf: notes.appending(path: "Photo.md"), encoding: .utf8),
            "Photo\n![](attachments/teal.png)", "the note is as it was")
        XCTAssertEqual(attachmentNames(), ["teal.png"])
        alert.buttons["OK"].click()
        app.terminate()
    }

    /// While the held-back list cannot take entries, Encrypt seals the note with its pictures plain and says so; the
    /// lock makes no copy it would throw away, and the next unlock seals them once the list takes entries again.
    @MainActor
    func testPicturesWaitWhileTheListCannotTakeTheirOriginals() throws {
        _ = try writePhotoNote()
        let list = folder.appending(path: "Held-back pictures.json")
        try FileManager.default.createDirectory(at: list, withIntermediateDirectories: true)  // no file can go there
        let app = launchLeaf()
        let editor = encryptPhoto(in: app)
        let alert = app.sheets.firstMatch
        XCTAssertTrue(alert.waitForExistence(timeout: 10), "Leaf says what stays readable")
        XCTAssertTrue(
            alert.staticTexts.matching(NSPredicate(format: "value CONTAINS %@", "unencrypted for now")).firstMatch
                .exists)
        alert.buttons["OK"].click()
        XCTAssertEqual(attachmentNames(), ["teal.png"])
        editor.typeKey(.escape, modifierFlags: [])
        XCTAssertTrue(editor.waitForNonExistence(timeout: 5), "the sheet hid")
        chooseFromStatusMenu("toggleSheet", in: app)
        XCTAssertTrue(app.secureTextFields["unlockPasswordField"].waitForExistence(timeout: 5), "it locked")
        XCTAssertEqual(attachmentNames(), ["teal.png"], "no copy was made at the lock")

        try FileManager.default.removeItem(at: list)
        let field = app.secureTextFields["unlockPasswordField"]
        field.click()
        field.typeText("pw1\r")
        XCTAssertTrue(
            waitUntil { holdsOneSealedCopy() },
            "sealed at the unlock: \(attachmentNames())")
        app.terminate()
    }

    /// A version 1 note opened with its password is written as version 3, under a note key for that password: the
    /// notes-wide password it was sealed with is never used again (ADR-0019, ADR-0020).
    @MainActor
    func testAVersion1NoteIsWrittenAsVersion3WhenItsPasswordOpensIt() throws {
        try FileManager.default.createDirectory(at: notes, withIntermediateDirectories: true)
        let file = notes.appending(path: "Old.md")
        try (Self.sealedVersion1.joined(separator: "\n") + "\n").write(to: file, atomically: true, encoding: .utf8)
        let app = launchLeaf()
        _ = showSheet(in: app)
        chooseFromStatusMenu("gallery", in: app)
        let tile = app.buttons.matching(identifier: "noteTile").firstMatch
        XCTAssertTrue(tile.waitForExistence(timeout: 5))
        tile.click()
        let field = app.secureTextFields["unlockPasswordField"]
        XCTAssertTrue(field.waitForExistence(timeout: 5), "the lock asks for the password")
        field.click()
        field.typeText("pw1\r")
        let editor = app.textViews["noteEditor"]
        XCTAssertTrue(editor.waitForExistence(timeout: 5), "its password opens it")
        XCTAssertEqual(editor.value as? String, "Old\nsecret words")
        XCTAssertTrue(
            waitUntil { firstBlockLine(of: file).hasPrefix("Aw") },
            "written as version 3: \(firstBlockLine(of: file))")
        app.terminate()
    }

    /// The first line of a note's armored block, empty while there is none: "Aw" starts a version 3 header.
    @MainActor
    private func firstBlockLine(of file: URL) -> String {
        let lines = savedText(of: file).components(separatedBy: "\n")
        return lines.firstIndex(of: "-----BEGIN LEAF ENCRYPTED NOTE-----").map { lines[$0 + 1] } ?? ""
    }

    /// Shows the sheet over a locked note and opens it with the password pw1; answers its editor.
    @MainActor
    private func unlock(in app: XCUIApplication) -> XCUIElement {
        chooseFromStatusMenu("toggleSheet", in: app)
        let field = app.secureTextFields["unlockPasswordField"]
        XCTAssertTrue(field.waitForExistence(timeout: 5), "it locked")
        field.click()
        field.typeText("pw1\r")
        let editor = app.textViews["noteEditor"]
        XCTAssertTrue(editor.waitForExistence(timeout: 5), "pw1 opens it")
        return editor
    }

    /// Writes `notes/attachments/teal.png`, and `notes/Photo.md`, which shows it, with `others` (name →
    /// text) next to it, or in its place; answers the picture's bytes.
    private func writePhotoNote(others: [String: String] = [:]) throws -> Data {
        try FileManager.default.createDirectory(
            at: notes.appending(path: "attachments"), withIntermediateDirectories: true)
        let png = try tealPicture()
        try png.write(to: notes.appending(path: "attachments/teal.png"))
        for (name, text) in ["Photo": "Photo\n![](attachments/teal.png)"].merging(others, uniquingKeysWith: { $1 }) {
            try text.write(to: notes.appending(path: "\(name).md"), atomically: true, encoding: .utf8)
        }
        return png
    }

    /// Opens Photo from the gallery, types `typingFirst` at its end, and encrypts it with the password pw1; answers its
    /// editor.
    @MainActor
    private func encryptPhoto(in app: XCUIApplication, typingFirst typed: String = "") -> XCUIElement {
        _ = showSheet(in: app)
        chooseFromStatusMenu("gallery", in: app)
        let tile = app.buttons.matching(identifier: "noteTile")
            .matching(NSPredicate(format: "label BEGINSWITH %@", "Photo")).firstMatch
        XCTAssertTrue(tile.waitForExistence(timeout: 5))
        tile.click()
        let editor = app.textViews["noteEditor"]
        XCTAssertTrue(waitUntil { (editor.value as? String)?.hasPrefix("Photo\n") == true }, "Photo opens")
        if !typed.isEmpty {
            editor.typeKey(.downArrow, modifierFlags: .command)
            editor.typeText(typed)
        }
        let password = encryptNote(in: app)
        XCTAssertTrue(waitUntil { notesText().contains("BEGIN LEAF ENCRYPTED NOTE") }, "the note is sealed")
        XCTAssertTrue(password.waitForNonExistence(timeout: 5), "the card closed")
        return editor
    }

    /// The names of the files in `attachments`, sorted.
    @MainActor
    private func attachmentNames() -> [String] { names(in: notes.appending(path: "attachments")) }

    /// Whether `attachments` holds one sealed picture and nothing else.
    @MainActor
    private func holdsOneSealedCopy() -> Bool {
        let names = attachmentNames()
        return names.count == 1 && names[0].hasSuffix(".leafpic")
    }

    // MARK: Driving Leaf

    /// Leaf over this test's own folders, brought to the front.
    /// - Parameter resetsSettings: starts from the default settings, so a choice left by a manual check or an
    ///   earlier test (what the main shortcut opens, hiding on outside clicks…) cannot change this test.
    /// - Parameter notesFolder: the notes folder as chosen; `notes` in the test's folder by default.
    @MainActor
    private func launchLeaf(resetsSettings: Bool = true, notesFolder: URL? = nil, arguments: [String] = [])
        -> XCUIApplication
    {
        let app = XCUIApplication()
        app.launchArguments =
            [
                "-notesFolderPath", (notesFolder ?? notes).path,
                "-recoveryFolderPath", folder.appending(path: "recovery").path,
                "-ApplePersistenceIgnoreState", "YES",
                "-resetTestingSettings", resetsSettings ? "YES" : "NO",
                // Typed text stays as typed, whatever the Mac's text settings. A new Mac (GitHub's runners) capitalizes
                // and corrects by default: "one two" became "One two" and three tests failed there. Launch arguments
                // last for the run only and are never saved.
                "-NSAutomaticCapitalizationEnabled", "NO", "-NSAutomaticSpellingCorrectionEnabled", "NO",
                "-NSAutomaticPeriodSubstitutionEnabled", "NO", "-NSAutomaticTextReplacementEnabled", "NO",
            ]
            // The first-launch tour is skipped unless a test asks for it.
            + (arguments.contains("-welcomeShown") ? [] : ["-welcomeShown", "YES"]) + arguments
        app.launch()
        return app
    }

    @MainActor
    private func showSheet(in app: XCUIApplication) -> XCUIElement {
        chooseFromStatusMenu("toggleSheet", in: app)
        let editor = app.textViews["noteEditor"]
        XCTAssertTrue(editor.waitForExistence(timeout: 5))
        return editor
    }

    /// Opens the leaf's menu in the menu bar, again if it did not open, and clicks the item where it stands, as a
    /// person would. XCUITest's own click on a menu item first waits to see the menu open, and in a full run that wait
    /// timed out now and then with the menu open in front of it (audit CI-7).
    @MainActor
    private func chooseFromStatusMenu(_ identifier: String, in app: XCUIApplication) {
        let statusItem = app.statusItems["leafStatusItem"]
        XCTAssertTrue(statusItem.waitForExistence(timeout: 10))
        let item = statusItem.menuItems[identifier]  // scoped: main menu items may share an identifier
        for _ in 0..<3 where !item.isHittable {  // the items exist while the menu is closed too
            statusItem.click()
            _ = waitUntil(timeout: 3) { item.isHittable }
        }
        item.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5)).click()
    }

    /// Chooses New Note and waits for the empty note. The note before it is saved first, which takes a slow machine
    /// seconds, and what is typed meanwhile goes into that one.
    @MainActor
    private func startNewNote(in app: XCUIApplication, _ editor: XCUIElement) {
        chooseFromStatusMenu("newNote", in: app)
        XCTAssertTrue(
            waitUntil { editor.exists && (editor.value as? String) == "" }, "an empty note shows: \(notesText())")
    }

    /// Presses Next in Welcome, which leads to `page`. A click, never a key: the second page holds a shortcut recorder,
    /// which must never record in a test.
    @MainActor
    private func turnWelcome(to page: Int, in app: XCUIApplication) {
        app.buttons["welcomeNext"].click()
        let step = app.dialogs.firstMatch.descendants(matching: .any)["welcomeStep"]
        XCTAssertTrue(waitUntil(timeout: 5) { step.exists && step.label == "Step \(page) of 6" }, "page \(page) shows")
    }

    /// Whether what is typed goes to an element.
    @MainActor
    private func hasKeyboard(_ element: XCUIElement) -> Bool {
        element.value(forKey: "hasKeyboardFocus") as? Bool == true
    }

    /// The item with these words in the menu that is open: a note's, the places' or More.
    @MainActor
    private func menuItem(_ title: String, in app: XCUIApplication) -> XCUIElement {
        app.buttons.matching(identifier: "noteMenuItem").matching(NSPredicate(format: "label == %@", title)).firstMatch
    }

    /// Chooses Encrypt… in More and gives the note in view the password "pw1", confirmed with Return.
    /// - Returns: the card's password field, gone once the card closes.
    @MainActor
    @discardableResult
    private func encryptNote(in app: XCUIApplication) -> XCUIElement {
        app.buttons["moreButton"].click()
        menuItem("Encrypt…", in: app).click()
        let password = app.secureTextFields["encryptPasswordField"]
        XCTAssertTrue(password.waitForExistence(timeout: 5), "the card asks for a password")
        password.click()
        password.typeText("pw1")
        let verify = app.secureTextFields["encryptVerifyField"]
        verify.click()
        verify.typeText("pw1\r")
        return password
    }

    // MARK: Files and dates

    /// The names of the note files in the notes folder itself, sorted.
    @MainActor
    private func noteNames() -> [String] { names(in: notes).filter { $0.hasSuffix(".md") } }

    /// The text of every note file, for checks that do not care about names.
    @MainActor
    private func notesText() -> String {
        noteNames().map { savedText(of: notes.appending(path: $0)) }.joined(separator: "\n")
    }

    /// The names of everything in a folder, sorted; none while it is not there.
    @MainActor
    private func names(in folder: URL) -> [String] {
        read(folder, absent: []) { try Self.items(in: $0).map(\.lastPathComponent).sorted() }
    }

    /// A file's text, empty while it is not there.
    @MainActor
    private func savedText(of file: URL) -> String {
        read(file, absent: "") { try String(contentsOf: $0, encoding: .utf8) }
    }

    /// A file's bytes, nil while it is not there.
    @MainActor
    private func savedData(of file: URL) -> Data? {
        read(file, absent: nil) { try Data(contentsOf: $0) }
    }

    /// What `read` gives for a file or a folder Leaf may not have made yet, `absent` until then. Anything else that
    /// keeps stopping the reading fails the test: a file Leaf is just replacing refuses one read (EPERM).
    @MainActor
    private func read<Value>(_ place: URL, absent: Value, _ read: (URL) throws -> Value) -> Value {
        var value = absent
        var failure: (any Error)?
        _ = waitUntil(timeout: 2) {
            failure = nil
            do { value = try read(place) } catch CocoaError.fileReadNoSuchFile {} catch { failure = error }
            return failure == nil
        }
        if let failure { XCTFail("\(place.lastPathComponent) cannot be read: \(failure)") }
        return value
    }

    /// A teal PNG of 64 by 48 points.
    private func tealPicture() throws -> Data {
        let image = NSImage(size: NSSize(width: 64, height: 48))
        image.lockFocus()
        NSColor.systemTeal.setFill()
        NSRect(x: 0, y: 0, width: 64, height: 48).fill()
        image.unlockFocus()
        let bitmap = try XCTUnwrap(NSBitmapImageRep(data: XCTUnwrap(image.tiffRepresentation)))
        return try XCTUnwrap(bitmap.representation(using: .png, properties: [:]))
    }

    /// A day as notes and reminders write it: `2026-12-25`.
    private func stamp(of day: Date) -> String {
        day.formatted(Date.ISO8601FormatStyle(timeZone: .current).year().month().day())
    }

    // MARK: Waiting and looking

    /// Whether `condition` comes true within `timeout` seconds, looked at ten times a second. A check that something
    /// does not happen watches for it: `XCTAssertFalse(waitUntil(timeout:) { … })`.
    @MainActor
    private func waitUntil(timeout: TimeInterval = 10, _ condition: () -> Bool) -> Bool {
        let deadline = Date().addingTimeInterval(timeout)
        while !condition() {
            guard Date() < deadline else { return false }
            Thread.sleep(forTimeInterval: 0.1)
        }
        return true
    }

    /// A value once two looks at it in a row agree, or as it is after 10 s: for what flies or slides into its place.
    @MainActor
    private func settled<Value: Equatable>(_ value: () -> Value) -> Value {
        var last: Value?
        _ = waitUntil {
            let now = value()
            defer { last = now }
            return now == last
        }
        return last ?? value()
    }

    /// How light the top strip of an element is, from 0 to 255: its toolbar on a screen.
    @MainActor
    private func topBrightness(of element: XCUIElement) -> Double {
        guard let image = element.screenshot().image.cgImage(forProposedRect: nil, context: nil, hints: nil),
            let strip = image.cropping(to: CGRect(x: 0, y: 0, width: image.width, height: image.height / 10))
        else { return 0 }
        var pixels = [UInt8](repeating: 0, count: strip.width * strip.height)
        pixels.withUnsafeMutableBytes { buffer in
            CGContext(
                data: buffer.baseAddress, width: strip.width, height: strip.height, bitsPerComponent: 8,
                bytesPerRow: strip.width, space: CGColorSpaceCreateDeviceGray(),
                bitmapInfo: CGImageAlphaInfo.none.rawValue
            )?.draw(strip, in: CGRect(x: 0, y: 0, width: strip.width, height: strip.height))
        }
        return Double(pixels.reduce(0) { $0 + Int($1) }) / Double(max(pixels.count, 1))
    }

    /// Whether an element shows something on its background, such as its name: enough pixels far from its median
    /// brightness. A blank segment has only its fill and soft edges.
    /// - Parameter isMiddleOnly: looks at the middle half alone, where a capsule's name is, so what shows past its
    ///   rounded ends cannot count.
    @MainActor
    private func hasInk(_ element: XCUIElement, isMiddleOnly: Bool = false) -> Bool {
        guard var image = element.screenshot().image.cgImage(forProposedRect: nil, context: nil, hints: nil) else {
            return false
        }
        if isMiddleOnly {
            let middle = CGRect(
                x: image.width / 4, y: image.height / 4, width: image.width / 2, height: image.height / 2)
            guard let cropped = image.cropping(to: middle) else { return false }
            image = cropped
        }
        var pixels = [UInt8](repeating: 0, count: image.width * image.height)
        let isDrawn = pixels.withUnsafeMutableBytes { buffer in
            guard
                let context = CGContext(
                    data: buffer.baseAddress, width: image.width, height: image.height, bitsPerComponent: 8,
                    bytesPerRow: image.width, space: CGColorSpaceCreateDeviceGray(),
                    bitmapInfo: CGImageAlphaInfo.none.rawValue)
            else { return false }
            context.draw(image, in: CGRect(x: 0, y: 0, width: image.width, height: image.height))
            return true
        }
        guard isDrawn else { return false }
        let median = Int(pixels.sorted()[pixels.count / 2])
        return pixels.count { abs(Int($0) - median) > 60 } > 30
    }
}
