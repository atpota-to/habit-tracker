import Foundation
import Testing
import TrackerKit

/// utils/timeEntry.js (04 §2.16.3): the time-entry rows of 04 §5.15 and
/// check-tracker-models' timeEntry group, then every row of
/// `js-time-entry.json` and `js-time-entry-santiago.json`, which hold what
/// the web's own functions answered.
@Suite struct TimeEntryTests {
    private typealias X = JSTimeFixture
    private typealias F = JSAnalyticsFixture
    private typealias E = TimeEntryForm

    private static let cal = JSCoreFixture.london
    private static let form = TimeEntryForm(cal: cal)

    // MARK: - 04 §5.15

    @Test func fmtMinWraps() {
        #expect(E.fmtMin(0) == "00:00")
        #expect(E.fmtMin(450) == "07:30")
        #expect(E.fmtMin(1440) == "00:00")
        #expect(E.fmtMin(-30) == "23:30")
        // Math.round: a half goes up, -0.5 to -0.
        #expect(E.fmtMin(0.5) == "00:01")
        #expect(E.fmtMin(-0.5) == "00:00")
        #expect(E.fmtMin(.nan) == "NaN:NaN")
        #expect(E.fmtMin(.infinity) == "NaN:NaN")
        #expect(E.fmtMin(1e20) == E.fmtMin(1e20.truncatingRemainder(dividingBy: 1440)))
        #expect(E.dayMin == 1440 && E.minStep == 5)
    }

    @Test func parseMinReadsTypedTimes() {
        let rows: [(String?, Int?)] = [
            ("7:30", 450), ("07:30", 450), ("730", 450), ("7h30", 450), ("7", 420), ("24", 1440), ("7:61", nil), ("x", nil), ("", nil),
            ("99:00", 1440),
        ]
        for (raw, want) in rows { #expect(E.parseMin(raw) == want, "parseMin(\(raw ?? "nil"))") }
        // The regex's backtracking, its case-blind h, and the JS whitespace.
        #expect(E.parseMin("123") == 83)
        #expect(E.parseMin("1234") == 754)
        #expect(E.parseMin("12345") == nil)
        #expect(E.parseMin("7H30") == 450)
        #expect(E.parseMin(" 7 : 30 ") == 450)
        #expect(E.parseMin("\u{A0}7:30\u{3000}") == 450)
        #expect(E.parseMin("7\u{200B}30") == nil)
        #expect(E.parseMin("\u{667}:30") == nil)
        #expect(E.parseMin(nil) == nil)
    }

    @Test func thePastMidnightWrap() {
        #expect(E.spanMinutes(1380, 60) == 120)
        #expect(E.crossesMidnight(1380, 60))
        #expect(!E.crossesMidnight(60, 120))
        #expect(E.spanMinutes(60, 60) == 0)
        #expect(!E.crossesMidnight(60, 60))
        // Worked in doubles, as JS works it: 2^64 minutes is 736 past a whole day.
        #expect(E.spanMinutes(.min, .max) == 736)
    }

    @Test func dayBeforeAcrossAMonthAndTheClockChange() {
        #expect(Self.form.dayBefore("2026-03-01") == "2026-02-28")
        #expect(Self.form.dayBefore("2026-10-26") == "2026-10-25")
        #expect(Self.form.dayBefore("nope") == "NaN-NaN-NaN")
    }

    @Test func aNewSessionSeedsTheLastHalfHour() throws {
        let (_, _, now) = try JSProjectsFixture.models()
        #expect(Self.form.seed(entry: nil, today: "2026-09-19", now: now)
            == TimeEntrySeed(date: "2026-09-19", startMin: 14 * 60 + 2, endMin: 14 * 60 + 32, category: "", note: ""))
        // Not before midnight.
        #expect(Self.form.seed(entry: nil, today: "2026-09-19", now: Self.cal.make(2026, 8, 19, 0, 10)).startMin == 0)
    }

    @Test func anEditSeedsItsOwnTimes() throws {
        let (trackers, entries, now) = try JSProjectsFixture.models()
        let reading = try #require(trackers.first { $0.rkey == "reading" })
        let e = try #require(entries[reading.uri]?[1])                    // e(reading, 1): 1500 s of Fiction at 07:20
        let seed = Self.form.seed(entry: e, today: "2026-09-19", now: now)
        #expect(seed.date == "2026-09-19")
        #expect(seed.startMin == 7 * 60 + 20)
        #expect(seed.endMin == 7 * 60 + 45)
        #expect(seed.category == "Fiction")
        #expect(seed.note == "")
    }

    @Test func anEditWithAStartThatIsNoDateSeedsNow() throws {
        // The one narrowing: JS seeds NaN minutes here.
        let now = Self.cal.make(2026, 8, 19, 14, 32)
        let e = JSSmallFixture.record(.entry, rkey: "s", value: ["startedAt": "nope", "value": 600])
        #expect(Self.form.seed(entry: e, today: "2026-09-19", now: now)
            == TimeEntrySeed(date: "2026-09-19", startMin: 872, endMin: 882, category: "", note: ""))
        let endless = JSSmallFixture.record(.entry, rkey: "s", value: ["startedAt": "2026-09-19T13:00:00.000Z", "value": .double(1e300)])
        #expect(Self.form.seed(entry: endless, today: "2026-09-19", now: now).endMin == .max)
    }

    @Test func timeLockedAndCanSave() {
        #expect(E.timeLocked(editing: true, touched: false))
        #expect(!E.timeLocked(editing: true, touched: true))
        #expect(!E.timeLocked(editing: false, touched: false))
        #expect(!E.canSaveSession(date: "2026-09-19", startMin: 60, endMin: 60))
        #expect(E.canSaveSession(date: "2026-09-19", locked: true, startMin: 60, endMin: 60))
        #expect(!E.canSaveSession(date: "", startMin: 60, endMin: 120))
        #expect(!E.canSaveSession(hasTracker: false, date: "2026-09-19", startMin: 60, endMin: 120))
        #expect(!E.canSaveSession(date: "2026-09-19", busy: true, startMin: 60, endMin: 120))
    }

    @Test func aSessionPastMidnightBelongsToItsStartDay() throws {
        let st = try #require(Self.form.sessionTimes(date: "2026-09-19", startMin: 1380, endMin: 0))
        #expect(st.durationSeconds == 3600)
        #expect(st.startedAt == ISOTime.string(Self.cal.make(2026, 8, 19, 23, 0)))
        #expect(st.endedAt == ISOTime.string(Self.cal.make(2026, 8, 20, 0, 0)))
        #expect(Self.form.sessionTimes(date: "nope", startMin: 0, endMin: 10) == nil)
    }

    /// The third narrowing (the file's head, 04 §2.16.3): a day key that is
    /// not exactly `YYYY-MM-DD` is no day. V8 (Node, Europe/London) reads
    /// `2026-09` as 2026-09-01T06:30Z with the day before 2026-08-31, `2026`
    /// as 2026-01-01T07:30Z (2025-12-31) and `+002026-09-19` as
    /// 2026-09-19T06:30Z (2026-09-18); here each is nil and `NaN-NaN-NaN`.
    /// `2026-9-19` is null in the JS too, while `canSaveSession` is true on
    /// every one of them, so a nil `sessionTimes` is the caller's gate.
    @Test func aDayKeyNotExactlyYMDIsNoDay() {
        for key in ["2026-09", "2026", "+002026-09-19", "2026-9-19", " 2026-09-19"] {
            #expect(Self.form.sessionTimes(date: key, startMin: 450, endMin: 480) == nil, "\(key)")
            #expect(Self.form.dayBefore(key) == "NaN-NaN-NaN", "\(key)")
            #expect(E.canSaveSession(date: key, startMin: 450, endMin: 480), "\(key)")
        }
        // A day its month lacks still rolls on, as in V8.
        #expect(Self.form.sessionTimes(date: "2026-02-31", startMin: 450, endMin: 480)?.startedAt == "2026-03-03T07:30:00.000Z")
        #expect(Self.form.dayBefore("2026-02-31") == "2026-03-02")
    }

    @Test func sessionTimesOverTheClockChanges() throws {
        // 01:30 on 29 March is skipped: it moves forward to 02:30 BST.
        let gap = try #require(Self.form.sessionTimes(date: "2026-03-29", startMin: 90, endMin: 150))
        #expect(gap.startedAt == "2026-03-29T01:30:00.000Z")
        #expect(gap.endedAt == "2026-03-29T02:30:00.000Z")
        // 01:30 on 25 October happens twice: the earlier one.
        let twice = try #require(Self.form.sessionTimes(date: "2026-10-25", startMin: 90, endMin: 150))
        #expect(twice.startedAt == "2026-10-25T00:30:00.000Z")
        #expect(twice.durationSeconds == 3600)
    }

    @Test func aRemovedCategoryStaysPickable() {
        #expect(E.categoryOptions(["A", "B"], current: "Old") == ["Old", "A", "B"])
        #expect(E.categoryOptions(["A"], current: "A") == ["A"])
        #expect(E.categoryOptions(["A"], current: "") == ["A"])
        #expect(E.categoryOptions(["Caf\u{E9}"], current: "Cafe\u{301}") == ["Cafe\u{301}", "Caf\u{E9}"])
    }

    // MARK: - js-time-entry.json

    /// A seed as one line, its texts as JS's `String(x)` writes them.
    private static func line(_ s: TimeEntrySeed) -> String {
        "\(s.date)|\(s.startMin)|\(s.endMin)|\(s.category)|\(s.note)"
    }

    private static func line(_ value: JSONValue?) throws -> String {
        let r = try F.object(value)
        return "\(jsString(r["date"]))|\(try F.int(r["startMin"]))|\(try F.int(r["endMin"]))|\(jsString(r["category"]))|\(jsString(r["note"]))"
    }

    private static func line(_ t: TypedSessionTimes?) -> String? {
        t.map { "\($0.startedAt)|\($0.endedAt)|\($0.durationSeconds)" }
    }

    private static func timesLine(_ value: JSONValue) throws -> String? {
        guard !value.isNull else { return nil }
        let r = try F.object(value)
        return "\(try F.string(r["startedAt"]))|\(try F.string(r["endedAt"]))|\(try F.int(r["durationSeconds"]))"
    }

    /// The rows that read a zone: `before`, `seeds`, `times`.
    private static func checkZoned(_ fixture: JSONObject, _ m: inout Mismatches) throws {
        let form = TimeEntryForm(cal: try X.cal(fixture))
        for (i, row) in try F.lists(fixture["before"]).enumerated() {
            let key = try F.string(row[0])
            m.checkText(form.dayBefore(key), try F.string(row[1]), "before \(i) \(key)")
        }
        for (i, row) in try F.rows(fixture["seeds"]).enumerated() {
            let entry = try row["entry"].flatMap { $0.isNull ? nil : try X.entry($0) }
            let got = form.seed(entry: entry, today: try F.string(row["today"]), now: try X.instant(row["now"]))
            m.checkText(line(got), try line(row["r"]), "seeds \(i)")
        }
        for (i, row) in try F.lists(fixture["times"]).enumerated() {
            let date = try F.string(row[0])
            let got = form.sessionTimes(date: date, startMin: try F.int(row[1]), endMin: try F.int(row[2]))
            m.checkText(line(got), try timesLine(row[3]), "times \(i) \(date)")
        }
    }

    @Test func entryMatchesJSInLondon() throws {
        let fixture = try X.load("js-time-entry")
        var m = Mismatches()
        try Self.checkZoned(fixture, &m)
        for (i, row) in try F.lists(fixture["fmt"]).enumerated() {
            let v = try F.number(row[0])
            m.checkText(E.fmtMin(v), try F.string(row[1]), "fmt \(i) \(v)")
        }
        for (i, row) in try F.lists(fixture["parse"]).enumerated() {
            let raw = try X.text(row[0])
            m.check(E.parseMin(raw), row[1].intValue, "parse \(i) \(raw.map { "\"\($0)\"" } ?? "null")")
        }
        for (i, row) in try F.lists(fixture["spans"]).enumerated() {
            let (s, e) = (try F.int(row[0]), try F.int(row[1]))
            m.check(E.spanMinutes(s, e), try F.int(row[2]), "spans \(i) span(\(s), \(e))")
            m.check(E.crossesMidnight(s, e), try F.bool(row[3]), "spans \(i) crosses(\(s), \(e))")
        }
        for (i, row) in try F.rows(fixture["saves"]).enumerated() {
            let a = try F.object(row["args"])
            let got = E.canSaveSession(hasTracker: a["hasTracker"]?.boolValue ?? true, date: try X.text(a["date"]),
                                       busy: a["busy"]?.boolValue ?? false, locked: a["locked"]?.boolValue ?? false,
                                       startMin: try F.int(a["startMin"]), endMin: try F.int(a["endMin"]))
            m.check(got, try F.bool(row["r"]), "saves \(i)")
        }
        for (i, row) in try F.lists(fixture["options"]).enumerated() {
            m.checkLines(E.categoryOptions(try X.texts(row[0]), current: try X.text(row[1])), try X.texts(row[2]), "options \(i)")
        }
        for (i, row) in try F.lists(fixture["locks"]).enumerated() {
            m.check(E.timeLocked(editing: try F.bool(row[0]), touched: try F.bool(row[1])), try F.bool(row[2]), "locks \(i)")
        }
        X.note("entry london", m)
        m.report("js-time-entry")
    }

    @Test func entryMatchesJSInSantiago() throws {
        var m = Mismatches()
        try Self.checkZoned(try X.load("js-time-entry-santiago"), &m)
        X.note("entry santiago", m)
        m.report("js-time-entry-santiago")
    }
}
