// A form's rows kept as two records, end to end (docs/ios/port/02-store.md
// §2.26, §3.4, vectors §5.31; `check-spaces.mjs` "the store: …"): the load
// joins each part to its entry, every write splits them again, the pass sends
// a part after the write it follows. What a refusal does with one is
// `PartsDrainTests`, and the probes that once lost a value `PartsRefusalTests`;
// the areas' and the imports' rows go with their writers.

import Foundation
import Testing
@testable import TrackerKit

@MainActor @Suite struct PartsStoreTests {
    typealias V = StoreVectors
    typealias World = PartsWorld
    typealias Outcome = PartsWorld.Outcome

    static let ride = PartsWorld.ride, lift = V.uri("dataset", "lift"), cycling = V.uri("dataset", "cyc")
    static let leak = "A change that would have made private space data public wasn’t saved."
    static let loading = "Heart rate wasn’t saved: it’s kept in your private space, which hasn’t loaded yet."
    static let unavailable = "Heart rate wasn’t saved: it’s kept in your private space, which isn’t available here."

    /// One call made offline, then sent: what it queued, what the host took, what it said.
    struct Run {
        var got = OkResult(ok: true)
        var queued: [OutboxOp] = []
        var sent: [FakeStoreServices.Call] = []
        var said: [String] = []

        /// "put entry", "delete entryPart in self".
        var ops: [String] {
            queued.map { "\($0.type.rawValue) \(World.short($0.collection))\($0.space == nil ? "" : $0.space == V.personal ? " in self" : " elsewhere")" }
        }
        var entry: JSONObject? { queued.first { $0.collection.hasSuffix(".entry") }?.record }
        var part: JSONObject? { queued.first { $0.collection.hasSuffix(".entryPart") }?.record }
        var entryCells: [String]? { World.words(entry?["fields"]) }
        var partCells: [String]? { World.words(part?["fields"]) }
        /// Heart rate in a record anyone can read, or one that names a space.
        var leaks: Bool {
            queued.contains { $0.space == nil && Self.isTelling($0.record) } || sent.contains { $0.space == nil && Self.isTelling($0.record) }
        }

        private static func isTelling(_ record: JSONObject?) -> Bool {
            guard let record, let data = try? TrackerJSON.encoder.encode(record) else { return false }
            let text = String(decoding: data, as: UTF8.self)
            return text.contains(#""hr""#) || namesASpace(text)
        }
    }

    private func run(_ world: World, _ call: () -> OkResult) async -> Run {
        world.offline()
        for toast in world.app.toasts.toasts { world.app.toasts.dismiss(toast.id) }
        world.app.timers.advance(ms: 10_000)
        world.queueNothing()
        world.app.clock.advance(ms: 5)
        var run = Run()
        run.got = call()
        run.queued = world.app.queued
        run.said = world.app.messages
        world.services.forgetCalls()
        world.online()
        await world.store.flush()
        run.sent = world.services.landed
        world.offline()
        return run
    }

    // MARK: World P

    /// Ride with Calories off your profile, Lift with nothing private, and a tracker in the space.
    private func worldP(_ known: World.Spaces = .ready, unread: Bool = false) async -> World {
        let world = World()
        world.put("dataset", "ride", World.form("Ride", [("km", "Distance", nil), ("hr", "Heart rate", "private"), ("kcal", "Calories", "unlisted")]))
        world.put("dataset", "lift", World.form("Lift", [("reps", "Reps", nil)]))
        world.put("dataset", "secret", World.form("Resting", [("hr", "Heart rate", "private")], ["visibility": "unlisted"]), space: V.personal)
        world.putEntry("r1", [("km", 100), ("kcal", 300)], on: "2026-10-01")
        world.putEntry("r2", [("km", 50)], on: "2026-10-02")
        world.putEntry("r3", [("km", 70), ("hr", 120)], on: "2026-10-02")
        world.putEntry("l1", [("reps", 5)], on: "2026-10-02", of: Self.lift)
        world.host.remove(did: V.me, collection: TrackerCollection.entryPart.nsid, rkey: "r2", space: V.personal)
        world.putPart("r9", [("hr", 99)])
        if unread { world.down.parts = [.entryPart] }
        await world.signIn(known)
        return world
    }

    @Test func aLoad() async throws {
        #expect(World().store.privatePartSpace == nil)
        let world = await worldP(), store = world.store
        #expect(store.privatePartSpace == V.personal)
        let r1 = try #require(world.row("r1"))
        #expect(World.words(r1.value["fields"]) == ["km 100", "hr 150", "kcal 300"])
        #expect(World.words(r1.part?.entryFields.map(JSONValue.array)) == ["km 100", "kcal 300"])
        #expect(r1.part?.space == V.personal && r1.part?.rkey == "r1")
        #expect(world.row("r2")?.part == nil && world.row("l1", of: Self.lift)?.part == nil)
        // One whose entry is gone joins nothing, and stays.
        #expect(world.row("r9") == nil && Set(store.entryParts.map(\.rkey)) == ["r1", "r9"])
        #expect(!world.services.writes.contains { $0.collection.hasSuffix("Part") } && world.app.queued.isEmpty)
        #expect(store.partsAt != nil)

        world.app.snapshots.persistNow()
        let kept = try #require(world.app.snapshots.snapshot(did: V.me))
        #expect(Set(kept.slices.entryParts.map(\.rkey)) == ["r1", "r9"])
        #expect(World.words(kept.slices.entriesByTracker[Self.ride]?.first { $0.rkey == "r1" }?.value["fields"]) == ["km 100", "hr 150", "kcal 300"])
    }

    /// The parts' read fails: those held stand, and the rest of the load lands.
    @Test func aLoadWhosePartsFailed() async {
        let world = await worldP(), store = world.store
        let (loaded, read) = (store.loadedAt, store.partsAt)
        world.app.clock.advance(ms: 5)
        world.down.parts = [.entryPart]
        await store.refresh()
        #expect(Set(store.entryParts.map(\.rkey)) == ["r1", "r9"] && world.row("r1")?.part != nil)
        #expect(store.partsAt == read && store.loadedAt ?? .distantPast > loaded ?? .distantPast)

        // A cold start paints the rows joined; the parts wait for this session's read.
        await world.relaunch()
        #expect(World.words(world.row("r1")?.value["fields"]) == ["km 100", "hr 150", "kcal 300"])
        #expect(world.store.entryParts.count == 2 && world.store.partsAt == nil)
    }

    @Test func logging() async throws {
        let world = await worldP(), store = world.store
        let add = await run(world) { store.addRow(world.tracker, fields: World.cells([("km", 120), ("hr", 160), ("kcal", 410)]), date: "2026-10-03") }
        let rkey = try #require(add.got.rkey)
        #expect(add.got == OkResult(ok: true, rkey: rkey))
        #expect(add.ops == ["put entry", "put entryPart in self"] && add.queued.allSatisfy { $0.rkey == rkey })
        #expect(add.entryCells == ["km 120", "kcal 410"])
        #expect(add.part == ["$type": "app.ethogram.entryPart", "entry": .string(V.uri("entry", rkey)), "tracker": .string(Self.ride),
                             "fields": World.json([("hr", 160)]), "createdAt": try #require(add.entry?["createdAt"])])
        #expect(add.sent.map { "\(World.short($0.collection)) \($0.space ?? "public")" } == ["entry public", "entryPart \(V.personal)"] && !add.leaks)
        #expect(add.queued[1].ts > add.queued[0].ts)
        #expect(World.words(world.row(rkey)?.value["fields"]) == ["km 120", "hr 160", "kcal 410"] && world.isHeld(rkey))

        // Nothing private: one op, as it always was.
        let lift = try #require(store.currentTracker(Self.lift))
        let plain = await run(world) { store.addRow(lift, fields: World.cells([("reps", 8)]), date: "2026-10-03") }
        #expect(plain.ops == ["put entry"] && plain.entryCells == ["reps 8"])
        #expect(try Set(#require(plain.entry).keys) == ["$type", "tracker", "trackerKind", "date", "fields", "visibility", "createdAt"])
        #expect(world.row(plain.got.rkey ?? "", of: Self.lift)?.part == nil)

        // A tracker in the space holds it all, in one record there.
        let secret = try #require(store.trackers.first { $0.rkey == "secret" })
        let inside = await run(world) { store.addRow(secret, fields: World.cells([("hr", 61)]), date: "2026-10-03") }
        #expect(inside.ops == ["put entry in self"] && inside.entryCells == ["hr 61"])
    }

    @Test func editing() async throws {
        let world = await worldP(), store = world.store
        func edit(_ rkey: String, _ cells: World.Cells? = nil, note: String?? = .none) async -> Run {
            let row = world.row(rkey)
            return await run(world) { row.map { store.editRow(world.tracker, entry: $0, fields: cells.map(World.cells), note: note) } ?? OkResult(ok: false) }
        }
        func whole(_ rkey: String) -> [String]? { World.words(world.row(rkey)?.value["fields"]) }

        let note = await edit("r1", note: "Windy")
        #expect(note.ops == ["put entry"] && note.entryCells == ["km 100", "kcal 300"] && note.entry?["note"] == "Windy")
        #expect(whole("r1") == ["km 100", "hr 150", "kcal 300"])

        let change = await edit("r1", [("km", 100), ("hr", 155), ("kcal", 300)])
        #expect(change.ops == ["put entry", "put entryPart in self"])
        #expect(change.entryCells == ["km 100", "kcal 300"] && change.partCells == ["hr 155"])
        #expect(change.part?["createdAt"] == .string(World.t0) && change.part?["updatedAt"]?.stringValue != nil)

        let same = await edit("r1", [("km", 101), ("hr", 155), ("kcal", 300)])
        #expect(same.ops == ["put entry"] && same.entryCells == ["km 101", "kcal 300"])

        // A copy of the row that lost its part: the store's own row decides.
        var bare = try #require(world.row("r1"))
        bare.part = nil
        let copy = await run(world) { store.editRow(world.tracker, entry: bare, note: "Still windy") }
        #expect(copy.ops == ["put entry"] && copy.entryCells == ["km 101", "kcal 300"])

        let none = await edit("r1", [("km", 100), ("kcal", 300)])
        #expect(none.ops == ["put entry", "delete entryPart in self"] && world.row("r1")?.part == nil && !world.isHeld("r1"))

        let first = await edit("r2", [("km", 50), ("hr", 140)])
        #expect(first.entryCells == ["km 50"] && first.partCells == ["hr 140"] && first.part?["updatedAt"] == nil)
        #expect(whole("r2") == ["km 50", "hr 140"])

        // Written before Heart rate was private: the edit moves it.
        let moved = await edit("r3", [("km", 71), ("hr", 121)])
        #expect(moved.entryCells == ["km 71"] && moved.partCells == ["hr 121"])
        #expect([note, change, same, copy, none, first, moved].filter(\.leaks).isEmpty)
    }

    @Test func whoSeesARowAndItsUndo() async throws {
        let world = await worldP(), store = world.store
        world.edit("r1", [("km", 100), ("hr", 160), ("kcal", 300)])
        let row = try #require(world.row("r1"))
        let flip = await run(world) { store.setEntryVisibility(world.tracker, entry: row, visibility: .unlisted) }
        #expect(flip.ops == ["put entry"] && flip.entryCells == ["km 100", "kcal 300"] && flip.entry?["visibility"] == "unlisted")
        let shown = try #require(world.row("r1"))
        #expect(World.words(shown.value["fields"]) == ["km 100", "hr 160", "kcal 300"] && shown.value["visibility"] == "unlisted")

        let gone = await run(world) { store.deleteRow(world.tracker, entry: shown); return OkResult(ok: true) }
        #expect(gone.ops == ["delete entry", "delete entryPart in self"])
        let back = await run(world) { store.restoreEntry(world.tracker, entry: shown); return OkResult(ok: true) }
        #expect(back.ops == ["put entry", "put entryPart in self"])
        #expect(back.entryCells == ["km 100", "kcal 300"] && back.entry?["visibility"] == "unlisted" && back.partCells == ["hr 160"])
        #expect(World.words(world.row("r1")?.value["fields"]) == ["km 100", "hr 160", "kcal 300"] && world.isHeld("r1"))

        // A part bound anywhere else is never queued.
        _ = await run(world) { store.deleteRow(world.tracker, entry: shown); return OkResult(ok: true) }
        var stray = shown
        stray.part?.space = nil
        stray.part?.uri = ""
        let refused = await run(world) { store.restoreEntry(world.tracker, entry: stray); return OkResult(ok: true) }
        #expect(refused.ops == ["put entry"] && refused.said == [Self.leak])
    }

    /// A part op an older writer queued with nowhere to go.
    @Test func aStrayPart() async {
        let world = await worldP()
        world.queue(V.op("stray", "entryPart", "zz", World.part("zz", [("hr", 1)]), ts: 1))
        world.services.forgetCalls()
        await world.drain()
        #expect(world.sent().isEmpty && world.app.queued.isEmpty && world.app.messages.contains(Self.leak))
    }

    /// The one whose entry is gone goes with its tracker.
    @Test func aTrackerGone() async {
        let world = await worldP()
        world.offline()
        await world.store.deleteTracker(world.tracker)
        let deletes = world.queued().filter { $0.hasPrefix("delete entry") }
        #expect(Set(deletes) == ["delete entryPart/r1", "delete entryPart/r9", "delete entry/r1", "delete entry/r2", "delete entry/r3"])
        #expect(!world.store.entryParts.contains { $0.value["tracker"] == .string(Self.ride) })
        await world.drain()
        #expect(world.hostPart("r1") == nil && world.hostPart("r9") == nil && world.hostEntry("r1") == nil)
    }

    /// The parts not read this session: nothing private moves.
    @Test func theirsUnread() async throws {
        let world = await worldP(unread: true), store = world.store
        world.putPart("r2", [("hr", 140)])
        #expect(store.partsAt == nil && world.row("r1")?.part == nil)
        let edit = await run(world) { world.edit("r2", [("km", 51), ("hr", 170)]) }
        #expect(edit.ops == ["put entry"] && edit.entryCells == ["km 51"])
        let r2 = try #require(world.row("r2"))
        let gone = await run(world) { store.deleteRow(world.tracker, entry: r2); return OkResult(ok: true) }
        #expect(gone.ops == ["delete entry"] && gone.sent.count == 1)
        // Already public: as it was, and the typed one is said not to have been kept.
        let typed = await run(world) { world.edit("r3", [("km", 72), ("hr", 999)]) }
        #expect(typed.ops == ["put entry"] && typed.entryCells == ["km 72", "hr 120"] && typed.said == [Self.loading])
        world.down.parts = []
        let back = await run(world) { store.restoreEntry(world.tracker, entry: r2); return OkResult(ok: true) }
        #expect(back.ops == ["put entry"])
        await world.reload()
        #expect(store.partsAt != nil && world.row("r2")?.part != nil && world.value("hr", of: "r2") == 140)
    }

    @Test func spacesOff() async {
        let world = await worldP(.off), store = world.store
        #expect(store.privatePartSpace == nil)
        let add = await run(world) { store.addRow(world.tracker, fields: World.cells([("km", 30), ("hr", 165), ("kcal", 200)])) }
        #expect(add.ops == ["put entry"] && add.entryCells == ["km 30", "kcal 200"] && add.said == [Self.unavailable] && !add.leaks)
        let only = await run(world) { store.addRow(world.tracker, fields: World.cells([("hr", 166)])) }
        #expect(!only.got.ok && only.queued.isEmpty)
        // Someone else's is never where yours go.
        world.app.spaces.update { $0.status = .ready; $0.supported = true; $0.reason = nil; $0.personal = "at:space/did:plc:other/\(V.ns).personal/self" }
        #expect(store.privatePartSpace == nil)
    }

    // MARK: World Q

    /// Ride with a goal on Heart rate and a step linked to it; a tracker in
    /// the space; r9's entry and g1's tracker are gone; r3 was logged while
    /// Heart rate was public; r4 and r5 have none.
    private func worldQ(_ known: World.Spaces = .ready, unread: Bool = false, trackersFail: Bool = false) async -> World {
        let world = World()
        world.put("dataset", "ride", World.form("Ride", [("km", "Distance", nil), ("hr", "Heart rate", "private")],
                                                ["goal": ["type": "reach", "basis": "field", "key": "hr", "aggregation": "mean", "direction": "decrease", "targetValue": 140]]))
        world.put("project", "p1", ["$type": "app.ethogram.project", "name": "Base", "createdAt": .string(World.t0),
                                    "milestones": [["id": "m1", "title": "Easy", "trackerUri": .string(Self.ride)]]])
        world.put("dataset", "secret", World.form("Resting", [("bpm", "Resting", nil)], ["visibility": "unlisted"]), space: V.personal)
        world.putEntry("r3", [("km", 8), ("hr", 120)], on: "2026-10-03")
        world.putEntry("r4", [("km", 70)], on: "2026-10-04")
        world.putEntry("r5", [("km", 50)], on: "2026-10-05")
        world.putPart("r9", [("hr", 98)])
        world.putPart("g1", [("hr", 99)], of: V.uri("dataset", "gone"))
        if unread { world.down.parts = [.entryPart] }
        if trackersFail { world.down.reads = [.dataset] }
        await world.signIn(known)
        return world
    }

    /// A tracker that is gone takes its parts, once a load that read all of
    /// it found them so and the next one did too (web-faults AY).
    @Test func partsOfATrackerThatIsGone() async {
        // A load that couldn't read the trackers, or the parts, finds nothing
        // so, however many there are.
        let unsure = [await worldQ(trackersFail: true), await worldQ(unread: true)]
        for world in unsure {
            await world.reload()
            await world.reload()
            #expect(world.queued().isEmpty && world.hostPart("g1") != nil)
        }
        let world = await worldQ()
        // Found so once: left out, and left alone.
        #expect(world.queued().isEmpty && world.hostPart("g1") != nil)
        #expect(Set(world.store.entryParts.map(\.rkey)) == ["r1", "r2", "r9"])
        await world.read()
        #expect(world.queued() == ["delete entryPart/g1"] && world.app.queued[0].space == V.personal)
        #expect(Set(world.store.entryParts.map(\.rkey)) == ["r1", "r2", "r9"])
        await world.drain()
        #expect(world.hostPart("g1") == nil && world.hostPart("r9") != nil)
        // Asked for once.
        await world.reload()
        #expect(world.app.queued.isEmpty)
    }

    /// The parts held through a read that failed are never swept, whatever
    /// became of their tracker: that load didn't see them. The next one does
    /// and leaves them out, and the one after it deletes them.
    @Test func partsNobodyCouldRead() async {
        let world = await World.signedIn()
        world.host.remove(did: V.me, collection: TrackerCollection.dataset.nsid, rkey: "ride")
        world.down.parts = [.entryPart]
        await world.reload()
        #expect(world.store.trackers.isEmpty && world.app.queued.isEmpty)
        #expect(Set(world.store.entryParts.map(\.rkey)) == ["r1", "r2"] && world.hostPart("r1") != nil)
        world.down.parts = []
        await world.reload()
        #expect(world.store.entryParts.isEmpty && world.hostPart("r1") != nil && world.hostPart("r2") != nil)
        await world.reload()
        #expect(world.store.entryParts.isEmpty && world.hostPart("r1") == nil && world.hostPart("r2") == nil)
    }

    /// An edit or a flip that leaves the private values alone leaves the
    /// part's op alone, and it still goes after the entry.
    @Test func aPartWaitsForItsEntry() async throws {
        let world = await worldQ(), store = world.store
        world.offline()
        let rkey = world.add([("km", 2), ("hr", 142)], on: "2026-10-07")
        let part = try #require(world.op("entryPart", rkey))
        func isLeft() -> Bool { world.op("entryPart", rkey) == part && part.ts < world.op("entry", rkey)?.ts ?? 0 }
        world.edit(rkey, [("km", 3), ("hr", 142)], note: "windy")
        #expect(isLeft())
        world.app.clock.advance(ms: 5)
        store.setEntryVisibility(world.tracker, entry: try #require(world.row(rkey)), visibility: .public)
        #expect(isLeft())
        await world.drain()
        #expect(world.sent(rkey) == ["put entry", "put entryPart"] && World.words(world.hostPart(rkey)?["fields"]) == ["hr 142"])
    }

    /// A private value typed where it can't be kept is said, and only that.
    @Test func aValueThatCantBeKept() async {
        let unread = await worldQ(unread: true)
        let typed = await run(unread) { unread.edit("r3", [("km", 9), ("hr", 999)]) }
        #expect(typed.said == [Self.loading] && typed.entryCells == ["km 9", "hr 120"])
        let heldBack = await run(unread) { unread.edit("r3", [("km", 10), ("hr", 120)]) }
        let leftOut = await run(unread) { unread.edit("r3", [("km", 11)]) }
        #expect(heldBack.said.isEmpty && leftOut.said.isEmpty && leftOut.entryCells == ["km 11", "hr 120"])

        let off = await worldQ(.off)
        let gone = await run(off) { off.edit("r2", [("km", 13), ("hr", 170)]) }
        #expect(gone.said == [Self.unavailable] && gone.ops == ["put entry"] && gone.entryCells == ["km 13"])

        let read = await worldQ()
        let kept = await run(read) { read.edit("r2", [("km", 13), ("hr", 171)]) }
        #expect(kept.said.isEmpty && kept.partCells == ["hr 171"])
    }

    /// A step linked to a goal on a private column waits for the parts.
    @Test func aGoalOverPrivateValues() async throws {
        func step(_ world: World) throws -> MilestoneStatus {
            let base = try #require(world.store.trackers.first { $0.rkey == "p1" })
            return try #require(world.store.projectMilestoneStatus(base).first)
        }
        let unread = await worldQ(unread: true), waiting = try step(unread)
        #expect(!waiting.done && waiting.indeterminate && waiting.held == .loading)
        #expect(unread.store.partsState == PartsState(read: false, reachable: true))
        let off = await worldQ(.off), closed = try step(off)
        #expect(!closed.done && closed.indeterminate && closed.held == .unavailable)
        #expect(off.store.partsState == PartsState(read: false, reachable: false))
        // The rows whole, the one whose Heart rate is still public too: 150, 171, 120 and 141.
        let read = await worldQ()
        read.edit("r2", [("km", 13), ("hr", 171)])
        read.add([("km", 1), ("hr", 141)], on: "2026-10-06")
        let known = try step(read)
        #expect(!known.indeterminate && known.held == nil && known.goalStatus?.current == 145.5)
        #expect(read.store.partsState == PartsState(read: true, reachable: true))
    }

    /// However often the parts' read fails, one failed read of the space's
    /// trackers is still not a tracker gone.
    @Test func partsThatKeepFailing() async {
        let world = await worldQ(unread: true), store = world.store
        for _ in 0 ..< 4 { await store.refresh() }
        let loaded = store.loadedAt
        func holdsSecret() -> Bool { store.trackers.contains { $0.rkey == "secret" } }
        #expect(holdsSecret())
        world.app.clock.advance(ms: 5)
        world.down.parts = [.entryPart, .dataset]
        await store.refresh()
        #expect(holdsSecret() && store.loadedAt == loaded)
    }

    /// A write that would tell changes nothing here either.
    @Test func aRefusedWriteChangesNothing() async throws {
        let world = await worldQ(.off), store = world.store
        let held = try #require(world.row("r4"))
        let withHr = World.json([("km", 70), ("hr", 120)])
        var bare = held
        bare.value["fields"] = withHr
        var stale = bare
        stale.part = JoinedPart(uri: "", rkey: "r4", space: nil, value: ["fields": []], entryFields: withHr.arrayValue)
        world.app.snapshots.persistNow()
        let edit = await run(world) { store.editRow(world.tracker, entry: stale, fields: World.cells([("km", 71), ("hr", 120)])) }
        #expect(!edit.got.ok && edit.queued.isEmpty && edit.said == [Self.leak])
        let flip = await run(world) { store.setEntryVisibility(world.tracker, entry: stale, visibility: .unlisted) }
        #expect(!flip.got.ok && flip.queued.isEmpty && world.row("r4") == held)
        world.app.snapshots.persistNow()
        #expect(world.app.snapshots.snapshot(did: V.me)?.slices.entriesByTracker[Self.ride]?.first { $0.rkey == "r4" } == held)
        // One that only carries it more than the store's row does: saved without it.
        let loose = await run(world) { store.editRow(world.tracker, entry: bare, fields: World.cells([("km", 72), ("hr", 120)])) }
        #expect(loose.got.ok && loose.entryCells == ["km 72"] && !loose.said.contains(Self.leak))
    }

    /// A check-in edited again: its row deleted, and the one before put back.
    @Test func aRevert() async throws {
        let world = await worldQ(), store = world.store
        func revert(_ rkey: String, to before: RepoRecord) async -> Run {
            await run(world) {
                if let row = world.row(rkey) { store.deleteRow(world.tracker, entry: row) }
                store.restoreEntry(world.tracker, entry: before)
                return OkResult(ok: true)
            }
        }
        let r5 = try #require(world.row("r5"))
        _ = await run(world) { world.edit("r5", [("km", 55), ("hr", 160)]) }
        #expect(world.row("r5")?.part != nil)
        let first = await revert("r5", to: r5)
        #expect(first.ops == ["put entry", "delete entryPart in self"])
        #expect(world.row("r5")?.value["fields"] == r5.value["fields"] && world.row("r5")?.part == nil)

        // To one whose Heart rate was public, after an edit moved it: the edited row comes back.
        let r3 = try #require(world.row("r3"))
        #expect(r3.part == nil && World.words(r3.value["fields"]) == ["km 8", "hr 120"])
        _ = await run(world) { world.edit("r3", [("km", 75), ("hr", 120)]) }
        let moved = await revert("r3", to: r3)
        #expect(moved.said == [Self.leak] && moved.entryCells == ["km 75"] && moved.partCells == ["hr 120"] && !moved.leaks)
        #expect(World.words(world.row("r3")?.part?.value["fields"]) == ["hr 120"])
        #expect(World.words(world.row("r3")?.part?.entryFields.map(JSONValue.array)) == ["km 75"])
    }

    // MARK: A part whose entry is gone

    /// Cycling too, a workout whose routes are private: c1 and a part with only its route.
    private func worldSW(entries: Set<String> = ["r1", "r2", "c1"]) -> World {
        let world = World()
        world.put("dataset", "cyc", ["$type": "app.ethogram.dataset", "name": "Cycling", "inputMethod": "form", "entryMode": "workout",
                                     "sport": "ride", "visibility": "public", "routes": ["visibility": "private"], "createdAt": .string(World.t0),
                                     "updatedAt": .string(World.t0), "fields": .array(Workout.workoutColumns(Workout.sportEntry("ride")).map(JSONValue.object))])
        world.putEntry("c1", [("distance", 10_000_000)], on: "2026-10-05", of: Self.cycling)
        world.putPart("c1", [], of: Self.cycling, ["route": ["polyline": "_p~iF~ps|U_ulLnnqC"]])
        for rkey in ["r1", "r2", "c1"] where !entries.contains(rkey) {
            world.host.remove(did: V.me, collection: TrackerCollection.entry.nsid, rkey: rkey)
        }
        return world
    }

    /// Another device's put may not be listed yet: nothing is asked, and no
    /// part goes, in this session, the next or a cold one.
    @Test func partsWhoseEntriesAreGone() async {
        let world = worldSW(entries: ["r1"])
        func expectKept(_ world: World) {
            #expect(world.sent().isEmpty && world.app.queued.isEmpty)
            #expect(world.hostPart("r2") != nil && world.hostPart("c1") != nil && world.isHeld("r2") && world.isHeld("c1"))
            #expect(world.row("r2") == nil && world.row("c1", of: Self.cycling) == nil && world.row("r1")?.part != nil)
            #expect(!world.services.calls.contains { $0.kind == .read && $0.collection == TrackerCollection.entry.nsid && $0.rkey != nil })
        }
        await world.signIn()
        await world.drain()
        #expect(world.store.partsAt != nil)
        expectKept(world)
        await world.reload()
        await world.reload()
        expectKept(world)
        await world.signIn()
        await world.drain()
        world.store.reset()
        world.forgetSnapshot()
        await world.signIn()
        await world.drain()
        expectKept(world)
        // The entry back, an Undo elsewhere landing late.
        world.putEntry("r2", [("km", 12)], on: "2026-10-02")
        await world.reload()
        #expect(world.row("r2")?.part != nil && world.value("hr", of: "r2") == 160)
    }

    /// Deleted before the parts were read: the part stays, for an Undo.
    @Test func aRowDeletedWithItsPartUnread() async throws {
        let world = World()
        world.down.parts = [.entryPart]
        await world.signIn()
        let r1 = try #require(world.row("r1"))
        #expect(world.store.partsAt == nil && r1.part == nil)
        world.delete("r1")
        await world.drain()
        world.down.parts = []
        world.services.forgetCalls()
        await world.reload()
        #expect(world.store.partsAt != nil && world.sent().isEmpty && world.hostEntry("r1") == nil && world.hostPart("r1") != nil)
        world.store.restoreEntry(world.tracker, entry: r1)
        await world.drain()
        await world.reload()
        #expect(world.outcome("r1") == Outcome(sent: ["put entry"], host: ["hr 150"], hr: 150))

        // With no Undo, on a phone that never saw the part, in this session and the next.
        world.down.parts = [.entryPart]
        world.store.reset()
        world.forgetSnapshot()
        await world.signIn()
        world.delete("r1")
        await world.drain()
        world.down.parts = []
        world.services.forgetCalls()
        await world.reload()
        await world.signIn()
        await world.drain()
        #expect(world.sent().isEmpty && world.hostPart("r1") != nil && world.isHeld("r1"))
    }

    /// Another device's row, whose part this one hasn't read.
    @Test func aRowWhosePartIsntHeld() async throws {
        let world = await World.signedIn()
        world.putEntry("r7", [("km", 30)], on: "2026-10-07")
        world.putPart("r7", [("hr", 171)])
        world.down.parts = [.entryPart]
        await world.reload()
        let r7 = try #require(world.row("r7"))
        #expect(world.store.partsAt != nil && r7.part == nil && !world.isHeld("r7"))
        world.offline()
        world.delete("r7")
        #expect(world.queued() == ["delete entry/r7"])
        await world.drain()
        #expect(world.hostEntry("r7") == nil && World.words(world.hostPart("r7")?["fields"]) == ["hr 171"])
        world.offline()
        world.store.restoreEntry(world.tracker, entry: r7)
        #expect(world.queued() == ["put entry/r7"])
        world.down.parts = []
        await world.drain()
        await world.reload()
        #expect(world.row("r7")?.part != nil && world.value("hr", of: "r7") == 171)
    }

    /// A part in the list and not in its row goes and comes back with it all the same.
    @Test func aPartOnlyInTheList() async throws {
        let world = await World.signedIn(), store = world.store
        var bare = try #require(world.row("r2"))
        bare.value = try #require(FieldPrivacy.publicValue(of: bare))
        bare.part = nil
        store.entriesByTracker[Self.ride] = store.entries(for: Self.ride).map { $0.rkey == "r2" ? bare : $0 }
        #expect(world.isHeld("r2") && World.words(world.row("r2")?.value["fields"]) == ["km 12"])
        world.offline()
        store.deleteRow(world.tracker, entry: bare)
        #expect(world.queued() == ["delete entry/r2", "delete entryPart/r2"])
        store.restoreEntry(world.tracker, entry: bare)
        #expect(Set(world.queued()) == ["put entry/r2", "put entryPart/r2"])
        await world.drain()
        await world.reload()
        #expect(world.kept("r2") == World.Kept(host: 160, row: 160))
    }

    /// What a row's menu calls by 05's names.
    @Test func anEntrysDeletes() async throws {
        let world = await World.signedIn()
        let actions: any EntryDeleteActions = world.store
        world.offline()
        let r1 = try #require(world.row("r1"))
        await actions.deleteRow(world.tracker, r1)
        #expect(world.row("r1") == nil && world.queued() == ["delete entry/r1", "delete entryPart/r1"])
        await actions.restoreEntry(world.tracker, r1)
        #expect(world.row("r1")?.part?.value == r1.part?.value)
    }
}
