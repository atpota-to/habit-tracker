import Foundation
import Testing
import TrackerKit

/// The Health files that hold no HealthKit (20 §4, §5.1 to §5.3, §6.1, §6.4,
/// §9, §10; 25 §2.3, §2.5, §3.2, §9.3, §11.2): 20 §11's spot checks, then
/// the specs' tables row for row.
///
/// The web has no such feature, so no row here comes from a JS run. Where
/// 20 writes a helper with Foundation's `Calendar` (the day key, a day's
/// bounds, the night window), the test writes it out again and compares it
/// with TrackerKit's own arithmetic on every day of 2026: the app's
/// HealthKit queries bucket with that calendar (`JSCalendar.gregorian`), and
/// the two have to cut the same days.
@Suite struct HealthLogicTests {
    let london = JSCoreFixture.london

    /// An instant from its UTC wall time.
    static func utc(_ y: Int, _ m: Int, _ d: Int, _ h: Int = 0, _ mi: Int = 0, _ s: Int = 0) -> Date {
        JSCalendar(timeZone: TimeZone(identifier: "UTC")!).make(y, m - 1, d, h, mi, s)
    }

    /// 20 §5.1's `LocalDay.key(_:calendar:)`, as 20 writes it.
    static func foundationDayKey(_ date: Date, _ calendar: Calendar) -> String {
        let c = calendar.dateComponents([.year, .month, .day], from: date)
        return String(format: "%04d-%02d-%02d", c.year ?? 0, c.month ?? 0, c.day ?? 0)
    }

    /// The local day keys of 2026, in order.
    func daysOf2026() -> [String] {
        var days: [String] = []
        var day = london.make(2026, 0, 1, 12)
        while london.parts(of: day).year == 2026 {
            days.append(london.dayKey(day))
            day = london.addingDays(1, to: day)
        }
        return days
    }

    // MARK: - 20 §11: the spot checks

    /// 20 §5.1, §11: the day the clocks go back in London is 25 hours long,
    /// and every instant of it has that day's key.
    @Test func aLondonDayOf25Hours() {
        let start = london.startOfDay(Self.utc(2026, 10, 25, 12))
        let next = london.addingDays(1, to: start)
        #expect(start == Self.utc(2026, 10, 24, 23))             // 00:00 BST
        #expect(next == Self.utc(2026, 10, 26, 0))               // 00:00 GMT
        #expect(next.timeIntervalSince(start) == 25 * 3600)

        let onTheDay = [
            Self.utc(2026, 10, 24, 23), Self.utc(2026, 10, 25, 0, 30),      // 00:00 and 01:30 BST
            Self.utc(2026, 10, 25, 1, 30),                                  // 01:30 GMT, the hour that comes twice
            Self.utc(2026, 10, 25, 12), Self.utc(2026, 10, 25, 23, 59, 59),
        ]
        for instant in onTheDay {
            #expect(london.dayKey(instant) == "2026-10-25", "\(ISOTime.string(instant))")
            #expect(LocalDay.string(from: instant, cal: london) == "2026-10-25")
        }
        #expect(london.dayKey(Self.utc(2026, 10, 24, 22, 59, 59)) == "2026-10-24")
        #expect(london.dayKey(Self.utc(2026, 10, 26, 0)) == "2026-10-26")

        // And the 23-hour day in March.
        let spring = london.startOfDay(Self.utc(2026, 3, 29, 12))
        #expect(spring == Self.utc(2026, 3, 29, 0))
        #expect(london.addingDays(1, to: spring).timeIntervalSince(spring) == 23 * 3600)
        #expect(london.dayKey(Self.utc(2026, 3, 29, 22, 59, 59)) == "2026-03-29")
        #expect(london.dayKey(Self.utc(2026, 3, 29, 23)) == "2026-03-30")   // 00:00 BST
    }

    /// 20 §5.1: a day's key and its bounds are the ones Foundation's
    /// calendar gives, which is what the app's HealthKit queries bucket by.
    /// Every hour of 2026, and every day's start and end.
    @Test func dayKeysAndBoundsAreTheHealthKitCalendars() throws {
        let calendar = london.gregorian
        var instant = Self.utc(2025, 12, 31, 12)
        let end = Self.utc(2027, 1, 1, 12)
        var hours = 0
        while instant < end {
            let key = london.dayKey(instant)
            if key != Self.foundationDayKey(instant, calendar) {
                Issue.record("\(ISOTime.string(instant)): \(key) is not \(Self.foundationDayKey(instant, calendar))")
                break
            }
            instant = instant.addingTimeInterval(3600)
            hours += 1
        }
        #expect(hours == 366 * 24)

        var lengths: [TimeInterval: Int] = [:]
        for day in daysOf2026() {
            let start = try #require(london.parseLocal(day: day))
            let next = london.addingDays(1, to: start)
            #expect(start == calendar.startOfDay(for: start.addingTimeInterval(12 * 3600)), "\(day)")
            #expect(next == calendar.date(byAdding: .day, value: 1, to: start), "\(day)")
            lengths[next.timeIntervalSince(start), default: 0] += 1
        }
        // One day of 23 hours, one of 25, and the rest.
        #expect(lengths == [23 * 3600: 1, 25 * 3600: 1, 24 * 3600: 363])
    }

    /// 20 §5.3, §11 (C-66): the night that ends on a day runs from 18:00 the
    /// evening before to 18:00 on the day, and is 25 hours across the
    /// October change.
    @Test func theNightWindowAcrossTheOctoberChange() throws {
        let october = try #require(Intervals.nightWindow(ending: "2026-10-25", cal: london))
        #expect(october.start == Self.utc(2026, 10, 24, 17))      // 18:00 BST
        #expect(october.end == Self.utc(2026, 10, 25, 18))        // 18:00 GMT
        #expect(october.duration == 25 * 3600)

        let before = try #require(Intervals.nightWindow(ending: "2026-10-24", cal: london))
        #expect(before.start == Self.utc(2026, 10, 23, 17) && before.end == october.start)
        #expect(before.duration == 24 * 3600)

        let march = try #require(Intervals.nightWindow(ending: "2026-03-29", cal: london))
        #expect(march.start == Self.utc(2026, 3, 28, 18))         // 18:00 GMT
        #expect(march.end == Self.utc(2026, 3, 29, 17))           // 18:00 BST
        #expect(march.duration == 23 * 3600)

        for key in ["", "2026-10-5", "2026-13-01", "25 Oct 2026", "2026-10-25T18:00"] {
            #expect(Intervals.nightWindow(ending: key, cal: london) == nil, "\(key)")
        }
        // Another zone has its own evening.
        let tokyo = JSCalendar(timeZone: try #require(TimeZone(identifier: "Asia/Tokyo")))
        #expect(Intervals.nightWindow(ending: "2026-10-25", cal: tokyo)?.start == Self.utc(2026, 10, 24, 9))
    }

    /// The window is the one 20 §5.3's `minutesAsleep` builds with
    /// Foundation's calendar, on every day of 2026, and each night starts
    /// where the one before ended.
    @Test func theNightWindowIsTwentysOwn() throws {
        let calendar = london.gregorian
        var lastEnd: Date?
        var lengths: [TimeInterval: Int] = [:]
        for day in daysOf2026() {
            let window = try #require(Intervals.nightWindow(ending: day, cal: london), "\(day)")
            let dayStart = try #require(london.parseLocal(day: day))
            let windowEnd = try #require(calendar.date(bySettingHour: 18, minute: 0, second: 0, of: dayStart))
            let windowStart = try #require(calendar.date(byAdding: .day, value: -1, to: windowEnd))
            #expect(window == DateInterval(start: windowStart, end: windowEnd), "\(day)")
            if let lastEnd { #expect(window.start == lastEnd, "\(day)") }
            lastEnd = window.end
            lengths[window.duration, default: 0] += 1
        }
        #expect(lengths == [23 * 3600: 1, 25 * 3600: 1, 24 * 3600: 363])
    }

    /// 20 §5.3: a night's sleep is the union of its asleep samples inside
    /// the window, so two sources never count twice.
    @Test func aNightAsleepAcrossTheChange() throws {
        let window = try #require(Intervals.nightWindow(ending: "2026-10-25", cal: london))
        func span(_ from: Date, _ to: Date) -> DateInterval { DateInterval(start: from, end: to) }
        let watch = span(Self.utc(2026, 10, 24, 21, 30), Self.utc(2026, 10, 25, 6, 15))     // 22:30 BST to 06:15 GMT
        let phone = span(Self.utc(2026, 10, 24, 22), Self.utc(2026, 10, 25, 7))             // 23:00 BST to 07:00 GMT
        // 21:30Z to 07:00Z: nine and a half hours, one of them the hour that came twice.
        #expect(Intervals.unionDuration([watch, phone], within: window) / 60 == 570)
        #expect(Intervals.unionDuration([phone, watch], within: window) == Intervals.unionDuration([watch, phone]))

        // A doze that starts before the window counts from 18:00; the next evening's is the next night's.
        let earlyDoze = span(Self.utc(2026, 10, 24, 16, 30), Self.utc(2026, 10, 24, 17, 30))  // 17:30 to 18:30 BST
        let nextEvening = span(Self.utc(2026, 10, 25, 18, 30), Self.utc(2026, 10, 25, 19))
        #expect(Intervals.unionDuration([earlyDoze], within: window) == 30 * 60)
        #expect(Intervals.unionDuration([nextEvening], within: window) == 0)
        #expect(Intervals.unionDuration([watch, phone, earlyDoze, nextEvening], within: window) / 60 == 600)
        let next = try #require(Intervals.nightWindow(ending: "2026-10-26", cal: london))
        #expect(Intervals.unionDuration([watch, phone, earlyDoze, nextEvening], within: next) == 30 * 60)
        #expect(Intervals.unionDuration([], within: window) == 0)
    }

    /// 20 §5.3 `Intervals.unionDuration`.
    @Test func unionDurationVectors() {
        let t0 = Self.utc(2026, 10, 20, 22)
        func span(_ from: Double, _ to: Double) -> DateInterval {
            DateInterval(start: t0.addingTimeInterval(from * 60), end: t0.addingTimeInterval(to * 60))
        }
        let rows: [(String, [DateInterval], Double)] = [
            ("none", [], 0),
            ("one", [span(0, 90)], 90),
            ("apart", [span(0, 30), span(60, 100)], 70),
            ("overlapping", [span(0, 60), span(30, 100)], 100),
            ("one inside another", [span(0, 120), span(30, 60)], 120),
            ("the same twice", [span(0, 60), span(0, 60)], 60),
            ("meeting end to start", [span(0, 60), span(60, 90)], 90),
            ("out of order", [span(200, 260), span(0, 60), span(30, 100)], 160),
            ("a chain", [span(0, 40), span(30, 70), span(60, 100), span(150, 160)], 110),
            ("a moment", [span(10, 10)], 0),
            ("a moment inside", [span(0, 60), span(10, 10)], 60),
            ("same start, the longer second", [span(0, 30), span(0, 90)], 90),
        ]
        for (name, intervals, minutes) in rows {
            #expect(Intervals.unionDuration(intervals) == minutes * 60, "\(name)")
            #expect(Intervals.unionDuration(Array(intervals.reversed())) == minutes * 60, "\(name), reversed")
        }
    }

    /// 20 §6.4, §11: 1...5 is -1, -0.5, 0, 0.5, 1, and a rating comes back
    /// from its own valence.
    @Test func ratingsAndValenceRoundTrip() {
        #expect((1...5).map { MoodMapping.valence(rating: $0, lo: 1, hi: 5) } == [-1, -0.5, 0, 0.5, 1])
        #expect([-1, -0.5, 0, 0.5, 1].map { MoodMapping.rating(valence: $0, lo: 1, hi: 5) } == [1, 2, 3, 4, 5])

        let bounds: [(Int, Int)] = [(1, 5), (1, 10), (0, 10), (1, 7), (1, 3), (0, 1), (0, 100), (-2, 2), (3, 9)]
        for (lo, hi) in bounds {
            for rating in lo...hi {
                let valence = MoodMapping.valence(rating: rating, lo: lo, hi: hi)
                #expect(valence >= -1 && valence <= 1)
                #expect(MoodMapping.rating(valence: valence, lo: lo, hi: hi) == rating, "\(rating) of \(lo)...\(hi)")
            }
            #expect(MoodMapping.valence(rating: lo, lo: lo, hi: hi) == -1)
            #expect(MoodMapping.valence(rating: hi, lo: lo, hi: hi) == 1)
        }
    }

    /// 20 §6.4: what is outside the bounds is held to them, another app's
    /// valence lands on the nearest step, and nothing a record can hold
    /// stops the app.
    @Test func moodMappingAtTheEdges() {
        // A rating past the bounds.
        #expect(MoodMapping.valence(rating: 0, lo: 1, hi: 5) == -1)
        #expect(MoodMapping.valence(rating: 9, lo: 1, hi: 5) == 1)
        // A valence past them, and between two steps.
        let rows: [(Double, Int)] = [
            (2, 5), (-3, 1), (0.3, 4), (-0.6, 2), (0.24, 3), (0.25, 4), (-0.25, 3), (-0.26, 2), (0.76, 5), (-0.99, 1),
            (.infinity, 5), (-.infinity, 1), (.nan, 3),
        ]
        for (valence, rating) in rows {
            #expect(MoodMapping.rating(valence: valence, lo: 1, hi: 5) == rating, "\(valence)")
        }
        // Bounds that are no range.
        #expect(MoodMapping.valence(rating: 3, lo: 5, hi: 5) == 0)
        #expect(MoodMapping.valence(rating: 3, lo: 5, hi: 1) == 0)
        #expect(MoodMapping.rating(valence: 1, lo: 5, hi: 5) == 5)
        #expect(MoodMapping.rating(valence: -1, lo: 5, hi: 5) == 5)
        // 20's formula as written, for bounds the wrong way round: lo + round((v + 1) / 2 * (hi - lo)).
        #expect(MoodMapping.rating(valence: 1, lo: 5, hi: 1) == 1)
        #expect(MoodMapping.rating(valence: -1, lo: 5, hi: 1) == 5)
        // Bounds further apart than an Int holds.
        #expect(MoodMapping.valence(rating: 0, lo: .min, hi: .max) == 0)
        #expect(MoodMapping.valence(rating: .max, lo: .min, hi: .max) == 1)
        #expect(MoodMapping.rating(valence: 1, lo: .min, hi: .max) == .max)
        #expect(MoodMapping.rating(valence: -1, lo: .min, hi: .max) == .min)
        #expect(MoodMapping.rating(valence: 1, lo: .max - 1, hi: .max) == .max)
        #expect(MoodMapping.rating(valence: -1, lo: .min, hi: .min + 4) == .min)
    }

    /// 20 §6.4's two functions as 20 writes them. They stop the app for a
    /// valence that is not a number and for bounds too far apart; for
    /// everything else `MoodMapping` has to give their answers.
    enum Sketch {
        static func valence(rating: Int, lo: Int, hi: Int) -> Double {
            guard hi > lo else { return 0 }
            let clamped = Swift.min(Swift.max(rating, lo), hi)
            return Double(clamped - lo) / Double(hi - lo) * 2 - 1
        }

        static func rating(valence: Double, lo: Int, hi: Int) -> Int {
            let v = Swift.min(Swift.max(valence, -1), 1)
            return lo + Int(((v + 1) / 2 * Double(hi - lo)).rounded())
        }
    }

    @Test func moodMappingIsTwentysSketch() {
        var compared = 0
        for lo in -6...12 {
            for hi in -6...12 {
                for rating in -9...15 {
                    let got = MoodMapping.valence(rating: rating, lo: lo, hi: hi)
                    let want = Sketch.valence(rating: rating, lo: lo, hi: hi)
                    if got != want { Issue.record("valence(\(rating), \(lo), \(hi)): \(got) is not \(want)") }
                    compared += 1
                }
                // -1.5 to 1.5 in steps of 1/64, each exact in binary: the ties of bounds 1, 2, 4, 8 and 16 apart are among them.
                for step in -96...96 {
                    let valence = Double(step) / 64
                    let got = MoodMapping.rating(valence: valence, lo: lo, hi: hi)
                    let want = Sketch.rating(valence: valence, lo: lo, hi: hi)
                    if got != want { Issue.record("rating(\(valence), \(lo), \(hi)): \(got) is not \(want)") }
                    compared += 1
                }
                let others: [Double] = [.infinity, -.infinity, 0.1, -0.3, 0.7, 1.0 / 3]
                for valence in others {
                    #expect(MoodMapping.rating(valence: valence, lo: lo, hi: hi) == Sketch.rating(valence: valence, lo: lo, hi: hi))
                }
            }
        }
        #expect(compared == 19 * 19 * (25 + 193))
    }

    /// 20 §5.2 "Converting to a tracker value", §11's scale conversion.
    @Test func aFigureAsAStoredNumber() {
        #expect(HealthDayValue(day: "2026-10-20", value: 8123).stored(scale: 0) == 8123)
        #expect(HealthDayValue(day: "2026-10-20", value: 71.4).stored(scale: 1) == 714)
        #expect(HealthDayValue(day: "2026-10-20", value: 7.5).stored(scale: 1) == 75)
        #expect(HealthDayValue(day: "2026-10-20", value: 5.126).stored(scale: 2) == 513)
        #expect(HealthDayValue(day: "2026-10-20", value: 1250).stored(scale: 0) == 1250)
        #expect(HealthDayValue(day: "2026-10-20", value: 62.4).stored(scale: 0) == 62)
        // Body fat: Apple Health holds 23.4 % as 0.234 (20 §9).
        #expect(HealthDayValue(day: "2026-10-20", value: 0.234).stored(scale: 1, multiplier: 100) == 234)
        #expect(HealthDayValue(day: "2026-10-20", value: 0.234).stored(scale: 1) == 2)
        #expect(HealthDayValue(day: "2026-10-20", value: 0).stored(scale: 2) == 0)
        // No number to store.
        #expect(HealthDayValue(day: "2026-10-20", value: .nan).stored(scale: 0) == nil)
        #expect(HealthDayValue(day: "2026-10-20", value: .infinity).stored(scale: 0) == nil)
        #expect(HealthDayValue(day: "2026-10-20", value: 1e30).stored(scale: 2) == nil)

        // A value type: two of the same day and figure are one.
        let day = HealthDayValue(day: "2026-10-20", value: 8123)
        #expect(day.day == "2026-10-20" && day.value == 8123)
        #expect(Set([day, HealthDayValue(day: "2026-10-20", value: 8123), HealthDayValue(day: "2026-10-21", value: 8123)]).count == 2)
    }

    /// 20 §6.1: the sync identifier of an entry's sample and of a number
    /// tracker's day, and the version of a save.
    @Test func syncIdentifiers() {
        let tracker = "at://did:plc:abc/to.atpota.tracker.number/3l2x"
        let entry = "at://did:plc:abc/to.atpota.tracker.entry/3l2xa5kq2sc2d"
        #expect(HealthSyncID.prefix == "to.atpota.tracker:")
        #expect(HealthSyncID.prefix == trackerNS + ":")
        #expect(HealthSyncID.entry(entry) == "to.atpota.tracker:at://did:plc:abc/to.atpota.tracker.entry/3l2xa5kq2sc2d")
        #expect(HealthSyncID.day(trackerURI: tracker, day: "2026-10-20")
            == "to.atpota.tracker:at://did:plc:abc/to.atpota.tracker.number/3l2x|2026-10-20")
        // A tracker in a space has a longer address, kept whole.
        let inSpace = "at://did:plc:abc/space/to.atpota.tracker.group/3k1/did:plc:bob/to.atpota.tracker.number/3l2z"
        #expect(HealthSyncID.day(trackerURI: inSpace, day: "2026-10-25") == "to.atpota.tracker:" + inSpace + "|2026-10-25")
        // One identifier per tracker and day, and an entry's is never a day's.
        let ids = [
            HealthSyncID.day(trackerURI: tracker, day: "2026-10-20"), HealthSyncID.day(trackerURI: tracker, day: "2026-10-21"),
            HealthSyncID.day(trackerURI: inSpace, day: "2026-10-20"), HealthSyncID.entry(entry), HealthSyncID.entry(tracker),
        ]
        #expect(Set(ids).count == ids.count)
    }

    @Test func syncVersionIsTheSaveTimeInMilliseconds() {
        #expect(HealthSyncID.version(Date(timeIntervalSince1970: 0)) == 0)
        #expect(HealthSyncID.version(Date(timeIntervalSince1970: 1_760_000_000)) == 1_760_000_000_000)
        #expect(HealthSyncID.version(Date(timeIntervalSince1970: 1_760_000_000.5)) == 1_760_000_000_500)
        #expect(HealthSyncID.version(Date(timeIntervalSince1970: 1_760_000_000.125)) == 1_760_000_000_125)
        #expect(HealthSyncID.version(london.make(2026, 9, 20, 9, 12, 4, 250)) == 1_792_483_924_250)   // 2026-10-20T08:12:04.250Z
        // Cut down, never rounded up.
        #expect(HealthSyncID.version(Date(timeIntervalSince1970: 1.9996)) == 1999)
        #expect(HealthSyncID.version(Date(timeIntervalSince1970: -0.0005)) == -1)
        // A later save is a greater version, which is what makes HealthKit replace the sample.
        let saved = Date(timeIntervalSince1970: 1_760_000_000.25)
        #expect(HealthSyncID.version(saved.addingTimeInterval(0.002)) > HealthSyncID.version(saved))
        #expect(HealthSyncID.version(saved.addingTimeInterval(60)) == HealthSyncID.version(saved) + 60_000)
        // A time no Int holds.
        #expect(HealthSyncID.version(Date(timeIntervalSince1970: .infinity)) == .max)
        #expect(HealthSyncID.version(Date(timeIntervalSince1970: -.infinity)) == .min)
        #expect(HealthSyncID.version(Date(timeIntervalSince1970: .nan)) == 0)
        #expect(HealthSyncID.version(Date(timeIntervalSince1970: 1e300)) == .max)
    }

    // MARK: - 20 §4: the type catalog

    /// 20 §4's 22 ids, in its order, and the ten with no share types.
    @Test func theMetricsAndWhichAreWritable() {
        let ids = [
            "steps", "walkingRunningDistance", "activeEnergy", "exerciseMinutes", "standHours", "flightsClimbed",
            "bodyMass", "bodyFat", "restingHeartRate", "hrvSDNN", "hrvRMSSD", "bloodPressure",
            "water", "caffeine", "alcoholicDrinks", "mindfulSession", "sleep", "workout", "stateOfMind",
            "menstrualFlow", "menopausalState", "toothbrushing",
        ]
        #expect(HealthMetric.allCases.map(\.rawValue) == ids)
        #expect(ids.count == 22 && Set(ids).count == 22)

        let readOnly: Set<String> = [
            "steps", "walkingRunningDistance", "activeEnergy", "exerciseMinutes", "standHours", "flightsClimbed",
            "restingHeartRate", "hrvSDNN", "hrvRMSSD", "sleep",
        ]
        for metric in HealthMetric.allCases {
            #expect(metric.isWritable == !readOnly.contains(metric.rawValue), "\(metric.rawValue)")
        }
        #expect(HealthMetric.allCases.filter(\.isWritable).count == 12)

        // An id of 20 §9 with no case yet, and a hand edit.
        for unknown in ["bleedingAfterMenopause", "timeInDaylight", "walkingHeartRateAverage", "Steps", "", "stepCount"] {
            #expect(HealthMetric(rawValue: unknown) == nil, "\(unknown)")
        }
        #expect(HealthLink(raw: ["metric": "water"]).knownMetric == .water)
        #expect(HealthLink(raw: ["metric": "bleedingAfterMenopause"]).knownMetric == nil)
        #expect(HealthLink(raw: ["metric": 7]).knownMetric == nil)
        #expect(HealthLink().knownMetric == nil)
    }

    /// 25 §2.3: the everyday ids, exactly. Every other id is sensitive.
    static let everyday: Set<String> = [
        "steps", "walkingRunningDistance", "activeEnergy", "exerciseMinutes", "standHours", "flightsClimbed", "bodyMass",
        "bodyFat", "sleep", "mindfulSession", "workout", "water", "caffeine", "toothbrushing",
    ]

    /// 25 §2.3's two rows against 20 §4: the everyday metrics that have
    /// share types are the seven it names, and the eight sensitive ids it
    /// names are the rest of the catalog.
    @Test func theTiersLineUpWithTheCatalog() {
        let known = Set(HealthMetric.allCases.map(\.rawValue))
        #expect(Self.everyday.count == 14 && Self.everyday.isSubset(of: known))
        let saved = HealthMetric.allCases.filter { Self.everyday.contains($0.rawValue) && $0.isWritable }.map(\.rawValue)
        #expect(Set(saved) == ["bodyMass", "bodyFat", "mindfulSession", "workout", "water", "caffeine", "toothbrushing"])
        #expect(known.subtracting(Self.everyday) == [
            "stateOfMind", "menstrualFlow", "menopausalState", "restingHeartRate", "hrvSDNN", "hrvRMSSD", "bloodPressure",
            "alcoholicDrinks",
        ])
    }

    // MARK: - 20 §9 and 25 §2.5: the mapping table

    /// One row of the table as the two specs give it: 25 §2.5's preset id
    /// and metric (and its order), 20 §9's substrate, input, daily value,
    /// unit and scale, and whether the row may save (20 §9's `B`, less the
    /// sensitive rows, which 25 §11.2 makes read only).
    struct Row {
        let id: String
        let metric: HealthMetric
        let substrate: Substrate
        let input: InputMethod
        let aggregation: HealthAggregation?
        /// Each unit as `unit|healthUnit|scale`.
        let units: [String]
        let saves: Bool

        init(_ id: String, _ metric: HealthMetric, _ substrate: Substrate, _ input: InputMethod, _ aggregation: HealthAggregation?,
             _ units: [String] = [], saves: Bool = false) {
            self.id = id
            self.metric = metric
            self.substrate = substrate
            self.input = input
            self.aggregation = aggregation
            self.units = units
            self.saves = saves
        }
    }

    static let table: [Row] = [
        Row("steps", .steps, .number, .counter, .sum, ["steps|count|0"]),
        Row("distance", .walkingRunningDistance, .number, .value, .sum, ["km|km|2", "mi|mi|2"]),
        Row("activeEnergy", .activeEnergy, .number, .value, .sum, ["kcal|kcal|0"]),
        Row("exerciseMinutes", .exerciseMinutes, .number, .value, .sum, ["min|min|0"]),
        Row("standHours", .standHours, .number, .counter, .count, ["hrs|count|0"]),
        Row("flights", .flightsClimbed, .number, .counter, .sum, ["flights|count|0"]),
        Row("weight", .bodyMass, .number, .value, .latest, ["kg|kg|1", "lb|lb|1"], saves: true),
        Row("bodyFat", .bodyFat, .number, .value, .latest, ["%|%|1"], saves: true),
        Row("sleep", .sleep, .number, .value, .sum, ["hrs|hr|1"]),
        Row("mindfulMinutes", .mindfulSession, .number, .value, .sum, ["min|min|0"]),
        Row("meditated", .mindfulSession, .number, .toggle, .any),
        Row("mindfulSessions", .mindfulSession, .time, .clock, nil, saves: true),
        Row("workouts", .workout, .time, .clock, nil, saves: true),
        Row("workedOut", .workout, .number, .toggle, .any),
        Row("water", .water, .number, .value, .sum, ["mL|mL|0", "fl oz|fl_oz_us|1", "cups|cup_us|1"], saves: true),
        Row("caffeine", .caffeine, .number, .value, .sum, ["mg|mg|0"], saves: true),
        Row("brushedTeeth", .toothbrushing, .number, .toggle, .count, saves: true),
        Row("stateOfMind", .stateOfMind, .number, .rating, .latest),
        Row("menstrualFlow", .menstrualFlow, .list, .choice, .latest),
        Row("menopause", .menopausalState, .list, .choice, .latest),
        Row("restingHeartRate", .restingHeartRate, .number, .value, .latest, ["bpm|count/min|0"]),
        Row("hrv", .hrvSDNN, .number, .value, .mean, ["ms|ms|0"]),
        Row("bloodPressure", .bloodPressure, .dataset, .form, nil, ["mmHg|mmHg|0"]),
        Row("alcoholicDrinks", .alcoholicDrinks, .number, .counter, .sum, ["drinks|count|0"]),
    ]

    @Test func everyRowOfTheMappingTable() throws {
        #expect(HealthMapping.all.map(\.id) == Self.table.map(\.id))
        #expect(Set(HealthMapping.all.map(\.id)).count == 24)
        for want in Self.table {
            let row = try #require(HealthMapping.row(want.id), "\(want.id)")
            #expect(row.metric == want.metric, "\(want.id)")
            #expect(row.substrate == want.substrate, "\(want.id)")
            #expect(row.input == want.input, "\(want.id)")
            #expect(row.aggregation == want.aggregation, "\(want.id)")
            #expect(row.isPerSample == (want.aggregation == nil), "\(want.id)")
            #expect(row.units.map { "\($0.unit)|\($0.healthUnit)|\($0.scale)" } == want.units, "\(want.id)")
            #expect(row.canSave == want.saves, "\(want.id)")
            #expect(row.directions == (want.saves ? [.read, .write, .both] : [.read]), "\(want.id)")
            // The input is one its substrate has (kinds.js INPUT_METHODS), and so is every other.
            let offered = try #require(Kinds.inputMethods[row.substrate])
            #expect(row.inputs.first == row.input && row.inputs.allSatisfy { offered.contains($0) }, "\(want.id)")
            #expect(row.units.allSatisfy { (0...6).contains($0.scale) && $0.multiplier >= 1 })
        }
        #expect(HealthMapping.row("hrvRMSSD") == nil)
        #expect(HealthMapping.row("bodyMass") == nil)             // a metric id is not a preset id
        #expect(HealthMapping.row("") == nil)
    }

    /// 20 §9's "Substrate / input" column where it says more than the two
    /// words: a second input, a choice list's words, a form's columns, a
    /// rating's steps, and the percentage that is a fraction.
    @Test func whatElseARowSeeds() throws {
        let teeth = try #require(HealthMapping.row("brushedTeeth"))
        #expect(teeth.inputs == [.toggle, .counter])
        for row in HealthMapping.all where row.id != "brushedTeeth" { #expect(row.otherInputs.isEmpty, "\(row.id)") }

        #expect(HealthMapping.row("menstrualFlow")?.vocabulary == ["none", "light", "medium", "heavy", "unspecified"])
        #expect(HealthMapping.row("menopause")?.vocabulary == ["perimenopause", "menopause", "none"])
        #expect(HealthMapping.row("bloodPressure")?.fields == ["systolic", "diastolic"])
        #expect(HealthMapping.row("stateOfMind")?.rating == 1...5)
        for row in HealthMapping.all {
            #expect(row.vocabulary.isEmpty == !(row.substrate == .list), "\(row.id)")
            #expect(row.fields.isEmpty == !(row.substrate == .dataset), "\(row.id)")
            #expect((row.rating == nil) == !(row.input == .rating), "\(row.id)")
        }

        #expect(HealthMapping.row("bodyFat")?.units.first?.multiplier == 100)
        for row in HealthMapping.all where row.id != "bodyFat" {
            #expect(row.units.allSatisfy { $0.multiplier == 1 }, "\(row.id)")
        }
    }

    /// 25 §11.2: a sensitive row is read only. 25 §2.5: the rows with a
    /// save line are these seven, and each is of an everyday metric that
    /// HealthKit lets the app save.
    @Test func whichRowsMaySave() {
        for row in HealthMapping.all where !Self.everyday.contains(row.metric.rawValue) {
            #expect(row.directions == [.read], "\(row.id)")
        }
        let sensitive = HealthMapping.all.filter { !Self.everyday.contains($0.metric.rawValue) }.map(\.id)
        #expect(sensitive == ["stateOfMind", "menstrualFlow", "menopause", "restingHeartRate", "hrv", "bloodPressure", "alcoholicDrinks"])

        let saving = HealthMapping.all.filter(\.canSave)
        #expect(saving.map(\.id) == ["weight", "bodyFat", "mindfulSessions", "workouts", "water", "caffeine", "brushedTeeth"])
        for row in saving {
            #expect(row.metric.isWritable && Self.everyday.contains(row.metric.rawValue), "\(row.id)")
        }
        // A writable metric's other rows only read: minutes a day and yes-or-no are worked out, never logged.
        for id in ["mindfulMinutes", "meditated", "workedOut"] {
            #expect(HealthMapping.row(id)?.canSave == false, "\(id)")
        }
    }

    /// 25 §3.2: the unit a new tracker starts in, by how the region
    /// measures, and the units New tracker offers.
    @Test func theUnitANewTrackerStartsIn() throws {
        func start(_ id: String, _ system: HealthUnitSystem) -> String? { HealthMapping.row(id)?.startingUnit(for: system)?.unit }
        #expect(HealthUnitSystem.allCases == [.metric, .uk, .us])
        // `.us`: lb, mi, fl oz; `.uk`: kg, mi, mL; otherwise kg, km, mL.
        #expect([start("weight", .us), start("distance", .us), start("water", .us)] == ["lb", "mi", "fl oz"])
        #expect([start("weight", .uk), start("distance", .uk), start("water", .uk)] == ["kg", "mi", "mL"])
        #expect([start("weight", .metric), start("distance", .metric), start("water", .metric)] == ["kg", "km", "mL"])

        // The segmented choices: `kg` · `lb`, `km` · `mi`, `mL` · `fl oz`. Cups of water fit, and are not offered.
        func offered(_ id: String) -> [String] { HealthMapping.row(id)?.units.filter(\.offered).map(\.unit) ?? [] }
        #expect(offered("weight") == ["kg", "lb"] && offered("distance") == ["km", "mi"] && offered("water") == ["mL", "fl oz"])
        #expect(HealthMapping.all.flatMap(\.units).filter { !$0.offered }.map(\.unit) == ["cups"])

        for row in HealthMapping.all {
            for system in HealthUnitSystem.allCases {
                let unit = row.startingUnit(for: system)
                #expect((unit == nil) == row.units.isEmpty, "\(row.id)")
                if let unit { #expect(unit.offered && row.units.contains(unit), "\(row.id)") }
                // A row with one unit to offer starts in it everywhere.
                if row.units.filter(\.offered).count == 1 { #expect(unit == row.units.first, "\(row.id)") }
                // One of a row's units starts in each system, and it is one New tracker offers.
                #expect(row.units.filter { $0.startsIn.contains(system) }.count == (row.units.isEmpty ? 0 : 1), "\(row.id)")
            }
            #expect(row.units.allSatisfy { $0.offered != $0.startsIn.isEmpty }, "\(row.id)")
        }
        #expect(start("steps", .us) == "steps" && start("sleep", .uk) == "hrs" && start("bodyFat", .metric) == "%")
        #expect(start("meditated", .us) == nil && start("workouts", .metric) == nil && start("menopause", .uk) == nil)
    }

    /// 25 §5.2: a tracker's unit either is one of a row's or cannot map
    /// (water in glasses, coffee in cups: caffeine is mg; cups of water can).
    @Test func aTrackersUnitAsWritten() throws {
        let water = try #require(HealthMapping.row("water"))
        #expect(water.unit(written: "glasses") == nil)
        #expect(water.unit(written: "mL")?.healthUnit == "mL")
        #expect(water.unit(written: "ml")?.unit == "mL")
        #expect(water.unit(written: " FL OZ ")?.healthUnit == "fl_oz_us")
        #expect(water.unit(written: "cups")?.healthUnit == "cup_us")
        #expect(water.unit(written: "") == nil && water.unit(written: nil) == nil && water.unit(written: "   ") == nil)
        #expect(HealthMapping.row("caffeine")?.unit(written: "cups") == nil)
        #expect(HealthMapping.row("caffeine")?.unit(written: "mg")?.unit == "mg")

        // 20 §9 writes "hours" and the web's presets "hrs": one unit.
        for id in ["sleep", "standHours"] {
            let row = try #require(HealthMapping.row(id))
            #expect(row.unit(written: "hrs") == row.units.first && row.unit(written: "hours") == row.units.first, "\(id)")
            #expect(row.unit(written: "Hours") == row.units.first && row.unit(written: "h") == nil, "\(id)")
        }
        #expect(HealthMapping.row("weight")?.unit(written: "Kg")?.unit == "kg")
        #expect(HealthMapping.row("weight")?.unit(written: "lb")?.healthUnit == "lb")
        #expect(HealthMapping.row("weight")?.unit(written: "stone") == nil)
        #expect(HealthMapping.row("distance")?.unit(written: "mi")?.scale == 2)
        // A row with no unit has none to match.
        #expect(HealthMapping.row("meditated")?.unit(written: "min") == nil)

        let cups = try #require(water.units.last)
        #expect(cups.isWritten("Cups") && !cups.isWritten("cup") && !cups.isWritten(nil))
    }

    /// A link's `unit` is record data: it only finds a catalogued unit, by
    /// its HealthKit string exactly, and the app builds its HealthKit unit
    /// from what it finds (an unparseable string would raise in HealthKit).
    @Test func aLinksUnitFindsACataloguedOne() throws {
        #expect(HealthMapping.all.count == 24)
        // Every unit of every row is found again by its own string, and by no other row's.
        for row in HealthMapping.all {
            for unit in row.units {
                #expect(row.unit(healthUnit: unit.healthUnit) == unit, "\(row.id) \(unit.healthUnit)")
            }
            #expect(row.unit(healthUnit: nil) == nil && row.unit(healthUnit: "") == nil, "\(row.id)")
            for bad in ["count/minute", "KG", "kg ", " mL", "ml", "fl oz", "cups", "hours", "\u{212A}g", "mL\u{0}", "count/min/s"] {
                #expect(row.unit(healthUnit: bad) == nil, "\(row.id) \(bad)")
            }
        }
        // Rows with no unit find none.
        for id in ["meditated", "workedOut", "mindfulSessions", "workouts", "brushedTeeth", "stateOfMind", "menstrualFlow", "menopause"] {
            #expect(HealthMapping.row(id)?.units.isEmpty == true, "\(id)")
            #expect(HealthMapping.row(id)?.unit(healthUnit: "count") == nil, "\(id)")
        }
        // The catalogue's strings: 16 of them, each HealthKit's own (20 §6.2).
        let strings = Set(HealthMapping.all.flatMap { $0.units.map(\.healthUnit) })
        #expect(strings == ["count", "km", "mi", "kcal", "min", "kg", "lb", "%", "hr", "mL", "fl_oz_us", "cup_us", "mg",
                            "count/min", "ms", "mmHg"])

        // Through a link: the row first, then its unit.
        func unit(_ raw: JSONObject) -> String? { HealthMapping.unit(for: HealthLink(raw: raw))?.unit }
        #expect(unit(["metric": "water", "unit": "fl_oz_us"]) == "fl oz")
        #expect(unit(["metric": "water", "unit": "cup_us"]) == "cups")
        #expect(unit(["metric": "bodyMass", "aggregation": "mean", "unit": "lb"]) == "lb")
        #expect(unit(["metric": "restingHeartRate", "unit": "count/min"]) == "bpm")
        #expect(unit(["metric": "mindfulSession", "aggregation": "sum", "unit": "min"]) == "min")
        // Another row's unit, a unit the row does not have, a string, a number, none.
        #expect(unit(["metric": "water", "unit": "kg"]) == nil)
        #expect(unit(["metric": "water", "unit": "L"]) == nil)
        #expect(unit(["metric": "water", "unit": "fl oz"]) == nil)
        #expect(unit(["metric": "water", "unit": 1]) == nil && unit(["metric": "water"]) == nil)
        // A row that cannot be told has no unit.
        #expect(unit(["metric": "mindfulSession", "aggregation": "median", "unit": "min"]) == nil)
        #expect(unit(["metric": "hrvRMSSD", "unit": "ms"]) == nil && unit(["unit": "kg"]) == nil)
    }

    /// 25's author's pass: first run's Steps, Sleep, Meditation and Weight
    /// ideas map to Health presets with matching units. The records are
    /// 05's first-run rows (`firstRunIdeas.js`).
    @Test func firstRunsIdeasFitTheirRows() throws {
        let ideas: [(preset: String, record: JSONObject)] = [
            ("steps", ["name": "Steps", "inputMethod": "value", "unit": "steps", "scale": 0]),
            ("sleep", ["name": "Sleep", "inputMethod": "value", "unit": "hrs", "scale": 1]),
            ("meditated", ["name": "Meditation", "inputMethod": "toggle", "scale": 0]),
            ("weight", ["name": "Weight", "inputMethod": "value", "unit": "kg", "scale": 1]),
        ]
        for (preset, value) in ideas {
            let row = try #require(HealthMapping.row(preset), "\(preset)")
            let tracker = Self.tracker(.number, value)
            #expect(row.fits(tracker), "\(preset)")
            #expect(row.directions.contains(.read))
            if row.units.isEmpty {
                #expect(tracker.tracker.unit == nil, "\(preset)")
            } else {
                let unit = try #require(row.unit(written: tracker.tracker.unit), "\(preset)")
                #expect(unit.scale == tracker.tracker.scale, "\(preset)")
            }
        }
        // The ones it says do not: water counts glasses and coffee cups.
        let water = Self.tracker(.number, ["name": "Water", "inputMethod": "counter", "unit": "glasses", "scale": 0])
        let waterRow = try #require(HealthMapping.row("water"))
        #expect(waterRow.fits(water) && waterRow.unit(written: water.tracker.unit) == nil)
        let coffee = Self.tracker(.number, ["name": "Coffee", "inputMethod": "counter", "unit": "cups", "scale": 0])
        #expect(HealthMapping.row("caffeine")?.unit(written: coffee.tracker.unit) == nil)
    }

    static func tracker(_ substrate: Substrate, _ value: JSONObject) -> TrackerRef {
        let collection = substrate.collection.nsid
        return RepoRecord(uri: "at://did:plc:abc/\(collection)/3l2x", rkey: "3l2x", collection: collection, value: value)
    }

    /// The shape of a tracker a row takes: its substrate and how it is
    /// logged, where a counter and a typed value are one shape.
    @Test func whichTrackersHaveARowsShape() {
        func fitting(_ substrate: Substrate, _ input: InputMethod?) -> [String] {
            HealthMapping.all.filter { $0.fits(substrate: substrate, input: input) }.map(\.id)
        }
        let dayNumbers = [
            "steps", "distance", "activeEnergy", "exerciseMinutes", "standHours", "flights", "weight", "bodyFat", "sleep",
            "mindfulMinutes", "water", "caffeine", "restingHeartRate", "hrv", "alcoholicDrinks",
        ]
        #expect(fitting(.number, .value) == dayNumbers)
        #expect(fitting(.number, .counter) == Array(dayNumbers[..<12]) + ["brushedTeeth"] + Array(dayNumbers[12...]))
        #expect(fitting(.number, .toggle) == ["meditated", "workedOut", "brushedTeeth"])
        #expect(fitting(.number, .rating) == ["stateOfMind"])
        #expect(fitting(.number, .timer) == [])                   // retired, and no row's
        #expect(fitting(.number, nil) == [])
        #expect(fitting(.time, .clock) == ["mindfulSessions", "workouts"])
        #expect(fitting(.list, .choice) == ["menstrualFlow", "menopause"])
        #expect(fitting(.list, .note) == [] && fitting(.list, .composer) == [])
        #expect(fitting(.dataset, .form) == ["bloodPressure"])
        #expect(fitting(.game, .scorecard) == [] && fitting(.project, nil) == [])
        // The substrate has to be the row's: a list that says `value` is no number.
        #expect(fitting(.list, .value) == [] && fitting(.time, .value) == [])

        // A record: a time tracker and a form say their input by being what they are.
        func fitting(_ tracker: TrackerRef) -> [String] { HealthMapping.all.filter { $0.fits(tracker) }.map(\.id) }
        #expect(fitting(Self.tracker(.time, ["name": "Sitting", "categories": ["Morning"]])) == ["mindfulSessions", "workouts"])
        #expect(fitting(Self.tracker(.dataset, ["name": "Blood pressure"])) == ["bloodPressure"])
        #expect(fitting(Self.tracker(.number, ["name": "Meditate", "inputMethod": "toggle"])) == ["meditated", "workedOut", "brushedTeeth"])
        #expect(fitting(Self.tracker(.number, ["name": "No input"])) == [])
        #expect(fitting(Self.tracker(.number, ["name": "A newer input", "inputMethod": "dial"])) == [])
        #expect(fitting(Self.tracker(.project, ["name": "Kitchen"])) == [])
        #expect(fitting(Self.tracker(.game, ["name": "Darts"])) == [])
        let entry = RepoRecord(uri: "at://did:plc:abc/to.atpota.tracker.entry/3l2x", rkey: "3l2x",
                               collection: TrackerCollection.entry.nsid, value: ["inputMethod": "toggle"])
        #expect(fitting(entry) == [])
    }

    /// A link names its metric, not its preset: the row is found by the
    /// metric, and by the aggregation where a metric has several rows.
    @Test func aLinkFindsItsRow() {
        func row(_ raw: JSONObject) -> String? { HealthMapping.row(for: HealthLink(raw: raw))?.id }
        #expect(row(["metric": "steps", "aggregation": "sum"]) == "steps")
        #expect(row(["metric": "steps"]) == "steps")
        #expect(row(["metric": "mindfulSession", "aggregation": "sum"]) == "mindfulMinutes")
        #expect(row(["metric": "mindfulSession", "aggregation": "any"]) == "meditated")
        #expect(row(["metric": "mindfulSession"]) == "mindfulSessions")
        #expect(row(["metric": "workout"]) == "workouts")
        #expect(row(["metric": "workout", "aggregation": "any"]) == "workedOut")
        // One row for the metric: whatever the aggregation (20 §9: weight's mean, brushed teeth's any).
        #expect(row(["metric": "bodyMass", "aggregation": "mean"]) == "weight")
        #expect(row(["metric": "toothbrushing", "aggregation": "any"]) == "brushedTeeth")
        #expect(row(["metric": "hrvSDNN"]) == "hrv")
        #expect(row(["metric": "menopausalState", "aggregation": "latest"]) == "menopause")
        // No row.
        #expect(row(["metric": "hrvRMSSD", "aggregation": "mean"]) == nil)
        #expect(row(["metric": "bleedingAfterMenopause"]) == nil)
        #expect(row(["metric": "mindfulSession", "aggregation": "mean"]) == nil)
        #expect(row(["metric": "workout", "aggregation": "sum"]) == nil)
        #expect(row(["direction": "read"]) == nil && row([:]) == nil && row(["metric": 3]) == nil)
        // An aggregation key this build cannot read tells no row where the
        // metric has several (25 §9.4: such a link saves nothing). It is no
        // "no aggregation", which would be the per-sample row that saves.
        #expect(row(["metric": "mindfulSession", "aggregation": "median"]) == nil)
        #expect(row(["metric": "mindfulSession", "aggregation": 5]) == nil)
        #expect(row(["metric": "mindfulSession", "aggregation": .null]) == nil)
        #expect(row(["metric": "mindfulSession", "aggregation": "SUM"]) == nil)
        #expect(row(["metric": "workout", "aggregation": "median"]) == nil)
        #expect(row(["metric": "workout", "aggregation": 5]) == nil)
        #expect(row(["metric": "workout", "aggregation": .null]) == nil)
        // A metric with one row is still that row.
        #expect(row(["metric": "water", "aggregation": "median"]) == "water")
        #expect(row(["metric": "bodyMass", "aggregation": .null]) == "weight")

        // Every row is found again from a link made of it, for each input it can be logged with.
        for mapping in HealthMapping.all {
            for input in mapping.inputs {
                var link = HealthLink(metric: mapping.metric.rawValue, direction: .read, linkedAt: "2026-10-20T09:12:04.000Z")
                link.aggregation = mapping.aggregation(for: input)
                #expect(HealthMapping.row(for: link) == mapping, "\(mapping.id) by \(input.rawValue)")
            }
        }
    }

    @Test func rowsOfAMetric() {
        #expect(HealthMapping.rows(metric: "mindfulSession").map(\.id) == ["mindfulMinutes", "meditated", "mindfulSessions"])
        #expect(HealthMetric.mindfulSession.mappings.map(\.id) == ["mindfulMinutes", "meditated", "mindfulSessions"])
        #expect(HealthMetric.workout.mappings.map(\.id) == ["workouts", "workedOut"])
        #expect(HealthMetric.bodyMass.mappings.map(\.id) == ["weight"])
        #expect(HealthMetric.hrvRMSSD.mappings.isEmpty)
        #expect(HealthMapping.rows(metric: "bleedingAfterMenopause").isEmpty && HealthMapping.rows(metric: "").isEmpty)
        // Every metric but hrvRMSSD has a row, and every row's metric is in the catalog.
        for metric in HealthMetric.allCases {
            #expect(metric.mappings.isEmpty == (metric == .hrvRMSSD), "\(metric.rawValue)")
            #expect(metric.mappings == HealthMapping.rows(metric: metric.rawValue))
        }
        // Where a metric has several rows, their aggregations tell them apart.
        for metric in HealthMetric.allCases {
            let aggregations = metric.mappings.map(\.aggregation)
            #expect(Set(aggregations).count == aggregations.count, "\(metric.rawValue)")
        }
    }

    /// 20 §9, Brushed teeth: "count (or 1 if any)".
    @Test func theDaysFigureGoesByTheInput() throws {
        let teeth = try #require(HealthMapping.row("brushedTeeth"))
        #expect(teeth.aggregation(for: .toggle) == .any)
        #expect(teeth.aggregation(for: .counter) == .count)
        #expect(teeth.aggregation(for: nil) == .count)
        #expect(HealthMapping.row("standHours")?.aggregation(for: .counter) == .count)
        #expect(HealthMapping.row("standHours")?.aggregation(for: .value) == .count)
        for row in HealthMapping.all where row.id != "brushedTeeth" {
            for input in row.inputs { #expect(row.aggregation(for: input) == row.aggregation, "\(row.id)") }
        }
        #expect(HealthMapping.row("workouts")?.aggregation(for: .clock) == nil)
    }

    // MARK: - 00 C-8, 20 §10, 25 §9.3: the link

    /// 20 §10's object with 25 §9.3's `publishFrom`: every key of C-8.
    static let full: JSONObject = [
        "metric": "mindfulSession", "direction": "both", "aggregation": "sum", "unit": "min", "publish": true,
        "publishFrom": "2026-10-20", "categoryMap": [["category": "Sitting", "activity": "mindful"]],
        "linkedAt": "2026-10-20T09:12:04.000Z", "backfilledAt": "2026-10-21T07:00:00.000Z",
    ]

    @Test func theLinkReadsEveryKey() {
        let link = HealthLink(raw: Self.full)
        #expect(link.metric == "mindfulSession")
        #expect(link.direction == .both)
        #expect(link.aggregation == .sum)
        #expect(link.unit == "min")
        #expect(link.publish == true)
        #expect(link.publishFrom == "2026-10-20")
        #expect(link.categoryMap == [HealthCategoryMap(category: "Sitting", activity: "mindful")])
        #expect(link.linkedAt == "2026-10-20T09:12:04.000Z")
        #expect(link.backfilledAt == "2026-10-21T07:00:00.000Z")
        #expect(link.effectivePublish && link.reads && link.saves)
        // C-8's eight keys and `publishFrom`.
        #expect(Set(Self.full.keys) == [
            "metric", "direction", "aggregation", "unit", "publish", "categoryMap", "linkedAt", "backfilledAt", "publishFrom",
        ])
    }

    @Test func theLinkWritesEveryKey() {
        var link = HealthLink()
        #expect(link.raw.isEmpty)
        link.metric = "mindfulSession"
        link.direction = .both
        link.aggregation = .sum
        link.unit = "min"
        link.publish = true
        link.publishFrom = "2026-10-20"
        link.categoryMap = [HealthCategoryMap(category: "Sitting", activity: HealthCategoryMap.mindful)]
        link.linkedAt = "2026-10-20T09:12:04.000Z"
        link.backfilledAt = "2026-10-21T07:00:00.000Z"
        #expect(link.raw == Self.full)
        #expect(link == HealthLink(raw: Self.full))

        // nil takes a key out, and never leaves a null.
        link.publish = nil
        link.publishFrom = nil
        link.aggregation = nil
        link.unit = nil
        link.categoryMap = nil
        link.backfilledAt = nil
        #expect(link.raw == ["metric": "mindfulSession", "direction": "both", "linkedAt": "2026-10-20T09:12:04.000Z"])
        #expect(link == HealthLink(metric: "mindfulSession", direction: .both, linkedAt: "2026-10-20T09:12:04.000Z"))
        link.metric = nil
        link.direction = nil
        link.linkedAt = nil
        #expect(link.raw.isEmpty && link == HealthLink())
    }

    /// 20 §10's string sets, and the two checkboxes of 25 §2.1 as a direction.
    @Test func directionsAndAggregations() {
        #expect(HealthLinkDirection.allCases.map(\.rawValue) == ["read", "write", "both"])
        #expect(HealthAggregation.allCases.map(\.rawValue) == ["sum", "mean", "latest", "min", "max", "count", "any"])

        #expect(HealthLinkDirection.read.reads && !HealthLinkDirection.read.saves)
        #expect(!HealthLinkDirection.write.reads && HealthLinkDirection.write.saves)
        #expect(HealthLinkDirection.both.reads && HealthLinkDirection.both.saves)
        #expect(HealthLinkDirection(reads: true, saves: true) == .both)
        #expect(HealthLinkDirection(reads: true, saves: false) == .read)
        #expect(HealthLinkDirection(reads: false, saves: true) == .write)
        #expect(HealthLinkDirection(reads: false, saves: false) == nil)
        for direction in HealthLinkDirection.allCases {
            #expect(HealthLinkDirection(reads: direction.reads, saves: direction.saves) == direction)
        }

        #expect(HealthLink(raw: ["direction": "read"]).reads && !HealthLink(raw: ["direction": "read"]).saves)
        #expect(!HealthLink(raw: ["direction": "write"]).reads && HealthLink(raw: ["direction": "write"]).saves)
        // No direction, or one this app does not know: neither.
        for raw: JSONObject in [[:], ["direction": "sideways"], ["direction": true], ["direction": .null], ["direction": "Read"]] {
            let link = HealthLink(raw: raw)
            #expect(link.direction == nil && !link.reads && !link.saves, "\(raw)")
        }
    }

    /// What a record holds is kept, whatever it is; a typed getter reads
    /// only its own kind.
    @Test func theLinkIsLenient() {
        let odd: JSONObject = [
            "metric": 7, "direction": "sideways", "aggregation": "median", "unit": ["mL"], "publish": "true",
            "publishFrom": 20_261_020, "categoryMap": "Sitting", "linkedAt": .null, "backfilledAt": false, "future": ["a": [1, .null]],
        ]
        var link = HealthLink(raw: odd)
        #expect(link.metric == nil && link.direction == nil && link.aggregation == nil && link.unit == nil)
        #expect(link.publish == nil && link.publishFrom == nil && link.categoryMap == nil)
        #expect(link.linkedAt == nil && link.backfilledAt == nil)
        // Only `true` publishes.
        #expect(!link.effectivePublish)
        #expect(!HealthLink().effectivePublish && !HealthLink(raw: ["publish": false]).effectivePublish)
        #expect(!HealthLink(raw: ["publish": 1]).effectivePublish && !HealthLink(raw: ["publish": .null]).effectivePublish)
        #expect(HealthLink(raw: ["publish": true]).effectivePublish)

        // Reading changed nothing, and an edit of one key leaves the rest as they were.
        #expect(link.raw == odd)
        link.unit = "mL"
        var want = odd
        want["unit"] = "mL"
        #expect(link.raw == want)
        #expect(link.raw["future"] == ["a": [1, .null]])

        // An id this build does not know is still the link's metric.
        #expect(HealthLink(raw: ["metric": "bleedingAfterMenopause"]).metric == "bleedingAfterMenopause")
        // A day key is kept as written: the gate compares it, the lens does not judge it.
        #expect(HealthLink(raw: ["publishFrom": "soon"]).publishFrom == "soon")
    }

    /// The links the other specs write out: 25 §9.6's base case B and its
    /// save case, and 25 §9.2's device-held link.
    @Test func theSpecsOwnLinks() {
        let b = HealthLink(raw: ["metric": "steps", "direction": "read", "publish": true, "publishFrom": "2026-10-20"])
        #expect(b.metric == "steps" && b.knownMetric == .steps && b.direction == .read)
        #expect(b.reads && !b.saves && b.effectivePublish && b.publishFrom == "2026-10-20")
        #expect(HealthMapping.row(for: b)?.id == "steps")

        let water = HealthLink(raw: ["metric": "water", "direction": "both"])
        #expect(water.reads && water.saves && !water.effectivePublish && water.publishFrom == nil)
        #expect(water.knownMetric?.isWritable == true)

        let local = HealthLink(raw: ["metric": "menstrualFlow", "direction": "read", "linkedAt": "2026-10-20T09:20:00.000Z"])
        #expect(local == HealthLink(metric: "menstrualFlow", direction: .read, linkedAt: "2026-10-20T09:20:00.000Z"))
        #expect(local.reads && !local.effectivePublish && HealthMapping.row(for: local)?.id == "menstrualFlow")
    }

    /// 25 §9.3: copying is turned on, off, and on again in the record.
    @Test func publishFromInTheRecord() {
        var link = HealthLink(metric: "steps", direction: .read, linkedAt: "2026-10-12T08:00:00.000Z")
        #expect(!link.effectivePublish && link.publishFrom == nil)
        link.publish = true
        link.publishFrom = "2026-10-20"
        #expect(link.raw == [
            "metric": "steps", "direction": "read", "linkedAt": "2026-10-12T08:00:00.000Z", "publish": true, "publishFrom": "2026-10-20",
        ])
        // Stop copying: `publish = false`, `publishFrom` removed.
        link.publish = false
        link.publishFrom = nil
        #expect(link.raw == ["metric": "steps", "direction": "read", "linkedAt": "2026-10-12T08:00:00.000Z", "publish": false])
        #expect(!link.effectivePublish)
        link.publish = true
        link.publishFrom = "2026-11-01"
        #expect(link.effectivePublish && link.publishFrom == "2026-11-01")
    }

    /// 20 §9, §10: a time tracker's categories and the activity each is.
    @Test func theCategoryMap() {
        let link = HealthLink(raw: [
            "metric": "workout", "direction": "both",
            "categoryMap": [
                ["category": "Run", "activity": "running"], ["category": "Ride", "activity": "cycling"],
                ["category": "Jog", "activity": "running"], ["category": "Run", "activity": "walking"],
                "Swim", ["category": 4, "activity": "swimming"], ["category": "Yoga"],
                ["category": "Sitting", "activity": "mindful", "note": "kept"],
            ],
        ])
        // Items that are no object are left out, as every list of a lens leaves them out.
        #expect(link.categoryMap?.count == 7)
        #expect(link.activity(forCategory: "Run") == "running")           // the first that names it
        #expect(link.activity(forCategory: "Ride") == "cycling")
        #expect(link.activity(forCategory: "Jog") == "running")
        #expect(link.activity(forCategory: "Sitting") == HealthCategoryMap.mindful)
        #expect(link.activity(forCategory: "Yoga") == nil)                // matched to nothing
        #expect(link.activity(forCategory: "Walk") == nil && link.activity(forCategory: nil) == nil)
        #expect(link.activity(forCategory: "run") == nil && link.activity(forCategory: "") == nil)
        #expect(link.category(forActivity: "running") == "Run")
        #expect(link.category(forActivity: "walking") == "Run")
        #expect(link.category(forActivity: "mindful") == "Sitting")
        #expect(link.category(forActivity: "swimming") == nil)            // its category is no string
        #expect(link.category(forActivity: "rowing") == nil)
        #expect(HealthCategoryMap.mindful == "mindful")

        // A name is its code units: two spellings of one accent are two categories.
        let accents = HealthLink(raw: ["categoryMap": [["category": "Caf\u{E9}", "activity": "walking"]]])
        #expect(accents.activity(forCategory: "Caf\u{E9}") == "walking")
        #expect(accents.activity(forCategory: "Cafe\u{301}") == nil)

        #expect(HealthLink().activity(forCategory: "Run") == nil && HealthLink().category(forActivity: "running") == nil)
        #expect(HealthLink(raw: ["categoryMap": []]).activity(forCategory: "Run") == nil)

        // An item keeps what it does not know, and reads and writes its two keys.
        var item = HealthCategoryMap(raw: ["category": "Sitting", "activity": "mindful", "note": "kept"])
        #expect(item.category == "Sitting" && item.activity == "mindful")
        item.activity = "yoga"
        #expect(item.raw == ["category": "Sitting", "activity": "yoga", "note": "kept"])
        item.category = nil
        #expect(item.raw == ["activity": "yoga", "note": "kept"])
        #expect(HealthCategoryMap(category: "Run", activity: "running").raw == ["category": "Run", "activity": "running"])
    }

    /// A link is written as its object, and read back as the same link.
    @Test func theLinkIsItsObjectInJSON() throws {
        let link = HealthLink(raw: Self.full)
        #expect(link.json == .object(Self.full))
        #expect(HealthLink(json: .object(Self.full)) == link)
        #expect(HealthLink(json: "steps") == nil && HealthLink(json: .null) == nil && HealthLink(json: [1]) == nil)

        let data = try JSONEncoder().encode(link)
        #expect(try TrackerJSON.decode(data) == .object(Self.full))       // not {"raw": {…}}
        #expect(try JSONDecoder().decode(HealthLink.self, from: data) == link)
        #expect(try JSONDecoder().decode(HealthLink.self, from: TrackerJSON.encode(.object(Self.full))) == link)
    }

    // MARK: - The tracker record's `health` key

    /// 00 C-8, K1.2's `healthRaw`: the typed accessor is over the same key.
    @Test func aTrackersHealthLink() {
        let b: JSONObject = ["metric": "steps", "direction": "read", "publish": true, "publishFrom": "2026-10-20"]
        var tracker = TrackerValue(raw: ["name": "Steps", "unit": "steps", "health": .object(b)])
        #expect(tracker.health == HealthLink(raw: b))
        #expect(tracker.health?.raw == tracker.healthRaw)
        #expect(tracker.health?.metric == "steps" && tracker.health?.reads == true)

        // An edit through the lens lands in the record, and nowhere else.
        tracker.health?.publish = false
        tracker.health?.publishFrom = nil
        #expect(tracker.raw == ["name": "Steps", "unit": "steps", "health": ["metric": "steps", "direction": "read", "publish": false]])
        #expect(tracker.healthRaw == ["metric": "steps", "direction": "read", "publish": false])

        // `healthRaw` still sets it, and the lens reads what it set.
        tracker.healthRaw = ["metric": "water", "direction": "both", "future": [1, .null]]
        #expect(tracker.health?.metric == "water" && tracker.health?.saves == true)
        #expect(tracker.health?.raw["future"] == [1, .null])

        // A whole link, and none: nil removes the key (25 §9.3, unlink).
        let linked = HealthLink(metric: "bodyMass", direction: .both, linkedAt: "2026-10-20T09:12:04.000Z")
        tracker.health = linked
        #expect(tracker.raw["health"] == linked.json && tracker.healthRaw == linked.raw)
        tracker.health = nil
        #expect(!tracker.has("health") && tracker.healthRaw == nil)
        #expect(tracker.raw == ["name": "Steps", "unit": "steps"])
        // An edit through a link that is not there makes none.
        tracker.health?.publish = true
        #expect(tracker.health == nil && !tracker.has("health"))

        // Only an object is a link.
        #expect(TrackerValue(raw: ["health": "steps"]).health == nil)
        #expect(TrackerValue(raw: ["health": .null]).health == nil)
        #expect(TrackerValue(raw: ["health": .array([.object(b)])]).health == nil)
        #expect(TrackerValue().health == nil)
        #expect(TrackerValue(raw: ["health": [:]]).health == HealthLink())
    }

    /// The link survives what the web does to a record, and a patch sets or
    /// removes it whole (25 §9.3).
    @Test func theLinkThroughEditsAndPatches() {
        let b: JSONObject = ["metric": "steps", "direction": "read", "publish": true, "publishFrom": "2026-10-20", "future": 1]
        let tracker = TrackerValue(raw: ["name": "Steps", "health": .object(b)])
        // A web edit spreads the record over itself: the key and what is in it stay.
        #expect(tracker.merged(with: ["name": "Steps a day", "unit": "steps"]).health == HealthLink(raw: b))

        var stop = RecordPatch()
        var held = HealthLink(raw: b)
        held.publish = false
        held.publishFrom = nil
        stop.set("health", held)
        #expect(tracker.merged(with: stop).healthRaw == ["metric": "steps", "direction": "read", "publish": false, "future": 1])

        var unlink = RecordPatch()
        unlink.set("health", HealthLink?.none)
        #expect(unlink.removed == ["health"])
        #expect(tracker.merged(with: unlink).health == nil)
        #expect(tracker.merged(with: unlink).raw == ["name": "Steps"])

        // On a record, through its tracker lens.
        var record = Self.tracker(.number, ["name": "Steps", "inputMethod": "counter"])
        #expect(record.tracker.health == nil)
        record.tracker.health = HealthLink(raw: b)
        #expect(record.value["health"] == .object(b))
        record.tracker.health?.unit = "count"
        #expect(record.tracker.health?.unit == "count" && record.value["health"]?.objectValue?["future"] == 1)
    }
}
