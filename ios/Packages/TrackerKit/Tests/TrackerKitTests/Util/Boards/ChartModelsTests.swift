// docs/ios/port/05-utils-trackers.md §5.10 (`utils/charts.js`): which series a
// chart reads, its headline, the config a widget stores and one model per
// widget. `dashboard.js`' tiles over these are `DashboardTests`.

import Foundation
import Testing
@testable import TrackerKit

@Suite struct ChartModelsTests {
    let fx = ModelsFixture.shared
    static let metric = UnitsViewer(system: .metric, did: "did:plc:me")
    static let imperial = UnitsViewer(system: .imperial, did: "did:plc:me")

    static func widget(_ type: ChartType, _ tracker: TrackerRef?, _ config: JSONObject = [:], title: String? = nil) -> WidgetRef {
        var v: JSONObject = ["type": .string(type.rawValue), "tracker": .string(tracker?.uri ?? "at://gone"),
                             "config": .object(config)]
        if let title { v["title"] = .string(title) }
        return RepoRecord(uri: "at://did:plc:me/w/1", rkey: "1", collection: TrackerCollection.dashboardWidget.nsid, value: v)
    }

    func model(_ type: ChartType, _ rkey: String, _ config: JSONObject = [:], title: String? = nil,
               entries: [EntryRef]? = nil) -> WidgetModel {
        let t = fx.tracker(rkey)
        return ChartModels.widgetModel(Self.widget(type, t, config, title: title), tracker: t,
                                       entries: entries ?? fx.entries(of: t), viewer: fx.viewer, now: fx.now, cal: fx.cal,
                                       locale: fx.locale)
    }

    func text(_ f: ChartFormat, _ v: Double, _ viewer: UnitsViewer = metric) -> String {
        f.text(v, viewer: viewer, locale: fx.locale)
    }

    // MARK: Words and choices

    @Test func whatAChartIsCalled() {
        #expect(ChartType.allCases.map(\.word) == ["Calendar", "Days", "Days", "Periods", "Figure", "Split"])
        #expect(ChartPeriod.allCases.map(\.word) == ["Daily", "Weekly", "Monthly", "Yearly"])
        #expect(ChartStat.allCases.map(\.word)
            == ["Total", "Average", "Current", "Streak", "Best day", "Days logged", "Success rate"])
        #expect(ChartModels.splitWord(.time) == "Categories")
        #expect(ChartModels.splitWord(.list) == "Choices")
        #expect(ChartModels.typeWords(.list, current: .line).map(\.id) == [.heatmap, .line, .bar, .stat, .distribution])
        #expect(ChartModels.typeWords(.list, current: .line).last?.label == "Choices")
        #expect(ChartModels.typeWords(.time, current: nil).last?.label == "Categories")
        #expect(ChartModels.typeWords(.number, current: .area).map(\.label)
            == ["Calendar", "Days", "Periods", "Figure", "Days (area)"])
        #expect(ChartModels.WidgetOptions.range.map(\.label) == ["All time", "30 days", "90 days", "6 months", "1 year"])
        #expect(ChartModels.WidgetOptions.period.map(\.label) == ["Day", "Week", "Month", "Year"])
        #expect(ChartModels.WidgetOptions.aggregation.map(\.label) == ["Sum", "Mean", "Max", "Min", "Last", "Count"])
        #expect(ChartModels.WidgetOptions.aggregation.map(\.id) == ChartAggregation.allCases)
        #expect(ChartModels.WidgetOptions.stat.map(\.label) == ChartStat.allCases.map(\.word))
    }

    @Test func whatCanBeCharted() {
        #expect(ChartModels.datasetSources(fx.tracker("strength")).map(\.id)
            == ["count", "field:reps", "field:weight", "rollup:volume"])
        #expect(ChartModels.datasetSources(nil) == [ChartOption(id: "count", label: "Rows")])
        var inSpace = fx.tracker("run")
        inSpace.space = "at://did:plc:me/space/to.atpota.tracker.personal/self"
        let charted = ChartModels.chartableTrackers(fx.trackers + [inSpace])
        #expect(charted == fx.live.filter { [.number, .time, .list, .dataset].contains($0.substrate) })
        #expect(ChartModels.chartableTrackers(nil).isEmpty)
    }

    // MARK: The config

    @Test func aConfigHoldsWhatItsTypeReads() {
        #expect(ChartModels.widgetConfig(type: .bar, rangeDays: 90, period: .month, aggregation: .mean, showGoal: true)
            == ["rangeDays": 90, "period": "month", "aggregation": "mean", "showGoal": true])
        #expect(ChartModels.widgetConfig(type: .stat, stat: .best, isDataset: true, source: "field:weight")
            == ["stat": "best", "basis": "field", "fieldKey": "weight"])
        #expect(ChartModels.widgetConfig(type: .heatmap) == [:])
        #expect(ChartModels.widgetConfig(type: .distribution, isDataset: true) == [:])
        #expect(ChartModels.widgetConfig(type: .line, isDataset: true) == ["basis": "count"])
        #expect(ChartModels.sourceOf(WidgetConfig(raw: ["basis": "rollup", "fieldKey": "volume"])) == "rollup:volume")
        #expect(ChartModels.sourceOf(WidgetConfig(raw: [:])) == "count")
        #expect(ChartModels.sourceOf(nil) == "count")
    }

    @Test func ranges() {
        #expect([7, 30, 90, 180, 365, 0, nil, 45].map(ChartModels.rangeWord)
            == ["7 days", "30 days", "90 days", "6 months", "1 year", "all time", "all time", "45 days"])
        let capped = ChartModels.capBars(Array(0..<14))
        #expect(capped.rows == Array(2..<14))
        #expect(capped.of == 14)
        #expect(ChartModels.capBars([1, 2]).rows == [1, 2])
    }

    // MARK: Cells, gaps and goals

    @Test func aCellsRole() {
        #expect(CellRole.allCases == [.solid, .mark, .mid, .soft])
        let rows: [(Double?, Double, CellRole?)] = [
            (0, 10, nil), (nil, 10, nil), (5, 0, .solid), (10, 10, .solid), (8, 10, .solid), (6, 10, .mark), (3, 10, .mid),
            (1, 10, .soft),
        ]
        for (value, top, role) in rows { #expect(ChartModels.cellTint(value, top: top) == role) }
    }

    @Test func gapsAndGoalLines() {
        func points(_ empty: [Bool]) -> [SeriesPoint] {
            empty.map { SeriesPoint(key: "", date: nil, value: nil, empty: $0) }
        }
        #expect(ChartModels.hasReading(points([true, false])))
        #expect(!ChartModels.hasReading(points([true, true])))
        #expect(ChartModels.goalLineOf(GoalStatus(type: "reach", target: 8)) == 8)
        #expect(ChartModels.goalLineOf(nil) == nil)
        #expect(ChartModels.goalLineOf(GoalStatus(type: "none", target: 8)) == nil)
        #expect(ChartModels.goalLineOf(GoalStatus(type: "reach", target: 8, indeterminate: true)) == nil)
        #expect(ChartModels.emptyDayValue(fx.tracker("water")) == 0)
        #expect(ChartModels.emptyDayValue(fx.tracker("floss")) == 0)
        #expect(ChartModels.emptyDayValue(fx.tracker("run")) == nil)
        #expect(ChartModels.emptyDayValue(fx.tracker("reading")) == nil)
    }

    // MARK: Figures

    @Test func howFiguresPrint() {
        #expect(text(.plain(scale: 0), 1250) == "1,250")
        #expect(text(.plain(scale: 1), 14) == "14.0")
        #expect(text(.plain(scale: 6), 0.5) == "0.500")
        #expect(text(.unit("km", scale: 1), 14.06) == "14.1 km")
        #expect(text(.unit("", scale: 0), 3) == "3")
        #expect(text(.rounded(places: 1), 3.349) == "3.3")
        #expect(text(.rounded(places: 2), 1200.456) == "1,200.46")
        #expect(text(.stored(scale: 0), 2000) == "2000")
        #expect(text(.stored(scale: 2), 71.5) == "71.50")
        #expect(text(.minutesAsDuration, 66) == "1h 06m")
        #expect(text(.secondsAsDuration, 3960) == "1h 06m")
        #expect(text(.durationSeconds(perSecond: 60), 52.5) == "52m")
        #expect(text(.durationSeconds(perSecond: 1), 14_355) == "3h 59m")
        let km = Measure(dimension: .distance)
        #expect(text(.measured(km, FigureOpts()), 5230) == "5.23 km")
        #expect(text(.measured(km, FigureOpts(bare: true)), 5230, Self.imperial) == "3.25")
    }

    @Test func aSuccessRate() {
        let floss = fx.tracker("floss")
        let series = ChartModels.projectSeries(.number, fx.entries("floss"), tracker: floss, viewer: fx.viewer)
        let rate = ChartModels.computeStat(.rate, series.entries, scale: 0, unit: "", tracker: floss, viewer: fx.viewer,
                                           now: fx.now, cal: fx.cal, locale: fx.locale)
        #expect(rate == StatFigure(value: "67", unit: "%", sublabel: "2 of 3 days met"))
    }

    // MARK: One widget

    @Test func aFigureWidget() {
        let m = model(.stat, "run", ["stat": "total"])
        #expect(m.kindWord == "Total")
        #expect(m.scope == nil)
        #expect(m.headline?.value == "26.8")
        #expect(m.body == nil)
        #expect(m.share?.valueText == "26.8 km")
        let time = model(.stat, "reading", ["stat": "total"])
        #expect(time.headline?.value == "2h 06m")
        #expect(time.share?.valueText == "2h 06m")
        #expect(text(time.fmt, 3960) == "1h 06m")
    }

    @Test func barsAndTheirGoal() throws {
        let m = model(.bar, "water", ["period": "week", "aggregation": "sum", "showGoal": true])
        #expect(m.kindWord == "Weekly bars")
        #expect(m.scope == nil)
        guard case .bars(let bars, let period, let goal)? = m.body else { Issue.record("no bars"); return }
        #expect(!bars.isEmpty)
        #expect(period == .week)
        #expect(goal == 8)
        #expect(model(.bar, "water", ["rangeDays": 30]).scope == "30 days")
    }

    @Test func splits() {
        let time = model(.distribution, "reading")
        #expect(time.kindWord == "Categories")
        #expect(time.isTime)
        guard case .distribution(_, .seconds, let format)? = time.body else { Issue.record("no split"); return }
        #expect(text(format, 3960) == "1h 06m")
        let list = model(.distribution, "meals")
        #expect(list.kindWord == "Choices")
        guard case .distribution(let rows, .count, _)? = list.body else { Issue.record("no split"); return }
        #expect(rows.first?.label == "Curry")
        #expect(rows.first.map { $0.value == Double($0.count) } == true)
    }

    @Test func aCalendarAndALine() {
        let garden = model(.heatmap, "garden", ["rangeDays": 10])
        #expect(garden.kindWord == "Calendar")
        guard case .heatmap(let cells, let weeks)? = garden.body else { Issue.record("no calendar"); return }
        #expect(weeks == 4)
        #expect(cells.count == 28)
        let weight = model(.line, "weight", title: "Body")
        #expect(weight.heading == "Body")
        #expect(weight.kindWord == "Days")
        guard case .days(let points, let area, let goal)? = weight.body else { Issue.record("no days"); return }
        #expect(!points.isEmpty && !area && goal == nil)
    }

    @Test func nothingToDraw() {
        #expect(model(.area, "old", entries: []).body == .empty(text: "Nothing logged yet."))
        let gone = ChartModels.widgetModel(Self.widget(.line, nil), tracker: nil, viewer: fx.viewer, now: fx.now, cal: fx.cal,
                                           locale: fx.locale)
        #expect(gone.missing)
        #expect(gone.heading == "Untitled")
        #expect(gone.headline == nil && gone.share == nil)
        guard case .missing(let said)? = gone.body else { Issue.record("not missing"); return }
        #expect(said.contains("tracker") && !said.contains("—"))
    }

    /// A widget a newer client wrote reads as a line, a total or days.
    @Test func namesThisVersionDoesNotKnow() {
        let run = fx.tracker("run")
        var w = Self.widget(.bar, run, ["period": "decade", "aggregation": "median", "stat": "mode"])
        func read() -> WidgetModel {
            ChartModels.widgetModel(w, tracker: run, entries: fx.entries("run"), viewer: fx.viewer, now: fx.now, cal: fx.cal,
                                    locale: fx.locale)
        }
        #expect(read().kindWord == "Weekly bars")
        w.value["type"] = "violin"
        #expect(read().kindWord == "Days")
        if case .days? = read().body {} else { Issue.record("not a line") }
    }

    // MARK: Measured (D-24)

    static func number(_ extra: JSONObject) -> TrackerRef {
        RepoRecord(uri: "at://did:plc:me/to.atpota.tracker.number/m", rkey: "m", collection: TrackerCollection.number.nsid,
                   value: ["name": "M", "inputMethod": "value"].merging(extra) { $1 })
    }
    static let run = number(["dimension": "distance", "unit": "m", "scale": 3])
    static let weight = number(["dimension": "mass", "unit": "g", "scale": 1])
    static let lifts = RepoRecord(
        uri: "at://did:plc:me/to.atpota.tracker.dataset/l", rkey: "l", collection: TrackerCollection.dataset.nsid, value: [
            "name": "Lifts", "inputMethod": "form",
            "fields": [["key": "sets", "type": "number", "scale": 0], ["key": "reps", "type": "number", "scale": 0],
                       ["key": "weight", "type": "number", "dimension": "mass", "unit": "g", "scale": 1]],
            "rollups": [["key": "volume", "expr": "sets * reps * weight", "dimension": "mass"]],
        ])

    func project(_ t: TrackerRef, _ config: JSONObject? = nil, _ viewer: UnitsViewer = metric,
                 _ entries: [EntryRef] = []) -> ProjectedSeries {
        ChartModels.projectSeries(t.substrate, entries, tracker: t, config: config.map(WidgetConfig.init(raw:)), viewer: viewer)
    }

    @Test func whatASeriesPrintsWith() {
        #expect(project(Self.run).measure == FigureOpts())
        #expect(project(fx.tracker("run")).measure == nil)
        #expect(project(fx.tracker("water")).measure == nil)
        #expect(project(fx.tracker("mood")).measure == nil)
        #expect(project(Self.lifts, ["basis": "field", "fieldKey": "weight"]).measure == FigureOpts(field: .column("weight")))
        #expect(project(Self.lifts, ["basis": "rollup", "fieldKey": "volume"]).measure == FigureOpts(field: .rollup("volume")))
        #expect(project(Self.lifts, ["basis": "field", "fieldKey": "sets"]).measure == nil)
        #expect(project(Self.lifts) == ProjectedSeries(entries: [], unit: "rows"))
        #expect(project(fx.tracker("strength"), ["basis": "rollup", "fieldKey": "volume"]).measure == nil)
        #expect(project(fx.tracker("reading")).measure == nil)
        #expect(project(fx.tracker("garden")) == ProjectedSeries(entries: [], unit: "entries"))
        #expect(project(Self.run).unit == "km")
        #expect(project(Self.run, nil, Self.imperial).unit == "mi")
        #expect(project(Self.lifts, ["basis": "rollup", "fieldKey": "volume"], Self.imperial).unit == "lb")
        #expect(project(Self.lifts, ["basis": "rollup", "fieldKey": "gone"]) == ProjectedSeries(entries: []))
        // The numbers stay the record's.
        let entry = TrackerSettingsTests.entry("2026-10-20", 5_000_000)
        #expect(project(Self.run, nil, Self.imperial, [entry]) == ProjectedSeries(
            entries: [DayValue(date: "2026-10-20", value: 5_000_000)], scale: 3, unit: "mi", measure: FigureOpts()))
    }

    @Test func aMeasuredHeadline() {
        let entries = [("2026-10-17", 720_000), ("2026-10-18", 718_000), ("2026-10-20", 715_000)].map { TrackerSettingsTests.entry($0, $1) }
        func read(_ viewer: UnitsViewer) -> WidgetModel {
            ChartModels.widgetModel(Self.widget(.stat, Self.weight, ["stat": "current"]), tracker: Self.weight, entries: entries,
                                    viewer: viewer, now: fx.cal.make(2026, 9, 20, 21), cal: fx.cal, locale: fx.locale)
        }
        #expect(read(Self.metric).headline == StatFigure(value: "71.5", unit: "kg", sublabel: "2026-10-20"))
        #expect(read(Self.metric).share?.valueText == "71.5 kg")
        #expect(read(Self.imperial).share?.valueText == "157.6 lb")
    }
}
