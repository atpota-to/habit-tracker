import Foundation
import Testing
import TrackerKit

/// The snapshot's value types (02 §3.2, §3.6), which unit 2w declared ahead
/// of the store: `StoreSnapshot` as a plain value, the running clock it
/// holds, and the two small enums of `StoreTypes.swift`. 02 gives no case
/// for any of them alone; these hold each to the JS's own spelling.
///
/// K3.3 adds 02 §5.21's cases with the snapshot's `Codable` pair.
@Suite struct SnapshotTests {
    // MARK: StoreSnapshot

    /// The slices are named as trackerStore.js `persist()` names them, in
    /// its order: the preview account's snapshot is what `persist()` wrote,
    /// less `known` (Fixtures/README.md).
    @Test func theSlicesAreTheKeysPersistWrites() throws {
        let url = try #require(Bundle.module.url(forResource: "preview-london-2026-10-18T2020", withExtension: "json", subdirectory: "Fixtures"))
        guard case .object(let top) = try OrderedJSON.parse(Data(contentsOf: url)),
              case .object(let variants)? = top.first(where: { $0.key == "variants" })?.value,
              case .object(let artboard)? = variants.first(where: { $0.key == "artboard" })?.value,
              case .object(let snapshot)? = artboard.first(where: { $0.key == "snapshot" })?.value
        else {
            Issue.record("the preview fixture has no artboard snapshot")
            return
        }
        let slices = Mirror(reflecting: StoreSnapshot()).children.compactMap(\.label)
        #expect(slices == snapshot.map(\.key) + ["known"])
        #expect(slices.count == 18)
    }

    @Test func aSnapshotStartsWithNothingAndHoldsWhatItIsGiven() {
        let empty = StoreSnapshot()
        #expect(empty.trackers == nil && empty.entriesByTracker == nil && empty.runningTimer == nil && empty.known == nil)
        #expect(Mirror(reflecting: empty).children.allSatisfy { child in
            if case Optional<Any>.none = child.value { true } else { false }
        })

        let tracker = RepoRecord(uri: "at://did:plc:me/to.atpota.tracker.time/3kread", rkey: "3kread", collection: "to.atpota.tracker.time",
                                 value: ["name": "Reading"])
        let clock = RunningClock(trackerUri: tracker.uri, startedAt: "2026-10-18T19:00:00.000Z")
        var held = StoreSnapshot(trackers: [tracker], entriesByTracker: [tracker.uri: []], runningTimer: clock, known: ["preferences"])
        #expect(held.trackers == [tracker])
        #expect(held.entriesByTracker == [tracker.uri: []])
        #expect(held.runningTimer == clock)
        #expect(held.known == ["preferences"])
        #expect(held != empty)
        // An empty list is a slice that is there: it is what paints.
        held.trackers = []
        #expect(held.trackers != nil && held != StoreSnapshot(entriesByTracker: [tracker.uri: []], runningTimer: clock, known: ["preferences"]))
    }

    // MARK: RunningClock

    private struct ModelsFixture: Decodable { var runningTimer: RunningClock }

    /// The bench's running clock, as the JS holds one: `note: null`.
    @Test func theRunningClockReadsTheJSShape() throws {
        let fixture: ModelsFixture = try JSCoreFixture.load("models-fixture")
        #expect(fixture.runningTimer == RunningClock(
            trackerUri: "at://did:plc:test/to.atpota.tracker.time/reading", startedAt: "2026-09-19T12:50:00.000Z", category: "Papers", note: nil))
    }

    @Test func aClockWithNoCategoryOrNote() throws {
        let bare = RunningClock(trackerUri: "at://did:plc:me/to.atpota.tracker.time/3kread", startedAt: "2026-10-18T19:00:00.000Z")
        #expect(bare.category == nil && bare.note == nil)
        // startClock writes `category ?? null` and `note ?? null`; a snapshot from before either existed has neither key.
        let nulls = #"{"trackerUri":"at://did:plc:me/to.atpota.tracker.time/3kread","startedAt":"2026-10-18T19:00:00.000Z","category":null,"note":null}"#
        let absent = #"{"trackerUri":"at://did:plc:me/to.atpota.tracker.time/3kread","startedAt":"2026-10-18T19:00:00.000Z"}"#
        #expect(try JSONDecoder().decode(RunningClock.self, from: Data(nulls.utf8)) == bare)
        #expect(try JSONDecoder().decode(RunningClock.self, from: Data(absent.utf8)) == bare)
        // Written back under the JS's keys, a nil left out.
        let written = try TrackerJSON.decode(JSONEncoder().encode(bare))
        #expect(written == ["trackerUri": "at://did:plc:me/to.atpota.tracker.time/3kread", "startedAt": "2026-10-18T19:00:00.000Z"])
    }

    @Test func aWholeClockRoundTrips() throws {
        let clock = RunningClock(trackerUri: "at://did:plc:me/space/to.atpota.tracker.personal/self/did:plc:me/to.atpota.tracker.time/3kread",
                                 startedAt: "2026-10-18T19:00:00.000Z", category: "Novel", note: "Chapter 4")
        let written = try JSONEncoder().encode(clock)
        #expect(try TrackerJSON.decode(written) == [
            "trackerUri": .string(clock.trackerUri), "startedAt": "2026-10-18T19:00:00.000Z", "category": "Novel", "note": "Chapter 4",
        ])
        #expect(try JSONDecoder().decode(RunningClock.self, from: written) == clock)
        #expect(Set([clock, clock, RunningClock(trackerUri: clock.trackerUri, startedAt: clock.startedAt)]).count == 2)
    }

    /// A clock is not one without the tracker it runs on and its start.
    @Test func aClockNeedsItsTrackerAndItsStart() {
        #expect(throws: DecodingError.self) {
            try JSONDecoder().decode(RunningClock.self, from: Data(#"{"startedAt":"2026-10-18T19:00:00.000Z"}"#.utf8))
        }
        #expect(throws: DecodingError.self) {
            try JSONDecoder().decode(RunningClock.self, from: Data(#"{"trackerUri":"at://did:plc:me/to.atpota.tracker.time/3kread"}"#.utf8))
        }
    }

    // MARK: LoadStatus, CounterOp

    /// trackerStore.js's `status` strings and `logNumber`'s `op`.
    @Test func theStoresEnumsAreSpelledAsTheJSSpellsThem() throws {
        #expect([LoadStatus.idle, .loading, .ready, .error].map(\.rawValue) == ["idle", "loading", "ready", "error"])
        #expect(LoadStatus(rawValue: "ready") == .ready)
        #expect(LoadStatus(rawValue: "Ready") == nil && LoadStatus(rawValue: "") == nil)
        #expect(try JSONDecoder().decode([LoadStatus].self, from: Data(#"["idle","error"]"#.utf8)) == [.idle, .error])
        #expect(String(decoding: try JSONEncoder().encode([LoadStatus.loading]), as: UTF8.self) == #"["loading"]"#)

        #expect([CounterOp.set, .add].map(\.rawValue) == ["set", "add"])
        #expect(CounterOp(rawValue: "add") == .add && CounterOp(rawValue: "sum") == nil)
        // 04's NumberWrite and 05's LoadFacts are Hashable and hold one each.
        #expect(Set([CounterOp.set, .add, .set]).count == 2)
        #expect(Set([LoadStatus.idle, .idle]).count == 1)
    }
}
