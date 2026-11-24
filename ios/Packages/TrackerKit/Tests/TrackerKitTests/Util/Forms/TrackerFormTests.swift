import Foundation
import Testing
@testable import TrackerKit

/// `TrackerForm` against utils/trackerForm.js: 05 §5.3's vectors, the groups
/// of check-tracker-form that read this file (in its order), and (in
/// `TrackerFormTests+JS.swift`) the JS's own answers over drafts, stored
/// trackers and the smaller exports.
///
/// Not here: check-tracker-form's `goalPeriod` and `goalPeriods` rows
/// (trackerSettings.js, `TrackerSettingsTests`), and the rows that read
/// `boardTiles.tileModel` or `rowReading` over `previewTracker`'s answer
/// (`BoardTiles` is unit 2k2's): the tracker they read is checked here.
@Suite struct TrackerFormTests {
    static let cal = JSCalendar(timeZone: TimeZone(identifier: "Europe/London")!)
    static let locale = Locale(identifier: "en_US")
    static let empty = TrackerDraft.empty

    /// `generateRkey()` for a test: `id1`, `id2`, ... from a fresh count.
    final class Counter: @unchecked Sendable {
        private var n = 0
        func next() -> String {
            n += 1
            return "id\(n)"
        }
    }

    static func pick(_ d: TrackerDraft, _ id: KindID) -> TrackerDraft {
        let counter = Counter()
        return TrackerForm.pickKind(d, id, newId: counter.next)
    }

    static func goal(_ raw: JSONObject) -> Goal {
        Goal(raw: raw)
    }

    static func tracker(_ substrate: Substrate, _ rkey: String, _ value: JSONObject, did: String = "did:plc:me", space: String? = nil) -> TrackerRef {
        let collection = substrate.collection.nsid
        return RepoRecord(uri: buildAtUri(did: did, collection: collection, rkey: rkey), rkey: rkey, collection: collection, space: space,
                          value: value)
    }

    static func draft(_ t: TrackerRef) -> TrackerDraft {
        let counter = Counter()
        return TrackerForm.draftFromTracker(t, cal: cal, newId: counter.next)
    }

    static func patch(_ initial: TrackerDraft, _ d: TrackerDraft, _ t: TrackerRef, _ locks: Locks? = nil) -> RecordPatch {
        TrackerForm.settingsPatch(initial, d, t, locks, cal: cal, newId: { "new" })
    }

    static func fields(_ d: TrackerDraft) -> JSONObject {
        Drafts.buildFields(d, now: TrackerForm.epoch, cal: cal, newId: { "new" })
    }

    static func line(_ goal: JSONObject?, _ shape: DraftShape) -> String {
        TrackerForm.goalLine(for: goal.map(Goal.init(raw:)), shape: shape, locale: locale)
    }

    // MARK: kinds: plain words, each maps to one substrate and input

    @Test func kindsArePlainWords() throws {
        #expect(TrackerForm.kinds.count == 9)
        // The web's kinds, then the app's own `health` (00 §3.14).
        #expect(TrackerForm.kinds.map(\.id) + [TrackerForm.autoKind.id, .health] == KindID.allCases)
        let codeWords = ["substrate", "number", "dataset", "list", "toggle", "counter", "scorecard", "composer", "inputmethod"]
        for k in TrackerForm.kinds + [TrackerForm.autoKind] {
            // /\b(…)\b/i over "title sub": a whole word, in any case.
            let words = "\(k.title) \(k.sub)".lowercased().split { !($0.isLetter || $0.isNumber || $0 == "_") }.map(String.init)
            #expect(!words.contains { codeWords.contains($0) }, "no code words in \(k.title): \(k.sub)")
            #expect(!"\(k.title) \(k.sub)".contains("\u{2014}"), "no em dash in \(k.title)")
        }
        let want: [(KindID, Substrate, InputMethod?)] = [
            (.yesno, .number, .toggle), (.count, .number, .counter), (.amount, .number, .value), (.rating, .number, .rating),
            (.time, .time, .clock), (.notes, .list, .note), (.form, .dataset, .form), (.project, .project, nil), (.game, .game, .scorecard),
        ]
        for (id, substrate, input) in want {
            let d = Self.pick(Self.empty, id)
            #expect(d.substrate == substrate && d.inputMethod == input, "\(id) is \(substrate)/\(String(describing: input))")
            #expect(TrackerForm.kindOf(d) == id, "kindOf reads \(id) back")
        }
        let auto = Self.pick(Self.empty, .auto)
        #expect(auto.substrate == .number && auto.inputMethod == .value && auto.connection != nil)
        #expect(TrackerForm.kindOf(auto) == .auto)
        #expect(Self.pick(Self.pick(Self.empty, .yesno), .auto).inputMethod == .value, "auto from a yes or no becomes an amount")
        #expect(TrackerForm.kind(byId: "count")?.presetId == "counter")
        #expect(TrackerForm.kind(byId: "auto") == TrackerForm.autoKind)
        #expect(TrackerForm.kind(byId: "toString") == nil)
        #expect(TrackerForm.kindOf(Self.empty) == nil)
    }

    // MARK: the app's own Apple Health kind (00 §3.14, 25 §3.2)

    @Test func theHealthKindIsWhatTheJSMakesOfAnIdItDoesNotKnow() {
        // kindById('health') is null and pickKind(d, 'health') is d.
        #expect(TrackerForm.kind(.health) == nil)
        #expect(TrackerForm.kind(byId: "health") == nil)
        #expect(KindID(rawValue: "health") == .health)
        #expect(Self.pick(Self.empty, .health) == Self.empty)
        var d = Self.pick(Self.empty, .count)
        d.name = "Steps"
        #expect(Self.pick(d, .health) == d)
        #expect(TrackerForm.kindOf(Self.pick(d, .health)) == .count)
        let auto = Self.pick(Self.empty, .auto)
        #expect(Self.pick(auto, .health) == auto)
        // kindOf never answers it, whatever the draft.
        for id in KindID.allCases { #expect(TrackerForm.kindOf(Self.pick(Self.empty, id)) != .health) }
    }

    // MARK: a kind rides FlowRoute.newTracker, so it is Codable (00 §3.14)

    @Test func aKindEncodesAsItsRawValue() throws {
        #expect(String(decoding: try JSONEncoder().encode(KindID.auto), as: UTF8.self) == "\"auto\"")
        #expect(try JSONDecoder().decode(KindID.self, from: Data("\"auto\"".utf8)) == .auto)
        for id in KindID.allCases {
            let data = try JSONEncoder().encode(id)
            #expect(String(decoding: data, as: UTF8.self) == "\"\(id.rawValue)\"")
            #expect(try JSONDecoder().decode(KindID.self, from: data) == id)
        }
        #expect(throws: DecodingError.self) { try JSONDecoder().decode(KindID.self, from: Data("\"timer\"".utf8)) }
        // 00 §3.14's route case, synthesized: it compiles only while KindID is Codable.
        let route = RouteProbe.newTracker(step: .details, kind: .health, startIn: nil)
        #expect(try JSONDecoder().decode(RouteProbe.self, from: try JSONEncoder().encode(route)) == route)
    }

    /// The shape of 00 §3.14's `FlowRoute.newTracker` (the app's own enum).
    enum RouteProbe: Hashable, Codable, Sendable {
        case newTracker(step: NewTrackerStep, kind: KindID?, startIn: TrackerDestination?)
    }

    // MARK: picking a kind keeps what was typed; re-picking keeps the tuned draft

    @Test func pickingAKindKeepsWhatWasTyped() {
        var d = Self.pick(Self.empty, .amount)
        d.name = "Run"
        d.color = "brick"
        d.prompt = "How far did you run?"
        d.config.unit = "km"
        d.config.scale = 1
        d.goal = Self.goal(["type": "reach", "targetValue": 200])
        #expect(Self.pick(d, .amount) == d, "re-picking the same kind returns the same draft")
        let other = Self.pick(d, .count)
        #expect(other.name == "Run" && other.color == "brick" && other.prompt == "How far did you run?")
        #expect(other.goal == nil && other.config.unit == nil, "and drops the goal and the old settings")
        let form = Self.pick(Self.empty, .form)
        #expect(form.config.fields?.count == 1 && form.config.fields?.first?.id == "id1", "a form starts with one column to fill in")
        let game = Self.pick(Self.empty, .game)
        #expect(game.config.roundFields?.isEmpty == false && game.config.roundFields?.allSatisfy { !$0.id.isEmpty } == true,
                "a game's columns become editor rows")
        let project = Self.pick(Self.empty, .project)
        #expect(project.config.milestones == [MilestoneRow(id: "id1", title: "")], "a project starts with one step")
    }

    // MARK: notes: a line, a page, a word

    @Test func notesALineAPageAWord() {
        let d = Self.pick(Self.empty, .notes)
        let choice = TrackerForm.setNoteStyle(d, .choice)
        #expect(choice.inputMethod == .choice && choice.config.vocabulary == [], "pick a word gets a word list")
        #expect(TrackerForm.setNoteStyle(d, .composer).inputMethod == .composer)
        #expect(TrackerForm.setNoteStyle(d, .clock) == d, "an input another substrate owns is refused")
        #expect(TrackerForm.kindOf(choice) == .notes)
        #expect(TrackerForm.inputWords(TrackerForm.setNoteStyle(d, .composer)) == "A page")
        #expect(TrackerForm.noteStyles.map(\.label) == ["A line", "A page", "Pick a word"])
        #expect(TrackerForm.numberInputs.map(\.label) == ["Yes or no", "A count", "An amount", "A rating"])
        #expect(TrackerForm.inputWords(Self.pick(Self.empty, .auto)) == "Counted from another app")
        #expect(TrackerForm.inputWords(Self.empty) == "A tracker")
    }

    // MARK: precision and the goal

    @Test func precisionAndTheGoal() {
        #expect(TrackerForm.precisionOptions(current: 0).map(\.label) == ["5", "5.2", "5.25"])
        #expect(TrackerForm.precisionOptions(current: 3).count == 4)
        #expect(TrackerForm.precisionOptions(current: 3).last == PrecisionOption(value: 3, label: "5.250"))
        var d = Self.pick(Self.empty, .amount)
        d.name = "Run"
        d.goal = Self.goal(["type": "reach", "aggregation": "sum", "targetValue": 20, "period": "week"])
        let d1 = TrackerForm.setPrecision(d, 1)
        #expect(d1.config.scale == 1 && d1.goal?.raw["targetValue"] == 200, "20 km at 0 decimals is 200 at 1")
        #expect(TrackerForm.setPrecision(d1, 1) == d1, "no change, same draft")
        #expect(TrackerForm.rescaleGoal(Self.goal(["type": "range", "min": 70, "max": 90]), from: 1, to: 0)?.raw["min"] == 7)
        #expect(TrackerForm.rescaleGoal(Self.goal(["type": "reach", "targetValue": 20]), from: 0, to: 1)?.raw["targetValue"] == 200)
    }

    // MARK: what stops Next

    @Test func whatStopsNext() {
        let amount = Self.pick(Self.empty, .amount)
        var run = amount
        run.name = "Run"
        #expect(TrackerForm.stepBlocker(.kind, Self.empty) == "Pick a kind to continue")
        #expect(TrackerForm.stepBlocker(.kind, amount) == "")
        #expect(TrackerForm.stepBlocker(.details, amount) == "Name it to continue")
        #expect(TrackerForm.stepBlocker(.details, run) == "")
        #expect(TrackerForm.stepBlocker(.goal, amount) == "" && TrackerForm.stepBlocker(.who, amount) == "")
        var form = Self.pick(Self.empty, .form)
        form.name = "Strength"
        #expect(TrackerForm.stepBlocker(.details, form) == "Name your column to continue")
        var rating = Self.pick(Self.empty, .rating)
        rating.name = "Mood"
        rating.config = DraftConfig(rating: RatingDraft(min: 5, max: 1))
        #expect(TrackerForm.stepBlocker(.details, rating).hasPrefix("Make the top"))
        var auto = Self.pick(Self.empty, .auto)
        auto.name = "Posts"
        #expect(TrackerForm.stepBlocker(.details, auto) == "Pick where it counts from to continue")
        auto.connection?.collection = "posts"
        #expect(TrackerForm.stepBlocker(.details, auto).hasPrefix("Name the records"))
        auto.connection?.collection = "app.bsky.feed.post"
        #expect(TrackerForm.stepBlocker(.details, auto) == "")
        #expect(TrackerForm.reachableStep(.goal, Self.empty) == .kind)
        #expect(TrackerForm.reachableStep(.goal, amount) == .details)
        #expect(TrackerForm.reachableStep(.who, run) == .who)
        #expect(["", "details", "/who/", "all"].map(TrackerForm.step(forPath:)) == ["kind", "details", "who", "all"])
        #expect(TrackerForm.step(forPath: "nope") == nil)
        #expect(["kind", "goal", "all"].map(TrackerForm.path(for:)) == ["", "goal", "all"])
        #expect(TrackerForm.steps.map(\.id) == FormStep.allCases)
        #expect(TrackerForm.steps.map(\.hint) == ["", "", "Optional", "Check-in and sharing"])
    }

    // MARK: the step list says what was chosen

    @Test func theStepListSaysWhatWasChosen() {
        var d = Self.pick(Self.empty, .amount)
        d.name = "Run"
        d.config = DraftConfig(unit: "km", scale: 1)
        #expect(TrackerForm.stepValue(.kind, d, locale: Self.locale) == "An amount")
        #expect(TrackerForm.stepValue(.details, d, locale: Self.locale) == "Run")
        #expect(TrackerForm.stepValue(.goal, d, locale: Self.locale) == "No goal")
        var withGoal = d
        withGoal.goal = Self.goal(["type": "reach", "aggregation": "sum", "targetValue": 200, "period": "week", "scope": "current"])
        #expect(TrackerForm.stepValue(.goal, withGoal, locale: Self.locale) == "20 km a week, in total")
        #expect(TrackerForm.stepValue(.who, d, visibility: .unlisted, locale: Self.locale) == "Off your profile")
        #expect(TrackerForm.stepValue(.who, d, space: "at://x", locale: Self.locale) == "A private space")
    }

    // MARK: goal lines

    @Test func goalLines() {
        let run = DraftShape(substrate: .number, inputMethod: .value, unit: "km", scale: 1)
        var hrs = run
        hrs.unit = "hrs"
        var kg = run
        kg.unit = "kg"
        var coffees = run
        coffees.unit = "coffees"
        #expect(Self.line(["type": "streak", "cadence": ["frequency": "daily"]], run) == "Every day")
        #expect(Self.line(["type": "streak", "cadence": ["frequency": "weekly", "timesPerPeriod": 3]], run) == "3 times a week")
        #expect(Self.line(["type": "reach", "aggregation": "mean", "targetValue": 80], hrs) == "8 hrs a day on average")
        #expect(Self.line(["type": "reach", "aggregation": "latest", "targetValue": 715], kg) == "71.5 kg, the latest one")
        #expect(Self.line(["type": "reach", "aggregation": "sum", "targetValue": 1000], run) == "100 km in all")
        #expect(Self.line(["type": "reach", "aggregation": "latest", "targetValue": 8], DraftShape(substrate: .number, inputMethod: .counter, unit: "glasses"))
            == "8 glasses a day")
        #expect(Self.line(["type": "reach", "aggregation": "latest", "targetValue": 8, "cadence": ["frequency": "daily"]],
                          DraftShape(substrate: .number, inputMethod: .value, unit: "glasses")) == "8 glasses a day")
        #expect(Self.line(["type": "range", "min": 70, "max": 90], hrs) == "7 to 9 hrs")
        #expect(Self.line(["type": "limit", "targetValue": 20, "cadence": ["frequency": "daily"]], coffees) == "Under 2 coffees a day")
        #expect(Self.line(["type": "reach", "basis": "count", "targetValue": 10], DraftShape(substrate: .list)) == "10 entries in all")
        #expect(Self.line(["type": "limit", "targetValue": 0, "cadence": ["frequency": "daily"]], DraftShape(substrate: .number, inputMethod: .toggle))
            == "Not once a day")
        #expect(Self.line(["type": "reach", "aggregation": "sum", "targetValue": 18000, "period": "week"], DraftShape(substrate: .time))
            == "5h a week, in total")
        let ds = DraftShape(substrate: .dataset, fields: [FieldDef(raw: ["key": "weight", "label": "Weight", "type": "number", "unit": "kg", "scale": 1])])
        #expect(Self.line(["type": "reach", "basis": "field", "key": "weight", "aggregation": "latest", "targetValue": 1000], ds) == "100 kg, the latest one")
        #expect(Self.line(nil, run) == "")
    }

    // MARK: default goals start on something real

    @Test func defaultGoalsStartOnSomethingReal() {
        let run = DraftShape(substrate: .number, inputMethod: .value, scale: 1)
        let r = TrackerForm.defaultGoal(.reach, shape: run)?.raw
        #expect(r?["targetValue"] == 100 && r?["period"] == "week" && r?["aggregation"] == "sum")
        #expect(TrackerForm.defaultGoal(.reach, shape: DraftShape(substrate: .list))?.raw["basis"] == "count")
        #expect(TrackerForm.defaultGoal(.reach, shape: DraftShape(substrate: .number, inputMethod: .rating)) == nil)
        #expect(TrackerForm.defaultGoal(.limit, shape: DraftShape(substrate: .time))?.raw["targetValue"] == 3600)
        #expect(TrackerForm.defaultGoal(.streak, shape: DraftShape(substrate: .number))?.raw["cadence"] == ["frequency": "daily"])
    }

    // MARK: ideas search

    @Test func ideasSearch() throws {
        let presets = OnboardingPresets.presets
        let water = TrackerForm.searchIdeas("water", presets)
        #expect(water.first?.name == "Water", "\"water\" finds Water first (\(water.map(\.name)))")
        #expect(TrackerForm.searchIdeas("sleep", presets).contains { $0.name == "Sleep" })
        #expect(TrackerForm.searchIdeas("w", presets).isEmpty, "one letter is not a search")
        let names = TrackerForm.searchIdeas("read", presets, limit: 20).map { $0.name.lowercased() }
        #expect(Set(names).count == names.count, "each idea once")
        let preset = try #require(OnboardingPresets.preset("gen-water"))
        let counter = Counter()
        let d = try #require(TrackerForm.draftFromIdea(preset, now: JSCataloguesFixture.pinned, newId: counter.next))
        #expect(d.name == "Water" && TrackerForm.kindOf(d) == .count && d.config.unit == "glasses")
        #expect(TrackerForm.ideaWords(preset) == "A count \u{B7} glasses")
        #expect(d.visibility == nil, "an idea leaves visibility to the account default")
        #expect(TrackerForm.draftFromIdea(nil, now: JSCataloguesFixture.pinned, newId: counter.next) == nil)
        #expect(TrackerForm.ideaWords(nil) == "")
    }

    // MARK: the preview

    @Test func thePreview() {
        var d = Self.pick(Self.empty, .amount)
        d.name = "Run"
        d.color = "brick"
        d.prompt = "How far did you run?"
        d.config = DraftConfig(unit: "km", scale: 1, presets: [PresetRow(id: "a", value: "5"), PresetRow(id: "b", value: "10")])
        let m = TrackerForm.previewModel(d, locale: Self.locale)
        #expect(m.question == "How far did you run?")
        #expect(m.card.kind == .amount && m.card.value == "0.0" && m.card.unit == "km")
        #expect(m.card.picks == ["5 km", "10 km"])
        #expect(m.tile.unit == "km this week" && m.row.action == "Log")
        #expect(m.row.subtitle == "No goal yet")
        var blank = d
        blank.prompt = ""
        #expect(TrackerForm.previewModel(blank, locale: Self.locale).question == "How many km today?")
        var meditate = Self.pick(Self.empty, .yesno)
        meditate.name = "Meditate"
        #expect(TrackerForm.previewModel(meditate, locale: Self.locale).question == "Meditate today?")
        var mood = Self.pick(Self.empty, .rating)
        mood.name = "Mood"
        #expect(TrackerForm.previewModel(mood, locale: Self.locale).card.words?.count == 5)
        var water = Self.pick(Self.empty, .count)
        water.name = "Water"
        #expect(TrackerForm.previewModel(water, locale: Self.locale).row.action == "+1")
        var garden = Self.pick(Self.empty, .notes)
        garden.name = "Garden log"
        #expect(TrackerForm.previewModel(garden, locale: Self.locale).color == "grey")
        #expect(TrackerForm.questionFor(DraftShape(substrate: .number, inputMethod: .value, name: "Run", unit: "km")) == "How many km today?")
    }

    // MARK: settings: a stored tracker as a draft reads back the same

    static let run = tracker(.number, "run", [
        "name": "Run", "inputMethod": "value", "unit": "km", "scale": 1, "color": "brick", "prompt": "How far did you run?", "visibility": "public",
        "presets": [["id": "p1", "value": 50, "op": "set"], ["id": "p2", "value": 100, "op": "set"]], "entry": ["step": 1, "min": 0, "max": 1000],
        "goal": ["type": "reach", "aggregation": "sum", "targetValue": 200, "period": "week", "scope": "current"],
    ])

    @Test func aStoredTrackerReadsBackTheSame() {
        let d = Self.draft(Self.run)
        #expect(d.name == "Run" && d.prompt == "How far did you run?" && d.config.scale == 1 && d.config.unit == "km")
        #expect(d.config.presets?.map(\.value) == ["5", "10"], "picks as real values")
        #expect(TrackerForm.kindOf(d) == .amount)
        let back = Self.fields(d)
        #expect(back["unit"] == "km" && back["scale"] == 1 && back["presets"]?.arrayValue?.first?.objectValue?["value"] == 50
            && back["prompt"] == "How far did you run?")
        #expect(Self.patch(d, d, Self.run, TrackerForm.locks(for: Self.run, count: 3)).isEmpty, "nothing changed, nothing to save")
        #expect(!TrackerForm.draftChanged(d, d, cal: Self.cal, newId: { "new" }))

        var edited = d
        edited.name = "Morning run"
        edited.prompt = ""
        edited.config.unit = "mi"
        edited.config.scale = 2
        let locked = Self.patch(d, edited, Self.run, TrackerForm.locks(for: Self.run, count: 3))
        #expect(locked.values["name"] == "Morning run" && locked.values["unit"] == "mi")
        #expect(locked.touches("prompt") && locked.removed.contains("prompt"), "a cleared question is removed")
        #expect(!locked.touches("scale"), "precision is fixed once you log")
        #expect(TrackerForm.draftChanged(d, edited, cal: Self.cal, newId: { "new" }))
        let free = Self.patch(d, edited, Self.run, TrackerForm.locks(for: Self.run, count: 0))
        #expect(free.values["scale"] == 2, "with no entries precision can change")
        #expect(free.values["presets"]?.arrayValue?.first?.objectValue?["value"] == 500, "and the picks follow it")
        #expect(!free.touches("goal") && !free.touches("visibility"), "goal and visibility have their own setters")
        var spaces = d
        spaces.name = "  "
        #expect(!Self.patch(d, spaces, Self.run).touches("name"), "a name is never cleared")
    }

    @Test func eachTapKeepsTheGuardrailBesideIt() {
        let count = Self.tracker(.number, "z", ["name": "Water", "inputMethod": "counter", "scale": 0, "entry": ["step": 1, "max": 30]])
        let cd = Self.draft(count)
        var stepped = cd
        stepped.config.step = 2
        #expect(Self.patch(cd, stepped, count).changes == ["entry": ["max": 30, "step": 2]])
        // Back to a step of 1: the entry the stored guardrails leave.
        let back = Self.patch(stepped, cd, count)
        #expect(back.changes == ["entry": ["max": 30]])
    }

    @Test func aRatingsRangeIsFixedItsNamesAreNot() {
        let mood = Self.tracker(.number, "m", ["name": "Mood", "inputMethod": "rating", "scale": 0, "rating": ["min": 1, "max": 5]])
        let md = Self.draft(mood)
        var edited = md
        edited.config.rating = RatingDraft(min: 0, max: 10, labels: ["Awful"])
        let p = Self.patch(md, edited, mood, TrackerForm.locks(for: mood, count: 4))
        #expect(p.values["rating"] == ["min": 1, "max": 5, "labels": ["Awful"]])
    }

    static let strength = tracker(.dataset, "s", [
        "name": "Strength", "inputMethod": "form",
        "fields": [["key": "exercise", "label": "Exercise", "type": "text"], ["key": "weight", "label": "Weight", "type": "number", "unit": "kg", "scale": 1]],
        "rollups": [["key": "volume", "label": "Volume", "expr": "weight * 2"]],
    ])

    @Test func aColumnWithDataKeepsItsTypeAndPrecision() throws {
        let sd = Self.draft(Self.strength)
        #expect(sd.config.fields?.count == 2 && sd.config.fields?.first?.id.isEmpty == false, "columns become rows")
        #expect(Self.fields(sd)["fields"] == Self.strength.value["fields"], "and read back")
        var edited = sd
        edited.config.fields = sd.config.fields?.map { f in
            guard f.key == "weight" else { return f }
            var f = f
            f.type = "text"
            f.scale = 0
            f.label = "Load"
            return f
        }
        let p = Self.patch(sd, edited, Self.strength, TrackerForm.locks(for: Self.strength, count: 2))
        let w = try #require(p.values["fields"]?.arrayValue?.compactMap(\.objectValue).first { $0["key"] == "weight" })
        #expect(w["type"] == "number" && w["scale"] == 1 && w["label"] == "Load")
    }

    @Test func aProjectsStepsAreSavedByTheirOwnActions() {
        let proj = Self.tracker(.project, "p", ["name": "Reno", "milestones": [["id": "a", "title": "Plan", "done": true, "order": 0]],
                                               "targetDate": "2026-12-01T00:00:00.000Z"])
        let pd = Self.draft(proj)
        #expect(pd.config.targetDate == "2026-12-01")
        var renamed = pd
        renamed.name = "Kitchen"
        #expect(!Self.patch(pd, renamed, proj).touches("milestones"))
    }

    @Test func aGamesFormatIsFixedByItsFirstMatch() {
        let game = Self.tracker(.game, "g", ["name": "Darts", "inputMethod": "scorecard", "format": "versus",
                                             "roundFields": [["key": "score", "label": "Score", "type": "number", "scale": 0]]])
        let gd = Self.draft(game)
        var solo = gd
        solo.config.format = .solo
        #expect(Self.patch(gd, solo, game, TrackerForm.locks(for: game, count: 0)).touches("format"))
        var edited = solo
        edited.config.scoring = ScoringRule(raw: ["key": "score", "aggregation": "sum", "direction": "low"])
        edited.config.roundFields = gd.config.roundFields?.map { r in
            var r = r
            r.type = "text"
            r.label = "Points"
            return r
        }
        let gp = Self.patch(gd, edited, game, TrackerForm.locks(for: game, count: 3))
        #expect(!gp.touches("format"), "a game with matches keeps its format")
        #expect(gp.values["scoring"]?.objectValue?["direction"] == "low", "who wins can change after matches")
        let first = gp.values["roundFields"]?.arrayValue?.first?.objectValue
        #expect(first?["type"] == "number" && first?["label"] == "Points")
    }

    // MARK: project steps keep what they had

    @Test func projectStepsKeepWhatTheyHad() throws {
        let stored = [
            Milestone(raw: ["id": "a", "title": "Plan", "done": true, "doneAt": "2026-10-01T10:00:00.000Z", "order": 0]),
            Milestone(raw: ["id": "b", "title": "Tiles", "trackerUri": "at://x/y/z", "order": 1]),
            Milestone(raw: ["id": "c", "title": "Paint", "done": false, "order": 2]),
        ]
        let out = TrackerForm.mergeMilestones(stored: stored, rows: [
            MilestoneRow(id: "c", title: "Paint walls"), MilestoneRow(id: "a", title: "Plan"),
            MilestoneRow(id: "b", title: "Tiles", trackerUri: "at://x/y/z"), MilestoneRow(id: "n", title: " Grout "), MilestoneRow(id: "blank", title: "  "),
        ], newId: { "new" })
        #expect(out.count == 4, "a blank new step is dropped")
        #expect(out[0].id == "c" && out[0].title == "Paint walls" && out[0].order == 0)
        #expect(out[1].done == true && out[1].doneAt == "2026-10-01T10:00:00.000Z")
        #expect(out[2].trackerUri == "at://x/y/z" && out[2].raw["done"] == nil, "a linked step keeps its link, no done")
        #expect(out[3].title == "Grout" && out[3].done == false)
        #expect(TrackerForm.mergeMilestones(stored: stored, rows: [MilestoneRow(id: "a", title: "")], newId: { "new" })[0].title == "Plan")
        // A nil link on a linked step's row unlinks it (05 §2.3.21).
        let unlinked = TrackerForm.mergeMilestones(stored: stored, rows: [MilestoneRow(id: "b", title: "Tiles")], newId: { "new" })
        #expect(unlinked == [Milestone(raw: ["id": "b", "title": "Tiles", "order": 0, "done": false])])
    }

    // MARK: who can see it

    @Test func whoCanSeeIt() {
        let v = TrackerForm.visibility
        #expect(v["public"]?.title == "Public" && v["unlisted"]?.title == "Off your profile" && v["space"]?.title == "A private space")
        #expect(v.count == 3)
        for choice in v.values {
            let d = choice.description
            let lower = d.lowercased()
            #expect(!d.contains("\u{2014}") && !lower.contains("encrypt"), "no em dash, never encrypted (\(choice.title))")
            // /private[^ ]/i
            var rest = Substring(lower)
            while let r = rest.range(of: "private") {
                #expect(r.upperBound < rest.endIndex && rest[r.upperBound] == " ", "private followed by a space (\(choice.title))")
                rest = rest[r.upperBound...]
            }
        }
    }

    // MARK: check-in membership

    @Test func checkinMembership() {
        let list = [CheckinDef(raw: ["id": "morning", "name": "Morning", "trackers": ["a", "b"]]),
                    CheckinDef(raw: ["id": "evening", "name": "Evening", "trackers": ["b", "c"]])]
        #expect(TrackerForm.checkinsWith(list, "b") == ["morning", "evening"])
        #expect(TrackerForm.checkinsWith(list, "x") == [])
        #expect(TrackerForm.membershipToggles(before: ["morning"], after: ["evening"]) == ["evening", "morning"])
        #expect(TrackerForm.membershipToggles(before: ["morning"], after: ["morning"]) == [])
        #expect(TrackerForm.checkinTitle(list[1]) == "Evening check-in")
        let times = CheckinDef(raw: ["schedule": ["kind": "times", "count": 1]])
        #expect(TrackerForm.checkinWhen(times, device: CheckinDevice(times: ["20:30"])) == "20:30")
        #expect(TrackerForm.checkinWhen(times) == "Times not set here")
        #expect(TrackerForm.checkinWhen(CheckinDef(raw: ["schedule": ["kind": "count", "count": 2, "period": "week"]])) == "Twice a week")
        #expect(TrackerForm.checkinWhen(CheckinDef(raw: ["schedule": ["kind": "random", "count": 3]]),
                                        device: CheckinDevice(window: CheckinWindow(from: "10:00", to: "20:00"))) == "3 times between 10:00 and 20:00")
        #expect(TrackerForm.checkinWhen(CheckinDef(raw: ["schedule": ["kind": "anytime"]])) == "When you start it")
        #expect(TrackerForm.checkinWhen(CheckinDef(raw: ["paused": true, "schedule": ["kind": "times"]]), device: CheckinDevice(times: ["07:00"])) == "Paused")
    }

    // MARK: settings: Save checks, removals, renamed keys

    static let strengthRows = [
        FieldDraftRow(id: "r1", key: "exercise", label: "Exercise", type: "text"), FieldDraftRow(id: "r2", key: "sets", label: "Sets", type: "number"),
        FieldDraftRow(id: "r3", key: "reps", label: "Reps", type: "number"),
    ]

    @Test func saveChecksRemovalsAndRenamedKeys() {
        var d = Self.empty
        d.substrate = .dataset
        d.inputMethod = .form
        d.name = "Strength"
        d.config = DraftConfig(fields: Self.strengthRows,
                               rollups: [RollupDraftRow(id: "t1", key: "volume", label: "Volume", expr: "sets * reps", unit: "kg", scale: 0)])
        let stored = Self.tracker(.dataset, "s", [
            "name": "Strength",
            "fields": [["key": "exercise", "label": "Exercise", "type": "text"], ["key": "sets", "label": "Sets", "type": "number"],
                       ["key": "reps", "label": "Reps", "type": "number"]],
            "rollups": [["key": "volume", "label": "Volume", "expr": "sets * reps", "unit": "kg", "scale": 0]],
        ])
        let keys: ColumnKeys = ["exercise", "sets", "reps"]
        #expect(TrackerForm.settingsBlocker(d, storedKeys: keys) == "")
        var blank = d
        blank.config.fields = Self.strengthRows.map { r in
            var r = r
            if r.key == "sets" { r.label = "" }
            return r
        }
        #expect(TrackerForm.settingsBlocker(blank, storedKeys: keys) == "Name every column that holds data")
        #expect(TrackerForm.createBlocker(blank) == "Fix how Volume is worked out, or remove it")
        var unnamed = d
        unnamed.name = " "
        #expect(TrackerForm.settingsBlocker(unnamed) == "Name it to save")
        var oneBlank = d
        oneBlank.config = DraftConfig(fields: [FieldDraftRow(id: "x", key: "a", label: "", type: "number")])
        #expect(TrackerForm.settingsBlocker(oneBlank).lowercased().contains("column"), "a form needs a named column (fields minLength 1)")
        var goalGone = d
        goalGone.goal = Self.goal(["type": "reach", "basis": "field", "key": "weight", "aggregation": "sum", "targetValue": 10])
        #expect(TrackerForm.createBlocker(goalGone) == "Choose what the goal measures")
        var less = d
        less.config = DraftConfig(fields: Self.strengthRows.filter { $0.key != "sets" }, rollups: [])
        #expect(TrackerForm.removedParts(stored, less) == RemovedParts(columns: ["Sets"], totals: ["Volume"]))
        #expect(TrackerForm.removedParts(stored, d) == RemovedParts())

        // A new column renamed: its key follows, and so do the totals and the goal.
        var fresh = d
        fresh.config = DraftConfig(fields: [FieldDraftRow(id: "n1", key: "sets", label: "Sets", type: "number"),
                                            FieldDraftRow(id: "n2", key: "reps", label: "Reps", type: "number")],
                                   rollups: [RollupDraftRow(id: "t", key: "vol", label: "Vol", expr: "sets * reps")])
        fresh.goal = Self.goal(["type": "reach", "basis": "field", "key": "sets", "aggregation": "sum", "targetValue": 3])
        let renamed = TrackerForm.setColumns(fresh, [FieldDraftRow(id: "n1", key: "rounds", label: "Rounds", type: "number"), fresh.config.fields![1]])
        #expect(renamed.config.rollups?.first?.expr == "rounds * reps")
        #expect(renamed.goal?.raw["key"] == "rounds")
        var rollupGoal = fresh
        rollupGoal.goal = Self.goal(["type": "reach", "basis": "rollup", "key": "vol", "aggregation": "sum", "targetValue": 1])
        let t2 = TrackerForm.setTotals(rollupGoal, [RollupDraftRow(id: "t", key: "load", label: "Load", expr: "sets * reps")])
        #expect(t2.goal?.raw["key"] == "load")
        // A stored total keeps its unit and scale through an edit.
        let rows = DatasetSchema.rollupsToRows((stored.value["rollups"]?.arrayValue ?? []).compactMap(RollupDef.init(json:)), makeId: { "id" })
        #expect(DatasetSchema.serializeRollups(rows, fieldKeys: ["sets", "reps"])?.map(\.json)
            == [["key": "volume", "expr": "sets * reps", "label": "Volume", "unit": "kg", "scale": 0]])
    }

    // MARK: yes or no polarity, copies, folders, projects

    @Test func polarityCopiesFoldersAndProjects() {
        var y = Self.empty
        y.substrate = .number
        y.inputMethod = .toggle
        y.name = "Smoking"
        let stop = TrackerForm.setPolarity(y, .bad)
        #expect(stop.goal?.raw["type"] == "limit" && stop.goal?.raw["targetValue"] == 0)
        #expect(TrackerForm.setPolarity(stop, .good).goal?.raw["type"] == "streak")
        var own = y
        own.goal = Self.goal(["type": "streak", "cadence": ["frequency": "weekly", "timesPerPeriod": 3]])
        #expect(TrackerForm.setPolarity(own, .bad).goal == own.goal, "a goal of your own is kept")
        #expect(TrackerForm.copyName("Run") == "Run copy")
        let long = TrackerForm.copyName(String(repeating: "x", count: 100))
        #expect(long.unicodeScalars.count == 100 && long.hasSuffix(" copy"))
        let folders = [
            RepoRecord(uri: "at://me/to.atpota.tracker.folder/a", rkey: "a", collection: TrackerCollection.folder.nsid, value: ["name": "Body"]),
            RepoRecord(uri: "at://me/space/to.atpota.tracker.group/x/me/to.atpota.tracker.folder/d", rkey: "d", collection: TrackerCollection.folder.nsid,
                       space: "at://me/space/to.atpota.tracker.group/x", value: ["name": "Crew"]),
        ]
        #expect(TrackerForm.folderChoices(folders).compactMap { $0.value["name"]?.stringValue } == ["Body"])
        #expect(TrackerForm.folderChoices(folders, inSpace: true).isEmpty)
        var p = Self.empty
        p.substrate = .project
        p.name = "Reno"
        p.config = DraftConfig(milestones: [MilestoneRow(id: "a", title: "Demo", done: true), MilestoneRow(id: "b", title: "Paint"),
                                            MilestoneRow(id: "c", title: "")])
        #expect(TrackerForm.projectStepsWords(p) == "1 of 2 steps done")
        var none = p
        none.config = DraftConfig(milestones: [])
        #expect(TrackerForm.projectStepsWords(none) == "No steps yet")
        let card = TrackerForm.previewModel(p, locale: Self.locale)
        #expect(card.card.rows == ["Paint"])
        #expect(card.tile == PreviewModel.Tile(value: "1", unit: "of 2 steps", chart: .steps, steps: 2, done: 1))
        let empty = TrackerForm.previewModel(none, locale: Self.locale)
        #expect(empty.tile == PreviewModel.Tile(value: "", unit: "", note: "No steps yet", chart: .none))
        #expect(empty.card == PreviewModel.Card(kind: .project, rows: []) && empty.row.action == "Open")
        #expect(empty.question == "Any progress on reno?")
    }

    // MARK: the preview tile and row (second review): the tracker the tile reads

    @Test func thePreviewTileAndTheTrackerSaveWouldLeave() {
        var count = Self.pick(Self.empty, .count)
        count.name = "Water"
        count.config = DraftConfig(unit: "glasses")
        #expect(TrackerForm.previewModel(count, locale: Self.locale).tile.chart == .bars, "a count with no target draws the week")
        var withGoal = count
        withGoal.goal = Self.goal(["type": "reach", "aggregation": "latest", "targetValue": 8, "cadence": ["frequency": "daily"]])
        let t = TrackerForm.previewModel(withGoal, locale: Self.locale).tile
        #expect(t.chart == .ring && t.max == 8)

        let goal: JSONObject = ["type": "reach", "aggregation": "latest", "direction": "increase", "targetValue": 8, "cadence": ["frequency": "daily"]]
        let stored = Self.tracker(.number, "water", ["name": "Water", "inputMethod": "counter", "unit": "glasses", "scale": 0,
                                                    "createdAt": "2026-08-19T11:00:00.000Z", "goal": .object(goal)])
        let draft = Self.draft(stored)
        let same = TrackerForm.previewTracker(stored, draft, fields: Self.patch(draft, draft, stored), newId: { "new" })
        #expect(same == stored, "nothing edited: the stored tracker")
        var renamed = draft
        renamed.name = "Fluids"
        renamed.color = "moss"
        renamed.config.unit = "cups"
        let pr = TrackerForm.previewTracker(stored, renamed, fields: Self.patch(draft, renamed, stored), newId: { "new" })
        #expect(pr.value["name"] == "Fluids" && pr.value["unit"] == "cups" && pr.value["color"] == "moss" && pr.value["goal"] == .object(goal))
        var noGoal = draft
        noGoal.goal = nil
        #expect(TrackerForm.previewTracker(stored, noGoal, newId: { "new" }).value["goal"] == nil)
        var shown = draft
        shown.visibility = .public
        #expect(TrackerForm.previewTracker(stored, shown, newId: { "new" }).value["visibility"] == "public")
        var inSpace = stored
        inSpace.space = "at://me/space/to.atpota.tracker.personal/self"
        #expect(TrackerForm.previewTracker(inSpace, shown, newId: { "new" }).value["visibility"] == nil, "a space tracker keeps its space")
    }

    // MARK: from another app: the rail draws the preview's figures

    @Test func fromAnotherAppTheRailDrawsThePreviewsFigures() throws {
        let posts = ConnectionDraft(collection: "app.bsky.feed.post", metric: "count")
        let facts = PreviewFacts(records: 40, days: 11, total: 21, past: 9, today: 2, last7: [1, nil, 3, 2, 2, 1, 2])
        let withPast = try #require(TrackerForm.autoPreviewTile(facts, connection: posts, importPast: true, locale: Self.locale))
        #expect(withPast.value == "2" && withPast.unit == "posts")
        #expect(withPast.note == "Today. 11 posts in the last 7 days" && withPast.values == [1, nil, 3, 2, 2, 1, 2])
        #expect(withPast.subtitle == "2 posts today \u{B7} automatic")
        var one = facts
        one.today = 1
        one.last7 = [1, nil, 3, 2, 2, 1, 1]
        let fromToday = try #require(TrackerForm.autoPreviewTile(one, connection: posts, locale: Self.locale))
        #expect(fromToday.unit == "post" && fromToday.note == "Today, its first day")
        #expect(fromToday.values.prefix(6).allSatisfy { $0 == nil } && fromToday.values[6] == 1)
        var three = facts
        three.today = 3
        let artists = try #require(TrackerForm.autoPreviewTile(
            three, connection: ConnectionDraft(collection: "fm.teal.alpha.feed.play", metric: "distinct", field: "artistName"), unit: "artists",
            importPast: true, locale: Self.locale))
        #expect(artists.unit == "artists" && artists.note.hasPrefix("Today. 11 artists"))
        var noRecords = facts
        noRecords.records = 0
        var noDays = facts
        noDays.days = 0
        #expect(TrackerForm.autoPreviewTile(nil, connection: nil, locale: Self.locale) == nil)
        #expect(TrackerForm.autoPreviewTile(noRecords, connection: posts, locale: Self.locale) == nil)
        #expect(TrackerForm.autoPreviewTile(noDays, connection: posts, locale: Self.locale) == nil)
        #expect([withPast.note, fromToday.note, withPast.subtitle].allSatisfy { !$0.contains("\u{2014}") })
        // JS `\s` is Unicode whitespace: fr-FR's group separator (U+202F) is
        // cut with the figure, as `(1234).toLocaleString('fr-FR')` writes it.
        var many = facts
        many.today = 1234
        let french = try #require(TrackerForm.autoPreviewTile(many, connection: posts, locale: Locale(identifier: "fr_FR")))
        #expect(french.value == "1\u{202F}234" && french.unit == "posts")
    }

    // MARK: settings: a stored change read again keeps the column rows

    @Test func aStoredChangeReadAgainKeepsTheColumnRows() throws {
        let strength = Self.strength
        let shown = TrackerForm.draftFromTracker(strength, cal: Self.cal, newId: Counter().next)
        let shownIds = (shown.config.fields ?? []).map(\.id)
        let other = Counter()
        _ = (0..<10).map { _ in other.next() }
        let fresh = TrackerForm.draftFromTracker(strength, cal: Self.cal, newId: other.next)
        #expect(fresh.config.fields?.first?.id != shown.config.fields?.first?.id, "a read mints new row ids (why they must be kept)")
        var edited = strength
        let fields = strength.value["fields"]?.arrayValue ?? []
        edited.value["fields"] = .array([.object((fields[0].objectValue ?? [:]).merging(["label": "Lift"]) { $1 }), fields[1],
                                         ["key": "reps", "label": "Reps", "type": "number"]])
        let read = TrackerForm.draftFromTracker(edited, cal: Self.cal, newId: other.next)
        let next = TrackerForm.keepRowIds(shown, read)
        let rows = try #require(next.config.fields)
        #expect(rows[0].id == shownIds[0] && rows[1].id == shownIds[1], "each stored column keeps its row id, matched by key")
        #expect(rows[0].label == "Lift", "and takes the stored change")
        #expect(!rows[2].id.isEmpty && !shownIds.contains(rows[2].id), "a new column gets a new id")
        #expect(next.config.rollups?.first?.id == shown.config.rollups?.first?.id, "a total keeps its row id too")
        #expect(Self.fields(next)["fields"] == Self.fields(read)["fields"], "what it would save is unchanged")

        let game = Self.tracker(.game, "g", ["name": "Darts", "inputMethod": "scorecard", "format": "versus",
                                             "roundFields": [["key": "score", "label": "Score", "type": "number", "scale": 0]]])
        let gShown = TrackerForm.draftFromTracker(game, cal: Self.cal, newId: Counter().next)
        var renamedGame = game
        renamedGame.value["name"] = "Darts night"
        let gNext = TrackerForm.keepRowIds(gShown, TrackerForm.draftFromTracker(renamedGame, cal: Self.cal, newId: other.next))
        #expect(gNext.config.roundFields?.first?.id == gShown.config.roundFields?.first?.id && gNext.name == "Darts night")

        let run = Self.tracker(.number, "r", ["name": "Run", "inputMethod": "value", "scale": 1, "unit": "km"])
        let rd = Self.draft(run)
        #expect(TrackerForm.keepRowIds(rd, rd) == rd && TrackerForm.keepRowIds(nil, rd) == rd, "nothing to keep: the draft as read")

        // Rows without a key in prev are ignored; a prev without rollups
        // leaves next's as read.
        let prev = TrackerDraft(config: DraftConfig(fields: [FieldDraftRow(id: "x1", label: "A"), FieldDraftRow(id: "x2", key: "b")]))
        let after = TrackerDraft(name: "N", config: DraftConfig(fields: [FieldDraftRow(id: "n1", key: "b"), FieldDraftRow(id: "n2", key: "a")],
                                                                rollups: [RollupDraftRow(id: "r1", key: "v")]))
        let kept = TrackerForm.keepRowIds(prev, after)
        #expect(kept.config.fields?.map(\.id) == ["x2", "n2"] && kept.config.rollups?.map(\.id) == ["r1"] && kept.name == "N")
    }

    // MARK: locks

    @Test func whatIsFixedOnceLogged() {
        #expect(TrackerForm.locks(for: Self.run, count: 0) == Locks())
        #expect(TrackerForm.locks(for: Self.run, count: 3) == Locks(count: 3, inputMethod: true, scale: true))
        #expect(TrackerForm.locks(for: Self.strength, count: 2) == Locks(count: 2, inputMethod: true, fieldKeys: ["exercise", "weight"]))
        #expect(TrackerForm.locks(for: Self.run, count: -2) == Locks())
    }

    // MARK: stored values of the wrong type, read as the JS reads them (Node, TZ=Europe/London)

    /// labelOf(v.color): only text is read as a colour; labels.js reads any
    /// other value as a tracker (`x?.value?.color`).
    static let colours: [(JSONValue, String)] = [
        (123456, ""), (123, ""), (["brick"], ""), (true, ""), (["value": "brick"], ""),
        ("#3E6CA0", "slate"), ("Brick", "brick"), (["value": ["color": "brick"]], "brick"), (["value": ["color": 123]], "slate"),
    ]

    @Test(arguments: colours)
    func aStoredColourThatIsNotTextIsNone(_ color: JSONValue, _ want: String) {
        let d = Self.draft(Self.tracker(.number, "c", ["name": "X", "inputMethod": "value", "color": color]))
        #expect(d.color == want, "labelOf(\(color))")
        #expect(TrackerForm.previewModel(d, locale: Self.locale).color == (want.isEmpty ? "grey" : want))
    }

    /// `[...(v.categories || [])]` spreads a string into its characters.
    @Test func aStoredListThatIsTextSpreadsIntoCharacters() {
        #expect(Self.draft(Self.tracker(.time, "t", ["name": "T", "categories": "ab\u{1F600}"])).config.categories == ["a", "b", "\u{1F600}"])
        #expect(Self.draft(Self.tracker(.list, "l", ["name": "L", "inputMethod": "choice", "vocabulary": "abc"])).config.vocabulary == ["a", "b", "c"])
        let mood = Self.draft(Self.tracker(.number, "r", ["name": "R", "inputMethod": "rating", "rating": ["min": 1, "max": 3, "labels": "xy"]]))
        #expect(mood.config.rating?.labels == ["x", "y"])
        // [...5] throws in the JS; here it reads as none (the header's narrowing).
        #expect(Self.draft(Self.tracker(.time, "t", ["name": "T", "categories": 5])).config.categories == [])
    }

    /// A step's link that is not text: the JS keeps `trackerUri: 5` (linked,
    /// no `done`); a row's link is a `String?`, so here the step reads
    /// unlinked and not done (the header's narrowing, 05 Build corrections).
    @Test func aStepsLinkThatIsNotTextReadsAsNone() {
        let proj = Self.tracker(.project, "p", ["name": "P", "milestones": [["id": "a", "title": "A", "trackerUri": 5, "done": true]]])
        let d = Self.draft(proj)
        #expect(d.config.milestones == [MilestoneRow(id: "a", title: "A", trackerUri: nil, done: nil)])
        #expect(Self.fields(d)["milestones"] == [["id": "a", "title": "A", "order": 0, "done": false]])
        #expect(TrackerForm.previewTracker(proj, d, newId: { "new" }).value["milestones"] == [["id": "a", "title": "A", "order": 0, "done": false]])
    }

    /// Column keys are told apart by code unit, as the JS `Set` tells them
    /// apart: "café" (U+00E9) and "cafe" + U+0301 are two keys.
    @Test func columnKeysAreToldApartByCodeUnit() {
        let nfc = "caf\u{E9}"
        let nfd = "cafe\u{301}"
        var d = Self.empty
        d.substrate = .dataset
        d.inputMethod = .form
        d.name = "D"
        d.config = DraftConfig(fields: [FieldDraftRow(id: "r", key: nfd, label: "", type: "number")])
        // settingsBlocker(d, { storedKeys: new Set([nfc]) }) and new Set([nfd]).
        #expect(TrackerForm.settingsBlocker(d, storedKeys: [nfc]) == "Name your column to save")
        #expect(TrackerForm.settingsBlocker(d, storedKeys: [nfd]) == "Name every column that holds data")
        // locksFor(t, 1).fieldKeys holds both.
        let two = Self.tracker(.dataset, "d", ["name": "D", "fields": [["key": .string(nfc), "label": "A", "type": "number"],
                                                                       ["key": .string(nfd), "label": "B", "type": "number"]]])
        let keys = TrackerForm.locks(for: two, count: 1).fieldKeys
        #expect(keys.count == 2 && keys.keys.map(\.utf16.count) == [4, 5])
        #expect(keys.contains(nfc) && keys.contains(nfd) && !keys.contains("cafe"))
        #expect(ColumnKeys([nfc]) != ColumnKeys([nfd]) && ColumnKeys(["a", "b", "a"]) == ["b", "a"])
    }
}
