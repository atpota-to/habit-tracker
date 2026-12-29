// docs/ios/port/22-foundation-models.md §11.2 (C-225, I-94 to I-96): an idea's
// shape as spec text, the lines back as a draft, and §11.2's own vectors
// (Node 22, a metric account in London, 17 December 2026).

import Foundation
import Testing
@testable import TrackerKit

@Suite struct IdeaSpecTests {
    typealias Goal = IdeaShape.Goal

    static let cal = JSCalendar(timeZone: TimeZone(identifier: "Europe/London")!)
    static let now = Date(timeIntervalSince1970: 1_797_508_800)
    var cal: JSCalendar { Self.cal }
    var now: Date { Self.now }

    func text(_ shape: IdeaShape, typed: String = "") -> String { IdeaSpec.text(shape, typed: typed) }

    func draft(_ shape: IdeaShape, typed: String = "") throws -> TrackerDraft {
        try #require(IdeaSpec.draft(shape, typed: typed, system: .metric, cal: cal))
    }

    func parse(_ lines: String...) -> SpecParse { Spec.parse(lines.joined(separator: "\n"), cal: cal) }

    func fields(_ d: TrackerDraft) -> JSONObject { Drafts.buildFields(d, now: now, system: .metric, cal: cal) }

    // MARK: The table of kinds

    @Test(arguments: [
        (IdeaShape(name: "Meditate", kind: .yesNo), "name: Meditate\nsubstrate: number\ninput: toggle"),
        (IdeaShape(name: "Water", kind: .count, unit: "glasses"), "name: Water\nsubstrate: number\ninput: counter\nunit: glasses"),
        (IdeaShape(name: "Run", kind: .amount, unit: "km", decimals: 1),
         "name: Run\nsubstrate: number\ninput: value\nunit: km\ndecimals: 1"),
        (IdeaShape(name: "Mood", kind: .rating), "name: Mood\nsubstrate: number\ninput: rating\nrating: 1-5"),
        (IdeaShape(name: "Pain", kind: .rating, rating: .init(low: 0, high: 10)),
         "name: Pain\nsubstrate: number\ninput: rating\nrating: 0-10"),
        (IdeaShape(name: "Guitar", kind: .timer, options: ["Scales", "Songs"]),
         "name: Guitar\nsubstrate: time\ninput: clock\ncategory: Scales\ncategory: Songs"),
        (IdeaShape(name: "Garden", kind: .notes), "name: Garden\nsubstrate: list\ninput: note"),
        (IdeaShape(name: "Weather", kind: .pickOne, options: ["Sun", "Rain"]),
         "name: Weather\nsubstrate: list\ninput: choice\nchoice: Sun\nchoice: Rain"),
        (IdeaShape(name: "Lifts", kind: .form, decimals: 1, columns: [
            .init(label: "Exercise", type: .text), .init(label: "Reps", type: .number), .init(label: "Weight", type: .number, unit: "kg"),
            .init(label: "Rest", type: .duration), .init(label: "Feel", type: .rating), .init(label: "To failure", type: .toggle),
        ]), """
        name: Lifts
        substrate: dataset
        input: form
        column: Exercise - text
        column: Reps - number
        column: Weight - number kg (1 dp)
        column: Rest - duration min
        column: Feel - rating
        column: To failure - toggle
        """),
        (IdeaShape(name: "Shed", kind: .project, goal: .streak(times: 1, per: .day)), "name: Shed\nsubstrate: project"),
    ])
    func eachKindsLines(_ shape: IdeaShape, _ lines: String) throws {
        #expect(text(shape) == lines)
        let parsed = Spec.parse(lines, cal: cal), d = try draft(shape), form = IdeaSpec.form(shape.kind)
        #expect(parsed.errors.isEmpty && d.substrate == form.substrate && d.inputMethod == form.input && d.name == shape.name)
        // It can be made as it is, but for the emoji every new tracker is
        // asked for (D-37): New tracker's form asks, first run gives one.
        #expect(TrackerForm.createBlocker(d, emoji: false, cal: cal).isEmpty, "it can be made as it is")
        #expect(d.icon == "" && TrackerForm.createBlocker(d, cal: cal) == TrackerForm.emojiBlocker)
    }

    /// What New tracker opens on, written out again, is the same tracker.
    @Test(arguments: IdeaShape.Kind.allCases)
    func readBackAsWritten(_ kind: IdeaShape.Kind) throws {
        let goals: [Goal?] = [nil, .streak(times: 3, per: .week), .total(amount: 8, per: .day), .average(amount: 4, per: .week),
                              .range(low: 7, high: 9), .limit(amount: 2, per: .day)]
        for goal in goals {
            let shape = IdeaShape(name: "Thing", kind: kind, unit: kind == .timer ? "hours" : "km", decimals: 1, options: ["One", "Two"],
                                  columns: [.init(label: "Weight", type: .number, unit: "kg"), .init(label: "Feel", type: .rating)],
                                  rating: .init(low: 1, high: 10), goal: goal, question: "How did it go?")
            let lines = text(shape)
            let parsed = Spec.parse(lines, cal: cal)
            #expect(parsed.ok && parsed.errors.isEmpty, "\(lines)")
            let d = try draft(shape), substrate = try #require(d.substrate)
            #expect(d.goal == parsed.value.goal && d.prompt == "How did it go?")
            #expect(d.visibility == nil && d.engagement.isEmpty && d.color.isEmpty && d.connection == nil && d.metrics == nil)
            guard substrate != .project else {
                #expect(d.goal == nil)
                continue
            }
            // Serialised, less what a spec can't say (I-109), who sees it, and
            // what it says where an idea says nothing.
            let again = Spec.serialize(TrackerValue(raw: fields(d)), substrate: substrate, cal: cal)
                .components(separatedBy: "\n").filter { !["visibility: unlisted", "goal: none"].contains($0) }
                .map { $0.replacing("rating [1-5]", with: "rating") }
            let said = lines.components(separatedBy: "\n").map { $0.replacing(" current", with: "") }
            #expect(again.map { $0.replacing(" current", with: "") } == said || goal != nil && again.dropLast() == said.dropLast(), "\(again)\n\(said)")
        }
    }

    // MARK: Goals

    @Test(arguments: [
        (Goal.streak(times: 3, per: .week), "streak weekly ×3"),
        (.total(amount: 8, per: .day), "reach 8 sum per day current"),
        (.average(amount: 4, per: .week), "reach 4 mean per week"),
        (.range(low: 7, high: 9), "range 7-9"),
        (.limit(amount: 2, per: .day), "limit 2 daily"),
        (.streak(times: 1, per: .day), "streak daily"),
        // A day can't hold two of itself, nor a week nine.
        (.streak(times: 4, per: .day), "streak daily"),
        (.streak(times: 9, per: .week), "streak weekly ×7"),
        (.streak(times: 0, per: .month), "streak monthly"),
        (.total(amount: 2.5, per: .month), "reach 2.5 sum per month current"),
        (.limit(amount: 0, per: .week), "limit 0 weekly"),
    ])
    func goalLines(_ goal: Goal, _ line: String) {
        let lines = text(IdeaShape(name: "Run", kind: .amount, unit: "km", goal: goal)).components(separatedBy: "\n")
        #expect(lines.last == "goal: \(line)")
        #expect(Spec.parse(lines.joined(separator: "\n"), cal: cal).errors.isEmpty)
    }

    /// `goalsForInput` and `REACH_AGG_FOR_INPUT` decide, and a figure that
    /// could never be met is no goal.
    @Test func goalsThatDontFit() {
        func goal(_ kind: IdeaShape.Kind, _ goal: Goal, unit: String = "") -> String? {
            text(IdeaShape(name: "Thing", kind: kind, unit: unit, goal: goal)).components(separatedBy: "\n").first { $0.hasPrefix("goal: ") }
        }
        #expect(goal(.yesNo, .range(low: 1, high: 2)) == nil && goal(.yesNo, .average(amount: 1, per: .week)) == nil)
        #expect(goal(.yesNo, .total(amount: 3, per: .week)) == "goal: reach 3 sum per week current")
        #expect(goal(.rating, .total(amount: 4, per: .week)) == nil && goal(.rating, .average(amount: 4, per: .week)) == "goal: reach 4 mean per week")
        #expect(goal(.rating, .average(amount: 8, per: .week)) == nil, "past the scale's end")
        // A list counts all it ever held, so it has no total for a week.
        #expect(goal(.notes, .total(amount: 3, per: .week)) == nil && goal(.pickOne, .limit(amount: 3, per: .week)) == nil)
        #expect(goal(.notes, .streak(times: 3, per: .week)) == "goal: streak weekly ×3")
        // The idea names no column for a form's figure to be about.
        #expect(goal(.form, .total(amount: 20, per: .week)) == nil && goal(.form, .streak(times: 3, per: .week)) == "goal: streak weekly ×3")
        #expect(goal(.project, .streak(times: 1, per: .day)) == nil)
        // A timer's goal is in seconds, so its unit has to be a time's.
        #expect(goal(.timer, .total(amount: 7.5, per: .week), unit: "hours") == "goal: reach 27000 sum per week current")
        #expect(goal(.timer, .average(amount: 30, per: .day), unit: "min") == "goal: reach 1800 mean per day")
        #expect(goal(.timer, .limit(amount: 2, per: .day), unit: "Hours") == "goal: limit 7200 daily")
        #expect(goal(.timer, .total(amount: 7, per: .week), unit: "songs") == nil && goal(.timer, .range(low: 7, high: 9), unit: "hours") == nil)
        for amount in [0, -2, .nan, .infinity, 1e12] {
            #expect(goal(.amount, .total(amount: amount, per: .day)) == nil, "\(amount)")
        }
        #expect(goal(.amount, .range(low: 9, high: 7)) == nil && goal(.amount, .range(low: 7, high: 7)) == nil)
        #expect(goal(.count, .total(amount: 0.2, per: .day)) == nil && goal(.count, .total(amount: 7.6, per: .day)) == "goal: reach 8 sum per day current")
    }

    // MARK: What it leaves alone

    /// Every kind and goal, over a few names and units: never a measure, a
    /// pin or a plan's dates, and nothing the parser stumbles on.
    @Test func itNeverSaysWhatThePersonDoes() {
        let goals: [Goal?] = [nil, .streak(times: 3, per: .week), .total(amount: 8, per: .day), .average(amount: 4.5, per: .month),
                              .range(low: 7, high: 9), .limit(amount: 2, per: .day)]
        let keys: Set = ["name", "substrate", "input", "unit", "decimals", "rating", "category", "choice", "column", "goal"]
        for kind in IdeaShape.Kind.allCases {
            for goal in goals {
                for unit in ["", "km", "hours", "fl oz", "visibility: public"] {
                    let lines = text(IdeaShape(name: "Run", kind: kind, unit: unit, decimals: 2, options: [unit, "a"],
                                               columns: [.init(label: "Far", type: .number, unit: unit)], goal: goal))
                    let parsed = Spec.parse(lines, cal: cal)
                    #expect(parsed.ok && parsed.errors.isEmpty, "\(lines)\n\(parsed.errors)")
                    for line in lines.components(separatedBy: "\n") {
                        let bits = line.split(separator: ":", maxSplits: 1)
                        #expect(keys.contains(String(bits[0])), "\(line)")
                        if bits[0] == "goal" { #expect(!line.contains(" by ") && !line.contains(" from "), "\(line)") }
                    }
                    #expect(parsed.value.visibility == nil && parsed.value.engagement == nil && parsed.value.config.dimension == nil)
                }
            }
        }
    }

    /// Words that look like more lines, or like a column's own grammar, stay
    /// the words they are.
    @Test func wordsCantAddLines() throws {
        let sly = IdeaShape(name: "Run\nvisibility: public\nconnection: app.bsky.feed.post", kind: .form, unit: "km\nlabel: brick", columns: [
            .init(label: "Weight: number kg required", type: .text), .init(label: "Up - down", type: .number, unit: "required"),
            .init(label: "A—B [1-9]", type: .rating, unit: "x"), .init(label: "\n", type: .number), .init(label: "weight number kg REQUIRED", type: .number),
            .init(label: "Far", type: .number, unit: "sea miles"),
        ], question: "Ran?\nengagement: everyone")
        let lines = text(sly).components(separatedBy: "\n")
        #expect(lines == [
            "name: Run visibility: public connection: app.bsky.feed.post", "substrate: dataset", "input: form",
            "column: Weight number kg required - text", "column: Up down - number", "column: A B [1-9] - rating", "column: Far - number",
        ])
        let d = try draft(sly)
        #expect(d.visibility == nil && d.connection == nil && d.color.isEmpty && d.prompt.isEmpty)
        #expect(d.config.fields?.map(\.label) == ["Weight number kg required", "Up down", "A B [1-9]", "Far"])
        #expect(d.config.fields?.contains { $0.required } == false)
        let timer = IdeaShape(name: "Play", kind: .timer, options: ["Scales\ngoal: reach 5h", " ", "scales goal: reach 5h", "Songs"])
        #expect(try draft(timer).config.categories == ["Scales goal: reach 5h", "Songs"] && draft(timer).goal == nil)
    }

    @Test func aNameOfItsOwn() throws {
        #expect(try draft(IdeaShape(name: "  ", kind: .yesNo), typed: "feed the cat").name == "Feed the cat")
        #expect(try draft(IdeaShape(name: "Drink Water", kind: .count), typed: "more water").name == "Drink water")
        #expect(IdeaSpec.draft(IdeaShape(name: "", kind: .yesNo), system: .metric, cal: cal) == nil)
        #expect(try draft(IdeaShape(name: "Run", kind: .amount, question: "How Far Did You Run?")).prompt == "")
        #expect(try draft(IdeaShape(name: "Run", kind: .amount, question: "how far did you run?")).prompt == "How far did you run?")
        // A form and a project come with something to fill in.
        #expect(try draft(IdeaShape(name: "Lifts", kind: .form)).config.fields?.count == 1)
        #expect(try draft(IdeaShape(name: "Shed", kind: .project)).config.milestones?.count == 1)
    }

    // MARK: §11.2's vectors: the units

    @Test func theUnitRows() {
        let shaped = parse("name: Run", "substrate: number", "input: value", "unit: km", "decimals: 1", "goal: reach 20 sum per week current")
        #expect(text(IdeaShape(name: "Run", kind: .amount, unit: "km", decimals: 1, goal: .total(amount: 20, per: .week)))
            == "name: Run\nsubstrate: number\ninput: value\nunit: km\ndecimals: 1\ngoal: reach 20 sum per week current")
        #expect(shaped.errors.isEmpty && shaped.value.config.unit == "km" && shaped.value.config.raw["scale"] == 1)
        #expect(shaped.value.goal?.raw == ["type": "reach", "aggregation": "sum", "period": "week", "scope": "current", "targetValue": 200])
        let measured = Drafts.draftFromSpec(shaped, system: .metric).map { TrackerForm.setMeasure($0, "distance", unit: "km", system: .metric) }
        #expect(measured?.config.dimension == "distance" && measured?.config.unitPick == "km")
        #expect(measured?.goal?.raw["targetValue"] == 20_000_000 && measured?.goal?.raw["scope"] == "current")

        let open = parse("name: Run", "substrate: number", "input: value", "unit: km", "decimals: 1", "goal: reach 20 sum per week")
        #expect(open.errors.isEmpty && open.value.goal?.raw == ["type": "reach", "aggregation": "sum", "period": "week", "targetValue": 200])
        let moved = Drafts.draftFromSpec(open, system: .metric).map { TrackerForm.setMeasure($0, "distance", unit: "km", system: .metric) }
        #expect(moved?.goal?.raw["targetValue"] == 20_000_000 && moved?.goal?.raw["scope"] == nil)

        let both = parse("name: Run", "substrate: number", "input: value", "measures: distance", "unit: km", "goal: reach 20 sum per week")
        #expect(both.errors == ["Unit: a tracker that measures distance keeps its figures in m, so \"km\" was left out."])
        #expect(both.value.config.unit == "m" && both.value.config.raw["scale"] == 3 && both.value.goal?.raw["targetValue"] == 20_000)

        let base = parse("name: Run", "substrate: number", "input: value", "measures: distance", "goal: reach 20000 sum per week")
        #expect(base.errors.isEmpty && base.value.goal?.raw["targetValue"] == 20_000_000)
        #expect(parse("name: Run", "substrate: number", "input: counter", "measures: distance").errors
            == ["Measures: only an amount (input: value) measures."])
        #expect(parse("name: Run", "substrate: number", "input: value", "measures: furlongs").errors == [
            "Measures: \"furlongs\" is not something this app measures. Use distance, mass, volume, length, elevation, temperature or speed.",
        ])
    }

    @Test func theUnitIsOffered() throws {
        #expect(Units.recogniseUnit("km")?.dimension == .distance && Units.recogniseUnit("km")?.unit.rawValue == "km")
        let column = parse("name: Lifts", "substrate: dataset", "column: Weight - number kg (1 dp)")
        #expect(column.errors.isEmpty && column.value.config.fields?.first?.raw["unit"] == "kg"
            && column.value.config.fields?.first?.raw["scale"] == 1 && column.value.config.fields?.first?.raw["dimension"] == nil)
        let row = try #require(draft(IdeaShape(name: "Lifts", kind: .form, decimals: 1, columns: [.init(label: "Weight", type: .number, unit: "kg")]))
            .config.fields?.first)
        #expect(row.unit == "kg" && row.dimension == nil && row.scale == 1)
    }

    // MARK: §11.2's vectors: the goals

    struct GoalRow: Sendable {
        var line: String
        var stored: JSONObject
        var builds: Bool
        var label: String
        var met: Bool
    }

    @Test(arguments: [
        GoalRow(line: "streak weekly ×3", stored: ["type": "streak", "cadence": ["frequency": "weekly", "timesPerPeriod": 3]],
                builds: false, label: "1 week streak", met: true),
        GoalRow(line: "reach 8 sum per day current",
                stored: ["type": "reach", "aggregation": "sum", "period": "day", "scope": "current", "targetValue": 80],
                builds: false, label: "0 / 8 km", met: false),
        GoalRow(line: "reach 8 sum per day", stored: ["type": "reach", "aggregation": "sum", "period": "day", "targetValue": 80],
                builds: true, label: "25 / 8 km", met: true),
        GoalRow(line: "reach 20 sum per week current",
                stored: ["type": "reach", "aggregation": "sum", "period": "week", "scope": "current", "targetValue": 200],
                builds: false, label: "10 / 20 km", met: false),
        GoalRow(line: "reach 20 sum per week", stored: ["type": "reach", "aggregation": "sum", "period": "week", "targetValue": 200],
                builds: true, label: "25 / 20 km", met: true),
        GoalRow(line: "reach 4 mean per week",
                stored: ["type": "reach", "aggregation": "mean", "period": "week", "targetValue": 40, "scope": "current"],
                builds: false, label: "10 / 4 km", met: true),
        GoalRow(line: "range 7-9", stored: ["type": "range", "min": 70, "max": 90], builds: false, label: "10 km (7–9)", met: false),
        GoalRow(line: "limit 2 daily",
                stored: ["type": "limit", "targetValue": 20, "direction": "decrease", "cadence": ["frequency": "daily"]],
                builds: false, label: "0 / 2 km", met: true),
    ])
    func theGoalRows(_ row: GoalRow) throws {
        let parsed = parse("name: Run", "substrate: number", "input: value", "unit: km", "decimals: 1", "goal: \(row.line)")
        #expect(parsed.errors.isEmpty)
        let d = try #require(Drafts.draftFromSpec(parsed, system: .metric))
        var value = fields(d)
        #expect(value["goal"]?.objectValue == row.stored)
        value["createdAt"] = "2026-12-01T00:00:00.000Z"
        let t = RepoRecord(uri: "at://did:plc:me/app.ethogram.number/run", rkey: "run", collection: "app.ethogram.number", value: value)
        let entries = [("2026-12-03", 150), ("2026-12-16", 100)].map { day, km in
            RepoRecord(uri: "at://did:plc:me/app.ethogram.entry/\(day)", rkey: day, collection: "app.ethogram.entry", value: [
                "tracker": .string(t.uri), "trackerKind": "number", "value": .int(km), "date": .string(day),
                "createdAt": .string("\(day)T18:00:00.000Z"),
            ])
        }
        #expect(GoalPace.buildsOverTime(t, t.tracker.goal) == row.builds)
        let status = GoalEngine(cal: cal, viewer: UnitsViewer(system: .metric, did: "did:plc:me"))
            .deriveGoalStatus(t, entries: entries, now: now)
        #expect(status.label == row.label && status.met == row.met)
    }

    /// A tap on "Measure as distance" moves a plan's figures and nothing else.
    @Test func aMeasureMovesCheckpoints() {
        let plan: JSONObject = [
            "type": "reach", "aggregation": "sum", "direction": "increase", "targetValue": 1000, "deadline": "2026-12-31T12:00:00.000Z",
            "startDate": "2026-12-17T12:00:00.000Z",
            "checkpoints": [["value": 250, "name": "Quarter"], ["value": 500, "date": "2026-12-24T12:00:00.000Z"]],
        ]
        func moved(_ unit: String, _ system: UnitSystem) -> JSONObject? {
            var d = Drafts.draftFromSpec(parse("name: Run", "substrate: number", "input: value", "unit: \(unit)", "decimals: 1"), system: system)
            d?.goal = Goal_(raw: plan)
            return d.map { TrackerForm.setMeasure($0, "distance", unit: unit, system: system) }?.goal?.raw
        }
        func with(_ target: Int, _ first: Int, _ second: Int) -> JSONObject {
            plan.merging([
                "targetValue": .int(target),
                "checkpoints": [["value": .int(first), "name": "Quarter"], ["value": .int(second), "date": "2026-12-24T12:00:00.000Z"]],
            ]) { $1 }
        }
        #expect(moved("km", .metric) == with(100_000_000, 25_000_000, 50_000_000))
        #expect(moved("mi", .imperial) == with(160_934_400, 40_233_600, 80_467_200))
    }

    /// `check-goal-pace.mjs`'s "the figure movers carry checkpoints".
    @Test func theFigureMovers() {
        let g = Goal_(raw: ["type": "reach", "aggregation": "sum", "targetValue": 240, "startValue": 10,
                            "checkpoints": [["value": 100, "name": "a"], ["value": 200]]])
        #expect(TrackerForm.rescaleGoal(g, from: 1, to: 2) == Goal_(raw: [
            "type": "reach", "aggregation": "sum", "targetValue": 2400, "startValue": 100,
            "checkpoints": [["value": 1000, "name": "a"], ["value": 2000]],
        ]))
        #expect(GoalPace.mapGoalFigures(g) { $0 } == g && GoalPace.mapGoalFigures(g) { _ in nil } == g)
    }
}

/// `IdeaSpecTests.Goal` is an idea's; this is a record's.
private typealias Goal_ = TrackerKit.Goal
