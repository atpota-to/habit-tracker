// A figure said to Siri (docs/ios/port/21-appintents-siri.md §3.6, vectors
// §7.1 and §7.12, run in Node over the web's `units.js`, `figures.js` and
// `workout.js`): what is stored, what is said back, and what is refused in
// words.

import Foundation
import Testing
@testable import TrackerKit

@Suite struct IntentLoggingTests {
    typealias V = StoreVectors

    private let metric = UnitsViewer(system: .metric, did: V.me), imperial = UnitsViewer(system: .imperial, did: V.me)
    private let gb = Locale(identifier: "en_GB")
    private let london = JSCalendar(timeZone: TimeZone(identifier: "Europe/London")!)

    private static let run: JSONObject = ["name": "Run", "inputMethod": "value", "unit": "m", "scale": 3, "dimension": "distance"]
    private static let water: JSONObject = ["name": "Water", "inputMethod": "counter", "unit": "glasses", "scale": 0]

    private func number(_ value: JSONObject, _ viewer: UnitsViewer) -> TrackerSnapshot {
        TrackerSnapshot(V.row("number", "a", value), device: nil, isMood: false, viewer: viewer)
    }

    private func said(_ value: JSONObject, _ figure: Double, _ unit: String? = nil, _ viewer: UnitsViewer? = nil)
        -> Result<LoggedNumber, IntentLogRefusal> {
        IntentLogging.resolveNumber(number(value, viewer ?? metric), value: figure, unit: unit, locale: gb)
    }

    private func words(_ result: Result<some Any, IntentLogRefusal>) -> String? {
        if case .failure(let why) = result { why.message } else { nil }
    }

    // MARK: A number (§7.1)

    @Test func aMeasuredFigure() throws {
        var pinned = Self.run
        pinned["unitOverride"] = "km"
        let rows: [(value: JSONObject, viewer: UnitsViewer, figure: Double, unit: String?, stored: Int, text: String)] = [
            (Self.run, metric, 5, nil, 5_000_000, "5 km"),
            (Self.run, imperial, 5, nil, 8_046_720, "5 mi"),
            (Self.run, imperial, 5, "km", 5_000_000, "5 km"),
            (Self.run, metric, 5, "km", 5_000_000, "5 km"),
            (Self.run, metric, 3, "mi", 4_828_032, "3 mi"),
            (Self.run, imperial, 3, "mi", 4_828_032, "3 mi"),
            (pinned, imperial, 5, nil, 5_000_000, "5 km"),
            (["name": "Weight", "inputMethod": "value", "unit": "g", "scale": 1, "dimension": "mass"], metric, 150, "lb", 680_389, "150 lb"),
            (["name": "Oven", "inputMethod": "value", "unit": "°C", "scale": 2, "dimension": "temperature"], metric, 98.6, "°F", 3700, "98.6 °F"),
        ]
        for row in rows {
            let logged = try said(row.value, row.figure, row.unit, row.viewer).get()
            #expect(logged.stored == row.stored && logged.text == row.text)
            #expect(logged.value == row.figure, "a Shortcut reads back what was said")
        }
        #expect(try said(Self.run, 5, nil, imperial).get().unit == "mi")
    }

    /// A unit of its own words is its own, and converts nothing else.
    @Test func aFreeTextFigure() throws {
        #expect(try said(Self.water, 2).get() == LoggedNumber(value: 2, unit: "glasses", stored: 2, text: "2 glasses"))
        #expect(words(said(Self.water, 2, "L")) == "Water counts glasses and doesn’t convert units.")
        #expect(try said(Self.water, 2, " Glasses ").get().text == "2 glasses")
        let litres: JSONObject = ["name": "Water", "inputMethod": "value", "unit": "litres", "scale": 2]
        #expect(try said(litres, 2, "L").get() == LoggedNumber(value: 2, unit: "litres", stored: 200, text: "2 litres"))
        #expect(words(said(litres, 2, "ml")) == "Water counts litres and doesn’t convert units.")
        let plain: JSONObject = ["name": "Push-ups", "inputMethod": "counter"]
        #expect(try said(plain, 12).get().text == "12")
        #expect(words(said(plain, 12, "kg")) == "Push-ups has no unit and doesn’t convert units.")
    }

    @Test func aUnitOfAnotherKind() {
        #expect(words(said(Self.run, 5, "ft")) == "Run takes kilometres, miles, metres or yards.")
        #expect(words(said(Self.run, 5, "kg", imperial)) == "Run takes kilometres, miles, metres or yards.")
        #expect(words(said(Self.run, 5, "leagues")) == "Run takes kilometres, miles, metres or yards.")
    }

    /// As the log sheet, which has no figure under 0, and an entry, which holds
    /// an integer.
    @Test func aFigureNobodyCanLog() {
        #expect(words(said(Self.run, -1)) == "Run takes 0 or more." && words(said(Self.water, -2)) == "Water takes 0 or more.")
        for figure in [Double.nan, .infinity, 1e300] {
            #expect(words(said(Self.run, figure)) == "Run can’t log that figure.")
            #expect(words(said(Self.water, figure)) == "Water can’t log that figure.")
        }
        let mood: JSONObject = ["name": "Mood", "inputMethod": "rating", "rating": ["min": 1, "max": 5]]
        #expect(words(said(mood, 6)) == "Mood takes 1 to 5." && words(said(mood, 0)) == "Mood takes 1 to 5.")
        #expect(words(said(mood, 4)) == nil)
        let notes = TrackerSnapshot(id: "x", name: "Journal", substrate: .list)
        #expect(words(IntentLogging.resolveNumber(notes, value: 1, unit: nil, locale: gb)) == "Journal isn’t a number tracker.")
    }

    /// The store's guardrail speaks in the reader's units, over what a figure
    /// comes to.
    @Test func overTheDailyCap() throws {
        var capped = Self.run
        capped["entry"] = ["max": 50_000_000]
        let logged = try said(capped, 60, nil, imperial).get()
        #expect(logged.stored == 96_560_640)
        let tracker = V.row("number", "a", capped)
        let check = EntryGuardrails.check(tracker.tracker.entryConfig, finalScaled: logged.stored, scale: 3, unit: "m", tracker: tracker,
                                          viewer: imperial, locale: gb)
        #expect(check.message == "Over the daily cap of 31.07 mi")
    }

    // MARK: A workout (§7.12)

    private func workout(_ preset: String, _ change: (inout JSONObject) -> Void = { _ in }) throws -> FigureHolder {
        var value = try #require(OnboardingPresets.preset("workout-\(preset)")?.raw)
        value["name"] = .string(["run": "Running", "swim": "Swimming", "ride": "Cycling"][preset] ?? preset)
        change(&value)
        return FigureHolder(uri: V.uri("dataset", preset), value: value)
    }

    private func row(_ t: FigureHolder, _ viewer: UnitsViewer, distance: Double? = nil, _ unit: String? = nil, moving: String? = nil,
                     elevation: Double? = nil, _ elevationUnit: String? = nil, locks: InputLocks = .empty)
        -> Result<(fields: [FieldValue], row: LoggedRow), IntentLogRefusal> {
        IntentLogging.resolveWorkout(t, distance: distance, distanceUnit: unit, moving: moving, elevation: elevation,
                                     elevationUnit: elevationUnit, locks: locks, viewer: viewer)
    }

    private func words(_ result: Result<(fields: [FieldValue], row: LoggedRow), IntentLogRefusal>) -> String? {
        if case .failure(let why) = result { why.message } else { nil }
    }

    @Test func aWorkout() throws {
        let running = try workout("run"), swimming = try workout("swim"), cycling = try workout("ride")
        let rows: [(FigureHolder, UnitsViewer, Double, String?, String, stored: Int, moving: Int, dialog: String)] = [
            (running, metric, 10.2, nil, "52:10", 10_200_000, 3130, "Logged the run to Running: 10.2 km · 52:10 · 5:07 /km."),
            (running, imperial, 10.2, nil, "52:10", 16_415_309, 3130, "Logged the run to Running: 10.2 mi · 52:10 · 5:07 /mi."),
            (running, imperial, 10.2, "km", "52:10", 10_200_000, 3130, "Logged the run to Running: 6.34 mi · 52:10 · 8:14 /mi."),
            (swimming, metric, 1500, nil, "28", 1_500_000, 1680, "Logged the swim to Swimming: 1,500 m · 28:00 · 1:52 /100 m."),
            (cycling, imperial, 24.3, "km", "1:00:00", 24_300_000, 3600, "Logged the ride to Cycling: 15.1 mi · 1:00:00 · 15.1 mph."),
        ]
        for (tracker, viewer, distance, unit, moving, stored, seconds, dialog) in rows {
            let (fields, logged) = try row(tracker, viewer, distance: distance, unit, moving: moving).get()
            #expect(fields.map(\.raw) == [["key": "distance", "value": .int(stored)], ["key": "moving", "value": .int(seconds)]])
            #expect("Logged the \(logged.noun) to \(logged.trackerName): \(logged.line)." == dialog)
        }
    }

    @Test func aMovingTime() throws {
        let running = try workout("run")
        let good = ["52": 3120, "52.5": 3150, "52:10": 3130, "1:02:05": 3725, "1h 05m": 3900, "52 minutes": 3120, "1 hour 5 minutes": 3900,
                    "45s": 45, "61:00": 3660, " 52:10 ": 3130]
        for (text, seconds) in good {
            #expect(try row(running, metric, moving: text).get().fields.map(\.raw) == [["key": "moving", "value": .int(seconds)]], "\(text)")
        }
        for text in ["52 minutes and 10 seconds", "0", "100:00:00", "abc"] {
            #expect(words(row(running, metric, distance: 5, moving: text)) == "Moving time needs h:mm:ss, mm:ss or minutes.", "\(text)")
        }
    }

    /// Only the columns the tracker keeps, and never a private one that can't
    /// go where it is kept.
    @Test func aColumnThatCantBeWritten() throws {
        let running = try workout("run"), swimming = try workout("swim")
        #expect(words(row(swimming, metric, distance: 1500, elevation: 10)) == "Swimming doesn’t keep elevation gain.")
        for (hold, why) in [(PartsHold.unavailable, "isn’t available here"), (.loading, "hasn’t loaded yet")] {
            let locks = InputLocks([InputLock(key: "distance", words: try #require(FieldPrivacy.lockWords[hold]))])
            #expect(words(row(running, metric, distance: 5, locks: locks)) == "Distance is kept in your private space, which \(why).")
            #expect(words(row(running, metric, moving: "28", locks: locks)) == nil)
        }
        let bare = try workout("run") { value in
            value["fields"] = .array((value["fields"]?.arrayValue ?? []).filter { $0.objectValue?["key"]?.stringValue != "moving" })
        }
        #expect(words(row(bare, metric, moving: "28")) == "Running doesn’t keep moving time.")
    }

    @Test func aWorkoutNobodyCanLog() throws {
        let running = try workout("run")
        #expect(words(row(running, metric)) == "Say a distance or a time to log.")
        #expect(words(row(running, metric, moving: "  ")) == "Say a distance or a time to log.")
        #expect(words(row(running, metric, distance: 5, "kg")) == "Distance takes kilometres, miles, metres or yards.")
        #expect(words(row(running, metric, distance: -5)) == "Distance takes 0 or more.")
        #expect(words(row(running, metric, distance: .infinity)) == "Distance can’t log that figure.")
        let form = FigureHolder(uri: V.uri("dataset", "lifts"), value: ["name": "Lifts", "fields": []])
        #expect(words(row(form, metric, distance: 5)) == "Lifts isn’t a workout tracker.")
        // A climb is in metres or feet, whatever the distance is in.
        let climb = try workout("run") { value in
            value["fields"] = .array((value["fields"]?.arrayValue ?? []).filter { $0.objectValue?["key"]?.stringValue != "elevation" }
                + [["key": "elevation", "label": "Elevation gain", "type": "number", "dimension": "elevation", "unit": "m", "scale": 3]])
        }
        #expect(try row(climb, metric, distance: 5, elevation: 100, "ft").get().fields.last?.raw == ["key": "elevation", "value": 30480])
        #expect(try row(climb, imperial, elevation: 100).get().fields.last?.raw == ["key": "elevation", "value": 30480])
        #expect(words(row(climb, metric, elevation: 100, "km")) == "Elevation gain takes metres or feet.")
    }

    // MARK: A category, and a line

    /// `mcp/src/atproto.js#logSession`, but that a word is known however it was
    /// said: Siri hears no capitals.
    @Test func aWordOfItsOwn() throws {
        let own = ["Deep", "Calls", " Caf\u{E9} ", ""]
        func pick(_ said: String?, _ own: [String] = own) -> Result<String?, IntentLogRefusal> { IntentLogging.pick(said, of: own, name: "Work") }
        for none in [nil, "", " \n\u{FEFF}"] { #expect(try pick(none).get() == nil && pick(none, []).get() == nil) }
        #expect(try pick("Deep").get() == "Deep" && pick(" calls ").get() == "Calls" && pick("CAF\u{C9}").get() == " Caf\u{E9} ")
        // The word itself before one that only sounds the same.
        #expect(try pick("deep", ["Deep", "deep"]).get() == "deep")
        #expect(words(pick("Admin")) == "Work takes Deep, Calls or Caf\u{E9}.")
        #expect(words(pick("Admin", ["Deep"])) == "Work takes Deep.")
        // With none of its own any word is one, as long as the lexicon takes.
        #expect(try pick(" Admin ", []).get() == "Admin" && pick("Admin", ["", " "]).get() == "Admin")
        #expect(try pick(String(repeating: "a", count: 101), []).get() == String(repeating: "a", count: 100))
        #expect(try pick(String(repeating: "\u{E9}", count: 101), []).get()?.utf8.count == 200)
    }

    @Test func aLine() throws {
        func entry(_ text: String, _ title: String? = nil, _ choice: String? = nil, own: [String] = [])
            -> Result<(text: String, title: String?, choice: String?), IntentLogRefusal> {
            let sky = V.row("list", "a", ["name": "Sky", "inputMethod": "choice", "vocabulary": .array(own.map(JSONValue.string))])
            return IntentLogging.listEntry(TrackerSnapshot(sky, device: nil, isMood: false, viewer: metric), text: text, title: title, choice: choice)
        }
        #expect(try entry(" Beans up ", " Garden ", " ").get() == ("Beans up", "Garden", nil))
        #expect(try entry("", "", "rain", own: ["Rain"]).get() == ("", nil, "Rain"))
        #expect(words(entry(" \u{FEFF}", "Garden")) == "Say what to write, or a choice.")
        #expect(words(entry("Beans up", nil, "Snow", own: ["Rain", "Fog"])) == "Sky takes Rain or Fog.")
        #expect(try entry(String(repeating: "\u{E9}", count: 3000) + " ").get().text.count == 3000)
        #expect(words(entry(String(repeating: "a", count: 3001))) == "A note takes up to 3,000 characters.")
        // Few characters, and more bytes than an entry's note holds.
        #expect(words(entry(String(repeating: "\u{1F468}\u{200D}\u{1F469}\u{200D}\u{1F467}", count: 2000))) == "A note takes up to 3,000 characters.")
        #expect(words(entry("a", String(repeating: "a", count: 201))) == "A title takes up to 200 characters.")
    }

    // MARK: Whose, and when

    @Test func anotherAccounts() {
        #expect(!IntentLogging.isAnothers(V.uri("number", "a"), than: V.me))
        #expect(IntentLogging.isAnothers("at://did:plc:other/to.atpota.tracker.number/a", than: V.me))
        // In a group's space it is its writer's.
        let mine = V.row("number", "a", space: V.group, [:]).uri
        #expect(!IntentLogging.isAnothers(mine, than: V.me))
        #expect(IntentLogging.isAnothers(mine.replacingOccurrences(of: "/\(V.me)/to.", with: "/did:plc:other/to."), than: V.me))
        #expect(!IntentLogging.isAnothers("morning", than: V.me))
    }

    @Test func theDay() throws {
        let now = HomeBench.at("2026-10-18T00:30")
        func day(_ at: String) -> Result<String, IntentLogRefusal> { IntentLogging.day(HomeBench.at(at), now: now, cal: london) }
        #expect(try day("2026-10-18T23:59").get() == "2026-10-18" && day("2026-10-17T23:59").get() == "2026-10-17")
        #expect(day("2026-10-19T00:00") == .failure(.laterDay))
        #expect(IntentLogRefusal.laterDay.message == "Pick a day up to today.")
    }
}
