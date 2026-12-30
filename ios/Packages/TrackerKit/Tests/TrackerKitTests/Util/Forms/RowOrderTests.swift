import Testing
@testable import TrackerKit

@Suite struct RowOrderTests {
    let ids = ["a", "b", "c", "d"]

    @Test func whereADroppedRowGoes() {
        // Down: the ones it passes close up behind it.
        #expect(RowOrder.slot(of: "a", before: "c", in: ids) == 1)
        #expect(RowOrder.slot(of: "a", before: nil, in: ids) == 3)
        // Up.
        #expect(RowOrder.slot(of: "d", before: "a", in: ids) == 0)
        #expect(RowOrder.slot(of: "c", before: "b", in: ids) == 1)
    }

    @Test func aRowThatStaysIsNoMove() {
        #expect(RowOrder.slot(of: "a", before: "b", in: ids) == nil)
        #expect(RowOrder.slot(of: "d", before: nil, in: ids) == nil)
        #expect(RowOrder.slot(of: "b", before: "b", in: ids) == nil)
        #expect(RowOrder.slot(of: "z", before: "a", in: ids) == nil)
        // One gone since the drag began reads as the end.
        #expect(RowOrder.slot(of: "a", before: "z", in: ids) == 3)
    }

    /// The slot it answers is where the row is once it is moved there.
    @Test func theSlotIsWhereItLands() {
        for id in ids {
            for next in ids.map(Optional.some) + [nil] {
                guard let to = RowOrder.slot(of: id, before: next, in: ids), let from = ids.firstIndex(of: id) else { continue }
                let after = ids.moving(from: from, to: to)
                #expect(after[to] == id && after.sorted() == ids)
                #expect(next == nil ? to == 3 : after[to + 1] == next)
            }
        }
    }

    @Test func movingInAList() {
        #expect(ids.moving(from: 0, to: 2) == ["b", "c", "a", "d"])
        #expect(ids.moving(from: 3, to: 0) == ["d", "a", "b", "c"])
        #expect(ids.moving(from: 1, to: 1) == ids && ids.moving(from: 0, to: 4) == ids && ids.moving(from: -1, to: 0) == ids)
    }

    @Test func theWords() {
        #expect(RowOrder.moved("Tiles", to: 1, of: 4) == "Tiles moved to 2 of 4.")
    }
}
