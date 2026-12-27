// What someone wrote, deleted or changed beside copies of Apple Health's
// (docs/ios/port/26-health-history.md §4.5, §5.3, §5.4; 25-health-opt-in.md
// §9.5): a copy goes over nothing of theirs, is of what Apple Health has now,
// and isn't made again once they deleted it.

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

    /// What is written on a copied session is seen here, and no later pass of
    /// Apple Health's takes it back: not of the last days, which are read again
    /// each time, and not of one from before.
    @Test(arguments: [12, 16])
    func aSessionStaysAsTheyLeftIt(_ d: Int) async throws {
        await world.signIn()
        let t = w.link("sit", "mindfulSession", copiesFrom: Self.day(14), pastFrom: Self.day(10), value: ["inputMethod": "clock"], collection: "time")
        w.health.setEvents("mindfulSession", [Self.session(t, d)])
        await store.load()
        await done()
        await world.flush()
        let copy = try #require(store.entries(for: t.uri).first)
        #expect(store.editTimeEntry(t, entry: copy, endedAt: "\(Self.day(d))T08:20:00.000Z", category: .some("Evening"), note: .some("calm")).ok)
        await world.flush()
        let theirs = host(t)
        #expect(theirs == ["\(d) = 1200\(d == 12 ? " past" : "") calm"])
        func shown() -> [String] {
            store.readEntries(for: t.uri).map { "\($0.entry.value ?? 0) \(jsString($0.value["choice"])) \(jsString($0.value["note"]))" }
        }
        #expect(shown() == ["1200 Evening calm"])
        await store.reconcileRecentDays()
        await done()
        await world.flush()
        #expect(host(t) == theirs && shown() == ["1200 Evening calm"])
        // It goes from Apple Health: their words don't.
        w.health.setEvents("mindfulSession", [])
        await store.healthChanged(["mindfulSession"], days: [Self.day(d)], deleted: ["u\(d)"])
        await done()
        await world.flush()
        #expect(host(t) == theirs && shown() == ["1200 Evening calm"])
    }

    /// An app saves its sessions in Apple Health anew, under ids of their own:
    /// each is one session still, here and in the account.
    @Test(arguments: [12, 16])
    func savedInAppleHealthAgain(_ d: Int) async {
        await world.signIn()
        let t = w.link("sit", "mindfulSession", copiesFrom: Self.day(14), pastFrom: Self.day(11), value: ["inputMethod": "clock"], collection: "time")
        let first = Self.session(t, d)
        var again = first
        again.rkey = HealthDerivation.eventRkey(trackerURI: t.uri, uuid: "another")
        w.health.setEvents("mindfulSession", [first])
        await store.load()
        await done()
        await world.flush()
        #expect(host(t).count == 1)
        w.health.setEvents("mindfulSession", [again])
        await store.healthChanged(["mindfulSession"], days: [Self.day(d)], deleted: ["u\(d)"])
        await done()
        await world.flush()
        #expect(host(t).count == 1 && w.shown(t).count == 1)
        // Linked again, all of it is agreed to anew.
        w.device.update(t.uri) {
            $0.receipt?.copy?.pastDone = nil
            $0.receipt?.copy?.pastCopiedAt = nil
        }
        store.continueHealthPast()
        await done()
        await world.flush()
        #expect(host(t).count == 1 && w.shown(t).count == 1)
    }

    /// Today's figure, typed on the web or its copy corrected there, while this
    /// phone sleeps: woken by Apple Health, it writes over neither.
    @Test(arguments: ["typed before it was copied", "its copy corrected", "its copy as it was"])
    func todayLoggedElsewhere(_ how: String) async throws {
        await world.signIn()
        let today = HealthWorld.today, t = w.link("weight", "bodyMass", copiesFrom: today)
        let rkey = deterministicEntryRkey(trackerUri: t.uri, date: today), entry = "\(V.ns).entry"
        if how != "typed before it was copied" { w.health.set("bodyMass", today, 700) }
        await store.load()
        await done()
        await world.flush()
        if how != "its copy as it was" {
            world.host.put(["$type": .string(entry), "tracker": .string(t.uri), "trackerKind": "number", "date": .string(today), "value": 712,
                            "note": "after lunch", "createdAt": "2026-10-18T19:21:00.000Z"], did: V.me, collection: entry, rkey: rkey)
        }
        w.health.set("bodyMass", today, 705)
        world.timers.advance(by: .seconds(1200))
        await store.healthChanged(["bodyMass"], days: [today])
        await done()
        await world.flush()
        await done()
        let isTheirs = how != "its copy as it was"
        #expect(host(t) == [isTheirs ? "18 = 712 after lunch" : "18 = 705"] && waiting() == 0 && world.messages.isEmpty)
        #expect(w.shown(t) == [isTheirs ? "18 = 712" : "18 = 705 auto"])
    }

    /// A wrong figure, corrected on the web and deleted in Apple Health, which
    /// wakes this phone before it has read the account again.
    @Test(arguments: [true, false])
    func correctedAndDeleted(_ isCorrected: Bool) async {
        await world.signIn()
        let today = HealthWorld.today, t = w.link("weight", "bodyMass", copiesFrom: today), entry = "\(V.ns).entry"
        w.health.set("bodyMass", today, 700)
        await store.load()
        await done()
        await world.flush()
        #expect(host(t) == ["18 = 700"])
        if isCorrected {
            world.host.put(["$type": .string(entry), "tracker": .string(t.uri), "trackerKind": "number", "date": .string(today), "value": 70,
                            "createdAt": "2026-10-18T19:21:00.000Z"], did: V.me, collection: entry, rkey: deterministicEntryRkey(trackerUri: t.uri, date: today))
        }
        w.health.set("bodyMass", [:])
        world.timers.advance(by: .seconds(1200))
        await store.healthChanged(["bodyMass"], days: [today])
        await done()
        await world.flush()
        await done()
        #expect(host(t) == (isCorrected ? ["18 = 70"] : []) && w.stored(t) == (isCorrected ? ["18 = 70"] : []))
        #expect(waiting() == 0 && world.messages.isEmpty)
    }

    /// The same in the private space, whose host takes no swap: a day of the past
    /// and today's, both logged there since this phone last looked.
    @Test func inTheSpaceToo() async {
        await world.signIn()
        let today = HealthWorld.today, days = [Self.day(14), Self.day(15), today]
        for (i, d) in days.enumerated() { w.health.set("steps", d, Double(100 + i)) }
        let uri = w.linkInSpace("steps", "steps", copiesFrom: today, day: Self.day(1), 1).tracker
        w.device.update(uri) {
            $0.history = .from(Self.day(14))
            $0.receipt?.copy?.copyPast = true
            $0.receipt?.copy?.pastFrom = Self.day(14)
        }
        world.network.isOnline = false
        await store.load()
        world.network.isOnline = true
        world.services.fail { $0.puts(.entry) ? XRPCError(status: 503, code: "Down", message: "Down") : nil }
        await store.load()
        await done()
        for d in [Self.day(14), today] {
            world.host.put(["$type": .string("\(V.ns).entry"), "tracker": .string(uri), "trackerKind": "number", "date": .string(d), "value": 5000,
                            "note": "mine", "createdAt": "2026-10-18T19:21:00.000Z"],
                           did: V.me, collection: "\(V.ns).entry", rkey: deterministicEntryRkey(trackerUri: uri, date: d), space: V.personal)
        }
        await hostHasRoom()
        await world.flush()
        await done()
        let held = world.host.records(did: V.me, collection: "\(V.ns).entry", space: V.personal).filter { $0.value["tracker"] == .string(uri) }
            .map { "\(jsString($0.value["date"]).suffix(2)) = \($0.entry.value ?? 0)" }.sorted()
        #expect(held == ["01 = 1", "14 = 5000", "15 = 101", "18 = 5000"] && waiting() == 0)
    }

    /// Copying is stopped while the host is asked what a copy would go over.
    @Test func stoppedWhileItLooks() async {
        await world.signIn()
        let today = HealthWorld.today, t = w.link("weight", "bodyMass", copiesFrom: today)
        await store.load()
        await done()
        let gate = world.services.hold { $0.reads(.entry) && $0.rkey != nil }
        w.health.set("bodyMass", today, 705)
        await store.healthChanged(["bodyMass"], days: [today])
        let pass = Task { await store.flush() }
        await world.settle { gate.isWaiting }
        store.applyHealth(HealthApply(choice: nil, linkIn: .record), to: t.uri)
        gate.open()
        await pass.value
        await done()
        await world.flush()
        #expect(host(t).isEmpty)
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
        w.health.setWorkouts([12, 13].map { d in
            HealthWorkout(uuid: "u\(d)", sport: .run, startedAt: "\(Self.day(d))T07:00:00.000Z", endedAt: "\(Self.day(d))T08:00:00.000Z",
                          summary: WorkoutSummary(sport: .run, distance: 5000, moving: 1800))
        })
        world.services.loseAnswers { $0.kind == .put && ($0.puts(.entry) || $0.collection.hasSuffix("entryPart")) ? URLError(.networkConnectionLost) : nil }
        await store.reconcileRecentDays()
        await done()
        #expect(host(run).count == 1 && world.queued.count == 4 && world.sync.pending == 0)
        if how == "a load" {
            await store.load()
        } else {
            await store.reconcileRecentDays()
        }
        await done()
        #expect(waiting() == 1 && world.queued.count == 3 && world.sync.pending == 1)
        world.services.loseAnswers { _ in nil }
        await store.refresh()
        await store.reconcileRecentDays()
        await done()
        world.timers.advance(by: .seconds(300))
        await done()
        #expect(world.queued.isEmpty && world.sync.pending == 0)
        #expect(host(run).count == 2 && world.host.records(did: V.me, collection: "\(V.ns).entryPart", space: V.personal).count == 2)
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
