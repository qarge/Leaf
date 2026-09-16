// SPDX-License-Identifier: PolyForm-Noncommercial-1.0.0
// Copyright (c) 2026 <OWNER>

// Test helper, not shipped: saves one note over and over until killed. After each completed save it
// prints the iteration number, so the crash tests know which saves were acknowledged.
//
// Usage: LeafCrashWriter <notes-folder> <recovery-folder>

import Foundation
import LeafCore

let arguments = CommandLine.arguments
guard arguments.count == 3 else {
    FileHandle.standardError.write(Data("usage: LeafCrashWriter <notes-folder> <recovery-folder>\n".utf8))
    exit(2)
}
let store = NoteStore(folder: URL(filePath: arguments[1]), recoveryFolder: URL(filePath: arguments[2]))
var note = try await store.createNote(untitledPrefix: "Untitled")
let payload = String(repeating: "Лист 🍃 leaf 👨‍👩‍👧 line\n", count: 8_000)  // ~300 KB per save

for iteration in 1... {
    note.body = "BEGIN \(iteration)\n\(payload)END \(iteration)\n"
    note = try await store.save(note)
    print(iteration)
    fflush(stdout)
}
