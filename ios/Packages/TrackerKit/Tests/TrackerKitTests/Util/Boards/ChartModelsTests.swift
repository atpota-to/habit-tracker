import Foundation
import Testing
@testable import TrackerKit

/// `ChartModels` against utils/charts.js: the "charts" group of
/// check-tracker-models (05 §5.10, over F-models: London, NOW Saturday 19
/// September 2026, 14:32) and §5.10's generated rows, then every row of
/// `js-readers-charts.json` and `js-readers-chart-widgets.json`.
@Suite struct ChartModelsTests {
    typealias CH = ChartModels
    static let cal = JSReadersFixture.london
    static let locale = JSReadersFixture.locale

    static func widget(_ type: String, _ tracker: TrackerRef?, _ config: JSONObject = [:], title: String? = nil) -> WidgetRef {
        var value: JSONObject = ["type": .string(type), "config": .object(config)]
        if let uri = tracker?.uri { value["tracker"] = .string(uri) }
        if let title { value["title"] = .string(title) }
        return WidgetRef(uri: "at://did:plc:test/\(TrackerCollection.dashboardWidget.nsid)/w", rkey: "w",
                         collection: TrackerCollection.dashboardWidget.nsid, value: value)
    }

    // MARK: §5.10, F-models "charts"

    @Test func theBenchsChartsGroup() throws {
        let models = try JSLeavesFixture.Models.load()
        let now = models.now
        let floss = try models.tracker("floss")
        let rate = CH.computeStat(.rate, CH.projectSeries(.number, models.entries(floss), tracker: floss).entries, scale: 0, unit: "",
                                  tracker: floss, now: now, cal: Self.cal, locale: Self.locale)
        #expect(rate.sublabel == "2 of 3 days met")
        // Math.round(100 * 2 / 3): 67, not 66.
        #expect(rate.value == "67" && rate.unit == "%")
        let point = { (empty: Bool) in SeriesPoint(key: "2026-09-19", date: nil, value: nil, empty: empty) }
        #expect(CH.hasReading([point(true), point(false)]) && !CH.hasReading([point(true)]))
        #expect(CH.cellRoles == [.solid, .mark, .mid, .soft])
        let tints: [(Double?, Double?)] = [(0, 10), (nil, 10), (5, 0), (10, 10), (8, 10), (6, 10), (3, 10), (1, 10)]
        #expect(tints.map { CH.cellTint($0.0, top: $0.1) } == [nil, nil, .solid, .solid, .solid, .mark, .mid, .soft])
        #expect(CH.typeWords(.list, current: .line).map(\.id) == [.heatmap, .line, .bar, .stat, .distribution])
        #expect(CH.typeWords(.number, current: .area).contains { $0.id == .area })
        let strength = try models.tracker("strength")
        #expect(CH.datasetSources(strength).map(\.id) == ["count", "field:reps", "field:weight", "rollup:volume"])
        var spaced = try models.tracker("run")
        spaced.space = "at://x"
        let live = models.trackers.filter { !$0.tracker.isArchived && $0.substrate.map(CH.chartable.contains) == true }
        #expect(CH.chartableTrackers(models.trackers + [spaced]).map(\.tracker.name) == live.map(\.tracker.name))

        #expect(CH.widgetConfig(type: .bar, rangeDays: 90, period: .month, aggregation: .mean, showGoal: true).raw
            == ["rangeDays": 90, "period": "month", "aggregation": "mean", "showGoal": true])
        let datasetStat = CH.widgetConfig(type: .stat, stat: .best, isDataset: true, source: "field:weight")
        #expect(datasetStat.raw == ["stat": "best", "basis": "field", "fieldKey": "weight"])
        // The lens reads its own keys, and sourceOf takes it back as it is.
        #expect(datasetStat.stat == .best && datasetStat.basis == .field && datasetStat.fieldKey == "weight")
        #expect(CH.sourceOf(datasetStat) == "field:weight")
        #expect(CH.widgetConfig(type: .heatmap).raw.isEmpty && CH.widgetConfig(type: .distribution, isDataset: true).raw.isEmpty)
        #expect(CH.sourceOf(WidgetConfig(raw: ["basis": "rollup", "fieldKey": "volume"])) == "rollup:volume")
        #expect(CH.sourceOf(WidgetConfig()) == "count")

        let model = { (w: WidgetRef, t: TrackerRef?) in
            CH.widgetModel(w, tracker: t, entries: t.map(models.entries) ?? [], now: now, cal: Self.cal, locale: Self.locale)
        }
        let run = try models.tracker("run")
        let m1 = model(Self.widget("stat", run, ["stat": "total"]), run)
        #expect(m1.kindWord == "Total" && m1.scope == nil && m1.headline?.value == "26.8" && m1.body == nil && m1.share?.valueText == "26.8 km")
        let water = try models.tracker("water")
        let m2 = model(Self.widget("bar", water, ["period": "week", "aggregation": "sum", "showGoal": true]), water)
        #expect(m2.kindWord == "Weekly bars" && m2.scope == nil && m2.body?.kind == "bars")
        if case .bars(_, _, let goal)? = m2.body { #expect(goal == 8) } else { Issue.record("m2 is no bars") }
        #expect(model(Self.widget("bar", water, ["rangeDays": 30]), water).scope == "30 days")
        let reading = try models.tracker("reading")
        let m3 = model(Self.widget("distribution", reading), reading)
        #expect(m3.kindWord == "Categories" && m3.body?.kind == "distribution" && m3.isTime)
        if case .distribution(let split)? = m3.body {
            #expect(split.valueKey == "seconds")
            #expect(split.format.text(3960, locale: Self.locale) == "1h 06m")
        } else { Issue.record("m3 is no split") }
        #expect(m3.fmt.text(3960, locale: Self.locale) == "1h 06m")
        let meals = try models.tracker("meals")
        if case .distribution(.choices(let data))? = model(Self.widget("distribution", meals), meals).body {
            #expect(data.first?.label == "Curry")
        } else { Issue.record("meals is no choice split") }
        let garden = try models.tracker("garden")
        let m4 = model(Self.widget("heatmap", garden, ["rangeDays": 10]), garden)
        if case .heatmap(_, let weeks)? = m4.body { #expect(weeks == 4) } else { Issue.record("m4 is no calendar") }
        #expect(m4.kindWord == "Calendar")
        let weight = try models.tracker("weight")
        let m5 = model(Self.widget("line", weight, title: "Body"), weight)
        #expect(m5.heading == "Body" && m5.kindWord == "Days")
        if case .days(_, let area, _)? = m5.body { #expect(!area) } else { Issue.record("m5 is no day series") }
        let old = try models.tracker("old")
        #expect(CH.widgetModel(Self.widget("area", old), tracker: old, entries: [], now: now, cal: Self.cal, locale: Self.locale).body?.kind
            == "empty")
        let m6 = model(Self.widget("line", nil), nil)
        #expect(m6.missing && m6.body?.kind == "missing")
        if case .missing(let text)? = m6.body { #expect(text.contains("tracker") && !text.contains("\u{2014}")) }
        let m7 = model(Self.widget("stat", reading, ["stat": "total"]), reading)
        #expect(m7.headline?.value == "2h 06m" && m7.share?.valueText == "2h 06m")
    }

    @Test func theGeneratedRowsOf510() {
        #expect([7, 30, 90, 180, 365, 0, nil, 45].map(CH.rangeWord)
            == ["7 days", "30 days", "90 days", "6 months", "1 year", "all time", "all time", "45 days"])
        let capped = CH.capBars(Array(0...13))
        #expect(capped.rows == Array(2...13) && capped.of == 14)
        #expect(CH.goalLineOf(GoalStatus(type: "reach", target: 8)) == 8 && CH.goalLineOf(nil) == nil)
        let t = { (input: String) in
            TrackerRef(uri: "at://did:plc:test/to.atpota.tracker.number/x", rkey: "x", collection: TrackerCollection.number.nsid,
                       value: ["inputMethod": .string(input)])
        }
        #expect(CH.emptyDayValue(t("counter")) == 0 && CH.emptyDayValue(t("toggle")) == 0)
        #expect(CH.emptyDayValue(t("value")) == nil && CH.emptyDayValue(t("clock")) == nil)
        #expect(CH.splitWord(.time) == "Categories" && CH.splitWord(.list) == "Choices")
    }

    /// The formats: `fmtReal` for `plain` and `unit` (a helper under a
    /// MOVE(2g) note until Readings lands), and a unit after it.
    @Test func chartFormats() {
        #expect(ChartFormat.unit("km", scale: 1).text(26.8, locale: Self.locale) == "26.8 km")
        #expect(ChartFormat.unit("", scale: 0).text(1200, locale: Self.locale) == "1,200")
        #expect(ChartFormat.plain(scale: 2).text(.nan, locale: Self.locale) == "")
        #expect(ChartFormat.unit("km", scale: 1).text(.infinity, locale: Self.locale) == " km")
        #expect(ChartFormat.minutesAsDuration.text(66, locale: Self.locale) == "1h 06m")
    }

    // MARK: js-readers-charts.json

    static let w = JSReadersFixture.written

    static func choices<ID>(_ list: [ChartChoice<ID>], _ id: (ID) -> String) -> JSONValue {
        .array(list.map { ["id": .string(id($0.id)), "label": .string($0.label)] })
    }

    @Test func theConstantsAndWordsMatchTheJS() throws {
        let fixture = try JSReadersFixture.load("js-readers-charts", as: JSChartsFixture.self)
        #expect(fixture.zone == "Europe/London")
        let c = fixture.constants
        #expect(CH.chartable.map(\.rawValue) == c.chartable)
        #expect(CH.cellRoles.map(\.rawValue) == c.cellRoles)
        // The JS objects' keys, in their order, are the enums' cases.
        #expect(c.typeWord.map(\.0) == ChartType.allCases.map(\.rawValue))
        #expect(c.typeWord.map(\.1) == ChartType.allCases.map(\.word))
        #expect(c.periodWord.map(\.0) == ChartPeriod.allCases.map(\.rawValue))
        #expect(c.periodWord.map(\.1) == ChartPeriod.allCases.map(\.word))
        #expect(c.statWord.map(\.0) == ChartStat.allCases.map(\.rawValue))
        #expect(c.statWord.map(\.1) == ChartStat.allCases.map(\.word))
        let o = CH.widgetOptions
        let options: JSONValue = [
            "range": Self.choices(o.range) { $0 }, "period": Self.choices(o.period) { $0.rawValue },
            "aggregation": Self.choices(o.aggregation) { $0.rawValue }, "stat": Self.choices(o.stat) { $0.rawValue },
        ]
        #expect(Self.w(options) == Self.w(c.options))

        var m = Mismatches()
        for row in fixture.words.split {
            m.checkText(CH.splitWord(row.s.flatMap(Substrate.init(rawValue:))), row.word, "splitWord(\(row.s ?? "null"))")
        }
        for row in fixture.words.types {
            let got = CH.typeWords(row.s.flatMap(Substrate.init(rawValue:)), current: row.t.flatMap(ChartType.init(rawValue:)))
            m.checkText(Self.w(.array(got.map { [.string($0.id.rawValue), .string($0.label)] })), Self.w(row.ids), "TYPE_WORDS(\(row.s ?? "null"), \(row.t ?? "null"))")
        }
        for row in fixture.words.ranges { m.checkText(CH.rangeWord(row.n), row.word, "rangeWord(\(row.n.map(String.init) ?? "null"))") }
        for row in fixture.words.emptyDay {
            let value: JSONObject = row.m.map { ["inputMethod": .string($0)] } ?? [:]
            let t = TrackerRef(uri: "at://did:plc:test/to.atpota.tracker.number/x", rkey: "x", collection: TrackerCollection.number.nsid, value: value)
            m.check(CH.emptyDayValue(t), row.value, "emptyDayValue(\(row.m ?? "null"))")
        }
        for row in fixture.tints { m.check(CH.cellTint(row.v, top: row.top)?.rawValue, row.result, "cellTint(\(row.v as Any), \(row.top as Any))") }
        for row in fixture.caps {
            let got = CH.capBars(Array(0..<row.n), cap: row.cap ?? 12)
            m.check(got.rows, row.rows, "capBars(\(row.n), \(row.cap as Any)) rows")
            m.check(got.of, row.of, "capBars(\(row.n), \(row.cap as Any)) of")
        }
        for (i, row) in fixture.configs.enumerated() {
            let a = row.args
            let got = CH.widgetConfig(type: a["type"]?.stringValue.flatMap(ChartType.init(rawValue:)), rangeDays: a["rangeDays"]?.intValue ?? 0,
                                      period: a["period"]?.stringValue.flatMap(ChartPeriod.init(rawValue:)) ?? .week,
                                      aggregation: a["aggregation"]?.stringValue.flatMap(ChartAggregation.init(rawValue:)) ?? .sum,
                                      stat: a["stat"]?.stringValue.flatMap(ChartStat.init(rawValue:)) ?? .total,
                                      showGoal: a["showGoal"]?.boolValue ?? false, isDataset: a["isDataset"]?.boolValue ?? false,
                                      source: a["source"]?.stringValue ?? "count")
            m.checkText(Self.w(.object(got.raw)), Self.w(.object(row.config)), "widgetConfig \(i) \(Self.w(.object(a)))")
        }
        for row in fixture.sources {
            m.checkText(CH.sourceOf(row.config.flatMap(\.objectValue).map(WidgetConfig.init(raw:))), row.result, "sourceOf(\(Self.w(row.config)))")
        }
        for row in fixture.statuses {
            let status = row.status.flatMap(\.objectValue).map { s in
                GoalStatus(type: s["type"]?.stringValue ?? "none", target: s["target"]?.doubleValue,
                           indeterminate: s["indeterminate"]?.boolValue ?? false)
            }
            m.check(CH.goalLineOf(status), row.line, "goalLineOf(\(Self.w(row.status)))")
        }
        for (i, row) in fixture.rates.enumerated() {
            let tracker = try JSReadersFixture.tracker(row.tracker)
            let now = try #require(JSDate.parse(row.now, cal: Self.cal))
            let p = CH.projectSeries(.number, try JSReadersFixture.entries(row.entries), tracker: tracker)
            let s = CH.computeStat(.rate, p.entries, scale: 0, unit: "", tracker: tracker, now: now, cal: Self.cal, locale: Self.locale)
            m.checkText("\(s.value) \(s.sublabel)", "\(row.value) \(row.sublabel)", "rates \(i)")
        }
        for row in fixture.formats {
            let what = "formats \(row.x) at \(row.scale)"
            m.checkText(ChartFormat.plain(scale: row.scale).text(row.x, locale: Self.locale), row.fmtReal, "\(what) fmtReal")
            m.checkText(ChartFormat.number.text(row.x, locale: Self.locale), row.formatNum, "\(what) formatNum")
            m.checkText(ChartFormat.secondsAsDuration.text(row.x, locale: Self.locale), row.padded, "\(what) seconds")
            m.checkText(ChartFormat.minutesAsDuration.text(row.x, locale: Self.locale), row.paddedMinutes, "\(what) minutes")
        }
        m.report("charts.js constants and words")
        #expect(m.checked > 300, "the fixture has lost rows (\(m.checked) checked)")
    }

    // MARK: js-readers-chart-widgets.json

    static func json(_ s: StatFigure?) -> JSONValue {
        guard let s else { return .null }
        return ["value": .string(s.value), "unit": .string(s.unit), "sublabel": .string(s.sublabel)]
    }

    static func figure(_ x: Double?) -> JSONValue {
        x.map(JSONValue.double) ?? .null
    }

    static func indexes(_ flags: [Bool]) -> JSONValue {
        .array(flags.enumerated().compactMap { $0.element ? .int($0.offset) : nil })
    }

    /// bodyOut of readers.mjs, written from a Swift body.
    static func json(_ body: WidgetBody?) -> JSONValue {
        guard let body else { return .null }
        var out: JSONObject = ["kind": .string(body.kind)]
        switch body {
        case .distribution(let split):
            out["valueKey"] = .string(split.valueKey)
            out["format"] = .string(split.format == .secondsAsDuration ? "duration" : "number")
            switch split {
            case .categories(let rows):
                out["data"] = .array(rows.map { ["label": $0.label.map(JSONValue.string) ?? .null, "seconds": .double($0.seconds),
                                                 "count": .int($0.count), "pct": .double($0.pct)] })
            case .choices(let rows):
                out["data"] = .array(rows.map { ["label": .string($0.label), "count": .int($0.count), "pct": .double($0.pct)] })
            }
        case .heatmap(let cells, let weeks):
            out["weeks"] = .int(weeks)
            out["n"] = .int(cells.count)
            if let first = cells.first, let last = cells.last {
                out["first"] = .string(first.key)
                out["last"] = .string(last.key)
                out["weekday"] = .int(first.weekday)
            }
            out["today"] = .int(cells.firstIndex { $0.today } ?? -1)
            out["future"] = .int(cells.count { $0.future })
            out["values"] = .array(cells.enumerated().compactMap { i, c in c.value.map { [.int(i), .double($0)] } })
        case .bars(let bars, let period, let goal):
            out["period"] = period.map { .string($0.rawValue) } ?? .null
            out["goal"] = Self.figure(goal)
            out["n"] = .int(bars.count)
            if let first = bars.first, let last = bars.last {
                out["first"] = .string(first.key)
                out["labels"] = [.string(first.label), .string(last.label)]
            }
            out["values"] = .array(bars.map { Self.figure($0.value) })
            out["empty"] = Self.indexes(bars.map(\.empty))
        case .days(let points, let area, let goal):
            out["area"] = .bool(area)
            out["goal"] = Self.figure(goal)
            out["n"] = .int(points.count)
            if let first = points.first, let last = points.last {
                out["first"] = .string(first.key)
                out["last"] = .string(last.key)
            }
            out["values"] = .array(points.map { Self.figure($0.value) })
            out["empty"] = Self.indexes(points.map(\.empty))
        case .empty(let text), .missing(let text):
            out["text"] = .string(text)
        }
        return .object(out)
    }

    static func json(_ m: WidgetModel) -> JSONValue {
        [
            "missing": .bool(m.missing), "heading": .string(m.heading), "kindWord": .string(m.kindWord),
            "scope": m.scope.map(JSONValue.string) ?? .null, "isTime": .bool(m.isTime),
            "fmt": .string(m.fmt == .secondsAsDuration ? "duration" : "number"), "headline": Self.json(m.headline),
            "share": m.share.map { ["valueText": .string($0.valueText), "sublabel": .string($0.sublabel)] } ?? .null,
            "body": Self.json(m.body),
        ]
    }

    /// The JS's model, read as the port writes it: a bar chart's period
    /// this app does not know is nil (it is bucketed by the day either
    /// way), and a figure whose stat this app does not know is a Total
    /// (05 §3.4), where the JS's kindWord is `STAT_WORD[stat]`, undefined.
    static func expected(_ model: JSONObject, widget: JSONObject, unknownStats: inout Int) -> JSONValue {
        var model = model
        if model["kindWord"] == nil {
            unknownStats += 1
            model["kindWord"] = "Total"
        }
        if var body = model["body"]?.objectValue, body["kind"] == "bars",
           let period = body["period"]?.stringValue, ChartPeriod(rawValue: period) == nil {
            body["period"] = .null
            model["body"] = .object(body)
        }
        return .object(model)
    }

    @Test func theWidgetsMatchTheJS() throws {
        let fixture = try JSReadersFixture.load("js-readers-chart-widgets", as: JSChartWidgetsFixture.self)
        #expect(fixture.zone == "Europe/London")
        let charts = try JSReadersFixture.load("js-readers-charts", as: JSChartsFixture.self)
        let pool: [(tracker: TrackerRef?, entries: [EntryRef])] = try fixture.pool.map { item in
            (try item.tracker.map { try JSReadersFixture.tracker($0) }, try JSReadersFixture.entries(item.entries))
        }
        let cal = Self.cal
        var m = Mismatches()
        var unknownStats = 0
        var nows: [Date] = []
        for row in fixture.widgets {
            let (tracker, entries) = pool[row.t]
            let now = try #require(JSDate.parse(row.now, cal: cal))
            nows.append(now)
            let widget = WidgetRef(uri: "at://did:plc:test/\(TrackerCollection.dashboardWidget.nsid)/w", rkey: "w",
                                   collection: TrackerCollection.dashboardWidget.nsid, value: row.widget["value"]?.objectValue ?? [:])
            let got = CH.widgetModel(widget, tracker: tracker, entries: entries, now: now, cal: cal, locale: Self.locale)
            m.checkText(Self.w(Self.json(got)), Self.w(Self.expected(row.model, widget: row.widget, unknownStats: &unknownStats)), row.name)
        }
        // A few, and only a few: a kindWord the JS left out for any other reason is a fault.
        #expect(unknownStats > 0 && unknownStats * 20 < fixture.widgets.count, "a figure with a stat this app does not know: \(unknownStats) rows")

        // The first widgets' trackers and configs, by i.
        func subject(_ i: Int) throws -> (tracker: TrackerRef, entries: [EntryRef], now: Date) {
            let row = fixture.widgets[i]
            let (tracker, entries) = pool[row.t]
            return (try #require(tracker), entries, nows[i])
        }
        for row in charts.projections {
            let (tracker, entries, _) = try subject(row.i)
            let p = CH.projectSeries(tracker.substrate, entries, tracker: tracker, config: WidgetConfig(raw: row.cfg))
            let pairs: [JSONValue] = p.entries.map { [$0.date.map(JSONValue.string) ?? .null, Self.figure($0.value)] }
            m.checkText(Self.w(.array(pairs)), Self.w(row.entries), "projectSeries \(row.i)")
            m.check(p.scale, row.scale, "projectSeries \(row.i) scale")
            m.checkText(p.unit, row.unit, "projectSeries \(row.i) unit")
        }
        for (k, row) in charts.stats.enumerated() {
            let (tracker, entries, now) = try subject(row.i)
            let cfg = WidgetConfig(raw: charts.projections[k].cfg)
            let p = CH.projectSeries(tracker.substrate, entries, tracker: tracker, config: cfg)
            let fmt: ((Double) -> String)? = row.duration ? { DurationText.formatDurationPadded($0) } : nil
            let s = CH.computeStat(row.stat.flatMap(ChartStat.init(rawValue:)), p.entries, scale: p.scale, unit: p.unit, tracker: tracker, fmt: fmt,
                                   streakEntries: row.withStreak ? p.entries : nil, now: now, cal: cal, locale: Self.locale)
            m.checkText(Self.w(Self.json(s)), Self.w(["value": .string(row.value), "unit": .string(row.unit), "sublabel": .string(row.sublabel)]),
                        "computeStat \(row.i) \(row.stat ?? "null")")
        }
        let engine = GoalEngine(cal: cal)
        for row in charts.goals {
            let (tracker, entries, now) = try subject(row.i)
            m.check(CH.goalLineOf(engine.deriveGoalStatus(tracker, entries: entries, now: now)), row.line, "goalLineOf \(row.i)")
        }
        let trackers = pool.compactMap(\.tracker)
        m.check(trackers.map(\.uri), charts.chartable.uris, "the pool's trackers")
        m.check(CH.chartableTrackers(trackers).map(\.uri), charts.chartable.kept, "chartableTrackers")
        for row in charts.datasets {
            let got = CH.datasetSources(pool[row.t].tracker).map { JSONValue.array([.string($0.id), .string($0.label)]) }
            m.checkText(Self.w(.array(got)), Self.w(row.ids), "datasetSources \(row.t)")
        }
        m.report("charts.js widgets")
        #expect(m.checked > 400, "the fixture has lost rows (\(m.checked) checked)")
    }
}

/// `js-readers-charts.json`.
struct JSChartsFixture: Decodable {
    var zone: String
    var constants: Constants
    var words: Words
    var tints: [Tint]
    var caps: [Cap]
    var configs: [Config]
    var sources: [Source]
    var statuses: [Status]
    var rates: [Rate]
    var chartable: Chartable
    var datasets: [Dataset]
    var projections: [Projection]
    var stats: [Stat]
    var goals: [Goal]
    var formats: [Format]

    /// A JS object's entries, `Object.entries`, in its order.
    struct Pairs: Decodable {
        var entries: [(String, String)]
        init(from decoder: any Decoder) throws {
            entries = try decoder.singleValueContainer().decode([[String]].self).map { ($0.first ?? "", $0.last ?? "") }
        }
        func map<T>(_ f: ((String, String)) -> T) -> [T] { entries.map(f) }
    }
    struct Constants: Decodable {
        var chartable: [String]
        var typeWord: Pairs
        var periodWord: Pairs
        var statWord: Pairs
        var options: JSONValue
        var cellRoles: [String]
    }
    struct Split: Decodable {
        var s: String?
        var word: String
        init(from decoder: any Decoder) throws {
            var c = try decoder.unkeyedContainer()
            s = try c.decodeNil() ? nil : try c.decode(String.self)
            word = try c.decode(String.self)
        }
    }
    struct Types: Decodable { var s: String?; var t: String?; var ids: JSONValue }
    struct Range: Decodable {
        var n: Int?
        var word: String
        init(from decoder: any Decoder) throws {
            var c = try decoder.unkeyedContainer()
            n = try c.decodeNil() ? nil : try c.decode(Int.self)
            word = try c.decode(String.self)
        }
    }
    struct EmptyDay: Decodable {
        var m: String?
        var value: Double?
        init(from decoder: any Decoder) throws {
            var c = try decoder.unkeyedContainer()
            m = try c.decodeNil() ? nil : try c.decode(String.self)
            value = try c.decodeNil() ? nil : try c.decode(Double.self)
        }
    }
    struct Words: Decodable { var split: [Split]; var types: [Types]; var ranges: [Range]; var emptyDay: [EmptyDay] }
    struct Tint: Decodable {
        var v: Double?
        var top: Double?
        var result: String?
        init(from decoder: any Decoder) throws {
            var c = try decoder.unkeyedContainer()
            v = try c.decodeNil() ? nil : try c.decode(Double.self)
            top = try c.decodeNil() ? nil : try c.decode(Double.self)
            result = try c.decodeNil() ? nil : try c.decode(String.self)
        }
    }
    struct Cap: Decodable { var n: Int; var cap: Int?; var rows: [Int]; var of: Int }
    struct Config: Decodable { var args: JSONObject; var config: JSONObject }
    struct Source: Decodable {
        var config: JSONValue?
        var result: String
        init(from decoder: any Decoder) throws {
            var c = try decoder.unkeyedContainer()
            config = try c.decode(JSONValue.self)
            result = try c.decode(String.self)
        }
    }
    struct Status: Decodable {
        var status: JSONValue?
        var line: Double?
        init(from decoder: any Decoder) throws {
            var c = try decoder.unkeyedContainer()
            status = try c.decode(JSONValue.self)
            line = try c.decodeNil() ? nil : try c.decode(Double.self)
        }
    }
    struct Rate: Decodable { var tracker: JSONValue; var entries: [JSONValue]; var now: String; var value: String; var sublabel: String }
    struct Chartable: Decodable { var uris: [String]; var kept: [String] }
    struct Dataset: Decodable { var t: Int; var ids: JSONValue }
    struct Projection: Decodable { var i: Int; var cfg: JSONObject; var entries: JSONValue; var scale: Int; var unit: String }
    struct Stat: Decodable { var i: Int; var stat: String?; var duration: Bool; var withStreak: Bool; var value: String; var unit: String; var sublabel: String }
    struct Goal: Decodable { var i: Int; var line: Double? }
    struct Format: Decodable {
        var x: Double
        var scale: Int
        var fmtReal: String
        var formatNum: String
        var padded: String
        var paddedMinutes: String
        init(from decoder: any Decoder) throws {
            var c = try decoder.unkeyedContainer()
            x = try c.decode(Double.self)
            scale = try c.decode(Int.self)
            fmtReal = try c.decode(String.self)
            formatNum = try c.decode(String.self)
            padded = try c.decode(String.self)
            paddedMinutes = try c.decode(String.self)
        }
    }
}

/// `js-readers-chart-widgets.json`.
struct JSChartWidgetsFixture: Decodable {
    var zone: String
    var pool: [Item]
    var widgets: [Widget]

    struct Item: Decodable { var tracker: JSONValue?; var entries: [JSONValue] }
    struct Widget: Decodable { var name: String; var t: Int; var widget: JSONObject; var now: String; var model: JSONObject }
}
