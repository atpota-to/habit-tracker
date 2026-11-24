import Foundation
import Testing
@testable import TrackerKit

/// `Drafts` against utils/trackerDraft.js: 05 §5.2's vectors (the bench group
/// "tracker draft" of check-tracker-models, with its F-models trackers), the
/// rows of check-timeprojgame and check-glyphs that read this file, every
/// preset's `presetFields` against `preset-fields.json` (05 §2.33.4), and
/// (in `TrackerDraftTests+JS.swift`) the JS's own answers over drawn drafts,
/// spec texts and presets.
@Suite struct TrackerDraftTests {
    static let cal = JSCalendar(timeZone: TimeZone(identifier: "Europe/London")!)
    static let locale = Locale(identifier: "en_US")
    /// The bench's `T0 = new Date(2026, 8, 19, 9, 0)`.
    static let t0 = cal.make(2026, 8, 19, 9, 0)
    static let water = "at://did:plc:test/to.atpota.tracker.number/water"

    /// The bench's `base(p)`: `{ ...EMPTY_DRAFT, name: ' Run ', ...p }`.
    static func base(_ change: (inout TrackerDraft) -> Void = { _ in }) -> TrackerDraft {
        var d = TrackerDraft.empty
        d.name = " Run "
        change(&d)
        return d
    }

    static func fields(_ d: TrackerDraft) -> JSONObject {
        Drafts.buildFields(d, now: t0, cal: cal, newId: { "new" })
    }

    static func goal(_ raw: JSONObject) -> Goal {
        Goal(raw: raw)
    }

    static func written(_ value: JSONValue?) -> String {
        JSDraftsFixture.written(value)
    }

    /// The bench's `settings.goalEquals` (trackerSettings.js) as a canonical
    /// goal: keys the goal engine ignores for that kind of goal, or treats
    /// as absent, are left out (`direction: increase`, a scope with no
    /// period, `basis: value`, a cadence on a reach or a range). Written here
    /// because `TrackerSettings` is another unit's (2i2).
    static func goalCanon(_ goal: JSONValue?) -> JSONValue {
        guard var g = goal?.objectValue, let type = g["type"], !type.isNull else { return .null }
        if g["direction"] == "increase" { g.removeValue(forKey: "direction") }
        if g["scope"] != nil, !jsTruthy(g["period"]) { g.removeValue(forKey: "scope") }
        if g["basis"] == "value" { g.removeValue(forKey: "basis") }
        if g["cadence"] != nil, type == "reach" || type == "range" { g.removeValue(forKey: "cadence") }
        return .object(g)
    }

    // MARK: 05 §5.2: the twelve buildFields cases

    @Test func aFreshDraftLeavesVisibilityToTheAccount() {
        #expect(TrackerDraft.empty.visibility == nil)
        let f = Self.fields(Self.base { $0.substrate = .number; $0.inputMethod = .toggle })
        #expect(f["visibility"] == nil)
    }

    @Test func buildFieldsCase1NumberValue() {
        let d = Self.base {
            $0.substrate = .number; $0.inputMethod = .value; $0.visibility = .public; $0.color = "brick"; $0.icon = "🏃"
            $0.description = " Out the door "; $0.engagement = "followers"
            // scale: '1' in the bench: a number written as text, read as 1.
            $0.config = DraftConfig(unit: " km ", scale: 1, presets: [
                PresetRow(id: "p", label: " Easy ", value: "3", op: .set), PresetRow(id: "q", value: "", op: .add),
            ])
            $0.goal = Self.goal(["type": "reach", "targetValue": 200, "aggregation": "sum", "period": "week", "scope": "current"])
        }
        #expect(Self.fields(d) == [
            "name": "Run", "visibility": "public", "description": "Out the door", "icon": "🏃", "color": "brick", "engagement": "followers",
            "inputMethod": "value", "unit": "km", "scale": 1, "presets": [["id": "p", "value": 30, "op": "set", "label": "Easy"]],
            "goal": ["type": "reach", "targetValue": 200, "aggregation": "sum", "period": "week", "scope": "current"],
        ])
    }

    @Test func buildFieldsCase2Counter() {
        // A counter is scale 0; grey is no colour; the step floors.
        let d = Self.base {
            $0.substrate = .number; $0.inputMethod = .counter; $0.visibility = .unlisted; $0.color = "grey"
            $0.config = DraftConfig(unit: "gl", scale: 3, step: 2.7, presets: [PresetRow(id: "a", value: "2", op: .add)])
        }
        #expect(Self.fields(d) == [
            "name": "Run", "visibility": "unlisted", "inputMethod": "counter", "scale": 0, "unit": "gl", "entry": ["step": 2],
            "presets": [["id": "a", "value": 2, "op": "add"]],
        ])
    }

    @Test func buildFieldsCase3ToggleWithANullGoalType() {
        let d = Self.base { $0.substrate = .number; $0.inputMethod = .toggle; $0.visibility = .public; $0.goal = Self.goal(["type": .null]) }
        #expect(Self.fields(d) == ["name": "Run", "visibility": "public", "inputMethod": "toggle", "scale": 0])
    }

    @Test func buildFieldsCase4Rating() {
        let d = Self.base {
            $0.substrate = .number; $0.inputMethod = .rating
            $0.config = DraftConfig(rating: RatingDraft(min: 1, max: 5, labels: ["", " low ", ""]))
        }
        #expect(Self.fields(d) == ["name": "Run", "inputMethod": "rating", "scale": 0, "rating": ["min": 1, "max": 5, "labels": ["", "low", ""]]])
    }

    @Test func buildFieldsCases5To7TimeAndLists() {
        let time = Self.base { $0.substrate = .time; $0.inputMethod = .clock; $0.config = DraftConfig(categories: [" Fiction ", "", "Papers"]) }
        #expect(Self.fields(time) == ["name": "Run", "inputMethod": "clock", "categories": ["Fiction", "Papers"]])
        let choice = Self.base { $0.substrate = .list; $0.inputMethod = .choice; $0.config = DraftConfig(vocabulary: [" Pasta", ""]) }
        #expect(Self.fields(choice) == ["name": "Run", "inputMethod": "choice", "vocabulary": ["Pasta"]])
        let note = Self.base { $0.substrate = .list; $0.inputMethod = .note; $0.config = DraftConfig(vocabulary: ["ignored"]) }
        #expect(Self.fields(note) == ["name": "Run", "inputMethod": "note"])
    }

    @Test func buildFieldsCase8DatasetDropsARollupOverText() {
        let d = Self.base {
            $0.substrate = .dataset; $0.inputMethod = nil
            $0.config = DraftConfig(
                fields: [FieldDraftRow(id: "", label: "Lift", type: "text"), FieldDraftRow(id: "", label: "Reps", type: "number"),
                         FieldDraftRow(id: "", label: "Done", type: "toggle")],
                rollups: [RollupDraftRow(id: "", label: "Load", expr: "reps * done"), RollupDraftRow(id: "", label: "Bad", expr: "lift * 2")])
        }
        #expect(Self.fields(d) == [
            "name": "Run", "inputMethod": "form",
            "fields": [["key": "lift", "label": "Lift", "type": "text"], ["key": "reps", "label": "Reps", "type": "number", "scale": 0],
                       ["key": "done", "label": "Done", "type": "toggle"]],
            "rollups": [["key": "load", "expr": "reps * done", "label": "Load"]],
        ])
    }

    @Test func buildFieldsCases9And10Games() {
        // `generic` is not written.
        let solo = Self.base {
            $0.substrate = .game; $0.inputMethod = .scorecard
            $0.config = DraftConfig(format: .solo, entryMode: .generic, roundFields: [FieldDraftRow(id: "", label: "Score", type: "number")],
                                    scoring: ScoringRule(raw: ["key": "score"]), resultMode: GameResultMode.none)
        }
        #expect(Self.fields(solo) == [
            "name": "Run", "inputMethod": "scorecard", "format": "solo", "roundFields": [["key": "score", "label": "Score", "type": "number", "scale": 0]],
            "scoring": ["key": "score", "aggregation": "sum", "direction": "high"], "resultMode": "none",
        ])
        let cricket = Self.base { $0.substrate = .game; $0.inputMethod = .scorecard; $0.config = DraftConfig(entryMode: .cricket, roundFields: []) }
        #expect(Self.fields(cricket) == ["name": "Run", "inputMethod": "scorecard", "format": "versus", "entryMode": "cricket", "roundFields": []])
    }

    @Test func buildFieldsCase11Project() {
        // No goal on a project; a blank manual step dropped; a blank linked
        // step named Milestone; the linked step has no `done`.
        let d = Self.base {
            $0.substrate = .project; $0.inputMethod = nil; $0.goal = Self.goal(["type": "reach"])
            $0.config = DraftConfig(milestones: [MilestoneRow(id: "a", title: " Demo "), MilestoneRow(id: "b", title: "", trackerUri: Self.water),
                                                 MilestoneRow(id: "c", title: "  ")], targetDate: "2026-12-01")
        }
        let f = Self.fields(d)
        #expect(f == [
            "name": "Run",
            "milestones": [["id": "a", "title": "Demo", "order": 0, "done": false],
                           ["id": "b", "title": "Milestone", "order": 1, "trackerUri": .string(Self.water)]],
            "startDate": "2026-09-19T08:00:00.000Z", "targetDate": "2026-12-01T00:00:00.000Z",
        ])
        #expect(f["targetDate"] == .string(ISOTime.string(Self.cal.make(2026, 11, 1))))
        let linked = f["milestones"]?.arrayValue?.compactMap(\.objectValue).first { $0["trackerUri"] != nil }
        #expect(linked?["done"] == nil)
    }

    @Test func buildFieldsCase12ConnectionAndItsImportIntent() {
        // The default dateField is not written; connectionBackfill never is.
        let d = Self.base {
            $0.substrate = .number; $0.inputMethod = .counter; $0.connectionBackfill = true
            $0.connection = ConnectionDraft(collection: "app.bsky.feed.post", metric: "count", dateField: "createdAt")
        }
        let f = Self.fields(d)
        #expect(f == [
            "name": "Run", "inputMethod": "counter",
            "connection": ["collection": "app.bsky.feed.post", "metric": "count", "connectedAt": "2026-09-19T08:00:00.000Z"], "scale": 0,
        ])
        #expect(!Self.written(.object(f)).contains("connectionBackfill"))
        // Only a number tracker connects.
        let time = Self.base { $0.substrate = .time; $0.inputMethod = .clock; $0.connection = ConnectionDraft(collection: "app.bsky.feed.post") }
        #expect(Self.fields(time)["connection"] == nil)
    }

    @Test func aDraftWithNoInputMethodWritesNull() {
        // EMPTY_DRAFT (no substrate): `inputMethod` is written as null, not left out.
        #expect(Self.fields(.empty) == ["name": "", "inputMethod": .null])
        // A dataset is always a form.
        #expect(Self.fields(Self.base { $0.substrate = .dataset })["inputMethod"] == "form")
    }

    // MARK: 05 §5.2: blockers and the default goal

    @Test func blockerFor() {
        #expect(Drafts.blocker(for: Self.base { $0.name = " " }) == "Name it to continue")
        #expect(Drafts.blocker(for: Self.base { $0.substrate = .dataset; $0.config.fields = [] }) == "Add a column to continue")
        #expect(Drafts.blocker(for: Self.base { $0.substrate = .dataset; $0.config.fields = [FieldDraftRow(id: "", label: "")] })
            == "Name your column to continue")
        #expect(Drafts.blocker(for: Self.base { $0.substrate = .game; $0.config.roundFields = [] }) == "Add a score column to continue")
        #expect(Drafts.blocker(for: Self.base { $0.substrate = .game; $0.config.roundFields = [FieldDraftRow(id: "", label: " ")] })
            == "Name your score column to continue")
        #expect(Drafts.blocker(for: Self.base { $0.substrate = .number; $0.inputMethod = .value }) == "")
    }

    @Test func withDefaultGoal() {
        let yes = Drafts.withDefaultGoal(Self.base { $0.substrate = .number; $0.inputMethod = .toggle; $0.config = DraftConfig() })
        #expect(yes.goal == Self.goal(["type": "streak", "cadence": ["frequency": "daily"]]))
        let bad = Drafts.withDefaultGoal(Self.base { $0.substrate = .number; $0.inputMethod = .toggle; $0.config = DraftConfig(polarity: .bad) })
        #expect(bad.goal == Self.goal(["type": "limit", "targetValue": 0, "direction": "decrease", "cadence": ["frequency": "daily"]]))
        let withGoal = Self.base { $0.substrate = .number; $0.inputMethod = .toggle; $0.goal = Self.goal(["type": "reach"]) }
        #expect(Drafts.withDefaultGoal(withGoal) == withGoal)
        #expect(Drafts.withDefaultGoal(Self.base { $0.substrate = .number; $0.inputMethod = .value }).goal == nil)
    }

    // MARK: 05 §5.2: the kinds

    @Test func theOptionGroups() {
        #expect(Drafts.optionGroups.first?.options.first?.name == "Yes or no")
        #expect(Drafts.option(forPreset: "measurement")?.name == "An amount")
        #expect(Drafts.option(forPreset: "nope") == nil)
        #expect(Drafts.option(forPreset: "note")?.preset == Drafts.notePreset)
        // No Multitrack mark, no em dash.
        for option in Drafts.optionGroups.flatMap(\.options) { #expect(!option.sub.contains("\u{2014}"), "\(option.id)") }
        #expect(Drafts.optionGroups.map(\.name) == ["Number", "Time", "List", "Dataset", "Games", "Project"])
    }

    @Test func presetFor() {
        #expect(Drafts.preset(for: .number, .value)?.id == "measurement")
        #expect(Drafts.preset(for: .list, .composer)?.id == "note")
        #expect(Drafts.preset(for: .project, nil)?.id == "project")
        // presetFor('x', 'y'): neither is a substrate or an input method here.
        #expect(Drafts.preset(for: Substrate(rawValue: "x"), InputMethod(rawValue: "y")) == nil)
    }

    @Test func applyPickAndConnect() throws {
        let typed = Self.base {
            $0.substrate = .number; $0.inputMethod = .value; $0.presetId = "measurement"; $0.config = DraftConfig(unit: "km")
            $0.goal = Self.goal(["type": "reach"]); $0.connection = ConnectionDraft(collection: "x")
        }
        let counter = try #require(Drafts.preset(for: .number, .counter))
        let applied = Drafts.applyPreset(typed, counter)
        #expect(applied.name == " Run " && applied.inputMethod == .counter)
        #expect(applied.config == DraftConfig(scale: 0, step: 1))
        #expect(applied.goal == nil && applied.connection == nil)
        #expect(Drafts.pickPreset(typed, try #require(Drafts.preset(for: .number, .value))) == typed)

        let conn = Drafts.withConnection(Self.base { $0.substrate = .list; $0.inputMethod = .note })
        #expect(conn.substrate == .number && conn.inputMethod == .value)
        #expect(conn.connection == ConnectionDraft(metric: "count", dateField: "createdAt"))
        #expect(Drafts.withConnection(typed).connection?.collection == "x" && Drafts.withConnection(typed).config.unit == "km")
    }

    /// A game's catalogue defaults are in their stored shape: applied, its
    /// column is a row with no id yet, and it writes what the catalogue says.
    @Test func aGameKindWritesItsScorecard() throws {
        let game = try #require(Drafts.preset(for: .game, .scorecard))
        let d = Drafts.applyPreset(Self.base(), game)
        #expect(d.config.roundFields == [FieldDraftRow(id: "", key: "score", label: "Score", type: "number", scale: 0)])
        #expect(d.config.format == .versus && d.config.resultMode == .derived && d.config.rollups == [])
        #expect(Self.fields(d) == [
            "name": "Run", "inputMethod": "scorecard", "format": "versus", "roundFields": [["key": "score", "label": "Score", "type": "number", "scale": 0]],
            "scoring": ["key": "score", "aggregation": "sum", "direction": "high"], "resultMode": "derived",
        ])
        // The rating kind's range, the yes-or-no's direction.
        #expect(Drafts.applyPreset(.empty, try #require(Drafts.preset(for: .number, .rating))).config == DraftConfig(rating: RatingDraft(min: 1, max: 5)))
        #expect(Drafts.applyPreset(.empty, try #require(Drafts.preset(for: .number, .toggle))).config == DraftConfig(polarity: .good))
    }

    // MARK: 05 §5.2: quick picks, ratings, steps, categories

    @Test func quickPicks() {
        var made = 0
        let rows = Drafts.deserializePresets([
            Preset(raw: ["id": "p", "label": "Easy", "value": 30, "op": "set", "note": "n"]), Preset(raw: ["value": 25, "op": "add"]),
        ], scale: 1, newId: { made += 1; return "new\(made)" })
        #expect(rows.map(\.value) == ["3", "2.5"])
        #expect(rows[1].op == .add && rows[1].id == "new1" && made == 1)
        #expect(rows[0] == PresetRow(id: "p", label: "Easy", value: "3", op: .set, note: "n"))
        #expect(rows[1].note == nil)
        #expect(Drafts.serializePresets(rows, scale: 1, newId: { "x" })?.map { $0.objectValue?["value"] } == [30, 25])
        #expect(Drafts.serializePresets([PresetRow(id: "a", value: ""), PresetRow(id: "b", value: "x")], scale: 0, newId: { "x" }) == nil)
        #expect(Drafts.emptyPreset(id: "e") == PresetRow(id: "e", label: "", value: "", op: .set, note: nil))
    }

    @Test func cleanRating() {
        #expect(Drafts.cleanRating(RatingDraft(min: 3, max: 1)) == nil)
        #expect(Drafts.cleanRating(nil) == nil)
        #expect(Drafts.cleanRating(RatingDraft(min: 1.7, max: 5, labels: ["", ""])) == ["min": 1, "max": 5])
        #expect(Drafts.cleanRating(RatingDraft(min: 1, max: 5, labels: ["", " low ", ""])) == ["min": 1, "max": 5, "labels": ["", "low", ""]])
        let many = Drafts.cleanRating(RatingDraft(min: 0, max: 20, labels: (0..<21).map { "s\($0)" }))
        #expect(many?["labels"]?.arrayValue?.count == 16)
        // 20 graphemes; 13 CJK characters are 39 bytes, within 40.
        let words = Drafts.cleanRating(RatingDraft(min: 1, max: 3, labels: [String(repeating: "x", count: 30), String(repeating: "読", count: 20), "ok"]))
        #expect(words?["labels"] == .array([.string(String(repeating: "x", count: 20)), .string(String(repeating: "読", count: 13)), "ok"]))
    }

    @Test func clampsCountGraphemesAndBytes() {
        #expect(JSText.utf16Count(Drafts.clampCategory(String(repeating: "x", count: 50))) == 40)
        // 40 CJK characters are 120 bytes: 26 fit in 80.
        let cjk = Drafts.clampCategory(String(repeating: "読", count: 40))
        #expect(cjk.unicodeScalars.count == 26 && cjk.utf8.count <= 80)
        // An emoji is 4 bytes, so 20 fit.
        #expect(Drafts.clampCategory(String(repeating: "😀", count: 45)).unicodeScalars.count == 20)
        // A joined emoji is one grapheme, never cut (18 bytes, so 4 fit).
        let family = "👨‍👩‍👧"
        #expect(family.utf8.count == 18)
        #expect(Drafts.clampCategory(String(repeating: family, count: 6)) == String(repeating: family, count: 4))
        // graphemesOf and clampText are JSText's (00 §5).
        #expect(JSText.graphemes(family + "ab").count == 3)
        #expect(JSText.clampText("abcdef", graphemes: 3) == "abc")
        #expect(JSText.clampText("abcdef", graphemes: 10, bytes: 4) == "abcd")
    }

    @Test func categories() {
        #expect(Drafts.addCategory(["A"], " B ") == ["A", "B"])
        #expect(Drafts.addCategory(["A"], "A") == nil)
        #expect(Drafts.addCategory(["A"], "  ") == nil)
        #expect(Drafts.addCategory((0..<64).map { "c\($0)" }, "more") == nil)
        #expect(Drafts.cleanCategories([" A ", "A", "", "B"]) == ["A", "B"])
        #expect(Drafts.cleanCategories((0..<70).map { "c\($0)" }).count == 64)
        #expect(DraftLimits.maxCategories == 64 && DraftLimits.categoryMaxChars == 40 && DraftLimits.categoryMaxBytes == 80)
        #expect(DraftLimits.maxRatingLabels == 16 && DraftLimits.ratingLabelMaxGraphemes == 20 && DraftLimits.ratingLabelMaxBytes == 40)
        // cleanChoices takes the category rules (the same function in the JS).
        let dirty = [" A ", "A", "", "e\u{301}", "\u{E9}"]
        #expect(Drafts.cleanChoices(dirty) == Drafts.cleanCategories(dirty))
        // Compared as JS compares, by code unit: the two spellings of é are two words.
        #expect(Drafts.cleanCategories(dirty).count == 3)
    }

    /// buildFields applies the limits itself, whatever editor or spec fed it.
    @Test func buildFieldsHoldsListsToTheLexicon() {
        let many = (0..<70).map { "c\($0 % 66)" }
        let dirty = [" Papers ", "Papers", "", "   ", String(repeating: "x", count: 50), String(repeating: "読", count: 40)] + many
        let time = Self.fields(Self.base { $0.substrate = .time; $0.inputMethod = .clock; $0.config.categories = dirty })
        let categories = (time["categories"]?.arrayValue ?? []).compactMap(\.stringValue)
        #expect(categories.count == 64 && Set(categories.map { Array($0.utf8) }).count == 64 && categories.first == "Papers")
        #expect(categories.allSatisfy { JSText.graphemes($0).count <= 40 && $0.utf8.count <= 80 })
        let list = Self.fields(Self.base { $0.substrate = .list; $0.inputMethod = .choice; $0.config.vocabulary = dirty })
        #expect(list["vocabulary"] == time["categories"])
        let text = "name: Read\nsubstrate: time\ninput: clock\ncategory: Novel\ncategory: Novel\ncategory: " + String(repeating: "y", count: 60)
        let pasted = Drafts.draftFromSpec(Spec.parse(text, cal: Self.cal), newId: { "new" })
        #expect(pasted.map { Self.fields($0)["categories"] } == .some(.array(["Novel", .string(String(repeating: "y", count: 40))])))
    }

    // MARK: 05 §5.2: a pasted spec

    /// A pasted Run rebuilds a Run (F-models): an unnamed quick pick comes
    /// back named by its figure, so quick picks compare by figure and op,
    /// and the goal on its own.
    @Test func aPastedRunRebuildsTheRecord() throws {
        let models = try JSLeavesFixture.Models.load()
        let run = try models.tracker("run")
        let text = Spec.serialize(run, cal: Self.cal, locale: Self.locale)
        let fromRun = try #require(Drafts.draftFromSpec(Spec.parse(text, cal: Self.cal), newId: { "new" }))
        let rebuilt = Self.fields(fromRun)
        var stored = run.value
        stored.removeValue(forKey: "$type")
        stored.removeValue(forKey: "createdAt")
        let strip = { (v: JSONObject) -> JSONObject in
            var out = v
            out["presets"] = .array((v["presets"]?.arrayValue ?? []).map { p in
                ["value": p.objectValue?["value"] ?? .null, "op": p.objectValue?["op"] ?? .null]
            })
            out.removeValue(forKey: "goal")
            return out
        }
        #expect(Self.written(.object(strip(rebuilt))) == Self.written(.object(strip(stored))))
        #expect(Self.written(Self.goalCanon(rebuilt["goal"])) == Self.written(Self.goalCanon(stored["goal"])))
        #expect(Self.goalCanon(rebuilt["goal"]) != .null)
        #expect(rebuilt["name"] == "Run" && rebuilt["unit"] == "km" && rebuilt["scale"] == 1 && rebuilt["color"] == "brick")
        #expect(rebuilt["visibility"] == "public" && rebuilt["goal"]?.objectValue?["targetValue"] == 200)

        let rb = Drafts.specReadBack(fromRun, cal: Self.cal, locale: Self.locale)
        #expect(rb.first?.value == "Run")
        #expect(rb.first { $0.key == "who sees it" }?.value == "Public")
        #expect(rb.first { $0.key == "colour" }?.value == "Brick")
        // No em dash anywhere.
        #expect(rb.allSatisfy { !$0.value.contains("\u{2014}") })

        // The read-backs, over the pasted Run.
        var weekly = fromRun
        weekly.goal = Self.goal(["type": "reach", "targetValue": 200, "aggregation": "sum", "period": "week"])
        #expect(Drafts.previewReading(weekly, locale: Self.locale) == "20 km a week")
        #expect(Drafts.summaryLine(weekly, locale: Self.locale) == "Run \u{B7} km \u{B7} Brick \u{B7} reach 20 a week")
        var none = fromRun
        none.goal = nil
        #expect(Drafts.previewReading(none, locale: Self.locale) == "No goal yet")
        var daily = fromRun
        daily.goal = Self.goal(["type": "streak", "cadence": ["frequency": "daily"]])
        #expect(Drafts.previewReading(daily, locale: Self.locale) == "Every day")
    }

    /// The strength dataset rebuilds its fields and rollups exactly; each
    /// draft row has an id.
    @Test func aPastedDatasetRebuildsItsColumns() throws {
        let strength = try JSLeavesFixture.Models.load().tracker("strength")
        let text = Spec.serialize(strength, cal: Self.cal, locale: Self.locale)
        let ds = try #require(Drafts.draftFromSpec(Spec.parse(text, cal: Self.cal), newId: { "new" }))
        #expect(ds.substrate == .dataset && ds.config.fields?.count == 3)
        #expect(ds.config.fields?.allSatisfy { !$0.id.isEmpty } == true)
        let rebuilt = Self.fields(ds)
        #expect(Self.written(rebuilt["fields"]) == Self.written(strength.value["fields"]))
        #expect(Self.written(rebuilt["rollups"]) == Self.written(strength.value["rollups"]))
    }

    @Test func draftFromSpecEdges() throws {
        #expect(Drafts.draftFromSpec(Spec.parse("name: x", cal: Self.cal), newId: { "new" }) == nil)
        #expect(Drafts.draftFromSpec(nil, newId: { "new" }) == nil)
        let gm = try #require(Drafts.draftFromSpec(Spec.parse("input: scorecard\nname: Darts", cal: Self.cal), newId: { "new" }))
        #expect(gm.config.roundFields?.count == 1 && gm.config.scoring?.key == "score")
        #expect(gm.config.roundFields?.first?.id == "new")

        // A pasted spec without a visibility line inherits the account default (D-6).
        let noVis = try #require(Drafts.draftFromSpec(Spec.parse("name: Run\nsubstrate: number\ninput: value\nunit: km", cal: Self.cal), newId: { "new" }))
        #expect(noVis.visibility == nil && Self.fields(noVis)["visibility"] == nil)
        #expect(Drafts.specReadBack(noVis, cal: Self.cal, locale: Self.locale).first { $0.key == "who sees it" }?.value == "Your default")
        let unl = try #require(Drafts.draftFromSpec(Spec.parse("name: Run\nsubstrate: number\ninput: value\nvisibility: unlisted", cal: Self.cal),
                                                    newId: { "new" }))
        #expect(unl.visibility == .unlisted)
        #expect(Drafts.specReadBack(unl, cal: Self.cal, locale: Self.locale).first { $0.key == "who sees it" }?.value == "Off your profile")
    }

    /// specReadBack prints a quick pick from the figure the JS holds in
    /// memory, so one that rounds to -0 reads `-0` (node, TZ=Europe/London),
    /// while the record still stores 0.
    @Test func aQuickPickThatRoundsToMinusZeroReadsMinusZero() {
        var d = TrackerDraft(substrate: .number, inputMethod: .value, name: "Run")
        d.config.presets = [PresetRow(id: "a", value: "-0.4", op: .set), PresetRow(id: "b", value: "-0", op: .add)]
        let rb = Drafts.specReadBack(d, cal: Self.cal, locale: Self.locale)
        #expect(rb.map { [$0.key, $0.value] } == [["name", "Run"], ["kind", "number \u{B7} value"], ["quick picks", "-0 \u{B7} -0"],
                                                  ["colour", "None"], ["who sees it", "Your default"]])
        #expect(Drafts.serializePresets(d.config.presets, scale: 0, newId: { "x" })?.map { $0.objectValue?["value"] } == [0, 0])

        d.config.scale = 1
        d.config.presets = [PresetRow(id: "a", value: "-0.04", op: .set), PresetRow(id: "b", value: "2.5", op: .add), PresetRow(id: "c", value: "")]
        #expect(Drafts.specReadBack(d, cal: Self.cal, locale: Self.locale).first { $0.key == "quick picks" }?.value == "-0 \u{B7} 2.5")
    }

    // MARK: 05 §5.2: read-backs

    @Test func paceAndPeriod() throws {
        #expect(Drafts.previewPace(Self.goal(["type": "reach", "targetValue": 200, "aggregation": "sum"]), scale: 1, unit: "km", locale: Self.locale) == nil)
        #expect(Drafts.draftGoalPeriod(Self.goal(["type": "reach", "aggregation": "sum"])) == nil)
        #expect(Drafts.draftGoalPeriod(Self.goal(["type": "reach", "aggregation": "mean"])) == "week")
        #expect(Drafts.draftGoalPeriod(Self.goal(["type": "limit"])) == "daily")
        let time = Self.goal(["type": "reach", "targetValue": 1800, "aggregation": "sum", "period": "day"])
        let pace = try #require(Drafts.previewPace(time, scale: 0, unit: "", substrate: .time, locale: Self.locale))
        #expect(pace.label == "30m a day" && pace.pace == 1800)
    }

    @Test func namePlaceholders() {
        #expect(Drafts.namePlaceholder(.number, .value) == "Run")
        #expect(Drafts.namePlaceholder(.list, .note) == "Garden log")
        #expect(Drafts.namePlaceholder(.project, nil) == "Kitchen reno")
        #expect(Drafts.namePlaceholder(.number, .timer) == "Tracker")
        #expect(Drafts.namePlaceholder(nil, nil) == "Tracker")
    }

    // MARK: 05 §5.2: onboarding presets

    /// For EVERY preset, `presetFields(p, { now })` is 05 §2.33.4's output
    /// (`preset-fields.json`, the JS's own), the random ids aside.
    @Test func everyPresetWritesWhatTheJSWrites() throws {
        let fixture = try JSPresetFieldsFixture.load()
        let now = try #require(JSDate.parse(fixture.now, cal: Self.cal))
        #expect(fixture.presets.count == 70)
        var m = Mismatches()
        for row in fixture.presets {
            let preset = try #require(OnboardingPresets.preset(row.id), "\(row.id)")
            let fields = try #require(Drafts.presetFields(preset, now: now, cal: Self.cal, newId: { "new" }))
            m.checkText(Self.written(.object(JSCataloguesFixture.withoutRowIds(fields))), Self.written(.object(row.fields)), row.id)
            // The glyph a tracker with these fields wears, and the shape it draws.
            let tracker = GlyphSubject(substrate: row.substrate, value: TrackerValue(raw: fields))
            m.check(TrackerGlyph.name(for: tracker).rawValue, row.glyph, "\(row.id) glyph")
        }
        m.report("presetFields against preset-fields.json")
    }

    /// The bench: `presetFields(p)` is `buildPresetFields(p)` with a
    /// yes-or-no's `scale: 0` and a manual step's `done: false` written out.
    /// With one `now` for both, the stamps agree to the millisecond.
    @Test func presetFieldsIsTheLegacyBuilder() throws {
        let now = JSCataloguesFixture.pinned
        var m = Mismatches()
        for preset in OnboardingPresets.presets {
            var legacy = JSCataloguesFixture.withoutRowIds(OnboardingPresets.buildPresetFields(preset, now: now, newId: { "id" }))
            if preset.substrate == .number, preset.inputMethod == .toggle { legacy["scale"] = 0 }
            if preset.substrate == .project {
                legacy["milestones"] = .array((legacy["milestones"]?.arrayValue ?? []).map { step in
                    var step = step.objectValue ?? [:]
                    step["done"] = false
                    return .object(step)
                })
            }
            let fresh = try #require(Drafts.presetFields(preset, now: now, cal: Self.cal, newId: { "id" }))
            m.checkText(Self.written(.object(JSCataloguesFixture.withoutRowIds(fresh))), Self.written(.object(legacy)), preset.id)
            if preset.raw["connection"] != nil {
                m.check(fresh["connection"]?.objectValue?["connectedAt"], .string(ISOTime.string(now)), "\(preset.id) connects from now")
            }
        }
        #expect(m.checked >= 70)
        m.report("presetFields against buildPresetFields")
    }

    @Test func aPresetBecomesAnEditableDraft() throws {
        var made = 0
        let d = try #require(Drafts.draftFromPreset(OnboardingPresets.preset("reader-shelf"), now: Self.t0, newId: { made += 1; return "r\(made)" }))
        #expect(d.substrate == .dataset && d.inputMethod == .form && d.presetId == "multifield")
        #expect(d.config.fields?.allSatisfy { !$0.id.isEmpty } == true)
        #expect(d.config.fields?.map(\.id) == (1...5).map { "r\($0)" })
        #expect(Drafts.draftFromPreset(nil, now: Self.t0, newId: { "x" }) == nil)
        // presetFields({}): a preset without a substrate is none.
        #expect(OnboardingPreset(raw: [:]) == nil)
        #expect(Drafts.presetFields(OnboardingPreset(raw: [:]), now: Self.t0, cal: Self.cal, newId: { "x" }) == nil)
        let water = try #require(Drafts.presetFields(OnboardingPresets.preset("gen-water"), now: Self.t0, cal: Self.cal, newId: { "x" }))
        #expect(water["visibility"] == nil)
    }

    // MARK: The other benches' rows

    /// check-timeprojgame: New tracker writes a linked step (titled by the
    /// editor before then), and holds a step title to 400 bytes.
    @Test func projectSteps() throws {
        let run = "at://did:plc:test/to.atpota.tracker.number/run"
        var d = TrackerDraft(substrate: .project, name: "K")
        d.config.milestones = [MilestoneRow(id: "x", title: "", trackerUri: run)]
        let created = Drafts.buildFields(d, now: Self.t0, cal: Self.cal, newId: { "new" })
        let first = try #require(created["milestones"]?.arrayValue?.first?.objectValue)
        #expect(first["trackerUri"] == .string(run) && first["title"] == "Milestone")

        let cjk = String(repeating: "漢", count: 200)
        let steps = Drafts.serializeMilestones([MilestoneRow(id: "a", title: cjk)], newId: { "new" })
        let title = try #require(steps.first?.objectValue?["title"]?.stringValue)
        #expect(title.utf8.count <= 400 && JSText.utf16Count(title) == 133)
        // A step with no id is given one; a manual step is not done.
        #expect(Drafts.serializeMilestones([MilestoneRow(id: "", title: "Paint")], newId: { "made" })
            == [["id": "made", "title": "Paint", "order": 0, "done": false]])
    }

    /// check-connection: a tracker draft's name and unit follow the source
    /// until typed (`ConnectionForm.withSource` and `withMetric` over a whole
    /// draft). `auto` is `pickKind(EMPTY_DRAFT, 'auto')`: an amount with a
    /// connection to fill in.
    @Test func nameAndUnitFollowTheSourceUntilTyped() throws {
        let amount = try #require(Drafts.preset(for: .number, .value))
        let auto = Drafts.withConnection(Drafts.applyPreset(.empty, amount))
        let id = { "row" }
        var d = ConnectionForm.withSource(auto, "app.bsky.feed.post", newId: id)
        #expect(d.name == "Bluesky posts" && d.config.unit == "posts" && d.connection?.collection == "app.bsky.feed.post")
        d = ConnectionForm.withSource(d, "fm.teal.alpha.feed.play", newId: id)
        #expect(d.name == "teal.fm plays" && d.config.unit == "plays" && d.connection?.dateField == "playedTime")
        d.name = "Songs"
        d = ConnectionForm.withSource(d, "app.bsky.feed.like", newId: id)
        #expect(d.name == "Songs" && d.config.unit == "likes")
        d = ConnectionForm.withSource(d, "xyz.statusphere.status", newId: id)
        #expect(d.name == "Songs" && d.config.unit == "")
        var m = ConnectionForm.withSource(auto, "fm.teal.alpha.feed.play", newId: id)
        m = ConnectionForm.withMetric(m, "distinct", newId: id)
        #expect(m.connection?.metric == "distinct" && m.config.unit == "")
        m.config.unit = "artists"
        m = ConnectionForm.withMetric(m, "sum", newId: id)
        #expect(m.config.unit == "artists")
        m.config.unit = ""
        m = ConnectionForm.withMetric(m, "count", newId: id)
        #expect(m.config.unit == "plays")
    }

    /// check-glyphs: a draft with no kind has no glyph subject, and none
    /// reads as the amount.
    @Test func theGlyphOfADraft() {
        #expect(TrackerGlyph.draftAsTracker(TrackerDraft.empty) == nil)
        #expect(TrackerGlyph.draftAsTracker(nil as TrackerDraft?) == nil)
        #expect(TrackerGlyph.name(for: TrackerGlyph.draftAsTracker(TrackerDraft.empty)) == .amount)
        var run = TrackerDraft(substrate: .number, inputMethod: .value, name: "Run")
        #expect(TrackerGlyph.name(for: TrackerGlyph.draftAsTracker(run)) == .run)
        // From another app: the plug before its source is picked.
        run.name = ""
        run.connection = ConnectionDraft(metric: "count", dateField: "createdAt")
        #expect(TrackerGlyph.name(for: TrackerGlyph.draftAsTracker(run)) == .plug)
    }
}
