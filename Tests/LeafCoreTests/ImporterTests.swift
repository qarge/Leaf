// SPDX-License-Identifier: PolyForm-Noncommercial-1.0.0
// Copyright (c) 2026 qarge

import Foundation
import Testing

@testable import LeafCore

@Suite struct HTMLToMarkdownTests {
    @Test func linesHeadingsAndInlineStylesAreConverted() {
        let html = """
            <div><h1>Trip &amp; plans</h1></div>
            <div>Take <b>boots</b>, <i>maps</i> and <strike>tent</strike>&nbsp;<tt>v2</tt></div>
            <div><br></div>
            <div><a href="https://example.com/?a=1&amp;b=2">site</a> &#x1F33F;&#1087;</div>
            """
        #expect(
            HTMLToMarkdown.convert(html)
                == "# Trip & plans\nTake **boots**, *maps* and ~~tent~~ `v2`\n\n[site](https://example.com/?a=1&b=2) 🌿п"
        )
    }

    @Test func nestedListsAndTablesAreConverted() {
        let html = """
            <ul><li>One</li><li><div>Two</div><ul><li>Inner</li></ul></li></ul>
            <ol><li>First</li><li>Second</li></ol>
            <table><tbody><tr><td><div>A</div></td><td>B</td></tr><tr><td>1</td><td>2</td></tr></tbody></table>
            <div>After</div>
            """
        #expect(
            HTMLToMarkdown.convert(html)
                == "- One\n- Two\n\t- Inner\n1. First\n2. Second\n| A | B |\n| --- | --- |\n| 1 | 2 |\n\nAfter")
    }

    /// Markdown reads no mark with a space on its inner side, and four of them in a row as a rule across the note.
    @Test(arguments: [
        ("<b>Name: </b>Anna", "**Name:** Anna"),
        ("Hello<b> world</b>", "Hello **world**"),
        ("x<b> <i>both </i> </b>end", "x ***both***  end"),
        ("<div><b><br></b></div><div>x</div>", "\nx"),
        ("a<b></b><i> </i><strike></strike>b", "a b"),
        ("<div><b>One<br></b></div><div>x</div>", "**One**\nx"),
        ("<b><div>One</div><div>Two</div></b>", "**One**\n**Two**"),
        ("<b><h1>Trip</h1></b><ul><li><b>Item </b></li></ul>", "# **Trip**\n- **Item** "),
        ("<b><a href=\"https://x.org\">site</a> </b>now", "**[site](https://x.org)** now"),
        ("<tt>    return x</tt>", "`    return x`"),
        ("a</b>b", "ab"),
    ])
    func marksStandCloseAroundTheirText(html: String, markdown: String) {
        #expect(HTMLToMarkdown.convert(html) == markdown)
    }

    @Test func aPipeInACellIsText() {
        let row = "<table><tr><td>a|b</td><td><b>c </b></td></tr></table>a|b"
        #expect(HTMLToMarkdown.convert(row) == "| a\\|b | **c**  |\n| --- | --- |\n\na|b")
    }

    @Test func picturesInDataAddressesAreHandedOver() {
        let bytes = Data([1, 2, 3])
        let html = "<div><img src=\"data:image/jpeg;base64,\(bytes.base64EncodedString())\"><br></div><div>x</div>"
        var received: [(Data, String)] = []
        let markdown = HTMLToMarkdown.convert(html) { data, fileExtension in
            received.append((data, fileExtension))
            return "attachments/a.jpg"
        }
        #expect(markdown == "![](attachments/a.jpg)\nx")
        #expect(received.count == 1 && received[0].0 == bytes && received[0].1 == "jpg")
        #expect(HTMLToMarkdown.convert("<style>div{}</style><div>Only text</div>") == "Only text")
    }

    /// A picture that cannot be taken is told of, never dropped without a word.
    @Test(arguments: ["data:image/svg+xml;base64,AQID", "data:image/png,AQID", "https://x.org/a.png"])
    func aPictureThatCannotBeTakenIsToldOf(source: String) {
        var lost = 0
        let markdown = HTMLToMarkdown.convert("a<img src=\"\(source)\">b", onUnreadablePicture: { lost += 1 })
        #expect(markdown == "ab")
        #expect(lost == 1)
    }

    /// The type of a `data:` picture becomes a file's extension: only picture formats are taken, never a path or a
    /// type the Finder would run (`.terminal`, `.command`, `.fileloc`).
    @Test(arguments: ["../../../evil", "png/../../x", "terminal", "command", "fileloc", "svg+xml", ""])
    func aDataAddressOfAnotherTypeIsDropped(type: String) {
        var isHandedOver = false
        let markdown = HTMLToMarkdown.convert("<img src=\"data:image/\(type);base64,AQID\">") { _, _ in
            isHandedOver = true
            return "attachments/a"
        }
        #expect(!isHandedOver)
        #expect(markdown.isEmpty)
    }

    @Test(arguments: [("png", "png"), ("PNG", "png"), ("gif", "gif"), ("heic", "heic")])
    func thePictureFormatOfADataAddressIsItsExtension(type: String, fileExtension: String) {
        var received: String?
        _ = HTMLToMarkdown.convert("<img src=\"data:image/\(type);base64,AQID\">") { _, taken in
            received = taken
            return "attachments/a"
        }
        #expect(received == fileExtension)
    }
}

@Suite struct ImporterTests {
    let folder: TemporaryFolder
    var root: URL { folder.url }
    var notes: URL { folder.notes }

    init() throws { folder = try TemporaryFolder() }

    // MARK: The files that come in

    @Test func aFolderIsCopiedByteForByteIntoANewNotebookAndTheSourceStaysUntouched() throws {
        let source = root.appending(path: "Bear Export")
        try FileManager.default.createDirectory(at: source.appending(path: "Trip"), withIntermediateDirectories: true)
        try FileManager.default.createDirectory(
            at: notes.appending(path: "Bear Export"), withIntermediateDirectories: true)
        let odd = "---\ntags: [a, b]\n---\r\n# Odd 🌿\r\nkeep\u{00A0}this"
        try Data(odd.utf8).write(to: source.appending(path: "Odd.md"))
        try Data("# Trip\n![view](Trip/view%201.png \"t\") ![web](https://x.org/a.png)".utf8)
            .write(to: source.appending(path: "Trip.markdown"))
        try Data([9, 9]).write(to: source.appending(path: "Trip/view 1.png"))
        try Data([0xFF, 0xFE, 0x00]).write(to: source.appending(path: "Broken.txt"))
        try Data("hidden".utf8).write(to: source.appending(path: ".secret.md"))
        let old = Date(timeIntervalSince1970: 1_600_000_000)
        try FileManager.default.setAttributes(
            [.modificationDate: old], ofItemAtPath: source.appending(path: "Odd.md").path)
        let before = try FileManager.default.subpathsOfDirectory(atPath: source.path).sorted()

        let report = try Importer.importFolder(source, into: notes)

        #expect(report.notebook.lastPathComponent == "Bear Export 2", "a notebook of that name was there")
        #expect(report.imported == 2)
        #expect(report.skipped.map(\.lastPathComponent) == ["Broken.txt"])
        let odd2 = report.notebook.appending(path: "Odd 🌿.md")
        #expect(try Data(contentsOf: odd2) == Data(odd.utf8))
        #expect(try odd2.resourceValues(forKeys: [.contentModificationDateKey]).contentModificationDate == old)
        let trip = try readString(report.notebook.appending(path: "Trip.md"))
        #expect(trip == "# Trip\n![view](attachments/view%201.png \"t\") ![web](https://x.org/a.png)")
        #expect(try Data(contentsOf: notes.appending(path: "attachments/view 1.png")) == Data([9, 9]))
        #expect(try FileManager.default.subpathsOfDirectory(atPath: source.path).sorted() == before)
        #expect(try Data(contentsOf: source.appending(path: "Odd.md")) == Data(odd.utf8))

        let chosen = try Importer.importFolder(source, files: [source.appending(path: "Odd.md")], into: notes)
        #expect(chosen.imported == 1, "only the chosen files")
        #expect(try FileManager.default.contentsOfDirectory(atPath: chosen.notebook.path) == ["Odd 🌿.md"])
    }

    /// What chosen items bring in: each file once, the text files of a
    /// chosen folder with that folder as where their pictures come from, the widest chosen folder when a file is in
    /// two or is also chosen on its own, and a file chosen alone with its own folder, never one the items only share.
    @Test func chosenItemsGiveEachFileTheWidestChosenFolder() throws {
        let outer = root.appending(path: "P/A")
        let inner = outer.appending(path: "B")
        let alone = root.appending(path: "Q")
        for folder in [inner, alone] {
            try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        }
        for file in [outer.appending(path: "a.md"), inner.appending(path: "b.md"), alone.appending(path: "q.md")] {
            try Data("# x".utf8).write(to: file)
        }

        let (files, unreadable) = try Importer.files(choosing: [
            outer.appending(path: "a.md"), inner, outer, alone.appending(path: "q.md"),
        ])

        let roots = Dictionary(uniqueKeysWithValues: files.map { ($0.file.lastPathComponent, $0.root.path) })
        #expect(files.count == 3, "each file once")
        #expect(roots == ["a.md": outer.path, "b.md": outer.path, "q.md": alone.path])
        #expect(unreadable.isEmpty)
    }

    /// A folder that cannot be listed is told of, never left out without a word: beside the files found elsewhere, or
    /// as the error when there is none.
    @Test func aFolderThatCannotBeListedIsNamed() throws {
        let source = root.appending(path: "Export")
        let locked = source.appending(path: "Locked", directoryHint: .isDirectory)
        try FileManager.default.createDirectory(at: locked, withIntermediateDirectories: true)
        try Data("# x".utf8).write(to: source.appending(path: "a.md"))
        try FileManager.default.setAttributes([.posixPermissions: 0o000], ofItemAtPath: locked.path)
        defer { restorePermissions(of: locked.path) }

        let found = try Importer.files(choosing: [source])

        #expect(found.files.map(\.file.lastPathComponent) == ["a.md"])
        #expect(found.unreadable.map(\.lastPathComponent) == ["Locked"])
        #expect(throws: CocoaError.self) { try Importer.files(choosing: [locked]) }
    }

    @Test func notesFromAnotherAppNeverTakeAnExistingName() throws {
        let created = Date(timeIntervalSince1970: 1_500_000_000)
        let report = try Importer.importNotes(
            [
                .init(markdown: "Same", created: created), .init(markdown: "Same"),
                .init(markdown: "Same\nother"),
            ], notebookName: "Apple Notes", into: notes, untitledPrefix: "Untitled")
        let names = try FileManager.default.contentsOfDirectory(atPath: report.notebook.path).sorted()
        #expect(names == ["Same 2.md", "Same 3.md", "Same.md"])
        #expect(try readString(report.notebook.appending(path: "Same 3.md")) == "Same\nother")
        let first = try report.notebook.appending(path: "Same.md").resourceValues(forKeys: [.creationDateKey])
        #expect(first.creationDate == created)
    }

    // MARK: The pictures that come in with them

    /// Only pictures inside the imported folder are copied: a folder beside it whose name merely starts the same way,
    /// or a link that leads out of it, stays where it is (audit SEC-7).
    @Test func picturesOutsideTheImportedFolderAreLeftAlone() throws {
        let source = root.appending(path: "Export")
        for folder in [source, notes, root.appending(path: "Export-private")] {
            try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        }
        try Data([1]).write(to: root.appending(path: "Export-private/key.png"))
        try Data([2]).write(to: root.appending(path: "outside.png"))
        try FileManager.default.createSymbolicLink(
            at: source.appending(path: "link.png"), withDestinationURL: root.appending(path: "outside.png"))
        let text = "# Note\n![a](../Export-private/key.png) ![b](link.png)"
        try Data(text.utf8).write(to: source.appending(path: "Note.md"))

        let report = try Importer.importFolder(source, into: notes)

        #expect(try readString(report.notebook.appending(path: "Note.md")) == text)
        #expect(!FileManager.default.fileExists(atPath: notes.appending(path: "attachments").path))
    }

    /// A link to a file that is no picture copies nothing, even from inside the imported folder: a key or a document
    /// beside a chosen note stays where it is.
    @Test func onlyPictureFilesComeIn() throws {
        let source = root.appending(path: "Export")
        for folder in [source, notes] {
            try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        }
        try Data([1]).write(to: source.appending(path: "id_ed25519"))
        try Data([2]).write(to: source.appending(path: "statement.pdf"))
        try Data([3]).write(to: source.appending(path: "view.JPG"))
        try Data("# N\n![a](id_ed25519) ![b](statement.pdf) ![c](view.JPG)".utf8).write(
            to: source.appending(path: "N.md"))

        let report = try Importer.importFolder(source, into: notes)

        let imported = try readString(report.notebook.appending(path: "N.md"))
        #expect(imported.hasPrefix("# N\n![a](id_ed25519) ![b](statement.pdf) ![c](attachments/view"))
        let attachments = try FileManager.default.contentsOfDirectory(atPath: notes.appending(path: "attachments").path)
        #expect(attachments.count == 1 && attachments[0].hasSuffix(".JPG"), "the picture alone")
    }

    /// Files chosen on their own: each takes pictures from its own folder
    /// only, never from a folder the files merely share, and the notebook has the name given.
    @Test func chosenFilesTakePicturesFromTheirOwnFolders() throws {
        let downloads = root.appending(path: "Downloads")
        let documents = root.appending(path: "Documents")
        for folder in [downloads, documents, notes] {
            try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        }
        try Data([1]).write(to: root.appending(path: "shared.png"))
        try Data([2]).write(to: downloads.appending(path: "beside.png"))
        let readme = downloads.appending(path: "readme.md")
        let plan = documents.appending(path: "plan.md")
        try Data("# Readme\n![a](../shared.png) ![b](beside.png)".utf8).write(to: readme)
        try Data("# Plan\n![c](../Downloads/beside.png)".utf8).write(to: plan)

        let report = try Importer.importFiles(
            [(readme, downloads), (plan, documents)], notebookName: "Downloads", into: notes, untitledPrefix: "Untitled"
        )

        #expect(report.notebook.lastPathComponent == "Downloads")
        #expect(report.imported == 2)
        let readmeText = try readString(report.notebook.appending(path: "Readme.md"))
        #expect(readmeText.hasPrefix("# Readme\n![a](../shared.png) ![b](attachments/beside"), "beside it, not above")
        let planText = try readString(report.notebook.appending(path: "Plan.md"))
        #expect(planText == "# Plan\n![c](../Downloads/beside.png)", "not from a folder beside its own")
        #expect(
            try FileManager.default.contentsOfDirectory(atPath: notes.appending(path: "attachments").path).count == 1)
    }

    /// A picture anywhere in the imported folder comes in (review RV-18), such as an Obsidian vault's `attachments`
    /// beside the folder of notes (the owner's choice, 2026-10-01).
    @Test func picturesElsewhereInTheImportedFolderComeIn() throws {
        let source = root.appending(path: "Vault")
        for folder in [source.appending(path: "Notes"), source.appending(path: "attachments"), notes] {
            try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        }
        try Data([7]).write(to: source.appending(path: "attachments/photo.png"))
        try Data("# Trip\n![p](../attachments/photo.png)".utf8).write(to: source.appending(path: "Notes/Trip.md"))

        let report = try Importer.importFolder(source, into: notes)

        let trip = try readString(report.notebook.appending(path: "Trip.md"))
        #expect(trip == "# Trip\n![p](attachments/photo.png)")
        #expect(try Data(contentsOf: notes.appending(path: "attachments/photo.png")) == Data([7]))
    }

    /// A picture's name may hold spaces, as one without a name does: the link is written so that Markdown reads it.
    @Test func aSavedPicturesLinkIsAPicture() throws {
        try FileManager.default.createDirectory(at: notes, withIntermediateDirectories: true)

        let path = try Importer.savePicture(Data([9]), untitledPrefix: "Image", fileExtension: "png", in: notes)

        #expect(!path.contains(" "))
        let name = try #require(path.removingPercentEncoding)
        #expect(FileManager.default.fileExists(atPath: notes.appending(path: name).path))
    }

    /// Every way of writing a picture's link the editor reads, and nothing in a code block, which only looks like one.
    @Test(arguments: [
        ("Shot (1).png", "![a](Shot%20(1).png)", "![a](attachments/Shot%20%281%29.png)"),
        ("my pic.png", "![a|300](<my pic.png>)", "![a|300](<attachments/my%20pic.png>)"),
        ("plain.png", "![a](plain.png 'title')", "![a](attachments/plain.png 'title')"),
        ("plain.png", "```\n![a](plain.png)\n```", "```\n![a](plain.png)\n```"),
    ])
    func aPictureIsRelinkedHoweverItsLinkIsWritten(file: String, link: String, relinked: String) throws {
        let source = root.appending(path: "Export")
        try FileManager.default.createDirectory(at: source, withIntermediateDirectories: true)
        try Data([9]).write(to: source.appending(path: file))
        try Data("---\ntags: [a]\n---\n# Note\r\n\(link)\r\n".utf8).write(to: source.appending(path: "Note.md"))

        let report = try Importer.importFolder(source, into: notes)

        let text = try String(contentsOf: report.notebook.appending(path: "Note.md"), encoding: .utf8)
        #expect(text == "---\ntags: [a]\n---\n# Note\r\n\(relinked)\r\n")
        #expect(report.lostPictures == 0)
    }

    /// Obsidian names a picture anywhere in its vault, which Leaf does not look for: it is told of.
    @Test func anEmbeddedPictureIsCounted() throws {
        let source = root.appending(path: "Vault")
        try FileManager.default.createDirectory(at: source, withIntermediateDirectories: true)
        try Data([9]).write(to: source.appending(path: "a.png"))
        try Data("# Note\n![[a.png|300]] ![[Other note]] [[a.png]] `![[a.png]]`\n```\n![[a.png]]\n```".utf8)
            .write(to: source.appending(path: "Note.md"))

        #expect(try Importer.importFolder(source, into: notes).lostPictures == 1)
    }

    /// A picture in a folder Leaf may not look into is lost, one that is not there was lost before.
    @Test func aPictureOutOfReachIsCounted() throws {
        let source = root.appending(path: "Export")
        let locked = source.appending(path: "img", directoryHint: .isDirectory)
        try FileManager.default.createDirectory(at: locked, withIntermediateDirectories: true)
        try Data([9]).write(to: locked.appending(path: "a.png"))
        let file = source.appending(path: "Note.md")
        try Data("# Note\n![a](img/a.png) ![b](gone.png)".utf8).write(to: file)
        try FileManager.default.setAttributes([.posixPermissions: 0o000], ofItemAtPath: locked.path)
        defer { restorePermissions(of: locked.path) }

        let report = try Importer.importFiles(
            [(file, source)], notebookName: "Export", into: notes, untitledPrefix: "Untitled")

        #expect(report.imported == 1 && report.lostPictures == 1)
    }

    /// A picture that cannot be saved is counted, and its link stays as it was.
    @Test func aPictureThatCannotBeSavedIsCounted() throws {
        let source = root.appending(path: "Export")
        try FileManager.default.createDirectory(at: source, withIntermediateDirectories: true)
        try Data([9]).write(to: source.appending(path: "a.png"))
        let text = "# Note\n![a](a.png) ![b](gone.png)"
        try Data(text.utf8).write(to: source.appending(path: "Note.md"))
        try FileManager.default.createDirectory(at: notes, withIntermediateDirectories: true)
        try Data().write(to: notes.appending(path: "attachments"))  // a file where the folder of pictures would be

        let report = try Importer.importFolder(source, into: notes)

        #expect(report.imported == 1 && report.lostPictures == 1, "the one that is not there was lost before")
        #expect(try readString(report.notebook.appending(path: "Note.md")) == text)
    }

    // MARK: Chosen folders told apart in the list

    /// Chosen folders of one name are listed apart: each by as much of its path's end as no
    /// other chosen folder shares, two called Notes in folders called 2024 too; a name nothing shares stays short.
    @Test func chosenFoldersOfOneNameAreListedApart() {
        let folders = [
            "/Users/a/Work/2024/Notes", "/Users/a/Home/2024/Notes", "/Users/a/Bear/Inbox", "/tmp/x/Notes/Notes",
        ]
        .map { URL(filePath: $0, directoryHint: .isDirectory) }

        let names = Importer.shortNames(of: folders)

        #expect(
            folders.map { names[$0.standardizedFileURL] } == [
                "Work/2024/Notes", "Home/2024/Notes", "Inbox", "Notes/Notes",
            ])
    }

    /// A folder inside a chosen folder never shares a heading with another chosen folder:
    /// `2024` holding a `Notes` beside a chosen `2024/Notes` read apart, and a subfolder keeps its chosen folder's name
    /// in front of it.
    @Test func foldersInsideChosenFoldersAreListedApart() {
        let files = [
            ("/p/Notes/a.md", "/p/Notes"), ("/q/2024/Notes/b.md", "/q/2024/Notes"), ("/r/2024/c.md", "/r/2024"),
            ("/r/2024/Notes/d.md", "/r/2024"), ("/r/2024/Notes/e.md", "/r/2024"), ("/r/2024/Ideas/f.md", "/r/2024"),
        ]
        .map { (file: URL(filePath: $0.0), root: URL(filePath: $0.1, directoryHint: .isDirectory)) }

        #expect(
            Importer.headings(of: files) == [
                "p/Notes", "q/2024/Notes", "2024", "r/2024/Notes", "r/2024/Notes", "2024/Ideas",
            ])
    }
}

@Suite struct ExternalProgramTests {
    private let shell = URL(filePath: "/bin/sh")

    /// More than a pipe holds on both streams: read one after the other, the program would stall on the second.
    @Test func outputAndErrorsAreReadTogether() async throws {
        let script = "yes e | head -c 200000 >&2; yes o | head -c 200000; exit 3"
        let result = try await ExternalProgram.run(shell, arguments: ["-c", script], timeout: .seconds(60))
        #expect(result.status == 3)
        #expect(result.output.count == 200_000 && result.output.prefix(2) == Data("o\n".utf8))
        #expect(result.errors.count == 200_000 && result.errors.prefix(2) == Data("e\n".utf8))
    }

    /// Many in a row: with `waitUntilExit()`, one of the first forty was waited for for good.
    @Test func theEndOfAProgramIsNeverMissed() async throws {
        for _ in 0..<200 {
            let result = try await ExternalProgram.run(shell, arguments: ["-c", "exit 3"], timeout: .seconds(60))
            #expect(result.status == 3)
        }
    }

    /// Also one that does not listen when asked to end, and one that ends as if all went well. Each ends by itself
    /// after 240 s: when the test run is killed, nothing is left to end it.
    @Test(arguments: [
        "sleep 240", "trap '' TERM; exec sleep 240",
        "trap 'exit 0' TERM; echo half; while [ $SECONDS -lt 240 ]; do :; done",
    ])
    func aProgramThatRunsPastItsTimeIsEnded(script: String) async throws {
        let time = await ContinuousClock().measure {
            await #expect(throws: ExternalProgramError.timedOut) {
                try await ExternalProgram.run(shell, arguments: ["-c", script], timeout: .milliseconds(300))
            }
        }
        // Ended, not waited out (240 s); the margin is for a loaded CI runner, where it once took 46 s.
        #expect(time < .seconds(120))
    }
}
