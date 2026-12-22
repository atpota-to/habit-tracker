// A tracker's month and a number's week on its page (docs/ios/port/
// 05-utils-trackers.md §5.5, §5.5.1; check-trackers.mjs). UTC, Sunday 18
// October 2026, 20:20.

import Foundation
import Testing
@testable import TrackerKit

@Suite struct TrackerPageMonthTests {
    typealias B = PageBench
    private let bench = PageBench.metric
    private func day(_ month: Int, _ day: Int) -> Date { B.utc.make(2026, month - 1, day, 12, 0) }

    @Test func runsOctober() throws {
        let a = try PageAccount.load("default")
        let m = try bench.month(a.t("Run"), a.e("Run"))
        #expect(m == MonthModel(key: "2026-10", name: "October", year: 2026, days: 31, startWeekday: 3, done: [2, 4, 7, 9, 11, 15, 17],
                                today: 18, meta: "47.6 km · 7 days", hasPrev: true, hasNext: false))
        #expect(try bench.month(a.t("Run"), a.e("Run"), withoutTotal: true).meta == "7 days")
        let september = try bench.month(a.t("Run"), a.e("Run"), day(9, 10))
        #expect(september.today == nil && september.hasNext && september.startWeekday == 1 && september.days == 30)
        #expect(try bench.month(a.t("Run"), a.e("Run"), day(9, 10), withoutTotal: true) == september, "the tile reads this month only")
        #expect(try bench.month(a.t("Run"), a.e("Run"), day(11, 3)).today == 0, "a month ahead")
    }

    @Test func aMonthsWords() throws {
        let a = try PageAccount.load("default")
        func meta(_ name: String) throws -> String { try bench.month(a.t(name), a.e(name)).meta }
        #expect(try meta("Reading") == "7h 55m · 10 days")
        #expect(try bench.month(a.t("Reading"), a.e("Reading"), withoutTotal: true).meta == "10 days")
        #expect(try meta("Garden log") == "5 notes" && meta("Strength") == "7 sessions" && meta("Stretch") == "13 days done")
        #expect(try meta("Mood") == "Average 3.2 · 17 days")
        for name in ["Run", "Reading", "Garden log", "Strength", "Stretch", "Mood"] {
            #expect(try bench.month(a.t(name), []).meta == "", "nothing ever logged: the head and the history say so")
        }
        #expect(try bench.month(a.t("Run"), [B.day("2026-09-02", 50)]).meta == "Nothing yet")
        let c = try PageAccount.load("connected")
        #expect(try bench.month(c.t("Posts"), c.e("Posts")).meta == "20 posts · 11 days")
        #expect(try bench.month(c.t("Posts"), [B.entry(["date": "2026-10-18", "value": 1, "auto": true])]).meta == "1 post · 1 day")
        let j = try PageAccount.load("journal")
        #expect(try bench.month(j.t("Sky"), j.e("Sky")).meta.hasSuffix("picks"))
    }

    @Test func aMeasuredMonth() throws {
        let a = try PageAccount.load("default")
        let runs = try B.scaled(a.e("Run"), by: 100_000), weights = try B.scaled(a.e("Weight"), by: 1000)
        #expect(bench.month(B.mRun(), runs).meta == "47.60 km · 7 days")
        #expect(PageBench.imperial.month(B.mRun(), runs).meta == "29.58 mi · 7 days")
        #expect(bench.month(Self.weight, weights).meta == "Average 71.9 kg · 18 days")
    }

    private static let weight = B.record("number", "w", ["name": "Weight", "inputMethod": "value", "dimension": "mass", "unit": "g",
                                                         "scale": 1], did: B.me)

    @Test func aWorkoutsMonth() {
        let run = B.workout(), runs = B.runs
        #expect(bench.month(run, runs).meta == "63.2 km · 9 runs" && bench.month(run, runs, withoutTotal: true).meta == "9 runs")
        #expect(bench.month(run, runs, day(9, 15), withoutTotal: true).meta == "29.1 km · 2 runs")
        #expect(bench.month(run, runs, day(8, 15)).meta == "No runs yet" && bench.month(run, []).meta == "")
        #expect(bench.month(B.priv, B.undistanced).meta == "9 runs", "held: the count")
        #expect(bench.month(B.priv, B.undistanced, context: B.read).meta == "9 runs", "read, and no row says one")
        #expect(bench.month(B.timed, B.undistanced).meta == "9 runs")
        #expect(PageBench.imperial.month(run, runs).meta == "39.27 mi · 9 runs")
        #expect(bench.month(B.workout("ride", "Cycling"), B.rides).meta == "71.2 km · 2 rides")
    }

    @Test func aMonthFromAnother() {
        func key(_ from: String, _ by: Int) -> String? {
            TrackerPage.shiftMonth(from, by: by, cal: B.utc).map { bench.month(B.mRun(), [], $0).key }
        }
        #expect(key("2026-10", -1) == "2026-09" && key("2026-01", -1) == "2025-12" && key("2026-12", 1) == "2027-01")
        #expect(key("2026-10", 0) == "2026-10" && key("nonsense", 1) == nil)
    }

    // MARK: The week

    @Test func aWeeksRows() throws {
        let a = try PageAccount.load("default")
        func said(_ rows: [StatRow]) -> [String] { rows.map { "\($0.label) \($0.value)" } }
        #expect(try said(bench.stats(a.t("Run"), a.e("Run"))) == ["Total 14.1 km", "Best day 8.0 km", "Days logged 2 of 7"])
        #expect(try bench.stats(a.t("Weight"), a.e("Weight")).first?.label == "Average", "a measurement never totals")
        let c = try PageAccount.load("connected")
        let posts = try bench.stats(c.t("Posts"), c.e("Posts"))
        #expect(posts.map(\.label) == ["Total", "Best day", "Days logged"] && posts[0].value == "12 posts")
        let one = try bench.stats(c.t("Posts"), [B.entry(["date": "2026-10-18", "value": 1, "auto": true])])
        #expect(one[0].value == "1 post" && one[1].value == "1 post")
    }

    @Test func aMeasuredWeeksRows() throws {
        let a = try PageAccount.load("default")
        #expect(try bench.stats(B.mRun(), B.scaled(a.e("Run"), by: 100_000)).map(\.value) == ["14.10 km", "8.00 km", "2 of 7"])
        let weights = try B.scaled(a.e("Weight"), by: 1000)
        let rows = bench.stats(Self.weight, weights)
        #expect(rows[1].value == "71.4 to 71.9 kg")
        let words = DateWords(locale: B.en, cal: B.utc)
        #expect(rows[0].value == Readings(cal: B.utc, locale: B.en, words: words, viewer: bench.viewer)
            .weekNumberFigures(Self.weight, entries: weights, window: Dates(cal: B.utc, words: words)
                .weekWindow(anchor: bench.now, now: bench.now), now: bench.now).mean)
    }
}
