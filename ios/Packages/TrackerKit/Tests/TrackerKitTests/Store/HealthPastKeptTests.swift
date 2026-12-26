// What someone wrote, deleted or changed while copies of Apple Health's past
// wait (docs/ios/port/26-health-history.md §4.5, §5.3, §5.4): a copy goes over
// nothing of theirs, is of what Apple Health has now, and isn't made again once
// they deleted it.

import Foundation
import Testing
@testable import TrackerKit

@MainActor @Suite struct HealthPastKeptTests {
    typealias V = StoreVectors
    let w: HealthWorld
    /// The overlay's file, for a relaunch.
    let url = FileManager.default.temporaryDirectory.appendingPathComponent("kept-\(UUID().uuidString).json")
    var store: TrackerStore { w.store }
    var world: StoreWorld { w.world }

    init() { w = HealthWorld(overlay: url) }

    // MARK: Parts

    nonisolated static func day(_ d: Int) -> String { "2026-10-\(d < 10 ? "0" : "")\(d)" }

    /// Steps of the days before today, one a day, copied from `first` on.
    func steps(_ days: ClosedRange<Int> = 10 ... 17, on w: HealthWorld? = nil) -> RepoRecord {
        let w = w ?? self.w
        for d in days { w.health.set("steps", Self.day(d), Double(d)) }
        return w.link("steps", "steps", copiesFrom: HealthWorld.today, pastFrom: Self.day(days.lowerBound))
    }

    func done(_ w: HealthWorld? = nil, _ sourceLocation: SourceLocation = #_sourceLocation) async {
        let w = w ?? self.w
        await w.world.settle()
        await w.world.settle(sourceLocation) {
            w.store.healthSession.past.task == nil && w.store.healthSession.passes.isEmpty && w.store.drain == nil
        }
        await w.world.settle()
    }

    /// The host takes no past copy for a while.
    func hostIsFull() {
        world.services.fail { $0.puts(.entry) && $0.record?["backfill"] == true ? XRPCError(status: 429, code: "RateLimitExceeded", message: "Too many", retryAfter: 60) : nil }
    }

    func hostHasRoom(_ w: HealthWorld? = nil) async {
        world.services.answer()
        (w ?? self.w).world.timers.advance(by: .seconds(300))
        await done(w)
    }

    /// A tracker's entries as the host has them: "05 = 5000 mine", "06 = 6 past".
    func host(_ t: RepoRecord) -> [String] {
        world.host.records(did: V.me, collection: "\(V.ns).entry").filter { $0.value["tracker"] == .string(t.uri) }
            .map { row in
                let note = row.value["note"]?.stringValue.map { " \($0)" } ?? ""
                return "\(row.value["date"]?.stringValue?.suffix(2) ?? "?") = \(row.entry.value ?? 0)\(row.value["backfill"] == true ? " past" : "")\(note)"
            }.sorted()
    }

    /// The writes of entries that wait.
    func waiting(_ w: HealthWorld? = nil) -> Int { (w ?? self.w).world.queued.count { $0.collection == "\(V.ns).entry" } }

    static func past(_ days: ClosedRange<Int>, times: Int = 1) -> [String] {
        days.map { "\($0 < 10 ? "0" : "")\($0) = \($0 * times) past" }
    }

    /// The same phone, launched again.
    func relaunch() async -> HealthWorld {
        store.persist()
        store.persistNow()
        #expect(await w.overlay.persist())
        w.isInFront = false
        world.network.isOnline = false
        let next = HealthWorld(w, overlay: url, launch: 1)
        next.world.network.isOnline = true
        next.world.sync.set(online: true)
        await next.world.signIn()
        await next.store.reconcileRecentDays()
        await done(next)
        return next
    }

    func sit(here: Bool = true) -> RepoRecord {
        w.link("sit", "mindfulSession", copiesFrom: HealthWorld.today, pastFrom: Self.day(10), here: here, value: ["inputMethod": "clock"], collection: "time")
    }

    static func session(_ t: RepoRecord, _ d: Int) -> AutoEntryDiff.Derived {
        .init(rkey: HealthDerivation.eventRkey(trackerURI: t.uri, uuid: "u\(d)"), date: day(d), fields: [
            "value": .int(600 + d), "startedAt": .string("\(day(d))T08:00:00.000Z"), "endedAt": .string("\(day(d))T08:10:00.000Z"),
        ])
    }

    // MARK: Written by hand

    /// A copied entry someone writes on, or puts back, is theirs: whatever is
    /// agreed to now, and on a device that doesn't fill it in either.
    @Test(arguments: ["after a stop", "on another device", "put back"])
    func aNoteOnACopy(_ how: String) async throws {
        await world.signIn()
        let t = sit(here: how != "on another device")
        world.host.put(HealthDerivation.record(Self.session(t, 12), of: t, backfill: true), did: V.me, collection: "\(V.ns).entry",
                       rkey: Self.session(t, 12).rkey)
        w.health.setEvents("mindfulSession", [Self.session(t, 12)])
        await store.load()
        await done()
        if how != "on another device" { store.stopHealthPast(t.uri) }
        let entry = try #require(store.entries(for: t.uri).first)
        if how == "put back" {
            store.deleteTimeEntry(t, entry: entry)
            await world.flush()
            #expect(host(t).isEmpty)
            store.restoreEntry(t, entry: entry)
        } else {
            #expect(store.editTimeEntry(t, entry: entry, note: .some("calm")).ok)
        }
        await world.flush()
        await done()
        #expect(host(t) == ["12 = 612 past\(how == "put back" ? "" : " calm")"] && waiting() == 0)
    }

    /// A sign-out takes the copies that wait, not one that someone wrote on.
    @Test func aNoteOnOneThatWaits() async throws {
        await world.signIn()
        let t = sit()
        hostIsFull()
        w.health.setEvents("mindfulSession", [Self.session(t, 12), Self.session(t, 13)])
        await store.reconcileRecentDays()
        await world.settle { waiting() == 2 }
        world.network.isOnline = false
        let entry = try #require(store.readEntries(for: t.uri).first { $0.rkey == Self.session(t, 12).rkey })
        #expect(store.editTimeEntry(t, entry: entry, note: .some("calm")).ok)
        store.forgetHealth(did: V.me)
        store.reset(forgetSnapshot: true)
        #expect(world.outbox.ops(for: V.me).map { "\($0.rkey) \($0.record?["note"]?.stringValue ?? "")" } == ["\(entry.rkey) calm"])
    }

    /// A day was logged on the web, or by an agent, since this device last looked.
    @Test func aDayLoggedElsewhere() async {
        await world.signIn()
        let t = steps()
        hostIsFull()
        await store.load()
        await done()
        #expect(host(t).isEmpty && waiting() == 8)
        world.host.put(["$type": .string("\(V.ns).entry"), "tracker": .string(t.uri), "trackerKind": "number", "date": .string(Self.day(12)),
                        "value": 5000, "note": "mine", "createdAt": "2026-10-18T19:21:00.000Z"],
                       did: V.me, collection: "\(V.ns).entry", rkey: deterministicEntryRkey(trackerUri: t.uri, date: Self.day(12)))
        await hostHasRoom()
        let kept = Self.past(10 ... 11) + ["12 = 5000 mine"] + Self.past(13 ... 17)
        #expect(host(t) == kept && waiting() == 0 && world.messages.isEmpty)
        #expect(w.stored(t).contains("12 = 5000") && w.shown(t).count == 8, "and it is read again")
    }

    /// The answer to a copy was lost, and then the person wrote on it elsewhere:
    /// sent again, it doesn't go over that.
    @Test func sentAgain() async throws {
        await world.signIn()
        let t = steps(16 ... 17)
        world.services.loseAnswers { $0.puts(.entry) && $0.record?["date"] == .string(Self.day(17)) ? URLError(.networkConnectionLost) : nil }
        await store.load()
        await done()
        let rkey = deterministicEntryRkey(trackerUri: t.uri, date: Self.day(17))
        var row = try #require(world.host.record(did: V.me, collection: "\(V.ns).entry", rkey: rkey)).value
        row["note"] = "felt good"
        world.host.put(row, did: V.me, collection: "\(V.ns).entry", rkey: rkey)
        world.services.loseAnswers { _ in nil }
        await hostHasRoom()
        store.continueHealthPast()
        await done()
        #expect(host(t) == ["16 = 16 past", "17 = 17 past felt good"] && waiting() == 0 && world.messages.isEmpty)
    }

    /// The host has a run whose answer was lost, and its private part still
    /// waits: that is a change like any other, counted and sent, whether the
    /// host says so to the copy sent again or a load does.
    @Test(arguments: ["sent again", "a load"])
    func itsPartStillWaits(_ how: String) async throws {
        world.allowSpaces()
        await world.signIn()
        let run = w.link("run", "workout", copiesFrom: HealthWorld.today, pastFrom: Self.day(10), value: [
            "inputMethod": "form", "entryMode": "workout", "sport": "run", "fields": [
                ["key": "distance", "label": "Distance", "type": "number", "scale": 3, "unit": "m", "dimension": "distance"],
                ["key": "moving", "label": "Moving time", "type": "duration", "scale": 0, "unit": "s", "visibility": "private"],
            ],
        ], collection: "dataset")
        w.device.update(run.uri) { $0.receipt?.copy?.scope = HealthCopyScope.of(tracker: run) }
        w.health.setWorkouts([HealthWorkout(uuid: "u12", sport: .run, startedAt: "\(Self.day(12))T07:00:00.000Z", endedAt: "\(Self.day(12))T08:00:00.000Z",
                                            summary: WorkoutSummary(sport: .run, distance: 5000, moving: 1800))])
        world.services.loseAnswers { $0.kind == .put && ($0.puts(.entry) || $0.collection.hasSuffix("entryPart")) ? URLError(.networkConnectionLost) : nil }
        await store.reconcileRecentDays()
        await done()
        #expect(host(run).count == 1 && world.queued.count == 2 && world.sync.pending == 0)
        if how == "a load" {
            await store.load()
        } else {
            await store.reconcileRecentDays()
        }
        await done()
        print("ZZ", how, world.queued.first { $0.collection.hasSuffix("dataset") }?.record?["health"] as Any, run.value["health"] as Any, world.queued.map(\.collection), world.sync.pending, world.services.calls.filter(\.writes).map { "\($0.kind) \($0.collection.suffix(9)) \(String(describing: $0.swap))" })
        #expect(world.queued.map(\.collection) == ["\(V.ns).entryPart"] && world.sync.pending == 1)
        world.services.loseAnswers { _ in nil }
        world.timers.advance(by: .seconds(300))
        await done()
        #expect(world.queued.isEmpty && world.sync.pending == 0)
        #expect(world.host.records(did: V.me, collection: "\(V.ns).entryPart", space: V.personal).count == 1)
    }

    /// Two phones with one account and one Apple Health: what the first has
    /// copied, the second leaves out at its next load, all of it at once.
    @Test func anotherPhoneWasFirst() async {
        await world.signIn()
        let t = steps()
        let second = HealthWorld(beside: w)
        await second.world.signInThenOffline()
        _ = steps(on: second)
        await second.store.reconcileRecentDays()
        await done(second)
        #expect(waiting(second) == 8)
        await store.load()
        await done()
        #expect(host(t) == Self.past(10 ... 17))

        world.services.forgetCalls()
        second.world.network.isOnline = true
        second.world.sync.set(online: true)
        await second.store.load()
        await done(second)
        #expect(waiting(second) == 0 && second.world.messages.isEmpty && host(t) == Self.past(10 ... 17))
        #expect(!world.services.calls.contains { $0.puts(.entry) })
        #expect(second.stored(t).count == 8 && second.shown(t).count == 8)
    }

    // MARK: Changed while it waits

    /// Its unit, or how many places it keeps: what waits is written as the
    /// tracker is now.
    @Test(arguments: ["here", "on the web"])
    func theScaleChanged(_ how: String) async throws {
        await world.signIn()
        let t = steps()
        hostIsFull()
        await store.load()
        await done()
        #expect(waiting() == 8)
        let now = try #require(store.trackers.first { $0.uri == t.uri })
        if how == "here" {
            store.updateTracker(now, ["scale": .set(1)])
            await done()
        } else {
            var value = now.value
            value["scale"] = 1
            world.host.put(value, did: V.me, collection: t.collection, rkey: t.rkey)
            await store.load()
            await done()
        }
        await hostHasRoom()
        #expect(host(t) == Self.past(10 ... 17, times: 10) && waiting() == 0)
    }

    /// What waited through a relaunch is read again before the first of it goes:
    /// a figure deleted in Apple Health isn't written, and one changed there is
    /// written as it is.
    @Test func aFigureChangedInAppleHealth() async {
        await world.signIn()
        let t = steps()
        hostIsFull()
        await store.load()
        await done()
        w.health.set("steps", Self.day(12), nil)
        w.health.set("steps", Self.day(14), 99)
        world.services.answer()
        let next = await relaunch()
        await hostHasRoom(next)
        #expect(host(t) == Self.past(10 ... 11) + ["13 = 13 past", "14 = 99 past"] + Self.past(15 ... 17))
        #expect(waiting(next) == 0 && next.shown(t).count == 7)
        // It came back there: that is only shown, as its part of the copying is done.
        w.health.set("steps", Self.day(12), 12)
        #expect(await next.store.healthChanged(["steps"], days: [Self.day(12)]))
        await done(next)
        #expect(host(t).count == 7 && next.shown(t).count == 8)
    }

    /// A workout too, with the app open.
    @Test(arguments: [false, true])
    func aWorkoutDeletedInAppleHealth(_ isRelaunched: Bool) async {
        await world.signIn()
        func run(_ uuid: String, _ day: String) -> HealthWorkout {
            HealthWorkout(uuid: uuid, sport: .run, startedAt: "\(day)T07:00:00.000Z", endedAt: "\(day)T07:50:00.000Z",
                          summary: WorkoutSummary(sport: .run, sportNamed: true, distance: 10_200, moving: 3000))
        }
        let a = run("A", "2020-05-05"), b = run("B", "2021-06-06"), keys = Set([a, b].compactMap { HealthWorkouts.rkey($0, cal: V.london) })
        var value = ImportWorld.workout("Running", .run, routes: nil)
        value["share"] = nil
        let t = w.link("running", "workout", copiesFrom: HealthWorld.today, value: value, collection: "dataset")
        w.device.update(t.uri) {
            $0.picked = keys
            $0.receipt?.copy?.scope = HealthCopyScope.of(tracker: t)
            $0.receipt?.copy?.picked = keys
        }
        w.health.setWorkouts([a, b])
        hostIsFull()
        await store.load()
        await done()
        #expect(waiting() == 2)
        w.health.setWorkouts([a])
        let now: HealthWorld
        if isRelaunched {
            world.services.answer()
            now = await relaunch()
        } else {
            now = w
            #expect(await store.healthChanged(["workout"], days: [], deleted: ["B"]))
        }
        await hostHasRoom(now)
        #expect(world.host.records(did: V.me, collection: "\(V.ns).entry").map { $0.value["date"] } == ["2020-05-05"])
        #expect(waiting(now) == 0 && now.store.readEntries(for: t.uri).count == 1)
    }

    // MARK: Deleted while it waits

    /// A copy deleted in the app while it waits with others stays deleted, when
    /// those are taken out of the queue and made another time.
    @Test(arguments: ["archived", "stopped", "narrowed", "relaunched"])
    func deletedWhileItWaits(_ what: String) async throws {
        await world.signIn()
        let t = steps()
        hostIsFull()
        await store.load()
        await done()
        #expect(waiting() == 8)
        var now = w, held = try #require(store.trackers.first { $0.uri == t.uri })
        for d in [10, 12] { store.deleteEntry(held, deterministicEntryRkey(trackerUri: t.uri, date: Self.day(d))) }
        if what == "relaunched" {
            now = await relaunch()
            held = try #require(now.store.trackers.first { $0.uri == t.uri })
        }
        let choice = HealthPastPassTests.stepsChoice
        func agree(_ past: HealthPastChoice, _ consent: CopyConsent?) {
            now.store.applyHealth(HealthApply(choice: choice, linkIn: .record, keepsRecord: true, consent: consent, past: past), to: t.uri)
        }
        switch what {
        case "archived":
            store.toggleArchive(held)
            await hostHasRoom()
            #expect(w.queued(t) == [] && host(t).isEmpty)
            store.toggleArchive(try #require(store.trackers.first { $0.uri == t.uri }))
        case "narrowed": agree(.days(.from(Self.day(16))), nil)
        default: now.store.stopHealthPast(t.uri)
        }
        await done(now)
        func agreeAgain(from d: Int) throws {
            let copy = try #require(now.device.entry(t.uri)?.receipt?.copy)
            agree(.days(.from(Self.day(d))), HealthPast.renewed(copy, from: Self.day(d), picked: [], confirmedAt: "2026-10-18T19:30:00.000Z"))
        }
        if what != "archived" { try agreeAgain(from: 10) }
        await hostHasRoom(now)
        now.store.continueHealthPast()
        await done(now)
        let kept = ["11 = 11 past"] + Self.past(13 ... 17)
        #expect(host(t) == kept && waiting(now) == 0 && now.device.entry(t.uri)?.receipt?.copy?.pastCopiedAt != nil)
        #expect(now.shown(t).count == 8, "they are Apple Health's figures, only shown here")
        // Once all is copied, a wider agreement leaves them out too.
        w.health.set("steps", Self.day(5), 5)
        #expect(await now.store.healthChanged(["steps"], days: [Self.day(5)]))
        try agreeAgain(from: 1)
        await done(now)
        #expect(host(t) == ["05 = 5 past"] + kept && now.shown(t).count == 9)
    }
}
