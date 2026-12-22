// The ids of a list of words edited in place: `src/hooks/useStableRowIds.js`
// (docs/ios/port/12-screens-trackers.md §13; check-tracker-models' "hooks ·
// useStableRowIds").

import Testing
@testable import TrackerKit

@Suite struct StableRowIDsTests {
    @Test func aRowKeepsItsId() {
        var rows = StableRowIDs(count: 2)
        let first = rows.ids
        #expect(first.count == 2 && first[0] != first[1])
        rows.fit(2)
        #expect(rows.ids == first)

        rows.add()
        rows.fit(3)
        let three = rows.ids
        #expect(Array(three.prefix(2)) == first)
        #expect(!first.contains(three[2]))

        rows.remove(at: 0)
        rows.fit(2)
        #expect(rows.ids == Array(three.dropFirst()))
        rows.move(from: 0, to: 1)
        rows.fit(2)
        #expect(rows.ids == [three[2], three[1]])
        // A shorter list keeps the ids that still line up; a longer one after
        // it never reuses one.
        rows.fit(1)
        #expect(rows.ids == [three[2]])
        rows.fit(3)
        #expect(rows.ids[0] == three[2])
        #expect(Set(rows.ids).union(three).count == 5)
    }

    @Test func editsOffTheListChangeNothing() {
        var rows = StableRowIDs(count: 2)
        let ids = rows.ids
        rows.remove(at: 2)
        rows.remove(at: -1)
        rows.move(from: 0, to: 2)
        rows.move(from: -1, to: 0)
        rows.move(from: 1, to: 1)
        rows.fit(2)
        #expect(rows.ids == ids)
        rows.fit(-1)
        #expect(rows.ids.isEmpty)
        #expect(StableRowIDs().ids.isEmpty)
    }
}
