import Foundation
import Testing
@testable import TrackerKit

/// 04 §5.7's backend twin (backend/lib/push-schedule.js, its bench
/// backend/scripts/check-push.mjs) and §2.5.1's parity contract: a native
/// reminder says what a web push says and fires when it fires. The
/// backend's `zonedInstant` and `nextMoment` have no Swift API: they are
/// built here from `JSCalendar.make` in the named zone and from
/// `CheckinModel.occurrencesFor`, as §2.5.1 says, and every row of
/// `js-reminders-parity.json` is held against them.
@Suite struct PushScheduleParityTests {
    typealias R = Reminders
    typealias F = JSSetupFixture

    struct Moment: Equatable, CustomStringConvertible {
        var date: String
        var n: Int
        var at: Double

        var description: String { "\(date) #\(n) \(ISOTime.string(JSTime.date(ms: at)))" }
    }

    static func cal(_ zone: String) -> JSCalendar? {
        TimeZone(identifier: zone).map { JSCalendar(timeZone: $0) }
    }

    /// zonedInstant(day, minutes, tz): `new Date(y, m0, d, 0, minutes)` in
    /// the zone; nil for no calendar day (checked with no zone, as the
    /// backend's `ymd`), or minutes below 0.
    static func zonedInstant(_ day: String, _ minutes: Int, _ zone: String) -> Double? {
        guard let cal = cal(zone), isCalendarDay(day), minutes >= 0 else { return nil }
        let b = Array(day.utf8)
        guard let y = JSTime.number(b, 0, 4), let m = JSTime.number(b, 5, 2), let d = JSTime.number(b, 8, 2) else { return nil }
        return JSTime.ms(cal.make(y, m - 1, d, 0, minutes))
    }

    /// A reminder schedule as the model's check-in and device settings.
    static func model(_ s: ReminderSchedule) -> (CheckinDef, CheckinDevice) {
        let checkin = CheckinDef(raw: ["id": .string(s.checkinId),
                                       "schedule": ["kind": .string(s.kind), "count": .int(s.count), "days": .array(s.days.map(JSONValue.int))]])
        return (checkin, CheckinDevice(times: s.times, window: s.window))
    }

    /// The app's moments of a day: `occurrencesFor(...).filter(o => o.at)`.
    static func moments(_ c: CheckinDef, _ device: CheckinDevice?, _ day: String, _ cal: JSCalendar) -> [Moment] {
        CheckinModel(cal: cal).occurrencesFor(c, device: device, day: day).compactMap { slot in
            guard let at = slot.at, let date = slot.date, let n = slot.n else { return nil }
            return Moment(date: date, n: n, at: JSTime.ms(at))
        }
    }

    /// nextMoment(schedule, afterMs): from the day before `after`'s own, ten
    /// days on, the earliest moment strictly after it; a day past the best
    /// one's (after the first) ends the look. Kinds with no moments, and a
    /// zone this device does not know, have none.
    static func nextMoment(_ s: ReminderSchedule, after: Double) -> Moment? {
        guard let cal = cal(s.timezone), R.kinds.contains(where: { $0.rawValue == s.kind }) else { return nil }
        let model = CheckinModel(cal: cal)
        let (checkin, device) = Self.model(s)
        guard let start = model.addDays(cal.dayKey(JSTime.date(ms: after)), -1) else { return nil }
        var best: Moment?
        for i in 0...9 {
            guard let day = model.addDays(start, Double(i)) else { break }
            for m in moments(checkin, device, day, cal) where m.at > after && (best == nil || m.at < (best?.at ?? .infinity)) {
                best = m
            }
            // `day > best.date`: day keys are ASCII, so bytes order them.
            if let best, i > 0, best.date.utf8.lexicographicallyPrecedes(day.utf8) { break }
        }
        return best
    }

    static func isStale(_ at: Double, _ now: Double) -> Bool {
        now - at > R.staleSeconds * 1000
    }

    // MARK: - 04 §5.7, the backend twin's table

    @Test func theNotificationsWords() {
        #expect(R.notificationTitle("Evening") == "Time for your evening check-in")
        #expect(R.notificationTitle("Evening check-in") == "Time for your evening check-in")
        #expect(R.notificationTitle("Weekend review") == "Time for your weekend review check-in")
        #expect(R.notificationTitle("AM meds") == "Time for your AM meds check-in")
        #expect(R.notificationTitle("PT with Sam") == "Time for your PT with Sam check-in")
        #expect(R.notificationTitle("Weekend Review") == "Time for your weekend Review check-in")
        #expect(R.notificationTitle("") == "Time for your check-in")
        #expect(R.notificationTitle(nil) == "Time for your check-in")
        #expect(R.notificationTitle("Check-in") == "Time for your check-in")
        #expect(R.notificationTitle("  morning Checkin ") == "Time for your morning check-in")
    }

    /// reminderPayload({ checkinId 'evening', name 'Evening' }, { date, n 1, at 123 }):
    /// the native request carries the same title, page and thread.
    @Test func thePayload() {
        #expect(R.notificationTitle("Evening") == "Time for your evening check-in")
        #expect(R.deepLink("evening") == "/check-in/evening")
        #expect(R.notificationThread("evening") == "checkin-evening")
        #expect(R.deepLink("a b/é") == "/check-in/a%20b%2F%C3%A9")
    }

    @Test func zonedInstants() {
        #expect(Self.zonedInstant("2026-10-18", 1500, "Europe/London") == JSTime.ms(instant("2026-10-19T00:00:00.000Z")))
        #expect(Self.zonedInstant("2026-03-29", 90, "Europe/London") == JSTime.ms(instant("2026-03-29T01:30:00.000Z")))
        #expect(Self.zonedInstant("2026-10-25", 90, "Europe/London") == JSTime.ms(instant("2026-10-25T00:30:00.000Z")))
        #expect(Self.zonedInstant("2026-02-30", 600, "UTC") == nil)
    }

    @Test func theNextMoment() throws {
        let evening = ReminderSchedule(checkinId: "evening", name: "Evening", kind: "times", count: 1, days: [], times: ["20:30"], window: nil,
                                       timezone: "Europe/London", paused: false, pausedUntil: nil)
        let a = try #require(Self.nextMoment(evening, after: JSTime.ms(instant("2026-10-18T19:20:00Z"))))
        #expect(a == Moment(date: "2026-10-18", n: 1, at: JSTime.ms(instant("2026-10-18T19:30:00.000Z"))))
        let b = try #require(Self.nextMoment(evening, after: a.at))
        #expect(b.date == "2026-10-19" && b.n == 1 && b.at == JSTime.ms(instant("2026-10-19T19:30:00.000Z")))
        #expect(Self.nextMoment(evening, after: a.at - 1) == a)
        var none = evening
        none.times = []
        #expect(Self.nextMoment(none, after: a.at) == nil)
        var count = evening
        count.kind = "count"
        #expect(Self.nextMoment(count, after: a.at) == nil)
        var nowhere = evening
        nowhere.timezone = "Nowhere/Land"
        #expect(Self.nextMoment(nowhere, after: a.at) == nil)
    }

    @Test func staleAndPaused() {
        let at = JSTime.ms(instant("2026-10-18T19:30:00Z"))
        #expect(!Self.isStale(at, at + 29 * 60000))
        #expect(Self.isStale(at, at + 31 * 60000))
        let london = JSSetupFixture.london
        let oct18 = instant("2026-10-18T19:30:00Z")
        #expect(R.isPausedAt(paused: true, pausedUntil: nil, at: oct18, cal: london))
        #expect(R.isPausedAt(paused: false, pausedUntil: "2026-10-20T00:00:00Z", at: oct18, cal: london))
        #expect(!R.isPausedAt(paused: false, pausedUntil: "2026-10-01T00:00:00Z", at: oct18, cal: london))
    }

    /// check-reminders: the five cases, 21 days from Monday 12 October, in
    /// London. The app's moments are the backend's, date, n and instant.
    @Test func theBenchsFiveCasesHaveTheBackendsMoments() throws {
        let root = try F.load("js-reminders-parity")
        var rows = Mismatches()
        try Self.compare(try F.F.rows(root["bench"]), &rows)
        #expect(rows.checked >= 5 * 21 * 2)
        rows.report("bench moments")
    }

    /// Where the web app and its server already part, kept as the JS has
    /// it: a device window that ends at `24:00`. checkin.js draws the app's
    /// moments up to midnight (`parseClock('24:00')` is 1440), while
    /// reminders.js's `cleanClock` refuses `24:00`, so the schedule a web
    /// device sends carries the default window (values from Node, London).
    @Test func aWindowEndingAt2400IsWhereTheJSParts() throws {
        let late = CheckinDef(raw: ["id": "late", "name": "Late", "trackers": [], "schedule": ["kind": "random", "count": 2]])
        let device = CheckinDevice(window: CheckinWindow(from: "22:00", to: "24:00"))
        let london = JSSetupFixture.london
        #expect(Self.moments(late, device, "2026-10-18", london)
            == [Moment(date: "2026-10-18", n: 1, at: JSTime.ms(instant("2026-10-18T21:15:00.000Z"))),
                Moment(date: "2026-10-18", n: 2, at: JSTime.ms(instant("2026-10-18T22:43:00.000Z")))])
        let sent = try #require(R.schedule(late, device: device, timezone: "Europe/London"))
        #expect(sent.window == CheckinWindow(from: "10:00", to: "20:00"))
        let (def, settings) = Self.model(sent)
        #expect(Self.moments(def, settings, "2026-10-18", london)
            == [Moment(date: "2026-10-18", n: 1, at: JSTime.ms(instant("2026-10-18T10:16:00.000Z"))),
                Moment(date: "2026-10-18", n: 2, at: JSTime.ms(instant("2026-10-18T17:36:00.000Z")))])
    }

    // MARK: - Every row of js-reminders-parity.json

    @Test func theMomentsInNineZonesAreTheBackends() throws {
        let root = try F.load("js-reminders-parity")
        var rows = Mismatches()
        try Self.compare(try F.F.rows(root["moments"]), &rows)
        F.note("parity moments", rows)
        rows.report("moments")
    }

    /// Each row: the schedule Swift would send is the JS's, and the moments
    /// the app shows (from the check-in, and from the schedule) are the
    /// backend's.
    static func compare(_ cases: [JSONObject], _ rows: inout Mismatches) throws {
        for o in cases {
            let zone = try F.F.string(o["zone"])
            let cal = try #require(Self.cal(zone))
            let checkin = try #require(F.checkin(o["checkin"]))
            let device = F.device(o["device"])
            let sent = R.schedule(checkin, device: device, timezone: zone)
            rows.checkJSON(F.json(sent), o["schedule"], "schedule \(zone) \(checkin.id ?? "")")
            guard let sent else { continue }
            let (def, settings) = Self.model(sent)
            for day in try F.F.lists(o["days"]) {
                let date = try F.F.string(day[0])
                let want = try F.F.rows(day[1]).map { m in
                    Moment(date: try F.F.string(m["date"]), n: try F.F.int(m["n"]), at: try F.F.number(m["at"]))
                }
                rows.check(Self.moments(checkin, device, date, cal), want, "\(zone) \(checkin.id ?? "") \(date)")
                rows.check(Self.moments(def, settings, date, cal), want, "\(zone) \(checkin.id ?? "") \(date) from the schedule")
            }
        }
    }

    @Test func zonedInstantsNextMomentsAndStalenessAreTheBackends() throws {
        let root = try F.load("js-reminders-parity")
        var rows = Mismatches()
        for row in try F.F.lists(root["instants"]) {
            let got = Self.zonedInstant(try F.F.string(row[1]), try F.F.int(row[2]), try F.F.string(row[0]))
            rows.check(got, row[3].doubleValue, "zonedInstant \(row)")
        }
        for row in try F.F.lists(root["next"]) {
            let o = try F.F.object(row[0])
            let window = o["window"]?.objectValue.map { CheckinWindow(from: $0["from"]?.stringValue, to: $0["to"]?.stringValue) }
            let s = ReminderSchedule(checkinId: try F.F.string(o["checkinId"]), name: try F.F.string(o["name"]), kind: try F.F.string(o["kind"]),
                                     count: try F.F.int(o["count"]), days: try F.F.list(o["days"]).map { try F.F.int($0) },
                                     times: try F.strings(o["times"]), window: window, timezone: try F.F.string(o["timezone"]),
                                     paused: false, pausedUntil: nil)
            let want = try row[2].objectValue.map { m in
                Moment(date: try F.F.string(m["date"]), n: try F.F.int(m["n"]), at: try F.F.number(m["at"]))
            }
            rows.check(Self.nextMoment(s, after: try F.F.number(row[1])), want, "nextMoment \(s.checkinId) \(s.timezone) after \(row[1])")
        }
        for row in try F.F.lists(root["stale"]) {
            rows.check(Self.isStale(try F.F.number(row[0]), try F.F.number(row[1])), try F.F.bool(row[2]), "isStale \(row)")
        }
        F.note("parity instants", rows)
        rows.report("instants, next moments, staleness")
    }
}

/// An ISO instant the test writes, read as `Date.parse` reads one.
private func instant(_ text: String) -> Date {
    JSDate.parse(text, cal: JSSetupFixture.london) ?? Date(timeIntervalSince1970: .nan)
}
