// docs/ios/port/05-utils-trackers.md §5.2 (`utils/trackerDraft.js`; the bench
// groups "tracker draft" and "units: columns, rollups, drafts and presets",
// `scripts/check-tracker-models.mjs`). `buildFields` first: its twelve cases
// are the producer everything else goes through.

import Foundation
import Testing
@testable import TrackerKit

@Suite struct TrackerDraftTests {
    static let cal = StoreVectors.london
    static let locale = Locale(identifier: "en_US")
    static let metric = UnitsViewer(system: .metric, did: "did:plc:me")
    static let imperial = UnitsViewer(system: .imperial, did: "did:plc:me")
    /// `T0 = new Date(2026, 8, 19, 9, 0)`, in London.
    static let t0 = cal.make(2026, 8, 19, 9, 0)
    static let water = "at://did:plc:test/app.ethogram.number/water"

    static func object(_ text: String) -> JSONObject { StoreVectors.object(text) }

    static func built(_ d: TrackerDraft, _ system: UnitSystem = .metric, now: Date = t0) -> JSONObject {
        Drafts.buildFields(d, now: now, system: system, cal: cal)
    }

    /// The bench's `base(p)`: `EMPTY_DRAFT` named " Run ".
    static func base(_ text: String) -> TrackerDraft {
        TrackerDraft(js: ["name": " Run "].merging(object(text)) { $1 })
    }

    // MARK: - buildFields: the twelve cases

    static let cases: [(draft: String, fields: String)] = [
        (#"{"substrate":"number","inputMethod":"value","visibility":"public","color":"brick","icon":"🏃","description":" Out the door ","engagement":"followers","config":{"unit":" km ","scale":"1","presets":[{"id":"p","label":" Easy ","value":"3","op":"set"},{"id":"q","value":"","op":"add"}]},"goal":{"type":"reach","targetValue":200,"aggregation":"sum","period":"week","scope":"current"}}"#,
         #"{"name":"Run","visibility":"public","description":"Out the door","icon":"🏃","color":"brick","engagement":"followers","inputMethod":"value","unit":"km","scale":1,"presets":[{"id":"p","value":30,"op":"set","label":"Easy"}],"goal":{"type":"reach","targetValue":200,"aggregation":"sum","period":"week","scope":"current"}}"#),
        (#"{"substrate":"number","inputMethod":"counter","visibility":"unlisted","color":"grey","config":{"unit":"gl","step":"2.7","scale":3,"presets":[{"id":"a","value":"2","op":"add"}]}}"#,
         #"{"name":"Run","visibility":"unlisted","inputMethod":"counter","scale":0,"unit":"gl","entry":{"step":2},"presets":[{"id":"a","value":2,"op":"add"}]}"#),
        (#"{"substrate":"number","inputMethod":"toggle","visibility":"public","goal":{"type":null}}"#,
         #"{"name":"Run","visibility":"public","inputMethod":"toggle","scale":0}"#),
        (#"{"substrate":"number","inputMethod":"rating","config":{"rating":{"min":"1","max":"5","labels":[""," low ",""]}}}"#,
         #"{"name":"Run","inputMethod":"rating","scale":0,"rating":{"min":1,"max":5,"labels":["","low",""]}}"#),
        (#"{"substrate":"time","inputMethod":"clock","config":{"categories":[" Fiction ","","Papers"]}}"#,
         #"{"name":"Run","inputMethod":"clock","categories":["Fiction","Papers"]}"#),
        (#"{"substrate":"list","inputMethod":"choice","config":{"vocabulary":[" Pasta",""]}}"#,
         #"{"name":"Run","inputMethod":"choice","vocabulary":["Pasta"]}"#),
        (#"{"substrate":"list","inputMethod":"note","config":{"vocabulary":["ignored"]}}"#,
         #"{"name":"Run","inputMethod":"note"}"#),
        (#"{"substrate":"dataset","inputMethod":null,"config":{"fields":[{"label":"Lift","type":"text"},{"label":"Reps","type":"number"},{"label":"Done","type":"toggle"}],"rollups":[{"label":"Load","expr":"reps * done"},{"label":"Bad","expr":"lift * 2"}]}}"#,
         #"{"name":"Run","inputMethod":"form","fields":[{"key":"lift","label":"Lift","type":"text"},{"key":"reps","label":"Reps","type":"number","scale":0},{"key":"done","label":"Done","type":"toggle"}],"rollups":[{"key":"load","expr":"reps * done","label":"Load"}]}"#),
        (#"{"substrate":"game","inputMethod":"scorecard","config":{"format":"solo","entryMode":"generic","roundFields":[{"label":"Score","type":"number"}],"scoring":{"key":"score"},"resultMode":"none"}}"#,
         #"{"name":"Run","inputMethod":"scorecard","format":"solo","roundFields":[{"key":"score","label":"Score","type":"number","scale":0}],"scoring":{"key":"score","aggregation":"sum","direction":"high"},"resultMode":"none"}"#),
        (#"{"substrate":"game","inputMethod":"scorecard","config":{"entryMode":"cricket","roundFields":[]}}"#,
         #"{"name":"Run","inputMethod":"scorecard","format":"versus","entryMode":"cricket","roundFields":[]}"#),
        (#"{"substrate":"project","inputMethod":null,"goal":{"type":"reach"},"config":{"targetDate":"2026-12-01","milestones":[{"id":"a","title":" Demo "},{"id":"b","title":"","trackerUri":"at://did:plc:test/app.ethogram.number/water"},{"id":"c","title":"  "}]}}"#,
         #"{"name":"Run","milestones":[{"id":"a","title":"Demo","order":0,"done":false},{"id":"b","title":"Milestone","order":1,"trackerUri":"at://did:plc:test/app.ethogram.number/water"}],"startDate":"2026-09-19T08:00:00.000Z","targetDate":"2026-12-01T00:00:00.000Z"}"#),
        (#"{"substrate":"number","inputMethod":"counter","connection":{"collection":"app.bsky.feed.post","metric":"count","dateField":"createdAt"},"connectionBackfill":true}"#,
         #"{"name":"Run","inputMethod":"counter","connection":{"collection":"app.bsky.feed.post","metric":"count","connectedAt":"2026-09-19T08:00:00.000Z"},"scale":0}"#),
    ]

    @Test(arguments: cases.indices) func buildsTheRecord(_ i: Int) {
        let (draft, fields) = Self.cases[i]
        #expect(Self.built(Self.base(draft)) == Self.object(fields))
    }

    @Test func whatIsNeverWritten() throws {
        // No visibility in the draft, none in the fields: the account's default.
        #expect(TrackerDraft.empty.visibility == nil)
        #expect(Self.built(Self.base(#"{"substrate":"number","inputMethod":"toggle"}"#))["visibility"] == nil)
        // Only a number connects.
        let clock = Self.base(#"{"substrate":"time","inputMethod":"clock","connection":{"collection":"app.bsky.feed.post"}}"#)
        #expect(Self.built(clock)["connection"] == nil)
        #expect(Self.built(Self.base(Self.cases[11].draft))["connectionBackfill"] == nil)
        // A linked step never carries done.
        let steps = try #require(Self.built(Self.base(Self.cases[10].draft))["milestones"]?.arrayValue)
        #expect(steps[1].objectValue?["trackerUri"] != nil && steps[1].objectValue?["done"] == nil)
    }

    // MARK: - Blockers and the default goal

    @Test func whatStopsItBeingMade() {
        #expect(Drafts.blocker(for: Self.base(#"{"name":" "}"#)) == "Name it to continue")
        #expect(Drafts.blocker(for: Self.base(#"{"substrate":"dataset","config":{"fields":[]}}"#)) == "Add a column to continue")
        #expect(Drafts.blocker(for: Self.base(#"{"substrate":"dataset","config":{"fields":[{"label":""}]}}"#)) == "Name your column to continue")
        #expect(Drafts.blocker(for: Self.base(#"{"substrate":"game","config":{"roundFields":[]}}"#)) == "Add a score column to continue")
        #expect(Drafts.blocker(for: Self.base(#"{"substrate":"game","config":{"roundFields":[{"label":" "}]}}"#)) == "Name your score column to continue")
        #expect(Drafts.blocker(for: Self.base(#"{"substrate":"number","inputMethod":"value"}"#)) == "")
    }

    @Test func aYesOrNoStartsWithAGoal() {
        let daily: JSONObject = ["type": "streak", "cadence": ["frequency": "daily"]]
        let none: JSONObject = ["type": "limit", "targetValue": 0, "direction": "decrease", "cadence": ["frequency": "daily"]]
        #expect(Drafts.withDefaultGoal(Self.base(#"{"substrate":"number","inputMethod":"toggle","config":{}}"#)).goal?.raw == daily)
        #expect(Drafts.withDefaultGoal(Self.base(#"{"substrate":"number","inputMethod":"toggle","config":{"polarity":"bad"}}"#)).goal?.raw == none)
        let own = Self.base(#"{"substrate":"number","inputMethod":"toggle","goal":{"type":"reach"}}"#)
        #expect(Drafts.withDefaultGoal(own) == own)
        #expect(Drafts.withDefaultGoal(Self.base(#"{"substrate":"number","inputMethod":"value"}"#)).goal == nil)
    }

    // MARK: - The kinds

    @Test func theOptions() throws {
        let options = Drafts.optionGroups.flatMap(\.options)
        #expect(options.allSatisfy { !$0.sub.contains("\u{2014}") })
        #expect(Drafts.optionGroups.map(\.name) == ["Number", "Time", "List", "Dataset", "Games", "Project"])
        #expect(Drafts.optionGroups[0].options[0].name == "Yes or no")
        #expect(Drafts.option(forPreset: "measurement")?.name == "An amount")
        #expect(Drafts.option(forPreset: "nope") == nil)
        #expect(Drafts.option(forPreset: "note")?.preset == Drafts.notePreset)
        #expect(Drafts.preset(for: .number, .value)?.id == "measurement")
        #expect(Drafts.preset(for: .list, .composer)?.id == "note")
        #expect(Drafts.preset(for: .project, nil)?.id == "project")
        #expect(Drafts.preset(for: nil, .value) == nil)
    }

    static let typed = base(#"{"substrate":"number","inputMethod":"value","presetId":"measurement","config":{"unit":"km"},"goal":{"type":"reach"},"connection":{"collection":"x"}}"#)

    @Test func applyingAKindKeepsWhatWasTyped() throws {
        let counter = Drafts.applyPreset(Self.typed, try #require(Drafts.preset(for: .number, .counter)))
        #expect(counter.name == " Run ")
        #expect(counter.inputMethod == .counter)
        #expect(counter.config == DraftConfig(scale: 0, step: 1))
        #expect(counter.goal == nil && counter.connection == nil)
        #expect(Drafts.pickPreset(Self.typed, try #require(Drafts.preset(for: .number, .value))) == Self.typed)
    }

    @Test func countingACollectionMakesAnAmount() {
        let conn = Drafts.withConnection(Self.base(#"{"substrate":"list","inputMethod":"note"}"#), viewer: Self.metric)
        #expect(conn.substrate == .number && conn.inputMethod == .value)
        #expect(conn.connection?.raw == ["metric": "count", "dateField": "createdAt"])
        let kept = Drafts.withConnection(Self.typed, viewer: Self.metric)
        #expect(kept.connection?.collection == "x" && kept.config.unit == "km")
    }

    // MARK: - Quick picks, ratings, categories

    static func presets(_ text: String) -> [Preset] {
        StoreVectors.json(text).arrayValue?.compactMap(Preset.init(json:)) ?? []
    }

    @Test func quickPicks() throws {
        let rows = Drafts.deserializePresets(Self.presets(#"[{"id":"p","label":"Easy","value":30,"op":"set","note":"n"},{"value":25,"op":"add"}]"#), scale: 1)
        #expect(rows.map(\.value) == ["3", "2.5"])
        #expect(rows[0].note == "n")
        #expect(rows[1].op == .add && !rows[1].id.isEmpty)
        #expect(Drafts.serializePresets(rows, scale: 1)?.map { $0.objectValue?["value"] } == [30, 25])
        #expect(Drafts.serializePresets([PresetRow(id: "a"), PresetRow(id: "b", value: "x")]) == nil)
        #expect(Drafts.emptyPreset(id: "e") == PresetRow(id: "e", label: "", value: "", op: .set))
        #expect(Drafts.serializePresets([PresetRow(id: "x", value: "30")], scale: 1) == [["id": "x", "value": 300, "op": "set"]])
    }

    @Test func ratings() {
        #expect(Drafts.cleanRating(RatingDraft(min: 3, max: 1)) == nil)
        #expect(Drafts.cleanRating(nil) == nil)
        #expect(Drafts.cleanRating(RatingDraft(min: 1.7, max: 5, labels: ["", ""])) == ["min": 1, "max": 5])
        let many = Drafts.cleanRating(RatingDraft(min: 0, max: 20, labels: (0 ..< 21).map { "s\($0)" }))
        #expect(many?["labels"]?.arrayValue?.count == 16)
        let long = RatingDraft(min: 1, max: 3, labels: [String(repeating: "x", count: 30), String(repeating: "読", count: 20), "ok"])
        #expect(Drafts.cleanRating(long)?["labels"]
            == .array([.string(String(repeating: "x", count: 20)), .string(String(repeating: "読", count: 13)), "ok"]))
    }

    @Test func categoriesHoldToTheLimits() {
        #expect(Drafts.clampCategory(String(repeating: "x", count: 50)).count == 40)
        let cjk = Drafts.clampCategory(String(repeating: "読", count: 40))
        #expect(cjk.count == 26 && cjk.utf8.count <= 80)
        #expect(Drafts.clampCategory(String(repeating: "😀", count: 45)).unicodeScalars.count == 20)
        // A joined emoji is one grapheme, never cut in half: 18 bytes, so 4 fit.
        let family = "👨‍👩‍👧"
        #expect(Drafts.clampCategory(String(repeating: family, count: 6)) == String(repeating: family, count: 4))
        #expect(Drafts.graphemes(family + "ab").count == 3)
        #expect(JSText.clampText("abcdef", graphemes: 3) == "abc")
        #expect(JSText.clampText("abcdef", graphemes: 10, bytes: 4) == "abcd")
        #expect(Drafts.addCategory(["A"], " B ") == ["A", "B"])
        #expect(Drafts.addCategory(["A"], "A") == nil)
        #expect(Drafts.addCategory(["A"], "  ") == nil)
        #expect(Drafts.addCategory((0 ..< 64).map { "c\($0)" }, "more") == nil)
        #expect(Drafts.cleanCategories([" A ", "A", "", "B"]) == ["A", "B"])
        #expect(Drafts.cleanCategories((0 ..< 70).map { "c\($0)" }).count == 64)
        #expect(DraftLimits.maxCategories == 64 && DraftLimits.categoryMaxChars == 40 && DraftLimits.categoryMaxBytes == 80)
        #expect(DraftLimits.maxRatingLabels == 16 && DraftLimits.ratingLabelMaxGraphemes == 20 && DraftLimits.ratingLabelMaxBytes == 40)
    }

    /// `buildFields` applies the limits itself, whatever editor or spec fed it.
    @Test func theProducerHoldsToTheLimits() throws {
        let dirty = [" Papers ", "Papers", "", "   ", String(repeating: "x", count: 50), String(repeating: "読", count: 40)]
            + (0 ..< 70).map { "c\($0 % 66)" }
        var time = Self.base(#"{"substrate":"time","inputMethod":"clock"}"#)
        time.config.categories = dirty
        let kept = (Self.built(time)["categories"]?.arrayValue ?? []).compactMap { $0.stringValue }
        #expect(kept.count == 64 && Set(kept).count == 64 && kept[0] == "Papers")
        #expect(kept.allSatisfy { $0.count <= 40 && $0.utf8.count <= 80 })
        var list = Self.base(#"{"substrate":"list","inputMethod":"choice"}"#)
        list.config.vocabulary = dirty
        #expect(Self.built(list)["vocabulary"]?.arrayValue?.compactMap(\.stringValue) == kept)
        #expect(Drafts.cleanChoices(dirty) == Drafts.cleanCategories(dirty))
        let y = String(repeating: "y", count: 60)
        let pasted = try Self.fromSpec("name: Read\nsubstrate: time\ninput: clock\ncategory: Novel\ncategory: Novel\ncategory: \(y)")
        #expect(Self.built(pasted)["categories"] == .array(["Novel", .string(String(y.prefix(40)))]))
    }

    // MARK: - A pasted spec

    static func fromSpec(_ text: String, _ system: UnitSystem = .metric) throws -> TrackerDraft {
        try #require(Drafts.draftFromSpec(Spec.parse(text, cal: cal), system: system))
    }

    static func readBack(_ d: TrackerDraft, _ viewer: UnitsViewer = metric) -> [String: String] {
        Dictionary(uniqueKeysWithValues: Drafts.specReadBack(d, viewer: viewer, cal: cal, locale: locale).map { ($0.key, $0.value) })
    }

    /// Picks as value and op: an unnamed one comes back named by its figure.
    static func picks(_ fields: JSONObject) -> [[JSONValue?]] {
        (fields["presets"]?.arrayValue ?? []).map { [$0.objectValue?["value"], $0.objectValue?["op"]] }
    }

    @Test func aPastedRunRebuildsARun() throws {
        let run = ModelsFixture.shared.tracker("run")
        let draft = try Self.fromSpec(Spec.serialize(run, cal: Self.cal))
        let rebuilt = Self.built(draft)
        var stored = run.value
        for key in ["$type", "createdAt", "goal", "presets"] { stored[key] = nil }
        #expect(rebuilt.filter { !["goal", "presets"].contains($0.key) } == stored)
        #expect(Self.picks(rebuilt) == Self.picks(run.value))
        #expect(TrackerSettings.goalEquals(rebuilt["goal"].flatMap(Goal.init(json:)), run.tracker.goal))
        #expect(rebuilt["goal"]?.objectValue?["targetValue"] == 200)

        let rb = Drafts.specReadBack(draft, viewer: Self.metric, cal: Self.cal, locale: Self.locale)
        #expect(rb[0].key == "name" && rb[0].value == "Run")
        #expect(Self.readBack(draft)["who sees it"] == "Public")
        #expect(Self.readBack(draft)["colour"] == "Brick")
        #expect(rb.allSatisfy { !$0.value.contains("\u{2014}") })
    }

    @Test func aPastedFormRebuildsItsColumns() throws {
        let strength = ModelsFixture.shared.tracker("strength")
        let draft = try Self.fromSpec(Spec.serialize(strength, cal: Self.cal))
        #expect(draft.substrate == .dataset)
        #expect(draft.config.fields?.count == 3 && draft.config.fields?.allSatisfy { !$0.id.isEmpty } == true)
        #expect(Self.built(draft)["fields"] == strength.value["fields"])
        #expect(Self.built(draft)["rollups"] == strength.value["rollups"])
    }

    @Test func aSpecThatSaysLittle() throws {
        #expect(Drafts.draftFromSpec(Spec.parse("name: x", cal: Self.cal), system: .metric) == nil)
        let darts = try Self.fromSpec("input: scorecard\nname: Darts")
        #expect(darts.config.roundFields?.count == 1)
        #expect(darts.config.scoring?.raw["key"] == "score")
        // No visibility line: the account's default (D-6).
        let run = try Self.fromSpec("name: Run\nsubstrate: number\ninput: value\nunit: km")
        #expect(run.visibility == nil && Self.built(run)["visibility"] == nil)
        #expect(Self.readBack(run)["who sees it"] == "Your default")
        let hidden = try Self.fromSpec("name: Run\nsubstrate: number\ninput: value\nvisibility: unlisted")
        #expect(hidden.visibility == .unlisted && Self.readBack(hidden)["who sees it"] == "Off your profile")
    }

    // MARK: - The read-backs

    @Test func readBacks() throws {
        let run = try Self.fromSpec(Spec.serialize(ModelsFixture.shared.tracker("run"), cal: Self.cal))
        func with(_ goal: String?) -> TrackerDraft {
            var d = run
            d.goal = goal.map { Goal(raw: Self.object($0)) }
            return d
        }
        func reading(_ d: TrackerDraft) -> String { Drafts.previewReading(d, viewer: Self.metric, locale: Self.locale) }
        func summary(_ d: TrackerDraft, _ label: String = "") -> String {
            Drafts.summaryLine(d, substrateLabel: label, viewer: Self.metric, locale: Self.locale)
        }
        func goal(_ text: String) -> Goal { Goal(raw: Self.object(text)) }
        // An all-time total has no pace.
        let sum = goal(#"{"type":"reach","targetValue":200,"aggregation":"sum"}"#)
        #expect(Drafts.previewPace(sum, scale: 1, unit: "km", locale: Self.locale) == nil)
        #expect(Drafts.draftGoalPeriod(goal(#"{"type":"reach","aggregation":"sum"}"#)) == nil)
        #expect(Drafts.draftGoalPeriod(goal(#"{"type":"reach","aggregation":"mean"}"#)) == "week")
        #expect(Drafts.draftGoalPeriod(goal(#"{"type":"limit"}"#)) == "daily")

        let weekly = with(#"{"type":"reach","targetValue":200,"aggregation":"sum","period":"week"}"#)
        #expect(reading(weekly) == "20 km a week")
        #expect(summary(weekly) == "Run · km · Brick · reach 20 a week")
        #expect(reading(with(nil)) == "No goal yet")
        #expect(reading(with(#"{"type":"streak","cadence":{"frequency":"daily"}}"#)) == "Every day")

        // The rest of the bench's drafts, as Node 22 reads them.
        let lines: [(String?, String, String)] = [
            (#"{"type":"reach","targetValue":200,"aggregation":"sum"}"#, "20 km", "Run · km · Brick · reach 20"),
            (#"{"type":"reach","targetValue":55,"aggregation":"mean"}"#, "5.5 km a day on average", "Run · km · Brick · average 5.5 a day"),
            (#"{"type":"limit","targetValue":20,"cadence":{"frequency":"daily"}}"#, "Under 2 km a day", "Run · km · Brick · under 2"),
            (#"{"type":"streak","cadence":{"frequency":"weekly","timesPerPeriod":3}}"#, "3 times a week", "Run · km · Brick · streak a week"),
            (#"{"type":"streak","cadence":{"frequency":"daily"}}"#, "Every day", "Run · km · Brick · streak a day"),
            (#"{"type":"range","min":1,"max":2}"#, "Inside a range · km", "Run · km · Brick · a range"),
            (#"{"type":"reach","targetValue":0}"#, "No goal yet", "Run · km · Brick"),
            (nil, "No goal yet", "Run · km · Brick"),
        ]
        for (text, read, line) in lines {
            #expect(reading(with(text)) == read)
            #expect(summary(with(text)) == line)
        }
        var unnamed = with(nil)
        unnamed.name = ""
        #expect(summary(unnamed, "A number") == "A number · km · Brick")
        let time: TrackerDraft = TrackerDraft(#"{"substrate":"time","inputMethod":"clock","name":"Read","goal":{"type":"reach","targetValue":1800,"aggregation":"sum","period":"day"}}"#)
        #expect(Drafts.previewPace(time.goal, substrate: "time", locale: Self.locale)?.label == "30m a day")
        #expect(reading(time) == "30m a day")
        #expect(summary(time) == "Read · reach 30m a day")
    }

    // MARK: - Presets

    static func presetFixture() throws -> (now: Date, order: [String], presets: JSONObject) {
        let json = try TrackerJSON.decode(Fixtures.data("preset-fields-london-2026-10-18T2020.json")).objectValue ?? [:]
        let now = cal.make(2026, 9, 18, 20, 20)
        return (now, json["order"]?.arrayValue?.compactMap(\.stringValue) ?? [], json["presets"]?.objectValue ?? [:])
    }

    /// Every preset in the catalogue, on both systems (section 2.33.4).
    @Test func everyPresetWritesWhatTheWebWrites() throws {
        let (now, order, presets) = try Self.presetFixture()
        #expect(order.count == 159)
        for id in order {
            let preset = try #require(OnboardingPresets.preset(id))
            let want = try #require(presets[id]?.objectValue)
            for system in UnitSystem.allCases {
                let got = try #require(Drafts.presetFields(preset, now: now, system: system, cal: Self.cal))
                #expect(got.withoutRowIDs == want[system.rawValue]?.objectValue, "\(id) on \(system)")
            }
        }
    }

    /// A goal for the year is a plan from today to 31 December (D-60; section
    /// 5.13.7): the share of the year's figure the rest of the year asks for,
    /// its start and its finish the local day's, at noon UTC. In December it
    /// is the whole figure by the end of next year.
    @Test(arguments: UnitSystem.allCases) func aPresetsPlanStartsToday(_ system: UnitSystem) throws {
        func goal(_ id: String, _ now: String) throws -> JSONObject? {
            let at = FormsFixture.at(now)
            let fields = Drafts.presetFields(OnboardingPresets.preset(id), now: at, system: system, cal: Self.cal)
            return fields?["goal"]?.objectValue
        }
        func plan(_ target: Int, _ start: String, _ finish: String, fromStart: Bool = false) -> JSONObject {
            var out: JSONObject = [
                "type": "reach", "basis": "value", "aggregation": "sum", "direction": "increase", "targetValue": .int(target),
                "startDate": .string("\(start)T12:00:00.000Z"), "deadline": .string("\(finish)T12:00:00.000Z"),
            ]
            // One that counts another app's records counts from its start.
            if fromStart { out["countFrom"] = "start" }
            return out
        }
        let yearly = OnboardingPresets.order.filter { OnboardingPresets.preset($0)?.raw["goal"]?.objectValue?["perYear"] != nil }
        #expect(yearly.count == 35 && !OnboardingPresets.order.contains { OnboardingPresets.preset($0)?.raw["goal"]?.objectValue?["dueInDays"] != nil })
        let targets = ["parent-outings": (12, false), "reader-books": (24, true), "film-count": (52, true)]
        for (id, (target, fromStart)) in targets {
            #expect(yearly.contains(id))
            let made = try #require(try goal(id, "2026-12-17T12:00:00Z"))
            #expect(made == plan(target, "2026-12-17", "2027-12-31", fromStart: fromStart), "\(id)")
            let t = FormsFixture.tracker(.number, id, ["inputMethod": "counter", "goal": .object(made)])
            #expect(GoalPace.hasPlan(t, cal: Self.cal))
        }
        #expect(try goal("reader-books", "2026-12-17T23:30:00Z") == plan(24, "2026-12-17", "2027-12-31", fromStart: true))
        // 00:30 on 1 July in London: 184 of the year's 365 days are left.
        #expect(try goal("reader-books", "2026-06-30T23:30:00Z") == plan(12, "2026-07-01", "2026-12-31", fromStart: true))
        #expect(try goal("cook-recipes", "2026-06-30T23:30:00Z") == plan(12, "2026-07-01", "2026-12-31"))
        // A distance is a round figure in the maker's own unit: 250 km, or 160 mi.
        let run = try #require(try goal("fit-run", "2026-06-30T23:30:00Z"))
        #expect(run["basis"] == "field" && run["key"] == "distance" && run["deadline"] == "2026-12-31T12:00:00.000Z")
        #expect(run["targetValue"] == (system == .metric ? 250_000_000 : 257_495_040))
        // 00:30 on New Year's Day: the whole of it, 500 km or 310 mi.
        #expect(try goal("fit-run", "2027-01-01T00:30:00Z")?["targetValue"] == (system == .metric ? 500_000_000 : 498_896_640))
        let month = try #require(try goal("athlete-run", "2026-12-17T12:00:00Z"))
        #expect(month == ["type": "reach", "basis": "value", "aggregation": "sum", "direction": "increase", "targetValue": 100_000_000,
                          "period": "month", "scope": "current"])
        #expect(!GoalPace.hasPlan(FormsFixture.tracker(.number, "r", ["inputMethod": "value", "goal": .object(month)]), cal: Self.cal))
    }

    @Test func aPresetIsAnEditableDraft() throws {
        func draft(_ id: String, _ system: UnitSystem = .metric) throws -> TrackerDraft {
            try #require(Drafts.draftFromPreset(OnboardingPresets.preset(id), now: Self.t0, system: system, cal: Self.cal))
        }
        let shelf = try draft("reader-shelf")
        #expect(shelf.substrate == .dataset && shelf.inputMethod == .form && shelf.presetId == "multifield")
        #expect(shelf.config.fields?.allSatisfy { !$0.id.isEmpty } == true)
        #expect(shelf.config.entryMode == nil && shelf.config.sport == nil && shelf.metrics == nil)
        #expect(Drafts.draftFromPreset(nil, now: Self.t0, system: .metric, cal: Self.cal) == nil)
        #expect(Drafts.presetFields(nil, now: Self.t0, system: .metric, cal: Self.cal) == nil)
        #expect(Self.built(try draft("gen-water"))["visibility"] == nil)

        // A workout's mode and sport are written only for a workout.
        let run = try draft("workout-run")
        #expect(Set(Self.built(run).keys) == ["name", "icon", "color", "inputMethod", "entryMode", "sport", "fields", "metrics"])
        var kayak = run
        kayak.config.sport = "kayak"
        #expect(Self.built(kayak)["sport"] == "kayak")
        kayak.config.sport = "Not a sport!"
        #expect(Self.built(kayak)["sport"] == nil)
        var generic = run
        generic.config.entryMode = "generic"
        #expect(Self.built(generic)["entryMode"] == nil)
        var plain = shelf
        plain.config.sport = "run"
        #expect(Self.built(plain)["sport"] == nil)

        // The weight measures mass, so its total does too; it starts as three
        // sessions a week, with no target on the total.
        for system in UnitSystem.allCases {
            let strength = Self.built(try draft("athlete-strength", system), system)
            let weight: JSONValue = ["key": "weight", "label": "Weight", "type": "number", "dimension": "mass", "unit": "g", "scale": 1]
            #expect(strength["fields"]?.arrayValue?.contains(weight) == true)
            #expect(strength["rollups"] == [["key": "volume", "expr": "sets * reps * weight", "label": "Volume", "dimension": "mass", "unit": "g"]])
            #expect(strength["goal"] == ["type": "streak", "cadence": ["frequency": "weekly", "timesPerPeriod": 3]])
            #expect(strength["entryMode"] == nil && strength["sport"] == nil)

            let run = try draft("athlete-run", system)
            #expect(run.config.dimension == "distance" && run.config.unit == nil)
            #expect(run.config.unitPick == (system == .metric ? "km" : "mi"))
            #expect(Self.built(run, system)["goal"]?.objectValue?["targetValue"] == 100_000_000)
            #expect(Self.built(run, system)["unitOverride"] == nil)
            let rain = Self.built(try draft("farmer-rain", system), system)
            #expect(rain["unitOverride"] == (system == .metric ? "mm" : nil))
            #expect(Self.built(try draft("gardener-harvest", system), system)["dimension"] == "mass")
            for id in ["gen-sleep", "gen-steps", "writer-words", "athlete-rhr", "cook-grocery", "musician-minutes", "music-artists"] {
                #expect(Self.built(try draft(id, system), system)["dimension"] == nil, "\(id) keeps its own word")
            }
        }
    }

    /// One preset per sport (D-28): a form in workout mode, its sport's
    /// columns and metrics, no totals, no goal, no pin.
    @Test func theWorkoutPresets() throws {
        let names = ["run": "Running", "ride": "Cycling", "swim": "Swimming", "walk": "Walking", "hike": "Hiking", "row": "Rowing"]
        for (sportID, name) in names {
            let sport = try #require(Workout.getSport(sportID)), id = "workout-\(sportID)"
            let preset = try #require(OnboardingPresets.preset(id))
            #expect(preset.name == name)
            for system in UnitSystem.allCases {
                let f = try #require(Drafts.presetFields(preset, now: Self.t0, system: system, cal: Self.cal))
                #expect(f["inputMethod"] == "form" && f["entryMode"] == "workout" && f["sport"] == .string(sportID))
                #expect(f["fields"] == .array(Workout.workoutColumns(sport).map(JSONValue.object)), "\(id)")
                #expect(f["metrics"] == .array(Workout.defaultMetrics(sport).map(JSONValue.object)), "\(id)")
                #expect(f["rollups"] == nil && f["goal"] == nil)
                for column in f["fields"]?.arrayValue ?? [] {
                    #expect(column.objectValue?["unitOverride"] == nil && column.objectValue?["visibility"] == nil)
                }
                let d = try #require(Drafts.draftFromPreset(preset, now: Self.t0, system: system, cal: Self.cal))
                #expect(d.config.entryMode == "workout" && d.config.sport == sportID)
                #expect(d.metrics?.count == 4 && d.presetId == "multifield")
                #expect(d.config.fields?.first { $0.key == "distance" }?.unitPick == (system == .imperial ? "mi" : "km"))
            }
        }
        let bike = try #require(OnboardingPresets.preset("cycling-maintenance"))
        let fields = try #require(Drafts.presetFields(bike, now: Self.t0, system: .metric, cal: Self.cal))
        #expect(bike.name == "Bike maintenance" && bike.color == "kraft")
        #expect(fields.keys.sorted() == ["color", "description", "icon", "inputMethod", "name"])
        #expect(fields["inputMethod"] == "composer")
    }

    /// Quick picks on a measured amount (none in the catalogue now: the Running
    /// idea is a workout, D-60): the names stay as written, the figures read
    /// in the owner's unit and store in metres.
    @Test func anIdeasPicks() throws {
        let raw = FormsFixture.object(#"{"id":"x-km","substrate":"number","inputMethod":"value","name":"Running","dimension":"distance","unit":"km","presets":[{"id":"easy","label":"5 km","value":5,"op":"set"},{"id":"long","label":"10 km","value":10,"op":"set"}]}"#)
        let preset = try #require(OnboardingPreset(raw: raw))
        #expect(!OnboardingPresets.order.contains { OnboardingPresets.preset($0)?.raw["presets"] != nil })
        for system in UnitSystem.allCases {
            let d = try #require(Drafts.draftFromPreset(preset, now: Self.t0, system: system, cal: Self.cal))
            #expect(d.config.presets?.map(\.label) == ["5 km", "10 km"])
            if system == .metric {
                #expect(d.config.presets?.map(\.value) == ["5", "10"])
            } else {
                #expect(abs((d.config.presets?.first.flatMap { Double($0.value) } ?? 0) - 3.10686) < 1e-4)
            }
            #expect(Self.picks(Self.built(d, system)).map { $0[0] } == [5_000_000, 10_000_000])
        }
    }

    // MARK: - Measured amounts (P8.1)

    static let distance = Measure(dimension: .distance)

    @Test func measuredPicksRoundTrip() {
        let stored = Self.presets(#"[{"id":"a","label":"Easy","value":5000000,"op":"set"},{"id":"b","value":1234567,"op":"add"}]"#)
        for unit in [MeasureUnit.km, .mi, .m, .yd] {
            let rows = Drafts.deserializePresets(stored, scale: 3, measured: (Self.distance, unit))
            let back = Drafts.serializePresets(rows, scale: 3, measured: (Self.distance, unit))
            #expect(back?.map { $0.objectValue?["value"] } == [5_000_000, 1_234_567], "\(unit): \(rows.map(\.value))")
            #expect(back?.first?.objectValue?["label"] == "Easy")
        }
        #expect(Drafts.deserializePresets(stored, scale: 3, measured: (Self.distance, .km))[0].value == "5")
        let miles = Self.presets(#"[{"id":"p","value":5000000,"op":"set"},{"id":"q","value":1609344,"op":"add","label":"Mile"}]"#)
        let rows = Drafts.deserializePresets(miles, scale: 3, measured: (Self.distance, .mi))
        #expect(rows == [PresetRow(id: "p", value: "3.1068559611866697"), PresetRow(id: "q", label: "Mile", value: "1", op: .add)])
        let typed = [PresetRow(id: "p", value: "3.1"), PresetRow(id: "q", label: "Mile", value: "1", op: .add)]
        #expect(Drafts.serializePresets(typed, scale: 3, measured: (Self.distance, .mi))
            == [["id": "p", "value": 4_988_966, "op": "set"], ["id": "q", "value": 1_609_344, "op": "add", "label": "Mile"]])
    }

    /// A °F pick that adds is a difference, one that sets a temperature.
    @Test func aDegreeMoreIsADifference() {
        let heat = (measure: Measure(dimension: .temperature), unit: MeasureUnit.fahrenheit)
        func stored(_ rows: [PresetRow]) -> [Double?] {
            (Drafts.serializePresets(rows, scale: 2, measured: heat) ?? []).map { $0.objectValue?["value"]?.doubleValue }
        }
        #expect(stored([PresetRow(id: "a", value: "1", op: .add), PresetRow(id: "b", value: "-1.8", op: .add), PresetRow(id: "c", value: "68")])
            == [56, -100, 2000])
        let kept = (0 ... 600).map { i in
            Preset(raw: ["id": .string("p\(i)"), "value": .int(i - 300), "op": .string(i % 2 == 1 ? "add" : "set")])
        }
        #expect(stored(Drafts.deserializePresets(kept, scale: 2, measured: heat)) == (0 ... 600).map { Double($0 - 300) },
                "every stored one comes back to the same integer")
        let more = Drafts.deserializePresets(Self.presets(#"[{"value":100,"op":"add"}]"#), scale: 2, measured: heat)
        #expect(Double(more[0].value).map { abs($0 - 1.8) < 1e-9 } == true, "a stored degree more reads 1.8 °F, not 33.8")

        var bath = TrackerDraft.empty
        (bath.substrate, bath.inputMethod, bath.name) = (.number, .value, "Bath")
        (bath.config.dimension, bath.config.unitPick) = ("temperature", "°F")
        bath.config.presets = [PresetRow(id: "a", value: "1", op: .add), PresetRow(id: "c", value: "68")]
        #expect(Self.readBack(bath)["quick picks"] == "1 · 68", "read back as typed")
        #expect(TrackerForm.previewModel(bath, viewer: Self.metric, locale: Self.locale).card.picks == ["1 °F", "68 °F"])
    }

    @Test func whatAnAmountMeasures() {
        func run(_ config: String, _ extra: String = "{}") -> TrackerDraft {
            TrackerDraft(js: ["substrate": "number", "inputMethod": "value", "name": "Run", "config": .object(Self.object(config))]
                .merging(Self.object(extra)) { $1 })
        }
        let mi = #"{"dimension":"distance","unitPick":"mi","unit":"km","scale":2,"presets":[{"id":"p","label":"Easy","value":"3.1","op":"set"}]}"#
        let base = Self.object(#"{"name":"Run","inputMethod":"value","dimension":"distance","unit":"m","scale":3,"presets":[{"id":"p","value":4988966,"op":"set","label":"Easy"}]}"#)
        #expect(Self.built(run(mi), .imperial) == base)
        #expect(Self.built(run(mi), .metric) == base.merging(["unitOverride": "mi"]) { $1 })
        // A pick that isn't one of its units falls back to the system's.
        let nopick = Self.built(run(#"{"dimension":"distance","unitPick":"kg","presets":[{"id":"p","value":"5","op":"set"}]}"#))
        #expect(nopick["unitOverride"] == nil && Self.picks(nopick) == [[5_000_000, "set"]])
        // A connected draft, a count, a yes or no and a rating never measure.
        let conn = Self.built(run(mi, #"{"connection":{"collection":"app.bsky.feed.post","metric":"count"}}"#))
        #expect(conn["dimension"] == nil && conn["unit"] == "km" && conn["scale"] == 2)
        for input in ["counter", "toggle", "rating"] {
            #expect(Self.built(run(mi, #"{"inputMethod":"\#(input)"}"#))["dimension"] == nil)
        }
        #expect(Self.built(run(#"{"unit":" km ","scale":"1","presets":[{"id":"p","value":"3","op":"set"}]}"#))
            == Self.object(#"{"name":"Run","inputMethod":"value","unit":"km","scale":1,"presets":[{"id":"p","value":30,"op":"set"}]}"#))
        // A form's measured column, pinned, and the total it makes measure.
        let lifts = TrackerDraft(#"{"substrate":"dataset","name":"Lifts","config":{"fields":[{"label":"Reps","type":"number"},{"id":"w","label":"Weight","type":"number","scale":1,"required":true,"dimension":"mass","unitPick":"kg"}],"rollups":[{"label":"Volume","expr":"reps * weight"}]}}"#)
        let fields = Self.built(lifts, .imperial)
        #expect(fields["fields"]?.arrayValue?.last
            == ["key": "weight", "label": "Weight", "type": "number", "required": true, "dimension": "mass", "unit": "g", "scale": 1, "unitOverride": "kg"])
        #expect(fields["rollups"] == [["key": "volume", "expr": "reps * weight", "label": "Volume", "dimension": "mass", "unit": "g"]])
    }

    @Test func measuredReadBacks() {
        func read(_ d: TrackerDraft) -> String { Drafts.previewReading(d, viewer: Self.imperial, locale: Self.locale) }
        var run = TrackerDraft(#"{"substrate":"number","inputMethod":"value","name":"Run","config":{"dimension":"distance","unitPick":"mi"},"goal":{"type":"reach","aggregation":"sum","targetValue":100000000}}"#)
        #expect(read(run) == "62.14 mi")
        #expect(Drafts.summaryLine(run, viewer: Self.imperial, locale: Self.locale) == "Run · mi · reach 62.14")
        run.config.presets = [PresetRow(id: "a", value: "3.1")]
        let rb = Self.readBack(run, Self.imperial)
        #expect(rb["unit"] == "mi · distance" && rb["quick picks"] == "3.1")
        run.config.unitPick = "km"
        #expect(read(run) == "100 km")
        let lifts = TrackerDraft(#"{"substrate":"dataset","name":"Lifts","config":{"fields":[{"label":"Reps","type":"number"},{"label":"Weight","type":"number","scale":1,"dimension":"mass","unitPick":"kg"}],"rollups":[{"label":"Volume","expr":"reps * weight"}]},"goal":{"type":"reach","basis":"rollup","key":"volume","aggregation":"sum","targetValue":4535924}}"#)
        #expect(read(lifts) == "10,000 lb")
    }

    @Test func aPastedSpecCarriesItsMeasure() throws {
        let value = Self.object(#"{"name":"Run","inputMethod":"value","dimension":"distance","unit":"m","scale":3,"unitOverride":"mi","presets":[{"id":"a","label":"Easy","value":5000000,"op":"set"}],"goal":{"type":"reach","basis":"value","aggregation":"sum","direction":"increase","targetValue":100000000}}"#)
        let text = Spec.serialize(TrackerRef(uri: "at://did:plc:test/app.ethogram.number/mrun", rkey: "mrun",
                                             collection: Substrate.number.collection.nsid, value: value), cal: Self.cal)
        #expect(text.contains("\nmeasures: distance\n") && text.contains("\nunit pin: mi\n") && text.contains("\npreset: Easy = 5000\n"))
        for system in UnitSystem.allCases {
            let d = try Self.fromSpec(text, system)
            #expect(d.config.dimension == "distance" && d.config.unitPick == "mi" && d.config.unit == nil)
            let rebuilt = Self.built(d, system)
            #expect(rebuilt["unit"] == "m" && rebuilt["scale"] == 3)
            #expect(rebuilt["unitOverride"] == (system == .metric ? "mi" : nil))
            #expect(Self.picks(rebuilt) == [[5_000_000, "set"]])
            #expect(rebuilt["goal"]?.objectValue?["targetValue"] == 100_000_000)
        }
        let column = Self.object(#"{"name":"Lifts","inputMethod":"form","fields":[{"key":"weight","label":"Weight","type":"number","dimension":"mass","unit":"g","scale":1,"unitOverride":"lb"}]}"#)
        let lifts = Spec.serialize(TrackerRef(uri: "at://did:plc:test/app.ethogram.dataset/l", rkey: "l",
                                              collection: Substrate.dataset.collection.nsid, value: column), cal: Self.cal)
        let row = try #require(Self.fromSpec(lifts).config.fields?.first)
        #expect(row.dimension == "mass" && row.unitPick == "lb")

        // Measured: a pin, a pick it can't read, a goal in the base unit.
        let parsed = Spec.parse("name: Run\nsubstrate: number\ninput: value\nmeasures: distance\nunit pin: mi\npreset: 5\ngoal: reach 20 sum week", cal: Self.cal)
        #expect(parsed.ok && parsed.errors == [#"Preset "5": write it as a name, =, then a number."#])
        #expect(parsed.value.config.raw == ["unit": "m", "dimension": "distance", "unitOverride": "mi", "scale": 3])
        #expect(parsed.value.goal?.raw == ["type": "reach", "aggregation": "sum", "targetValue": 20000])
        for system in UnitSystem.allCases {
            let d = try #require(Drafts.draftFromSpec(parsed, system: system))
            #expect(d.config == DraftConfig(scale: 2, dimension: "distance", unitPick: "mi"))
        }
        let d = try #require(Drafts.draftFromSpec(parsed, system: .metric))
        let rows = Drafts.specReadBack(d, viewer: Self.metric, cal: Self.cal, locale: Self.locale)
        #expect(rows.map { [$0.key, $0.value] } == [["name", "Run"], ["kind", "number · value"], ["unit", "mi · distance"],
                                                    ["goal", "reach 20 sum"], ["colour", "None"], ["who sees it", "Your default"]])
        #expect(Self.built(d)["unitOverride"] == "mi" && Self.built(d)["goal"]?.objectValue?["targetValue"] == 20000)
    }

    /// A measured paste with a pick, in each system, and a column's pin.
    @Test func aPastedMeasure() throws {
        let text = "name: Run\ninput: value\nmeasures: distance\npreset: Easy = 5000\ngoal: reach 20000 sum per week"
        let goal = Self.object(#"{"type":"reach","aggregation":"sum","period":"week","targetValue":20000000}"#)
        for (system, viewer, unit, pick, shown) in [
            (UnitSystem.metric, Self.metric, "km", "5", "5"),
            (.imperial, UnitsViewer(system: .imperial, did: Self.metric.did), "mi", "3.1068559611866697", "3.11"),
        ] {
            let d = try Self.fromSpec(text, system)
            #expect(d.config.dimension == "distance" && d.config.unitPick == unit && d.config.scale == 2 && d.config.unit == nil)
            #expect(d.config.presets?.map { [$0.label, $0.value, $0.op.rawValue] } == [["Easy", pick, "set"]])
            #expect(d.goal?.raw == goal)
            let rows = Drafts.specReadBack(d, viewer: viewer, cal: Self.cal, locale: Self.locale)
            #expect(rows.map { [$0.key, $0.value] } == [
                ["name", "Run"], ["kind", "number · value"], ["unit", "\(unit) · distance"], ["quick picks", shown],
                ["goal", "reach 20000 sum per week"], ["colour", "None"], ["who sees it", "Your default"],
            ])
        }
        var built = try Self.built(Self.fromSpec(text)), picks = try #require(built["presets"]?.arrayValue)
        #expect(picks.count == 1)
        var pick = try #require(picks.popLast()?.objectValue)
        pick["id"] = nil
        #expect(pick == ["value": 5_000_000, "op": "set", "label": "Easy"])
        built["presets"] = nil
        #expect(built == ["name": "Run", "inputMethod": "value", "dimension": "distance", "unit": "m", "scale": 3, "goal": .object(goal)])

        let row = try #require(Self.fromSpec("name: X\nsubstrate: dataset\ncolumn: Weight - number g (1 dp) measures mass pin lb").config.fields?.first)
        #expect(row.key == "weight" && row.label == "Weight" && row.type == "number" && row.unit == "")
        #expect(row.scale == 1 && row.dimension == "mass" && row.unitPick == "lb")
    }

    // MARK: - An amount given a measure (generated, `vec/form.mjs`)

    /// `amount`: the Run of §5.2's second table.
    static let amount: TrackerDraft = {
        var d = TrackerForm.pickKind(.empty, .amount, viewer: metric)
        d.name = "Run"
        d.config = DraftConfig(unit: "km", scale: 1, presets: [PresetRow(id: "a", value: "5"), PresetRow(id: "b", value: "10")])
        d.goal = Goal(raw: object(#"{"type":"reach","aggregation":"sum","targetValue":200,"period":"week","scope":"current"}"#))
        return d
    }()
    static let km = TrackerForm.setMeasure(amount, "distance", unit: "km", system: .metric)
    static let mi = TrackerForm.setMeasureUnit(km, "mi", system: .metric)

    @Test func measuringAnAmount() {
        let config = Self.object(#"{"unit":"km","scale":1,"presets":[{"id":"a","value":"5","op":"set"},{"id":"b","value":"10","op":"set"}],"dimension":"distance","unitPick":"km"}"#)
        #expect(Self.km.config == DraftConfig(js: config))
        let fields = Self.object(#"{"name":"Run","inputMethod":"value","dimension":"distance","unit":"m","scale":3,"presets":[{"id":"a","value":5000000,"op":"set"},{"id":"b","value":10000000,"op":"set"}],"goal":{"type":"reach","aggregation":"sum","targetValue":20000000,"period":"week","scope":"current"}}"#)
        #expect(Self.built(Self.km) == fields)
        #expect(Self.built(Self.km, .imperial) == fields.merging(["unitOverride": "km"]) { $1 })
        #expect(Self.mi.config.presets?.map(\.value) == ["3.1068559611866697", "6.2137119223733395"])
        #expect(Self.built(Self.mi) == fields.merging(["unitOverride": "mi"]) { $1 })
        #expect(Self.built(Self.mi, .imperial) == fields)
        func words(_ d: TrackerDraft) -> [String] {
            [Drafts.summaryLine(d, viewer: Self.metric, locale: Self.locale), Drafts.previewReading(d, viewer: Self.metric, locale: Self.locale)]
        }
        #expect(words(Self.km) == ["Run · km · reach 20 a week", "20 km a week"])
        #expect(words(Self.mi) == ["Run · mi · reach 12.43 a week", "12.43 mi a week"])
    }

    @Test func connectingDropsTheMeasure() {
        let conn = Drafts.withConnection(Self.km, viewer: Self.metric)
        #expect(conn.config == DraftConfig(unit: "km", scale: 1, presets: [PresetRow(id: "a", value: "5"), PresetRow(id: "b", value: "10")]))
        #expect(conn.goal?.raw["targetValue"] == 200 && conn.inputMethod == .value)
        #expect(conn.connection?.raw == ["metric": "count", "dateField": "createdAt"])
        let auto = TrackerForm.pickKind(Self.km, .auto, viewer: Self.metric)
        #expect(auto.config == conn.config && auto.goal == conn.goal)

        // A plan's checkpoints move with its target (D-30).
        var plan = Self.amount
        plan.goal = Goal(raw: Self.object(#"{"type":"reach","aggregation":"sum","targetValue":2000,"checkpoints":[{"value":500,"date":"2026-06-30T12:00:00.000Z"},{"value":1000,"name":"Half"}]}"#))
        let far = TrackerForm.setMeasure(plan, "distance", unit: "km", system: .metric)
        #expect(far.goal?.raw == Self.object(#"{"type":"reach","aggregation":"sum","targetValue":200000000,"checkpoints":[{"value":50000000,"date":"2026-06-30T12:00:00.000Z"},{"value":100000000,"name":"Half"}]}"#))
        #expect(Drafts.withConnection(far, viewer: Self.metric).goal == plan.goal)
        let miles = Drafts.withConnection(TrackerForm.setMeasureUnit(far, "mi", system: .metric), viewer: Self.metric)
        #expect(miles.config.presets?.map(\.value) == ["3.1068559611866697", "6.2137119223733395"])
        #expect(miles.goal?.raw == Self.object(#"{"type":"reach","aggregation":"sum","targetValue":1243,"checkpoints":[{"value":311,"date":"2026-06-30T12:00:00.000Z"},{"value":621,"name":"Half"}]}"#))
        // A count's figures never move.
        var count = Self.km
        count.goal = Goal(raw: Self.object(#"{"type":"reach","basis":"count","targetValue":20,"checkpoints":[{"value":5}]}"#))
        #expect(Drafts.withConnection(count, viewer: Self.metric).goal == count.goal)
    }

    @Test func aRunningWorkout() throws {
        for system in UnitSystem.allCases {
            let viewer = UnitsViewer(system: system, did: "did:plc:me")
            let run = TrackerForm.pickSport(TrackerForm.pickKind(.empty, .workout, viewer: viewer), "run", system: system)
            let f = Self.built(run, system)
            #expect(f["name"] == "Running" && f["color"] == "brick" && f["inputMethod"] == "form")
            // Its sport's emoji comes with it (D-37): 🏃.
            #expect(f["icon"] == "\u{1F3C3}")
            #expect(f["entryMode"] == "workout" && f["sport"] == "run")
            let sport = try #require(Workout.getSport("run"))
            // Its heart rate, unanswered, is kept off the profile (D-35).
            let columns: JSONObject = ["entryMode": "workout", "fields": .array(Workout.workoutColumns(sport).map(JSONValue.object))]
            #expect(f["fields"] == HealthData.withHeartVisibility(columns, nil)["fields"])
            #expect(f["metrics"]?.arrayValue?.map { $0.objectValue?["key"] }
                == ["this-weeks-distance", "pace-this-month", "longest-run", "runs-this-week"])
            // name, icon, color, inputMethod, entryMode, sport, fields, metrics.
            #expect(f.count == 8)
        }
    }

    // MARK: - Private columns, routes, a plan and a library in the record

    @Test func columnVisibilityAndRoutes() {
        let text = #"{"substrate":"dataset","inputMethod":"form","config":{"entryMode":"workout","sport":"run","routes":{"visibility":"private"},"fields":[{"key":"distance","label":"Distance","type":"number","dimension":"distance","unitPick":"km"},{"key":"hr","label":"Heart rate","type":"number","unit":"bpm","visibility":"private"},{"key":"cadence","label":"Cadence","type":"number","unit":"spm","visibility":"unlisted"}]}}"#
        let open = Self.built(Self.base(text))
        #expect(open["fields"]?.arrayValue?.map { $0.objectValue?["visibility"] } == [nil, "private", "unlisted"])
        #expect(open["routes"] == ["visibility": "private"])
        // In a space every column is private already, and routes are never on.
        var inSpace = Self.base(text)
        inSpace.space = StoreVectors.personal
        #expect(Self.built(inSpace)["fields"]?.arrayValue?.map { $0.objectValue?["visibility"] } == [nil, nil, nil])
        #expect(Self.built(inSpace)["routes"] == nil)
        // A plain form has no routes.
        var plain = Self.base(text)
        plain.config.entryMode = nil
        #expect(Self.built(plain)["routes"] == nil && Self.built(plain)["entryMode"] == nil)
        // The draft's `space` is never written.
        #expect(Self.built(inSpace)["space"] == nil)
    }

    @Test func metricsAndAPlanGoThrough() {
        let text = #"{"substrate":"number","inputMethod":"value","config":{"unit":"books","scale":0},"goal":{"type":"reach","aggregation":"sum","targetValue":24,"countFrom":"start","startDate":"2026-01-01T12:00:00.000Z","deadline":"2026-12-31T12:00:00.000Z","checkpoints":[{"value":10,"date":"2026-06-30T12:00:00.000Z"},{"value":20,"name":"Almost there"}]},"metrics":[{"key":"m","label":"","basis":"value","aggregation":"sum","period":"month"},{"key":"m2","label":"Mine","basis":"value","aggregation":"max","period":"all","goal":{"type":"reach","direction":"increase","targetValue":5}}]}"#
        let f = Self.built(Self.base(text))
        #expect(f["goal"] == .object(Self.base(text).goal?.raw ?? [:]))
        // A metric with no name is given the one it offers.
        #expect(f["metrics"]?.arrayValue?.map { $0.objectValue?["label"] } == ["This month’s total", "Mine"])
        #expect(f["metrics"]?.arrayValue?.last?.objectValue?["goal"] == ["type": "reach", "direction": "increase", "targetValue": 5])
        // A list keeps none.
        var list = Self.base(text)
        list.substrate = .list
        list.inputMethod = .note
        #expect(Self.built(list)["metrics"] == nil)
    }

    @Test func aLibraryTracker() {
        let now = Self.cal.make(2026, 11, 17, 12, 0)
        let books = TrackerForm.pickKind(.empty, .books, viewer: Self.metric)
        #expect(Self.built(books, now: now) == Self.object(#"{"name":"Books","icon":"📚","inputMethod":"value","connection":{"collection":"buzz.bookhive.book","metric":"count","dateField":"finishedAt","filters":[{"path":"status","op":"eq","equals":"buzz.bookhive.defs#finished"}],"connectedAt":"2026-12-17T12:00:00.000Z"},"unit":"books","scale":0}"#))
    }

    @Test func namePlaceholders() {
        #expect(Drafts.namePlaceholder(.number, .toggle) == "Floss")
        #expect(Drafts.namePlaceholder(.list, .note) == "Garden log")
        #expect(Drafts.namePlaceholder(.project, nil) == "Kitchen reno")
        #expect(Drafts.namePlaceholder(nil, nil) == "Tracker")
    }
}
