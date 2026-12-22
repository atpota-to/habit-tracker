// docs/ios/port/05-utils-trackers.md §5.6 (`utils/trackerSettings.js`), with
// 04 §5.14's `goalEquals` rows and §5.3's `goalPeriods` ones
// (`check-tracker-form.mjs`): the summary, the lock note, a goal's last
// periods, and whether two goals read the same.

import Foundation
import Testing
@testable import TrackerKit

@Suite struct TrackerSettingsTests {
    let fx = ModelsFixture.shared
    var cal: JSCalendar { fx.cal }
    var locale: Locale { fx.locale }
    static let metric = UnitsViewer(system: .metric, did: "did:plc:me")
    static let imperial = UnitsViewer(system: .imperial, did: "did:plc:me")

    static func tracker(_ substrate: Substrate, _ value: JSONObject) -> TrackerRef {
        RepoRecord(uri: "at://did:plc:me/\(substrate.collection.nsid)/x", rkey: "x", collection: substrate.collection.nsid,
                   value: value)
    }
    static func entry(_ day: String, _ value: Int = 1) -> EntryRef {
        RepoRecord(uri: "at://did:plc:me/to.atpota.tracker.entry/\(day)", rkey: day,
                   collection: TrackerCollection.entry.nsid, value: ["date": .string(day), "value": .int(value)])
    }

    func equal(_ a: JSONObject?, _ b: JSONObject?) -> Bool {
        TrackerSettings.goalEquals(a.map(Goal.init(raw:)), b.map(Goal.init(raw:)))
    }

    // MARK: Is this the same goal

    @Test func keysThatChangeNothing() {
        let goal: JSONObject = ["type": "reach", "targetValue": 200, "aggregation": "sum", "period": "week", "scope": "current"]
        #expect(equal(goal, goal.merging(["direction": "increase", "basis": "value", "cadence": ["frequency": "weekly"]]) { $1 }))
        #expect(!equal(goal, goal.merging(["targetValue": 201]) { $1 }))
        #expect(equal(goal, goal.merging(["targetValue": .double(200)]) { $1 }))
        #expect(!equal(goal, nil))
        #expect(equal(nil, nil))
        // A checkpoint renamed to other code units is a change (Node: false).
        func named(_ name: String) -> JSONObject {
            ["type": "reach", "targetValue": 200, "checkpoints": [["name": .string(name), "value": 100, "done": true]]]
        }
        #expect(equal(named("Caf\u{E9}"), named("Caf\u{E9}")))
        #expect(!equal(named("Caf\u{E9}"), named("Cafe\u{301}")))
        // No type is no goal, and a scope says nothing without a period.
        #expect(equal(["targetValue": 3], nil))
        #expect(equal(["type": "reach", "targetValue": 1, "scope": "current"], ["type": "reach", "targetValue": 1]))
    }

    /// A key another app nested as deep as a record can hold, compared on a
    /// 512 KB stack.
    @Test func aDeepGoal() async throws {
        func goal(_ leaf: Int) throws -> Goal {
            let deep = String(repeating: #"{"a":["#, count: 250) + "\(leaf)" + String(repeating: "]}", count: 250)
            return try Goal(raw: #require(TrackerJSON.decode(Data(#"{"type":"reach","targetValue":5,"x":\#(deep)}"#.utf8)).objectValue))
        }
        let (a, b, c) = try (goal(1), goal(1), goal(2))
        let read = await withCheckedContinuation { (done: CheckedContinuation<[Bool], Never>) in
            let thread = Thread { done.resume(returning: [TrackerSettings.goalEquals(a, b), TrackerSettings.goalEquals(a, c)]) }
            thread.stackSize = 512 * 1024
            thread.start()
        }
        #expect(read == [true, false])
    }

    @Test func aCadenceCountsWhereItIsRead() {
        let daily: JSONValue = ["frequency": "daily", "timesPerPeriod": 1]
        let weekly: JSONValue = ["frequency": "weekly", "timesPerPeriod": 1]
        func without(_ g: JSONObject) -> JSONObject { g.filter { $0.key != "cadence" } }
        let water: JSONObject = ["type": "reach", "aggregation": "latest", "direction": "increase", "targetValue": 8,
                                 "cadence": ["frequency": "daily"]]
        let run: JSONObject = ["type": "reach", "aggregation": "sum", "direction": "increase", "targetValue": 200,
                               "cadence": ["frequency": "weekly"]]
        #expect(!equal(water, without(water)))
        #expect(equal(run, without(run)))

        // An untouched form still equals its goal, so Save isn't offered for
        // nothing.
        let form = GoalFormModel(cal: cal, locale: locale, viewer: Self.metric)
        let ctx = form.context(type: .reach, substrate: .number, inputMethod: .counter, unit: "glasses")
        let back = form.goalFrom(form.formFrom(Goal(raw: water), ctx), ctx, prev: Goal(raw: water))
        #expect(TrackerSettings.goalEquals(Goal(raw: water), back))

        let latest: JSONObject = ["type": "reach", "aggregation": "latest", "targetValue": 8, "cadence": daily]
        #expect(!equal(latest, without(latest)))
        let unsaid: JSONObject = ["type": "reach", "targetValue": 8, "cadence": daily]
        #expect(!equal(unsaid, without(unsaid)))
        #expect(!equal(latest, latest.merging(["cadence": weekly]) { $1 }))
        let mean: JSONObject = ["type": "reach", "aggregation": "mean", "targetValue": 80, "cadence": daily]
        #expect(equal(mean, without(mean)))
        let count: JSONObject = ["type": "reach", "basis": "count", "targetValue": 30, "cadence": daily]
        #expect(equal(count, without(count)))
        let range: JSONObject = ["type": "range", "min": 1, "max": 3, "cadence": daily]
        #expect(equal(range, without(range)))
        #expect(!equal(["type": "streak", "cadence": daily], ["type": "streak", "cadence": weekly]))
        let limit: JSONObject = ["type": "limit", "targetValue": 2, "cadence": daily]
        #expect(!equal(limit, without(limit)))
    }

    @Test func aPlansKeysAreComparedAsTheyAre() {
        let books: JSONObject = [
            "type": "reach", "basis": "count", "targetValue": 30, "deadline": "2026-12-31T12:00:00.000Z",
            "checkpoints": [["value": 10, "date": "2026-06-30T12:00:00.000Z"], ["value": 20, "name": "Two thirds"]],
        ]
        #expect(!equal(books, books.filter { $0.key != "deadline" }))
        let reordered: JSONValue = [["date": "2026-06-30T12:00:00.000Z", "value": 10], ["name": "Two thirds", "value": 20]]
        #expect(equal(books, books.merging(["checkpoints": reordered]) { $1 }))
        let swapped: JSONValue = [["value": 20, "name": "Two thirds"], ["value": 10, "date": "2026-06-30T12:00:00.000Z"]]
        #expect(!equal(books, books.merging(["checkpoints": swapped]) { $1 }))
        #expect(!equal(books.merging(["countFrom": "start"]) { $1 }, books))
        #expect(!equal(books.merging(["countFrom": "all"]) { $1 }, books))
    }

    // MARK: Words

    @Test func typeWordsAndTotals() {
        #expect(TrackerSettings.fieldTypeWord(FieldDef(raw: ["type": "toggle"])) == "Yes or no")
        #expect(TrackerSettings.fieldTypeWord(FieldDef(raw: ["type": "text"])) == "Text")
        #expect(TrackerSettings.fieldTypeWord(nil) == "Number")
        let strength = fx.tracker("strength").tracker
        #expect(TrackerSettings.rollupDetail(strength.rollups?.first, fields: strength.fields ?? []) == "Reps × Weight")
        let fields = [FieldDef(raw: ["key": "km", "label": "Km/day"]), FieldDef(raw: ["key": "h"])]
        // A number is looked up as a column and kept; a name's own signs read
        // as the total's do.
        #expect(TrackerSettings.rollupDetail(RollupDef(raw: ["expr": " (km / h) * 100 "]), fields: fields) == "(Km÷day ÷ h) × 100")
        // A column's key is its code units: a KELVIN SIGN isn't a K, nor the number 5 the text "5".
        let foreign = [FieldDef(raw: ["key": "\u{212A}", "label": "Kelvin"]), FieldDef(raw: ["key": 5, "label": "Five"]),
                       FieldDef(raw: ["key": "reps", "label": "Reps"])]
        #expect(TrackerSettings.rollupDetail(RollupDef(raw: ["expr": "K * 5 * reps"]), fields: foreign) == "K × 5 × Reps")
        #expect(TrackerSettings.rollupDetail(nil, fields: fields) == "")
        // A sign with a combining mark after it is still one (Node, `rollupDetail`).
        #expect(TrackerSettings.rollupDetail(RollupDef(raw: ["expr": "é*\u{301}"]), fields: []).unicodeScalars
            .elementsEqual("é×\u{301}".unicodeScalars))
        #expect(TrackerSettings.rollupDetail(RollupDef(raw: ["expr": "/\u{301}*"]), fields: []).unicodeScalars
            .elementsEqual("÷\u{301}×".unicodeScalars))
    }

    @Test func columnDetails() {
        func detail(_ f: JSONObject) -> String { TrackerSettings.fieldDetail(FieldDef(raw: f), viewer: Self.metric) }
        // The step is the scale's, not the column's own `step`.
        #expect(detail(["type": "number", "unit": "kg", "scale": 1, "step": 5, "required": true]) == "kg · step 0.1 · required")
        #expect(detail(["type": "choice", "vocabulary": ["a", "b"]]) == "a · b")
        #expect(detail(["type": "choice"]) == "no choices yet")
        #expect(detail(["type": "rating", "min": 1, "max": 10]) == "1 to 10")
        #expect(detail(["type": "rating"]) == "1 to 5")
        #expect(detail(["type": "text", "key": "notes"]) == "notes")
        #expect(TrackerSettings.fieldDetail(nil, viewer: Self.metric) == "")
    }

    @Test func theSummaryLine() {
        func summary(_ t: TrackerRef, _ entries: [EntryRef] = []) -> String {
            TrackerSettings.settingsSummary(t, entries, viewer: Self.metric, cal: cal, locale: locale)
        }
        var garden = fx.tracker("garden")
        garden.value["visibility"] = "unlisted"
        #expect(summary(garden).hasSuffix("nothing logged yet · off your profile"))
        let run = Self.tracker(.number, ["name": "Run", "inputMethod": "value", "unit": "km", "visibility": "public"])
        let first = cal.make(2026, 5, 2)
        let entries = (0..<71).map { Self.entry(cal.dayKey(cal.addingDays($0, to: first))) }
        #expect(summary(run, entries.reversed()) == "Number · km · 71 entries since Jun 2 · public")
        #expect(summary(fx.tracker("reading")).hasPrefix("Time · 3 categories · "))
        #expect(summary(fx.tracker("kitchen")).hasPrefix("Project · 4 steps · "))
        let space = RepoRecord(uri: "x", rkey: "x", collection: "", space: "at://x", value: ["visibility": "public"])
        #expect(TrackerSettings.visibilityWords(space) == "a private space")
        #expect(TrackerSettings.visibilityWords(nil) == "off your profile")
        #expect(TrackerSettings.firstEntryDay([Self.entry("2026-07-01"), Self.entry("2026-06-02")], cal: cal, locale: locale) == "Jun 2")
        #expect(TrackerSettings.firstEntryDay([], cal: cal, locale: locale) == nil)
        #expect(TrackerSettings.firstEntryDay([Self.entry("soon")], cal: cal, locale: locale) == nil)
    }

    @Test func countsAndLocks() {
        #expect(TrackerSettings.lockNote(71, locale: locale)
            == "Fixed once you log: 71 entries already use it. Duplicate the tracker to start fresh.")
        #expect(TrackerSettings.lockNote(1, locale: locale).contains("1 entry already"))
        #expect(TrackerSettings.plural(1, "entry", "entries", locale: locale) == "1 entry")
        #expect(TrackerSettings.plural(1200, "entry", "entries", locale: locale) == "1,200 entries")
        #expect(TrackerSettings.plural(0, "day", "days", locale: locale) == "0 days")
    }

    @Test func aGoalsScale() {
        func scale(_ v: JSONObject, _ g: JSONObject) -> Int {
            TrackerSettings.goalScaleOf(TrackerValue(raw: v), Goal(raw: g))
        }
        #expect(scale(["scale": 2], ["type": "reach"]) == 2)
        #expect(scale(["fields": [["key": "w", "scale": 1]]], ["basis": "field", "key": "w"]) == 1)
        #expect(scale(["scale": 2], ["basis": "count"]) == 0)
    }

    @Test func categoriesAndWhatHasNone() {
        let rows = TrackerSettings.categoryRows(fx.tracker("reading"), fx.entries("reading"), now: fx.now, cal: cal)
        #expect(rows.uncategorised == 1)
        #expect(rows.uncategorisedSeconds == 3960)
        #expect(rows.weekTotal == 7560)
        #expect(rows.rows.map(\.label) == fx.tracker("reading").tracker.categories)
        #expect(rows.rows.reduce(0) { $0 + $1.seconds } == 3600)
        #expect(rows.rows.allSatisfy { $0.pct == $0.seconds / 7560 })
    }

    /// A session is the category's whose code units it holds (Node's figures).
    @Test func aCategoryIsItsCodeUnits() {
        let names = ["Caf\u{E9}", "Cafe\u{301}", "Deep"]
        let sessions: [(String, Int, String)] = [
            (names[0], 60, "2026-10-14"), (names[1], 120, "2026-10-14"), (names[1], 20, "2026-01-01"),
            ("Deep", 20, "2026-10-14"), ("", 10, "2026-10-14"), ("deep", 5, "2026-10-14"),
        ]
        let rows = TrackerSettings.categoryRows(
            Self.tracker(.time, ["categories": .array(names.map(JSONValue.string))]),
            sessions.enumerated().map { i, s in
                RepoRecord(uri: "at://did:plc:me/to.atpota.tracker.entry/s\(i)", rkey: "s\(i)",
                           collection: TrackerCollection.entry.nsid,
                           value: ["choice": .string(s.0), "value": .int(s.1), "date": .string(s.2)])
            }, now: cal.parseLocal(day: "2026-10-14", hour: 12)!, cal: cal)
        #expect(rows.rows.map(\.sessions) == [1, 2, 1])
        #expect(rows.rows.map(\.seconds) == [60, 120, 20])
        #expect(rows.weekTotal == 215)
        #expect(rows.uncategorised == 1)
        #expect(rows.uncategorisedSeconds == 10)
    }

    /// Another app's choice that isn't text: a list has no category and isn't
    /// "no category" either, and a number isn't the text it prints as (Node's
    /// figures).
    @Test func aChoiceThatIsNotText() {
        let choices: [JSONValue] = [[], ["Deep"], [:], 5, true, .null, false, 0, "", "Deep"]
        let rows = TrackerSettings.categoryRows(
            Self.tracker(.time, ["categories": ["Deep", "5", 5, .null, "null", "true"]]),
            choices.enumerated().map { i, choice in
                RepoRecord(uri: "at://did:plc:me/to.atpota.tracker.entry/s\(i)", rkey: "s\(i)",
                           collection: TrackerCollection.entry.nsid,
                           value: ["choice": choice, "value": .int(1 << i), "date": "2026-10-14"])
            }, now: cal.parseLocal(day: "2026-10-14", hour: 12)!, cal: cal)
        #expect(rows.rows.map(\.label) == ["Deep", "5", "5", "null", "null", "true"])
        #expect(rows.rows.map(\.sessions) == [1, 0, 1, 0, 0, 0])
        #expect(rows.rows.map(\.seconds) == [512, 0, 8, 0, 0, 0])
        #expect(rows.weekTotal == 1023)
        #expect(rows.uncategorised == 4)
        #expect(rows.uncategorisedSeconds == 480)
    }

    // MARK: Measured (D-24)

    static let measured = tracker(.number, ["inputMethod": "value", "visibility": "public", "dimension": "distance",
                                            "unit": "m", "scale": 3])
    static func form(_ rollup: JSONObject? = nil) -> TrackerRef {
        var v: JSONObject = [
            "inputMethod": "form",
            "fields": [["key": "w", "label": "Weight", "type": "number", "dimension": "mass", "unit": "g", "scale": 1]],
        ]
        if let rollup { v["rollups"] = [.object(rollup)] }
        return tracker(.dataset, v)
    }

    @Test func aMeasuredTrackerReadsInItsReadersUnit() {
        for (viewer, unit) in [(Self.metric, "km"), (Self.imperial, "mi")] {
            #expect(TrackerSettings.settingsSummary(Self.measured, [], viewer: viewer, cal: cal, locale: locale)
                == "Number · \(unit) · nothing logged yet · public")
        }
        for (viewer, unit) in [(Self.metric, "kg"), (Self.imperial, "lb")] {
            let field = Self.form().tracker.fields?.first
            #expect(TrackerSettings.fieldDetail(field, tracker: Self.form(), viewer: viewer) == unit)
            #expect(TrackerSettings.fieldDetail(field, viewer: viewer) == unit)
        }
    }

    @Test func aMeasuredGoal() {
        func read(_ t: TrackerRef, _ goal: JSONObject, _ viewer: UnitsViewer, _ real: Double) -> (GoalMeasure, String) {
            let m = TrackerSettings.goalMeasure(t, [], goal: Goal(raw: goal), viewer: viewer)
            return (m, m.fmt.text(real, viewer: viewer, locale: locale))
        }
        let sum: JSONObject = ["type": "reach", "aggregation": "sum", "targetValue": 20_000_000]
        // A count goal on a measured amount reads the unit too.
        for goal in [sum, ["type": "reach", "basis": "count", "targetValue": 20]] {
            let (km, twenty) = read(Self.measured, goal, Self.metric, 20_000)
            #expect(km.unit == "km" && km.scale == 3 && km.measured && km.figure == FigureOpts())
            #expect(twenty == "20.00")
            let (mi, twelve) = read(Self.measured, goal, Self.imperial, 20_000)
            #expect(mi.unit == "mi")
            #expect(twelve == "12.43")
        }
        let field: JSONObject = ["type": "reach", "basis": "field", "key": "w", "aggregation": "sum", "targetValue": 1_000_000]
        let (kg, hundred) = read(Self.form(), field, Self.metric, 100_000)
        #expect(kg.unit == "kg" && kg.scale == 0 && kg.measured && kg.figure == FigureOpts(field: .column("w")))
        #expect(hundred == "100.0")
        #expect(read(Self.form(), field, Self.imperial, 100_000).1 == "220.5")

        let rollup: JSONObject = ["type": "reach", "basis": "rollup", "key": "vol", "aggregation": "sum", "targetValue": 1_000_000]
        let plain: JSONObject = ["key": "vol", "label": "Volume", "expr": "w * 2"]
        let volume = Self.form(plain.merging(["dimension": "mass", "unit": "g", "scale": 1]) { $1 })
        let (total, said) = read(volume, rollup, Self.metric, 100_000)
        #expect(total.unit == "kg" && total.measured && total.figure == FigureOpts(field: .rollup("vol")))
        #expect(said == "100.0")
        #expect(read(volume, rollup, Self.imperial, 100_000).0.unit == "lb")
        #expect(read(volume, rollup, Self.imperial, 100_000).1 == "220.5")
        for viewer in [Self.metric, Self.imperial] {
            let (free, figure) = read(Self.form(plain), rollup, viewer, 100_000)
            #expect(free.unit == "" && !free.measured && free.figure == nil)
            #expect(figure == "100,000")
        }
    }

    @Test func whatAGoalPrintsWith() {
        func text(_ rkey: String, _ goal: JSONObject? = nil, _ real: Double) -> String {
            let m = TrackerSettings.goalMeasure(fx.tracker(rkey), [], goal: goal.map(Goal.init(raw:)), viewer: fx.viewer)
            return m.fmt.text(real, viewer: fx.viewer, locale: locale) + "|" + m.unit
        }
        #expect(text("run", nil, 14.06) == "14.1|km")
        #expect(text("reading", nil, 3960.4) == "1h 06m|")
        #expect(text("garden", nil, 2.344) == "2.34|items")
        #expect(text("darts", nil, 2) == "2|games")
        #expect(text("strength", nil, 1200) == "1,200|rows")
        #expect(text("strength", ["basis": "field", "key": "weight"], 62.5) == "62.5|kg")
        #expect(text("strength", ["basis": "field", "key": "gone"], 1) == "1|")
    }

    // MARK: The last periods

    @Test func thePeriodAGoalIsReadIn() {
        func period(_ g: JSONObject?) -> BucketPeriod { TrackerSettings.goalPeriod(g.map(Goal.init(raw:))) }
        #expect(period(nil) == .week)
        #expect(period(["type": "streak"]) == .day)
        #expect(period(["type": "limit", "cadence": ["frequency": "monthly"]]) == .month)
        #expect(period(["type": "reach", "period": "rolling"]) == .week)
        #expect(period(["type": "reach", "period": "month"]) == .month)
        #expect(period(["type": "reach", "cadence": ["frequency": "daily"]]) == .day)
        #expect(period(["type": "reach"]) == .week)
    }

    static let water: JSONObject = ["type": "reach", "aggregation": "latest", "direction": "increase", "targetValue": 8,
                                    "cadence": ["frequency": "daily"]]

    /// Water with `goal`, made `made` days before now, and its entries, each
    /// `(days ago, value)`.
    func last4(_ goal: JSONObject, _ logged: [(Int, Int)], made: Int = 60, n: Int = 4) -> GoalPeriodSummary {
        let created = ISOTime.string(cal.addingDays(-made, to: fx.now))
        let t = Self.tracker(.number, ["name": "Water", "inputMethod": "counter", "unit": "glasses", "scale": 0,
                                       "createdAt": .string(created), "goal": .object(goal)])
        return TrackerSettings.goalPeriods(t, logged.map { Self.entry(fx.day($0.0), $0.1) }, goal: Goal(raw: goal), n: n,
                                           viewer: Self.metric, now: fx.now, cal: cal, locale: locale)
    }

    @Test func thePeriodUnderWayIsNeverAMiss() {
        let week = [(1, 8), (2, 8), (3, 6), (4, 8), (5, 7), (6, 8)]
        let short = last4(Self.water, week + [(0, 5)])
        #expect(short.period == .day && short.periodWord == "days")
        #expect(short.of == 4 && short.met == 3 && !short.current)
        #expect(short.target == 8 && short.unit == "glasses")
        #expect(short.bars.map(\.key) == [4, 3, 2, 1].map(fx.day))
        #expect(short.bars.map(\.value) == [8, 6, 8, 8])

        // Already met, it counts.
        let done = last4(Self.water, week + [(0, 9)])
        #expect(done.current && done.of == 4 && done.met == 3)
        #expect(done.bars.last == GoalPeriodBar(key: fx.day(0), label: done.bars[3].label, value: 9, met: true))

        // A limit kept so far can still be passed.
        let limit = last4(["type": "limit", "targetValue": 2, "direction": "decrease", "cadence": ["frequency": "daily"]],
                          [(0, 1), (1, 3)])
        #expect(!limit.current)
        #expect(!limit.bars.contains { $0.key == fx.day(0) })
        #expect(limit.bars.last?.met == false)
    }

    @Test func onlyThePeriodsItExistedInAreRead() {
        let young = last4(Self.water, [(1, 8), (0, 3)], made: 1)
        #expect(young.of == 1 && young.met == 1)
        // An imported history counts from its first day.
        #expect(last4(Self.water, [(3, 8), (2, 8)], made: 0).of == 3)
        let none = last4(["type": "streak", "cadence": ["frequency": "weekly", "timesPerPeriod": 3]], [])
        #expect(none.period == .week && none.target == 3 && none.met == 0)
    }

    @Test func oneThatLogsItselfNeverMeasures() {
        var posts = Self.measured
        posts.value["connection"] = ["collection": "app.bsky.feed.post", "metric": "count"]
        #expect(!TrackerSettings.goalMeasure(posts, [], goal: Goal(raw: ["type": "reach"]), viewer: Self.imperial).measured)
    }

    // MARK: What it is

    @Test func whatATrackerIs() {
        let ctx = ProjectContext(trackers: fx.trackers, entriesByTracker: fx.entriesByTracker)
        func line(_ t: TrackerRef, _ substrate: Substrate, _ method: InputMethod?, _ ctx: ProjectContext? = nil,
                  _ viewer: UnitsViewer = Self.metric, _ log: LogSink = .silent) -> ConfigLine {
            TrackerSettings.configLine(t, substrate: substrate, method: method, ctx: ctx, viewer: viewer, now: fx.now, cal: cal, log: log)
        }
        let kitchen = fx.tracker("kitchen"), water = fx.tracker("water")
        let met = GoalEngine(cal: cal, viewer: Self.metric)
            .deriveGoalStatus(water, entries: fx.entries(of: water), now: fx.now).met == true
        #expect(line(kitchen, .project, nil, ctx) == ConfigLine(config: ["Project"], status: [met ? "3 of 4 done" : "2 of 4 done"]))
        // Without the trackers a linked step reads as not done, and says so.
        let heard = BenchFixtures.Heard()
        #expect(line(kitchen, .project, nil, nil, Self.metric, heard.sink).status == ["2 of 4 done"])
        #expect(heard.said.count == 1 && heard.said[0].hasPrefix("trackerSettings.configLine:"))
        #expect(line(fx.tracker("run"), .number, .value) == ConfigLine(config: ["Number", "Value", "km"]))
        #expect(line(fx.tracker("reading"), .time, .clock).config == ["Time", "Clock", "3 categories"])
        // A measured one in its reader's unit, never its base unit.
        #expect(line(Self.measured, .number, .value) == ConfigLine(config: ["Number", "Value", "km"]))
        #expect(line(Self.measured, .number, .value, nil, Self.imperial) == ConfigLine(config: ["Number", "Value", "mi"]))
    }
}
