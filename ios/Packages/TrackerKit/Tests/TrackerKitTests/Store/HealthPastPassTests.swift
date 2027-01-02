// How far back Apple Health fills a tracker in, over the store (docs/ios/port/
// 26-health-history.md §3.5, §5.3, §6.2): the past read a year at a time and
// only shown, copied fifty at a time from what is read again, and nothing of it
// lost, doubled or brought back. The picked workouts are in
// `HealthPastPicksTests`, the queue in `HealthPastDrainTests`.

import Foundation
import Testing
@testable import TrackerKit

@MainActor @Suite struct HealthPastPassTests {
    typealias V = StoreVectors
    let w: HealthWorld
    /// The overlay's file, for a relaunch.
    let url = FileManager.default.temporaryDirectory.appendingPathComponent("past-\(UUID().uuidString).json")
    var store: TrackerStore { w.store }
    var world: StoreWorld { w.world }

    static let today = HealthWorld.today
    static let stepsChoice = HealthChoice(preset: "steps", read: true, save: false, destination: .device, copyPast: false)

    init() { w = HealthWorld(overlay: url) }

    // MARK: Parts

    /// Steps, or another type, with a range of its own.
    func link(_ rkey: String = "steps", _ metric: String = "steps", _ direction: HealthLinkDirection = .read, _ history: HealthHistory? = .all,
              copiesFrom from: String? = nil, pastFrom: String? = nil, value: JSONObject = [:], collection: String = "number") -> RepoRecord {
        let tracker = w.link(rkey, metric, direction, copiesFrom: from, pastFrom: pastFrom, value: value, collection: collection)
        w.device.update(tracker.uri) { $0.history = history }
        return tracker
    }

    func pass(_ w: HealthWorld? = nil) async {
        let w = w ?? self.w
        await w.store.reconcileRecentDays()
        await done(w)
    }

    /// Until the job has nothing left that it can do.
    func done(_ w: HealthWorld? = nil, _ sourceLocation: SourceLocation = #_sourceLocation) async {
        let w = w ?? self.w
        await w.world.settle()
        await w.world.settle(sourceLocation) { w.store.healthSession.past.task == nil && w.store.healthSession.passes.isEmpty }
        await w.world.settle()
    }

    func goOnline(_ w: HealthWorld? = nil) {
        let world = (w ?? self.w).world
        world.network.isOnline = true
        world.sync.set(online: true)
    }

    /// "2021-05-05 = 7", with " past" on a past copy.
    static func words(_ rows: [RepoRecord]) -> [String] {
        rows.map { "\($0.value["date"]?.stringValue ?? "?") = \($0.entry.value ?? -1)\($0.value["backfill"] == true ? " past" : "")" }
    }
    func shown(_ t: RepoRecord, _ w: HealthWorld? = nil) -> [String] { Self.words((w ?? self.w).store.readEntries(for: t.uri)) }
    func stored(_ t: RepoRecord, _ w: HealthWorld? = nil) -> [String] { Self.words((w ?? self.w).store.entries(for: t.uri)) }
    func queued(_ t: RepoRecord, _ w: HealthWorld? = nil) -> [String] {
        (w ?? self.w).world.queued.compactMap { op in
            guard op.type == .put, let record = op.record, record["tracker"] == .string(t.uri) else { return nil }
            return Self.words([V.row("entry", op.rkey, record)])[0]
        }.sorted()
    }
    /// The entries the host took, in order: "2026-10-17 = 3 past".
    var landed: [String] {
        world.services.landed.filter { $0.collection == "\(V.ns).entry" }.map { call in
            call.record.map { Self.words([V.row("entry", call.rkey ?? "", $0)])[0] } ?? "-"
        }
    }
    func copy(_ t: RepoRecord, _ w: HealthWorld? = nil) -> CopyConsent? { (w ?? self.w).device.entry(t.uri)?.receipt?.copy }

    static func day(_ offset: Int) -> String { CheckinModel(cal: V.london).addDays(today, Double(offset)) ?? today }

    /// The same app, opened again on this phone.
    func relaunch(_ launch: Int = 1) async -> HealthWorld {
        let isOnline = world.network.isOnline
        store.persist()
        store.persistNow()
        #expect(await w.overlay.persist())
        // The one before does no more.
        w.isInFront = false
        world.network.isOnline = false
        let next = HealthWorld(w, overlay: url, launch: launch)
        next.world.network.isOnline = isOnline
        next.world.sync.set(online: isOnline)
        await next.world.signIn()
        await next.store.reconcileRecentDays()
        return next
    }

    /// Settles the range on the "How far back?" step of a linked tracker.
    func setRange(_ history: HealthHistory, _ t: RepoRecord, consent: CopyConsent? = nil) {
        store.applyHealth(HealthApply(choice: Self.stepsChoice, linkIn: .record, keepsRecord: true, consent: consent, past: .days(history)), to: t.uri)
    }

    // MARK: Read a year at a time

    @Test func everythingOverTenYears() async {
        await world.signInThenOffline()
        let steps = link()
        w.health.set("steps", ["2016-12-01": 1, "2018-06-05": 2, "2021-05-05": 3, "2026-10-01": 4, Self.today: 5])
        let gate = w.health.hold("days steps 2024-10-19")
        await store.reconcileRecentDays()
        await world.settle { gate.isWaiting }
        #expect(w.overlay.readFrom[steps.uri] == "2025-10-19" && shown(steps) == ["2026-10-01 = 4", "2026-10-18 = 5"])
        #expect(store.healthStanding(steps).past == HealthPastStanding(firstDay: HealthHistory.dawn, isAll: true, isReading: true))
        // One that comes in between two of them is served.
        w.health.set("steps", Self.today, 50)
        let wake = Task { await store.healthChanged(["steps"], days: [Self.today]) }
        await world.settle()
        gate.open()
        #expect(await wake.value)
        await done()

        let asked = w.health.takeAsked()
        #expect(asked.prefix(4) == ["days steps 2026-10-12 7", "days steps 2025-10-19 365", "days steps 2024-10-19 365", "days steps 2026-10-18 1"])
        let slices = asked.filter { $0.hasSuffix(" 365") }
        #expect(slices.count == 10 && asked.count == 12 && slices == slices.sorted().reversed(), "newest first, each a year")
        #expect(shown(steps) == ["2016-12-01 = 1", "2018-06-05 = 2", "2021-05-05 = 3", "2026-10-01 = 4", "2026-10-18 = 50"])
        // Before the first day there is nothing to ask for.
        #expect(w.overlay.readFrom[steps.uri] == HealthHistory.dawn && world.queued.isEmpty)
        #expect(store.healthStanding(steps).past == HealthPastStanding(firstDay: HealthHistory.dawn, isAll: true))
        // Once, and again for each year with nothing in it: it may have been
        // refused since.
        #expect(w.health.takeAskedFirst() == Array(repeating: "first steps", count: 7))
        await pass()
        #expect(w.health.takeAsked() == ["days steps 2026-10-12 7"])
    }

    /// Sessions are one question for each year, with an end.
    @Test func sessionsOfTheYears() async {
        await world.signInThenOffline()
        let sit = link("sit", "mindfulSession", value: ["inputMethod": "clock"], collection: "time")
        w.health.setEvents("mindfulSession", ["2023-01-05", "2025-03-04", "2026-10-02", "2026-10-17"].map { session(sit, $0, $0, 600) })
        await pass()
        #expect(shown(sit).count == 4)
        #expect(w.health.takeAsked() == [
            "events mindfulSession 2026-10-12", "events mindfulSession 2025-10-19", "events mindfulSession 2024-10-19 to 2025-10-19",
            "events mindfulSession 2023-10-20 to 2024-10-19", "events mindfulSession 2022-10-20 to 2023-10-20",
        ])
        await pass()
        #expect(w.health.takeAsked() == ["events mindfulSession 2026-10-12"])
        // One deleted says only its uuid, however old it is.
        w.health.setEvents("mindfulSession", ["2023-01-05", "2026-10-02", "2026-10-17"].map { session(sit, $0, $0, 600) })
        #expect(await store.healthChanged(["mindfulSession"], days: [], deleted: ["2025-03-04"]))
        await done()
        #expect(shown(sit).count == 3 && !shown(sit).contains { $0.hasPrefix("2025") })
    }

    func session(_ t: RepoRecord, _ day: String, _ uuid: String, _ seconds: Int, at: String = "08:00") -> AutoEntryDiff.Derived {
        AutoEntryDiff.Derived(rkey: HealthDerivation.eventRkey(trackerURI: t.uri, uuid: uuid), date: day, fields: [
            "value": .int(seconds), "startedAt": .string("\(day)T\(at):00.000Z"), "endedAt": .string("\(day)T\(at):30.000Z"),
        ])
    }

    /// Apple Health never says that it was refused: until it gives a first day,
    /// nothing counts as read.
    @Test func noFirstDay() async {
        await world.signInThenOffline()
        let steps = link()
        w.health.set("steps", ["2021-05-05": 3, "2026-10-01": 4])
        w.health.setUntold(["steps"])
        await pass()
        #expect(w.overlay.readFrom[steps.uri] == nil && w.health.takeAsked() == ["days steps 2026-10-12 7"])
        #expect(store.healthStanding(steps).past?.isReading == false)
        // Allowed later, in Settings.
        w.health.setUntold([])
        await pass()
        #expect(shown(steps) == ["2021-05-05 = 3", "2026-10-01 = 4"] && w.overlay.readFrom[steps.uri] == HealthHistory.dawn)
    }

    /// What this app saved there itself is no first day.
    @Test func onlyItsOwnSamples() async {
        await world.signInThenOffline()
        let water = link("water", "water", .both, .from("2025-10-19"))
        #expect(store.logNumber(water, value: 5).ok)
        await done()
        await pass()
        #expect(w.health.saved(for: water.uri) == ["2026-10-18 = 5"] && shown(water) == ["2026-10-18 = 5"])
        #expect(w.overlay.readFrom[water.uri] == nil)
        w.health.set("water", "2026-02-01", 9)
        await pass()
        #expect(shown(water) == ["2026-02-01 = 9", "2026-10-18 = 5"] && w.overlay.readFrom[water.uri] == "2025-10-19")
    }

    /// Settings › Privacy limits what is shared, and then doesn't (S6).
    @Test func aLimitThatMovesBack() async {
        await world.signInThenOffline()
        let steps = link("steps", "steps", .read, .from("2025-10-19"))
        w.health.set("steps", ["2026-02-01": 1, "2026-10-01": 4])
        w.health.setLimit("steps", "2026-09-21")
        await pass()
        #expect(shown(steps) == ["2026-10-01 = 4"] && w.overlay.readFrom[steps.uri] == "2026-09-21")
        #expect(store.healthStanding(steps).past == HealthPastStanding(firstDay: "2026-09-21", isCut: true))
        _ = w.health.takeAsked()
        w.health.setLimit("steps", nil)
        await pass()
        #expect(w.health.takeAsked() == ["days steps 2026-10-12 7", "days steps 2025-10-19 337"])
        #expect(shown(steps) == ["2026-02-01 = 1", "2026-10-01 = 4"])
        #expect(store.healthStanding(steps).past == HealthPastStanding(firstDay: "2025-10-19"))
    }

    // MARK: A sample from long ago

    @Test func oneFiveYearsOld() async throws {
        await world.signInThenOffline()
        let steps = link(), recent = link("recent", "steps", .read, .from(Self.today))
        w.health.set("steps", ["2019-01-01": 1, Self.today: 5])
        await pass()
        #expect(w.overlay.readFrom[steps.uri] == HealthHistory.dawn)
        _ = w.health.takeAsked()

        w.isInFront = false
        w.health.set("steps", "2021-05-05", 7)
        #expect(await store.healthChanged(["steps"], days: ["2021-05-05"]))
        await done()
        #expect(w.health.takeAsked().isEmpty && !shown(steps).contains("2021-05-05 = 7"), "read when it is next in front")
        #expect(w.overlay.readFrom[steps.uri] == "2021-05-06")

        // From the file, as after a relaunch.
        let next = HealthWorld(w, overlay: url, launch: 1)
        #expect(next.overlay.readFrom[steps.uri] == "2021-05-06")
        await next.world.signIn()
        await done(next)
        #expect(shown(steps, next) == ["2019-01-01 = 1", "2021-05-05 = 7", "2026-10-18 = 5"])
        #expect(shown(recent, next) == ["2026-10-18 = 5"])
        #expect(w.health.takeAsked().filter { $0.hasSuffix(" 365") }.first == "days steps 2020-05-06 365")
    }

    @Test func fromToday() async {
        await world.signInThenOffline()
        let water = link("water", "water", .both, .from(Self.today))
        w.health.set("water", ["2026-09-10": 3, "2026-10-17": 4, Self.today: 5])
        await pass()
        #expect(shown(water) == ["2026-10-18 = 5"])
        #expect(await store.healthChanged(["water"], days: ["2026-09-10", "2026-10-17"]))
        await done()
        #expect(shown(water) == ["2026-10-18 = 5"], "a wake that names a day before it")

        // What someone types there is their own log, whatever the range.
        #expect(store.logNumber(water, value: 9, date: "2026-09-12").ok)
        await done()
        #expect(shown(water) == ["2026-09-12 = 9", "2026-10-18 = 5"] && w.health.saved(for: water.uri) == ["2026-09-12 = 9"])
        w.health.set("water", "2026-09-12", 1)
        #expect(await store.healthChanged(["water"], days: ["2026-09-12"]))
        await done()
        #expect(shown(water) == ["2026-09-12 = 10", "2026-10-18 = 5"])
        // A step that opens now doesn't count it as one that would leave.
        let choice = HealthChoice(preset: "water", read: true, save: true, destination: .device, copyPast: false)
        #expect(await store.healthPast(choice, for: water)?.was == .init(firstDay: Self.today))
    }

    // MARK: Read for something else

    @Test(arguments: ["here", "by a load"])
    func aUnitChanged(_ how: String) async {
        await world.signInThenOffline()
        let water = link("water", "water", .both, .from("2025-10-19"))
        w.health.set("water", ["2026-02-01": 1, "2026-10-01": 4, Self.today: 5])
        #expect(store.logNumber(water, value: 7, date: "2024-03-03").ok)
        await done()
        await pass()
        #expect(shown(water) == ["2024-03-03 = 7", "2026-02-01 = 1", "2026-10-01 = 4", "2026-10-18 = 5"])

        if how == "here" {
            store.updateTracker(water, ["scale": .set(1)])
        } else {
            var record = water.value
            record["scale"] = 1
            world.host.put(record, did: V.me, collection: water.collection, rkey: water.rkey)
            goOnline()
            await store.load()
        }
        await done()
        // Every day again, the typed one from before the range too.
        #expect(shown(water) == ["2024-03-03 = 70", "2026-02-01 = 10", "2026-10-01 = 40", "2026-10-18 = 50"])
        #expect(w.overlay.readFrom[water.uri] == "2025-10-19" && stored(water).isEmpty)
    }

    /// While a lot is read again before it is copied.
    @Test func nothingIsCopiedInTheOldUnit() async {
        await world.signInThenOffline()
        let steps = link("steps", "steps", .read, .from("2025-10-19"), copiesFrom: Self.today, pastFrom: "2026-09-01")
        w.health.set("steps", ["2026-09-05": 1, "2026-10-01": 4])
        let gate = w.health.hold("days steps 2026-09-05 2")
        await store.reconcileRecentDays()
        await world.settle { gate.isWaiting }
        store.updateTracker(steps, ["scale": .set(1)])
        gate.open()
        await done()
        #expect(queued(steps) == ["2026-09-05 = 10 past", "2026-10-01 = 40 past"] && shown(steps).count == 2)
    }

    // MARK: Deleted here, or there

    /// A copy someone deleted in the app stays deleted, whatever is read or
    /// agreed to afterwards; and one Apple Health doesn't give now stays.
    @Test(arguments: ["a slice", "the update", "a new range", "a renewed agreement", "a wider one"])
    func neitherBroughtBackNorTakenOut(_ what: String) async throws {
        await world.signInThenOffline()
        let steps = link("steps", "steps", .read, .from("2025-10-19"), copiesFrom: Self.today, pastFrom: "2026-09-01")
        w.health.set("steps", ["2024-05-05": 1, "2026-09-05": 2, "2026-09-20": 3, "2026-10-01": 4])
        goOnline()
        await pass()
        #expect(stored(steps) == ["2026-09-05 = 2 past", "2026-09-20 = 3 past", "2026-10-01 = 4 past"])
        let agreed = try #require(copy(steps))
        #expect(agreed.pastCopiedAt != nil && agreed.pastDone == "2026-09-05")

        store.deleteEntry(steps, deterministicEntryRkey(trackerUri: steps.uri, date: "2026-09-20"))
        w.health.set("steps", "2026-10-01", nil)
        await world.flush()
        world.services.forgetCalls()
        let kept = ["2026-09-05 = 2 past", "2026-10-01 = 4 past"]
        #expect(stored(steps) == kept)
        switch what {
        case "a slice": w.overlay.setReadFrom(steps.uri, "2026-10-12")
        case "the update": w.overlay.forget(trackerURI: steps.uri)
        case "a new range": setRange(.all, steps)
        case "a renewed agreement":
            setRange(.all, steps, consent: HealthPast.renewed(agreed, from: "2024-05-05", picked: [], confirmedAt: "2026-10-18T19:00:00.000Z"))
        default:
            setRange(.from("2026-01-01"), steps, consent: HealthPast.renewed(agreed, from: "2026-01-01", picked: [], confirmedAt: "2026-10-18T19:00:00.000Z"))
        }
        await pass()
        await world.flush()
        #expect(world.queued.isEmpty)
        #expect(stored(steps) == (what == "a renewed agreement" ? ["2024-05-05 = 1 past"] : []) + kept)
        #expect(landed == (what == "a renewed agreement" ? ["2024-05-05 = 1 past"] : []))
        // The figure of the deleted one is Apple Health's, and shows here alone.
        #expect(shown(steps).contains("2026-09-20 = 3"))
    }

    @Test func aFigureDeletedBeforeItsLot() async {
        await world.signInThenOffline()
        let steps = link("steps", "steps", .read, .from("2025-10-19"), copiesFrom: Self.today, pastFrom: "2026-09-01")
        w.health.set("steps", ["2026-09-05": 2, "2026-09-20": 3, Self.today: 5])
        store.holdHealthPast(steps.uri)
        await pass()
        #expect(shown(steps).count == 3 && queued(steps) == ["2026-10-18 = 5"])
        w.health.set("steps", "2026-09-05", nil)
        store.releaseHealthPast(steps.uri)
        await done()
        #expect(queued(steps) == ["2026-09-20 = 3 past", "2026-10-18 = 5"] && shown(steps) == ["2026-09-20 = 3", "2026-10-18 = 5"])
    }

    /// The last of them too, while Apple Health still shares the type.
    @Test func theLastOneDeletedBeforeItsLot() async {
        await world.signInThenOffline()
        let steps = link("steps", "steps", .read, .from("2025-10-19"), copiesFrom: Self.today, pastFrom: "2026-09-01")
        w.health.set("steps", ["2026-09-05": 2, Self.today: 5])
        store.holdHealthPast(steps.uri)
        await pass()
        w.health.set("steps", "2026-09-05", nil)
        store.releaseHealthPast(steps.uri)
        await done()
        #expect(queued(steps) == ["2026-10-18 = 5"] && shown(steps) == ["2026-10-18 = 5"])
        #expect(copy(steps)?.pastCopiedAt != nil, "there is nothing left")
    }

    /// A screen asks how many are left each time it is drawn: they are counted
    /// once, and again for all that they are counted from.
    @Test func whatIsLeftIsCountedOnce() async throws {
        await world.signInThenOffline()
        let steps = link("steps", "steps", .read, .from("2025-10-19"), copiesFrom: Self.today, pastFrom: "2026-09-01")
        w.health.set("steps", ["2026-08-31": 1, "2026-09-05": 2, "2026-09-20": 3, "2026-09-21": 4, Self.today: 5])
        store.holdHealthPast(steps.uri)
        await pass()
        func left() throws -> Int {
            let linked = try #require(store.healthLinked(steps)), agreed = try #require(copy(steps))
            let count = store.countPastToCopy(linked, agreed)
            #expect(count == store.pastToCopy(linked, agreed, limit: .max).count && store.lastHealthView?.toCopy[steps.uri] == count)
            #expect(store.healthStanding(steps).past?.left == count)
            return count
        }
        #expect(try left() == 3)
        store.lastHealthView?.toCopy[steps.uri] = 40
        #expect(store.healthStanding(steps).past?.left == 40, "it is kept")
        // Read again, one of them is gone.
        w.health.set("steps", "2026-09-05", nil)
        await store.healthChanged(["steps"], days: ["2026-09-05"])
        #expect(try left() == 2)
        // The person's own, on one of the days.
        w.entry(steps, "2026-09-20", 9)
        #expect(try left() == 1)
        w.device.update(steps.uri) { $0.receipt?.copy?.pastFrom = "2026-08-01" }
        #expect(try left() == 2)
        w.device.update(steps.uri) { $0.limitedFrom = "2026-09-21" }
        #expect(try left() == 1)
    }

    /// An empty answer may be a refusal.
    @Test func anEmptyAnswerWithoutAFirstDay() async {
        await world.signInThenOffline()
        let steps = link("steps", "steps", .read, .from("2025-10-19"), copiesFrom: Self.today, pastFrom: "2026-09-01")
        w.health.set("steps", ["2026-09-05": 2, "2026-09-20": 3, Self.today: 5])
        store.holdHealthPast(steps.uri)
        await pass()
        let before = shown(steps)
        w.health.set("steps", [:])
        w.health.setUntold(["steps"])
        store.releaseHealthPast(steps.uri)
        await done()
        #expect(queued(steps) == ["2026-10-18 = 5"] && shown(steps) == before)
        #expect(copy(steps)?.pastCopiedAt == nil && copy(steps)?.pastDone == nil)
    }

    // MARK: Changed

    @Test func narrowed() async throws {
        await world.signInThenOffline()
        let steps = link("steps", "steps", .read, .from("2025-10-19"), copiesFrom: Self.today, pastFrom: "2026-01-01")
        w.health.set("steps", Dictionary(uniqueKeysWithValues: (10 ... 100).map { (Self.day(-$0), Double($0)) }).merging([Self.today: 5]) { a, _ in a })
        await pass()
        // The newest fifty wait; those of them already sent stay.
        #expect(world.queued.count { $0.isPastCopy } == 50 && copy(steps)?.pastDone == Self.day(-59))
        #expect(world.sync.pending == 1, "its own figure of today alone")
        #expect(store.healthStanding(steps).pastCopies == nil, "one that waits isn't copied in yet")
        let first = Self.day(-30)
        setRange(.from(first), steps)
        #expect(copy(steps)?.pastFrom == first && copy(steps)?.copyPast == true)
        #expect(world.queued.count { $0.isPastCopy } == 21, "those from before it are out of the queue at once")
        #expect(copy(steps)?.pastDone == Self.day(-30), "the day after the newest of them")
        await done()
        #expect(shown(steps).count == 22 && shown(steps).first?.hasPrefix(first) == true && w.overlay.readFrom[steps.uri] == first)
        #expect(w.device.entry(steps.uri)?.history == .from(first))

        goOnline()
        store.continueHealthPast()
        await world.settle { !world.queued.contains(where: \.isPastCopy) }
        await done()
        #expect(landed.count { $0.hasSuffix("past") } == 21 && copy(steps)?.pastCopiedAt != nil)
        #expect(store.healthStanding(steps).pastCopies == HealthPastCopies(firstDay: first, count: 21))
        // Narrower still: the copies stay, and are the tracker's.
        setRange(.from(Self.today), steps)
        await done()
        #expect(stored(steps).count { $0.hasSuffix("past") } == 21 && shown(steps).count == 22)
        #expect(copy(steps)?.copyPast == false && copy(steps)?.pastFrom == nil && copy(steps)?.from == Self.today)
        #expect(store.healthStanding(steps).pastCopies == HealthPastCopies(firstDay: first, count: 21), "they are still copied in")
        // And wide again: none is copied twice, or without a new agreement.
        setRange(.all, steps)
        await done()
        #expect(shown(steps).count == 92 && !world.queued.contains(where: \.isPastCopy))
    }

    @Test func heldThenStopped() async throws {
        await world.signInThenOffline()
        let steps = link("steps", "steps", .read, .from("2025-10-19"), copiesFrom: Self.today, pastFrom: "2026-01-01")
        w.health.set("steps", Dictionary(uniqueKeysWithValues: (10 ... 100).map { (Self.day(-$0), Double($0)) }))
        goOnline()
        store.holdHealthPast(steps.uri)
        store.holdHealthPast(steps.uri)
        await pass()
        #expect(shown(steps).count == 91 && stored(steps).isEmpty, "it is read, and none is queued")
        #expect(store.healthStanding(steps).past == HealthPastStanding(firstDay: "2025-10-19", isCopying: true, left: 91))
        store.releaseHealthPast(steps.uri)
        await done()
        #expect(stored(steps).isEmpty)

        let gate = world.services.hold { $0.puts(.entry) && $0.record?["value"] == 14 }
        store.releaseHealthPast(steps.uri)
        await world.settle { gate.isWaiting }
        #expect(store.healthStanding(steps).past == HealthPastStanding(firstDay: "2025-10-19", isCopying: true, left: 87))
        store.stopHealthPast(steps.uri)
        gate.open()
        await done()
        // One on its way can't be called back.
        #expect(landed == ["10", "11", "12", "13", "14"].map { "\(Self.day(-Int($0)!)) = \($0) past" })
        #expect(stored(steps).count == 5 && world.queued.isEmpty && shown(steps).count == 91)
        #expect(world.messages == ["Earlier days are no longer copied in. Those already copied stay."])
        #expect(store.healthStanding(steps).past == HealthPastStanding(firstDay: "2025-10-19") && w.device.entry(steps.uri)?.history == .from("2025-10-19"))

        // The step's box offers it again, and it goes on from there.
        let step = try #require(await store.healthPast(Self.stepsChoice, for: steps)), agreed = try #require(copy(steps))
        #expect(step.was?.copiedDays.count == 5 && step.was?.shownDays.count == 86 && step.first == Self.day(-100))
        let more = try #require(step.uncovered(by: agreed, today: Self.today, cal: V.london))
        #expect(more.from == Self.day(-100))
        setRange(.from("2025-10-19"), steps, consent: HealthPast.renewed(agreed, from: more.from, picked: [], confirmedAt: "2026-10-18T19:30:00.000Z"))
        await world.settle { stored(steps).count == 91 && !world.queued.contains(where: \.isPastCopy) }
        await done()
        #expect(landed.count == 91 && Set(landed).count == 91 && copy(steps)?.pastCopiedAt != nil)
    }

    /// A challenge's days are from before the range (25 §3.5). Stopped, those
    /// shown stay shown.
    @Test func stoppedBeforeItsRange() async {
        await world.signInThenOffline()
        let steps = link("steps", "steps", .read, .from("2026-10-10"), copiesFrom: Self.today, pastFrom: "2026-10-01")
        w.health.set("steps", ["2026-09-30": 1, "2026-10-02": 2, "2026-10-12": 3])
        store.holdHealthPast(steps.uri)
        await pass()
        #expect(shown(steps) == ["2026-10-02 = 2", "2026-10-12 = 3"])
        store.stopHealthPast(steps.uri)
        await done()
        #expect(shown(steps) == ["2026-10-02 = 2", "2026-10-12 = 3"] && store.healthStanding(steps).past?.firstDay == "2026-10-01")
    }

    /// The answer to one was lost and copying was stopped: the host may have it.
    /// Deleted in the app then, it isn't made again by a new agreement.
    @Test func stoppedWithoutAnAnswer() async throws {
        await world.signInThenOffline()
        let steps = link("steps", "steps", .read, .from("2025-10-19"), copiesFrom: Self.today, pastFrom: "2026-01-01")
        w.health.set("steps", ["2026-08-01": 1, "2026-09-01": 2, "2026-10-01": 3])
        goOnline()
        world.services.loseAnswers { $0.puts(.entry) ? URLError(.networkConnectionLost) : nil }
        await pass()
        #expect(landed.last == "2026-10-01 = 3 past" && queued(steps).count == 3)
        store.stopHealthPast(steps.uri)
        await done()
        world.services.loseAnswers { _ in nil }
        #expect(stored(steps) == ["2026-10-01 = 3 past"] && queued(steps).isEmpty && copy(steps)?.pastDone == "2026-10-01")

        store.deleteEntry(try #require(store.trackers.first), store.entries(for: steps.uri)[0].rkey)
        await store.flush()
        setRange(.from("2025-10-19"), steps, consent: HealthPast.renewed(try #require(copy(steps)), from: "2026-08-01", picked: [], confirmedAt: "2026-10-18T19:30:00.000Z"))
        await world.settle { stored(steps).count == 2 && !world.queued.contains(where: \.isPastCopy) }
        await done()
        #expect(stored(steps) == ["2026-08-01 = 1 past", "2026-09-01 = 2 past"])
    }

    /// Changed while the account couldn't be read, a day is still to come; not
    /// once the range begins after it.
    @Test func narrowedWhileOneIsOwed() async {
        await world.signInThenOffline()
        // Copied, so it waits for the account (`HealthWakeTests`).
        let steps = link("steps", "steps", .read, .all, copiesFrom: Self.today)
        w.health.set("steps", ["2026-08-01": 1, "2026-10-01": 3])
        await pass()
        store.loadedAt = nil
        w.health.set("steps", "2026-08-01", 10)
        #expect(await store.healthChanged(["steps"], days: ["2026-08-01"]) == false, "it is to be said again")
        #expect(shown(steps) == ["2026-08-01 = 10", "2026-10-01 = 3"])
        setRange(.from("2026-09-01"), steps)
        await done()
        #expect(shown(steps) == ["2026-10-01 = 3"])
        goOnline()
        await store.load()
        await done()
        #expect(shown(steps) == ["2026-10-01 = 3"] && w.overlay.readFrom[steps.uri] == "2026-09-01")
    }

    /// Asked again by Apple's sheet, a tracker linked before this version keeps
    /// the first day it had.
    @Test func askedAgain() async {
        await world.signInThenOffline()
        let steps = link("steps", "steps", .read, nil)
        w.device.update(steps.uri) { $0.receipt = HealthReceipt(wordsVersion: 1, requestedRead: ["steps"], requestedAt: "2026-03-01T09:00:00.000Z") }
        let asked = HealthReceipt(wordsVersion: 1, requestedRead: ["steps"], requestedAt: "2026-10-18T19:00:00.000Z")
        store.applyHealth(HealthApply(choice: Self.stepsChoice, linkIn: .record, keepsRecord: true, receiptRequest: asked), to: steps.uri)
        #expect(w.device.entry(steps.uri)?.history == .from("2025-03-02") && w.device.entry(steps.uri)?.receipt == asked)
        // Without a word about the range it goes back a year.
        let other = w.link("walks", "steps", here: false)
        store.applyHealth(HealthApply(choice: Self.stepsChoice, linkIn: .record, keepsRecord: true), to: other.uri)
        #expect(w.device.entry(other.uri)?.history == .from("2025-10-19"))
    }

    // MARK: Opened again

    @Test func aRelaunchWhileReading() async {
        await world.signInThenOffline()
        let steps = link()
        w.health.set("steps", ["2020-01-01": 1, "2023-01-01": 2, "2026-10-01": 4])
        let gate = w.health.hold("days steps 2023-10-20")
        await store.reconcileRecentDays()
        await world.settle { gate.isWaiting }
        _ = w.health.takeAsked()
        let next = await relaunch()
        gate.open()
        await done(next)
        #expect(shown(steps, next) == ["2020-01-01 = 1", "2023-01-01 = 2", "2026-10-01 = 4"])
        let asked = w.health.takeAsked()
        #expect(!asked.contains("days steps 2025-10-19 365") && asked.contains("days steps 2023-10-20 365"), "from where it was")
        #expect(next.overlay.readFrom[steps.uri] == HealthHistory.dawn)
    }

    /// The app was gone before the overlay was written: the range is kept, and
    /// what is from before it goes.
    @Test func aRelaunchOnceNarrowed() async {
        await world.signInThenOffline()
        let steps = link()
        w.health.set("steps", ["2020-01-01": 1, "2023-01-01": 2, "2026-10-01": 4])
        await pass()
        store.persist()
        store.persistNow()
        #expect(await w.overlay.persist())
        setRange(.from("2022-01-01"), steps)
        w.isInFront = false
        let next = HealthWorld(w, overlay: url, launch: 1)
        #expect(next.overlay.entriesByTracker[steps.uri]?.count == 3 && next.device.entry(steps.uri)?.history == .from("2022-01-01"))
        await next.world.signIn()
        await next.store.reconcileRecentDays()
        await done(next)
        #expect(shown(steps, next) == ["2023-01-01 = 2", "2026-10-01 = 4"] && next.overlay.readFrom[steps.uri] == "2022-01-01")
    }

    @Test func aRelaunchWhileCopying() async {
        await world.signInThenOffline()
        let steps = link("steps", "steps", .read, .from("2025-10-19"), copiesFrom: Self.today, pastFrom: "2026-01-01")
        w.health.set("steps", Dictionary(uniqueKeysWithValues: (10 ... 129).map { (Self.day(-$0), Double($0)) }))
        goOnline()
        let gate = world.services.hold { $0.puts(.entry) && $0.record?["value"] == 70 }
        await store.reconcileRecentDays()
        await world.settle { gate.isWaiting }
        #expect(landed.count == 60 && copy(steps)?.pastDone == Self.day(-109))
        let next = await relaunch()
        gate.open()
        await next.world.settle { next.store.entries(for: steps.uri).count == 120 }
        await done(next)
        await next.world.flush()
        #expect(next.world.queued.isEmpty)
        #expect(Set(landed).count == 120 && landed.count <= 121, "the one on its way may be sent again, as itself")
        #expect(world.host.records(did: V.me, collection: "\(V.ns).entry").count == 120)
        #expect(copy(steps, next)?.pastCopiedAt != nil && shown(steps, next).count == 120)
    }

    // MARK: Nothing after it

    @Test(arguments: ["unlinked", "stopped", "deleted", "archived", "another account", "flagged", "in the background"])
    func nothingAfterwards(_ what: String) async {
        await world.signInThenOffline()
        let steps = link("steps", "steps", .read, .all, copiesFrom: Self.today, pastFrom: "2020-01-01")
        w.health.set("steps", ["2020-01-01": 1, "2023-01-01": 2, "2026-10-01": 4])
        let gate = w.health.hold("days steps 2024-10-19")
        await store.reconcileRecentDays()
        await world.settle { gate.isWaiting }
        _ = w.health.takeAsked()
        switch what {
        case "unlinked": store.applyHealth(HealthApply(choice: nil, linkIn: .record), to: steps.uri)
        case "stopped": store.stopHealthEverywhere(deleteCopied: false, removeSaved: false)
        case "deleted": await store.deleteTracker(steps)
        case "archived": store.updateTracker(steps, ["archivedAt": .set("2026-10-18T19:00:00.000Z")])
        case "another account":
            store.reset()
            store.initialize(did: "did:plc:other", handle: "other.test")
        case "flagged": _ = DeletionFlags(kv: world.device.kv).begin(V.me, DeletionFlag())
        default: w.isInFront = false
        }
        gate.open()
        await done()
        #expect(w.health.takeAsked().filter { $0.hasPrefix("days") }.isEmpty)
        #expect(!world.outbox.ops(for: V.me).contains(where: \.isPastCopy) && world.outbox.ops(for: "did:plc:other").isEmpty)
        switch what {
        case "archived", "in the background", "flagged": break
        case "another account": #expect(w.overlay.entriesByTracker.isEmpty || store.readEntries(for: steps.uri).isEmpty)
        default: #expect(w.overlay.entriesByTracker.isEmpty && w.overlay.readFrom.isEmpty && w.overlay.readFor.isEmpty && w.device.entry(steps.uri) == nil)
        }

        guard what == "archived" else { return }
        #expect(shown(steps).isEmpty)
        store.updateTracker(steps, ["archivedAt": .remove])
        await done()
        #expect(shown(steps).count == 3 && queued(steps).count == 3, "it goes on after Unarchive")
    }

    /// The range, the ticks and the agreement go with the link, wherever it was
    /// changed (§2.3).
    @Test func unlinkedElsewhere() async {
        await world.signIn()
        let steps = link("steps", "steps", .read, .all, copiesFrom: Self.today, pastFrom: "2026-10-01")
        w.health.set("steps", ["2020-01-01": 1])
        await pass()
        #expect(shown(steps).count == 1)
        await world.flush()
        var record = steps.value
        record["health"] = .object(HealthCase.link("flightsClimbed", .read, linkedAt: "2026-10-18T08:00:00.000Z").raw)
        world.host.put(record, did: V.me, collection: steps.collection, rkey: steps.rkey)
        await store.load()
        await done()
        let entry = w.device.entry(steps.uri)
        #expect(entry?.metric == "flightsClimbed" && entry?.history == nil && entry?.receipt?.copy == nil && shown(steps).isEmpty)
    }

    // MARK: Before this version

    @Test func withNoneOfTheNewKeys() async throws {
        await world.signInThenOffline()
        // A link of 1 October, the year up to it read, from a file that says no
        // more than the rows.
        let steps = w.link("steps", "steps", copiesFrom: "2026-10-01")
        w.health.set("steps", ["2025-09-30": 9, "2025-10-05": 1, "2026-10-05": 2])
        let row = V.row("entry", deterministicEntryRkey(trackerUri: steps.uri, date: "2025-10-05"), HealthDerivation.record(
            .init(rkey: deterministicEntryRkey(trackerUri: steps.uri, date: "2025-10-05"), date: "2025-10-05", fields: ["value": 1]), of: steps))
        w.overlay.replace(trackerURI: steps.uri, entries: [row], knownFrom: nil)
        #expect(shown(steps) == ["2025-10-05 = 1"])
        // Its rows are there all the while, and it is read once more.
        let gate = w.health.hold("days steps 2025-10-19")
        await store.reconcileRecentDays()
        await world.settle { gate.isWaiting }
        #expect(shown(steps) == ["2025-10-05 = 1"])
        gate.open()
        await done()
        #expect(shown(steps) == ["2025-10-05 = 1", "2026-10-05 = 2"] && w.overlay.readFrom[steps.uri] == "2025-10-02")
        #expect(world.queued.isEmpty, "only the last days are copied by a pass")
        _ = w.health.takeAsked()
        await pass()
        #expect(w.health.takeAsked() == ["days steps 2026-10-12 7"])
        #expect(w.device.entry(steps.uri)?.history == nil && store.healthStanding(steps).past == HealthPastStanding(firstDay: "2025-10-02"))
    }

    // MARK: The copies

    /// Fifty and the rest of a day at most wait in the queue.
    @Test func aLotAtATime() async throws {
        await world.signInThenOffline()
        let sit = link("sit", "mindfulSession", .read, .from("2025-10-19"), copiesFrom: Self.today, pastFrom: "2026-01-01",
                       value: ["inputMethod": "clock"], collection: "time")
        // Four a day.
        let all = (10 ... 40).flatMap { d in (0 ..< 4).map { session(sit, Self.day(-d), "\(d)-\($0)", 60 + $0, at: "0\($0 + 5):00") } }
        w.health.setEvents("mindfulSession", all)
        await pass()
        #expect(world.queued.count == 52 && world.queued.allSatisfy(\.isPastCopy) && world.sync.pending == 0)
        #expect(copy(sit)?.pastDone == Self.day(-22))
        let first = try #require(world.queued.first { $0.rkey == all[0].rkey })
        #expect(first.record == HealthDerivation.record(all[0], of: sit, backfill: true) && first.record?["createdAt"] == all[0].fields["startedAt"])
        #expect(first.record?["visibility"] == "unlisted" && first.record?["auto"] == true && first.record?["backfill"] == true)
        goOnline()
        var most = 0
        store.continueHealthPast()
        await world.settle {
            most = max(most, world.queued.count(where: \.isPastCopy))
            return stored(sit).count == all.count && !world.queued.contains(where: \.isPastCopy)
        }
        await done()
        await world.flush()
        #expect(most == 52 && landed.count == all.count && copy(sit)?.pastDone == Self.day(-40))
        #expect(world.sync.pending == 0 && world.messages.isEmpty)
    }

    /// As a past copy always was.
    @Test func aDaysRecord() async throws {
        await world.signInThenOffline()
        let steps = link("steps", "steps", .read, .from("2025-10-19"), copiesFrom: Self.today, pastFrom: "2026-01-01")
        w.health.set("steps", ["2026-03-04": 1200])
        await pass()
        let op = try #require(world.queued.first), rkey = deterministicEntryRkey(trackerUri: steps.uri, date: "2026-03-04")
        #expect(op.rkey == rkey && op.origin == "health")
        #expect(op.record == [
            "$type": "app.ethogram.entry", "tracker": .string(steps.uri), "trackerKind": "number", "date": "2026-03-04", "value": 1200,
            "visibility": "unlisted", "auto": true, "backfill": true, "createdAt": "2026-03-04T12:00:00.000Z",
        ])
    }

    /// A day logged by hand under a key of its own is that person's.
    @Test func aDayOfTheirOwn() async {
        await world.signInThenOffline()
        let steps = link("steps", "steps", .read, .from("2025-10-19"), copiesFrom: Self.today, pastFrom: "2026-09-01")
        w.entry(steps, "2026-09-05", 11)
        let row = V.row("entry", "3kagentwrote2", ["$type": "app.ethogram.entry", "tracker": .string(steps.uri), "trackerKind": "number",
                                                  "date": "2026-09-06", "value": 12, "createdAt": "2026-09-06T12:00:00.000Z"])
        store.entriesByTracker[steps.uri]?.append(row)
        w.health.set("steps", ["2026-09-05": 1, "2026-09-06": 2, "2026-09-07": 3])
        await pass()
        #expect(queued(steps) == ["2026-09-07 = 3 past"])
        #expect(shown(steps) == ["2026-09-05 = 11", "2026-09-06 = 12", "2026-09-07 = 3"])
    }

    // MARK: What the step opens with

    @Test func whatTheStepAsks() async throws {
        await world.signInThenOffline()
        let steps = w.link("steps", "steps", here: false)
        w.health.set("steps", ["2019-02-03": 1, Self.today: 5])
        let step = try #require(await store.healthPast(Self.stepsChoice, for: steps))
        #expect(step.start == Self.today && step.first == "2019-02-03" && step.was == nil && step.limitedFrom == nil && step.sport == nil)
        #expect(w.health.takeAsked().isEmpty, "no figure is read for it")
        w.health.setLimit("steps", "2026-09-21")
        #expect(await store.healthPast(Self.stepsChoice, for: steps)?.first == "2026-09-21")
        // Nothing from before today.
        w.health.setLimit("steps", nil)
        w.health.set("steps", [Self.today: 5])
        #expect(await store.healthPast(Self.stepsChoice, for: steps).map { $0.first == nil } == true)
        w.health.setLocked(true)
        #expect(await store.healthPast(Self.stepsChoice, for: steps) == nil)
        w.health.setLocked(false)
        w.health.setAvailable(false)
        #expect(await store.healthPast(Self.stepsChoice, for: steps) == nil)
    }

    /// The link goes on without it after three seconds.
    @Test func aSlowAnswer() async {
        await world.signInThenOffline()
        let steps = w.link("steps", "steps", here: false)
        w.health.set("steps", ["2019-02-03": 1])
        let gate = w.health.hold("first steps")
        let asking = Task { await store.healthPast(Self.stepsChoice, for: steps) }
        await world.settle { gate.isWaiting }
        world.timers.advance(by: .seconds(3))
        #expect(await asking.value == nil)
        gate.open()
        await world.settle()
        // Answered in time, the clock that ran for it does nothing.
        #expect(await store.healthPast(Self.stepsChoice, for: steps)?.first == "2019-02-03")
        world.timers.advance(by: .seconds(3))
    }

    /// A copy on its way counts as made; one that waits doesn't.
    @Test func openedWhileOneIsSent() async throws {
        await world.signInThenOffline()
        let steps = link("steps", "steps", .read, .from("2025-10-19"), copiesFrom: Self.today, pastFrom: "2026-10-01")
        w.health.set("steps", ["2026-10-01": 1, "2026-10-02": 2, "2026-10-03": 3])
        goOnline()
        let gate = world.services.hold { $0.puts(.entry) }
        await store.reconcileRecentDays()
        await world.settle { gate.isWaiting }
        store.holdHealthPast(steps.uri)
        let asking = Task { await store.healthPast(Self.stepsChoice, for: steps) }
        await world.settle()
        gate.open()
        let was = try #require(await asking.value?.was)
        #expect(was.copiedDays == ["2026-10-03"] && was.shownDays.isEmpty == false && was.firstDay == "2025-10-19")
        await done()
        #expect(landed.count == 1, "no other goes while the sheet is open")
        #expect(Set(was.shownDays) == ["2026-10-01", "2026-10-02"])
        store.releaseHealthPast(steps.uri)
        await done()
        #expect(landed.count == 3)
    }

    // MARK: The view

    /// The same array as before, not one that is equal to it.
    private func place(_ rows: [RepoRecord]?) -> Int { (rows ?? []).withUnsafeBufferPointer { Int(bitPattern: $0.baseAddress) } }

    @Test func remadeForWhatItIsMadeFrom() async {
        await world.signInThenOffline()
        let steps = link(), water = link("water", "water")
        w.health.set("steps", ["2026-10-01": 1, "2026-10-02": 2])
        w.health.set("water", [Self.today: 1])
        await pass()
        let before = place(store.effectiveEntriesByTracker[steps.uri])
        w.health.set("water", Self.today, 9)
        await store.healthChanged(["water"], days: [Self.today])
        #expect(shown(water) == ["2026-10-18 = 9"] && place(store.effectiveEntriesByTracker[steps.uri]) == before, "not for another tracker's figure")
        // Archived, Apple Health has no part in it.
        store.updateTracker(steps, ["archivedAt": .set("2026-10-18T19:00:00.000Z")])
        #expect(shown(steps).isEmpty)
        store.updateTracker(steps, ["archivedAt": .remove])
        #expect(shown(steps).count == 2)
        await done()
    }

    /// A widget's reload is a launch: the rows are in the first view.
    @Test func overAKeptFile() async {
        await world.signInThenOffline()
        let steps = link()
        w.health.set("steps", ["2020-01-01": 1, "2026-10-01": 4])
        await pass()
        store.persist()
        store.persistNow()
        #expect(await w.overlay.persist())
        let next = HealthWorld(w, overlay: url, launch: 1)
        next.world.network.isOnline = false
        next.store.initialize(did: V.me, handle: "me.test")
        #expect(shown(steps, next) == ["2020-01-01 = 1", "2026-10-01 = 4"])
        #expect(next.store.glanceEntriesByTracker[steps.uri]?.count == 2)
    }
}
