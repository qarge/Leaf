// SPDX-License-Identifier: PolyForm-Noncommercial-1.0.0
// Copyright (c) 2026 qarge

import Foundation
import Testing

@testable import LeafCore

private enum TestError: Error, Sendable { case saveFailed }

@MainActor
@Suite struct AutosaverTests {
    @MainActor final class Counter {
        var saves = 0
        var failuresLeft = 0
        var errors = 0
        /// While set, a save waits here until the test lets it finish.
        var isHoldingSaves = false
        var held: CheckedContinuation<Void, Never>?
        /// The saves and the other writes, in the order they ran.
        var writes: [String] = []
    }

    let clock = TestClock()
    let counter = Counter()

    // MARK: When the text is saved

    private func makeAutosaver() -> Autosaver<TestClock> {
        let counter = counter
        let autosaver = Autosaver(clock: clock) {
            if counter.isHoldingSaves { await withCheckedContinuation { counter.held = $0 } }
            if counter.failuresLeft > 0 {
                counter.failuresLeft -= 1
                throw TestError.saveFailed
            }
            counter.saves += 1
            counter.writes.append("save")
        }
        autosaver.onError = { _ in counter.errors += 1 }
        return autosaver
    }

    @Test func debounceCoalescesQuickEdits() async {
        let autosaver = makeAutosaver()
        for _ in 0..<5 {
            autosaver.noteChanged()
            clock.advance(by: .milliseconds(100))
        }
        #expect(await eventually { clock.sleeperCount == 2 }, "the last debounce and the longest delay wait")
        #expect(counter.saves == 0)

        clock.advance(by: .milliseconds(200))  // 300 ms after the last edit
        #expect(await eventually { counter.saves == 1 })
        #expect(!autosaver.hasUnsavedChanges)
    }

    @Test func continuousTypingStillSavesWithinMaxDelay() async {
        let autosaver = makeAutosaver()
        for _ in 0..<20 {  // an edit every 100 ms: the debounce alone would never fire
            autosaver.noteChanged()
            clock.advance(by: .milliseconds(100))
        }
        #expect(await eventually { counter.saves == 1 })  // 2 s after the first edit
        autosaver.noteChanged()
        #expect(await eventually { clock.sleeperCount == 2 })
        #expect(counter.saves == 1)
        #expect(autosaver.hasUnsavedChanges)
    }

    /// "No unsaved changes" is not "nothing being saved": the app must not load an outside change into the editor while
    /// a save of the editor's text is still running (audit DS-1).
    @Test func aRunningSaveIsNotIdle() async throws {
        let autosaver = makeAutosaver()
        #expect(autosaver.isIdle)
        counter.isHoldingSaves = true
        autosaver.noteChanged()
        clock.advance(by: .milliseconds(300))
        #expect(await eventually { counter.held != nil })
        #expect(!autosaver.hasUnsavedChanges, "the text is handed to the save…")
        #expect(!autosaver.isIdle, "…but the save has not finished")

        counter.isHoldingSaves = false
        counter.held?.resume()
        #expect(await eventually { autosaver.isIdle })
        #expect(counter.saves == 1)
    }

    @Test func flushSavesImmediatelyAndOnlyWhenNeeded() async throws {
        let autosaver = makeAutosaver()
        try await autosaver.flush()
        #expect(counter.saves == 0)

        autosaver.noteChanged()
        #expect(await eventually { clock.sleeperCount == 2 })
        try await autosaver.flush()
        #expect(counter.saves == 1)
        #expect(!autosaver.hasUnsavedChanges)

        #expect(await eventually { clock.sleeperCount == 0 }, "both timers are cancelled")
        clock.advance(by: .seconds(5))
        autosaver.noteChanged()
        try await autosaver.flush()
        #expect(counter.saves == 2, "one for each flush, none for a timer")
    }

    /// New Note, ⌘E and the rest save the note first: a key pressed while that save runs is saved too before they go
    /// on, or they would take it for text that could not be saved.
    @Test func aFlushAlsoSavesWhatIsTypedWhileItRuns() async throws {
        let autosaver = makeAutosaver()
        let counter = counter
        counter.isHoldingSaves = true
        autosaver.noteChanged()
        let flush = Task { try await autosaver.flush() }
        #expect(await eventually { counter.held != nil })
        autosaver.noteChanged()

        counter.isHoldingSaves = false
        counter.held?.resume()
        try await flush.value
        #expect(counter.saves == 2)
        #expect(autosaver.isIdle)
    }

    @Test func failedSaveStaysUnsavedAndIsRetried() async {
        counter.failuresLeft = 1
        let autosaver = makeAutosaver()

        autosaver.noteChanged()
        clock.advance(by: .milliseconds(300))
        #expect(await eventually { counter.errors == 1 })
        #expect(autosaver.hasUnsavedChanges)

        clock.advance(by: .seconds(2))
        #expect(await eventually { counter.saves == 1 })
        #expect(!autosaver.hasUnsavedChanges)
    }

    // MARK: Other writes of the file

    /// A pin written while the editor saves: the save waits for it, so it reads the pinned note and never writes the
    /// older keys over the pin.
    @Test func aSaveAskedForDuringAnotherWriteWaitsForIt() async throws {
        let autosaver = makeAutosaver()
        let counter = counter
        let pin = Task {
            try await autosaver.inTurn {
                await withCheckedContinuation { counter.held = $0 }
                counter.writes.append("pin")
            }
        }
        #expect(await eventually { counter.held != nil })
        #expect(!autosaver.isIdle, "a write is running")
        autosaver.noteChanged()
        let flush = Task { try await autosaver.flush() }
        #expect(await eventually { !autosaver.hasUnsavedChanges }, "the save has the text")
        #expect(counter.writes.isEmpty, "the save waits for the pin")

        counter.held?.resume()
        try await pin.value
        try await flush.value
        #expect(counter.writes == ["pin", "save"])
        #expect(autosaver.isIdle)
    }

    /// A save asked for during a write in turn has taken the text (`hasUnsavedChanges` is false) but reads it only
    /// after the write: until then the text is still to save, and a write that empties the editor (the lock) must not
    /// go on.
    @Test func aSaveWaitingBehindAWriteStillHasTextToSave() async throws {
        let autosaver = makeAutosaver()
        let counter = counter
        let pin = Task { try await autosaver.inTurn { await withCheckedContinuation { counter.held = $0 } } }
        #expect(await eventually { counter.held != nil })
        #expect(!autosaver.hasTextToSave)
        autosaver.noteChanged()
        let flush = Task { try await autosaver.flush() }
        #expect(await eventually { !autosaver.hasUnsavedChanges })
        #expect(autosaver.hasTextToSave, "taken by a save that has not read it yet")

        counter.held?.resume()
        try await pin.value
        try await flush.value
        #expect(!autosaver.hasTextToSave)
        #expect(counter.saves == 1)
    }

    /// The other way round: a pin asked for while a save runs is written after it.
    @Test func anotherWriteWaitsForTheRunningSave() async throws {
        let autosaver = makeAutosaver()
        let counter = counter
        counter.isHoldingSaves = true
        autosaver.noteChanged()
        clock.advance(by: .milliseconds(300))
        #expect(await eventually { counter.held != nil })
        let pin = Task {
            counter.writes.append("pin asked for")
            try await autosaver.inTurn { counter.writes.append("pin") }
        }
        #expect(await eventually { !counter.writes.isEmpty })
        #expect(counter.writes == ["pin asked for"], "the pin waits for the save")

        counter.isHoldingSaves = false
        counter.held?.resume()
        try await pin.value
        #expect(counter.writes == ["pin asked for", "save", "pin"])
    }

    /// A pin that fails is the caller's to report: it is no failed save, so nothing is reported for the text, and
    /// flushing or switching notes afterwards goes on.
    @Test func aFailedWriteIsNoFailedSave() async throws {
        let autosaver = makeAutosaver()
        await #expect(throws: TestError.saveFailed) { try await autosaver.inTurn { throw TestError.saveFailed } }
        #expect(counter.errors == 0)
        #expect(autosaver.isIdle)
        #expect(!autosaver.hasUnsavedChanges)
        try await autosaver.flush()
    }
}
