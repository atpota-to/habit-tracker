// docs/ios/port/05-utils-trackers.md §5.3, workouts and their routes (D-28):
// a sport picked in step 1, the columns that turn on and off, a sport changed
// in settings, and what Routes offers and saves.
// `scripts/check-tracker-form.mjs`'s "workouts" and "routes" groups and
// `check-glyphs.mjs`'s on a workout's draft, computed by Node 22,
// `TZ=Europe/London`, en-US.

import Foundation
import Testing
@testable import TrackerKit

@Suite struct TrackerFormWorkoutTests {
    typealias X = FormsFixture
    typealias F = TrackerForm

    private static let now = FormsFixture.at("2026-11-03T12:00:00Z")

    private static func pick(_ sport: String, _ viewer: UnitsViewer = FormsFixture.metric) -> TrackerDraft {
        F.pickSport(X.pick(.workout), sport, system: viewer.system)
    }

    /// A workout made through New tracker, stored; the store always writes a
    /// visibility.
    private static func made(_ sport: String, _ viewer: UnitsViewer = FormsFixture.metric, _ extra: JSONObject = [:]) -> TrackerRef {
        let record = X.built(pick(sport, viewer), viewer.system, now: now).merging(["visibility": "public"]) { $1 }
        return X.tracker(.dataset, "w1", record.merging(extra) { $1 })
    }
    private static func routed(_ v: String) -> TrackerRef { made("run", X.metric, ["routes": ["visibility": .string(v)]]) }
    private static func form(_ text: String = #"{"name":"Strength","inputMethod":"form","fields":[{"key":"reps","label":"Reps","type":"number","scale":0}]}"#) -> TrackerRef {
        X.tracker(.dataset, "s", text)
    }

    private func keys(_ d: TrackerDraft) -> [String] { d.config.fields?.map(\.key) ?? [] }
    private func column(_ d: TrackerDraft, _ key: String) -> FieldDraftRow? { d.config.fields?.first { $0.key == key } }
    private func metricKeys(_ d: TrackerDraft) -> [JSONValue?] { d.metrics?.map { $0.raw["key"] } ?? [] }
    private func defaults(_ sport: String) -> JSONValue { .array(Workout.defaultMetrics(Workout.sportEntry(sport)).map(JSONValue.object)) }
    private func turn(_ d: TrackerDraft, _ key: String, _ on: Bool, create: Bool = false,
                      visibility: [String: FieldVisibility] = [:], stored: TrackerRef? = nil, locks: Locks? = nil) -> TrackerDraft {
        let fields = (stored?.value["fields"]?.arrayValue ?? []).compactMap(FieldDef.init(json:))
        return F.setWorkoutColumn(d, key, on: on, create: create, storedVisibility: visibility, storedFields: fields, locks: locks,
                                  system: .metric)
    }

    // MARK: - Step 1 asks the sport

    @Test func aWorkoutAsksItsSportFirst() {
        let w = X.pick(.workout)
        #expect(w.substrate == .dataset && w.inputMethod == .form && F.kindOf(w) == .workout)
        #expect(w.config == TrackerDraft(#"{"config":{"entryMode":"workout"}}"#).config && w.metrics == nil)
        #expect(F.kindOf(TrackerDraft(#"{"substrate":"dataset","presetId":"workout","config":{}}"#)) == .form)
        func step(_ s: FormStep, _ d: TrackerDraft) -> String { F.stepBlocker(s, d, cal: X.cal) }
        #expect(step(.kind, w) == "Pick a sport to continue" && F.createBlocker(w, cal: X.cal) == "Pick a sport to continue")
        #expect(F.settingsBlocker(w.with(#"{"name":"Running"}"#), cal: X.cal) == "Pick a sport to save")
        #expect(F.reachableStep(.goal, w, cal: X.cal) == .kind && F.reachableStep(.details, w, cal: X.cal) == .kind)
        #expect(value(w) == "A workout" && X.pick(.workout, from: w) == w)
        let form = X.pick(.form)
        #expect(F.pickSport(form, "run", system: .metric) == form)
        #expect(F.pickSport(w, "ski", system: .metric) == w && F.pickSport(w, "", system: .metric) == w)
    }

    private func value(_ d: TrackerDraft) -> String {
        F.stepValue(.kind, d, viewer: X.metric, now: Self.now, cal: X.cal, locale: X.locale)
    }

    @Test(arguments: [FormsFixture.metric, FormsFixture.imperial]) func eachSportSeedsItsTemplate(_ viewer: UnitsViewer) {
        for sport in Workout.sports {
            let id = sport.id?.rawValue ?? "", d = Self.pick(id, viewer)
            #expect(d.name == sport.name && d.config.rollups == [])
            #expect(keys(d) == Workout.keys.filter(sport.defaultColumns.contains).map(\.rawValue))
            #expect(d.config.fields?.allSatisfy { !$0.id.isEmpty } == true)
            for row in d.config.fields ?? [] where row.dimension != nil {
                #expect(row.unitPick == MeasureDimension.named(row.dimension)?.unit(viewer.system).rawValue)
            }
            #expect(F.stepBlocker(.kind, d, cal: X.cal) == "" && value(d) == "A workout · \(sport.label)")
            let b = X.built(d, viewer.system)
            #expect(b["entryMode"] == "workout" && b["sport"] == .string(id) && b["inputMethod"] == "form")
            // Nobody has picked who can see its heart rate, so it is kept off
            // the profile.
            let columns: JSONObject = ["entryMode": "workout", "fields": .array(Workout.workoutColumns(sport).map(JSONValue.object))]
            #expect(b["fields"] == HealthData.withHeartVisibility(columns, nil)["fields"])
            #expect(b["rollups"] == nil && b["routes"] == nil && b["metrics"] == defaults(id))
            #expect(F.createBlocker(d, cal: X.cal) == "" && F.pickSport(d, id, system: viewer.system) == d)
        }
    }

    @Test func switchingASportKeepsWhatWasTyped() {
        let run = Self.pick("run")
        func swim(_ text: String) -> TrackerDraft { F.pickSport(run.with(text), "swim", system: .metric) }
        let typed = #"{"name":"Lunch loops","color":"moss","prompt":"How far today?","icon":"🌤️","description":"At lunch"}"#
        let ride = F.pickSport(run.with(typed), "ride", system: .metric)
        #expect(ride.name == "Lunch loops" && ride.color == "moss" && ride.prompt == "How far today?")
        #expect(ride.icon == "🌤️" && ride.description == "At lunch")
        // The sport's own emoji follows the sport (D-37); one the person picked stays (above).
        #expect(run.icon == "🏃" && F.pickSport(run, "ride", system: .metric).icon == "🚴" && swim("{}").icon == "🏊")
        // Leaving A workout drops the sport's emoji, never a picked one.
        #expect(X.pick(.count, from: run).icon == "" && X.pick(.count, from: run.with(typed)).icon == "🌤️")
        #expect(keys(ride) == ["distance", "moving", "elevation", "hr", "cadence"] && column(ride, "cadence")?.unit == "rpm")
        #expect(swim("{}").name == "Swimming" && swim(#"{"name":"  "}"#).name == "Swimming" && swim(#"{"color":""}"#).color == "slate")
        // A goal stays only while the new sport has what it reads.
        var goal = run
        goal.goal = Goal(raw: Workout.weeklyDistanceGoal(Workout.sportEntry("run"), system: .metric))
        #expect(F.pickSport(goal, "swim", system: .metric).goal == goal.goal)
        #expect(swim(#"{"goal":{"type":"reach","basis":"field","key":"elevation","targetValue":1}}"#).goal == nil)
        #expect(swim(#"{"goal":{"type":"streak","cadence":{"frequency":"weekly"}}}"#).goal?.type == .streak)

        let form = X.pick(.form, from: run)
        #expect(F.kindOf(form) == .form && form.config.entryMode == nil && form.config.sport == nil && form.metrics == nil)
        #expect(form.config.fields?.count == 1 && form.config.fields?.first?.label == "")
        #expect(X.pick(.auto, from: run).metrics == nil && X.pick(.amount, from: run).metrics == nil)
        #expect(X.pick(.workout, from: form).metrics == nil)
    }

    // MARK: - What it reads as

    private func line(_ text: String, _ shape: DraftShape, _ viewer: UnitsViewer = FormsFixture.metric) -> String {
        F.goalLine(for: Goal(raw: X.object(text)), shape: shape, viewer: viewer, now: Self.now, cal: X.cal, locale: X.locale)
    }

    @Test func thePreviewInTheSportsWords() {
        let run = Self.pick("run"), m = F.previewModel(run, viewer: X.metric, locale: X.locale)
        #expect(m.question == "Did you run today?" && m.card.kind == .form && m.row.action == "Log")
        #expect(m.card.rows == ["Distance", "Moving time", "Elevation gain", "Average heart rate"])
        #expect(m.tile == .init(value: "0", unit: "km this week", chart: .bars))
        func unit(_ d: TrackerDraft, _ viewer: UnitsViewer) -> String { F.previewModel(d, viewer: viewer, locale: X.locale).tile.unit }
        #expect(unit(Self.pick("swim", X.imperial), X.imperial) == "yd this week" && unit(Self.pick("run", X.imperial), X.imperial) == "mi this week")
        var swim = Self.pick("swim")
        #expect(unit(swim, X.metric) == "m this week")
        swim.config.fields = []
        #expect(unit(swim, X.metric) == "m this week")
    }

    @Test func aGoalInTheSportsWords() {
        let run = Self.pick("run"), shape = F.shapeOf(run, system: .metric)
        #expect(shape.entryMode == "workout" && shape.sport == "run")
        let plain = F.shapeOf(X.pick(.form), system: .metric)
        #expect(plain.entryMode == nil && plain.sport == nil)
        func weekly(_ sport: String, _ system: UnitSystem) -> Goal { Goal(raw: Workout.weeklyDistanceGoal(Workout.sportEntry(sport), system: system)) }
        #expect(F.defaultGoal(.reach, shape: shape, viewer: X.metric) == weekly("run", .metric))
        #expect(F.defaultGoal(.reach, shape: plain, viewer: X.metric) == nil)
        #expect(F.defaultGoal(.reach, shape: F.shapeOf(turn(run, "distance", false), system: .metric), viewer: X.metric) == nil)

        var swim = Self.pick("swim", X.imperial)
        let yards = F.shapeOf(swim, system: .imperial)
        swim.goal = F.defaultGoal(.reach, shape: yards, viewer: X.imperial)
        #expect(swim.goal == weekly("swim", .imperial))
        #expect(F.goalLine(for: swim.goal, shape: yards, viewer: X.imperial, now: Self.now, cal: X.cal, locale: X.locale) == "5,000 yd a week, in total")
        #expect(Drafts.previewReading(swim, viewer: X.imperial, locale: X.locale) == "5,000 yd a week")

        #expect(line(#"{"type":"reach","basis":"count","targetValue":10}"#, shape) == "10 runs in all")
        #expect(line(#"{"type":"reach","basis":"count","targetValue":1}"#, F.shapeOf(Self.pick("ride"), system: .metric)) == "1 ride in all")
        #expect(line(#"{"type":"reach","basis":"count","targetValue":10}"#, DraftShape(substrate: .dataset)) == "10 rows in all")
        // A goal on the moving time reads as a time; a plain form's duration doesn't.
        let week = #"{"type":"reach","basis":"field","key":"moving","aggregation":"sum","period":"week","targetValue":18000}"#
        #expect(line(week, shape) == "5h a week, in total")
        #expect(line(#"{"type":"limit","basis":"field","key":"moving","targetValue":3600,"cadence":{"frequency":"daily"}}"#, shape) == "Under 1h a day")
        #expect(line(#"{"type":"range","basis":"field","key":"moving","min":1800,"max":3600}"#, shape) == "30m to 1h")
        #expect(line(#"{"type":"reach","basis":"field","key":"moving","aggregation":"sum","targetValue":3600}"#, shape) == "1h in all")
        let columns = Workout.workoutColumns(Workout.sportEntry("run")).map(FieldDef.init(raw:))
        #expect(line(week, DraftShape(substrate: .dataset, fields: columns)) == "18,000 s a week, in total")
        #expect(line(#"{"type":"reach","basis":"field","key":"distance","aggregation":"sum","period":"week","targetValue":20000000}"#, shape) == "20 km a week, in total")
    }

    @Test func aWorkoutIdea() throws {
        let ideas = F.searchIdeas("run", OnboardingPresets.order.compactMap(OnboardingPresets.preset))
        // Fitness's run (D-60) is the Running a search finds; the template's own is past it.
        #expect(ideas.filter { $0.name == "Running" }.map(\.id) == ["fit-run"])
        let idea = try #require(F.draftFromIdea(OnboardingPresets.preset("workout-run"), now: Self.now, viewer: X.metric, cal: X.cal))
        #expect(F.kindOf(idea) == .workout && idea.config.sport == "run" && keys(idea) == ["distance", "moving", "elevation", "hr"])
        #expect(X.built(idea)["metrics"] == defaults("run"))
        #expect(F.stepBlocker(.kind, idea, cal: X.cal) == "" && F.reachableStep(.details, idea, cal: X.cal) == .details)
        // The workouts start with their sport's metrics; every other preset carries none.
        let workouts = OnboardingPresets.order.filter { OnboardingPresets.preset($0)?.raw["entryMode"] == "workout" }
        #expect(workouts == ["fit-run", "fit-ride", "fit-swim", "fit-walk", "fit-hike", "pets-walk", "workout-run", "workout-ride",
                             "workout-swim", "workout-walk", "workout-hike", "workout-row"])
        for id in workouts {
            #expect(Drafts.presetFields(OnboardingPresets.preset(id), now: Self.now, system: .metric, cal: X.cal)?["metrics"] != nil, "\(id)")
        }
        for id in OnboardingPresets.order where !workouts.contains(id) {
            let preset = OnboardingPresets.preset(id)
            #expect(F.draftFromIdea(preset, now: Self.now, viewer: X.metric, cal: X.cal)?.metrics == nil, "\(id)")
            #expect(Drafts.presetFields(preset, now: Self.now, system: .metric, cal: X.cal)?["metrics"] == nil, "\(id)")
        }
    }

    // MARK: - The columns

    @Test func theColumnsOffered() {
        let run = Self.pick("run"), offered = F.workoutColumnChoices(run)
        #expect(offered.map(\.key) == Workout.keys.map(\.rawValue) && offered.filter(\.on).map(\.key) == ["distance", "moving", "elevation", "hr"])
        #expect(offered.map(\.label) == Workout.fields.map(\.label))
        // A swim offers no cadence; one that is on, or stored, stays listed.
        let swim = Self.pick("swim")
        func cadence(_ d: TrackerDraft, _ stored: Set<String>? = nil) -> Bool? {
            F.workoutColumnChoices(d, storedKeys: stored).first { $0.key == "cadence" }?.on
        }
        #expect(cadence(swim) == nil && turn(swim, "cadence", true) == swim)
        var on = swim
        on.config.fields?.append(FieldDraftRow(js: ["id": "c", "key": "cadence", "label": "Cadence", "type": "number", "unit": "spm", "scale": 0]))
        #expect(cadence(on) == true)
        let off = turn(on, "cadence", false)
        #expect(cadence(off) == nil && cadence(off, ["cadence"]) == false)
        #expect(turn(run, "speed", true) == run && turn(run, "distance", true) == run && turn(run, "cadence", false) == run)
        #expect(turn(X.pick(.form), "distance", true).config.fields?.count == 1 && F.workoutColumnChoices(X.pick(.form)) == [])
    }

    @Test func aColumnGoesInItsPlace() {
        let run = Self.pick("run"), ids = Set(run.config.fields?.map(\.id) ?? [])
        let plus = turn(run, "cadence", true, create: true)
        #expect(keys(plus) == ["distance", "moving", "elevation", "hr", "cadence"])
        let more = turn(plus, "hrMax", true, create: true)
        #expect(keys(more) == ["distance", "moving", "elevation", "hr", "hrMax", "cadence"])
        let rows = more.config.fields?.map(\.id) ?? []
        #expect(ids.isSubset(of: rows) && Set(rows).count == rows.count)
        let back = turn(turn(run, "elevation", false, create: true), "elevation", true, create: true)
        #expect(keys(back) == keys(run) && X.built(back)["fields"] == X.built(run)["fields"])
        #expect(X.built(plus)["fields"]?.arrayValue?.last?.objectValue == Workout.workoutField("cadence", Workout.sportEntry("run")))
    }

    @Test func inNewTrackerTheMetricsFollow() {
        let run = Self.pick("run"), noDistance = turn(run, "distance", false, create: true)
        #expect(metricKeys(noDistance) == ["runs-this-week"])
        #expect(metricKeys(turn(run, "moving", false, create: true)) == ["this-weeks-distance", "longest-run", "runs-this-week"])
        #expect(turn(noDistance, "distance", true, create: true).metrics == run.metrics)
        // In settings they are never touched.
        #expect(turn(run, "distance", false).metrics == run.metrics)

        let none = Workout.keys.reduce(run) { turn($0, $1.rawValue, false, create: true) }
        #expect(none.config.fields == [])
        #expect(F.createBlocker(none, cal: X.cal) == "Pick a column to continue" && F.stepBlocker(.details, none, cal: X.cal) == "Pick a column to continue")
        // Step 1 never sends you back for one.
        #expect(F.stepBlocker(.kind, none, cal: X.cal) == "" && F.reachableStep(.details, none, cal: X.cal) == .details)
        #expect(F.settingsBlocker(none, cal: X.cal) == "Pick a column to save")
    }

    @Test func whoCanSeeAWorkoutsColumn() throws {
        let run = Self.pick("run"), hr = try #require(column(run, "hr"))
        // Heart rate starts with nothing chosen (D-35), the others Public.
        let choice = try #require(F.columnVisibilityChoice(hr, visibility: .public, privateOffered: true))
        #expect(choice.value == nil)
        let moving = try #require(column(run, "moving"))
        #expect(F.columnVisibilityChoice(moving, visibility: .public, privateOffered: true)?.value == .public)
        let rows = run.config.fields?.map { $0.key == "hr" ? F.withColumnVisibility($0, .private) : $0 } ?? []
        #expect(F.privateColumns(F.setColumns(run, rows, system: .metric), system: .metric).map { $0["key"] } == ["hr"])
        #expect(F.columnsFollowingTracker(run.config.fields ?? [], visibility: .unlisted, privateOffered: true)
            == ["Distance", "Moving time", "Elevation gain"], "heart rate never follows unasked")
    }

    /// check-tracker-form.mjs' heart rate vectors (D-35).
    @Test func aHeartRateColumnIsAsked() throws {
        let at = ColumnPrivacy(visibility: .public, privateOffered: true), run = Self.pick("run")
        func picked(_ d: TrackerDraft, _ v: FieldVisibility) -> TrackerDraft {
            F.setColumns(d, (d.config.fields ?? []).map { $0.key == "hr" ? F.withColumnVisibility($0, v) : $0 }, system: .metric)
        }
        #expect(F.stepBlocker(.details, run, privacy: at, cal: X.cal) == "Pick who can see average heart rate to continue")
        #expect(F.reachableStep(.goal, run, privacy: at, cal: X.cal) == .details)
        #expect(F.settingsBlocker(run, privacy: at, cal: X.cal) == "Pick who can see average heart rate to save")
        // Not where there is nothing to choose between, but while who can see
        // the tracker is still open, whatever the default.
        #expect(F.stepBlocker(.details, run, privacy: ColumnPrivacy(visibility: .unlisted), cal: X.cal).isEmpty)
        #expect(F.heartToPick(run, ColumnPrivacy(visibility: .unlisted, isOpen: true))?.key == "hr")
        #expect(F.heartToPick(run, ColumnPrivacy(visibility: .unlisted)) == nil)
        for v in [FieldVisibility.public, .unlisted, .private] {
            let said = picked(run, v), row = try #require(column(said, "hr"))
            #expect(!row.undecided && F.columnVisibilityChoice(row, visibility: .public, privateOffered: true)?.value == v)
            #expect(F.stepBlocker(.details, said, privacy: at, cal: X.cal).isEmpty)
        }
        let again = turn(turn(picked(run, .public), "hr", false, create: true), "hr", true, create: true)
        #expect(F.heartToPick(again, at)?.key == "hr", "turned off and on again it asks again")
        #expect(F.heartToPick(turn(picked(run, .public), "hrMax", true, create: true), at)?.key == "hrMax", "Max heart rate asks for itself")
        // Unpicked is never written public, nor is the mark.
        for sport in Workout.sportIds {
            let d = Self.pick(sport), built = X.built(d)["fields"]?.arrayValue ?? []
            #expect(built.allSatisfy { f in
                let f = f.objectValue ?? [:]
                return f["undecided"] == nil && f["visibility"] == (f["key"] == "hr" ? "unlisted" : nil)
            })
            #expect(X.built(picked(d, .public))["fields"] == .array(Workout.workoutColumns(Workout.sportEntry(sport)).map(JSONValue.object)))
        }
    }

    // MARK: - In settings

    @Test(arguments: [FormsFixture.metric, FormsFixture.imperial]) func aWorkoutReadsBack(_ viewer: UnitsViewer) {
        for sport in Workout.sportIds {
            let t = Self.made(sport, viewer), d = X.draft(t, viewer)
            #expect(d.config.entryMode == "workout" && d.config.sport == sport && F.kindOf(d) == .workout)
            #expect(X.built(d, viewer.system, now: Self.now) == t.value)
            #expect(X.patch(d, d, t, count: 0, viewer.system) == RecordPatch() && X.patch(d, d, t, count: 5, viewer.system) == RecordPatch())
            #expect(!F.draftChanged(d, X.draft(t, viewer), system: viewer.system))
        }
    }

    @Test func aFormsModeIsFixedAtCreate() {
        let strength = Self.form(), d = X.draft(strength)
        #expect(d.config.entryMode == nil && d.config.sport == nil && F.kindOf(d) == .form)
        #expect(X.built(d)["entryMode"] == nil && X.built(d)["sport"] == nil)
        #expect(F.locks(for: strength) == Locks(entryMode: true))
        let run = Self.made("run")
        #expect(F.locks(for: run).entryMode && F.locks(for: run, count: 3).entryMode)
        #expect(!F.locks(for: X.tracker(.number, "n", [:]), count: 3).entryMode && !F.locks(for: X.tracker(.game, "g", [:]), count: 3).entryMode)
        let w = X.draft(run)
        var generic = w
        generic.config.entryMode = "generic"
        #expect(X.patch(w, generic, run, count: 0)["entryMode"] == nil)
    }

    @Test func aSportChangesItsWordsNotItsFigures() throws {
        let run = Self.made("run"), d = X.draft(run), patch = X.patch(d, F.setSport(d, "ride", locks: F.locks(for: run)), run, count: 0)
        #expect(patch.values["sport"] == "ride" && Set(patch.changes.keys) == ["metrics", "sport"])
        let metrics = (patch.values["metrics"]?.arrayValue ?? []).compactMap(\.objectValue)
        #expect(metrics.map { $0["key"] } == ["this-weeks-distance", "pace-this-month", "longest-run", "runs-this-week"])
        #expect(metrics.map { $0["label"] } == ["This week’s distance", "Speed this month", "Longest ride", "Rides this week"])
        #expect(metrics[1]["basis"] == "ratio" && metrics[1]["field"] == "distance" && metrics[1]["over"] == "moving")
        let plain = X.draft(Self.form())
        #expect(F.setSport(d, "run") == d && F.setSport(d, "ski") == d && F.setSport(plain, "run") == plain)

        // One renamed or given a target is kept as it is.
        func edited(_ key: String, _ change: (inout MetricDef) -> Void) -> TrackerDraft {
            var out = d
            for i in out.metrics?.indices ?? 0..<0 where out.metrics?[i].raw["key"] == .string(key) { change(&out.metrics![i]) }
            return out
        }
        let renamed = edited("longest-run") { $0.raw["label"] = "My longest" }
        #expect(X.byKey(F.setSport(renamed, "ride").metrics, "longest-run")?.raw["label"] == "My longest")
        let aimed = edited("pace-this-month") { $0.raw["goal"] = ["direction": "decrease", "targetValue": 300] }
        for sport in ["swim", "ride"] {
            #expect(X.byKey(F.setSport(aimed, sport).metrics, "pace-this-month") == X.byKey(aimed.metrics, "pace-this-month"))
        }
        var goal = d
        goal.goal = Goal(raw: Workout.weeklyDistanceGoal(Workout.sportEntry("run"), system: .metric))
        #expect(F.setSport(goal, "ride").goal == goal.goal)
    }

    /// An unlogged one takes the new sport's unit, a logged one keeps its own.
    @Test func aCadenceAndItsSport() throws {
        let bare = Self.made("run"), spm = try #require(Workout.workoutField("cadence", Workout.sportEntry("run")))
        let run = Self.made("run", X.metric, ["fields": .array((bare.value["fields"]?.arrayValue ?? []) + [.object(spm)])])
        let d = X.draft(run), open = F.locks(for: run), logged = F.locks(for: run, count: 4)
        func unit(_ d: TrackerDraft) -> String? { column(d, "cadence")?.unit }
        let ride = F.setSport(d, "ride", locks: open)
        #expect(unit(ride) == "rpm")
        let patch = X.patch(d, ride, run, count: 0)
        #expect(patch.values["fields"]?.arrayValue?.last?.objectValue?["unit"] == "rpm" && Set(patch.changes.keys) == ["fields", "metrics", "sport"])
        let held = F.setSport(d, "ride", locks: logged)
        #expect(unit(held) == "spm" && X.patch(d, held, run, count: 4)["fields"] == nil)
        let swim = F.setSport(d, "swim")
        #expect(unit(swim) == "spm" && F.workoutColumnChoices(swim).first { $0.key == "cadence" }?.on == true)
        // Turned off and on again.
        #expect(unit(turn(turn(ride, "cadence", false, stored: run, locks: open), "cadence", true, stored: run, locks: open)) == "rpm")
        #expect(unit(turn(turn(d, "cadence", false, stored: run, locks: logged), "cadence", true, stored: run, locks: logged)) == "spm")
    }

    @Test func aStoredColumnOffAndOnSavesNothing() throws {
        let fields = (Self.made("run").value["fields"]?.arrayValue ?? []).compactMap(\.objectValue).map { f -> JSONValue in
            if f["key"] == "distance" { return .object(f.merging(["unitOverride": "mi"]) { $1 }) }
            return .object(f["key"] == "hr" ? f.merging(["visibility": "private"]) { $1 } : f)
        }
        let run = Self.made("run", X.metric, ["fields": .array(fields)]), d = X.draft(run)
        let seen: [String: FieldVisibility] = ["distance": .public, "moving": .public, "elevation": .public, "hr": .private]
        for key in ["distance", "hr", "elevation"] {
            let again = turn(turn(d, key, false, visibility: seen, stored: run), key, true, visibility: seen, stored: run)
            #expect(X.patch(d, again, run, count: 3) == RecordPatch(), "\(key)")
        }
        #expect(column(turn(turn(d, "hr", false), "hr", true, visibility: seen), "hr")?.visibility == "private")
    }

    @Test func aStoredColumnRemoved() {
        let run = Self.made("run"), d = X.draft(run)
        func removed(_ key: String) -> RemovedParts { F.removedParts(run, turn(d, key, false), viewer: X.metric) }
        #expect(removed("elevation") == RemovedParts(columns: ["Elevation gain"]))
        #expect(removed("distance") == RemovedParts(columns: ["Distance"], metrics: ["This week’s distance", "Pace this month", "Longest run"]))
        #expect(X.patch(d, turn(d, "distance", false), run, count: 3).values["fields"]?.arrayValue?.count == 3)
    }

    // MARK: - Glyphs (§5.7)

    @Test(arguments: [FormsFixture.metric, FormsFixture.imperial]) func aWorkoutsGlyphFollowsItsSport(_ viewer: UnitsViewer) {
        func glyph(_ d: TrackerDraft) -> GlyphName { TrackerGlyph.name(for: TrackerGlyph.draftAsTracker(d)) }
        #expect(glyph(X.pick(.workout).with(#"{"name":"Morning"}"#)) == .run)
        for sport in Workout.sportIds {
            for name in [nil, "Morning", "Zwift", ""] as [String?] {
                var d = Self.pick(sport, viewer)
                if let name { d.name = name }
                let t = X.tracker(.dataset, "w", X.built(d, viewer.system, now: Self.now)), back = X.draft(t, viewer)
                #expect(glyph(d) == TrackerGlyph.name(for: t) && glyph(back) == TrackerGlyph.name(for: t), "\(sport) \(name ?? "its own")")
                let ride = F.previewTracker(t, back, fields: ["sport": .set("ride")])
                #expect(TrackerGlyph.name(for: ride) == TrackerGlyph.name(for: X.changed(t, #"{"sport":"ride"}"#)))
                var swim = back
                swim.config.sport = "swim"
                #expect(glyph(F.setSport(back, "swim")) == glyph(swim))
            }
        }
    }

    // MARK: - Routes

    @Test func routesReadBack() {
        #expect(Self.made("run").value["routes"] == nil && X.draft(Self.made("run")).config.routes == nil)
        for v in RouteVisibility.allCases {
            let t = Self.routed(v.rawValue), d = X.draft(t)
            #expect(d.config.routes == v && X.built(d, now: Self.now) == t.value)
            #expect(X.built(d, now: Self.now)["routes"] == ["visibility": .string(v.rawValue)])
        }
        // One the app doesn't know rides through a save.
        let friends = Self.routed("friends"), fd = X.draft(friends)
        #expect(fd.config.routes == nil && X.patch(fd, fd, friends, count: 3) == RecordPatch())
        #expect(X.patch(fd, F.setRoutes(fd, "off"), friends, count: 3) == RecordPatch())
        #expect(X.patch(fd, F.setRoutes(fd, "public"), friends, count: 3) == ["routes": .set(["visibility": "public"])])
        // Only a workout, and never one in a space.
        for t in [X.changed(Self.form(), #"{"routes":{"visibility":"public"}}"#),
                  X.tracker(.number, "n", #"{"name":"Steps","inputMethod":"counter","scale":0,"routes":{"visibility":"public"}}"#)] {
            var d = X.draft(t)
            #expect(d.config.routes == nil)
            d.config.routes = .public
            #expect(X.built(d)["routes"] == nil)
        }
        var on = F.setRoutes(X.draft(Self.made("run")), "public")
        #expect(X.built(on)["routes"] == ["visibility": "public"] && X.built(F.setRoutes(on, "off"))["routes"] == nil)
        on.space = StoreVectors.personal
        #expect(X.built(on)["routes"] == nil)
        // Nothing new starts with them.
        for kind in F.kinds.map(\.id) { #expect(X.pick(kind).config.routes == nil && X.built(X.pick(kind))["routes"] == nil) }
        for id in OnboardingPresets.order {
            #expect(Drafts.presetFields(OnboardingPresets.preset(id), now: Self.now, system: .metric, cal: X.cal)?["routes"] == nil)
        }
    }

    @Test func routesAreNeverFixed() {
        let run = Self.made("run"), d = X.draft(run)
        func set(_ v: String) -> RecordPatch { ["routes": .set(["visibility": .string(v)])] }
        for count in [0, 5] {
            #expect(X.patch(d, F.setRoutes(d, "public"), run, count: count) == set("public"))
            #expect(X.patch(d, F.setRoutes(d, "private"), run, count: count) == set("private"))
            #expect(X.patch(d, F.setRoutes(F.setRoutes(d, "public"), "off"), run, count: count) == RecordPatch())
        }
        let open = Self.routed("public"), pd = X.draft(open), off = X.patch(pd, F.setRoutes(pd, "off"), open, count: 5)
        #expect(off == RecordPatch(removing: ["routes"]) && X.patch(pd, F.setRoutes(pd, "private"), open, count: 5) == set("private"))
        #expect(X.patch(pd, pd, open, count: 5) == RecordPatch() && X.patch(pd, F.setRoutes(pd, "public"), open, count: 5) == RecordPatch())
        #expect(F.draftChanged(pd, F.setRoutes(pd, "off"), system: .metric) && !F.draftChanged(pd, F.setRoutes(pd, "public"), system: .metric))
        #expect(F.previewTracker(open, F.setRoutes(pd, "off"), fields: off).value["routes"] == nil)
        // In a space Public saves nothing.
        let inSpace = X.tracker(.dataset, "w9", run.value, space: StoreVectors.personal), sd = X.draft(inSpace)
        #expect(X.patch(sd, F.setRoutes(sd, "public"), inSpace, count: 0) == RecordPatch())
    }

    @Test func theSettersKeepTheRoutes() {
        let run = Self.routed("private"), d = X.draft(run)
        #expect(F.setSport(d, "ride").config.routes == .private && F.setSport(d, "ride", locks: F.locks(for: run, count: 4)).config.routes == .private)
        #expect(F.setColumns(d, d.config.fields ?? [], system: .metric).config.routes == .private)
        #expect(turn(turn(d, "elevation", false), "elevation", true).config.routes == .private)
        #expect(turn(d, "calories", true, stored: run).config.routes == .private)
        #expect(X.built(F.setSport(d, "ride"))["routes"] == ["visibility": "private"])

        #expect(F.setRoutes(d, "private") == d && F.setRoutes(d, "nearby") == d && F.setRoutes(d, "") == d)
        let off = F.setRoutes(d, "off")
        #expect(off.config.routes == nil && F.setRoutes(off, "off") == off)
        var open = d
        open.config.routes = .public
        #expect(F.setRoutes(d, "public") == open && F.setRoutes(off, "public") == open)
        let strength = X.draft(Self.form())
        #expect(F.setRoutes(strength, "public") == strength && F.setRoutes(.empty, "public") == .empty)
    }

    private func offered(_ d: TrackerDraft, inSpace: Bool = false, spaces: Bool = true, stored: RouteVisibility? = nil,
                         _ viewer: UnitsViewer = FormsFixture.metric) -> RouteChoice? {
        F.routeChoice(d, inSpace: inSpace, privateOffered: spaces, stored: stored, viewer: viewer)
    }

    @Test func whatRoutesOffers() throws {
        let d = X.draft(Self.made("run")), c = try #require(offered(d))
        #expect(c == RouteChoice(value: "off", options: [
            RouteOption(id: "off", title: "Off"),
            RouteOption(id: "public", title: "Public", description: F.routePublicWords(system: .metric, locale: Units.enUS)),
            RouteOption(id: "private", title: "A private space", description: "\(F.routePrivateWords) \(SpaceCopy.notEncrypted)"),
        ]))
        #expect(offered(F.setRoutes(d, "private"))?.options == c.options && offered(F.setRoutes(d, "private"))?.value == "private")
        #expect(offered(F.setRoutes(d, "public"))?.value == "public" && offered(Self.pick("run"))?.value == "off")
        // Where spaces don't work: no private space, unless routes are kept there.
        let none = offered(d, spaces: false)
        #expect(none?.options.map(\.id) == ["off", "public"] && none?.unavailable == false)
        #expect(offered(F.setRoutes(d, "public"), spaces: false, stored: .public)?.options.map(\.id) == ["off", "public"])
        let pd = X.draft(Self.routed("private")), kept = offered(pd, spaces: false, stored: .private)
        #expect(kept?.value == "private" && kept?.unavailable == true && kept?.options.map(\.unavailable) == [false, false, true])
        let moved = offered(F.setRoutes(pd, "off"), spaces: false, stored: .private)
        #expect(moved?.value == "off" && moved?.unavailable == false && moved?.options.last?.unavailable == true)
        #expect(offered(pd, stored: .private)?.unavailable == false)

        #expect(offered(X.draft(Self.form())) == nil && offered(X.pick(.yesno)) == nil && offered(.empty) == nil)
        var inSpace = d
        inSpace.space = StoreVectors.personal
        #expect(offered(inSpace) == nil && offered(d, inSpace: true) == nil)
        #expect(offered(d, X.imperial)?.options[1].description == F.routePublicWords(system: .imperial, locale: Units.enUS))
    }

    @Test func theRoutesWords() {
        #expect(F.routePublicWords(system: .metric, locale: Units.enUS) == "Routes are public for good once saved. The first and last 500 m are cut off before saving.")
        #expect(F.routePublicWords(system: .imperial, locale: Units.enUS) == "Routes are public for good once saved. The first and last 0.3 mi are cut off before saving.")
        #expect(F.routeTrimWords(system: .metric, locale: Units.enUS) == "500 m" && F.routeTrimWords(system: .imperial, locale: Units.enUS) == "0.3 mi")
        #expect(F.routePrivateWords == "Kept in your private space.")
        #expect(F.routesUnavailableNote == "Private spaces aren’t available here, so no route is saved on this device.")
        let open = "Routes already saved stay in the public record.", kept = "Routes already saved stay in your private space."
        let rows: [(String, String, Int, String)] = [
            ("public", "off", 3, open), ("public", "private", 1, open), ("private", "public", 2, kept), ("private", "off", 2, kept),
            ("off", "public", 4, ""), ("off", "private", 4, ""), ("public", "public", 4, ""), ("private", "private", 4, ""), ("public", "off", 0, ""),
        ]
        for (from, to, routed, words) in rows { #expect(F.routesMovedNote(from: from, to: to, routed: routed) == words) }
    }
}
