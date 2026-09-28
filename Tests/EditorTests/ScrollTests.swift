// SPDX-License-Identifier: PolyForm-Noncommercial-1.0.0
// Copyright (c) 2026 qarge

import AppKit
import SwiftUI
import Testing

@testable import Editor

@MainActor
@Suite struct ScrollTests {
    /// A scroll event as a trackpad sends it (precise points, a gesture phase) or as a mouse wheel does (lines).
    private static func scrollEvent(
        dy: Int32, dx: Int32 = 0, phase: NSEvent.Phase = .changed, momentum: NSEvent.Phase = [], wheel: Bool = false
    ) throws -> NSEvent {
        let event = try #require(
            CGEvent(
                scrollWheelEvent2Source: nil, units: wheel ? .line : .pixel, wheelCount: 2, wheel1: dy, wheel2: dx,
                wheel3: 0))
        event.setIntegerValueField(.scrollWheelEventIsContinuous, value: wheel ? 0 : 1)
        if !wheel {
            event.setIntegerValueField(.scrollWheelEventPointDeltaAxis1, value: Int64(dy))
            event.setIntegerValueField(.scrollWheelEventPointDeltaAxis2, value: Int64(dx))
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
        event.setIntegerValueField(.scrollWheelEventScrollPhase, value: wheel ? 0 : number(phase, ended: 4))
        event.setIntegerValueField(.scrollWheelEventMomentumPhase, value: number(momentum, ended: 3))
        return try #require(NSEvent(cgEvent: event))
    }

    /// A window with a scroll view over a tall flipped document.
    private static func tallDocument(height: CGFloat = 2000) -> (NSWindow, NSScrollView) {
        _ = NSApplication.shared
        let window = NSWindow(
            contentRect: NSRect(x: 0, y: 0, width: 300, height: 400), styleMask: [.titled], backing: .buffered,
            defer: false)
        window.isReleasedWhenClosed = false
        let scrollView = NSScrollView(frame: NSRect(x: 0, y: 0, width: 300, height: 400))
        scrollView.hasVerticalScroller = true
        scrollView.documentView = FlippedView(frame: NSRect(x: 0, y: 0, width: 300, height: height))
        window.contentView = scrollView
        return (window, scrollView)
    }

    private final class FlippedView: NSView {
        override var isFlipped: Bool { true }
    }

    private static let middle = NSPoint(x: 150, y: 200)

    @Test func theEventsCarryWhatATrackpadAndAWheelSend() throws {
        let trackpad = try Self.scrollEvent(dy: -40, phase: .began)
        #expect(trackpad.scrollingDeltaY == -40)
        #expect(trackpad.hasPreciseScrollingDeltas)
        #expect(trackpad.phase == .began)
        #expect(try Self.scrollEvent(dy: -40, phase: [], momentum: .changed).momentumPhase == .changed)
        #expect(try Self.scrollEvent(dy: -40, phase: .ended).phase == .ended)
        #expect(try !Self.scrollEvent(dy: -3, wheel: true).hasPreciseScrollingDeltas)
    }

    @Test func theViewMovesExactlyAsFarAsTheFingers() throws {
        let (window, scrollView) = Self.tallDocument()
        defer { window.close() }
        let clip = scrollView.contentView
        #expect(DirectScrolling.handle(try Self.scrollEvent(dy: -40, phase: .began), at: Self.middle, in: window))
        #expect(clip.bounds.origin.y == 40)  // fingers up: further down the document
        #expect(DirectScrolling.handle(try Self.scrollEvent(dy: 15), at: Self.middle, in: window))
        #expect(clip.bounds.origin.y == 25)
        #expect(DirectScrolling.handle(try Self.scrollEvent(dy: -3, wheel: true), at: Self.middle, in: window))
        #expect(clip.bounds.origin.y == 25 + 3 * DirectScrolling.lineStep)
    }

    @Test func aSwipeGlidesOnAndStopsDeadAtTheEnd() throws {
        let (window, scrollView) = Self.tallDocument()
        defer { window.close() }
        let clip = scrollView.contentView
        let lastTop = 2000 - clip.bounds.height
        _ = DirectScrolling.handle(try Self.scrollEvent(dy: -100, phase: .began), at: Self.middle, in: window)
        _ = DirectScrolling.handle(try Self.scrollEvent(dy: 0, phase: .ended), at: Self.middle, in: window)
        _ = DirectScrolling.handle(
            try Self.scrollEvent(dy: -300, phase: [], momentum: .began), at: Self.middle, in: window)
        #expect(clip.bounds.origin.y == 400, "the momentum after the fingers lift carries the view on")

        // Far more momentum than there is text left: the view stops at the end and stays there.
        for _ in 0..<20 {
            #expect(
                DirectScrolling.handle(
                    try Self.scrollEvent(dy: -400, phase: [], momentum: .changed), at: Self.middle, in: window),
                "momentum is used up, never passed on")
            #expect(clip.bounds.origin.y <= lastTop, "never past the end, not even for a moment")
        }
        _ = DirectScrolling.handle(
            try Self.scrollEvent(dy: 0, phase: [], momentum: .ended), at: Self.middle, in: window)
        #expect(clip.bounds.origin.y == lastTop)
    }

    @Test func aGestureAndItsMomentumStayWithTheViewItStartedIn() throws {
        let (window, outer) = Self.tallDocument()
        defer { window.close() }
        let inner = NSScrollView(frame: NSRect(x: 0, y: 0, width: 300, height: 200))
        inner.documentView = FlippedView(frame: NSRect(x: 0, y: 0, width: 300, height: 1000))
        outer.documentView?.addSubview(inner)
        let overInner = inner.convert(NSPoint(x: 150, y: 100), to: nil)
        let belowInner = NSPoint(x: 150, y: 50)  // the outer view, under the inner one

        _ = DirectScrolling.handle(try Self.scrollEvent(dy: -40, phase: .began), at: belowInner, in: window)
        _ = DirectScrolling.handle(try Self.scrollEvent(dy: -40), at: overInner, in: window)
        _ = DirectScrolling.handle(
            try Self.scrollEvent(dy: -40, phase: [], momentum: .began), at: overInner, in: window)
        #expect(outer.contentView.bounds.origin.y == 120, "the pointer drifted over another view; the gesture stays")
        #expect(inner.contentView.bounds.origin.y == 0)
        _ = DirectScrolling.handle(try Self.scrollEvent(dy: 0, phase: [], momentum: .ended), at: overInner, in: window)

        // The outer view has moved up by 120 points, so only the inner view's lowest 80 points still show (a scroll
        // view is flipped: y counts from its top).
        let pointNow = inner.convert(NSPoint(x: 150, y: 160), to: nil)
        _ = DirectScrolling.handle(try Self.scrollEvent(dy: -30, phase: .began), at: pointNow, in: window)
        #expect(inner.contentView.bounds.origin.y == 30, "a new gesture scrolls the view under the pointer")
        #expect(outer.contentView.bounds.origin.y == 120)
    }

    @Test func itStopsDeadAtBothEndsAndNeverMovesSideways() throws {
        let (window, scrollView) = Self.tallDocument()
        defer { window.close() }
        let clip = scrollView.contentView
        let lastTop = 2000 - clip.bounds.height
        for _ in 0..<30 {
            _ = DirectScrolling.handle(try Self.scrollEvent(dy: -300, dx: -50), at: Self.middle, in: window)
        }
        #expect(clip.bounds.origin == NSPoint(x: 0, y: lastTop))
        for _ in 0..<30 {
            _ = DirectScrolling.handle(try Self.scrollEvent(dy: 300, dx: 50), at: Self.middle, in: window)
        }
        #expect(clip.bounds.origin == .zero)
    }

    @Test func aViewThatFitsLeavesTheScrollToTheOneAroundIt() throws {
        let (window, outer) = Self.tallDocument()
        defer { window.close() }
        let inner = NSScrollView(frame: NSRect(x: 0, y: 0, width: 300, height: 300))
        inner.documentView = FlippedView(frame: NSRect(x: 0, y: 0, width: 300, height: 100))
        outer.documentView?.addSubview(inner)
        _ = DirectScrolling.handle(
            try Self.scrollEvent(dy: -40, phase: .began), at: NSPoint(x: 150, y: 300), in: window)
        #expect(outer.contentView.bounds.origin.y == 40, "the outer view scrolls")

        inner.documentView?.setFrameSize(NSSize(width: 300, height: 1000))
        let before = outer.contentView.bounds.origin.y
        let point = inner.convert(NSPoint(x: 150, y: 150), to: nil)
        _ = DirectScrolling.handle(try Self.scrollEvent(dy: -40, phase: .began), at: point, in: window)
        #expect(inner.contentView.bounds.origin.y == 40, "the inner view has room, so it scrolls")
        #expect(outer.contentView.bounds.origin.y == before)
    }

    @Test func theNoteScrollsWithinItsText() throws {
        let (editor, window) = EmojiTests.makeEditor()
        defer { window.close() }
        editor.load((0..<400).map { "Line \($0) with a few words" }.joined(separator: "\n"), selection: NSRange())
        RunLoop.main.run(until: Date().addingTimeInterval(0.1))
        let clip = editor.scrollView.contentView
        let point = NSPoint(x: 200, y: 200)
        _ = DirectScrolling.handle(try Self.scrollEvent(dy: -120, phase: .began), at: point, in: window)
        #expect(clip.bounds.origin.y == 120)
        for _ in 0..<400 { _ = DirectScrolling.handle(try Self.scrollEvent(dy: -400), at: point, in: window) }
        RunLoop.main.run(until: Date().addingTimeInterval(0.1))
        for _ in 0..<5 { _ = DirectScrolling.handle(try Self.scrollEvent(dy: -400), at: point, in: window) }
        // The end is where AppKit puts it, room below the text included, so the scroller reads exactly 1.
        let end = editor.textView.frame.maxY - clip.bounds.height + clip.contentInsets.bottom
        #expect(clip.bounds.origin.y == end, "at the very end, and never past it")
        #expect(clip.bounds.origin.x == 0)
    }

    @Test func aSwiftUIScrollViewScrollsTheSameWay() throws {
        _ = NSApplication.shared
        let window = NSWindow(
            contentRect: NSRect(x: 0, y: 0, width: 300, height: 400), styleMask: [.titled], backing: .buffered,
            defer: false)
        window.isReleasedWhenClosed = false
        defer { window.close() }
        window.contentView = NSHostingView(
            rootView: ScrollView {
                VStack(spacing: 0) {
                    ForEach(0..<100, id: \.self) { Text("Row \($0)").frame(height: 30) }
                }
                .frame(maxWidth: .infinity)
            })
        window.layoutIfNeeded()
        RunLoop.main.run(until: Date().addingTimeInterval(0.1))
        let scrollView = try #require(Self.firstScrollView(in: window.contentView!))
        _ = DirectScrolling.handle(try Self.scrollEvent(dy: -90, phase: .began), at: Self.middle, in: window)
        #expect(scrollView.contentView.bounds.origin.y == 90)
    }

    private static func firstScrollView(in view: NSView) -> NSScrollView? {
        if let scrollView = view as? NSScrollView { return scrollView }
        return view.subviews.lazy.compactMap { firstScrollView(in: $0) }.first
    }
}
