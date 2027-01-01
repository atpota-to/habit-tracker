// What an account's records are kept as between launches, and its file
// (docs/ios/port/02-store.md §3.6, vectors §5.21). Painting it into the store
// is `TrackerStore.initialize`'s.

import Foundation
import Synchronization
import Testing
@testable import TrackerKit

@MainActor @Suite struct SnapshotTests {
    typealias V = StoreVectors

    /// `persist()`'s keys.
    static let keys: Set = [
        "trackers", "entriesByTracker", "entryParts", "folderParts", "folders", "challenges", "participations", "follows",
        "likes", "blocks", "dashboards", "widgets", "preferences", "progress", "referral", "profile", "runningTimer",
        "checkins", "checkinRecords", "levelSaid", "known", "recount",
    ]

    private func variants(_ file: String) throws -> [(name: String, did: String, snapshot: JSONObject)] {
        let fixture = try TrackerJSON.decode(Fixtures.data(file)).objectValue
        return try #require(fixture?["variants"]?.objectValue).compactMap { name, value in
            guard let v = value.objectValue, let did = v["did"]?.stringValue,
                  let snapshot = v["snapshot"]?.objectValue else { return nil }
            return (name, did, snapshot)
        }
    }

    private func encoded(_ snapshot: StoreSnapshot) throws -> JSONObject {
        try #require(TrackerJSON.decode(TrackerJSON.encoder.encode(snapshot)).objectValue)
    }

    // MARK: The web's

    /// Every record of every sample account, as the web keeps it.
    @Test(arguments: ["preview-london-2026-10-18T0900.json", "preview-london-2026-10-18T1400.json",
                      "preview-london-2026-10-18T2020.json", "preview-london-2026-10-18T2040.json",
                      "preview-london-2026-10-18T2114.json", "preview-utc-2026-10-18T2020.json"])
    func theFixtures(_ file: String) throws {
        let all = try variants(file)
        #expect(!all.isEmpty)
        for (name, did, json) in all {
            let snapshot = StoreSnapshot(json: json, did: did)
            #expect(snapshot.paints, "\(name)")
            let slices = snapshot.slices
            func rows(_ key: String) -> [JSONObject] { json[key]?.arrayValue?.compactMap(\.objectValue) ?? [] }
            func same(_ a: [RepoRecord], _ b: [JSONObject]) -> Bool {
                a.count == b.count && zip(a, b).allSatisfy { r, o in
                    r.rkey == o["rkey"]?.stringValue && r.value == o["value"]?.objectValue
                        && (o["uri"]?.stringValue).map { $0 == r.uri } ?? !r.uri.isEmpty
                }
            }
            #expect(same(slices.trackers, rows("trackers")), "\(name)")
            #expect(slices.trackers.map(\.substrate?.rawValue) == rows("trackers").map { $0["substrate"]?.stringValue }, "\(name)")
            for slice in ListSlice.allCases {
                #expect(same(slices[slice], rows(slice.rawValue)), "\(name) \(slice)")
                #expect(slices[slice].allSatisfy { $0.collection == slice.collection.nsid }, "\(name) \(slice)")
            }
            for slice in SingletonSlice.allCases {
                #expect(slices[slice]?.value == json[slice.rawValue]?.objectValue?["value"]?.objectValue, "\(name) \(slice)")
            }
            let entries = json["entriesByTracker"]?.objectValue ?? [:]
            #expect(Set(slices.entriesByTracker.keys) == Set(entries.keys), "\(name)")
            for (tracker, list) in entries {
                let listed = list.arrayValue?.compactMap(\.objectValue) ?? []
                #expect(same(slices.entriesByTracker[tracker] ?? [], listed), "\(name) \(tracker)")
            }
            #expect(snapshot.runningTimer?.trackerUri == json["runningTimer"]?.objectValue?["trackerUri"]?.stringValue)

            let again = try encoded(snapshot)
            #expect(Set(again.keys) == Self.keys, "\(name)")
            #expect(Set(json.keys).isSubset(of: Self.keys), "nothing of the web's is left behind")
            #expect(StoreSnapshot(json: again, did: did) == snapshot, "\(name)")
            let decoder = TrackerJSON.decoder
            decoder.userInfo[.trackerDid] = did
            #expect(try decoder.decode(StoreSnapshot.self, from: TrackerJSON.encoder.encode(snapshot)) == snapshot, "\(name)")
        }
    }

    // MARK: Painting

    @Test func whatPaints() {
        #expect(StoreSnapshot(json: ["trackers": []], did: V.me).paints, "an empty account is ready, not loading")
        for json in [[:], ["trackers": .null], ["trackers": "x"], ["folders": []]] as [JSONObject] {
            #expect(!StoreSnapshot(json: json, did: V.me).paints)
        }
        let old = StoreSnapshot(json: ["trackers": []], did: V.me)
        #expect(old.slices == RecordSlices() && old.knownSlices.isEmpty && old.runningTimer == nil)
    }

    @Test func known() {
        let snapshot = StoreSnapshot(json: ["trackers": [], "known": ["preferences", "bogus", 5]], did: V.me)
        #expect(snapshot.knownSlices == [.preferences])
        #expect(StoreSnapshot(RecordSlices(), runningTimer: nil, known: [.profile, .preferences]).known == ["preferences", "profile"])
    }

    /// What is still to be counted again; a snapshot from before it was kept
    /// says nothing of it.
    @Test func recounts() {
        let posts = V.uri("number", "posts")
        #expect(StoreSnapshot(json: ["trackers": [], "recount": [.string(posts)]], did: V.me).recount == [posts])
        for json in [[:], ["recount": .null], ["recount": 7], ["recount": [3, .null]]] as [JSONObject] {
            let snapshot = StoreSnapshot(json: json.merging(["trackers": []]) { _, new in new }, did: V.me)
            #expect(snapshot.paints && (snapshot.recount ?? []).isEmpty)
        }
        #expect(StoreSnapshot(RecordSlices(), runningTimer: nil, known: [], recounts: ["b", "a"]).recount == ["a", "b"])
    }

    /// The level this device has said; one from before it was kept says none.
    @Test func levelSaid() throws {
        #expect(StoreSnapshot(json: ["trackers": [], "levelSaid": 13], did: V.me).levelSaid == 13)
        for json in [[:], ["levelSaid": .null], ["levelSaid": "13"]] as [JSONObject] {
            let snapshot = StoreSnapshot(json: json.merging(["trackers": []]) { _, new in new }, did: V.me)
            #expect(snapshot.paints && snapshot.levelSaid == nil)
        }
        let snapshot = StoreSnapshot(RecordSlices(), runningTimer: nil, known: [], levelSaid: 4)
        #expect(try encoded(snapshot)["levelSaid"] == 4)
    }

    /// One bad row costs that row.
    @Test func aRowItCantRead() {
        let snapshot = StoreSnapshot(json: V.object("""
        {"trackers":[5,{"uri":"\(V.uri("number", "a"))","rkey":"a","substrate":"number","value":{"name":"A"}},{"nope":1}],
         "entriesByTracker":{"\(V.uri("number", "a"))":[null,{"rkey":"e1","value":{"value":3}}],"x":5},"folders":{},"runningTimer":{}}
        """), did: V.me)
        #expect(snapshot.slices.trackers.map(\.tracker.name) == ["A"])
        #expect(snapshot.slices.entriesByTracker.mapValues { $0.map(\.uri) } == [V.uri("number", "a"): [V.uri("entry", "e1")]],
                "an entry the web saved bare has its URI again")
        #expect(snapshot.folders == nil && snapshot.runningTimer == nil)
    }

    /// The state goes out and comes back whole: the private parts, a joined
    /// row's too, and the clock.
    @Test func aState() throws {
        let part: JSONObject = ["fields": [["key": "hr", "value": 150]]]
        var row = V.row("entry", "r1", cid: "c", ["fields": [["key": "hr", "value": 150]], "n": 1.5])
        row.part = JoinedPart(uri: V.uri(in: V.personal, "entryPart", "r1"), rkey: "r1", space: V.personal,
                              value: part, entryFields: [])
        var slices = RecordSlices()
        slices.trackers = [V.row("dataset", "ride", ["name": "Ride"]), V.row("number", "s1", space: V.personal, ["name": "Pulse"])]
        slices.entriesByTracker = [V.uri("dataset", "ride"): [row]]
        for slice in ListSlice.allCases { slices[slice] = [V.row(String(slice.collection.nsid.dropFirst(20)), "x", part)] }
        slices.entryParts = [V.row("entryPart", "r1", space: V.personal, part)]
        slices.folderParts = [V.row("folderPart", "f", space: V.personal, ["members": []])]
        for slice in SingletonSlice.allCases { slices[slice] = V.row(String(slice.collection.nsid.dropFirst(20)), "self", part) }
        slices.referral = nil
        let clock = RunningClock(trackerUri: V.uri("time", "t"), startedAt: "2026-10-18T09:00:00.000Z", category: "Deep")
        let snapshot = StoreSnapshot(slices, runningTimer: clock, known: [.referral])
        let json = try encoded(snapshot)
        #expect(Set(json.keys) == Self.keys && json["referral"] == .null)
        let back = StoreSnapshot(json: json, did: V.me)
        #expect(back.slices == slices && back.runningTimer == clock && back.knownSlices == [.referral])
    }

    /// A record nested as deep as a host may send one, a stranger's challenge
    /// or a member's: written off the main actor, whose threads have 512 KB,
    /// and read again with everything beside it.
    @Test func theDeepestRecord() async throws {
        try await withRig { rig in
            var deep: JSONValue = 1
            for i in 0 ..< OrderedJSON.maxNesting - 3 { deep = i % 2 == 0 ? .array([deep]) : .object(["a": deep]) }
            var slices = state("beside it").slices
            slices.challenges = [V.row("challenge", "c", ["name": "Deep", "x": deep])]
            slices.entriesByTracker = [V.uri("number", "a"): [V.row("entry", "e", ["x": deep])]]
            rig.cache.save(StoreSnapshot(slices, runningTimer: nil, known: []), did: V.me)
            rig.timers.advance(ms: 250)
            try await until { rig.text() != nil }
            let back = try #require(rig.cache.snapshot(did: V.me))
            #expect(name(back) == "beside it" && back.slices == slices)
        }
    }

    // MARK: The file

    private struct Rig {
        let files: StoreFiles
        let timers = ManualStoreTimers()
        let cache: SnapshotCache

        @MainActor init(_ folder: URL) {
            files = StoreFiles(root: folder)
            cache = SnapshotCache(files: files, timers: timers)
        }

        func text(_ did: String = V.me) -> String? { try? String(contentsOf: files.snapshot(did: did), encoding: .utf8) }
    }

    private func withRig(_ body: @MainActor (Rig) async throws -> Void) async throws {
        let folder = FileManager.default.temporaryDirectory
            .appendingPathComponent("snapshots-\(UUID().uuidString)", isDirectory: true)
        defer { try? FileManager.default.removeItem(at: folder) }
        try await body(Rig(folder))
    }

    private final class Said: Sendable {
        private let messages = Mutex<[String]>([])
        var count: Int { messages.withLock { $0.count } }
        func add(_ message: String) { messages.withLock { $0.append(message) } }
    }

    private func state(_ name: String) -> StoreSnapshot {
        var slices = RecordSlices()
        slices.trackers = [V.row("number", "a", ["name": .string(name)])]
        return StoreSnapshot(slices, runningTimer: nil, known: [])
    }

    private func name(_ snapshot: StoreSnapshot?) -> String? { snapshot?.trackers?.first?.tracker.name }

    /// Waits for a write off the main actor.
    private func until(_ done: @MainActor () -> Bool) async throws {
        for _ in 0 ..< 1000 where !done() { try await Task.sleep(for: .milliseconds(5)) }
        #expect(done())
    }

    /// Read off the main actor before it is asked for: what is asked for next
    /// is what was read, and what is asked for after that is the file.
    @Test func readingAhead() async throws {
        try await withRig { rig in
            rig.cache.save(state("one"), did: V.me)
            rig.cache.persistNow()
            // Two at once share one read.
            async let first: Void = rig.cache.readAhead(did: V.me)
            async let second: Void = rig.cache.readAhead(did: V.me)
            _ = await (first, second)
            let other = SnapshotCache(files: rig.files, timers: rig.timers)
            other.save(state("two"), did: V.me)
            other.persistNow()
            #expect(name(rig.cache.snapshot(did: V.me)) == "one", "it was read before")
            #expect(name(rig.cache.snapshot(did: V.me)) == "two", "and is used once")
            // Another account's, one with no file, and nobody's.
            await rig.cache.readAhead(did: V.me)
            await rig.cache.readAhead(did: "did:plc:other")
            #expect(rig.cache.snapshot(did: "did:plc:other") == nil)
            await rig.cache.readAhead(did: "")
            #expect(name(rig.cache.snapshot(did: V.me)) == "two")
        }
    }

    /// A change, a delete or a sign-out after the file was read ahead is never
    /// painted over with it.
    @Test func whatWasReadAheadGoesStale() async throws {
        try await withRig { rig in
            rig.cache.save(state("one"), did: V.me)
            rig.cache.persistNow()
            await rig.cache.readAhead(did: V.me)
            rig.cache.save(state("two"), did: V.me)
            #expect(name(rig.cache.snapshot(did: V.me)) == "two")
            await rig.cache.readAhead(did: V.me)
            rig.cache.remove(did: V.me)
            #expect(rig.cache.snapshot(did: V.me) == nil)

            rig.cache.save(state("three"), did: V.me)
            // One still waiting to be written isn't in the file yet.
            await rig.cache.readAhead(did: V.me)
            #expect(rig.text() == nil && name(rig.cache.snapshot(did: V.me)) == "three")

            // A change while it is being read.
            async let read: Void = rig.cache.readAhead(did: V.me)
            await Task.yield()
            rig.cache.save(state("four"), did: V.me)
            await read
            #expect(name(rig.cache.snapshot(did: V.me)) == "four")

            await rig.cache.readAhead(did: V.me)
            rig.cache.forgetReadAhead()
            let other = SnapshotCache(files: rig.files, timers: rig.timers)
            other.save(state("five"), did: V.me)
            other.persistNow()
            #expect(name(rig.cache.snapshot(did: V.me)) == "five")
        }
    }

    /// A burst is one write, of the last state.
    @Test func aBurst() async throws {
        try await withRig { rig in
            rig.cache.save(state("one"), did: V.me)
            rig.timers.advance(ms: 200)
            rig.cache.save(state("two"), did: V.me)
            #expect(rig.timers.count == 1 && rig.text() == nil)
            rig.timers.advance(ms: 50)
            try await until { rig.text() != nil }
            #expect(name(rig.cache.snapshot(did: V.me)) == "two")
            #expect(rig.timers.count == 0)
            rig.cache.save(state("three"), did: V.me)
            #expect(rig.timers.count == 1)
            rig.timers.advance(ms: 250)
            try await until { name(rig.cache.snapshot(did: V.me)) == "three" }
        }
    }

    /// Leaving the foreground writes before it returns.
    @Test func atOnce() async throws {
        try await withRig { rig in
            rig.cache.persistNow()
            #expect(rig.text() == nil, "nothing was waiting")
            rig.cache.save(state("one"), did: V.me)
            rig.cache.persistNow()
            #expect(name(rig.cache.snapshot(did: V.me)) == "one" && rig.timers.count == 0)
        }
    }

    /// The writer has the state but hasn't had its turn: leaving the foreground
    /// then may be the last the process does.
    @Test func atOnceWhateverTheWriterHas() async throws {
        for _ in 0 ..< 20 {
            try await withRig { rig in
                rig.cache.save(state("one"), did: V.me)
                rig.timers.advance(ms: 250)
                rig.cache.persistNow()
                #expect(name(StoreSnapshot(json: V.object(rig.text() ?? "{}"), did: V.me)) == "one")
            }
        }
    }

    /// What is asked of an account's file is the last state saved: written,
    /// waiting or on its way.
    @Test func readingWhatWaits() async throws {
        try await withRig { rig in
            rig.cache.save(state("waiting"), did: V.me)
            #expect(name(rig.cache.snapshot(did: V.me)) == "waiting")
            rig.cache.save(state("on its way"), did: V.me)
            rig.timers.advance(ms: 250)
            #expect(rig.cache.json(did: V.me)?["trackers"]?.arrayValue?.count == 1)
            #expect(name(rig.cache.snapshot(did: V.me)) == "on its way")
            rig.cache.save(state("theirs"), did: "did:plc:other")
            #expect(name(rig.cache.snapshot(did: V.me)) == "on its way" && rig.text("did:plc:other") == nil)
        }
    }

    /// The last state asked for is the one the file ends with, whichever
    /// thread wrote last.
    @Test func theLastOneStands() async throws {
        try await withRig { rig in
            for i in 0 ..< 40 {
                rig.cache.save(state("slow \(i)"), did: V.me)
                rig.timers.advance(ms: 250)
                rig.cache.save(state("last \(i)"), did: V.me)
                rig.cache.persistNow()
                #expect(name(rig.cache.snapshot(did: V.me)) == "last \(i)")
            }
            try await Task.sleep(for: .milliseconds(50))
            #expect(name(rig.cache.snapshot(did: V.me)) == "last 39")
        }
    }

    @Test func twoAccounts() async throws {
        try await withRig { rig in
            rig.cache.save(state("mine"), did: V.me)
            rig.cache.save(state("theirs"), did: "did:plc:other")
            #expect(name(rig.cache.snapshot(did: V.me)) == "mine", "written before the other's takes its place")
            rig.cache.persistNow()
            #expect(name(rig.cache.snapshot(did: "did:plc:other")) == "theirs")
            rig.cache.save(state("again"), did: "did:plc:other")
            rig.cache.remove(did: "did:plc:other")
            rig.cache.persistNow()
            #expect(rig.text("did:plc:other") == nil && rig.timers.count == 0, "nothing brings it back")
            #expect(rig.text() != nil)
        }
    }

    /// Signing out while a write is on its way.
    @Test func removedMidWrite() async throws {
        try await withRig { rig in
            for _ in 0 ..< 20 {
                rig.cache.save(state("x"), did: V.me)
                rig.timers.advance(ms: 250)
                rig.cache.remove(did: V.me)
            }
            try await Task.sleep(for: .milliseconds(50))
            #expect(rig.text() == nil)
        }
    }

    @Test func badFiles() async throws {
        try await withRig { rig in
            #expect(rig.cache.snapshot(did: V.me) == nil && rig.cache.json(did: V.me) == nil)
            try rig.files.prepare()
            let url = rig.files.snapshot(did: V.me)
            for text in ["", "{", "[]", "null", #"{"trackers":"#] {
                try Data(text.utf8).write(to: url)
                #expect(rig.cache.snapshot(did: V.me) == nil && rig.cache.json(did: V.me) == nil, "\(text)")
            }
            try Data(#"{"runningTimer":{"trackerUri":"at://x"}}"#.utf8).write(to: url)
            #expect(rig.cache.snapshot(did: V.me) == nil, "it draws nothing")
            #expect(rig.cache.json(did: V.me)?["runningTimer"]?.objectValue?["trackerUri"] == "at://x",
                    "but another account's clock can still be read")
        }
    }

    /// A write that fails says so and leaves the file there was.
    @Test func aWriteThatFails() async throws {
        try await withRig { rig in
            rig.cache.save(state("one"), did: V.me)
            rig.cache.persistNow()
            let blocked = StoreFiles(root: rig.files.snapshot(did: V.me))
            let said = Said()
            let log = LogSink { _, message in said.add(message) }
            let cache = SnapshotCache(files: blocked, timers: rig.timers, log: log)
            cache.save(state("two"), did: V.me)
            cache.persistNow()
            #expect(said.count == 1)
            #expect(name(rig.cache.snapshot(did: V.me)) == "one")
        }
    }

    /// What a load leaves is written only where the file doesn't say it.
    @Test func aLoadThatBroughtNothing() async throws {
        try await withRig { rig in
            var one = state("one")
            one.entriesByTracker = ["a": [V.row("entry", "e1", ["value": 1]), V.row("entry", "e2", ["value": 2])]]
            one.checkinRecords = [V.row("checkin", "evening-2026-10-18-1", ["answered": []])]
            one.entryParts = [V.row("entryPart", "r1", space: V.personal, ["fields": []])]
            one.runningTimer = RunningClock(trackerUri: V.uri("time", "t"), startedAt: "2026-10-18T09:00:00.000Z")
            rig.cache.saveLoaded(one, did: V.me)
            #expect(rig.timers.count == 1, "there is no file yet")
            rig.cache.persistNow()
            rig.cache.saveLoaded(one, did: V.me)
            #expect(rig.timers.count == 0)

            // Read from the file, at a launch.
            let launched = SnapshotCache(files: rig.files, timers: rig.timers)
            await launched.readAhead(did: V.me)
            let held = try #require(launched.snapshot(did: V.me))
            launched.saveLoaded(held, did: V.me)
            #expect(rig.timers.count == 0)

            // Anything else, and it is written.
            let changes: [(String, (inout StoreSnapshot) -> Void)] = [
                ("a name", { $0.trackers?[0].value["name"] = "two" }),
                ("a cid", { $0.trackers?[0].cid = "bafy" }),
                ("a tracker more", { $0.trackers?.append(V.row("list", "b")) }),
                ("an entry changed", { $0.entriesByTracker?["a"]?[1].value["value"] = 3 }),
                ("an entry gone", { $0.entriesByTracker?["a"]?.removeLast() }),
                ("another tracker's entries", { $0.entriesByTracker?["b"] = [] }),
                ("an occurrence", { $0.checkinRecords?[0].value["finishedAt"] = "x" }),
                ("a part", { $0.entryParts = [] }),
                ("an area's part", { $0.folderParts?.append(V.row("folderPart", "f", space: V.personal)) }),
                ("a folder", { $0.folders?.append(V.row("folder", "f")) }), ("a challenge", { $0.challenges?.append(V.row("challenge", "c")) }),
                ("a participation", { $0.participations?.append(V.row("challengeParticipant", "p")) }),
                ("a follow", { $0.follows?.append(V.row("follow", "f")) }), ("a like", { $0.likes?.append(V.row("like", "l")) }),
                ("a block", { $0.blocks?.append(V.row("block", "b")) }), ("a board", { $0.dashboards?.append(V.row("dashboard", "d")) }),
                ("a chart", { $0.widgets?.append(V.row("dashboard.widget", "w")) }),
                ("the preferences", { $0.preferences = V.row("preferences", "self", ["theme": "dark"]) }),
                ("the progress", { $0.progress = V.row("progress", "self") }), ("the referral", { $0.referral = V.row("referral", "self") }),
                ("the profile", { $0.profile = V.row("profile", "self") }), ("the check-ins", { $0.checkins = V.row("checkins", "self") }),
                ("the clock", { $0.runningTimer = nil }), ("what is known", { $0.known = ["profile"] }),
                ("a recount", { $0.recount = ["a"] }), ("the level", { $0.levelSaid = 4 }),
            ]
            for (what, change) in changes {
                let timers = ManualStoreTimers(), cache = SnapshotCache(files: rig.files, timers: timers)
                var other = try #require(cache.snapshot(did: V.me))
                change(&other)
                cache.saveLoaded(other, did: V.me)
                #expect(timers.count == 1, "\(what)")
            }
        }
    }

    /// Swift holds two spellings of one letter equal; the file says which.
    @Test func aLoadThatSpellsItAnotherWay() async throws {
        try await withRig { rig in
            rig.cache.save(state("caf\u{E9}"), did: V.me)
            rig.cache.persistNow()
            rig.cache.saveLoaded(state("cafe\u{301}"), did: V.me)
            rig.cache.persistNow()
            let expected = try TrackerJSON.encode(.object(state("cafe\u{301}").json))
            #expect(rig.text().map { Data($0.utf8) } == expected)
        }
    }

    /// Where it isn't known what the file will say, it is written.
    @Test func aLoadWhileTheFileIsInDoubt() async throws {
        try await withRig { rig in
            let one = state("one"), two = state("two")
            rig.cache.save(one, did: V.me)
            rig.cache.persistNow()
            // Changed and back again, before the change was written and while it is.
            rig.cache.save(two, did: V.me)
            rig.cache.saveLoaded(one, did: V.me)
            rig.cache.persistNow()
            #expect(name(rig.cache.snapshot(did: V.me)) == "one")
            rig.cache.save(two, did: V.me)
            rig.timers.advance(ms: 250)
            rig.cache.saveLoaded(one, did: V.me)
            rig.cache.persistNow()
            #expect(name(rig.cache.snapshot(did: V.me)) == "one")

            // Another account's was the last one written.
            rig.cache.save(two, did: "did:plc:other")
            rig.cache.persistNow()
            rig.cache.saveLoaded(two, did: V.me)
            rig.cache.persistNow()
            #expect(name(rig.cache.snapshot(did: V.me)) == "two")

            // Gone, by our own hand and by another's.
            rig.cache.remove(did: V.me)
            rig.cache.saveLoaded(two, did: V.me)
            rig.cache.persistNow()
            #expect(rig.text() != nil)
            try FileManager.default.removeItem(at: rig.files.snapshot(did: V.me))
            rig.cache.saveLoaded(two, did: V.me)
            rig.cache.persistNow()
            #expect(rig.text() != nil)
        }
    }

    /// One that couldn't be written is tried again by the next load.
    @Test func aLoadAfterAWriteThatFailed() async throws {
        try await withRig { rig in
            let one = state("one"), folder = rig.files.snapshotsFolder
            try FileManager.default.createDirectory(at: rig.files.root, withIntermediateDirectories: true)
            try Data().write(to: folder)
            rig.cache.save(one, did: V.me)
            rig.cache.persistNow()
            try FileManager.default.removeItem(at: folder)
            rig.cache.saveLoaded(one, did: V.me)
            rig.cache.persistNow()
            #expect(name(rig.cache.snapshot(did: V.me)) == "one")
        }
    }

    /// Signing out must not say nothing of a file it couldn't delete.
    @Test(.enabled(if: getuid() != 0)) func aDeleteThatFails() async throws {
        try await withRig { rig in
            let said = Said()
            let cache = SnapshotCache(files: rig.files, timers: rig.timers, log: LogSink { level, _ in
                if level == .error { said.add("") }
            })
            cache.remove(did: V.me)
            #expect(said.count == 0, "there was none")
            cache.save(state("one"), did: V.me)
            cache.persistNow()
            let folder = rig.files.snapshotsFolder.path
            try FileManager.default.setAttributes([.posixPermissions: 0o555], ofItemAtPath: folder)
            cache.remove(did: V.me)
            try FileManager.default.setAttributes([.posixPermissions: 0o755], ofItemAtPath: folder)
            #expect(said.count == 1 && rig.text() != nil)
            cache.remove(did: V.me)
            #expect(said.count == 1 && rig.text() == nil)
        }
    }

    #if canImport(Darwin)
    /// 00 C-18: whoever makes the folders first, `prepare()` or a write, no
    /// file of the store's goes into a backup.
    @Test func outOfBackups() async throws {
        try await withRig { rig in
            rig.cache.save(state("one"), did: V.me)
            rig.cache.persistNow()
            try Outbox(log: OutboxLog(url: rig.files.outboxLog)).add(V.op("a", "entry", "e1"))
            for file in [rig.files.snapshot(did: V.me), rig.files.outboxLog] {
                let folder = URL(fileURLWithPath: file.deletingLastPathComponent().path, isDirectory: true)
                #expect(try folder.resourceValues(forKeys: [.isExcludedFromBackupKey]).isExcludedFromBackup == true,
                        "\(folder.lastPathComponent)")
            }
        }
    }

    /// Both files may be read once the phone was unlocked after it started
    /// (00 I-57).
    @Test func protection() async throws {
        try await withRig { rig in
            rig.cache.save(state("one"), did: V.me)
            rig.cache.persistNow()
            try Outbox(log: OutboxLog(url: rig.files.outboxLog)).add(V.op("a", "entry", "e1"))
            for url in [rig.files.snapshot(did: V.me), rig.files.outboxLog] {
                #expect(FileManager.default.fileExists(atPath: url.path))
                let set = try url.resourceValues(forKeys: [.fileProtectionKey]).fileProtection
                #expect(set == nil || set == .completeUntilFirstUserAuthentication, "none on a Mac's temporary folder")
            }
        }
    }
    #endif

    // MARK: A launch

    /// A launch whose load brings what the file holds writes nothing; one that
    /// brings something writes it.
    @Test func aLaunchThatBroughtNothing() async throws {
        let first = StoreWorld()
        let run = V.uri("number", "run")
        first.host.put(["name": "Run", "inputMethod": "value"], did: V.me, collection: TrackerCollection.number.nsid, rkey: "run")
        for day in 1 ... 9 {
            first.host.put(["tracker": .string(run), "date": .string("2026-10-0\(day)"), "value": .int(day)], did: V.me,
                           collection: TrackerCollection.entry.nsid, rkey: "e\(day)")
        }
        first.openSpaces()
        await first.signIn()
        await first.settle { first.store.status == .ready }
        first.store.persistNow()
        let file = first.device.files.snapshot(did: V.me)
        // Each write puts a new file in the old one's place.
        func which() throws -> Int? { try FileManager.default.attributesOfItem(atPath: file.path)[.systemFileNumber] as? Int }
        let before = try which()

        let second = StoreWorld(on: first.device, services: first.services, launch: 1)
        second.openSpaces()
        await second.signIn()
        await second.settle { second.store.loadedAt != nil }
        #expect(second.store.entries(for: run).count == 9)
        second.store.persistNow()
        #expect(try which() == before)
        await second.store.refresh()
        second.store.persistNow()
        #expect(try which() == before)

        first.host.put(["tracker": .string(run), "date": "2026-10-10", "value": 10], did: V.me, collection: TrackerCollection.entry.nsid, rkey: "e10")
        await second.store.refresh()
        second.store.persistNow()
        #expect(try which() != before)
        #expect(second.snapshots.snapshot(did: V.me)?.entriesByTracker?[run]?.count == 10)
    }
}
