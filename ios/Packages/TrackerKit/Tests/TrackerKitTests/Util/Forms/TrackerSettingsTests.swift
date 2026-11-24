import Foundation
import Testing
@testable import TrackerKit

/// `TrackerSettings` (05 §2.4): the readers a tracker's settings print, with
/// 05 §5.6's vectors (check-tracker-models' "tracker settings" group over
/// its fixture, and the generated ones), check-tracker-form's goal periods,
/// and the web's answers for drawn trackers, entries, goals and moments
/// (`js-readers-late-settings.json`, `js-readers-late-trackers.json`).
/// `goalScaleOf` and the unit of `goalMeasure` are held to the same vectors
/// as `GoalText`'s copy of them (04 §2.10.5).
@Suite struct TrackerSettingsTests {
    private typealias F = JSAnalyticsFixture
    private typealias X = JSReadersLateFixture
    private typealias P = JSProjectsFixture
    private typealias G = JSGoalsFixture
    private static let cal = X.london
    private static let settings = TrackerSettings(cal: cal, locale: X.enUS)

    /// check-tracker-models' account and its NOW.
    private struct Bench {
        let trackers: [TrackerRef]
        let entries: [String: [EntryRef]]
        let now: Date

        init() throws {
            (trackers, entries, now) = try P.models()
        }

        func callAsFunction(_ rkey: String) throws -> TrackerRef {
            try #require(trackers.first { $0.rkey == rkey }, "no tracker \(rkey)")
        }

        func entries(of t: TrackerRef) -> [EntryRef] {
            entries[t.uri] ?? []
        }
    }

    private static func tracker(_ substrate: Substrate, _ value: JSONObject, rkey: String = "t", space: String? = nil) -> TrackerRef {
        let collection = substrate.collection.nsid
        return RepoRecord(uri: buildAtUri(did: X.did, collection: collection, rkey: rkey), rkey: rkey, collection: collection,
                          space: space, value: value)
    }

    private static func goal(_ raw: JSONObject) -> Goal {
        Goal(raw: raw)
    }

    // MARK: - 05 §5.6: check-tracker-models' "tracker settings"

    /// The bench's goal variants (its `variants`, from index 3).
    private static let variants: [JSONObject] = [
        ["type": "reach", "targetValue": 200, "aggregation": "sum", "period": "week", "scope": "current"],
        ["type": "reach", "targetValue": 200, "aggregation": "sum", "period": "week", "scope": "current", "direction": "increase",
         "basis": "value", "cadence": ["frequency": "weekly"]],
        ["scope": "current", "period": "week", "aggregation": "sum", "targetValue": 200, "type": "reach"],
        ["type": "reach", "targetValue": 201, "aggregation": "sum", "period": "week", "scope": "current"],
    ]

    @Test func goalEqualsIgnoresWhatTheEngineIgnores() {
        let g = Self.variants.map(Self.goal)
        #expect(TrackerSettings.goalEquals(g[0], g[1]))
        #expect(TrackerSettings.goalEquals(g[0], g[2]))
        #expect(!TrackerSettings.goalEquals(g[0], g[3]))
        // No goal, {} and a goal with no type are all no goal; a typed one is not.
        #expect(TrackerSettings.goalEquals(nil, Self.goal([:])))
        #expect(TrackerSettings.goalEquals(nil, Self.goal(["type": .null])))
        #expect(!TrackerSettings.goalEquals(nil, g[0]))
        // A scope with no period is no scope; one with a period is.
        #expect(TrackerSettings.goalEquals(Self.goal(["type": "reach", "scope": "overall"]), Self.goal(["type": "reach"])))
        #expect(!TrackerSettings.goalEquals(Self.goal(["type": "reach", "scope": "overall", "period": "week"]),
                                            Self.goal(["type": "reach", "period": "week"])))
        // A cadence is ignored on a reach or a range, not on a streak; a null value is a difference.
        #expect(TrackerSettings.goalEquals(Self.goal(["type": "range", "min": 2, "cadence": ["frequency": "daily"]]),
                                           Self.goal(["type": "range", "min": 2])))
        #expect(!TrackerSettings.goalEquals(Self.goal(["type": "streak", "cadence": ["frequency": "daily"]]), Self.goal(["type": "streak"])))
        #expect(!TrackerSettings.goalEquals(Self.goal(["type": "reach", "deadline": .null]), Self.goal(["type": "reach"])))
        // Two spellings of é are two keys' values, as in the JS.
        #expect(!TrackerSettings.goalEquals(Self.goal(["type": "reach", "key": "\u{E9}"]), Self.goal(["type": "reach", "key": "e\u{301}"])))
    }

    @Test func theStableTextOfAValue() {
        #expect(TrackerSettings.stableKey(nil, absent: "null") == "null")
        #expect(TrackerSettings.stableKey(nil, absent: "undefined") == "undefined")
        #expect(TrackerSettings.stableKey(.null, absent: "undefined") == "null")
        #expect(TrackerSettings.stableKey(["b": 1, "a": ["x", .null, true], "c": 2.5, "B": "q\"r"], absent: "null")
            == #"{B:"q\"r",a:["x",null,true],b:1,c:2.5}"#)
        // Keys by UTF-16 code unit: "10" before "2", "Z" before "a".
        #expect(TrackerSettings.stableKey(["2": 1, "10": 1, "a": 1, "Z": 1], absent: "null") == "{10:1,2:1,Z:1,a:1}")
    }

    @Test func fieldTypeWordInSentenceCase() {
        #expect(TrackerSettings.fieldTypeWord(["type": "toggle"]) == "Yes or no")
        #expect(TrackerSettings.fieldTypeWord(["type": "text"]) == "Text")
        #expect(TrackerSettings.fieldTypeWord(nil) == "Number")
        #expect(TrackerSettings.fieldTypeWord(["type": "hologram"]) == "Number")
    }

    @Test func rollupDetailReadsInNamesAndSigns() throws {
        let b = try Bench()
        let strength = try b("strength")
        let rollup = try #require(strength.value["rollups"]?.arrayValue?.first?.objectValue)
        let fields = (strength.value["fields"]?.arrayValue ?? []).compactMap(\.objectValue)
        #expect(TrackerSettings.rollupDetail(rollup, fields: fields) == "Reps \u{D7} Weight")
        #expect(TrackerSettings.rollupDetail(["expr": "reps * weight"], fields: [["key": "reps", "label": "Reps"], ["key": "weight", "label": "Weight"]])
            == "Reps \u{D7} Weight")
        // Digits are looked up as a key too (no match, kept); `/` is a division sign.
        #expect(TrackerSettings.rollupDetail(["expr": " w / 100 "], fields: [["key": "w", "label": "Kg"]]) == "Kg \u{F7} 100")
        #expect(TrackerSettings.rollupDetail(nil) == "")
    }

    /// The JS turns `*` and `/` into signs over the whole text once the
    /// names are in, so a field's name's own are turned too (the JS's
    /// answers, TZ=Europe/London).
    @Test func rollupDetailTurnsTheSignsInANameToo() {
        #expect(TrackerSettings.rollupDetail(["expr": "speed * time"],
                                             fields: [["key": "speed", "label": "Speed (km/h)"], ["key": "time", "label": "Time"]])
            == "Speed (km\u{F7}h) \u{D7} Time")
        #expect(TrackerSettings.rollupDetail(["expr": "a / b"], fields: [["key": "a", "label": "Sets*Reps"], ["key": "b", "label": "B"]])
            == "Sets\u{D7}Reps \u{F7} B")
        #expect(TrackerSettings.rollupDetail(["expr": "dist / time"],
                                             fields: [["key": "dist", "label": "Distance (km/h)"], ["key": "time", "label": "Sets*Reps"]])
            == "Distance (km\u{F7}h) \u{F7} Sets\u{D7}Reps")
        #expect(TrackerSettings.rollupDetail(["expr": "a * b"], fields: [["key": "a", "label": "kg/rep"]]) == "kg\u{F7}rep \u{D7} b")
        #expect(TrackerSettings.rollupDetail(["expr": "a * b"],
                                             fields: [["key": "a", "label": "Sets*Reps"], ["key": "b", "label": "Pace (min/km)"]])
            == "Sets\u{D7}Reps \u{D7} Pace (min\u{F7}km)")
        // The trim runs last, over a name's own spaces too.
        #expect(TrackerSettings.rollupDetail(["expr": " a "], fields: [["key": "a", "label": " /x/ "]]) == "\u{F7}x\u{F7}")
    }

    @Test func anUnlistedTrackerIsOffYourProfile() throws {
        let b = try Bench()
        var garden = try b("garden")
        garden.value["visibility"] = "unlisted"
        #expect(Self.settings.settingsSummary(garden, entries: []).hasSuffix("nothing logged yet \u{B7} off your profile"))
        let inSpace = RepoRecord(uri: "at://x", rkey: "x", collection: TrackerCollection.number.nsid, space: "at://x",
                                 value: ["visibility": "public"])
        #expect(TrackerSettings.visibilityWords(inSpace) == "a private space")
        // A space URI alone is not read: only `space`.
        let byURI = RepoRecord(uri: "at://did:plc:x/space/\(trackerNS).personal/self/did:plc:x/\(trackerNS).number/a", rkey: "a",
                               collection: TrackerCollection.number.nsid, value: ["visibility": "public"])
        #expect(TrackerSettings.visibilityWords(byURI) == "public")
        #expect(TrackerSettings.visibilityWords(nil) == "off your profile")
    }

    @Test func lockNoteCountsWhatFixesIt() {
        #expect(Self.settings.lockNote(71) == "Fixed once you log: 71 entries already use it. Duplicate the tracker to start fresh.")
        #expect(Self.settings.lockNote(1).contains("1 entry already"))
    }

    @Test func uncategorisedSessionsAreCountedApart() throws {
        let b = try Bench()
        let reading = try b("reading")
        let cr = Self.settings.categoryRows(reading, entries: b.entries(of: reading), now: b.now)
        #expect(cr.uncategorised == 1)
        #expect(cr.uncategorisedSeconds == 3960)
        #expect(cr.weekTotal == 7560)
        #expect(cr.rows.map(\.label) == (reading.value["categories"]?.arrayValue ?? []).compactMap(\.stringValue))
    }

    @Test func configLineCountsAMetLinkedStep() throws {
        let b = try Bench()
        let kitchen = try b("kitchen")
        let ctx = ProjectContext(trackers: b.trackers, entriesByTracker: b.entries)
        let cl = Self.settings.configLine(kitchen, entries: [], substrate: .project, method: nil, ctx: ctx, now: b.now)
        let water = try b("water")
        let waterMet = GoalEngine(cal: Self.cal).deriveGoalStatus(water, entries: b.entries(of: water), now: b.now).met == true
        #expect(cl.status == ["\(waterMet ? 3 : 2) of 4 done"])
        #expect(cl.config == ["Project"])
        let run = try b("run")
        #expect(Self.settings.configLine(run, entries: b.entries(of: run), substrate: .number, method: .value, now: b.now)
            == ConfigLine(config: ["Number", "Value", "km"], status: []))
        let reading = try b("reading")
        #expect(Self.settings.configLine(reading, entries: [], substrate: .time, method: .clock, now: b.now).config
            == ["Time", "Clock", "3 categories"])
        // Without the trackers the linked step reads as not done, and says so once.
        let lines = P.Lines()
        let quiet = TrackerSettings(cal: Self.cal, locale: X.enUS, log: lines.sink)
        _ = quiet.configLine(kitchen, substrate: .project, method: nil, now: b.now)
        _ = quiet.configLine(kitchen, substrate: .project, method: nil, now: b.now)
        #expect(lines.all.count == 1)
        #expect(lines.all.first?.contains("trackerSettings.configLine") == true)
    }

    // MARK: - 05 §5.6: generated

    @Test func pluralGroupsTheCount() {
        #expect(Self.settings.plural(1, "entry", "entries") == "1 entry")
        #expect(Self.settings.plural(1200, "entry", "entries") == "1,200 entries")
        #expect(Self.settings.plural(0, "day", "days") == "0 days")
    }

    @Test func theLineUnderAField() {
        #expect(TrackerSettings.fieldDetail(["type": "number", "unit": "kg", "scale": 1, "step": 5, "required": true])
            == "kg \u{B7} step 0.1 \u{B7} required")
        #expect(TrackerSettings.fieldDetail(["type": "choice", "vocabulary": ["a", "b"]]) == "a \u{B7} b")
        #expect(TrackerSettings.fieldDetail(["type": "rating", "min": 1, "max": 10]) == "1 to 10")
        #expect(TrackerSettings.fieldDetail(["type": "rating"]) == "1 to 5")
        #expect(TrackerSettings.fieldDetail(["type": "choice"]) == "no choices yet")
        #expect(TrackerSettings.fieldDetail(["key": "reps"]) == "reps")
        #expect(TrackerSettings.fieldDetail(nil) == "")
    }

    @Test func theFirstEntryDay() {
        let entries = [["date": "2026-06-02"], ["date": "2026-07-01"]].map { value in
            RepoRecord(uri: "at://e/\(value["date"]?.stringValue ?? "")", rkey: "e", collection: TrackerCollection.entry.nsid, value: value)
        }
        #expect(Self.settings.firstEntryDay(entries) == "Jun 2")
        #expect(TrackerSettings(cal: Self.cal, locale: Locale(identifier: "en_GB")).firstEntryDay(entries) == "2 Jun")
        #expect(Self.settings.firstEntryDay([]) == nil)
    }

    @Test func theSummaryOfANumberTracker() {
        let run = Self.tracker(.number, ["inputMethod": "value", "unit": "km", "visibility": "public"])
        let entries = (0..<71).map { k in
            RepoRecord(uri: "at://e/\(k)", rkey: "e\(k)", collection: TrackerCollection.entry.nsid,
                       value: ["date": .string(Self.cal.dayKey(Self.cal.addingDays(k, to: Self.cal.make(2026, 5, 2))))])
        }
        #expect(Self.settings.settingsSummary(run, entries: entries) == "Number \u{B7} km \u{B7} 71 entries since Jun 2 \u{B7} public")
    }

    @Test func theScaleAGoalIsWrittenIn() {
        #expect(TrackerSettings.goalScaleOf(TrackerValue(raw: ["scale": 2]), Self.goal(["type": "reach"])) == 2)
        #expect(TrackerSettings.goalScaleOf(TrackerValue(raw: ["fields": [["key": "w", "scale": 1]]]), Self.goal(["basis": "field", "key": "w"])) == 1)
        #expect(TrackerSettings.goalScaleOf(TrackerValue(raw: ["scale": 2]), Self.goal(["basis": "count"])) == 0)
    }

    /// GoalTextTests' own vectors of its copy, through this one.
    @Test func goalScaleOfAndTheUnitAgreeWithGoalText() {
        let strength = Self.tracker(.dataset, ["scale": 3, "unit": "x", "fields": [["key": "weight", "unit": "kg", "scale": 1], ["key": "reps"]]])
        let goals: [Goal?] = [
            Self.goal(["basis": "field", "key": "weight"]), Self.goal(["basis": "field", "key": "gone"]), Self.goal(["basis": "count"]),
            Self.goal(["basis": "rollup", "key": "volume"]), Self.goal(["basis": "field"]), nil, Self.goal(["basis": "field", "key": "reps"]),
        ]
        let scales = goals.map { TrackerSettings.goalScaleOf(strength.tracker, $0) }
        #expect(scales == [1, 0, 0, 0, 3, 3, 0])
        #expect(scales == goals.map { GoalText.goalScaleOf(strength.tracker, $0) })
        let units = goals.map { TrackerSettings.goalMeasure(strength, goal: $0).unit }
        #expect(units == ["kg", "", "rows", "", "", "rows", ""])
        #expect(units == goals.map { GoalText.goalUnit(strength, $0) })
        for (substrate, unit) in [(Substrate.time, ""), (.list, "items"), (.game, "games"), (.number, "km"), (.project, "km")] {
            let t = Self.tracker(substrate, ["unit": "km"])
            #expect(TrackerSettings.goalMeasure(t).unit == unit)
            #expect(GoalText.goalUnit(t, nil) == unit)
        }
    }

    /// A dataset goal whose `key` is none, `null` or a number binds no field
    /// or rollup here, as `GoalEngine` reads it (00 C-52; no writer makes a
    /// keyless field). The JS's `===` binds the first one whose key is the
    /// same: it answers `[2026-10-18 = 2.5]` in `kg` for the first case,
    /// `[2026-10-18 = 2.5]` in `kg` for `null`, `[2026-10-18 = 6]` for the
    /// rollup and `[2026-10-18 = 4]` in `kg` for the number key
    /// (TZ=Europe/London). Pinned, so a change to either reading is seen.
    @Test func aGoalWithAKeyThatIsNoTextBindsNothing() {
        func entry(_ cells: [JSONValue]) -> EntryRef {
            RepoRecord(uri: "at://e/a", rkey: "a", collection: TrackerCollection.entry.nsid,
                       value: ["date": "2026-10-18", "fields": .array(cells)])
        }
        let cases: [(fields: JSONValue, rollups: JSONValue?, cell: JSONValue, goal: JSONObject)] = [
            ([["type": "number", "unit": "kg", "scale": 1]], nil, ["value": 25], ["basis": "field"]),
            ([["key": .null, "type": "number", "unit": "kg", "scale": 1]], nil, ["key": .null, "value": 25], ["basis": "field", "key": .null]),
            ([["key": "f0"]], [["expr": "f0 * 2"]], ["key": "f0", "value": 3], ["basis": "rollup"]),
            ([["key": 3, "unit": "kg"]], nil, ["key": 3, "value": 4], ["basis": "field", "key": 3]),
        ]
        for c in cases {
            var value: JSONObject = ["fields": c.fields]
            if let rollups = c.rollups { value["rollups"] = rollups }
            let t = Self.tracker(.dataset, value)
            let measure = TrackerSettings.goalMeasure(t, entries: [entry([c.cell])], goal: Self.goal(c.goal))
            #expect(measure.points.isEmpty, "\(c.goal)")
            #expect(measure.unit == "", "\(c.goal)")
            // GoalText's copy of the unit reads it the same way.
            #expect(GoalText.goalUnit(t, Self.goal(c.goal)) == "", "\(c.goal)")
        }
    }

    /// js-goals-words.json and js-goals-accounts.json, the rows GoalTextTests
    /// holds its copy to, through this one.
    @Test func goalScaleOfAndTheUnitOverGoalTextsFixtures() throws {
        var m = Mismatches()
        let words = try G.load("js-goals-words")
        for (index, row) in try F.rows(words["trackers"]).enumerated() {
            let tracker = G.tracker(try F.string(row["s"]), try F.object(row["v"]))
            let own = tracker.tracker.goal
            m.check(TrackerSettings.goalScaleOf(tracker.tracker, own), try F.int(row["scaleOf"]), "words trackers[\(index)] goalScaleOf")
            m.checkText(TrackerSettings.goalMeasure(tracker, goal: own).unit, try F.string(row["unit"]), "words trackers[\(index)] unit")
            m.check(TrackerSettings.goalScaleOf(tracker.tracker, own), GoalText.goalScaleOf(tracker.tracker, own), "words trackers[\(index)] as GoalText")
        }
        for (index, row) in try F.rows(words["given"]).enumerated() {
            let tracker = G.tracker(try F.string(row["s"]), try F.object(row["v"]))
            let goal = row["g"]?.objectValue.map(Goal.init(raw:))
            m.check(TrackerSettings.goalScaleOf(tracker.tracker, goal), try F.int(row["scaleOf"]), "words given[\(index)] goalScaleOf")
            m.checkText(TrackerSettings.goalMeasure(tracker, goal: goal).unit, try F.string(row["unit"]), "words given[\(index)] unit")
            m.checkText(TrackerSettings.goalMeasure(tracker, goal: goal).unit, GoalText.goalUnit(tracker, goal), "words given[\(index)] as GoalText")
        }
        let answers = try G.load("js-goals-accounts")
        let models = try G.other("models-fixture")
        let accounts: [(String, [TrackerRef], JSONObject)] = [
            ("models", try G.account(models["trackers"], models["entriesByTracker"]).trackers, try F.object(answers["models"])),
        ]
        for (account, trackers, answer) in accounts {
            let byURI = try F.object(answer["trackers"])
            for tracker in trackers {
                let want = try F.object(byURI[tracker.uri])
                let own = tracker.tracker.goal
                m.check(TrackerSettings.goalScaleOf(tracker.tracker, own), try F.int(want["scaleOf"]), "\(account) \(tracker.rkey) goalScaleOf")
                m.checkText(TrackerSettings.goalMeasure(tracker, goal: own).unit, try F.string(want["unit"]), "\(account) \(tracker.rkey) unit")
            }
        }
        m.report("goalScaleOf and goalMeasure's unit over GoalText's fixtures")
        #expect(m.checked > 300, "the GoalText fixtures have lost rows (\(m.checked) checked)")
    }

    // MARK: - check-tracker-form: the goal periods

    @Test func theBucketAGoalIsReadIn() {
        #expect(TrackerSettings.goalPeriod(Self.goal(["type": "reach", "aggregation": "latest", "cadence": ["frequency": "daily"]])) == "day")
        #expect(TrackerSettings.goalPeriod(Self.goal(["type": "reach", "aggregation": "sum", "period": "week"])) == "week")
        #expect(TrackerSettings.goalPeriod(nil) == "week")
        #expect(TrackerSettings.goalPeriod(Self.goal(["type": "streak"])) == "day")
        #expect(TrackerSettings.goalPeriod(Self.goal(["type": "limit", "cadence": ["frequency": "monthly"]])) == "month")
        #expect(TrackerSettings.goalPeriod(Self.goal(["type": "reach", "period": "rolling"])) == "week")
        #expect(TrackerSettings.goalPeriod(Self.goal(["type": "reach", "period": "year"])) == "year")
    }

    /// check-tracker-form's "the period under way is never a miss": entries
    /// `k` days back from today (the bench's real clock; here `now`).
    @Test func thePeriodUnderWayIsNeverAMiss() throws {
        let now = Self.cal.make(2026, 9, 18, 15)
        func daysAgo(_ k: Int) -> String { Self.cal.dayKey(Self.cal.addingDays(-k, to: now)) }
        func entry(_ k: Int, _ value: Int) -> EntryRef {
            RepoRecord(uri: "at://me/\(trackerNS).entry/e\(k)", rkey: "e\(k)", collection: TrackerCollection.entry.nsid,
                       value: ["date": .string(daysAgo(k)), "value": .int(value), "trackerKind": "number"])
        }
        func water(_ goal: JSONObject, createdAt: Date) -> TrackerRef {
            Self.tracker(.number, ["name": "Water", "inputMethod": "counter", "unit": "glasses", "scale": 0,
                                   "createdAt": .string(ISOTime.string(createdAt)), "goal": .object(goal)], rkey: "water")
        }
        let latest: JSONObject = ["type": "reach", "aggregation": "latest", "direction": "increase", "targetValue": 8, "cadence": ["frequency": "daily"]]
        let limit: JSONObject = ["type": "limit", "targetValue": 2, "direction": "decrease", "cadence": ["frequency": "daily"]]
        let sixtyDays = now.addingTimeInterval(-60 * 86400)
        let week = [8, 8, 6, 8, 7, 8].enumerated().map { entry($0.offset + 1, $0.element) } + [entry(0, 5)]

        let p = Self.settings.goalPeriods(water(latest, createdAt: sixtyDays), entries: week, goal: Self.goal(latest), now: now)
        #expect(p.period == "day" && p.of == 4 && p.met == 3 && !p.current, "5 of 8 today is still under way")
        #expect(!p.bars.contains { $0.key == daysAgo(0) }, "today is left out while it is short")

        let done = Array(week.dropLast()) + [entry(0, 9)]
        let q = Self.settings.goalPeriods(water(latest, createdAt: sixtyDays), entries: done, goal: Self.goal(latest), now: now)
        #expect(q.current && q.of == 4 && q.met == 3 && q.bars[3].met, "a day already met counts")

        let r = Self.settings.goalPeriods(water(limit, createdAt: sixtyDays), entries: [entry(0, 1), entry(1, 3)], goal: Self.goal(limit), now: now)
        #expect(!r.current && !r.bars.contains { $0.key == daysAgo(0) }, "a limit under it so far is not yet met")

        let y = Self.settings.goalPeriods(water(latest, createdAt: now.addingTimeInterval(-86400)), entries: [entry(1, 8), entry(0, 3)],
                                          goal: Self.goal(latest), now: now)
        #expect(y.of == 1 && y.met == 1, "days before the tracker existed are not read")

        let imported = Self.settings.goalPeriods(water(latest, createdAt: now), entries: [entry(3, 8), entry(2, 8)], goal: Self.goal(latest), now: now)
        #expect(imported.of == 3, "imported history older than the record counts from its first day")
    }

    // MARK: - The web's answers

    @Test func everyRowOfTheWordsFixture() throws {
        let fixture = try X.load("js-readers-late-settings")
        let s = Self.settings
        var m = Mismatches()
        for row in try F.rows(fixture["plurals"]) {
            let n = try F.int(row["n"])
            m.checkText(s.plural(n, try F.string(row["one"]), try F.string(row["many"])), try F.string(row["result"]), "plural(\(n))")
        }
        for row in try F.rows(fixture["locks"]) {
            m.checkText(s.lockNote(try F.int(row["n"])), try F.string(row["result"]), "lockNote(\(String(describing: row["n"])))")
        }
        for (index, row) in try F.rows(fixture["fields"]).enumerated() {
            let f = row["f"]?.objectValue
            m.checkText(TrackerSettings.fieldTypeWord(f), try F.string(row["type"]), "fields[\(index)] fieldTypeWord \(String(describing: f))")
            m.checkText(TrackerSettings.fieldDetail(f), try F.string(row["detail"]), "fields[\(index)] fieldDetail \(String(describing: f))")
        }
        for (index, row) in try F.rows(fixture["rollups"]).enumerated() {
            let fields = try F.list(row["fields"]).compactMap(\.objectValue)
            m.checkText(TrackerSettings.rollupDetail(row["rollup"]?.objectValue, fields: fields), try F.string(row["result"]),
                        "rollups[\(index)] \(String(describing: row["rollup"]))")
        }
        let variants = try F.list(fixture["variants"]).map { $0.objectValue.map(Goal.init(raw:)) }
        for pair in try F.lists(fixture["pairs"]) {
            let (i, j) = (try F.int(pair[0]), try F.int(pair[1]))
            m.check(TrackerSettings.goalEquals(variants[i], variants[j]), try F.bool(pair[2]), "goalEquals(variants[\(i)], variants[\(j)])")
        }
        for (index, row) in try F.rows(fixture["goals"]).enumerated() {
            let a = row["a"]?.objectValue.map(Goal.init(raw:))
            let b = row["b"]?.objectValue.map(Goal.init(raw:))
            m.check(TrackerSettings.goalEquals(a, b), try F.bool(row["result"]), "goals[\(index)] \(String(describing: row["a"])) and \(String(describing: row["b"]))")
        }
        for (index, row) in try F.rows(fixture["periods"]).enumerated() {
            let goal = row["goal"]?.objectValue.map(Goal.init(raw:))
            m.checkText(TrackerSettings.goalPeriod(goal), try F.string(row["result"]), "periods[\(index)] \(String(describing: row["goal"]))")
        }
        for (index, row) in try F.rows(fixture["scales"]).enumerated() {
            let v = TrackerValue(raw: try F.object(row["v"]))
            let goal = row["goal"]?.objectValue.map(Goal.init(raw:))
            // The JS hands on the stored `scale || 0` as it is (`"2"`, `-1`, `7`),
            // and every reader clamps it (§2.0.1's open question 2).
            m.check(TrackerSettings.goalScaleOf(v, goal), Scale.clamp(row["result"]), "scales[\(index)] \(v.raw) \(String(describing: goal?.raw))")
            m.check(TrackerSettings.goalScaleOf(v, goal), GoalText.goalScaleOf(v, goal), "scales[\(index)] as GoalText")
        }
        for row in try F.rows(fixture["form"]) {
            let name = try F.string(row["name"])
            let tracker = try X.tracker(row["tracker"])
            let goal = row["goal"]?.objectValue.map(Goal.init(raw:))
            let p = s.goalPeriods(tracker, entries: try X.entries(row["entries"]), goal: goal, now: try X.instant(row["now"]))
            m.check(try Self.bars(p.bars), try F.lists(row["bars"]).map(Self.bar), "form \(name) bars")
            m.check([p.met, p.of], [try F.int(row["met"]), try F.int(row["of"])], "form \(name) met and of")
            m.checkText(p.period, try F.string(row["period"]), "form \(name) period")
            m.check(p.current, try F.bool(row["current"]), "form \(name) current")
        }
        m.report("trackerSettings.js's words and goals")
        if X.committed { #expect(m.checked > 1000, "the words fixture has lost rows (\(m.checked) checked)") }
    }

    @Test func everyTrackerOfTheTrackersFixture() throws {
        let fixture = try X.load("js-readers-late-trackers")
        let samples = try F.list(fixture["samples"]).map { try #require(try F.num($0)) }
        let s = Self.settings
        var m = Mismatches()
        for row in try F.rows(fixture["trackers"]) {
            let name = try F.string(row["name"])
            let tracker = try X.tracker(row["tracker"])
            let entries = try X.entries(row["entries"])
            let goal = row["goal"]?.objectValue.map(Goal.init(raw:))
            let now = try X.instant(row["now"])

            m.checkText(s.settingsSummary(tracker, entries: entries), try F.string(row["summary"]), "\(name) settingsSummary")
            m.checkText(s.firstEntryDay(entries), row["first"]?.stringValue, "\(name) firstEntryDay")
            m.checkText(TrackerSettings.visibilityWords(tracker), try F.string(row["visibility"]), "\(name) visibilityWords")
            m.check(TrackerSettings.goalScaleOf(tracker.tracker, goal), Scale.clamp(row["scaleOf"]), "\(name) goalScaleOf")

            let measure = TrackerSettings.goalMeasure(tracker, entries: entries, goal: goal)
            let wantMeasure = try F.object(row["measure"])
            if let points = wantMeasure["points"], !points.isNull {
                m.check(F.pairs(measure.points), try F.pairs(points), "\(name) goalMeasure points")
            } else {
                m.check(measure.points, entries.map(\.dayValue), "\(name) goalMeasure points (the entries)")
            }
            m.check(measure.points.count, try F.int(wantMeasure["count"]), "\(name) goalMeasure count")
            // A number tracker's stored `scale || 0` as it is, which every reader clamps.
            m.check(measure.scale, Scale.clamp(wantMeasure["scale"]), "\(name) goalMeasure scale")
            m.checkText(measure.unit, try F.string(wantMeasure["unit"]), "\(name) goalMeasure unit")
            m.check(samples.map { measure.fmt.text($0, locale: X.enUS) }, try F.list(wantMeasure["texts"]).map { try F.string($0) },
                    "\(name) goalMeasure fmt")

            let p = s.goalPeriods(tracker, entries: entries, goal: goal, n: try F.int(row["n"]), now: now)
            let want = try F.object(row["periods"])
            m.check(try Self.bars(p.bars), try F.lists(want["bars"]).map(Self.bar), "\(name) goalPeriods bars")
            m.check(F.text(p.target), try X.spelled(want["target"]), "\(name) goalPeriods target")
            m.checkText(p.unit, try F.string(want["unit"]), "\(name) goalPeriods unit")
            m.check(samples.map { p.fmt.text($0, locale: X.enUS) }, try F.list(want["texts"]).map { try F.string($0) }, "\(name) goalPeriods fmt")
            m.check([p.met, p.of], [try F.int(want["met"]), try F.int(want["of"])], "\(name) goalPeriods met and of")
            m.checkText(p.period, try F.string(want["period"]), "\(name) goalPeriods period")
            m.checkText(p.periodWord, try F.string(want["periodWord"]), "\(name) goalPeriods periodWord")
            m.check(p.current, try F.bool(want["current"]), "\(name) goalPeriods current")

            let cats = s.categoryRows(tracker, entries: entries, now: now)
            let wantCats = try F.object(row["categories"])
            m.check(cats.rows.map { "\($0.label)|\($0.sessions)|\(F.text($0.seconds))|\(F.text($0.pct))" },
                    try F.lists(wantCats["rows"]).map { "\(try F.string($0[0]))|\(try F.int($0[1]))|\(try X.spelled($0[2]))|\(try X.spelled($0[3]))" },
                    "\(name) categoryRows rows")
            m.check([F.text(cats.weekTotal), String(cats.uncategorised), F.text(cats.uncategorisedSeconds)],
                    [try X.spelled(wantCats["weekTotal"]), String(try F.int(wantCats["uncategorised"])), try X.spelled(wantCats["uncategorisedSeconds"])],
                    "\(name) categoryRows totals")

            let substrate = row["substrate"]?.stringValue.flatMap(Substrate.init(rawValue:))
            let method = row["method"]?.stringValue.flatMap(InputMethod.init(rawValue:))
            let config = s.configLine(tracker, entries: entries, substrate: substrate, method: method, ctx: try X.context(row["ctx"]), now: now)
            let wantConfig = try F.object(row["config"])
            m.check(config.config, try F.list(wantConfig["config"]).map { try F.string($0) }, "\(name) configLine config")
            m.check(config.status, try F.list(wantConfig["status"]).map { try F.string($0) }, "\(name) configLine status")
        }
        m.report("trackerSettings.js over generated trackers")
        if X.committed { #expect(m.checked > 2000, "the trackers fixture has lost rows (\(m.checked) checked)") }
    }

    private static func bars(_ bars: [GoalPeriodBar]) throws -> [String] {
        bars.map { "\($0.key)|\($0.label)|\(F.text($0.value))|\($0.met)" }
    }

    private static func bar(_ row: [JSONValue]) throws -> String {
        "\(try F.string(row[0]))|\(try F.string(row[1]))|\(try X.spelled(row[2]))|\(try F.bool(row[3]))"
    }
}
