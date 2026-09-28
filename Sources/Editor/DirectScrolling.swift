// SPDX-License-Identifier: PolyForm-Noncommercial-1.0.0
// Copyright (c) 2026 qarge

import AppKit

/// Scrolling in the sheet, done by Leaf rather than by AppKit (the owner's choice, 2026-09-29). The view moves exactly
/// as far as the fingers or the wheel say, stops dead at both ends, and never glides on after the fingers lift.
///
/// AppKit's own scrolling adds momentum (the system sends more scroll events after the fingers lift) and a rubber
/// band at the ends. No setting turns the momentum off, and fighting the band from outside made the text jerk and
/// draw twice during AppKit's concurrent scrolling. So the sheet's window hands every scroll-wheel event here and
/// never to its views: AppKit's scroll tracking never starts, and every event of a gesture comes through here.
public enum DirectScrolling {
    /// How far one notch of a classic mouse wheel moves, per line it reports.
    static let lineStep: CGFloat = 16

    /// Scrolls the innermost scroll view under `locationInWindow` that has room to move, and answers whether the
    /// event is used up. Momentum is always used up, so nothing glides. Sideways movement is ignored: every view in
    /// the sheet scrolls up and down, and lines wrap.
    public static func handle(_ event: NSEvent, at locationInWindow: NSPoint, in window: NSWindow) -> Bool {
        guard event.type == .scrollWheel else { return false }
        guard event.momentumPhase.isEmpty else { return true }
        guard let content = window.contentView else { return false }
        let point = content.superview?.convert(locationInWindow, from: nil) ?? locationInWindow
        guard let hit = content.hitTest(point) else { return true }
        var candidate = (hit as? NSScrollView) ?? hit.enclosingScrollView
        while let scrollView = candidate {
            if let range = travel(of: scrollView) {
                scroll(scrollView, by: event, within: range)
                return true
            }
            candidate = scrollView.enclosingScrollView
        }
        return true  // nothing there scrolls: used up all the same, so nothing bounces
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
