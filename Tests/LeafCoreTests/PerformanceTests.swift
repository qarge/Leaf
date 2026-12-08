// SPDX-License-Identifier: PolyForm-Noncommercial-1.0.0
// Copyright (c) 2026 qarge

import Foundation
import Testing

@testable import LeafCore

/// Budgets are for release builds; `swift test` builds debug code, several times slower, so the assertions are loose
/// and the real numbers are printed (as in MarkdownEngineTests).
@Suite struct PerformanceTests {
    /// The `plain-links` list is made on every write of an encrypted note: read where the text points into the folder,
    /// never by searching the text for each file, which took seconds for a long note and a folder of a thousand
    /// pictures (final review).
    @Test func listingPlainLinksStaysQuickWithAThousandPictures() throws {
        let folder = try TemporaryFolder()
        let attachments = Attachments.folder(in: folder.notes)
        try FileManager.default.createDirectory(at: attachments, withIntermediateDirectories: true)
        for index in 0..<1_000 { try Data([1]).write(to: attachments.appending(path: "Pasted \(index).png")) }
        let line = "Text with **bold**, `code`, [a link](https://example.com), ![[Pasted 7.png]] и кириллица."
        let text = NoteText(parsing: (0..<2_000).map { "\($0) \(line)" }.joined(separator: "\n"))
        var list: String?
        let took = ContinuousClock().measure { list = NoteStore.plainLinks(of: text, notesFolder: folder.notes) }
        print("plain-links of a 2,000-line note, 1,000 pictures: \(took)")
        #expect(list == "Pasted%207.png")
        #expect(took < .seconds(2))
    }
}
