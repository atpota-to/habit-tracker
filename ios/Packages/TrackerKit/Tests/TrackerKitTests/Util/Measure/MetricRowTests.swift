// MetricRow against `src/screens/tracker/settings/MetricsEditor.jsx`: the
// vectors of docs/ios/port/12-screens-trackers.md §10.6.1.

import Testing
@testable import TrackerKit

@Suite struct MetricRowTests {
    static func row(_ t: TrackerRef, _ key: String, _ system: UnitSystem = .metric) -> MetricRow {
        MetricRow(FormsFixture.byKey(FormsFixture.metrics(t), key)!, spec: t, system: system)
    }

    static func row(_ t: TrackerRef, metric: String, _ system: UnitSystem = .metric) -> MetricRow {
        MetricRow(FormsFixture.metrics("[\(metric)]")[0], spec: t, system: system)
    }

    static func labels(_ c: MetricRow.Choice?) -> [String]? { c?.options.map(\.label) }

    @Test func itsNameAndItsID() {
        #expect(Self.row(FormsFixture.metricRide, "longest-ride").name == "Longest ride")
        let nameless = Self.row(FormsFixture.metricRun, metric: #"{"key":"a","label":" ","basis":"value","aggregation":"sum","period":"month"}"#)
        #expect(nameless.name == "This month’s distance")
        let ids = MetricRow.ids(FormsFixture.metrics(#"[{"key":"a"},{},{"key":"a"},{"key":""}]"#))
        #expect(ids == ["a", "#1", "a#2", "#3"])
    }

    @Test func whatItCounts() {
        #expect(Self.labels(Self.row(FormsFixture.metricRun, "days").counts) == ["The amount", "Days logged"])
        #expect(Self.labels(Self.row(FormsFixture.metricStrength(), "heaviest").counts) == ["Sets", "Reps", "Weight", "Volume", "Rows"])
        #expect(Self.labels(Self.row(FormsFixture.metricReading, "fiction-week").counts) == ["Time", "Sessions"])
        #expect(Self.labels(Self.row(FormsFixture.metricRide, "speed").counts) == ["Distance", "Moving time", "Rows", "Pace", "Speed"])
    }

    /// A choice that is gone is listed first, disabled, and says why.
    @Test func aBrokenChoice() {
        let gone = Self.row(FormsFixture.metricStrength(), metric: #"{"key":"a","basis":"field","field":"height","aggregation":"max","period":"all"}"#)
        #expect(gone.counts.options.first?.label == "Its column is gone" && gone.counts.options.first?.disabled == true)
        #expect(gone.counts.value == gone.counts.options.first?.value && gone.counts.options.count == 6)
        #expect(gone.target == nil)
        let shelf = Self.row(FormsFixture.metricReading, metric: #"{"key":"a","basis":"value","choice":"Poetry","aggregation":"sum","period":"week"}"#)
        #expect(Self.labels(shelf.category) == ["Its category is gone", "Any category", "Fiction", "Non-fiction"])
        let later = Self.row(FormsFixture.metricRun, metric: #"{"key":"a","basis":"value","aggregation":"median","period":"decade"}"#)
        #expect(Self.labels(later.over)?.first == "Choose one" && Self.labels(later.how)?.first == "Choose one")
    }

    @Test func categoryAndHow() {
        let fiction = Self.row(FormsFixture.metricReading, "fiction-week")
        #expect(fiction.category?.value == "Fiction" && Self.labels(fiction.category) == ["Any category", "Fiction", "Non-fiction"])
        #expect(Self.row(FormsFixture.metricRun, "days").category == nil)
        // None to choose from, and none chosen.
        let bare = FormsFixture.changed(FormsFixture.metricReading, #"{"categories":[]}"#)
        #expect(Self.row(bare, metric: #"{"key":"a","basis":"value","aggregation":"sum","period":"week"}"#).category == nil)
        #expect(Self.labels(fiction.how) == ["Total", "Average", "Most", "Least", "Latest"])
        // A count's and a ratio's go without saying.
        #expect(Self.row(FormsFixture.metricRun, "days").how == nil)
        #expect(Self.row(FormsFixture.metricRide, "speed").how == nil)
        #expect(Self.labels(fiction.over) == ["Today", "This week", "This month", "This year", "All time"])
        // A Total of temperatures stays named.
        let warm = FormsFixture.tracker(.number, "t", #"{"name":"Room","inputMethod":"value","dimension":"temperature","unit":"K","scale":2}"#)
        let total = Self.row(warm, metric: #"{"key":"a","basis":"value","aggregation":"sum","period":"week"}"#)
        #expect(total.how?.options.first?.label == "Total" && total.how?.options.first?.disabled == true)
    }

    @Test func aFiguresTarget() throws {
        let week = try #require(Self.row(FormsFixture.metricRide, "week-distance").target)
        #expect(week.direction == .increase)
        guard case .figure(let km, let stepper, let signed)? = week.amount else { return #expect(Bool(false)) }
        #expect(km == 60 && !signed && stepper.step == 0.1 && stepper.decimals == 2 && stepper.min == 0.1 && stepper.unit == "km")
        guard case .figure(let speed, let by, _)? = Self.row(FormsFixture.metricRide, "speed").target?.amount else { return #expect(Bool(false)) }
        #expect(speed == 25 && by.step == 0.1 && by.decimals == 1 && by.unit == "km/h")
        guard case .figure(let days, let one, _)? = Self.row(FormsFixture.metricRun, "days").target?.amount else { return #expect(Bool(false)) }
        #expect(days == 12 && one.step == 1 && one.decimals == 0 && one.min == 1)
        // What a source counts goes in one, as in the goal's stepper.
        let posts = FormsFixture.tracker(.number, "posts", #"{"name":"Posts","inputMethod":"value","unit":"posts","connection":{"collection":"app.bsky.feed.post","metric":"count"}}"#)
        let most = Self.row(posts, metric: #"{"key":"m","basis":"value","aggregation":"max","period":"week","goal":{"type":"reach","direction":"decrease","targetValue":1}}"#)
        guard case .figure(1, let post, _)? = most.target?.amount else { return #expect(Bool(false)) }
        #expect(post.unit(for: 1) == "post" && post.unit(for: 2) == "posts")
        #expect(Self.row(FormsFixture.metricRide, "longest-ride").target == MetricRow.Target(direction: MetricTargetDirection.none, amount: nil))
    }

    /// A pace reads 2:30 per km, and is never nothing.
    @Test func aPacesTarget() {
        guard case .pace(let p, let per)? = Self.row(FormsFixture.metricRide, "pace").target?.amount else { return #expect(Bool(false)) }
        #expect(p.large == 2 && p.small == 30 && per == "km" && p.largeMin == 0 && p.smallMin == 0)
        #expect(p.with(large: 5) == 330 && p.with(small: 0) == 120)
        guard case .pace(_, let mile)? = Self.row(FormsFixture.metricRide, "pace", .imperial).target?.amount else { return #expect(Bool(false)) }
        #expect(mile == "mi")
        let swim = TrackerForm.pickSport(TrackerForm.pickKind(.empty, .workout, viewer: FormsFixture.metric), "swim", system: .metric)
        let pool = FormsFixture.tracker(.dataset, "swim", FormsFixture.built(swim))
        let pace = Self.row(pool, metric: #"{"key":"p","basis":"ratio","field":"moving","over":"distance","aggregation":"sum","period":"month","goal":{"type":"reach","targetValue":1500000,"direction":"decrease"}}"#)
        guard case .pace(_, let hundred)? = pace.target?.amount else { return #expect(Bool(false)) }
        #expect(hundred == "100 m")
    }

    @Test func aTimesTarget() {
        func time(_ seconds: Int, _ period: String) -> (MetricRow.Pair, Double)? {
            let r = Self.row(FormsFixture.metricReading, metric: #"{"key":"a","basis":"value","aggregation":"sum","period":"\#(period)","goal":{"type":"reach","targetValue":\#(seconds),"direction":"increase"}}"#)
            guard case .time(let pair, let most)? = r.target?.amount else { return nil }
            return (pair, most)
        }
        let week = time(3600, "week")
        #expect(week?.0.large == 1 && week?.0.small == 0 && week?.1 == 168)
        // Each stops at its first step while the other is at 0.
        #expect(week?.0.largeMin == 1 && week?.0.smallMin == 0)
        #expect(time(1500, "day").map { $0.0.smallMin } == 5 && time(1500, "day")?.1 == 24)
        #expect(time(5400, "all")?.0.with(large: 2) == 9000 && time(5400, "all")?.1 == 9999)
    }

    @Test func itsWords() {
        let r = Self.row(FormsFixture.metricRide, "longest-ride")
        #expect(r.movedWords(to: 1, of: 4) == "Longest ride moved to 2 of 4.")
        #expect(r.removedWords == "Removed Longest ride")
        #expect(MetricRow.directions.map(\.label) == ["No target", "At least", "At most"])
    }
}
