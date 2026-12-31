// The running clock's readers and time tracking: `src/utils/clock.js` and
// `src/utils/timeTracking.js` (docs/ios/port/04-utils-core.md §2.16.1,
// §2.16.2, §3.8, vectors §5.15; check-timeprojgame's time groups and
// check-tracker-models' clock rows). Europe/London and en_US, as the benches
// run. The rows marked Node were computed by Node 22 with TZ set to the zone
// and the web modules imported as they are (K2.4's differential run).

import Foundation
import Testing
@testable import TrackerKit

@Suite struct TimeTrackingTests {
    static func tracking(_ zone: String) -> TimeTracking {
        let cal = JSCalendar(timeZone: TimeZone(identifier: zone)!)
        return TimeTracking(cal: cal, dates: Dates(cal: cal, words: DateWords(locale: Locale(identifier: "en_US"),
                                                                              cal: cal)))
    }
    static let t = tracking("Europe/London")
    static let london = t.cal

    /// 04 §5's NOW: Sunday 18 October 2026, 20:20 BST.
    static let now = london.make(2026, 9, 18, 20, 20)
    /// The bench's `at(off, h, m)`.
    static func at(_ off: Int, _ h: Int, _ m: Int) -> Date { london.make(2026, 9, 18 - off, h, m) }
    static func iso(_ d: Date) -> String { ISOTime.string(d) }

    static func rec(_ value: JSONObject, _ rkey: String = "r") -> EntryRef {
        EntryRef(uri: "at://did:plc:me/app.ethogram.entry/\(rkey)", rkey: rkey,
                 collection: "app.ethogram.entry", value: value)
    }
    /// The bench's `session(rkey, start, minutes, choice, note)`.
    static func session(_ rkey: String, _ start: Date, _ minutes: Int, _ choice: String? = nil,
                        _ note: String? = nil) -> EntryRef {
        var v: JSONObject = ["date": .string(london.dayKey(start)), "value": .int(minutes * 60),
                             "startedAt": .string(iso(start)),
                             "endedAt": .string(iso(start.addingTimeInterval(Double(minutes) * 60)))]
        v["choice"] = choice.map(JSONValue.string)
        v["note"] = note.map(JSONValue.string)
        return rec(v, rkey)
    }
    static func tracker(_ uri: String, _ value: JSONObject, collection: String = "app.ethogram.time") -> TrackerRef {
        TrackerRef(uri: uri, rkey: "t", collection: collection, value: value)
    }

    static let week = [
        session("a", at(6, 21, 5), 40, "Fiction"),      // Monday
        session("b", at(4, 12, 40), 55, "Non-fiction"),
        session("c", at(0, 12, 35), 29, "Non-fiction"),
        session("d", at(8, 10, 0), 90, "Fiction"),      // last week: out
        session("e", at(1, 9, 0), 10),
    ]
    static func running(_ start: Date, _ uri: String = "at://t", _ category: String? = "Fiction") -> RunningClock {
        RunningClock(trackerUri: uri, startedAt: iso(start), category: category)
    }

    // MARK: The week

    @Test func theWeekByCategory() {
        let plain = Self.t.weekByCategory(Self.week, now: Self.now)
        #expect(plain.map(\.label) == ["Non-fiction", "Fiction", "No category"])
        #expect(plain.map(\.display) == ["1h 24m", "40m", "10m"])
        #expect(plain.map(\.seconds) == [5040, 2400, 600])
        #expect(Self.t.weekEntries(Self.week, now: Self.now).map(\.rkey) == ["a", "b", "c", "e"])
    }

    @Test func theRunningSessionCounts() {
        let clock = Self.running(Self.now.addingTimeInterval(-42 * 60))
        func fiction(_ uri: String?) -> Double? {
            Self.t.weekByCategory(Self.week, now: Self.now, running: clock, trackerUri: uri)
                .first { $0.label == "Fiction" }?.seconds
        }
        #expect(fiction("at://t") == 4920) // 40 + 42 min
        #expect(fiction("at://other") == 2400) // another tracker's clock
        #expect(fiction(nil) == 2400)
        // A clock started before this week belongs to that week.
        let old = Self.running(Self.at(9, 9, 0))
        #expect(Self.t.weekByCategory([], now: Self.now, running: old, trackerUri: "at://t") == [])
        // With no category it counts under "No category".
        let plain = Self.running(Self.now.addingTimeInterval(-90), "at://t", "")
        #expect(Self.t.weekByCategory([], now: Self.now, running: plain, trackerUri: "at://t")
            == [CategoryWeek(label: "No category", seconds: 90, display: "1m")])
        // Just started, started later than now, or not a date: nothing yet.
        for start in [Self.iso(Self.now), Self.iso(Self.now.addingTimeInterval(60)), "junk", ""] {
            let clock = RunningClock(trackerUri: "at://t", startedAt: start)
            #expect(Self.t.weekByCategory([], now: Self.now, running: clock, trackerUri: "at://t") == [], "\(start)")
        }
    }

    /// The week is the local Monday to Sunday, compared as text.
    @Test func weekEdges() {
        let e = ["2026-10-11", "2026-10-12", "2026-10-18", "2026-10-19", "2026-10-1", "2026-10-18x", ""].enumerated()
            .map { Self.rec(["date": .string($0.element), "value": 60], "\($0.offset)") }
        #expect(Self.t.weekEntries(e, now: Self.now).map(\.rkey) == ["1", "2"])
        #expect(Self.t.weekEntries([Self.rec(["value": 60]), Self.rec(["date": .null]), Self.rec(["date": 5])],
                                   now: Self.now).isEmpty)
    }

    // MARK: Today

    @Test func todaysSessions() {
        let rows = Self.t.todaySessions([Self.session("b", Self.at(0, 17, 30), 37, "Fiction", "Bus"),
                                         Self.session("a", Self.at(0, 12, 35), 29, "Non-fiction"),
                                         Self.session("z", Self.at(1, 9, 0), 5)], now: Self.now)
        #expect(rows.map(\.rkey) == ["a", "b"])
        #expect(rows.map(\.id) == ["a", "b"])
        #expect(rows[0].title == "12:35 to 13:04")
        #expect(rows[0].value == "29m")
        #expect(rows[0].label == "the 12:35 session")
        #expect(rows[0].subtitle == "Non-fiction")
        #expect(rows[1].subtitle == "Fiction · Bus")
        #expect(rows[1].seconds == 2220)
        #expect(rows.allSatisfy { !"\($0.title)\($0.subtitle ?? "")".contains("—") })
    }

    /// Node: a session with no times, one with a start alone, one with
    /// nothing said about it, and one with no rkey.
    @Test func sessionsMissingParts() {
        let day = JSONValue.string("2026-10-18")
        let rows = Self.t.todaySessions([
            Self.rec(["date": day, "value": 90], ""),
            Self.rec(["date": day, "value": 600, "startedAt": "2026-10-18T09:00:00.000Z", "note": "Bus"], "s"),
            Self.rec(["date": day, "startedAt": "2026-10-18T10:00:00.000Z"], ""),
        ], now: Self.now)
        #expect(rows.map(\.id) == ["null-0", "s", "2026-10-18T10:00:00.000Z-2"])
        #expect(rows.map(\.title) == ["A session", "10:00 to 10:10", "11:00 to 11:00"])
        #expect(rows.map(\.subtitle) == [nil, "Bus", nil])
        #expect(rows.map(\.label) == ["this session", "the 10:00 session", "the 11:00 session"])
        #expect(rows.map(\.value) == ["1m", "10m", "0m"])
    }

    // MARK: The running clock

    static let reading = tracker("at://r", ["name": "Reading", "categories": ["Fiction", "Non-fiction"]])

    @Test func theClock() throws {
        let clock = Self.running(Self.now.addingTimeInterval(-66 * 60), "at://r")
        let c = try #require(Self.t.clockModel(clock, trackers: [Self.reading], trackerUri: "at://r", now: Self.now))
        #expect(c == ClockModel(uri: "at://r", name: "Reading", category: "Fiction",
                                categories: ["Fiction", "Non-fiction"], seconds: 3960, since: "19:14", mine: true,
                                known: true))
        #expect(Self.t.clockModel(nil, trackers: [Self.reading], now: Self.now) == nil)
        #expect(Self.t.clockModel(Self.running(Self.now, ""), trackers: [Self.reading], now: Self.now) == nil)
        let gone = try #require(Self.t.clockModel(Self.running(Self.now, "at://gone", ""), trackers: [Self.reading],
                                                  now: Self.now))
        #expect(!gone.known && !gone.mine && gone.name == "A tracker" && gone.category == nil && gone.categories == [])
        #expect(try #require(Self.t.clockModel(clock, trackers: [Self.reading], trackerUri: "at://x", now: Self.now))
            .mine == false)
    }

    @Test func stopWords() {
        #expect(TimeTracking.stopWords(66 * 60 + 5, name: "Reading") == "Logged 1h 06m of Reading")
        #expect(TimeTracking.stopWords(42 * 60, name: nil) == "Logged 42m")
        #expect(TimeTracking.stopWords(42 * 60, name: "") == "Logged 42m")
    }

    @Test func categoriesToPick() {
        #expect(TimeTracking.categoryChoices(["Fiction"], current: "Old").map(\.value) == ["Old", "Fiction", ""])
        #expect(TimeTracking.categoryChoices(["Fiction"], current: "Fiction") == [
            CategoryChoice(value: "Fiction", label: "Fiction"), CategoryChoice(value: "", label: "No category"),
        ])
        #expect(TimeTracking.categoryChoices([], current: "").map(\.label) == ["No category"])
        #expect(TimeTracking.startCategory(["A", "B"], last: "B") == "B")
        #expect(TimeTracking.startCategory(["A", "B"], last: "Gone") == "A")
        #expect(TimeTracking.startCategory(["A", "B"], picked: "") == "")
        #expect(TimeTracking.startCategory(["A", "B"], picked: "B", last: "A") == "B")
        #expect(TimeTracking.startCategory(["A", "B"], picked: "Gone", last: "B") == "A")
        #expect(TimeTracking.startCategory([]) == "")
        #expect(TimeTracking.startCategory([], picked: "X", last: "X") == "")
    }

    @Test func aRowOrAMenu() {
        #expect(TimeTracking.segmentsFit(trackWidth: 358, widths: [56, 85, 90]))
        #expect(!TimeTracking.segmentsFit(trackWidth: 358, widths: [56, 85, 125, 90]))
        #expect(!TimeTracking.segmentsFit(trackWidth: 800, widths: [40, 40, 40, 40, 40]))
        #expect(!TimeTracking.segmentsFit(trackWidth: 0, widths: [40]))
        #expect(!TimeTracking.segmentsFit(trackWidth: 358, widths: []))
        // Node: 361 pads its words 12 a side, 360 pads them 4.
        #expect(TimeTracking.segmentsFit(trackWidth: 360, widths: [104, 90, 90]))
        #expect(!TimeTracking.segmentsFit(trackWidth: 361, widths: [104, 90, 90]))
        #expect(TimeTracking.segmentsFit(trackWidth: 800, widths: [40, 40, 40, 40, 40], max: 5))
    }

    // MARK: Double stops

    static let stopped40 = rec(["date": "2026-10-18", "value": .int(35 * 60), "startedAt": .string(iso(at(0, 19, 5))),
                                "endedAt": .string(iso(at(0, 19, 40)))], "x")
    static let stopped52 = rec(["date": "2026-10-18", "value": .int(47 * 60), "startedAt": .string(iso(at(0, 19, 5))),
                                "endedAt": .string(iso(at(0, 19, 52)))], "y")

    @Test func aDoubleStop() {
        let c = Self.t.conflictChoice(SessionConflict(trackerUri: "at://r", startedAt: Self.iso(Self.at(0, 19, 5)), sessions: [
            .init(rkey: "x", endedAt: Self.iso(Self.at(0, 19, 40)), seconds: 2100),
            .init(rkey: "y", endedAt: Self.iso(Self.at(0, 19, 52)), seconds: 2820),
        ]))
        #expect(c.id == "at://r::2026-10-18T18:05:00.000Z")
        #expect(c.startText == "19:05")
        #expect(c.options == [ConflictOption(value: "x", title: "Stopped at 19:40", description: "35m"),
                              ConflictOption(value: "y", title: "Stopped at 19:52", description: "47m")])
        #expect(c.dropFor("y") == ["x"])
        #expect(c.dropFor("x") == ["y"])
        #expect(c.text == "The session that started at 19:05 was stopped on two devices. "
            + "Keep the stop that's right; the other goes.")
    }

    /// Node: three stops, and times that don't read.
    @Test func moreStops() {
        let stops = ["x", "y", "z"].map { SessionConflict.Stop(rkey: $0, endedAt: "junk", seconds: 0) }
        let c = Self.t.conflictChoice(SessionConflict(trackerUri: "", startedAt: "", sessions: stops))
        #expect(c.id == "::")
        #expect(c.text == "The session that started at the same time was stopped on 3 devices. "
            + "Keep the stop that's right; the other ones go.")
        #expect(c.options.map(\.title) == Array(repeating: "Stopped at an unknown time", count: 3))
        #expect(c.options[0].description == "0m")
        #expect(c.dropFor("y") == ["x", "z"])
    }

    /// check-timeprojgame, "a double stop follows the sessions as they are now".
    @Test func onlyTheStopsStillThere() {
        let stored = [SessionConflict(trackerUri: "at://r", startedAt: Self.iso(Self.at(0, 19, 5)), sessions: [])]
        let both = TimeTracking.liveConflicts(stored, trackerUri: "at://r", entries: [Self.stopped40, Self.stopped52])
        #expect(both.count == 1 && both[0].sessions.map(\.rkey) == ["x", "y"])
        #expect(TimeTracking.liveConflicts(stored, trackerUri: "at://r", entries: [Self.stopped52]) == [])
        #expect(TimeTracking.liveConflicts([], trackerUri: "at://r", entries: [Self.stopped40, Self.stopped52]) == [])
        #expect(TimeTracking.liveConflicts(stored, trackerUri: "at://other",
                                           entries: [Self.stopped40, Self.stopped52]) == [])
    }

    // MARK: The category editor

    @Test func whatIsWrongWithARow() {
        #expect(TimeTracking.categoryIssues(["Fiction", "", "fiction", String(repeating: "x", count: 41)])
            == ["", "Name it, or remove it.", "fiction is there already.", "Up to 40 characters."])
        // Node: both blanks say so; a repeat is said before its length; 40
        // graphemes or 80 bytes, whichever comes first; case folds as JS
        // lowercases ("ΟΔΟΣ" and "οδος"; "É" and "é", never "e").
        #expect(TimeTracking.categoryIssues(["  ", "", " A ", "a"])
            == ["Name it, or remove it.", "Name it, or remove it.", "", "a is there already."])
        let long = String(repeating: "x", count: 41)
        #expect(TimeTracking.categoryIssues([long, long]) == ["Up to 40 characters.", "\(long) is there already."])
        #expect(TimeTracking.categoryIssues([String(repeating: "é", count: 40), String(repeating: "漢", count: 27)])
            == ["", "Up to 40 characters."])
        #expect(TimeTracking.categoryIssues(["ΟΔΟΣ", "οδος", "É", "é", "e"])
            == ["", "οδος is there already.", "", "é is there already.", ""])
    }

    @Test func editingTheList() {
        #expect(TimeTracking.renameCategory(["A", "B"], at: 1, to: "C") == ["A", "C"])
        #expect(TimeTracking.renameCategory(["A", "B"], at: 1, to: nil) == ["A", ""])
        #expect(TimeTracking.renameCategory(["A", "B"], at: 2, to: "C") == ["A", "B"])
        let r = TimeTracking.removeCategory(["A", "B", "C"], at: 1)
        #expect(r == RemovedCategory(list: ["A", "C"], removed: "B", index: 1))
        #expect(TimeTracking.removeCategory(["A"], at: 1) == RemovedCategory(list: ["A"], removed: nil, index: -1))
        #expect(TimeTracking.removeCategory(["A"], at: -1) == RemovedCategory(list: ["A"], removed: nil, index: -1))
        #expect(TimeTracking.restoreCategory(r.list, removed: r.removed, index: r.index) == ["A", "B", "C"])
        #expect(TimeTracking.restoreCategory(["A", "b", "C"], removed: "B", index: 1) == ["A", "b", "C"])
        #expect(TimeTracking.restoreCategory(["A"], removed: nil, index: 0) == ["A"])
        #expect(TimeTracking.restoreCategory(["A"], removed: "B", index: nil) == ["A", "B"])
        #expect(TimeTracking.restoreCategory(["A"], removed: "B", index: 9) == ["A", "B"])
        #expect(TimeTracking.restoreCategory(["A"], removed: "B", index: -1) == ["B", "A"])
        #expect(TimeTracking.restoreCategory(["A", ""], removed: "", index: 0) == ["", "A", ""]) // Node: a blank goes back
        #expect(TimeTracking.moveCategory(["A", "B", "C"], at: 0, to: 1) == ["B", "A", "C"])
        #expect(TimeTracking.moveCategory(["A", "B", "C"], at: 2, to: 0) == ["C", "A", "B"])
        #expect(TimeTracking.moveCategory(["A", "B"], at: 0, to: -1) == ["A", "B"])
        #expect(TimeTracking.moveCategory(["A", "B"], at: 1, to: 2) == ["A", "B"])
        #expect(TimeTracking.canAddCategory(Array(repeating: "x", count: 63)))
        #expect(!TimeTracking.canAddCategory(Array(repeating: "x", count: 64)))
        #expect(TimeTracking.categoryMaxChars == 40 && TimeTracking.maxCategories == 64)
    }
}

/// `clock.js`: the elapsed time, the last clock and the armed tracker.
@Suite struct ClockMemoryTests {
    typealias T = TimeTrackingTests

    @Test func elapsed() {
        let now = T.london.make(2026, 8, 19, 14, 32)
        #expect(Clocks.elapsedSeconds(ISOTime.string(T.london.make(2026, 8, 19, 13, 50)), now: now) == 2520)
        #expect(Clocks.elapsedSeconds("2026-09-19T13:31:58.001Z", now: now) == 1) // Node: floored
        #expect(Clocks.elapsedSeconds("2026-09-19T14:00:00.000Z", now: now) == 0) // later than now
        for junk in [nil, "", "junk"] { #expect(Clocks.elapsedSeconds(junk, now: now) == 0) }
        // A start with no offset is local time to the JS: `cal` says where.
        #expect(Clocks.elapsedSeconds("2026-09-19T14:00:00", now: now, cal: T.london) == 1920)
        #expect(Clocks.elapsedSeconds("2026-09-19T13:00:00", now: now) == 1920)
    }

    @Test func theLastClock() {
        let store = MemoryKeyValueStore()
        let memory = ClockMemory(store: store)
        #expect(ClockMemory.key == "tracker-last-clock")
        #expect(memory.readLastClock(did: "did:plc:a") == nil)
        memory.writeLastClock(did: "did:plc:a", uri: "at://did:plc:a/app.ethogram.time/r")
        memory.writeLastClock(did: "did:plc:b", uri: "at://x/y/z")
        #expect(memory.readLastClock(did: "did:plc:a") == "at://did:plc:a/app.ethogram.time/r")
        #expect(memory.readLastClock(did: "did:plc:b") == "at://x/y/z")
        #expect(store.string(forKey: ClockMemory.key)
            == #"{"did:plc:a":"at://did:plc:a/app.ethogram.time/r","did:plc:b":"at://x/y/z"}"#)
        #expect(memory.readLastClock(did: nil) == nil)
        #expect(memory.readLastClock(did: "") == nil)
        memory.writeLastClock(did: nil, uri: "at://x")
        memory.writeLastClock(did: "did:plc:a", uri: nil)
        memory.writeLastClock(did: "did:plc:a", uri: "")
        #expect(memory.readLastClock(did: "did:plc:a") == "at://did:plc:a/app.ethogram.time/r")
        // A memory that can't be read is none, and a write starts it again.
        for broken in ["{not json", "null", "5", #""x""#] {
            store.setString(broken, forKey: ClockMemory.key)
            #expect(memory.readLastClock(did: "did:plc:a") == nil)
            memory.writeLastClock(did: "did:plc:a", uri: "at://n")
            #expect(store.string(forKey: ClockMemory.key) == #"{"did:plc:a":"at://n"}"#)
        }
        store.setString(#"{"did:plc:a":7}"#, forKey: ClockMemory.key)
        #expect(memory.readLastClock(did: "did:plc:a") == nil)
    }

    @Test func armed() {
        let reading = T.tracker("at://r", ["name": "Reading"])
        let practice = T.tracker("at://p", ["name": "Practice"])
        let shelved = T.tracker("at://s", ["name": "Old", "archivedAt": "2026-01-01T00:00:00.000Z"])
        let run = T.tracker("at://n", ["name": "Run"], collection: "app.ethogram.number")
        let one = [run, reading, shelved], two = [run, reading, shelved, practice]
        #expect(Clocks.timeTrackers(two) == [reading, practice])
        #expect(Clocks.armedClockTracker(one, running: RunningClock(trackerUri: "at://r", startedAt: "x"), lastUri: nil)
            == reading)
        #expect(Clocks.armedClockTracker(one, running: nil, lastUri: nil) == reading)
        #expect(Clocks.armedClockTracker(two, running: nil, lastUri: nil) == nil)
        #expect(Clocks.armedClockTracker(two, running: nil, lastUri: "at://p") == practice)
        #expect(Clocks.armedClockTracker(two, running: nil, lastUri: "at://s") == nil) // archived
        // Node: the running clock's tracker is found archived or not; one that isn't loaded falls back.
        #expect(Clocks.armedClockTracker(two, running: RunningClock(trackerUri: "at://s", startedAt: "x"), lastUri: nil)
            == shelved)
        #expect(Clocks.armedClockTracker(one, running: RunningClock(trackerUri: "at://gone", startedAt: "x"),
                                         lastUri: "at://r") == reading)
        #expect(Clocks.armedClockTracker([], running: nil, lastUri: "at://r") == nil)
    }
}
