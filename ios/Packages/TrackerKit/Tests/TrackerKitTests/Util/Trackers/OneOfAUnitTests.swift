// The words the app chose for a unit agree with their figure
// (scripts/check-library.mjs "one book, one film, one post"): Books, Films and
// a count of another app's records say "1 book" everywhere a figure is read.

import Foundation
import Testing
@testable import TrackerKit

struct OneOfAUnitTests {
    typealias B = PageBench
    static let bench = B.metric
    static let entries = [B.day("2026-10-18", 1)]

    static func goals() -> [JSONValue?] {
        [nil,
         ["type": "reach", "aggregation": "sum", "targetValue": 1],
         ["type": "reach", "aggregation": "sum", "targetValue": 2, "scope": "current", "period": "week"],
         ["type": "reach", "aggregation": "mean", "targetValue": 1],
         ["type": "limit", "targetValue": 1, "cadence": ["frequency": "weekly"]],
         ["type": "streak", "cadence": ["frequency": "daily"]]]
    }

    static func tracker(_ unit: String, _ goal: JSONValue?, connected: Bool = true) -> TrackerRef {
        let conn = Library.libraryConnection(unit) ?? ["collection": "app.bsky.feed.post", "metric": "count"]
        var value: JSONObject = [
            "name": "X", "inputMethod": "value", "unit": .string(unit), "visibility": "public",
            "metrics": [["key": "w", "label": "Week", "basis": "value", "aggregation": "sum", "period": "week",
                         "goal": ["direction": "increase", "targetValue": 2]]],
        ]
        if connected { value["connection"] = .object(conn.merging(["connectedAt": "2026-10-01T10:00:00Z"]) { $1 }) }
        value["goal"] = goal
        return B.record("number", "x", value, did: B.me)
    }

    /// Every word the readings hold.
    static func said(_ t: TrackerRef) -> String {
        let read: [Any] = [
            bench.hero(t, entries), bench.tiles(t, entries), bench.row(t, entries), bench.tile(t, entries), bench.stats(t, entries),
            bench.history(t, entries), bench.month(t, entries),
            HomeModel.rowReading(t, entries, now: bench.now, viewer: bench.viewer, cal: bench.cal, locale: bench.locale),
            HomeModel.trackerSubtitle(t, entries, now: bench.now, device: nil, viewer: bench.viewer, cal: bench.cal, locale: bench.locale),
            TrackerPage.goalRowWords(t, now: bench.now, cal: bench.cal, locale: bench.locale, viewer: bench.viewer) ?? "",
        ]
        return read.map { "\($0)" }.joined(separator: "\n")
    }

    @Test(arguments: [("books", "book"), ("films", "film"), ("posts", "post")])
    func oneOfIt(_ many: String, _ one: String) throws {
        for goal in Self.goals() {
            let words = Self.said(Self.tracker(many, goal))
            let wrong = try Regex("(^|[^0-9.,])1 \(many)[^\n]{0,40}")
            #expect(words.firstMatch(of: wrong) == nil, "\(goal.map { "\($0)" } ?? "no goal"): \(words.firstMatch(of: wrong).map { String(words[$0.range]) } ?? "")")
        }
        #expect(Self.goals().contains { Self.said(Self.tracker(many, $0)).contains("1 \(one)") })
    }

    /// A unit someone typed is theirs, and stays as they wrote it.
    @Test func aTypedUnit() {
        #expect(Self.said(Self.tracker("books", nil, connected: false)).contains("1 books"))
    }
}
