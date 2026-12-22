// docs/ios/port/12-screens-trackers.md §10.6.1 and §5.4: the rows Node
// 22 printed over the preview harness's accounts (`--variant metrics`,
// `private-fields` and the plain one), Sunday 18 October 2026, 20:20, metric.

import Foundation
import Testing
@testable import TrackerKit

@Suite struct MetricVectorsTests {
    typealias A = PreviewAccount
    static let us = Locale(identifier: "en_US")
    static let viewer = UnitsViewer(system: .metric, did: StoreVectors.me)
    /// The metrics account's own day: 20:20 in UTC.
    static let cal = PageBench.utc, now = PageBench.metric.now
    static let form = MetricForm(core: TrackerMetrics(cal: cal, locale: us, words: DateWords(locale: us, cal: cal)))

    static func rows(_ alex: PageAccount, _ name: String) throws -> [String] {
        let t = try alex.t(name), entries = try alex.e(name)
        return FormsFixture.metrics(t).map { metric in
            "\(MetricRow(metric, spec: t, system: .metric).name) · \(form.metricRowMeta(t, entries: entries, metric, now: now, system: .metric))"
        }
    }

    static func adding(_ t: TrackerRef, _ entries: [EntryRef], _ list: [MetricDef]) -> AddedMetric? {
        form.addMetric(t, list, entries: entries, now: now, viewer: viewer)
    }

    @Test func eachRowReadsItsFigure() throws {
        let alex = try PageAccount.load("metrics")
        #expect(try Self.rows(alex, "Run") == ["This month · 47.6 km", "Longest day · 10.0 km all time"])
        #expect(try Self.rows(alex, "Strength") == ["This week’s volume · 6,625 kg", "Heaviest · 107.5 kg all time"])
        #expect(try Self.rows(alex, "Reading") == ["Fiction this week · 2h 37m"])
        #expect(try Self.rows(alex, "Ride") == ["This week’s distance · 57.50 km", "Longest ride · 44.30 km all time",
                                                "Speed · 22.5 km/h all time", "Pace · 2:35 /km this month"])
    }

    @Test func whatEachOffersToCount() throws {
        let alex = try PageAccount.load("metrics")
        func counts(_ name: String) throws -> [String] {
            let t = try alex.t(name)
            return try #require(FormsFixture.metrics(t).first.map { MetricRow($0, spec: t, system: .metric) }).counts.options.map(\.label)
        }
        #expect(try counts("Run") == ["The amount", "Days logged"])
        #expect(try counts("Strength") == ["Sets", "Reps", "Weight", "Volume", "Rows"])
        #expect(try counts("Reading") == ["Time", "Sessions"])
        #expect(try counts("Ride") == ["Distance", "Moving time", "Rows", "Pace", "Speed"])
    }

    @Test func whatAddAdds() throws {
        let alex = try PageAccount.load("metrics")
        let firsts = ["Run": "This year’s total", "Strength": "This week’s sets", "Reading": "This month’s time",
                      "Ride": "This month’s distance", "Water": "This week’s total"]
        for (name, label) in firsts {
            let t = try alex.t(name)
            let entries = try alex.e(name)
            #expect(Self.adding(t, entries, FormsFixture.metrics(t))?.added.label == label, "\(name)")
        }
        // Eight presses on a Strength with none, and the ninth.
        let strength = FormsFixture.changed(try alex.t("Strength"), #"{"metrics":null}"#), entries = try alex.e("Strength")
        var list: [MetricDef] = []
        for _ in 0 ..< 8 { list = try #require(Self.adding(strength, entries, list)).metrics }
        #expect(list.map(\.label) == ["This week’s sets", "This month’s sets", "This year’s sets", "Total sets", "Today’s sets",
                                      "This week’s reps", "This month’s reps", "This year’s reps"])
        #expect(Self.adding(strength, entries, list) == nil)
    }

    @Test func aFirstTargetStartsOnItsBest() throws {
        let alex = try PageAccount.load("metrics")
        let ride = try alex.t("Ride")
        let longest = try #require(FormsFixture.metrics(ride).first { $0.label == "Longest ride" })
        let aimed = Self.form.startTarget(ride, entries: try alex.e("Ride"), longest, direction: .increase, now: Self.now, system: .metric)
        #expect(aimed.raw["goal"]?.objectValue?["targetValue"] == 44_300_000)
        guard case .figure(let km, _, _)? = MetricRow(aimed, spec: ride, system: .metric).target?.amount else {
            return #expect(Bool(false))
        }
        #expect(km == 44.3)
        // Reading with its shelf taken away: no column or total goes, only what counted it.
        let reading = try alex.t("Reading")
        var draft = TrackerForm.draftFromTracker(reading, viewer: Self.viewer, cal: Self.cal)
        draft.config.categories = (draft.config.categories ?? []).filter { $0 != "Fiction" }
        #expect(TrackerForm.removedParts(reading, draft, viewer: Self.viewer) == RemovedParts(metrics: ["Fiction this week"]))
    }

    @Test func whoSeesEach() throws {
        let alex = try PreviewAccount("metrics,private-fields")
        func line(_ name: String, _ label: String) throws -> String {
            let t = try alex.tracker(name)
            let metric = try #require(FormsFixture.metrics(t).first { $0.label == label }, "\(label)")
            return MetricForm.metricPrivacyLine(t, metric, name: MetricRow(metric, spec: t, system: .metric).name)
        }
        #expect(try line("Strength", "This week’s volume") == "This week’s volume uses Sets, Reps and Weight, and all three are public.")
        #expect(try line("Strength", "Heaviest") == "Heaviest uses Weight, which is public.")
        #expect(try line("Ride", "Speed") == "Speed uses Distance and Moving time, and both are public.")
        #expect(try line("Ride", "Average heart rate")
            == "Average heart rate uses Heart rate, which is private. Its name and target stay in the public record.")
        #expect(try line("Ride", "Calories this week") == "Calories this week uses Calories, which is off your profile.")
    }

    /// §5.4: a 90-day calendar's words; one note a day needs no busiest day.
    @Test func aCalendarInWords() throws {
        let alex = try PreviewAccount()
        func alt(_ name: String) throws -> String {
            let t = try alex.tracker(name)
            let widget = StoreVectors.row("dashboard.widget", "w", StoreVectors.object(#"{"type":"heatmap","config":{"rangeDays":90}}"#))
            return Dashboard.widgetTile(widget, tracker: t, entries: alex.entries(t), viewer: Self.viewer, now: A.now, cal: A.cal, locale: Self.us).alt
        }
        #expect(try alt("Garden log") == "Calendar of 13 weeks: 15 of 91 days logged")
        #expect(try alt("Run") == "Calendar of 13 weeks: 23 of 91 days logged, the most 10 km in a day")
    }
}
