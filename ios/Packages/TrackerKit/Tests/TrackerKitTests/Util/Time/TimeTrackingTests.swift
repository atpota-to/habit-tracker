import Foundation
import Testing
import TrackerKit

/// utils/timeTracking.js and utils/clock.js (04 §2.16.1, §2.16.2): the time
/// rows of 04 §5.15, check-timeprojgame's time groups and check-tracker-models'
/// clock group, then every row of `js-time-tracking.json`,
/// `js-time-tracking-santiago.json` and `js-time-clock.json`, which hold what
/// the web's own functions answered. 00 §4.6 names no suite of its own for
/// `ClockMemory.swift`, so its rows are here too.
@Suite struct TimeTrackingTests {
    private typealias X = JSTimeFixture
    private typealias F = JSAnalyticsFixture

    private static let cal = JSCoreFixture.london
    private static let tt = TimeTracking(cal: cal, locale: JSCoreFixture.enUS)
    /// `NOW`: Sunday 18 October 2026, 20:20 in London.
    private static let now = cal.make(2026, 9, 18, 20, 20)

    /// `at(off, h, m)`: `off` days before NOW, at h:m.
    private static func at(_ off: Int, _ h: Int, _ m: Int) -> Date {
        cal.make(2026, 9, 18 - off, h, m)
    }

    /// check-timeprojgame's `session(rkey, start, min, choice, note)`: a
    /// stopped session of `min` minutes, on the local day it started.
    private static func session(_ rkey: String, _ start: Date, _ minutes: Int, _ choice: String? = nil,
                                _ note: String? = nil) -> EntryRef {
        var value: JSONObject = [
            "date": .string(cal.dayKey(start)), "value": .int(minutes * 60), "startedAt": .string(ISOTime.string(start)),
            "endedAt": .string(ISOTime.string(start.addingTimeInterval(Double(minutes) * 60))),
        ]
        if let choice { value["choice"] = .string(choice) }
        if let note { value["note"] = .string(note) }
        return JSSmallFixture.record(.entry, rkey: rkey, value: value)
    }

    private static func iso(_ d: Date) -> String {
        ISOTime.string(d)
    }

    private static let week = [
        session("a", at(6, 21, 5), 40, "Fiction"),           // Monday
        session("b", at(4, 12, 40), 55, "Non-fiction"),
        session("c", at(0, 12, 35), 29, "Non-fiction"),
        session("d", at(8, 10, 0), 90, "Fiction"),           // last week: out
        session("e", at(1, 9, 0), 10),
    ]

    // MARK: - 04 §5.15: the week by category

    @Test func theWeekByCategory() {
        let plain = Self.tt.weekByCategory(Self.week, now: Self.now)
        #expect(plain.map(\.label) == ["Non-fiction", "Fiction", "No category"])
        #expect(plain[0].display == "1h 24m")
        #expect(plain[1].display == "40m")
        #expect(Self.tt.weekEntries(Self.week, now: Self.now).map(\.rkey) == ["a", "b", "c", "e"])
    }

    @Test func theRunningSessionCounts() {
        let running = RunningClock(trackerUri: "at://t", startedAt: Self.iso(Self.now.addingTimeInterval(-42 * 60)), category: "Fiction")
        let live = Self.tt.weekByCategory(Self.week, now: Self.now, running: running, trackerUri: "at://t")
        #expect(live.first { $0.label == "Fiction" }?.seconds == Double((40 + 42) * 60))
        let other = Self.tt.weekByCategory(Self.week, now: Self.now, running: running, trackerUri: "at://other")
        #expect(other.first { $0.label == "Fiction" }?.seconds == Double(40 * 60))
        let lastWeek = RunningClock(trackerUri: "at://t", startedAt: Self.iso(Self.at(9, 9, 0)), category: "Fiction")
        #expect(Self.tt.weekByCategory([], now: Self.now, running: lastWeek, trackerUri: "at://t").isEmpty)
        // No page asking, no running time counted.
        #expect(Self.tt.weekByCategory(Self.week, now: Self.now, running: running).first { $0.label == "Fiction" }?.seconds == 2400)
    }

    // MARK: - 04 §5.15: today's sessions

    @Test func todaysSessionsAsRows() {
        let rows = Self.tt.todaySessions([
            Self.session("b", Self.at(0, 17, 30), 37, "Fiction", "Bus"), Self.session("a", Self.at(0, 12, 35), 29, "Non-fiction"),
            Self.session("z", Self.at(1, 9, 0), 5),
        ], now: Self.now)
        #expect(rows.count == 2)
        #expect(rows[0].title == "12:35 to 13:04")
        #expect(rows[0].value == "29m")
        #expect(rows[0].label == "the 12:35 session")
        #expect(rows[0].subtitle == "Non-fiction")
        #expect(rows[1].subtitle == "Fiction · Bus")
        #expect(rows.map(\.id) == ["a", "b"])
        #expect(rows.allSatisfy { !$0.title.contains("—") && !($0.subtitle ?? "").contains("—") })
    }

    @Test func aSessionWithNoStartOrRkey() {
        let bare = JSSmallFixture.record(.entry, rkey: "", value: ["date": "2026-10-18", "value": 60])
        let rows = Self.tt.todaySessions([bare], now: Self.now)
        #expect(rows.map(\.id) == ["null-0"])
        #expect(rows.map(\.title) == ["A session"])
        #expect(rows.map(\.label) == ["this session"])
        #expect(rows.map(\.subtitle) == [nil])
    }

    // MARK: - 04 §5.15: the running clock

    private static let reading: [TrackerRef] = [
        JSGoalsFixture.tracker("time", ["name": "Reading", "categories": ["Fiction", "Non-fiction"]], rkey: "r"),
    ]

    @Test func theClockModel() throws {
        let uri = Self.reading[0].uri
        let running = RunningClock(trackerUri: uri, startedAt: Self.iso(Self.now.addingTimeInterval(-66 * 60)), category: "Fiction")
        let c = try #require(Self.tt.clockModel(running, trackers: Self.reading, trackerUri: uri, now: Self.now))
        #expect(c == ClockModel(uri: uri, name: "Reading", category: "Fiction", categories: ["Fiction", "Non-fiction"], seconds: 3960,
                                since: "19:14", mine: true, known: true))
        #expect(Self.tt.clockModel(nil, trackers: Self.reading, now: Self.now) == nil)
        var gone = running
        gone.trackerUri = "at://gone"
        let unknown = try #require(Self.tt.clockModel(gone, trackers: Self.reading, now: Self.now))
        #expect(!unknown.known)
        #expect(unknown.name == "A tracker")
        #expect(unknown.categories.isEmpty)
        #expect(!unknown.mine)
        // A clock that names no tracker is none.
        gone.trackerUri = ""
        #expect(Self.tt.clockModel(gone, trackers: Self.reading, now: Self.now) == nil)
    }

    @Test func theStopWords() {
        #expect(TimeTracking.stopWords(3965, name: "Reading") == "Logged 1h 06m of Reading")
        #expect(TimeTracking.stopWords(2520, name: nil) == "Logged 42m")
        #expect(TimeTracking.stopWords(2520, name: "") == "Logged 42m")
    }

    @Test func theCategoryChoices() {
        #expect(TimeTracking.categoryChoices(["Fiction"], current: "Old").map(\.value) == ["Old", "Fiction", ""])
        #expect(TimeTracking.categoryChoices(["Fiction"], current: nil).map(\.label) == ["Fiction", "No category"])
        // Two spellings of é are two categories.
        #expect(TimeTracking.categoryChoices(["Caf\u{E9}"], current: "Cafe\u{301}").count == 3)
    }

    @Test func theCategoryToStartIn() {
        #expect(TimeTracking.startCategory(["A", "B"], last: "B") == "B")
        #expect(TimeTracking.startCategory(["A", "B"], last: "Gone") == "A")
        #expect(TimeTracking.startCategory(["A", "B"], picked: "") == "")
        #expect(TimeTracking.startCategory(["A", "B"], picked: "B", last: "A") == "B")
        #expect(TimeTracking.startCategory([]) == "")
        #expect(TimeTracking.startCategory(["A", "B"], picked: "Gone", last: "B") == "A")
    }

    // MARK: - 04 §5.15: double stops

    @Test func aDoubleStopAsAChoice() {
        let c = Self.tt.conflictChoice(SessionConflict(trackerUri: "at://r", startedAt: Self.iso(Self.at(0, 19, 5)), sessions: [
            .init(rkey: "x", endedAt: Self.iso(Self.at(0, 19, 40)), seconds: 35 * 60),
            .init(rkey: "y", endedAt: Self.iso(Self.at(0, 19, 52)), seconds: 47 * 60),
        ]))
        #expect(c.startText == "19:05")
        #expect(c.options.count == 2)
        #expect(c.options[0].title == "Stopped at 19:40")
        #expect(c.options[1].description == "47m")
        #expect(c.dropFor("y") == ["x"])
        #expect(c.text.contains("two devices"))
        #expect(c.text == "The session that started at 19:05 was stopped on two devices. Keep the stop that's right; the other goes.")
        #expect(!c.text.contains("—"))
    }

    @Test func aDoubleStopOfThreeWithNoTimes() {
        let c = Self.tt.conflictChoice(SessionConflict(trackerUri: "", startedAt: "nope", sessions: [
            .init(rkey: "a", endedAt: "", seconds: 60), .init(rkey: "b", endedAt: "x", seconds: 0), .init(rkey: "c", endedAt: "", seconds: 1),
        ]))
        #expect(c.id == "::nope")
        #expect(c.text == "The session that started at the same time was stopped on 3 devices. Keep the stop that's right; the other ones go.")
        #expect(c.options.map(\.title) == Array(repeating: "Stopped at an unknown time", count: 3))
        #expect(c.dropFor("none") == ["a", "b", "c"])
    }

    @Test func liveConflictsFollowTheSessions() {
        let start = Self.at(0, 19, 5)
        func stop(_ rkey: String, _ end: Date, _ minutes: Int) -> EntryRef {
            JSSmallFixture.record(.entry, rkey: rkey, value: [
                "date": .string(Self.cal.dayKey(start)), "value": .int(minutes * 60), "startedAt": .string(Self.iso(start)),
                "endedAt": .string(Self.iso(end)),
            ])
        }
        let s40 = stop("x", Self.at(0, 19, 40), 35)
        let s52 = stop("y", Self.at(0, 19, 52), 47)
        let stored = [SessionConflict(trackerUri: "at://r", startedAt: Self.iso(start), sessions: [])]
        let both = TimeTracking.liveConflicts(stored, trackerUri: "at://r", entries: [s40, s52])
        #expect(both.count == 1)
        #expect(both.first?.sessions.count == 2)
        #expect(TimeTracking.liveConflicts(stored, trackerUri: "at://r", entries: [s52]).isEmpty)
        #expect(TimeTracking.liveConflicts([], trackerUri: "at://r", entries: [s40, s52]).isEmpty)
        #expect(TimeTracking.liveConflicts(stored, trackerUri: "at://other", entries: [s40, s52]).isEmpty)
    }

    @Test func theSegmentsFit() {
        #expect(TimeTracking.segmentsFit(trackWidth: 358, widths: [56, 85, 90]))
        #expect(!TimeTracking.segmentsFit(trackWidth: 358, widths: [56, 85, 125, 90]))
        #expect(!TimeTracking.segmentsFit(trackWidth: 800, widths: [40, 40, 40, 40, 40]))
        #expect(!TimeTracking.segmentsFit(trackWidth: 0, widths: [40]))
        #expect(!TimeTracking.segmentsFit(trackWidth: 358, widths: []))
        #expect(!TimeTracking.segmentsFit(trackWidth: .nan, widths: [40]))
    }

    // MARK: - 04 §5.15: the category editor

    @Test func theCategoryIssues() {
        #expect(TimeTracking.categoryIssues(["Fiction", "", "fiction", String(repeating: "x", count: 41)])
            == ["", "Name it, or remove it.", "fiction is there already.", "Up to 40 characters."])
        // 40 graphemes of two bytes each is 80 bytes: in; 21 emoji of four bytes each is past 80.
        #expect(TimeTracking.categoryIssues([String(repeating: "\u{E9}", count: 40)]) == [""])
        #expect(TimeTracking.categoryIssues([String(repeating: "\u{1F600}", count: 21)]) == ["Up to 40 characters."])
        // A final capital sigma lowers as JS lowers it, so the two are one name.
        #expect(TimeTracking.categoryIssues(["\u{39F}\u{394}\u{39F}\u{3A3}", "\u{3BF}\u{3B4}\u{3BF}\u{3C2}"])
            == ["", "\u{3BF}\u{3B4}\u{3BF}\u{3C2} is there already."])
        #expect(TimeTracking.categoryIssues(["", "a", "a"]).allSatisfy { !$0.contains("—") })
    }

    @Test func renameRemoveRestoreMove() {
        #expect(TimeTracking.renameCategory(["A", "B"], at: 1, to: "C") == ["A", "C"])
        let r = TimeTracking.removeCategory(["A", "B", "C"], at: 1)
        #expect(r == RemovedCategory(list: ["A", "C"], removed: "B", index: 1))
        #expect(TimeTracking.restoreCategory(r.list, removed: r.removed, index: r.index) == ["A", "B", "C"])
        #expect(TimeTracking.restoreCategory(["A", "b", "C"], removed: "B", index: 1) == ["A", "b", "C"])
        #expect(TimeTracking.moveCategory(["A", "B", "C"], at: 0, by: 1) == ["B", "A", "C"])
        #expect(TimeTracking.moveCategory(["A", "B"], at: 0, by: -1) == ["A", "B"])
        #expect(TimeTracking.removeCategory(["A"], at: 3) == RemovedCategory(list: ["A"], removed: nil, index: -1))
        #expect(TimeTracking.restoreCategory(["A"], removed: "B", index: nil) == ["A", "B"])
        #expect(TimeTracking.moveCategory(["A", "B"], at: 1, by: .max) == ["A", "B"])
    }

    @Test func atMostSixtyFour() {
        #expect(TimeTracking.canAddCategory(Array(repeating: "x", count: 63)))
        #expect(!TimeTracking.canAddCategory(Array(repeating: "x", count: 64)))
        #expect(TimeTracking.maxCategories == 64)
        #expect(TimeTracking.categoryMaxChars == 40)
        #expect(TimeTracking.noCategory == "No category")
    }

    // MARK: - check-tracker-models: the clock

    @Test func elapsedSecondsOfAClock() throws {
        let (_, _, now) = try JSProjectsFixture.models()
        // `at(0, 13, 50)`: 42 minutes before check-tracker-models' NOW (14:32).
        let start = Self.iso(Self.cal.make(2026, 8, 19, 13, 50))
        #expect(Clocks.elapsedSeconds(start, now: now, cal: Self.cal) == 42 * 60)
        #expect(Clocks.elapsedSeconds(nil, now: now, cal: Self.cal) == 0)
        #expect(Clocks.elapsedSeconds("nope", now: now, cal: Self.cal) == 0)
        #expect(Clocks.elapsedSeconds(Self.iso(now.addingTimeInterval(60)), now: now, cal: Self.cal) == 0)
        // A start with no offset is local time.
        #expect(Clocks.elapsedSeconds("2026-09-19T13:50", now: now, cal: Self.cal) == 42 * 60)
    }

    @Test func theArmedClock() throws {
        let (trackers, _, _) = try JSProjectsFixture.models()
        let reading = try #require(trackers.first { $0.rkey == "reading" })
        let second = JSGoalsFixture.tracker("time", ["name": "Practice", "inputMethod": "clock"], rkey: "practice")
        let running = RunningClock(trackerUri: reading.uri, startedAt: "2026-09-19T12:26:00.000Z", category: "Papers")
        #expect(Clocks.armedClockTracker(trackers, running: running, lastUri: nil) == reading)
        #expect(Clocks.armedClockTracker(trackers, running: nil, lastUri: nil) == reading)
        #expect(Clocks.armedClockTracker(trackers + [second], running: nil, lastUri: nil) == nil)
        #expect(Clocks.armedClockTracker(trackers + [second], running: nil, lastUri: second.uri) == second)
        #expect(Clocks.timeTrackers(trackers + [second]).count == 2)
    }

    @Test func theDeviceMemory() {
        let store = MemoryKeyValueStore()
        let memory = ClockMemory(store: store)
        #expect(ClockMemory.key == "tracker-last-clock")
        #expect(memory.readLastClock(did: "did:plc:a") == nil)
        memory.writeLastClock(did: "did:plc:a", uri: "at://did:plc:test/to.atpota.tracker.time/reading")
        memory.writeLastClock(did: "did:plc:b", uri: "at://x/y/z")
        #expect(memory.readLastClock(did: "did:plc:a") == "at://did:plc:test/to.atpota.tracker.time/reading")
        #expect(memory.readLastClock(did: nil) == nil)
        #expect(store.string(forKey: ClockMemory.key)
            == #"{"did:plc:a":"at://did:plc:test/to.atpota.tracker.time/reading","did:plc:b":"at://x/y/z"}"#)
        store.setString("{not json", forKey: ClockMemory.key)
        #expect(memory.readLastClock(did: "did:plc:a") == nil)
        // A key that holds bytes holds no string: nothing remembered.
        store.setData(Data("{}".utf8), forKey: ClockMemory.key)
        #expect(memory.readLastClock(did: "did:plc:a") == nil)
        // No DID or no tracker writes nothing.
        store.setString(nil, forKey: ClockMemory.key)
        memory.writeLastClock(did: "", uri: "at://x")
        memory.writeLastClock(did: "did:plc:a", uri: nil)
        #expect(store.string(forKey: ClockMemory.key) == nil)
    }

    @Test func aListInTheMemoryIsAnObject() {
        let store = MemoryKeyValueStore()
        store.setString(#"["a","b"]"#, forKey: ClockMemory.key)
        let memory = ClockMemory(store: store)
        #expect(memory.readLastClock(did: "1") == "b")
        memory.writeLastClock(did: "did:plc:a", uri: "at://u")
        #expect(store.string(forKey: ClockMemory.key) == #"{"0":"a","1":"b","did:plc:a":"at://u"}"#)
        // An array-index DID goes among the index keys, by number.
        memory.writeLastClock(did: "10", uri: "at://ten")
        #expect(store.string(forKey: ClockMemory.key) == #"{"0":"a","1":"b","10":"at://ten","did:plc:a":"at://u"}"#)
    }

    @Test func aByteOrderMarkIsNoJSON() {
        // JSON.parse refuses U+FEFF before the text, where `response.json()` skips it.
        let store = MemoryKeyValueStore()
        store.setString("\u{FEFF}{\"did:plc:a\":\"x\"}", forKey: ClockMemory.key)
        #expect(ClockMemory(store: store).readLastClock(did: "did:plc:a") == nil)
    }

    // MARK: - js-time-clock.json

    @Test func clockMatchesJS() throws {
        let fixture = try X.load("js-time-clock")
        let cal = try X.cal(fixture)
        var m = Mismatches()

        for (i, row) in try F.rows(fixture["elapsed"]).enumerated() {
            let got = Clocks.elapsedSeconds(try X.text(row["s"]), now: try X.instant(row["now"]), cal: cal)
            m.check(got, try F.int(row["r"]), "elapsed \(i) \(row["s"].map { String(describing: $0) } ?? "")")
        }

        for (i, row) in try F.rows(fixture["armed"]).enumerated() {
            let trackers = try X.trackers(row["trackers"])
            let armed = Clocks.armedClockTracker(trackers, running: try X.running(row["running"]), lastUri: try X.text(row["last"]))
            m.check(armed.flatMap { trackers.firstIndex(of: $0) }, row["r"]?.intValue, "armed \(i)")
            m.check(Clocks.timeTrackers(trackers).compactMap { trackers.firstIndex(of: $0) }, try F.list(row["times"]).map { try F.int($0) },
                    "timeTrackers \(i)")
        }

        for (i, row) in try F.rows(fixture["memory"]).enumerated() {
            let store = MemoryKeyValueStore()
            let memory = ClockMemory(store: store)
            if let raw = try X.text(row["raw"]) { store.setString(raw, forKey: ClockMemory.key) }
            for (s, step) in try F.rows(row["steps"]).enumerated() {
                let did = try X.text(step["did"])
                if try F.string(step["op"]) == "read" {
                    m.checkText(memory.readLastClock(did: did), try X.text(step["r"]), "memory \(i) step \(s) read \(did ?? "null")")
                } else {
                    memory.writeLastClock(did: did, uri: try X.text(step["uri"]))
                    m.checkText(store.string(forKey: ClockMemory.key), try X.text(step["raw"]), "memory \(i) step \(s) write \(did ?? "null")")
                }
            }
        }
        X.note("clock", m)
        m.report("js-time-clock")
    }

    // MARK: - js-time-tracking.json

    /// A week by category as one line each.
    private static func lines(_ cats: [CategoryWeek]) -> [String] {
        cats.map { "\($0.label)=\(F.text($0.seconds))=\($0.display)" }
    }

    private static func lines(_ value: JSONValue?) throws -> [String] {
        try F.rows(value).map { "\(try F.string($0["label"]))=\(F.text(try F.num($0["seconds"])))=\(try F.string($0["display"]))" }
    }

    /// Today's rows as one line each, `i` the row's entry's place.
    private static func lines(_ rows: [TimeSessionRow], _ entries: [EntryRef]) -> [String] {
        rows.map { r in
            [String(entries.firstIndex(of: r.entry) ?? -1), r.id, r.rkey, F.text(r.seconds), r.title, r.subtitle ?? "-", r.value, r.label]
                .joined(separator: "|")
        }
    }

    private static func todayLines(_ value: JSONValue?) throws -> [String] {
        try F.rows(value).map { r in
            [String(try F.int(r["i"])), try F.string(r["id"]), try F.string(r["rkey"]), F.text(try F.num(r["seconds"])),
             try F.string(r["title"]), try X.text(r["subtitle"]) ?? "-", try F.string(r["value"]), try F.string(r["label"])]
                .joined(separator: "|")
        }
    }

    private static func conflict(_ value: JSONValue?) throws -> SessionConflict {
        let c = try F.object(value)
        return SessionConflict(
            trackerUri: try F.string(c["trackerUri"]), startedAt: try F.string(c["startedAt"]),
            sessions: try F.rows(c["sessions"]).map {
                .init(rkey: try F.string($0["rkey"]), endedAt: try F.string($0["endedAt"]), seconds: try F.number($0["seconds"]))
            })
    }

    private static func lines(_ c: SessionConflict) -> String {
        "\(c.trackerUri)|\(c.startedAt)|" + c.sessions.map { "\($0.rkey),\($0.endedAt),\(F.text($0.seconds))" }.joined(separator: ";")
    }

    /// The rows that read a zone: `weeks` (with `today`), `clocks`, `conflicts`.
    private static func checkZoned(_ fixture: JSONObject, _ m: inout Mismatches) throws {
        let cal = try X.cal(fixture)
        let tt = TimeTracking(cal: cal, locale: JSCoreFixture.enUS)

        for (i, row) in try F.rows(fixture["weeks"]).enumerated() {
            let now = try X.instant(row["now"])
            let entries = try X.entries(row["entries"])
            let running = try X.running(row["running"])
            let trackerUri = try X.text(row["trackerUri"])
            let week = entries.indices.filter { !tt.weekEntries([entries[$0]], now: now).isEmpty }
            m.check(week, try F.list(row["week"]).map { try F.int($0) }, "weeks \(i) weekEntries")
            m.check(tt.weekEntries(entries, now: now).count, week.count, "weeks \(i) weekEntries in one")
            m.checkLines(lines(tt.weekByCategory(entries, now: now, running: running, trackerUri: trackerUri)), try lines(row["cats"]),
                         "weeks \(i) weekByCategory")
            m.checkLines(lines(tt.todaySessions(entries, now: now), entries), try todayLines(row["today"]), "weeks \(i) todaySessions")
        }

        for (i, row) in try F.rows(fixture["clocks"]).enumerated() {
            let c = tt.clockModel(try X.running(row["running"]), trackers: try X.trackers(row["trackers"]),
                                  trackerUri: try X.text(row["trackerUri"]), now: try X.instant(row["now"]))
            let got = c.map { c in
                [c.uri, c.name, c.category ?? "-", c.categories.joined(separator: ","), String(c.seconds), c.since, String(c.mine),
                 String(c.known)].joined(separator: "|")
            }
            let want = try row["r"].flatMap { value -> String? in
                guard !value.isNull else { return nil }
                let r = try F.object(value)
                return [try F.string(r["uri"]), jsString(r["name"]), try X.text(r["category"]) ?? "-",
                        try X.texts(r["categories"]).joined(separator: ","), String(try F.int(r["seconds"])), try F.string(r["since"]),
                        String(try F.bool(r["mine"])), String(try F.bool(r["known"]))].joined(separator: "|")
            }
            m.checkText(got, want, "clocks \(i)")
        }

        for (i, row) in try F.rows(fixture["conflicts"]).enumerated() {
            let c = tt.conflictChoice(try conflict(row["c"]))
            let r = try F.object(row["r"])
            m.checkText(c.id, try F.string(r["id"]), "conflicts \(i) id")
            m.checkText(c.startText, try F.string(r["startText"]), "conflicts \(i) startText")
            m.checkText(c.text, try F.string(r["text"]), "conflicts \(i) text")
            m.checkLines(c.options.map { "\($0.value)|\($0.title)|\($0.description)" },
                         try F.rows(r["options"]).map { "\(try F.string($0["value"]))|\(try F.string($0["title"]))|\(try F.string($0["description"]))" },
                         "conflicts \(i) options")
            for pair in try F.lists(r["drop"]) {
                let keep = try F.string(pair[0])
                m.checkLines(c.dropFor(keep), try X.texts(pair[1]), "conflicts \(i) dropFor(\(keep))")
            }
        }
    }

    @Test func trackingMatchesJSInLondon() throws {
        let fixture = try X.load("js-time-tracking")
        var m = Mismatches()
        try Self.checkZoned(fixture, &m)

        for (i, row) in try F.rows(fixture["live"]).enumerated() {
            let stored = try F.list(row["stored"]).map(Self.conflict)
            let got = TimeTracking.liveConflicts(stored, trackerUri: try F.string(row["trackerUri"]), entries: try X.entries(row["entries"]))
            m.checkLines(got.map(Self.lines), try F.list(row["r"]).map { Self.lines(try Self.conflict($0)) }, "live \(i)")
        }
        for (i, row) in try F.lists(fixture["stops"]).enumerated() {
            m.checkText(TimeTracking.stopWords(try F.number(row[0]), name: try X.text(row[1])), try F.string(row[2]), "stops \(i)")
        }
        for (i, row) in try F.lists(fixture["choices"]).enumerated() {
            let got = TimeTracking.categoryChoices(try X.texts(row[0]), current: try X.text(row[1]))
            m.checkLines(got.map { "\($0.value)|\($0.label)" }, try F.rows(row[2]).map { "\(try F.string($0["value"]))|\(try F.string($0["label"]))" },
                         "choices \(i)")
        }
        for (i, row) in try F.lists(fixture["starts"]).enumerated() {
            let got = TimeTracking.startCategory(try X.texts(row[0]), picked: try X.text(row[1]), last: try X.text(row[2]))
            m.checkText(got, try F.string(row[3]), "starts \(i)")
        }
        for (i, row) in try F.lists(fixture["fits"]).enumerated() {
            let got = TimeTracking.segmentsFit(trackWidth: try F.number(row[0]), widths: try F.list(row[1]).map { try F.number($0) },
                                               max: try F.int(row[2]))
            m.check(got, try F.bool(row[3]), "fits \(i)")
        }
        for (i, row) in try F.lists(fixture["issues"]).enumerated() {
            m.checkLines(TimeTracking.categoryIssues(try X.texts(row[0])), try X.texts(row[1]), "issues \(i)")
        }
        for (i, row) in try F.lists(fixture["renames"]).enumerated() {
            let got = TimeTracking.renameCategory(try X.texts(row[0]), at: try F.int(row[1]), to: try X.text(row[2]))
            m.checkLines(got, try X.texts(row[3]), "renames \(i)")
        }
        for (i, row) in try F.lists(fixture["removes"]).enumerated() {
            let got = TimeTracking.removeCategory(try X.texts(row[0]), at: try F.int(row[1]))
            let r = try F.object(row[2])
            m.checkLines(got.list, try X.texts(r["list"]), "removes \(i) list")
            m.checkText(got.removed, try X.text(r["removed"]), "removes \(i) removed")
            m.check(got.index, try F.int(r["index"]), "removes \(i) index")
        }
        for (i, row) in try F.lists(fixture["restores"]).enumerated() {
            let got = TimeTracking.restoreCategory(try X.texts(row[0]), removed: try X.text(row[1]), index: row[2].intValue)
            m.checkLines(got, try X.texts(row[3]), "restores \(i)")
        }
        for (i, row) in try F.lists(fixture["moves"]).enumerated() {
            let got = TimeTracking.moveCategory(try X.texts(row[0]), at: try F.int(row[1]), by: try F.int(row[2]))
            m.checkLines(got, try X.texts(row[3]), "moves \(i)")
        }
        for (i, row) in try F.lists(fixture["adds"]).enumerated() {
            let n = try F.int(row[0])
            m.check(TimeTracking.canAddCategory(Array(repeating: "x", count: n)), try F.bool(row[1]), "adds \(i)")
        }
        X.note("tracking london", m)
        m.report("js-time-tracking")
    }

    @Test func trackingMatchesJSInSantiago() throws {
        var m = Mismatches()
        try Self.checkZoned(try X.load("js-time-tracking-santiago"), &m)
        X.note("tracking santiago", m)
        m.report("js-time-tracking-santiago")
    }
}
