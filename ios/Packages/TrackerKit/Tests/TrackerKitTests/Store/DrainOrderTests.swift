// The order a pass sends in (docs/ios/port/02-store.md vectors §5.27).

import Foundation
import Testing
@testable import TrackerKit

@Suite struct DrainOrderTests {
    typealias V = StoreVectors
    static let ride = V.uri("dataset", "ride")

    private func part(_ rkey: String, tracker: String = ride, ts: Int) -> OutboxOp {
        V.op("part \(rkey)", "entryPart", rkey,
             ["entry": .string(V.uri("entry", rkey)), "tracker": .string(tracker), "fields": []],
             space: V.personal, ts: ts)
    }

    private func names(_ ops: [OutboxOp]) -> [String] {
        DrainOrder.order(ops).map { "\($0.collection.dropFirst(V.ns.count + 1)) \($0.rkey)" }
    }

    @Test func aPass() {
        let raw = [
            part("q1", ts: 1000), V.op("a", "folderPart", "home", space: V.personal, ts: 1001),
            V.op("b", "entry", "q1", ["tracker": .string(Self.ride)], ts: 1002), V.op("c", "dataset", "ride", ts: 1003),
            V.op("d", "folder", "home", ts: 1004), V.op("e", "entry", "q2", ts: 1005),
        ]
        #expect(names(raw) == ["entry q1", "dataset ride", "entryPart q1", "folder home", "folderPart home", "entry q2"])
        #expect(DrainOrder.order([]).isEmpty)
    }

    @Test func follows() {
        let entry = "did:plc:me::to.atpota.tracker.entry::"
        #expect(DrainOrder.partFollows(part("q1", ts: 0)) == [entry + "q1", "did:plc:me::to.atpota.tracker.dataset::ride"])
        #expect(DrainOrder.partFollows(V.op("a", "folderPart", "home", space: V.personal))
            == ["did:plc:me::to.atpota.tracker.folder::home"])
        #expect(DrainOrder.partFollows(V.delete("a", "entryPart", "q1", space: V.personal)) == [entry + "q1"])
        #expect(DrainOrder.partFollows(V.op("b", "entry", "q1", ["tracker": .string(Self.ride)])).isEmpty)
        #expect(DrainOrder.partFollows(part("c", tracker: "at://did:plc:other/to.atpota.tracker.dataset/x", ts: 0))
            == [entry + "c"])
        for tracker in ["", "ride", V.uri("folder", "f"), V.uri(in: V.personal, "dataset", "d"), "at://did:plc:me/x"] {
            #expect(DrainOrder.partFollows(part("c", tracker: tracker, ts: 0)) == [entry + "c"], "\(tracker)")
        }
    }

    @Test func partsWaitingOnOneWrite() {
        #expect(names([part("q1", ts: 1), V.op("e", "entry", "q2", ts: 2)]) == ["entryPart q1", "entry q2"])
        #expect(names([part("a", ts: 10), part("b", ts: 11), V.op("c", "dataset", "ride", ts: 12), V.op("d", "entry", "a", ts: 13)])
            == ["dataset ride", "entryPart b", "entry a", "entryPart a"])
        #expect(names([part("a", ts: 10), part("b", ts: 11), V.op("c", "dataset", "ride", ts: 12)])
            == ["dataset ride", "entryPart a", "entryPart b"])
    }
}
