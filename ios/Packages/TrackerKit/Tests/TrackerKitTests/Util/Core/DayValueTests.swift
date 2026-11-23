import Foundation
import Testing
import TrackerKit

/// `DayValue` and `EntryRef.dayValue` (04 §3.2): an entry as the metric
/// pipeline reads it, `{ value: { date, value } }`.
@Suite struct DayValueTests {
    private func entry(_ value: JSONObject) -> EntryRef {
        JSSmallFixture.record(.entry, rkey: "e", value: value)
    }

    @Test func readsTheDateAndTheNumber() {
        #expect(entry(["date": "2026-09-19", "value": 8]).dayValue == DayValue(date: "2026-09-19", value: 8))
        // A stored number is whole; another app's may not be.
        #expect(entry(["date": "2026-09-19", "value": 2.5]).dayValue.value == 2.5)
        #expect(entry(["date": "2026-09-19", "value": 0]).dayValue.value == 0)
        #expect(entry(["date": "2026-09-19", "value": -3]).dayValue.value == -3)
    }

    @Test func noValueIsNil() {
        // A dataset row has no `value` key (R15).
        #expect(entry(["date": "2026-09-19", "fields": []]).dayValue == DayValue(date: "2026-09-19", value: nil))
        // A JSON null and anything that is not a number are read as absent (04 §6 question 6).
        #expect(entry(["date": "2026-09-19", "value": .null]).dayValue.value == nil)
        #expect(entry(["date": "2026-09-19", "value": "8"]).dayValue.value == nil)
        #expect(entry(["date": "2026-09-19", "value": true]).dayValue.value == nil)
        #expect(entry(["date": "2026-09-19", "value": [8]]).dayValue.value == nil)
    }

    @Test func noDateIsNil() {
        #expect(entry(["value": 8]).dayValue == DayValue(date: nil, value: 8))
        #expect(entry(["date": .null, "value": 8]).dayValue.date == nil)
        #expect(entry(["date": 20_260_919, "value": 8]).dayValue.date == nil)
        #expect(entry([:]).dayValue == DayValue(date: nil, value: nil))
        // The date is kept as written: its shape is the reader's to check.
        #expect(entry(["date": ""]).dayValue.date == "")
        #expect(entry(["date": "x"]).dayValue.date == "x")
    }

    /// The entries of check-tracker-models' fixture, as they are stored.
    @Test func theModelsFixtureEntriesRead() throws {
        let water = try DatesTests.modelsEntries(of: "water")
        #expect(water.map(\.dayValue) == [
            DayValue(date: "2026-09-17", value: 8), DayValue(date: "2026-09-18", value: 8), DayValue(date: "2026-09-19", value: 3),
        ])
        // A projected series is the same shape, built by hand.
        var day = DayValue(date: "2026-09-19", value: nil)
        day.value = 3
        #expect(day == water[2].dayValue)
        #expect(Set([day, water[2].dayValue]).count == 1)
    }
}
