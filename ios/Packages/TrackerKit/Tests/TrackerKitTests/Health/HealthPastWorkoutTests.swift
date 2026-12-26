// The past workouts there are to bring in (docs/ios/port/26-health-history.md
// §3.4, §3.6): what the list says of each, the plan with those picked, and how a
// row shown here stays one row and goes with its workout.

import Foundation
import Testing
@testable import TrackerKit

private enum W {
    static let cal = HealthPastTests.cal
    static let now = JSDate.parse("2026-12-26T12:00:00.000Z", cal: cal)!
    static let tracker = HealthScopeTrackers.workout("Running", sport: "run", ["distance", "moving", "hr"].map { HealthScopeTrackers.column($0) })
    static let start = "2026-12-05"
    static let ride = "at://did:plc:abc/to.atpota.tracker.dataset/ride"

    static func workout(_ uuid: String, _ day: String, _ at: String = "08:30:00", km: Double? = 10.2, minutes: Double? = 52, hr: Double? = nil,
                        sport: SportID = .run, ours: Bool = false) -> HealthWorkout {
        HealthWorkout(uuid: uuid, sport: sport, startedAt: "\(day)T\(at).000Z", endedAt: nil,
                      summary: WorkoutSummary(sport: sport, sportNamed: true, distance: km.map { $0 * 1000 }, moving: minutes.map { $0 * 60 }, hr: hr),
                      fromThisApp: ours)
    }
    static func rkey(_ w: HealthWorkout) -> String { HealthWorkouts.rkey(w, cal: cal)! }

    static func row(_ rkey: String, _ day: String, _ at: String? = nil, km: Double? = 10.2) -> EntryRef {
        var value: JSONObject = ["date": .string(day), "createdAt": .string("\(day)T\(at ?? "20:00:00").000Z"),
                                 "fields": .array(km.map { [["key": "distance", "value": .int(Int($0 * 1_000_000))]] } ?? [])]
        if let at { value["startedAt"] = .string("\(day)T\(at).000Z") }
        return EntryRef(uri: "at://did:plc:abc/to.atpota.tracker.entry/\(rkey)", rkey: rkey, cid: nil, collection: "to.atpota.tracker.entry",
                        space: nil, value: value)
    }
    /// The row this device shows of a workout.
    static func shown(_ w: HealthWorkout) -> EntryRef {
        row(rkey(w), String(w.startedAt.prefix(10)), String(w.startedAt.dropFirst(11).prefix(8)), km: w.summary.distance.map { $0 / 1000 })
    }

    static func list(_ found: [HealthWorkout], rows: [EntryRef] = [], held: [String: String] = [:], ledger: HealthWorkoutLedger.Entry = .init(),
                     picked: Set<String> = [], start: String = start) -> [HealthPastWorkout] {
        let own = Dictionary(rows.map { ($0.rkey, tracker.uri) }) { first, _ in first }
        return HealthPast.workouts(found, tracker: tracker, start: start, rows: rows, held: own.merging(held) { mine, _ in mine }, ledger: ledger,
                                   picked: picked, trackerNames: [ride: "Cycling"], now: now,
                                   dates: Dates(cal: cal, words: DateWords(locale: Locale(identifier: "en-GB"), cal: cal)),
                                   viewer: UnitsViewer(system: .metric, did: nil))
    }
}

@Suite struct HealthPastWorkoutTests {
    @Test func aRow() {
        let found = [W.workout("a", "2013-02-09", km: 9.9, minutes: 36), W.workout("b", "2026-09-29"), W.workout("c", "2026-12-04", "07:30:00"),
                     W.workout("d", "2026-12-04", "18:05:00", km: 5, minutes: 25)]
        let list = W.list(found)
        #expect(list.map(\.label) == ["Fri 4, 18:05", "Fri 4, 07:30", "Tue 29 Sep", "Sat 9 Feb 2013"], "newest first")
        #expect(list.map(\.figure) == ["5 km · 25:00 · 5:00 /km", "10.2 km · 52:00 · 5:06 /km", "10.2 km · 52:00 · 5:06 /km", "9.9 km · 36:00 · 3:38 /km"])
        #expect(list.map(\.rkey) == found.reversed().map(W.rkey) && list.allSatisfy(\.canTick))
        #expect(list.map(\.date) == ["2026-12-04", "2026-12-04", "2026-09-29", "2013-02-09"])
        #expect(W.list(found, start: "2026-09-29").map(\.date) == ["2013-02-09"], "none from the start on")
        // Half past eleven at night in winter is that day; in summer it is the next.
        #expect(W.list([W.workout("e", "2026-06-30", "23:30:00")]).map(\.date) == ["2026-07-01"])
    }

    /// §3.4's table.
    @Test func whatIsSaidOfEach() {
        func standing(_ w: HealthWorkout, rows: [EntryRef] = [], held: [String: String] = [:], ledger: HealthWorkoutLedger.Entry = .init(),
                      picked: Set<String> = []) -> [HealthPastWorkout.Standing] {
            W.list([w], rows: rows, held: held, ledger: ledger, picked: picked).map(\.standing)
        }
        let w = W.workout("a", "2026-03-04"), rkey = W.rkey(w)
        #expect(standing(w) == [.offered])
        #expect(standing(w, picked: [rkey]) == [.offered], "brought in, and shown only here")
        #expect(standing(w, rows: [W.shown(w)]) == [.here], "copied")
        #expect(standing(w, rows: [W.shown(w)], ledger: .init(copied: [rkey]), picked: [rkey]) == [.here])
        #expect(standing(w, rows: [W.row("fit", "2026-03-04", "08:30:20")]) == [.here], "from a file")
        #expect(standing(w, rows: [W.row("hand", "2026-03-04", km: 10.1)]) == [.here], "logged by hand")
        #expect(standing(w, rows: [W.row("hand", "2026-03-04", km: 10.1)], ledger: .init(sameAs: [rkey: "hand"])) == [.here])
        #expect(standing(w, held: [rkey: W.ride]) == [.elsewhere("Cycling")])
        #expect(standing(w, held: [rkey: "at://did:plc:abc/to.atpota.tracker.dataset/new"]) == [.elsewhere("another tracker")])
        #expect(standing(w, ledger: .init(copied: [rkey])) == [.deletedHere])
        #expect(standing(w, ledger: .init(sameAs: [rkey: "hand"])) == [.deletedHere], "its hand-logged row is gone")
        #expect(standing(W.workout("a", "2026-03-04", ours: true)).isEmpty && standing(W.workout("a", "2026-03-04", sport: .ride)).isEmpty)
        #expect(standing(W.workout("a", "1969-03-04")).isEmpty && standing(W.workout("a", "2026-03-04", km: nil, minutes: nil)).isEmpty)
        var bare = w
        bare.startedAt = ""
        #expect(standing(bare).isEmpty)
    }

    @Test func oneRunIsListedOnce() {
        // The Watch's and an app's record of it.
        let watch = W.workout("a", "2026-03-04", hr: 150), app = W.workout("b", "2026-03-04", "08:30:40", km: 10.1)
        #expect(W.list([app, watch]).map(\.rkey) == [W.rkey(watch)], "the plan’s own choice")
        #expect(W.list([app, watch], picked: [W.rkey(app)]).map(\.rkey) == [W.rkey(app)], "the one brought in")
        let both = W.list([app, watch], rows: [W.shown(app)])
        #expect(both.map(\.rkey) == [W.rkey(app)] && both.map(\.standing) == [.here])
        let hand = W.row("hand", "2026-03-04")
        #expect(W.list([app, watch], rows: [hand]).map(\.standing) == [.here])
        // Neither brings back one that was deleted, nor doubles another tracker's.
        for ledger in [HealthWorkoutLedger.Entry(copied: [W.rkey(app)]), .init(copied: [W.rkey(app), W.rkey(watch)]),
                       .init(sameAs: [W.rkey(app): "gone"])] {
            #expect(W.list([app, watch], ledger: ledger).map(\.standing) == [.deletedHere])
        }
        #expect(W.list([app, watch], held: [W.rkey(app): W.ride]).map(\.standing) == [.elsewhere("Cycling")])
        // Two runs of one length on one day are two.
        let evening = W.workout("c", "2026-03-04", "18:00:00")
        #expect(W.list([watch, evening], rows: [hand]).map(\.standing) == [.offered, .here])
    }

    @Test func thePlanWithSomePicked() {
        let old = W.workout("a", "2019-03-04"), older = W.workout("b", "2018-03-04"), new = W.workout("c", "2026-12-20")
        func plan(_ picked: Set<String>, rows: [EntryRef] = [], ledger: HealthWorkoutLedger.Entry = .init()) -> HealthWorkoutPlan {
            HealthWorkouts.plan([old, older, new], tracker: W.tracker, routes: nil, rows: rows, held: Dictionary(uniqueKeysWithValues: rows.map { ($0.rkey, W.tracker.uri) }),
                                ledger: ledger, windowStart: W.start, picked: picked, now: W.now, cal: W.cal)
        }
        #expect(plan([]).overlay.map(\.rkey) == [W.rkey(new)] && plan([]).skipped == ["a": .beforeWindow, "b": .beforeWindow])
        let one = plan([W.rkey(old)])
        #expect(one.overlay.map(\.rkey) == [W.rkey(old), W.rkey(new)] && one.skipped == ["b": .beforeWindow])
        #expect(one.copies.first?.importBackfill == true)
        // Picked is no way round anything else.
        #expect(plan([W.rkey(old)], ledger: .init(copied: [W.rkey(old)])).skipped["a"] == .deletedHere)
        #expect(plan([W.rkey(old)], rows: [W.row("hand", "2019-03-04")]).sameAs == [W.rkey(old): "hand"])
        func routes(_ picked: Set<String>) -> [String] {
            HealthWorkouts.needsRoute([old, older, new], tracker: W.tracker, routes: .public, rows: [], held: [:], ledger: .init(), overlay: [],
                                      windowStart: W.start, picked: picked, cal: W.cal)
        }
        #expect(routes([]) == ["c"] && routes([W.rkey(old)]) == ["a", "c"])
    }

    @Test func aRowThatIsStoredNow() {
        let out = W.workout("a", "2026-03-04", "08:00:00", km: 5), back = W.workout("b", "2026-03-04", "17:00:00", km: 5)
        let shown = [W.shown(back), W.shown(out)], hand = W.row("hand", "2026-03-04", km: 5)
        func pairs(_ rows: [EntryRef], known: [String: String] = [:]) -> [String: String] { HealthPast.pairs(shown, rows: rows, known: known, cal: W.cal) }
        #expect(pairs([hand]) == [W.rkey(out): "hand"], "one row is one workout")
        #expect(pairs([hand], known: [W.rkey(back): "hand"]).isEmpty, "it is the other one already")
        #expect(pairs([W.row("fit", "2026-03-04", "17:00:30", km: 5.05)]) == [W.rkey(back): "fit"], "imported from a file")
        #expect(pairs([hand, W.row("again", "2026-03-04", km: 5.02)]).count == 2)
        #expect(pairs([W.row("hand", "2026-03-05", km: 5)]).isEmpty && pairs([W.row("hand", "2026-03-04", km: 5.5)]).isEmpty)
        #expect(pairs([W.shown(out)]).isEmpty && pairs([]).isEmpty, "its own copy")
        // Two apps' records of one run are both the row.
        let twin = W.workout("c", "2026-03-04", "08:00:40", km: 5)
        #expect(HealthPast.pairs([W.shown(out), W.shown(twin)], rows: [hand], known: [:], cal: W.cal).count == 2)
        #expect(HealthPast.pairs([W.shown(twin)], rows: [hand], known: [W.rkey(out): "hand"], cal: W.cal) == [W.rkey(twin): "hand"])
    }

    @Test func aDeletedWorkoutsRow() throws {
        func clock(_ uuid: String) -> UInt32 { WorkoutRoute.hash32(HealthWorkouts.sourceID(uuid)) & 0x3ff }
        let gone = "8F4A2C1E-3B5D-4E6F-9A0B-1C2D3E4F5A6B"
        // One of a thousand others has the same ten bits.
        let twin = try #require((0 ..< 20_000).lazy.map { "other-\($0)" }.first { clock($0) == clock(gone) })
        let rows = [W.workout(gone, "2026-03-04"), W.workout(twin, "2020-03-04"), W.workout("b", "2021-03-04")].map(W.shown)
        #expect(clock("b") != clock(gone))
        #expect(HealthPast.maybeGone(rows, deleted: [gone], cal: W.cal) == Set(rows.prefix(2).map(\.rkey)), "only Apple Health can say which")
        #expect(HealthPast.maybeGone(rows, deleted: [gone, "b"], cal: W.cal) == Set(rows.map(\.rkey)))
        #expect(HealthPast.maybeGone(rows, deleted: [], cal: W.cal).isEmpty && HealthPast.maybeGone([], deleted: [gone], cal: W.cal).isEmpty)
        #expect(HealthPast.maybeGone([W.row("hand", "2026-03-04")], deleted: [gone], cal: W.cal).isEmpty)
    }
}
