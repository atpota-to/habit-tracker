// docs/ios/port/05-utils-trackers.md §5.3: a stored tracker as a settings
// draft, what is locked, what a Save writes and what it would remove; §3.3a's
// Apple Health locks. `scripts/check-tracker-form.mjs`'s settings and metrics
// groups, `check-timeprojgame.mjs`'s on a settings Save and
// `check-goal-pace.mjs`'s on figures, computed by Node 22,
// `TZ=Europe/London`, en-US.

import Foundation
import Testing
@testable import TrackerKit

@Suite struct TrackerFormSettingsTests {
    typealias X = FormsFixture
    typealias F = TrackerForm

    private static let run = X.tracker(.number, "run", """
    {"name":"Run","inputMethod":"value","unit":"km","scale":1,"color":"brick","prompt":"How far did you run?","visibility":"public",
     "presets":[{"id":"p1","value":50,"op":"set"},{"id":"p2","value":100,"op":"set"}],"entry":{"step":1,"min":0,"max":1000},
     "goal":{"type":"reach","aggregation":"sum","targetValue":200,"period":"week","scope":"current"}}
    """)
    private static let strength = X.tracker(.dataset, "s", """
    {"name":"Strength","inputMethod":"form","fields":[{"key":"exercise","label":"Exercise","type":"text"},
      {"key":"weight","label":"Weight","type":"number","unit":"kg","scale":1}],
     "rollups":[{"key":"volume","label":"Volume","expr":"weight * 2"}]}
    """)
    private static let night = X.tracker(.game, "n", """
    {"name":"Game night","format":"versus","roundFields":[{"key":"points","label":"Points","type":"number","scale":0},
      {"key":"bonus","label":"Bonus","type":"number","scale":0}],
     "scoring":{"key":"points","aggregation":"sum","direction":"high"},"resultMode":"derived"}
    """)

    /// A row of a patch's list, by its key.
    private func row(_ patch: RecordPatch, _ list: String, _ key: String) -> JSONObject? {
        patch.values[list]?.arrayValue?.compactMap(\.objectValue).first { $0["key"] == .string(key) }
    }
    private func changed(_ initial: TrackerDraft, _ d: TrackerDraft) -> Bool { F.draftChanged(initial, d, system: .metric) }

    // MARK: - A draft and back

    @Test func anAmountReadsBackTheSame() {
        let d = X.draft(Self.run)
        #expect(d.name == "Run" && d.prompt == "How far did you run?" && d.config.scale == 1 && d.config.unit == "km")
        #expect(d.config.presets?.map(\.value) == ["5", "10"])
        #expect(F.kindOf(d) == .amount)
        let back = X.built(d)
        #expect(back["unit"] == "km" && back["scale"] == 1 && back["prompt"] == "How far did you run?")
        #expect(back["presets"] == Self.run.value["presets"])
        #expect(X.patch(d, d, Self.run, count: 3) == RecordPatch() && !changed(d, d))
    }

    @Test func whatASaveWrites() {
        let d = X.draft(Self.run)
        var edited = d.with(#"{"name":"Morning run","prompt":""}"#)
        edited.config.unit = "mi"
        edited.config.scale = 2
        let locked = X.patch(d, edited, Self.run, count: 3)
        #expect(locked.values["name"] == "Morning run" && locked.values["unit"] == "mi" && locked.removed == ["prompt"])
        #expect(locked["scale"] == nil)
        #expect(changed(d, edited))
        let free = X.patch(d, edited, Self.run, count: 0)
        #expect(free.values["scale"] == 2 && free.values["presets"]?.arrayValue?.first?.objectValue?["value"] == 500)
        #expect(free["goal"] == nil && free["visibility"] == nil)
        // A name is never cleared.
        #expect(X.patch(d, d.with(#"{"name":"  "}"#), Self.run) == RecordPatch())
    }

    @Test func eachTapKeepsTheGuardrail() {
        let water = X.tracker(.number, "w", #"{"name":"Water","inputMethod":"counter","scale":0,"entry":{"step":1,"max":30}}"#)
        let d = X.draft(water)
        var two = d
        two.config.step = 2
        #expect(X.patch(d, two, water) == ["entry": .set(["max": 30, "step": 2])])
    }

    @Test func aRatingsRangeIsFixedItsNamesAreNot() throws {
        let mood = X.tracker(.number, "m", #"{"name":"Mood","inputMethod":"rating","scale":0,"rating":{"min":1,"max":5}}"#)
        let d = X.draft(mood)
        var edited = d
        edited.config.rating = RatingDraft(min: 0, max: 10, labels: ["Awful"])
        let rating = try #require(X.patch(d, edited, mood, count: 4).values["rating"]?.objectValue)
        #expect(rating["min"] == 1 && rating["max"] == 5 && rating["labels"]?.arrayValue?.first == "Awful")
    }

    @Test func aFormsColumns() throws {
        let d = X.draft(Self.strength)
        #expect(d.config.fields?.count == 2 && d.config.fields?.first?.id.isEmpty == false)
        #expect(X.built(d)["fields"] == Self.strength.value["fields"])
        var edited = d
        edited.config.fields?[1].type = "text"
        edited.config.fields?[1].scale = 0
        edited.config.fields?[1].label = "Load"
        let weight = try #require(row(X.patch(d, edited, Self.strength, count: 2), "fields", "weight"))
        #expect(weight["type"] == "number" && weight["scale"] == 1 && weight["label"] == "Load")
    }

    @Test func aProjectsStepsAreNeverRewritten() {
        let reno = X.tracker(.project, "p", #"{"name":"Reno","milestones":[{"id":"a","title":"Plan","done":true,"order":0}],"targetDate":"2026-12-01T00:00:00.000Z"}"#)
        let d = X.draft(reno)
        #expect(d.config.targetDate == "2026-12-01")
        #expect(X.patch(d, d.with(#"{"name":"Kitchen"}"#), reno) == ["name": .set("Kitchen")])
    }

    @Test func aGamesFormat() throws {
        let darts = X.tracker(.game, "g", #"{"name":"Darts","inputMethod":"scorecard","format":"versus","roundFields":[{"key":"score","label":"Score","type":"number","scale":0}]}"#)
        let d = X.draft(darts)
        var solo = d
        solo.config.format = .solo
        #expect(X.patch(d, solo, darts, count: 0)["format"] != nil)
        // Once matches exist the format is fixed, a stored score column keeps its type, who wins stays open.
        var edited = solo
        edited.config.scoring = ScoringRule(raw: ["key": "score", "aggregation": "sum", "direction": "low"])
        edited.config.roundFields?[0].type = "text"
        edited.config.roundFields?[0].label = "Points"
        let patch = X.patch(d, edited, darts, count: 3)
        #expect(patch["format"] == nil)
        #expect(patch.values["scoring"]?.objectValue?["direction"] == "low")
        let score = try #require(row(patch, "roundFields", "score"))
        #expect(score["type"] == "number" && score["label"] == "Points")
    }

    @Test func aGamesScoredColumn() {
        let d = X.draft(Self.night)
        var edited = d
        edited.config.scoring = ScoringRule(raw: ["key": "bonus", "aggregation": "sum", "direction": "low"])
        let locked = X.patch(d, edited, Self.night, count: 3).values["scoring"]?.objectValue
        #expect(locked?["key"] == "points" && locked?["direction"] == "low")
        #expect(X.patch(d, edited, Self.night, count: 0).values["scoring"]?.objectValue?["key"] == "bonus")
        var dropped = d
        dropped.config.roundFields?.removeAll { $0.key == "bonus" }
        #expect(F.removedParts(Self.night, dropped, viewer: X.metric).columns == ["Bonus"])
        #expect(F.removedParts(Self.night, d, viewer: X.metric).columns == [])
    }

    // MARK: - A project's steps

    private func rows(_ text: String) -> [MilestoneRow] {
        (StoreVectors.json(text).arrayValue ?? []).compactMap(\.objectValue).map(MilestoneRow.init(js:))
    }
    private func steps(_ text: String) -> [Milestone] {
        (StoreVectors.json(text).arrayValue ?? []).compactMap(Milestone.init(json:))
    }

    @Test func stepsKeepWhatTheyHad() {
        let stored = steps("""
        [{"id":"a","title":"Plan","done":true,"doneAt":"2026-10-01T10:00:00.000Z","order":0},
         {"id":"b","title":"Tiles","trackerUri":"at://x/y/z","order":1},{"id":"c","title":"Paint","done":false,"order":2}]
        """)
        let out = F.mergeMilestones(stored: stored, rows: rows("""
        [{"id":"c","title":"Paint walls"},{"id":"a","title":"Plan"},{"id":"b","title":"Tiles","trackerUri":"at://x/y/z"},
         {"id":"n","title":" Grout "},{"id":"blank","title":"  "}]
        """))
        #expect(out == steps("""
        [{"id":"c","title":"Paint walls","done":false,"order":0},
         {"id":"a","title":"Plan","done":true,"doneAt":"2026-10-01T10:00:00.000Z","order":1},
         {"id":"b","title":"Tiles","trackerUri":"at://x/y/z","order":2},{"id":"n","title":"Grout","done":false,"order":3}]
        """))
        // A step cleared keeps its old title.
        #expect(F.mergeMilestones(stored: stored, rows: rows(#"[{"id":"a","title":""}]"#)).first?.raw["title"] == "Plan")
    }

    @Test func aSaveWritesAChangedLink() {
        let run = "at://me/app.ethogram.number/run", mood = "at://me/app.ethogram.number/mood"
        let stored = steps(#"[{"id":"a","title":"A","done":true,"doneAt":"x","order":0,"weight":2,"dueDate":"d"},{"id":"b","title":"B","trackerUri":"\#(run)","order":1}]"#)
        let out = F.mergeMilestones(stored: stored, rows: rows(#"[{"id":"a","title":"A","trackerUri":"\#(mood)"},{"id":"b","title":"B","trackerUri":null}]"#))
        #expect(out[0].raw["trackerUri"] == .string(mood) && out[0].raw["done"] == nil)
        #expect(out[0].raw["weight"] == 2 && out[0].raw["dueDate"] == "d")
        #expect(out[1].raw["trackerUri"] == nil && out[1].raw["done"] == false)
        let kept = F.mergeMilestones(stored: stored, rows: rows(#"[{"id":"a","title":"A2"},{"id":"b","title":"B","trackerUri":"\#(run)"}]"#))
        #expect(kept[0].raw["done"] == true && kept[0].raw["title"] == "A2" && kept[1].raw["trackerUri"] == .string(run))
        // A title holds to the lexicon's bytes.
        let long = F.mergeMilestones(stored: [], rows: [MilestoneRow(js: ["id": "n", "title": .string(String(repeating: "漢", count: 250))])])
        #expect((long.first?.raw["title"]?.stringValue?.utf8.count ?? 0) <= 400)
    }

    // MARK: - What stops Save, and what it removes

    private static let form = TrackerDraft("""
    {"substrate":"dataset","inputMethod":"form","name":"Strength","config":{
      "fields":[{"id":"r1","key":"exercise","label":"Exercise","type":"text"},{"id":"r2","key":"sets","label":"Sets","type":"number","scale":0},
        {"id":"r3","key":"reps","label":"Reps","type":"number","scale":0}],
      "rollups":[{"id":"t1","key":"volume","label":"Volume","expr":"sets * reps","unit":"kg","scale":0}]}}
    """)

    private func save(_ d: TrackerDraft, _ storedKeys: Set<String> = []) -> String {
        F.settingsBlocker(d, storedKeys: storedKeys, cal: X.cal)
    }

    @Test func whatStopsSave() {
        let d = Self.form, keys: Set<String> = ["exercise", "sets", "reps"]
        #expect(save(d, keys) == "")
        var blank = d
        blank.config.fields?[1].label = ""
        #expect(save(blank, keys) == "Name every column that holds data")
        // A new one is asked for its emoji first (D-36); the web's draft here has 🏋️.
        #expect(F.createBlocker(blank, cal: X.cal) == F.emojiBlocker)
        blank.icon = "\u{1F3CB}\u{FE0F}"
        #expect(F.createBlocker(blank, cal: X.cal) == "Fix how Volume is worked out, or remove it")
        #expect(save(d.with(#"{"name":" "}"#)) == "Name it to save")
        #expect(save(d.with(#"{"config":{"fields":[{"id":"x","key":"a","label":"","type":"number"}]}}"#)) == "Name your column to save")
        let gone = d.with(#"{"goal":{"type":"reach","basis":"field","key":"weight","aggregation":"sum","targetValue":10}}"#)
        #expect(F.createBlocker(gone.with(#"{"icon":"🏋️"}"#), cal: X.cal) == "Choose what the goal measures")
        // Settings never ask for one.
        #expect(save(gone, keys) != F.emojiBlocker && save(d, keys) == "")
    }

    @Test func whatASaveRemoves() {
        let stored = X.tracker(.dataset, "s", """
        {"name":"Strength","fields":[{"key":"exercise","label":"Exercise","type":"text"},{"key":"sets","label":"Sets","type":"number"},
          {"key":"reps","label":"Reps","type":"number"}],
         "rollups":[{"key":"volume","label":"Volume","expr":"sets * reps","unit":"kg","scale":0}]}
        """)
        var less = Self.form
        less.config.fields?.removeAll { $0.key == "sets" }
        less.config.rollups = []
        let removed = F.removedParts(stored, less, viewer: X.metric)
        #expect(removed.columns == ["Sets"] && removed.totals == ["Volume"])
        #expect(F.removedParts(stored, Self.form, viewer: X.metric) == RemovedParts())
        // A stored total keeps its unit and scale through an edit.
        #expect(X.built(Self.form)["rollups"] == stored.value["rollups"])
    }

    @Test func aRenamedNewColumnIsFollowed() throws {
        let fresh = Self.form.with("""
        {"config":{"fields":[{"id":"n1","key":"sets","label":"Sets","type":"number"},{"id":"n2","key":"reps","label":"Reps","type":"number"}],
          "rollups":[{"id":"t","key":"vol","label":"Vol","expr":"sets * reps"}]},
         "goal":{"type":"reach","basis":"field","key":"sets","aggregation":"sum","targetValue":3}}
        """)
        var rows = try #require(fresh.config.fields)
        rows[0].key = "rounds"
        rows[0].label = "Rounds"
        let renamed = F.setColumns(fresh, rows, system: .metric)
        #expect(renamed.config.rollups?.first?.expr == "rounds * reps" && renamed.goal?.key == "rounds")
        var totals = try #require(fresh.config.rollups)
        totals[0].key = "load"
        totals[0].label = "Load"
        let onTotal = fresh.with(#"{"goal":{"type":"reach","basis":"rollup","key":"vol","aggregation":"sum","targetValue":1}}"#)
        #expect(F.setTotals(onTotal, totals, system: .metric).goal?.key == "load")
    }

    // MARK: - The preview, and a change from another device

    @Test func thePreviewIsTheTrackerAsSaveWouldLeaveIt() {
        let water = X.tracker(.number, "w", """
        {"name":"Water","inputMethod":"counter","unit":"glasses","scale":0,"visibility":"unlisted",
         "goal":{"type":"reach","aggregation":"latest","targetValue":8,"cadence":{"frequency":"daily"}}}
        """)
        let d = X.draft(water)
        #expect(F.previewTracker(water, d, fields: X.patch(d, d, water)).value == water.value)
        var renamed = d.with(#"{"name":"Fluids","color":"moss"}"#)
        renamed.config.unit = "cups"
        let v = F.previewTracker(water, renamed, fields: X.patch(d, renamed, water)).value
        #expect(v["name"] == "Fluids" && v["unit"] == "cups" && v["color"] == "moss" && v["goal"] == water.value["goal"])
        #expect(F.previewTracker(water, d.with(#"{"goal":null}"#)).value["goal"] == nil)
        let open = d.with(#"{"visibility":"public"}"#)
        #expect(F.previewTracker(water, open).value["visibility"] == "public")
        // A space tracker keeps its space.
        let inSpace = X.tracker(.number, "w", X.changed(water, #"{"visibility":null}"#).value, space: StoreVectors.personal)
        let shown = F.previewTracker(inSpace, open)
        #expect(shown.value["visibility"] == nil && shown.space == StoreVectors.personal)
    }

    @Test func aStoredChangeKeepsTheRows() throws {
        let shown = X.draft(Self.strength), fresh = X.draft(Self.strength)
        #expect(fresh.config.fields?[0].id != shown.config.fields?[0].id)
        let edited = X.changed(Self.strength, """
        {"fields":[{"key":"exercise","label":"Lift","type":"text"},{"key":"weight","label":"Weight","type":"number","unit":"kg","scale":1},
          {"key":"reps","label":"Reps","type":"number"}]}
        """)
        let read = X.draft(edited), next = F.keepRowIds(shown, read)
        let was = try #require(shown.config.fields?.map(\.id)), now = try #require(next.config.fields)
        #expect(now[0].id == was[0] && now[1].id == was[1] && now[0].label == "Lift")
        #expect(!now[2].id.isEmpty && !was.contains(now[2].id))
        #expect(next.config.rollups?[0].id == shown.config.rollups?[0].id)
        #expect(X.built(next) == X.built(read))

        let games = X.draft(Self.night), later = F.keepRowIds(games, X.draft(X.changed(Self.night, #"{"name":"Darts night"}"#)))
        #expect(later.config.roundFields?.map(\.id) == games.config.roundFields?.map(\.id) && later.name == "Darts night")
        let run = X.draft(Self.run)
        #expect(F.keepRowIds(run, run) == run && F.keepRowIds(nil, run) == run)

        // A row with no key keeps nothing, and without totals before, the ones read stay.
        let before = TrackerDraft(#"{"config":{"fields":[{"id":"x1","label":"A"},{"id":"x2","key":"b"}]}}"#)
        let after = TrackerDraft(#"{"config":{"fields":[{"id":"n1","key":"b"},{"id":"n2","key":"a"}],"rollups":[{"id":"r1","key":"v"}]},"name":"N"}"#)
        #expect(F.keepRowIds(before, after)
            == TrackerDraft(#"{"config":{"fields":[{"id":"x2","key":"b"},{"id":"n2","key":"a"}],"rollups":[{"id":"r1","key":"v"}]},"name":"N"}"#))
    }

    @Test func aPrecisionMovesEveryFigure() {
        func goal(_ target: Int, _ start: Int, _ a: Int, _ b: Int) -> Goal {
            Goal(raw: X.object(#"{"type":"reach","aggregation":"sum","targetValue":\#(target),"startValue":\#(start),"checkpoints":[{"value":\#(a),"name":"a"},{"value":\#(b)}]}"#))
        }
        #expect(F.rescaleGoal(goal(240, 10, 100, 200), from: 1, to: 2) == goal(2400, 100, 1000, 2000))
        #expect(F.rescaleGoal(goal(2400, 100, 1000, 2000), from: 2, to: 1) == goal(240, 10, 100, 200))
        #expect(F.rescaleGoal(goal(240, 10, 100, 200), from: 1, to: 1) == goal(240, 10, 100, 200))
        // Half up, and a checkpoint keeps its day.
        func dated(_ target: Int, _ value: Int) -> Goal {
            Goal(raw: X.object(#"{"type":"reach","aggregation":"sum","targetValue":\#(target),"checkpoints":[{"value":\#(value),"date":"2026-06-30T12:00:00.000Z"}]}"#))
        }
        #expect(F.rescaleGoal(dated(2405, 155), from: 1, to: 0) == dated(241, 16))
        #expect(F.rescaleGoal(nil, from: 1, to: 2) == nil)
        #expect(F.precisionOptions(locale: Units.enUS).map(\.label) == ["5", "5.2", "5.25"])
        #expect(F.precisionOptions(current: 4, locale: Units.enUS).map(\.value) == [0, 1, 2, 4])
        // It moves the goal's figure and never what was typed.
        let run = X.pick(.amount).with(#"{"name":"Run","config":{"unit":"km","scale":1},"goal":{"type":"reach","targetValue":200}}"#)
        let two = F.setPrecision(run, 2, viewer: X.metric)
        #expect(two.config.scale == 2 && two.goal?.targetValue == 2000)
        var planned = run
        planned.goal = dated(2405, 1000)
        let finer = F.setPrecision(planned, 2, viewer: X.metric)
        #expect(finer.config.scale == 2 && finer.goal == dated(24050, 10000))
        let range = run.with(#"{"goal":{"type":"range","min":70,"max":90}}"#)
        let one = F.setPrecision(range, 0, viewer: X.metric).goal
        #expect(one?.min == 7 && one?.max == 9)
    }

    // MARK: - Metrics (07, D-26)

    @Test func noMetricsNoKey() {
        let plain = [
            X.measuredRun, X.tracker(.number, "w", #"{"name":"Water","inputMethod":"counter","scale":0}"#),
            X.tracker(.time, "r", #"{"name":"Reading","inputMethod":"clock","categories":["Fiction"]}"#),
            X.changed(X.metricStrength(), #"{"metrics":null}"#), X.tracker(.list, "j", #"{"name":"Journal","inputMethod":"composer"}"#),
        ]
        for t in plain {
            let d = X.draft(t)
            #expect(d.metrics == [] && X.built(d)["metrics"] == nil)
            #expect(X.patch(d, d, t, count: 3) == RecordPatch() && !changed(d, d))
        }
        #expect(TrackerDraft.empty.metrics == nil)
        for kind in F.kinds.map(\.id) + [.auto] { #expect(X.pick(kind).metrics == nil) }
    }

    private static let odd = X.metricStrength("""
    [{"key":"week-volume","label":"This week’s volume","basis":"rollup","field":"volume","aggregation":"sum","period":"week"},
     {"key":"gone","label":"Longest hold","basis":"field","field":"hold","aggregation":"max","period":"all"},
     {"key":"hr","label":"Heart rate","basis":"heart","field":"hr","aggregation":"mean","period":"week"}]
    """)

    /// A broken one and another client's basis too.
    @Test func metricsReadBackExactly() {
        let connected = X.changed(X.metricRun, #"{"connection":{"collection":"app.bsky.feed.post","metric":"count"}}"#)
        for t in [X.metricRun, Self.odd, X.metricReading, X.metricRide, connected] {
            let d = X.draft(t)
            #expect(X.built(d)["metrics"] == t.value["metrics"])
            #expect(X.patch(d, d, t, count: 5) == RecordPatch() && !changed(d, d))
        }
    }

    @Test func aMetricsEditSaves() throws {
        let t = X.metricRun, d = X.draft(t)
        var renamed = d
        let october = try #require(d.metrics?.first)
        renamed.metrics?[0] = MetricForm.editMetric(t, october, .label("October"))
        let patch = X.patch(d, renamed, t, count: 10)
        #expect(patch.changes.count == 1)
        let first = try #require(patch.values["metrics"]?.arrayValue?.first?.objectValue)
        #expect(first["label"] == "October" && first["key"] == "this-month")
        #expect(changed(d, renamed))
        #expect(F.previewTracker(t, renamed, fields: patch).value["metrics"] == patch.values["metrics"])

        var none = d
        none.metrics = []
        let removed = X.patch(d, none, t, count: 10)
        #expect(removed == RecordPatch(removing: ["metrics"]))
        #expect(F.previewTracker(t, none, fields: removed).value["metrics"] == nil)
        // A blank name saves as the one it offered, and never stops Save.
        var blank = d
        blank.metrics?[0].raw["label"] = "  "
        let named = X.patch(d, blank, t, count: 10).values["metrics"]?.arrayValue?.first?.objectValue
        #expect(named?["label"] == "This month’s distance" && save(blank) == "")
    }

    @Test func whatCarriesMetrics() {
        let list = #""metrics":[{"key":"days","label":"Days","basis":"count","aggregation":"count","period":"week"}]"#
        // A yes or no's, made by hand, stay until removed.
        let floss = X.tracker(.number, "y", #"{"name":"Floss","inputMethod":"toggle","scale":0,\#(list)}"#)
        let d = X.draft(floss)
        #expect(X.built(d)["metrics"] == floss.value["metrics"] && X.patch(d, d, floss) == RecordPatch())
        var none = d
        none.metrics = []
        #expect(X.patch(d, none, floss) == RecordPatch(removing: ["metrics"]))
        // A list writes none, and leaves its record alone.
        let journal = X.tracker(.list, "j", #"{"name":"Journal","inputMethod":"composer",\#(list)}"#)
        let l = X.draft(journal)
        #expect(X.built(l)["metrics"] == nil && X.patch(l, l, journal) == RecordPatch())
    }

    @Test func whatASaveWouldBreak() {
        let t = X.metricStrength(), d = X.draft(t)
        func broken(_ t: TrackerRef, _ d: TrackerDraft) -> [String] { F.removedParts(t, d, viewer: X.metric).metrics }
        #expect(broken(t, d) == [])
        var noTotals = d
        noTotals.config.rollups = []
        #expect(F.removedParts(t, noTotals, viewer: X.metric) == RemovedParts(columns: [], totals: ["Volume"], metrics: ["This week’s volume"]))
        var noWeight = noTotals
        noWeight.config.fields?.removeAll { $0.key == "weight" }
        #expect(F.removedParts(t, noWeight, viewer: X.metric)
            == RemovedParts(columns: ["Weight"], totals: ["Volume"], metrics: ["This week’s volume", "Heaviest"]))
        // One removed with its column is not named; one already broken is not news.
        noWeight.metrics?.removeAll { $0.raw["key"] != "week-volume" }
        #expect(broken(t, noWeight) == ["This week’s volume"])
        #expect(broken(Self.odd, X.draft(Self.odd)) == [])

        let reading = X.draft(X.metricReading)
        #expect(broken(X.metricReading, reading.with(#"{"config":{"categories":["Non-fiction"]}}"#)) == ["Fiction this week"])
        #expect(F.removedParts(X.metricReading, reading, viewer: X.metric) == RemovedParts())
        #expect(broken(X.metricRun, X.draft(X.metricRun)) == [])
    }

    // MARK: - Locks

    @Test func whatLogsLock() {
        #expect(F.locks(for: Self.run, count: 3) == Locks(count: 3, inputMethod: true, scale: true, dimension: true))
        #expect(F.locks(for: Self.run) == Locks() && F.locks(for: Self.run, count: 0) == Locks())
        #expect(F.locks(for: Self.strength, count: 2) == Locks(count: 2, inputMethod: true, entryMode: true, fieldKeys: ["exercise", "weight"]))
        let game = F.locks(for: Self.night, count: 3)
        #expect(game.game && game.fieldKeys == ["points", "bonus"] && !game.dimension && !game.scale)
    }

    /// 25 §3.3: what the web's locks don't name.
    @Test func whatAppleHealthLocks() {
        func health(_ metric: String, _ direction: String) -> String { #"{"health":{"metric":"\#(metric)","direction":"\#(direction)"}}"# }
        func locks(_ t: TrackerRef?, _ device: HealthDeviceEntry? = nil) -> HealthFormLocks { F.healthLocks(t, device: device) }
        let all = HealthFormLocks(howLogged: true, unit: true, dimension: true)
        #expect(locks(nil) == HealthFormLocks() && locks(Self.run) == HealthFormLocks())
        for direction in ["read", "both"] {
            #expect(locks(X.changed(Self.run, health("distanceWalkingRunning", direction))) == all)
            #expect(locks(X.changed(X.measuredRun, health("distanceWalkingRunning", direction))) == all)
        }
        #expect(locks(X.changed(Self.run, health("distanceWalkingRunning", "write"))) == HealthFormLocks())
        // A sensitive type's link is only on this device.
        let mood = X.tracker(.number, "m", #"{"name":"Mood","inputMethod":"rating"}"#)
        let here = HealthDeviceEntry(syncHere: true, metric: "stateOfMind", localLink: ["metric": "stateOfMind", "direction": "read"])
        #expect(locks(mood) == HealthFormLocks() && locks(mood, here) == all)
        // A workout keeps its sport, and only that.
        let running = X.tracker(.dataset, "r", #"{"name":"Running","inputMethod":"form","entryMode":"workout","sport":"run","fields":[]}"#)
        #expect(locks(running) == HealthFormLocks())
        #expect(locks(X.changed(running, health("workout", "read"))) == HealthFormLocks(sport: true))
        #expect(locks(X.changed(running, health("workout", "write"))) == HealthFormLocks())
    }
}
