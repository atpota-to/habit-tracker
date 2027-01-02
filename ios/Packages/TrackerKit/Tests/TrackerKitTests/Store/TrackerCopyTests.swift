// What a copy starts from (docs/ios/port/02-store.md §2.15, vectors §5.33's
// "A copy's goal" and "A Books or Films tracker's copy"): the clock is
// 2026-12-17T12:00:00Z in London, `day(k)` noon UTC of the day.

import Foundation
import Testing
@testable import TrackerKit

@MainActor @Suite struct TrackerCopyTests {
    typealias V = StoreVectors

    let world = StoreWorld(now: "2026-12-17T12:00:00.000Z")
    var store: TrackerStore { world.store }

    nonisolated static func day(_ key: String) -> String { "\(key)T12:00:00.000Z" }
    nonisolated static let today = day("2026-12-17")

    struct Goal: Sendable, CustomTestStringConvertible {
        var testDescription: String
        var createdAt: String?
        var goal: String
        /// The keys the copy's differs by; all else as it was.
        var moved: String
        var list = false
    }

    nonisolated static let plan = #"{"type":"reach","aggregation":"sum","targetValue":24,"startDate":"\#(day("2026-01-01"))","deadline":"\#(day("2026-12-31"))","countFrom":"start","checkpoints":[{"value":12,"date":"\#(day("2026-06-30"))","label":"Halfway"},{"value":20}]}"#
    nonisolated static let planMoved = #"{"startDate":"\#(today)","deadline":"\#(day("2027-12-16"))","checkpoints":[{"value":12,"date":"\#(day("2027-06-16"))","label":"Halfway"},{"value":20}]}"#
    nonisolated static let dated = #"{"type":"reach","aggregation":"sum","targetValue":24,"deadline":"\#(day("2026-12-31"))"}"#

    nonisolated static let goals: [Goal] = [
        Goal(testDescription: "a year's plan, not gone by: from today, whole months kept", createdAt: "2025-12-20T10:00:00.000Z", goal: plan, moved: planMoved),
        Goal(testDescription: "no start: from the day it was made, three whole months", createdAt: "2026-10-01T09:00:00.000Z", goal: dated,
             moved: #"{"startDate":"\#(today)","deadline":"\#(day("2027-03-16"))"}"#),
        Goal(testDescription: "no whole months: moved 73 days", createdAt: "2026-10-05T09:00:00.000Z", goal: dated,
             moved: #"{"startDate":"\#(today)","deadline":"\#(day("2027-03-14"))"}"#),
        Goal(testDescription: "no day it was made: from today, its date kept", goal: dated, moved: #"{"startDate":"\#(today)"}"#),
        Goal(testDescription: "gone by 17 days: from the day after, its month kept", createdAt: "2026-10-01T09:00:00.000Z",
             goal: #"{"type":"reach","aggregation":"sum","targetValue":30,"startDate":"\#(day("2026-11-01"))","deadline":"\#(day("2026-11-30"))"}"#,
             moved: #"{"startDate":"\#(day("2026-12-01"))","deadline":"\#(day("2026-12-31"))"}"#),
        Goal(testDescription: "gone by more than a month: from today",
             goal: #"{"type":"reach","aggregation":"sum","targetValue":30,"startDate":"\#(day("2026-01-01"))","deadline":"\#(day("2026-06-30"))"}"#,
             moved: #"{"startDate":"\#(today)","deadline":"\#(day("2027-06-16"))"}"#),
        Goal(testDescription: "no plan: only the start is today's", createdAt: "2026-01-10T09:00:00.000Z",
             goal: #"{"type":"reach","aggregation":"sum","targetValue":100,"countFrom":"start","startDate":"\#(day("2026-03-01"))"}"#,
             moved: #"{"startDate":"\#(today)"}"#),
        Goal(testDescription: "an average builds to nothing, so no plan",
             goal: #"{"type":"reach","aggregation":"mean","targetValue":80,"startDate":"\#(day("2026-03-01"))","deadline":"\#(day("2027-03-01"))"}"#,
             moved: #"{"startDate":"\#(today)"}"#),
        Goal(testDescription: "a latest with no dates: as it was", goal: #"{"type":"reach","aggregation":"latest","direction":"decrease","targetValue":750}"#,
             moved: "{}"),
        Goal(testDescription: "a journal's count: from the day it was made, two whole months", createdAt: "2026-11-01T09:00:00.000Z",
             goal: #"{"type":"reach","basis":"count","targetValue":30,"deadline":"\#(day("2026-12-31"))"}"#,
             moved: #"{"startDate":"\#(today)","deadline":"\#(day("2027-02-16"))"}"#, list: true),
    ]

    /// A stranger's record can nest as deep as an answer is read. In your repo
    /// it would come back inside every listing, deeper still, and none of the
    /// page would be read again.
    @Test func whatIsTooDeepStaysBehind() async throws {
        await world.signInThenOffline()
        var deep: JSONValue = 1
        for _ in 0 ..< 400 { deep = ["a": [deep]] }
        let made = store.copyTracker(.dataset, record: [
            "name": "Theirs", "inputMethod": "form", "x": deep, "rollups": [["key": "v", "label": deep]],
            "fields": [["key": "a", "label": "A", "type": "choice", "vocabulary": ["x", "y"]]],
        ], source: TrackerSource(raw: ["uri": "at://did:plc:them/app.ethogram.dataset/t"]))
        #expect(made != nil && made?.value["x"] == nil && made?.value["rollups"] == nil)
        #expect(made?.tracker.name == "Theirs" && made?.value["fields"]?.arrayValue?.count == 1)
    }

    @Test(arguments: goals) func aCopysGoal(_ row: Goal) async throws {
        await world.signInThenOffline()
        let substrate: Substrate = row.list ? .list : .number
        var record: JSONObject = ["$type": .string(substrate.collection.nsid), "name": "Books", "inputMethod": row.list ? "note" : "value",
                                  "goal": V.json(row.goal)]
        record["createdAt"] = row.createdAt.map(JSONValue.string)
        if row.goal.contains("mean") || row.goal.contains("latest") { record["scale"] = 1 }
        let copy = try #require(store.copyTracker(substrate, record: record, source: nil))
        let expected = V.object(row.goal).merging(V.object(row.moved)) { _, moved in moved }
        #expect(copy.value["goal"] == .object(expected) && world.sent(copy)?["goal"] == .object(expected))
        #expect(copy.value["createdAt"] == .string(Self.today) && copy.value["updatedAt"] == .string(Self.today))
    }

    @Test func aGoalTrackedToo() async throws {
        await world.signInThenOffline()
        let source: JSONObject = ["uri": "at://did:plc:mira/app.ethogram.number/books", "did": "did:plc:mira", "handle": "mira.test"]
        let copy = try #require(store.copyTracker(.number, record: ["name": "Books", "createdAt": "2025-12-20T10:00:00.000Z", "goal": V.json(Self.plan)],
                                                  source: TrackerSource(raw: source), visibility: .public))
        #expect(copy.value["goal"] == .object(V.object(Self.plan).merging(V.object(Self.planMoved)) { _, moved in moved }))
        #expect(copy.value["source"] == .object(source) && copy.value["visibility"] == "public" && world.sent(copy) == copy.value)
    }

    /// Which publications a tracker counts are its owner's (C-339): someone
    /// else's copy counts every one of theirs, Duplicate keeps yours.
    @Test func whichPublicationsACopyCounts() async throws {
        await world.signInThenOffline()
        let pick: JSONValue = ["path": "site", "op": "eq", "equals": "at://did:plc:mira/site.standard.publication/a", "orEquals": ["https://mira.example"]]
        let other: JSONValue = ["path": "title", "op": "exists"]
        let record: JSONObject = ["name": "Articles", "inputMethod": "value",
                                  "connection": ["collection": "site.standard.document", "metric": "count", "filters": [pick, other]]]
        let theirs = TrackerSource(raw: ["uri": "at://did:plc:mira/app.ethogram.number/a", "did": "did:plc:mira"])
        let too = try #require(store.copyTracker(.number, record: record, source: theirs, visibility: .public))
        #expect(too.value["connection"]?.objectValue?["filters"] == [other])
        let duplicate = try #require(store.copyTracker(.number, record: record, source: nil))
        #expect(duplicate.value["connection"]?.objectValue?["filters"] == [pick, other])
    }

    // MARK: Books and Films (P10, D-31)

    @Test(arguments: ["books", "films"], [false, true])
    func aLibrarysCopy(_ library: String, _ tracked: Bool) async throws {
        await world.signInThenOffline()
        var connection = try #require(Library.libraryConnection(library))
        connection["connectedAt"] = "2026-01-02T10:00:00.000Z"
        connection["backfilledAt"] = "2026-01-03T10:00:00.000Z"
        let record: JSONObject = ["name": "Mine", "inputMethod": "value", "scale": 0, "createdAt": "2026-01-02T10:00:00.000Z",
                                  "connection": .object(connection)]
        let source: JSONObject = ["uri": "at://did:plc:mira/app.ethogram.number/books", "did": "did:plc:mira", "handle": "mira.test"]
        let copy = try #require(tracked ? store.copyTracker(.number, record: record, source: TrackerSource(raw: source), visibility: .public)
            : store.copyTracker(.number, record: record, source: nil))
        connection["connectedAt"] = .string(Self.today)
        connection["backfilledAt"] = nil
        #expect(copy.value["connection"] == .object(connection) && world.sent(copy) == copy.value)
        #expect(Set(connection.keys) == ["collection", "metric", "dateField", "filters", "connectedAt"])
        #expect(Library.libraryOf(copy)?.rawValue == library)
    }

    // MARK: Everything else

    /// Its dates, its archive, its visibility and its Health link (C-86) are
    /// the original's; its steps start undone.
    @Test func whatStaysBehind() async throws {
        await world.signInThenOffline()
        let run = JSONValue.string(V.uri("number", "run"))
        let copy = try #require(store.copyTracker(.project, record: [
            "$type": "x", "name": "Trip", "createdAt": "2025-01-01T00:00:00.000Z", "updatedAt": "2025-01-01T00:00:00.000Z", "archivedAt": "2025-02-01T00:00:00.000Z",
            "visibility": "public", "health": ["metric": "steps"], "description": "Kept",
            "milestones": [["id": "a", "title": "A", "done": true, "doneAt": "x", "weight": 2], ["id": "b", "title": "B", "trackerUri": run, "done": true, "doneAt": "x"]],
        ], source: TrackerSource(raw: ["did": "did:plc:mira"])))
        #expect(copy.value == [
            "$type": .string(TrackerCollection.project.nsid), "name": "Trip", "description": "Kept", "visibility": "public",
            "createdAt": .string(Self.today), "updatedAt": .string(Self.today),
            "milestones": [["id": "a", "title": "A", "done": false, "weight": 2], ["id": "b", "title": "B", "trackerUri": run]],
        ])
        #expect(world.sent(copy) == copy.value)
    }

    /// Who can see a copy (D-35): what was picked; unasked, yours is never more
    /// visible than the original, and a health one is never Public.
    @Test func whoCanSeeACopy() async throws {
        await world.signInThenOffline()
        let mira = TrackerSource(raw: ["uri": "at://did:plc:mira/app.ethogram.number/x", "did": "did:plc:mira"])
        func seen(_ record: JSONObject, _ source: TrackerSource? = nil, _ visibility: TrackerVisibility? = nil) -> JSONValue? {
            store.copyTracker(.number, record: record, source: source, visibility: visibility)?.value["visibility"]
        }
        #expect(seen(["name": "Pages", "visibility": "public"]) == "public" && seen(["name": "Pages", "visibility": "unlisted"]) == "unlisted")
        #expect(seen(["name": "Pages"]) == "unlisted" && seen(["name": "Pages"], mira) == "public")
        #expect(seen(["name": "Sleep", "visibility": "public"]) == "unlisted" && seen(["name": "Sleep"], mira) == "unlisted")
        #expect(seen(["name": "Sleep"], mira, .public) == "public")
        #expect(store.createTracker(.number, fields: ["name": "Pulse", "unit": "bpm"])?.value["visibility"] == "unlisted")
        #expect(store.createTracker(.number, fields: ["name": "Sleep", "visibility": "public"])?.value["visibility"] == "public")
    }

    /// How its owner has its tile drawn is theirs (D-58): a duplicate keeps it,
    /// a copy of someone else's doesn't. How precise it is names the unit it is
    /// for, so it stays (D-54). Where it was put on the board goes either way
    /// (web D-80).
    @Test func howItsTileIsDrawn() async throws {
        await world.signInThenOffline()
        let films: JSONObject = ["name": "Films", "inputMethod": "value", "dimension": "distance", "unit": "m", "scale": 3,
                                 "tile": "calendar", "position": 65536, "precision": ["unit": "km", "places": 0]]
        func copy(_ source: TrackerSource?) throws -> JSONObject {
            try #require(store.copyTracker(.number, record: films, source: source)).value
        }
        let mine = try copy(nil), theirs = try copy(TrackerSource(raw: ["uri": "at://did:plc:mira/app.ethogram.number/x", "did": "did:plc:mira"]))
        #expect(mine["tile"] == "calendar" && theirs["tile"] == nil)
        #expect(mine["position"] == nil && theirs["position"] == nil)
        #expect(mine["precision"] == films["precision"] && theirs["precision"] == films["precision"])
    }

    @Test func aWorkoutsHeartRate() async throws {
        await world.signInThenOffline()
        let run: JSONObject = ["name": "Running", "inputMethod": "form", "entryMode": "workout", "sport": "run",
                               "fields": .array(Workout.workoutColumns(Workout.sportEntry("run")).map(JSONValue.object))]
        let mira = TrackerSource(raw: ["uri": "at://did:plc:mira/app.ethogram.dataset/run", "did": "did:plc:mira"])
        func heart(_ value: JSONObject?) -> JSONValue? {
            value?["fields"]?.arrayValue?.compactMap(\.objectValue).first { $0["key"] == "hr" }?["visibility"]
        }
        #expect(heart(store.copyTracker(.dataset, record: run, source: mira, visibility: .public)?.value) == "unlisted")
        let open = store.copyTracker(.dataset, record: run, source: mira, visibility: .public, heart: .public)
        #expect(open != nil && heart(open?.value) == nil)
        // Joining a challenge shares what it counts.
        func challenge(_ goal: JSONObject) -> RepoRecord {
            RepoRecord(uri: "at://did:plc:mira/app.ethogram.challenge/c", rkey: "c", collection: TrackerCollection.challenge.nsid,
                       value: ["name": "Runs", "substrate": "dataset", "goal": .object(goal), "template": .object(run)])
        }
        let distance = store.joinChallengeByClone(challenge(["type": "reach", "basis": "field", "key": "distance", "targetValue": 100_000]))
        #expect(distance?.value["visibility"] == "public" && heart(distance?.value) == "unlisted")
        let hearts = store.joinChallengeByClone(challenge(["type": "reach", "basis": "field", "key": "hr", "aggregation": "mean", "targetValue": 140]))
        #expect(hearts != nil && heart(hearts?.value) == nil)
    }

    /// A copy of something private stays with it; one made public doesn't say
    /// where it came from.
    @Test func aCopyInASpace() async throws {
        await world.signInThenOffline()
        world.openSpaces()
        let pulse = TrackerSource(raw: ["uri": .string(V.uri(in: V.personal, "number", "pulse")), "did": .string(V.me)])
        let beside = try #require(store.copyTracker(.number, record: ["name": "Pulse"], source: pulse, visibility: .public, space: V.personal))
        #expect(beside.space == V.personal && beside.value["source"] == .object(pulse.raw) && beside.value["visibility"] == "unlisted")
        #expect(world.queued.allSatisfy { $0.space == V.personal })
        let open = try #require(store.copyTracker(.number, record: ["name": "Pulse"], source: pulse, visibility: .public))
        #expect(open.space == nil && open.value["source"] == nil && open.value["visibility"] == "public")
    }
}
