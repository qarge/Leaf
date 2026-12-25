// SPDX-License-Identifier: PolyForm-Noncommercial-1.0.0
// Copyright (c) 2026 qarge

import Foundation
import LeafCore
import Testing

@Suite struct LeafLinkTests {
    private func link(_ text: String) -> LeafLink? { URL(string: text).flatMap(LeafLink.init) }

    @Test func aLinkIsReadAsItsCommand() {
        let id = UUID()
        #expect(link("leaf://open?title=Plans%20A") == .openNote(title: "Plans A"))
        #expect(link("leaf://open?id=\(id.uuidString)") == .openNoteID(id))
        #expect(link("leaf://new") == .newNote(text: ""))
        #expect(
            link("leaf://new?text=%D0%9F%D1%80%D0%B8%D0%B2%D0%B5%D1%82%0A%F0%9F%8C%BF") == .newNote(text: "Привет\n🌿"))
        #expect(link("LEAF://New?TEXT=Call") == .newNote(text: "Call"))
        #expect(link("leaf://search?q=%23work") == .search("#work"))
    }

    @Test func theOlderFormOpensANoteByTitle() {
        #expect(link("leaf://My%20Plans") == .openNote(title: "My Plans"))
        #expect(link("leaf:Plans") == .openNote(title: "Plans"))
        #expect(link("leaf://new/ideas") == .openNote(title: "new/ideas"))
    }

    @Test func aLinkWithNothingToDoIsNotRead() {
        #expect(link("leaf://open") == nil)
        #expect(link("leaf://open?title=%20") == nil)
        #expect(link("leaf://append?text=%20%0A") == nil)
        #expect(link("leaf://append?text=Call") == nil)  // the Inbox is gone
        #expect(link("leaf://") == nil)
        #expect(link("https://open?title=x") == nil)
    }
}
