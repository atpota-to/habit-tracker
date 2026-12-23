// The pure Health maths (docs/ios/port/20-healthkit.md §4 to §6, §9, §11):
// the metric ids and their rules, the mapping table, sync ids, the time a set
// of samples covers, the mood scale and the units a figure is stored in. The
// workout rows of §11 are `HealthWorkoutTests` and `WorkoutRoute`'s.
// Europe/London unless a row says otherwise.

import Foundation
import Testing
@testable import TrackerKit

@Suite struct HealthLogicTests {
    static let london = MetricsTests.london

    static func at(_ iso: String) -> Date { JSDate.parse(iso, cal: london)! }
    static func span(_ a: String, _ b: String) -> DateInterval { DateInterval(start: at(a), end: at(b)) }

    // MARK: Metric ids (§4)

    @Test func metricIds() {
        #expect(HealthMetric.allCases.map(\.rawValue) == [
            "steps", "walkingRunningDistance", "activeEnergy", "exerciseMinutes", "standHours", "flightsClimbed",
            "bodyMass", "bodyFat", "restingHeartRate", "hrvSDNN", "hrvRMSSD", "bloodPressure",
            "water", "caffeine", "alcoholicDrinks", "mindfulSession", "sleep", "workout", "stateOfMind",
            "menstrualFlow", "menopausalState", "toothbrushing",
        ])
        #expect(HealthMetric(rawValue: "bleedingAfterMenopause") == nil)
    }

    @Test func whatTheAppMayWrite() {
        #expect(HealthMetric.allCases.filter(\.isWritable) == [
            .bodyMass, .bodyFat, .bloodPressure, .water, .caffeine, .alcoholicDrinks, .mindfulSession, .workout,
            .stateOfMind, .menstrualFlow, .menopausalState, .toothbrushing,
        ])
        #expect(HealthMetric.steps.directions == [.read])
        #expect(HealthMetric.water.directions == [.read, .write, .both])
    }

    // MARK: The mapping table (§9)

    struct Row: Hashable { var id, metric, substrate, input, aggregation, direction, unit: String; var scale: Int }

    @Test func theMappingTable() {
        let rows = HealthMapping.all.map {
            Row(id: $0.id, metric: $0.metric.rawValue, substrate: $0.substrate.rawValue, input: $0.input.rawValue,
                aggregation: $0.aggregation?.rawValue ?? "", direction: $0.direction.rawValue,
                unit: $0.dimension?.rawValue ?? $0.unit ?? "", scale: $0.scale)
        }
        func row(_ id: String, _ metric: String, _ substrate: String, _ input: String, _ aggregation: String,
                 _ direction: String, _ unit: String = "", _ scale: Int = 0) -> Row {
            Row(id: id, metric: metric, substrate: substrate, input: input, aggregation: aggregation,
                direction: direction, unit: unit, scale: scale)
        }
        #expect(rows == [
            row("steps", "steps", "number", "counter", "sum", "read", "steps"),
            row("distance", "walkingRunningDistance", "number", "value", "sum", "read", "distance", 3),
            row("activeEnergy", "activeEnergy", "number", "value", "sum", "read", "kcal"),
            row("exerciseMinutes", "exerciseMinutes", "number", "value", "sum", "read", "min"),
            row("standHours", "standHours", "number", "counter", "count", "read", "hours"),
            row("flights", "flightsClimbed", "number", "counter", "sum", "read", "flights"),
            row("weight", "bodyMass", "number", "value", "latest", "both", "mass", 1),
            row("bodyFat", "bodyFat", "number", "value", "latest", "both", "%", 1),
            row("sleep", "sleep", "number", "value", "sum", "read", "hours", 1),
            row("mindfulMinutes", "mindfulSession", "number", "value", "sum", "read", "min"),
            row("meditated", "mindfulSession", "number", "toggle", "any", "read"),
            row("mindfulSessions", "mindfulSession", "time", "clock", "", "both"),
            row("workouts", "workout", "time", "clock", "", "both"),
            row("workedOut", "workout", "number", "toggle", "any", "read"),
            row("workout-run", "workout", "dataset", "form", "", "read"),
            row("workout-ride", "workout", "dataset", "form", "", "read"),
            row("workout-swim", "workout", "dataset", "form", "", "read"),
            row("workout-walk", "workout", "dataset", "form", "", "read"),
            row("workout-hike", "workout", "dataset", "form", "", "read"),
            row("workout-row", "workout", "dataset", "form", "", "read"),
            row("water", "water", "number", "value", "sum", "both", "volume", 1),
            row("caffeine", "caffeine", "number", "value", "sum", "both", "mg"),
            row("brushedTeeth", "toothbrushing", "number", "toggle", "count", "both"),
            row("stateOfMind", "stateOfMind", "number", "rating", "latest", "read"),
            row("menstrualFlow", "menstrualFlow", "list", "choice", "latest", "read"),
            row("menopause", "menopausalState", "list", "choice", "latest", "read"),
            row("restingHeartRate", "restingHeartRate", "number", "value", "latest", "read", "bpm"),
            row("hrv", "hrvSDNN", "number", "value", "mean", "read", "ms"),
            row("bloodPressure", "bloodPressure", "dataset", "form", "", "read"),
            row("alcoholicDrinks", "alcoholicDrinks", "number", "counter", "sum", "read", "drinks"),
        ])
        #expect(HealthMapping.mapping("workout-ride")?.sport == .ride)
        #expect(HealthMapping.mapping("stateOfMind")?.rating == 1...5)
        #expect(HealthMapping.mapping("menstrualFlow")?.vocabulary == ["none", "light", "medium", "heavy", "unspecified"])
        #expect(HealthMapping.mapping("menopause")?.vocabulary == ["perimenopause", "menopause", "none"])
        #expect(HealthMapping.mapping("bloodPressure")?.fields.map { $0["key"] } == ["systolic", "diastolic"])
        #expect(HealthMapping.mapping("hrvRMSSD") == nil)
    }

    /// A row never says more than its type's own rules.
    @Test func theTableKeepsTheRules() {
        for m in HealthMapping.all {
            #expect(m.metric.directions.contains(m.direction), "\(m.id)")
            #expect(m.input == .toggle || m.substrate == .time || m.aggregation == m.metric.defaultAggregation, "\(m.id)")
            #expect(m.dimension == nil || m.unit == nil, "\(m.id)")
            // A typed-out unit never reads as a measure New tracker would suggest (07 `recogniseUnit`).
            #expect(m.unit.flatMap { Units.recogniseUnit($0) } == nil, "\(m.id)")
        }
        #expect(HealthMapping.mapping("brushedTeeth")?.aggregation(for: .toggle) == .any)
        #expect(HealthMapping.mapping("brushedTeeth")?.aggregation(for: .counter) == .count)
        #expect(HealthMapping.mapping("steps")?.aggregation(for: nil) == .sum)
    }

    // MARK: Sync ids (§6.1)

    @Test func syncIds() {
        let tracker = "at://did:plc:me/to.atpota.tracker.number/3l1k"
        #expect(HealthSyncID.entry("at://did:plc:me/to.atpota.tracker.entry/e1")
            == "to.atpota.tracker:at://did:plc:me/to.atpota.tracker.entry/e1")
        #expect(HealthSyncID.day(trackerURI: tracker, day: "2026-10-20")
            == "to.atpota.tracker:at://did:plc:me/to.atpota.tracker.number/3l1k|2026-10-20")
    }

    /// All Apple Health keeps of a sample that was deleted.
    @Test func theDayInASyncId() {
        let day = HealthSyncID.day(trackerURI: "at://did:plc:me/to.atpota.tracker.number/3l1k", day: "2026-10-20")
        #expect(HealthSyncID.day(in: day) == "2026-10-20" && HealthSyncID.day(in: day + "|3") == "2026-10-20")
        for other in ["", "to.atpota.tracker:", "to.atpota.tracker:at://did:plc:me/to.atpota.tracker.entry/e1", "com.other:x|2026-10-20",
                      "to.atpota.tracker:x|", "to.atpota.tracker:x|today", "to.atpota.tracker:x|2026-1-02"] {
            #expect(HealthSyncID.day(in: other) == nil, "\(other)")
        }
        let uri = "at://did:plc:me/to.atpota.tracker.entry/e1"
        #expect(HealthSyncID.entryURI(in: HealthSyncID.entry(uri)) == uri)
        #expect(HealthSyncID.entryURI(in: day) == nil && HealthSyncID.entryURI(in: "com.other:" + uri) == nil)
    }

    @Test func syncVersions() {
        #expect(HealthSyncID.version(Self.at("2026-10-20T07:41:12.120Z")) == 1_792_482_072_120)
        // Part of a millisecond is dropped, and a later save is always a greater version.
        #expect(HealthSyncID.version(Date(timeIntervalSince1970: 1_000.0019)) == 1_000_001)
        #expect(HealthSyncID.version(Date(timeIntervalSince1970: 1_000.0021)) == 1_000_002)
    }

    // MARK: The time samples cover (§5.3)

    @Test func unionOfIntervals() {
        #expect(Intervals.unionDuration([]) == 0)
        let night = [
            Self.span("2026-10-20T01:00:00Z", "2026-10-20T03:00:00Z"),
            Self.span("2026-10-19T23:00:00Z", "2026-10-20T01:30:00Z"),   // another device, overlapping, out of order
            Self.span("2026-10-20T03:00:00Z", "2026-10-20T03:30:00Z"),   // touching
            Self.span("2026-10-20T01:15:00Z", "2026-10-20T02:00:00Z"),   // inside
            Self.span("2026-10-20T05:00:00Z", "2026-10-20T06:00:00Z"),   // apart
        ]
        #expect(Intervals.unionDuration(night) == 5.5 * 3600)
        #expect(Intervals.unionDuration(night.reversed()) == 5.5 * 3600)
        #expect(Intervals.unionDuration([night[4], night[4]]) == 3600)
    }

    /// The clocks went back at 02:00 on 25 October 2026: that day has 25
    /// hours, and so does the 18:00 to 18:00 night that ends on it.
    @Test func acrossTheClockChange() {
        let cal = Self.london
        let day = cal.parseLocal(day: "2026-10-25")!
        let next = cal.addingDays(1, to: day)
        #expect(next.timeIntervalSince(day) == 25 * 3600)
        #expect(cal.dayKey(Self.at("2026-10-25T23:59:00Z")) == "2026-10-25")
        #expect(cal.dayKey(Self.at("2026-10-24T23:00:00Z")) == "2026-10-25")
        let window = Self.span("2026-10-24T17:00:00Z", "2026-10-25T18:00:00Z")
        #expect(window.duration == 25 * 3600)
        // 23:30 BST to 07:00 GMT: eight and a half hours by the clock on the wall, nine and a half slept.
        #expect(Intervals.unionDuration([
            Self.span("2026-10-24T22:30:00Z", "2026-10-25T01:30:00Z"), Self.span("2026-10-25T01:00:00Z", "2026-10-25T07:00:00Z"),
        ].compactMap { $0.intersection(with: window) }) == 8.5 * 3600)
    }

    // MARK: Mood (§6.4)

    @Test func moodScale() {
        #expect((1...5).map { MoodMapping.valence(rating: $0, lo: 1, hi: 5) } == [-1, -0.5, 0, 0.5, 1])
        for (lo, hi) in [(1, 5), (1, 10), (0, 10), (1, 7)] {
            for r in lo...hi {
                #expect(MoodMapping.rating(valence: MoodMapping.valence(rating: r, lo: lo, hi: hi), lo: lo, hi: hi) == r)
            }
        }
        #expect(MoodMapping.valence(rating: 9, lo: 1, hi: 5) == 1)
        #expect(MoodMapping.valence(rating: 0, lo: 1, hi: 5) == -1)
        #expect(MoodMapping.valence(rating: 3, lo: 3, hi: 3) == 0)
        #expect(MoodMapping.rating(valence: 1.4, lo: 1, hi: 5) == 5)
        #expect(MoodMapping.rating(valence: -7, lo: 1, hi: 5) == 1)
        #expect(MoodMapping.rating(valence: 0.25, lo: 1, hi: 5) == 4)      // halfway rounds up
        #expect(MoodMapping.rating(valence: 0.24, lo: 1, hi: 5) == 3)
        #expect(MoodMapping.rating(valence: .nan, lo: 1, hi: 5) == 1)
        #expect(MoodMapping.rating(valence: 1, lo: 3, hi: 3) == 3)
        // A record's range can be anything: too wide to count is no range.
        #expect(MoodMapping.valence(rating: 3, lo: .min, hi: .max) == 0)
        #expect(MoodMapping.rating(valence: 1, lo: .min, hi: .max) == .min)
        #expect(MoodMapping.rating(valence: 1, lo: 0, hi: .max) == 0)
        #expect(MoodMapping.valence(rating: .max, lo: 5, hi: 1) == 0)
        #expect(MoodMapping.rating(valence: 1, lo: .max - 4, hi: .max) == .max)
    }

    // MARK: Units (§5.2)

    @Test func storedFigures() {
        #expect(Units.baseToStored(71_400, Measure(dimension: .mass)) == 714_000)
        #expect(Units.baseToStored(71_430, Measure(dimension: .mass)) == 714_300)
        #expect(Units.baseToStored(250, Measure(dimension: .volume)) == 2_500)
        #expect(fromStored(2_500, scale: 1) == 250)
        #expect(Units.baseToStored(5_230.4567, Measure(dimension: .distance)) == 5_230_457)
        #expect(Units.baseToStored(84.25, Measure(dimension: .elevation)) == 84_250)
        #expect(toStored(0.234 * 100, scale: 1) == 234)
        #expect(toStored(95, scale: 0) == 95)
        #expect(Units.baseToStored(0.095, Measure(dimension: .mass)) == 1)   // why caffeine is never a mass
        #expect(toStored(-2.5, scale: 0) == -2)
    }

    @Test func recognisedUnits() {
        #expect(Units.recogniseUnit("kg")?.dimension == .mass)
        #expect(Units.recogniseUnit("mL")?.dimension == .volume)
        #expect(Units.recogniseUnit("ml")?.dimension == .volume)
        #expect(Units.recogniseUnit("km")?.dimension == .distance)
        for unit in ["mg", "steps", "%", "bpm", "kcal", "h"] { #expect(Units.recogniseUnit(unit) == nil, "\(unit)") }
    }

    /// A Health link is no connection: a linked tracker keeps its measure.
    @Test func aLinkedTrackerKeepsItsMeasure() {
        let mass: JSONObject = ["name": "Weight", "inputMethod": "value", "dimension": "mass", "unit": "g", "scale": 1]
        var linked = mass
        linked["health"] = ["metric": "bodyMass", "direction": "read"]
        #expect(MeasureRecord.cleanMeasure(.number, linked)["dimension"] == "mass")
        #expect(MeasureRecord.cleanMeasure(.number, linked)["health"] == linked["health"])
        var connected = linked
        connected["connection"] = ["collection": "app.bsky.feed.post", "metric": "count"]
        #expect(MeasureRecord.cleanMeasure(.number, connected)["dimension"] == nil)
        var counter = linked
        counter["inputMethod"] = "counter"
        #expect(MeasureRecord.cleanMeasure(.number, counter)["dimension"] == nil)
    }

    @Test func aDayAndItsFigure() {
        #expect(HealthDayValue(day: "2026-10-20", value: 8_042) == HealthDayValue(day: "2026-10-20", value: 8_042))
    }
}
