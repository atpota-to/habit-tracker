// MetricForm: `src/utils/metricForm.js` (docs/ios/port/07-utils-units-metrics.md
// §2.6, §3.7, vectors §5.6; check-tracker-form.mjs's "metrics: the editor
// model" and the private-fields groups on `metricPrivacyLine` and
// `startTarget`). Computed by Node 22, `TZ=Europe/London`, en-US.

import Foundation
import Testing
@testable import TrackerKit

@Suite struct MetricFormTests {
    typealias F = FormsFixture
    typealias M = MetricForm
    typealias T = TrackerMetrics

    private let form = MetricForm(core: TrackerMetrics(
        cal: FormsFixture.cal, locale: FormsFixture.locale, words: DateWords(locale: FormsFixture.locale, cal: FormsFixture.cal)))
    private let run = FormsFixture.metricRun
    private let ride = FormsFixture.metricRide
    private let reading = FormsFixture.metricReading
    private let water = FormsFixture.tracker(.number, "w", #"{"name":"Water","inputMethod":"counter","scale":0}"#)
    private let floss = FormsFixture.tracker(.number, "f", #"{"name":"Floss","inputMethod":"toggle"}"#)
    private let journal = FormsFixture.tracker(.list, "j", #"{"name":"J","inputMethod":"note"}"#)

    private func m(_ text: String) -> MetricDef { MetricDef(raw: F.object(text)) }
    private func metric(_ t: TrackerRef, _ key: String) throws -> MetricDef {
        try #require(F.byKey(F.metrics(t), key))
    }
    /// Without its target.
    private func bare(_ metric: MetricDef) -> MetricDef {
        MetricDef(raw: metric.raw.filter { $0.key != "goal" })
    }
    private func add(_ t: TrackerRef, _ list: [MetricDef] = [], entries: [EntryRef]? = nil) -> AddedMetric? {
        form.addMetric(t, list, entries: entries, now: F.nowM, viewer: F.metric)
    }
    private func added(_ t: TrackerRef, _ list: [MetricDef] = []) throws -> MetricDef { try #require(add(t, list)?.added) }
    private func keys(_ list: [MetricDef]) -> [String?] { list.map { $0.raw["key"]?.stringValue } }
    private func goal(_ direction: String, _ target: Int) -> JSONValue {
        ["type": "reach", "direction": .string(direction), "targetValue": .int(target)]
    }

    // MARK: - 5.6.1 The section, Add, the list

    @Test func whereTheSectionIsOffered() {
        let connected = F.changed(run, #"{"metrics":null,"connection":{"collection":"app.bsky.feed.post","metric":"count"}}"#)
        for t in [run, water, connected, reading, F.metricStrength()] {
            #expect(M.metricsSectionOffered(t, metrics: []))
        }
        let others = [
            floss, F.tracker(.number, "m", #"{"name":"Mood","inputMethod":"rating"}"#), journal,
            F.tracker(.game, "d", #"{"name":"Darts"}"#), F.tracker(.project, "p", #"{"name":"Reno"}"#),
        ]
        for t in others { #expect(!M.metricsSectionOffered(t, metrics: [])) }
        #expect(!M.metricsSectionOffered(nil, metrics: []))
        // Unless the draft holds some, so they can be removed.
        #expect(M.metricsSectionOffered(floss, metrics: F.metrics(#"[{"key":"a","basis":"count"}]"#)))
    }

    @Test func addingToEight() throws {
        var list: [MetricDef] = []
        for i in 1 ... T.maxMetrics {
            let next = try #require(add(run, list))
            #expect(next.metrics.count == i && next.metrics.last == next.added)
            #expect(Array(next.metrics.dropLast()) == list)
            list = next.metrics
        }
        #expect(keys(list) == ["this-weeks-distance", "this-months-distance", "this-years-distance", "total-distance",
                               "todays-distance", "days-logged-this-week", "days-logged-this-month",
                               "days-logged-this-year"])
        #expect(list.map(\.label) == ["This week’s distance", "This month’s distance", "This year’s distance",
                                      "Total distance", "Today’s distance", "Days logged this week",
                                      "Days logged this month", "Days logged this year"])
        #expect(list.map(\.period) == [.week, .month, .year, .all, .day, .week, .month, .year])
        #expect(list.map(\.basis) == Array(repeating: .value, count: 5) + Array(repeating: .count, count: 3))
        #expect(list.map(\.aggregation) == Array(repeating: .sum, count: 5) + Array(repeating: .count, count: 3))
        #expect(add(run, list) == nil)
        #expect(add(floss) == nil && add(journal) == nil)
        // Undo can't take it past eight either.
        let extra = RemovedMetric(metric: m(#"{"key":"z","basis":"count"}"#), index: 0)
        #expect(M.restoreMetric(list, extra) == list)
    }

    /// One fact, one place: not what the head, the row or the list says.
    @Test func theFirstAdded() throws {
        #expect(try added(run) == T.newMetric(run, existing: []))
        let weekly = F.changed(F.measuredRun, #"{"metrics":null}"#)
        #expect(try added(weekly) == m(#"{"key":"this-months-distance","label":"This month’s distance","basis":"value","aggregation":"sum","period":"month"}"#))
        let monthly = F.changed(F.measuredRun, #"{"goal":{"type":"reach","aggregation":"sum","targetValue":80000000,"period":"month","scope":"current"}}"#)
        #expect(try added(monthly).raw["key"] == "this-weeks-distance" && added(monthly).period == .week)
        #expect(try added(water) == m(#"{"key":"this-weeks-total","label":"This week’s total","basis":"value","aggregation":"sum","period":"week"}"#))
        #expect(try added(reading) == m(#"{"key":"this-months-time","label":"This month’s time","basis":"value","aggregation":"sum","period":"month"}"#))
        #expect(try added(ride) == m(#"{"key":"this-weeks-distance","label":"This week’s distance","basis":"field","field":"distance","aggregation":"sum","period":"week"}"#))
        #expect(try added(F.metricStrength("[]")) == m(#"{"key":"this-weeks-sets","label":"This week’s sets","basis":"field","field":"sets","aggregation":"sum","period":"week"}"#))
        let second = try added(run, [added(run)])
        #expect(second.label == "This month’s distance" && second.raw["key"] == "this-months-distance")
    }

    @Test func movingRemovingAndUndo() throws {
        let three = F.metrics(#"[{"key":"a","basis":"count"},{"key":"b","basis":"count"},{"key":"c","basis":"count"}]"#)
        #expect(keys(M.moveMetric(three, index: 0, delta: 1)) == ["b", "a", "c"])
        #expect(keys(M.moveMetric(three, index: 2, delta: -1)) == ["a", "c", "b"])
        for (index, delta) in [(0, -1), (2, 1), (5, 1), (-1, 1), (0, Int.min), (2, Int.max)] {
            #expect(M.moveMetric(three, index: index, delta: delta) == three)
        }
        let removal = M.removeMetric(three, index: 1)
        #expect(keys(removal.metrics) == ["a", "c"])
        #expect(removal.removed == RemovedMetric(metric: three[1], index: 1))
        #expect(M.removeMetric(three, index: 7) == MetricRemoval(metrics: three, removed: nil))
        #expect(keys(M.restoreMetric(removal.metrics, removal.removed)) == ["a", "b", "c"])
        #expect(keys(M.restoreMetric([three[0]], RemovedMetric(metric: three[2], index: 5))) == ["a", "c"])
        #expect(keys(M.restoreMetric([three[0]], RemovedMetric(metric: three[2], index: -3))) == ["c", "a"])
        #expect(M.restoreMetric(three, nil) == three)
        // Not when its key is taken again.
        let taken = removal.metrics + F.metrics(#"[{"key":"b","basis":"count"}]"#)
        #expect(M.restoreMetric(taken, removal.removed) == taken)
    }

    // MARK: - 5.6.2 Editing

    @Test func aNameFollowsItsChoices() throws {
        var metric = try added(run)
        #expect(M.labelFollows(run, metric))
        var blank = metric
        blank.raw["label"] = ""
        #expect(M.labelFollows(run, blank))
        let steps: [(MetricChange, String, MetricAggregation, MetricPeriod)] = [
            (.period("month"), "This month’s distance", .sum, .month),
            (.aggregation("max"), "Longest day this month", .max, .month),
            (.period("all"), "Longest day", .max, .all),
            (.option("count"), "Days logged", .count, .all),
            (.aggregation("max"), "Days logged", .count, .all),
            (.period("week"), "Days logged this week", .count, .week),
            (.label("Run days"), "Run days", .count, .week),
            (.period("month"), "Run days", .count, .month),
            (.label(""), "", .count, .month),
            (.period("year"), "Days logged this year", .count, .year),
        ]
        for (change, label, aggregation, period) in steps {
            metric = M.editMetric(run, metric, change)
            #expect(metric.raw["label"] == .string(label))
            #expect(metric.aggregation == aggregation && metric.period == period)
            #expect(metric.raw["key"] == "this-weeks-distance")
            if label == "Run days" { #expect(!M.labelFollows(run, metric)) }
        }
        #expect(metric.basis == .count)
    }

    @Test func aNamesLengthAndWhatChangesNothing() throws {
        let metric = try added(run)
        #expect(M.editMetric(run, metric, .label(String(repeating: "x", count: 80))).label?.count == 64)
        let a = m(#"{"label":"A"}"#)
        #expect(M.editMetric(run, a, .label("A")) == a)
        #expect(M.editMetric(run, metric, .option("field:x")) == metric)
        #expect(M.editMetric(run, metric, .option("value")) == metric)
        #expect(M.editMetric(run, metric, .period(" ")) == metric)
        #expect(M.editMetric(run, metric, .aggregation("")) == metric)
    }

    @Test func whatDropsATarget() throws {
        var metric = try added(run)
        metric.raw["goal"] = goal("increase", 20_000_000)
        let mean = M.editMetric(run, metric, .aggregation("mean"))
        #expect(mean.label == "Daily average this week" && mean.raw["goal"] == metric.raw["goal"])
        let count = M.editMetric(run, metric, .aggregation("count"))
        #expect(count.label == "Days logged this week" && count.raw["goal"] == nil)
        #expect(M.editMetric(run, metric, .option("count")).raw["goal"] == nil)
        // 12 days is no distance.
        let runs = m(#"{"key":"runs","label":"Days run this month","basis":"value","aggregation":"count","period":"month","goal":{"type":"reach","targetValue":12,"direction":"increase"}}"#)
        let total = M.editMetric(run, runs, .aggregation("sum"))
        #expect(total.raw["goal"] == nil && total.label == "Days run this month")
    }

    @Test func aTimeTrackersCategory() throws {
        let time = try added(reading)
        let fiction = M.editMetric(reading, time, .choice("Fiction"))
        #expect(fiction.label == "This month’s fiction" && fiction.choice == "Fiction")
        let every = M.editMetric(reading, fiction, .choice(nil))
        #expect(every.label == "This month’s time" && every.raw["choice"] == nil)
        #expect(M.editMetric(reading, every, .choice("")) == every)
    }

    // MARK: - 5.6.3 Targets

    @Test func aTargetAsItsRowShowsIt() throws {
        let month = try metric(run, "this-month")
        let none = M.targetOf(run, month, system: .metric)
        #expect(none.direction == .none && none.display == nil && none.text == "")
        let spec = try #require(none.spec)
        #expect(spec.kind == .measure && spec.unit == "km" && spec.step == 0.1 && spec.decimals == 2 && spec.scale == 3)
        #expect(spec == T.metricTargetSpec(run, month, FigureOpts(system: .metric, owner: true), viewer: F.metric))

        let rows: [(TrackerRef, String, UnitSystem, MetricTargetDirection, Double, String, String)] = [
            (run, "longest-day", .imperial, .increase, 6.2137119223733395, "6.21", "mi"),
            (run, "longest-day", .metric, .increase, 10, "10", "km"),
            (ride, "pace", .metric, .decrease, 150, "2:30", "/km"),
            (ride, "pace", .imperial, .decrease, 241.4016, "4:01", "/mi"),
            (ride, "speed", .imperial, .increase, 15.534278811739442, "15.5", "mph"),
            (run, "days", .metric, .increase, 12, "12", ""),
        ]
        for (t, key, system, direction, display, text, unit) in rows {
            let row = M.targetOf(t, try metric(t, key), system: system)
            #expect(row.direction == direction && row.display == display && row.text == text, "\(key)")
            #expect(row.spec?.unit == unit)
        }
    }

    private func set(_ t: TrackerRef, _ metric: MetricDef, _ direction: MetricTargetDirection?, _ display: JSONValue?,
                     _ system: UnitSystem = .metric) -> MetricDef {
        form.setMetricTarget(t, metric, direction: direction, display: display, system: system)
    }

    @Test func aTargetTyped() throws {
        let longest = try metric(run, "longest-day"), pace = try metric(ride, "pace"), speed = try metric(ride, "speed")
        // Typed as it was read, the stored figure stays.
        #expect(set(run, longest, .increase, 6.21, .imperial).raw["goal"] == goal("increase", 10_000_000))
        #expect(set(run, longest, .increase, "6.21", .imperial).raw["goal"] == goal("increase", 10_000_000))
        #expect(set(run, longest, .increase, 6.3, .imperial).raw["goal"] == goal("increase", 10_138_867))
        #expect(set(run, longest, .increase, 12).raw["goal"] == goal("increase", 12_000_000))
        let faster = set(ride, pace, .decrease, "5:30")
        #expect(faster.raw["goal"] == goal("decrease", 330_000))
        #expect(M.targetOf(ride, faster, system: .metric).text == "5:30")
        #expect(set(ride, faster, .decrease, "5:30") == faster)
        let quick = set(ride, speed, .increase, 25)
        #expect(quick.raw["goal"] == goal("increase", 6_944_444))
        #expect(M.targetOf(ride, quick, system: .metric).text == "25")
        #expect(set(ride, speed, .increase, 15.5, .imperial).raw["goal"] == goal("increase", 6_944_444))
        #expect(set(ride, pace, .decrease, "abc").raw["goal"] == goal("decrease", 150_000))
    }

    @Test func aDirectionAlone() throws {
        let longest = try metric(run, "longest-day"), month = try metric(run, "this-month")
        #expect(set(run, longest, MetricTargetDirection.none, nil) == bare(longest))
        #expect(set(run, longest, .decrease, nil).raw["goal"] == goal("decrease", 10_000_000))
        #expect(set(run, longest, .increase, "").raw["goal"] == goal("increase", 10_000_000))
        #expect(set(run, month, .increase, "") == month)
        #expect(set(run, month, .increase, nil).raw["goal"] == goal("increase", 1_000_000))
        #expect(set(ride, bare(try metric(ride, "pace")), nil, nil).raw["goal"] == goal("decrease", 300_000))
    }

    private func start(_ t: TrackerRef, _ entries: [EntryRef]?, _ metric: MetricDef, _ direction: GoalDirection?,
                       _ system: UnitSystem = .metric, now: Date = FormsFixture.nowM) -> JSONValue? {
        form.startTarget(t, entries: entries, metric, direction: direction, now: now, system: system).raw["goal"]
    }

    @Test func aFirstTargetFromTheReading() throws {
        let longest = try metric(run, "longest-day"), month = try metric(run, "this-month")
        #expect(start(run, F.runEntries, bare(longest), .increase) == goal("increase", 12_400_000))
        #expect(start(run, F.runEntries, bare(longest), .increase, .imperial) == goal("increase", 12_391_949))
        let miles = form.startTarget(run, entries: F.runEntries, bare(longest), direction: .increase, now: F.nowM, system: .imperial)
        #expect(M.targetOf(run, miles, system: .imperial).text == "7.7")
        #expect(start(run, F.runEntries, month, .increase) == goal("increase", 47_600_000))
        #expect(start(run, F.runEntries, bare(try metric(run, "days")), .increase) == goal("increase", 5))
        #expect(start(ride, F.rideRows, bare(try metric(ride, "pace")), .decrease) == goal("decrease", 145_000))
        #expect(start(ride, F.rideRows, bare(try metric(ride, "speed")), .increase) == goal("increase", 6_944_444))
        // One with a target keeps its amount.
        #expect(start(run, F.runEntries, longest, .decrease) == goal("decrease", 10_000_000))
    }

    @Test func aFirstTargetWithNothingToRead() throws {
        let longest = bare(try metric(run, "longest-day")), pace = bare(try metric(ride, "pace"))
        let speed = bare(try metric(ride, "speed"))
        #expect(start(run, nil, longest, .increase) == goal("increase", 1_000_000))
        #expect(start(run, [], longest, .increase, .imperial) == goal("increase", 1_609_344))
        #expect(start(run, nil, bare(try metric(run, "days")), .increase) == goal("increase", 1))
        #expect(start(reading, nil, try metric(reading, "fiction-week"), .increase) == goal("increase", 3600))
        #expect(start(ride, nil, pace, .decrease) == goal("decrease", 300_000))
        #expect(start(ride, nil, pace, .decrease, .imperial) == goal("decrease", 186_411))
        #expect(start(ride, nil, pace, nil) == goal("decrease", 300_000))
        #expect(start(ride, nil, speed, .increase) == goal("increase", 5_555_556))
        #expect(start(ride, nil, speed, .increase, .imperial) == goal("increase", 8_940_800))
        // A broken one starts from the default; one with nothing to read doesn't start.
        #expect(start(run, F.runEntries, m(#"{"key":"x","basis":"value","aggregation":"sum","period":"decade"}"#), .increase)
            == goal("increase", 1_000_000))
        let unknown = m(#"{"basis":"zzz"}"#)
        #expect(form.startTarget(run, entries: F.runEntries, unknown, direction: .increase, now: F.nowM, system: .metric) == unknown)
    }

    /// D-26: a target is public, so it never starts from a private value.
    @Test func neverFromAPrivateReading() {
        let now = F.at("2026-10-08T12:00:00")
        func row(_ key: String, _ day: String, _ hr: Int, _ kcal: Int, joined: Bool) -> EntryRef {
            let heart: JSONValue = ["key": "hr", "value": .int(hr)], energy: JSONValue = ["key": "kcal", "value": .int(kcal)]
            let part = JoinedPart(uri: "at://did:plc:me/part/\(key)", rkey: key, space: StoreVectors.personal,
                                  value: ["fields": [heart]], entryFields: [energy])
            return F.entry(key, [
                "tracker": .string(F.rideOf().uri), "trackerKind": "dataset", "date": .string(day),
                "fields": [heart, energy], "createdAt": .string("\(day)T08:00:00.000Z"),
            ], part: joined ? part : nil)
        }
        func rows(joined: Bool) -> [EntryRef] {
            [row("r1", "2026-10-06", 130, 400, joined: joined), row("r2", "2026-10-07", 134, 500, joined: joined)]
        }
        let heart = m(#"{"key":"ahr","label":"Average heart rate","basis":"field","field":"hr","aggregation":"mean","period":"week"}"#)
        let energy = m(#"{"key":"kc","label":"Calories","basis":"field","field":"kcal","aggregation":"sum","period":"week"}"#)
        func target(_ t: TrackerRef, joined: Bool, _ metric: MetricDef, _ direction: GoalDirection = .decrease) -> Int? {
            start(t, rows(joined: joined), metric, direction, now: now)?.objectValue?["targetValue"]?.intValue
        }
        #expect(target(F.rideOf(), joined: true, heart) == 1)
        // Made public in the draft, its values still in the rows' parts.
        #expect(target(F.rideOf(["kcal": "unlisted"]), joined: true, heart) == 1)
        #expect(target(F.rideOf(["kcal": "unlisted"]), joined: false, heart) == 132)
        #expect(target(F.rideOf(), joined: true, energy, .increase) == 900)
    }

    // MARK: - 5.6.4 Row words

    private func meta(_ t: TrackerRef, _ entries: [EntryRef]?, _ metric: MetricDef, _ system: UnitSystem = .metric) -> String {
        form.metricRowMeta(t, entries: entries, metric, now: F.nowM, system: system)
    }

    @Test func aRowsLine() throws {
        let month = try metric(run, "this-month"), longest = try metric(run, "longest-day")
        var named = month
        named.raw["label"] = "Distance"
        #expect(meta(run, F.runEntries, month) == "47.60 km")
        #expect(meta(run, F.runEntries, named) == "47.60 km this month")
        #expect(meta(run, [], named) == "Nothing this month")
        #expect(meta(run, F.runEntries, longest) == "12.40 km all time")
        #expect(meta(run, F.runEntries, longest, .imperial) == "7.71 mi all time")
        #expect(meta(run, [], longest) == "Nothing yet" && meta(run, [], month) == "Nothing yet")
        #expect(meta(run, nil, longest) == "" && meta(run, nil, month) == "")
        #expect(meta(run, F.runEntries, try metric(run, "days")) == "5")
        #expect(meta(ride, F.rideRows, try metric(ride, "pace")) == "2:24 /km")
        #expect(meta(ride, F.rideRows, try metric(ride, "speed")) == "25.0 km/h all time")
        var week = try metric(ride, "week-distance")
        #expect(meta(ride, F.rideRows, week) == "50.00 km")
        week.raw["label"] = ""
        #expect(meta(ride, F.rideRows, week) == "50.00 km")
        #expect(meta(reading, [], try metric(reading, "fiction-week")) == "Nothing yet")
        let today = m(#"{"key":"d","label":"Run","basis":"value","aggregation":"sum","period":"day"}"#)
        #expect(meta(run, F.runEntries, today) == "8.20 km today")
        #expect(meta(run, [], today) == "Nothing today")
    }

    @Test func whatIsWrongWithOne() {
        let overnight = F.tracker(.number, "3ktemp", #"{"name":"Overnight","inputMethod":"value","dimension":"temperature","unit":"°C","scale":2}"#)
        let cases: [(TrackerRef, String, String)] = [
            (F.metricStrength(), #"{"basis":"field","field":"hold","aggregation":"max","period":"all"}"#, "Its column is gone"),
            (ride, #"{"basis":"ratio","field":"moving","over":"gone","aggregation":"sum","period":"all"}"#, "A column it reads is gone"),
            (F.metricStrength(), #"{"basis":"rollup","field":"tonnage","aggregation":"sum","period":"all"}"#, "Its total is gone"),
            (reading, #"{"basis":"value","choice":"Poetry","aggregation":"sum","period":"week"}"#, "Its category is gone"),
            (run, #"{"basis":"field","field":"distance","aggregation":"sum","period":"week"}"#, "It counts something this tracker doesn’t have"),
            (floss, #"{"basis":"count","aggregation":"count","period":"week"}"#, "This tracker doesn’t take metrics"),
            (run, #"{"basis":"value","aggregation":"sum","period":"decade"}"#, "This app can’t read it"),
            (run, #"{"basis":"value","aggregation":"median","period":"week"}"#, "This app can’t read it"),
            (overnight, #"{"basis":"value","aggregation":"sum","period":"week"}"#, "A temperature doesn’t add up"),
        ]
        for (t, text, words) in cases {
            var metric = m(text)
            metric.raw["key"] = "x"
            metric.raw["label"] = "X"
            #expect(M.metricProblemWords(T.metricProblem(t, metric)) == words)
            #expect(meta(t, F.runEntries, metric) == words && meta(t, nil, metric) == words)
        }
        #expect(M.metricProblemWords(nil) == "")
    }

    @Test func whatMakesOnePublicOrPrivate() {
        let pace = m(#"{"key":"pace","label":"Pace","basis":"ratio","field":"moving","over":"distance","aggregation":"sum","period":"week"}"#)
        let heart = m(#"{"key":"ahr","label":"Average heart rate","basis":"field","field":"hr","aggregation":"mean","period":"week"}"#)
        let beats = m(#"{"key":"b","label":"Beats","basis":"rollup","field":"beats","aggregation":"sum","period":"week"}"#)
        let rides = m(#"{"key":"rows","label":"Rides","basis":"count","aggregation":"count","period":"week"}"#)
        let form = F.rideOf()
        #expect(M.metricPrivacyLine(form, pace, name: nil) == "Pace uses Distance and Moving time, and both are public.")
        #expect(M.metricPrivacyLine(form, heart, name: nil)
            == "Average heart rate uses Heart rate, which is private. Its name and target stay in the public record.")
        #expect(M.metricPrivacyLine(F.rideOf(["hr": "private", "moving": "private"]), pace, name: nil)
            == "Pace uses Distance and Moving time, and Moving time is private, so it is too. Its name and target stay in the public record.")
        #expect(M.metricPrivacyLine(form, rides, name: nil) == "Rides counts rows, which are public.")
        let totals = F.rideOf(["hr": "private"], ["rollups": [["key": "beats", "label": "Beats", "expr": "moving * hr"]]])
        #expect(M.metricPrivacyLine(totals, beats, name: nil)
            == "Beats uses Moving time and Heart rate, and Heart rate is private, so it is too. Its name and target stay in the public record.")
        #expect(M.metricPrivacyLine(form, pace, name: "My pace")
            == "My pace uses Distance and Moving time, and both are public.")
        #expect(M.metricPrivacyLine(F.changed(form, #"{"visibility":"unlisted"}"#), pace, name: nil)
            == "Pace uses Distance and Moving time, and both are off your profile.")
        let quiet = F.rideOf(["distance": "unlisted", "moving": "unlisted", "hr": "unlisted", "kcal": "unlisted"])
        #expect(M.metricPrivacyLine(quiet, pace, name: nil)
            == "Pace uses Distance and Moving time, and both are off your profile.")
        // Nothing to say.
        #expect(M.metricPrivacyLine(F.rideOf([:]), pace, name: nil) == "")
        #expect(M.metricPrivacyLine(F.rideOf(space: StoreVectors.personal), pace, name: nil) == "")
        #expect(M.metricPrivacyLine(form, m(#"{"key":"m","basis":"field","field":"gone","aggregation":"sum","period":"week"}"#), name: nil) == "")
        #expect(M.metricPrivacyLine(run, m(#"{"key":"w","label":"Week","basis":"value","aggregation":"sum","period":"week"}"#), name: nil) == "")
        #expect(M.privateNote == "Its name and target stay in the public record.")
    }

    // MARK: - 5.6.5 Logged as

    @Test func whenLoggedAsChanges() {
        let list = F.metrics(run)
        func after(_ from: String?, _ to: String?) -> [String] {
            M.metricsOnInputSwitch(list, from: from, to: to).map { "\($0.raw["key"]?.stringValue ?? "") \(F.target($0).map(String.init) ?? "nil")" }
        }
        #expect(after("value", "toggle") == [] && after("counter", "rating") == [])
        for (from, to) in [("value", "counter"), ("counter", "value"), (nil, "counter")] as [(String?, String?)] {
            #expect(after(from, to) == ["this-month nil", "longest-day nil", "days 12"])
        }
        for (from, to) in [("timer", "value"), ("value", "value"), ("", "timer"), ("value", "connected"), ("toggle", "value")] {
            #expect(M.metricsOnInputSwitch(list, from: from, to: to) == list)
        }
        #expect(M.metricsOnInputSwitch([], from: "value", to: "toggle") == [])
    }

    /// A form made in the app offers Pace and Speed: a Distance column that
    /// measures, and a duration column at the editor's own unit (min).
    @Test func aFormMadeInTheAppOffersPaceAndSpeed() throws {
        func options(_ unit: String) -> [String] {
            let d = TrackerDraft("""
            {"substrate":"dataset","name":"Ride","config":{"fields":[
              {"id":"a","key":"","label":"Distance","type":"number","unit":"","scale":0,"dimension":"distance","unitPick":"km"},
              {"id":"b","key":"","label":"Moving time","type":"duration","unit":"\(unit)","scale":0}]}}
            """)
            return T.metricOptions(F.tracker(.dataset, "t", Drafts.buildFields(d, now: F.nowM, system: .metric, cal: F.cal))).map(\.label)
        }
        for unit in ["min", "h", "s"] { #expect(options(unit).contains("Pace") && options(unit).contains("Speed")) }
        #expect(!options("").contains("Pace") && !options("").contains("Speed"))
    }
}
