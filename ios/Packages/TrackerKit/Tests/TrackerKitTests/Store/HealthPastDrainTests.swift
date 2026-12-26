// Past copies of Apple Health's in the queue (docs/ios/port/26-health-history.md
// §5.4): between everything else, one entry at a time, and never somebody's
// change that waits.

import Foundation
import Testing
@testable import TrackerKit

@MainActor @Suite struct HealthPastDrainTests {
    typealias V = StoreVectors
    let w = HealthWorld()
    var store: TrackerStore { w.store }
    var world: StoreWorld { w.world }

    /// Steps, copied from today with all of October before it.
    private func steps(_ rkey: String = "steps") -> RepoRecord {
        w.link(rkey, "steps", copiesFrom: "2026-10-18", pastFrom: "2026-10-01")
    }

    /// Queues past copies of those days, as a lot does, of what Apple Health has.
    private func queue(_ tracker: RepoRecord, _ days: ClosedRange<Int>) {
        store.enqueueBatch(days.map { day in
            let date = "2026-10-\(day < 10 ? "0" : "")\(day)"
            w.health.set("steps", date, Double(day))
            let rkey = deterministicEntryRkey(trackerUri: tracker.uri, date: date)
            return BatchItem(type: .put, collection: "\(V.ns).entry", rkey: rkey, record: HealthDerivation.record(
                .init(rkey: rkey, date: date, fields: ["value": .int(day)]), of: tracker, backfill: true), origin: TrackerStore.healthOrigin)
        })
    }

    private func goOnline() {
        world.network.isOnline = true
        world.sync.set(online: true)
    }

    /// The entries the host took: "17 past", "18", "- 16".
    private func landed() -> [String] {
        world.services.landed.filter { $0.collection == "\(V.ns).entry" }.map { call in
            guard let record = call.record else { return "-" }
            return "\(record["date"]?.stringValue?.suffix(2) ?? "?")\(record["backfill"] == true ? " past" : "")"
        }
    }

    // MARK: Between everything else

    @Test func aFlushSendsNone() async {
        await world.signInThenOffline()
        let tracker = steps()
        queue(tracker, 11 ... 17)
        world.log(tracker, 5)
        #expect(world.queued.count == 8 && world.sync.pending == 1)
        goOnline()
        w.isInFront = false
        await world.flush()
        #expect(landed() == ["18"] && world.queued.count == 7 && world.sync.pending == 0 && !world.sync.syncing)
        let left = await store.changesLeft()
        #expect(left.pending == 0 && left.unkept == 0)
        store.continueHealthPast()
        await world.settle()
        #expect(world.queued.count == 7, "none goes in the background")
    }

    /// Newest first, so what a stop takes out is always the oldest.
    @Test func theJobSendsThem() async {
        await world.signInThenOffline()
        let tracker = steps(), other = steps("walks")
        queue(tracker, 15 ... 17)
        queue(other, 10 ... 11)
        goOnline()
        store.continueHealthPast()
        await world.settle { !world.queued.contains { $0.collection.contains("entry") } }
        #expect(landed() == ["17 past", "11 past", "16 past", "10 past", "15 past"], "a tracker in turn")
        #expect(world.sync.pending == 0 && !world.sync.syncing && world.messages.isEmpty)
    }

    @Test(arguments: ["a log", "a refresh", "a sign-out"])
    func waitsForOneEntry(_ what: String) async {
        await world.signInThenOffline()
        let tracker = steps(), mine = w.link("mine", "bodyMass", .write)
        queue(tracker, 11 ... 17)
        goOnline()
        let gate = world.services.hold { $0.puts(.entry) }
        store.continueHealthPast()
        await world.settle { gate.isWaiting }
        #expect(!world.sync.syncing)

        switch what {
        case "a refresh":
            world.services.forgetCalls()
            let refresh = Task { await store.refresh() }
            await world.settle()
            #expect(!world.services.calls.contains { $0.reads(.entry) })
            gate.open()
            await refresh.value
            #expect(world.services.calls.contains { $0.reads(.entry) })
        case "a sign-out":
            world.log(mine, 5)
            let leaving = Task { await store.changesLeft() }
            await world.settle()
            #expect(landed().isEmpty)
            gate.open()
            #expect(await leaving.value.pending == 0)
            #expect(landed().prefix(2) == ["17 past", "18"])
        default:
            world.log(mine, 5)
            let log = Task { await store.flush() }
            await world.settle()
            #expect(landed().isEmpty && world.sync.pending == 1)
            gate.open()
            await log.value
            #expect(landed().prefix(2) == ["17 past", "18"], "the log goes before the next one")
        }
        await world.settle { !world.queued.contains { $0.collection.contains("entry") } }
        #expect(landed().filter { $0.hasSuffix("past") }.count == 7)
    }

    /// A row's private part goes straight after its entry.
    @Test func aPartGoesWithIt() async throws {
        await world.signInThenOffline()
        world.allowSpaces()
        var value = ImportWorld.workout("Running", .run, routes: nil, private: ["moving"])
        value["share"] = nil
        let run = w.link("running", "workout", copiesFrom: "2026-10-18", pastFrom: "2026-10-01", value: value, collection: "dataset")
        w.device.update(run.uri) { $0.receipt?.copy?.scope = HealthCopyScope.of(tracker: run) }
        store.partsAt = world.clock.now()
        let workout = HealthWorkout(uuid: "a", sport: .run, startedAt: "2026-10-05T07:00:00.000Z", endedAt: "2026-10-05T07:25:00.000Z",
                                    summary: WorkoutSummary(sport: .run, sportNamed: true, distance: 5000, moving: 1500))
        w.health.setWorkouts([workout])
        let rkey = try #require(HealthWorkouts.rkey(workout, cal: world.clock.cal))
        store.importWorkouts(run, [ImportWorkout(rkey: rkey, startedAt: workout.startedAt, endedAt: nil, fields: [
            ["key": "distance", "value": 5_000_000], ["key": "moving", "value": 1500],
        ], route: nil, backfill: true)], now: world.clock.now(), visibility: "unlisted", origin: TrackerStore.healthOrigin)
        #expect(world.queued.map(\.collection) == ["\(V.ns).entry", "\(V.ns).entryPart"] && world.sync.pending == 0)
        goOnline()
        store.continueHealthPast()
        await world.settle { !world.queued.contains { $0.collection.contains("entry") } }
        #expect(world.services.landed.filter { $0.collection.contains("entry") }.map(\.collection) == ["\(V.ns).entry", "\(V.ns).entryPart"])
    }

    /// What someone wants gone doesn't wait, for a copy or for the screen.
    @Test func aDeleteOfACopyIsNone() async {
        await world.signInThenOffline()
        let tracker = steps()
        for day in ["2026-10-02", "2026-10-03"] { w.entry(tracker, day, 9, auto: true) }
        queue(tracker, 11 ... 12)
        w.isInFront = false
        store.applyHealth(HealthApply(choice: HealthChoice(preset: "steps", read: true, save: false, destination: .device, copyPast: false),
                                      linkIn: .record, stopCopying: true, deleteCopied: true), to: tracker.uri)
        #expect(world.queued.filter { $0.collection == "\(V.ns).entry" }.map(\.type) == [.delete, .delete])
        goOnline()
        await world.flush()
        #expect(world.services.landed.filter { $0.kind == .delete }.count == 2 && world.queued.isEmpty)
    }

    // MARK: The host's limit

    @Test func aTenthIsLeftToThePerson() async throws {
        await world.signInThenOffline()
        let tracker = steps(), mine = w.link("mine", "bodyMass", .write)
        queue(tracker, 11 ... 17)
        goOnline()
        world.services.sayLimit { _ in RateLimit(limit: 5000, remaining: 499, resetIn: 1200) }
        store.continueHealthPast()
        await world.settle()
        #expect(landed() == ["17 past"])
        #expect(world.sync.online && world.messages.isEmpty)
        // Their own goes as ever.
        world.log(mine, 5)
        await world.flush()
        #expect(landed() == ["17 past", "18"])
        store.continueHealthPast()
        await world.settle()
        #expect(landed().count == 2)
        world.services.sayLimit { _ in RateLimit(limit: 5000, remaining: 5000, resetIn: 3600) }
        world.timers.advance(by: .seconds(1200))
        await world.settle { !world.queued.contains { $0.collection.contains("entry") } }
        #expect(landed().count == 8)
    }

    /// Any write tells it, before one of them has gone.
    @Test func aLogSaysWhereTheLimitStands() async {
        await world.signInThenOffline()
        let tracker = steps(), mine = w.link("mine", "bodyMass", .write)
        queue(tracker, 11 ... 17)
        goOnline()
        world.services.sayLimit { _ in RateLimit(limit: 5000, remaining: 10, resetIn: 600) }
        world.log(mine, 5)
        await world.flush()
        store.continueHealthPast()
        await world.settle()
        #expect(landed() == ["18"] && world.queued.count == 7)
    }

    @Test func aHostThatSaysTooMany() async {
        await world.signInThenOffline()
        let tracker = steps(), mine = w.link("mine", "bodyMass", .write)
        queue(tracker, 16 ... 17)
        goOnline()
        world.services.fail { call in
            guard call.puts(.entry), call.record?["backfill"] == true else { return nil }
            return XRPCError(status: 429, code: "RateLimitExceeded", message: "Too many", retryAfter: 60)
        }
        store.continueHealthPast()
        await world.settle()
        world.log(mine, 5)
        await world.flush()
        #expect(landed() == ["18"] && world.queued.count == 2 && world.messages.isEmpty)
        // It doubles.
        world.timers.advance(by: .seconds(60))
        await world.settle()
        #expect(world.services.calls.count { $0.puts(.entry) && $0.record?["backfill"] == true } == 2)
        world.services.answer()
        world.timers.advance(by: .seconds(60))
        await world.settle()
        #expect(world.queued.count == 2)
        world.timers.advance(by: .seconds(60))
        await world.settle { !world.queued.contains { $0.collection.contains("entry") } }
        #expect(landed() == ["18", "17 past", "16 past"])
    }

    /// The host would refuse the rest too.
    @Test func oneRefusedForGood() async {
        await world.signInThenOffline()
        let tracker = steps()
        queue(tracker, 15 ... 17)
        goOnline()
        world.services.fail { $0.puts(.entry) ? StoreWorld.error(400) : nil }
        store.continueHealthPast()
        await world.settle()
        #expect(world.queued.count == 2 && world.messages.count == 1)
        world.services.answer()
        store.continueHealthPast()
        await world.settle()
        #expect(world.queued.count == 2 && landed().isEmpty, "not until the app is next started")

        let next = HealthWorld(w, launch: 1)
        await next.world.signIn()
        await next.world.settle { !next.world.queued.contains { $0.collection.contains("entry") } }
        #expect(landed().prefix(2) == ["16 past", "15 past"])
    }

    // MARK: Not agreed any more

    /// Those done with begin after what was taken out unsent (§4.5).
    @Test func whatTheGateHolds() async {
        await world.signInThenOffline()
        let tracker = steps()
        queue(tracker, 11 ... 17)
        w.device.update(tracker.uri) {
            $0.receipt?.copy?.pastDone = "2026-10-11"
            $0.receipt?.copy?.pastFrom = "2026-10-15"
        }
        goOnline()
        store.continueHealthPast()
        await world.settle { !world.queued.contains { $0.collection.contains("entry") } }
        #expect(landed() == ["17 past", "16 past", "15 past"])
        #expect(w.device.entry(tracker.uri)?.receipt?.copy?.pastDone == "2026-10-15")
    }

    /// Held while a sheet about it is open, and holds are counted.
    @Test func held() async {
        await world.signInThenOffline()
        let tracker = steps()
        queue(tracker, 16 ... 17)
        goOnline()
        store.holdHealthPast(tracker.uri)
        store.holdHealthPast(tracker.uri)
        store.continueHealthPast()
        await world.settle()
        store.releaseHealthPast(tracker.uri)
        await world.settle()
        #expect(world.queued.count == 2)
        store.releaseHealthPast(tracker.uri)
        await world.settle { !world.queued.contains { $0.collection.contains("entry") } }
        #expect(landed() == ["17 past", "16 past"])
    }

    /// A copy that waits for a pass under way when the sheet opens stays too:
    /// the sheet has counted it as only shown.
    @Test func heldWhileItWaits() async {
        await world.signInThenOffline()
        let tracker = steps(), mine = w.link("mine", "bodyMass", .write)
        queue(tracker, 16 ... 17)
        world.log(mine, 5)
        goOnline()
        let gate = world.services.hold { $0.puts(.entry) }
        let pass = Task { await store.flush() }
        await world.settle { gate.isWaiting }
        store.continueHealthPast()
        await world.settle()
        store.holdHealthPast(tracker.uri)
        gate.open()
        await pass.value
        await world.settle()
        #expect(landed() == ["18"] && world.queued.count == 2)
        store.releaseHealthPast(tracker.uri)
        await world.settle { !world.queued.contains { $0.collection.contains("entry") } }
        #expect(landed() == ["18", "17 past", "16 past"])
    }

    /// Nothing of another account's is sent for this one, nor waited on.
    @Test func anotherAccountMeanwhile() async {
        await world.signInThenOffline()
        let tracker = steps()
        queue(tracker, 11 ... 17)
        goOnline()
        let gate = world.services.hold { $0.puts(.entry) }
        store.continueHealthPast()
        await world.settle { gate.isWaiting }
        store.initialize(did: "did:plc:other", handle: "other.test")
        await world.settle()
        gate.open()
        await world.settle()
        #expect(landed() == ["17 past"] && world.queued.count == 6)
    }

    // MARK: The account leaves

    /// They are figures of Apple Health's, and nobody hears of them at a
    /// sign-out: they go with what the phone keeps of it, not a log that waits.
    /// A switch keeps them, and so does the other account's leaving.
    @Test func signedOutWhileTheyWait() async {
        await world.signInThenOffline()
        let tracker = steps()
        queue(tracker, 11 ... 17)
        world.log(tracker, 5)
        store.forgetHealth(did: "did:plc:other")
        #expect(world.queued.count == 8)
        store.forgetHealth(did: V.me)
        store.reset(forgetSnapshot: true)
        #expect(world.outbox.ops(for: V.me).map { $0.record?["date"] } == ["2026-10-18"])
    }

    /// Its data was deleted on another device meanwhile: they aren't sent to
    /// it, and only what somebody wrote is said to be lost.
    @Test(arguments: [false, true])
    func anAccountEmptiedWhileTheyWait(hasLog: Bool) async {
        await world.signInThenOffline()
        let tracker = steps()
        queue(tracker, 11 ... 17)
        if hasLog { world.log(tracker, 5) }
        store.reset()
        world.host.remove(did: V.me, collection: tracker.collection, rkey: tracker.rkey)
        store.signedIn(V.me)
        goOnline()
        store.initialize(did: V.me, handle: "me.test")
        await world.settle { world.queued.isEmpty }
        #expect(landed().isEmpty && world.queued.isEmpty && world.sync.pending == 0)
        #expect(world.messages == (hasLog ? [AccountDeletionWords.emptied(1, locale: world.clock.locale)] : []))
    }

    // MARK: Which ones

    @Test func split() {
        let past: JSONObject = ["tracker": "at://did:plc:me/x/steps", "date": "2026-10-01", "auto": true, "backfill": true]
        func op(_ id: String, _ collection: String, _ rkey: String, _ record: JSONObject = [:], space: String? = nil, origin: String? = nil) -> OutboxOp {
            var op = V.op(id, collection, rkey, record, space: space)
            op.origin = origin
            return op
        }
        func part(_ id: String, _ rkey: String) -> OutboxOp {
            op(id, "entryPart", rkey, ["entry": .string(V.uri("entry", rkey))], space: V.personal)
        }
        let ops = [
            op("copy", "entry", "a", past, origin: "health"), op("log", "entry", "b", ["date": "2026-10-01"]), part("copy's", "a"),
            part("log's", "b"), op("today", "entry", "c", ["auto": true], origin: "health"), op("another app's", "entry", "d", past),
            V.delete("gone", "entry", "e"), op("tracker", "number", "a"), part("alone", "f"),
        ]
        let split = DrainOrder.split(ops)
        #expect(split.past.map(\.id) == ["copy", "copy's"])
        #expect(split.now.map(\.id) == ["log", "log's", "today", "another app's", "gone", "tracker", "alone"])
        #expect(DrainOrder.split(Array(ops.dropFirst())).past.isEmpty, "a part whose copy has gone is anybody's")
    }

    /// Kept with every op queued, replaced or taken out, and read back at launch.
    @Test func whatTheOutboxCounts() throws {
        let log = MemoryOutboxLog(), outbox = try #require(try? log.open())
        let past: JSONObject = ["date": "2026-10-01", "auto": true, "backfill": true]
        func copy(_ id: String, _ rkey: String, _ record: JSONObject) -> OutboxOp {
            var op = V.op(id, "entry", rkey, record)
            op.origin = "health"
            return op
        }
        let part = V.op("part", "entryPart", "a", ["entry": .string(V.uri("entry", "a"))], space: V.personal)
        func counts(_ box: Outbox) -> [Int] { [box.count(for: V.me), box.pending(for: V.me)] }
        try outbox.add([part])
        #expect(counts(outbox) == [1, 1])
        try outbox.add([copy("one", "a", past), copy("two", "b", past)])
        #expect(counts(outbox) == [3, 0])
        outbox.store()
        #expect(counts(try #require(try? log.open())) == [3, 0])
        // Somebody edits the row: it is theirs now, and its part.
        try outbox.add([V.op("edit", "entry", "a", ["date": "2026-10-01"])])
        #expect(counts(outbox) == [3, 2])
        try outbox.add([copy("again", "a", past)])
        #expect(counts(outbox) == [3, 0])
        try outbox.removeQueued { $0.key == part.key }
        #expect(counts(outbox) == [2, 0])
        try outbox.removeQueued { _ in true }
        #expect(counts(outbox) == [0, 0])
    }
}
