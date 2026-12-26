// SPDX-License-Identifier: PolyForm-Noncommercial-1.0.0
// Copyright (c) 2026 qarge

import AppKit
import SwiftUI
import Testing

@testable import Editor

@Suite struct ScrollTests {
    private final class FlippedView: NSView {
        override var isFlipped: Bool { true }
    }

    private static let middle = NSPoint(x: 150, y: 200)

    // MARK: Scroll events and a view to scroll

    /// A scroll event as a trackpad sends it (precise points, a gesture phase) or as a mouse wheel does (lines).
    private static func scrollEvent(
        deltaY: Int32, deltaX: Int32 = 0, phase: NSEvent.Phase = .changed, momentum: NSEvent.Phase = [],
        isWheel: Bool = false
    ) throws -> NSEvent {
        let event = try #require(
            CGEvent(
                scrollWheelEvent2Source: nil, units: isWheel ? .line : .pixel, wheelCount: 2, wheel1: deltaY,
                wheel2: deltaX, wheel3: 0))
        event.setIntegerValueField(.scrollWheelEventIsContinuous, value: isWheel ? 0 : 1)
        if !isWheel {
            event.setIntegerValueField(.scrollWheelEventPointDeltaAxis1, value: Int64(deltaY))
            event.setIntegerValueField(.scrollWheelEventPointDeltaAxis2, value: Int64(deltaX))
        }
        // Core Graphics numbers the phases its own way: began 1, changed 2, ended 4; momentum began 1, changed 2,
        // ended 3.
        func number(_ phase: NSEvent.Phase, ended: Int64) -> Int64 {
            switch phase {
            case .began: 1
            case .changed: 2
            case .ended: ended
            default: 0
            }
        }
        event.setIntegerValueField(.scrollWheelEventScrollPhase, value: isWheel ? 0 : number(phase, ended: 4))
        event.setIntegerValueField(.scrollWheelEventMomentumPhase, value: number(momentum, ended: 3))
        return try #require(NSEvent(cgEvent: event))
    }

    /// A window with a scroll view over a tall flipped document.
    private static func tallDocument(height: CGFloat = 2000) -> (NSWindow, NSScrollView) {
        let scrollView = NSScrollView(frame: NSRect(x: 0, y: 0, width: 300, height: 400))
        scrollView.hasVerticalScroller = true
        scrollView.documentView = FlippedView(frame: NSRect(x: 0, y: 0, width: 300, height: height))
        return (makeWindow(size: scrollView.frame.size, showing: scrollView), scrollView)
    }

    @Test func theEventsCarryWhatATrackpadAndAWheelSend() throws {
        let trackpad = try Self.scrollEvent(deltaY: -40, phase: .began)
        #expect(trackpad.scrollingDeltaY == -40)
        #expect(trackpad.hasPreciseScrollingDeltas)
        #expect(trackpad.phase == .began)
        #expect(try Self.scrollEvent(deltaY: -40, phase: [], momentum: .changed).momentumPhase == .changed)
        #expect(try Self.scrollEvent(deltaY: -40, phase: .ended).phase == .ended)
        #expect(try !Self.scrollEvent(deltaY: -3, isWheel: true).hasPreciseScrollingDeltas)
    }

    // MARK: One view

    @Test func theViewMovesExactlyAsFarAsTheFingers() throws {
        let (window, scrollView) = Self.tallDocument()
        defer { window.close() }
        let clip = scrollView.contentView
        #expect(DirectScrolling.handle(try Self.scrollEvent(deltaY: -40, phase: .began), at: Self.middle, in: window))
        #expect(clip.bounds.origin.y == 40)  // fingers up: further down the document
        #expect(DirectScrolling.handle(try Self.scrollEvent(deltaY: 15), at: Self.middle, in: window))
        #expect(clip.bounds.origin.y == 25)
        #expect(DirectScrolling.handle(try Self.scrollEvent(deltaY: -3, isWheel: true), at: Self.middle, in: window))
        #expect(clip.bounds.origin.y == 25 + 3 * DirectScrolling.lineStep)
    }

    @Test func aSwipeGlidesOnAndStopsDeadAtTheEnd() throws {
        let (window, scrollView) = Self.tallDocument()
        defer { window.close() }
        let clip = scrollView.contentView
        let lastTop = 2000 - clip.bounds.height
        _ = DirectScrolling.handle(try Self.scrollEvent(deltaY: -100, phase: .began), at: Self.middle, in: window)
        _ = DirectScrolling.handle(try Self.scrollEvent(deltaY: 0, phase: .ended), at: Self.middle, in: window)
        _ = DirectScrolling.handle(
            try Self.scrollEvent(deltaY: -300, phase: [], momentum: .began), at: Self.middle, in: window)
        #expect(clip.bounds.origin.y == 400, "the momentum after the fingers lift carries the view on")

        // Far more momentum than there is text left: the view stops at the end and stays there.
        for _ in 0..<20 {
            #expect(
                DirectScrolling.handle(
                    try Self.scrollEvent(deltaY: -400, phase: [], momentum: .changed), at: Self.middle, in: window),
                "momentum is used up, never passed on")
            #expect(clip.bounds.origin.y <= lastTop, "never past the end, not even for a moment")
        }
        _ = DirectScrolling.handle(
            try Self.scrollEvent(deltaY: 0, phase: [], momentum: .ended), at: Self.middle, in: window)
        #expect(clip.bounds.origin.y == lastTop)
    }

    @Test func theViewStopsDeadAtBothEndsAndNeverMovesSideways() throws {
        let (window, scrollView) = Self.tallDocument()
        defer { window.close() }
        let clip = scrollView.contentView
        let lastTop = 2000 - clip.bounds.height
        for _ in 0..<30 {
            _ = DirectScrolling.handle(try Self.scrollEvent(deltaY: -300, deltaX: -50), at: Self.middle, in: window)
        }
        #expect(clip.bounds.origin == NSPoint(x: 0, y: lastTop))
        for _ in 0..<30 {
            _ = DirectScrolling.handle(try Self.scrollEvent(deltaY: 300, deltaX: 50), at: Self.middle, in: window)
        }
        #expect(clip.bounds.origin == .zero)
    }

    // MARK: Views in views

    @Test func aGestureAndItsMomentumStayWithTheViewItStartedIn() throws {
        let (window, outer) = Self.tallDocument()
        defer { window.close() }
        let inner = NSScrollView(frame: NSRect(x: 0, y: 0, width: 300, height: 200))
        inner.documentView = FlippedView(frame: NSRect(x: 0, y: 0, width: 300, height: 1000))
        outer.documentView?.addSubview(inner)
        let overInner = inner.convert(NSPoint(x: 150, y: 100), to: nil)
        let belowInner = NSPoint(x: 150, y: 50)  // the outer view, under the inner one

        _ = DirectScrolling.handle(try Self.scrollEvent(deltaY: -40, phase: .began), at: belowInner, in: window)
        _ = DirectScrolling.handle(try Self.scrollEvent(deltaY: -40), at: overInner, in: window)
        _ = DirectScrolling.handle(
            try Self.scrollEvent(deltaY: -40, phase: [], momentum: .began), at: overInner, in: window)
        #expect(outer.contentView.bounds.origin.y == 120, "the pointer drifted over another view; the gesture stays")
        #expect(inner.contentView.bounds.origin.y == 0)
        _ = DirectScrolling.handle(
            try Self.scrollEvent(deltaY: 0, phase: [], momentum: .ended), at: overInner, in: window)

        // The outer view has moved up by 120 points, so only the inner view's lowest 80 points still show (a scroll
        // view is flipped: y counts from its top).
        let pointNow = inner.convert(NSPoint(x: 150, y: 160), to: nil)
        _ = DirectScrolling.handle(try Self.scrollEvent(deltaY: -30, phase: .began), at: pointNow, in: window)
        #expect(inner.contentView.bounds.origin.y == 30, "a new gesture scrolls the view under the pointer")
        #expect(outer.contentView.bounds.origin.y == 120)
    }

    @Test func aViewThatFitsLeavesTheScrollToTheOneAroundIt() throws {
        let (window, outer) = Self.tallDocument()
        defer { window.close() }
        let inner = NSScrollView(frame: NSRect(x: 0, y: 0, width: 300, height: 300))
        inner.documentView = FlippedView(frame: NSRect(x: 0, y: 0, width: 300, height: 100))
        outer.documentView?.addSubview(inner)
        _ = DirectScrolling.handle(
            try Self.scrollEvent(deltaY: -40, phase: .began), at: NSPoint(x: 150, y: 300), in: window)
        #expect(outer.contentView.bounds.origin.y == 40, "the outer view scrolls")

        inner.documentView?.setFrameSize(NSSize(width: 300, height: 1000))
        let before = outer.contentView.bounds.origin.y
        let point = inner.convert(NSPoint(x: 150, y: 150), to: nil)
        _ = DirectScrolling.handle(try Self.scrollEvent(deltaY: -40, phase: .began), at: point, in: window)
        #expect(inner.contentView.bounds.origin.y == 40, "the inner view has room, so it scrolls")
        #expect(outer.contentView.bounds.origin.y == before)
    }

    // MARK: Leaf's own views

    @Test func theNoteScrollsWithinItsText() async throws {
        let (editor, window) = makeEditor()
        defer { window.close() }
        editor.load(marked: "‸" + (0..<400).map { "Line \($0) with a few words" }.joined(separator: "\n"))
        window.layoutIfNeeded()
        let clip = editor.scrollView.contentView
        let point = NSPoint(x: 200, y: 200)
        _ = DirectScrolling.handle(try Self.scrollEvent(deltaY: -120, phase: .began), at: point, in: window)
        #expect(clip.bounds.origin.y == 120)

        // TextKit measures the lines as they come into view, so the text's end moves until all of them have. It is
        // where AppKit puts it, room below the text included, so the scroller reads exactly 1.
        func end() -> CGFloat { editor.textView.frame.maxY - clip.bounds.height + clip.contentInsets.bottom }
        let swipe = try Self.scrollEvent(deltaY: -400)
        for _ in 0..<400 { _ = DirectScrolling.handle(swipe, at: point, in: window) }
        #expect(
            await eventually {
                _ = DirectScrolling.handle(swipe, at: point, in: window)
                return clip.bounds.origin.y == end()
            }, "at the very end")
        _ = DirectScrolling.handle(swipe, at: point, in: window)
        #expect(clip.bounds.origin.y == end(), "and never past it")
        #expect(clip.bounds.origin.x == 0)
    }

    /// Leaving a table is where the text's height changes most: its last row is drawn again as a cell.
    @Test func typingOnTheLastLineNeverScrollsBack() throws {
        let (editor, window) = makeEditor()
        defer { window.close() }
        let clip = editor.scrollView.contentView
        /// Where the view stands once a key's edit is drawn, as between two key presses. Asking the editor for a line's
        /// place here would lay the text out and hide the fault.
        func drawn() -> CGFloat {
            for _ in 0..<10 {
                window.displayIfNeeded()
                endUndoGroup()
            }
            return clip.bounds.minY
        }
        let lines = (1...30).map { "Line \($0)" }.joined(separator: "\n")
        editor.load(marked: "‸" + lines + "\n\n| Day | Place |\n|---|---|\n| Monday | Kyoto |")
        _ = drawn()
        editor.textView.moveToEndOfDocument(nil)
        var top = drawn()
        editor.textView.insertNewline(nil)  // a new row
        _ = drawn()
        editor.textView.insertNewline(nil)  // and out of the table
        for key in ["Return", "a", "b", "c"] {
            if key != "Return" { editor.type(key) }
            let now = drawn()
            #expect(now >= top, "\(key) moved the text back from \(top) to \(now)")
            top = now
        }
        let last = try #require(editor.containerRect(of: try editor.range(marked: "«abc»")))
        #expect(last.maxY + editor.textView.textContainerOrigin.y <= clip.bounds.maxY, "the line typed is in view")
    }

    @Test func aSwiftUIScrollViewScrollsTheSameWay() async throws {
        let rows = NSHostingView(
            rootView: ScrollView {
                VStack(spacing: 0) {
                    ForEach(0..<100, id: \.self) { Text("Row \($0)").frame(height: 30) }
                }
                .frame(maxWidth: .infinity)
            })
        let window = makeWindow(size: NSSize(width: 300, height: 400), showing: rows)
        defer { window.close() }
        window.layoutIfNeeded()
        #expect(await eventually { (Self.firstScrollView(in: rows)?.documentView?.frame.height ?? 0) >= 3000 })
        let scrollView = try #require(Self.firstScrollView(in: rows))
        _ = DirectScrolling.handle(try Self.scrollEvent(deltaY: -90, phase: .began), at: Self.middle, in: window)
        #expect(scrollView.contentView.bounds.origin.y == 90)
    }

    private static func firstScrollView(in view: NSView) -> NSScrollView? {
        if let scrollView = view as? NSScrollView { return scrollView }
        return view.subviews.lazy.compactMap { firstScrollView(in: $0) }.first
    }
}
