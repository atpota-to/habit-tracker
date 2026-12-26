// What becomes of Apple Health's workouts (docs/ios/port/20-healthkit.md §7.6,
// §11; C-209, C-217): their keys, the plan, what this device remembers of it,
// and how its rows are read with the stored ones. The values of 09's functions
// the plan goes by are `HealthWorkoutVectorTests`'.

import Foundation
import Testing
@testable import TrackerKit

/// Workouts, and a tracker for them.
private enum W {
    static let cal = HealthWorkoutVectorTests.cal
    static let run = "8F4A2C1E-3B5D-4E6F-9A0B-1C2D3E4F5A6B", other = "C0FFEE00-1111-2222-3333-444455556666"
    static let now = "2026-12-12T12:00:00.000Z"

    static func tracker(_ sport: String = "run", keys: [String]? = nil) -> TrackerRef {
        let entry = Workout.sportEntry(sport)
        return HealthScopeTrackers.workout("T", sport: sport,
                                           Workout.workoutColumns(entry, keys: keys ?? Workout.keys.map(\.rawValue)).map(JSONValue.object))
    }

    /// One of 12 December: 10.2 km in 52:10 from half past eight.
    static func workout(_ uuid: String = run, _ at: String = "08:30:00", day: String = "2026-12-12", km: Double? = 10.2004, ended: String? = "09:22:10",
                        hr: Double? = 151.6, sport: SportID = .run, route: JSONObject? = nil, ours: Bool = false) -> HealthWorkout {
        HealthWorkout(uuid: uuid, sport: sport, startedAt: "\(day)T\(at).000Z", endedAt: ended.map { "\(day)T\($0).000Z" },
                      summary: WorkoutSummary(sport: sport, sportNamed: true, distance: km.map { $0 * 1000 }, moving: 3130.4, hr: hr, hrMax: hr.map { $0 + 20 }),
                      route: route, fromThisApp: ours)
    }

    static func rkey(_ w: HealthWorkout) -> String { HealthWorkouts.rkey(w, cal: cal) ?? "" }

    static func row(_ rkey: String, _ value: JSONObject) -> EntryRef {
        EntryRef(uri: "at://did:plc:me/to.atpota.tracker.entry/\(rkey)", rkey: rkey, cid: nil, collection: "to.atpota.tracker.entry", space: nil, value: value)
    }
    static func logged(_ rkey: String, km: Double?, day: String = "2026-12-12") -> EntryRef {
        row(rkey, ["date": .string(day), "fields": .array(km.map { [["key": "distance", "value": .int(Int($0 * 1_000_000))]] } ?? []),
                   "createdAt": .string("\(day)T18:00:00.000Z")])
    }

    static func plan(_ ws: [HealthWorkout], _ t: TrackerRef = tracker(), routes: RouteVisibility? = nil, rows: [EntryRef] = [],
                     held: [String: String] = [:], ledger: HealthWorkoutLedger.Entry = .init(), from: String = "2026-12-01",
                     now: String = now) -> HealthWorkoutPlan {
        let own = Dictionary(rows.map { ($0.rkey, t.uri) }) { first, _ in first }
        return HealthWorkouts.plan(ws, tracker: t, routes: routes, rows: rows, held: own.merging(held) { mine, _ in mine }, ledger: ledger,
                                   windowStart: from, now: JSDate.parse(now, cal: cal)!, cal: cal)
    }

    /// "distance=10200400".
    static func cells(_ fields: [JSONValue]?) -> [String] {
        (fields ?? []).map { "\($0.objectValue?["key"]?.stringValue ?? "?")=\($0.objectValue?["value"]?.intValue ?? -1)" }
    }
    static func cells(_ row: EntryRef?) -> [String] { cells(row?.value["fields"]?.arrayValue) }

    static let line: JSONObject = ["polyline": "itjyH~lV_cB?", "trimmed": 500]
}

@Suite struct HealthWorkoutKeyTests {
    @Test func keys() {
        #expect(HealthWorkouts.sourceID(W.run) == HealthWorkoutVectorTests.id)
        #expect(W.rkey(W.workout()) == "3n4hiioj6k23w")
        #expect(W.rkey(W.workout(W.run.lowercased())) == "3n4hiioj6k2dw", "the uuid as it is given")
        #expect(W.rkey(W.workout(W.other)) == "3n4hiioj6k2mg")
        #expect(HealthWorkouts.rkey(W.workout(day: "1969-12-31"), cal: W.cal) == nil)
    }

    @Test func aCopyHasNoHeartRate() {
        let s = WorkoutSummary(distance: 10200.4, hr: 151.6, hrMax: 178, calories: 712.3)
        #expect(HealthWorkouts.copySummary(s) == WorkoutSummary(distance: 10200.4, calories: 712.3))
    }
}

@Suite struct HealthWorkoutPlanTests {
    @Test func aNewOne() throws {
        let w = W.workout(), t = W.tracker()
        let plan = W.plan([w], t)
        let row = try #require(plan.overlay.first)
        #expect(plan.overlay.count == 1 && plan.skipped.isEmpty && plan.waiting.isEmpty && plan.sameAs.isEmpty && plan.heartRate.isEmpty)
        #expect(row.rkey == "3n4hiioj6k23w" && row.uri == "at://did:plc:abc/to.atpota.tracker.entry/3n4hiioj6k23w")
        #expect(W.cells(row) == ["distance=10200400", "moving=3130", "hr=152", "hrMax=172"])
        #expect(row.value["auto"] == true && row.value["visibility"] == "unlisted" && row.value["value"] == nil && row.value["route"] == nil)
        #expect(row.value["tracker"] == .string(t.uri) && row.value["trackerKind"] == "dataset" && row.value["date"] == "2026-12-12")
        #expect(row.value["startedAt"] == "2026-12-12T08:30:00.000Z" && row.value["endedAt"] == "2026-12-12T09:22:10.000Z")
        #expect(row.value["createdAt"] == row.value["startedAt"])
        let copy = try #require(plan.copies.first)
        #expect(copy.rkey == row.rkey && W.cells(copy.fields) == ["distance=10200400", "moving=3130"], "no heart rate leaves")
        #expect(copy.date == "2026-12-12" && copy.startedAt == "2026-12-12T08:30:00.000Z" && copy.endedAt == "2026-12-12T09:22:10.000Z")
        #expect(!copy.importBackfill && copy.route == nil)
        #expect(W.plan([w], now: "2026-12-15T09:00:00.000Z").copies.first?.importBackfill == true, "a phone off for three days")
    }

    @Test func whatIsNotForIt() {
        func why(_ w: HealthWorkout, _ t: TrackerRef = W.tracker(), held: [String: String] = [:], ledger: HealthWorkoutLedger.Entry = .init(),
                 from: String = "2026-12-01") -> HealthWorkoutSkip? {
            let plan = W.plan([w], t, held: held, ledger: ledger, from: from)
            #expect(plan.overlay.isEmpty && plan.copies.isEmpty && plan.waiting.isEmpty)
            return plan.skipped[w.uuid]
        }
        #expect(why(W.workout(ours: true)) == .ownWrite, "even of its own sport")
        #expect(why(W.workout(sport: .ride)) == .otherSport)
        #expect(why(W.workout(sport: .ride, ours: true)) == .ownWrite)
        #expect(why(W.workout(day: "1969-12-31")) == .noKey)
        var bare = W.workout()
        bare.startedAt = ""
        #expect(why(bare) == .noStart)
        #expect(why(W.workout(), from: "2026-12-13") == .beforeWindow)
        #expect(why(W.workout(), held: ["3n4hiioj6k23w": "at://did:plc:me/to.atpota.tracker.dataset/other"]) == .elsewhere)
        #expect(why(W.workout(), ledger: .init(copied: ["3n4hiioj6k23w"])) == .deletedHere)
        #expect(why(W.workout(), ledger: .init(sameAs: ["3n4hiioj6k23w": "gone"])) == .sameAs)
        #expect(why(W.workout(), W.tracker(keys: ["elevation"])) == .noFigures)
        // It is no workout before anything held is looked at.
        var still = W.workout(km: 0)
        still.summary.moving = 0
        still.summary.calories = 300
        #expect(why(still, ledger: .init(copied: ["3n4hiioj6k23w"])) == .noFigures)
    }

    @Test func theDayItStarted() {
        // 23:30 UTC is half past midnight in London's summer.
        let night = W.workout("A", "23:30:00", day: "2026-06-30", ended: nil)
        #expect(W.plan([night], from: "2026-07-01", now: "2026-07-01T01:00:00.000Z").copies.map(\.date) == ["2026-07-01"])
        #expect(W.plan([night], from: "2026-07-02", now: "2026-07-01T01:00:00.000Z").skipped == ["A": .beforeWindow])
    }

    @Test func oneAlreadyHere() {
        // Copied before, and written on since.
        var row = W.logged("3n4hiioj6k23w", km: 10.2)
        row.value["note"] = "Rain"
        let plan = W.plan([W.workout()], rows: [row], ledger: .init(copied: [row.rkey]))
        #expect(plan.overlay.isEmpty && plan.copies.isEmpty && plan.skipped.isEmpty)
        #expect(plan.heartRate.mapValues { W.cells($0) } == [row.rkey: ["hr=152", "hrMax=172"]])
        #expect(W.plan([W.workout()], W.tracker(keys: ["distance"]), rows: [row]).heartRate.isEmpty, "a column it hasn't on")
        #expect(W.plan([W.workout(hr: nil)], rows: [row]).heartRate.isEmpty)
    }

    @Test func oneLoggedByHand() {
        // 10 km, and Apple Health's 10.18 of the same day.
        let hand = W.logged("hand", km: 10), w = W.workout(km: 10.18)
        let plan = W.plan([w], rows: [hand])
        #expect(plan.skipped == [w.uuid: .matched] && plan.sameAs == ["3n4hiioj6k23w": "hand"] && plan.overlay.isEmpty && plan.copies.isEmpty)
        #expect(plan.heartRate.mapValues { W.cells($0) } == ["hand": ["hr=152", "hrMax=172"]])
        // The next pass knows, whatever has become of the row's distance.
        let later = W.plan([w], rows: [W.logged("hand", km: 3)], ledger: .init(sameAs: plan.sameAs))
        #expect(later.skipped == [w.uuid: .sameAs] && later.sameAs.isEmpty && later.heartRate == plan.heartRate)
        #expect(W.plan([w], rows: [W.logged("hand", km: nil)]).copies.count == 1, "no distance is no match")
        #expect(W.plan([w], rows: [W.logged("hand", km: 10, day: "2026-12-11")]).copies.count == 1)
        #expect(W.plan([w], rows: [W.logged("hand", km: 9.9)]).copies.count == 1)
    }

    @Test func aRowIsOneWorkout() {
        // Two runs of one length, one of them logged by hand.
        let hand = W.logged("hand", km: 5), out = W.workout("A", "08:00:00", km: 5, ended: "08:30:00"), back = W.workout("B", "17:00:00", km: 5, ended: "17:30:00")
        let plan = W.plan([back, out], rows: [hand])
        #expect(plan.skipped == ["A": .matched] && plan.copies.map(\.startedAt) == ["2026-12-12T17:00:00.000Z"])
        // The one it was found to be before stands.
        let ledger = HealthWorkoutLedger.Entry(sameAs: [W.rkey(back): "hand"])
        #expect(W.plan([back, out], rows: [hand], ledger: ledger).skipped == ["B": .sameAs])
        // Two apps' records of it are both that row.
        let again = W.workout("C", "08:00:40", km: 5, ended: nil)
        #expect(W.plan([out, again], rows: [hand]).skipped == ["A": .matched, "C": .matched])
    }

    @Test func oneFromAFile() {
        var fit = W.logged("fit", km: 10.2004)
        fit.value["startedAt"] = "2026-12-12T08:30:02.000Z"
        #expect(W.plan([W.workout(km: 10.18)], rows: [fit]).sameAs == ["3n4hiioj6k23w": "fit"])
        #expect(W.plan([W.workout(km: nil)], rows: [fit]).sameAs.count == 1)
        #expect(W.plan([W.workout(km: 9.9)], rows: [fit]).copies.count == 1)
        #expect(W.plan([W.workout(W.run, "08:31:03")], rows: [fit]).copies.count == 1)
    }

    @Test func theSameRunTwice() {
        let watch = W.workout("A"), app = W.workout("B", "08:30:41", km: 10.105)
        let plan = W.plan([app, watch])
        #expect(plan.copies.map(\.startedAt) == [watch.startedAt] && plan.skipped == ["B": .duplicate] && plan.overlay.count == 1)
        #expect(W.plan([watch, W.workout("B", "08:31:01")]).copies.count == 2)
        // The one with a route, then the one with more figures.
        #expect(W.plan([watch, W.workout("B", "08:30:41", km: 10.105, route: W.line)], routes: .public).skipped == ["A": .duplicate])
        #expect(W.plan([W.workout("A", hr: nil), app]).skipped == ["A": .duplicate])
        // Two that start together: the lower key.
        let one = W.workout("A"), two = W.workout("B"), lower = W.rkey(one) < W.rkey(two) ? "B" : "A"
        #expect(W.plan([one, two]).skipped == [lower: .duplicate] && W.plan([two, one]).skipped == [lower: .duplicate])
        // One that fills no column never wins, whatever route it has.
        var mapped = W.workout("B", "08:30:41", km: 10.105, hr: nil, route: W.line)
        mapped.summary.moving = nil
        #expect(W.plan([watch, mapped], W.tracker(keys: ["moving"]), routes: .public).copies.map(\.rkey) == [W.rkey(watch)])
    }

    @Test func threeInARow() {
        // The second is the same as either of the others, which aren't the same
        // as each other: it goes, whichever is looked at first.
        let a = W.workout("A", "08:30:00"), b = W.workout("B", "08:30:50", hr: nil), c = W.workout("C", "08:31:40")
        #expect(W.plan([a, b, c]).skipped == ["B": .duplicate] && W.plan([c, b, a]).copies.count == 2)
        // It stands for both when it is the fullest.
        let full = W.workout("B", "08:30:50")
        #expect(W.plan([W.workout("A", "08:30:00", hr: nil), full, W.workout("C", "08:31:40", hr: nil)]).copies.map(\.rkey) == [W.rkey(full)])
        // The last is fuller than the second, which is fuller than the first:
        // only the second goes, so no run is lost.
        let mapped = W.workout("C", "08:31:40", route: W.line)
        #expect(W.plan([W.workout("A", "08:30:00", hr: nil), full, mapped], routes: .public).skipped == ["B": .duplicate])
    }

    @Test func routes() {
        let mapped = W.workout(route: W.line)
        #expect(W.plan([mapped], routes: .public).copies.first?.route == W.line)
        #expect(W.plan([mapped], routes: .public).overlay.first?.value["route"] == .object(W.line))
        let off = W.plan([mapped])
        #expect(off.copies.first?.route == nil && off.overlay.first?.value["route"] == nil)
    }

    @Test func aRouteOnItsWay() {
        // It ended ten minutes ago, then twenty.
        let w = W.workout(), rkey = W.rkey(w)
        let early = W.plan([w], routes: .private, now: "2026-12-12T09:32:10.000Z")
        #expect(early.waiting == [rkey] && early.copies.isEmpty && early.overlay.map(\.rkey) == [rkey])
        let late = W.plan([w], routes: .private, now: "2026-12-12T09:42:10.000Z")
        #expect(late.waiting.isEmpty && late.copies.map(\.rkey) == [rkey] && late.copies.first?.route == nil)
        #expect(W.plan([w], now: "2026-12-12T09:32:10.000Z").copies.count == 1, "routes off: nothing to wait for")
        #expect(W.plan([W.workout(route: W.line)], routes: .public, now: "2026-12-12T09:32:10.000Z").copies.count == 1)
    }

    @Test func onlyAHeartRate() {
        // A row to show, and nothing that may be copied (C-217).
        let t = W.tracker(keys: ["hr"])
        let plan = W.plan([W.workout()], t)
        #expect(W.cells(plan.overlay.first) == ["hr=152"] && plan.copies.isEmpty && plan.waiting.isEmpty)
        // `importWorkouts` takes no row without a cell, route or not.
        #expect(W.plan([W.workout(route: W.line)], t, routes: .public).copies.isEmpty)
    }

    @Test func inASpace() {
        var t = W.tracker()
        let space = "at://did:plc:me/space/to.atpota.tracker.personal/self"
        t = TrackerRef(uri: "\(space)/did:plc:me/to.atpota.tracker.dataset/t", rkey: "t", cid: nil, collection: t.collection, space: space, value: t.value)
        let row = W.plan([W.workout()], t).overlay.first
        #expect(row?.uri == "\(space)/did:plc:me/to.atpota.tracker.entry/3n4hiioj6k23w" && row?.spaceURI == space)
    }

    // MARK: Whose route to ask for

    private func asked(_ ws: [HealthWorkout], routes: RouteVisibility? = .public, rows: [EntryRef] = [], ledger: HealthWorkoutLedger.Entry = .init(),
                       overlay: Set<String> = []) -> [String] {
        let t = W.tracker()
        return HealthWorkouts.needsRoute(ws, tracker: t, routes: routes, rows: rows, held: Dictionary(rows.map { ($0.rkey, t.uri) }) { a, _ in a },
                                         ledger: ledger, overlay: overlay, windowStart: "2026-12-01", cal: W.cal)
    }

    @Test func whoseRoute() {
        let a = W.workout("A"), b = W.workout("B", "14:00:00", ended: "15:00:00")
        #expect(asked([b, a]) == ["A", "B"], "oldest first")
        #expect(asked([a, b], routes: nil).isEmpty)
        #expect(asked([a, b], overlay: [W.rkey(a)]) == ["B"])
        #expect(asked([a, b], rows: [W.logged(W.rkey(a), km: 3)]) == ["B"])
        #expect(asked([a, b], ledger: .init(copied: [W.rkey(b)])) == ["A"])
        #expect(asked([W.workout("A", ours: true), W.workout("C", sport: .ride), W.workout("D", day: "2026-11-30")]).isEmpty)
        // The same run twice: each may be the one with it, until one is known to be.
        #expect(asked([a, W.workout("B", "08:30:41")]) == ["A", "B"])
        #expect(asked([W.workout("A", route: W.line), W.workout("B", "08:30:41")], overlay: [W.rkey(a)]).isEmpty)
    }
}

@Suite struct HealthWorkoutLedgerTests {
    typealias Ledger = HealthWorkoutLedger

    @Test func file() {
        let ledger = Ledger(trackers: ["at://did:plc:me/to.atpota.tracker.dataset/run": .init(copied: ["b", "a"].sorted(), sameAs: ["h": "r"])])
        let text = #"{"trackers":{"at://did:plc:me/to.atpota.tracker.dataset/run":{"copied":["a","b"],"sameAs":{"h":"r"}}},"version":1}"#
        #expect(String(data: ledger.encoded(), encoding: .utf8) == text && Ledger.decode(ledger.encoded()) == ledger)
        // Out of order, twice, and with what isn't an rkey.
        let odd = #"{"version":1,"trackers":{"t":{"copied":["b",7,"a","b"],"sameAs":{"h":"r","i":7}},"u":7,"v":{}}}"#
        #expect(Ledger.decode(Data(odd.utf8)).trackers == ["t": .init(copied: ["a", "b"], sameAs: ["h": "r"]), "v": .init()])
        for bad in ["", "{", "[]", #"{"version":2,"trackers":{"t":{"copied":["a"]}}}"#] { #expect(Ledger.decode(Data(bad.utf8)) == Ledger()) }
        #expect(Ledger.decode(nil) == Ledger())
    }

    @Test func anAccountLeaves() {
        let mine = "at://did:plc:me/to.atpota.tracker.dataset/run", theirs = "at://did:plc:other/to.atpota.tracker.dataset/run"
        // In a group of mine, by another member: theirs.
        let inGroup = "at://did:plc:me/space/to.atpota.tracker.group/3kgroup/did:plc:other/to.atpota.tracker.dataset/run"
        var ledger = Ledger(trackers: [mine: .init(copied: ["a"]), theirs: .init(copied: ["b"]), inGroup: .init(copied: ["c"])])
        ledger.removeAll(did: "did:plc:me")
        #expect(Set(ledger.trackers.keys) == [theirs, inGroup])
    }

    @MainActor @Test func whatIsCopied() {
        let file = HealthDeviceStoreTests.File(), store = HealthWorkoutLedgerStore(file: file, log: .silent)
        store.copied(["b", "a"], into: "t")
        store.copied(["c", "a"], into: "t")
        store.pair(["h": "r"], in: "t")
        #expect(store.entry("t") == .init(copied: ["a", "b", "c"], sameAs: ["h": "r"]) && store.entry("u") == .init())
        store.uncopied(["a", "z"], from: "t")
        store.uncopied(["a"], from: "u")
        #expect(HealthWorkoutLedgerStore(file: file, log: .silent).state.trackers == ["t": .init(copied: ["b", "c"], sameAs: ["h": "r"])])
        store.remove("t")
        #expect(HealthWorkoutLedgerStore(file: file, log: .silent).state.trackers.isEmpty)
    }

    /// An account whose data was deleted: its rows go, from a copy that was set
    /// aside too, and another's stay (docs/design/account-deletion.md §8.2).
    @MainActor @Test func whatAnErasedAccountCopied() {
        let mine = "at://did:plc:me/to.atpota.tracker.dataset/a", theirs = "at://did:plc:you/to.atpota.tracker.dataset/b"
        let file = HealthDeviceStoreTests.File(), store = HealthWorkoutLedgerStore(file: file, log: .silent)
        for uri in [mine, theirs] { store.copied(["a"], into: uri) }
        file.aside = file.data
        #expect(store.eraseAll(did: "did:plc:me", isAlone: false))
        for data in [file.data, file.aside] { #expect(Array(HealthWorkoutLedger.decode(data).trackers.keys) == [theirs]) }
        #expect(store.eraseAll(did: "did:plc:you", isAlone: true) && file.aside == nil && HealthWorkoutLedger.decode(file.data).trackers.isEmpty)
        store.copied(["a"], into: mine)
        file.writeFails = true
        #expect(!store.eraseAll(did: "did:plc:me", isAlone: true))
    }
}

@Suite struct HealthWorkoutViewTests {
    private func view(_ stored: [EntryRef], _ plan: HealthWorkoutPlan, copied: [String] = [], sameAs: [String: String] = [:]) -> [EntryRef] {
        HealthWorkouts.view(stored: stored, overlay: plan.overlay, heartRate: plan.heartRate, ledger: .init(copied: copied, sameAs: sameAs))
    }

    @Test func aStoredRowStands() {
        // Edited since it was copied, and written on.
        var row = W.logged("3n4hiioj6k23w", km: 11)
        row.value["auto"] = true
        row.value["note"] = "Rain"
        let shown = W.plan([W.workout()]).overlay
        let rows = HealthWorkouts.view(stored: [row], overlay: shown, heartRate: [:], ledger: .init())
        #expect(rows == [row], "never replaced")
        // Its heart rate beside it, here alone.
        let beats = W.plan([W.workout()], rows: [row])
        let with = view([row], beats)
        #expect(W.cells(with.first) == ["distance=11000000", "hr=152", "hrMax=172"] && with.first?.value["note"] == "Rain")
        // Never over one it has.
        var own = row
        own.value["fields"] = [["key": "hr", "value": 99]]
        #expect(W.cells(view([own], beats).first) == ["hr=99", "hrMax=172"])
        #expect(HealthWorkouts.glance(stored: [row], overlay: beats.overlay, ledger: .init()) == [row])
    }

    @Test func oneNoRowIs() {
        let plan = W.plan([W.workout(route: W.line)], routes: .public), rkey = "3n4hiioj6k23w", hand = W.logged("hand", km: 3)
        #expect(view([hand], plan).map(\.rkey) == [rkey, "hand"], "in entry order")
        #expect(view([hand], plan, copied: [rkey]) == [hand] && view([hand], plan, sameAs: [rkey: "hand"]) == [hand])
        // On the lock screen: no heart rate, no route.
        let glance = HealthWorkouts.glance(stored: [hand], overlay: plan.overlay, ledger: .init())
        #expect(W.cells(glance.first) == ["distance=10200400", "moving=3130"] && glance.first?.value["route"] == nil && glance.count == 2)
        let beats = W.plan([W.workout()], W.tracker(keys: ["hr"]))
        #expect(HealthWorkouts.glance(stored: [], overlay: beats.overlay, ledger: .init()).isEmpty)
    }
}
