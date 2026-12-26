// The past workouts someone ticked, over the store (docs/ios/port/
// 26-health-history.md §3.6, §5.3, §6.2): only those come in, each is one row,
// and none is copied that Apple Health doesn't have any more. How far back days
// and sessions go is in `HealthPastPassTests`.

import Foundation
import Testing
@testable import TrackerKit

@MainActor @Suite struct HealthPastPicksTests {
    typealias V = StoreVectors
    let w: HealthWorld
    let url = FileManager.default.temporaryDirectory.appendingPathComponent("picks-\(UUID().uuidString).json")
    var store: TrackerStore { w.store }
    var world: StoreWorld { w.world }

    static let line: JSONObject = ["polyline": "itjyH~lV_cB?", "trimmed": 500]
    static let choice = HealthChoice(preset: "workout-run", read: true, save: false, destination: .device, copyPast: false)

    init() { w = HealthWorld(overlay: url) }

    // MARK: Parts

    /// Running, linked on 1 October, on this device.
    func running(_ rkey: String = "running", picks: [HealthWorkout] = [], copying: Bool = false, pastFrom: String? = nil,
                 routes: RouteVisibility? = nil) -> RepoRecord {
        var value = ImportWorld.workout("Running", .run, routes: routes)
        value["share"] = nil
        let t = w.link(rkey, "workout", copiesFrom: copying ? "2026-10-18" : nil, pastFrom: pastFrom, value: value, collection: "dataset"), keys = Set(picks.map(key))
        w.device.update(t.uri) {
            $0.receipt?.copy?.scope = HealthCopyScope.of(tracker: t)
            guard !keys.isEmpty else { return }
            $0.picked = keys
            $0.receipt?.copy?.picked = keys
        }
        return t
    }

    /// So many days after 1 January 2020.
    static func after(_ days: Int) -> String { CheckinModel(cal: V.london).addDays("2020-01-01", Double(days)) ?? "" }

    func run(_ uuid: String, _ day: String, _ at: String = "07:00", km: Double = 10.2, hr: Double? = 150) -> HealthWorkout {
        let start = "\(day)T\(at):00.000Z"
        return HealthWorkout(uuid: uuid, sport: .run, startedAt: start, endedAt: ISOTime.string(ms: ImportWorld.ms(start) + 3_000_000),
                             summary: WorkoutSummary(sport: .run, sportNamed: true, distance: km * 1000, moving: 3000, hr: hr))
    }
    func key(_ r: HealthWorkout) -> String { HealthWorkouts.rkey(r, cal: V.london) ?? "" }

    func pass(_ w: HealthWorld? = nil) async {
        let w = w ?? self.w
        await w.store.reconcileRecentDays()
        await done(w)
    }

    func done(_ w: HealthWorld? = nil, _ sourceLocation: SourceLocation = #_sourceLocation) async {
        let w = w ?? self.w
        await w.world.settle()
        await w.world.settle(sourceLocation) { w.store.healthSession.past.task == nil && w.store.healthSession.passes.isEmpty }
        await w.world.settle()
    }

    func goOnline() {
        world.network.isOnline = true
        world.sync.set(online: true)
    }

    func bringIn(_ picks: [HealthWorkout], _ t: RepoRecord, consent: CopyConsent? = nil) {
        store.applyHealth(HealthApply(choice: Self.choice, linkIn: .record, keepsRecord: true, consent: consent, past: .workouts(Set(picks.map(key)))), to: t.uri)
    }

    /// "2020-05-05: distance 10200000, moving 3000, hr 150 +route past"
    static func words(_ rows: [RepoRecord]) -> [String] {
        rows.map { row in
            let route = row.value["route"] == nil ? "" : " +route", past = row.value["backfill"] == true ? " past" : ""
            return "\(row.value["date"]?.stringValue ?? "?"): \((PartsWorld.words(row.value["fields"]) ?? []).joined(separator: ", "))\(route)\(past)"
        }
    }
    func shown(_ t: RepoRecord, _ w: HealthWorld? = nil) -> [String] { Self.words((w ?? self.w).store.readEntries(for: t.uri)) }
    func stored(_ t: RepoRecord) -> [String] { Self.words(store.entries(for: t.uri)) }
    func days(_ rows: [String]) -> [String] { rows.map { String($0.prefix(10)) } }
    func picked(_ t: RepoRecord) -> Set<String>? { w.device.entry(t.uri)?.picked }
    func copy(_ t: RepoRecord) -> CopyConsent? { w.device.entry(t.uri)?.receipt?.copy }
    /// The past copies that wait.
    var queued: [String] { Self.words(world.queued.filter(\.isPastCopy).map { V.row("entry", $0.rkey, $0.record ?? [:]) }).sorted() }

    // MARK: Brought in

    @Test func onlyThose() async throws {
        await world.signInThenOffline()
        let a = run("A", "2020-05-05"), b = run("B", "2021-06-06"), c = run("C", "2022-07-07"), now = run("now", "2026-10-17")
        let t = running()
        w.health.setWorkouts([a, b, c, now])
        await pass()
        #expect(days(shown(t)) == ["2026-10-17"])
        // The list has the three, newest first.
        let list = try #require(await store.healthPastWorkouts(for: t))
        #expect(list.map(\.rkey) == [c, b, a].map(key) && list.allSatisfy(\.canTick))
        _ = w.health.takeAsked()
        bringIn([a, c], t)
        await done()
        #expect(days(shown(t)) == ["2020-05-05", "2022-07-07", "2026-10-17"] && world.queued.isEmpty)
        #expect(w.health.takeAsked().filter { $0 == "workouts run 2020-05-05" }.count == 1, "one question for all of them")
        #expect(store.healthStanding(t).past == HealthPastStanding(firstDay: "2026-10-01", picked: 2))
        // Read once.
        await pass()
        #expect(w.health.takeAsked() == ["workouts run 2026-10-01"] && shown(t).count == 3)
        // The step opens with the two, and one is unticked.
        #expect(await store.healthPast(Self.choice, for: t)?.was == .init(firstDay: "2020-05-05", picked: [key(a), key(c)]))
        bringIn([c], t)
        #expect(days(shown(t)) == ["2022-07-07", "2026-10-17"])
        // None of them.
        bringIn([], t)
        await done()
        #expect(days(shown(t)) == ["2026-10-17"] && picked(t) == nil && store.healthStanding(t).past == HealthPastStanding(firstDay: "2026-10-01"))
    }

    /// While they are read, one is unticked.
    @Test func untickedMeanwhile() async {
        await world.signInThenOffline()
        let a = run("A", "2020-05-05"), b = run("B", "2021-06-06"), t = running()
        w.health.setWorkouts([a, b])
        await pass()
        let gate = w.health.hold("workouts run 2020")
        bringIn([a, b], t)
        await world.settle { gate.isWaiting }
        #expect(store.healthStanding(t).past == HealthPastStanding(firstDay: "2026-10-01", left: 2, isBringingIn: true))
        bringIn([b], t)
        gate.open()
        await done()
        #expect(days(shown(t)) == ["2021-06-06"])
    }

    /// One that Apple Health doesn't give is asked for once while the app runs.
    @Test func oneThatDoesNotCome() async {
        await world.signInThenOffline()
        let a = run("A", "2020-05-05"), b = run("B", "2021-06-06"), t = running(picks: [a, b])
        w.health.setWorkouts([b])
        await pass()
        #expect(days(shown(t)) == ["2021-06-06"])
        _ = w.health.takeAsked()
        await pass()
        #expect(w.health.takeAsked() == ["workouts run 2026-10-01"])
        #expect(store.healthStanding(t).past?.isBringingIn == false && store.healthStanding(t).past?.picked == 1)
        #expect(picked(t) == [key(a), key(b)], "it may be a refusal")
    }

    @Test func fromTheFile() async {
        await world.signInThenOffline()
        let a = run("A", "2020-05-05"), t = running(picks: [a])
        w.health.setWorkouts([a])
        await pass()
        store.persist()
        store.persistNow()
        #expect(await w.overlay.persist())
        _ = w.health.takeAsked()
        w.isInFront = false
        let next = HealthWorld(w, overlay: url, launch: 1)
        next.world.network.isOnline = false
        await next.world.signIn()
        await pass(next)
        #expect(shown(t, next) == ["2020-05-05: distance 10200000, moving 3000, hr 150"])
        #expect(w.health.takeAsked() == ["workouts run 2026-10-01"], "it is here already")
    }

    /// A portion of fifty at a time, since each route is read by itself; without
    /// routes all of them at once.
    @Test(arguments: [true, false])
    func inPortions(_ withRoutes: Bool) async {
        await world.signInThenOffline()
        let runs = (0 ..< 120).map { i in run("r\(i)", Self.after(i)) }
        let t = running(picks: runs, routes: withRoutes ? .public : nil)
        w.health.setWorkouts(runs, routes: Dictionary(uniqueKeysWithValues: runs.map { ($0.uuid, Self.line) }))
        let gate = w.health.hold("route r69 ")
        await store.reconcileRecentDays()
        if withRoutes {
            // The newest fifty are here, the next are being read.
            await world.settle { gate.isWaiting }
            #expect(shown(t).count == 50 && days(shown(t)).first == Self.after(70) && shown(t).allSatisfy { $0.hasSuffix("+route") })
            #expect(store.healthStanding(t).past?.left == 70)
        }
        gate.open()
        await done()
        #expect(shown(t).count == 120 && shown(t).count { $0.hasSuffix("+route") } == (withRoutes ? 120 : 0))
        let asked = w.health.takeAsked()
        #expect(asked.count { $0.hasPrefix("workouts") } == 2 && asked.count { $0.hasPrefix("route") } == (withRoutes ? 120 : 0))
    }

    // MARK: Gone

    /// An rkey holds ten bits of the uuid, so one that is deleted fits another
    /// workout's row too: Apple Health says which of them it was.
    @Test func oneDeletedThere() async throws {
        await world.signInThenOffline()
        func bits(_ uuid: String) -> UInt32 { WorkoutRoute.hash32(HealthWorkouts.sourceID(uuid)) & 0x3ff }
        let twin = try #require((0 ..< 20_000).lazy.map { "twin\($0)" }.first { bits($0) == bits("A") })
        let a = run("A", "2020-05-05"), b = run(twin, "2021-06-06"), c = run("C", "2022-07-07"), t = running(picks: [a, b, c])
        w.health.setWorkouts([a, b, c])
        await pass()
        #expect(shown(t).count == 3)
        _ = w.health.takeAsked()
        w.health.setWorkouts([b, c])
        #expect(await store.healthChanged(["workout"], days: [], deleted: ["A"]))
        await done()
        #expect(days(shown(t)) == ["2021-06-06", "2022-07-07"] && picked(t) == [key(b), key(c)])
        #expect(w.health.takeAsked().filter { $0.contains("202") && !$0.contains("2026") }.sorted() == ["workouts run 2020-05-05", "workouts run 2021-06-06"])
        // Not known until the app is in front, and after a relaunch it still is.
        #expect(world.queued.isEmpty)
    }

    /// Deleted in the app, it stays away, and is listed as such.
    @Test func oneDeletedHere() async throws {
        await world.signInThenOffline()
        let a = run("A", "2020-05-05"), b = run("B", "2021-06-06"), t = running(picks: [a, b], copying: true)
        w.health.setWorkouts([a, b])
        goOnline()
        await pass()
        await world.flush()
        #expect(days(stored(t)) == ["2020-05-05", "2021-06-06"] && world.queued.isEmpty)
        store.deleteRow(t, entry: store.entries(for: t.uri)[0])
        await world.flush()
        world.services.forgetCalls()
        await pass()
        #expect(days(stored(t)) == ["2021-06-06"] && days(shown(t)) == ["2021-06-06"])
        let list = try #require(await store.healthPastWorkouts(for: t))
        #expect(list.map(\.standing) == [.here, .deletedHere])
        // Ticked, listed or agreed to again, it isn't made again.
        bringIn([a, b], t, consent: HealthPast.renewed(try #require(copy(t)), from: "", picked: [key(a), key(b)], confirmedAt: "2026-10-18T19:00:00.000Z"))
        await done()
        await world.flush()
        #expect(days(stored(t)) == ["2021-06-06"] && !world.services.landed.contains { $0.collection == "\(V.ns).entry" })
    }

    // MARK: One workout, one row

    @Test(arguments: ["a file", "by hand"])
    func oneThatIsTheirOwnAfterwards(_ how: String) async throws {
        await world.signInThenOffline()
        let a = run("A", "2020-05-05"), b = run("B", "2021-06-06"), t = running(picks: [a, b], copying: true)
        w.health.setWorkouts([a, b])
        store.holdHealthPast(t.uri)
        await pass()
        #expect(shown(t).count == 2 && queued.isEmpty)
        let cells = PartsWorld.cells([("distance", 10_190_000), ("moving", 3000)])
        if how == "a file" {
            #expect(store.importWorkouts(t, [ImportWorkout(rkey: WorkoutRoute.importRkey("gpx:1", startedAt: a.startedAt, cal: V.london), startedAt: a.startedAt,
                                                           endedAt: a.endedAt, fields: cells.map { .object($0.raw) })]).ok)
        } else {
            #expect(store.addRow(t, fields: cells, date: "2020-05-05").ok)
        }
        // At once, with the heart rate Apple Health has beside it.
        #expect(shown(t).count == 2 && shown(t)[0].hasPrefix("2020-05-05: distance 10190000, moving 3000, hr 150"))
        store.releaseHealthPast(t.uri)
        await done()
        #expect(queued == ["2021-06-06: distance 10200000, moving 3000 past"] && days(stored(t)) == ["2020-05-05", "2021-06-06"])
        #expect(shown(t).count == 2)
        #expect(try #require(await store.healthPastWorkouts(for: t)).map(\.standing) == [.offered, .here])
    }

    // MARK: The tracker changes

    @Test func aColumnTurnedOn() async {
        await world.signInThenOffline()
        let a = run("A", "2020-05-05"), t = running(picks: [a])
        let columns = t.value["fields"]?.arrayValue ?? []
        store.updateTracker(t, ["fields": .set(.array(columns.filter { $0.objectValue?["key"] != "hr" }))])
        w.health.setWorkouts([a, run("now", "2026-10-17")])
        await pass()
        #expect(shown(t) == ["2020-05-05: distance 10200000, moving 3000", "2026-10-17: distance 10200000, moving 3000"])
        store.updateTracker(t, ["fields": .set(.array(columns))])
        await done()
        #expect(shown(t) == ["2020-05-05: distance 10200000, moving 3000, hr 150", "2026-10-17: distance 10200000, moving 3000, hr 150"])
        #expect(picked(t) == [key(a)])
    }

    @Test func anotherSport() async {
        await world.signInThenOffline()
        let a = run("A", "2020-05-05"), t = running(picks: [a], copying: true)
        w.health.setWorkouts([a])
        store.holdHealthPast(t.uri)
        await pass()
        #expect(shown(t).count == 1)
        store.updateTracker(t, ["sport": .set("ride")])
        store.releaseHealthPast(t.uri)
        await done()
        #expect(shown(t).isEmpty && picked(t) == nil && copy(t)?.picked == nil && world.queued.filter(\.isPastCopy).isEmpty)
    }

    // MARK: Copied

    @Test func copiedInLots() async throws {
        await world.signInThenOffline()
        let runs = (0 ..< 70).map { i in run("r\(i)", Self.after(i)) } + [run("same", Self.after(20), "18:00")]
        let t = running(picks: runs, copying: true)
        w.health.setWorkouts(runs + [run("other", "2019-01-01")])
        await pass()
        // Fifty, and the other one of the last one's day.
        #expect(queued.count == 51 && queued.allSatisfy { $0.hasSuffix(" past") && !$0.contains("hr") } && world.sync.pending == 0)
        #expect(stored(t).count == 51 && shown(t).count == 71 && shown(t).allSatisfy { $0.contains("hr 150") })
        #expect(store.healthStanding(t).past == HealthPastStanding(firstDay: "2026-10-01", picked: 71, isCopying: true, left: 71))
        let last = runs[69], op = try #require(world.queued.first { $0.rkey == key(last) })
        let record: JSONObject = [
            "$type": "to.atpota.tracker.entry", "tracker": .string(t.uri), "trackerKind": "dataset", "date": "2020-03-10",
            "startedAt": .string(last.startedAt), "endedAt": .string(last.endedAt ?? ""), "createdAt": .string(last.startedAt),
            "fields": .array([["key": "distance", "value": 10_200_000], ["key": "moving", "value": 3000]]),
            "visibility": "unlisted", "auto": true, "backfill": true,
        ]
        #expect(op.record == record)
        goOnline()
        store.continueHealthPast()
        await world.settle { stored(t).count == 71 && queued.isEmpty }
        await done()
        #expect(shown(t).count == 71 && shown(t).allSatisfy { $0.contains("hr 150") }, "its heart rate is beside it here")
        #expect(world.host.records(did: V.me, collection: "\(V.ns).entry").count == 71)
        #expect(store.healthStanding(t).past == HealthPastStanding(firstDay: "2026-10-01", picked: 71))
        #expect(copy(t)?.pastCopiedAt != nil && Set(w.ledger.entry(t.uri).copied) == Set(runs.map(key)))
    }

    /// Shown, and then deleted in Apple Health before its lot is made.
    @Test func goneBeforeItsLot() async {
        await world.signInThenOffline()
        let a = run("A", "2020-05-05"), b = run("B", "2021-06-06"), t = running(picks: [a, b], copying: true)
        w.health.setWorkouts([a, b])
        store.holdHealthPast(t.uri)
        await pass()
        w.health.setWorkouts([b])
        store.releaseHealthPast(t.uri)
        await done()
        #expect(days(queued) == ["2021-06-06"] && days(shown(t)) == ["2021-06-06"] && picked(t) == [key(b)] && copy(t)?.picked == [key(b)])
    }

    /// None comes back: refused since, or all deleted.
    @Test func anEmptyAnswer() async {
        await world.signInThenOffline()
        let a = run("A", "2020-05-05"), t = running(picks: [a], copying: true)
        w.health.setWorkouts([a])
        store.holdHealthPast(t.uri)
        await pass()
        w.health.setWorkouts([])
        store.releaseHealthPast(t.uri)
        await done()
        #expect(queued.isEmpty && days(shown(t)) == ["2020-05-05"] && picked(t) == [key(a)], "it may be a refusal")
        // It is known to share workouts still.
        w.health.setWorkouts([run("now", "2026-10-17")])
        await pass()
        #expect(queued.isEmpty && days(shown(t)) == ["2026-10-17"] && picked(t) == nil)
    }

    /// Those of its window were deleted in Apple Health, which gives earlier
    /// ones: there is nothing left to copy, and it says so no more.
    @Test func anEmptyWindow() async {
        await world.signInThenOffline()
        let t = running(copying: true, pastFrom: "2026-10-01")
        await pass()
        #expect(copy(t)?.pastCopiedAt == nil && store.healthStanding(t).past?.isCopying == true, "it may have been refused")
        w.health.setWorkouts([run("A", "2020-05-05")])
        await pass()
        #expect(copy(t)?.pastCopiedAt != nil && store.healthStanding(t).past?.isCopying == false && shown(t).isEmpty)
    }

    /// A route goes only where the tracker's go now, and one deleted in the Health
    /// app since it was shown doesn't go at all.
    @Test func itsRoute() async throws {
        await world.signInThenOffline()
        let a = run("A", "2020-05-05"), b = run("B", "2021-06-06"), t = running(picks: [a, b], copying: true, routes: .public)
        w.health.setWorkouts([a, b], routes: ["A": Self.line, "B": Self.line])
        store.holdHealthPast(t.uri)
        await pass()
        #expect(shown(t).allSatisfy { $0.hasSuffix(" +route") })
        w.health.setWorkouts([a, b], routes: ["B": Self.line])
        store.releaseHealthPast(t.uri)
        await done()
        #expect(queued == ["2020-05-05: distance 10200000, moving 3000 past", "2021-06-06: distance 10200000, moving 3000 +route past"])
    }

    /// Unticked while its copy waits: it isn't made.
    @Test func untickedWhileItWaits() async {
        await world.signInThenOffline()
        let a = run("A", "2020-05-05"), b = run("B", "2021-06-06"), t = running(picks: [a, b], copying: true)
        w.health.setWorkouts([a, b])
        await pass()
        #expect(queued.count == 2)
        bringIn([b], t)
        #expect(days(queued) == ["2021-06-06"] && days(shown(t)) == ["2021-06-06"] && picked(t) == [key(b)] && copy(t)?.picked == [key(b)])
        #expect(!w.ledger.entry(t.uri).copied.contains(key(a)), "it can be ticked again")
        bringIn([a, b], t)
        await done()
        #expect(days(shown(t)) == ["2020-05-05", "2021-06-06"] && days(queued) == ["2021-06-06"], "shown here, and agreed to no more")
    }

    /// "Stop copying earlier workouts": what is here stays here, from before its
    /// window too, and the tick with it.
    @Test func stopped() async throws {
        await world.signInThenOffline()
        let a = run("A", "2020-05-05"), early = run("early", "2026-09-10"), t = running(picks: [a], copying: true, pastFrom: "2026-09-01")
        w.health.setWorkouts([a, early])
        store.holdHealthPast(t.uri)
        await pass()
        #expect(days(shown(t)) == ["2020-05-05", "2026-09-10"])
        store.stopHealthPast(t.uri)
        store.releaseHealthPast(t.uri)
        await done()
        #expect(days(shown(t)) == ["2020-05-05", "2026-09-10"] && queued.isEmpty && picked(t) == [key(a), key(early)])
        #expect(copy(t)?.picked == nil && copy(t)?.copyPast == false && store.healthStanding(t).past?.isCopying == false)
        // The box offers both again.
        let step = try #require(await store.healthPast(Self.choice, for: t))
        #expect(step.was?.picked == [key(a), key(early)] && step.was?.stored.isEmpty == true)
    }

    /// "Stop copying": what is shown stays as far back as it went, the copies
    /// taken back too.
    @Test(arguments: [false, true])
    func copyingTurnedOff(_ deleted: Bool) async {
        await world.signInThenOffline()
        let a = run("A", "2020-05-05"), early = run("early", "2026-09-10"), t = running(picks: [a], copying: true, pastFrom: "2026-09-01")
        w.health.setWorkouts([a, early, run("before", "2026-08-31")])
        goOnline()
        await pass()
        await world.flush()
        #expect(stored(t).count == 2 && world.queued.isEmpty)
        #expect(store.healthStanding(t).pastCopies == HealthPastCopies(firstDay: "2020-05-05", count: 2))
        store.applyHealth(HealthApply(choice: Self.choice, linkIn: .record, stopCopying: true, deleteCopied: deleted), to: t.uri)
        await done()
        await world.flush()
        #expect(days(shown(t)) == ["2020-05-05", "2026-09-10"] && stored(t).count == (deleted ? 0 : 2) && copy(t) == nil)
        #expect(world.host.records(did: V.me, collection: "\(V.ns).entry").count == (deleted ? 0 : 2))
    }

    // MARK: The view

    private func place(_ rows: [RepoRecord]?) -> Int { (rows ?? []).withUnsafeBufferPointer { Int(bitPattern: $0.baseAddress) } }

    /// What Apple Health says of a row that is stored may change by itself.
    @Test func remadeForAHeartRate() async {
        await world.signInThenOffline()
        let t = running(copying: true)
        w.health.setWorkouts([run("A", "2026-10-18")])
        await pass()
        #expect(shown(t) == ["2026-10-18: distance 10200000, moving 3000, hr 150"] && stored(t) == ["2026-10-18: distance 10200000, moving 3000"])
        let before = place(store.effectiveEntriesByTracker[t.uri])
        #expect(place(store.effectiveEntriesByTracker[t.uri]) == before)
        w.overlay.changeWorkouts(t.uri, heartRate: [store.entries(for: t.uri)[0].rkey: [["key": "hr", "value": 151]]])
        #expect(shown(t) == ["2026-10-18: distance 10200000, moving 3000, hr 151"])
    }

    /// One tracker reads a sport: when it stops, the other does.
    @Test func remadeForAnotherReader() async throws {
        await world.signInThenOffline()
        let first = running(), second = running("again"), a = run("A", "2026-10-17")
        w.health.setWorkouts([a])
        await pass()
        let reader = [first, second].first { shown($0).count == 1 }, waits = [first, second].first { shown($0).isEmpty }
        let one = try #require(reader), two = try #require(waits)
        store.updateTracker(one, ["archivedAt": .set("2026-10-18T19:00:00.000Z")])
        await pass()
        #expect(shown(one).isEmpty && days(shown(two)) == ["2026-10-17"])
        store.updateTracker(one, ["archivedAt": .remove])
        #expect(days(shown(one)) == ["2026-10-17"] && shown(two).isEmpty)
        await done()
    }
}
