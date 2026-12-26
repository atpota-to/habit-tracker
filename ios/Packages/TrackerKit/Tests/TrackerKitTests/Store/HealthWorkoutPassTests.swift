// Apple Health's workouts over the store (docs/ios/port/20-healthkit.md §7.6;
// 25-health-opt-in.md §9.5; C-209 to C-211, C-217, C-231): the window read, the
// rows shown here, the ones written, and what this device remembers of them.

import Foundation
import Testing
@testable import TrackerKit

@MainActor @Suite struct HealthWorkoutPassTests {
    typealias V = StoreVectors
    let w = HealthWorld()
    var store: TrackerStore { w.store }
    var world: StoreWorld { w.world }

    static let line: JSONObject = ["polyline": "itjyH~lV_cB?", "trimmed": 500]
    static let whole: JSONObject = ["polyline": "_riyH~lVsgD?"]

    /// Running, linked on 1 October, on this device.
    @discardableResult
    private func running(_ rkey: String = "running", copiesFrom from: String? = nil, pastFrom: String? = nil, routes: RouteVisibility? = nil,
                         private hidden: Set<String> = [], here: Bool = true) -> RepoRecord {
        var value = ImportWorld.workout("Running", .run, routes: routes, private: hidden)
        value["share"] = nil
        let t = w.link(rkey, "workout", copiesFrom: from, pastFrom: pastFrom, here: here, value: value, collection: "dataset")
        w.device.update(t.uri) { $0.receipt?.copy?.scope = HealthCopyScope.of(tracker: t) }
        return t
    }

    private func run(_ uuid: String, _ day: String, _ at: String = "07:00", km: Double = 10.2, hr: Double? = 150, ended: String? = nil) -> HealthWorkout {
        let start = "\(day)T\(at):00.000Z", ms = ImportWorld.ms(start)
        return HealthWorkout(uuid: uuid, sport: .run, startedAt: start, endedAt: ended ?? ISOTime.string(ms: ms + 3_000_000),
                             summary: WorkoutSummary(sport: .run, sportNamed: true, distance: km * 1000, moving: 3000, hr: hr))
    }
    private func rkey(_ r: HealthWorkout) -> String { HealthWorkouts.rkey(r, cal: V.london) ?? "" }

    /// Your standing in a challenge that counts heart rate reads Apple Health's
    /// on this device, and says none of it to a widget or Siri (25 §2.6, §3.6).
    @Test func aStandingAtAGlanceHasNoHeartRate() async throws {
        await world.signInThenOffline()
        let t = running()
        w.health.setWorkouts([run("A", "2026-10-17")])
        await pass()
        let uri = "at://did:plc:mira/to.atpota.tracker.challenge/3kc1"
        let challenge = RepoRecord(uri: uri, rkey: "3kc1", collection: TrackerCollection.challenge.nsid, value: [
            "name": "Hearts", "substrate": "dataset", "startDate": "2026-10-01T12:00:00.000Z", "endDate": "2026-10-31T12:00:00.000Z",
            "goal": ["type": "reach", "aggregation": "latest", "basis": "field", "key": "hr", "targetValue": 200],
        ])
        store.joinChallenge(challengeUri: uri, trackerUri: t.uri, substrate: "dataset")
        #expect(store.challengeSelfProgress(challenge)?.current == 150)
        #expect((store.challengeSelfProgress(challenge, atAGlance: true)?.current ?? 0) == 0)
    }

    /// "18: distance 10200000, moving 3000, hr 150".
    private func words(_ rows: [RepoRecord]) -> [String] {
        rows.map { row in
            let route = row.value["route"] == nil ? "" : " +route", past = row.value["backfill"] == true ? " past" : ""
            return "\(row.value["date"]?.stringValue?.suffix(2) ?? "?"): \((PartsWorld.words(row.value["fields"]) ?? []).joined(separator: ", "))\(route)\(past)"
        }
    }
    private func shown(_ t: RepoRecord) -> [String] { words(store.readEntries(for: t.uri)) }
    private func stored(_ t: RepoRecord) -> [String] { words(store.entries(for: t.uri)) }
    private var entryOps: [OutboxOp] { world.queued.filter { $0.collection == "\(V.ns).entry" } }

    private static let choice = HealthChoice(preset: "workout-run", read: true, save: false, destination: .device, copyPast: false)

    private func pass() async {
        await store.reconcileRecentDays()
        await world.settle()
    }

    private func goOnline() async {
        world.network.isOnline = true
        world.sync.set(online: true)
        await world.flush()
    }

    // MARK: Shown here

    @Test func shownAndNeverQueued() async {
        await world.signInThenOffline()
        let t = running()
        w.health.setWorkouts([run("A", "2026-10-17"), run("B", "2026-10-18"), run("before", "2026-09-30")])
        await pass()
        #expect(shown(t) == ["17: distance 10200000, moving 3000, hr 150", "18: distance 10200000, moving 3000, hr 150"])
        #expect(stored(t).isEmpty && world.queued.isEmpty && w.ledger.state.trackers.isEmpty)
        // From the day it was linked, whatever the days due.
        #expect(w.health.takeAsked() == ["workouts run 2026-10-01"])
        // Without unlocking: no heart rate.
        #expect(words(store.glanceEntriesByTracker[t.uri] ?? []) == ["17: distance 10200000, moving 3000", "18: distance 10200000, moving 3000"])
        // One deleted in Apple Health goes.
        w.health.setWorkouts([run("B", "2026-10-18")])
        await store.healthChanged(["workout"], days: nil)
        #expect(shown(t).count == 1)
    }

    @Test func oneTrackerForEachSport() async {
        await world.signInThenOffline()
        let first = running(), second = running("again")
        w.health.setWorkouts([run("A", "2026-10-17")])
        await pass()
        #expect(w.health.takeAsked() == ["workouts run 2026-10-01"])
        #expect([first, second].map { shown($0).count }.sorted() == [0, 1])
    }

    // MARK: Copied

    @Test func copiedOnce() async throws {
        await world.signInThenOffline()
        let t = running(copiesFrom: "2026-10-17"), a = run("A", "2026-10-17"), b = run("B", "2026-10-18")
        w.health.setWorkouts([run("early", "2026-10-16"), b, a])
        await pass()
        // Its heart rate isn't in the row, and is shown beside it here.
        #expect(stored(t) == ["17: distance 10200000, moving 3000", "18: distance 10200000, moving 3000"])
        #expect(shown(t).count == 3 && shown(t).allSatisfy { $0.hasSuffix("hr 150") })
        #expect(entryOps.map(\.rkey) == [rkey(a), rkey(b)] && entryOps.allSatisfy { $0.origin == "health" }, "oldest first")
        let record = try #require(entryOps.first?.record)
        #expect(record["visibility"] == "unlisted" && record["auto"] == true && record["createdAt"] == .string(a.startedAt))
        #expect(record["endedAt"] == .string(a.endedAt!) && record["value"] == nil && record["backfill"] == nil)
        #expect(w.ledger.entry(t.uri) == .init(copied: [rkey(a), rkey(b)].sorted()))
        let ops = world.queued
        await pass()
        #expect(world.queued == ops && shown(t).count == 3, "nothing twice")
        #expect(world.messages.isEmpty)
        await goOnline()
        #expect(world.host.records(did: V.me, collection: "\(V.ns).entry").count == 2 && world.queued.isEmpty)
        #expect(shown(t).allSatisfy { $0.hasSuffix("hr 150") } && stored(t).count == 2)
    }

    @Test func oneDeletedStaysDeleted() async {
        await world.signInThenOffline()
        let t = running(copiesFrom: "2026-10-17")
        w.health.setWorkouts([run("A", "2026-10-17"), run("B", "2026-10-18")])
        await pass()
        store.deleteRow(t, entry: store.entries(for: t.uri)[0])
        await pass()
        #expect(stored(t).count == 1 && shown(t).count == 1 && entryOps.filter { $0.type == .put }.count == 1)
    }

    @Test func oneWrittenOnStands() async {
        await world.signInThenOffline()
        let t = running(copiesFrom: "2026-10-17")
        w.health.setWorkouts([run("A", "2026-10-17")])
        await pass()
        store.editRow(t, entry: store.entries(for: t.uri)[0], note: .some("Rain"))
        w.health.setWorkouts([run("A", "2026-10-17", km: 11)])
        await pass()
        #expect(store.readEntries(for: t.uri).first?.value["note"] == "Rain" && shown(t) == ["17: distance 10200000, moving 3000, hr 150"])
        #expect(store.typedEntriesByTracker[t.uri] == store.entries(for: t.uri), "a row is edited as stored")
        #expect(entryOps.map(\.record?["note"]) == ["Rain"])
        #expect(entryOps.first?.record?["fields"]?.arrayValue?.count == 2, "never its heart rate")
    }

    @Test func thePastOnce() async {
        await world.signInThenOffline()
        let t = running(copiesFrom: "2026-10-17", pastFrom: "2026-09-01")
        await pass()
        #expect(w.device.entry(t.uri)?.receipt?.copy?.pastCopiedAt == nil, "nothing came back")
        w.health.setWorkouts([run("old", "2026-08-31"), run("A", "2026-09-10"), run("B", "2026-10-16"), run("C", "2026-10-18")])
        _ = w.health.takeAsked()
        await pass()
        // Those to copy are read again first.
        #expect(w.health.takeAsked() == ["workouts run 2026-09-01", "workouts run 2026-09-10"])
        #expect(stored(t) == ["10: distance 10200000, moving 3000 past", "16: distance 10200000, moving 3000 past", "18: distance 10200000, moving 3000"])
        // It is done once the host has them.
        #expect(w.device.entry(t.uri)?.receipt?.copy?.pastCopiedAt == nil)
        await goOnline()
        store.continueHealthPast()
        await world.settle { store.healthSession.past.task == nil }
        #expect(w.device.entry(t.uri)?.receipt?.copy?.pastCopiedAt != nil)
        // One that comes in later of a day before is only shown.
        w.health.setWorkouts([run("A", "2026-09-10"), run("late", "2026-09-12")])
        await pass()
        #expect(stored(t).count == 3 && shown(t).contains { $0.hasPrefix("12:") })
    }

    /// One that reached this phone more than two days late is imported history
    /// as well, and goes the way the past does, held or stopped with it.
    @Test func oneThatCameLate() async {
        await world.signInThenOffline()
        let t = running(copiesFrom: "2026-10-10")
        w.health.setWorkouts([run("late", "2026-10-12"), run("A", "2026-10-18")])
        await pass()
        #expect(stored(t) == ["12: distance 10200000, moving 3000 past", "18: distance 10200000, moving 3000"])
        #expect(entryOps.map(\.isPastCopy) == [true, false] && world.sync.pending == 1)
        store.stopHealthPast(t.uri)
        #expect(entryOps.count == 2, "what is copied from its day on was agreed to by itself")
        await goOnline()
        store.continueHealthPast()
        await world.settle { store.healthSession.past.task == nil }
        #expect(world.host.records(did: V.me, collection: "\(V.ns).entry").count == 2 && entryOps.isEmpty)
        #expect(w.device.entry(t.uri)?.receipt?.copy?.from == "2026-10-10")
    }

    @Test func waitsForTheLoad() async {
        let t = running(copiesFrom: "2026-10-17")
        w.health.setWorkouts([run("A", "2026-10-17"), run("B", "2026-10-18")])
        // One was copied before, and written on since, on another phone.
        var record = ImportWorld.imported(t.uri, "2026-10-17", [("distance", 9_000_000)], ["note": "Rain"])
        record["startedAt"] = "2026-10-17T07:00:00.000Z"
        world.host.put(record, did: V.me, collection: "\(V.ns).entry", rkey: rkey(run("A", "2026-10-17")))
        let gate = world.services.hold { $0.reads(.entry) }
        store.initialize(did: StoreWorld.me, handle: "me.test")
        await world.settle()
        store.trackers = [t]
        await store.reconcileRecentDays()
        #expect(shown(t).count == 2 && world.queued.isEmpty && w.ledger.state.trackers.isEmpty)
        gate.open()
        await world.settle()
        #expect(stored(t) == ["17: distance 9000000", "18: distance 10200000, moving 3000"])
        #expect(w.ledger.entry(t.uri).copied == [rkey(run("B", "2026-10-18"))])
        #expect(world.host.record(did: V.me, collection: "\(V.ns).entry", rkey: rkey(run("A", "2026-10-17")))?.value["note"] == "Rain")
    }

    @Test func aRowByHand() async {
        await world.signInThenOffline()
        let t = running(copiesFrom: "2026-10-17")
        store.addRow(t, fields: PartsWorld.cells([("distance", 10_000_000)]), date: "2026-10-18")
        let hand = store.entries(for: t.uri)[0]
        w.health.setWorkouts([run("A", "2026-10-18")])
        await pass()
        #expect(stored(t).count == 1 && shown(t) == ["18: distance 10000000, hr 150"])
        #expect(w.ledger.entry(t.uri) == .init(sameAs: [rkey(run("A", "2026-10-18")): hand.rkey]))
        // It is that run still, once its distance has been put right.
        store.editRow(t, entry: hand, fields: PartsWorld.cells([("distance", 4_000_000)]))
        await pass()
        #expect(shown(t) == ["18: distance 4000000, hr 150"])
    }

    /// What the phone copied before can't be read yet.
    @Test func aLockedPhoneCopiesNothing() async {
        await world.signInThenOffline()
        let t = running(copiesFrom: "2026-10-17")
        w.health.setWorkouts([run("A", "2026-10-18")])
        w.ledgerFile.readFails = true
        let next = HealthWorld(w, launch: 1)
        await next.world.signInThenOffline()
        await next.store.reconcileRecentDays()
        #expect(next.world.queued.isEmpty && next.store.readEntries(for: t.uri).isEmpty)
        #expect(!next.health.takeAsked().contains { $0.hasPrefix("workouts") })
        next.ledgerFile.readFails = false
        next.store.reloadHealth()
        await next.store.reconcileRecentDays()
        #expect(next.store.entries(for: t.uri).count == 1)
    }

    /// The sport can be changed on the web, where the tracker's link locks
    /// nothing: the runs agreed to aren't rides, and none of those is copied
    /// until this device is asked again.
    @Test func anotherSportIsNotAgreedTo() async throws {
        await world.signInThenOffline()
        let t = running(copiesFrom: "2026-10-01")
        let ride = HealthWorkout(uuid: "R", sport: .ride, startedAt: "2026-10-05T07:00:00.000Z", endedAt: "2026-10-05T08:00:00.000Z",
                                 summary: WorkoutSummary(sport: .ride, sportNamed: true, distance: 30_000, moving: 3600))
        w.health.setWorkouts([run("A", "2026-10-16"), ride])
        await pass()
        #expect(stored(t).count == 1)
        store.updateTracker(try #require(store.currentTracker(t.uri)), ["sport": .set("ride")])
        await pass()
        #expect(shown(t).count == 2 && stored(t).count == 1 && entryOps.map(\.rkey) == [rkey(run("A", "2026-10-16"))])
        let linked = try #require(store.healthLinked(t.uri))
        #expect(HealthGate.copyHold(link: linked.link, source: linked.source, entry: linked.entry, tracker: store.healthFacts(linked.tracker),
                                    flags: HealthCase.flags) == .noConsentHere)
        // Nor is the run sent, under a tracker that says rides now.
        await goOnline()
        #expect(world.host.records(did: V.me, collection: "\(V.ns).entry").isEmpty)
    }

    // MARK: Routes

    @Test func aRouteOnce() async {
        await world.signInThenOffline()
        let t = running(copiesFrom: "2026-10-18", routes: .public), a = run("A", "2026-10-17"), b = run("B", "2026-10-18")
        w.health.setWorkouts([a, b, run("C", "2026-10-18", "12:00")], routes: ["A": Self.line, "B": Self.line])
        await pass()
        #expect(w.health.takeAsked() == ["workouts run 2026-10-01", "route A public", "route B public", "route C public"])
        #expect(shown(t) == ["17: distance 10200000, moving 3000, hr 150 +route", "18: distance 10200000, moving 3000, hr 150 +route",
                             "18: distance 10200000, moving 3000, hr 150"])
        #expect(store.entries(for: t.uri).first { $0.rkey == rkey(b) }?.value["route"] == .object(Self.line))
        #expect(store.glanceEntriesByTracker[t.uri]?.first { $0.rkey == rkey(a) }?.value["route"] == nil)
        await pass()
        #expect(w.health.takeAsked() == ["workouts run 2026-10-01"], "read once")
        // Off, and then somewhere else: what is only shown here follows.
        store.updateTracker(store.currentTracker(t.uri)!, ["routes": .remove])
        w.device.update(t.uri) { $0.receipt?.copy = nil }
        await pass()
        #expect(store.readEntries(for: t.uri).first?.value["route"] == nil && !w.health.takeAsked().contains { $0.hasPrefix("route") })
        store.updateTracker(store.currentTracker(t.uri)!, ["routes": .set(["visibility": "public"])])
        await pass()
        #expect(w.health.takeAsked().filter { $0.hasPrefix("route") } == ["route A public"])
        // The one copied keeps the route it has.
        #expect(store.entries(for: t.uri).first { $0.rkey == rkey(b) }?.value["route"] == .object(Self.line))
    }

    /// Stopped while they are read, one after another: no more are asked for.
    @Test func stoppedWhileRoutesAreRead() async {
        await world.signInThenOffline()
        let t = running(copiesFrom: "2026-10-17", routes: .public)
        w.health.setWorkouts([run("A", "2026-10-17"), run("B", "2026-10-18")], routes: ["A": Self.line, "B": Self.line])
        let gate = w.health.hold("route ")
        Task { await store.reconcileRecentDays() }
        await world.settle()
        store.applyHealth(HealthApply(choice: nil, linkIn: .record), to: t.uri)
        gate.open()
        await world.settle()
        #expect(w.health.takeAsked().filter { $0.hasPrefix("route") } == ["route A public"])
        #expect(shown(t).isEmpty && entryOps.isEmpty && w.overlay.entriesByTracker.isEmpty)
    }

    /// Saved long after its workout, as another app may, and said by Apple
    /// Health; or deleted, which doesn't say whose it was.
    @Test func aRouteThatChanged() async {
        await world.signInThenOffline()
        let t = running(copiesFrom: "2026-10-18", routes: .public), a = run("A", "2026-10-14"), b = run("B", "2026-10-15"), c = run("C", "2026-10-18")
        // One tracker keeps no routes, and one isn't of workouts at all.
        let time = w.link("time", "workout", collection: "time")
        w.health.setWorkouts([a, b, c], routes: ["B": Self.line, "C": Self.line])
        await pass()
        _ = w.health.takeAsked()
        await pass()
        #expect(!w.health.takeAsked().contains { $0.hasPrefix("route") })
        #expect(shown(t).map { $0.hasSuffix("+route") } == [false, true, true])
        #expect(w.overlay.trackersWithRoutes == [t.uri])

        w.health.setWorkouts([a, b, c], routes: ["A": Self.line, "B": Self.line, "C": Self.line])
        #expect(await store.healthRoutesChanged(days: ["2026-10-14"]))
        #expect(w.health.takeAsked() == ["workouts run 2026-10-01", "route A public"])
        #expect(shown(t).allSatisfy { $0.hasSuffix("+route") })

        w.health.setWorkouts([a, b, c], routes: ["A": Self.line])
        #expect(await store.healthRoutesChanged(days: [], wereDeleted: true))
        #expect(w.health.takeAsked() == ["workouts run 2026-10-01", "route A public", "route B public"])
        // The row that was written keeps its own.
        #expect(shown(t).map { $0.hasSuffix("+route") } == [true, false, true])
        // The last days', when it can't be told which: never a session's.
        #expect(await store.healthRoutesChanged(days: nil))
        #expect(w.health.takeAsked() == ["workouts run 2026-10-01", "route A public", "route B public"])

        store.updateTracker(store.currentTracker(t.uri)!, ["routes": .remove])
        await world.settle()
        _ = w.health.takeAsked()
        #expect(await store.healthRoutesChanged(days: ["2026-10-14"], wereDeleted: true))
        #expect(w.health.takeAsked().isEmpty && w.overlay.trackersWithRoutes.isEmpty && store.currentTracker(time.uri) != nil)
    }

    /// Out over midnight, its track begun a little after it: the route is said
    /// to be of the day after the run's.
    @Test func aRouteOfTheNextDay() async {
        await world.signInThenOffline()
        let t = running(routes: .public), late = run("late", "2026-10-13", "22:59"), next = run("next", "2026-10-14")
        w.health.setWorkouts([late, next])
        await pass()
        _ = w.health.takeAsked()
        w.health.setWorkouts([late, next], routes: ["late": Self.line])
        #expect(await store.healthRoutesChanged(days: ["2026-10-14"]))
        #expect(w.health.takeAsked() == ["workouts run 2026-10-01", "route late public", "route next public"])
        #expect(shown(t).map { $0.hasSuffix("+route") } == [true, false] && shown(t)[0].hasPrefix("13"))
    }

    /// Routes turned on, and Apple's sheet not asked for them yet: the runs
    /// are here without, and their routes are asked for once it was.
    @Test func routesNeverAskedFor() async {
        await world.signInThenOffline()
        let t = running(routes: .public)
        w.health.setRoutesNotAsked(true)
        w.health.setWorkouts([run("A", "2026-10-14"), run("B", "2026-10-15")], routes: ["A": Self.line, "B": Self.line])
        await pass()
        #expect(w.health.takeAsked() == ["workouts run 2026-10-01", "route A public"])
        #expect(shown(t).count == 2 && w.overlay.trackersWithRoutes.isEmpty)
        w.health.setRoutesNotAsked(false)
        await pass()
        #expect(w.health.takeAsked() == ["workouts run 2026-10-01", "route A public", "route B public"])
        #expect(shown(t).allSatisfy { $0.hasSuffix("+route") } && w.overlay.trackersWithRoutes == [t.uri])
    }

    // MARK: In the background

    /// The last month alone; what is older stays as it was shown.
    @Test func aMonthInTheBackground() async throws {
        await world.signInThenOffline()
        let t = running(copiesFrom: "2026-10-17", pastFrom: "2026-08-01")
        // Agreed to and done, so that the window is all there is left of it.
        w.device.update(t.uri) { $0.receipt?.copy?.pastCopiedAt = "2026-10-01T08:00:00.000Z" }
        store.addRow(t, fields: PartsWorld.cells([("distance", 10_200_000)]), date: "2026-08-20")
        let old = run("old", "2026-08-10"), hand = run("hand", "2026-08-20"), edge = run("edge", "2026-09-18"), near = run("near", "2026-09-19")
        w.health.setWorkouts([old, hand, edge, near])
        await pass()
        let before = ["10", "20", "18", "19"].map { "\($0): distance 10200000" + ($0 == "20" ? "" : ", moving 3000") + ", hr 150" }
        #expect(shown(t) == before)
        _ = w.health.takeAsked()

        w.isInFront = false
        // All of it gone, the old and the near, and one more.
        w.health.setWorkouts([run("new", "2026-10-18")])
        #expect(await store.healthChanged(["workout"], days: ["2026-10-18"]))
        #expect(w.health.takeAsked() == ["workouts run 2026-09-19"])
        #expect(shown(t) == Array(before.dropLast()) + ["18: distance 10200000, moving 3000, hr 150"])
        #expect(stored(t).count == 2, "what is new is copied")

        w.isInFront = true
        await pass()
        #expect(w.health.takeAsked() == ["workouts run 2026-08-01"])
        #expect(shown(t) == ["20: distance 10200000", "18: distance 10200000, moving 3000, hr 150"])
    }

    /// The earlier days agreed to are copied with the app open.
    @Test func thePastWaitsForTheScreen() async {
        await world.signInThenOffline()
        let t = running(copiesFrom: "2026-10-17", pastFrom: "2026-08-01")
        w.isInFront = false
        w.health.setWorkouts([run("A", "2026-08-10"), run("B", "2026-10-10"), run("C", "2026-10-17")])
        await pass()
        #expect(stored(t).count == 1 && shown(t).count == 2 && w.device.entry(t.uri)?.receipt?.copy?.pastCopiedAt == nil)
        w.isInFront = true
        await pass()
        #expect(stored(t).map { $0.hasSuffix(" past") } == [true, true, false])
        await goOnline()
        store.continueHealthPast()
        await world.settle { store.healthSession.past.task == nil }
        #expect(w.device.entry(t.uri)?.receipt?.copy?.pastCopiedAt != nil)
    }

    /// The routes of what is older are drawn as they were, or not at all once
    /// routes go elsewhere, and are asked for in front.
    @Test func olderRoutesInTheBackground() async {
        await world.signInThenOffline()
        let t = running(copiesFrom: "2026-10-18", pastFrom: "2026-08-01", routes: .public)
        w.device.update(t.uri) { $0.receipt?.copy = nil }
        store.updateTracker(store.currentTracker(t.uri)!, ["health": .set(.object(HealthCase.link("workout", .read, linkedAt: "2026-08-01T08:00:00.000Z").raw))])
        let runs = [run("A", "2026-08-10"), run("B", "2026-10-10")]
        w.health.setWorkouts(runs, routes: ["A": Self.line, "B": Self.line])
        await pass()
        #expect(shown(t).allSatisfy { $0.hasSuffix("+route") } && shown(t).count == 2)
        _ = w.health.takeAsked()

        w.isInFront = false
        w.health.setWorkouts(runs)
        #expect(await !store.healthRoutesChanged(days: [], wereDeleted: true), "the older ones are still to be asked for")
        #expect(w.health.takeAsked() == ["workouts run 2026-09-19", "route B public"])
        #expect(shown(t).map { $0.hasSuffix("+route") } == [true, false])
        w.isInFront = true
        await pass()
        #expect(w.health.takeAsked() == ["workouts run 2026-08-01", "route A public", "route B public"])
        #expect(!shown(t).contains { $0.hasSuffix("+route") } && shown(t).count == 2)

        w.health.setWorkouts(runs, routes: ["A": Self.line, "B": Self.line])
        #expect(await store.healthRoutesChanged(days: ["2026-08-10", "2026-10-10"]))
        #expect(shown(t).allSatisfy { $0.hasSuffix("+route") })
        // Whole ones now, in the background: the older is left without.
        w.isInFront = false
        world.openSpaces()
        store.updateTracker(store.currentTracker(t.uri)!, ["routes": .set(["visibility": "private"])])
        w.health.setWorkouts(runs, routes: ["A": Self.whole, "B": Self.whole])
        await pass()
        #expect(store.readEntries(for: t.uri).map { $0.value["route"] } == [nil, .object(Self.whole)] && w.overlay.trackersWithRoutes.isEmpty)
        w.isInFront = true
        await pass()
        #expect(store.readEntries(for: t.uri).map { $0.value["route"] } == [.object(Self.whole), .object(Self.whole)])
    }

    // MARK: Changed here

    /// What is read of a run follows its columns at once; its name doesn't
    /// matter.
    @Test func aColumnTurnedOn() async throws {
        await world.signInThenOffline()
        let t = running()
        var a = run("A", "2026-10-17")
        a.summary.calories = 712.3
        w.health.setWorkouts([a])
        await pass()
        _ = w.health.takeAsked()
        store.updateTracker(try #require(store.currentTracker(t.uri)), ["name": .set("Mornings")])
        await world.settle()
        #expect(w.health.takeAsked().isEmpty)
        let without = try #require(store.currentTracker(t.uri)?.value["fields"]?.arrayValue).filter { $0.objectValue?["key"] != "moving" }
        store.updateTracker(try #require(store.currentTracker(t.uri)), ["fields": .set(.array(without))])
        await world.settle()
        #expect(w.health.takeAsked() == ["workouts run 2026-10-01"] && !shown(t)[0].contains("moving"))
    }

    @Test func aRouteOnItsWay() async {
        await world.signInThenOffline()
        // It ended five minutes ago.
        let t = running(copiesFrom: "2026-10-17", routes: .public), a = run("A", "2026-10-18", "18:00", ended: "2026-10-18T19:15:00.000Z")
        w.health.setWorkouts([a])
        await pass()
        #expect(shown(t).count == 1 && world.queued.isEmpty)
        w.health.setWorkouts([a], routes: ["A": Self.line])
        world.clock.advance(seconds: 60)
        await pass()
        #expect(stored(t) == ["18: distance 10200000, moving 3000 +route"])
        // Another that has none is copied without, a while later.
        let b = run("B", "2026-10-18", "19:00", ended: "2026-10-18T19:20:00.000Z")
        w.health.setWorkouts([a, b], routes: ["A": Self.line])
        await pass()
        #expect(stored(t).count == 1)
        world.clock.advance(seconds: 15 * 60)
        await pass()
        #expect(stored(t).count == 2)
    }

    /// A private route and column: in the row's part, and nowhere else.
    @Test func whatIsPrivate() async throws {
        await world.signInThenOffline()
        let t = running(copiesFrom: "2026-10-17", routes: .private, private: ["moving"])
        w.health.setWorkouts([run("A", "2026-10-17")], routes: ["A": Self.whole])
        // Where it would go isn't known yet.
        world.spaces.update {
            $0.status = .checking
            $0.supported = false
        }
        await pass()
        #expect(world.queued.isEmpty && w.ledger.state.trackers.isEmpty && shown(t) == ["17: distance 10200000, moving 3000, hr 150 +route"])
        world.openSpaces()
        await pass()
        let entry = try #require(entryOps.first?.record), part = try #require(world.queued.first { $0.space != nil })
        #expect(PartsWorld.words(entry["fields"]) == ["distance 10200000"] && entry["route"] == nil && !LeakRule.namesSpace(entry))
        #expect(PartsWorld.words(part.record?["fields"]) == ["moving 3000"] && part.record?["route"] == .object(Self.whole) && part.origin == "health")
        #expect(shown(t) == ["17: distance 10200000, moving 3000, hr 150"] && world.messages.isEmpty)
    }

    /// Where spaces don't work, the private figure isn't copied, and nobody is
    /// told again what the sheet said. One left with no figure isn't either.
    @Test(arguments: [["moving"], ["moving", "distance"]] as [Set<String>])
    func privateAndNowhereToGo(_ hidden: Set<String>) async {
        await world.signInThenOffline()
        world.spaces.update {
            $0.status = .unsupported
            $0.supported = false
            $0.reason = .pds
        }
        let t = running(copiesFrom: "2026-10-17", routes: .private, private: hidden)
        w.health.setWorkouts([run("A", "2026-10-17")], routes: ["A": Self.whole])
        await pass()
        #expect(stored(t) == (hidden.count == 1 ? ["17: distance 10200000"] : []) && world.messages.isEmpty)
        #expect(world.queued.allSatisfy { $0.space == nil } && !w.health.takeAsked().contains { $0.hasPrefix("route") })
        #expect(shown(t).count == 1)
    }

    // MARK: Stopping (C-210)

    @Test func stopped() async {
        await world.signInThenOffline()
        let t = running(copiesFrom: "2026-10-16")
        // A row from a file, another phone's copy, and one of ours sent before.
        let file = run("file", "2026-10-02"), theirs = run("theirs", "2026-10-03")
        store.importWorkouts(t, [ImportWorld.read(rkey(file), "2026-10-02", [("distance", 1_000_000)])], now: world.clock.now())
        store.importWorkouts(t, [ImportWorld.read(rkey(theirs), "2026-10-03", [("distance", 2_000_000)])], now: world.clock.now())
        w.health.setWorkouts([run("A", "2026-10-17"), run("B", "2026-10-18")])
        await pass()
        let kept = store.entries(for: t.uri).first { $0.rkey == rkey(run("A", "2026-10-17")) }!
        store.editRow(t, entry: kept, note: .some("Rain"))
        #expect(entryOps.count == 4)

        store.applyHealth(HealthApply(choice: Self.choice, linkIn: .record, stopCopying: true), to: t.uri)
        // Ours alone is taken out; what was written on is the person's now.
        #expect(Set(entryOps.map(\.rkey)) == [rkey(file), rkey(theirs), rkey(run("A", "2026-10-17"))])
        #expect(w.ledger.entry(t.uri).copied == [rkey(run("A", "2026-10-17"))])
        await goOnline()
        await pass()
        #expect(stored(t).count == 3 && shown(t).count == 4, "the other is shown here again")
    }

    @Test func deletedWhenAsked() async {
        await world.signIn()
        let t = running(copiesFrom: "2026-10-16"), file = run("file", "2026-10-02")
        store.importWorkouts(t, [ImportWorld.read(rkey(file), "2026-10-02", [("distance", 1_000_000)])], now: world.clock.now())
        w.health.setWorkouts([run("A", "2026-10-17"), run("B", "2026-10-18")])
        await pass()
        await world.flush()
        #expect(stored(t).count == 3 && world.queued.isEmpty)
        store.applyHealth(HealthApply(choice: Self.choice, linkIn: .record, stopCopying: true, deleteCopied: true), to: t.uri)
        await world.flush()
        await pass()
        #expect(stored(t).count == 1 && shown(t).count == 3, "the file's row stays, and the runs are shown here")
        #expect(world.host.records(did: V.me, collection: "\(V.ns).entry").count == 1)
    }

    /// The person changes their mind on another device while copies wait here.
    @Test func theDrainAsksAgain() async {
        await world.signInThenOffline()
        world.openSpaces()
        let t = running(copiesFrom: "2026-10-16", private: ["moving"]), a = rkey(run("A", "2026-10-17"))
        w.health.setWorkouts([run("A", "2026-10-17")])
        await pass()
        #expect(world.queued.count == 2 && w.ledger.entry(t.uri).copied == [a])
        w.device.update(t.uri) { $0.receipt?.copy = nil }
        await goOnline()
        #expect(world.queued.isEmpty && world.host.records(did: V.me, collection: "\(V.ns).entry").isEmpty, "nor its private part")
        #expect(!world.services.calls.contains { $0.puts(.entryPart) } && w.ledger.entry(t.uri).copied.isEmpty)
        await pass()
        #expect(shown(t).count == 1 && stored(t).isEmpty)
    }

    /// Less is agreed to while a copy waits: what it holds goes no further than
    /// the tracker's settings say by the time it is sent.
    @Test(arguments: ["route off", "route private", "column private", "column off"])
    func narrowedWhileItWaited(_ change: String) async throws {
        await world.signInThenOffline()
        world.openSpaces()
        let t = running(copiesFrom: "2026-10-16", routes: .public)
        w.health.setWorkouts([run("A", "2026-10-17")], routes: ["A": Self.line])
        await pass()
        #expect(entryOps.first?.record?["route"] != nil && entryOps.first?.record?["fields"]?.arrayValue?.count == 2)
        let now = try #require(store.currentTracker(t.uri))
        switch change {
        case "route off": store.updateTracker(now, ["routes": .remove])
        case "route private":
            w.health.setWorkouts([run("A", "2026-10-17")], routes: ["A": Self.whole])
            store.updateTracker(now, ["routes": .set(["visibility": "private"])])
        default:
            let columns = (now.value["fields"]?.arrayValue ?? []).compactMap { column -> JSONValue? in
                guard var c = column.objectValue, c["key"] == "moving" else { return column }
                if change == "column off" { return nil }
                c["visibility"] = "private"
                return .object(c)
            }
            store.updateTracker(now, ["fields": .set(.array(columns))])
        }
        await goOnline()
        await pass()
        await world.flush()
        let sent = world.services.calls.filter { $0.puts(.entry) }.compactMap(\.record), last = try #require(sent.last)
        for record in sent {
            if change.hasPrefix("route") { #expect(record["route"] == nil) }
            if change.hasPrefix("column") { #expect(PartsWorld.words(record["fields"]) == ["distance 10200000"]) }
        }
        #expect(last["tracker"] == .string(t.uri) && world.queued.isEmpty && stored(t).count == 1)
    }

    @Test func noMoreHere() async {
        await world.signInThenOffline()
        let t = running(copiesFrom: "2026-10-17")
        w.health.setWorkouts([run("A", "2026-10-17"), run("B", "2026-10-16")])
        await pass()
        store.applyHealth(HealthApply(choice: nil, linkIn: .record), to: t.uri)
        #expect(w.ledger.state.trackers.isEmpty && w.overlay.heartRate.isEmpty && w.overlay.entriesByTracker.isEmpty)
    }
}
