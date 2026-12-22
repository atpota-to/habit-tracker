// EntryPhotos: `src/hooks/useJournalPhotos.js`, `useImageDrafts.js` and
// `JournalBody.jsx#JournalPhotos` (docs/ios/port/11-screens-home-checkin.md
// §8.3).

import Foundation
import Testing
@testable import TrackerKit

@Suite struct EntryPhotosTests {
    static func entry(_ alts: String?..., rkey: String = "e1") -> EntryRef {
        PageBench.entry(["images": .array(alts.enumerated().map { JournalTests.img("c\($0)", $1) })], rkey: rkey)
    }

    @Test func theLine() {
        var p = EntryPhotos()
        func line(_ p: EntryPhotos) -> String { p.line(locked: false, online: true) }
        #expect(line(p) == "Up to 4, each with a few words for anyone who can’t see it." && p.addLabel == "Add photos")
        #expect(p.line(locked: false, online: false) == "New photos need a connection. You can save without them.")
        #expect(p.line(locked: true, online: false) == "Photos can’t go in a private space yet.")
        _ = p.add(["a"])
        #expect(line(p) == "1 of 4. Room for 3 more." && p.addLabel == "Add another photo" && !p.isFull)
        _ = p.add(["b", "c", "d"])
        #expect(line(p) == "4 of 4. That is the most an entry holds." && p.isFull)
        // Another client's entry may hold more.
        p = EntryPhotos()
        p.show(Self.entry(nil, nil, nil, nil, nil))
        #expect(line(p) == "5 of 4. Remove one to save.")
    }

    @Test func onlyWhatFits() {
        var p = EntryPhotos()
        p.show(Self.entry("Tomatoes", nil))
        let (taken, tooMany) = p.add(["a", "b", "c"])
        #expect(taken == ["a", "b"] && tooMany && p.drafts.map(\.id) == ["a", "b"] && p.total == 4)
        let none = p.add(["d"])
        #expect(none.taken.isEmpty && none.tooMany)
        p.describe("b", "The new bed")
        p.describe("gone", "x")
        p.remove("a")
        #expect(p.drafts.map(\.alt) == ["The new bed"] && p.add(["e"]) == (["e"], false))
        p.clear()
        #expect(p.drafts.isEmpty && p.total == 2)
    }

    @Test func theOnesItHas() {
        var p = EntryPhotos()
        p.show(Self.entry("Tomatoes", " ", nil))
        #expect(p.kept.map(\.name) == ["Photo 1 of 3", "Photo 2 of 3", "Photo 3 of 3"])
        #expect(p.kept.map(\.alt) == ["Tomatoes", "No description", "No description"])
        p.removeKept(1)
        #expect(p.kept[1].removed && p.kept[1].name == "Photo 2 of 3 · removed" && p.kept[1].action == "Keep photo 2 of 3")
        #expect(p.kept[0].action == "Remove photo 1 of 3" && p.total == 2)
        // Keep waits at four.
        _ = p.add(["a", "b"])
        p.keep(1)
        #expect(p.kept[1].removed && p.total == 4)
        p.remove("a")
        p.keep(1)
        #expect(!p.kept[1].removed && p.total == 4)
        p.show(Self.entry("One"))
        #expect(p.kept.map(\.name) == ["Photo"], "alone, it isn't numbered")
    }

    @Test func whatAnEditWrites() {
        var p = EntryPhotos()
        let new = JournalTests.photo("new")
        #expect(p.images(for: [new]) == nil, "a new entry's go with it")
        p.show(Self.entry("A", "B"))
        #expect(p.images(for: []) == nil, "untouched, they are left alone")
        #expect(p.images(for: [new])?.count == 3)
        p.removeKept(0)
        #expect(p.images(for: [])?.map(\.raw) == [JournalTests.photo("c1", "B").raw])
        // The same entry moving on keeps what was removed; another starts whole.
        p.show(Self.entry("A", "B"))
        #expect(p.kept[0].removed)
        p.show(Self.entry("A", "B", rkey: "e2"))
        #expect(!p.kept[0].removed)
    }
}
