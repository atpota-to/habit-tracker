// A tracker made, copied, changed and cloned from a challenge (docs/ios/port/
// 02-store.md §2.15, §2.16, vectors §5.33): what each writes, in the state and
// in the queue, whoever built the fields. JSON objects here have no order, so
// where the web asserts the order of a record's keys its keys are asserted.

import Foundation
import Testing
@testable import TrackerKit

@MainActor @Suite struct TrackerWritesTests {
    typealias V = StoreVectors

    let world = StoreWorld()
    var store: TrackerStore { world.store }

    static let mira = "did:plc:mira"

    /// A record of `mira`'s.
    static func theirs(_ collection: String, _ rkey: String) -> String { "at://\(mira)/\(V.ns).\(collection)/\(rkey)" }

    /// The store's own copy, and that the queue holds the same.
    private func written(_ row: RepoRecord?, _ location: SourceLocation = #_sourceLocation) throws -> JSONObject {
        let row = try #require(row, sourceLocation: location)
        let held = try #require(store.trackers.first { $0.uri == row.uri }?.value, sourceLocation: location)
        #expect(world.sent(row) == held, sourceLocation: location)
        return held
    }

    // MARK: Units

    @Test func aMeasure() async throws {
        await world.signInThenOffline()
        let run = store.createTracker(.number, fields: [
            "name": "Run", "inputMethod": "value", "dimension": "distance", "unit": "km", "scale": 2, "unitOverride": "yd",
            "entry": ["max": 50_000_000],
        ])
        let sent = try written(run)
        #expect(sent["dimension"] == "distance" && sent["unit"] == "m" && sent["scale"] == 3 && sent["unitOverride"] == "yd")
        let cups = store.createTracker(.number, fields: ["name": "Cups", "inputMethod": "counter", "unit": "cups", "dimension": "volume"])
        #expect(try written(cups)["dimension"] == nil)
        let water = store.createTracker(.number, fields: ["name": "Water", "inputMethod": "value", "unit": "glasses", "scale": 0])
        #expect(try Set(written(water).keys) == ["$type", "createdAt", "inputMethod", "name", "scale", "unit", "updatedAt", "visibility"])
        #expect(store.trackers.map(\.uri) == [water, cups, run].map { $0?.uri })
        #expect(world.queued.allSatisfy { $0.type == .put && $0.space == nil } && world.messages.isEmpty)
    }

    /// The cap is said in the unit its owner pinned, then in the account's.
    @Test func aCapInWords() async throws {
        let preferences = TrackerCollection.preferences.nsid
        world.host.put(["$type": .string(preferences), "units": "imperial"], did: V.me, collection: preferences, rkey: "self")
        await world.signInThenOffline()
        let run = try #require(store.createTracker(.number, fields: [
            "name": "Run", "inputMethod": "value", "dimension": "distance", "unit": "km", "scale": 2, "unitOverride": "yd",
            "entry": ["max": 50_000_000],
        ]))
        #expect(!store.logNumber(run, value: 60_000_000).ok)
        #expect(world.messages == ["Over the daily cap of 54,681 yd"])
        store.updateTracker(run, ["unitOverride": .remove])
        let unpinned = try #require(store.tracker(byUri: run.uri))
        #expect(!store.editDay(unpinned, date: "2026-10-17", value: 60_000_000).ok)
        #expect(world.messages.last == "Over the daily cap of 31.07 mi" && store.entries(for: run.uri).isEmpty)
    }

    @Test func aMeasureLost() async throws {
        await world.signInThenOffline()
        let run = try #require(store.createTracker(.number, fields: [
            "name": "Run", "inputMethod": "value", "dimension": "distance", "unit": "km", "scale": 2, "unitOverride": "yd",
        ]))
        store.updateTracker(run, ["name": .set("Long run")])
        #expect(try written(run)["dimension"] == "distance" && written(run)["unitOverride"] == "yd" && written(run)["name"] == "Long run")
        store.updateTracker(run, ["connection": .set(["collection": "app.bsky.feed.post", "metric": "count"])])
        let connected = try written(run)
        #expect(connected["connection"] != nil && connected["dimension"] == nil && connected["unitOverride"] == nil)

        let ride = try #require(store.createTracker(.number, fields: ["name": "Ride", "inputMethod": "value", "dimension": "distance", "unit": "m", "scale": 3]))
        store.updateTracker(ride, ["inputMethod": .set("counter")])
        #expect(try written(ride)["dimension"] == nil && written(ride)["inputMethod"] == "counter")

        let water = try #require(store.createTracker(.number, fields: ["name": "Water", "inputMethod": "value", "unit": "glasses", "scale": 0]))
        var before = try written(water)
        world.clock.advance(seconds: 1)
        store.updateTracker(water, ["name": .set("Water")])
        #expect(try written(water)["updatedAt"] == "2026-10-18T19:20:01.000Z")
        before["updatedAt"] = "2026-10-18T19:20:01.000Z"
        #expect(try written(water) == before)
    }

    // MARK: Metrics

    /// Duplicate and Track this too keep them; a challenge's clone never does.
    @Test func metrics() async throws {
        await world.signInThenOffline()
        let metrics: JSONValue = [
            ["key": "this-month", "label": "This month", "basis": "value", "aggregation": "sum", "period": "month"],
            ["key": "longest-day", "label": "Longest day", "basis": "value", "aggregation": "max", "period": "all",
             "goal": ["type": "reach", "targetValue": 10_000_000, "direction": "increase"]],
        ]
        let made = try #require(store.createTracker(.number, fields: ["name": "Metric run", "inputMethod": "value", "dimension": "distance", "unit": "m",
                                                                      "scale": 3, "metrics": metrics]))
        #expect(try written(made)["metrics"] == metrics)
        #expect(try written(store.copyTracker(.number, record: made.value, source: nil))["metrics"] == metrics)
        let source = TrackerSource(raw: ["uri": .string(Self.theirs("number", "run")), "did": .string(Self.mira), "handle": "mira.test"])
        #expect(try written(store.copyTracker(.number, record: made.value, source: source, visibility: .public))["metrics"] == metrics)
        #expect(try written(clone(.number, ["inputMethod": "value", "dimension": "distance", "unit": "m", "scale": 3, "metrics": metrics]))["metrics"] == nil)
        store.updateTracker(made, ["name": .set("Metric run")])
        #expect(try written(made)["metrics"] == metrics)
        store.updateTracker(made, ["metrics": .remove])
        #expect(try written(made)["metrics"] == nil)
    }

    // MARK: A challenge's clone

    /// Joins `mira`'s challenge on this template, and gives the tracker back.
    private func clone(_ substrate: Substrate, _ template: JSONObject?, goal: JSONObject = ["type": "reach", "targetValue": 100_000_000, "aggregation": "sum"],
                       _ extra: JSONObject = [:]) -> RepoRecord? {
        let uri = Self.theirs("challenge", "c\(store.trackers.count)")
        var value: JSONObject = ["name": "100 km in November", "substrate": .string(substrate.rawValue), "visibility": "public", "goal": .object(goal)]
        value["template"] = template.map(JSONValue.object)
        value.merge(extra) { _, new in new }
        let made = store.joinChallengeByClone(RepoRecord(uri: uri, rkey: "c", collection: TrackerCollection.challenge.nsid, value: value), displayName: "Alex")
        #expect(store.participation(forChallenge: uri)?.value["tracker"] == made.map { .string($0.uri) })
        return made
    }

    @Test func aMeasuredClone() async throws {
        await world.signInThenOffline()
        let km = try written(clone(.number, ["inputMethod": "value", "dimension": "distance", "unit": "km", "scale": 1, "unitOverride": "mi"]))
        #expect(km["dimension"] == "distance" && km["unit"] == "m" && km["scale"] == 3 && km["unitOverride"] == nil)
        #expect(km["goal"]?.objectValue?["targetValue"] == 100_000_000)
        let laps = try written(clone(.number, ["inputMethod": "counter", "dimension": "distance", "unit": "laps", "scale": 0]))
        #expect(laps["unit"] == "laps" && laps["scale"] == 0 && laps["dimension"] == nil)
        let free = try written(clone(.number, ["inputMethod": "value", "unit": "km", "scale": 1]))
        #expect(free["unit"] == "km" && free["scale"] == 1 && free["dimension"] == nil)
        let form = try written(clone(.dataset, ["inputMethod": "form", "dimension": "mass", "fields": [
            ["key": "weight", "type": "number", "dimension": "mass", "unit": "g", "scale": 1, "unitOverride": "lb",
             "precision": ["unit": "lb", "places": 0]],
        ]]))
        #expect(form["dimension"] == nil)
        #expect(form["fields"] == [["key": "weight", "type": "number", "dimension": "mass", "unit": "g", "scale": 1]])
    }

    /// The runner's own: a pin on the distance, a private heart rate.
    private static let running: JSONObject = [
        "name": "Running", "icon": "🏃", "inputMethod": "form", "entryMode": "workout", "sport": "run", "visibility": "public",
        "fields": .array(columns("run").map { column in
            var column = column
            if column["key"] == "distance" { column["unitOverride"] = "mi" }
            if column["key"] == "hr" { column["visibility"] = "private" }
            return .object(column)
        }),
        "metrics": metrics("run"),
    ]

    private static func columns(_ sport: String, _ keys: [String]? = nil) -> [JSONObject] {
        Workout.workoutColumns(Workout.sportEntry(sport), keys: keys)
    }

    private static func fields(_ sport: String, _ keys: [String]? = nil) -> JSONValue { .array(columns(sport, keys).map(JSONValue.object)) }
    private static func metrics(_ sport: String?) -> JSONValue { .array(Workout.defaultMetrics(Workout.sportEntry(sport)).map(JSONValue.object)) }

    /// `buildTemplate({ tracker })` of a workout of this sport, with `keys` on.
    private static func template(_ sport: String, _ keys: [String]? = nil) -> JSONObject {
        ["inputMethod": "form", "fields": fields(sport, keys), "entryMode": "workout", "sport": .string(sport)]
    }

    private static let miles: JSONObject = ["type": "reach", "basis": "field", "key": "distance", "aggregation": "sum", "targetValue": 100_000_000]

    @Test func aWorkoutsClone() async throws {
        await world.signInThenOffline()
        let template = Challenge.buildTemplate(tracker: V.row("dataset", "running", Self.running))
        #expect(template == Self.template("run").merging(["icon": "🏃"]) { _, new in new }, "without her pin, or who sees her heart rate")
        let made = try #require(clone(.dataset, template, goal: Self.miles, ["name": "Autumn miles"]))
        let value = try written(made)
        #expect(made.substrate == .dataset && value["entryMode"] == "workout" && value["sport"] == "run")
        #expect(value["metrics"] == Self.metrics("run") && value["rollups"] == nil)
        // A challenge over the distance shares no heart rate (D-35).
        #expect(value["fields"] == HealthData.withHeartVisibility(["entryMode": "workout", "fields": Self.fields("run")], .unlisted)["fields"])
        #expect(value["fields"] != Self.fields("run"))
        #expect(Set(value.keys) == ["$type", "name", "visibility", "icon", "inputMethod", "entryMode", "sport", "fields", "metrics", "goal", "source",
                                    "createdAt", "updatedAt"])
        #expect(value["icon"] == "🏃" && value["visibility"] == "public" && value["goal"] == .object(Self.miles))
        let joined = try #require(store.participations.first)
        #expect(value["source"] == .object(["uri": joined.value["challenge"]!]))
        #expect(joined.value["joinedVia"] == "clone" && joined.value["displayName"] == "Alex" && joined.value["trackerKind"] == "dataset")
        // As it was made: its source, written after, is in the store's copy.
        #expect(made.value["source"] == nil)
    }

    /// Whatever an older template says of its owner's stays behind.
    @Test func anOlderWorkoutTemplate() async throws {
        await world.signInThenOffline()
        var template = Self.template("swim")
        template["fields"] = .array(Self.columns("swim").map { column in
            guard column["key"] == "distance" else { return .object(column) }
            return .object(column.merging(["unitOverride": "yd", "visibility": "private"]) { _, new in new })
        })
        template["rollups"] = [["key": "x", "label": "X", "expr": "distance * 2"]]
        let swim = try written(clone(.dataset, template, goal: Self.miles))
        #expect(swim["sport"] == "swim" && swim["metrics"] == Self.metrics("swim") && swim["rollups"] == nil && swim["fields"] == Self.fields("swim"))
        template["sport"] = "kayak"
        let kayak = try written(clone(.dataset, template, goal: Self.miles))
        #expect(kayak["entryMode"] == "workout" && kayak["sport"] == nil && kayak["metrics"] == Self.metrics(nil))
    }

    /// A metric over a column the template has off would start broken.
    @Test func aWorkoutTemplateWithColumnsOff() async throws {
        await world.signInThenOffline()
        func labels(_ sport: String, _ keys: [String]?) throws -> [String] {
            let made = try #require(clone(.dataset, Self.template(sport, keys), goal: ["type": "reach", "basis": "count"]))
            let metrics = try written(made)["metrics"]?.arrayValue ?? []
            #expect(metrics.allSatisfy { !TrackerMetrics.isBrokenMetric(made, MetricDef(raw: $0.objectValue ?? [:])) })
            return metrics.compactMap { $0.objectValue?["label"]?.stringValue }
        }
        #expect(try labels("swim", ["distance"]) == ["This week’s distance", "Longest swim", "Swims this week"])
        #expect(try labels("row", ["moving", "hr"]) == ["Rows this week"])
        #expect(try labels("run", nil) == ["This week’s distance", "Pace this month", "Longest run", "Runs this week"])
    }

    @Test func otherClones() async throws {
        await world.signInThenOffline()
        let rollups: JSONValue = [["key": "vol", "label": "Volume", "expr": "reps * 2"]]
        let form = try written(clone(.dataset, ["inputMethod": "form", "fields": [["key": "reps", "label": "Reps", "type": "number"]], "rollups": rollups],
                                     goal: ["type": "reach", "basis": "count"]))
        #expect(form["entryMode"] == nil && form["sport"] == nil && form["metrics"] == nil && form["rollups"] == rollups)
        let number = try written(clone(.number, ["inputMethod": "value", "entryMode": "workout", "sport": "run"], goal: ["type": "reach", "aggregation": "sum"]))
        #expect(number["entryMode"] == nil && number["sport"] == nil && number["metrics"] == nil)
        // No template: the substrate's own way to log, and no unit.
        #expect(try written(clone(.number, nil))["inputMethod"] == "value")
        #expect(try written(clone(.time, nil))["inputMethod"] == "clock")
        #expect(try written(clone(.dataset, nil))["inputMethod"] == "form")
        #expect(try written(clone(.list, nil))["inputMethod"] == "value", "as the web's")
    }

    // MARK: Workouts

    /// `buildPresetFields` of a sport's preset.
    private static func preset(_ sport: String) throws -> JSONObject {
        let raw = try #require(OnboardingPresets.preset("workout-\(sport)")?.raw)
        var fields = raw.filter { ["name", "icon", "color", "entryMode", "sport", "metrics"].contains($0.key) }
        fields["inputMethod"] = "form"
        fields["fields"] = Self.fields(sport)
        return fields
    }

    @Test(arguments: ["run", "ride", "swim", "walk", "hike", "row"])
    func aWorkoutAsBuilt(_ sport: String) async throws {
        await world.signInThenOffline()
        let fields = try Self.preset(sport)
        #expect(fields["metrics"] == Self.metrics(sport))
        var expected = fields
        expected["$type"] = .string(TrackerCollection.dataset.nsid)
        expected["visibility"] = "public"
        expected["createdAt"] = "2026-10-18T19:20:00.000Z"
        expected["updatedAt"] = expected["createdAt"]
        #expect(try written(store.createTracker(.dataset, fields: fields)) == expected)
        expected["visibility"] = "unlisted"
        #expect(try written(store.createTracker(.dataset, fields: fields.merging(["visibility": "unlisted"]) { _, new in new })) == expected)
    }

    @Test func aWorkoutsCopyAndChange() async throws {
        await world.signInThenOffline()
        let running = try #require(store.createTracker(.dataset, fields: Self.running))
        let kept = try written(running)
        #expect(kept["fields"] == Self.running["fields"], "the pin and the private column stay")
        let copy = try written(store.copyTracker(.dataset, record: kept.merging(["name": "Running copy"]) { _, new in new }, source: nil))
        for key in ["entryMode", "sport", "metrics", "fields"] { #expect(copy[key] == kept[key]) }
        #expect(copy["name"] == "Running copy" && copy["visibility"] == "public")
        let hidden = kept.merging(["visibility": "unlisted"]) { _, new in new }
        #expect(try written(store.copyTracker(.dataset, record: hidden, source: nil))["visibility"] == "unlisted", "never more visible than its original")

        store.updateTracker(running, ["entryMode": .set("generic"), "name": .set("Runs")])
        #expect(try written(running)["entryMode"] == "workout" && written(running)["name"] == "Runs")
        store.updateTracker(running, ["entryMode": .remove])
        #expect(try written(running)["entryMode"] == "workout")
        store.updateTracker(running, ["sport": .set("ride"), "metrics": .set(Self.metrics("ride"))])
        #expect(try written(running)["sport"] == "ride" && written(running)["metrics"] == Self.metrics("ride") && written(running)["entryMode"] == "workout")

        let lifts = try #require(store.createTracker(.dataset, fields: Self.lifts))
        store.updateTracker(lifts, ["entryMode": .set("workout"), "sport": .set("run")])
        #expect(try written(lifts)["entryMode"] == nil)
        let before = try written(lifts)
        store.updateTracker(lifts, ["name": .set("Lifts")])
        #expect(try written(lifts) == before)
    }

    private static let lifts: JSONObject = ["name": "Lifts", "inputMethod": "form", "visibility": "public",
                                            "fields": [["key": "reps", "label": "Reps", "type": "number"]]]

    // MARK: Routes

    private static func workout(_ routes: JSONValue?, sport: String = "run") -> JSONObject {
        var fields: JSONObject = ["name": "Running", "inputMethod": "form", "entryMode": "workout", "sport": .string(sport), "fields": fields(sport),
                                  "metrics": metrics(sport), "visibility": "public"]
        fields["routes"] = routes
        return fields
    }

    private static let on: JSONValue = ["visibility": "public"], hidden: JSONValue = ["visibility": "private"]

    @Test func routesOnAWorkout() async throws {
        await world.signInThenOffline()
        func routes(_ fields: JSONObject, _ substrate: Substrate = .dataset, space: String? = nil) throws -> JSONValue? {
            try written(store.createTracker(substrate, fields: fields, space: space))["routes"]
        }
        #expect(try routes(Self.workout(Self.on)) == Self.on)
        #expect(try routes(Self.workout(Self.hidden, sport: "ride")) == Self.hidden)
        #expect(try routes(Self.workout(["visibility": "public", "trimmed": 900, "points": [1, 2]])) == Self.on)
        var form = Self.lifts
        form["routes"] = Self.on
        #expect(try routes(form) == nil)
        #expect(try routes(["name": "Steps", "inputMethod": "value", "visibility": "public", "routes": Self.on], .number) == nil)
        #expect(try routes(["name": "Focus", "inputMethod": "clock", "visibility": "public", "routes": Self.hidden], .time) == nil)
        #expect(try routes(Self.workout(Self.hidden), space: V.personal) == nil)
        #expect(try routes(Self.workout(["visibility": "friends"])) == nil)
        #expect(try routes(Self.workout("public")) == nil)
        #expect(try routes(Self.workout(nil)) == nil)
    }

    @Test func routesCopied() async throws {
        await world.signInThenOffline()
        let open = try #require(store.createTracker(.dataset, fields: Self.workout(Self.on))).value
        let hidden = try #require(store.createTracker(.dataset, fields: Self.workout(Self.hidden, sport: "ride"))).value
        #expect(try written(store.copyTracker(.dataset, record: open, source: nil))["routes"] == Self.on)
        #expect(try written(store.copyTracker(.dataset, record: hidden, source: nil))["routes"] == Self.hidden)
        let mine = TrackerSource(raw: ["uri": .string(V.uri("dataset", "run")), "did": .string(V.me)])
        #expect(try written(store.copyTracker(.dataset, record: open, source: mine))["routes"] == Self.on)
        let theirs = TrackerSource(raw: ["uri": .string(Self.theirs("dataset", "run")), "did": .string(Self.mira)])
        let too = try written(store.copyTracker(.dataset, record: open, source: theirs, visibility: .public))
        #expect(too["routes"] == nil && too["entryMode"] == "workout" && too["visibility"] == "public")
        #expect(try written(store.copyTracker(.dataset, record: hidden, source: nil, space: V.personal))["routes"] == nil)
        // A challenge's template names none, and one that did wouldn't pass it on.
        let template = Challenge.buildTemplate(tracker: V.row("dataset", "running", open))
        #expect(template["routes"] == nil && template["entryMode"] == "workout")
        #expect(try written(clone(.dataset, template, goal: Self.miles))["routes"] == nil)
        #expect(try written(clone(.dataset, Self.template("run").merging(["routes": Self.on]) { _, new in new }, goal: Self.miles))["routes"] == nil)
    }

    @Test func routesChanged() async throws {
        await world.signInThenOffline()
        let walks = try #require(store.createTracker(.dataset, fields: Self.workout(nil, sport: "walk")))
        func after(_ patch: RecordPatch) throws -> JSONValue? {
            store.updateTracker(walks, patch)
            return try written(walks)["routes"]
        }
        #expect(try after(["routes": .set(Self.on)]) == Self.on)
        #expect(try after(["routes": .set(["visibility": "private", "extra": 1])]) == Self.hidden)
        #expect(try after(["routes": .remove]) == nil)
        #expect(try after(["routes": .set(["visibility": "secret"])]) == nil)
        #expect(try after(["name": .set("Walking"), "entryMode": .set("generic"), "routes": .set(Self.on)]) == Self.on)
        #expect(try written(walks)["entryMode"] == "workout" && written(walks)["name"] == "Walking")
        let lifts = try #require(store.createTracker(.dataset, fields: Self.lifts))
        store.updateTracker(lifts, ["entryMode": .set("workout"), "routes": .set(Self.on)])
        #expect(try written(lifts)["entryMode"] == nil && written(lifts)["routes"] == nil)
    }

    // MARK: The backstops

    @Test func whatACreateFills() async throws {
        let preferences = TrackerCollection.preferences.nsid
        world.host.put(["$type": .string(preferences), "defaultVisibility": "public", "defaultEngagement": "followers"], did: V.me,
                       collection: preferences, rkey: "self")
        await world.signInThenOffline()
        world.openSpaces()
        let run = try written(store.createTracker(.number, fields: ["name": "Run", "prompt": "  Did you run?  "]))
        #expect(run["visibility"] == "public" && run["engagement"] == "followers" && run["prompt"] == "Did you run?")
        let own = try written(store.createTracker(.number, fields: ["visibility": "unlisted", "engagement": "everyone", "prompt": " "]))
        #expect(own["visibility"] == "unlisted" && own["engagement"] == "everyone" && own["prompt"] == nil)
        // In a space nothing that broadcasts can see it, whatever it asked for.
        let pulse = try #require(store.createTracker(.number, fields: ["name": "Pulse", "visibility": "public"], space: V.personal))
        #expect(try written(pulse)["visibility"] == "unlisted" && pulse.space == V.personal && pulse.uri == V.uri(in: V.personal, "number", pulse.rkey))
        #expect(world.queued.count { $0.space == V.personal } == 1)
    }

    /// The leak rule: nothing made here names a record of another space.
    @Test func whatACreateNames() async throws {
        await world.signInThenOffline()
        let hidden = JSONValue.string(V.uri(in: V.personal, "number", "pulse")), run = JSONValue.string(V.uri("number", "run"))
        let steps: JSONValue = [["id": "a", "title": "A", "trackerUri": hidden], ["id": "b", "title": "B", "trackerUri": run]]
        let out = try written(store.createTracker(.project, fields: ["name": "Trip", "source": ["uri": hidden], "milestones": steps]))
        #expect(out["source"] == nil && out["milestones"] == [["id": "a", "title": "A", "done": false], ["id": "b", "title": "B", "trackerUri": run]])
        let kept = try #require(store.createTracker(.project, fields: ["name": "Trip", "source": ["uri": hidden], "milestones": steps], space: V.personal))
        #expect(try written(kept)["source"] == ["uri": hidden] && written(kept)["milestones"] == steps)
        store.updateTracker(kept, ["milestones": .set([["id": "a", "done": true, "doneAt": "x", "trackerUri": hidden]])])
        #expect(try written(kept)["milestones"] == [["id": "a", "trackerUri": hidden]])
    }

    /// The store's own copy is what is changed, whichever the caller holds;
    /// the lens writes what changed and nothing else.
    @Test func whatAnUpdateMergesOver() async throws {
        await world.signInThenOffline()
        let run = try #require(store.createTracker(.number, fields: ["name": "Run", "inputMethod": "counter"]))
        store.updateTracker(run, ["description": .set("Easy")])
        store.setVisibility(run, "public")
        #expect(try written(run)["description"] == "Easy" && written(run)["visibility"] == "public")
        store.updateTracker(run) { $0.name = "Runs"; $0.raw["description"] = nil }
        #expect(try written(run)["name"] == "Runs" && written(run)["description"] == nil && written(run)["visibility"] == "public")
        let before = try written(run)
        world.clock.advance(seconds: 1)
        store.updateTracker(run) { $0.name = "Runs" }
        #expect(try written(run) == before)

        store.setGoal(run, ["type": "streak"])
        #expect(try written(run)["goal"] == ["type": "streak"])
        store.clearGoal(run)
        #expect(try written(run)["goal"] == nil)
        store.toggleArchive(run)
        #expect(try written(run)["archivedAt"] == "2026-10-18T19:20:01.000Z")
        store.toggleArchive(try #require(store.tracker(byUri: run.uri)))
        #expect(try written(run)["archivedAt"] == nil)
        store.setTrackerPrompt(run, " Did you? ")
        #expect(try written(run)["prompt"] == "Did you?")
        store.setTrackerPrompt(run, "")
        #expect(try written(run)["prompt"] == nil)
        store.setTrackerEngagement(run, "nobody")
        #expect(try written(run)["engagement"] == "nobody")
        store.setTrackerEngagement(run, nil)
        #expect(try written(run)["engagement"] == nil)
        // A tracker whose settings are all written this way is one write.
        #expect(world.queued.count == 1)
    }

    /// One already there counts and isn't written again; one in a space stays
    /// out when the caller says so.
    @Test func engagementForAll() async throws {
        await world.signInThenOffline()
        world.openSpaces()
        let run = try #require(store.createTracker(.number, fields: ["name": "Run"]))
        let read = try #require(store.createTracker(.time, fields: ["name": "Read", "engagement": "nobody"]))
        let pulse = try #require(store.createTracker(.number, fields: ["name": "Pulse"], space: V.personal))
        world.clock.advance(seconds: 1)
        #expect(store.applyEngagementToAll("nobody") { $0.space == nil } == 2)
        #expect(try written(run)["engagement"] == "nobody" && written(pulse)["engagement"] == nil)
        #expect(try written(run)["updatedAt"] != written(read)["updatedAt"])
        #expect(store.applyEngagementToAll(nil) == 3)
        #expect(store.trackers.allSatisfy { $0.value["engagement"] == "everyone" })
    }
}
