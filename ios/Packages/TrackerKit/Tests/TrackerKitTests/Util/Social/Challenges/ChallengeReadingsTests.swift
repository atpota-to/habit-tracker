// A challenge in words (docs/ios/port/06-utils-social.md §5.15;
// scripts/check-social-models.mjs "challengeView", "the pace in its own
// words", "challenge · units", "private columns"). Sunday 18 October 2026,
// 20:12 in London; en-US unless a row says. Rows marked Node were printed by
// Node 22.

import Foundation
import Testing
@testable import TrackerKit

@Suite struct ChallengeReadingsTests {
    typealias R = ChallengeReadings
    typealias B = SocialBench

    static func value(_ text: String) -> ChallengeValue { ChallengeValue(raw: B.json(text)) }
    static func window(_ start: String?, _ end: String?) -> ChallengeValue {
        var v: JSONObject = [:]
        v["startDate"] = start.map(JSONValue.string)
        v["endDate"] = end.map(JSONValue.string)
        return ChallengeValue(raw: v)
    }
    static func reach(_ current: Double?, _ target: Double?, unit: String = "", direction: String? = "increase", met: Bool? = false) -> GoalStatus {
        GoalStatus(type: "reach", met: met, current: current, target: target, unit: unit, direction: direction)
    }
    static let s1 = reach(268, 400, unit: "km"), s2 = reach(80, 75, unit: "kg", direction: "decrease")
    static let s3 = reach(420, 400, unit: "km", met: true), s5 = GoalStatus(type: "streak", met: false, current: 6)
    static let s6 = GoalStatus(type: "limit", met: false, current: 3600, target: 7200)
    static let s7 = GoalStatus(type: "reach", current: 42750, target: 0, unit: "ml")

    let october = window("2026-10-01", "2026-10-31")
    static let num: @Sendable (Double) -> String = { JSFormat.formatNum($0, locale: B.us) }

    func days(_ start: String?, _ end: String?, _ now: Date = B.NOW) -> ChallengeWindow {
        R.challengeWindow(Self.window(start, end), now: now, cal: B.cal)
    }

    // MARK: The window

    @Test func windows() {
        #expect([1.4, -2, .nan, 0.25].map { R.clamp01($0) } == [1, 0, 0, 0.25])
        #expect(days("2026-10-01", "2026-10-31") == ChallengeWindow(totalDays: 31, daysElapsed: 18, daysLeft: 13))
        let up = days("2026-11-01T00:00:00.000Z", "2026-11-30")
        #expect(up.startsInDays == 14 && up.totalDays == 30)
        #expect(days("2026-10-31", "2026-10-01") == ChallengeWindow(startsInDays: 13))
        #expect(R.challengeWindow(nil, now: B.NOW, cal: B.cal) == ChallengeWindow() && days(nil, nil) == ChallengeWindow())
        #expect(days("2026-10-18", "2026-10-18") == ChallengeWindow(totalDays: 1, daysElapsed: 1, daysLeft: 0))
        #expect(days("2026-10-19", "2026-10-25") == ChallengeWindow(totalDays: 7, daysElapsed: 1, daysLeft: 7, startsInDays: 1))
        #expect(days("2026-10-01", "2026-10-10") == ChallengeWindow(totalDays: 10, daysElapsed: 10, daysLeft: 0))
        #expect(days("2026-10-19", nil) == ChallengeWindow(startsInDays: 1))
        #expect(days("2026-10-01", "2026-13-45") == ChallengeWindow())
    }

    @Test func whenAndCount() {
        let w = days("2026-10-01", "2026-10-31")
        #expect(R.challengeCount(total: 1, active: 0, joined: 0) == "1 challenge")
        #expect(R.challengeCount(total: 3, active: 2, joined: 1) == "3 challenges · 2 running · 1 joined")
        #expect(R.whenText(.active, w) == "13 days left" && R.whenText(.upcoming, days("2026-11-01", "2026-11-30")) == "Starts in 14 days")
        #expect(R.whenText(.upcoming, ChallengeWindow(startsInDays: 1)) == "Starts in 1 day")
        #expect(R.whenText(.active, ChallengeWindow(daysLeft: 0)) == "Ends today" && R.whenText(.ended, w) == nil)
        #expect(R.whenText(.active, ChallengeWindow()) == nil && R.whenText(.upcoming, nil) == nil)
    }

    @Test func dates() {
        let us = B.words, gb = DateWords(locale: B.gb, cal: B.cal)
        #expect(R.windowText(nil, words: us) == "" && R.windowText(Self.window(nil, nil), words: us) == "")
        #expect(R.windowText(october, words: us) == "Oct 1 – Oct 31")
        #expect(R.fmtDate("2026-10-01T12:00:00.000Z", words: gb) == "1 Oct" && R.fmtDate("2026-10-01T12:00:00.000Z", withYear: true, words: gb) == "1 Oct 2026")
        #expect(R.windowText(Self.window("2026-10-01T12:00:00.000Z", "2026-10-31T12:00:00.000Z"), words: gb) == "1 Oct – 31 Oct")
        #expect(R.windowText(Self.window(nil, "2026-10-31"), words: gb) == "31 Oct")
        #expect(R.fmtDate("2026-10-01", words: us) == "Oct 1" && R.fmtDate("2026-10-01T12:00:00.000Z", withYear: true, words: us) == "Oct 1, 2026")
        #expect(R.fmtDate("", words: us) == "" && R.fmtDate(nil, words: us) == "" && R.fmtDate("nope", words: us) == "Invalid Date")
        // A date with no time is UTC midnight: the day before, in New York (fact 4).
        let newYork = DateWords(locale: B.us, cal: JSCalendar(timeZone: TimeZone(identifier: "America/New_York")!))
        #expect(R.fmtDate("2026-10-01", words: newYork) == "Sep 30")
    }

    // MARK: The reading

    @Test func readings() {
        func text(_ s: GoalStatus?) -> String { R.readingText(s, fmt: Self.num) }
        #expect(text(Self.s1) == "268 of 400 km" && text(Self.s7) == "42,750 ml" && text(nil) == "")
        #expect(R.heroReading(nil, fmt: Self.num) == HeroReading(big: nil))
        // Node: a status's null figure reads as 0, and one with nothing finite reads nothing.
        #expect(text(Self.reach(nil, 4, unit: "km")) == "0 of 4 km" && text(Self.reach(.nan, 4)) == "")
        #expect(R.heroReading(Self.s1, fmt: Self.num, unit: "") == HeroReading(big: "268 of 400", unit: "", paired: true))
        #expect(R.heroReading(Self.s1, fmt: Self.num, target: { _ in "far" }, unit: "mi") == HeroReading(big: "268 of far", unit: "mi", paired: true))
        let duration = R.valueFormatter(substrate: "time", status: Self.s6, locale: B.us, viewer: B.metric)
        #expect(R.readingText(Self.s6, fmt: duration) == "1h of 2h" && duration(3960) == "1h 06m")
        #expect(R.valueFormatter(substrate: "time", status: Self.s5, locale: B.us, viewer: B.metric)(3960) == "3,960")
        #expect(R.valueFormatter(substrate: "time", status: nil, locale: B.us, viewer: B.metric)(3960) == "3,960")
    }

    static let base: JSONObject = ["inputMethod": "value", "dimension": "distance", "unit": "m", "scale": 3]
    static let km = ChallengeValue(raw: ["substrate": "number", "goal": ["type": "reach", "aggregation": "sum", "targetValue": 100_000_000],
                                         "template": .object(base)])

    @Test func measured() {
        let st = GoalStatus(type: "reach", current: 14100, target: 100_000, unit: "m")
        func format(_ v: ChallengeValue, _ s: GoalStatus, _ viewer: UnitsViewer = B.metric) -> ReadingFormat {
            R.readingFormat(v, status: s, locale: B.us, viewer: viewer)
        }
        let f = format(Self.km, st)
        #expect(R.readingText(st, format: f) == "14.10 of 100 km" && f.unit == "km" && f.fmt(14100) == "14.10" && f.target(100_000) == "100")
        #expect(R.heroReading(st, fmt: f.fmt, target: f.target, unit: f.unit) == HeroReading(big: "14.10 of 100", unit: "km", paired: true))
        #expect(R.readingText(st, format: format(Self.km, st, B.imperial)) == "8.76 of 62.14 mi")
        func value(_ s: GoalStatus, goal: Goal? = nil) -> String {
            R.valueFormatter(substrate: "number", status: s, template: Self.base, goal: goal, locale: B.us, viewer: B.metric)(14100)
        }
        #expect(value(st) == "14.10" && value(st, goal: Goal(raw: ["type": "reach"])) == "14.10" && value(Self.s5) == "14,100")
        let free = Self.value(#"{"substrate":"number","goal":{"type":"reach","aggregation":"sum","targetValue":4000},"template":{"inputMethod":"value","unit":"km","scale":1}}"#)
        let own = Self.reach(14.1, 400, unit: "km"), ff = format(free, own)
        #expect(ff.unit == nil && ff.target(400) == "400" && R.readingText(own, format: ff) == "14.1 of 400 km")
        #expect(format(Self.km, GoalStatus(type: "streak", current: 5, unit: "days")).unit == nil)
        var clean = Self.km
        clean.raw["goal"] = ["type": "limit", "targetValue": 0]
        #expect(format(clean, GoalStatus(type: "limit", current: 12, target: 0, unit: "days")).unit == nil)
        var latest = Self.km
        latest.raw["goal"] = nil
        let none = format(latest, GoalStatus(type: "none", current: 14100, unit: "m"))
        #expect(none.unit == "km" && none.fmt(14100) == "14.10")
        latest.raw["template"] = nil
        #expect(format(latest, st).unit == nil)
    }

    // MARK: The pace (D-30)

    static func pace(_ v: ChallengeValue, _ s: GoalStatus?, _ lifecycle: ChallengeLifecycle = .active, _ now: Date = B.NOW,
                     withTarget: Bool = false, _ viewer: UnitsViewer = B.metric) -> String {
        R.paceLine(v, status: s, lifecycle: lifecycle, now: now, withTarget: withTarget, cal: B.cal, locale: B.us, viewer: viewer)
    }

    /// `{ ...window, substrate, goal, template }`.
    static func challenge(_ substrate: String, _ goal: String, _ template: JSONObject, _ start: String = "2026-10-01",
                          _ end: String = "2026-10-31") -> ChallengeValue {
        ChallengeValue(raw: ["substrate": .string(substrate), "goal": .object(B.json(goal)), "template": .object(template),
                             "startDate": .string(start), "endDate": .string(end)])
    }

    static func autumn(_ goal: String = #"{"type":"reach","aggregation":"sum","targetValue":400}"#, _ start: String = "2026-10-01",
                       _ end: String = "2026-10-31") -> ChallengeValue {
        challenge("number", goal, ["unit": "km", "scale": 1], start, end)
    }

    /// A workout's distance drops its trailing zeros on both sides of "of" (D-28).
    static let run = ChallengeValue(raw: [
        "substrate": "dataset", "goal": ["type": "reach", "aggregation": "sum", "basis": "field", "key": "distance", "targetValue": 20_000_000],
        "template": ["inputMethod": "form", "entryMode": "workout", "sport": "run",
                     "fields": .array(Workout.workoutColumns(Workout.sports.first { $0.id == .run }!).map(JSONValue.object))]])

    @Test func workoutDistance() {
        func reading(_ current: Double, _ viewer: UnitsViewer = B.metric) -> String {
            let s = GoalStatus(type: "reach", current: current, target: 20000, unit: "m")
            return R.readingText(s, format: R.readingFormat(Self.run, status: s, locale: B.us, viewer: viewer))
        }
        #expect(reading(14100) == "14.1 of 20 km" && reading(0) == "0 of 20 km" && reading(10000) == "10 of 20 km")
        #expect(reading(14100, B.imperial) == "8.76 of 12.43 mi" && reading(0, B.imperial) == "0 of 12.43 mi")
    }

    @Test func paces() {
        let km = Self.autumn(), slow = Self.reach(150, 400, unit: "km")
        #expect(Self.pace(km, Self.s1) == "On pace, 462 km at this rate.")
        #expect(Self.pace(km, slow) == "Behind the pace, 17.9 km a day gets you there.")
        #expect(Self.pace(km, slow, withTarget: true) == "Behind the pace, 17.9 km a day reaches 400 km.")
        for quiet in [Self.pace(km, Self.s3), Self.pace(km, Self.s1, .ended), Self.pace(km, Self.s1, .upcoming), Self.pace(km, Self.s5),
                      Self.pace(km, Self.s2), Self.pace(km, nil), Self.pace(Self.autumn(#"{"type":"reach","aggregation":"mean","targetValue":7}"#), Self.s1),
                      Self.pace(Self.autumn(#"{"type":"reach","aggregation":"sum","targetValue":400}"#, "2026-10-17"), Self.s1)] {
            #expect(quiet == "")
        }
        #expect(Self.pace(km, GoalStatus(type: "reach", indeterminate: true, stopped: ChallengeCountProblem(key: "hr", label: "Heart rate"))) == "")
    }

    @Test func paceInItsOwnWords() {
        func st(_ current: Double, _ target: Double) -> GoalStatus { Self.reach(current, target, met: current >= target) }
        let running: JSONObject = ["name": "Running", "inputMethod": "form", "entryMode": "workout", "sport": "run", "fields": B.columns("run")]
        func runs(_ start: String = "2026-10-01", _ end: String = "2026-10-31") -> ChallengeValue {
            Self.challenge("dataset", #"{"type":"reach","basis":"count","targetValue":20}"#, running, start, end)
        }
        #expect(Self.pace(runs(), st(6, 20)) == "Behind the pace, 1 run a day gets you there.")
        #expect(Self.pace(runs(), st(6, 20), withTarget: true) == "Behind the pace, 1 run a day reaches 20 runs.")
        #expect(Self.pace(runs(), st(5, 20), withTarget: true) == "Behind the pace, 1.1 runs a day reaches 20 runs.")
        #expect(Self.pace(runs(), st(14, 20), withTarget: true) == "On pace, 24 runs at this rate.")
        #expect(Self.pace(runs("2026-10-01T12:00:00.000Z", "2026-10-31T12:00:00.000Z"), st(6, 20), withTarget: true)
            == "Behind the pace, 1 run a day reaches 20 runs.")
        let last = B.cal.make(2026, 9, 31, 12)
        #expect(Self.pace(runs(), st(18, 20), .active, last, withTarget: true) == "Behind the pace, 2 runs today reaches 20 runs.")
        #expect(Self.pace(runs(), st(18, 20), .active, last) == "Behind the pace, 2 runs today gets you there.")
        let notes = Self.challenge("list", #"{"type":"reach","basis":"count","targetValue":20}"#, ["name": "Notes", "inputMethod": "note"])
        #expect(Self.pace(notes, st(6, 20), withTarget: true) == "Behind the pace, 1 entry a day reaches 20 entries.")
        let reading = Self.challenge("time", #"{"type":"reach","aggregation":"sum","targetValue":36000}"#, ["name": "Reading"])
        #expect(Self.pace(reading, st(10800, 36000), withTarget: true) == "Behind the pace, 3h 30m a week reaches 10h.")
        #expect(Self.pace(reading, st(30000, 36000)) == "On pace, 14h 21m at this rate.")
        let moving = Self.challenge("dataset", #"{"type":"reach","basis":"field","key":"moving","aggregation":"sum","targetValue":18000}"#, running)
        #expect(Self.pace(moving, st(3600, 18000), withTarget: true) == "Behind the pace, 2h a week reaches 5h.")
        let distance = Self.challenge("number", #"{"type":"reach","aggregation":"sum","targetValue":100000000}"#, Self.base)
        #expect(Self.pace(distance, st(20000, 100_000), withTarget: true) == "Behind the pace, 5.7 km a day reaches 100 km.")
        #expect(Self.pace(distance, st(20000, 100_000), withTarget: true, B.imperial) == "Behind the pace, 3.6 mi a day reaches 62.1 mi.")
        #expect(Self.pace(runs(), st(20, 20), withTarget: true) == "" && Self.pace(runs(), st(6, 20), .ended, withTarget: true) == "")
    }

    /// Node 22, en-US.
    @Test func paceEdges() {
        let sum = #"{"type":"reach","aggregation":"sum"}"#
        let km = Self.autumn(sum), last = B.cal.make(2026, 9, 31, 12)
        func at(_ current: Double?, _ target: Double?) -> String { Self.pace(km, Self.reach(current, target)) }
        #expect(Self.pace(km, GoalStatus(type: "project", met: false, current: 2, target: 5)) == "")
        #expect(Self.pace(km, GoalStatus(type: "reach", indeterminate: true)) == "" && Self.pace(km, Self.s6) == "")
        #expect(Self.pace(Self.autumn(#"{"type":"reach","aggregation":"latest"}"#), Self.reach(6, 20)) == "")
        #expect(at(5, 0) == "" && Self.pace(Self.autumn(sum, "2026-10-31", "2026-10-01"), Self.reach(6, 20)) == "")
        #expect(Self.pace(Self.autumn(sum, "2026-09-01", "2026-09-30"), Self.reach(6, 20)) == "")
        let list = Self.challenge("list", #"{"type":"reach","aggregation":"latest"}"#, ["inputMethod": "note"])
        #expect(Self.pace(list, Self.reach(6, 20)) == "Behind the pace, 1 entry a day gets you there.")
        #expect(at(16.98, 31) == "On pace." && at(16.9, 31) == "Behind the pace, 1 km a day gets you there.")
        #expect(at(0.5, 2) == "Behind the pace, 1.5 km in 14 days gets you there.")
        #expect(Self.pace(km, Self.reach(399, 400), .active, last) == "On pace, 1 km today gets you there.")
        #expect(Self.pace(km, Self.reach(399, 400), .active, last, withTarget: true) == "On pace, 1 km today reaches 400 km.")
        #expect(at(nil, 400) == "Behind the pace, 28.6 km a day gets you there." && at(150, nil) == "")
        // A window day no calendar holds says nothing (C-237); the JS prints "NaN months".
        #expect(Self.pace(Self.autumn(sum, "2026-10-01", "2026-13-45"), Self.reach(150, 400)) == "")
        #expect(Self.pace(Self.autumn(sum, "2026-00-01", "2026-10-31"), Self.reach(150, 400)) == "")
        #expect(at(150, 400) == "Behind the pace, 17.9 km a day gets you there.")
    }

    /// Two readings of a window, and a phase passed as a lifecycle (fact 5).
    @Test func phaseAsLifecycle() {
        func both(_ start: String, _ end: String) -> (phase: String?, lifecycle: String?) {
            let v = Self.window(start, end), w = R.challengeWindow(v, now: B.NOW, cal: B.cal)
            return (R.whenText(ChallengeLifecycle(Groups.phaseOf(v, now: B.NOW, cal: B.cal)), w),
                    R.whenText(Challenge.lifecycle(v, now: B.NOW, cal: B.cal), w))
        }
        // The last day: UTC midnight has ended what the reader's day has not.
        #expect(both("2026-10-01", "2026-10-18") == ("Ends today", nil))
        let v = Self.autumn(#"{"type":"reach","aggregation":"sum","targetValue":400}"#, "2026-10-01", "2026-10-18")
        let s = Self.reach(390, 400)
        #expect(Self.pace(v, s, ChallengeLifecycle(Groups.phaseOf(v, now: B.NOW, cal: B.cal)), withTarget: true) == "On pace, 10 km today reaches 400 km.")
        #expect(Self.pace(v, s, Challenge.lifecycle(v, now: B.NOW, cal: B.cal), withTarget: true) == "")
        #expect(both("2026-10-01", "2026-10-31") == ("13 days left", "13 days left") && both("2026-11-01", "2026-11-30") == ("Starts in 14 days", "Starts in 14 days"))
        #expect(both("2026-09-01", "2026-09-30") == (nil, nil) && both("2026-10-19", "2026-10-25") == ("Starts in 1 day", "Starts in 1 day"))
    }

    /// A tracker whose column went private reads nothing anywhere (P8.3).
    @Test func stopped() throws {
        let c = ChallengeTests.rideChallenge(ChallengeTests.bound("field", "hr")), t = ChallengeTests.ride("hrPriv", "private")
        let s = try #require(ChallengeTests.score(c, t, [ChallengeTests.rideRow(t, "a", "2026-10-05", 150)]))
        #expect(s.stopped != nil && R.readingText(s, fmt: Self.num) == "" && R.heroReading(s, fmt: Self.num) == HeroReading(big: nil))
        #expect(Self.pace(c.challenge, s) == "")
    }
}
