// SPDX-License-Identifier: PolyForm-Noncommercial-1.0.0
// Copyright (c) 2026 <OWNER>

import Foundation

/// A line-based three-way merge, for a note that changed in Leaf and outside it since the version both started from.
public enum TextMerge {
    /// `ours` and `theirs` merged over `base`, or nil when both changed the same lines differently.
    /// Line breaks (including `\r\n`) and the text are kept exactly as they were.
    public static func merge(base: String, ours: String, theirs: String) -> String? {
        if ours == theirs || theirs == base { return ours }
        if ours == base { return theirs }
        let base = lines(base)
        let ours = lines(ours)
        let theirs = lines(theirs)
        let inOurs = unchanged(base, in: ours)
        let inTheirs = unchanged(base, in: theirs)

        var result: [String] = []
        var b = 0
        var o = 0
        var t = 0
        while true {
            // The next line of the base that both sides kept: everything before it is one region to settle.
            let anchor = (b..<base.count).first { inOurs[$0] != nil && inTheirs[$0] != nil } ?? base.count
            let oursEnd = anchor < base.count ? inOurs[anchor]! : ours.count
            let theirsEnd = anchor < base.count ? inTheirs[anchor]! : theirs.count
            let was = base[b..<anchor]
            let mine = ours[o..<oursEnd]
            let other = theirs[t..<theirsEnd]
            if mine.elementsEqual(was) {
                result += other
            } else if other.elementsEqual(was) || other.elementsEqual(mine) {
                result += mine
            } else {
                return nil
            }
            guard anchor < base.count else { break }
            result.append(base[anchor])
            b = anchor + 1
            o = oursEnd + 1
            t = theirsEnd + 1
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
        let difference = other.difference(from: base)
        var removed = Set<Int>()
        var inserted = Set<Int>()
        for change in difference {
            switch change {
            case .remove(let offset, _, _): removed.insert(offset)
            case .insert(let offset, _, _): inserted.insert(offset)
            }
        }
        var map = [Int?](repeating: nil, count: base.count)
        var j = 0
        for i in base.indices where !removed.contains(i) {
            while inserted.contains(j) { j += 1 }
            map[i] = j
            j += 1
        }
        return map
    }
}
