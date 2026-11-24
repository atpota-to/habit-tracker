import Foundation
import Testing
import TrackerKit

/// `OneTap` against utils/oneTap.js: 05 §5.17's table, 12 §2.5's sheet
/// words, Apple Health's links (00 C-8), then every row of
/// `js-readers-onetap.json`. London, now 2026-10-18T20:20 (05 §5.17).
@Suite struct OneTapTests {
    static let cal = JSReadersFixture.london
    static let now = cal.make(2026, 9, 18, 20, 20)

    static func tracker(_ substrate: Substrate, _ rkey: String, _ value: JSONObject) -> TrackerRef {
        TrackerRef(uri: "at://did:plc:test/\(substrate.collection.nsid)/\(rkey)", rkey: rkey, collection: substrate.collection.nsid, value: value)
    }

    static func entry(_ date: String, _ value: JSONValue) -> EntryRef {
        EntryRef(uri: "at://did:plc:test/\(TrackerCollection.entry.nsid)/\(date)", rkey: date, collection: TrackerCollection.entry.nsid,
                 value: ["date": .string(date), "value": value])
    }

    static func clock(_ uri: String) -> RunningClock {
        RunningClock(trackerUri: uri, startedAt: "2026-10-18T19:00:00.000Z")
    }

    static func action(_ t: TrackerRef?, _ entries: [EntryRef] = [], running: RunningClock? = nil,
                       healthDevice: HealthDeviceState? = nil) -> OneTapAction? {
        OneTap.action(for: t, entries: entries, running: running, now: now, cal: cal, healthDevice: healthDevice)
    }

    static let floss = tracker(.number, "floss", ["name": "Floss", "inputMethod": "toggle"])
    static let reading = tracker(.time, "reading", ["name": "Reading", "inputMethod": "clock"])

    // MARK: 05 §5.17

    @Test func toggles() {
        let notDone = OneTapAction(action: .toggle, label: "Done", accessibilityLabel: "Floss done today", done: false, pressed: false, step: nil)
        #expect(Self.action(Self.floss) == notDone)
        // The same name when done; `pressed` carries the state.
        #expect(Self.action(Self.floss, [Self.entry("2026-10-18", 1)])
            == OneTapAction(action: .toggle, label: "Done", accessibilityLabel: "Floss done today", done: true, pressed: true, step: nil))
        #expect(Self.action(Self.floss, [Self.entry("2026-10-17", 1), Self.entry("2026-10-18", 0)]) == notDone)
        #expect(Self.action(Self.tracker(.number, "n", ["inputMethod": "toggle"]))?.accessibilityLabel == "this tracker done today")
    }

    @Test func counters() {
        let water = Self.tracker(.number, "water", ["name": "Water", "inputMethod": "counter", "scale": 1, "entry": ["step": 2.5]])
        #expect(Self.action(water, [Self.entry("2026-10-18", 10)])
            == OneTapAction(action: .step, label: "+2.5", accessibilityLabel: "Add 2.5 to Water", done: true, pressed: nil, step: 25))
        #expect(Self.action(Self.tracker(.number, "w", ["name": "Water", "inputMethod": "counter"]))
            == OneTapAction(action: .step, label: "+1", accessibilityLabel: "Add 1 to Water", done: false, pressed: nil, step: 1))
    }

    /// A scaled step past `Int`: the JS answers `step: 1e21` (and
    /// 10000000000000000000 for 1e13 at six decimals), a number no record
    /// holds; the port holds it at `Int.max`, with the JS's words. Just
    /// inside the range it is exact.
    @Test func aStepPastIntIsHeld() {
        func step(_ entryStep: JSONValue, scale: Int) -> OneTapAction? {
            Self.action(Self.tracker(.number, "w", ["name": "W", "inputMethod": "counter", "scale": .int(scale), "entry": ["step": entryStep]]))
        }
        #expect(step(.double(1e21), scale: 0)
            == OneTapAction(action: .step, label: "+1e+21", accessibilityLabel: "Add 1e+21 to W", done: false, pressed: nil, step: .max))
        #expect(step(.double(1e13), scale: 6)
            == OneTapAction(action: .step, label: "+10000000000000", accessibilityLabel: "Add 10000000000000 to W",
                            done: false, pressed: nil, step: .max))
        #expect(step(.double(9e12), scale: 6)?.step == 9_000_000_000_000_000_000)
    }

    @Test func amountsAndOthers() {
        // A logged 0 is a log.
        #expect(Self.action(Self.tracker(.number, "run", ["name": "Run", "inputMethod": "value"]), [Self.entry("2026-10-18", 0)])
            == OneTapAction(action: .sheet, label: "Log", accessibilityLabel: "Log Run", done: true, pressed: nil, step: nil))
        let posts = Self.tracker(.number, "posts", ["name": "Posts", "inputMethod": "counter", "connection": ["collection": "app.bsky.feed.post"]])
        #expect(Self.action(posts) == nil)
        #expect(Self.action(Self.reading)?.action == .start)
        #expect(Self.action(Self.reading)?.accessibilityLabel == "Start the clock on Reading")
        let stop = Self.action(Self.reading, running: Self.clock(Self.reading.uri))
        #expect(stop?.action == .stop && stop?.label == "Stop" && stop?.accessibilityLabel == "Stop the clock on Reading")
        #expect(Self.action(Self.reading, running: Self.clock("at://did:plc:test/\(TrackerCollection.time.nsid)/other"))?.action == .start)
        #expect(Self.action(Self.tracker(.list, "l", ["inputMethod": "note"]))
            == OneTapAction(action: .sheet, label: "Log", accessibilityLabel: "Log this tracker", done: false, pressed: nil, step: nil))
        #expect(Self.action(Self.tracker(.project, "reno", ["name": "Reno"]))
            == OneTapAction(action: .open, label: "Open", accessibilityLabel: "Open Reno", done: false, pressed: nil, step: nil))
        #expect(Self.action(Self.tracker(.number, "old", ["name": "Old", "inputMethod": "toggle", "archivedAt": "2026-01-01T00:00:00Z"])) == nil)
        #expect(Self.action(nil) == nil)
        #expect(Self.action(TrackerRef(uri: "", rkey: "x", collection: TrackerCollection.number.nsid, value: ["inputMethod": "toggle"])) == nil)
    }

    // MARK: 00 C-8: a tracker Apple Health fills in

    @Test func appleHealthFillsItIn() {
        let link: JSONValue = ["metric": "steps", "direction": "read"]
        // The record's link reads: no action from the row, as for a connection.
        #expect(Self.action(Self.tracker(.number, "s", ["name": "Steps", "inputMethod": "counter", "health": link])) == nil)
        // A link that only saves leaves the row's action.
        let saving = Self.tracker(.number, "s", ["name": "Steps", "inputMethod": "counter", "health": ["metric": "steps", "direction": "write"]])
        #expect(Self.action(saving)?.action == .step)
        // A sensitive type's link is only on this device.
        let mood = Self.tracker(.number, "mood", ["name": "Mood", "inputMethod": "rating"])
        let held: JSONObject = ["metric": "stateOfMind", "direction": "read"]
        let device = HealthDeviceState(trackers: [mood.uri: HealthDeviceEntry(syncHere: true, metric: "stateOfMind", localLink: held)])
        #expect(Self.action(mood)?.action == .sheet)
        #expect(Self.action(mood, healthDevice: device) == nil)
        // The JS checks a number tracker only.
        #expect(Self.action(Self.reading, healthDevice: HealthDeviceState(trackers: [Self.reading.uri: HealthDeviceEntry(syncHere: true, localLink: held)]))?.action == .start)
    }

    // MARK: 12 §2.5: the sheet's word (TrackerListRow.jsx)

    @Test func sheetWords() {
        let choice = Self.tracker(.list, "meals", ["name": "Meals", "inputMethod": "choice"])
        let note = Self.tracker(.list, "garden", ["name": "Garden", "inputMethod": "note"])
        let rating = Self.tracker(.number, "mood", ["name": "Mood", "inputMethod": "rating"])
        let amount = Self.tracker(.number, "run", ["name": "Run", "inputMethod": "value"])
        let rows = Self.tracker(.dataset, "lifts", ["inputMethod": "form"])
        #expect([choice, note, rating, amount, rows].map(OneTap.sheetWord) == ["Pick", "Note", "Rate", "Log", "Log"])
        #expect([choice, note, rating, amount, rows].map(OneTap.sheetAccessibilityLabel)
            == ["Pick one for Meals", "Add a note to Garden", "Rate Mood", "Log Run", "Log Untitled"])
    }

    // MARK: Generated (js-readers-onetap.json)

    static func json(_ a: OneTapAction?) -> JSONValue {
        guard let a else { return .null }
        return [
            "action": .string(a.action.rawValue), "label": .string(a.label), "ariaLabel": .string(a.accessibilityLabel),
            "done": .bool(a.done), "pressed": a.pressed.map(JSONValue.bool) ?? .null, "step": a.step.map(JSONValue.int) ?? .null,
        ]
    }

    @Test func matchesTheJS() throws {
        let fixture = try JSReadersFixture.load("js-readers-onetap", as: JSOneTapFixture.self)
        #expect(fixture.zone == "Europe/London")
        let cal = Self.cal
        var m = Mismatches()
        for row in fixture.rows {
            let tracker = try JSReadersFixture.tracker(row.tracker)
            let running = row.running?.objectValue.flatMap { o -> RunningClock? in
                guard let uri = o["trackerUri"]?.stringValue, let started = o["startedAt"]?.stringValue else { return nil }
                return RunningClock(trackerUri: uri, startedAt: started, category: o["category"]?.stringValue, note: o["note"]?.stringValue)
            }
            let now = try #require(JSDate.parse(row.now, cal: cal), "\(row.now) is no moment")
            let got = OneTap.action(for: tracker, entries: try JSReadersFixture.entries(row.entries), running: running, now: now,
                                    cal: cal, healthDevice: nil)
            m.checkText(JSReadersFixture.written(Self.json(got)), JSReadersFixture.written(row.result ?? .null), row.name)
        }
        m.report("oneTapFor")
    }
}
