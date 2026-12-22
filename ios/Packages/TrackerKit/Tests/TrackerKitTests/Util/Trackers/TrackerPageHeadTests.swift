// A workout's week and the head of a tracker's page (docs/ios/port/
// 05-utils-trackers.md §5.5, §5.5.1; check-trackers.mjs). UTC, Sunday 18
// October 2026, 20:20.

import Foundation
import Testing
@testable import TrackerKit

@Suite struct TrackerPageHeadTests {
    typealias B = PageBench
    private let bench = PageBench.metric

    // MARK: A workout's week

    @Test func aWorkoutsWeek() throws {
        let run = B.workout(), runs = B.runs
        let w = try #require(bench.week(run, runs))
        #expect(w == WorkoutWeek(hasDistance: true, held: false, distance: WorkoutDistance(value: "27.5", unit: "km", text: "27.5 km"),
                                 count: 3, countText: "3 runs", goal: nil, streak: nil, lastDate: "2026-10-17"))
        let last = try #require(bench.week(run, runs, offset: -1))
        #expect("\(last.distance?.text ?? "") · \(last.countText)" == "26.7 km · 4 runs")
        #expect(last.lastDate == "2026-10-17", "the latest of any week")
        let a = try PageAccount.load("default")
        #expect(try bench.week(a.t("Strength"), a.e("Strength")) == nil && bench.week(a.t("Run"), a.e("Run")) == nil)
        #expect(bench.week(run, []) == WorkoutWeek(hasDistance: true, held: false,
                                                   distance: WorkoutDistance(value: "0", unit: "km", text: "0 km"), count: 0,
                                                   countText: "0 runs", goal: nil, streak: nil, lastDate: nil))
        #expect(PageBench.imperial.week(run, runs)?.distance == WorkoutDistance(value: "17.09", unit: "mi", text: "17.09 mi"))
        // The owner's pin is read by the owner alone.
        var pinned = run
        pinned.value["fields"] = .array((run.value["fields"]?.arrayValue ?? []).map { f in
            guard var o = f.objectValue, o["key"] == "distance" else { return f }
            o["unitOverride"] = "mi"
            return .object(o)
        })
        #expect(bench.week(pinned, runs)?.distance?.text == "17.09 mi")
        #expect(PageBench.theirs.week(pinned, runs)?.distance?.text == "27.5 km")
    }

    @Test func aWorkoutsWeeklyGoals() throws {
        let goal = try #require(bench.week(B.reach, B.half)?.goal)
        #expect(goal == WorkoutGoal(current: "17.3", target: "40 km", progress: 17.3 / 40, left: "22.7 km", met: false))
        let over = B.half + [B.row(3, "2026-10-17", 25, 7000)]
        let met = try #require(bench.week(B.reach, over)?.goal)
        #expect(met.met && met.left.isEmpty && met.progress == 1)
        #expect(bench.week(B.three, B.runs)?.streak == WorkoutStreak(done: 3, of: 3))
        // A week back, the goal still sums everything since that Monday, as the web does.
        #expect(bench.week(B.reach, B.half, offset: -1)?.goal?.current == "17.3")
        let weekly = B.workout("run", "Running", ["goal": ["type": "streak", "cadence": ["frequency": "weekly"]]])
        #expect(bench.week(weekly, B.runs)?.streak == WorkoutStreak(done: 3, of: 1))
        let daily = B.workout("run", "Running", ["goal": ["type": "streak", "cadence": ["frequency": "daily"]]])
        #expect(bench.week(daily, B.runs)?.streak == nil)
    }

    @Test func aWorkoutWithoutItsDistance() throws {
        let off = try #require(bench.week(B.timed, B.undistanced))
        #expect(!off.hasDistance && off.distance == nil && off.count == 3)
        let held = try #require(bench.week(B.priv, B.undistanced))
        #expect(held.held && held.distance == nil && held.goal == nil && held.count == 3)
        let nowhere = ProjectContext(trackers: [], entriesByTracker: [:], partsState: PartsState(read: false, reachable: false))
        #expect(bench.week(B.priv, B.undistanced, nowhere)?.held == true, "nor where the parts can't be read")
        // Rows carrying their parts, as the owner's joined rows do.
        let joined = B.runs.map { e in
            B.joined(e, part: ["fields": .array((e.value["fields"]?.arrayValue ?? []).filter { $0.objectValue?["key"] == "distance" })])
        }
        #expect(bench.week(B.priv, joined)?.distance?.text == "27.5 km")
        let read = try #require(bench.week(B.priv, B.undistanced, B.read))
        #expect(!read.held && read.distance?.text == "0 km", "the public rows read as they are")
    }

    @Test func aWorkoutsRow() throws {
        let run = B.workout(), runs = B.runs
        #expect(bench.rowWords(run, runs) == "27.5 km this week")
        #expect(PageBench.imperial.rowWords(run, runs) == "17.09 mi this week")
        #expect(bench.rowWords(B.reach, B.half) == "17.3 of 40 km this week")
        #expect(bench.rowWords(B.three, Array(runs.dropLast())) == "2 of 3 runs this week")
        #expect(bench.rowWords(B.timed, B.undistanced) == "3 runs this week")
        #expect(bench.rowWords(run, []) == "No runs yet")
        #expect(bench.rowWords(run, [B.row(1, "2026-09-20", 8, 2600)]) == "0 km this week")
        #expect(bench.rowWords(B.priv, B.undistanced) == "", "never a 0 that reads as none")
        #expect(bench.rowWords(B.workout("swim", "Pool swims"), [B.row(1, "2026-10-14", 1.5, 1680), B.row(2, "2026-10-16", 1, 1200)])
            == "2,500 m this week")
        let a = try PageAccount.load("default")
        #expect(try bench.rowWords(a.t("Strength"), a.e("Strength")) == nil && bench.rowWords(a.t("Run"), a.e("Run")) == nil)
    }

    // MARK: The head

    @Test func theFixturesHeads() throws {
        let a = try PageAccount.load("default")
        let run = try bench.hero(a.t("Run"), a.e("Run"), a.context)
        #expect(run == HeroModel(label: "This week", value: "14.1", unit: "of 20 km", progress: HeroProgress(value: 14.1, max: 20),
                                 note: "5.9 km to go this week."))
        #expect(try bench.head(a.t("Water"), a.e("Water"), a.context) == "Today|5|of 8 glasses|3 glasses to go today.")
        let reno = try bench.hero(a.t("Kitchen reno"), [], a.context)
        #expect(reno.value == "5 of 9" && reno.note.hasPrefix("Next: Splashback"))
        #expect(try bench.hero(a.t("Garden log"), a.e("Garden log")).unit == "notes")
        var journal = try a.t("Garden log")
        journal.value["inputMethod"] = "composer"
        #expect(bench.hero(journal, []).note == "No entries yet.")
    }

    @Test func aRunningClockCountsInTheHead() throws {
        let a = try PageAccount.load("default")
        let reading = try a.t("Reading"), entries = try a.e("Reading")
        #expect(bench.hero(reading, entries).value == "4h 31m")
        #expect(bench.hero(reading, entries, live: 2520).value == "5h 13m")
    }

    @Test func oneFigureUnderASummedGoal() {
        let days = ["05", "06", "12", "13", "14", "15", "16", "17", "18"].map { B.day("2026-10-\($0)", 15) }
        func juice(_ target: Int, _ extra: JSONObject) -> TrackerRef {
            B.record("number", "juice", ["name": "Juice", "inputMethod": "value", "unit": "L", "scale": 1, "goal": .object(([
                "type": "reach", "basis": "value", "aggregation": "sum", "direction": "increase", "targetValue": .int(target),
            ] as JSONObject).merging(extra) { $1 })])
        }
        #expect(bench.head(juice(20, ["period": "day", "scope": "current"]), days) == "Today|1.5|of 2 L|0.5 L to go today.")
        #expect(bench.head(juice(1000, ["period": "month", "scope": "current"]), days)
            == "This month|13.5|of 100 L|86.5 L to go this month.")
        #expect(bench.head(juice(1000, [:]), days) == "So far|13.5|of 100 L|86.5 L to go.")
    }

    @Test(arguments: [[:], ["cadence": ["frequency": "daily"]], ["period": "day", "scope": "current"],
                      ["cadence": ["frequency": "daily"], "period": "day"]] as [JSONObject])
    func aWeightToComeDownTo(_ extra: JSONObject) {
        // The last weigh-in is the figure, whatever cadence another client
        // wrote; never today's 0 read as met before the scales.
        let scale = B.record("number", "scale", ["name": "Scale", "visibility": "public", "inputMethod": "value", "unit": "kg",
                                                 "scale": 1, "goal": .object(([
            "type": "reach", "basis": "value", "aggregation": "latest", "direction": "decrease", "targetValue": 700,
        ] as JSONObject).merging(extra) { $1 })])
        let morning = bench.at(B.utc.make(2026, 9, 18, 7, 0))
        let weighed = [B.day("2026-10-17", 718)]
        #expect(morning.head(scale, weighed) == "Latest|71.8|of 70 kg|1.8 kg to lose.")
        #expect(morning.hero(scale, []).value == nil)
        #expect(!TrackerPage.latestPerDay(scale.goal) && TrackerPage.goalScopeOf(scale.goal) == nil)
        #expect(TrackerPage.goalRowWords(scale, now: morning.now, cal: B.utc, locale: B.en, viewer: morning.viewer) == "70 kg")
        let today = morning.hero(scale, weighed + [B.day("2026-10-18", 699)])
        #expect(today.value == "69.9" && today.note == "At or under 70 kg.")
    }

    @Test func aMeasuredRunsHead() throws {
        let a = try PageAccount.load("default")
        let runs = try B.scaled(a.e("Run"), by: 100_000), weights = try B.scaled(a.e("Weight"), by: 1000)
        let weight = B.record("number", "w", ["name": "Weight", "inputMethod": "value", "dimension": "mass", "unit": "g", "scale": 1],
                              did: B.me)
        func goal(_ g: JSONObject) -> TrackerRef { B.mRun(["goal": .object(g)]) }
        #expect(bench.hero(B.mRun(), runs) == HeroModel(label: "This week", value: "14.10", unit: "of 20 km",
                                                        progress: HeroProgress(value: 14100, max: 20000),
                                                        note: "5.90 km to go this week."), "the bar in record numbers")
        #expect(bench.head(weight, weights) == "Latest|71.4|kg|−0.6 kg this month.")
        #expect(bench.head(goal(["type": "limit", "targetValue": 10_000_000, "cadence": ["frequency": "weekly"]]), runs)
            .hasSuffix("|14.10|of 10 km|Over by 4.10 km this week."))
        let range = bench.hero(goal(["type": "range", "min": 5_000_000, "max": 7_000_000]), runs)
        #expect(range.value == "6.10" && range.unit == "km")
        #expect(bench.hero(goal(["type": "reach", "aggregation": "latest", "direction": "decrease", "targetValue": 5_000_000]), runs)
            .note == "1.10 km to lose.")
        #expect(bench.hero(goal(["type": "streak", "cadence": ["frequency": "daily"]]), runs + [B.day("2026-10-18", 3_000_000)])
            .note == "3.00 km today.")
        let imperial = PageBench.imperial
        #expect(imperial.head(B.mRun(), runs) == "This week|8.76|of 12.43 mi|3.67 mi to go this week.")
        #expect(imperial.head(weight, weights) == "Latest|157.4|lb|−1.3 lb this month.")
        // The owner's pin is read by the owner alone.
        #expect(bench.hero(B.mRun(["unitOverride": "mi"]), runs).unit == "of 12.43 mi")
        #expect(PageBench.theirs.hero(B.mRun(["unitOverride": "mi"]), runs).unit == "of 20 km")
    }

    @Test func connectedAndPickedHeads() throws {
        let c = try PageAccount.load("connected")
        let one = B.entry(["date": "2026-10-18", "value": 1, "auto": true])
        let posts = try bench.hero(c.t("Posts"), [one], c.context)
        #expect("\(posts.value ?? "") \(posts.unit) · \(posts.note)" == "1 post · 1 post this week.")
        let j = try PageAccount.load("journal")
        let sky = try bench.hero(j.t("Sky"), j.e("Sky"))
        #expect(sky.unit == "picks" && sky.note.hasPrefix("Last pick "))
    }

    @Test func aWorkoutsHead() {
        let run = B.workout(), runs = B.runs
        #expect(bench.head(run, runs) == "This week|27.5|km|3 runs.")
        #expect(bench.hero(run, runs).progress == nil)
        let monday = bench.at(B.utc.make(2026, 9, 19, 9, 0))
        #expect(monday.head(run, Array(runs.prefix(9))) == "This week|0|km|Last run Tuesday.")
        #expect(bench.head(run, []) == "This week|null||No runs yet.", "never a false 0")
        #expect(bench.hero(B.reach, B.half) == HeroModel(label: "This week", value: "17.3", unit: "of 40 km",
                                                         progress: HeroProgress(value: 0.4325, max: 1),
                                                         note: "22.7 km to go this week."))
        #expect(bench.hero(B.reach, B.half + [B.row(3, "2026-10-17", 25, 7000)]).note == "Goal reached this week.")
        #expect(bench.head(B.three, Array(runs.dropLast())) == "This week|2|of 3 runs|1 run to go this week.")
        #expect(bench.head(B.three, runs) == "This week|3|of 3 runs|Done for this week.")
        #expect(bench.head(B.timed, B.undistanced) == "This week|3|runs|Last run yesterday.")
        #expect(bench.head(B.priv, B.undistanced) == "This week|null||3 runs.", "held: the count only")
        #expect(PageBench.imperial.head(run, runs) == "This week|17.09|mi|3 runs.")
        #expect(PageBench.imperial.head(B.reach, B.half) == "This week|10.75|of 24.85 mi|14.11 mi to go this week.")
        #expect(bench.head(B.workout("ride", "Cycling"), B.rides) == "This week|71.2|km|2 rides.")
        #expect(bench.head(B.workout("swim", "Pool swims"), B.swims) == "This week|2,500|m|2 swims.")
        let yards = PageBench.imperial.hero(B.workout("swim", "Pool swims"), Array(B.swims.prefix(1)))
        #expect("\(yards.value ?? "") \(yards.unit)" == "1,640 yd")
    }

    // MARK: The head and the pace (check-goal-pace.mjs; London, Thursday 17 December 2026)

    typealias G = GoalPaceTests
    private func paced(_ now: Date = G.NOW) -> PageBench {
        PageBench(viewer: G.viewer, now: now, cal: G.london, locale: G.en)
    }

    @Test func thePaceInTheHead() {
        let mark = 22.0 / 24
        #expect(paced().hero(G.T, G.BOOK_DAYS) == HeroModel(
            label: "So far", value: "23", unit: "of 24 books", progress: HeroProgress(value: 23, max: 24, mark: mark),
            note: "1 books to go, on pace for Dec 31."))
        let open = paced().hero(G.books(G.booksGoal(drop: ["deadline"])), G.BOOK_DAYS)
        #expect(open.note == "1 books to go." && open.progress == HeroProgress(value: 23, max: 24))
        let since = paced().hero(G.books(G.booksGoal(["countFrom": "start"])), G.BOOK_DAYS)
        #expect(since == HeroModel(label: "Since Jan 1", value: "20", unit: "of 24 books",
                                   progress: HeroProgress(value: 20, max: 24, mark: mark),
                                   note: "4 books to go, 2 books behind the pace for Dec 31."))
        #expect(paced().hero(G.books(G.booksGoal(["countFrom": "all"])), G.BOOK_DAYS).label == "So far")
        let behind = paced().hero(G.T, Array(G.BOOK_DAYS.prefix(9)))
        #expect(behind.value == "19" && behind.note == "5 books to go, 3 books behind the pace for Dec 31."
            && behind.progress?.mark == mark)
        #expect(paced(G.LATER).hero(G.T, G.BOOK_DAYS) == HeroModel(
            label: "So far", value: "23", unit: "of 24 books", progress: HeroProgress(value: 23, max: 24),
            note: "1 books to go, past Dec 31, 2026."), "no mark once past")
        let met = paced().hero(G.T, G.BOOK_DAYS + [G.day("2026-12-14", 2)])
        #expect(met.value == "25" && met.note == "Goal reached." && met.progress == HeroProgress(value: 24, max: 24))
    }

    @Test func whereTheHeadCountsFrom() {
        let plain = G.books(["type": "reach", "aggregation": "sum", "targetValue": 30, "countFrom": "start",
                             "startDate": G.stamp("2025-01-01")])
        #expect(paced().hero(plain, [G.day("2025-12-15", 5), G.day("2026-12-15", 1)]).label == "Since Jan 1, 2025")
        let weekly = G.books(["type": "reach", "aggregation": "sum", "targetValue": 3, "scope": "current", "period": "week",
                              "countFrom": "start", "startDate": G.stamp("2026-01-01")])
        #expect(paced().hero(weekly, [G.day("2026-12-15", 1)]).label == "This week")
        var latest = G.weightGoal
        latest["countFrom"] = "start"
        latest["startDate"] = G.stamp("2026-10-01")
        latest["deadline"] = G.stamp("2026-12-31")
        #expect(paced().hero(G.weight(latest), [G.day("2026-12-15", 780)]) == HeroModel(
            label: "Latest", value: "78.0", unit: "of 75 kg", progress: nil,
            note: "3.0 kg to lose, 0.4 kg behind the pace for Dec 31."))
        // check-trackers' Films: since the start, 4 of 8.
        let filmsGoal: JSONObject = ["type": "reach", "aggregation": "sum", "direction": "increase", "targetValue": 12,
                                     "countFrom": "start", "startDate": G.stamp("2026-11-01"), "deadline": G.stamp("2027-01-31")]
        let films = [G.day("2026-09-01", 4), G.day("2026-11-05", 1), G.day("2026-11-20", 2), G.day("2026-12-10", 1)]
        func tracker(_ g: JSONObject) -> TrackerRef { G.books(g, ["name": "Films", "unit": "films"]) }
        let h = paced().hero(tracker(filmsGoal), films)
        #expect([h.label, h.value, h.unit] == ["Since Nov 1", "4", "of 12 films"])
        var all = filmsGoal
        all["countFrom"] = nil
        #expect(paced().hero(tracker(all), films).label == "So far")
    }

    @Test func aReadingsPaceInTheHead() {
        #expect(paced().hero(G.weight(G.weightGoal), G.READS).note == "3.0 kg to lose, 1.9 kg behind the pace for Dec 31.")
        var missed = G.weightGoal
        missed["checkpoints"] = [["value": 770, "date": G.stamp("2026-11-15")]]
        #expect(paced().hero(G.weight(missed), G.READS).note == "3.0 kg to lose, 1.7 kg behind the pace for Dec 31.",
                "judged from the missed checkpoint's own figure")
        let dated = G.books(G.booksGoal(["checkpoints": [["value": 10, "date": G.stamp("2026-06-30")],
                                                         ["value": 22, "date": G.stamp("2026-10-31")]]], drop: ["deadline"]))
        #expect(paced(G.SEP).hero(dated, G.upTo(G.BOOK_DAYS, "2026-09-15")).note == "4 books to go, on pace for 22 books by Oct 31.")
    }

    // MARK: Books and Films (check-library.mjs; Los Angeles and London)

    @Test(arguments: ["America/Los_Angeles", "Europe/London"])
    func aLibrarysHead(_ zone: String) throws {
        let cal = JSCalendar(timeZone: try #require(TimeZone(identifier: zone)))
        let page = PageBench(now: cal.make(2026, 11, 17, 18, 30), cal: cal)
        let books = try B.library("books", "Books"), films = try B.library("films", "Films")
        #expect(page.hero(books, [B.day("2026-12-03", 1), B.day("2026-12-10", 2), B.day("2026-03-01", 1), B.day("2025-12-31", 4)])
            == HeroModel(label: "This year", value: "4", unit: "books", progress: nil, note: "3 this month."))
        #expect(page.head(films, []) == "This year|0|films|Nothing watched yet.")
        #expect(page.head(films, [B.day("2026-03-01", 1)]) == "This year|1|film|None watched this month.")
        #expect(page.head(books, [B.day("2026-03-01", 1)]) == "This year|1|book|None finished this month.")
        let goal: JSONObject = ["goal": ["type": "reach", "aggregation": "sum", "targetValue": 24, "cadence": ["frequency": "yearly"]]]
        let seen = ["2025-11-02", "2026-10-07", "2026-12-03"].map { B.entry(["date": .string($0), "value": 1, "auto": true], rkey: $0) }
        #expect(try page.hero(B.library("books", "Books", goal), seen) == HeroModel(
            label: "So far", value: "3", unit: "of 24", progress: HeroProgress(value: 3, max: 24), note: "21 to go."))
        let picked: JSONObject = ["unit": "books", "scale": 0, "goal": ["type": "reach", "aggregation": "sum", "targetValue": 52]]
        #expect(try page.hero(B.library("books", "Books", picked), [B.day("2026-12-17", 1)]) == HeroModel(
            label: "So far", value: "1", unit: "of 52 books", progress: HeroProgress(value: 1, max: 52), note: "51 books to go."))
    }
}
