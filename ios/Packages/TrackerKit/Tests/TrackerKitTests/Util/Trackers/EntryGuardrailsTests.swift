// An amount's bounds: `src/utils/guardrails.js`
// (docs/ios/port/05-utils-trackers.md §2.20, §5.17; check-you.mjs' 'a
// guardrail says a measured bound in the reader's unit').

import Foundation
import Testing
@testable import TrackerKit

@Suite struct EntryGuardrailsTests {
    static let locale = Locale(identifier: "en_US")
    static let me = "did:plc:test"
    static let metric = UnitsViewer(system: .metric, did: me)

    static func entry(_ raw: JSONObject) -> EntryConfig { EntryConfig(raw: raw) }
    static func check(_ e: JSONObject?, _ stored: Int, scale: Int = 0, unit: String = "", tracker: TrackerRef? = nil,
                      viewer: UnitsViewer = metric) -> GuardrailResult {
        EntryGuardrails.check(e.map(entry), finalScaled: stored, scale: scale, unit: unit, tracker: tracker, viewer: viewer, locale: locale)
    }

    @Test(arguments: [
        (["min": 400, "max": 1200], 1300, 1, "kg", "Over the daily cap of 120 kg"),
        (["min": 400, "max": 1200], 350, 1, "kg", "Below the minimum of 40 kg"),
        (["min": 400, "max": 1200], 400, 1, "kg", nil),
        (["min": 400, "max": 1200], 1200, 1, "kg", nil),
        (["max": 30], 30, 0, "", nil),
        (["max": 12345], 20000, 1, "", "Over the daily cap of 1,234.5"),
        (["max": 5], 6, 0, "", "Over the daily cap of 5"),
        (["step": 1], 6, 0, "", nil),
        ([:], 6, 0, "", nil),
    ] as [(JSONObject, Int, Int, String, String?)])
    func freeText(_ e: JSONObject, _ stored: Int, _ scale: Int, _ unit: String, _ refused: String?) {
        #expect(Self.check(e, stored, scale: scale, unit: unit).message == refused)
    }

    @Test func noneMeansNoBounds() {
        #expect(Self.check(nil, 5) == .ok && Self.check(nil, 5).isOK)
        #expect(EntryGuardrails.has(Self.entry(["min": 0])))
        #expect(!EntryGuardrails.has(Self.entry(["step": 1])))
        #expect(!EntryGuardrails.has(nil))
    }

    // MARK: Measured

    static func run(_ more: JSONObject) -> TrackerRef {
        RepoRecord(uri: "at://\(me)/to.atpota.tracker.number/run", rkey: "run", collection: "to.atpota.tracker.number",
                   value: ["name": "Run", "inputMethod": "value", "dimension": "distance", "unit": "m", "scale": 3]
                       .merging(more) { _, b in b })
    }

    @Test func aMeasuredBoundInTheReadersUnit() {
        let e: JSONObject = ["min": 2_000_000, "max": 50_000_000]
        let run = Self.run(["entry": .object(e)])
        let imperial = UnitsViewer(system: .imperial, did: Self.me)
        func at(_ stored: Int, _ viewer: UnitsViewer) -> String? {
            Self.check(e, stored, scale: 3, unit: "m", tracker: run, viewer: viewer).message
        }
        #expect(at(1_000_000, Self.metric) == "Below the minimum of 2 km")
        #expect(at(60_000_000, Self.metric) == "Over the daily cap of 50 km")
        // Compared on the stored integers.
        #expect(at(2_000_000, Self.metric) == nil && at(50_000_000, Self.metric) == nil)
        #expect(at(1_000_000, imperial) == "Below the minimum of 1.24 mi")
        #expect(at(60_000_000, imperial) == "Over the daily cap of 31.07 mi")
        #expect(Self.check(nil, 99, tracker: run) == .ok)
    }

    @Test func theOwnerReadsTheirPin() {
        let e: JSONObject = ["max": 1_508_760]
        let pool = Self.run(["unitOverride": "yd", "entry": .object(e)])
        #expect(Self.check(e, 2_000_000, scale: 3, unit: "m", tracker: pool, viewer: UnitsViewer(system: .imperial, did: Self.me)).message
            == "Over the daily cap of 1,650 yd")
        #expect(Self.check(e, 2_000_000, scale: 3, unit: "m", tracker: pool, viewer: UnitsViewer(system: .metric, did: "did:plc:x")).message
            == "Over the daily cap of 1,509 m")
    }

    @Test func freeTextWithOrWithoutItsTracker() {
        let e: JSONObject = ["min": 40, "max": 120]
        let sleep = RepoRecord(uri: "at://\(Self.me)/to.atpota.tracker.number/sleep", rkey: "sleep", collection: "to.atpota.tracker.number",
                               value: ["name": "Sleep", "inputMethod": "value", "unit": "hrs", "scale": 1, "entry": .object(e)])
        for tracker in [nil, sleep] {
            #expect(Self.check(e, 130, scale: 1, unit: "hrs", tracker: tracker).message == "Over the daily cap of 12 hrs")
            #expect(Self.check(e, 30, scale: 1, unit: "hrs", tracker: tracker).message == "Below the minimum of 4 hrs")
        }
    }
}
