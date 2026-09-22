// SPDX-License-Identifier: PolyForm-Noncommercial-1.0.0
// Copyright (c) 2026 qarge

import Foundation
import Testing

@testable import LeafCore

@MainActor
@Suite struct AutosaverTests {
    struct SaveFailed: Error {}

    @MainActor final class Counter {
        var saves = 0
        var failuresLeft = 0
        var errors = 0
        /// While set, a save waits here until the test lets it finish.
        var holdSaves = false
        var held: CheckedContinuation<Void, Never>?
    }

    let clock = TestClock()
    let counter = Counter()

    func makeAutosaver() -> Autosaver<TestClock> {
        let counter = counter
        let autosaver = Autosaver(clock: clock) {
            if counter.holdSaves { await withCheckedContinuation { counter.held = $0 } }
            if counter.failuresLeft > 0 {
                counter.failuresLeft -= 1
                throw SaveFailed()
            }
            counter.saves += 1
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
        await settle()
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
        await settle()
        #expect(counter.saves == 1)
        #expect(autosaver.hasUnsavedChanges)
    }

    /// Audit DS-1: "no unsaved changes" is not "nothing being saved". The app must not load an outside change
    /// into the editor while a save of the editor's text is still running.
    @Test func aRunningSaveIsNotIdle() async throws {
        let autosaver = makeAutosaver()
        #expect(autosaver.isIdle)
        counter.holdSaves = true
        autosaver.noteChanged()
        clock.advance(by: .milliseconds(300))
        #expect(await eventually { counter.held != nil })
        #expect(!autosaver.hasUnsavedChanges, "the text is handed to the save…")
        #expect(!autosaver.isIdle, "…but the save has not finished")

        counter.holdSaves = false
        counter.held?.resume()
        #expect(await eventually { autosaver.isIdle })
        #expect(counter.saves == 1)
    }

    @Test func flushSavesImmediatelyAndOnlyWhenNeeded() async throws {
        let autosaver = makeAutosaver()
        try await autosaver.flush()
        #expect(counter.saves == 0)

        autosaver.noteChanged()
        try await autosaver.flush()
        #expect(counter.saves == 1)
        #expect(!autosaver.hasUnsavedChanges)

        clock.advance(by: .seconds(5))  // the cancelled timers must not save again
        await settle()
        #expect(counter.saves == 1)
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
}
