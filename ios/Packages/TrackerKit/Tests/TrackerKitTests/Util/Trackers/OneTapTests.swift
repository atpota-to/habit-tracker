// The one-tap action of a list row: `src/utils/oneTap.js`
// (docs/ios/port/05-utils-trackers.md §5.17; `scripts/check-library.mjs`).

import Foundation
import Testing
@testable import TrackerKit

@Suite struct OneTapTests {
    static let cal = JSCalendar(timeZone: TimeZone(identifier: "Europe/London")!)
    static let now = cal.make(2026, 9, 18, 20, 20)
    static let today = "2026-10-18", yesterday = "2026-10-17"

    static func tracker(_ substrate: Substrate, _ value: JSONObject, uri: String = "at://did:plc:me/t/1") -> TrackerRef {
        RepoRecord(uri: uri, rkey: "1", collection: substrate.collection.nsid, value: value)
    }
    static func e(_ date: String, _ value: Int) -> EntryRef {
        RepoRecord(uri: "at://e/\(date)", rkey: date, collection: TrackerCollection.entry.nsid, value: ["date": .string(date), "value": .int(value)])
    }
    static func action(_ t: TrackerRef?, _ entries: [EntryRef] = [], running: String? = nil, device: HealthDeviceEntry? = nil) -> OneTapAction? {
        OneTap.action(for: t, entries: entries, running: running.map { RunningClock(trackerUri: $0, startedAt: "2026-10-18T19:00:00.000Z") },
                      device: device, now: now, cal: cal, locale: Units.enUS)
    }

    @Test func aToggleSaysWhetherItIsDone() {
        let floss = Self.tracker(.number, ["name": "Floss", "inputMethod": "toggle"])
        let open = OneTapAction(kind: .toggle, label: "Done", ariaLabel: "Floss done today", done: false, pressed: false)
        #expect(Self.action(floss) == open)
        #expect(Self.action(floss, [Self.e(Self.today, 1)]) == OneTapAction(kind: .toggle, label: "Done", ariaLabel: "Floss done today", done: true, pressed: true))
        #expect(Self.action(floss, [Self.e(Self.yesterday, 1)]) == open)
        #expect(Self.action(floss, [Self.e(Self.today, 0)]) == open)
        #expect(Self.action(Self.tracker(.number, ["inputMethod": "toggle"]))?.ariaLabel == "this tracker done today")
    }

    @Test func aCounterAddsItsStep() {
        let water = Self.tracker(.number, ["name": "Water", "inputMethod": "counter", "scale": 1, "entry": ["step": 2.5]])
        #expect(Self.action(water, [Self.e(Self.today, 10)]) == OneTapAction(kind: .step, label: "+2.5", ariaLabel: "Add 2.5 to Water", done: true, step: 25))
        #expect(Self.action(Self.tracker(.number, ["name": "Water", "inputMethod": "counter"]))
            == OneTapAction(kind: .step, label: "+1", ariaLabel: "Add 1 to Water", done: false, step: 1))
    }

    @Test func anAmountOpensTheSheet() {
        // A logged 0 is a log.
        #expect(Self.action(Self.tracker(.number, ["name": "Run", "inputMethod": "value"]), [Self.e(Self.today, 0)])
            == OneTapAction(kind: .sheet, label: "Log", ariaLabel: "Log Run", done: true))
        #expect(Self.action(Self.tracker(.list, [:])) == OneTapAction(kind: .sheet, label: "Log", ariaLabel: "Log this tracker"))
        #expect(Self.action(Self.tracker(.dataset, ["name": "Lifts"]))?.kind == .sheet)
    }

    /// The words on the button (`TrackerListRow.jsx#sheetWord`), which say
    /// "Untitled" where the action's own say "this tracker".
    @Test func theSheetsWord() {
        func word(_ substrate: Substrate, _ value: JSONObject) -> [String] {
            let word = OneTap.sheetWord(for: Self.tracker(substrate, value))
            return [word.text, word.ariaLabel]
        }
        #expect(word(.list, ["name": "Mood words", "inputMethod": "choice"]) == ["Pick", "Pick one for Mood words"])
        #expect(word(.list, ["name": "Garden log", "inputMethod": "note"]) == ["Note", "Add a note to Garden log"])
        #expect(word(.list, ["inputMethod": "composer"]) == ["Note", "Add a note to Untitled"])
        #expect(word(.number, ["name": "Mood", "inputMethod": "rating"]) == ["Rate", "Rate Mood"])
        #expect(word(.number, ["name": "Run", "inputMethod": "value"]) == ["Log", "Log Run"])
        #expect(word(.dataset, ["name": "Strength"]) == ["Log", "Log Strength"] && word(.dataset, [:]) == ["Log", "Log Untitled"])
    }

    @Test func aClockStartsOrStops() {
        let reading = Self.tracker(.time, ["name": "Reading"])
        let start = OneTapAction(kind: .start, label: "Start", ariaLabel: "Start the clock on Reading")
        #expect(Self.action(reading) == start)
        #expect(Self.action(reading, running: reading.uri) == OneTapAction(kind: .stop, label: "Stop", ariaLabel: "Stop the clock on Reading"))
        #expect(Self.action(reading, running: "at://another") == start)
    }

    @Test func theRestOpenOrOfferNothing() {
        #expect(Self.action(Self.tracker(.project, ["name": "Reno"])) == OneTapAction(kind: .open, label: "Open", ariaLabel: "Open Reno"))
        #expect(Self.action(Self.tracker(.game, ["name": "Darts"]))?.kind == .open)
        let connection: JSONValue = ["collection": "app.bsky.feed.post", "metric": "count"]
        #expect(Self.action(Self.tracker(.number, ["name": "Posts", "inputMethod": "counter", "connection": connection])) == nil)
        #expect(Self.action(Self.tracker(.number, ["name": "Run", "archivedAt": "2026-01-01T00:00:00Z"])) == nil)
        #expect(Self.action(Self.tracker(.number, ["name": "Run"], uri: "")) == nil)
        #expect(Self.action(nil) == nil)
    }

    /// C-8: one Apple Health fills in is not tapped, as its page's foot says.
    @Test func filledInFromHealth() {
        func linked(_ substrate: Substrate, _ value: JSONObject, _ metric: String, _ direction: String) -> TrackerRef {
            Self.tracker(substrate, value.merging(["health": ["metric": .string(metric), "direction": .string(direction)]]) { $1 })
        }
        let water: JSONObject = ["name": "Water", "inputMethod": "counter"]
        #expect(Self.action(linked(.number, water, "water", "read")) == nil && Self.action(linked(.number, water, "water", "both")) == nil)
        #expect(Self.action(linked(.number, water, "water", "write"))?.kind == .step, "one it only saves to")
        #expect(Self.action(linked(.time, ["name": "Sleep"], "sleep", "read")) == nil)
        // A sensitive type's link is only on this device.
        let mood = Self.tracker(.number, ["name": "Mood", "inputMethod": "rating"])
        let held = HealthDeviceEntry(syncHere: true, metric: "stateOfMind", localLink: ["metric": "stateOfMind", "direction": "read"])
        #expect(Self.action(mood)?.kind == .sheet && Self.action(mood, device: held) == nil)
        // A workout is still logged by hand (C-214).
        let run: JSONObject = ["name": "Running", "inputMethod": "form", "entryMode": "workout", "sport": "run"]
        #expect(Self.action(linked(.dataset, run, "workout", "read"))?.kind == .sheet)
    }

    @Test func booksAndFilmsHaveTheirOwnSheet() {
        let books = Self.tracker(.number, TrackerGlyphTests.books), films = Self.tracker(.number, TrackerGlyphTests.films)
        let add = OneTapAction(kind: .library, label: "Add", ariaLabel: "Add a book to Books")
        #expect(Self.action(books, [Self.e(Self.today, 1), Self.e(Self.yesterday, 2)]) == add)
        #expect(Self.action(films) == OneTapAction(kind: .library, label: "Log", ariaLabel: "Log a film in Films"))
        func with(_ more: JSONObject) -> OneTapAction? { Self.action(Self.tracker(.number, TrackerGlyphTests.books.merging(more) { $1 })) }
        #expect(with(["goal": ["type": "reach", "target": 24, "aggregation": "sum"]]) == add)
        #expect(with(["name": ""])?.ariaLabel == "Add a book to this tracker")
        #expect(with(["archivedAt": "2026-10-01T00:00:00Z"]) == nil)
    }
}
