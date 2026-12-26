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
    /// The table or picture a sideways gesture started on, in its text view: the whole gesture moves it sideways.
    private static var sidewaysTarget: (view: MarkdownTextView, block: Int)?
    /// Whether the gesture under way has chosen its direction, up and down or sideways, as it started.
    private static var isGestureDirectionChosen = false

    /// Scrolls the scroll view the event belongs to, and answers whether the event is used up. Every scroll-wheel
    /// event is used up, even where nothing can move, so nothing bounces. Sideways movement moves only a table or a
    /// picture wider than the text, when the gesture starts on one: everything else scrolls up and down, and lines
    /// wrap.
    public static func handle(_ event: NSEvent, at locationInWindow: NSPoint, in window: NSWindow) -> Bool {
        guard event.type == .scrollWheel else { return false }
        let isInGesture = !event.phase.isEmpty || !event.momentumPhase.isEmpty
        if event.phase.contains(.began) || event.phase.contains(.mayBegin) {
            gestureTarget = nil
            sidewaysTarget = nil
            isGestureDirectionChosen = false
        }
        if !isInGesture || !isGestureDirectionChosen, event.scrollingDeltaX != 0 || event.scrollingDeltaY != 0 {
            isGestureDirectionChosen = isInGesture
            sidewaysTarget =
                abs(event.scrollingDeltaX) > abs(event.scrollingDeltaY)
                ? sidewaysBlock(at: locationInWindow, in: window) : nil
        }
        if let sideways = sidewaysTarget {
            var delta = event.scrollingDeltaX
            if !event.hasPreciseScrollingDeltas { delta *= lineStep }
            sideways.view.editor?.scrollSideways(block: sideways.block, by: delta)
            if !isInGesture || event.momentumPhase.contains(.ended) || event.momentumPhase.contains(.cancelled) {
                sidewaysTarget = nil
            }
            return true
        }
        let target: NSScrollView?
        if isInGesture, let locked = gestureTarget, locked.window === window {
            target = locked
        } else {
            target = scrollView(at: locationInWindow, in: window)
            if isInGesture { gestureTarget = target }
        }
        if let target, let range = travel(of: target) { scroll(target, by: event, within: range) }
        if event.momentumPhase.contains(.ended) || event.momentumPhase.contains(.cancelled) { gestureTarget = nil }
        return true
    }

    /// The table or the picture wider than the text under the point, in the text view that shows it.
    private static func sidewaysBlock(at locationInWindow: NSPoint, in window: NSWindow) -> (MarkdownTextView, Int)? {
        guard let content = window.contentView else { return nil }
        var view = content.hitTest(content.superview?.convert(locationInWindow, from: nil) ?? locationInWindow)
        while let candidate = view, !(candidate is MarkdownTextView) { view = candidate.superview }
        guard let textView = view as? MarkdownTextView,
            let block = textView.editor?.sidewaysBlock(at: textView.convert(locationInWindow, from: nil))
        else { return nil }
        return (textView, block)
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
        return highest > lowest + EditorLook.tolerance ? lowest...highest : nil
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
