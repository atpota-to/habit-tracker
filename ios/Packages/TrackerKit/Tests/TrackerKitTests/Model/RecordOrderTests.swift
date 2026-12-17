// The record comparators (docs/ios/port/01-model.md §4.14, vectors §6.10).
// The `jsLocaleCompare` signs of §6.10 are `JSCollationTests`'; the rows past
// §6.10 were computed by Node 22 (`trackerService.js`'s comparators,
// `TZ=Europe/London`).

import Foundation
import Testing
@testable import TrackerKit

@Suite struct RecordOrderTests {
    private func record(_ collection: TrackerCollection, rkey: String = "r", _ value: JSONObject) -> RepoRecord {
        RepoRecord(uri: "at://did:plc:me/\(collection.nsid)/\(rkey)", rkey: rkey, collection: collection.nsid,
                   value: value)
    }

    private func entry(_ tag: String, date: String?, createdAt: String?) -> RepoRecord {
        var value: JSONObject = [:]
        if let date { value["date"] = .string(date) }
        if let createdAt { value["createdAt"] = .string(createdAt) }
        return record(.entry, rkey: tag, value)
    }

    @Test func byEntryTimeVector() {
        let entries = [
            entry("a", date: "2026-10-02", createdAt: "2026-10-02T09:00:00.000Z"),
            entry("b", date: "2026-10-01", createdAt: "2026-10-01T20:00:00.000Z"),
            entry("c", date: "2026-10-01", createdAt: "2026-10-01T08:00:00.000Z"),
            entry("d", date: nil, createdAt: "z"),
            entry("e", date: "2026-10-01", createdAt: nil),
        ]
        #expect(entries.stableSorted(by: byEntryTime).map(\.rkey) == ["d", "e", "c", "b", "a"])
        #expect(!byEntryTime(entries[0], entries[0]))   // strict
    }

    @Test func byEntryTimeCoercesAsJS() {
        // `String(x || '')`: a falsy value is "", any other is String(x).
        let entries = [
            record(.entry, rkey: "1", ["date": 20261020]),
            record(.entry, rkey: "2", ["date": "2026-10-19"]),
            record(.entry, rkey: "3", ["date": true]),
            record(.entry, rkey: "4", ["date": 0, "createdAt": "b"]),
            record(.entry, rkey: "5", ["date": .null, "createdAt": "a"]),
        ]
        #expect(entries.stableSorted(by: byEntryTime).map(\.rkey) == ["5", "4", "2", "1", "3"])
    }

    @Test func byOccurrenceVector() {
        let occurrences = [
            record(.checkin, rkey: "x", ["date": "2026-10-02", "startedAt": "a"]),
            record(.checkin, rkey: "evening-2026-10-01-1", ["date": "2026-10-01", "startedAt": "2026-10-01T20:00:00Z"]),
            record(.checkin, rkey: "morning-2026-10-01-1", ["date": "2026-10-01", "startedAt": "2026-10-01T07:00:00Z"]),
            record(.checkin, rkey: "a-2026-10-01-1", ["date": "2026-10-01", "startedAt": "2026-10-01T07:00:00Z"]),
        ]
        #expect(occurrences.stableSorted(by: byOccurrence).map(\.rkey)
            == ["a-2026-10-01-1", "morning-2026-10-01-1", "evening-2026-10-01-1", "x"])
    }

    @Test func byNewestVector() {
        let trackers = [
            record(.number, rkey: "a", ["createdAt": "2026-10-01"]),
            record(.number, rkey: "b", ["updatedAt": "2026-10-03", "createdAt": "2026-09-01"]),
            record(.number, rkey: "c", [:]),
            record(.number, rkey: "d", ["updatedAt": "", "createdAt": "2026-10-02"]),
            record(.number, rkey: "e", ["createdAt": "2026-10-02"]),
        ]
        #expect(trackers.stableSorted(by: byNewest).map(\.rkey) == ["b", "d", "e", "a", "c"])
    }

    @Test func stableSortedKeepsInputOrder() {
        // 01 §6.10: five trackers with one updatedAt keep their order.
        let same = (1...5).map { record(.number, rkey: "t\($0)", ["updatedAt": "2026-10-01T00:00:00.000Z"]) }
        #expect(same.stableSorted(by: byNewest).map(\.rkey) == ["t1", "t2", "t3", "t4", "t5"])
        let pairs = [(2, "a"), (1, "b"), (2, "c"), (1, "d"), (0, "e")]
        #expect(pairs.stableSorted { $0.0 < $1.0 }.map(\.1) == ["e", "b", "d", "a", "c"])
        #expect([Int]().stableSorted(by: <).isEmpty)
    }
}
