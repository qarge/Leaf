// SPDX-License-Identifier: PolyForm-Noncommercial-1.0.0
// Copyright (c) 2026 qarge

import Foundation
import Testing

@testable import LeafCore

/// Kills a real process that is saving a note with SIGKILL at random moments, then checks that the file is never
/// partial and that recovery never loses a save the writer had already completed.
@Suite struct CrashRecoveryTests {
    private static let rounds = 100

    @Test(arguments: [1])
    func sigkillDuringSavesNeverCorruptsOrLosesAcknowledgedText(seed: UInt64) async throws {
        let writer = try Self.writerExecutable()
        var random = SeededGenerator(state: seed)
        var roundsWithAcknowledgedSaves = 0

        for round in 1...Self.rounds {
            let folder = try TemporaryFolder()
            let process = Process()
            process.executableURL = writer
            process.arguments = [folder.notes.path, folder.recovery.path]
            let output = Pipe()
            process.standardOutput = output
            // waitUntilExit() spins a run loop and can hang on a Swift concurrency thread; await the handler instead.
            let (exited, exit) = AsyncStream.makeStream(of: Void.self)
            process.terminationHandler = { _ in exit.finish() }
            try process.run()
            try output.fileHandleForWriting.close()  // otherwise reading never sees EOF after the kill
            // The moment of the kill is what this test tries out, not a wait for something.
            try await Task.sleep(for: .milliseconds(Int.random(in: 20...200, using: &random)))
            kill(process.processIdentifier, SIGKILL)
            for await _ in exited {}

            let printed = String(decoding: output.fileHandleForReading.readDataToEndOfFile(), as: UTF8.self)
            let acknowledged = printed.split(separator: "\n").compactMap { Int($0) }.last ?? 0
            if acknowledged > 0 { roundsWithAcknowledgedSaves += 1 }

            // Before recovery: every note file on disk is a complete version.
            for file in try folder.markdownFiles() {
                #expect(Self.iteration(ofCompleteNote: try readString(file)) != nil, "partial file in round \(round)")
            }

            // After recovery: the note holds a complete version at least as new as the last acknowledged save.
            _ = try await NoteStore(folder: folder.notes, recoveryFolder: folder.recovery).recoverPendingSaves()
            let files = try folder.markdownFiles()
            #expect(files.count <= 1, "unexpected conflict copies in round \(round): \(files)")
            #expect(try folder.journalFiles().isEmpty)
            if acknowledged > 0 {
                let file = try #require(files.first)
                let recovered = try #require(Self.iteration(ofCompleteNote: try readString(file)))
                #expect(recovered >= acknowledged, "round \(round): lost save \(acknowledged), file has \(recovered)")
            }
        }
        #expect(roundsWithAcknowledgedSaves > Self.rounds / 3, "writer was killed too early to test much")
    }

    /// The iteration number if `text` is a whole note written by LeafCrashWriter, byte count included.
    private static func iteration(ofCompleteNote text: String) -> Int? {
        let body = NoteText(parsing: text).body
        guard body.hasSuffix("\n"), let firstBreak = body.firstIndex(of: "\n"),
            let lastBreak = body.dropLast().lastIndex(of: "\n")
        else { return nil }
        let begin = body[..<firstBreak]
        let end = body[body.index(after: lastBreak)...].dropLast()
        guard begin.hasPrefix("BEGIN "), end.hasPrefix("END "), let number = Int(begin.dropFirst(6)),
            Int(end.dropFirst(4)) == number
        else { return nil }
        let payloadBytes = "Лист 🍃 leaf 👨‍👩‍👧 line\n".utf8.count * 8_000
        return body.utf8.count == payloadBytes + begin.utf8.count + end.utf8.count + 2 ? number : nil
    }

    /// LeafCrashWriter is built next to the test bundle by `swift test`.
    private static func writerExecutable() throws -> URL {
        let buildFolders =
            Bundle.allBundles.map { $0.bundleURL.deletingLastPathComponent() }
            + [URL(filePath: #filePath).deletingLastPathComponent().appending(path: "../../.build/debug").standardized]
        for folder in buildFolders {
            let candidate = folder.appending(path: "LeafCrashWriter")
            if FileManager.default.isExecutableFile(atPath: candidate.path) { return candidate }
        }
        throw CocoaError(.fileNoSuchFile, userInfo: [NSDebugDescriptionErrorKey: "LeafCrashWriter not built"])
    }
}
