// SPDX-License-Identifier: PolyForm-Noncommercial-1.0.0
// Copyright (c) 2026 qarge

import AppKit

/// Scrolling in the sheet, done by Leaf rather than by AppKit (the owner's choice, 2026-09-29). The view follows the
/// fingers or the wheel, glides on after a swipe as the system's momentum says, and stops dead at either end, as if
/// it hit a wall: no rubber band, nothing past the ends.
///
/// AppKit's own scrolling stretches past the ends and springs back, and no setting fully turns that off; fighting
/// it from outside made the text jerk and draw twice during AppKit's concurrent scrolling. So the sheet's window
/// hands every scroll-wheel event here and never to its views: AppKit's scroll tracking never starts, and every event
/// of a gesture, its momentum included, comes through here.
public enum DirectScrolling {
    /// How far one notch of a classic mouse wheel moves, per line it reports.
    static let lineStep: CGFloat = 16

    /// The scroll view a trackpad gesture started in. Its later events and its momentum stay with it, even when the
    /// pointer drifts over another scroll view, and they never pass to the one around it at the wall.
    private static weak var gestureTarget: NSScrollView?

    /// Scrolls the scroll view the event belongs to, and answers whether the event is used up. Every scroll-wheel
    /// event is used up, even where nothing can move, so nothing bounces. Sideways movement is ignored: every view in
    /// the sheet scrolls up and down, and lines wrap.
    public static func handle(_ event: NSEvent, at locationInWindow: NSPoint, in window: NSWindow) -> Bool {
        guard event.type == .scrollWheel else { return false }
        let inGesture = !event.phase.isEmpty || !event.momentumPhase.isEmpty
        if event.phase.contains(.began) || event.phase.contains(.mayBegin) { gestureTarget = nil }
        let target: NSScrollView?
        if inGesture, let locked = gestureTarget, locked.window === window {
            target = locked
        } else {
            target = scrollView(at: locationInWindow, in: window)
            if inGesture { gestureTarget = target }
        }
        if let target, let range = travel(of: target) { scroll(target, by: event, within: range) }
        if event.momentumPhase.contains(.ended) || event.momentumPhase.contains(.cancelled) { gestureTarget = nil }
        return true
    }

    /// The innermost scroll view under the point whose document is taller than its view.
    private static func scrollView(at locationInWindow: NSPoint, in window: NSWindow) -> NSScrollView? {
        guard let content = window.contentView else { return nil }
        let point = content.superview?.convert(locationInWindow, from: nil) ?? locationInWindow
        var candidate = content.hitTest(point).flatMap { ($0 as? NSScrollView) ?? $0.enclosingScrollView }
        while let scrollView = candidate {
            if travel(of: scrollView) != nil { return scrollView }
            candidate = scrollView.enclosingScrollView
        }
        return nil
    }

    /// The clip view origins (y) the scroll view may take, or nil when its document fits and it cannot move.
    static func travel(of scrollView: NSScrollView) -> ClosedRange<CGFloat>? {
        guard let document = scrollView.documentView else { return nil }
        let clip = scrollView.contentView
        let frame = clip.convert(document.bounds, from: document)
        let insets = clip.contentInsets  // the clip's own: a text view keeps a few points of room below its text
        let (before, after) = clip.isFlipped ? (insets.top, insets.bottom) : (insets.bottom, insets.top)
        let lowest = frame.minY - before
        let highest = frame.maxY - clip.bounds.height + after
        return highest > lowest + 0.5 ? lowest...highest : nil
    }

    /// Moves by the event's delta, clamped to the travel: at an end the view stops where it is, and the rest of a
    /// swipe's momentum moves nothing.
    private static func scroll(_ scrollView: NSScrollView, by event: NSEvent, within range: ClosedRange<CGFloat>) {
        var delta = event.scrollingDeltaY
        if !event.hasPreciseScrollingDeltas { delta *= lineStep }
        guard delta != 0 else { return }
        let clip = scrollView.contentView
        // A positive delta shows what is above: towards the document's top, which is y = 0 in a flipped view.
        let wanted = clip.bounds.origin.y + (clip.isFlipped ? -delta : delta)
        let y = min(max(wanted, range.lowerBound), range.upperBound)
        guard y != clip.bounds.origin.y else { return }
        clip.scroll(to: NSPoint(x: clip.bounds.origin.x, y: y))
        scrollView.reflectScrolledClipView(clip)
        scrollView.flashScrollers()  // overlay scrollers show while the view moves, as they do with AppKit's scrolling
    }
}
