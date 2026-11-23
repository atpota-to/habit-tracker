import Foundation
import Testing
import TrackerKit

/// Sharing to Bluesky as the store keeps it (02 §5.15). For now the ledger
/// alone: `ShareLedger` (state/shareStore.js), with 02 §5.15's cadence case
/// and every sequence of `js-store-leaf-share.json` beside the JS.
///
/// K3.6 adds the store's auto-share cases (the preview payload, the cadence
/// with the composer, the `record` trigger).
@MainActor @Suite struct SharingStoreTests {
    private static let me = "did:plc:me"
    private static let run = "at://did:plc:me/to.atpota.tracker.number/run1"
    private static let read = "at://did:plc:me/to.atpota.tracker.list/read1"

    private static func ledger() -> (ledger: ShareLedger, kv: MemoryKeyValueStore) {
        let kv = MemoryKeyValueStore()
        return (ShareLedger(kv: kv), kv)
    }

    /// "`ShareLedger.bumpAndShouldShare(did, uri, every: 3)` ×3 → `(1,false)`,
    /// `(2,false)`, `(3,true)`; `every: 0` → fires every time; `every: 2.9` →
    /// every 2."
    @Test func aLogCompletesAWindowOfEvery() {
        let (ledger, _) = Self.ledger()
        let three = (1...3).map { _ in ledger.bumpAndShouldShare(did: Self.me, trackerUri: Self.run, every: 3) }
        #expect(three.map(\.count) == [1, 2, 3])
        #expect(three.map(\.fire) == [false, false, true])
        let later = (1...3).map { _ in ledger.bumpAndShouldShare(did: Self.me, trackerUri: Self.run, every: 3) }
        #expect(later.map(\.count) == [4, 5, 6] && later.map(\.fire) == [false, false, true])

        // every: 0 fires every time.
        let (zero, _) = Self.ledger()
        #expect((1...4).map { _ in zero.bumpAndShouldShare(did: Self.me, trackerUri: Self.run, every: 0).fire } == [true, true, true, true])

        // every: 2.9 is every 2.
        let (fraction, _) = Self.ledger()
        #expect((1...4).map { _ in fraction.bumpAndShouldShare(did: Self.me, trackerUri: Self.run, every: 2.9).fire } == [false, true, false, true])

        // No `every` is every log.
        let (plain, _) = Self.ledger()
        let first = plain.bumpAndShouldShare(did: Self.me, trackerUri: Self.run)
        #expect(first.count == 1 && first.fire)
        #expect(plain.bumpAndShouldShare(did: Self.me, trackerUri: Self.run).fire)
    }

    /// The text under `tracker-share-<did>` is the web's: `counts` and
    /// `posted` from the first write, `milestones` once one is latched.
    @Test func theLedgerIsOneTextForEachAccount() throws {
        let (ledger, kv) = Self.ledger()
        #expect(ShareLedger.key(did: Self.me) == "tracker-share-did:plc:me")
        #expect(kv.string(forKey: "tracker-share-did:plc:me") == nil)
        #expect(!ledger.hasSharedBefore(did: Self.me, trackerUri: Self.run))    // reading writes nothing
        #expect(!ledger.hasFiredMilestone(did: Self.me, trackerUri: Self.run, event: "goal"))
        #expect(kv.string(forKey: "tracker-share-did:plc:me") == nil)

        _ = ledger.bumpAndShouldShare(did: Self.me, trackerUri: Self.run)
        #expect(JSStoreLeafFixture.json(kv.string(forKey: "tracker-share-did:plc:me")) == ["counts": [Self.run: 1], "posted": [:]])
        ledger.markSharedBefore(did: Self.me, trackerUri: Self.run)
        ledger.markMilestone(did: Self.me, trackerUri: Self.run, event: "streak-30")
        #expect(JSStoreLeafFixture.json(kv.string(forKey: "tracker-share-did:plc:me")) == [
            "counts": [Self.run: 1],
            "posted": [Self.run: true],
            "milestones": ["\(Self.run)::streak-30": true],
        ])
        #expect(ledger.hasSharedBefore(did: Self.me, trackerUri: Self.run) && !ledger.hasSharedBefore(did: Self.me, trackerUri: Self.read))
        #expect(ledger.hasFiredMilestone(did: Self.me, trackerUri: Self.run, event: "streak-30"))
        #expect(!ledger.hasFiredMilestone(did: Self.me, trackerUri: Self.run, event: "streak-7"))

        // Another account has its own, and a second ledger over the same
        // storage reads what the first wrote: nothing is kept in memory.
        #expect(!ledger.hasSharedBefore(did: "did:plc:mira", trackerUri: Self.run))
        #expect(kv.string(forKey: "tracker-share-did:plc:mira") == nil)
        let again = ShareLedger(kv: kv)
        #expect(again.hasSharedBefore(did: Self.me, trackerUri: Self.run))
        #expect(again.bumpAndShouldShare(did: Self.me, trackerUri: Self.run, every: 2) == (2, true))
    }

    /// With no account or no tracker nothing is counted or marked, and
    /// nothing is written.
    @Test func noAccountOrNoTrackerIsNothing() {
        let (ledger, kv) = Self.ledger()
        #expect(ledger.bumpAndShouldShare(did: "", trackerUri: Self.run) == (0, false))
        #expect(ledger.bumpAndShouldShare(did: Self.me, trackerUri: "", every: 1) == (0, false))
        ledger.markSharedBefore(did: "", trackerUri: Self.run)
        ledger.markSharedBefore(did: Self.me, trackerUri: "")
        ledger.markMilestone(did: "", trackerUri: Self.run, event: "goal")
        ledger.markMilestone(did: Self.me, trackerUri: "", event: "goal")
        #expect(kv.string(forKey: "tracker-share-") == nil && kv.string(forKey: "tracker-share-did:plc:me") == nil)
        #expect(!ledger.hasSharedBefore(did: "", trackerUri: Self.run) && !ledger.hasFiredMilestone(did: Self.me, trackerUri: "", event: "goal"))
    }

    @Test func theLedgerAnswersAsTheJSAnswers() throws {
        let fixture: JSStoreLeafFixture.Share = try JSStoreLeafFixture.load("js-store-leaf-share")
        var rows = Mismatches()
        var kinds: Set<String> = []
        var fired = 0
        for sequence in fixture.sequences {
            let kv = MemoryKeyValueStore()
            for (key, text) in sequence.stored { kv.setString(text, forKey: key) }
            let ledger = ShareLedger(kv: kv)
            for (n, step) in sequence.steps.enumerated() {
                let at = "\(sequence.name), step \(n + 1) (\(step.do))"
                let did = fixture.dids[step.did]
                let uri = fixture.uris[step.uri]
                kinds.insert(step.do)
                switch step.do {
                case "bump":
                    let answer = try step.every.map { ledger.bumpAndShouldShare(did: did, trackerUri: uri, every: try JSCoreFixture.double($0)) }
                        ?? ledger.bumpAndShouldShare(did: did, trackerUri: uri)
                    rows.check(answer.count, try #require(step.count), "\(at): the count")
                    rows.check(answer.fire, try #require(step.fire as Bool?), "\(at): fire")
                    if answer.fire { fired += 1 }
                case "has":
                    rows.check(ledger.hasSharedBefore(did: did, trackerUri: uri), try #require(step.is as Bool?), at)
                case "mark":
                    ledger.markSharedBefore(did: did, trackerUri: uri)
                case "fired":
                    rows.check(ledger.hasFiredMilestone(did: did, trackerUri: uri, event: try #require(step.event)), try #require(step.is as Bool?), at)
                case "latch":
                    ledger.markMilestone(did: did, trackerUri: uri, event: try #require(step.event))
                default:
                    Issue.record("\(at): a step this test does not know")
                }
            }
            // What is left: the same texts under the same keys, by what they
            // say (the JS writes its keys in the order it made them). A text
            // that is not JSON was never rewritten: it is there byte for byte.
            for did in fixture.dids {
                let key = ShareLedger.key(did: did)
                let left = sequence.left[key]
                let text = kv.string(forKey: key)
                rows.check(text != nil, left != nil, "\(sequence.name): a text is left under \(key)")
                if let said = JSStoreLeafFixture.json(left) {
                    rows.check(JSStoreLeafFixture.json(text), said, "\(sequence.name): the text under \(key)")
                } else {
                    rows.checkText(text, left, "\(sequence.name): the text under \(key), which is not JSON")
                }
            }
        }
        rows.report("shareStore.js")
        #expect(kinds == ["bump", "has", "mark", "fired", "latch"])
        #expect(fired > 100)
        #expect(fixture.sequences.count >= 100)
    }

    /// A text this ledger could not have written is read as empty where the
    /// JS throws on it or adds 1 to something that is no number: only the
    /// ledger writes the key (ShareLedger.swift's header).
    @Test(arguments: [
        "null", "5", "true", "\"counts\"", "[]", "[{\"counts\":{}}]", "{}", "{\"posted\":{}}", "{\"counts\":null,\"posted\":null,\"milestones\":null}",
        "{\"counts\":[],\"posted\":[],\"milestones\":[]}", "{\"counts\":\"x\",\"posted\":7,\"milestones\":true}",
        "{\"counts\":{\"at://did:plc:me/to.atpota.tracker.number/run1\":\"3\"}}", "{\"counts\":{\"at://did:plc:me/to.atpota.tracker.number/run1\":2.5}}",
        "{\"counts\":{\"at://did:plc:me/to.atpota.tracker.number/run1\":true}}", "{\"counts\":{\"at://did:plc:me/to.atpota.tracker.number/run1\":{}}}",
    ])
    func aTextTheLedgerCouldNotHaveWrittenReadsAsEmpty(_ stored: String) {
        let (ledger, kv) = Self.ledger()
        kv.setString(stored, forKey: "tracker-share-did:plc:me")
        #expect(!ledger.hasSharedBefore(did: Self.me, trackerUri: Self.run))
        #expect(!ledger.hasFiredMilestone(did: Self.me, trackerUri: Self.run, event: "goal"))
        #expect(kv.string(forKey: "tracker-share-did:plc:me") == stored)       // reading repairs nothing
        #expect(ledger.bumpAndShouldShare(did: Self.me, trackerUri: Self.run, every: 2) == (1, false))
        #expect(ledger.bumpAndShouldShare(did: Self.me, trackerUri: Self.run, every: 2) == (2, true))
        ledger.markSharedBefore(did: Self.me, trackerUri: Self.run)
        ledger.markMilestone(did: Self.me, trackerUri: Self.run, event: "goal")
        #expect(ledger.hasSharedBefore(did: Self.me, trackerUri: Self.run))
        #expect(ledger.hasFiredMilestone(did: Self.me, trackerUri: Self.run, event: "goal"))
    }

    /// A count at the top of `Int` stays there: nothing traps.
    @Test func aCountAtTheTopStays() {
        let (ledger, kv) = Self.ledger()
        kv.setString("{\"counts\":{\"\(Self.run)\":\(Int.max)},\"posted\":{}}", forKey: "tracker-share-did:plc:me")
        #expect(ledger.bumpAndShouldShare(did: Self.me, trackerUri: Self.run).count == Int.max)
        #expect(ledger.bumpAndShouldShare(did: Self.me, trackerUri: Self.run).count == Int.max)
    }
}
