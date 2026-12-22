// docs/ios/port/05-utils-trackers.md §2.15 and §5.10's `dashboard.js` rows
// (check-journalboard's board and chart groups). The bench reads the real
// clock; these are pinned to Sunday 18 October 2026, 20:20 in London, and its
// measured group to the Tuesday after.

import Foundation
import Testing
@testable import TrackerKit

@Suite struct DashboardTests {
    static let me = "did:plc:me"
    static let cal = JSCalendar(timeZone: TimeZone(identifier: "Europe/London")!)
    static let locale = Locale(identifier: "en_US")
    static let now = cal.make(2026, 9, 18, 20, 20)
    static let tuesday = cal.make(2026, 9, 20, 21)
    static let metric = UnitsViewer(system: .metric, did: me)
    static let imperial = UnitsViewer(system: .imperial, did: me)

    // MARK: Fixtures

    static func board(_ rkey: String, _ title: String, _ created: String, _ more: JSONObject = [:]) -> DashboardRef {
        let value: JSONObject = ["title": .string(title), "widgets": [], "createdAt": .string(created)]
        return RepoRecord(uri: "at://\(me)/to.atpota.tracker.dashboard/\(rkey)", rkey: rkey,
                          collection: TrackerCollection.dashboard.nsid, value: value.merging(more) { $1 })
    }
    static let boards = [
        board("b2", "Garden", "2026-10-08T21:00:00Z"), board("b1", "Weekly review", "2026-09-28T21:00:00Z"),
        board("b3", "Old", "2026-01-01T00:00:00Z", ["archivedAt": "2026-02-01T00:00:00Z"]),
    ]

    static func tracker(_ substrate: String, _ name: String, _ value: JSONObject, space: String? = nil) -> TrackerRef {
        let rkey = name.lowercased().replacingOccurrences(of: " ", with: "")
        let nsid = "to.atpota.tracker.\(substrate)"
        return RepoRecord(uri: "at://\(me)/\(nsid)/\(rkey)", rkey: rkey, collection: nsid, space: space,
                          value: (["name": .string(name)] as JSONObject).merging(value) { $1 })
    }
    static let run = tracker("number", "Run", [
        "inputMethod": "value", "unit": "km", "scale": 1, "color": "brick",
        "goal": ["type": "reach", "aggregation": "sum", "period": "week", "scope": "current", "targetValue": 200],
    ])
    static let mood = tracker("number", "Mood", ["inputMethod": "rating", "scale": 0, "rating": ["min": 1, "max": 5]])
    static let water = tracker("number", "Water", [
        "inputMethod": "counter", "unit": "glasses", "scale": 0,
        "goal": ["type": "reach", "aggregation": "latest", "targetValue": 8],
    ])
    static let weight = tracker("number", "Weight", ["inputMethod": "value", "unit": "kg", "scale": 1])
    static let reading = tracker("time", "Reading", ["inputMethod": "clock", "categories": ["Fiction"]])
    static let garden = tracker("list", "Garden log", ["inputMethod": "note"])
    static let strength = tracker("dataset", "Strength", [
        "inputMethod": "form",
        "fields": [["key": "sets", "label": "Sets", "type": "number", "scale": 0],
                   ["key": "reps", "label": "Reps", "type": "number", "scale": 0]],
        "rollups": [["key": "volume", "label": "Volume", "expr": "sets * reps"]],
        "goal": ["type": "streak", "basis": "count", "cadence": ["frequency": "weekly", "timesPerPeriod": 3]],
    ])
    static let kitchen = tracker("project", "Kitchen", ["milestones": []])
    static let pulse = tracker("number", "Resting pulse", ["inputMethod": "value", "unit": "bpm", "scale": 0],
                               space: "at://did:plc:x/space/to.atpota.tracker.personal/self")
    static let old = tracker("number", "Old", ["inputMethod": "value", "archivedAt": "2026-01-01T00:00:00Z"])

    static func entry(_ rkey: String, _ day: String, _ value: JSONObject) -> EntryRef {
        RepoRecord(uri: "at://\(me)/to.atpota.tracker.entry/\(rkey)", rkey: rkey, collection: TrackerCollection.entry.nsid,
                   value: (["date": .string(day)] as JSONObject).merging(value) { $1 })
    }
    static func ago(_ n: Int, from at: Date = now) -> String { cal.dayKey(cal.addingDays(-n, to: at)) }
    /// One entry a day ending at `at`, nil for a day with none.
    static func series(_ stored: [Int?], at: Date = now) -> [EntryRef] {
        stored.enumerated().compactMap { i, v in
            v.map { entry("n\(i)", ago(stored.count - 1 - i, from: at), ["value": .int($0)]) }
        }
    }

    static func widget(_ type: String, _ config: JSONObject = [:], title: String? = nil, tracker: String = "at://t") -> WidgetRef {
        var v: JSONObject = ["type": .string(type), "tracker": .string(tracker), "config": .object(config)]
        if let title { v["title"] = .string(title) }
        return RepoRecord(uri: "at://\(me)/w/1", rkey: "1", collection: TrackerCollection.dashboardWidget.nsid, value: v)
    }

    func tile(_ widget: WidgetRef, _ t: TrackerRef?, _ entries: [EntryRef] = [], viewer: UnitsViewer = metric,
              now: Date = now) -> WidgetTile {
        Dashboard.widgetTile(widget, tracker: t, entries: entries, viewer: viewer, now: now, cal: Self.cal, locale: Self.locale)
    }

    /// Run: 10 km every other day for 60 days, at a scale's 10 km.
    static func runs(_ tenKm: Int, at: Date = now) -> [EntryRef] { series((0 ..< 60).map { $0 % 2 == 1 ? tenKm : nil }, at: at) }
    static let weekly: JSONObject = ["rangeDays": 90, "period": "week", "aggregation": "sum", "showGoal": true]

    // MARK: Boards

    @Test func theBoardsToPickFrom() {
        let list = Self.boards
        #expect(Dashboard.liveBoards(list).map(\.rkey) == ["b1", "b2"])
        #expect(Dashboard.liveBoards(nil).isEmpty)
        #expect(Dashboard.boardOptions(list).map(\.label) == ["Your trackers", "Weekly review", "Garden"])
        #expect(Dashboard.boardOptions(list).map(\.id) == [Dashboard.defaultBoard, list[1].uri, list[0].uri])
        #expect(Dashboard.boardForKey(list, "b2")?.rkey == "b2")
        #expect(Dashboard.boardForKey(list, list[1].uri)?.rkey == "b1")
        for key in ["b3", "", "nope", nil] { #expect(Dashboard.boardForKey(list, key) == nil) }
        #expect(Dashboard.boardName(Self.board("x", "  ", "")) == "Untitled board")
        #expect(Dashboard.boardName(nil) == "Untitled board")
    }

    @Test func whatIsWrongWithAName() {
        let list = Self.boards
        func error(_ name: String?, _ own: String? = nil) -> String { Dashboard.boardNameError(name, dashboards: list, selfUri: own) }
        #expect(error("") == "Give the board a name.")
        #expect(error("  \n") == "Give the board a name.")
        #expect(error(nil) == "Give the board a name.")
        #expect(error(String(repeating: "x", count: 201)) == "Keep it to 200 characters.")
        #expect(error(String(repeating: "x", count: 200)) == "")
        // Counted as the web counts them, in code points.
        #expect(error(String(repeating: "👍🏽", count: 100)) == "")
        #expect(error(String(repeating: "👍🏽", count: 101)) == "Keep it to 200 characters.")
        #expect(error(" garden ") == "You have a board called “garden” already.")
        #expect(error("Garden", list[0].uri) == "")
        #expect(error("Old") == "")
        #expect(error("your trackers") == "“Your trackers” is the board every tracker is on. Pick another name.")
        #expect(Dashboard.boardNameMax == 200 && Dashboard.chartTitleMax == 200 && Dashboard.boardMaxCharts == 100)
    }

    @Test func whatADeleteAsks() {
        let garden = Self.boards[0]
        let rest = " Your trackers and everything you have logged stay as they are."
        #expect(Dashboard.deleteBoardWords(garden, count: 5)
            == DeleteBoardWords(title: "Delete Garden?", text: "Its 5 charts go with it." + rest))
        #expect(Dashboard.deleteBoardWords(garden, count: 1).text == "Its chart goes with it." + rest)
        #expect(Dashboard.deleteBoardWords(garden, count: 0).text == "It has no charts." + rest)
    }

    @Test func aBoardsChartsInOrder() {
        func chart(_ rkey: String, _ created: String, on board: String) -> WidgetRef {
            RepoRecord(uri: "at://\(Self.me)/w/\(rkey)", rkey: rkey, collection: TrackerCollection.dashboardWidget.nsid,
                       value: ["dashboard": .string(board), "createdAt": .string(created)])
        }
        let board = Self.board("b1", "Weekly", "2026-09-28T21:00:00Z", [
            "widgets": [.string("at://\(Self.me)/w/w2"), .string("at://\(Self.me)/w/gone"), .string("at://\(Self.me)/w/w1")],
        ])
        let charts = [chart("w1", "1", on: board.uri), chart("w2", "2", on: board.uri), chart("w4", "4", on: board.uri),
                      chart("w3", "3", on: board.uri), chart("w9", "9", on: "at://other")]
        #expect(Dashboard.boardCharts(board, widgets: charts).map(\.rkey) == ["w2", "w1", "w3", "w4"])
        #expect(Dashboard.boardCharts(nil, widgets: charts).isEmpty)
        #expect(Dashboard.boardCharts(board, widgets: nil).isEmpty)
    }

    @Test func movingAChart() {
        let order = ["a", "b", "c"]
        #expect(Dashboard.moveChart(order, "b", by: -1) == ["b", "a", "c"])
        #expect(Dashboard.moveChart(order, "b", by: 1) == ["a", "c", "b"])
        #expect(Dashboard.moveChart(order, "a", by: -1) == order)
        #expect(Dashboard.moveChart(order, "c", by: 1) == order)
        #expect(Dashboard.moveChart(order, "x", by: 1) == order)
        #expect(Dashboard.placeChart(["a", "b", "c", "n"], "n", at: 1) == ["a", "n", "b", "c"])
        #expect(Dashboard.placeChart(["a", "n"], "n", at: 9) == ["a", "n"])
        #expect(Dashboard.placeChart(["a", "b"], "n", at: -3) == ["n", "a", "b"])
    }

    @Test func phoneWidths() {
        #expect(Dashboard.phoneSpans([true, false, false, true]) == [2, 1, 1, 2])
        #expect(Dashboard.phoneSpans([true, false, true]) == [2, 2, 2])
        #expect(Dashboard.phoneSpans([false, false, false]) == [1, 1, 2])
        #expect(Dashboard.phoneSpans([true, false, true, false, false, false]) == [2, 2, 2, 1, 1, 2])
        #expect(Dashboard.phoneSpans([]).isEmpty)
    }

    // MARK: Which trackers

    @Test func whatTheSheetLists() {
        let list = [Self.run, Self.mood, Self.kitchen, Self.pulse, Self.old, Self.garden]
        #expect(Dashboard.chartPickList(list).compactMap { $0.value["name"]?.stringValue }
            == ["Garden log", "Mood", "Resting pulse", "Run"])
        #expect(Dashboard.archivedChartable(list) == 1)
        let archived: JSONObject = ["archivedAt": "2026-01-01T00:00:00Z"]
        #expect(Dashboard.archivedChartable([Self.tracker("project", "P", archived), Self.tracker("game", "G", archived)]) == 0)
        #expect(Dashboard.archivedChartable(nil) == 0 && Dashboard.chartPickList(nil).isEmpty)
    }

    @Test func whyAChartIsRefused() {
        let open = Self.board("b", "Weekly", "")
        var inSpace = open
        inSpace.space = Self.pulse.space
        #expect(Dashboard.chartRefusal(Self.run, dashboard: open) == "")
        #expect(Dashboard.chartRefusal(Self.pulse, dashboard: open)
            == "Resting pulse is in a private space. Charts of private trackers can’t go on a board yet.")
        #expect(Dashboard.chartRefusal(Self.pulse, dashboard: inSpace) == "")
        #expect(Dashboard.chartRefusal(Self.kitchen, dashboard: open)
            == "Kitchen is a project. Its steps show on its page, not in a chart.")
        #expect(Dashboard.chartRefusal(Self.tracker("game", "Darts", [:]), dashboard: open) == "Darts can't be charted yet.")
        #expect(Dashboard.chartRefusal(Self.old, dashboard: open) == "Old is archived. Unarchive it to chart it.")
        #expect(Dashboard.chartRefusal(nil, dashboard: open) == "Pick a tracker to chart.")
    }

    // MARK: The sheet

    @Test func theSheetsChoices() {
        #expect(Dashboard.chartKinds().map(\.id) == [.line, .bar, .heatmap, .stat])
        #expect(Dashboard.chartKinds().map(\.label) == ["Line", "Bars", "Calendar", "Figure"])
        #expect(Dashboard.chartKinds(.area).map(\.label) == ["Line", "Area", "Bars", "Calendar", "Figure"])
        #expect(Dashboard.ranges.map(\.id) == [30, 90, 180, 365, 0])
        #expect(Dashboard.ranges.map(\.label) == ["30 days", "90 days", "6 months", "1 year", "All time"])
        #expect(Dashboard.periods.map(\.label) == ["Day", "Week", "Month", "Year"])
        #expect(Dashboard.aggregations.map(\.id) == ChartAggregation.allCases)
        #expect(Dashboard.aggregations.map(\.label) == ["Total", "Average", "Highest", "Lowest", "Latest", "Days logged"])
        #expect(Dashboard.stats.map(\.id) == ChartStat.allCases)
        #expect(Dashboard.stats.map(\.label)
            == ["Total", "Average", "Latest", "Streak", "Best day", "Days logged", "Days the goal was met"])
        #expect(Dashboard.sourceOptions(Self.strength).map(\.id) == ["count", "field:sets", "field:reps", "rollup:volume"])
    }

    @Test func aFirstDraft() {
        func draft(_ t: TrackerRef?) -> ChartDraft { Dashboard.defaultDraft(t) }
        #expect(draft(Self.run) == ChartDraft(trackerUri: Self.run.uri, type: .bar, showGoal: true))
        #expect(draft(Self.mood) == ChartDraft(trackerUri: Self.mood.uri, type: .line, rangeDays: 30))
        #expect(draft(Self.water) == ChartDraft(trackerUri: Self.water.uri, type: .heatmap))
        #expect(draft(Self.weight) == ChartDraft(trackerUri: Self.weight.uri, type: .line, rangeDays: 30, aggregation: .mean))
        #expect(draft(Self.reading) == ChartDraft(trackerUri: Self.reading.uri, type: .bar))
        #expect(draft(Self.garden) == ChartDraft(trackerUri: Self.garden.uri, type: .heatmap))
        #expect(draft(Self.strength) == ChartDraft(trackerUri: Self.strength.uri, type: .bar, source: "rollup:volume"))
        #expect(draft(nil) == ChartDraft(type: .bar))
    }

    func fields(_ t: TrackerRef, _ change: (inout ChartDraft) -> Void = { _ in }) -> RecordPatch {
        var draft = Dashboard.defaultDraft(t)
        change(&draft)
        return Dashboard.draftFields(draft, tracker: t, viewer: Self.metric, now: Self.now, cal: Self.cal)
    }

    @Test func aDraftAsARecord() {
        let run = fields(Self.run) { $0.title = "  " }
        #expect(run.values == [
            "tracker": .string(Self.run.uri), "type": "bar",
            "config": ["period": "week", "aggregation": "sum", "rangeDays": 90, "showGoal": true],
        ])
        #expect(run.removed == ["title"])
        #expect(fields(Self.weight) { $0.showGoal = true }.values["config"] == ["rangeDays": 30])
        #expect(fields(Self.reading) { ($0.type, $0.stat) = (.stat, .average) }.values["config"] == ["stat": "average"])
        #expect(fields(Self.strength).values["config"]
            == ["period": "week", "aggregation": "sum", "rangeDays": 90, "basis": "rollup", "fieldKey": "volume"])
        #expect(fields(Self.garden) { $0.rangeDays = 0 }.values["config"] == [:])
        #expect(fields(Self.garden) { $0.title = " Beds " }.values["title"] == "Beds")
    }

    @Test func aStoredChartAsADraft() {
        var stored = fields(Self.run).values
        stored["title"] = "Run km"
        var widget = Self.widget("bar")
        widget.value = stored
        let back = Dashboard.draftFromWidget(widget, tracker: Self.run)
        #expect(back == ChartDraft(trackerUri: Self.run.uri, title: "Run km", type: .bar, showGoal: true))
        #expect(Dashboard.draftFromWidget(Self.widget("heatmap"), tracker: Self.garden).rangeDays == 0)
        // A stored rate whose tracker has no goal met per period is offered as the total.
        #expect(Dashboard.draftFromWidget(Self.widget("stat", ["stat": "rate"]), tracker: Self.weight).stat == .total)
        #expect(Dashboard.draftFromWidget(Self.widget("stat", ["stat": "rate"]), tracker: Self.run).stat == .rate)
        #expect(Dashboard.draftFromWidget(Self.widget("bar", ["basis": "field", "fieldKey": "reps"]), tracker: Self.strength)
            .source == "field:reps")
    }

    // MARK: Tiles

    @Test func barsOfAWeeklyTotal() throws {
        let t = tile(Self.widget("bar", Self.weekly), Self.run, Self.runs(100))
        guard case .bars(let values, let top, let goalTop, let labels)? = t.chart else { Issue.record("bars"); return }
        #expect((1...12).contains(values.count) && labels.count == values.count && top == 40)
        #expect(goalTop == 50)
        #expect([t.value, t.unit, t.note, t.meta, t.kindWord] == ["300", "km", "total, the last 90 days", "Each week", "Bars, each week"])
        #expect(t.wide && !t.deskWide && !t.missing && t.heading == "Run")
        #expect(t.alt.hasPrefix("Each week, total:") && t.alt.hasSuffix(". Goal 20 km"))
    }

    @Test func aRatingsLine() {
        let t = tile(Self.widget("line", ["rangeDays": 30]), Self.mood, Self.series([3, 4, 2, 3, 4, 4, nil]))
        guard case .line(let values, let lo, let hi, let goalTop)? = t.chart else { Issue.record("a line"); return }
        #expect(lo == 1 && hi == 5 && values.count == 30 && goalTop == nil)
        #expect(t.value == "3.3" && t.note == "average, the last 30 days" && t.meta == "Each day")
        #expect(t.alt == "Line of each day over the last 30 days: from 3 to 4")
    }

    @Test func aCalendar() {
        let days = Self.series((0 ..< 20).map { $0 % 3 == 0 ? 4 : 8 })
        let t = tile(Self.widget("heatmap", ["rangeDays": 90]), Self.water, days)
        guard case .heatmap(let columns)? = t.chart else { Issue.record("a calendar"); return }
        #expect(columns.weeks == 13 && columns.cols.allSatisfy { $0.count == 7 } && columns.top == 8)
        for cell in columns.cols.joined() where (cell.value ?? 0) > 0 { #expect(cell.step == (cell.value == 8 ? 4 : 2)) }
        #expect(t.meta == "" && t.note == "total, the last 90 days" && t.kindWord == "Calendar" && t.wide && !t.deskWide)
        #expect(t.alt == "Calendar of 13 weeks: 20 of 91 days logged, the most 8 glasses in a day")
        #expect(tile(Self.widget("heatmap"), Self.water, days).deskWide)

        // Days still to come have no step.
        let wednesday = Self.cal.make(2026, 9, 14, 12)
        guard case .heatmap(let midweek)? = tile(Self.widget("heatmap", ["rangeDays": 90]), Self.water,
                                                 Self.series([8, 8], at: wednesday), now: wednesday).chart else {
            Issue.record("a calendar"); return
        }
        let ahead = midweek.cols.joined().filter(\.future)
        #expect(ahead.count == 4 && ahead.allSatisfy { $0.step == nil })
    }

    /// "The most 1 entries in a day" says nothing "days logged" doesn't.
    @Test func aCalendarOfOneADay() {
        let month = Self.widget("heatmap", ["rangeDays": 30])
        let notes = [0, 2, 5].map { Self.entry("g\($0)", Self.ago($0), ["value": 1, "note": "Weeded"]) }
        #expect(tile(month, Self.garden, notes).alt == "Calendar of 5 weeks: 3 of 35 days logged")
        let ones = Self.series([1, nil, nil, 1, nil, 1])
        #expect(tile(month, Self.water, ones).alt == "Calendar of 5 weeks: 3 of 35 days logged")
        let two = notes + [Self.entry("g9", Self.ago(0), ["value": 1, "note": "Again"])]
        #expect(tile(month, Self.garden, two).alt.hasSuffix(", the most 2 entries in a day"))
    }

    @Test func theCalendarsSteps() {
        let cells = (0 ..< 5).map { i in
            CalendarCell(key: "\(i)", date: Self.now, value: Double(i), today: false, future: false, weekday: i)
        }
        #expect(Dashboard.heatmapColumns(cells).cols == [cells.map {
            HeatmapCell(key: $0.key, value: $0.value, today: false, future: false, step: [nil, 1, 2, 3, 4][$0.weekday])
        }])
        #expect(Dashboard.heatmapColumns([]) == HeatmapColumns(cols: [], top: 0))
    }

    @Test func aMeasuresLatest() {
        let t = tile(Self.widget("line", ["rangeDays": 30]), Self.weight, Self.series([720, 718, nil, 715]))
        #expect(t.value == "71.5" && t.unit == "kg" && t.note == "latest")
        guard case .line(let values, let lo, let hi, _)? = t.chart else { Issue.record("a line"); return }
        #expect(values.contains(nil) && lo == 71.5 && hi == 72)
    }

    @Test func aFigureOfTime() {
        let sessions = (0 ..< 3).map { Self.entry("t\($0)", Self.ago($0), ["value": 3960, "choice": "Fiction"]) }
        let t = tile(Self.widget("stat", ["stat": "total"], title: "Reading time"), Self.reading, sessions)
        #expect(t == WidgetTile(heading: "Reading time", kindWord: "Figure", value: "3h 18m", note: "total, all time"))
        let split = tile(Self.widget("distribution"), Self.reading, sessions)
        #expect(split.chart == .split([HBarSegment(title: "Fiction", value: 11880, display: "3h 18m")]))
        #expect(split.meta == "Categories" && split.kindWord == "Split" && split.alt == "" && !split.wide)
    }

    @Test func aFormsTotal() {
        let rows = [0, 2].map { n in
            Self.entry("s\(n)", Self.ago(n), ["fields": [["key": "sets", "value": 5], ["key": "reps", "value": 5]]])
        }
        let config = Self.weekly.merging(["basis": "rollup", "fieldKey": "volume"]) { $1 }
        let t = tile(Self.widget("bar", config, title: "Volume"), Self.strength, rows)
        #expect(t.value == "50" && t.note == "total, the last 90 days" && t.heading == "Volume")
        // Its rows lead with the streak its goal counts.
        #expect(tile(Self.widget("bar", Self.weekly), Self.strength, rows).note == "weekly streak")
    }

    @Test func nothingToDraw() {
        let empty = tile(Self.widget("line", ["rangeDays": 30]), Self.garden)
        #expect(empty == WidgetTile(heading: "Garden log", meta: "Each day", kindWord: "Line, each day", note: "Nothing logged yet."))
        #expect(tile(Self.widget("bar", ["period": "month"]), Self.garden).meta == "Each month")
        let gone = tile(Self.widget("bar", title: "Old run"), nil)
        #expect(gone == WidgetTile(missing: true, heading: "Old run", kindWord: "Bars",
                                   note: "Its tracker was deleted. Edit the chart to pick another, or remove it."))
    }

    /// A chart is as of the moment it is drawn at.
    @Test func asOfTheMomentGiven() {
        let daily = Self.tracker("number", "Stretch", [
            "inputMethod": "toggle", "scale": 0,
            "goal": ["type": "streak", "cadence": ["frequency": "daily", "timesPerPeriod": 1]],
        ])
        let done = Self.series([1, 1, 1, 1, 1])
        let streak = Self.widget("stat", ["stat": "streak"])
        let later = Self.cal.make(2026, 9, 25, 12)
        #expect(tile(streak, daily, done).value == "5")
        #expect(tile(streak, daily, done, now: later).value == "0")
        #expect(tile(streak, daily, done, now: Self.cal.make(2026, 9, 16, 21)).value == "3")
        let week = tile(Self.widget("line", ["rangeDays": 7]), daily, done, now: later)
        #expect(week.value == "" && week.note == "Nothing logged yet." && week.chart == nil)
    }

    // MARK: The rate

    func rate(_ t: TrackerRef, _ entries: [EntryRef]) -> GoalRate? {
        Dashboard.goalRate(t, entries: entries, viewer: Self.metric, now: Self.now, cal: Self.cal)
    }

    @Test func howOftenAGoalWasMet() {
        #expect(Dashboard.ratePeriod(Self.water) == .day)
        // Days of 8, 6, 8 and 5; today is not yet, until it is met.
        #expect(rate(Self.water, Self.series([8, 6, 8, 5, 5])) == GoalRate(met: 2, of: 4, period: .day))
        #expect(rate(Self.water, Self.series([8, 6, 8, 5, 8])) == GoalRate(met: 3, of: 5, period: .day))
        let t = tile(Self.widget("stat", ["stat": "rate"]), Self.water, Self.series([8, 6, 8, 5, 5]))
        #expect([t.value, t.unit, t.note] == ["50", "%", "2 of 4 days met"])

        // 20 km a week: 25, 18 and 20.
        #expect(Dashboard.ratePeriod(Self.run) == .week)
        let weeks = [("2026-09-21", 150), ("2026-09-23", 100), ("2026-09-28", 120), ("2026-09-29", 60), ("2026-10-05", 200)]
            .map { Self.entry($0.0, $0.0, ["value": .int($0.1)]) }
        #expect(rate(Self.run, weeks) == GoalRate(met: 2, of: 3, period: .week))
        #expect(rate(Self.run, weeks.reversed()) == GoalRate(met: 2, of: 3, period: .week))

        // A weekly streak of three rows.
        #expect(Dashboard.ratePeriod(Self.strength) == .week)
        let rows = ["2026-10-05", "2026-10-06", "2026-10-07", "2026-10-13"].map { Self.entry($0, $0, ["fields": []]) }
        #expect(rate(Self.strength, rows) == GoalRate(met: 1, of: 1, period: .week))
    }

    /// A form's column can be blank on a day: its latest reading is an older one.
    @Test func theLatestReadingBeforeABlankDay() {
        let form = Self.tracker("dataset", "Pulse", [
            "fields": [["key": "bpm", "label": "Beats", "type": "number", "scale": 0]],
            "goal": ["type": "reach", "basis": "field", "key": "bpm", "aggregation": "latest", "direction": "decrease",
                     "targetValue": 60],
        ])
        func row(_ day: String, _ bpm: Int?) -> EntryRef {
            Self.entry(day, day, ["fields": bpm.map { [["key": "bpm", "value": .int($0)]] } ?? []])
        }
        let rows = [row("2026-10-01", 58), row("2026-10-02", nil), row("2026-10-03", nil), row("2026-10-04", 70), row("2026-10-05", nil)]
        #expect(rate(form, rows) == GoalRate(met: 3, of: 5, period: .day))

        // An entry with no amount reads as 0, never as the one before it.
        let glasses = [("2026-10-01", 9), ("2026-10-02", nil), ("2026-10-03", 5), ("2026-10-04", nil)]
            .map { day, n in Self.entry(day, day, n.map { ["value": .int($0)] } ?? [:]) }
        #expect(rate(Self.water, glasses) == GoalRate(met: 1, of: 4, period: .day))
    }

    @Test func aGoalWithNoRate() {
        #expect([Self.weight, Self.mood, Self.garden].allSatisfy { Dashboard.ratePeriod($0) == nil })
        let pages = Self.tracker("number", "Pages", [
            "inputMethod": "value", "scale": 0, "goal": ["type": "reach", "aggregation": "sum", "targetValue": 4000],
        ])
        #expect(Dashboard.ratePeriod(pages) == nil && Dashboard.ratePeriod(nil) == nil)
        #expect(!Dashboard.statOptions(Self.weight).contains { $0.id == .rate })
        #expect(Dashboard.statOptions(Self.run).last == ChartOption(id: .rate, label: "Weeks the goal was met"))
        #expect(Dashboard.statOptions(Self.water).last?.label == "Days the goal was met")
        let stat = Self.widget("stat", ["stat": "rate"])
        let none = tile(stat, Self.weight, Self.series([710, 720]))
        #expect(none.value == "" && none.unit == "" && none.note == "Weight has no goal. Edit the chart to pick another figure.")
        #expect(tile(stat, pages, Self.series([5])).note
            == "Pages’s goal is met once, not each day or week. Edit the chart to pick another figure.")
        #expect(tile(stat, Self.water).note == "Nothing logged yet.")
    }

    /// Time keeps the %, though its other figures are durations.
    @Test func aTimeTrackersRate() {
        let practice = Self.tracker("time", "Practice", [
            "inputMethod": "clock", "goal": ["type": "streak", "cadence": ["frequency": "daily"]],
        ])
        let sessions = [1, 2].map { Self.entry("p\($0)", Self.ago($0), ["value": 600]) }
        let t = tile(Self.widget("stat", ["stat": "rate"]), practice, sessions)
        #expect([t.value, t.unit, t.note] == ["100", "%", "2 of 2 days met"])
    }

    /// Ten years of days, judged a day at a time, without reading the whole
    /// log for each.
    @Test func aLongLogsRate() throws {
        let long = Self.series((0 ..< 3650).map { $0 % 4 == 0 ? 5 : 8 })
        let started = ContinuousClock.now
        let r = try #require(rate(Self.water, long))
        #expect(r.of == 3650 && r.met == 2737)
        #expect(ContinuousClock.now - started < .seconds(20))
    }

    // MARK: The goal's line

    @Test func whereAGoalSits() {
        #expect(Dashboard.lineGoalTop(5, 0, 10) == 50)
        #expect(Dashboard.lineGoalTop(10, 0, 10) == 10 && Dashboard.lineGoalTop(0, 0, 10) == 90)
        #expect(Dashboard.lineGoalTop(3, 3, 3) == 50)
        #expect(Dashboard.lineGoalTop(nil, 0, 1) == nil && Dashboard.lineGoalTop(.infinity, 0, 1) == nil)
        #expect(Dashboard.barGoalTop(20, 40) == 50 && Dashboard.barGoalTop(40, 40) == 0 && Dashboard.barGoalTop(80, 40) == 0)
        #expect(Dashboard.barGoalTop(5, 0) == nil && Dashboard.barGoalTop(nil, 40) == nil)
        func line(_ t: TrackerRef) -> Bool { Dashboard.hasGoalLine(t, viewer: Self.metric, now: Self.now, cal: Self.cal) }
        #expect(line(Self.run) && line(Self.water) && !line(Self.weight) && !line(Self.strength))
    }

    // MARK: Measured charts (P8.1)

    static let runM = tracker("number", "Run km", [
        "inputMethod": "value", "unit": "m", "scale": 3, "dimension": "distance",
        "goal": ["type": "reach", "aggregation": "sum", "period": "week", "scope": "current", "targetValue": 20_000_000],
    ])
    static let weightM = tracker("number", "Weight kg", ["inputMethod": "value", "unit": "g", "scale": 1, "dimension": "mass"])
    static let liftsM = tracker("dataset", "Lifts", [
        "inputMethod": "form",
        "fields": [["key": "sets", "label": "Sets", "type": "number", "scale": 0],
                   ["key": "reps", "label": "Reps", "type": "number", "scale": 0],
                   ["key": "weight", "label": "Weight", "type": "number", "unit": "g", "scale": 1, "dimension": "mass"]],
        "rollups": [["key": "volume", "label": "Volume", "expr": "sets * reps * weight", "dimension": "mass"]],
    ])

    @Test func measuredTiles() {
        let at = Self.tuesday
        let runs = Self.runs(10_000_000, at: at)
        let grams = Self.series([720_000, 718_000, nil, 715_000], at: at)
        let lifts = [0, 2].map { n in
            Self.entry("l\(n)", Self.ago(n, from: at),
                       ["fields": [["key": "sets", "value": 5], ["key": "reps", "value": 5], ["key": "weight", "value": 1_000_000]]])
        }
        let volume = Self.weekly.merging(["basis": "rollup", "fieldKey": "volume"]) { $1 }
        func tiles(_ v: UnitsViewer) -> [WidgetTile] {
            [tile(Self.widget("bar", Self.weekly), Self.runM, runs, viewer: v, now: at),
             tile(Self.widget("line", ["rangeDays": 30]), Self.weightM, grams, viewer: v, now: at),
             tile(Self.widget("bar", volume), Self.liftsM, lifts, viewer: v, now: at),
             tile(Self.widget("stat", ["stat": "best", "basis": "field", "fieldKey": "weight"]), Self.liftsM, lifts, viewer: v, now: at)]
        }
        let metric = tiles(Self.metric), imperial = tiles(Self.imperial)
        #expect(metric.map { "\($0.value) \($0.unit)" } == ["300.00 km", "71.5 kg", "5,000.0 kg", "100.0 kg"])
        #expect(imperial.map { "\($0.value) \($0.unit)" } == ["186.41 mi", "157.6 lb", "11,023.1 lb", "220.5 lb"])
        #expect(metric[0].note == "total, the last 90 days" && metric[1].note == "latest")
        #expect(metric[0].alt.hasSuffix("Goal 20.00 km") && metric[0].alt.contains(" 10.00 km"))
        #expect(imperial[0].alt.hasSuffix("Goal 12.43 mi") && imperial[0].alt.contains(" 6.21 mi"))
        #expect(metric[1].alt == "Line of each day over the last 30 days: from 72.0 kg to 71.5 kg")
        #expect(imperial[1].alt == "Line of each day over the last 30 days: from 158.7 lb to 157.6 lb")
        #expect(metric[2].alt.hasSuffix("2,500.0 kg"))
        // The drawing is the record's, whoever reads it.
        #expect(metric.map(\.chart) == imperial.map(\.chart))
        guard case .line(_, let lo, let hi, _)? = metric[1].chart else { Issue.record("a line"); return }
        #expect(lo == 71500 && hi == 72000)

        let average = tile(Self.widget("stat", ["stat": "average"]), Self.weightM, grams, now: at)
        #expect(average.value == "71.8" && average.unit == "kg")
        // A count of days is never a distance.
        let counted = tile(Self.widget("bar", ["rangeDays": 90, "period": "week", "aggregation": "count"]), Self.runM, runs, now: at)
        #expect(counted.alt.hasPrefix("Each week, days logged:") && !counted.alt.contains(" km"))
        // A free-text unit never converts.
        let free = tile(Self.widget("line", ["rangeDays": 30]), Self.weight, Self.series([720, 718, nil, 715], at: at),
                        viewer: Self.imperial, now: at)
        #expect(free.value == "71.5" && free.unit == "kg")
    }

    // MARK: A workout's moving time (D-28)

    @Test func movingTimeIsADuration() {
        func columns(_ unit: String) -> JSONValue {
            [["key": "distance", "label": "Distance", "type": "number", "dimension": "distance", "unit": "m", "scale": 3],
             ["key": "moving", "label": "Moving time", "type": "duration", "unit": .string(unit), "scale": 0]]
        }
        func workout(_ unit: String) -> TrackerRef {
            Self.tracker("dataset", "Running", ["inputMethod": "form", "entryMode": "workout", "sport": "run", "fields": columns(unit)])
        }
        func row(_ day: String, _ moving: Int) -> EntryRef {
            Self.entry(day, "2026-10-\(day)", ["fields": [["key": "distance", "value": 10_000_000], ["key": "moving", "value": .int(moving)]]])
        }
        let rows = [row("06", 4800), row("13", 3130), row("15", 3725), row("17", 2700)]
        func moving(_ type: String, _ config: JSONObject, _ t: TrackerRef? = nil, _ entries: [EntryRef]? = nil) -> WidgetTile {
            tile(Self.widget(type, (["basis": "field", "fieldKey": "moving"] as JSONObject).merging(config) { $1 }),
                 t ?? workout("s"), entries ?? rows)
        }
        let weeks: JSONObject = ["rangeDays": 30, "period": "week", "aggregation": "sum"]
        let bars = moving("bar", weeks)
        #expect(bars.value == "3h 59m" && bars.unit == "" && bars.alt.hasSuffix("Oct 5 1h 20m, Oct 12 2h 39m"))
        #expect(moving("stat", ["stat": "best"]).value == "1h 20m" && moving("stat", ["stat": "best"]).unit == "")
        #expect(moving("stat", ["stat": "average"]).value == "59m")
        #expect(moving("bar", weeks.merging(["aggregation": "count"]) { $1 }).alt.hasSuffix("Oct 5 1, Oct 12 3"))
        #expect(moving("line", ["rangeDays": 7]).alt == "Line of each day over the last 7 days: from 52m to 45m")
        // Another client's minutes read as minutes.
        #expect(moving("stat", ["stat": "total"], workout("min"), [row("13", 52), row("15", 62)]).value == "1h 54m")
        // A plain form's seconds stay seconds, and a workout's distance a distance.
        let plain = moving("bar", weeks, Self.tracker("dataset", "Log", ["inputMethod": "form", "fields": columns("s")]))
        #expect(plain.value == "14,355" && plain.unit == "s")
        let km = tile(Self.widget("stat", ["basis": "field", "fieldKey": "distance", "stat": "total"]), workout("s"), rows)
        #expect(km.value == "40" && km.unit == "km")
    }

    // MARK: Private columns (P8.3)

    @Test func whatReadsAPrivateValue() {
        let form: JSONObject = [
            "inputMethod": "form", "visibility": "public",
            "fields": [["key": "km", "label": "Distance", "type": "number"],
                       ["key": "hr", "label": "Heart rate", "type": "number", "visibility": "private"],
                       ["key": "kcal", "label": "Calories", "type": "number", "visibility": "unlisted"]],
            "rollups": [["key": "beats", "label": "Beats", "expr": "km * hr"], ["key": "load", "label": "Load", "expr": "km * kcal"]],
            "goal": ["type": "streak", "cadence": ["frequency": "weekly", "timesPerPeriod": 2]],
        ]
        let ride = Self.tracker("dataset", "Ride", form)
        let paced = Self.tracker("dataset", "Ride", form.merging(["goal": [
            "type": "reach", "basis": "field", "key": "hr", "aggregation": "mean", "direction": "decrease", "targetValue": 140,
        ]]) { $1 })
        func reads(_ type: String, _ config: JSONObject = [:], _ t: TrackerRef? = nil) -> Bool {
            Dashboard.widgetReadsPrivate(Self.widget(type, config), tracker: t ?? ride)
        }
        #expect(reads("line", ["basis": "field", "fieldKey": "hr"]))
        #expect(reads("bar", ["basis": "rollup", "fieldKey": "beats"]))
        #expect(!reads("line", ["basis": "field", "fieldKey": "km"]))
        #expect(!reads("line", ["basis": "field", "fieldKey": "kcal"]))
        #expect(!reads("bar", ["basis": "rollup", "fieldKey": "load"]))
        #expect(!reads("heatmap"))
        #expect(reads("stat", ["stat": "rate"], paced))
        #expect(!reads("stat", ["stat": "rate"]))
        #expect(!reads("stat", ["stat": "total"], paced))
        #expect(!Dashboard.widgetReadsPrivate(nil, tracker: ride))
        #expect(!Dashboard.widgetReadsPrivate(Self.widget("line"), tracker: nil))
        for t in [Self.run, Self.mood, Self.water, Self.weight, Self.reading, Self.garden, Self.strength, Self.kitchen] {
            for type in ["line", "bar", "heatmap", "area", "stat"] {
                #expect(!reads(type, ["basis": "field", "fieldKey": "reps", "stat": "rate"], t))
            }
        }
    }

    // MARK: Words from a newer version

    /// A stored name this version doesn't know draws as the web draws it.
    @Test func namesItDoesntKnow() {
        let t = tile(Self.widget("ring", ["rangeDays": 30]), Self.run, Self.runs(100))
        #expect(t.kindWord == "Line, each day" && t.meta == "Each day")
        let figure = tile(Self.widget("stat", ["stat": "median"]), Self.run, Self.runs(100))
        #expect(figure.value == "300" && figure.note == "total, all time")
        #expect(Dashboard.draftFromWidget(Self.widget("ring"), tracker: Self.run).type == .line)
    }
}
