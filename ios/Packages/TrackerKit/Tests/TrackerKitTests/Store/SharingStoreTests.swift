// Sharing in the store (docs/ios/port/02-store.md §1.17, §2.22, vectors
// §5.15). So far the ledger (`src/state/shareStore.js`): the cadence count,
// the first post's latch and the milestones'. The auto-share rows join with
// `TrackerStore`.

import Foundation
import Testing
@testable import TrackerKit

@MainActor @Suite struct SharingStoreTests {
    static let did = "did:plc:me"
    static let run = "at://did:plc:me/to.atpota.tracker.number/run"
    static let swim = "at://did:plc:me/to.atpota.tracker.number/swim"

    let kv = MemoryKeyValueStore()

    private func stored() throws -> JSONValue {
        try TrackerJSON.decode(Data(try #require(kv.string(forKey: "tracker-share-did:plc:me")).utf8))
    }

    /// The counts and fires of `n` logs at `every`.
    private func bumps(_ n: Int, every: Double) -> [String] {
        let ledger = ShareLedger(kv: MemoryKeyValueStore())
        return (0 ..< n).map { _ in
            let r = ledger.bumpAndShouldShare(did: Self.did, trackerUri: Self.run, every: every)
            return "\(r.count) \(r.fire)"
        }
    }

    @Test func cadence() {
        #expect(bumps(4, every: 3) == ["1 false", "2 false", "3 true", "4 false"])
        #expect(bumps(3, every: 0) == ["1 true", "2 true", "3 true"])
        #expect(bumps(4, every: 2.9) == ["1 false", "2 true", "3 false", "4 true"])
        // Node: anything under 1 or not a number is every log; Infinity never.
        for every in [1, 0.5, -3, -.infinity, .nan] { #expect(bumps(2, every: every) == ["1 true", "2 true"], "\(every)") }
        #expect(bumps(2, every: .infinity) == ["1 false", "2 false"])
        let ledger = ShareLedger(kv: kv)
        #expect(ledger.bumpAndShouldShare(did: Self.did, trackerUri: Self.run).fire, "every log by default")
    }

    @Test func nothingWithoutAnAccountOrATracker() {
        let ledger = ShareLedger(kv: kv)
        for (did, uri) in [("", Self.run), (Self.did, "")] {
            let r = ledger.bumpAndShouldShare(did: did, trackerUri: uri, every: 1)
            #expect(r.count == 0 && !r.fire)
            ledger.markSharedBefore(did: did, trackerUri: uri)
            ledger.markMilestone(did: did, trackerUri: uri, event: "goal")
        }
        #expect(kv.keys.isEmpty)
    }

    @Test func latches() throws {
        let ledger = ShareLedger(kv: kv)
        #expect(!ledger.hasSharedBefore(did: Self.did, trackerUri: Self.run))
        ledger.markSharedBefore(did: Self.did, trackerUri: Self.run)
        #expect(ledger.hasSharedBefore(did: Self.did, trackerUri: Self.run))
        #expect(!ledger.hasSharedBefore(did: Self.did, trackerUri: Self.swim))
        #expect(!ledger.hasSharedBefore(did: "did:plc:b", trackerUri: Self.run), "accounts never share a ledger")

        #expect(!ledger.hasFiredMilestone(did: Self.did, trackerUri: Self.run, event: "goal"))
        ledger.markMilestone(did: Self.did, trackerUri: Self.run, event: "goal")
        ledger.markMilestone(did: Self.did, trackerUri: Self.run, event: "streak-30")
        #expect(ledger.hasFiredMilestone(did: Self.did, trackerUri: Self.run, event: "goal"))
        #expect(!ledger.hasFiredMilestone(did: Self.did, trackerUri: Self.run, event: "streak-7"))
        #expect(!ledger.hasFiredMilestone(did: Self.did, trackerUri: Self.swim, event: "goal"))
        _ = ledger.bumpAndShouldShare(did: Self.did, trackerUri: Self.swim, every: 3)

        // The web's JSON, byte for byte but for the maps' order.
        #expect(try stored() == [
            "counts": [Self.swim: 1],
            "posted": [Self.run: true],
            "milestones": ["\(Self.run)::goal": true, "\(Self.run)::streak-30": true],
        ])
        // A new launch reads it back.
        let next = ShareLedger(kv: kv)
        #expect(next.hasSharedBefore(did: Self.did, trackerUri: Self.run))
        #expect(next.bumpAndShouldShare(did: Self.did, trackerUri: Self.swim, every: 2).count == 2)
    }

    /// The web's own ledger, one from before milestones, and ones that don't
    /// read.
    @Test func whatIsStored() throws {
        let ledger = ShareLedger(kv: kv)
        kv.setString(#"{"counts":{"\#(Self.run)":4},"posted":{"\#(Self.run)":true},"later":7}"#, forKey: ShareLedger.key(did: Self.did))
        #expect(ledger.hasSharedBefore(did: Self.did, trackerUri: Self.run))
        #expect(!ledger.hasFiredMilestone(did: Self.did, trackerUri: Self.run, event: "goal"))
        #expect(ledger.bumpAndShouldShare(did: Self.did, trackerUri: Self.run, every: 5) == (5, true))
        #expect(try stored().objectValue?["later"] == 7, "a key it doesn't know is kept")
        for junk in ["", "{", "null", "[]", "7", #"{"counts":3}"#] {
            kv.setString(junk, forKey: ShareLedger.key(did: Self.did))
            #expect(!ledger.hasSharedBefore(did: Self.did, trackerUri: Self.run), "\(junk)")
            #expect(ledger.bumpAndShouldShare(did: Self.did, trackerUri: Self.run, every: 2) == (1, false), "\(junk)")
            #expect(try stored() == ["counts": [Self.run: 1], "posted": [:]], "\(junk)")
        }
    }
}
