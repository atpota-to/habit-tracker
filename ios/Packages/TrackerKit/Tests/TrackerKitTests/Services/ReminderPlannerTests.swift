// LocalReminderPlanner: which reminders this device schedules, a week ahead
// (docs/ios/port/03-services.md §2.9, §3.9; 00 §9 C-11, C-12; vectors §5.14).
// The maths underneath is the check-in model's, held to the server's in
// `PushScheduleParityTests`. Europe/London, from Sunday 18 October 2026,
// 20:20 (19:20Z), over the week the clocks go back.

import Foundation
import Testing
@testable import TrackerKit

@Suite struct ReminderPlannerTests {
    typealias B = CheckinBench
    static let now = JSEpoch.ms(CheckinBench.NOW)
    static let evening = PushScheduleParityTests.london

    static func plan(_ schedules: [ReminderSchedule], horizonDays: Int = 7, limit: Int = 60, now: Int = now,
                     finished: Set<String> = []) -> [PlannedReminder] {
        LocalReminderPlanner(horizonDays: horizonDays, limit: limit, cal: B.london).plan(schedules, now: now) { finished.contains($0) }
    }

    static func iso(_ r: PlannedReminder?) -> String? { r.map { ISOTime.string(JSEpoch.date(ms: $0.fireAt)) } }

    // MARK: The seeds §5.14 names

    @Test func seedsAndDraws() {
        #expect(CheckinPRNG.seed(id: "mood-sample", date: "2026-10-12") == 4_209_292_753)
        #expect(CheckinPRNG.seed(id: "evening", date: "2026-10-18") == 534_634_567)
        var r = CheckinPRNG.LCG(seed: 4_209_292_753)
        #expect([r.next(), r.next(), r.next()] == [0.8589852442964911, 0.6498305897694081, 0.4985038968734443])
        #expect(CheckinModel.randomMinutes(id: "mood-sample", date: "2026-10-12", count: 3, window: nil) == [723, 899, 1089])
        #expect(CheckinModel.randomMinutes(id: "night", date: "2026-06-10", count: 3, window: CheckinWindow(from: "22:00", to: "02:00"))
            == [1358, 1419, 1541])
        let mood = ReminderSchedule(checkinId: "mood-sample", name: "Mood", kind: "random", count: 3, days: [1, 2, 3, 4, 5],
                                    window: CheckinWindow(from: "10:00", to: "20:00"), timezone: "Europe/London")
        #expect(LocalReminderPlanner.moments(mood, day: "2026-10-12").map { "\($0.date) \($0.n) \(ISOTime.string(JSEpoch.date(ms: $0.at)))" } == [
            "2026-10-12 1 2026-10-12T11:03:00.000Z", "2026-10-12 2 2026-10-12T13:59:00.000Z", "2026-10-12 3 2026-10-12T17:09:00.000Z",
        ])
        #expect(LocalReminderPlanner.moments(mood, day: "2026-10-18").isEmpty)
    }

    @Test func localDaysAndOffsets() {
        let late = JSDate.parse("2026-10-18T23:30:00Z", cal: B.london)!
        #expect(B.model.dayKey(late) == "2026-10-19")
        #expect(CheckinModel(cal: JSCalendar(timeZone: TimeZone(identifier: "America/New_York")!)).dayKey(late) == "2026-10-18")
        let howe = JSCalendar(timeZone: TimeZone(identifier: "Australia/Lord_Howe")!)
        #expect(howe.offsetMs(atUTC: PushScheduleParityTests.ms("2026-07-01T12:00:00Z")) == 37_800_000)
        #expect(howe.offsetMs(atUTC: PushScheduleParityTests.ms("2026-12-01T12:00:00Z")) == 39_600_000)
        for zone in ["Mars/Olympus", ""] {
            var s = Self.evening
            s.timezone = zone
            #expect(Self.plan([s]).isEmpty, "\(zone)")
        }
    }

    // MARK: The week

    @Test func aWeekOfEvenings() {
        let week = Self.plan([Self.evening])
        #expect(week.count == 14)
        #expect(week.first?.identifier == "checkin.evening.2026-10-18.2" && Self.iso(week.first) == "2026-10-18T19:30:00.000Z")
        #expect(week[1].identifier == "checkin.evening.2026-10-19.1" && Self.iso(week[1]) == "2026-10-19T06:00:00.000Z")
        // After the clocks go back.
        #expect(week.last?.identifier == "checkin.evening.2026-10-25.1" && Self.iso(week.last) == "2026-10-25T07:00:00.000Z")
        #expect(week.map(\.fireAt) == week.map(\.fireAt).sorted() && Set(week.map(\.identifier)).count == 14)
        #expect(week[1].checkinId == "evening" && week[1].date == "2026-10-19" && week[1].n == 1)
    }

    /// Strictly after now, and strictly inside the horizon.
    @Test func theEdges() {
        let first = JSEpoch.ms(B.at(B.TODAY, "20:30"))
        #expect(Self.plan([Self.evening], now: first).first?.identifier == "checkin.evening.2026-10-19.1")
        #expect(Self.plan([Self.evening], now: first - 1).first?.fireAt == first)
        let day = 86_400_000
        #expect(Self.plan([Self.evening], horizonDays: 1, now: first - day).count == 1, "the morning only")
        #expect(Self.plan([Self.evening], horizonDays: 1, now: first - day + 1).count == 2)
    }

    @Test func pauses() {
        var s = Self.evening
        s.pausedUntil = "2026-10-20T00:00:00.000Z"
        let week = Self.plan([s])
        #expect(week.count == 11 && week.first?.identifier == "checkin.evening.2026-10-20.1")
        s.pausedUntil = "2026-10-01T00:00:00.000Z"
        #expect(Self.plan([s]).count == 14)
        s.paused = true
        #expect(Self.plan([s]).isEmpty)
    }

    @Test func aFinishedOneIsNotReminded() {
        let all = Self.plan([Self.evening])
        let left = Self.plan([Self.evening], finished: ["evening-2026-10-18-2", "morning-2026-10-19-1"])
        #expect(left == Array(all.dropFirst()))
    }

    @Test func theEarliestAcrossSchedules() {
        let mood = ReminderSchedule(checkinId: "mood-sample", name: "Mood", kind: "random", count: 3,
                                    window: CheckinWindow(from: "10:00", to: "20:00"), timezone: "Europe/London")
        let all = Self.plan([mood, Self.evening])
        #expect(all.count == 35 && all.map(\.fireAt) == all.map(\.fireAt).sorted())
        #expect(Self.plan([mood, Self.evening], limit: 5) == Array(all.prefix(5)))
        #expect(Self.plan([mood, Self.evening], limit: 0).isEmpty && Self.plan([]).isEmpty)
        // Two at one instant go by identifier, whatever order they came in.
        var other = Self.evening
        other.checkinId = "a"
        #expect(Self.plan([Self.evening, other], limit: 2).map(\.checkinId) == ["a", "evening"])
        #expect(Self.plan([other, Self.evening], limit: 2).map(\.checkinId) == ["a", "evening"])
        var many = mood
        many.count = 24
        #expect(Self.plan([many, Self.evening]).count == 60)
    }

    /// `check-reminders.mjs`' five cases over 21 days, as the server draws
    /// them (Node), from the schedule the setup screen builds.
    @Test(arguments: [
        (0, "f95b69634cc76ac267f95ae401d0657b2632988f42f42b9e6235efebe6c55794"),
        (1, "0a29e60770069cf50eeb61370151b27e9ba60dc3de7e15c33545b44bb8272e33"),
        (2, "d3beb34dd485e2abdb907feb61be0e15a6f58849b8c3182268b79665492f204c"),
        (3, "2a0661bb2c089a8d0c415833dce2d7117059b2565fda749ec5a937d360e4dbae"),
        (4, "8a681b5b6b17e595166c35a3eb0d1057f0989fdb02ceb49274a73c8002229251"),
    ])
    func theFiveCases(_ i: Int, _ want: String) throws {
        let cases: [(CheckinDef, CheckinDevice)] = [
            (RemindersTests.EVENING, B.times("20:30")),
            (B.checkin("evening", ["kind": "times", "count": 2, "days": [6, 7]]), B.times("07:00", "20:30", "23:00")),
            (RemindersTests.MOOD, CheckinDevice()),
            (RemindersTests.MOOD, B.window("22:00", "02:00")),
            (B.checkin("mood-sample", ["kind": "random", "count": 24]), B.window("06:00", "23:30")),
        ]
        let (checkin, device) = cases[i]
        let s = try #require(Reminders.schedule(checkin, device: device, timezone: "Europe/London", pausedUntil: nil))
        let lines = (0 ..< 21).map { PushScheduleParityTests.line(LocalReminderPlanner.moments(s, day: B.model.addDays("2026-10-12", Double($0))!)) }
        #expect(PushScheduleParityTests.hash(lines) == want)
    }
}
