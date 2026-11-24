import Foundation
import Testing
import TrackerKit

/// 06 §5.15's readings (`Util/Social/Challenges/ChallengeReadings.swift`):
/// check-social-models' challengeView group at NOW_SOCIAL, then every row of
/// `js-challenges-readings.json`, its en-GB dates and its New York file.
@Suite struct ChallengeReadingsTests {
    private typealias X = JSChallengesFixture
    private typealias F = JSAnalyticsFixture

    private static let cal = X.london
    /// NOW_SOCIAL: Sunday 18 October 2026, 20:12 London.
    private static let now = cal.make(2026, 9, 18, 20, 12)
    private static let words = DateWords(locale: X.enUS, cal: cal)
    private static func num(_ x: Double) -> String { JSFormat.formatNum(x, locale: X.enUS) }

    private static func value(_ raw: JSONObject) -> ChallengeValue { ChallengeValue(raw: raw) }

    // S1, S3, S5, S6, S7 of 06 §5.15.
    private static let s1 = GoalStatus(type: "reach", met: false, progress: 0.67, current: 268, target: 400, unit: "km", direction: "increase")
    private static let s3 = GoalStatus(type: "reach", met: true, progress: 1, current: 420, target: 400, unit: "km", direction: "increase")
    private static let s5 = GoalStatus(type: "streak", met: false, current: 6, target: nil)
    private static let s6 = GoalStatus(type: "limit", met: false, current: 3600, target: 7200, unit: "")
    private static let s7 = GoalStatus(type: "reach", current: 42750, target: 0, unit: "ml")

    private static let october = value(["startDate": "2026-10-01", "endDate": "2026-10-31"])
    private static var w: ChallengeWindow { ChallengeReadings.challengeWindow(october, now: now, cal: cal) }
    private static var up: ChallengeWindow {
        ChallengeReadings.challengeWindow(value(["startDate": "2026-11-01T00:00:00.000Z", "endDate": "2026-11-30"]), now: now, cal: cal)
    }

    // MARK: - 06 §5.15

    @Test func clamp01() {
        #expect(ChallengeReadings.clamp01(1.4) == 1)
        #expect(ChallengeReadings.clamp01(-2) == 0)
        #expect(ChallengeReadings.clamp01(.nan) == 0)
        #expect(ChallengeReadings.clamp01(0.25) == 0.25)
    }

    @Test func theWindowInWholeDays() {
        #expect(Self.w == ChallengeWindow(totalDays: 31, daysElapsed: 18, daysLeft: 13, startsInDays: nil))
        #expect(Self.up.startsInDays == 14)
        #expect(Self.up.totalDays == 30)
        let window = { (raw: JSONObject) in ChallengeReadings.challengeWindow(Self.value(raw), now: Self.now, cal: Self.cal) }
        #expect(window(["startDate": "2026-10-31", "endDate": "2026-10-01"]).totalDays == nil, "an inverted window has no days")
        #expect(window(["startDate": "2026-10-18", "endDate": "2026-10-18"]) == ChallengeWindow(totalDays: 1, daysElapsed: 1, daysLeft: 0))
        #expect(window(["startDate": "2026-10-19", "endDate": "2026-10-25"]) == ChallengeWindow(totalDays: 7, daysElapsed: 1, daysLeft: 7, startsInDays: 1))
        #expect(window(["startDate": "2026-10-01", "endDate": "2026-10-10"]) == ChallengeWindow(totalDays: 10, daysElapsed: 10, daysLeft: 0))
        #expect(window(["startDate": "2026-10-19"]) == ChallengeWindow(startsInDays: 1))
        #expect(ChallengeReadings.challengeWindow(nil, now: Self.now, cal: Self.cal) == ChallengeWindow())
    }

    @Test func readings() {
        #expect(ChallengeReadings.readingText(Self.s1, fmt: Self.num) == "268 of 400 km")
        #expect(ChallengeReadings.readingText(Self.s7, fmt: Self.num) == "42,750 ml", "a 0 target is not a target")
        #expect(ChallengeReadings.heroReading(nil, fmt: Self.num).big == nil)
        #expect(ChallengeReadings.readingText(nil, fmt: Self.num) == "")
        #expect(ChallengeReadings.heroReading(Self.s1, fmt: Self.num) == HeroReading(big: "268 of 400", unit: "km", paired: true))
    }

    @Test func thePaceLine() {
        let pace = { (s: GoalStatus?, lc: ChallengeLifecycle, w: ChallengeWindow?) in ChallengeReadings.paceLine(s, lifecycle: lc, window: w, fmt: Self.num) }
        #expect(pace(Self.s1, .active, Self.w) == "On pace for 461.56 · 10.15/day to stay ahead")
        #expect(pace(Self.s3, .active, Self.w) == "Goal met")
        #expect(pace(Self.s1, .ended, Self.w) == "Ended, final 268")
        #expect(pace(Self.s1, .upcoming, Self.w) == nil)
        #expect(pace(Self.s5, .active, Self.w) == nil, "a streak has no projection")
        let project = GoalStatus(type: "project", met: false, current: 2, target: 5, unit: "milestones")
        #expect(pace(project, .active, ChallengeWindow(totalDays: 10, daysElapsed: 4, daysLeft: 6)) == "On pace for 5 · 0.5/day to stay ahead")
        let reach = GoalStatus(type: "reach", current: 1, target: 5)
        #expect(pace(reach, .active, ChallengeWindow(totalDays: 10, daysElapsed: 4, daysLeft: 0)) == "On pace for 2.5 · 4/day to hit it")
        #expect(pace(GoalStatus(type: "reach", indeterminate: true), .active, Self.w) == nil)
        #expect(pace(GoalStatus(type: "reach", current: .nan, target: 4), .ended, Self.w) == "Ended", "a current that is no number")
        #expect(pace(Self.s1, .active, nil) == nil, "no window")
    }

    @Test func aTimeChallengeReadsAsADuration() {
        let duration = ChallengeReadings.valueFormatter(substrate: "time", status: Self.s6, locale: X.enUS)
        #expect(duration(3960) == "1h 06m")
        #expect(duration(1234) == DurationText.formatDurationPadded(1234))
        let plain = ChallengeReadings.valueFormatter(substrate: "time", status: Self.s5, locale: X.enUS)
        #expect(plain(3960) == "3,960")
        #expect(ChallengeReadings.readingText(Self.s6, fmt: duration) == "1h of 2h")
        #expect(DurationText.formatDurationPadded(3960) == "1h 06m")
    }

    @Test func theCountAndWhenItRuns() {
        #expect(ChallengeReadings.challengeCount(total: 1, active: 0, joined: 0) == "1 challenge")
        #expect(ChallengeReadings.challengeCount(total: 3, active: 2, joined: 1) == "3 challenges · 2 running · 1 joined")
        #expect(ChallengeReadings.whenText(.active, Self.w) == "13 days left")
        #expect(ChallengeReadings.whenText(.upcoming, Self.up) == "Starts in 14 days")
        #expect(ChallengeReadings.whenText(.upcoming, ChallengeWindow(startsInDays: 1)) == "Starts in 1 day")
        #expect(ChallengeReadings.whenText(.active, ChallengeWindow(daysLeft: 0)) == "Ends today")
        #expect(ChallengeReadings.whenText(.ended, Self.w) == nil)
        #expect(ChallengeReadings.whenText(.active, ChallengeWindow(daysLeft: nil)) == nil)
    }

    @Test func datesAndTheWindowText() {
        #expect(ChallengeReadings.windowText(nil, words: Self.words) == "")
        #expect(ChallengeReadings.windowText(Self.value([:]), words: Self.words) == "")
        let range = ChallengeReadings.windowText(Self.october, words: Self.words)
        #expect(range.contains(" – ") && !range.contains("\u{2014}"), "an en dash, never an em dash")

        let gb = DateWords(locale: X.enGB, cal: Self.cal)
        #expect(ChallengeReadings.fmtDate("2026-10-01T12:00:00.000Z", words: gb) == "1 Oct")
        #expect(ChallengeReadings.fmtDate("2026-10-01T12:00:00.000Z", withYear: true, words: gb) == "1 Oct 2026")
        let both = Self.value(["startDate": "2026-10-01T12:00:00.000Z", "endDate": "2026-10-31T12:00:00.000Z"])
        #expect(ChallengeReadings.windowText(both, words: gb) == "1 Oct – 31 Oct")

        #expect(ChallengeReadings.fmtDate("2026-10-01", words: Self.words) == "Oct 1")
        #expect(ChallengeReadings.fmtDate("2026-10-01T12:00:00.000Z", withYear: true, words: Self.words) == "Oct 1, 2026")
        #expect(ChallengeReadings.fmtDate("", words: Self.words) == "")
        #expect(ChallengeReadings.fmtDate(nil, words: Self.words) == "")
        #expect(ChallengeReadings.fmtDate("nope", words: Self.words) == "Invalid Date")
        let newYork = DateWords(locale: X.enUS, cal: X.newYork)
        #expect(ChallengeReadings.fmtDate("2026-10-01", words: newYork) == "Sep 30", "a date alone is midnight UTC")
    }

    // MARK: - The fixtures

    @Test func everyReadingAsTheJSAnswers() throws {
        let fixture = try X.load("js-challenges-readings")
        var rows = Mismatches()

        for cells in try F.lists(fixture["clamp"]) {
            let x = try F.number(cells[0])
            rows.checkNumber(ChallengeReadings.clamp01(x), try F.num(cells[1]), "clamp01(\(x))")
        }
        try Self.checkWindows(fixture, cal: X.london, &rows)

        let statuses = try F.list(fixture["statuses"]).map(X.status)
        let fmts: [String: (Double) -> String] = ["num": Self.num, "duration": { DurationText.formatDurationPadded($0) }]
        for cells in try F.lists(fixture["readings"]) {
            let s = statuses[try F.int(cells[0])]
            let f = try F.string(cells[1])
            let fmt = try #require(fmts[f])
            let h = ChallengeReadings.heroReading(s, fmt: fmt)
            let name = "status \(try F.int(cells[0])) \(f)"
            rows.checkText(h.big, cells[2].stringValue, "\(name) big")
            rows.checkText(h.unit, try F.string(cells[3]), "\(name) unit")
            rows.check(h.paired, try F.bool(cells[4]), "\(name) paired")
            rows.checkText(ChallengeReadings.readingText(s, fmt: fmt), try F.string(cells[5]), "\(name) readingText")
        }
        let paceWindows = try F.list(fixture["paceWindows"]).map(X.window)
        for cells in try F.lists(fixture["pace"]) {
            let s = statuses[try F.int(cells[0])]
            let lc = try X.lifecycle(cells[1])
            let w = paceWindows[try F.int(cells[2])]
            let name = "pace status \(try F.int(cells[0])) \(lc) window \(try F.int(cells[2]))"
            rows.checkText(ChallengeReadings.paceLine(s, lifecycle: lc, window: w, fmt: Self.num), cells[3].stringValue, name)
            rows.checkText(ChallengeReadings.paceLine(s, lifecycle: lc, window: w, fmt: { DurationText.formatDurationPadded($0) }),
                           cells[4].stringValue, "\(name) duration")
        }
        for row in try F.rows(fixture["formatter"]) {
            let s = statuses[try F.int(row["s"])]
            let f = ChallengeReadings.valueFormatter(substrate: X.text(row["sub"]), status: s, locale: X.enUS)
            // The two formatters differ at 3960: "1h 06m" and "3,960".
            let kind = f(3960) == "1h 06m" ? "duration" : f(3960) == "3,960" ? "num" : "other"
            rows.checkText(kind, try F.string(row["r"]), "valueFormatter \(row)")
        }
        for cells in try F.lists(fixture["counts"]) {
            let (t, a, j) = (try F.int(cells[0]), try F.int(cells[1]), try F.int(cells[2]))
            rows.checkText(ChallengeReadings.challengeCount(total: t, active: a, joined: j), try F.string(cells[3]), "challengeCount(\(t), \(a), \(j))")
        }
        let whenWindows = try F.list(fixture["whenWindows"]).map(X.window)
        for cells in try F.lists(fixture["when"]) {
            let lc = try X.lifecycle(cells[0])
            let wi = try F.int(cells[1])
            rows.checkText(ChallengeReadings.whenText(lc, whenWindows[wi]), cells[2].stringValue, "whenText(\(lc), \(wi))")
        }
        try Self.checkDates(fixture, words: Self.words, &rows)
        rows.report("js-challenges-readings")
        X.note("readings", rows)
    }

    @Test func theDatesInEnGB() throws {
        var rows = Mismatches()
        try Self.checkDates(try X.load("js-challenges-readings-gb"), words: DateWords(locale: X.enGB, cal: X.london), &rows)
        rows.report("js-challenges-readings-gb")
    }

    @Test func theDatesAndTheWindowInNewYork() throws {
        let fixture = try X.load("js-challenges-new-york")
        var rows = Mismatches()
        try Self.checkDates(fixture, words: DateWords(locale: X.enUS, cal: X.newYork), &rows)
        try Self.checkWindows(fixture, cal: X.newYork, &rows)
        rows.report("js-challenges-new-york readings")
    }

    // MARK: - Shared

    private static func checkWindows(_ fixture: JSONObject, cal: JSCalendar, _ rows: inout Mismatches) throws {
        let windows = try F.list(fixture["windowsIn"]).map { $0.objectValue.map(ChallengeValue.init(raw:)) }
        let nows = try F.list(fixture["nows"]).map(X.instant)
        for cells in try F.lists(fixture["win"]) {
            let (wi, ni) = (try F.int(cells[0]), try F.int(cells[1]))
            let got = ChallengeReadings.challengeWindow(windows[wi], now: nows[ni], cal: cal)
            let want = ChallengeWindow(totalDays: X.int(cells[2]), daysElapsed: X.int(cells[3]), daysLeft: X.int(cells[4]), startsInDays: X.int(cells[5]))
            rows.check(got, want, "challengeWindow(\(fixture["windowsIn"]?.arrayValue?[wi] ?? .null), \(JSCoreFixture.ms(nows[ni])))")
        }
    }

    /// The dates compared exactly but for what ICU versions write differently
    /// in a date (`JSChallengesFixture.dateWords`: the kind of space, `Sept`).
    private static func checkDates(_ fixture: JSONObject, words: DateWords, _ rows: inout Mismatches) throws {
        for row in try F.rows(fixture["dates"]) {
            let got = ChallengeReadings.fmtDate(X.text(row["iso"]), withYear: row["withYear"]?.boolValue ?? false, words: words)
            rows.checkText(X.dateWords(got), X.dateWords(try F.string(row["r"])), "fmtDate \(row)")
        }
        for row in try F.rows(fixture["texts"]) {
            let v = row["v"]?.objectValue.map(ChallengeValue.init(raw:))
            let got = ChallengeReadings.windowText(v, withYear: row["withYear"]?.boolValue ?? false, words: words)
            rows.checkText(X.dateWords(got), X.dateWords(try F.string(row["r"])), "windowText \(row)")
        }
    }
}
