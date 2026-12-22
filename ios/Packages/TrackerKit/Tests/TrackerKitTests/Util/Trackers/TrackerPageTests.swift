// TrackerPage: why a record isn't here (docs/ios/port/05-utils-trackers.md
// §5.5, `missingState`, `remoteReadFailure`; scripts/check-trackers.mjs
// `states and loose ends`, check-preview-social.mjs).

import Foundation
#if canImport(FoundationNetworking)
import FoundationNetworking
#endif
import Testing
@testable import TrackerKit

@Suite struct TrackerPageTests {
    @Test func missingState() {
        let at = Date(timeIntervalSince1970: 5)
        let rows: [(LoadStatus?, Date?, Date?, Bool, MissingState)] = [
            (.idle, nil, nil, true, .wait), (.loading, nil, nil, true, .wait), (.loading, nil, nil, false, .wait),
            (.error, nil, nil, true, .failed), (.error, nil, at, true, .failed), (.error, nil, nil, false, .offline),
            // A snapshot, its load still out.
            (.ready, nil, nil, true, .wait), (.ready, nil, nil, false, .offline),
            // Its load failed or was partial.
            (.ready, nil, at, true, .failed), (.ready, nil, at, false, .offline),
            (.ready, at, at, true, .gone), (.ready, at, at, false, .gone), (.ready, at, nil, true, .gone),
            (nil, nil, nil, true, .wait),
        ]
        for (status, loaded, settled, online, want) in rows {
            #expect(TrackerPage.missingState(LoadFacts(status: status, loadedAt: loaded, settledAt: settled), online: online) == want,
                    "\(status?.rawValue ?? "nil") \(loaded != nil) \(settled != nil) \(online)")
        }
    }

    // MARK: The Goal row (§2.5.1; check-trackers, check-spaces, check-goal-pace)

    static func goalRow(_ t: TrackerRef, now: Date = GoalPaceTests.NOW, _ system: UnitSystem = .metric) -> String? {
        TrackerPage.goalRowWords(t, now: now, cal: GoalPaceTests.london, locale: GoalPaceTests.en,
                                 viewer: UnitsViewer(system: system, did: "did:plc:me"))
    }
    static func number(_ value: JSONObject, _ goal: JSONObject?) -> TrackerRef {
        var v = value
        v["goal"] = goal.map { .object($0) }
        return GoalPaceTests.record("number", v)
    }

    @Test func theGoalInAFewWords() {
        let km: JSONObject = ["name": "Run", "inputMethod": "value", "unit": "km", "scale": 1]
        let sum = { (more: JSONObject) -> JSONObject in (["type": "reach", "aggregation": "sum"] as JSONObject).merging(more) { $1 } }
        let weekly = sum(["targetValue": 200, "period": "week", "scope": "current", "cadence": ["frequency": "weekly"]])
        #expect(Self.goalRow(Self.number(km, weekly)) == "20 km a week")
        let water: JSONObject = ["name": "Water", "inputMethod": "counter", "unit": "glasses", "scale": 0]
        let glasses: JSONObject = ["type": "reach", "aggregation": "latest", "direction": "increase", "targetValue": 8,
                                   "cadence": ["frequency": "daily"]]
        #expect(Self.goalRow(Self.number(water, glasses)) == "8 glasses a day")
        #expect(Self.goalRow(Self.number(water, glasses.filter { $0.key != "direction" })) == "8 glasses a day")
        #expect(Self.goalRow(Self.number(["inputMethod": "rating"], nil)) == "No goal")
        #expect(Self.goalRow(GoalPaceTests.record("project", ["name": "Kitchen reno"])) == nil)
        #expect(Self.goalRow(Self.number(km, sum(["targetValue": 4000]))) == "400 km in all")
        #expect(Self.goalRow(Self.number(km, sum(["targetValue": 80, "cadence": ["frequency": "daily"]]))) == "8 km a day")
        let kg: JSONObject = ["name": "Weight", "inputMethod": "value", "unit": "kg", "scale": 1]
        let down: JSONObject = ["type": "reach", "aggregation": "latest", "direction": "decrease", "targetValue": 700,
                                "cadence": ["frequency": "daily"]]
        #expect(Self.goalRow(Self.number(kg, down)) == "70 kg", "one to come down to has no day")
    }

    @Test func theGoalRowSaysItsSpan() {
        typealias G = GoalPaceTests
        let goal: JSONObject = ["type": "reach", "aggregation": "sum", "direction": "increase", "targetValue": 24,
                                "deadline": G.stamp("2026-12-31"), "startDate": G.stamp("2026-01-01")]
        #expect(Self.goalRow(G.books(goal)) == "24 books in all by Dec 31")
        #expect(Self.goalRow(G.books(goal.filter { $0.key != "deadline" })) == "24 books in all")
        #expect(Self.goalRow(G.books(["type": "reach", "aggregation": "sum", "targetValue": 20, "scope": "current",
                                      "period": "week", "deadline": G.stamp("2026-12-31")])) == "20 books a week")
        let fromStart = goal.merging(["countFrom": "start"]) { $1 }
        #expect(Self.goalRow(G.books(fromStart)) == "24 books from Jan 1 to Dec 31")
        #expect(Self.goalRow(G.books(fromStart.filter { $0.key != "deadline" })) == "24 books since Jan 1")
        #expect(Self.goalRow(G.books(goal.merging(["countFrom": "all"]) { $1 })) == "24 books in all by Dec 31")
        // A tracker's own `createdAt` starts a total with no start date.
        #expect(Self.goalRow(G.books(fromStart.filter { $0.key != "startDate" })) == "24 books from Jun 1, 2025 to Dec 31")
        let journal = G.record("list", [
            "name": "Journal", "inputMethod": "note",
            "goal": ["type": "reach", "basis": "count", "targetValue": 30, "countFrom": "start",
                     "startDate": G.stamp("2026-11-01"), "deadline": G.stamp("2026-12-31")],
        ])
        #expect(Self.goalRow(journal) == "30 notes from Nov 1 to Dec 31")
    }

    @Test func aMeasuredGoalRow() {
        let run = ReadingsTests.mRun()
        #expect(Self.goalRow(run) == "20 km a week")
        #expect(Self.goalRow(run, .imperial) == "12.43 mi a week")
    }

    @Test func aLatestReadingByTheDay() {
        func daily(_ goal: JSONObject?) -> Bool { TrackerPage.latestPerDay(goal.map(Goal.init(raw:))) }
        let cadence: JSONObject = ["cadence": ["frequency": "daily"]]
        #expect(daily(cadence) && daily(["aggregation": "latest", "period": "day"]))
        #expect(!daily(cadence.merging(["direction": "decrease"]) { $1 }))
        #expect(!daily(cadence.merging(["aggregation": "sum"]) { $1 }))
        #expect(!daily([:]) && !daily(["cadence": ["frequency": "weekly"]]) && !daily(nil))
    }

    /// An error only its words describe (a JS `Error` with a message).
    private struct Said: Error, CustomStringConvertible { let description: String }

    @Test func aReadThatThrew() {
        let http = { (status: Int?) in HTTPStatusError(status: status, message: "getRecord") }
        for status in [400, 404, 410, 302] { #expect(TrackerPage.remoteReadFailure(http(status)) == .missing, "\(status)") }
        for status in [408, 429, 500, 502, 503] { #expect(TrackerPage.remoteReadFailure(http(status)) == .failed, "\(status)") }
        #expect(TrackerPage.remoteReadFailure(XRPCError(status: 404, code: nil, message: "")) == .missing)
        #expect(TrackerPage.remoteReadFailure(XRPCError(status: 502, code: nil, message: "")) == .failed)
        #expect(TrackerPage.remoteReadFailure(XRPCError.notAuthenticated) == .missing)

        let said: [(String, RemoteReadFailure)] = [
            ("PLC directory lookup failed: HTTP 404", .missing), ("PLC directory lookup failed: HTTP 410", .missing),
            ("PLC directory lookup failed: HTTP 503", .failed), ("Failed to resolve handle old.example.com: HTTP 400", .missing),
            ("Unsupported DID method: did:key:z6Mk", .missing), ("No PDS endpoint found for did:plc:x (did:plc:x)", .missing),
            ("HTTP 4040", .missing), ("HTTP 404x", .missing), ("oops HTTP 200", .missing), ("", .missing),
            // Computed: `\b` after three digits, and the first place the whole of it fits.
            ("HTTP 5030", .missing), ("HTTP 503_", .missing), ("HTTP 503é", .failed), ("HTTP 50 HTTP 503", .failed),
            ("HTTP HTTP 502.", .failed), ("http 502", .missing), ("HTTP 000", .missing),
        ]
        for (words, want) in said {
            #expect(TrackerPage.remoteReadFailure(Said(description: words)) == want, "\(words)")
            #expect(TrackerPage.remoteReadFailure(HTTPStatusError(status: nil, message: words)) == want, "\(words)")
        }
        // A zero status falls through to the words, and a real one wins over them.
        #expect(TrackerPage.remoteReadFailure(HTTPStatusError(status: 0, message: "HTTP 502")) == .failed)
        #expect(TrackerPage.remoteReadFailure(HTTPStatusError(status: 404, message: "HTTP 502")) == .missing)

        // Nothing answered, or not in JSON.
        #expect(TrackerPage.remoteReadFailure(URLError(.notConnectedToInternet)) == .failed)
        #expect(TrackerPage.remoteReadFailure(URLError(.timedOut)) == .failed)
        #expect(TrackerPage.remoteReadFailure(CancellationError()) == .failed)
        #expect(throws: OrderedJSON.ParseError.self) { try TrackerJSON.decode(Data("<html>".utf8)) }
        do { _ = try TrackerJSON.decode(Data("<html>".utf8)) } catch { #expect(TrackerPage.remoteReadFailure(error) == .failed) }
        #expect(TrackerPage.remoteReadFailure(DecodingError.dataCorrupted(.init(codingPath: [], debugDescription: ""))) == .failed)
    }
}
