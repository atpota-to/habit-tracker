// "Let it go": `src/utils/homeLetGo.js`
// (docs/ios/port/05-utils-trackers.md §2.11, §5.17; the rest generated with
// Node 22).

import Foundation
import Testing
@testable import TrackerKit

@Suite struct HomeLetGoTests {
    static let cal = JSCalendar(timeZone: TimeZone(identifier: "Europe/London")!)
    static let now = cal.make(2026, 9, 18, 20, 20)
    static let stamp = JSONValue.string("2026-10-18T19:20:00.000Z")
    static let key = HomeLetGo.letGoKey("evening", "2026-10-18", 1)

    static func record(_ id: String, _ date: String, _ n: Int, finishedAt: String? = nil) -> OccurrenceRecord {
        var value: JSONObject = ["checkin": .string(id), "date": .string(date), "n": .int(n), "answered": ["at://run"], "startedAt": "2026-10-18T07:00:00.000Z"]
        if let finishedAt { value["finishedAt"] = .string(finishedAt) }
        return OccurrenceRecord(uri: "at://\(id)-\(date)-\(n)", rkey: "\(id)-\(date)-\(n)", value: value)
    }
    static let later: @Sendable (String, String) -> [String] = { _, date in date == "2026-10-18" ? ["at://g"] : [] }

    @Test func aKeyNamesOneOccurrence() {
        #expect(Self.key == "evening|2026-10-18|1")
    }

    @Test func aStartedOneReadsAsFinishedNow() {
        let records = [Self.record("morning", "2026-10-18", 1), Self.record("evening", "2026-10-18", 1)]
        let out = HomeLetGo.withLetGo(records, letGo: [Self.key], now: Self.now, cal: Self.cal)
        #expect(out.count == 2 && out[0] == records[0])
        #expect(out[1].value == records[1].value.merging(["finishedAt": Self.stamp]) { $1 })
        // A finished one keeps its own time, and no keys change nothing.
        let done = [Self.record("evening", "2026-10-18", 1, finishedAt: "2026-10-18T08:00:00.000Z")]
        #expect(HomeLetGo.withLetGo(done, letGo: [Self.key], now: Self.now, cal: Self.cal) == done)
        #expect(HomeLetGo.withLetGo(records, letGo: [], now: Self.now, cal: Self.cal) == records)
    }

    @Test func oneNeverStartedGetsAStandIn() {
        let out = HomeLetGo.withLetGo([], letGo: [Self.key, "evening|2026-02-30|1", "evening|2026-10-18|100", "junk", "evening|2026-10-17|x"], now: Self.now, cal: Self.cal)
        #expect(out == [OccurrenceRecord(rkey: "evening-2026-10-18-1", value: [
            "checkin": "evening", "date": "2026-10-18", "n": 1, "answered": [], "skipped": [], "startedAt": Self.stamp, "finishedAt": Self.stamp,
        ])])
        #expect(CheckinModel(cal: Self.cal).readOccurrence(out[0])?.finished == true)
    }

    @Test func nothingIsPutOffOnALetGoDay() {
        let read = HomeLetGo.laterWithLetGo(Self.later, letGo: [Self.key, "|2026-10-18|1", "junk"])
        #expect(read("evening", "2026-10-18") == [])
        #expect(read("morning", "2026-10-18") == ["at://g"])
        #expect(HomeLetGo.laterWithLetGo(Self.later, letGo: [])("evening", "2026-10-18") == ["at://g"])
        let both = HomeLetGo.letGoContext(records: [], laterFor: Self.later, letGo: [Self.key], now: Self.now, cal: Self.cal)
        #expect(both.records.map(\.rkey) == ["evening-2026-10-18-1"] && both.laterFor("evening", "2026-10-18") == [])
    }
}
