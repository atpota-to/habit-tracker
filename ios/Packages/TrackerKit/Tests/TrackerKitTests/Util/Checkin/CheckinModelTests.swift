import Foundation
import Testing
@testable import TrackerKit

/// `CheckinModel` and the queue against utils/checkin.js: 04 §5.2's
/// vectors, which are check-checkin's own groups, then every row of
/// `js-checkin-model.json`, `js-checkin-states.json`, the states of
/// `js-checkin-santiago.json` and `js-checkin-queue.json`. The streak is
/// CheckinStreakTests.
@Suite struct CheckinModelTests {
    typealias B = CheckinBench
    let m = CheckinBench.model
    let today = CheckinBench.today
    let monday = CheckinBench.monday

    func st(_ c: CheckinDef, _ dev: CheckinDevice?, _ recs: [OccurrenceRecord], _ day: String, _ when: Date,
            _ opts: CheckinOptions = .init()) -> [SlotState] {
        m.occurrenceStates(c, device: dev, records: recs, day: day, now: when, opts: opts)
    }

    func at(_ day: String, _ hm: String) -> Date {
        B.at(day, hm)
    }

    func iso(_ date: Date?) -> String? {
        date.map(ISOTime.string)
    }

    // MARK: constants

    @Test func theConstantsAreTheWebs() {
        #expect(CheckinModel.scheduleKinds == [.anytime, .times, .random, .count])
        #expect(OccurrenceState.allCases.map(\.rawValue) == ["upcoming", "due", "waiting", "open", "in-progress", "done", "missed", "paused"])
        #expect(CheckinModel.catchUpUntil == "12:00")
        #expect(CheckinModel.defaultRandomWindow == CheckinWindow(from: "10:00", to: "20:00"))
        #expect(CheckinModel.secondsPerCard * 6 == 120)
        #expect(CheckinModel.startedGraceMinutes == 60 && CheckinModel.maxCount == 24 && CheckinModel.maxN == 99)
        #expect(CheckinModel.deviceOnlyKeys == ["times", "window", "remind", "reminders", "later"])
        // RANK: in-progress 0, due 1, waiting 2, catchUp 3, upcoming 4, open 5, none 6.
        #expect(OccurrenceState.allCases.map(\.rank) == [4, 1, 2, 5, 0, nil, nil, nil])
        #expect(CheckinModel.catchUpRank == 3 && CheckinModel.noRank == 6)
    }

    // MARK: rkeys

    @Test func occurrenceKeys() {
        #expect(occurrenceRkey(checkinId: "evening", date: "2026-10-18", n: 1) == "evening-2026-10-18-1")
        #expect(occurrenceRkey(checkinId: "weekend-review", date: "2026-10-17", n: 12) == "weekend-review-2026-10-17-12")
        func parsed(_ s: String?) -> String? {
            CheckinModel.parseOccurrenceRkey(s).map { "\($0.id)|\($0.date)|\($0.n)" }
        }
        #expect(parsed("evening-2026-10-18-1") == "evening|2026-10-18|1")
        #expect(parsed("weekend-review-2026-10-17-12") == "weekend-review|2026-10-17|12")
        #expect(parsed("a-2026-10-18-2026-10-18-1") == "a-2026-10-18|2026-10-18|1")
        #expect(parsed("x-1-2026-01-01-9") == "x-1|2026-01-01|9")
        #expect(parsed("abc--2026-10-18-3") == "abc-|2026-10-18|3")
        #expect(parsed("3kp2abcdefghi-2026-10-18-99") == "3kp2abcdefghi|2026-10-18|99")
        let long = String(repeating: "a", count: 31) + "z"
        let longest = occurrenceRkey(checkinId: long, date: "2026-10-18", n: 99)
        #expect(longest?.count == 46)
        #expect(parsed(longest) == "\(long)|2026-10-18|99")

        // The builder never makes a broken rkey.
        for id in [String(repeating: "a", count: 33), "Evening", "-evening", "my_id", ""] {
            #expect(occurrenceRkey(checkinId: id, date: "2026-10-18", n: 1) == nil, "\(id)")
        }
        #expect(occurrenceRkey(checkinId: "evening", date: "2026-02-30", n: 1) == nil)
        #expect(occurrenceRkey(checkinId: "evening", date: "2026-1-5", n: 1) == nil)
        #expect(occurrenceRkey(checkinId: "evening", date: "2026-10-18", n: 0) == nil)
        #expect(occurrenceRkey(checkinId: "evening", date: "2026-10-18", n: 100) == nil)
        // The parser never invents one. (A fractional, a string or a missing
        // `n` or id has no Swift spelling: the types refuse it.)
        for bad in ["evening-2026-10-18-01", "evening-2026-10-18-0", "evening-2026-10-18-100", "evening-2026-10-18", "evening", "Evening-2026-10-18-1",
                    "evening-2026-02-30-1", "-2026-10-18-1", "evening-2026-10-18-1x", " evening-2026-10-18-1", ""] {
            #expect(CheckinModel.parseOccurrenceRkey(bad) == nil, "\(bad)")
        }
        #expect(CheckinModel.parseOccurrenceRkey(nil) == nil)

        // Round trips and the atproto record-key charset, over 300 combinations.
        let ids = ["morning", "evening", "mood-sample", "weigh-in", "weekend-review", "a", "0", "a-1", "x--y", "3kp2abcdefghi"]
        let dates = ["2026-01-01", "2026-02-28", "2026-10-18", "2026-12-31", "2028-02-29"]
        let charset = Set("ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789._:~-".utf8)
        for id in ids {
            for date in dates {
                for n in [1, 2, 9, 10, 42, 99] {
                    let rk = occurrenceRkey(checkinId: id, date: date, n: n)
                    #expect(parsed(rk) == "\(id)|\(date)|\(n)")
                    let ok = rk.map { (1...512).contains($0.utf8.count) && $0.utf8.allSatisfy(charset.contains) && $0 != "." && $0 != ".." } ?? false
                    #expect(ok, "\(rk ?? "nil")")
                }
            }
        }

        #expect(isValidCheckinId("evening") && isValidCheckinId("weekend-review") && isValidCheckinId(String(repeating: "a", count: 32)))
        #expect(!isValidCheckinId(String(repeating: "a", count: 33)) && !isValidCheckinId("A") && !isValidCheckinId("a b"))

        #expect(m.nextOccurrenceN([], checkinId: "review", date: today) == 1)
        let recs = [B.occ("review", today, 1), B.occ("review", today, 2, finish: nil), B.occ("review", B.back(1), 5), B.occ("other", today, 7)]
        #expect(m.nextOccurrenceN(recs, checkinId: "review", date: today) == 3)
        #expect(m.nextOccurrenceN(recs, checkinId: "review", date: B.back(1)) == 6)
        #expect(m.nextOccurrenceN(recs, checkinId: "review", date: m.dayKey(B.now)) == 3)
        #expect(m.nextOccurrenceN([B.occ("review", today, 99)], checkinId: "review", date: today) == nil)
        #expect(m.nextOccurrenceN(recs, checkinId: "review", date: "not a day") == nil)
    }

    /// Pacific/Apia has no 30 December 2011. The static parse and 00 §5's
    /// `occurrenceRkey` have no zone, so they take that day (04's Build
    /// corrections); the model's readers ask `isDay` in theirs and answer
    /// as the JS does there (Node, `TZ=Pacific/Apia`: `readOccurrence` of
    /// either spelling is null, `isDay('2011-12-30')` false).
    @Test func aDayTheZoneLeftOut() throws {
        let apia = CheckinModel(cal: JSCalendar(timeZone: try #require(TimeZone(identifier: "Pacific/Apia"))))
        #expect(CheckinModel.parseOccurrenceRkey("a-2011-12-30-1").map { "\($0.id)|\($0.date)|\($0.n)" } == "a|2011-12-30|1")
        #expect(occurrenceRkey(checkinId: "ab--c", date: "2011-12-30", n: 68) == "ab--c-2011-12-30-68")
        #expect(!apia.isDay("2011-12-30") && apia.isDay("2011-12-31") && apia.isDay("2011-12-29"))
        #expect(apia.readOccurrence(OccurrenceRecord(uri: nil, rkey: "a-2011-12-30-1", value: [:])) == nil)
        #expect(apia.readOccurrence(OccurrenceRecord(uri: nil, rkey: "x", value: ["checkin": "a", "date": "2011-12-30", "n": 1])) == nil)
        #expect(apia.readOccurrence(OccurrenceRecord(uri: nil, rkey: "a-2011-12-29-1", value: [:]))?.rkey == "a-2011-12-29-1")
    }

    // MARK: records

    @Test func storedOccurrencesRead() {
        var rec = B.occ("evening", today, 1, skipped: B.uris(B.run), entries: ["at://x/e/1"])
        rec.value["answered"] = [.string(B.water.uri), .string(B.water.uri), 5, .null]
        let o = m.readOccurrence(rec)
        #expect(o?.checkin == "evening" && o?.date == today && o?.n == 1 && o?.rkey == "evening-2026-10-18-1")
        #expect(o?.answered == [B.water.uri] && o?.skipped == [B.run.uri] && o?.entries == ["at://x/e/1"])
        #expect(o?.finished == true && o?.finishedAt == rec.value["finishedAt"]?.stringValue && o?.record == rec)
        #expect(m.readOccurrence(OccurrenceRecord(bare: rec.value))?.rkey == "evening-2026-10-18-1")
        #expect(m.readOccurrence(OccurrenceRecord(json: ["rkey": "mood-sample-2026-10-18-2", "value": ["answered": []]]))?.checkin == "mood-sample")
        #expect(m.readOccurrence(OccurrenceRecord(json: ["uri": .string("at://\(B.did)/\(B.ns).checkin/weigh-in-2026-10-14-1"), "value": [:]]))?.date == "2026-10-14")
        #expect(m.readOccurrence(OccurrenceRecord(json: ["value": ["checkin": "evening", "date": .string(today), "n": 1, "finishedAt": "garbage"]]))?.finished == false)
        #expect(m.readOccurrence(OccurrenceRecord(json: ["value": ["checkin": "evening", "date": .string(today), "n": 1, "answered": "x"]]))?.answered == [])
        let bad: [JSONValue] = [.null, 42, "x", [:], ["value": .null], ["value": ["checkin": "evening"]],
                                ["value": ["checkin": "Evening", "date": .string(today), "n": 1]], ["value": ["checkin": "evening", "date": .string(today), "n": 0]]]
        for value in bad {
            #expect(m.readOccurrence(OccurrenceRecord(json: value)) == nil, "\(value)")
        }
        #expect(m.readOccurrence(nil) == nil)
    }

    // MARK: local days

    @Test func localDays() {
        #expect(m.dayKey(B.now) == today && m.dayKey(B.monAM) == monday)
        #expect(m.dayKey(B.london.make(2026, 9, 18, 23, 59)) == today && m.dayKey(B.london.make(2026, 9, 19, 0, 0)) == monday)
        #expect(m.isDay("2028-02-29") && !m.isDay("2026-02-29") && !m.isDay("2026-13-01") && !m.isDay("2026-1-01") && !m.isDay("2026-10-18T00:00") && !m.isDay(nil))
        #expect(m.parseDay(today) == B.london.make(2026, 9, 18) && m.parseDay(B.now) == B.london.make(2026, 9, 18) && m.parseDay("x") == nil)
        #expect(m.addDays("2026-12-31", 1) == "2027-01-01" && m.addDays("2027-01-01", -1) == "2026-12-31")
        #expect(m.addDays("2026-03-01", -1) == "2026-02-28" && m.addDays("2028-03-01", -1) == "2028-02-29")
        #expect(m.addDays(today, 0) == today && m.addDays(B.now, 1) == monday && m.addDays(today, 1.7) == monday)
        #expect(m.addDays(today, 365) == "2027-10-18" && m.addDays(today, -365) == "2025-10-18")
        #expect(m.addDays("x", 1) == nil && m.addDays(today, .nan) == nil && m.addDays(today, .infinity) == nil)
        #expect(m.isoWeekday(today) == 7 && m.isoWeekday(monday) == 1 && m.isoWeekday("2026-10-14") == 3 && m.isoWeekday("x") == nil)
        #expect(m.weekStart(today) == "2026-10-12" && m.weekStart(monday) == monday && m.weekStart("2026-10-14") == "2026-10-12")
        #expect(m.weekStart("2027-01-03") == "2026-12-28" && m.weekStart("2026-03-01") == "2026-02-23")
        let wk = m.weekDays(today)
        #expect(wk == ["2026-10-12", "2026-10-13", "2026-10-14", "2026-10-15", "2026-10-16", "2026-10-17", "2026-10-18"] && m.weekDays("x").isEmpty)
        #expect([" 20:30 ", "07:00", "7:00", "00:00", "23:59", "24:00"].map(CheckinModel.parseClock) == [1230, 420, 420, 0, 1439, 1440])
        #expect(["24:01", "12:60", "7:5", ""].allSatisfy { CheckinModel.parseClock($0) == nil } && CheckinModel.parseClock(nil) == nil)
        #expect(m.hhmm(m.atClock(today, "20:30")) == "20:30" && m.atClock(today, "20:30").map(m.dayKey) == today)
        #expect(m.hhmm(m.atClock(today, minutes: 1500)) == "01:00" && m.atClock(today, minutes: 1500).map(m.dayKey) == monday)
        #expect(m.atClock("x", "10:00") == nil && m.atClock(today, "nope") == nil && m.atClock(today, minutes: -5) == nil && m.hhmm(nil) == nil)
        // 04 §5.2's pins.
        #expect(iso(m.parseDay("2026-03-29")) == "2026-03-29T00:00:00.000Z" && iso(m.parseDay("2026-10-25")) == "2026-10-24T23:00:00.000Z")
        #expect(iso(m.atClock("2026-03-29", "01:30")) == "2026-03-29T01:30:00.000Z" && iso(m.atClock("2026-10-25", "01:30")) == "2026-10-25T00:30:00.000Z")
    }

    /// check-checkin's DST group: the zone changes under the same code, and
    /// the oracle is UTC calendar maths, which has no DST.
    @Test(arguments: ["America/New_York", "Europe/London", "Australia/Sydney", "America/Santiago", "Pacific/Auckland", "Asia/Kolkata"])
    func daysHoldThroughTheClockChanges(_ zone: String) throws {
        let cal = try JSCheckinFixture.calendar(zone)
        let m = CheckinModel(cal: cal)
        let first = JSTime.day(fromCivil: 2026, 1, 1)
        func utcKey(_ i: Int) -> String {
            let c = JSTime.civil(fromDay: first + i)
            return "\(c.year)-\(JSTime.padded(c.month, 2))-\(JSTime.padded(c.day, 2))"
        }
        var transitions: [String] = []
        for i in 0..<400 {
            let k = utcKey(i)
            #expect(m.addDays("2026-01-01", Double(i)) == k && m.addDays(k, 1) == utcKey(i + 1) && m.addDays(utcKey(i + 1), -1) == k, "\(zone) \(k)")
            #expect(m.isoWeekday(k) == ((first + i + 4) % 7 + 6) % 7 + 1, "\(zone) \(k)")
            let ws = try #require(m.weekStart(k))
            let sunday = try #require(m.addDays(ws, 6))
            #expect(m.isoWeekday(ws) == 1 && !jsTextAfter(ws, k) && !jsTextAfter(k, sunday), "\(zone) \(k)")
            #expect(m.parseDay(k).map(m.dayKey) == k && m.atClock(k, "23:59").map(m.dayKey) == k, "\(zone) \(k)")
            let span = try JSTime.ms(#require(m.parseDay(utcKey(i + 1)))) - JSTime.ms(#require(m.parseDay(k)))
            if span != 86_400_000 { transitions.append(k) }
        }
        #expect(transitions.count == (zone == "Asia/Kolkata" ? 0 : 2), "\(zone): \(transitions)")
        for d in transitions {
            let next = try #require(m.addDays(d, 1))
            let noon = try #require(m.atClock(d, "12:00"))
            let count = CheckinDef(raw: ["id": "day", "trackers": [], "schedule": ["kind": "count", "count": 1]])
            let slot = try #require(m.occurrenceStates(count, device: nil, records: [], day: d, now: noon).first)
            let opens = try #require(slot.opensAt)
            let hours = (JSTime.ms(slot.closesAt) - JSTime.ms(opens)) / 3_600_000
            #expect(m.dayKey(opens) == d && m.dayKey(slot.closesAt) == next && (hours == 23 || hours == 25), "\(zone) \(d): \(hours) hours")
            let times = CheckinDef(raw: ["id": "t", "schedule": ["kind": "times"]])
            for clock in ["00:30", "01:30", "02:30", "03:30", "23:30"] {
                let at = m.occurrencesFor(times, device: CheckinDevice(times: [clock]), day: d).first?.at
                #expect(at.map(m.dayKey) == d, "\(zone) \(d) \(clock)")
            }
            let five = m.occurrencesFor(CheckinDef(raw: ["id": "t", "schedule": ["kind": "times", "count": 5]]),
                                        device: CheckinDevice(times: ["00:30", "01:30", "02:30", "03:30", "04:30"]), day: d)
            #expect(zip(five, five.dropFirst()).allSatisfy { try! JSTime.ms(#require($1.at)) >= JSTime.ms(#require($0.at)) }, "\(zone) \(d)")
            let rid = "r-" + String(zone.lowercased().unicodeScalars.filter { ("a"..."z").contains($0) })
            let draws = m.occurrencesFor(CheckinDef(raw: ["id": .string(rid), "schedule": ["kind": "random", "count": 4]]),
                                         device: CheckinDevice(window: CheckinWindow(from: "00:00", to: "06:00")), day: d)
            #expect(draws.count == 4 && draws.allSatisfy { $0.at.map(m.dayKey) == d }, "\(zone) \(d)")
            #expect(zip(draws, draws.dropFirst()).allSatisfy { try! JSTime.ms(#require($1.at)) >= JSTime.ms(#require($0.at)) }, "\(zone) \(d)")
            let ev = CheckinDef(raw: ["id": "ev", "schedule": ["kind": "times"]])
            let late = try #require(m.atClock(next, "11:59"))
            let slotEv = try #require(m.occurrenceStates(ev, device: CheckinDevice(times: ["20:30"]), records: [], day: d, now: late).first)
            #expect(slotEv.state == .due && slotEv.catchUp && m.hhmm(slotEv.closesAt) == "12:00" && m.dayKey(slotEv.closesAt) == next, "\(zone) \(d)")
            let recs = try (0..<21).map { try B.occ("ev", #require(m.addDays(d, Double($0 - 10))), 1, cal: cal) }
            #expect(m.streak(ev, records: recs, today: try #require(m.addDays(d, 10))).length == 21, "\(zone) \(d)")
            let week = try recs.filter { try m.weekStart(#require($0.value["date"]?.stringValue)) == m.weekStart(d) }.count
            let weekly = CheckinDef(raw: ["id": "ev", "schedule": ["kind": "count", "count": 7, "period": "week"]])
            #expect(m.slotProgress(weekly, device: nil, records: recs, day: d, now: noon).done == week, "\(zone) \(d)")
        }
    }

    // MARK: schedules

    @Test func schedulesReadAsTheLexiconSays() {
        func normalized(_ raw: JSONObject?) -> NormalizedSchedule {
            CheckinModel.normalizeSchedule(raw.map(CheckinSchedule.init(raw:)))
        }
        #expect(normalized(nil) == NormalizedSchedule(kind: .anytime, count: 1, period: .day, days: []))
        #expect(normalized(["kind": "hourly"]).kind == .anytime)
        #expect(normalized(["kind": "count", "count": 0]).count == 1 && normalized(["kind": "count", "count": 30]).count == 24)
        #expect(normalized(["kind": "count", "count": 2.5]).count == 1 && normalized(["kind": "count", "count": "3"]).count == 1)
        #expect(normalized(["kind": "count", "period": "month"]).period == .day && normalized(["kind": "count", "period": "week"]).period == .week)
        #expect(normalized(["kind": "times", "days": [7, 1, 1, 9, 0, "x", 3.5]]).days == [1, 7])
        let weekdays = B.checkin(["id": "w", "schedule": ["kind": "times", "days": [1, 2, 3, 4, 5]]])
        #expect(m.runsOn(weekdays, "2026-10-16") && !m.runsOn(weekdays, "2026-10-17") && !m.runsOn(weekdays, today) && m.runsOn(weekdays, monday))
        #expect(m.runsOn(B.checkin(["schedule": ["kind": "times", "days": [9]]]), "2026-10-17"))
        #expect(m.runsOn(B.checkin(["schedule": ["kind": "count", "days": [1]]]), today) && m.runsOn(B.checkin(["schedule": ["kind": "anytime", "days": [1]]]), today))
        #expect(!m.runsOn(B.evening, "x"))
        #expect(m.isPaused(B.moodSample, now: B.now) && !m.isPaused(B.evening, now: B.now))
        #expect(m.isPaused(B.evening, now: B.now, pausedUntil: "2026-10-25T00:00:00.000Z"))
        #expect(m.isPaused(B.evening, now: B.now, pausedUntil: ISOTime.string(B.london.make(2026, 9, 25))))
        #expect(!m.isPaused(B.evening, now: B.now, pausedUntil: "2026-10-01T00:00:00.000Z") && !m.isPaused(B.evening, now: B.now, pausedUntil: "garbage"))
        #expect(!m.isPaused(B.evening, now: nil, pausedUntil: "2026-10-25T00:00:00.000Z"))
    }

    // MARK: random moments

    @Test func theSeededDrawIsExact() {
        #expect(CheckinPRNG.seed(id: "mood-sample", date: "2026-10-18") == 4_041_516_563)
        #expect(CheckinPRNG.seed(id: "mood-sample", date: "2026-10-19") == 4_024_738_944)
        #expect(CheckinPRNG.seed(id: "a", date: "2026-10-18") == 4_206_221_242)
        #expect(CheckinPRNG.seed(id: "evening", date: "2026-01-01") == 543_050_783)
        #expect(CheckinPRNG.seed(id: "night", date: "2026-10-18") == 3_991_405_377)
        #expect(CheckinPRNG.seed(id: "x", date: "2026-10-18") == 743_890_927)
        #expect(CheckinPRNG.seed(id: "é", date: "2026-10-18") == 2_933_967_042)
        #expect(CheckinPRNG.seed(id: "😀", date: "2026-10-18") == 432_282_814)
        func draws(_ seed: UInt32, _ n: Int) -> [Double] {
            var lcg = CheckinPRNG.LCG(seed: seed)
            return (0..<n).map { _ in lcg.next() }
        }
        #expect(draws(12345, 5) == [0.02040268573909998, 0.01654784823767841, 0.5431557944975793, 0.6349040560889989, 0.9100295137614012])
        #expect(draws(7, 3) == [0.23878083983436227, 0.9134932646993548, 0.6124916663393378])
        #expect(draws(0, 3) == [0.23606797284446657, 0.278566908556968, 0.8195337599609047])
        // The same sequence as the preview fixture's rng: `s = (s * 1664525 + 1013904223) >>> 0`.
        var s: UInt64 = 7
        #expect(draws(7, 20) == (0..<20).map { _ in
            s = (s * 1_664_525 + 1_013_904_223) % 4_294_967_296
            return Double(s) / 4_294_967_296
        })
        let fifty = draws(12345, 50)
        #expect(fifty == draws(12345, 50) && fifty.allSatisfy { $0 >= 0 && $0 < 1 } && Set(fifty).count == 50)

        func rm(_ id: String, _ date: String, _ count: Int?, _ window: CheckinWindow?) -> [Int] {
            CheckinModel.randomMinutes(id: id, date: date, count: count, window: window)
        }
        #expect(rm("mood-sample", "2026-10-18", 3, CheckinWindow(from: "10:00", to: "20:00")) == [701, 868, 1115])
        #expect(rm("mood-sample", "2026-10-19", 3, nil) == [667, 945, 1037])
        #expect(rm("night", "2026-10-18", 3, CheckinWindow(from: "20:00", to: "02:00")) == [1237, 1400, 1509])
        #expect(rm("mood-sample", "2026-10-18", 3, CheckinWindow(json: ["start": "22:00", "end": "02:00"])) == [1360, 1427, 1526])
        #expect(rm("tight", "2026-10-18", 24, CheckinWindow(json: ["start": "10:00", "end": "10:10"]))
            == [600, 600, 600, 601, 601, 602, 602, 603, 603, 604, 604, 604, 605, 605, 605, 606, 606, 607, 607, 608, 608, 609, 609, 609])
        #expect(rm("x", "2026-10-18", 0, nil) == [769])
        #expect(rm("energy", "2026-10-18", 3, CheckinWindow(from: "10:00", to: "20:00")) == [699, 825, 1154])
        #expect(rm("mood-sample", "2026-10-18", 1, nil) == [905])
        #expect(rm("mood-sample", "2026-10-18", 5, CheckinWindow(from: "08:30", to: "21:45")) == [591, 723, 919, 1108, 1198])
        #expect(rm("a", "2026-10-18", 3, CheckinWindow(from: "10:00", to: "24:00")) == [636, 1021, 1246])
        #expect(rm("a", "2026-10-18", 3, CheckinWindow(from: "24:00", to: "10:00")) == [625, 901, 1061])
        // Count clamped: `'two'` (no whole number) is 1, 99 is 24.
        #expect(rm("x", today, nil, nil).count == 1 && rm("x", today, 99, nil).count == 24)
    }

    @Test func randomMomentsAsSlots() {
        let day = m.occurrencesFor(B.moodLive, device: B.devR, day: today)
        #expect(day.map { iso($0.at) } == ["2026-10-18T10:41:00.000Z", "2026-10-18T13:28:00.000Z", "2026-10-18T17:35:00.000Z"])
        #expect(day.enumerated().allSatisfy { $1.slot == $0 + 1 && $1.n == $0 + 1 && $1.rkey == "mood-sample-\(today)-\($0 + 1)" && $1.kind == .random })
        let minutes = day.map { slot -> Int in
            let p = B.london.parts(of: slot.at!)
            return p.hour * 60 + p.minute
        }
        #expect(minutes.allSatisfy { $0 >= 600 && $0 < 1200 })
        #expect(minutes.enumerated().allSatisfy { $1 >= 600 + 200 * $0 + 20 && $1 < 600 + 200 * $0 + 180 })
        #expect(minutes[1] - minutes[0] >= 40 && minutes[2] - minutes[1] >= 40)
        #expect(m.occurrencesFor(B.moodLive, device: B.devR, day: today) == day)
        #expect(m.occurrencesFor(B.moodLive, device: CheckinDevice(json: ["window": ["start": "10:00", "end": "20:00"]]), day: today) == day)
        #expect(m.occurrencesFor(B.moodLive, device: nil, day: today) == day)
        #expect(m.occurrencesFor(B.moodLive, device: CheckinDevice(json: ["window": ["start": "nope"]]), day: today) == day)
        #expect(m.occurrencesFor(B.moodLive, device: CheckinDevice(window: CheckinWindow(from: "09:00", to: "09:00")), day: today) == day)
        #expect(CheckinModel.randomMinutes(id: "mood-sample", date: today, count: 3, window: B.devR.window) == minutes)
        let month = (0..<30).map { CheckinModel.randomMinutes(id: "mood-sample", date: m.addDays("2026-10-01", Double($0))!, count: 3, window: B.devR.window) }
        #expect(Set(month).count == 30)
        #expect(CheckinModel.randomMinutes(id: "mood-sample", date: today, count: 3, window: B.devR.window)
            != CheckinModel.randomMinutes(id: "energy", date: today, count: 3, window: B.devR.window))
        let night = m.occurrencesFor(B.moodLive, device: CheckinDevice(json: ["window": ["start": "22:00", "end": "02:00"]]), day: today)
        #expect(night.map { iso($0.at) } == ["2026-10-18T21:40:00.000Z", "2026-10-18T22:47:00.000Z", "2026-10-19T00:26:00.000Z"])
        #expect(night.allSatisfy { $0.date == today && $0.at! >= at(today, "22:00") && $0.at! < at(monday, "02:00") })
        let tight = m.occurrencesFor(B.checkin(["id": "tight", "schedule": ["kind": "random", "count": 24]]),
                                     device: CheckinDevice(json: ["window": ["start": "10:00", "end": "10:10"]]), day: today)
        #expect(tight.count == 24 && tight.allSatisfy { $0.at! >= at(today, "10:00") && $0.at! < at(today, "10:10") })
        #expect(m.occurrencesFor(B.with(B.moodLive, ["schedule": ["kind": "random", "count": 3, "days": [1]]]), device: B.devR, day: today).isEmpty)

        // The spring-forward night (04 §5.2): no draw of this seed lands in the gap, and then one that does.
        let small = CheckinDevice(json: ["window": ["start": "00:00", "end": "06:00"]])
        #expect(CheckinModel.randomMinutes(id: "mood-sample", date: "2026-03-29", count: 3, window: small?.window) == [14, 183, 310])
        #expect(m.occurrencesFor(B.moodLive, device: small, day: "2026-03-29").map { iso($0.at) }
            == ["2026-03-29T00:14:00.000Z", "2026-03-29T02:03:00.000Z", "2026-03-29T04:10:00.000Z"])
        let gap = m.occurrencesFor(B.with(B.moodLive, ["id": "mood"]), device: small, day: "2026-03-29")
        #expect(CheckinModel.randomMinutes(id: "mood", date: "2026-03-29", count: 3, window: small?.window) == [101, 163, 272])
        #expect(gap.map { iso($0.at) } == ["2026-03-29T01:41:00.000Z", "2026-03-29T01:43:00.000Z", "2026-03-29T03:32:00.000Z"])
        #expect(gap.map(\.n) == [1, 2, 3])
    }

    // MARK: planned slots

    @Test func plannedSlots() {
        let mo = m.occurrencesFor(B.morning, device: B.devM, day: today)
        #expect(mo.count == 1 && mo[0].at == at(today, "07:00") && mo[0].n == 1 && mo[0].slot == 1 && mo[0].rkey == "morning-2026-10-18-1")
        #expect(mo[0].date == today && mo[0].period == .day && mo[0].periodStart == today && mo[0].kind == .times && mo[0].checkin == "morning")
        let two = m.occurrencesFor(B.checkin(["id": "two", "schedule": ["kind": "times", "count": 2]]), device: CheckinDevice(times: ["20:30", "07:00", "07:00"]), day: today)
        #expect(two.map { m.hhmm($0.at) } == ["07:00", "20:30"])
        #expect(m.occurrencesFor(B.morning, device: CheckinDevice(times: ["07:00", "20:30"]), day: today).count == 1)
        let short = m.occurrencesFor(B.checkin(["id": "three", "schedule": ["kind": "times", "count": 3]]), device: CheckinDevice(times: ["07:00"]), day: today)
        #expect(short.count == 3 && short[0].at != nil && short[1].at == nil && short[2].at == nil)
        #expect(m.occurrencesFor(B.evening, device: nil, day: today)[0].at == nil && m.occurrencesFor(B.evening, device: CheckinDevice(), day: today)[0].at == nil)
        #expect(m.occurrencesFor(B.evening, device: CheckinDevice(json: ["times": ["7:5", "25:00", "abc", .null, 730, "24:00"]]), day: today)[0].at == nil)
        #expect(m.hhmm(m.occurrencesFor(B.evening, device: CheckinDevice(times: ["7:05"]), day: today)[0].at) == "07:05")
        let weekdays = B.checkin(["id": "work", "schedule": ["kind": "times", "days": [1, 2, 3, 4, 5]]])
        #expect(m.occurrencesFor(weekdays, device: B.devE, day: "2026-10-17").isEmpty && m.occurrencesFor(weekdays, device: B.devE, day: monday).count == 1)

        let wk = m.occurrencesFor(B.weighIn, device: nil, day: today)
        #expect(wk.count == 2 && wk.allSatisfy { $0.date == nil && $0.n == nil && $0.rkey == nil && $0.at == nil })
        #expect(wk.allSatisfy { $0.period == .week && $0.periodStart == "2026-10-12" })
        #expect(m.occurrencesFor(B.weighIn, device: nil, day: "2026-10-12")[0].periodStart == "2026-10-12")
        #expect(m.occurrencesFor(B.weighIn, device: nil, day: monday)[0].periodStart == monday)
        let daily = m.occurrencesFor(B.checkin(["id": "water-check", "schedule": ["kind": "count", "count": 3]]), device: nil, day: today)
        #expect(daily.count == 3 && daily.enumerated().allSatisfy { $1.date == today && $1.n == $0 + 1 && $1.at == nil && $1.period == .day })
        #expect(m.occurrencesFor(B.checkin(["id": "c", "schedule": ["kind": "count", "count": 1, "days": [1]]]), device: nil, day: today).count == 1)
        #expect(m.occurrencesFor(B.review, device: nil, day: today).isEmpty)
        #expect(m.occurrencesFor(B.checkin(["id": "x", "schedule": ["kind": "later-kind", "count": 4]]), device: B.devE, day: today).isEmpty)
        for bad: JSONObject in [[:], ["id": "Bad Id", "schedule": ["kind": "times"]], ["id": 7]] {
            #expect(m.occurrencesFor(B.checkin(bad), device: B.devE, day: today).isEmpty, "\(bad)")
        }
        #expect(m.occurrencesFor(B.evening, device: B.devE, day: "not a day").isEmpty)
    }

    // MARK: states: times and the catch-up (D1b)

    @Test func timesAndTheCatchUp() throws {
        let mDone = try #require(st(B.morning, B.devM, B.records, today, B.now).first)
        #expect(mDone.state == .done && mDone.record != nil && mDone.occurrence?.finishedAt == B.iso(today, "07:12"))
        let ev = try #require(st(B.evening, B.devE, B.records, today, B.now).first)
        #expect(ev.state == .upcoming && m.hhmm(ev.opensAt) == "20:30" && ev.record == nil)
        #expect(iso(ev.opensAt) == "2026-10-18T19:30:00.000Z" && iso(ev.closesAt) == "2026-10-19T11:00:00.000Z" && !ev.catchUp)
        #expect(ev.n == 1 && ev.rkey == "evening-2026-10-18-1")
        #expect(st(B.evening, B.devE, B.records, today, at(today, "20:30"))[0].state == .due)
        #expect(st(B.evening, B.devE, B.records, today, at(today, "23:59"))[0].state == .due)
        let late = st(B.evening, B.devE, B.records, today, B.monAM)[0]
        #expect(late.state == .due && late.catchUp && late.date == today)
        #expect(st(B.evening, B.devE, B.records, today, at(monday, "11:59"))[0].state == .due)
        #expect(st(B.evening, B.devE, B.records, today, at(monday, "12:00"))[0].state == .missed)
        #expect(st(B.evening, B.devE, B.records, today, at("2026-10-17", "10:00"))[0].state == .upcoming)

        let started = B.records + [B.occ("evening", today, 1, answered: B.uris(B.water, B.stretch), finish: nil)]
        #expect(st(B.evening, B.devE, started, today, at(today, "21:00"))[0].state == .inProgress)
        let resumed = st(B.evening, B.devE, started, today, B.monAM)[0]
        #expect(resumed.state == .inProgress && resumed.catchUp)
        #expect(st(B.evening, B.devE, started, today, at(monday, "12:00"))[0].state == .missed)
        let early = B.records + [B.occ("evening", today, 1, start: "20:20", finish: nil)]
        #expect(st(B.evening, B.devE, early, today, B.now)[0].state == .inProgress)
        let finished = B.records + [B.occ("evening", today, 1, start: "20:31", finish: "21:14")]
        #expect(st(B.evening, B.devE, finished, today, at("2026-10-21", "09:00"))[0].state == .done)

        // A 07:00 check-in's catch-up ends when the next morning's opens.
        let noToday = B.records.filter { !($0.value["checkin"] == "morning" && $0.value["date"] == .string(today)) }
        let mLate = st(B.morning, B.devM, noToday, today, at(monday, "06:59"))[0]
        #expect(mLate.state == .due && mLate.catchUp && mLate.closesAt == at(monday, "07:00"))
        #expect(st(B.morning, B.devM, noToday, today, at(monday, "07:00"))[0].state == .missed)
        #expect(st(B.morning, B.devM, B.records, monday, at(monday, "06:00"))[0].state == .upcoming)
        #expect(st(B.morning, B.devM, B.records, monday, B.monAM)[0].state == .due)
        let weekdays = B.checkin(["id": "work", "schedule": ["kind": "times", "days": [1, 2, 3, 4, 5]]])
        #expect(st(weekdays, CheckinDevice(times: ["07:00"]), [], "2026-10-16", at("2026-10-17", "11:59"))[0].catchUp)

        // Two times a day: the first closes when the second opens.
        let lunch = B.checkin(["id": "lunch", "schedule": ["kind": "times", "count": 2]])
        let devL = CheckinDevice(times: ["12:00", "18:00"])
        #expect(st(lunch, devL, [], today, at(today, "13:00")).map(\.state) == [.due, .upcoming])
        let s1830 = st(lunch, devL, [], today, at(today, "18:30"))
        #expect(s1830.map(\.state) == [.missed, .due] && s1830[0].closesAt == at(today, "18:00"))
        let s1830b = st(lunch, devL, [B.occ("lunch", today, 1, start: "17:55", finish: nil)], today, at(today, "18:30"))
        #expect(s1830b.map(\.state) == [.inProgress, .due] && s1830b[0].closesAt == at(today, "18:55"))
        // Started at 07:05 and left: by 21:00 the evening slot is the one due.
        let twice = B.checkin(["id": "twice-daily", "schedule": ["kind": "times", "count": 2]])
        let devT = CheckinDevice(times: ["07:00", "20:30"])
        let leftAm = [B.occ("twice-daily", today, 1, start: "07:05", finish: nil)]
        let s21 = st(twice, devT, leftAm, today, at(today, "21:00"))
        #expect(s21.map(\.state) == [.missed, .due] && s21[0].closesAt == at(today, "20:30"))
        #expect(st(twice, devT, leftAm, today, at(today, "12:00"))[0].state == .inProgress)
        #expect(m.nextOccurrence(twice, device: devT, records: leftAm, now: at(today, "21:00"))?.n == 2)
        #expect(m.startTarget(twice, device: devT, records: leftAm, now: at(today, "21:00"))?.n == 2)
        let leftPm = [B.occ("twice-daily", today, 2, start: "20:35", finish: nil)]
        let sixThirty = st(twice, devT, leftPm, today, at(monday, "06:30"))[1]
        #expect(sixThirty.state == .inProgress && sixThirty.catchUp)
        #expect(st(lunch, CheckinDevice(times: ["12:00"]), [], today, at(today, "09:00")).map(\.state) == [.upcoming, .open])
        let off = st(lunch, devL, [B.occ("lunch", today, 3)], today, at(today, "19:00"))
        #expect(off.count == 3 && off[2].extra && off[2].state == .done && !off[0].extra)
        #expect(st(weekdays, CheckinDevice(times: ["07:00"]), [B.occ("work", today, 1, finish: nil)], today, B.now)[0].extra)

        // Pausing.
        #expect(st(B.evening, B.devE, B.records, today, at(today, "20:31"), CheckinOptions(pausedUntil: "2026-10-25T00:00:00.000Z"))[0].state == .paused)
        #expect(st(B.evening, B.devE, B.records, today, at(today, "20:31"), CheckinOptions(pausedUntil: "2026-10-01T00:00:00.000Z"))[0].state == .due)
        let pausedEvening = B.with(B.evening, ["paused": true])
        #expect(st(pausedEvening, B.devE, finished, today, B.now)[0].state == .done)
        let pausedLate = st(pausedEvening, B.devE, B.records, today, B.monAM)[0]
        #expect(pausedLate.state == .paused && !pausedLate.catchUp)

        // Malformed. (A `now` that is no Date has no Swift spelling.)
        #expect(st(B.evening, B.devE, B.records + [OccurrenceRecord(bare: [:]), OccurrenceRecord(bare: ["value": ["checkin": "evening"]])], today, B.now)[0].state == .upcoming)
        #expect(st(B.evening, B.devE, [], today, B.now)[0].state == .upcoming)
        #expect(st(B.checkin([:]), B.devE, B.records, today, B.now).isEmpty)
    }

    // MARK: states: random, count, anytime

    @Test func randomCountAndAnytime() throws {
        let moments = m.occurrencesFor(B.moodLive, device: B.devR, day: today).compactMap(\.at)
        let (d1, d2, d3) = (moments[0], moments[1], moments[2])
        func plus(_ d: Date, _ minutes: Int) -> Date { B.plus(d, minutes: minutes) }
        #expect(st(B.moodLive, B.devR, [], today, plus(d1, -1)).allSatisfy { $0.state == .upcoming })
        #expect(st(B.moodLive, B.devR, [], today, plus(d1, 1)).map(\.state) == [.waiting, .upcoming, .upcoming])
        let b = st(B.moodLive, B.devR, [], today, plus(d2, 1))
        #expect(b[0].state == .missed && b[1].state == .waiting)
        #expect(st(B.moodLive, B.devR, [], today, at(today, "23:59"))[2].state == .waiting)
        let c = st(B.moodLive, B.devR, [], today, at(monday, "00:00"))
        #expect(c[2].state == .missed && c.allSatisfy { !$0.catchUp })
        let d = st(B.moodLive, B.devR, [B.occ("mood-sample", today, 1, start: m.hhmm(plus(d1, 2))!, finish: m.hhmm(plus(d1, 3)))], today, plus(d2, 1))
        #expect(d[0].state == .done && d[1].state == .waiting)
        #expect(st(B.moodLive, B.devR, [B.occ("mood-sample", today, 2, start: m.hhmm(plus(d2, 2))!, finish: nil)], today, plus(d3, 5))[1].state == .inProgress)
        #expect(st(B.moodSample, B.devR, [], today, plus(d2, 1)).allSatisfy { $0.state == .paused })

        let wedDone = [B.occ("weigh-in", "2026-10-14", 1, start: "07:20", finish: "07:21")]
        let w = st(B.weighIn, nil, wedDone, today, B.now)
        #expect(w[0].state == .done && w[0].date == "2026-10-14" && w[0].rkey == "weigh-in-2026-10-14-1")
        #expect(w[1].state == .open && w[1].date == nil && w[1].closesAt == B.london.make(2026, 9, 19))
        #expect(w.allSatisfy { iso($0.opensAt) == "2026-10-11T23:00:00.000Z" && iso($0.closesAt) == "2026-10-18T23:00:00.000Z" })
        #expect(st(B.weighIn, nil, wedDone, today, at(monday, "00:00"))[1].state == .missed)
        #expect(st(B.weighIn, nil, wedDone, monday, B.monAM).allSatisfy { $0.state == .open })
        #expect(st(B.weighIn, nil, wedDone, "2026-10-26", B.now).allSatisfy { $0.state == .upcoming })
        #expect(st(B.weighIn, nil, [B.occ("weigh-in", "2026-10-15", 1, finish: nil)], today, B.now)[0].state == .inProgress)
        let three = st(B.weighIn, nil, [B.occ("weigh-in", "2026-10-12", 1), B.occ("weigh-in", "2026-10-14", 1), B.occ("weigh-in", "2026-10-16", 1)], today, B.now)
        #expect(three.count == 3 && three[2].extra && three[2].date == "2026-10-16" && three.allSatisfy { $0.state == .done })
        #expect(st(B.weighIn, nil, [B.occ("weigh-in", "2026-10-11", 1)], today, B.now).allSatisfy { $0.state == .open })

        let waterCheck = B.checkin(["id": "water-check", "schedule": ["kind": "count", "count": 3]])
        let gaps = st(waterCheck, nil, [B.occ("water-check", today, 1), B.occ("water-check", today, 3, finish: nil)], today, at(today, "15:00"))
        #expect(gaps.map(\.state) == [.done, .inProgress, .open] && gaps[1].n == 3)
        #expect(gaps[2].n == 4 && gaps[2].rkey == "water-check-2026-10-18-4")

        #expect(st(B.review, nil, [], today, B.now).isEmpty)
        let rv = st(B.review, nil, [B.occ("weekend-review", today, 1), B.occ("weekend-review", today, 2, finish: nil), B.occ("weekend-review", B.back(1), 1)], today, B.now)
        #expect(rv.count == 2 && rv.allSatisfy(\.extra) && rv.map(\.state) == [.done, .inProgress])
        #expect(st(B.review, nil, [B.occ("weekend-review", today, 2, finish: nil)], today, B.monAM)[0].state == .missed)
    }

    /// 04 §2.1.9: an open slot takes the next free n, and none past 99;
    /// §2.1.3: a stretch that ends where it starts is dropped. (Node.)
    @Test func theLastNumbersAndAnEmptyPause() {
        let waterCheck = B.checkin(["id": "water-check", "schedule": ["kind": "count", "count": 3]])
        let s = st(waterCheck, nil, [B.occ("water-check", today, 98)], today, at(today, "15:00"))
        #expect(s.map(\.n) == [98, 99, nil] && s.map(\.rkey) == ["water-check-2026-10-18-98", "water-check-2026-10-18-99", nil])
        #expect(s.map(\.state) == [.done, .open, .open])
        let empty = B.with(B.evening, ["pauses": [["start": "2026-10-18T19:40:00.000Z", "end": "2026-10-18T19:40:00.000Z"]]])
        #expect(st(empty, B.devE, [], today, at(monday, "12:30")).map(\.state) == [.missed])
    }

    // MARK: catch-up (D1b)

    @Test func lastNightsCatchUp() throws {
        let none = try #require(m.catchUpFor(B.evening, device: B.devE, records: B.records, now: B.monAM))
        #expect(none.reason == .unfinished && none.date == today && none.until == at(monday, "12:00"))
        #expect(none.occurrence.rkey == "evening-2026-10-18-1" && none.occurrence.state == .due)
        #expect(m.catchUpFor(B.evening, device: B.devE, records: B.records, now: at(monday, "12:00")) == nil)
        #expect(m.catchUpFor(B.evening, device: B.devE, records: B.records, now: B.now) == nil)
        let started = B.records + [B.occ("evening", today, 1, answered: B.uris(B.water), finish: nil)]
        #expect(m.catchUpFor(B.evening, device: B.devE, records: started, now: B.monAM)?.occurrence.state == .inProgress)

        // D3 to D1b: finished at 21:14 with Garden log put off.
        let done = B.records + [B.occ("evening", today, 1, answered: B.uris(B.water, B.stretch, B.mood, B.run, B.strength), start: "20:31", finish: "21:14")]
        #expect(m.catchUpFor(B.evening, device: B.devE, records: done, now: B.monAM) == nil)
        let left = try #require(m.catchUpFor(B.evening, device: B.devE, records: done, now: B.monAM, opts: CheckinOptions(later: [B.garden.uri])))
        #expect(left.reason == .later && left.later == [B.garden.uri] && left.date == today && left.occurrence.state == .done)
        #expect(left.until == at(monday, "12:00"))
        let q = m.queueFor(B.evening, occurrence: left.occurrence.record, trackers: B.trackers, entriesByTracker: B.entries, later: left.later, day: m.dayKey(B.monAM), healthDevice: nil)
        #expect(q.count == 1 && q[0].uri == B.garden.uri && q[0].later)
        #expect(m.catchUpFor(B.evening, device: B.devE, records: done, now: at(monday, "12:00"), opts: CheckinOptions(later: [B.garden.uri])) == nil)
        #expect(m.catchUpFor(B.moodLive, device: B.devR, records: [], now: B.monAM) == nil)
        #expect(m.catchUpFor(B.weighIn, device: nil, records: [], now: B.monAM) == nil)
        #expect(m.catchUpFor(B.review, device: nil, records: [], now: B.monAM) == nil)
        #expect(m.catchUpFor(B.with(B.evening, ["paused": true]), device: B.devE, records: B.records, now: B.monAM) == nil)
        #expect(m.catchUpFor(B.checkin([:]), device: B.devE, records: B.records, now: B.monAM) == nil)

        // 04 §2.1.10: one already started keeps its catch-up while paused.
        let pausedStarted = m.catchUpFor(B.with(B.evening, ["paused": true]), device: B.devE, records: B.records + [B.occ("evening", today, 1, finish: nil)], now: B.monAM)
        #expect(pausedStarted?.reason == .unfinished && pausedStarted?.occurrence.state == .inProgress)
    }

    // MARK: the hero

    @Test func nextAndSoonest() throws {
        let ev = try #require(m.nextOccurrence(B.evening, device: B.devE, records: B.records, now: B.now))
        #expect(ev.state == .upcoming && m.hhmm(ev.at) == "20:30" && ev.date == today && ev.rank == 4)
        let mo = try #require(m.nextOccurrence(B.morning, device: B.devM, records: B.records, now: B.now))
        #expect(mo.state == .upcoming && mo.date == monday && m.hhmm(mo.at) == "07:00")
        #expect(m.nextOccurrence(B.evening, device: B.devE, records: B.records, now: at(today, "20:31"))?.state == .due)
        #expect(m.nextOccurrence(B.review, device: nil, records: [], now: B.now) == nil)
        #expect(m.nextOccurrence(B.moodSample, device: B.devR, records: [], now: B.now) == nil)
        #expect(m.nextOccurrence(B.moodSample, device: B.devR, records: [B.occ("mood-sample", today, 1, finish: nil)], now: B.now)?.state == .inProgress)
        let wk = try #require(m.nextOccurrence(B.weighIn, device: nil, records: [], now: B.now))
        #expect(wk.state == .open && wk.rank == 5)
        let met = try #require(m.nextOccurrence(B.weighIn, device: nil, records: [B.occ("weigh-in", "2026-10-13", 1), B.occ("weigh-in", "2026-10-15", 1)], now: B.now))
        #expect(met.state == .upcoming && met.slot.periodStart == monday && met.opensAt == B.london.make(2026, 9, 19))
        let weekdays = B.checkin(["id": "work", "schedule": ["kind": "times", "days": [1, 2, 3, 4, 5]]])
        #expect(m.nextOccurrence(weekdays, device: CheckinDevice(times: ["09:00"]), records: [], now: at("2026-10-16", "10:00"))?.date == "2026-10-16")
        #expect(m.nextOccurrence(weekdays, device: CheckinDevice(times: ["09:00"]), records: [B.occ("work", "2026-10-16", 1)], now: at("2026-10-16", "10:00"))?.date == monday)
        #expect(m.nextOccurrence(B.checkin(["id": "z", "schedule": ["kind": "times", "days": [3]]]), device: CheckinDevice(times: ["09:00"]), records: [], now: B.now)?.date == "2026-10-21")

        func order(_ when: Date, _ recs: [OccurrenceRecord] = B.records, _ list: [CheckinDef] = B.checkins) -> [String?] {
            m.rankCheckins(list, devices: .map(B.devices), records: recs, now: when).map(\.checkin.id)
        }
        #expect(order(B.now) == ["evening", "morning", "weigh-in", "mood-sample", "weekend-review"])
        #expect(m.soonestCheckin(B.checkins, devices: .map(B.devices), records: B.records, now: B.now)?.checkin.id == "evening")
        #expect(m.soonestCheckin(B.checkins, devices: .map(B.devices), records: B.records, now: at(today, "20:31"))?.next?.state == .due)
        #expect(order(B.monAM).prefix(2) == ["morning", "evening"])
        #expect(m.rankCheckins(B.checkins, devices: .map(B.devices), records: B.records, now: B.monAM)[1].next?.catchUp == true)
        #expect(order(at(monday, "06:00")).first == "evening")
        let both = B.records + [B.occ("morning", monday, 1, start: "07:05", finish: nil)]
        #expect(order(at(monday, "20:31"), both).first == "morning")
        #expect(order(B.now, B.records, [B.weighIn, B.evening]).first == "evening")
        let list = JSONValue.array(B.checkins.map { .object($0.raw) })
        let paused = CheckinsValue(raw: ["checkins": list, "pausedUntil": "2026-10-25T00:00:00.000Z"])
        #expect(m.rankCheckins(paused, devices: .map(B.devices), records: B.records, now: B.now).allSatisfy { $0.next == nil && $0.rank == 6 })
        #expect(m.soonestCheckin(paused, devices: .map(B.devices), records: B.records, now: B.now) == nil)
        #expect(m.rankCheckins(CheckinsValue(raw: ["checkins": list]), devices: .map(B.devices), records: B.records, now: B.now).first?.checkin.id == "evening")
        #expect(m.rankCheckins(B.checkins, devices: .function { B.devices[$0] }, records: B.records, now: B.now).first?.checkin.id == "evening")
        let junk = CheckinsValue(raw: ["checkins": [.null, ["id": "Bad Id"], 7, .object(B.evening.raw)]])
        #expect(m.rankCheckins(junk, devices: .map(B.devices), records: B.records, now: B.now).count == 1)
        #expect(m.rankCheckins([], devices: .map(B.devices), records: B.records, now: B.now).isEmpty)
        #expect(m.soonestCheckin([], devices: .map(B.devices), records: B.records, now: B.now) == nil)
        #expect(m.rankCheckins(B.checkins, devices: nil, records: B.records, now: B.now).count == 5)
        // opts' own pause wins over the singleton's.
        let open = CheckinOptions(pausedUntil: "2026-10-01T00:00:00.000Z")
        #expect(m.rankCheckins(paused, devices: .map(B.devices), records: B.records, now: B.now, opts: open).first?.checkin.id == "evening")
    }

    // MARK: start

    @Test func whatStartDoes() {
        #expect(m.startTarget(B.evening, device: B.devE, records: B.records, now: B.now)
            == StartTarget(date: today, n: 1, rkey: "evening-2026-10-18-1", record: nil, resume: false))
        let started = B.records + [B.occ("evening", today, 1, finish: nil)]
        #expect(m.startTarget(B.evening, device: B.devE, records: started, now: at(today, "21:00"))?.resume == true)
        #expect(m.startTarget(B.evening, device: B.devE, records: started, now: at(today, "21:00"))?.record == started.last)
        #expect(m.startTarget(B.morning, device: B.devM, records: B.records, now: B.now) == nil)
        #expect(m.startTarget(B.evening, device: B.devE, records: B.records, now: B.monAM)?.date == today)
        #expect(m.startTarget(B.review, device: nil, records: [], now: B.now)
            == StartTarget(date: today, n: 1, rkey: "weekend-review-2026-10-18-1", record: nil, resume: false))
        #expect(m.startTarget(B.review, device: nil, records: [B.occ("weekend-review", today, 1), B.occ("weekend-review", today, 2)], now: B.now)?.n == 3)
        #expect(m.startTarget(B.weighIn, device: nil, records: [B.occ("weigh-in", "2026-10-14", 1)], now: B.now)?.rkey == "weigh-in-2026-10-18-1")
        #expect(m.startTarget(B.weighIn, device: nil, records: [B.occ("weigh-in", today, 1)], now: B.now)?.n == 2)
        #expect(m.startTarget(B.moodSample, device: B.devR, records: [], now: B.now) == nil)
        #expect(m.startTarget(B.moodLive, device: B.devR, records: [], now: at(today, "09:00"))?.n == 1)
        #expect(m.startTarget(B.checkin([:]), device: B.devE, records: B.records, now: B.now) == nil)
    }

    // MARK: slot progress ("2 of 3 today")

    @Test func slotProgress() {
        let moments = m.occurrencesFor(B.moodLive, device: B.devR, day: today).compactMap(\.at)
        let p = m.slotProgress(B.moodLive, device: B.devR,
                               records: [B.occ("mood-sample", today, 1, start: m.hhmm(moments[0])!, finish: m.hhmm(B.plus(moments[0], minutes: 1)))],
                               day: today, now: B.plus(moments[1], minutes: 1))
        #expect(p.period == .day && p.periodStart == today && p.total == 3 && p.done == 1 && p.waiting == 1 && p.upcoming == 1 && !p.met)
        let w = m.slotProgress(B.weighIn, device: nil, records: [B.occ("weigh-in", "2026-10-14", 1)], day: today, now: B.now)
        #expect(w.period == .week && w.periodStart == "2026-10-12" && w.total == 2 && w.done == 1 && w.open == 1)
        #expect(m.slotProgress(B.weighIn, device: nil, records: [B.occ("weigh-in", "2026-10-14", 1), B.occ("weigh-in", today, 1)], day: today, now: B.now).met)
        #expect(m.slotProgress(B.weighIn, device: nil, records: [B.occ("weigh-in", "2026-10-14", 1)], day: monday, now: B.monAM).done == 0)
        let extra = m.slotProgress(B.weighIn, device: nil, records: [B.occ("weigh-in", "2026-10-12", 1), B.occ("weigh-in", "2026-10-13", 1), B.occ("weigh-in", "2026-10-14", 1)],
                                   day: today, now: B.now)
        #expect(extra.total == 2 && extra.done == 3 && extra.met)
        let rv = m.slotProgress(B.review, device: nil, records: [B.occ("weekend-review", today, 1)], day: today, now: B.now)
        #expect(rv.total == 0 && rv.done == 1 && !rv.met)
        #expect(m.slotProgress(B.moodSample, device: B.devR, records: [], day: today, now: B.now).paused == 3)
        #expect(m.slotProgress(B.evening, device: B.devE, records: B.records, day: today, now: B.now).upcoming == 1)
        #expect(m.slotProgress(B.evening, device: B.devE, records: B.records, day: today, now: at(today, "20:31")).due == 1)
        #expect(m.slotProgress(B.checkin([:]), device: B.devE, records: B.records, day: today, now: B.now).total == 0)
        #expect(m.slotProgress(B.evening, device: B.devE, records: B.records, day: "x", now: B.now).periodStart == nil)
    }

    // MARK: the queue

    @Test func whatIsStillToAsk() {
        func uris(_ q: [QueueItem]) -> [String] { q.map(\.uri) }
        func queue(_ c: CheckinDef?, _ o: OccurrenceRecord?, _ e: [String: [EntryRef]] = B.entries, later: [String] = [], day: String? = CheckinBench.today) -> [QueueItem] {
            m.queueFor(c, occurrence: o, trackers: B.trackers, entriesByTracker: e, later: later, day: day, healthDevice: nil)
        }
        func progress(_ c: CheckinDef?, _ o: OccurrenceRecord?, _ e: [String: [EntryRef]] = B.entries, later: [String] = [], day: String? = CheckinBench.today) -> QueueProgress {
            m.progressFor(c, occurrence: o, trackers: B.trackers, entriesByTracker: e, later: later, day: day, healthDevice: nil)
        }
        let all = B.uris(B.water, B.stretch, B.mood, B.run, B.strength, B.garden)
        let q0 = queue(B.evening, nil)
        #expect(uris(q0) == all && q0.allSatisfy { !$0.later && $0.tracker.uri == $0.uri })
        #expect(progress(B.evening, nil) == QueueProgress(toGo: 6, done: 0, total: 6, position: 1, seconds: 120))
        #expect(CheckinModel.asksAgainAfterLogging(B.water))
        #expect([B.stretch, B.mood, B.run, B.garden].allSatisfy { !CheckinModel.asksAgainAfterLogging($0) })
        #expect(q0[0].uri == B.water.uri)

        let two = B.occ("evening", today, 1, answered: B.uris(B.water, B.stretch), finish: nil)
        #expect(uris(queue(B.evening, two)) == B.uris(B.mood, B.run, B.strength, B.garden))
        let p2 = progress(B.evening, two)
        #expect(p2.position == 3 && p2.total == 6 && p2.done == 2 && p2.answered == 2 && p2.toGo == 4)
        let sk = B.occ("evening", today, 1, answered: B.uris(B.water, B.stretch), skipped: B.uris(B.run), finish: nil)
        #expect(uris(queue(B.evening, sk)) == B.uris(B.mood, B.strength, B.garden))
        let psk = progress(B.evening, sk)
        #expect(psk.skipped == 1 && psk.done == 3 && psk.total == 6)

        let ql = queue(B.evening, two, later: [B.mood.uri])
        #expect(uris(ql) == B.uris(B.run, B.strength, B.garden, B.mood) && ql[3].later && !ql[0].later)
        #expect(progress(B.evening, two, later: [B.mood.uri]).later == 1)
        #expect(uris(queue(B.evening, two, later: [B.garden.uri, B.mood.uri])) == B.uris(B.run, B.strength, B.garden, B.mood))
        #expect(uris(queue(B.evening, two, later: [B.water.uri, B.gone, B.mood.uri, B.mood.uri])) == B.uris(B.run, B.strength, B.garden, B.mood))

        // Logged outside the check-in today: a once-a-day number counts as answered.
        let withStretch = B.adding(B.entry(B.stretch, today, 1), for: B.stretch)
        #expect(!uris(queue(B.evening, nil, withStretch)).contains(B.stretch.uri))
        let pl = progress(B.evening, nil, withStretch)
        #expect(pl.logged == 1 && pl.done == 1 && pl.total == 6 && pl.toGo == 5)
        #expect(!uris(queue(B.evening, nil, B.adding(B.entry(B.stretch, today, 0), for: B.stretch))).contains(B.stretch.uri))
        #expect(uris(queue(B.evening, nil)).contains(B.stretch.uri))
        #expect(uris(queue(B.evening, nil, B.adding(B.entry(B.garden, today, 1), for: B.garden))).contains(B.garden.uri))
        let lastNight = B.occ("evening", today, 1, answered: B.uris(B.water), finish: nil)
        let stretchMonday = B.adding(B.entry(B.stretch, monday, 1), for: B.stretch)
        #expect(uris(queue(B.evening, lastNight, stretchMonday, day: m.dayKey(B.monAM))).contains(B.stretch.uri))
        #expect(!uris(queue(B.evening, lastNight, withStretch, day: m.dayKey(B.monAM))).contains(B.stretch.uri))
        // A skip is a real no until the day gets a value from outside.
        let skippedStretch = B.occ("evening", today, 1, skipped: B.uris(B.stretch), finish: nil)
        #expect(progress(B.evening, skippedStretch, withStretch).logged == 1 && progress(B.evening, skippedStretch).skipped == 1)
        let skippedGarden = B.occ("evening", today, 1, skipped: B.uris(B.garden), finish: nil)
        #expect(progress(B.evening, skippedGarden, B.adding(B.entry(B.garden, today, 1), for: B.garden)).skipped == 1)

        // The morning: both answered this morning.
        let mRec = B.records.first { $0.rkey == "morning-2026-10-18-1" }
        #expect(queue(B.morning, mRec).isEmpty)
        #expect(progress(B.morning, mRec) == QueueProgress(toGo: 0, done: 2, total: 2, answered: 2, position: 2, seconds: 0))
        let pMon = progress(B.morning, nil, day: m.dayKey(B.monAM))
        #expect(pMon.toGo == 2 && pMon.seconds == 40)

        // What a check-in never asks.
        let junk = B.checkin(["id": "junk", "trackers": [.string(B.water.uri), .string(B.old.uri), .string(B.steps.uri), .string(B.secret.uri), .string(B.gone),
                                                         .string(B.water.uri), .null, 42, .string(B.mood.uri)], "schedule": ["kind": "anytime"]])
        #expect(uris(queue(junk, nil)) == B.uris(B.water, B.mood))
        #expect(progress(junk, nil).total == 2)
        let byUri = Dictionary(B.trackers.map { ($0.uri, $0) }, uniquingKeysWith: { $1 })
        #expect(uris(m.queueFor(B.evening, occurrence: two, trackers: byUri, entriesByTracker: B.entries, later: [], day: today, healthDevice: nil)) == B.uris(B.mood, B.run, B.strength, B.garden))
        #expect(uris(queue(B.evening, OccurrenceRecord(bare: two.value))) == B.uris(B.mood, B.run, B.strength, B.garden))
        #expect(uris(queue(B.evening, two, [:])) == B.uris(B.mood, B.run, B.strength, B.garden))
        #expect(uris(queue(B.evening, nil, day: nil)) == all)
        #expect(queue(nil, two).isEmpty)
        #expect(m.queueFor(B.evening, occurrence: two, trackers: [TrackerRef](), entriesByTracker: B.entries, later: [], day: today, healthDevice: nil).isEmpty)
        #expect(queue(B.checkin(["id": "e", "trackers": "nope"]), nil).isEmpty)
        #expect(m.progressFor(nil, occurrence: nil, trackers: [TrackerRef](), entriesByTracker: [:], later: [], day: nil, healthDevice: nil) == QueueProgress())
        let removed = B.occ("evening", today, 1, answered: B.uris(B.water) + [B.gone, B.meditate.uri], finish: nil)
        #expect(progress(B.evening, removed).answered == 1)
    }

    /// A tracker that logs itself is never asked (00 C-8): a connection, or
    /// an Apple Health link that reads, in the record or kept only on this
    /// device (a sensitive type's). A link that only saves is asked.
    @Test func aTrackerAppleHealthFillsInIsNeverAsked() {
        func uris(_ q: [QueueItem]) -> [String] { q.map(\.uri) }
        let mood = B.mood.uri
        let local = HealthDeviceState(trackers: [mood: HealthDeviceEntry(
            syncHere: true, metric: "stateOfMind", localLink: ["metric": "stateOfMind", "direction": "read", "aggregation": "latest"])])
        let all = B.uris(B.water, B.stretch, B.mood, B.run, B.strength, B.garden)
        let without = all.filter { $0 != mood }
        #expect(uris(m.queueFor(B.evening, occurrence: nil, trackers: B.trackers, entriesByTracker: B.entries, later: [], day: today,
                                healthDevice: local)) == without)
        let byUri = Dictionary(B.trackers.map { ($0.uri, $0) }, uniquingKeysWith: { $1 })
        #expect(uris(m.queueFor(B.evening, occurrence: nil, trackers: byUri, entriesByTracker: B.entries, later: [], day: today,
                                healthDevice: local)) == without)
        #expect(m.progressFor(B.evening, occurrence: nil, trackers: B.trackers, entriesByTracker: B.entries, later: [], day: today,
                              healthDevice: local).total == 5)
        #expect(m.progressFor(B.evening, occurrence: nil, trackers: byUri, entriesByTracker: B.entries, later: [], day: today,
                              healthDevice: local).toGo == 5)
        // Without this device's state the link is in no record, and it is asked.
        #expect(uris(m.queueFor(B.evening, occurrence: nil, trackers: B.trackers, entriesByTracker: B.entries, later: [], day: today,
                                healthDevice: nil)) == all)
        // A link in the record reads the same; one that only saves is asked.
        func withHealth(_ direction: String) -> [TrackerRef] {
            B.trackers.map { t in
                guard t.uri == B.run.uri else { return t }
                var t = t
                t.value["health"] = ["metric": "walkingRunningDistance", "direction": .string(direction), "aggregation": "sum"]
                return t
            }
        }
        #expect(!uris(m.queueFor(B.evening, occurrence: nil, trackers: withHealth("both"), entriesByTracker: B.entries, later: [], day: today,
                                 healthDevice: nil)).contains(B.run.uri))
        #expect(uris(m.queueFor(B.evening, occurrence: nil, trackers: withHealth("write"), entriesByTracker: B.entries, later: [], day: today,
                                healthDevice: nil)) == all)
    }

    // MARK: the device's fields (D-1)

    @Test func theDevicesFieldsNeverReachTheRecord() throws {
        let kept = CheckinDevice(times: ["07:00", "20:30"], remind: true)
        #expect(kept.json.objectValue?.keys.allSatisfy(CheckinModel.deviceOnlyKeys.contains) == true)
        var merged = B.evening.raw
        merged.merge(try #require(kept.json.objectValue)) { _, new in new }
        var schedule = try #require(B.evening.raw["schedule"]?.objectValue)
        schedule["times"] = kept.times.map(\.json)
        schedule["window"] = ["from": "10:00", "to": "20:00"]
        merged["schedule"] = .object(schedule)
        merged["reminders"] = true
        merged["later"] = [.string(B.garden.uri)]
        let clean = CheckinModel.withoutDeviceFields(.object(merged))
        #expect(!CheckinModel.deviceOnlyKeys.contains { clean[$0] != nil } && clean["id"] == "evening" && clean["trackers"] == B.evening.raw["trackers"])
        let sched = CheckinModel.withoutDeviceFields(merged["schedule"])
        #expect(sched["times"] == nil && sched["window"] == nil && sched["kind"] == "times")
        var record = clean
        record["schedule"] = .object(sched)
        let text = String(decoding: try JSONEncoder().encode(JSONValue.object(record)), as: UTF8.self)
        #expect(!text.contains("20:30"))
        #expect(CheckinModel.withoutDeviceFields(nil).isEmpty && CheckinModel.withoutDeviceFields(["times"]).isEmpty)

        // The device store's value reads both spellings of a window and writes `{ from, to }`.
        let device = try #require(CheckinDevice(json: ["window": ["start": "09:00", "end": "20:00"], "times": ["7:00", 730]]))
        #expect(device.window == CheckinWindow(from: "09:00", to: "20:00") && device.times == ["7:00"])
        #expect(device.json == ["times": ["7:00"], "window": ["from": "09:00", "to": "20:00"]])
        let decoded = try JSONDecoder().decode(CheckinDevice.self, from: Data(#"{"window":{"start":"09:00","end":"20:00"},"remind":true}"#.utf8))
        #expect(decoded == CheckinDevice(window: CheckinWindow(from: "09:00", to: "20:00"), remind: true))
        #expect(try JSONDecoder().decode(CheckinDevice.self, from: JSONEncoder().encode(decoded)) == decoded)
        #expect(m.occurrencesFor(B.moodLive, device: device, day: today) == m.occurrencesFor(B.moodLive, device: CheckinDevice(json: ["window": ["start": "09:00", "end": "20:00"]]), day: today))
    }

    /// check-checkin's purity group, as far as Swift has it: the model reads
    /// no clock and no random source (it has none to read), so the same
    /// inputs give the same answers twice.
    @Test func theSameInputsGiveTheSameAnswers() {
        let recs = B.records + [B.occ("evening", today, 1, answered: B.uris(B.water), finish: nil), B.occ("weigh-in", "2026-10-14", 1), B.occ("weekend-review", today, 1)]
        func runAll() -> [String] {
            var out: [String] = []
            for c in B.checkins {
                let dev = B.devices[c.id ?? ""]
                out.append("\(m.occurrencesFor(c, device: dev, day: today))")
                out.append("\(st(c, dev, recs, today, B.now)) \(st(c, dev, recs, today, B.monAM))")
                out.append("\(String(describing: m.catchUpFor(c, device: dev, records: recs, now: B.monAM, opts: CheckinOptions(later: [B.garden.uri]))))")
                out.append("\(String(describing: m.nextOccurrence(c, device: dev, records: recs, now: B.now))) \(String(describing: m.startTarget(c, device: dev, records: recs, now: B.now)))")
                out.append("\(m.slotProgress(c, device: dev, records: recs, day: today, now: B.now)) \(m.streak(c, records: recs, now: B.now))")
            }
            out.append("\(m.rankCheckins(B.checkins, devices: .map(B.devices), records: recs, now: B.now))")
            return out
        }
        #expect(runAll() == runAll())
    }

    // MARK: js-checkin-model.json

    @Test func theHelpersAreTheWebs() throws {
        let f: JSCheckinModelFixture = try JSCheckinFixture.load("js-checkin-model")
        let cal = try JSCheckinFixture.calendar(f.zone)
        let m = CheckinModel(cal: cal)
        let c = f.constants
        #expect(c.kinds == CheckinModel.scheduleKinds.map(\.rawValue) && c.states == OccurrenceState.allCases.map(\.rawValue))
        #expect(c.catchUpUntil == CheckinModel.catchUpUntil && c.grace == CheckinModel.startedGraceMinutes)
        #expect(c.window == ["start": CheckinModel.defaultRandomWindow.from!, "end": CheckinModel.defaultRandomWindow.to!])
        #expect(c.secondsPerCard == CheckinModel.secondsPerCard && c.maxCount == CheckinModel.maxCount && c.maxN == CheckinModel.maxN)
        #expect(c.idPattern == "^[a-z0-9][a-z0-9-]{0,31}$" && c.deviceOnly == CheckinModel.deviceOnlyKeys)

        var days = Mismatches()
        for row in f.days {
            let d = row.d
            days.check(m.isDay(d), row.isDay, "isDay(\(d))")
            days.check(m.parseDay(d).map(JSTime.ms), row.parse, "parseDay(\(d))")
            days.check(m.isoWeekday(d), row.wd, "isoWeekday(\(d))")
            days.check(m.weekStart(d), row.ws, "weekStart(\(d))")
            // Where the JS's own keys cannot name the days of a week (the
            // year 1000's first, 04 §3.11 header), it has seven nulls and the
            // port none.
            let week = row.week.allSatisfy { $0 == nil } ? [] : row.week.map { $0 ?? "null" }
            days.check(m.weekDays(d), week, "weekDays(\(d))")
            for (n, want) in zip(f.dayArgs.add, row.add ?? []) {
                days.check(m.addDays(d, n), want, "addDays(\(d), \(n))")
            }
            for (clock, want) in zip(f.dayArgs.clock, row.clock ?? []) {
                let got: Date?
                switch clock {
                case .string(let s): got = m.atClock(d, s)
                default: got = clock.doubleValue.flatMap { m.atClock(d, minutes: $0) }
                }
                days.check(got.map(JSTime.ms), want, "atClock(\(d), \(clock))")
            }
        }
        days.report("isDay, parseDay, isoWeekday, weekStart, weekDays, addDays, atClock")

        var dates = Mismatches()
        for row in f.dates {
            let date = JSCheckinFixture.date(ms: row.t)
            dates.check(m.dayKey(date), row.key, "dayKey(\(row.t))")
            dates.check(m.hhmm(date), row.hhmm, "hhmm(\(row.t))")
            dates.check(JSTime.ms(m.parseDay(date)), row.parse, "parseDay(Date \(row.t))")
            dates.check(m.addDays(date, 1), row.add, "addDays(Date \(row.t), 1)")
            dates.check(m.addDays(date, -7), row.back, "addDays(Date \(row.t), -7)")
        }
        dates.report("dayKey, hhmm, parseDay, addDays of an instant")

        var clocks = Mismatches()
        for pair in f.clocks {
            clocks.check(CheckinModel.parseClock(pair[0].stringValue), pair[1].intValue, "parseClock(\(pair[0]))")
        }
        clocks.report("parseClock")

        var schedules = Mismatches()
        let week = (0..<7).map { m.addDays("2026-10-12", Double($0))! }
        for row in f.schedules {
            let schedule = row.s.flatMap { CheckinSchedule(json: $0) }
            let n = CheckinModel.normalizeSchedule(schedule)
            schedules.check(JSCheckinModelFixture.Normalized(kind: n.kind.rawValue, count: n.count, period: n.period.rawValue, days: n.days), row.r, "normalizeSchedule(\(String(describing: row.s)))")
            var raw: JSONObject = [:]
            raw["schedule"] = row.s
            schedules.check(week.map { m.runsOn(CheckinDef(raw: raw), $0) }, row.runs, "runsOn(\(String(describing: row.s)))")
        }
        schedules.report("normalizeSchedule, runsOn")
    }

    @Test func theDrawIsTheWebs() throws {
        let f: JSCheckinModelFixture = try JSCheckinFixture.load("js-checkin-model")
        var draws = Mismatches()
        for row in f.seeds {
            let id = row[0].stringValue ?? "", date = row[1].stringValue ?? ""
            draws.check(Int(CheckinPRNG.seed(id: id, date: date)), row[2].intValue, "seedFor(\(id), \(date))")
        }
        for row in f.lcgs {
            var lcg = CheckinPRNG.LCG(seed: UInt32(row[0].intValue ?? 0))
            let want = row[1].arrayValue?.compactMap(\.doubleValue) ?? []
            draws.check((0..<want.count).map { _ in lcg.next() }, want, "lcg(\(row[0]))")
        }
        for row in f.draws {
            let window = row[3].isNull ? nil : CheckinWindow(json: row[3])
            let got = CheckinModel.randomMinutes(id: row[0].stringValue ?? "", date: row[1].stringValue ?? "", count: JSCheckinFixture.wholeNumber(row[2]), window: window)
            draws.check(got, row[4].arrayValue?.compactMap(\.intValue) ?? [], "randomMinutes(\(row[0]), \(row[1]), \(row[2]), \(row[3]))")
        }
        draws.report("seedFor, lcg, randomMinutes")
    }

    @Test func keysAndRecordsAreTheWebs() throws {
        let f: JSCheckinModelFixture = try JSCheckinFixture.load("js-checkin-model")
        let cal = try JSCheckinFixture.calendar(f.zone)
        let m = CheckinModel(cal: cal)
        var keys = Mismatches()
        for row in f.rkeys {
            // A missing or non-string id, a date that is no string and an n
            // that is no whole number have no Swift spelling: the JS refuses them.
            guard let id = row[0].stringValue, let date = row[1].stringValue, let n = row[2].intValue, row[2] == .int(n) else {
                keys.check(row[3].isNull, true, "occurrenceRkey(\(row[0]), \(row[1]), \(row[2])) has no Swift call")
                continue
            }
            keys.checkText(occurrenceRkey(checkinId: id, date: date, n: n), row[3].stringValue, "occurrenceRkey(\(id), \(date), \(n))")
        }
        for row in f.parses {
            let got = CheckinModel.parseOccurrenceRkey(row[0].stringValue).map { "\($0.id)|\($0.date)|\($0.n)" }
            let want = row[1].objectValue.map { "\($0["id"]?.stringValue ?? "")|\($0["date"]?.stringValue ?? "")|\($0["n"]?.intValue ?? -1)" }
            keys.checkText(got, want, "parseOccurrenceRkey(\(row[0]))")
        }
        keys.report("occurrenceRkey, parseOccurrenceRkey")

        var reads = Mismatches()
        for row in f.reads {
            let got = row.rec.flatMap(OccurrenceRecord.init(json:)).flatMap { m.readOccurrence($0) }
            reads.check(got.map(JSCheckinModelFixture.ReadOut.init), row.r, "readOccurrence(\(String(describing: row.rec)))")
            if let got, let record = row.rec.flatMap(OccurrenceRecord.init(json:)) { reads.check(got.record, record, "readOccurrence(\(String(describing: row.rec))).record") }
        }
        reads.report("readOccurrence")

        var device = Mismatches()
        for row in f.device {
            device.check(JSCheckinFixture.same(.object(CheckinModel.withoutDeviceFields(row[0])), row[1]), true, "withoutDeviceFields(\(row[0]))")
        }
        device.report("withoutDeviceFields")

        var paused = Mismatches()
        for row in f.paused {
            let got = m.isPaused(JSCheckinFixture.checkin(row.c), now: row.now.map(JSCheckinFixture.date(ms:)), pausedUntil: row.until?.stringValue)
            paused.check(got, row.r, "isPaused(\(String(describing: row.c)), \(String(describing: row.now)), \(String(describing: row.until)))")
        }
        paused.report("isPaused")

        var slots = Mismatches()
        for row in f.slots {
            let c = try #require(JSCheckinFixture.checkin(row.c))
            let got = m.occurrencesFor(c, device: row.device.flatMap { CheckinDevice(json: $0) }, day: row.day)
            slots.check(got.map(JSSlotRow.init), row.r, "occurrencesFor(\(row.c), \(String(describing: row.device)), \(row.day))")
            let kind = CheckinModel.normalizeSchedule(c.schedule).kind
            for s in got {
                let rkey = s.n.flatMap { n in s.date.flatMap { occurrenceRkey(checkinId: c.id ?? "", date: $0, n: n) } }
                slots.check(s.checkin == c.id && s.kind == kind && s.rkey == rkey, true, "occurrencesFor(\(row.c)): a slot's checkin, kind and rkey")
            }
        }
        slots.report("occurrencesFor")

        var nexts = Mismatches()
        for row in f.nexts {
            nexts.check(m.nextOccurrenceN(JSCheckinFixture.records(row.records), checkinId: row.id, date: row.day), row.r, "nextOccurrenceN(\(row.id), \(row.day)) of \(row.records)")
        }
        nexts.report("nextOccurrenceN")
    }

    // MARK: js-checkin-states.json, and the Santiago file's states

    static func checkStates(_ f: JSCheckinStatesFixture, cal: JSCalendar, _ name: String) throws {
        let m = CheckinModel(cal: cal)
        var states = Mismatches()
        var hero = Mismatches()
        let pools = f.pools.map(JSCheckinFixture.records)
        for (index, row) in f.cases.enumerated() {
            let c = try #require(JSCheckinFixture.checkin(row.c))
            let id = c.id ?? ""
            let kind = CheckinModel.normalizeSchedule(c.schedule).kind
            let device = row.device.flatMap { CheckinDevice(json: $0) }
            let records = row.pool.map { pools[$0] } ?? []
            let now = JSCheckinFixture.date(ms: row.now)
            let opts = row.opts?.options ?? CheckinOptions()
            let what = "\(name) case \(index): \(row.c) on \(row.day) at \(Int64(row.now))"
            func checked(_ s: SlotState) -> StateRow {
                let problems = slotStateProblems(s, id: id, kind: kind, model: m)
                if !problems.isEmpty { states.check(problems, [], "\(what): a slot's own fields") }
                return StateRow(s)
            }

            let got = m.occurrenceStates(c, device: device, records: records, day: row.day, now: now, opts: opts)
            states.check(got.map(checked), row.states.map { StateRow($0, records: records) }, "\(what): occurrenceStates")
            states.check(JSProgressRow(m.slotProgress(c, device: device, records: records, day: row.day, now: now, opts: opts)), row.progress, "\(what): slotProgress")
            states.check(m.nextOccurrenceN(records, checkinId: id, date: row.day), row.nextN, "\(what): nextOccurrenceN")

            let cu = m.catchUpFor(c, device: device, records: records, now: now, opts: opts)
            hero.check(cu.map(\.occurrence).map(checked), row.catchUp.map { StateRow($0.occurrence, records: records) }, "\(what): catchUpFor.occurrence")
            hero.check(cu.map { "\($0.date) \(Int64(JSTime.ms($0.until))) \($0.reason.rawValue) \($0.later)" },
                       row.catchUp.map { "\($0.date) \(Int64($0.until)) \($0.reason) \($0.later)" }, "\(what): catchUpFor")
            let next = m.nextOccurrence(c, device: device, records: records, now: now, opts: opts)
            hero.check(next.map(checked), row.next.map { StateRow($0, records: records) }, "\(what): nextOccurrence")
            let start = m.startTarget(c, device: device, records: records, now: now, opts: opts)
            hero.check(start.map { "\($0.date) \($0.n) \($0.rkey ?? "nil") \($0.resume)" }, row.start.map { "\($0.date) \($0.n) \($0.rkey ?? "nil") \($0.resume)" },
                       "\(what): startTarget")
            hero.check(start?.record, row.start?.record.map { records[$0] }, "\(what): startTarget.record")
        }
        states.report("\(name): occurrenceStates, slotProgress, nextOccurrenceN")
        hero.report("\(name): catchUpFor, nextOccurrence, startTarget")

        var ranks = Mismatches()
        for (index, row) in f.ranks.enumerated() {
            let list = row.list.compactMap(JSCheckinFixture.checkin)
            let devices = CheckinDeviceLookup.map(row.devices.compactMapValues { CheckinDevice(json: $0) })
            let now = JSCheckinFixture.date(ms: row.now)
            let opts = row.opts?.options ?? CheckinOptions()
            let pool = row.pools.flatMap { pools[$0] }
            let got: [RankedCheckin]
            if let singleton = row.singleton?.objectValue {
                var raw = singleton
                raw["checkins"] = .array(row.list)
                got = m.rankCheckins(CheckinsValue(raw: raw), devices: devices, records: pool, now: now, opts: opts)
            } else {
                got = m.rankCheckins(list, devices: devices, records: pool, now: now, opts: opts)
            }
            let what = "\(name) ranks \(index) at \(Int64(row.now))"
            ranks.check(got.count, row.r.count, "\(what): rows")
            for (g, want) in zip(got, row.r) {
                ranks.check(g.checkin, list[want.i], "\(what): checkin")
                ranks.check(g.rank, want.rank, "\(what): rank")
                ranks.check(g.next.map(StateRow.init), want.next.map { StateRow($0, records: pool) }, "\(what): next")
            }
        }
        ranks.report("\(name): rankCheckins")
    }

    @Test func statesAreTheWebs() throws {
        let f: JSCheckinStatesFixture = try JSCheckinFixture.load("js-checkin-states")
        try Self.checkStates(f, cal: JSCheckinFixture.calendar(f.zone ?? "Europe/London"), "js-checkin-states")
    }

    @Test func santiagoStatesAreTheWebs() throws {
        let f: JSCheckinSantiagoFixture = try JSCheckinFixture.load("js-checkin-santiago")
        try Self.checkStates(f.states, cal: JSCheckinFixture.calendar(f.zone), "js-checkin-santiago")
    }

    // MARK: js-checkin-queue.json

    @Test func theQueueIsTheWebs() throws {
        let f: JSCheckinQueueFixture = try JSCheckinFixture.load("js-checkin-queue")
        let decoder = JSONDecoder()
        decoder.userInfo[.trackerDid] = CheckinBench.did
        let trackers = try f.trackers.map { try decoder.decode(TrackerRef.self, from: JSONEncoder().encode($0)) }
        let shared = try f.entries.mapValues { list in try list.map { try decoder.decode(EntryRef.self, from: JSONEncoder().encode($0)) } }
        var asks = Mismatches()
        for (t, want) in zip(trackers, f.asks) { asks.check(CheckinModel.asksAgainAfterLogging(t), want, "asksAgainAfterLogging(\(t.uri))") }
        asks.report("asksAgainAfterLogging")

        let m = CheckinBench.model
        var queue = Mismatches()
        for (index, row) in f.cases.enumerated() {
            let c = JSCheckinFixture.checkin(row.c)
            let occurrence = row.occurrence.flatMap(OccurrenceRecord.init(json:))
            let later = row.later.flatMap { [String](json: $0) } ?? []
            let entries = row.entries == nil ? shared : [:]
            let got = m.queueFor(c, occurrence: occurrence, trackers: trackers, entriesByTracker: entries, later: later, day: row.day, healthDevice: nil)
            let what = "case \(index): \(row.c), \(String(describing: row.occurrence)), later \(String(describing: row.later)), \(row.day ?? "no day")"
            queue.check(got.count, row.r.count, "\(what): queueFor count")
            for (g, want) in zip(got, row.r) {
                queue.checkText(g.uri, want.uri, "\(what): queueFor uri")
                queue.check(g.tracker, trackers[want.t], "\(what): queueFor tracker")
                queue.check(g.later, want.later, "\(what): queueFor later")
            }
            queue.check(JSCheckinQueueFixture.Progress(m.progressFor(c, occurrence: occurrence, trackers: trackers, entriesByTracker: entries, later: later, day: row.day, healthDevice: nil)),
                        row.p, "\(what): progressFor")
        }
        queue.report("queueFor, progressFor")
    }
}
