// The server's reminder schedule, `backend/lib/push-schedule.js`, through the
// names C-11 gives it here (docs/ios/port/04-utils-core.md §2.3, §5.7
// "Backend twin"; vectors from `backend/scripts/check-push.mjs`): the seeds
// and draws are `CheckinPRNG`'s and `CheckinModel`'s, the moments
// `LocalReminderPlanner`'s, the words `Reminders`'. The bench compares the
// server with the app moment by moment; here each zone's moments are hashed,
// and the hashes are Node 22's from the server's own module.
//
// The bench's groups on what only a server does (a re-send, a fresher record,
// input checks, subscriptions, VAPID) have no twin on this device.

import Foundation
import Testing
@testable import TrackerKit

@Suite struct PushScheduleParityTests {
    typealias B = CheckinBench

    static func hash(_ lines: [String]) -> String {
        SHA256.hash(Array(lines.joined(separator: "\n").utf8)).map { String($0 >> 4, radix: 16) + String($0 & 15, radix: 16) }.joined()
    }

    static func line(_ moments: [LocalReminderPlanner.Moment]) -> String {
        moments.map { "\($0.date)/\($0.n)/\($0.at)" }.joined(separator: " ")
    }

    static func ms(_ iso: String) -> Int { JSEpoch.ms(JSDate.parse(iso, cal: CheckinBench.london)!) }

    static let ids = ["evening", "morning", "mood-sample", "a", "3mx72wnal22k2", "weigh-in-2"]
    static let windows: [CheckinWindow?] = [
        nil, .init(from: "10:00", to: "20:00"), .init(from: "07:15", to: "07:45"), .init(from: "22:00", to: "02:00"),
        .init(from: "23:30", to: "23:00"), .init(from: "00:00", to: "23:59"), .init(from: "12:00", to: "12:00"),
        .init(from: "nope", to: "20:00"),
    ]
    static let london = ReminderSchedule(checkinId: "evening", name: "Evening", kind: "times", count: 2, times: ["07:00", "20:30"],
                                         timezone: "Europe/London")
    static let night = ReminderSchedule(checkinId: "night", name: "Night", kind: "random", count: 3,
                                        window: CheckinWindow(from: "22:00", to: "02:00"), timezone: "Europe/Berlin")

    // MARK: Seeds and draws

    @Test func drawsAsTheServerDoes() {
        var day = "2026-01-01"
        var lines: [String] = []
        for i in 0 ..< 400 {
            let id = Self.ids[i % 6]
            let seed = CheckinPRNG.seed(id: id, date: day)
            var r = CheckinPRNG.LCG(seed: seed)
            let three = (0 ..< 3).map { _ in String(Int(r.next() * 1e9)) }.joined(separator: ",")
            lines.append("\(id) \(day) \(seed) \(three)")
            for w in Self.windows {
                for count in [1, 2, 3, 5, 24, 0, 30] {
                    lines.append(CheckinModel.randomMinutes(id: id, date: day, count: count, window: w).map(String.init).joined(separator: ","))
                }
            }
            day = B.model.addDays(day, 1)!
        }
        #expect(lines.count == 22800)
        #expect(Self.hash(lines) == "0fd549c4c9bcc22cdae45d3f92213ec5cff74727a134676ac560ec562a773609")
    }

    // MARK: Moments, zone by zone

    static let days = [
        "2026-03-07", "2026-03-08", "2026-03-09", "2026-03-28", "2026-03-29", "2026-03-30",
        "2026-04-04", "2026-04-05", "2026-04-06", "2026-10-03", "2026-10-04", "2026-10-05",
        "2026-10-17", "2026-10-18", "2026-10-19", "2026-10-24", "2026-10-25", "2026-10-26",
        "2026-10-31", "2026-11-01", "2026-11-02", "2026-12-31", "2027-01-01", "2028-02-29",
    ]
    static let timesSets = [
        ["20:30"], ["07:00", "20:30"], ["02:30", "01:30", "03:30", "00:00"], ["23:59", "00:01", "12:00"],
        ["02:00", "02:15", "02:45"], ["24:00", "bad", "9:05"],
    ]

    /// The days around 2026's clock changes, 42 schedules a day.
    @Test(arguments: [
        ("Europe/London", "d648959f56053da5a72671fae502a56f11e06491df8fbdcfcf5ea942dd8f788d"),
        ("America/New_York", "26a748d71bb16bac8e9f2caa3645eb1d8d367216c88b2a35ade9ec95ec0a482c"),
        ("America/Los_Angeles", "391a2592eedaa57a57c77d08caa92d9d13e928cdc9a72fe857343fd85f779ad0"),
        ("Europe/Berlin", "675199b88696a089afb605dbce5a3d202ca97412120dd25b6c8b7c84d560a31e"),
        ("Australia/Sydney", "4ebb19c4f09724a85187ff68d7e6f7d8d61662029e17a6d4e5257b42e7c2e2a5"),
        ("Australia/Lord_Howe", "7da3c380dfa36c5c61c2f9fedd553963804ddd885d836ec4c11a04b6a01bf5db"),
        ("Asia/Kolkata", "0bc7a909ff82d4a112d81f68c3e6bd948bafe44173484a46e474417107469ad1"),
        ("Asia/Kathmandu", "a9f6e28198fef3e5daa99250b0573466a5af20bbf2a1f6df4b4d2a75b162dab1"),
        ("Pacific/Chatham", "4b229396a90de4cf8c62fab2bd86e649765446d2ff4d12b731192488e57184fe"),
        ("America/Sao_Paulo", "6e5a6f403a9fda5c8fe1575e10682ffe209800eb1379f6d80a6b40701adb90db"),
        ("UTC", "08758a2f9c6d1e52dca3bbac89d424c1851a9d8ac70844475eedc4a6bba74d7e"),
        ("Pacific/Apia", "0f9041eefea70881837a2d4e80d269c4b08bfd0d91aa7877ac16f962bbe961f0"),
    ])
    func moments(_ zone: String, _ want: String) {
        let model = CheckinModel(cal: JSCalendar(timeZone: TimeZone(identifier: zone)!))
        var lines: [String] = []
        /// The planner's moments, which must be the check-in screens' too.
        func add(_ s: ReminderSchedule, _ day: String) {
            let got = Self.line(LocalReminderPlanner.moments(s, day: day))
            let c = B.checkin(s.checkinId, ["kind": .string(s.kind), "count": .int(s.count), "days": s.days.json])
            let app = model.occurrencesFor(c, device: CheckinDevice(times: s.times, window: s.window), day: day)
                .compactMap { slot in slot.at.map { "\(slot.date!)/\(slot.n!)/\(JSEpoch.ms($0))" } }.joined(separator: " ")
            #expect(got == app, "\(zone) \(day) \(s)")
            lines.append(got)
        }
        for day in Self.days {
            for (i, times) in Self.timesSets.enumerated() {
                for count in [1, 2, 4] {
                    add(ReminderSchedule(checkinId: "evening", name: "", kind: "times", count: count, days: i % 2 == 1 ? [1, 2, 3, 4, 5] : [],
                                         times: times, timezone: zone), day)
                }
            }
            for w in Self.windows {
                for count in [1, 3, 7] {
                    add(ReminderSchedule(checkinId: "mood-sample", name: "", kind: "random", count: count, window: w, timezone: zone), day)
                }
            }
        }
        #expect(lines.count == 24 * 42 && Self.hash(lines) == want)
    }

    /// `zonedInstant`, through the model: a wall time in a gap lands past it,
    /// a repeated one is the earlier instant.
    @Test func wallTimes() {
        func at(_ day: String, _ minutes: Int, _ zone: String) -> String? {
            CheckinModel(cal: JSCalendar(timeZone: TimeZone(identifier: zone)!)).atClock(day, minutes: Double(minutes)).map(ISOTime.string)
        }
        #expect(at("2026-10-18", 1230, "Europe/London") == "2026-10-18T19:30:00.000Z")
        #expect(at("2026-10-26", 1230, "Europe/London") == "2026-10-26T20:30:00.000Z")
        #expect(at("2026-03-08", 150, "America/New_York") == "2026-03-08T07:30:00.000Z")
        #expect(at("2026-11-01", 90, "America/New_York") == "2026-11-01T05:30:00.000Z")
        #expect(at("2026-10-25", 90, "Europe/London") == "2026-10-25T00:30:00.000Z")
        #expect(at("2026-03-29", 90, "Europe/London") == "2026-03-29T01:30:00.000Z")
        #expect(at("2026-10-18", 480, "Asia/Kolkata") == "2026-10-18T02:30:00.000Z")
        #expect(at("2026-10-18", 480, "Asia/Kathmandu") == "2026-10-18T02:15:00.000Z")
        #expect(at("2026-10-18", 1500, "Europe/London") == "2026-10-19T00:00:00.000Z")
        #expect(at("2026-02-30", 600, "UTC") == nil)
    }

    // MARK: The next moment

    @Test func theNextMoment() throws {
        func next(_ s: ReminderSchedule, _ after: Int) -> String? {
            LocalReminderPlanner.nextMoment(s, after: after).map { "\($0.date) \($0.n) \(ISOTime.string(JSEpoch.date(ms: $0.at)))" }
        }
        let tonight = Self.ms("2026-10-18T19:30:00Z")
        #expect(next(Self.london, Self.ms("2026-10-18T19:20:00Z")) == "2026-10-18 2 2026-10-18T19:30:00.000Z")
        #expect(next(Self.london, tonight) == "2026-10-19 1 2026-10-19T06:00:00.000Z")
        #expect(next(Self.london, tonight - 1) == "2026-10-18 2 2026-10-18T19:30:00.000Z")
        #expect(next(Self.london, Self.ms("2026-10-25T08:00:00Z")) == "2026-10-25 2 2026-10-25T20:30:00.000Z")
        var one = Self.london
        (one.times, one.count) = (["20:30"], 1)
        #expect(next(one, tonight) == "2026-10-19 1 2026-10-19T19:30:00.000Z")
        var weekdays = Self.london
        (weekdays.times, weekdays.count, weekdays.days) = (["07:00"], 1, [1, 2, 3, 4, 5])
        #expect(next(weekdays, Self.ms("2026-10-23T07:00:00Z")) == "2026-10-26 1 2026-10-26T07:00:00.000Z")
        weekdays.days = [7]
        #expect(next(weekdays, Self.ms("2026-10-19T12:00:00Z"))?.hasPrefix("2026-10-25 1") == true)
        var none = Self.london
        none.times = []
        #expect(next(none, tonight) == nil)
        (none.times, none.kind) = (["20:30"], "count")
        #expect(next(none, tonight) == nil)
        (none.kind, none.timezone) = ("times", "Nowhere/Land")
        #expect(next(none, tonight) == nil)
    }

    @Test func aWindowPastMidnight() {
        #expect(Self.line(LocalReminderPlanner.moments(Self.night, day: "2026-06-10"))
            == "2026-06-10/1/1781123880000 2026-06-10/2/1781127540000 2026-06-10/3/1781134860000")
        // 00:01 in Berlin on the 11th: last night's window is still looked at.
        let next = LocalReminderPlanner.nextMoment(Self.night, after: Self.ms("2026-06-10T22:01:00Z"))
        #expect(next?.date == "2026-06-10" && next?.n == 3 && next?.at == 1_781_134_860_000)
    }

    @Test func twoHundredNightsInNewYork() throws {
        var s = Self.night
        s.timezone = "America/New_York"
        var t = Self.ms("2026-10-01T00:00:00Z")
        var lines: [String] = []
        for _ in 0 ..< 200 {
            let next = try #require(LocalReminderPlanner.nextMoment(s, after: t))
            #expect(next.at > t)
            lines.append(Self.line([next]))
            t = next.at
        }
        #expect(ISOTime.string(JSEpoch.date(ms: t)) == "2026-12-06T05:20:00.000Z")
        #expect(Self.hash(lines) == "28b03d3860e9812d2e2e2dc2400b7fa1fd26b6054e6e2ed93da44b3aec98ca83")
    }

    // MARK: Stale and paused

    @Test func staleAndPaused() {
        #expect(29 * 60 <= Reminders.staleSeconds && 31 * 60 > Reminders.staleSeconds)
        func paused(_ paused: Bool, _ until: String?) -> Bool {
            Reminders.isPausedAt(paused: paused, pausedUntil: until, at: JSEpoch.date(ms: Self.ms("2026-10-18T19:30:00Z")), cal: B.london)
        }
        #expect(paused(true, nil) && paused(false, "2026-10-20T00:00:00Z"))
        #expect(!paused(false, "2026-10-01T00:00:00Z") && !paused(false, nil) && !paused(false, "soon"))
    }

    // MARK: Words and payload

    @Test func words() {
        let titles: [(String?, String)] = [
            ("Evening", "Time for your evening check-in"), ("Evening check-in", "Time for your evening check-in"),
            ("Weekend review", "Time for your weekend review check-in"), ("AM meds", "Time for your AM meds check-in"),
            ("PT with Sam", "Time for your PT with Sam check-in"), ("Weekend Review", "Time for your weekend Review check-in"),
            ("", "Time for your check-in"), (nil, "Time for your check-in"), ("Check-in", "Time for your check-in"),
            ("  morning Checkin ", "Time for your morning check-in"),
        ]
        for (name, want) in titles { #expect(Reminders.notificationTitle(name) == want) }
    }

    @Test func thePayload() throws {
        let now = Self.ms("2026-10-18T19:20:00Z")
        let first = try #require(LocalReminderPlanner(cal: B.london).plan([Self.london], now: now) { _ in false }.first)
        #expect(first.title == "Time for your evening check-in" && first.body.isEmpty && first.threadId == "checkin-evening")
        #expect(first.userInfo == [
            "v": 1, "kind": "checkin-reminder", "title": "Time for your evening check-in", "body": "", "url": "/check-in/evening",
            "tag": "checkin-evening", "checkinId": "evening", "date": "2026-10-18", "n": 2, "at": 1_792_351_800_000,
        ])
    }
}
