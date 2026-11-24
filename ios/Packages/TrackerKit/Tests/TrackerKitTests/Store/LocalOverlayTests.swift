import Foundation
import Testing
import TrackerKit

/// The overlay (02 §2.6): 02 §5.5's computed case and the rules under it,
/// and every case of `js-store-pure-overlay.json` and
/// `js-store-pure-overlay-entries.json`, which ran trackerStore.js's own
/// `overlayLocalWrites`. `SpaceMerge`'s cases are
/// here too (00 §4.6 names no suite of its own for it): `SpaceMergeTests`
/// below, with every sequence of `js-store-pure-spaces.json`.
@Suite struct LocalOverlayTests {
    private static let me = "did:plc:me"
    private static let personal = "at://did:plc:me/space/to.atpota.tracker.personal/self"
    private static func nsid(_ name: String) -> String { "to.atpota.tracker.\(name)" }

    private static func write(_ op: OutboxOp, queued: Bool) -> LoadJournal.LocalWrite {
        LoadJournal.LocalWrite(op: op, queued: queued)
    }

    private static func put(_ collection: String, _ rkey: String, _ record: JSONObject, ts: Int, space: String? = nil, queued: Bool = true) -> LoadJournal.LocalWrite {
        write(.put(did: me, collection: nsid(collection), rkey: rkey, record: record, space: space, ts: ts, id: "o\(ts)"), queued: queued)
    }

    private static func delete(_ collection: String, _ rkey: String, ts: Int, space: String? = nil, queued: Bool = true) -> LoadJournal.LocalWrite {
        write(.delete(did: me, collection: nsid(collection), rkey: rkey, space: space, ts: ts, id: "o\(ts)"), queued: queued)
    }

    // MARK: 02 §5.5

    @Test func theSpecsComputedCase() {
        let t1 = "at://did:plc:me/to.atpota.tracker.number/t1"
        let slices = LocalOverlay.Slices(
            trackers: [
                RepoRecord(uri: t1, rkey: "t1", cid: "c1", collection: Self.nsid("number"),
                           value: ["name": "Run", "updatedAt": "2026-10-18T08:00:00.000Z"]),
                RepoRecord(uri: "at://did:plc:me/to.atpota.tracker.list/t2", rkey: "t2", cid: "c2", collection: Self.nsid("list"), value: ["name": "Notes"]),
            ],
            entriesByTracker: [t1: [RepoRecord(uri: "at://did:plc:me/to.atpota.tracker.entry/old", rkey: "old", collection: Self.nsid("entry"),
                                               value: ["tracker": .string(t1), "date": "2026-10-17", "value": 1])]],
            folders: [RepoRecord(uri: "f", rkey: "f1", collection: Self.nsid("folder"),
                                 value: ["name": "Remote newer", "updatedAt": "2026-10-18T12:00:00.000Z"])],
            preferences: RepoRecord(uri: "p", rkey: "self", cid: "cp", collection: Self.nsid("preferences"),
                                    value: ["theme": "dark", "updatedAt": "2026-10-18T06:00:00.000Z"]))
        let local = [
            Self.put("number", "t1", ["name": "Run 2", "updatedAt": "2026-10-18T09:00:00.000Z"], ts: 1),
            Self.put("entry", "e1", ["tracker": .string(t1), "date": "2026-10-18", "value": 3], ts: 2),
            Self.delete("entry", "old", ts: 3),
            Self.put("folder", "f1", ["name": "Mine older", "updatedAt": "2026-10-18T10:00:00.000Z"], ts: 4, queued: false),
            Self.put("folder", "f2", ["name": "New folder", "updatedAt": "2026-10-18T10:00:00.000Z"], ts: 5),
            Self.put("preferences", "self", ["theme": "light", "updatedAt": "2026-10-18T09:30:00.000Z"], ts: 6),
            Self.delete("list", "t2", ts: 7),
        ]
        let out = LocalOverlay.overlayLocalWrites(slices, local: local, did: Self.me)
        #expect(out.trackers.map { [$0.rkey, $0.value["name"]?.stringValue, $0.cid] } == [["t1", "Run 2", "c1"]])
        #expect(out.entriesByTracker.mapValues { $0.map { [$0.rkey, $0.uri, $0.cid] } }
            == [t1: [["e1", "at://did:plc:me/to.atpota.tracker.entry/e1", nil]]])
        #expect(out.folders.map { [$0.rkey, $0.value["name"]?.stringValue, $0.uri] }
            == [["f2", "New folder", "at://did:plc:me/to.atpota.tracker.folder/f2"], ["f1", "Remote newer", "f"]])
        let preferences = out.preferences
        #expect(preferences?.uri == "at://did:plc:me/to.atpota.tracker.preferences/self")
        #expect(preferences?.cid == "cp" && preferences?.rkey == "self")
        #expect(preferences?.value == ["theme": "light", "updatedAt": "2026-10-18T09:30:00.000Z"])
    }

    @Test func anEntryDeleteThatEmptiesAListRemovesItsKey() {
        let tracker = "at://did:plc:me/to.atpota.tracker.time/tt"
        let slices = LocalOverlay.Slices(entriesByTracker: [
            tracker: [RepoRecord(uri: "at://did:plc:me/to.atpota.tracker.entry/e1", rkey: "e1", collection: Self.nsid("entry"), value: ["date": "2026-10-18"])],
            "\(tracker)x": [],
        ])
        let out = LocalOverlay.overlayLocalWrites(slices, local: [Self.delete("entry", "e1", ts: 1)], did: Self.me)
        // The list it emptied is gone; a list that was empty before stays.
        #expect(out.entriesByTracker == ["\(tracker)x": []])
    }

    @Test func aSpaceOpOnlyFindsRowsInItsSpace() {
        let pub = RepoRecord(uri: "at://did:plc:me/to.atpota.tracker.folder/f1", rkey: "f1", collection: Self.nsid("folder"), value: ["name": "Public"])
        let inSpace = RepoRecord(uri: "\(Self.personal)/did:plc:me/to.atpota.tracker.folder/f1", rkey: "f1", collection: Self.nsid("folder"),
                                 value: ["name": "Private"])
        let out = LocalOverlay.overlayLocalWrites(LocalOverlay.Slices(folders: [pub, inSpace]),
                                                  local: [Self.put("folder", "f1", ["name": "Mine"], ts: 1, space: Self.personal)], did: Self.me)
        #expect(out.folders.map { $0.value["name"]?.stringValue } == ["Public", "Mine"])
        #expect(out.folders[1].space == Self.personal && out.folders[1].uri == inSpace.uri)
        let gone = LocalOverlay.overlayLocalWrites(LocalOverlay.Slices(folders: [pub, inSpace]),
                                                   local: [Self.delete("folder", "f1", ts: 1)], did: Self.me)
        #expect(gone.folders == [inSpace])
    }

    @Test func aSingletonOpInASpaceOrUnderAnotherKeyAndTimerAndCommentOpsArePassedOver() {
        let preferences = RepoRecord(uri: "p", rkey: "self", cid: "cp", collection: Self.nsid("preferences"), value: ["theme": "dark"])
        let slices = LocalOverlay.Slices(preferences: preferences)
        let local = [
            Self.put("preferences", "self", ["theme": "light"], ts: 1, space: Self.personal),
            Self.put("preferences", "mine", ["theme": "light"], ts: 2),
            Self.put("timer", "self", ["tracker": "at://did:plc:me/to.atpota.tracker.time/t1", "startedAt": "2026-10-18T10:00:00.000Z"], ts: 3),
            Self.put("comment", "k1", ["text": "hi"], ts: 4),
        ]
        let out = LocalOverlay.overlayLocalWrites(slices, local: local, did: Self.me)
        #expect(out == slices)
        // A singleton delete clears it.
        let cleared = LocalOverlay.overlayLocalWrites(slices, local: [Self.delete("preferences", "self", ts: 5, queued: false)], did: Self.me)
        #expect(cleared.preferences == nil)
    }

    @Test func writesAreLaidOldestFirstAndOccurrencesSortedAfter() {
        let late = RepoRecord(uri: "at://did:plc:me/to.atpota.tracker.checkin/m-2026-10-18-1", rkey: "m-2026-10-18-1", collection: Self.nsid("checkin"),
                              value: ["date": "2026-10-18"])
        let early = RepoRecord(uri: "at://did:plc:me/to.atpota.tracker.checkin/m-2026-10-17-1", rkey: "m-2026-10-17-1", collection: Self.nsid("checkin"),
                               value: ["date": "2026-10-17"])
        let out = LocalOverlay.overlayLocalWrites(LocalOverlay.Slices(checkinRecords: [late, early]),
                                                  local: [Self.put("folder", "f2", ["name": "Second"], ts: 3),
                                                          Self.put("folder", "f1", ["name": "First"], ts: 1)], did: Self.me)
        // Each new folder goes first, the later write last of all.
        #expect(out.folders.map(\.rkey) == ["f2", "f1"])
        #expect(out.checkinRecords == [early, late])
    }

    @Test func anEmptyCidIsNoneOnASingletonAndKeptElsewhere() {
        // `cid: prev?.cid || null` for a singleton, `prev?.cid ?? null` for the rest.
        let preferences = RepoRecord(uri: "p", rkey: "self", cid: "", collection: Self.nsid("preferences"), value: [:])
        let folder = RepoRecord(uri: "f", rkey: "f1", cid: "", collection: Self.nsid("folder"), value: [:])
        let out = LocalOverlay.overlayLocalWrites(LocalOverlay.Slices(folders: [folder], preferences: preferences),
                                                  local: [Self.put("preferences", "self", ["theme": "light"], ts: 1),
                                                          Self.put("folder", "f1", ["name": "F"], ts: 2)], did: Self.me)
        #expect(out.preferences?.cid == nil)
        #expect(out.folders.first?.cid == "")
    }

    @Test func noWritesLeaveTheSlicesUnsorted() {
        let older = RepoRecord(uri: "a", rkey: "a", collection: Self.nsid("number"), value: ["updatedAt": "2026-10-18T08:00:00.000Z"])
        let newer = RepoRecord(uri: "b", rkey: "b", collection: Self.nsid("number"), value: ["updatedAt": "2026-10-18T12:00:00.000Z"])
        let slices = LocalOverlay.Slices(trackers: [older, newer])
        #expect(LocalOverlay.overlayLocalWrites(slices, local: [], did: Self.me) == slices)
        // A tracker op that finds nothing still sorts the trackers.
        let sorted = LocalOverlay.overlayLocalWrites(slices, local: [Self.delete("number", "zz", ts: 1)], did: Self.me)
        #expect(sorted.trackers == [newer, older])
    }

    @Test func aFlushedPutYieldsOnlyToALaterUpdatedAt() {
        let folder = RepoRecord(uri: "at://did:plc:me/to.atpota.tracker.folder/f1", rkey: "f1", collection: Self.nsid("folder"),
                                value: ["name": "PDS", "updatedAt": "2026-10-18T10:00:00.000Z"])
        func name(_ record: JSONObject, queued: Bool) -> String? {
            LocalOverlay.overlayLocalWrites(LocalOverlay.Slices(folders: [folder]), local: [Self.put("folder", "f1", record, ts: 1, queued: queued)],
                                            did: Self.me).folders.first?.value["name"]?.stringValue
        }
        #expect(name(["name": "Mine", "updatedAt": "2026-10-18T09:00:00.000Z"], queued: false) == "PDS")
        #expect(name(["name": "Mine", "updatedAt": "2026-10-18T10:00:00.000Z"], queued: false) == "Mine")
        #expect(name(["name": "Mine"], queued: false) == "PDS")
        #expect(name(["name": "Mine", "updatedAt": "2026-10-18T09:00:00.000Z"], queued: true) == "Mine")
    }

    /// A list holding one rkey twice: the record a put replaces (whose cid
    /// it keeps, and which a flushed put may yield to) is the first of the
    /// two in the list's order at that write, which is the order it came in
    /// until a put sorts it. Each answer is the JS's (trackerStore.js
    /// bundled, as `store-pure.mjs` runs it).
    @Test func aPutReplacesTheFirstOfTwoRecordsOfOneKeyInTheListsOrderThen() {
        let tracker = "at://did:plc:me/to.atpota.tracker.number/t0"
        func entry(_ rkey: String, cid: String, _ value: JSONObject) -> RepoRecord {
            var value = value
            value["tracker"] = .string(tracker)
            return RepoRecord(uri: "at://did:plc:me/to.atpota.tracker.entry/\(rkey)", rkey: rkey, cid: cid, collection: Self.nsid("entry"), value: value)
        }
        let list = [
            entry("dup", cid: "late", ["date": "2026-10-18", "createdAt": "2026-10-18T10:00:00.000Z", "value": 1]),
            entry("dup", cid: "early", ["date": "2026-10-16", "createdAt": "2026-10-16T08:00:00.000Z", "value": 2,
                                        "updatedAt": "2026-10-18T12:00:00.000Z"]),
            entry("x", cid: "cx", ["date": "2026-10-17", "value": 3]),
        ]
        let y = Self.put("entry", "y", ["tracker": .string(tracker), "date": "2026-10-19", "value": 4], ts: 1)
        func dup(queued: Bool) -> LoadJournal.LocalWrite {
            Self.put("entry", "dup", ["tracker": .string(tracker), "date": "2026-10-18", "value": 9, "updatedAt": "2026-10-18T09:00:00.000Z"],
                     ts: 2, queued: queued)
        }
        func laid(_ local: [LoadJournal.LocalWrite]) -> [String] {
            let out = LocalOverlay.overlayLocalWrites(LocalOverlay.Slices(entriesByTracker: [tracker: list]), local: local, did: Self.me)
            return (out.entriesByTracker[tracker] ?? []).map { "\($0.rkey) \($0.cid ?? "nil") \(jsString($0.value["value"]))" }
        }
        // Sorted by the put of y first: "early" (16 October) is first of the two.
        #expect(laid([y, dup(queued: true)]) == ["x cx 3", "dup early 9", "y nil 4"])
        // Never sorted: "late" came in first.
        #expect(laid([dup(queued: true)]) == ["x cx 3", "dup late 9"])
        // Flushed, it yields to "early", whose updatedAt is later, and the list stays as y's put sorted it.
        #expect(laid([y, dup(queued: false)]) == ["dup early 2", "x cx 3", "dup late 1", "y nil 4"])
        // Flushed, with "late" first, which has no updatedAt: nothing to yield to.
        #expect(laid([dup(queued: false)]) == ["x cx 3", "dup late 9"])
    }

    /// A backfill's queued puts, one a day, laid over three years of
    /// entries (the overlay a load runs while a connection's history or a
    /// Health import drains, and the cold start's, C-43). Each put once cost
    /// a filter and a sort of the whole list, about 0.8 s for a thousand in
    /// a release build; now the list is sorted once, at the end.
    @Test func aThousandQueuedPutsOverAThousandEntriesAreQuick() {
        let tracker = "at://did:plc:me/to.atpota.tracker.number/t1"
        let cal = JSCalendar(timeZone: TimeZone(identifier: "Europe/London") ?? .gmt)
        let start = cal.make(2023, 0, 1)
        func day(_ i: Int) -> String { cal.dayKey(cal.addingDays(i, to: start)) }
        let have = (0..<1000).map { i in
            RepoRecord(uri: "at://did:plc:me/to.atpota.tracker.entry/e\(i)", rkey: "e\(i)", cid: "c\(i)", collection: Self.nsid("entry"),
                       value: ["tracker": .string(tracker), "date": .string(day(i)), "createdAt": .string("\(day(i))T12:00:00.000Z"), "value": 1])
        }
        // Every tenth replaces a day already there; the rest are days after them.
        let local = (0..<1000).map { i in
            let rkey = i % 10 == 0 ? "e\(i)" : "q\(i)"
            let at = i % 10 == 0 ? i : 1000 + i
            return Self.put("entry", rkey, ["tracker": .string(tracker), "date": .string(day(at)), "createdAt": .string("\(day(at))T12:00:00.000Z"),
                                            "value": 2, "auto": true], ts: i)
        }
        let started = CPUTime.now()
        let out = LocalOverlay.overlayLocalWrites(LocalOverlay.Slices(entriesByTracker: [tracker: have]), local: local, did: Self.me)
        let took = CPUTime.now() - started
        let list = out.entriesByTracker[tracker] ?? []
        #expect(list.count == 1900)
        #expect(list.map(\.rkey) == list.stableSorted(by: byEntryTime).map(\.rkey))
        #expect(list.first { $0.rkey == "e10" }.map { "\($0.cid ?? "nil") \(jsString($0.value["value"]))" } == "c10 2")
        #expect(took < .seconds(2), "took \(took) of CPU time")
    }

    // MARK: js-store-pure-overlay.json

    @Test func everyCaseOfTheJS() throws {
        let fixture = try JSStorePureFixture.load("js-store-pure-overlay", as: JSStorePureFixture.Overlay.self)
        var mismatches = Mismatches()
        for row in fixture.cases {
            let slices = try JSStorePureFixture.slices(row.slices)
            let local = try row.local.map { LoadJournal.LocalWrite(op: try OutboxOp(json: $0.op), queued: $0.queued) }
            let got = LocalOverlay.overlayLocalWrites(slices, local: local, did: fixture.did)
            let want = try JSStorePureFixture.slices(row.result)
            mismatches.check(got.trackers, want.trackers, "\(row.name) trackers")
            mismatches.check(got.entriesByTracker, want.entriesByTracker, "\(row.name) entriesByTracker")
            for slice in ListSlice.allCases { mismatches.check(got[list: slice], want[list: slice], "\(row.name) \(slice)") }
            for slice in SingletonSlice.allCases { mismatches.check(got[singleton: slice], want[singleton: slice], "\(row.name) \(slice)") }
        }
        #expect(fixture.cases.count >= 60)
        mismatches.report("js-store-pure-overlay")
    }

    // MARK: js-store-pure-overlay-entries.json

    @Test func everyEntryCaseOfTheJS() throws {
        let fixture = try JSStorePureFixture.load("js-store-pure-overlay-entries", as: JSStorePureFixture.Overlay.self)
        var mismatches = Mismatches()
        for row in fixture.cases {
            let slices = try JSStorePureFixture.slices(row.slices)
            let local = try row.local.map { LoadJournal.LocalWrite(op: try OutboxOp(json: $0.op), queued: $0.queued) }
            let got = LocalOverlay.overlayLocalWrites(slices, local: local, did: fixture.did)
            let want = try JSStorePureFixture.slices(row.result)
            mismatches.check(got.trackers, want.trackers, "\(row.name) trackers")
            mismatches.check(got.entriesByTracker, want.entriesByTracker, "\(row.name) entriesByTracker")
        }
        #expect(fixture.cases.count >= 36)
        mismatches.report("js-store-pure-overlay-entries")
    }
}

/// trackerStore.js#mergeSpaceData and withHeldSpaceRecords (02 §2.10).
@Suite struct SpaceMergeTests {
    private static let me = "did:plc:me"
    private static let personal = "at://did:plc:me/space/to.atpota.tracker.personal/self"
    private static let group = "at://did:plc:me/space/to.atpota.tracker.group/3kgroup"
    private static func nsid(_ name: String) -> String { "to.atpota.tracker.\(name)" }

    private static func tracker(_ rkey: String, space: String? = nil, substrate: Substrate = .number, at: String = "2026-10-18T10:00:00.000Z") -> RepoRecord {
        let uri = space.map { "\($0)/\(me)/\(substrate.collection.nsid)/\(rkey)" } ?? "at://\(me)/\(substrate.collection.nsid)/\(rkey)"
        return RepoRecord(uri: uri, rkey: rkey, collection: substrate.collection.nsid, space: space, value: ["updatedAt": .string(at)])
    }

    private static func folder(_ rkey: String, space: String? = nil) -> RepoRecord {
        let uri = space.map { "\($0)/\(me)/\(nsid("folder"))/\(rkey)" } ?? "at://\(me)/\(nsid("folder"))/\(rkey)"
        return RepoRecord(uri: uri, rkey: rkey, collection: nsid("folder"), space: space, value: [:])
    }

    private static func entry(_ rkey: String, of tracker: RepoRecord) -> RepoRecord {
        RepoRecord(uri: "\(tracker.uri)-\(rkey)", rkey: rkey, collection: nsid("entry"), space: tracker.space, value: ["tracker": .string(tracker.uri)])
    }

    private static func state(_ status: SpaceStore.Status, supported: Bool, reason: SpaceStore.Reason? = nil, uris: [String] = []) -> SpaceMerge.SpaceState {
        SpaceMerge.SpaceState(status: status, supported: supported, reason: reason, uris: uris)
    }

    @Test func thePlan() {
        #expect(SpaceMerge.plan(Self.state(.idle, supported: false)) == .keepHeld)
        #expect(SpaceMerge.plan(Self.state(.checking, supported: true, uris: [Self.personal])) == .keepHeld)
        #expect(SpaceMerge.plan(Self.state(.unsupported, supported: false)) == .keepHeld)
        #expect(SpaceMerge.plan(Self.state(.unsupported, supported: false, reason: .pds, uris: [Self.personal])) == .publicOnly)
        #expect(SpaceMerge.plan(Self.state(.unsupported, supported: false, reason: .backend)) == .publicOnly)
        #expect(SpaceMerge.plan(Self.state(.ready, supported: true)) == .publicOnly)
        #expect(SpaceMerge.plan(Self.state(.ready, supported: true, uris: [Self.personal, Self.group])) == .read([Self.personal, Self.group]))
        #expect(SpaceMerge.spaceTrackerCollections == ["number", "time", "list", "dataset", "game", "project"].map(Self.nsid))
    }

    @Test func withHeldRecordsKeepsTheStoresSpaceRecords() {
        let pub = Self.tracker("p", at: "2026-10-18T08:00:00.000Z")
        let mine = Self.tracker("s", space: Self.personal, at: "2026-10-18T12:00:00.000Z")
        let store = SpaceMerge.Slices(trackers: [Self.tracker("old"), mine], entriesByTracker: [mine.uri: [Self.entry("e", of: mine)], pub.uri: []],
                                      folders: [Self.folder("f", space: Self.group), Self.folder("g")])
        let out = SpaceMerge.withHeldSpaceRecords(SpaceMerge.Slices(trackers: [pub], entriesByTracker: [pub.uri: [Self.entry("x", of: pub)]]), store: store)
        #expect(out.trackers == [mine, pub])
        #expect(out.entriesByTracker == [pub.uri: [Self.entry("x", of: pub)], mine.uri: [Self.entry("e", of: mine)]])
        #expect(out.folders == [Self.folder("f", space: Self.group)])
    }

    @Test func readsThatThrowThreeTimesAreTakenAsTheyRead() {
        let mine = Self.tracker("s", space: Self.personal)
        let store = SpaceMerge.Slices(trackers: [mine])
        var streaks = SpaceMerge.FailStreaks()
        for _ in 0..<2 {
            let held = SpaceMerge.readsThrew(base: SpaceMerge.Slices(), store: store, streaks: &streaks)
            #expect(held.partial && held.slices.trackers == [mine])
        }
        let taken = SpaceMerge.readsThrew(base: SpaceMerge.Slices(), store: store, streaks: &streaks)
        #expect(!taken.partial && taken.slices.trackers.isEmpty && streaks.whole == 3)
        _ = SpaceMerge.merge(base: SpaceMerge.Slices(), bundles: [], store: store, streaks: &streaks)
        #expect(streaks.whole == 0)
    }

    @Test func aFailedTrackerReadHoldsAndIsPartialUntilTheThirdLoad() {
        let held = Self.tracker("h", space: Self.personal, substrate: .time)
        let other = Self.tracker("n", space: Self.personal, substrate: .number)
        let store = SpaceMerge.Slices(trackers: [held, other], entriesByTracker: [held.uri: [Self.entry("e", of: held)]])
        let bundle = SpaceBundle(space: Self.personal, trackers: [Self.tracker("fresh", space: Self.personal)], failed: [Self.nsid("time")])
        var streaks = SpaceMerge.FailStreaks()
        for load in 1...3 {
            let out = SpaceMerge.merge(base: SpaceMerge.Slices(), bundles: [bundle], store: store, streaks: &streaks)
            #expect(streaks.bySpace[Self.personal] == load)
            #expect(out.reads[Self.personal] == Set(["number", "list", "dataset", "game", "project"].map(Self.nsid)))
            if load < 3 {
                // Only the failed collection's records are held.
                #expect(out.partial && out.slices.trackers.map(\.rkey) == ["fresh", "h"])
            } else {
                #expect(!out.partial && out.slices.trackers.map(\.rkey) == ["fresh"])
            }
            // A held entry list goes with an entry failure, not a tracker one.
            #expect(out.slices.entriesByTracker.isEmpty)
        }
        let whole = SpaceMerge.merge(base: SpaceMerge.Slices(), bundles: [SpaceBundle(space: Self.personal)], store: store, streaks: &streaks)
        #expect(!whole.partial && streaks.bySpace.isEmpty)
    }

    @Test func aFailedChallengeOrEntryReadHoldsWithoutMakingTheLoadPartial() {
        let mine = Self.tracker("s", space: Self.group)
        let challenge = RepoRecord(uri: "\(Self.group)/\(Self.me)/\(Self.nsid("challenge"))/c", rkey: "c", collection: Self.nsid("challenge"), value: [:])
        let store = SpaceMerge.Slices(trackers: [mine], entriesByTracker: [mine.uri: [Self.entry("old", of: mine)], "at://did:plc:me/space": []],
                                      challenges: [challenge])
        let bundle = SpaceBundle(space: Self.group, trackers: [mine], entriesByTracker: [mine.uri + "2": [Self.entry("new", of: mine)]],
                                 failed: [Self.nsid("challenge"), Self.nsid("entry")])
        var streaks = SpaceMerge.FailStreaks()
        let out = SpaceMerge.merge(base: SpaceMerge.Slices(), bundles: [bundle], store: store, streaks: &streaks)
        #expect(!out.partial)
        #expect(out.slices.challenges == [challenge])
        #expect(out.slices.entriesByTracker == [mine.uri: [Self.entry("old", of: mine)], mine.uri + "2": [Self.entry("new", of: mine)]])
    }

    // MARK: js-store-pure-spaces.json

    @Test func everySequenceOfTheJS() throws {
        let fixture = try JSStorePureFixture.load("js-store-pure-spaces", as: JSStorePureFixture.Spaces.self)
        var mismatches = Mismatches()
        var steps = 0
        for sequence in fixture.sequences {
            let store = try JSStorePureFixture.spaceSlices(sequence.held)
            var streaks = SpaceMerge.FailStreaks()
            for (n, step) in sequence.steps.enumerated() {
                steps += 1
                let row = "\(sequence.name) step \(n)"
                let state = SpaceMerge.SpaceState(status: try #require(SpaceStore.Status(rawValue: step.space.state.status)),
                                                  supported: step.space.state.supported ?? false,
                                                  reason: step.space.state.reason.flatMap(SpaceStore.Reason.init(rawValue:)),
                                                  uris: step.space.uris)
                let base = try JSStorePureFixture.spaceSlices(step.base)
                let got: SpaceMerge.Result
                switch SpaceMerge.plan(state) {
                case .keepHeld: got = SpaceMerge.Result(slices: SpaceMerge.withHeldSpaceRecords(base, store: store))
                case .publicOnly: got = SpaceMerge.Result(slices: base)
                case .read(let uris):
                    if step.throws?.isEmpty == false {
                        got = SpaceMerge.readsThrew(base: base, store: store, streaks: &streaks)
                    } else {
                        let bundles = try step.bundles.map(JSStorePureFixture.bundle)
                        let ordered = uris.map { uri in bundles.first { $0.space == uri } ?? SpaceBundle(space: uri) }
                        got = SpaceMerge.merge(base: base, bundles: ordered, store: store, streaks: &streaks)
                    }
                }
                let want = try JSStorePureFixture.spaceSlices(step.result)
                mismatches.check(got.slices.trackers, want.trackers, "\(row) trackers")
                mismatches.check(got.slices.entriesByTracker, want.entriesByTracker, "\(row) entriesByTracker")
                mismatches.check(got.slices.folders, want.folders, "\(row) folders")
                mismatches.check(got.slices.challenges, want.challenges, "\(row) challenges")
                mismatches.check(got.slices.participations, want.participations, "\(row) participations")
                mismatches.check(got.partial, step.result["partial"]?.boolValue ?? false, "\(row) partial")
                var reads: [String: Set<String>] = [:]
                for pair in step.reads {
                    let parts = try #require(pair.arrayValue)
                    reads[try #require(parts.first?.stringValue)] = Set((parts.last?.arrayValue ?? []).compactMap(\.stringValue))
                }
                mismatches.check(got.reads, reads, "\(row) reads")
                var whole = 0
                var bySpace: [String: Int] = [:]
                for pair in step.streak {
                    let parts = try #require(pair.arrayValue)
                    let key = try #require(parts.first?.stringValue)
                    let count = try #require(parts.last?.intValue)
                    if key == "*" { whole = count } else { bySpace[key] = count }
                }
                mismatches.check(streaks.whole, whole, "\(row) streak *")
                mismatches.check(streaks.bySpace, bySpace, "\(row) streaks")
            }
        }
        #expect(steps >= 40)
        mismatches.report("js-store-pure-spaces")
    }
}
