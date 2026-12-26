// `BoardTiles` (docs/ios/port/05-utils-trackers.md §2.13, vectors §5.9):
// `scripts/check-trackers.mjs`'s rows and tiles over its fixture, and "one
// figure everywhere"; `check-journalboard.mjs`'s measured tiles and routes;
// `check-home.mjs`'s workout row and tile; `check-library.mjs`'s Books and
// Films; `check-tracker-form.mjs`'s preview. The pace on both is
// `BoardTilesPaceTests`', the lines under a row `RowMetricLinesTests`'.

import Foundation
import Testing
@testable import TrackerKit

@Suite struct BoardTilesTests {
    typealias B = PageBench
    let bench = PageBench.metric

    static func with(_ t: TrackerRef, _ extra: JSONObject) -> TrackerRef {
        var t = t
        t.value.merge(extra) { $1 }
        return t
    }

    // MARK: The fixture's rows (D4)

    @Test func theFixturesRows() throws {
        let a = try PageAccount.load("default")
        for (name, row) in [
            ("Water", "5 of 8 glasses"), ("Stretch", "5-day streak"), ("Mood", "Not rated yet · off your profile"),
            ("Run", "14.1 of 20 km this week"), ("Strength", "2 of 3 sessions this week"), ("Garden log", "Last note Thursday"),
            ("Reading", "1h 06m today"), ("Kitchen reno", "5 of 9 steps"), ("Meditate", "13-day streak"), ("Weight", "71.4 kg today"),
        ] {
            #expect(try bench.row(a.t(name), a.e(name), a.context) == row)
        }
        let reading = try a.t("Reading")
        let clock = RunningClock(trackerUri: reading.uri, startedAt: "2026-10-18T19:38:00.000Z")
        #expect(try bench.row(reading, a.e("Reading"), a.context, running: clock, live: 42 * 60) == "Running · 42m")
        // Another tracker's clock leaves it be.
        #expect(try bench.row(a.t("Run"), a.e("Run"), a.context, running: clock, live: 42 * 60) == "14.1 of 20 km this week")
        // Without today the row reads the week.
        let past = try a.e("Reading").filter { $0.value["date"] != "2026-10-18" }
        #expect(bench.row(reading, past).split(separator: " · ").first?.hasSuffix("this week") == true)
        let archived = try Self.with(a.t("Run"), ["archivedAt": "2026-10-10T10:00:00Z"])
        #expect(try bench.row(archived, a.e("Run")) == "Archived Oct 10")
    }

    // MARK: The fixture's tiles (D5, DD3)

    @Test func theFixturesTiles() throws {
        let a = try PageAccount.load("default")
        func tile(_ name: String, week: Int = 0) throws -> TileModel { try bench.tile(a.t(name), a.e(name), week: week, a.context) }

        let run = try tile("Run"), bars = try #require(run.bars)
        #expect(run.kind == .bars && run.figure == "14.1 of 20 km")
        #expect(bars.pending == .amount(5.9) && bars.values.compactMap { $0 } == [8, 6.1])
        #expect(bars.labels == ["M", "T", "W", "T", "F", "S", "S"] && bars.longLabels.last == "Sunday" && bars.todayIndex == 6)

        let water = try tile("Water")
        guard case .ring(let value, let max, _)? = water.chart else { Issue.record("Water is a ring"); return }
        #expect(water.kind == .ring && value == 5 && max == 8)
        #expect(water.action == TileActionModel(kind: .step, step: 1, label: "Add 1 to Water"))

        let stretch = try tile("Stretch")
        #expect(stretch.kind == .boxes && stretch.figure == "5 days running")
        #expect(stretch.chart == .boxes([.missed, .done, .done, .done, .done, .done, .pending]))

        let mood = try tile("Mood")
        #expect(mood.kind == .line && mood.meta == "Average 3.3 · not rated today" && mood.metaShort == "Average 3.3")

        let strength = try tile("Strength")
        #expect(strength.kind == .session && strength.meta == "2 of 3 this week")
        #expect(strength.session?.rows == ["Squat 5×5 · 80 kg", "Bench 5×5 · 55 kg"], "Thursday's rows")

        let garden = try tile("Garden log")
        guard case .quote(_, let when)? = garden.chart else { Issue.record("Garden log is its last note"); return }
        #expect(garden.kind == .quote && when == "Thursday")

        let weight = try tile("Weight")
        #expect(weight.kind == .trend && weight.meta == "−0.6 kg this month")

        let reading = try tile("Reading")
        #expect(reading.kind == .split && reading.value == "4h 31m")

        let kitchen = try tile("Kitchen reno")
        #expect(kitchen.kind == .steps && kitchen.caption == "Next: Splashback")
        guard case .steps(let steps, let columns)? = kitchen.chart else { Issue.record("a project is steps"); return }
        #expect(steps.count == 9 && steps.count { $0 == .done } == 5 && columns == 9)

        // Last week has no pending bar, and its own total.
        let last = try tile("Run", week: -1)
        #expect(last.value == "19.8" && last.bars?.pending == MiniBarsGeometry.Pending.none && last.bars?.todayIndex == nil)
    }

    @Test func aProjectsNextStep() {
        func project(_ steps: JSONValue...) -> TileModel {
            bench.tile(B.record("project", "p", ["name": "Shed", "milestones": .array(steps)]), [])
        }
        let half = project(["id": "a", "title": "Dig", "done": true], ["id": "b", "title": "Pour"])
        #expect(half.caption == "Next: Pour" && half.summary == "Shed, 1 of 2 steps done, next Pour")
        // With no title both have words; the web's summary says "next undefined".
        let untitled = project(["id": "a", "title": "Dig", "done": true], ["id": "b", "title": ""])
        #expect(untitled.caption == "Next: a step" && untitled.summary == "Shed, 1 of 2 steps done, next a step")
        #expect(project(["id": "b"]).summary == "Shed, 0 of 1 steps done, next a step")
        #expect(project(["id": "a", "title": "Dig", "done": true]).caption == "Every step is done")
        #expect(project() == TileModel(note: "No steps yet", summary: "Shed, no steps yet"))
    }

    @Test func aListsPicks() throws {
        let a = try PageAccount.load("journal")
        let sky = try a.t("Sky"), picks = try a.e("Sky")
        #expect(bench.row(sky, picks).hasPrefix("Last pick "))
        #expect(bench.tile(sky, picks).meta.hasSuffix("picks this week"))
    }

    // MARK: One figure everywhere (check-trackers' review fixes)

    @Test(arguments: [("day", "0.5 L to go today"), ("month", "86.5 L to go this month"), ("all", "86.5 L to go")])
    func aSummedGoalThatIsNotWeekly(_ period: String, _ note: String) {
        let days = ["05", "06", "12", "13", "14", "15", "16", "17", "18"].map { B.day("2026-10-\($0)", 15) }
        var goal: JSONObject = ["type": "reach", "basis": "value", "aggregation": "sum", "direction": "increase",
                                "targetValue": period == "day" ? 20 : 1000]
        if period != "all" { goal.merge(["period": .string(period), "scope": "current"]) { $1 } }
        let juice = B.record("number", period, ["name": "Juice", "inputMethod": "value", "unit": "L", "scale": 1, "goal": .object(goal)])
        let head = bench.hero(juice, days), tile = bench.tile(juice, days)
        #expect(tile.value == head.value && tile.note == note)
        #expect(bench.row(juice, days).hasPrefix("\(head.value ?? "nil") of"))
    }

    /// A latest target that isn't per day reads the last reading, never a
    /// false 0, whatever cadence another client wrote.
    @Test(arguments: [[:], ["cadence": ["frequency": "daily"]], ["period": "day", "scope": "current"],
                      ["cadence": ["frequency": "daily"], "period": "day"]] as [JSONObject])
    func aWeightToComeDownTo(_ extra: JSONObject) {
        let scale = B.record("number", "scale", ["name": "Scale", "visibility": "public", "inputMethod": "value", "unit": "kg", "scale": 1,
                                                 "goal": .object(([
            "type": "reach", "basis": "value", "aggregation": "latest", "direction": "decrease", "targetValue": 700,
        ] as JSONObject).merging(extra) { $1 })])
        let morning = bench.at(B.utc.make(2026, 9, 18, 7, 0)), weighed = [B.day("2026-10-17", 718)]
        #expect(morning.row(scale, weighed) == "71.8 of 70 kg")
        #expect(morning.tile(scale, weighed).figure == "71.8 kg")
        #expect(morning.row(scale, weighed + [B.day("2026-10-18", 699)]) == "69.9 of 70 kg")
    }

    // MARK: In each viewer's units (check-journalboard.mjs; London)

    static let london = JSCalendar(timeZone: TimeZone(identifier: "Europe/London")!)
    static let evening = london.make(2026, 9, 18, 20, 20)
    static func board(_ system: UnitSystem = .metric, at now: Date = evening) -> PageBench {
        PageBench(viewer: UnitsViewer(system: system, did: B.me), now: now, cal: london)
    }
    /// `day(d, real, scale, h)`.
    static func reading(_ d: Int, _ value: Int, hour: Int = 19) -> EntryRef {
        B.entry(["date": .string("2026-10-\(d < 10 ? "0" : "")\(d)"), "value": .int(value),
                 "createdAt": .string(ISOTime.string(london.make(2026, 9, d, hour)))], rkey: "d\(d)")
    }
    static func measured(_ name: String, _ dimension: String, _ more: JSONObject = [:]) throws -> TrackerRef {
        let fields = try #require(Units.measureFields(dimension, picked: nil, system: .metric))
        return B.record("number", name, (["name": .string(name), "inputMethod": "value"] as JSONObject)
            .merging(fields) { $1 }.merging(more) { $1 })
    }
    static func weekly(_ target: Int) -> JSONValue {
        ["type": "reach", "aggregation": "sum", "period": "week", "scope": "current", "targetValue": .int(target)]
    }

    @Test func aMeasuredRun() throws {
        let run = try Self.measured("Run km", "distance", ["goal": Self.weekly(20_000_000)])
        let open = Self.with(run, ["visibility": "public"])
        let week = [Self.reading(12, 5_500_000), Self.reading(14, 8_000_000), Self.reading(16, 600_000)]
        let km = Self.board().tile(run, week), bars = try #require(km.bars)
        #expect(km.kind == .bars && km.figure == "14.10 of 20 km" && km.note == "5.90 km to go")
        #expect(km.summary == "Run km, 14.10 of 20 km this week, 5.90 km to go")
        #expect(bars.label == "Run km this week: Monday 5.50 km, Wednesday 8.00 km, Friday 0.60 km. 5.90 km to go")
        #expect(bars.format?.text(5500, viewer: Self.board().viewer, locale: B.en) == "5.50 km")
        // The bars and the pending one stay metres.
        #expect(bars.values == [5500, nil, 8000, nil, 600, nil, nil] && bars.pending == .amount(5900))
        #expect(Self.board().row(open, week) == "14.10 of 20 km this week")

        let miles = Self.board(.imperial).tile(run, week), mileBars = try #require(miles.bars)
        #expect(miles.figure == "8.76 of 12.43 mi" && miles.note == "3.67 mi to go")
        #expect(mileBars.label == "Run km this week: Monday 3.42 mi, Wednesday 4.97 mi, Friday 0.37 mi. 3.67 mi to go")
        var same = mileBars
        same.label = bars.label
        same.format = bars.format
        #expect(same == bars, "the same bars")
        #expect(Self.board(.imperial).row(open, week) == "8.76 of 12.43 mi this week")

        let next = Self.board(at: Self.london.make(2026, 9, 25, 20)).tile(run, week, week: -1)
        #expect(next.value == "14.10" && next.summary == "Run km, 14.10 of 20 km last week, 5.90 km to go")

        // A free-text Run, km at scale 1, never converts.
        let free = B.record("number", "run", ["name": "Run", "inputMethod": "value", "unit": "km", "scale": 1, "color": "brick",
                                              "goal": Self.weekly(200)])
        let typed = Self.board(.imperial).tile(free, [Self.reading(12, 55), Self.reading(14, 80), Self.reading(16, 6)])
        #expect(typed.figure == "14.1 of 20 km" && typed.note == "5.9 km to go")
    }

    @Test func aMeasuredWeight() throws {
        let weight = try Self.measured("Weight kg", "mass"), open = Self.with(weight, ["visibility": "public"])
        let readings = [Self.reading(1, 720_000, hour: 7), Self.reading(10, 718_000, hour: 7), Self.reading(18, 714_000, hour: 7)]
        let kg = Self.board().tile(weight, readings)
        #expect(kg.kind == .trend && kg.figure == "71.4 kg" && kg.meta == "−0.6 kg this month")
        guard case .trend(let values, _, let label)? = kg.chart else { Issue.record("a weight is a trend"); return }
        #expect(label == "Weight kg this month, from 72.0 kg to 71.4 kg" && values == [72000, 71800, 71400])
        #expect(Self.board().tile(weight, [Self.reading(1, 714_000), Self.reading(18, 714_200)]).meta == "No change this month")
        #expect(Self.board().row(open, readings) == "71.4 kg today")
        let lb = Self.board(.imperial).tile(weight, readings)
        #expect(lb.figure == "157.4 lb" && lb.meta == "−1.3 lb this month")
        #expect(Self.board(.imperial).row(open, readings) == "157.4 lb today")
    }

    // MARK: A workout's route on its tile (P8.6)

    /// A made-up 10 km loop, as `WorkoutRoute.storedRoute` keeps it.
    private static let loop: [GeoPoint] = (0 ..< 400).map { i in
        let a = 2 * Double.pi * Double(i) / 399, r = 10000 / (2 * Double.pi)
        return GeoPoint(lat: 10 + r * sin(a) / 111_320, lon: 20 + r * (1 - cos(a)) / (111_320 * cos(10 * Double.pi / 180)))
    }
    private static func running(_ more: JSONObject = [:]) -> TrackerRef {
        var t = B.workout("run", "Running", (["color": "brick"] as JSONObject).merging(more) { $1 })
        t.value["metrics"] = nil
        return t
    }
    private static func routed(_ d: Int, _ km: Double, _ secs: Int, _ more: JSONObject = [:]) -> EntryRef {
        B.entry(([
            "date": .string("2026-10-\(d)"), "createdAt": .string(ISOTime.string(london.make(2026, 9, d, 7))),
            "fields": [["key": "distance", "value": .int(Int(jsRound(km * 1e6)))], ["key": "moving", "value": .int(secs)]],
        ] as JSONObject).merging(more) { $1 }, rkey: "r\(d)")
    }

    @Test func aWorkoutsRouteOnItsTile() throws {
        let pub = try #require(WorkoutRoute.storedRoute(Self.loop, visibility: .public))
        let priv = try #require(WorkoutRoute.storedRoute(Self.loop, visibility: .private))
        #expect(WorkoutRoute.isPublicRoute(pub) && WorkoutRoute.isRouteShape(priv))
        let on = Self.running(["routes": ["visibility": "public"]]), off = Self.running(), bench = Self.board()
        let route: JSONObject = ["route": .object(pub.raw), "auto": true]
        let rows = [Self.routed(13, 10.2, 3130, route), Self.routed(15, 7.3, 2190), Self.routed(17, 10, 3000, route)]
        let bare = rows.map { e in
            var e = e
            e.value["route"] = nil
            return e
        }
        let drawn = bench.tile(on, rows), plain = bench.tile(off, rows)
        let line = try #require(pub.polyline)
        #expect(drawn.kind == .session)
        #expect(drawn.session?.route == RouteDrawing(polyline: line, label: "Route of the run yesterday, 10 km", isPrivate: false))
        // Less the route, the tile is the one with routes off.
        var rest = drawn
        rest.chart = drawn.session.map { .session(when: $0.when, rows: $0.rows) }
        #expect(rest == plain && plain == bench.tile(off, bare))
        #expect(plain.figure == "27.5 km" && plain.meta == "3 runs this week")
        #expect(plain.chart == .session(when: "Yesterday", rows: ["10 km · 50:00 · 5:00 /km"]))
        #expect(plain.summary == "Running, 27.5 km this week, 3 runs. Last run yesterday: 10 km · 50:00 · 5:00 /km")
        // A newer row without one: the rows, never an older route.
        #expect(bench.tile(on, rows + [Self.routed(18, 5, 1500)]).session?.route == nil)
        // A private route is its owner's, from the part.
        let mine = Self.running(["routes": ["visibility": "private"]]), row = Self.routed(17, 10, 3000, ["auto": true])
        #expect(bench.tile(mine, [B.joined(row, part: ["fields": [], "route": .object(priv.raw)])]).session?.route?.polyline == priv.polyline)
        #expect(bench.tile(mine, [row]).session?.route == nil, "not while the part isn't joined")
        // A plain form is untouched, whatever its rows carry.
        var form = Self.running()
        for key in ["entryMode", "sport", "color"] { form.value[key] = nil }
        form.value["name"] = "Log"
        let log = bench.tile(form, bare)
        #expect(log == bench.tile(form, rows) && log == bench.tile(Self.with(form, ["routes": ["visibility": "public"]]), rows))
    }

    // MARK: A workout's row and tile (check-home.mjs)

    typealias W = HomeModelTests

    @Test func aWorkoutsRow() {
        let bench = Self.board()
        func row(_ t: TrackerRef, _ entries: [EntryRef], _ ctx: ProjectContext? = nil, _ b: PageBench? = nil) -> String {
            (b ?? bench).row(t, entries, ctx)
        }
        let run = W.workout(), first3 = Array(W.runs.prefix(3))
        #expect(row(run, W.runs) == "27.5 km this week")
        #expect(row(W.workout(goal: W.weekly40), first3) == "17.3 of 40 km this week")
        #expect(row(W.workout(goal: W.weekly3), first3) == "2 of 3 runs this week")
        #expect(row(W.workout(keys: ["moving", "hr"]), W.runs) == "3 runs this week")
        #expect(row(run, []) == "No runs yet" && row(W.workout("ride", "Cycling"), []) == "No rides yet")
        // A private distance not read yet: no figure, never 0.
        let held = W.workout(privately: "distance")
        let unread = ProjectContext(trackers: [], entriesByTracker: [:], partsState: PartsState(read: false, reachable: true))
        #expect(row(held, W.runs, unread) == "" && row(held, W.runs, B.read) == "27.5 km this week")
        #expect(row(W.workout(visibility: "unlisted"), W.runs) == "27.5 km this week · off your profile")
        #expect(row(run, W.runs, nil, Self.board(.imperial)) == "17.09 mi this week")
        let swim = W.workout("swim", "Pool swims"), swims = [W.row(1, "2026-10-14", 1.5, 1680), W.row(2, "2026-10-16", 1, 1200)]
        #expect(row(swim, swims) == "2,500 m this week" && row(swim, swims, nil, Self.board(.imperial)) == "2,734 yd this week")
    }

    @Test func aWorkoutsTile() {
        let bench = Self.board(), run = W.workout(), first3 = Array(W.runs.prefix(3))
        let m = bench.tile(run, W.runs)
        #expect(m.kind == .session && m.figure == "27.5 km" && m.meta == "3 runs this week")
        #expect(m.compact == TileCompact(value: "27.5", unit: "km this week", caption: "Last run yesterday"))
        #expect(m.chart == .session(when: "Yesterday", rows: ["10.2 km · 52:10 · 5:07 /km"]))
        #expect(m.summary == "Running, 27.5 km this week, 3 runs. Last run yesterday: 10.2 km · 52:10 · 5:07 /km")
        let last = bench.tile(run, W.runs, week: -1)
        #expect(last.figure == "5 km" && last.meta == "1 run last week" && last.compact?.unit == "km last week")
        #expect(last.session?.rows == ["5 km · 26:40 · 5:20 /km"] && last.compact?.caption.hasPrefix("Last run ") == true)
        let reach = bench.tile(W.workout(goal: W.weekly40), W.runs)
        #expect(reach.figure == "27.5 of 40 km" && reach.compact?.unit == "of 40 km this week")
        let streak = bench.tile(W.workout(goal: W.weekly3), first3)
        #expect(streak.value == "" && streak.meta == "2 of 3 runs this week")
        #expect(streak.compact?.value == "2" && streak.compact?.unit == "of 3 runs this week")
        let unread = ProjectContext(trackers: [], entriesByTracker: [:], partsState: PartsState(read: false, reachable: true))
        let held = bench.tile(W.workout(privately: "distance"), W.runs, unread)
        #expect(held.value == "" && held.meta == "3 runs this week" && held.compact?.value == "3" && held.compact?.unit == "runs this week")
        let none = bench.tile(run, [])
        #expect(none.kind == .text && none.note == "No runs yet" && none.summary == "Running, no runs yet")
        let miles = Self.board(.imperial).tile(run, W.runs)
        #expect(miles.figure == "17.09 mi" && miles.session?.rows == ["6.34 mi · 52:10 · 8:14 /mi"])
    }

    // MARK: Books and Films (check-library.mjs; Los Angeles and London)

    @Test(arguments: ["America/Los_Angeles", "Europe/London"])
    func aLibrary(_ zone: String) throws {
        let cal = JSCalendar(timeZone: try #require(TimeZone(identifier: zone)))
        let page = PageBench(now: cal.make(2026, 11, 17, 18, 30), cal: cal)
        let read = ["2025-11-02", "2026-10-07", "2026-12-03"].map { B.entry(["date": .string($0), "value": 1, "auto": true], rkey: $0) }
        func books(_ more: JSONObject = [:]) throws -> TrackerRef {
            try B.library("books", "Books", (["visibility": "public"] as JSONObject).merging(more) { $1 })
        }
        let films = try B.library("films", "Films", ["visibility": "public"])
        // This year's count: never "today", never "automatic".
        #expect(try page.row(books(), read) == "2 books this year" && page.row(films, []) == "Nothing watched yet")
        #expect(try page.row(books(["visibility": "unlisted"]), read) == "2 books this year · off your profile")
        var kept = try books()
        kept.space = "at://did:plc:reader/space/to.atpota.tracker.personal/self"
        #expect(page.row(kept, read) == "2 books this year · private space")
        // Another app counted on its own still says so.
        let posts = B.record("number", "posts", ["name": "Posts", "inputMethod": "value", "visibility": "public", "connection": [
            "collection": "app.bsky.feed.post", "metric": "count", "connectedAt": "2026-12-01T10:00:00Z",
        ]])
        #expect(page.row(posts, []) == "0 today · automatic")

        let year = TileModel(kind: .text, value: "2", unit: "books this year", note: "1 this month",
                             summary: "Books, 2 books this year. 1 this month.")
        #expect(try page.tile(books(), read) == year && page.tile(books(), read, week: 1) == year, "last week reads the same year")
        let none = page.tile(films, [])
        #expect(none.figure == "0 films this year" && none.note == "Nothing watched yet")
        #expect(none.summary == "Films, 0 films this year. Nothing watched yet.")

        // With a goal it is the goal's reading.
        func goal(_ target: Int, _ more: JSONObject = [:]) -> JSONObject {
            ["goal": .object((["type": "reach", "aggregation": "sum", "targetValue": .int(target)] as JSONObject).merging(more) { $1 })]
        }
        let yearly = try books(goal(24, ["cadence": ["frequency": "yearly"]]))
        #expect(page.row(yearly, read) == "3 of 24", "a total with no scope counts every one, 2025's too")
        #expect(try page.row(books(goal(24, ["period": "month", "scope": "current"])), read) == "1 of 24 this month")
        let tile = page.tile(yearly, read)
        #expect(tile.figure == "3 of 24" && tile.note == "21 to go" && tile.summary == "Books, 3 of 24 so far, 21 to go")
        // As New tracker writes it, with its unit.
        let picked = try books(goal(52).merging(["unit": "books", "scale": 0]) { $1 }), today = [B.day("2026-12-17", 1)]
        #expect(page.row(picked, today) == "1 of 52 books")
        let first = page.tile(picked, today)
        #expect(first.figure == "1 of 52 books" && first.note == "51 books to go")
        #expect(first.summary == "Books, 1 of 52 books so far, 51 books to go")
    }

    /// One is "1 film" wherever the unit the app wrote follows the figure.
    @Test func oneFilm() throws {
        let page = Self.board(at: Self.london.make(2026, 11, 17, 18, 30)), today = [B.day("2026-12-17", 1)]
        func films(_ goal: JSONValue) throws -> TrackerRef {
            try B.library("films", "Films", ["unit": "films", "scale": 0, "visibility": "public", "goal": goal])
        }
        let streak = try films(["type": "streak", "cadence": ["frequency": "weekly", "timesPerPeriod": 2]])
        #expect(page.row(streak, today) == "1 film today" && page.hero(streak, today).note == "1 film today.")
        #expect(page.tile(streak, today).unit == "film" && page.tile(streak, today).note == "Today. 1 film this week")
        let limit = try films(["type": "limit", "targetValue": 3, "cadence": ["frequency": "weekly"]])
        #expect(page.row(limit, today) == "1 film today")
        #expect(page.head(limit, today) == "This week|1|of 3 films|2 films left this week.")
        #expect(page.tile(limit, today).unit == "of 3 films" && page.tile(limit, today).note == "this week")
    }

    // MARK: Filled in by Apple Health (C-8, C-214)

    @Test func filledInFromHealth() throws {
        let a = try PageAccount.load("default")
        let water = try Self.with(a.t("Water"), ["health": ["metric": "water", "direction": "both"]]), entries = try a.e("Water")
        #expect(bench.row(water, entries) == "5 of 8 glasses · automatic" && bench.tile(water, entries).action == nil, "no plus")
        // One it only saves to is logged by hand.
        let saved = Self.with(water, ["health": ["metric": "water", "direction": "write"]])
        #expect(bench.row(saved, entries) == "5 of 8 glasses" && bench.tile(saved, entries).action?.kind == .step)
        // A sensitive type's link is only on this device.
        let mood = try a.t("Mood")
        let held = HealthDeviceEntry(syncHere: true, metric: "stateOfMind", localLink: ["metric": "stateOfMind", "direction": "read"])
        #expect(try bench.row(mood, a.e("Mood"), device: held) == "Not rated yet · automatic · off your profile")
        // A workout's link never makes it automatic.
        let run = W.workout(), linked = Self.with(run, ["health": ["metric": "workout", "direction": "read"]])
        #expect(Self.board().row(linked, W.runs) == "27.5 km this week")
    }

    // MARK: The preview in New tracker and settings (check-tracker-form.mjs)

    @Test func thePreviewsTile() throws {
        typealias F = TrackerForm
        let goal: JSONValue = ["type": "reach", "aggregation": "latest", "targetValue": 8, "cadence": ["frequency": "daily"]]
        let stored = B.record("number", "water", ["name": "Water", "inputMethod": "counter", "unit": "glasses", "goal": goal,
                                                  "createdAt": "2026-08-01T10:00:00Z"], did: B.me)
        let draft = F.draftFromTracker(stored, viewer: bench.viewer, cal: B.utc)
        let shown = F.previewTracker(stored, draft, fields: F.settingsPatch(draft, draft, stored, system: .metric, cal: B.utc))
        let entries = [(12, 8), (13, 7), (14, 8), (15, 6), (16, 8), (17, 8), (18, 5)].map { B.day("2026-10-\($0.0)", $0.1) }
        guard case .ring(let value, let max, _)? = bench.tile(shown, entries).chart else { Issue.record("a ring"); return }
        #expect(value == 5 && max == 8 && bench.row(shown, entries).hasPrefix("5 of 8 glasses"))
        var open = draft
        open.goal = nil
        #expect(bench.tile(F.previewTracker(stored, open), entries).kind == .bars, "no goal: the week as bars")
        // A form with rows reads its last session.
        let strength = B.record("dataset", "s", ["name": "Strength", "fields": [
            ["key": "exercise", "label": "Exercise", "type": "text"], ["key": "sets", "label": "Sets", "type": "number"],
        ]], did: B.me)
        let row = B.entry(["date": "2026-10-18", "trackerKind": "dataset", "createdAt": "2026-10-18T18:00:00.000Z",
                           "fields": [["key": "exercise", "text": "Squat"], ["key": "sets", "value": 5]]], rkey: "r1")
        let form = bench.tile(F.previewTracker(strength, F.draftFromTracker(strength, viewer: bench.viewer, cal: B.utc)), [row])
        #expect(form.kind == .session && form.session?.rows.count == 1)
    }

    // MARK: The week a board shows

    @Test func theWeekABoardShows() {
        let week = BoardTiles.boardWeek(bench.now, cal: B.utc), last = BoardTiles.boardWeek(bench.now, weekOffset: -1, cal: B.utc)
        #expect(week.cols.map(\.key) == (12 ... 18).map { "2026-10-\($0)" } && week.cols.last?.today == true)
        #expect(last.cols.map(\.key).first == "2026-10-05" && last.cols.map(\.key).last == "2026-10-11")
        #expect(last.cols.allSatisfy { !$0.today })
    }
}
