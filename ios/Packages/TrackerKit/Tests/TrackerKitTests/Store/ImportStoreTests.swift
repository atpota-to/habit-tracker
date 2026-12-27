// Workouts written from files (docs/ios/port/02-store.md §1.22, §2.29, §3.4,
// vectors §5.36; `check-spaces.mjs`'s route groups,
// `src/state/trackerStore.js#importWorkouts`; D-28): the public figures and a
// trimmed route in the entry, the private ones in its part, and what was added
// by hand, or written before, left as it is.

import Foundation
import Testing
@testable import TrackerKit

@MainActor @Suite struct ImportStoreTests {
    typealias V = StoreVectors
    typealias World = ImportWorld

    static let running = World.running, cycling = World.cycling, lift = World.lift
    static let r2 = World.r2, c1 = World.c1, c2 = World.c2, c3 = World.c3, old = World.old
    static let unavailableWords = "Average heart rate wasn’t saved: it’s kept in your private space, which isn’t available here."
    static let loadingWords = "Average heart rate wasn’t saved: it’s kept in your private space, which hasn’t loaded yet."
    static let bare: Set<String> = ["$type", "tracker", "trackerKind", "date", "startedAt", "fields", "visibility", "auto", "createdAt"]

    private func words(_ record: JSONObject?) -> [String]? { PartsWorld.words(record?["fields"]) }
    private func route(_ record: JSONObject?) -> JSONObject? { record?["route"]?.objectValue }
    private func text(_ ops: [OutboxOp]) -> String { "\(ops.map { $0.record ?? [:] })" }
    private func polyline(_ route: JSONObject) -> String { route["polyline"]?.stringValue ?? "" }

    // MARK: Asking

    @Test func whereRoutesGo() async {
        let world = await World.signedIn(), store = world.store
        #expect(store.partsAt != nil && world.row(Self.cycling, Self.c1)?.part != nil)
        #expect(store.routeWriteState(world.tracker(Self.running)) == .public && store.routeWriteState(world.tracker(Self.cycling)) == .private)
        #expect(store.routeWriteState(world.tracker(Self.lift)) == nil && store.routeWriteState(nil) == nil)
        #expect(store.routeWriteState(uri: Self.cycling) == .private && store.routeWriteState(uri: V.uri("dataset", "gone")) == nil)
        for (known, state) in [(PartsWorld.Spaces.off, RouteWriteState.unavailable), (.checking, .loading), (.noAnswer, .loading)] {
            world.parts.spaces(known)
            #expect(store.routeWriteState(uri: Self.cycling) == state && store.routeWriteState(uri: Self.running) == .public)
        }
        world.parts.spaces(.ready)
        world.set(Self.running, routes: nil)
        #expect(store.routeWriteState(uri: Self.running) == nil)
    }

    @Test func whoHoldsAnRkey() async {
        let world = await World.signedIn(), store = world.store
        #expect(store.heldEntryRkeys == [Self.old: Self.running, World.elsewhere: Self.running, Self.c1: Self.cycling])
        #expect(store.heldEntryRkeys == store.heldEntryRkeys)
        await world.imports([World.run], to: Self.running, at: "2026-10-10T09:00:00Z")
        #expect(store.heldEntryRkeys[Self.r2] == Self.running && store.heldEntryRkeys.count == 4)
        store.deleteRow(world.tracker(Self.running), entry: world.row(Self.running, Self.r2) ?? V.row("entry", ""))
        #expect(store.heldEntryRkeys.count == 3)
    }

    /// The first tracker in the account's order, then one the store doesn't
    /// hold (C-123).
    @Test func twoHoldersOfAnRkey() {
        let store = StoreWorld().store, row = V.row("entry", "3m2abcdefghij")
        store.trackers = [V.row("dataset", "z"), V.row("dataset", "a")]
        store.entriesByTracker = [V.uri("dataset", "a"): [row], V.uri("dataset", "z"): [row], V.uri("dataset", "0"): [row, V.row("entry", "x")]]
        #expect(store.heldEntryRkeys == ["3m2abcdefghij": V.uri("dataset", "z"), "x": V.uri("dataset", "0")])
        store.entriesByTracker[V.uri("dataset", "z")] = []
        #expect(store.heldEntryRkeys["3m2abcdefghij"] == V.uri("dataset", "a"))
    }

    // MARK: Written

    @Test func aPublicOne() async throws {
        let world = await World.signedIn()
        let (got, step) = await world.imports([World.run], to: Self.running, at: "2026-10-10T09:00:00Z")
        #expect(got == ImportResult(ok: true, written: [Self.r2], routes: .kept) && step.ops == ["put entry/\(Self.r2)"] && step.sent == step.ops)
        let record = try #require(step.record("entry"))
        #expect(record == ["$type": .string("\(V.ns).entry"), "tracker": .string(Self.running), "trackerKind": "dataset", "date": "2026-10-10",
                           "startedAt": "2026-10-10T07:00:00.000Z", "endedAt": "2026-10-10T08:00:00.000Z",
                           "fields": PartsWorld.json([("distance", 10_200_000), ("moving", 3130), ("hr", 148)]),
                           "route": .object(World.Loop.a.public), "visibility": "public", "auto": true, "createdAt": "2026-10-10T07:00:00.000Z"],
                "no cadence: Running hasn't it on; no backfill, value, note or photos")
        let kept = try #require(route(record))
        #expect(Set(kept.keys) == ["polyline", "trimmed"] && kept["trimmed"] == 500 && WorkoutRoute.decodePolyline(polyline(kept)).count <= 500)
        #expect(world.row(Self.running, Self.r2)?.value == record && world.parts.hostEntry(Self.r2) == record)
    }

    @Test func privateOnes() async throws {
        let world = await World.signedIn()
        let (got, step) = await world.imports([World.ride2, World.ride3], to: Self.cycling, at: "2026-10-20T09:00:00Z")
        #expect(got == ImportResult(ok: true, written: [Self.c2, Self.c3], routes: .kept) && step.said.isEmpty)
        #expect(Set(step.ops) == ["put entry/\(Self.c2)", "put entry/\(Self.c3)", "put entryPart/\(Self.c2) personal", "put entryPart/\(Self.c3) personal"])
        for rkey in [Self.c2, Self.c3] {
            let entry = try #require(step.record("entry", rkey))
            #expect(entry["route"] == nil && words(entry) == ["distance 24300000", "moving 3720"] && entry["backfill"] == true)
            let ops = step.queued.filter { $0.rkey == rkey }
            #expect(ops.map(\.space) == [nil, V.personal] && ops[1].ts > ops[0].ts)
            #expect(step.sent.filter { $0.contains(rkey) } == ["put entry/\(rkey)", "put entryPart/\(rkey) personal"])
        }
        #expect(Set(try #require(step.record("entry", Self.c3)).keys) == Self.bare.union(["backfill"]), "no end in the file")
        #expect(step.record("entryPart", Self.c2) == ["$type": .string("\(V.ns).entryPart"), "entry": .string(V.uri("entry", Self.c2)),
                                                      "tracker": .string(Self.cycling), "fields": PartsWorld.json([("hr", 139)]),
                                                      "route": .object(World.Loop.c.private), "createdAt": "2026-10-12T07:00:00.000Z"])
        #expect(step.record("entryPart", Self.c3)?["fields"] == [] && route(step.record("entryPart", Self.c3)) == World.Loop.d.private)
        #expect(World.Loop.c.private["trimmed"] == nil)

        let row = try #require(world.row(Self.cycling, Self.c2))
        #expect(FieldPrivacy.routeOf(row)?.raw == World.Loop.c.private && row.value["route"] == nil)
        #expect(words(row.value) == ["distance 24300000", "moving 3720", "hr 139"])
        #expect(FieldPrivacy.routeOf(world.row(Self.cycling, Self.c3))?.raw == World.Loop.d.private)

        world.app.snapshots.persistNow()
        let saved = try #require(world.app.snapshots.json(did: V.me))
        #expect("\(saved["entryParts"] ?? .null)".contains(polyline(World.Loop.c.private)))
        let rows = saved["entriesByTracker"]?.objectValue?.values.flatMap { $0.arrayValue ?? [] } ?? []
        let entries = rows.map { $0.objectValue?["value"] ?? .null }
        #expect(!entries.isEmpty && !"\(entries)".contains(polyline(World.Loop.c.private)), "only in a part")
    }

    /// Nothing is said, posted or felt, and nothing counts towards a post; a
    /// run logged by hand does.
    @Test func quietly() async {
        let world = await World.signedIn(), app = world.app
        await world.imports([World.run], to: Self.running, at: "2026-10-10T09:00:00Z")
        await world.importRides()
        #expect(app.messages.isEmpty && app.haptics.felt.isEmpty && app.compose.pendingCount == 0 && app.services.posts.isEmpty)
        #expect(app.device.kv.string(forKey: ShareLedger.key(did: V.me)) == nil)
        await world.parts.step { $0.addRow(world.tracker(Self.running), fields: PartsWorld.cells([("distance", 3_000_000)]), date: "2026-10-14") }
        #expect(app.device.kv.string(forKey: ShareLedger.key(did: V.me)) != nil)
    }

    @Test func skipped() async {
        let world = await World.signedIn()
        let odd = ImportWorkout(rkey: World.rkey("fit:y", "2026-10-16"), startedAt: "2026-10-16T07:00:00.000Z", endedAt: nil, fields: [
            ["key": "reps", "value": 3], ["key": "value", "value": 1], ["key": "distance", "value": 1.5], ["key": "moving", "text": "52:10"],
        ])
        let (got, step) = await world.imports([
            World.read(World.elsewhere, "2026-10-09", World.ride(), World.Loop.c.private), World.read("not-a-tid", "2026-10-09", World.ride()),
            ImportWorkout(rkey: World.rkey("fit:x", "2026-10-15"), startedAt: "yesterday", endedAt: nil, fields: World.ride2.fields), odd,
        ], to: Self.cycling, at: "2026-10-20T09:00:00Z")
        #expect(got == ImportResult(ok: false, skipped: [
            ImportSkip(rkey: World.elsewhere, reason: .elsewhere, trackerUri: Self.running), ImportSkip(rkey: "not-a-tid", reason: .invalid),
            ImportSkip(rkey: World.rkey("fit:x", "2026-10-15"), reason: .invalid), ImportSkip(rkey: odd.rkey, reason: .invalid),
        ]))
        #expect(step.ops.isEmpty && step.said.isEmpty)
    }

    /// A column given twice is written once, its first.
    @Test func aColumnTwice() async {
        let world = await World.signedIn(), rkey = World.rkey("gpx:t", "2026-10-15")
        let (_, step) = await world.imports([World.read(rkey, "2026-10-15", [("distance", 1), ("moving", 2), ("distance", 3)])],
                                            to: Self.running, at: "2026-10-15T09:00:00Z")
        #expect(words(step.record("entry")) == ["distance 1", "moving 2"])
    }

    /// To a tracker the store doesn't hold, which can't say where its routes
    /// go: one with a route is refused before anything changes.
    @Test func toOneNotHeld() async {
        let world = await World.signedIn()
        let gone = V.row("dataset", "gone", World.workout("Gone", .run, routes: .public)), rkey = World.rkey("gpx:g", "2026-10-15")
        var got = ImportResult(ok: false)
        let step = await world.parts.step {
            got = $0.importWorkouts(gone, [World.run, World.read(rkey, "2026-10-15", [("distance", 1)])], now: World.date("2026-10-15T09:00:00Z"))
        }
        #expect(got == ImportResult(ok: true, written: [rkey], skipped: [ImportSkip(rkey: Self.r2, reason: .invalid)]))
        #expect(step.ops == ["put entry/\(rkey)"] && world.store.entries(for: gone.uri).map(\.rkey) == [rkey])
    }

    /// A whole track riding along with the line: no route is kept anywhere.
    @Test func aWholeTrack() async {
        let world = await World.signedIn()
        var track = World.Loop.c.private
        track["points"] = .array(World.Loop.c.track.map { ["lat": .double($0.lat ?? 0), "lon": .double($0.lon ?? 0)] })
        let rkey = World.rkey("fit:z", "2026-10-17")
        let (got, step) = await world.imports([World.read(rkey, "2026-10-17", World.ride(), track)], to: Self.cycling, at: "2026-10-20T09:00:00Z")
        #expect(got == ImportResult(ok: true, written: [rkey]) && step.ops == ["put entry/\(rkey)"])
        #expect(step.record("entry")?["route"] == nil && step.record("entry")?["points"] == nil)
    }

    // MARK: Read again

    @Test func again() async throws {
        let world = await World.signedIn()
        await world.importRides()
        let (got, step) = await world.imports([World.ride2], to: Self.cycling, at: "2026-10-21T09:00:00Z")
        #expect(got == ImportResult(ok: true, written: [Self.c2], routes: .kept))
        #expect(step.ops == ["put entry/\(Self.c2)", "put entryPart/\(Self.c2) personal"])
        #expect(world.store.entries(for: Self.cycling).count { $0.rkey == Self.c2 } == 1 && world.store.entryParts.count { $0.rkey == Self.c2 } == 1)
        let part = try #require(step.record("entryPart"))
        #expect(part["createdAt"] == "2026-10-12T07:00:00.000Z" && part["updatedAt"] == "2026-10-21T09:00:00.000Z" && route(part) == World.Loop.c.private)
        #expect(step.record("entry")?["backfill"] == true, "the row's own")
    }

    /// Routes turned Public and Heart rate with them, then the ride with a
    /// note read again: the note stays, and the route in its part.
    @Test func afterRoutesWentPublic() async throws {
        let world = await World.signedIn()
        world.set(Self.cycling, routes: .public)
        await world.parts.drain()
        let (got, step) = await world.imports([World.read(Self.c1, "2026-10-05", World.ride(("hr", 151)), World.Loop.c.public)],
                                              to: Self.cycling, at: "2026-10-05T08:00:00Z")
        #expect(got == ImportResult(ok: true, written: [Self.c1], routes: .kept))
        #expect(step.ops == ["put entry/\(Self.c1)", "put entryPart/\(Self.c1) personal"], "the part is never deleted")
        let entry = try #require(step.record("entry"))
        #expect(Set(entry.keys) == Self.bare.union(["backfill", "note"]) && entry["note"] == "Felt strong" && entry["backfill"] == true)
        #expect(words(entry) == ["distance 24300000", "moving 3720", "hr 151"])
        var part = world.c1Part
        part["fields"] = []
        part["updatedAt"] = "2026-10-05T08:00:00.000Z"
        #expect(step.record("entryPart") == part)
        #expect(!text(step.queued.filter { $0.space == nil }).contains(polyline(world.c1Route)))
        #expect(!text(step.queued).contains(polyline(World.Loop.c.public)), "the file's is written nowhere")
        #expect(FieldPrivacy.routeOf(world.row(Self.cycling, Self.c1))?.raw == world.c1Route)
    }

    @Test func afterRoutesWentOff() async throws {
        let world = await World.signedIn()
        await world.importRides()
        world.set(Self.cycling, routes: nil, private: ["hr"])
        await world.parts.drain()
        let (got, step) = await world.imports([World.read(Self.c2, "2026-10-12", World.ride(("hr", 139)), end: "08:10"), World.read(Self.c3, "2026-10-13", World.ride())],
                                              to: Self.cycling, at: "2026-10-22T09:00:00Z")
        #expect(got == ImportResult(ok: true, written: [Self.c2, Self.c3]) && step.queued.allSatisfy { $0.type == .put })
        for (rkey, cells, line) in [(Self.c2, ["hr 139"], World.Loop.c.private), (Self.c3, [], World.Loop.d.private)] {
            let entry = try #require(step.record("entry", rkey)), part = try #require(step.record("entryPart", rkey))
            #expect(entry["route"] == nil && words(entry) == ["distance 24300000", "moving 3720"])
            #expect(words(part) == cells && route(part) == line && part["updatedAt"] == "2026-10-22T09:00:00.000Z")
            #expect(FieldPrivacy.routeOf(world.row(Self.cycling, rkey))?.raw == line)
        }
    }

    @Test func afterRoutesWentPrivate() async {
        let world = await World.signedIn()
        await world.imports([World.run], to: Self.running, at: "2026-10-10T09:00:00Z")
        world.set(Self.running, routes: .private)
        await world.parts.drain()
        var again = World.run
        again.route = World.Loop.a.private
        let (got, step) = await world.imports([again], to: Self.running, at: "2026-10-21T09:00:00Z")
        #expect(got == ImportResult(ok: true, written: [Self.r2], routes: .kept) && step.ops == ["put entry/\(Self.r2)"] && step.said.isEmpty)
        #expect(route(step.record("entry")) == World.Loop.a.public && !text(step.queued).contains(polyline(World.Loop.a.private)))
        #expect(route(world.row(Self.running, Self.r2)?.value) == World.Loop.a.public && world.row(Self.running, Self.r2)?.part == nil)
    }

    /// A photo and a title added by hand stay, and are never the file's.
    @Test func whatWasAddedByHand() async {
        let world = ImportWorld()
        let photo: JSONValue = ["image": ["ref": "x"], "alt": "The top"]
        world.parts.put("entry", Self.c1, World.imported(Self.cycling, "2026-10-05", World.ride(), ["title": "Col", "note": "", "images": [photo], "extra": 1]))
        await world.parts.signIn()
        let (_, step) = await world.imports([World.read(Self.c1, "2026-10-05", World.ride())], to: Self.cycling, at: "2026-10-20T09:00:00Z")
        let entry = step.record("entry") ?? [:]
        #expect(entry["title"] == "Col" && entry["images"] == [photo] && entry["note"] == nil && entry["extra"] == nil)
        #expect(entry["backfill"] == nil, "a held row keeps its own flag, which is none")
    }

    // MARK: Where the part can't be written

    @Test func spacesOff() async throws {
        let world = await World.signedIn(.off)
        let (got, step) = await world.imports([World.read(World.rkey("fit:o1", "2026-10-18"), "2026-10-18", World.ride(("hr", 141)), World.Loop.c.private),
                                               World.read(World.rkey("fit:o2", "2026-10-19"), "2026-10-19", World.ride(("hr", 142)), World.Loop.d.private)],
                                              to: Self.cycling, at: "2026-10-20T09:00:00Z")
        #expect(got.ok && got.written.count == 2 && got.routes == .unavailable && step.said == [Self.unavailableWords], "said once")
        #expect(step.queued.allSatisfy { $0.collection == TrackerCollection.entry.nsid && $0.record?["route"] == nil && words($0.record)?.count == 2 })
    }

    /// Opened offline with spaces off, the copy of its part still held: a value
    /// it has isn't lost, and another is.
    @Test func spacesOffAndHeld() async {
        let world = await World.signedIn()
        await world.parts.relaunch(.off)
        for (hr, said) in [(151, []), (139, [Self.unavailableWords])] {
            let (got, step) = await world.imports([World.read(Self.c1, "2026-10-05", World.ride(("hr", hr)))], to: Self.cycling, at: "2026-10-20T09:00:00Z")
            #expect(got.ok && step.ops == ["put entry/\(Self.c1)"] && step.said == said)
            #expect(world.parts.value("hr", of: Self.c1, in: Self.cycling) == 151)
        }
        #expect(world.parts.hostPart(Self.c1) == world.c1Part)
    }

    /// The space check not settled: private routes wait, Public ones don't.
    @Test func checking() async {
        let world = await World.signedIn()
        world.parts.spaces(.checking)
        let rides = await world.imports([World.read(World.rkey("fit:k", "2026-10-18"), "2026-10-18", World.ride(), World.Loop.c.private)],
                                        to: Self.cycling, at: "2026-10-20T09:00:00Z")
        #expect(rides.got == ImportResult(ok: false, routes: .loading) && rides.step.ops.isEmpty && rides.step.said.isEmpty)
        let runs = await world.imports([World.read(World.rkey("gpx:k", "2026-10-18"), "2026-10-18", [("distance", 4_000_000)], World.Loop.b.public)],
                                       to: Self.running, at: "2026-10-20T09:00:00Z")
        #expect(runs.got.ok && runs.got.routes == .kept && runs.step.queued.count == 1)
    }

    /// The parts unread: one with nothing private deletes no part, and a row
    /// that may have one unread has its entry written and nothing else.
    @Test func partsUnread() async throws {
        let world = await World.signedIn()
        await world.importRides()
        world.parts.forgetSnapshot()
        world.parts.down.parts = [.entryPart]
        await world.parts.signIn()
        #expect(world.store.partsAt == nil && world.row(Self.cycling, Self.c2)?.part == nil)
        let plain = World.rkey("fit:u", "2026-10-19")
        let fresh = await world.imports([World.read(plain, "2026-10-19", World.ride())], to: Self.cycling, at: "2026-10-20T09:00:00Z")
        #expect(fresh.got == ImportResult(ok: true, written: [plain]) && fresh.step.ops == ["put entry/\(plain)"])

        let (got, step) = await world.imports([World.read(Self.c3, "2026-10-13", World.ride(("hr", 150)), World.Loop.d.private)], to: Self.cycling, at: "2026-10-21T09:00:00Z")
        #expect(got == ImportResult(ok: true, written: [Self.c3]) && step.ops == ["put entry/\(Self.c3)"] && step.said == [Self.loadingWords])
        #expect(step.record("entry")?["route"] == nil && words(step.record("entry")) == ["distance 24300000", "moving 3720"])
        #expect(route(world.parts.hostPart(Self.c3)) == World.Loop.d.private)
    }

    /// A part whose entry is gone, unread when its workout comes again.
    @Test func aPartNotHeld() async {
        let world = World()
        let w1 = World.rkey("fit:w1", "2026-10-12")
        world.parts.putPart(w1, [("hr", 152)], of: Self.cycling)
        world.parts.down.parts = [.entryPart]
        await world.parts.signIn()
        #expect(world.store.partsAt == nil && !world.parts.isHeld(w1) && world.row(Self.cycling, w1) == nil)
        let (_, step) = await world.imports([World.read(w1, "2026-10-12", World.ride(), end: "08:10")], to: Self.cycling, at: "2026-10-20T09:00:00Z")
        #expect(step.ops == ["put entry/\(w1)"])
        world.parts.down.parts = []
        await world.parts.reload()
        #expect(PartsWorld.words(world.parts.hostPart(w1)?["fields"]) == ["hr 152"] && world.row(Self.cycling, w1)?.part != nil)
        #expect(words(world.row(Self.cycling, w1)?.value)?.contains("hr 152") == true)
    }

    // MARK: With no spaces

    /// `vec/imp.mjs`: Running with two columns and routes off, and a plain form
    /// holding an rkey.
    private func plain() async -> ImportWorld {
        let world = World()
        var run = World.workout("Run", .run, routes: nil)
        run["fields"] = .array((run["fields"]?.arrayValue ?? []).filter { ["distance", "moving"].contains($0.objectValue?["key"]?.stringValue ?? "") })
        world.parts.put("dataset", "running", run)
        for rkey in [World.old, World.elsewhere, World.c1] { world.parts.host.remove(did: V.me, collection: TrackerCollection.entry.nsid, rkey: rkey) }
        world.parts.put("entry", "3m2abcdefghij", World.imported(Self.lift, "2026-10-01", [("reps", 3)]))
        await world.parts.signIn(.off)
        return world
    }

    @Test func thePlainOnes() async throws {
        let world = await plain(), store = world.store
        #expect(store.heldEntryRkeys == ["3m2abcdefghij": Self.lift] && store.routeWriteState(uri: Self.running) == nil)
        let cells: PartsWorld.Cells = [("distance", 5_000_000), ("moving", 1500), ("hr", 150)]
        func one(_ source: String, _ started: String, ended: String? = nil, route: JSONObject? = nil) -> ImportWorkout {
            ImportWorkout(rkey: WorkoutRoute.importRkey(source, startedAtMs: World.ms(started)), startedAt: started, endedAt: ended,
                          fields: PartsWorld.cells(cells).map { .object($0.raw) }, route: route)
        }
        let seven = "2026-10-10T07:00:00.000Z"
        let first = one("a", seven, ended: "2026-10-10T07:25:00.000Z")
        let (got, step) = await world.imports([first, first], to: Self.running, at: "2026-10-12T07:00:00.000Z")
        let entry = try #require(step.record("entry"))
        #expect(got.written == [first.rkey] && step.queued.count == 1 && Set(entry.keys) == Self.bare.union(["endedAt"]), "exactly 48 h before")
        #expect(entry["date"] == "2026-10-10" && entry["createdAt"] == .string(seven) && entry["startedAt"] == .string(seven))
        #expect(words(entry) == ["distance 5000000", "moving 1500"] && entry["visibility"] == "public")

        let later = await world.imports([one("b", seven)], to: Self.running, at: "2026-10-12T07:00:00.001Z")
        #expect(later.step.record("entry")?["backfill"] == true)
        let night = await world.imports([one("c", "2026-10-10T23:30:00.000Z", ended: "2026-10-10T23:00:00.000Z")], to: Self.running, at: "2026-10-12T07:00:00Z")
        #expect(night.step.record("entry")?["date"] == "2026-10-11" && night.step.record("entry")?["endedAt"] == nil)
        let routed = await world.imports([one("d", seven, route: World.Loop.a.public)], to: Self.running, at: "2026-10-12T07:00:00Z")
        #expect(routed.got.ok && routed.got.routes == .notKept && routed.step.record("entry")?["route"] == nil)
        #expect(store.heldEntryRkeys.count == 5)

        let tid = first.rkey
        let bad = await world.imports([
            World.read("3m2abcdefghij", "2026-10-10", cells), World.read(nil, "2026-10-10", cells),
            World.read(tid, "2026-10-10", [("reps", 3)]), ImportWorkout(rkey: tid, startedAt: seven, endedAt: nil, fields: [["key": "distance", "value": 1.5]]),
            ImportWorkout(rkey: tid, startedAt: "nope", endedAt: nil, fields: first.fields),
        ], to: Self.running, at: "2026-10-12T07:00:00Z")
        #expect(bad.got == ImportResult(ok: false, skipped: [ImportSkip(rkey: "3m2abcdefghij", reason: .elsewhere, trackerUri: Self.lift), ImportSkip(rkey: nil, reason: .invalid)]
            + Array(repeating: ImportSkip(rkey: tid, reason: .invalid), count: 3)))
        let form = await world.imports([first], to: Self.lift, at: "2026-10-12T07:00:00Z")
        #expect(bad.step.ops.isEmpty && form.got == ImportResult(ok: false) && form.step.ops.isEmpty && world.app.messages.isEmpty)
    }

    /// An archived tracker takes none, and says so.
    @Test func archived() async {
        let world = await World.signedIn()
        world.store.toggleArchive(world.tracker(Self.running))
        await world.parts.drain()
        let (got, step) = await world.imports([World.run], to: Self.running, at: "2026-10-10T09:00:00Z")
        #expect(got == ImportResult(ok: false) && step.ops.isEmpty && step.said == [StoreRefusal.archived.message])
    }

    /// Apple Health's copies (C-210, C-211): history whatever their age,
    /// visible as asked, and marked in the queue.
    @Test func fromHealth() async {
        let world = await World.signedIn()
        world.linkToHealth(Self.running)
        world.linkToHealth(Self.cycling)
        await world.parts.drain()
        var run = World.run
        run.backfill = true
        let (_, step) = await world.imports([run], to: Self.running, at: "2026-10-10T09:00:00Z", visibility: "unlisted", origin: "health")
        #expect(step.record("entry")?["backfill"] == true && step.record("entry")?["visibility"] == "unlisted" && step.queued.map(\.origin) == ["health"])
        run.backfill = nil
        let again = await world.imports([run], to: Self.running, at: "2026-10-10T09:00:00Z")
        #expect(again.step.record("entry")?["backfill"] == true && again.step.record("entry")?["visibility"] == "public"
            && again.step.queued.map(\.origin) == [nil])
        let rides = await world.imports([World.ride2], to: Self.cycling, at: "2026-10-20T09:00:00Z", origin: "health")
        #expect(rides.step.queued.map(\.origin) == ["health", "health"], "the part's too")
    }

    /// Hundreds at once are one change: one snapshot, one outbox write.
    @Test func manyAtOnce() async {
        let world = await World.signedIn()
        let days = 1 ... 400
        let runs = days.map { i in
            let started = ISOTime.string(ms: World.ms("2025-01-01T07:00:00.000Z") + Double(i) * 86_400_000) ?? ""
            return ImportWorkout(rkey: WorkoutRoute.importRkey("gpx:\(i)", startedAtMs: World.ms(started)), startedAt: started, endedAt: nil,
                                 fields: [["key": "distance", "value": .int(i * 1000)], ["key": "hr", "value": 140]])
        }
        world.parts.offline()
        let lines = world.parts.log.count, revision = world.store.entriesRevision
        let got = world.store.importWorkouts(world.tracker(Self.cycling), runs, now: World.date("2026-10-20T09:00:00Z"))
        #expect(got.written.count == 400 && world.app.queued.count == 800 && world.parts.log.count == lines + 1)
        #expect(world.store.entriesRevision == revision + 1 && world.store.entryParts.count == 401)
        let dates = world.store.entries(for: Self.cycling).compactMap { $0.value["date"]?.stringValue }
        #expect(dates == dates.sorted() && dates.last == "2026-10-05")
    }

    // MARK: A routed row afterwards

    /// A note edited, deleted, undone: the route stays in its part.
    @Test func aPrivateRouteAfterwards() async throws {
        let world = await World.signedIn(), cycling = Self.cycling
        await world.importRides()
        let edit = await world.parts.step { $0.editRow(world.tracker(cycling), entry: world.row(cycling, Self.c3) ?? V.row("entry", ""), note: "Windy") }
        #expect(edit.ops == ["put entry/\(Self.c3)"] && edit.record("entry")?["note"] == "Windy" && edit.record("entry")?["route"] == nil)
        let row = try #require(world.row(cycling, Self.c3))
        #expect(FieldPrivacy.routeOf(row)?.raw == World.Loop.d.private)
        let gone = await world.parts.step { $0.deleteRow(world.tracker(cycling), entry: row) }
        #expect(gone.ops == ["delete entry/\(Self.c3)", "delete entryPart/\(Self.c3) personal"])
        let back = await world.parts.step { $0.restoreEntry(world.tracker(cycling), entry: row) }
        #expect(back.ops == ["put entry/\(Self.c3)", "put entryPart/\(Self.c3) personal"])
        #expect(route(back.record("entryPart")) == World.Loop.d.private && back.record("entry")?["route"] == nil)
        #expect(FieldPrivacy.routeOf(world.row(cycling, Self.c3))?.raw == World.Loop.d.private)
    }

    /// Written while routes were Public, then edited, hidden, deleted and
    /// undone once they are private: the entry keeps it as stored, and a copy
    /// with a route it never had is refused.
    @Test func anOldPublicRoute() async throws {
        let world = await World.signedIn(), running = Self.running
        world.set(running, routes: .private)
        await world.parts.drain()
        func held() throws -> RepoRecord { try #require(world.row(running, Self.old)) }
        var steps: [PartsWorld.Step] = []
        let first = try held()
        steps.append(await world.parts.step { $0.editRow(world.tracker(running), entry: first, note: "Hilly") })
        let noted = try held()
        steps.append(await world.parts.step { $0.setEntryVisibility(world.tracker(running), entry: noted, visibility: .unlisted) })
        let last = try held()
        let gone = await world.parts.step { $0.deleteRow(world.tracker(running), entry: last) }
        #expect(gone.ops == ["delete entry/\(Self.old)"], "never blind")
        steps.append(await world.parts.step { $0.restoreEntry(world.tracker(running), entry: last) })
        #expect(steps.allSatisfy { route($0.record("entry")) == world.oldRoute && $0.said.isEmpty })
        #expect(steps[0].record("entry")?["note"] == "Hilly" && steps[1].record("entry")?["visibility"] == "unlisted")

        let before = try held()
        var forged = before, got = OkResult(ok: true)
        forged.value["route"] = .object(World.Loop.b.public)
        let step = await world.parts.step { got = $0.editRow(world.tracker(running), entry: forged, note: "Forged") }
        #expect(!got.ok && step.ops.isEmpty && step.said == [StoreRefusal.privateLeak.message])
        #expect(try held() == before)
    }

    /// The backstop at enqueue, whoever asks.
    @Test func whatMayBeQueued() async {
        let world = await World.signedIn()
        let line = World.Loop.a.public, whole: JSONObject = ["polyline": line["polyline"] ?? ""]
        func put(_ tracker: String, _ route: JSONObject?, prior: JSONObject? = nil) async -> PartsWorld.Step {
            var record = World.imported(tracker, "2026-10-18", [("distance", 1_000_000)])
            record["auto"] = nil
            record["route"] = route.map(JSONValue.object)
            return await world.parts.step { $0.enqueuePut(.entry, World.rkey("bs", "2026-11-01"), record, priorRoute: prior.map(JSONValue.object)) }
        }
        for step in [await put(Self.cycling, line), await put(Self.lift, line), await put(V.uri("dataset", "nope"), line), await put(Self.running, whole),
                     await put(Self.running, whole.merging(["trimmed": 400]) { $1 }), await put(Self.running, World.Loop.a.private),
                     await put(Self.cycling, line, prior: world.oldRoute)] {
            #expect(step.ops.isEmpty && step.said == [StoreRefusal.privateLeak.message])
        }
        for step in [await put(Self.running, line), await put(Self.cycling, world.oldRoute, prior: world.oldRoute), await put(Self.cycling, nil),
                     await put(Self.lift, nil)] {
            #expect(step.queued.count == 1 && step.said.isEmpty)
        }
    }
}
