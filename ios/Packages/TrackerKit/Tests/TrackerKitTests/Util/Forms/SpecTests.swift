// docs/ios/port/05-utils-trackers.md §5.4 (`utils/spec.js`): a tracker as
// lines, the lines back as a tracker, the goal grammar and every error's
// sentence. `draftFromSpec`, `buildFields` and `specReadBack` over a paste are
// the form models' (05 §2.2).

import Foundation
import Testing
@testable import TrackerKit

@Suite struct SpecTests {
    let cal = JSCalendar(timeZone: TimeZone(identifier: "Europe/London")!)
    let viewer = UnitsViewer(system: .metric, did: "did:plc:me")

    static let run: JSONObject = [
        "name": "Run", "inputMethod": "value", "unit": "km", "scale": 1, "color": "brick", "visibility": "public",
        "presets": [["label": "Easy", "value": 30, "op": "set"], ["value": 50, "op": "add"]],
        "entry": ["min": 0, "max": 1000, "step": 5],
        "goal": ["type": "reach", "basis": "value", "aggregation": "sum", "direction": "increase", "targetValue": 200,
                 "cadence": ["frequency": "weekly"]],
        "share": ["enabled": true, "trigger": "cadence", "every": 3, "includeStreak": false],
    ]
    static let strength: JSONObject = [
        "name": "Strength", "inputMethod": "form", "description": "Lifts\nand more",
        "fields": [
            ["key": "lift", "label": "Lift", "type": "text"],
            ["key": "reps", "label": "Reps", "type": "number", "scale": 0],
            ["key": "weight", "label": "Weight", "type": "number", "unit": "kg", "scale": 1, "required": true],
            ["key": "feel", "label": "Feel", "type": "rating", "min": 1, "max": 10],
            ["key": "where", "label": "Where", "type": "choice", "vocabulary": ["Gym", "Home"]],
        ],
        "rollups": [["key": "volume", "label": "Volume", "expr": "reps * weight"]],
        "goal": ["type": "reach", "basis": "field", "key": "weight", "aggregation": "latest", "targetValue": 1000],
        "engagement": "mutuals",
    ]
    static let posts: JSONObject = [
        "name": "Posts", "inputMethod": "counter", "scale": 0,
        "connection": [
            "collection": "app.bsky.feed.post", "metric": "distinct", "field": "langs", "dateField": "indexedAt",
            "filters": [["path": "embed.$type", "op": "eq", "equals": "app.bsky.embed.external"],
                        ["path": "reply", "op": "absent"]],
        ],
    ]
    static let reading: JSONObject = [
        "name": "Reading", "inputMethod": "clock", "categories": ["Fiction", "Papers"],
        "goal": ["type": "limit", "targetValue": 8100, "cadence": ["frequency": "daily"]],
    ]

    func tracker(_ substrate: Substrate, _ value: JSONObject, space: String? = nil) -> TrackerRef {
        RepoRecord(uri: "at://did:plc:me/\(substrate.collection.nsid)/x", rkey: "x", collection: substrate.collection.nsid,
                   space: space, value: value)
    }

    func spec(_ substrate: Substrate, _ value: JSONObject, space: String? = nil) -> String {
        Spec.serialize(tracker(substrate, value, space: space), cal: cal)
    }

    func parse(_ text: String) -> SpecParse { Spec.parse(text, cal: cal) }

    // MARK: Writing

    @Test func aTrackerAsLines() {
        #expect(spec(.number, Self.run) == """
        name: Run
        substrate: number
        input: value
        unit: km
        label: brick
        decimals: 1
        bounds: min 0 · max 100 · step 0.5
        preset: Easy = 3
        preset: 5 = +5
        goal: reach 20 sum
        visibility: public
        share: every 3 logs, name only
        """)
        #expect(spec(.dataset, Self.strength) == """
        name: Strength
        about: Lifts and more
        substrate: dataset
        input: form
        column: Lift - text
        column: Reps - number
        column: Weight - number kg (1 dp) required
        column: Feel - rating [1-10]
        column: Where - choice [Gym | Home]
        rollup: Volume = reps * weight
        goal: reach field weight 100 latest
        visibility: unlisted
        engagement: mutuals
        """)
        #expect(spec(.number, Self.posts, space: "at://did:plc:me/space/app.ethogram.personal/self") == """
        name: Posts
        substrate: number
        input: counter
        goal: none
        connection: app.bsky.feed.post unique langs
        dates: indexedAt
        filter: embed.$type is app.bsky.embed.external
        filter: reply is empty
        saved in: personal
        visibility: unlisted
        """)
        #expect(spec(.time, Self.reading) == """
        name: Reading
        substrate: time
        input: clock
        category: Fiction
        category: Papers
        goal: limit 2h 15m daily
        visibility: unlisted
        """)
    }

    @Test func itemsForAList() {
        let items = Spec.items(tracker(.time, Self.reading), cal: cal)
        #expect(items == [
            SpecItem(key: "name-0", label: "name", value: "Reading"),
            SpecItem(key: "substrate-1", label: "substrate", value: "time"),
            SpecItem(key: "input-2", label: "input", value: "clock"),
            SpecItem(key: "category-3", label: "category", value: "Fiction"),
            SpecItem(key: "category-4", label: "category", value: "Papers"),
            SpecItem(key: "goal-5", label: "goal", value: "limit 2h 15m daily"),
            SpecItem(key: "visibility-6", label: "visibility", value: "unlisted"),
        ])
    }

    // MARK: Round trips

    @Test func readBackAsItWas() {
        let run = parse(spec(.number, Self.run))
        #expect(run.ok)
        #expect(run.errors.isEmpty)
        #expect(run.value.name == "Run")
        #expect(run.value.description == "")
        #expect(run.value.substrate == .number)
        #expect(run.value.inputMethod == "value")
        #expect(run.value.visibility == .public)
        #expect(run.value.engagement == nil)
        #expect(run.value.goal?.raw == ["type": "reach", "aggregation": "sum", "targetValue": 200])
        #expect(run.value.share?.raw == ["enabled": true, "trigger": "cadence", "every": 3, "includeStreak": false])
        #expect(run.value.color == "brick")
        #expect(run.value.config.raw == [
            "unit": "km", "color": "brick", "scale": 1, "entry": ["min": 0, "max": 1000, "step": 5],
            "presets": [["value": 30, "label": "Easy"], ["value": 50, "label": "5", "op": "add"]],
        ])

        let strength = parse(spec(.dataset, Self.strength)).value
        #expect(strength.goal?.raw == ["type": "reach", "basis": "field", "key": "weight", "aggregation": "latest",
                                       "targetValue": 1000])
        #expect(strength.engagement == .mutuals)
        #expect(strength.visibility == .unlisted)
        #expect(strength.share == nil)
        #expect(strength.color == "")

        let posts = parse(spec(.number, Self.posts)).value
        #expect(posts.goal == nil)
        #expect(posts.config.raw["connection"] == Self.posts["connection"])

        let reading = parse(spec(.time, Self.reading)).value
        #expect(reading.goal?.raw == ["type": "limit", "targetValue": 8100, "direction": "decrease",
                                      "cadence": ["frequency": "daily"]])
        #expect(reading.config.raw == ["categories": ["Fiction", "Papers"]])
    }

    /// What a goal keeps and loses on the way through (I-109).
    @Test func aGoalsRoundTrip() throws {
        let entries = [("2026-11-20", 100), ("2026-12-14", 50), ("2026-12-16", 30)].map { day, value in
            RepoRecord(uri: "at://did:plc:me/app.ethogram.entry/\(day)", rkey: day,
                       collection: TrackerCollection.entry.nsid, value: ["date": .string(day), "value": .int(value)])
        }
        let now = cal.make(2026, 11, 17, 12)
        let engine = GoalEngine(cal: cal, viewer: viewer)
        let rows: [(JSONObject, line: String, back: JSONObject, same: Bool, before: Double, after: Double)] = [
            (["aggregation": "sum", "targetValue": 200, "period": "week", "scope": "current"],
             "reach 20 sum per week", ["aggregation": "sum", "period": "week", "targetValue": 200], false, 8, 18),
            (["aggregation": "sum", "targetValue": 1000, "period": "month", "scope": "current"],
             "reach 100 sum per month", ["aggregation": "sum", "period": "month", "targetValue": 1000], false, 8, 18),
            (["aggregation": "mean", "targetValue": 80, "period": "week", "scope": "current"], "reach 8 mean per week",
             ["aggregation": "mean", "targetValue": 80, "period": "week", "scope": "current"], true, 4, 4),
            (["aggregation": "mean", "targetValue": 80, "period": "week", "scope": "overall"],
             "reach 8 mean per week overall",
             ["aggregation": "mean", "targetValue": 80, "period": "week", "scope": "overall"], true, 6, 6),
            (["aggregation": "sum", "targetValue": 200, "scope": "current"], "reach 20 sum",
             ["aggregation": "sum", "targetValue": 200], true, 18, 18),
            (["aggregation": "sum", "targetValue": 240, "countFrom": "start", "startDate": "2026-12-01T12:00:00.000Z",
              "deadline": "2026-12-31T12:00:00.000Z",
              "checkpoints": [["value": 120, "date": "2026-12-15T12:00:00.000Z"]]],
             "reach 24 sum by 2026-12-31",
             ["aggregation": "sum", "deadline": "2026-12-31T00:00:00.000Z", "targetValue": 240], false, 8, 18),
        ]
        // What the first and the last say before and after: `buildsOverTime`,
        // `countFromDay` and the Goal row.
        func facts(_ t: TrackerRef) -> [String] {
            ["\(GoalPace.buildsOverTime(t))", engine.countFromDay(t.goal, tracker: t),
             TrackerPage.goalRowWords(t, now: now, cal: cal, locale: Locale(identifier: "en_US"), viewer: viewer) ?? "nil"]
        }
        let changed: [String: [[String]]] = [
            "reach 20 sum per week": [["false", "", "20 km a week"], ["true", "", "20 km in all"]],
            "reach 24 sum by 2026-12-31": [["true", "2026-12-01", "24 km from Dec 1 to Dec 31"], ["true", "", "24 km in all by Dec 31"]],
        ]
        for row in rows {
            var stored = row.0, back = row.back
            stored["type"] = "reach"
            back["type"] = "reach"
            var t = tracker(.number, ["name": "Run", "inputMethod": "value", "unit": "km", "scale": 1,
                                      "createdAt": "2026-11-01T10:00:00.000Z", "goal": .object(stored)])
            let text = Spec.serialize(t, cal: cal)
            #expect(text.split(separator: "\n").contains("goal: \(row.line)"), "\(text)")
            let read = try #require(parse(text).value.goal)
            #expect(read.raw == back)
            #expect(TrackerSettings.goalEquals(Goal(raw: stored), read) == row.same, "\(row.line)")
            #expect(engine.deriveGoalStatus(t, entries: entries, now: now).current == row.before)
            let was = facts(t)
            t.value["goal"] = .object(read.raw)
            #expect(engine.deriveGoalStatus(t, entries: entries, now: now).current == row.after)
            if let words = changed[row.line] { #expect([was, facts(t)] == words) }
        }
    }

    // MARK: Goals

    @Test func theGoalGrammar() {
        let head = "substrate: number\ndecimals: 1\ncolumn: Weight - number kg (2 dp)\ngoal: "
        let rows: [(String, JSONObject?, [String])] = [
            // The duration rewrite runs on every goal: "5 h" of "2.5 h" is
            // 18000 seconds, and only the 9 of "7-9 h" takes the h.
            ("reach 2.5 h", ["type": "reach", "targetValue": 22], []),
            ("reach 5 m", ["type": "reach", "targetValue": 3000], []),
            ("reach 30s", ["type": "reach", "targetValue": 300], []),
            ("range 7-9 h", ["type": "range", "min": 70, "max": 324_000], []),
            ("reach 1h30", ["type": "reach", "targetValue": 54_000], []),
            ("reach 8 mean", ["type": "reach", "aggregation": "mean", "targetValue": 80, "scope": "current"], []),
            ("limit 3 weekly", ["type": "limit", "targetValue": 30, "direction": "decrease",
                                "cadence": ["frequency": "weekly"]], []),
            ("streak weekly x3 80%", ["type": "streak",
                                      "cadence": ["frequency": "weekly", "timesPerPeriod": 3, "rate": 80]], []),
            ("reach count 10", ["type": "reach", "basis": "count", "targetValue": 10], []),
            ("range field weight 60-70", ["type": "range", "basis": "field", "key": "weight", "min": 6000, "max": 7000], []),
            ("reach 5 by 2026-10-31", ["type": "reach", "deadline": "2026-10-31T00:00:00.000Z", "targetValue": 50], []),
            ("reach 5 by 2026-10-31T10:00:00Z", ["type": "reach", "deadline": "2026-10-31T10:00:00Z", "targetValue": 50], []),
            ("open", nil, []),
            ("none", nil, []),
            ("reach", ["type": "reach", "targetValue": 0], ["Goal: reach needs a number."]),
            ("limit daily", ["type": "limit", "targetValue": 0, "direction": "decrease", "cadence": ["frequency": "daily"]],
             ["Goal: a limit needs a number."]),
        ]
        for (text, goal, errors) in rows {
            let p = parse(head + text)
            #expect(p.value.goal?.raw == goal, "\(text)")
            #expect(p.errors == errors, "\(text)")
        }
        #expect(parse("substrate: number\ngoal: reach 2h 15m per 14d overall from 3 down mean").value.goal?.raw == [
            "type": "reach", "period": "rolling", "rollingWindowDays": 14, "scope": "overall", "startValue": 3,
            "direction": "decrease", "aggregation": "mean", "targetValue": 8100,
        ])
        #expect(parse("substrate: time\ngoal: reach 10 h sum per week").value.goal?.raw
            == ["type": "reach", "aggregation": "sum", "period": "week", "targetValue": 36_000])
        #expect(parse("input: value\ngoal: reach 5 by soon").errors.count == 1)
    }

    // MARK: The other lines

    @Test func bounds() {
        func entry(_ b: String) -> JSONValue? {
            parse("substrate: number\ndecimals: 2\nbounds: \(b)").value.config.raw["entry"]
        }
        #expect(entry("min 1 · max 10 · step 0.5") == ["min": 100, "max": 1000, "step": 50])
        #expect(entry("min 1, max 2") == ["min": 100, "max": 200])
        #expect(entry("MAX 4") == ["max": 400])
        #expect(entry("min x") == nil)
    }

    @Test func columns() {
        let rows: [(String, JSONObject)] = [
            ("Weight: number kg", ["key": "weight", "label": "Weight", "type": "number", "unit": "kg", "scale": 0]),
            ("Weight", ["key": "weight", "label": "Weight", "type": "number", "scale": 0]),
            ("Mood — rating [0 – 10]", ["key": "mood", "label": "Mood", "type": "rating", "min": 0, "max": 10]),
            ("Kind – choice [a, b | c]", ["key": "kind", "label": "Kind", "type": "choice", "vocabulary": ["a", "b", "c"]]),
            ("Time - duration min (1 dp)", ["key": "time", "label": "Time", "type": "duration", "unit": "min", "scale": 1]),
            ("Done - toggle required", ["key": "done", "label": "Done", "type": "toggle", "required": true]),
            ("A - number kg lbs", ["key": "a", "label": "A", "type": "number", "unit": "kg", "scale": 0]),
        ]
        for (text, field) in rows {
            let p = parse("column: \(text)\ncolumn: \(text)")
            var second = field
            second["key"] = .string((field["key"]?.stringValue ?? "") + "_2")
            #expect(p.value.config.raw["fields"] == [.object(field), .object(second)], "\(text)")
            #expect(p.errors.isEmpty)
        }
        #expect(parse("column: !!! - text\ncolumn: !!! - text").value.config.raw["fields"] == [
            ["key": "f1", "label": "!!!", "type": "text"], ["key": "f2", "label": "!!!", "type": "text"],
        ])
        // The old em dash still reads.
        for line in ["column: Weight - number kg (1 dp) required", "column: Weight — number kg"] {
            #expect(parse(line).value.config.fields?.first?.unit == "kg")
        }
    }

    @Test func filters() {
        let rows: [(String, JSONObject)] = [
            ("a.b is not x y", ["path": "a.b", "op": "neq", "equals": "x y"]),
            ("reply is empty", ["path": "reply", "op": "absent"]),
            ("langs contains en", ["path": "langs", "op": "contains", "equals": "en"]),
            ("x exists", ["path": "x", "op": "exists"]),
            ("path value here", ["path": "path", "op": "eq", "equals": "value here"]),
            ("text is", ["path": "text", "op": "eq", "equals": ""]),
            (" is x", ["path": "is", "op": "eq", "equals": "x"]),
        ]
        for (text, filter) in rows {
            let connection = parse("substrate: number\nconnection: a.b.c\nfilter: \(text)").value.config.raw["connection"]
            #expect(connection?.objectValue?["filters"] == [.object(filter)], "\(text)")
        }
    }

    @Test func shares() {
        let rows: [(String, JSONObject)] = [
            ("off", ["enabled": false]),
            ("on goal", ["enabled": true, "trigger": "goal", "every": 1]),
            ("every 400 logs", ["enabled": true, "trigger": "cadence", "every": 365]),
            ("on streak, name only", ["enabled": true, "trigger": "streak", "every": 1, "includeStreak": false]),
            ("just the name", ["enabled": true, "trigger": "cadence", "every": 1, "includeStreak": false]),
            ("weird", ["enabled": true, "trigger": "cadence", "every": 1]),
        ]
        for (text, share) in rows {
            #expect(parse("substrate: number\nshare: \(text)").value.share?.raw == share, "\(text)")
        }
    }

    @Test func listsLabelsPresetsAndTotals() {
        let lists = parse("""
        categories: a, b
        c
        choices: x,y
        vocabulary: z
        substrate: list
        label: Grey
        colour: moss
        engagement: default
        """)
        #expect(lists.errors == ["Skipped \"c\": every line is a key, a colon, then a value."])
        #expect(lists.value == SpecValue(substrate: .list, config: TrackerValue(raw: [
            "categories": ["a", "b"], "vocabulary": ["x", "y", "z"],
        ])))
        // `label:` wins over `colour:`, whatever their order.
        #expect(parse("substrate: list\nlabel: plum\ncolour: moss").value.color == "plum")
        #expect(parse("substrate: list\ncolour: moss\nlabel: plum").value.color == "plum")
        let moss = parse("substrate: list\ncolour: MOSS")
        #expect(moss.ok)
        #expect(moss.value.color == "moss")
        #expect(moss.value.config.raw == ["color": "moss"])
        // A colour of the writer's own (D-36), as labelOf reads one: the
        // web's parseSpec, label by label.
        let hexes: [(String, String, [String])] = [
            ("#3e6ca0", "#3E6CA0", []), ("#ABC", "#AABBCC", []), (" #c2267a ", "#C2267A", []), ("Slate", "slate", []),
            ("#3E6CA", "", ["Label: \"#3E6CA\" is not one of the colours."]),
            ("3e6ca0", "", ["Label: \"3e6ca0\" is not one of the colours."]),
            ("#GGGGGG", "", ["Label: \"#GGGGGG\" is not one of the colours."]),
        ]
        for (said, color, errors) in hexes {
            let p = parse("name: X\nsubstrate: number\ninput: value\nlabel: \(said)")
            #expect(p.value.color == color && p.errors == errors, "\(said)")
        }
        #expect(spec(.number, ["name": "X", "inputMethod": "value", "color": "#3e6ca0"]).contains("label: #3E6CA0"))

        let totals = parse("input: note\nrollup: Total = a + b\nrollup: = a\nrollup: bad\npreset: = 5\npreset: Big = +2.5")
        #expect(totals.errors == ["Rollup \"bad\": write it as a name, =, then a sum of columns."])
        #expect(totals.value.substrate == .list)
        #expect(totals.value.config.raw["presets"] == [["value": 5], ["value": 3, "label": "Big", "op": "add"]])
        #expect(totals.value.config.raw["rollups"] == [
            ["key": "total", "expr": "a + b", "label": "Total"], ["key": "r2", "expr": "a"],
        ])
    }

    @Test func everyProblemIsASentence() {
        let p = parse("""
        nonsense
        what: ever
        input: frob
        label: teal
        goal: zoom 4
        rating: high
        preset: oops
        visibility: secret
        connection: notanid frob
        column: X - wibble
        """)
        #expect(p.errors == [
            "Skipped \"nonsense\": every line is a key, a colon, then a value.",
            "Unknown line \"what\".",
            "Input: \"frob\" is not an input this app knows.",
            "Label: \"teal\" is not one of the colours.",
            "Rating: write it as low-high, like 1-5.",
            "Preset \"oops\": write it as a name, =, then a number.",
            "Column \"X\" has a type this can't read, so it is a number.",
            "Connection: \"notanid\" doesn't look like a collection id, like app.bsky.feed.post.",
            "Connection: \"frob\" is not a way to count. Use count, unique or sum.",
            "Goal: \"zoom\" is not a kind of goal. Use streak, reach, range or limit.",
            "Visibility: \"secret\" should be public or unlisted.",
        ])
        #expect(p.errors.allSatisfy { !$0.contains("—") && $0.first?.isUppercase == true })
        let none = parse("")
        #expect(!none.ok)
        #expect(none.errors.first?.hasPrefix("No kind of tracker") == true)
    }

    @Test func howMuchWasUnderstood() {
        #expect(Spec.verdict("a: b\n# c\n\nd: e", errors: ["x"])
            == SpecVerdict(total: 2, understood: 1, text: "1 of 2 lines understood"))
        #expect(Spec.verdict("").text == "Nothing pasted yet")
    }

    // MARK: Measures (D-24)

    @Test func aMeasuredTrackerIsWrittenInItsBaseUnit() {
        #expect(spec(.number, [
            "name": "Run", "inputMethod": "value", "dimension": "distance", "unit": "m", "scale": 3, "unitOverride": "mi",
            "presets": [["id": "p1", "value": 5_000_000, "op": "set"]],
            "goal": ["type": "reach", "aggregation": "sum", "targetValue": 20_000_000, "period": "week", "scope": "current"],
        ]) == """
        name: Run
        substrate: number
        input: value
        unit: m
        measures: distance
        unit pin: mi
        decimals: 3
        preset: 5000 = 5000
        goal: reach 20000 sum per week
        visibility: unlisted
        """)
        #expect(spec(.dataset, [
            "name": "Strength", "inputMethod": "form",
            "fields": [["key": "exercise", "label": "Exercise", "type": "text"],
                       ["key": "weight", "label": "Weight", "type": "number", "unit": "g", "scale": 1, "dimension": "mass",
                        "unitOverride": "lb"]],
        ]) == """
        name: Strength
        substrate: dataset
        input: form
        column: Exercise - text
        column: Weight - number g (1 dp) measures mass pin lb
        goal: none
        visibility: unlisted
        """)
    }

    @Test func readingAMeasure() {
        let first = parse("name: Run\ninput: value\nmeasures: distance\npreset: Easy = 5000\ngoal: reach 20000 sum per week")
        #expect(first.ok && first.errors.isEmpty)
        #expect(first.value.config.raw == ["unit": "m", "dimension": "distance", "scale": 3,
                                           "presets": [["value": 5_000_000, "label": "Easy"]]])
        #expect(first.value.goal?.raw == ["type": "reach", "aggregation": "sum", "period": "week", "targetValue": 20_000_000])
        let word = parse("name: Run\ninput: value\nmeasures: Distance")
        #expect(word.errors.isEmpty)
        #expect(word.value.config.raw == ["unit": "m", "dimension": "distance", "scale": 3])

        let measures = "Use distance, mass, volume, length, elevation, temperature or speed."
        let refused: [(String, String)] = [
            ("input: value\nmeasures: furlongs", "Measures: \"furlongs\" is not something this app measures. \(measures)"),
            ("substrate: time\nmeasures: distance", "Measures: a time tracker doesn't measure; its columns can."),
            ("input: counter\nmeasures: distance", "Measures: only an amount (input: value) measures."),
            ("input: value\nunit pin: mi", "Unit pin: only a tracker that measures can pin a unit."),
            ("input: value\nmeasures: distance\nunit: km",
             "Unit: a tracker that measures distance keeps its figures in m, so \"km\" was left out."),
            ("input: value\nmeasures: distance\nunit pin: kg", "Unit pin: \"kg\" is not a unit of distance."),
            ("input: value\nconnection: app.bsky.feed.post count\nmeasures: distance",
             "Measures: a tracker that counts another app's records doesn't measure."),
        ]
        for (text, error) in refused {
            let p = parse("name: X\n\(text)")
            #expect(p.ok, "\(text)")
            #expect(p.errors == [error], "\(text)")
        }
        #expect(parse("name: X\ninput: value\nmeasures: furlongs").value.config.raw["dimension"] == nil)
    }

    @Test func readingAColumnsMeasure() {
        let measures = "Use distance, mass, volume, length, elevation, temperature or speed."
        let rows: [(String, String?, JSONObject)] = [
            ("Notes - text measures distance", "Column \"Notes\" is a text, and only a number column measures.",
             ["key": "notes", "label": "Notes", "type": "text"]),
            ("Run - number measures furlongs", "Column \"Run\": \"furlongs\" is not something this app measures. \(measures)",
             ["key": "run", "label": "Run", "type": "number", "scale": 0]),
            ("Run - number measures distance pin kg", "Column \"Run\": \"kg\" is not a unit of distance.",
             ["key": "run", "label": "Run", "type": "number", "scale": 3, "dimension": "distance", "unit": "m"]),
            ("Run - number pin kg", "Column \"Run\": only a column that measures can pin a unit.",
             ["key": "run", "label": "Run", "type": "number", "scale": 0]),
            ("Weight - number g (1 dp) measures mass pin lb", nil,
             ["key": "weight", "label": "Weight", "type": "number", "unit": "g", "scale": 1, "dimension": "mass",
              "unitOverride": "lb"]),
            // Free text gives way to the base unit, silently for a column.
            ("Weight - number kg measures mass", nil,
             ["key": "weight", "label": "Weight", "type": "number", "unit": "g", "scale": 1, "dimension": "mass"]),
        ]
        for (text, error, field) in rows {
            let p = parse("name: X\nsubstrate: dataset\ncolumn: \(text)")
            #expect(p.ok)
            #expect(p.errors == (error.map { [$0] } ?? []), "\(text)")
            #expect(p.value.config.raw["fields"] == [.object(field)], "\(text)")
        }
    }
}
