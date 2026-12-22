// A refused write and its private parts (docs/ios/port/02-store.md vectors
// §5.28).

import Foundation
import Testing
@testable import TrackerKit

@Suite struct PartVersionsTests {
    typealias V = StoreVectors
    static let entryPart = "to.atpota.tracker.entryPart"
    static let folderPart = "to.atpota.tracker.folderPart"

    static func p(_ hr: Int) -> JSONObject {
        ["$type": .string(entryPart), "fields": [["key": "hr", "value": .int(hr)]]]
    }

    static func put(_ tag: Int, _ record: JSONObject, host: Bool = false) -> PartVersion {
        PartVersion(tag: tag, type: .put, record: record, host: host ? true : nil)
    }

    static func delete(_ tag: Int, host: Bool = false) -> PartVersion {
        PartVersion(tag: tag, type: .delete, host: host ? true : nil)
    }

    private func decide(_ versions: [PartVersion], _ known: [Int: TagStatus] = [:],
                        collection: String = entryPart) -> PartTarget? {
        PartVersions.partDecision(versions, since: 5, status: { $0 == 0 ? .known : known[$0] ?? .unsure },
                                  collection: collection)
    }

    @Test func decisions() {
        let p = Self.p, host150 = Self.put(0, p(150), host: true)
        #expect(decide([host150, Self.put(5, p(160))]) == nil)
        #expect(decide([Self.delete(0, host: true), Self.put(5, p(160))]) == nil)
        #expect(decide([Self.delete(0, host: true), Self.put(3, p(177)), Self.put(5, p(188))], [3: .known]) == .put(p(177)))
        #expect(decide([host150, Self.put(3, p(199)), Self.delete(5)]) == .put(p(199)))
        #expect(decide([host150, Self.put(3, p(160)), Self.put(5, p(170))], [3: .refused]) == nil)
        #expect(decide([host150, Self.put(3, p(150))]) == nil)
        #expect(decide([host150, Self.delete(3)]) == nil)
        #expect(decide([Self.put(3, p(160))]) == .put(p(160)))
        #expect(decide([]) == nil)
        #expect(decide([host150, Self.delete(3), Self.put(5, p(160))], [3: .known]) == .delete)
    }

    /// Column by column over the host's: whichever of the two writes landed,
    /// no value is lost.
    @Test func merges() {
        let both = V.object(#"{"$type":"to.atpota.tracker.entryPart","fields":[{"key":"hr","value":150},{"key":"wt","value":70}]}"#)
        #expect(decide([Self.put(0, both, host: true), Self.put(3, Self.p(160)), Self.delete(5)])
            == .put(V.object(#"{"$type":"to.atpota.tracker.entryPart","fields":[{"key":"hr","value":160},{"key":"wt","value":70}]}"#)))
    }

    /// An area's part written alone: the host may not have it, so it is sent.
    @Test func aPartWrittenAlone() {
        func part(_ members: JSONValue) -> JSONObject { ["$type": .string(Self.folderPart), "members": members] }
        #expect(decide([Self.put(0, part(["a"])), Self.put(5, part(["b"]))], collection: Self.folderPart)
            == .put(part(["a"])))
    }

    @Test func mergePart() {
        func merge(_ collection: String, _ older: String, _ newer: String) -> JSONObject? {
            PartVersions.mergePart(collection: collection, older: V.object(older), newer: V.object(newer))
        }
        #expect(merge(Self.entryPart, #"{"fields":[{"key":"hr","value":150},{"key":"wt","value":70}],"route":{"polyline":"abc"},"createdAt":"T0"}"#,
                      #"{"fields":[{"key":"hr","value":160}],"createdAt":"T0","updatedAt":"T1"}"#)
            == V.object(#"{"fields":[{"key":"hr","value":160},{"key":"wt","value":70}],"route":{"polyline":"abc"},"createdAt":"T0","updatedAt":"T1"}"#))
        #expect(merge(Self.folderPart, #"{"members":["a","b","c"],"createdAt":"T0"}"#,
                      #"{"members":["c","d"],"createdAt":"T0","updatedAt":"T1"}"#)
            == V.object(#"{"members":["c","d","a","b"],"createdAt":"T0","updatedAt":"T1"}"#))
        #expect(merge(Self.entryPart, #"{"fields":[],"route":{"polyline":"abc"}}"#, #"{"fields":[],"route":null}"#)
            == V.object(#"{"fields":[],"route":null}"#), "a null says there is none")
        #expect(PartVersions.mergePart(collection: Self.entryPart, older: Self.p(1), newer: nil) == Self.p(1))
        #expect(PartVersions.mergePart(collection: Self.entryPart, older: nil, newer: Self.p(1)) == Self.p(1))
        #expect(PartVersions.mergePart(collection: Self.entryPart, older: nil, newer: nil) == nil)
    }

    @Test func prune() {
        let parent = "did:plc:me::to.atpota.tracker.entry::h"
        let p = Self.p
        let input = [Self.put(0, p(150), host: true), Self.put(7, p(160)), Self.put(8, p(170)), Self.put(8, p(171)),
                     Self.delete(9)]
        var ledger = WriteLedger()
        ledger.refusedSince = [WriteLedger.tagKey(parent, 7)]
        func pruned() -> [PartVersion] {
            PartVersions.pruneVersions(input) { ledger.tagStatus(parentKey: parent, tag: $0) }
        }
        #expect(pruned() == [Self.put(0, p(150), host: true), Self.put(8, p(171)), Self.delete(9)])
        ledger.landed = [WriteLedger.tagKey(parent, 8)]
        #expect(pruned() == [Self.put(8, p(171)), Self.delete(9)])
    }

    @Test func anOpsVersions() {
        var op = V.op("a", "entryPart", "h", Self.p(150), space: V.personal, ts: 900)
        #expect(PartVersions.versionsOf(op) == [Self.put(900, Self.p(150))])
        op.versions = []
        #expect(PartVersions.versionsOf(op) == [Self.put(900, Self.p(150))])
        op.versions = [Self.delete(3)]
        #expect(PartVersions.versionsOf(op) == [Self.delete(3)])
        var gone = V.delete("a", "entryPart", "h", space: V.personal, ts: 900)
        gone.since = 850
        #expect(PartVersions.versionsOf(gone) == [Self.delete(850)])
        #expect(PartVersions.hostVersion(.hostHasNone) == Self.delete(0, host: true))
        #expect(PartVersions.hostVersion(.hostHas(Self.p(1))) == Self.put(0, Self.p(1), host: true))
    }
}
