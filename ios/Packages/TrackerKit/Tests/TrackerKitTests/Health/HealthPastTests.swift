// How far back (docs/ios/port/26-health-history.md §2.1, §3.1).

import Foundation
import Testing
@testable import TrackerKit

@Suite struct HealthPastTests {
    static let cal = JSCalendar(timeZone: TimeZone(identifier: "Europe/London")!)

    @Test func aRangeIsItsFirstDay() {
        #expect(HealthHistory.standard(today: "2026-12-26", cal: Self.cal) == .from("2025-12-27"))
        #expect(HealthHistory.standard(today: "2024-12-31", cal: Self.cal) == .from("2024-01-02"), "a leap year")
        #expect(HealthHistory.all.firstDay == "1970-01-01")
        #expect(HealthHistory.from("2024-02-29").firstDay == "2024-02-29")
    }

    @Test func aRangeIsKeptAsOneWord() throws {
        for (history, text) in [(HealthHistory.all, "all"), (.from("2025-12-27"), "2025-12-27")] {
            #expect(String(decoding: try JSONEncoder().encode([history]), as: UTF8.self) == "[\"\(text)\"]")
            #expect(try JSONDecoder().decode([HealthHistory].self, from: Data("[\"\(text)\"]".utf8)) == [history])
            #expect(HealthHistory(text: text) == history)
        }
        for bad in ["", "All", "2025-13-01", "2025-12", "12 months"] { #expect(HealthHistory(text: bad) == nil, "\(bad)") }
        #expect(throws: (any Error).self) { try JSONDecoder().decode([HealthHistory].self, from: Data("[\"a year\"]".utf8)) }
    }

    @Test func onlyANewWorkoutCanBeTicked() {
        let standings: [HealthPastWorkout.Standing] = [.offered, .deletedHere, .here, .elsewhere("Cycling")]
        let can = standings.map { HealthPastWorkout(rkey: "a", date: "2019-02-03", label: "", figure: "", standing: $0).canTick }
        #expect(can == [true, false, false, false])
    }

    /// The labels of the section's two actions, by what the tracker reads (§1.4).
    @Test func theActionsNameWhatTheyChange() {
        func labels(_ preset: String) -> [String] {
            [HealthSectionAction.history, .stopPast].map { HealthWords.actionLabel($0, .iPhone, HealthPresets.known(preset)) }
        }
        #expect(labels("steps") == ["Change how far back", "Stop copying earlier days"])
        #expect(labels("mindfulSessions") == ["Change how far back", "Stop copying earlier sessions"])
        #expect(labels("workout-run") == ["Choose earlier runs", "Stop copying earlier runs"])
    }
}
