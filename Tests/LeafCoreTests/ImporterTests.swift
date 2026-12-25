// SPDX-License-Identifier: PolyForm-Noncommercial-1.0.0
// Copyright (c) 2026 qarge

import Foundation
import Testing

@testable import LeafCore

struct HTMLToMarkdownTests {
    @Test func linesHeadingsAndInlineStyles() {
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

    @Test func nestedListsAndTables() {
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

    /// The type of a `data:` picture becomes a file's extension: only picture formats are taken, never a path or a
    /// type the Finder would run (`.terminal`, `.command`, `.fileloc`).
    @Test func dataAddressesOfOtherTypesAreDropped() {
        let bytes = Data([1, 2, 3]).base64EncodedString()
        for type in ["../../../evil", "png/../../x", "terminal", "command", "fileloc", "svg+xml", ""] {
            var handedOver = false
            let markdown = HTMLToMarkdown.convert("<img src=\"data:image/\(type);base64,\(bytes)\">") { _, _ in
                handedOver = true
                return "attachments/a"
            }
            #expect(!handedOver, "data:image/\(type)")
            #expect(markdown.isEmpty)
        }
        for (type, fileExtension) in [("png", "png"), ("PNG", "png"), ("gif", "gif"), ("heic", "heic")] {
            var received: String?
            _ = HTMLToMarkdown.convert("<img src=\"data:image/\(type);base64,\(bytes)\">") { _, ext in
                received = ext
                return "attachments/a"
            }
            #expect(received == fileExtension, "data:image/\(type)")
        }
    }
}

struct ImporterTests {
    private func temporaryFolder() throws -> URL {
        let url = FileManager.default.temporaryDirectory.appending(path: "ImporterTests-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: url, withIntermediateDirectories: true)
        return url
    }

    @Test func aFolderIsCopiedByteForByteIntoANewNotebookAndTheSourceStaysUntouched() throws {
        let root = try temporaryFolder()
        defer { try? FileManager.default.removeItem(at: root) }
        let source = root.appending(path: "Bear Export")
        let notes = root.appending(path: "notes")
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
        let trip = try String(contentsOf: report.notebook.appending(path: "Trip.md"), encoding: .utf8)
        #expect(trip == "# Trip\n![view](attachments/view 1.png \"t\") ![web](https://x.org/a.png)")
        #expect(try Data(contentsOf: notes.appending(path: "attachments/view 1.png")) == Data([9, 9]))
        #expect(try FileManager.default.subpathsOfDirectory(atPath: source.path).sorted() == before)
        #expect(try Data(contentsOf: source.appending(path: "Odd.md")) == Data(odd.utf8))

        let chosen = try Importer.importFolder(source, files: [source.appending(path: "Odd.md")], into: notes)
        #expect(chosen.imported == 1, "only the chosen files")
        #expect(try FileManager.default.contentsOfDirectory(atPath: chosen.notebook.path) == ["Odd 🌿.md"])
    }

    /// Audit SEC-7: only pictures inside the imported folder are copied. A folder beside it whose name merely starts
    /// the same way, or a link that leads out of it, stays where it is.
    @Test func picturesOutsideTheImportedFolderAreLeftAlone() throws {
        let root = try temporaryFolder()
        defer { try? FileManager.default.removeItem(at: root) }
        let source = root.appending(path: "Export")
        let notes = root.appending(path: "notes")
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

        #expect(try String(contentsOf: report.notebook.appending(path: "Note.md"), encoding: .utf8) == text)
        #expect(!FileManager.default.fileExists(atPath: notes.appending(path: "attachments").path))
    }

    /// A link to a file that is no picture copies nothing, even from inside the imported folder: a key or a document
    /// beside a chosen note stays where it is (review of the file import, 2026-12-15).
    @Test func onlyPictureFilesComeIn() throws {
        let root = try temporaryFolder()
        defer { try? FileManager.default.removeItem(at: root) }
        let source = root.appending(path: "Export")
        let notes = root.appending(path: "notes")
        for folder in [source, notes] {
            try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        }
        try Data([1]).write(to: source.appending(path: "id_ed25519"))
        try Data([2]).write(to: source.appending(path: "statement.pdf"))
        try Data([3]).write(to: source.appending(path: "view.JPG"))
        try Data("# N\n![a](id_ed25519) ![b](statement.pdf) ![c](view.JPG)".utf8).write(
            to: source.appending(path: "N.md"))

        let report = try Importer.importFolder(source, into: notes)

        let imported = try String(contentsOf: report.notebook.appending(path: "N.md"), encoding: .utf8)
        #expect(imported.hasPrefix("# N\n![a](id_ed25519) ![b](statement.pdf) ![c](attachments/view"))
        let attachments = try FileManager.default.contentsOfDirectory(atPath: notes.appending(path: "attachments").path)
        #expect(attachments.count == 1 && attachments[0].hasSuffix(".JPG"), "the picture alone")
    }

    /// Files chosen on their own (review of the file import, 2026-12-15): each takes pictures from its own folder
    /// only, never from a folder the files merely share, and the notebook has the name given.
    @Test func chosenFilesTakePicturesFromTheirOwnFolders() throws {
        let root = try temporaryFolder()
        defer { try? FileManager.default.removeItem(at: root) }
        let downloads = root.appending(path: "Downloads")
        let documents = root.appending(path: "Documents")
        let notes = root.appending(path: "notes")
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
        let readmeText = try String(contentsOf: report.notebook.appending(path: "Readme.md"), encoding: .utf8)
        #expect(readmeText.hasPrefix("# Readme\n![a](../shared.png) ![b](attachments/beside"), "beside it, not above")
        let planText = try String(contentsOf: report.notebook.appending(path: "Plan.md"), encoding: .utf8)
        #expect(planText == "# Plan\n![c](../Downloads/beside.png)", "not from a folder beside its own")
        #expect(
            try FileManager.default.contentsOfDirectory(atPath: notes.appending(path: "attachments").path).count == 1)
    }

    /// What chosen items bring in (reviews of the file import, 2026-12-15): each file once, the text files of a
    /// chosen folder with that folder as where their pictures come from, the widest chosen folder when a file is in
    /// two or is also chosen on its own, and a file chosen alone with its own folder, never one the items only share.
    @Test func chosenItemsGiveEachFileTheWidestChosenFolder() throws {
        let root = try temporaryFolder()
        defer { try? FileManager.default.removeItem(at: root) }
        let outer = root.appending(path: "P/A")
        let inner = outer.appending(path: "B")
        let alone = root.appending(path: "Q")
        for folder in [inner, alone] {
            try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        }
        for file in [outer.appending(path: "a.md"), inner.appending(path: "b.md"), alone.appending(path: "q.md")] {
            try Data("# x".utf8).write(to: file)
        }

        let files = Importer.files(choosing: [
            outer.appending(path: "a.md"), inner, outer, alone.appending(path: "q.md"),
        ])

        let roots = Dictionary(uniqueKeysWithValues: files.map { ($0.file.lastPathComponent, $0.root.path) })
        #expect(files.count == 3, "each file once")
        #expect(roots == ["a.md": outer.path, "b.md": outer.path, "q.md": alone.path])
    }

    /// Chosen folders of one name are listed apart (a review of 2026-12-15): each by as much of its path's end as no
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

    /// A folder inside a chosen folder never shares a heading with another chosen folder (a review of 2026-12-15):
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

    /// Review RV-18 (the owner's choice): a picture anywhere in the imported folder comes in, such as an Obsidian
    /// vault's `attachments` beside the folder of notes.
    @Test func picturesElsewhereInTheImportedFolderComeIn() throws {
        let root = try temporaryFolder()
        defer { try? FileManager.default.removeItem(at: root) }
        let source = root.appending(path: "Vault")
        let notes = root.appending(path: "notes")
        for folder in [source.appending(path: "Notes"), source.appending(path: "attachments"), notes] {
            try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        }
        try Data([7]).write(to: source.appending(path: "attachments/photo.png"))
        try Data("# Trip\n![p](../attachments/photo.png)".utf8).write(to: source.appending(path: "Notes/Trip.md"))

        let report = try Importer.importFolder(source, into: notes)

        let trip = try String(contentsOf: report.notebook.appending(path: "Trip.md"), encoding: .utf8)
        #expect(trip == "# Trip\n![p](attachments/photo.png)")
        #expect(try Data(contentsOf: notes.appending(path: "attachments/photo.png")) == Data([7]))
    }

    @Test func notesFromAnotherAppNeverTakeAnExistingName() throws {
        let notes = try temporaryFolder()
        defer { try? FileManager.default.removeItem(at: notes) }
        let created = Date(timeIntervalSince1970: 1_500_000_000)
        let report = try Importer.importNotes(
            [
                .init(markdown: "Same", created: created), .init(markdown: "Same"),
                .init(markdown: "Same\nother"),
            ], notebookName: "Apple Notes", into: notes, untitledPrefix: "Untitled")
        let names = try FileManager.default.contentsOfDirectory(atPath: report.notebook.path).sorted()
        #expect(names == ["Same 2.md", "Same 3.md", "Same.md"])
        #expect(try String(contentsOf: report.notebook.appending(path: "Same 3.md"), encoding: .utf8) == "Same\nother")
        let first = try report.notebook.appending(path: "Same.md").resourceValues(forKeys: [.creationDateKey])
        #expect(first.creationDate == created)
    }
}

struct ExternalProgramTests {
    private let shell = URL(filePath: "/bin/sh")

    /// More than a pipe holds on both streams: read one after the other, the program would stall on the second.
    @Test func readsOutputAndErrorsTogether() async throws {
        let script = "yes e | head -c 200000 >&2; yes o | head -c 200000; exit 3"
        let result = try await ExternalProgram.run(shell, arguments: ["-c", script], timeout: .seconds(20))
        #expect(result.status == 3)
        #expect(result.output.count == 200_000 && result.output.prefix(2) == Data("o\n".utf8))
        #expect(result.errors.count == 200_000 && result.errors.prefix(2) == Data("e\n".utf8))
    }

    /// Also one that does not listen when asked to end, and one that ends as if all went well.
    @Test(arguments: ["sleep 30", "trap '' TERM; exec sleep 30", "trap 'exit 0' TERM; echo half; while :; do :; done"])
    func endsAProgramThatRunsPastItsTime(_ script: String) async throws {
        let started = ContinuousClock.now
        await #expect(throws: ExternalProgramError.timedOut) {
            try await ExternalProgram.run(shell, arguments: ["-c", script], timeout: .milliseconds(300))
        }
        // Ended, not waited out (30 s); the margin is for a loaded CI runner, where it once took 11 s.
        #expect(ContinuousClock.now - started < .seconds(25))
    }
}
