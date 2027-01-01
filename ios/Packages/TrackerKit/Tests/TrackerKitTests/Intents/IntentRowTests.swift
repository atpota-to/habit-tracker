// A form's row from one line (docs/ios/port/21-appintents-siri.md §7.9; the
// MCP server's `log_row`): which column each part of the line is, what it
// holds, and what is refused in words.

import Foundation
import Testing
@testable import TrackerKit

@Suite struct IntentRowTests {
    typealias V = StoreVectors

    private static let lift: JSONObject = [
        "name": "Lift", "inputMethod": "form",
        "fields": [
            ["key": "exercise", "label": "Exercise", "type": "choice", "vocabulary": ["Squat", "Bench"]],
            ["key": "reps", "label": "Reps", "type": "number", "required": true],
            ["key": "weight", "label": "Weight", "type": "number", "dimension": "mass", "unit": "g", "scale": 1],
            ["key": "rest", "label": "Rest", "type": "duration", "unit": "min"],
            ["key": "felt", "label": "How it felt", "type": "rating", "min": 1, "max": 5],
            ["key": "warm", "label": "Warmed up", "type": "toggle"],
            ["key": "notes", "label": "Notes", "type": "text"],
        ],
    ]

    private func resolve(_ value: JSONObject = lift, _ line: String, _ system: UnitSystem = .metric, locks: InputLocks = .empty,
                         locale: String = "en_GB") -> Result<(fields: [FieldValue], row: LoggedRow), IntentLogRefusal> {
        let locale = Locale(identifier: locale), cal = JSCalendar(timeZone: TimeZone(identifier: "Europe/London")!)
        let schema = DatasetSchema(cal: cal, locale: locale, words: DateWords(locale: locale, cal: cal), viewer: UnitsViewer(system: system, did: V.me, locale: locale))
        return IntentLogging.resolveRow(V.row("dataset", "a", value), values: line, locks: locks, schema: schema)
    }

    private func words(_ result: Result<(fields: [FieldValue], row: LoggedRow), IntentLogRefusal>) -> String? {
        if case .failure(let why) = result { why.message } else { nil }
    }

    @Test func aRowFromALine() throws {
        let (fields, row) = try resolve(Self.lift, "reps=8, Weight = 82.5 kg; exercise=squat\nHow it felt=4, rest=2 min, warmed up=Yes").get()
        // As the form orders them, however they were said.
        #expect(fields.map(\.raw) == [
            ["key": "exercise", "choice": "Squat"], ["key": "reps", "value": 8], ["key": "weight", "value": 825_000],
            ["key": "rest", "value": 2], ["key": "felt", "value": 4], ["key": "warm", "value": 1],
        ])
        #expect(row.trackerName == "Lift" && row.noun == "row" && row.line == "Squat · 8 · 82.5 kg · 2 min · 4 · Yes")
    }

    /// With none said, a figure is in the unit its column reads in.
    @Test func itsUnits() throws {
        func weight(_ line: String, _ system: UnitSystem = .metric) throws -> JSONValue? {
            try resolve(Self.lift, "reps=1, weight=\(line)", system).get().fields.last?.raw["value"]
        }
        #expect(try weight("60") == 600_000 && weight("60kg", .imperial) == 600_000 && weight("150 lbs") == 680_389 && weight("150", .imperial) == 680_389)
        #expect(words(resolve(Self.lift, "reps=1, weight=60 km"))?.hasPrefix("Weight takes ") == true)
        #expect(words(resolve(Self.lift, "reps=8 kg")) == "Reps has no unit and doesn’t convert units.")
        #expect(words(resolve(Self.lift, "reps=1, rest=2 h")) == "Rest counts min and doesn’t convert units.")
    }

    /// Words hold commas, and a figure its groups.
    @Test func aCommaInsideAValue() throws {
        let (fields, _) = try resolve(Self.lift, "notes=Slow, then steady; no belt, reps=1,250").get()
        #expect(fields.map(\.raw) == [["key": "reps", "value": 1250], ["key": "notes", "text": "Slow, then steady; no belt"]])
        #expect(try resolve(Self.lift, "notes=a=b, reps=2").get().fields.last?.raw["text"] == "a=b")
        #expect(try resolve(Self.lift, "reps=7, weight=82,5", locale: "de_DE").get().fields.last?.raw["value"] == 825_000)
    }

    @Test func aLineThatIsntARow() {
        for line in ["", "  ", "8 reps of squat", "reps=", "reps= , notes="] {
            #expect(words(resolve(Self.lift, line))
                == "Write each column and its value, like Exercise=10. Lift has Exercise, Reps, Weight, Rest, How it felt, Warmed up and Notes.", "\(line)")
        }
        #expect(words(resolve(Self.lift, "rep=8"))
            == "Lift has no column called rep. It has Exercise, Reps, Weight, Rest, How it felt, Warmed up and Notes.")
        #expect(words(resolve(Self.lift, "weight=60")) == "Fill in Reps to log this row.")
        #expect(words(resolve(Self.lift, "reps=lots")) == "Reps needs a number, like 12 or 7.5.")
        #expect(words(resolve(Self.lift, "reps=-3")) == "Reps takes 0 or more.")
        #expect(words(resolve(Self.lift, "reps=1, exercise=Curl")) == "Exercise takes Squat or Bench.")
        #expect(words(resolve(Self.lift, "reps=1, felt=9")) == "How it felt takes 1 to 5.")
        #expect(words(resolve(Self.lift, "reps=1, warm=maybe")) == "Warmed up takes yes or no.")
        #expect(words(resolve(Self.lift, "reps=1, notes=\(String(repeating: "a", count: 3001))")) == "A note takes up to 3,000 characters.")
        #expect(words(IntentLogging.resolveRow(V.row("number", "b", ["name": "Water"]), values: "a=1", locks: .empty,
                                               schema: DatasetSchema(cal: V.london, locale: Locale(identifier: "en_GB"),
                                                                     words: DateWords(locale: Locale(identifier: "en_GB"), cal: V.london),
                                                                     viewer: UnitsViewer(system: .metric, did: V.me)))) == "Water isn’t a form tracker.")
    }

    /// A private column that can't go where it is kept refuses the whole row,
    /// and one that has to be filled in and can't be doesn't hold it up.
    @Test func aPrivateColumn() throws {
        let locks = InputLocks([InputLock(key: "reps", words: try #require(FieldPrivacy.lockWords[.unavailable]))])
        #expect(words(resolve(Self.lift, "reps=8, weight=60", locks: locks)) == "Reps is kept in your private space, which isn’t available here.")
        #expect(try resolve(Self.lift, "weight=60", locks: locks).get().fields.count == 1)
    }

    /// A workout is a form: its moving time is a clock, and its line its own.
    @Test func aWorkout() throws {
        var running = try #require(OnboardingPresets.preset("workout-run")?.raw)
        running["name"] = "Running"
        let (fields, row) = try resolve(running, "distance=10.2 km, moving time=52:10").get()
        #expect(fields.map(\.raw) == [["key": "distance", "value": 10_200_000], ["key": "moving", "value": 3130]])
        #expect(row.noun == "run" && row.line == "10.2 km · 52:10 · 5:07 /km")
        #expect(words(resolve(running, "moving=soon")) == "Moving time needs h:mm:ss, mm:ss or minutes.")
    }

    @Test func aNoteBesideIt() throws {
        #expect(try IntentLogging.rowNote("  \n").get() == nil && IntentLogging.rowNote(nil).get() == nil)
        #expect(try IntentLogging.rowNote(" Felt strong ").get() == "Felt strong")
        #expect(throws: IntentLogRefusal.longNote) { try IntentLogging.rowNote(String(repeating: "a", count: 3001)).get() }
    }
}
