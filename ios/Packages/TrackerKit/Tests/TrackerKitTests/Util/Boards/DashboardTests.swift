import Foundation
import Testing
import TrackerKit
#if canImport(Darwin)
import Darwin
#elseif canImport(Glibc)
import Glibc
#endif

/// `Dashboard` against utils/dashboard.js: 05 §5.10's boards part, which is
/// check-journalboard's boards and charts groups (with `now` pinned to a
/// Sunday evening in London, where the bench reads the real clock), then
/// every row of `js-boards-dashboards.json`, `js-boards-rates.json` and
/// `js-boards-tiles.json`.
@Suite struct DashboardTests {
    typealias F = JSBoardsFixture
    static let cal = F.london
    static let locale = F.locale
    static let did = "did:plc:checkjournal"
    /// Sunday 18 October 2026, 20:20 in London: the bench's `NOW`, pinned.
    static let now = cal.make(2026, 9, 18, 20, 20)

    static func ago(_ n: Int, _ h: Int = 20, _ m: Int = 0) -> Date {
        cal.make(2026, 9, 18 - n, h, m)
    }

    static func key(_ d: Date) -> String { cal.dayKey(d) }

    static func uri(_ collection: String, _ rkey: String) -> String {
        "at://\(did)/to.atpota.tracker.\(collection)/\(rkey)"
    }

    static func board(_ rkey: String, _ title: String, _ created: String, _ extra: JSONObject = [:]) -> DashboardRef {
        var value: JSONObject = ["title": .string(title), "widgets": [], "createdAt": .string(created)]
        for (k, v) in extra { value[k] = v }
        return DashboardRef(uri: uri("dashboard", rkey), rkey: rkey, collection: TrackerCollection.dashboard.nsid, value: value)
    }

    /// The bench's `T(substrate, name, value, extra)`.
    static func T(_ substrate: Substrate, _ name: String, _ value: JSONObject, space: String? = nil) -> TrackerRef {
        var v = value
        v["name"] = .string(name)
        let rkey = name.lowercased().replacingOccurrences(of: " ", with: "")
        return TrackerRef(uri: uri(substrate.rawValue, rkey), rkey: name, collection: substrate.collection.nsid, space: space, value: v)
    }

    static func entry(_ rkey: String, _ value: JSONObject) -> EntryRef {
        EntryRef(uri: uri("entry", rkey), rkey: rkey, collection: TrackerCollection.entry.nsid, value: value)
    }

    /// The bench's `numEntries(vals, scale)`: one a day up to today, a nil a day with none.
    static func numEntries(_ vals: [Double?], _ scale: Int = 0) -> [EntryRef] {
        vals.enumerated().compactMap { i, v in
            guard let v else { return nil }
            let d = ago(vals.count - 1 - i)
            let stored = (v * pow(10, Double(scale))).rounded()
            return entry("n\(i)", ["date": .string(key(d)), "value": .int(Int(stored)), "createdAt": .string(ISOTime.string(d))])
        }
    }

    /// The bench's journal `note(rkey, n, h, text)`.
    static func note(_ rkey: String, _ n: Int, _ h: Int, _ text: String) -> EntryRef {
        entry(rkey, ["date": .string(key(ago(n))), "createdAt": .string(ISOTime.string(ago(n, h))), "value": 1, "note": .string(text)])
    }

    static func widget(_ type: String?, _ tracker: TrackerRef?, _ config: JSONObject? = nil, title: String? = nil) -> WidgetRef {
        var value: JSONObject = ["tracker": .string(tracker?.uri ?? uri("number", "gone"))]
        if let type { value["type"] = .string(type) }
        if let config { value["config"] = .object(config) }
        if let title { value["title"] = .string(title) }
        return WidgetRef(uri: uri("dashboard.widget", "w"), rkey: "w", collection: TrackerCollection.dashboardWidget.nsid, value: value)
    }

    static func tile(_ w: WidgetRef, _ t: TrackerRef?, _ entries: [EntryRef] = [], at: Date = now) -> WidgetTile {
        Dashboard.widgetTile(w, tracker: t, entries: entries, now: at, cal: cal, locale: locale)
    }

    /// Spec §7: no em dashes in UI copy.
    static func plain(_ s: String, _ what: String, sourceLocation: SourceLocation = #_sourceLocation) {
        #expect(!s.contains("\u{2014}"), "\(what): no em dash (\(s))", sourceLocation: sourceLocation)
    }

    // The bench's trackers: a weekly run, a rating, a counter, a measure, a
    // time tracker, a list, a dataset with a rollup, a project, a space
    // tracker. Goal numbers are scaled: 200 at scale 1 is 20 km.
    static let run = T(.number, "Run", ["inputMethod": "value", "unit": "km", "scale": 1, "color": "brick",
                                        "goal": ["type": "reach", "aggregation": "sum", "period": "week", "scope": "current", "targetValue": 200]])
    static let mood = T(.number, "Mood", ["inputMethod": "rating", "scale": 0, "rating": ["min": 1, "max": 5]])
    static let water = T(.number, "Water", ["inputMethod": "counter", "unit": "glasses", "scale": 0,
                                            "goal": ["type": "reach", "aggregation": "latest", "targetValue": 8]])
    static let weight = T(.number, "Weight", ["inputMethod": "value", "unit": "kg", "scale": 1])
    static let reading = T(.time, "Reading", ["inputMethod": "clock", "categories": ["Fiction"]])
    static let garden = T(.list, "Garden log", ["inputMethod": "note"])
    static let strength = T(.dataset, "Strength", [
        "inputMethod": "form",
        "fields": [["key": "sets", "label": "Sets", "type": "number", "scale": 0], ["key": "reps", "label": "Reps", "type": "number", "scale": 0]],
        "rollups": [["key": "volume", "label": "Volume", "expr": "sets * reps"]],
        "goal": ["type": "streak", "basis": "count", "cadence": ["frequency": "weekly", "timesPerPeriod": 3]],
    ])
    static let kitchen = T(.project, "Kitchen", ["milestones": []])
    static let pulseSpace = "at://did:plc:x/space/to.atpota.tracker.personal/self"
    static let pulse = T(.number, "Resting pulse", ["inputMethod": "value", "unit": "bpm", "scale": 0], space: pulseSpace)
    static let archived = T(.number, "Old", ["inputMethod": "value", "archivedAt": "2026-01-01T00:00:00Z"])

    // MARK: boards: the Select, a linked board, names

    @Test func theSelectALinkedBoardNames() {
        let list = [Self.board("b2", "Garden", "2026-10-08T21:00:00Z"), Self.board("b1", "Weekly review", "2026-09-28T21:00:00Z"),
                    Self.board("b3", "Old", "2026-01-01T00:00:00Z", ["archivedAt": "2026-02-01T00:00:00Z"])]
        // Live boards, oldest first.
        #expect(Dashboard.liveBoards(list).map(\.rkey) == ["b1", "b2"])
        // Your trackers first.
        let options = Dashboard.boardOptions(list)
        #expect(options[0].value == Dashboard.defaultBoard && options[0].label == "Your trackers" && options.count == 3)
        // By rkey, by URI; archived, blank and gone are the default board.
        #expect(Dashboard.boardForKey(list, "b2")?.dashboard.title == "Garden")
        #expect(Dashboard.boardForKey(list, Self.uri("dashboard", "b1"))?.rkey == "b1")
        #expect(Dashboard.boardForKey(list, "b3") == nil && Dashboard.boardForKey(list, "") == nil && Dashboard.boardForKey(list, "nope") == nil)
        #expect(Dashboard.boardForKey(list, nil) == nil)
        // A blank name.
        #expect(Dashboard.boardName(Self.board("x", "  ", "")) == "Untitled board")
        #expect(Dashboard.boardNameError("", list) != "")
        #expect(Dashboard.boardNameError(String(repeating: "x", count: 201), list) != "")
        #expect(Dashboard.boardNameError(String(repeating: "x", count: 200), list) == "")
        // A name another board has, any case; its own name on rename; an archived board's name is free.
        #expect(Dashboard.boardNameError(" garden ", list) != "")
        #expect(Dashboard.boardNameError("Garden", list, selfUri: Self.uri("dashboard", "b2")) == "")
        #expect(Dashboard.boardNameError("Old", list) == "")
        // The default board's name is taken.
        #expect(Dashboard.boardNameError("your trackers", list) != "")
        for s in [Dashboard.boardNameError("", list), Dashboard.boardNameError("Garden", list), Dashboard.boardNameError("Your trackers", list)] {
            Self.plain(s, "name errors")
        }
        // The words, as the JS has them.
        #expect(Dashboard.boardNameError("Garden", list) == "You have a board called \u{201C}Garden\u{201D} already.")
        #expect(Dashboard.boardNameError("Your trackers", list) == "\u{201C}Your trackers\u{201D} is the board every tracker is on. Pick another name.")
        let w = Dashboard.deleteBoardWords(list[0], count: 5)
        #expect(w.title == "Delete Garden?" && w.text.hasPrefix("Its 5 charts go with it."))
        #expect(Dashboard.deleteBoardWords(list[0], count: 1).text.hasPrefix("Its chart goes"))
        #expect(Dashboard.deleteBoardWords(list[0], count: 0).text.hasPrefix("It has no charts."))
        Self.plain(w.text, "delete words")
    }

    // MARK: boards: charts in order, Arrange

    @Test func chartsInOrderArrange() {
        var d = Self.board("b1", "Weekly", "2026-09-28T21:00:00Z")
        func w(_ rkey: String, _ created: String, _ dash: String) -> WidgetRef {
            WidgetRef(uri: Self.uri("dashboard.widget", rkey), rkey: rkey, collection: TrackerCollection.dashboardWidget.nsid,
                      value: ["dashboard": .string(dash), "tracker": "t", "type": "stat", "createdAt": .string(created)])
        }
        d.value["widgets"] = [.string(Self.uri("dashboard.widget", "w2")), .string(Self.uri("dashboard.widget", "gone")), .string(Self.uri("dashboard.widget", "w1"))]
        let widgets = [w("w1", "1", d.uri), w("w2", "2", d.uri), w("w3", "3", d.uri), w("w9", "9", Self.uri("dashboard", "other"))]
        // Listed order, a missing one dropped, an unlisted one of this board after.
        #expect(Dashboard.boardCharts(d, widgets).map(\.rkey) == ["w2", "w1", "w3"])
        #expect(Dashboard.boardCharts(nil, widgets).isEmpty)
        let order = ["a", "b", "c"]
        #expect(Dashboard.moveChart(order, uri: "b", dir: -1) == ["b", "a", "c"])
        #expect(Dashboard.moveChart(order, uri: "b", dir: 1) == ["a", "c", "b"])
        // The ends stay; an unknown chart stays.
        #expect(Dashboard.moveChart(order, uri: "a", dir: -1) == order && Dashboard.moveChart(order, uri: "c", dir: 1) == order)
        #expect(Dashboard.moveChart(order, uri: "x", dir: 1) == order)
        // Undo puts it back in its place; clamped to the end.
        #expect(Dashboard.placeChart(["a", "b", "c", "n"], uri: "n", index: 1) == ["a", "n", "b", "c"])
        #expect(Dashboard.placeChart(["a", "n"], uri: "n", index: 9) == ["a", "n"])
    }

    // MARK: charts: which trackers, on which board (the sameRepo rule)

    @Test func whichTrackersOnWhichBoard() {
        let pick = Dashboard.chartPickList([Self.run, Self.mood, Self.kitchen, Self.pulse, Self.archived, Self.garden]).map(\.tracker.name)
        // Chartable and live, by name.
        #expect(pick == ["Garden log", "Mood", "Resting pulse", "Run"])
        let pub = Self.board("b", "Weekly", "")
        #expect(Dashboard.chartRefusal(Self.run, dashboard: pub) == "")
        // A space tracker is refused with what is true now.
        let why = Dashboard.chartRefusal(Self.pulse, dashboard: pub)
        #expect(why.contains("private space") && why.contains("yet") && !why.contains("same space"))
        // The same space would do.
        var inSpace = pub
        inSpace.space = Self.pulseSpace
        #expect(Dashboard.chartRefusal(Self.pulse, dashboard: inSpace) == "")
        // A project says why; archived says why; nothing picked.
        #expect(Dashboard.chartRefusal(Self.kitchen, dashboard: pub).contains("project"))
        #expect(Dashboard.chartRefusal(Self.archived, dashboard: pub).contains("archived"))
        #expect(Dashboard.chartRefusal(nil, dashboard: pub) != "")
        for t in [Self.pulse, Self.kitchen, Self.archived] { Self.plain(Dashboard.chartRefusal(t, dashboard: pub), "refusal") }
        // 05 §2.15.2: archivedChartable (new since 80b1978).
        #expect(Dashboard.archivedChartable([Self.run, Self.mood, Self.kitchen, Self.pulse, Self.archived, Self.garden]) == 1)
        let archivedProject = Self.T(.project, "Shed", ["milestones": [], "archivedAt": "2026-01-01T00:00:00Z"])
        let archivedGame = Self.T(.game, "Darts", ["inputMethod": "scorecard", "archivedAt": "2026-01-01T00:00:00Z"])
        #expect(Dashboard.archivedChartable([archivedProject, archivedGame]) == 0)
        #expect(Dashboard.archivedChartable(nil) == 0)
        // A game: not chartable yet (ASCII apostrophe).
        let game = Self.T(.game, "Darts", ["inputMethod": "scorecard"])
        #expect(Dashboard.chartRefusal(game, dashboard: pub) == "Darts can't be charted yet.")
        #expect(why == "Resting pulse is in a private space. Charts of private trackers can\u{2019}t go on a board yet.")
    }

    // MARK: charts: the sheet's draft and the record it writes

    @Test func theSheetsDraftAndTheRecordItWrites() throws {
        // A weekly sum: weekly bars with the goal.
        #expect(Dashboard.defaultDraft(Self.run).type == .bar && Dashboard.defaultDraft(Self.run).showGoal)
        // A rating: a line of 30 days.
        #expect(Dashboard.defaultDraft(Self.mood).type == .line && Dashboard.defaultDraft(Self.mood).rangeDays == 30)
        // A count: a calendar; a measure: a line; time: bars; a list: a calendar; a dataset: its rollup.
        #expect(Dashboard.defaultDraft(Self.water).type == .heatmap)
        #expect(Dashboard.defaultDraft(Self.weight).type == .line)
        #expect(Dashboard.defaultDraft(Self.reading).type == .bar)
        #expect(Dashboard.defaultDraft(Self.garden).type == .heatmap)
        #expect(Dashboard.defaultDraft(Self.strength).source == "rollup:volume")

        func fields(_ draft: ChartDraft, _ t: TrackerRef) -> JSONObject {
            Dashboard.draftFields(draft, tracker: t, now: Self.now, cal: Self.cal).values
        }
        var blank = Dashboard.defaultDraft(Self.run)
        blank.title = "  "
        let f = fields(blank, Self.run)
        // A blank name is no name.
        #expect(f["tracker"] == .string(Self.run.uri) && f["type"] == "bar" && f["title"] == nil)
        #expect(Dashboard.draftFields(blank, tracker: Self.run, now: Self.now, cal: Self.cal).removed == ["title"])
        let config = try #require(f["config"]?.objectValue)
        #expect(config["period"] == "week" && config["aggregation"] == "sum" && config["rangeDays"]?.intValue == 90)
        // The goal line kept for a goal with a target.
        #expect(config["showGoal"] == .bool(true))
        // No goal, no goal line.
        var weightDraft = Dashboard.defaultDraft(Self.weight)
        weightDraft.showGoal = true
        #expect(fields(weightDraft, Self.weight)["config"]?.objectValue?["showGoal"] == nil)
        // A figure keeps only its stat.
        var statDraft = Dashboard.defaultDraft(Self.reading)
        statDraft.type = .stat
        statDraft.stat = .average
        let stat = try #require(fields(statDraft, Self.reading)["config"]?.objectValue)
        #expect(stat["stat"] == "average" && stat["rangeDays"] == nil && stat["period"] == nil)
        #expect(stat == ["stat": "average"])
        // A dataset chart names its source.
        let ds = try #require(fields(Dashboard.defaultDraft(Self.strength), Self.strength)["config"]?.objectValue)
        #expect(ds["basis"] == "rollup" && ds["fieldKey"] == "volume")
        // All time stores no range.
        var allTime = Dashboard.defaultDraft(Self.garden)
        allTime.rangeDays = 0
        #expect(fields(allTime, Self.garden)["config"]?.objectValue?["rangeDays"] == nil)
        // Round trip: a stored chart reads back as the draft that wrote it.
        var stored = f
        stored["title"] = "Run km"
        let back = Dashboard.draftFromWidget(WidgetRef(uri: Self.uri("dashboard.widget", "r"), rkey: "r",
                                                       collection: TrackerCollection.dashboardWidget.nsid, value: stored), tracker: Self.run)
        #expect(back.type == .bar && back.period == .week && back.rangeDays == 90 && back.showGoal && back.title == "Run km")
        // Clearing a stored chart's name takes its title off, as the JS's
        // `title: undefined` does in updateWidget's `{ ...cur.value, ...fields }`,
        // so the tile reads the tracker's name again (12 §5.6).
        let storedWidget = WidgetRef(uri: Self.uri("dashboard.widget", "r"), rkey: "r", collection: TrackerCollection.dashboardWidget.nsid,
                                     value: stored)
        var cleared = back
        cleared.title = ""
        let clearing = Dashboard.draftFields(cleared, tracker: Self.run, now: Self.now, cal: Self.cal)
        #expect(clearing["title"] == .remove && !clearing.values.keys.contains("title"))
        var savedWidget = storedWidget
        savedWidget.value = clearing.applied(to: stored)
        #expect(!savedWidget.value.keys.contains("title") && savedWidget.value["tracker"] == .string(Self.run.uri))
        #expect(Dashboard.widgetTile(storedWidget, tracker: Self.run, now: Self.now, cal: Self.cal, locale: Self.locale).heading == "Run km")
        #expect(Dashboard.widgetTile(savedWidget, tracker: Self.run, now: Self.now, cal: Self.cal, locale: Self.locale).heading == "Run")
        // A name kept is written trimmed.
        cleared.title = "  Weekly distance "
        #expect(Dashboard.draftFields(cleared, tracker: Self.run, now: Self.now, cal: Self.cal).applied(to: stored)["title"] == "Weekly distance")
        // No range reads as all time.
        #expect(Dashboard.draftFromWidget(Self.widget("heatmap", Self.garden, [:]), tracker: Self.garden).rangeDays == 0)
        // The four kinds the lexicon declares; area only for a chart that has it.
        #expect(Dashboard.chartKinds().map(\.id) == [.line, .bar, .heatmap, .stat])
        #expect(Dashboard.chartKinds(.area).contains { $0.id == .area })
        #expect(Dashboard.chartKinds(.area).map(\.id) == [.line, .area, .bar, .heatmap, .stat])
        // Dataset sources.
        #expect(Dashboard.sourceOptions(Self.strength).map(\.value).joined(separator: ",") == "count,field:sets,field:reps,rollup:volume")
        for label in Dashboard.ranges.map(\.label) + Dashboard.periods.map(\.label) + Dashboard.aggregations.map(\.label) + Dashboard.stats.map(\.label) {
            Self.plain(label, "option")
        }
    }

    /// "Days the goal was met" over three years of Water logged every day
    /// (8 glasses on two days in three, 5 on the third). Each day is judged
    /// with the entries up to its end, which grows with the square of the
    /// history; the prefix is grown as the days go, where a copy for each
    /// day took a quarter of the time (1.24 s for 3,000 days on a release
    /// build). The answer is the JS's (TZ=Europe/London).
    ///
    /// The bound is on this thread's CPU time, not the wall clock: in a full
    /// parallel run of a debug build here the work is 0.4 s of CPU, which
    /// the wall clock read as 0.9 s, and as 3.1 s on a busier machine (the
    /// waits for a core counted).
    @Test func aLongHistorysRate() throws {
        let entries = (0..<1095).map { i in
            Self.entry("e\(i)", ["date": .string(Self.key(Self.ago(i))), "value": .int(i % 3 == 0 ? 5 : 8)])
        }
        var tile: WidgetTile?
        let took = try #require(Self.threadCPUTime {
            tile = Self.tile(Self.widget("stat", Self.water, ["stat": "rate"]), Self.water, entries)
        }, "this thread's CPU clock reads")
        #expect(tile?.value == "67" && tile?.unit == "%" && tile?.note == "730 of 1094 days met")
        #expect(Dashboard.goalRate(Self.water, entries, now: Self.now, cal: Self.cal) == GoalRate(met: 730, of: 1094, period: .day))
        #expect(took < .seconds(3), "\(took) of CPU time")
    }

    /// The CPU time the calling thread spent in `body` (POSIX
    /// `CLOCK_THREAD_CPUTIME_ID`, on Darwin and Linux alike); nil when the
    /// clock cannot be read. `body` is synchronous, so it stays on the
    /// thread that is measured.
    static func threadCPUTime(_ body: () -> Void) -> Duration? {
        var start = timespec()
        var end = timespec()
        guard clock_gettime(CLOCK_THREAD_CPUTIME_ID, &start) == 0 else { return nil }
        body()
        guard clock_gettime(CLOCK_THREAD_CPUTIME_ID, &end) == 0 else { return nil }
        return (Duration.seconds(end.tv_sec) + .nanoseconds(end.tv_nsec))
            - (Duration.seconds(start.tv_sec) + .nanoseconds(start.tv_nsec))
    }

    /// What `aLongHistorysRate` leans on: the thread's CPU clock leaves out
    /// the time the thread is not running (a wall-clock reading of the
    /// sleep is 0.3 s and more), and counts the work it does.
    @Test func theCPUClockLeavesOutTheWaits() throws {
        let slept = try #require(Self.threadCPUTime { Thread.sleep(forTimeInterval: 0.3) })
        #expect(slept < .milliseconds(100), "\(slept)")
        let entries = (0..<365).map { i in
            Self.entry("e\(i)", ["date": .string(Self.key(Self.ago(i))), "value": .int(8)])
        }
        var rate: GoalRate?
        let worked = try #require(Self.threadCPUTime {
            rate = Dashboard.goalRate(Self.water, entries, now: Self.now, cal: Self.cal)
        })
        #expect(rate == GoalRate(met: 365, of: 365, period: .day))
        #expect(worked > .zero, "\(worked)")
    }

    // MARK: charts: tiles

    @Test func tiles() throws {
        // Run: 10 km every other day for 60 days.
        let runE = Self.numEntries((0..<60).map { $0 % 2 == 1 ? 10 : nil }, 1)
        let bars = Self.tile(Self.widget("bar", Self.run, ["rangeDays": 90, "period": "week", "aggregation": "sum", "showGoal": true]), Self.run, runE)
        guard case .bars(let barValues, _, let barGoalTop, _)? = bars.chart else { Issue.record("weekly bars: \(String(describing: bars.chart))"); return }
        #expect(!barValues.isEmpty && barValues.count <= 12)
        // The goal sits on the chart.
        let top = try #require(barGoalTop)
        #expect(top >= 0 && top <= 100)
        #expect(bars.value == "300" && bars.unit == "km" && bars.note == "total, the last 90 days")
        #expect(bars.meta == "Each week" && bars.wide)
        #expect(bars.alt.hasPrefix("Each week, total:") && bars.alt.contains("Goal 20 km"))

        // Mood: a rating line on 1 to 5, its average to one decimal.
        let moodE = Self.numEntries([3, 4, 2, 3, 4, 4, nil])
        let line = Self.tile(Self.widget("line", Self.mood, ["rangeDays": 30]), Self.mood, moodE)
        guard case .line(let lineValues, let lo, let hi, _)? = line.chart else { Issue.record("a rating line: \(String(describing: line.chart))"); return }
        #expect(lo == 1 && hi == 5)
        #expect(line.value == "3.3" && line.note == "average, the last 30 days")
        #expect(lineValues.count == 30)

        // Water: a calendar of whole weeks.
        let waterE = Self.numEntries((0..<20).map { $0 % 3 == 0 ? 4 : 8 })
        let heat = Self.tile(Self.widget("heatmap", Self.water, ["rangeDays": 90]), Self.water, waterE)
        guard case .heatmap(let cols, let weeks)? = heat.chart else { Issue.record("13 weeks of 7: \(String(describing: heat.chart))"); return }
        #expect(weeks == 13 && cols.allSatisfy { $0.count == 7 })
        let steps = Set(cols.flatMap { $0 }.map(\.step))
        #expect(steps.contains(4) && steps.contains(2))
        // Days to come have no shade.
        #expect(cols.flatMap { $0 }.filter(\.future).allSatisfy { $0.step == nil })
        // A calendar has no meta, the note says how long.
        #expect(heat.meta == "" && heat.note == "total, the last 90 days")
        // The step follows the value (8 of 8 is the top, 4 of 8 the second).
        let shaded: [HeatmapCell] = cols.flatMap { $0 }.filter { ($0.value ?? 0) > 0 }
        #expect(shaded.allSatisfy { cell in cell.step == (cell.value == 8 ? 4 : 2) })
        // Quarters to steps 1 to 4.
        let quarters: [CalendarCell] = ["a", "b", "c", "d", "e"].enumerated().map { i, key in
            CalendarCell(key: key, date: Self.now, value: Double(i), today: false, future: false, weekday: i)
        }
        let empties = Dashboard.heatmapColumns(quarters)
        let wantSteps: [Int?] = [nil, 1, 2, 3, 4]
        #expect(empties.cols[0].map(\.step) == wantSteps)
        // Arrange names the kind.
        #expect(heat.kindWord == "Calendar" && bars.kindWord == "Bars, each week")
        // 91 past days on a Sunday.
        #expect(heat.alt.hasPrefix("Calendar of 13 weeks: 20 of") && heat.alt.hasSuffix(", the most 8 glasses in a day"))
        #expect(heat.alt == "Calendar of 13 weeks: 20 of 91 days logged, the most 8 glasses in a day")
        // A journal of one note a day: no "the most 1 entries in a day".
        let oneADay = Self.tile(Self.widget("heatmap", Self.garden, ["rangeDays": 30]), Self.garden,
                                [0, 2, 5].map { Self.note("g\($0)", $0, 9, "Weeded") })
        #expect(Self.calendarOfThreeDays(oneADay.alt), "one a day says no most: \(oneADay.alt)")
        // So does a counter logged 1 on three days; two notes on one day keep the most.
        let ones = Self.tile(Self.widget("heatmap", Self.water, ["rangeDays": 30]), Self.water, Self.numEntries([1, nil, 1, nil, 1]))
        #expect(Self.calendarOfThreeDays(ones.alt), "a counter of ones: \(ones.alt)")
        let twice = Self.tile(Self.widget("heatmap", Self.garden, ["rangeDays": 30]), Self.garden,
                              [Self.note("a", 0, 9, "One"), Self.note("b", 0, 10, "Two")])
        #expect(twice.alt.hasSuffix(", the most 2 entries in a day"))
        // A 13-week calendar fits one desktop column; an all-time calendar takes two.
        #expect(!heat.deskWide)
        #expect(Self.tile(Self.widget("heatmap", Self.water, [:]), Self.water, waterE).deskWide)

        // Weight: a measure leads with its latest, and leaves unlogged days as gaps.
        let wl = Self.tile(Self.widget("line", Self.weight, ["rangeDays": 30]), Self.weight, Self.numEntries([72.0, 71.8, nil, 71.5], 1))
        #expect(wl.value == "71.5" && wl.note == "latest")
        guard case .line(let weightValues, _, _, _)? = wl.chart else { Issue.record("a measure's line"); return }
        #expect(weightValues.contains { $0 == nil })

        // Reading: a figure of time, as a duration.
        let rE = [0, 1, 2].map { n in
            Self.entry("t\(n)", ["date": .string(Self.key(Self.ago(n))), "value": 3960, "choice": "Fiction", "createdAt": .string(ISOTime.string(Self.ago(n)))])
        }
        let fig = Self.tile(Self.widget("stat", Self.reading, ["stat": "total"], title: "Reading time"), Self.reading, rE)
        #expect(fig.heading == "Reading time" && fig.value == "3h 18m" && fig.unit == "" && fig.chart == nil)
        #expect(fig.note == "total, all time")

        // Strength volume: the rollup's total, not the weekly streak its goal counts.
        let sE = [0, 2].map { n in
            Self.entry("s\(n)", ["date": .string(Self.key(Self.ago(n))), "fields": [["key": "sets", "value": 5], ["key": "reps", "value": 5]],
                                 "createdAt": .string(ISOTime.string(Self.ago(n)))])
        }
        let vol = Self.tile(Self.widget("bar", Self.strength, ["rangeDays": 90, "period": "week", "aggregation": "sum", "basis": "rollup", "fieldKey": "volume"],
                                        title: "Volume"), Self.strength, sE)
        #expect(vol.value == "50" && vol.note.hasPrefix("total"))

        // A list with nothing logged in range.
        let empty = Self.tile(Self.widget("line", Self.garden, ["rangeDays": 30]), Self.garden, [])
        #expect(empty.chart == nil && empty.note == "Nothing logged yet." && empty.value == "")

        // A chart whose tracker was deleted.
        let gone = Self.tile(Self.widget("bar", nil, nil, title: "Old run"), nil, [])
        #expect(gone.missing && gone.heading == "Old run" && gone.note.contains("deleted"))
        #expect(gone.kindWord == "Bars" && gone.chart == nil && !gone.wide)
        for t in [bars, line, heat, wl, fig, vol, empty, gone] {
            for s in [t.meta, t.note, t.alt] { Self.plain(s, "tile \(t.heading)") }
        }
    }

    /// `/^Calendar of \d+ weeks: 3 of \d+ days logged$/`.
    static func calendarOfThreeDays(_ alt: String) -> Bool {
        let digits = { (s: Substring) in !s.isEmpty && s.allSatisfy(\.isASCII) && s.allSatisfy(\.isNumber) }
        guard alt.hasPrefix("Calendar of "), alt.hasSuffix(" days logged") else { return false }
        let middle = alt.dropFirst("Calendar of ".count).dropLast(" days logged".count)
        let halves = middle.components(separatedBy: " weeks: 3 of ")
        return halves.count == 2 && digits(Substring(halves[0])) && digits(Substring(halves[1]))
    }

    // MARK: charts: how often the goal was met (the rate figure)

    @Test func theRate() throws {
        // Water: 8 a day (latest). Days of 8, 6, 8, 5, then today 5 so far.
        let wE = Self.numEntries([8, 6, 8, 5, 5])
        #expect(Dashboard.ratePeriod(Self.water) == .day)
        // 2 of 4 finished days met, today not yet; today counts once it is met.
        #expect(Dashboard.goalRate(Self.water, wE, now: Self.now, cal: Self.cal) == GoalRate(met: 2, of: 4, period: .day))
        #expect(Dashboard.goalRate(Self.water, Self.numEntries([8, 6, 8, 5, 8]), now: Self.now, cal: Self.cal) == GoalRate(met: 3, of: 5, period: .day))
        let fig = Self.tile(Self.widget("stat", Self.water, ["stat": "rate"]), Self.water, wE)
        #expect(fig.value == "50" && fig.unit == "%" && fig.note == "2 of 4 days met")

        // Run: 20 km a week, judged on each week's sum (scale 1).
        #expect(Dashboard.ratePeriod(Self.run) == .week)
        let weekday = Self.cal.parts(of: Self.now).weekday0
        func monday(_ weeksAgo: Int, plus: Int) -> Date {
            Self.cal.make(2026, 9, 18 - (weekday + 6) % 7 - 7 * weeksAgo + plus, 9)
        }
        let runE = [(3, 0, 150), (3, 2, 100), (2, 0, 120), (2, 1, 60), (1, 0, 200)].enumerated().map { i, row in
            let d = monday(row.0, plus: row.1)
            return Self.entry("r\(i)", ["date": .string(Self.key(d)), "value": .int(row.2), "createdAt": .string(ISOTime.string(d))])
        }
        #expect(Dashboard.goalRate(Self.run, runE, now: Self.now, cal: Self.cal) == GoalRate(met: 2, of: 3, period: .week))
        // A weekly streak by the week.
        #expect(Dashboard.ratePeriod(Self.strength) == .week)
        // No goal, or a goal met once (a running total): no rate on offer.
        #expect(Dashboard.ratePeriod(Self.weight) == nil && Dashboard.ratePeriod(Self.mood) == nil && Dashboard.ratePeriod(Self.garden) == nil)
        let total = Self.T(.number, "Pages", ["inputMethod": "value", "scale": 0, "goal": ["type": "reach", "aggregation": "sum", "targetValue": 4000]])
        #expect(Dashboard.ratePeriod(total) == nil)
        #expect(!Dashboard.statOptions(Self.weight).contains { $0.id == .rate })
        #expect(Dashboard.statOptions(Self.run).first { $0.id == .rate }?.label == "Weeks the goal was met")
        let none = Self.tile(Self.widget("stat", Self.weight, ["stat": "rate"]), Self.weight, Self.numEntries([71, 72]))
        #expect(none.value == "" && none.note.contains("no goal"))
        #expect(none.note == "Weight has no goal. Edit the chart to pick another figure.")
        #expect(Dashboard.rateFigure(total, [], now: Self.now, cal: Self.cal).sublabel
            == "Pages\u{2019}s goal is met once, not each day or week. Edit the chart to pick another figure.")
        // And edits as the total.
        #expect(Dashboard.draftFromWidget(Self.widget("stat", Self.weight, ["stat": "rate"]), tracker: Self.weight).stat == .total)
        // Time keeps the % (its other figures are durations, with no unit).
        let timed = Self.T(.time, "Practice", ["inputMethod": "clock", "goal": ["type": "streak", "cadence": ["frequency": "daily"]]])
        let tE = [1, 2].map { n in Self.entry("p\(n)", ["date": .string(Self.key(Self.ago(n))), "value": 600, "createdAt": .string(ISOTime.string(Self.ago(n)))]) }
        let tf = Self.tile(Self.widget("stat", timed, ["stat": "rate"]), timed, tE)
        #expect(tf.value == "100" && tf.unit == "%")
        for t in [fig, none, tf] { Self.plain(t.note, "rate note") }
    }

    // MARK: boards: phone widths; charts: goal geometry

    @Test func phoneWidthsAndGoalGeometry() {
        // Two figures share a row; a figure alone takes the row; the odd one out at the end; nothing.
        #expect(Dashboard.phoneSpans([true, false, false, true]) == [2, 1, 1, 2])
        #expect(Dashboard.phoneSpans([true, false, true]) == [2, 2, 2])
        #expect(Dashboard.phoneSpans([false, false, false]) == [1, 1, 2])
        #expect(Dashboard.phoneSpans([]) == [])
        // A line goal midway; top and bottom keep TrendLine's 10% pad; a flat line; no goal.
        #expect(Dashboard.lineGoalTop(5, lo: 0, hi: 10) == 50)
        #expect(Dashboard.lineGoalTop(10, lo: 0, hi: 10) == 10 && Dashboard.lineGoalTop(0, lo: 0, hi: 10) == 90)
        #expect(Dashboard.lineGoalTop(3, lo: 3, hi: 3) == 50)
        #expect(Dashboard.lineGoalTop(nil, lo: 0, hi: 1) == nil)
        // A bar goal from the top; clamped; no bars.
        #expect(Dashboard.barGoalTop(20, top: 40) == 50 && Dashboard.barGoalTop(40, top: 40) == 0)
        #expect(Dashboard.barGoalTop(80, top: 40) == 0)
        #expect(Dashboard.barGoalTop(5, top: 0) == nil)
    }

    // MARK: charts: a figure is as of the moment given, never the real clock (P6.18)

    @Test func aFigureIsAsOfTheMomentGiven() {
        // Meditate-like: done every day for the last 5 days up to NOW.
        let daily = Self.T(.number, "Sit", ["inputMethod": "toggle", "scale": 0, "goal": ["type": "streak", "cadence": ["frequency": "daily"]]])
        let done = [4, 3, 2, 1, 0].map { n in
            Self.entry("s\(n)", ["date": .string(Self.key(Self.ago(n))), "value": 1, "createdAt": .string(ISOTime.string(Self.ago(n)))])
        }
        let w = Self.widget("stat", daily, ["stat": "streak"])
        #expect(Self.tile(w, daily, done).value == "5")
        // A week on, the same entries make no running streak: the moment given decides.
        let later = Self.cal.make(2026, 9, 25, 12)
        #expect(Self.tile(w, daily, done, at: later).value == "0")
        // Two days back it was 3.
        #expect(Self.tile(w, daily, done, at: Self.cal.make(2026, 9, 16, 21)).value == "3")
        // A day series ends on the moment given: a 7-day line a week on is all gap.
        let lineLater = Self.tile(Self.widget("line", daily, ["rangeDays": 7]), daily, done, at: later)
        #expect(lineLater.note == "Nothing logged yet." || lineLater.alt.contains("Nothing"))
    }

    // MARK: check-sharing: a chart's figure, from the preview account's board

    @Test func thePreviewAccountsBoard() throws {
        let p = try F.preview("preview-london-2026-10-18T2020", variant: "dashboards")
        let weekly = try #require((p.snapshot.dashboards ?? []).first { $0.dashboard.title == "Weekly review" })
        let run = try p.tracker("Run")
        let charts = Dashboard.boardCharts(weekly, p.snapshot.widgets ?? [])
        let runChart = try #require(charts.first { $0.widget.tracker == run.uri })
        let tile = Dashboard.widgetTile(runChart, tracker: run, entries: try p.entries("Run"), now: p.now, cal: Self.cal, locale: Self.locale)
        // What a post of it leads with: its heading and its figure.
        #expect(!tile.missing && !JSText.trim(tile.value).isEmpty)
        #expect(Dashboard.boardName(weekly) == "Weekly review")
    }

    // MARK: The fixtures, row by row

    /// A JSON value with every number a `Double`, so `8` and `8.0` agree.
    static func norm(_ v: JSONValue?) -> JSONValue {
        switch v {
        case nil: .null
        case .int(let n)?: .double(Double(n))
        case .array(let items)?: .array(items.map { norm($0) })
        case .object(let o)?: .object(o.mapValues { norm($0) })
        case let other?: other
        }
    }

    static func json(_ d: Double?) -> JSONValue { d.map { .double($0) } ?? .null }

    static func json(_ draft: ChartDraft) -> JSONValue {
        .object(["trackerUri": .string(draft.trackerUri), "type": .string(draft.type.rawValue), "title": .string(draft.title),
                 "rangeDays": .double(Double(draft.rangeDays)), "period": .string(draft.period.rawValue),
                 "aggregation": .string(draft.aggregation.rawValue), "stat": .string(draft.stat.rawValue), "showGoal": .bool(draft.showGoal),
                 "source": .string(draft.source)])
    }

    /// A tile's chart as the exporter writes it (`chartOut`).
    static func json(_ chart: WidgetTileChart?) -> JSONValue {
        switch chart {
        case nil: return .null
        case .line(let values, let min, let max, let goalTop)?:
            return .object(["kind": "line", "values": .array(values.map(json)), "min": .double(min), "max": .double(max), "goalTop": json(goalTop)])
        case .bars(let values, let max, let goalTop, let labels)?:
            return .object(["kind": "bars", "values": .array(values.map(json)), "max": .double(max), "goalTop": json(goalTop),
                            "labels": .array(labels.map { .string($0) })])
        case .heatmap(let cols, let weeks)?:
            let cells = cols.flatMap { $0 }
            var out: JSONObject = [
                "kind": "heatmap", "weeks": .double(Double(weeks)), "sizes": .array(cols.map { .double(Double($0.count)) }),
                "steps": .array(cells.map { $0.step.map { .double(Double($0)) } ?? .null }),
                "today": .double(Double(cells.firstIndex { $0.today } ?? -1)), "future": .double(Double(cells.count { $0.future })),
                "values": .array(cells.enumerated().compactMap { i, c in c.value.map { .array([.double(Double(i)), .double($0)]) } }),
            ]
            if let first = cells.first { out["first"] = .string(first.key) }
            if let last = cells.last { out["last"] = .string(last.key) }
            return .object(out)
        case .split(let segments)?:
            return .object(["kind": "split", "segments": .array(segments.map {
                .object(["label": .string($0.label), "value": .double($0.value), "display": .string($0.display)])
            })])
        }
    }

    @Test func everyBoardsRow() throws {
        let root = try F.load("js-boards-dashboards")
        var rows = Mismatches()
        let c = root["constants"]?.objectValue ?? [:]
        rows.checkText(Dashboard.defaultBoard, c["defaultBoard"]?.stringValue, "DEFAULT_BOARD")
        rows.checkText(Dashboard.defaultBoardName, c["defaultBoardName"]?.stringValue, "DEFAULT_BOARD_NAME")
        rows.check([Dashboard.boardNameMax, Dashboard.chartTitleMax, Dashboard.boardMaxCharts],
                   [c["boardNameMax"], c["chartTitleMax"], c["boardMaxCharts"]].compactMap { $0?.intValue }, "the limits")
        func pairs(_ key: String) -> [String] {
            (c[key]?.arrayValue ?? []).map { "\(F.number($0.objectValue?["value"]).map { jsNumberString($0) } ?? $0.objectValue?["value"]?.stringValue ?? ""):\($0.objectValue?["label"]?.stringValue ?? "")" }
        }
        rows.check(Dashboard.ranges.map { "\($0.id):\($0.label)" }, pairs("ranges"), "RANGES")
        rows.check(Dashboard.periods.map { "\($0.id.rawValue):\($0.label)" }, pairs("periods"), "PERIODS")
        rows.check(Dashboard.aggregations.map { "\($0.id.rawValue):\($0.label)" }, pairs("aggregations"), "AGGREGATIONS")
        rows.check(Dashboard.stats.map { "\($0.id.rawValue):\($0.label)" }, pairs("stats"), "STATS")
        for kinds in c["kinds"]?.arrayValue ?? [] {
            let current = kinds.objectValue?["current"]?.stringValue
            let want = (kinds.objectValue?["kinds"]?.arrayValue ?? []).map { "\($0.objectValue?["value"]?.stringValue ?? ""):\($0.objectValue?["label"]?.stringValue ?? "")" }
            rows.check(Dashboard.chartKinds(current.flatMap(ChartType.init(rawValue:))).map { "\($0.id.rawValue):\($0.label)" }, want, "chartKinds(\(current ?? "undefined"))")
        }
        rows.checkText(Dashboard.boardName(nil), root["emptyName"]?.stringValue, "boardName(null)")

        let names = F.strings(root["names"])
        for (i, row) in (root["boards"]?.arrayValue ?? []).enumerated() {
            let o = row.objectValue ?? [:]
            let list = try F.records(o["list"], collection: TrackerCollection.dashboard.nsid)
            rows.check(Dashboard.liveBoards(list).map { list.firstIndex(of: $0) ?? -1 }, (o["live"]?.arrayValue ?? []).compactMap(\.intValue), "boards \(i): liveBoards")
            rows.check(Dashboard.boardOptions(list).map { "\($0.value)|\($0.label)" },
                       (o["options"]?.arrayValue ?? []).map { "\($0.objectValue?["value"]?.stringValue ?? "")|\($0.objectValue?["label"]?.stringValue ?? "")" },
                       "boards \(i): boardOptions")
            rows.check(list.map { Array(Dashboard.boardName($0).utf8) }, F.strings(o["names"]).map { Array($0.utf8) }, "boards \(i): boardName")
            for pair in o["forKey"]?.arrayValue ?? [] {
                let p = pair.arrayValue ?? []
                let key = p.first?.stringValue
                let found = Dashboard.boardForKey(list, key)
                rows.check(found.flatMap { list.firstIndex(of: $0) } ?? -1, p.last?.intValue ?? -2, "boards \(i): boardForKey(\(key ?? "null"))")
            }
            let selves: [String?] = [nil, list.first?.uri, list.count > 1 ? list[1].uri : nil]
            for (n, errors) in (o["errors"]?.arrayValue ?? []).enumerated() where n < names.count {
                for (s, want) in (errors.arrayValue ?? []).enumerated() where s < selves.count {
                    rows.checkText(Dashboard.boardNameError(names[n], list, selfUri: selves[s]), want.stringValue,
                                   "boards \(i): boardNameError(\(names[n].prefix(12)), self \(s))")
                }
            }
        }
        for (i, row) in (root["charts"]?.arrayValue ?? []).enumerated() {
            let o = row.objectValue ?? [:]
            let widgets = try F.records(o["widgets"], collection: TrackerCollection.dashboardWidget.nsid)
            let me = DashboardRef(uri: "at://did:plc:test/to.atpota.tracker.dashboard/me", rkey: "me", collection: TrackerCollection.dashboard.nsid,
                                  value: ["title": "Me", "widgets": o["listed"] ?? [], "createdAt": ""])
            rows.check(Dashboard.boardCharts(me, widgets).map { widgets.firstIndex(of: $0) ?? -1 }, (o["order"]?.arrayValue ?? []).compactMap(\.intValue),
                       "charts \(i): boardCharts")
        }
        rows.check(Dashboard.boardCharts(nil, []).count, root["noBoard"]?.intValue ?? -1, "boardCharts(null)")
        for row in root["words"]?.arrayValue ?? [] {
            let o = row.objectValue ?? [:]
            let words = Dashboard.deleteBoardWords(Self.board("x", o["title"]?.stringValue ?? "", ""), count: o["count"]?.intValue ?? -1)
            rows.checkText(words.title, o["words"]?.objectValue?["title"]?.stringValue, "deleteBoardWords title")
            rows.checkText(words.text, o["words"]?.objectValue?["text"]?.stringValue, "deleteBoardWords text")
        }
        for (i, row) in (root["moves"]?.arrayValue ?? []).enumerated() {
            let o = row.objectValue ?? [:]
            let order = F.strings(o["order"])
            let uri = o["uri"]?.stringValue ?? ""
            rows.check(Dashboard.moveChart(order, uri: uri, dir: o["dir"]?.intValue ?? 0).map { Array($0.utf8) }, F.strings(o["moved"]).map { Array($0.utf8) },
                       "moves \(i): moveChart")
            rows.check(Dashboard.placeChart(order, uri: uri, index: o["index"]?.intValue ?? 0).map { Array($0.utf8) }, F.strings(o["placed"]).map { Array($0.utf8) },
                       "moves \(i): placeChart")
        }
        for (i, row) in (root["spans"]?.arrayValue ?? []).enumerated() {
            let o = row.objectValue ?? [:]
            rows.check(Dashboard.phoneSpans((o["wides"]?.arrayValue ?? []).compactMap(\.boolValue)), (o["spans"]?.arrayValue ?? []).compactMap(\.intValue), "spans \(i)")
        }
        let geometry = root["geometry"]?.objectValue ?? [:]
        for row in geometry["line"]?.arrayValue ?? [] {
            let r = row.arrayValue ?? []
            try #require(r.count == 4)
            rows.check(Self.json(Dashboard.lineGoalTop(F.number(r[0]), lo: F.number(r[1]) ?? .nan, hi: F.number(r[2]) ?? .nan)), Self.norm(r[3]), "lineGoalTop \(r)")
        }
        for row in geometry["bar"]?.arrayValue ?? [] {
            let r = row.arrayValue ?? []
            try #require(r.count == 3)
            rows.check(Self.json(Dashboard.barGoalTop(F.number(r[0]), top: F.number(r[1]) ?? .nan)), Self.norm(r[2]), "barGoalTop \(r)")
        }
        for (i, row) in (geometry["heat"]?.arrayValue ?? []).enumerated() {
            let o = row.objectValue ?? [:]
            let cells = (o["cells"]?.arrayValue ?? []).map { cell in
                let c = cell.objectValue ?? [:]
                return CalendarCell(key: c["key"]?.stringValue ?? "", date: Self.now, value: F.number(c["value"]), today: c["today"]?.boolValue ?? false,
                                    future: c["future"]?.boolValue ?? false, weekday: c["weekday"]?.intValue ?? -1)
            }
            let h = Dashboard.heatmapColumns(cells)
            let got: JSONValue = .object(["top": .double(h.top), "cols": .array(h.cols.map { col in
                .array(col.map { c in
                    .object(["key": .string(c.key), "value": Self.json(c.value), "today": .bool(c.today), "future": .bool(c.future),
                             "step": c.step.map { .double(Double($0)) } ?? .null])
                })
            })])
            var want = Self.norm(.object(["top": o["top"] ?? .null, "cols": o["cols"] ?? .null]))
            // `value: c.value` keeps an absent value absent; a cell here holds nil.
            if case .object(var w) = want, case .array(let cols)? = w["cols"] {
                w["cols"] = .array(cols.map { col in
                    .array((col.arrayValue ?? []).map { cell in
                        var c = cell.objectValue ?? [:]
                        if c["value"] == nil { c["value"] = .null }
                        return .object(c)
                    })
                })
                want = .object(w)
            }
            rows.check(got, want, "heatmapColumns \(i)")
        }
        rows.report("the boards, a board's charts, the moves, the geometry")
    }

    @Test func everyRateRow() throws {
        let root = try F.load("js-boards-rates")
        let trackers = try (root["trackers"]?.arrayValue ?? []).map { try #require(try F.tracker($0)) }
        let types = (root["types"]?.arrayValue ?? []).map { $0.stringValue.map { ChartType(rawValue: $0) } ?? nil }
        let configs = (root["configs"]?.arrayValue ?? []).map { WidgetConfig(raw: $0.objectValue ?? [:]) }
        let sheet = root["sheet"]?.objectValue ?? [:]
        var rows = Mismatches()
        rows.check(Dashboard.chartPickList(trackers).map { trackers.firstIndex(of: $0) ?? -1 }, (sheet["pick"]?.arrayValue ?? []).compactMap(\.intValue), "chartPickList")
        rows.check(Dashboard.archivedChartable(trackers), sheet["archived"]?.intValue ?? -1, "archivedChartable")
        let none = sheet["none"]?.arrayValue ?? []
        try #require(none.count == 5)
        let pub = DashboardRef(uri: "at://did:plc:test/to.atpota.tracker.dashboard/pub", rkey: "pub", collection: TrackerCollection.dashboard.nsid,
                               value: ["title": "Weekly", "widgets": [], "createdAt": ""])
        rows.check(Dashboard.chartPickList(nil).count, none[0].intValue ?? -1, "chartPickList(null)")
        rows.check(Dashboard.archivedChartable(nil), none[1].intValue ?? -1, "archivedChartable(null)")
        rows.checkText(Dashboard.chartRefusal(nil, dashboard: pub), none[2].stringValue, "chartRefusal(null)")
        rows.checkText(Dashboard.ratePeriod(nil)?.rawValue, none[3].stringValue, "ratePeriod(null)")
        rows.check(Self.json(Dashboard.defaultDraft(nil)), Self.norm(none[4]), "defaultDraft(null)")
        var boards: [DashboardRef?] = [pub, pub, pub, nil]
        boards[1]?.space = "at://did:plc:test/space/to.atpota.tracker.personal/self"
        boards[2]?.space = "at://did:plc:test/space/to.atpota.tracker.group/3kgrp7xyzab2c"
        for (i, row) in (sheet["trackers"]?.arrayValue ?? []).enumerated() where i < trackers.count {
            let t = trackers[i]
            let o = row.objectValue ?? [:]
            for (b, want) in (o["refusals"]?.arrayValue ?? []).enumerated() where b < boards.count {
                rows.checkText(Dashboard.chartRefusal(t, dashboard: boards[b]), want.stringValue, "tracker \(i): chartRefusal on board \(b)")
            }
            rows.checkText(Dashboard.ratePeriod(t)?.rawValue, o["period"]?.stringValue, "tracker \(i): ratePeriod")
            rows.check(Dashboard.statOptions(t).map { "\($0.id.rawValue):\($0.label)" },
                       (o["stats"]?.arrayValue ?? []).map { "\($0.arrayValue?.first?.stringValue ?? ""):\($0.arrayValue?.last?.stringValue ?? "")" },
                       "tracker \(i): statOptions")
            rows.check(Self.json(Dashboard.defaultDraft(t)), Self.norm(o["draft"]), "tracker \(i): defaultDraft")
            rows.check(Dashboard.sourceOptions(t).map { "\($0.value):\($0.label)" },
                       (o["sources"]?.arrayValue ?? []).map { "\($0.objectValue?["value"]?.stringValue ?? ""):\($0.objectValue?["label"]?.stringValue ?? "")" },
                       "tracker \(i): sourceOptions")
            for (k, line) in (o["lead"]?.arrayValue ?? []).enumerated() where k < types.count {
                let got = configs.map { Dashboard.leadStat(t, type: types[k], config: $0).rawValue }
                // A stored stat this app does not know is a total (its figure and note are a total's in the JS too).
                let want = (line.stringValue ?? "").split(separator: " ").map { ChartStat(rawValue: String($0)) == nil ? "total" : String($0) }
                rows.check(got, want, "tracker \(i): leadStat(\(types[k]?.rawValue ?? "none"))")
            }
        }
        for (i, row) in (root["rates"]?.arrayValue ?? []).enumerated() {
            let o = row.objectValue ?? [:]
            let t = trackers[o["t"]?.intValue ?? 0]
            let now = try F.moment(o["now"])
            let entries = try F.entries(o["entries"])
            let rate = Dashboard.goalRate(t, entries, now: now, cal: F.london)
            let wantRate = o["rate"]?.objectValue
            rows.check(rate.map { "\($0.met) of \($0.of) \($0.period.rawValue)" } ?? "null",
                       wantRate.map { "\($0["met"]?.intValue ?? -1) of \($0["of"]?.intValue ?? -1) \($0["period"]?.stringValue ?? "")" } ?? "null",
                       "rates \(i): goalRate at \(o["now"]?.stringValue ?? "")")
            let fig = Dashboard.rateFigure(t, entries, now: now, cal: F.london)
            let want = o["figure"]?.objectValue ?? [:]
            rows.checkText("\(fig.value)|\(fig.unit)|\(fig.sublabel)",
                           "\(want["value"]?.stringValue ?? "")|\(want["unit"]?.stringValue ?? "")|\(want["sublabel"]?.stringValue ?? "")", "rates \(i): rateFigure")
            rows.check(Dashboard.hasGoalLine(t, entries, now: now, cal: F.london), o["goalLine"]?.boolValue ?? false, "rates \(i): hasGoalLine")
        }
        for (i, row) in (root["drafts"]?.arrayValue ?? []).enumerated() {
            let o = row.objectValue ?? [:]
            let t = o["t"]?.intValue.map { trackers[$0] }
            let now = try F.moment(o["now"])
            let w = try o["widget"].flatMap { $0.isNull ? nil : try F.record($0, collection: TrackerCollection.dashboardWidget.nsid) }
            let back = Dashboard.draftFromWidget(w, tracker: t)
            // 05 §3.4: a stored type, period, reduction or stat this app does
            // not know reads as none, so the draft holds the default draft's
            // (the JS keeps the string, and writes it back).
            var wantBack = o["back"]?.objectValue ?? [:]
            let fallback = Dashboard.defaultDraft(t)
            var unknown = false
            for (key, known, value) in [("type", ChartType.allCases.map(\.rawValue), fallback.type.rawValue),
                                        ("period", ChartPeriod.allCases.map(\.rawValue), fallback.period.rawValue),
                                        ("aggregation", ChartAggregation.allCases.map(\.rawValue), fallback.aggregation.rawValue),
                                        ("stat", ChartStat.allCases.map(\.rawValue), fallback.stat.rawValue)] {
                guard let held = wantBack[key]?.stringValue, !known.contains(held) else { continue }
                wantBack[key] = .string(value)
                unknown = true
            }
            rows.check(Self.json(back), Self.norm(.object(wantBack)), "drafts \(i): draftFromWidget")
            // Its fields hold that default where the JS writes the string back.
            if unknown { continue }
            let e = o["edited"]?.objectValue ?? [:]
            var edited = back
            edited.title = e["title"]?.stringValue ?? ""
            edited.showGoal = e["showGoal"]?.boolValue ?? false
            edited.rangeDays = e["rangeDays"]?.intValue ?? -1
            let fields = o["fields"]?.arrayValue ?? []
            try #require(fields.count == 2)
            let patches = [back, edited].map { Dashboard.draftFields($0, tracker: t, now: now, cal: F.london) }
            for (k, name) in ["draftFields", "draftFields of an edit"].enumerated() {
                rows.check(Self.norm(.object(patches[k].values)), Self.norm(fields[k]), "drafts \(i): \(name)")
                // The JS's `title: undefined` is the one key a patch removes.
                let blank = JSText.trim(k == 0 ? back.title : edited.title).isEmpty
                rows.check(patches[k].removed, blank ? ["title"] : [], "drafts \(i): \(name) removes")
                // What updateWidget writes over the stored chart (RecordPatch.applied is its spread).
                if let w, let saved = o["saved"]?.arrayValue, saved.count == 2 {
                    rows.check(Self.norm(.object(patches[k].applied(to: w.value))), Self.norm(saved[k]), "drafts \(i): \(name) saved")
                }
            }
        }
        rows.report("chartPickList, chartRefusal, ratePeriod, statOptions, drafts, sourceOptions, leadStat, goalRate, rateFigure, hasGoalLine")
    }

    static func check(_ tile: WidgetTile, _ want: JSONObject, _ name: String, _ rows: inout Mismatches) {
        rows.check(tile.missing, want["missing"]?.boolValue ?? false, "\(name): missing")
        for (got, key) in [(tile.heading, "heading"), (tile.meta, "meta"), (tile.kindWord, "kindWord"), (tile.value, "value"), (tile.unit, "unit"),
                           (tile.note, "note"), (tile.alt, "alt")] {
            // A meta the JS left undefined (a bar chart's empty branch, a period it does not know) is none here.
            rows.checkText(got, want[key]?.stringValue ?? "", "\(name): \(key)")
        }
        rows.check([tile.wide, tile.deskWide], [want["wide"]?.boolValue ?? false, want["deskWide"]?.boolValue ?? false], "\(name): wide, deskWide")
        rows.check(Self.json(tile.chart), Self.norm(want["chart"]), "\(name): chart")
    }

    @Test func everyTileRow() throws {
        let root = try F.load("js-boards-tiles")
        let pool = try (root["pool"]?.arrayValue ?? []).map { try F.tracker($0) }
        var rows = Mismatches()
        for (i, row) in (root["tiles"]?.arrayValue ?? []).enumerated() {
            let o = row.objectValue ?? [:]
            let t = pool[o["t"]?.intValue ?? 0]
            let now = try F.moment(o["now"])
            let w = try F.record(o["widget"], collection: TrackerCollection.dashboardWidget.nsid)
            let tile = Dashboard.widgetTile(w, tracker: t, entries: try F.entries(o["entries"]), now: now, cal: F.london, locale: F.locale)
            Self.check(tile, o["tile"]?.objectValue ?? [:], "tile \(i) at \(o["now"]?.stringValue ?? "")", &rows)
        }
        // The preview account's boards (check-sharing's `dashboards` variant).
        let p = try F.preview("preview-london-2026-10-18T2020", variant: "dashboards")
        let at = try F.moment(root["previewAt"])
        for row in root["preview"]?.arrayValue ?? [] {
            let o = row.objectValue ?? [:]
            let w = try #require((p.snapshot.widgets ?? []).first { $0.uri == o["widget"]?.stringValue })
            let tracker = p.trackers.first { $0.uri == w.widget.tracker }
            let tile = Dashboard.widgetTile(w, tracker: tracker, entries: tracker.map { p.entriesByTracker[$0.uri] ?? [] } ?? [], now: at, cal: F.london,
                                            locale: F.locale)
            Self.check(tile, o["tile"]?.objectValue ?? [:], "preview \(w.rkey)", &rows)
        }
        rows.report("widgetTile")
    }
}
