import Foundation
import Testing
@testable import TrackerKit

/// `Kept` (05 §2.16): a tracker's per-day benchmark, whether its goal was
/// kept on a day, the per-day kept count, the week's words and the ledger,
/// with 05 §5.17's kept.js vectors (check-tracker-models' "project and
/// kept" group, its DD1 week and smaller rules) and the web's answers for
/// drawn accounts and trackers (`js-kept-page-kept-<zone>.json`,
/// `js-kept-page-singles.json`).
@Suite struct KeptTests {
    private typealias F = JSAnalyticsFixture
    private typealias X = JSKeptPageFixture
    private typealias P = JSProjectsFixture
    private static let cal = X.london
    private static let kept = Kept(cal: cal, locale: X.enUS)

    /// check-tracker-models' account, its NOW and its WEEK.
    private struct Bench {
        let trackers: [TrackerRef]
        let entries: [String: [EntryRef]]
        let now: Date
        let week: WeekWindow

        init() throws {
            (trackers, entries, now) = try P.models()
            let models = try JSGoalsFixture.other("models-fixture")
            let week = try F.object(models["week"])
            let start = try #require(JSDate.parse(try F.string(week["start"]), cal: cal))
            let end = try #require(JSDate.parse(try F.string(week["end"]), cal: cal))
            self.week = WeekWindow(start: start, end: end, cols: [])
        }

        func callAsFunction(_ rkey: String) throws -> TrackerRef {
            try #require(trackers.first { $0.rkey == rkey }, "no tracker \(rkey)")
        }

        /// The bench's `day(n)`: the local day `n` days from NOW.
        func day(_ n: Int) -> String {
            cal.dayKey(cal.addingDays(n, to: now))
        }
    }

    // MARK: - 05 §5.17: paceFor

    @Test func aWeeklySumPacesItsTargetOverSevenDays() throws {
        let b = try Bench()
        let pace = try #require(Kept.paceFor(try b("run")))
        #expect(abs(pace - 20.0 / 7) < 1e-9)
        #expect(pace == 20.0 / 7)
    }

    @Test func thePaceOfEachKindOfGoal() {
        let pace = { (substrate: String, value: JSONObject) in Kept.paceFor(X.tracker(substrate, "t", value)) }
        #expect(pace("number", ["scale": 1, "goal": ["type": "limit", "targetValue": 25]]) == 2.5)
        #expect(pace("number", ["scale": 1, "goal": ["type": "range", "min": 70, "max": 90]]) == 9)
        #expect(pace("number", ["goal": ["type": "range", "min": 70]]) == nil)
        #expect(pace("number", ["goal": ["type": "streak", "cadence": ["timesPerPeriod": 3]]]) == 3)
        #expect(pace("number", ["goal": ["type": "streak"]]) == 1)
        // A time tracker's figures are seconds, whatever its scale says.
        #expect(pace("time", ["scale": 2, "goal": ["type": "reach", "aggregation": "sum", "targetValue": 3600, "cadence": ["frequency": "weekly"]]])
            == 3600.0 / 7)
        // The spread comes from the cadence, not the period.
        #expect(pace("number", ["goal": ["type": "reach", "aggregation": "sum", "targetValue": 70, "period": "week"]]) == 70)
        #expect(pace("number", ["goal": ["type": "reach", "aggregation": "sum", "targetValue": 300, "cadence": ["frequency": "monthly"]]]) == 10)
        #expect(pace("number", ["goal": ["type": "reach", "targetValue": "8"]]) == 8)
        #expect(pace("number", ["goal": ["type": "reach", "targetValue": "x"]]) == 0)
        #expect(pace("number", ["goal": ["type": "reach", "targetValue": .null]]) == nil)
        #expect(pace("number", ["goal": ["type": "reach"]]) == nil)
        #expect(pace("number", ["goal": [:]]) == nil)
        #expect(pace("number", ["goal": ["type": "hologram", "targetValue": 3]]) == nil)
        #expect(pace("number", [:]) == nil)
        #expect(Kept.paceFor(nil) == nil)
    }

    // MARK: - 05 §5.17: a project's linked steps (the fix)

    /// A goal-carrying project whose linked step's goal is met (Water at 9
    /// of 8 today).
    private static func linked(_ b: Bench) throws -> (project: TrackerRef, water: TrackerRef, entries: [String: [EntryRef]]) {
        var water = try b("water")
        water.uri = "at://did:plc:test/to.atpota.tracker.number/w2"
        let entries = [water.uri: [X.entry(water, rkey: "w2e", ["date": .string(b.day(0)), "value": 9])]]
        let project = X.tracker("project", "p2", [
            "name": "Linked", "goal": ["type": "reach", "targetValue": 1],
            "milestones": [["id": "a", "title": "A", "order": 0, "done": true],
                           ["id": "b", "title": "B", "order": 1, "trackerUri": .string(water.uri)]],
        ])
        return (project, water, entries)
    }

    @Test func aLinkedStepReadsItsGoal() throws {
        let b = try Bench()
        let (project, water, entries) = try Self.linked(b)
        #expect(GoalEngine(cal: Self.cal).deriveGoalStatus(water, entries: entries[water.uri], now: b.now).met == true)
        let ctx = ProjectContext(trackers: [water], entriesByTracker: entries)
        #expect(Self.kept.keptOnDate(project, entries: [], date: b.day(0), now: b.now, ctx: ctx) == true)
        #expect(Self.kept.keptOn([project, water], entriesByTracker: entries, date: b.day(0), now: b.now).kept == 2)
        #expect(Self.kept.keptOn([project, water], entriesByTracker: entries, date: b.day(0), now: b.now) == KeptCount(kept: 2, total: 2))
    }

    @Test func withoutTheTrackersALinkedStepReadsNotDoneAndWarnsOnce() throws {
        let b = try Bench()
        let (project, _, _) = try Self.linked(b)
        let lines = P.Lines()
        let kept = Kept(cal: Self.cal, locale: X.enUS, log: lines.sink)
        #expect(kept.keptOnDate(project, entries: [], date: b.day(0), now: b.now) == false)
        #expect(lines.all.count == 1)
        #expect(lines.all.first?.hasPrefix("warning: kept.keptOnDate:") == true, "\(lines.all)")
        _ = kept.keptOnDate(project, entries: [], date: b.day(-1), now: b.now)
        #expect(lines.all.count == 1)
        // The day of a Date is its local day.
        #expect(kept.keptOnDate(project, entries: [], date: b.now, now: b.now) == false)
    }

    // MARK: - 05 §5.17: the ledger over check-tracker-models' week

    @Test func theLedgerIsOneRowPerTrackerInTheSpecsVoice() throws {
        let b = try Bench()
        let rows = Self.kept.ledgerRows(b.trackers, entriesByTracker: b.entries, window: b.week, now: b.now)
        #expect(rows.count == b.trackers.count && rows.allSatisfy { $0.cells.count == 7 })
        let days = Self.kept.ledgerDays(b.trackers, entriesByTracker: b.entries, window: b.week, now: b.now)
        #expect(days.count == 7)
        #expect(days[6].future && days[6].text == "")
        #expect(days[5].today && days[5].text.hasSuffix("so far"), "\(days.map(\.text))")

        let sunday = rows[0].cells[6]
        #expect(sunday.future && sunday.text == "" && !sunday.blank && sunday.mark == .future)
        let row = { (rkey: String) -> LedgerRow in
            let uri = try b(rkey).uri
            return try #require(rows.first { $0.trackerUri == uri })
        }
        let reading = try row("reading").cells[5]
        #expect(reading.text == "1h 31m" && reading.figure == "1h 31m")
        #expect(reading.sr == ", so far" && reading.aria.hasSuffix("1h 31m, so far"), "\(reading.aria)")
        let run = try row("run")
        #expect(run.cells[0].mark == .nothing && run.cells[0].sr == "Nothing" && run.cells[0].aria == "Mon 14, Run: Nothing")
        #expect(run.cells[5].mark == .pending && run.cells[5].blank && run.cells[5].sr == "Still to come tonight")
        #expect(run.cells[1].figure == "8.0" && run.cells[1].text == "8.0 km")
        let floss = try row("floss")
        #expect(floss.cells[3].mark == .done && floss.cells[3].sr == "Done")
        #expect(floss.cells[4].mark == .notDone && floss.cells[4].sr == "Not done")
        let garden = try row("garden")
        #expect(garden.cells[2].mark == .note && garden.cells[2].sr == "A note")
        let strength = try row("strength")
        #expect(strength.cells[1].mark == .done && strength.cells[1].text == "Done, 2 rows")
        // No clock-face durations, no lower-case nothing.
        let clock = { (s: String) in s.wholeMatch(of: /[0-9]+:[0-9][0-9]/) != nil }
        #expect(rows.allSatisfy { $0.cells.allSatisfy { !clock($0.text) && !$0.aria.contains("nothing") } })
        #expect(rows.allSatisfy { r in r.id == r.trackerUri && r.cells.allSatisfy { $0.id == "\(r.trackerUri):\($0.date)" } })
        #expect(LedgerMark.allCases.map(\.rawValue) == ["figure", "done", "not-done", "note", "future", "pending", "nothing"])
    }

    @Test func noWindowNoRows() throws {
        let b = try Bench()
        #expect(Self.kept.ledgerRows(b.trackers, entriesByTracker: b.entries, window: nil, now: b.now).isEmpty)
        #expect(Self.kept.ledgerDays(b.trackers, entriesByTracker: b.entries, window: nil, now: b.now).isEmpty)
        #expect(Self.kept.weekSummary(nil, entries: [], window: b.week, now: b.now) == "")
        #expect(Self.kept.windowKeys(WeekWindow(start: b.now, end: b.now, cols: [])).isEmpty)
    }

    // MARK: - 05 §5.17: the DD1 week (Mon 12 to Sun 18 October 2026)

    /// The bench's DD1 trackers and entries, seen on the Sunday evening.
    private struct DD1 {
        let now = cal.make(2026, 9, 18, 20, 12)
        let window: WeekWindow
        var trackers: [TrackerRef] = []
        var byTracker: [String: [EntryRef]] = [:]
        let done1: TrackerRef
        let proj1: TrackerRef
        private var seq = 0

        init() {
            window = Dates(cal: cal, locale: X.enUS).weekWindow(anchor: now, now: now)
            let daily = { (target: Int) -> JSONValue in
                ["type": "reach", "basis": "value", "aggregation": "sum", "targetValue": .int(target), "cadence": ["frequency": "daily"]]
            }
            let water = Self.mk("number", "water", ["name": "Water", "inputMethod": "counter", "scale": 0, "goal": daily(8)])
            let stretch = Self.mk("number", "stretch", ["name": "Stretch", "inputMethod": "toggle", "scale": 0,
                                                       "goal": ["type": "streak", "cadence": ["frequency": "daily", "timesPerPeriod": 1]]])
            let mood = Self.mk("number", "mood", ["name": "Mood", "inputMethod": "rating", "scale": 0, "rating": ["min": 1, "max": 5]])
            let run = Self.mk("number", "run", ["name": "Run", "inputMethod": "value", "unit": "km", "scale": 1,
                                               "goal": ["type": "reach", "aggregation": "sum", "targetValue": 200, "cadence": ["frequency": "weekly"]]])
            let strength = Self.mk("dataset", "strength", ["name": "Strength", "inputMethod": "form", "fields": [["key": "lift", "type": "text"]],
                                                          "goal": ["type": "reach", "basis": "count", "aggregation": "sum", "targetValue": 3,
                                                                   "cadence": ["frequency": "weekly"]]])
            let garden = Self.mk("list", "garden", ["name": "Garden log", "inputMethod": "note"])
            let meditate = Self.mk("number", "meditate", ["name": "Meditate", "inputMethod": "toggle", "scale": 0,
                                                         "goal": ["type": "streak", "cadence": ["frequency": "daily"]]])
            let weight = Self.mk("number", "weight", ["name": "Weight", "inputMethod": "value", "unit": "kg", "scale": 1])
            let reading = Self.mk("time", "reading", ["name": "Reading", "inputMethod": "clock"])
            let game = Self.mk("game", "darts", ["name": "Darts", "inputMethod": "scorecard"])
            // A linked step whose goal is met whatever the clock says (a latest reading).
            done1 = Self.mk("number", "done", ["name": "Done", "inputMethod": "value", "scale": 0,
                                              "goal": ["type": "reach", "aggregation": "latest", "targetValue": 1]])
            proj1 = Self.mk("project", "shed", ["name": "Shed", "milestones": [["id": "a", "title": "A", "done": true],
                                                                            ["id": "b", "title": "B", "trackerUri": .string(done1.uri)],
                                                                            ["id": "c", "title": "C"]]])
            byTracker[water.uri] = ents(water, [(0, 8), (1, 7), (2, 8), (3, 6), (4, 8), (5, 8), (6, 5)])
            byTracker[stretch.uri] = ents(stretch, [(1, 1), (2, 1), (3, 1), (4, 1), (5, 1)])
            byTracker[mood.uri] = ents(mood, [(0, 3), (1, 4), (2, 2), (3, 3), (4, 4), (5, 4)])
            byTracker[run.uri] = ents(run, [(3, 80), (5, 61)])
            byTracker[strength.uri] = rows(strength, [(0, ["fields": [["key": "lift", "text": "Squat"]]]), (3, ["fields": [["key": "lift", "text": "Bench"]]])])
            byTracker[garden.uri] = rows(garden, [(1, ["value": 1, "note": "Beds"]), (3, ["value": 1, "note": "Seeds"])])
            // Thirteen days in a row up to today.
            byTracker[meditate.uri] = (0..<13).map { i in entry(meditate, ["date": .string(cal.dayKey(cal.addingDays(-i, to: now))), "value": 1]) }
            byTracker[weight.uri] = ents(weight, [(0, 718), (1, 719), (2, 717), (3, 716), (4, 716), (5, 715), (6, 714)])
            byTracker[reading.uri] = ents(reading, [(0, 2400), (2, 3300), (3, 1800), (5, 4800), (6, 3960)])
            byTracker[game.uri] = rows(game, [(2, ["result": "win"]), (4, ["result": "loss"]), (5, ["result": "draw"])])
            byTracker[done1.uri] = ents(done1, [(0, 1)])
            trackers = [water, stretch, mood, run, strength, garden, meditate, weight, reading, game, proj1]
        }

        static func mk(_ substrate: String, _ rkey: String, _ value: JSONObject) -> TrackerRef {
            X.tracker(substrate, "dd1\(rkey)", value)
        }

        func key(_ i: Int) -> String { window.cols[i].key }

        mutating func entry(_ t: TrackerRef, _ value: JSONObject) -> EntryRef {
            seq += 1
            return X.entry(t, rkey: "dd\(seq)", value)
        }

        /// The bench's `ents(t, rows)` of plain values.
        mutating func ents(_ t: TrackerRef, _ list: [(Int, Int)]) -> [EntryRef] {
            list.map { i, v in entry(t, ["date": .string(key(i)), "value": .int(v)]) }
        }

        /// The bench's `ents(t, rows)` of whole entry values.
        mutating func rows(_ t: TrackerRef, _ list: [(Int, JSONObject)]) -> [EntryRef] {
            list.map { i, v in
                var value = v
                value["date"] = .string(key(i))
                return entry(t, value)
            }
        }

        var ctx: ProjectContext {
            ProjectContext(trackers: trackers + [done1], entriesByTracker: byTracker)
        }
    }

    @Test func theWeekOfEachRowAsDD1DrawsIt() throws {
        let w = DD1()
        let rows = Self.kept.ledgerRows(w.trackers, entriesByTracker: w.byTracker, window: w.window, now: w.now, ctx: w.ctx)
        let by = Dictionary(rows.map { ($0.name, $0) }, uniquingKeysWith: { a, _ in a })
        let pins = [
            ("Water", "4 days at 8"), ("Stretch", "5-day streak"), ("Mood", "Average 3.3"), ("Run", "14.1 of 20 km"),
            ("Strength", "2 of 3"), ("Garden log", "2 notes"), ("Meditate", "13-day streak"), ("Weight", "\u{2212}0.4 kg"),
            ("Reading", "4h 31m"), ("Darts", "3 played · 1 won"), ("Shed", "2 of 3 steps"),
        ]
        for (name, want) in pins { #expect(by[name]?.week == want, "This week, \(name)") }
        #expect(try #require(by["Reading"]).cells.map(\.figure).joined(separator: "|") == "40m||55m|30m||1h 20m|1h 06m")
        let water = try #require(by["Water"])
        #expect(water.cells[6].figure == "5" && water.cells[6].sr == ", so far")
        let stretch = try #require(by["Stretch"])
        #expect(stretch.cells[0].sr == "Nothing" && stretch.cells[6].sr == "Still to come tonight")
        #expect(try #require(by["Mood"]).cells[0].figure == "3")
        #expect(try #require(by["Garden log"]).cells[1].sr == "A note")
        #expect(try #require(by["Strength"]).cells[0].sr == "Done")
    }

    @Test func withoutTheTrackersTheShedCountsOneStepAndWarns() {
        let w = DD1()
        let lines = P.Lines()
        let kept = Kept(cal: Self.cal, locale: X.enUS, log: lines.sink)
        #expect(kept.weekSummary(w.proj1, entries: [], window: w.window, now: w.now) == "1 of 3 steps")
        #expect(lines.all.count == 1 && lines.all.first?.hasPrefix("warning: kept.weekSummary:") == true, "\(lines.all)")
    }

    @Test func theSmallerRulesOfTheWeek() throws {
        var w = DD1()
        let wsum = { (t: TrackerRef, list: [EntryRef]) in Self.kept.weekSummary(t, entries: list, window: w.window, now: w.now) }
        let named = { (name: String) in try #require(w.trackers.first { $0.tracker.name == name }) }
        let garden = try named("Garden log")
        let weight = try named("Weight")
        let reading = try named("Reading")
        let water = try named("Water")
        let stretch = try named("Stretch")
        // An empty week: no notes, else nothing to say.
        #expect(wsum(garden, []) == "No notes" && wsum(weight, []) == "" && wsum(reading, []) == "")
        // A measurement: one reading, no change, a rise.
        #expect(wsum(weight, w.ents(weight, [(2, 712)])) == "71.2 kg")
        #expect(wsum(weight, w.ents(weight, [(1, 712), (3, 712)])) == "No change")
        #expect(wsum(weight, w.ents(weight, [(1, 700), (3, 712)])) == "+1.2 kg")
        // A daily target with nothing kept; a broken streak counts its days.
        #expect(wsum(water, []) == "No days at 8")
        #expect(wsum(stretch, w.ents(stretch, [(1, 1), (3, 1)])) == "2 of 7 days")
        let timeWeek = DD1.mk("time", "tw", ["name": "TW", "inputMethod": "clock",
                                             "goal": ["type": "reach", "aggregation": "sum", "targetValue": 10800, "cadence": ["frequency": "weekly"]]])
        #expect(wsum(timeWeek, w.ents(timeWeek, [(1, 3960), (2, 3600)])) == "2h 06m of 3h")
        let counter = DD1.mk("number", "cups", ["name": "Cups", "inputMethod": "counter", "unit": "cups", "scale": 0])
        #expect(wsum(counter, w.ents(counter, [(1, 2), (2, 3)])) == "5 cups")
        let coffee = try Bench()("coffee")
        #expect(wsum(coffee, w.ents(coffee, [(1, 1), (2, 3)])) == "6 of 7 days")
        let dsNoGoal = DD1.mk("dataset", "dsn", ["name": "DS", "inputMethod": "form", "fields": []])
        #expect(wsum(dsNoGoal, w.rows(dsNoGoal, [(1, [:]), (1, [:]), (3, [:])])) == "2 sessions")
        let days = Self.kept.ledgerDays(w.trackers, entriesByTracker: w.byTracker, window: w.window, now: w.now)
        #expect(days[6].text.hasSuffix("so far") && days[0].text.contains(" of "), "\(days.map(\.text))")
    }

    /// A rating's average is rounded to a tenth (half up) before it is
    /// printed: 1.15 is the double just under it, which `toFixed(1)` alone
    /// would print `1.1`. Node: `Average 1.2` both times.
    @Test func aRatingsAverageIsRoundedBeforeItIsPrinted() {
        var w = DD1()
        let fine = DD1.mk("number", "fine", ["name": "Fine", "inputMethod": "rating", "scale": 2, "rating": ["min": 1, "max": 5]])
        let one = w.ents(fine, [(2, 115)])
        let two = w.ents(fine, [(2, 110), (3, 120)])
        #expect(Self.kept.weekSummary(fine, entries: one, window: w.window, now: w.now) == "Average 1.2")
        #expect(Self.kept.weekSummary(fine, entries: two, window: w.window, now: w.now) == "Average 1.2")
    }

    // MARK: - A long history

    /// A daily habit logged every day for 3,000 days. Node: `3000-day
    /// streak` for the week and the row, and `1 of 1` on each day gone by,
    /// `1 so far` today. The days are judged over the entries grouped by day
    /// once: a scan of every entry for each day judged grows with the square
    /// of the history (393 ms for the row at 2,000 days on a release build),
    /// which the time bound catches with a wide margin.
    @Test func aLongHistoryIsJudgedInOnePass() {
        let now = Self.cal.make(2026, 9, 18, 20, 12)
        let t = X.tracker("number", "long", ["name": "Long", "inputMethod": "toggle",
                                            "goal": ["type": "streak", "cadence": ["frequency": "daily", "timesPerPeriod": 1]]])
        let entries = (0..<3000).map { i in
            X.entry(t, rkey: "e\(i)", ["date": .string(Self.cal.dayKey(Self.cal.addingDays(-i, to: now))), "value": 1])
        }
        let window = Dates(cal: Self.cal, locale: X.enUS).weekWindow(anchor: now, now: now)
        var week = ""
        var rows: [LedgerRow] = []
        var days: [LedgerDay] = []
        let took = CPUTime.measure {
            week = Self.kept.weekSummary(t, entries: entries, window: window, now: now)
            rows = Self.kept.ledgerRows([t], entriesByTracker: [t.uri: entries], window: window, now: now)
            days = Self.kept.ledgerDays([t], entriesByTracker: [t.uri: entries], window: window, now: now)
        }
        #expect(week == "3000-day streak" && rows.first?.week == "3000-day streak")
        #expect(days.map(\.text) == ["1 of 1", "1 of 1", "1 of 1", "1 of 1", "1 of 1", "1 of 1", "1 so far"])
        #expect(rows.first?.cells.map(\.mark) == Array(repeating: .done, count: 7))
        #expect(took < .seconds(2), "\(took) of CPU time")
    }

    // MARK: - The web's answers: js-kept-page-kept-<zone>.json

    @Test(arguments: ["london", "santiago"])
    func accountsAsTheWebKeepsThem(_ zoneName: String) throws {
        let fixture = try X.load("js-kept-page-kept-\(zoneName)")
        let (cal, zone, tz) = try X.zone(fixture)
        let kept = Kept(cal: cal, locale: X.enUS)
        var rows = Mismatches()
        for (a, account) in try F.rows(fixture["accounts"]).enumerated() {
            let nowMs = try F.int(account["now"])
            let now = JSCoreFixture.date(ms: nowMs)
            let span = try F.list(account["window"]).map { try F.int($0) }
            let window = WeekWindow(start: JSCoreFixture.date(ms: span[0]), end: JSCoreFixture.date(ms: span[1]), cols: [])
            let trackers = try F.list(account["trackers"]).map { try X.tracker($0) }
            let entries = try X.entriesByTracker(account["entries"])
            let dropped = Set(try F.list(account["dropped"]).map { try F.string($0) })
            let ctx = ProjectContext(trackers: trackers.filter { !dropped.contains($0.uri) }, entriesByTracker: entries)
            let around = try F.list(account["around"]).map { try F.string($0) }
            let zoned = { zone.differs(near: nowMs) || zone.differs(near: nowMs - 12 * 86_400_000) || zone.differs(near: nowMs - 24 * 86_400_000) }

            for row in try F.rows(account["perTracker"]) {
                let uri = try F.string(row["uri"])
                let t = try #require(trackers.first { $0.uri == uri })
                let es = entries[uri] ?? []
                let what = "account \(a) \(t.rkey) \(t.value)"
                rows.check(F.text(Kept.paceFor(t)), F.text(try F.num(row["pace"])), "paceFor(\(what))")
                let withCtx = String(around.map { X.mark(kept.keptOnDate(t, entries: es, date: $0, now: now, ctx: ctx)) })
                let bare = String(around.map { X.mark(kept.keptOnDate(t, entries: es, date: $0, now: now)) })
                rows.check(withCtx, try F.string(row["kept"]), "keptOnDate(\(what)) over \(around)", zoneDataDiffers: zoned())
                rows.check(bare, try F.string(row["bare"]), "keptOnDate(\(what)) with no ctx over \(around)", zoneDataDiffers: zoned())
                rows.checkText(kept.weekSummary(t, entries: es, window: window, now: now, ctx: ctx), try F.string(row["week"]), "weekSummary(\(what))")
                rows.checkText(kept.weekSummary(t, entries: es, window: window, now: now), try F.string(row["weekBare"]), "weekSummary(\(what)) with no ctx")
            }
            for (key, pair) in zip(around, try F.lists(account["keptOn"])) {
                let count = kept.keptOn(trackers, entriesByTracker: entries, date: key, now: now)
                rows.check([count.kept, count.total], try pair.map { try F.int($0) }, "account \(a): keptOn(\(key))", zoneDataDiffers: zoned())
            }
            let days = kept.ledgerDays(trackers, entriesByTracker: entries, window: window, now: now)
            let wantDays = try F.lists(account["days"])
            rows.check(days.count, wantDays.count, "account \(a): ledgerDays' count", zoneDataDiffers: zoned())
            for (day, want) in zip(days, wantDays) {
                let got: [JSONValue] = [.string(day.key), .string(day.label), .bool(day.today), .bool(day.future), .int(day.kept), .int(day.total), .string(day.text)]
                rows.check(got, want, "account \(a): ledgerDays(\(day.key))", zoneDataDiffers: zoned())
            }
            let ledger = kept.ledgerRows(trackers, entriesByTracker: entries, window: window, now: now)
            let wantRows = try F.rows(account["rows"])
            rows.check(ledger.count, wantRows.count, "account \(a): ledgerRows' count")
            for (row, want) in zip(ledger, wantRows) {
                let what = "account \(a): ledgerRows \(row.trackerUri)"
                rows.check(row.trackerUri, try F.string(want["uri"]), "\(what).uri")
                rows.checkText(row.name, try F.string(want["name"]), "\(what).name")
                rows.check(row.label, want["label"]?.stringValue, "\(what).label")
                rows.checkText(row.week, try F.string(want["week"]), "\(what).week")
                let cells = try F.lists(want["cells"])
                rows.check(row.cells.count, cells.count, "\(what): the cells' count", zoneDataDiffers: zoned())
                for (cell, w) in zip(row.cells, cells) {
                    let got: [JSONValue] = [.string(cell.date), .string(cell.mark.rawValue), .string(cell.figure), .string(cell.text), .string(cell.sr),
                                            .bool(cell.blank), .bool(cell.future), .bool(cell.today), .string(cell.aria)]
                    rows.check(got, w, "\(what) \(cell.date)", zoneDataDiffers: zoned())
                    rows.check(cell.id, "\(row.trackerUri):\(cell.date)", "\(what) \(cell.date): the id")
                }
            }
        }
        X.note("kept.js in \(zoneName)", rows)
        rows.report("kept.js over accounts in \(zoneName)", tz: tz)
    }

    // MARK: - The web's answers: js-kept-page-singles.json

    @Test func singleTrackersAsTheWebKeepsThem() throws {
        let fixture = try X.load("js-kept-page-singles")
        let now = JSCoreFixture.date(ms: try F.int(fixture["now"]))
        let window = Dates(cal: Self.cal, locale: X.enUS).weekWindow(anchor: now, now: now)
        let keys = try F.list(fixture["keys"]).map { try F.string($0) }
        var rows = Mismatches()
        for row in try F.rows(fixture["singles"]) {
            let t = try X.tracker(row["tracker"])
            let es = try F.entries(row["entries"])
            let what = "\(t.rkey) \(t.substrate?.rawValue ?? "?") \(t.value) over \(es.map(\.value))"
            rows.check(F.text(Kept.paceFor(t)), F.text(try F.num(row["pace"])), "paceFor(\(t.value))")
            rows.check(String(keys.map { X.mark(Self.kept.keptOnDate(t, entries: es, date: $0, now: now)) }), try F.string(row["kept"]), "keptOnDate(\(what))")
            rows.checkText(Self.kept.weekSummary(t, entries: es, window: window, now: now), try F.string(row["week"]), "weekSummary(\(what))")
        }
        X.note("kept.js over single trackers", rows)
        rows.report("kept.js over single trackers")
        if X.committed { #expect(try F.list(fixture["singles"]).count == 200) }
    }

    // MARK: - The figures

    @Test func theLedgersFigures() {
        #expect(Self.kept.fmtFigure(14.1, scale: 1) == "14.1" && Self.kept.fmtFigure(8, scale: 1) == "8.0")
        #expect(Self.kept.fmtFigure(1234.5, scale: 1) == "1234.5" && Self.kept.fmtFigure(1234567, scale: 0) == "1,234,567")
        #expect(Self.kept.fmtFigure(1.23456, scale: 6) == "1.235" && Self.kept.fmtFigure(nil, scale: 0) == "")
        #expect(Self.kept.fmtFigure(.infinity, scale: 1) == "" && Self.kept.fmtFigure(.nan, scale: 0) == "")
        #expect(Self.kept.fmtShort(20, scale: 1) == "20" && Self.kept.fmtShort(2.5, scale: 2) == "2.5")
        #expect(Self.kept.fmtShort(1000, scale: 0) == "1,000")
        let rating = { (labels: JSONValue, min: JSONValue?) in
            X.tracker("number", "r", ["rating": .object(min.map { ["labels": labels, "min": $0] } ?? ["labels": labels])])
        }
        #expect(Kept.ratingWordOf(rating(["Low", "Mid", "High"], nil), 2) == "Mid")
        #expect(Kept.ratingWordOf(rating(["Low", "Mid", "High"], 0), 2) == "High")
        #expect(Kept.ratingWordOf(rating(["Low", "Mid", "High"], nil), 4) == "")
        #expect(Kept.ratingWordOf(rating(["Low", "Mid", "High"], nil), 0.6) == "Low")
        #expect(Kept.ratingWordOf(rating(["Low", "Mid", "High"], 1.5), 2) == "")
        #expect(Kept.ratingWordOf(rating(["", 5, "x"], 1), 2) == "5")
    }
}
