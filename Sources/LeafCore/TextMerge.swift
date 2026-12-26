// SPDX-License-Identifier: PolyForm-Noncommercial-1.0.0
// Copyright (c) 2026 qarge

import Foundation

/// A line-based three-way merge, for a note that changed in Leaf and outside it since the version both started from.
public enum TextMerge {
    /// `ours` and `theirs` merged over `base`, or nil when both changed the same lines differently.
    /// Line breaks (including `\r\n`) and the text are kept exactly as they were.
    public static func merge(base: String, ours: String, theirs: String) -> String? {
        if ours == theirs || theirs == base { return ours }
        if ours == base { return theirs }
        let baseLines = lines(base)
        let ourLines = lines(ours)
        let theirLines = lines(theirs)
        // Every line both sides kept, with its place in each, and the ends of the three last.
        let kept = zip(unchanged(baseLines, in: ourLines), unchanged(baseLines, in: theirLines)).enumerated()
        var anchors = kept.compactMap { index, places in
            if let ours = places.0, let theirs = places.1 { (base: index, ours: ours, theirs: theirs) } else { nil }
        }
        anchors.append((baseLines.count, ourLines.count, theirLines.count))

        var result: [String] = []
        var next = (base: 0, ours: 0, theirs: 0)
        for anchor in anchors {
            // Everything before a line both sides kept is one region to settle.
            let was = baseLines[next.base..<anchor.base]
            let mine = ourLines[next.ours..<anchor.ours]
            let other = theirLines[next.theirs..<anchor.theirs]
            if mine.elementsEqual(was) {
                result += other
            } else if other.elementsEqual(was) || other.elementsEqual(mine) {
                result += mine
            } else {
                return nil
            }
            if anchor.base < baseLines.count { result.append(baseLines[anchor.base]) }
            next = (anchor.base + 1, anchor.ours + 1, anchor.theirs + 1)
        }
        return result.joined(separator: "\n")
    }

    /// Where a caret at `location` in `old` belongs in `new`: the same place if the text before it is unchanged,
    /// the same distance from the end if the text after it is, otherwise as close as the new text allows.
    public static func position(_ location: Int, from old: String, to new: String) -> Int {
        let old = old as NSString
        let new = new as NSString
        let location = min(max(location, 0), old.length)
        if new.hasPrefix(old.substring(to: location)) { return location }
        let tail = old.substring(from: location)
        if new.hasSuffix(tail) { return new.length - (tail as NSString).length }
        return min(location, new.length)
    }

    /// Lines without their `\n`; a `\r` stays with its line, so joining with `\n` gives back the exact text.
    /// (Foundation splits `\r\n` too; Swift's own `split` sees it as one character and would not.)
    private static func lines(_ text: String) -> [String] {
        text.components(separatedBy: "\n")
    }

    /// For each line of `base`, its index in `other` when the diff keeps it unchanged.
    private static func unchanged(_ base: [String], in other: [String]) -> [Int?] {
        var removed = Set<Int>()
        var inserted = Set<Int>()
        for change in other.difference(from: base) {
            switch change {
            case .remove(let offset, _, _): removed.insert(offset)
            case .insert(let offset, _, _): inserted.insert(offset)
            }
        }
        var map = [Int?](repeating: nil, count: base.count)
        var place = 0
        for line in base.indices where !removed.contains(line) {
            while inserted.contains(place) { place += 1 }
            map[line] = place
            place += 1
        }
        return map
    }
}
