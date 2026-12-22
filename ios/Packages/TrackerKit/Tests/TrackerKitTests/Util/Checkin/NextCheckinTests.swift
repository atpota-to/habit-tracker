// The next check-in's few words (docs/ios/port/11-screens-home-checkin.md
// §2.3; `src/hooks/useNextCheckin.js`) and `dueSoon`'s vectors
// (05-utils-trackers.md §2.10.1).

import Foundation
import Testing
@testable import TrackerKit

@Suite struct NextCheckinTests {
    typealias B = CheckinBench
    private static let asked = B.checkin("evening", ["kind": "times", "count": 1], name: "Evening", trackers: B.u(B.water, B.mood, B.run))

    private func summary(_ checkin: CheckinDef = asked, _ devices: [String: CheckinDevice] = ["evening": B.devE], at now: Date,
                         records: [OccurrenceRecord] = [], entries: [String: [EntryRef]] = [:],
                         health: [String: HealthDeviceEntry] = [:], later: (String, String) -> [String] = { _, _ in [] }) -> NextCheckin? {
        NextCheckin.summary(CheckinsValue(raw: ["checkins": [.object(checkin.raw)]]), devices: .map(devices), records: records,
                            trackers: B.TRACKERS, health: health, entriesByTracker: entries, now: now, cal: B.london, later: later)
    }

    /// 20:30, with three trackers to ask.
    @Test(arguments: [("19:00", "Next at 20:30"), ("19:29", "Next at 20:30"), ("19:30", "3 to go"), ("20:20", "3 to go"), ("20:40", "3 to go")])
    func aSetTime(_ clock: String, _ words: String) {
        let next = summary(at: B.at(B.TODAY, clock))
        #expect(next?.text == words && next?.toGo == 3 && next?.total == 3 && next?.name == "Evening check-in")
    }

    @Test func otherWords() {
        let now = B.at(B.TODAY, "20:20")
        let unnamed = B.checkin("evening", ["kind": "times", "count": 1], trackers: B.u(B.mood))
        #expect(summary(unnamed, at: now)?.name == "Your check-in")
        let mood = B.checkin("mood", ["kind": "random", "count": 1], name: "Mood", trackers: B.u(B.mood))
        #expect(summary(mood, ["mood": B.window("10:00", "20:00")], at: B.at(B.TODAY, "19:59"))?.text == "One is waiting")
        #expect(summary(B.checkin("evening", ["kind": "times", "count": 1], name: "Evening"), at: now) == nil, "nothing to ask")
        #expect(NextCheckin.summary(CheckinsValue(raw: [:]), devices: nil, records: [], trackers: B.TRACKERS, health: [:], entriesByTracker: [:],
                                    now: now, cal: B.london) == nil)
    }

    /// Put off within it, a tracker is still to go; finished, there is nothing
    /// to start until tomorrow's.
    @Test func whatIsLeft() {
        let now = B.at(B.TODAY, "20:40")
        #expect(summary(at: now, later: { id, date in id == "evening" && date == B.TODAY ? [B.mood.uri] : [] })?.toGo == 3)
        #expect(summary(at: now, records: B.tonight([.string(B.mood.uri)]))?.text == "2 to go")
        #expect(summary(at: now, records: B.tonight([.string(B.mood.uri)], finish: "20:35"))?.text == "Next at 20:30")
    }

    @Test func whatReadsAsDue() {
        let now = B.at(B.TODAY, "20:20")
        func next(_ at: Date?, _ state: OccurrenceState = .upcoming) -> SlotState? {
            var slot = B.model.occurrencesFor(Self.asked, device: B.devE, day: B.TODAY)[0]
            slot.at = at
            slot.date = at.map(B.model.dayKey) ?? slot.date
            return SlotState(slot: slot, opensAt: nil, closesAt: now, state: state)
        }
        #expect(B.model.dueSoon(Self.asked, next(B.at(B.TODAY, "20:30")), now: now))
        #expect(B.model.dueSoon(Self.asked, next(B.at(B.TODAY, "21:20")), now: now))
        #expect(!B.model.dueSoon(Self.asked, next(B.at(B.TODAY, "21:21")), now: now))
        #expect(!B.model.dueSoon(B.moodLive, next(B.at(B.TODAY, "20:30")), now: now), "a random moment never does")
        #expect(!B.model.dueSoon(Self.asked, next(B.at(B.MONDAY, "07:00")), now: now))
        #expect(!B.model.dueSoon(Self.asked, next(B.at(B.TODAY, "20:30"), .waiting), now: now))
        #expect(!B.model.dueSoon(Self.asked, next(nil), now: now))
        #expect(!B.model.dueSoon(Self.asked, nil, now: now))
        #expect(B.model.dueSoon(Self.asked, next(B.at(B.TODAY, "20:10")), now: now), "already past, and still upcoming")
        #expect(!B.model.dueSoon(Self.asked, next(B.at(B.MONDAY, "00:10")), now: B.at(B.TODAY, "23:50")), "tomorrow's, twenty minutes away")
    }
}
