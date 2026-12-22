// CheckinFlow: `src/utils/checkinFlow.js` (docs/ios/port/04-utils-core.md
// §2.2, §3.11; vectors §5.4, from `scripts/check-checkin-flow.mjs`).
// Europe/London at Sunday 18 October 2026, 20:20. The trackers, entries and
// records are the bench's own preview fixture
// (`preview-london-2026-10-18T2020.json`, and `…T2040.json` and `…T2114.json`
// for the evening part way and done: every row of the bench holds at those
// moments, run in Node). The bench's rows for `rowLocks.js`, the log sheet, the
// drain's merge and a moving time typed belong to their own suites.

import Foundation
import Testing
@testable import TrackerKit

/// The bench's `load(variant)`: a preview account as the store holds it.
struct CheckinFlowAccount {
    typealias B = CheckinBench

    var trackers: [TrackerRef]
    var entriesByTracker: [String: [EntryRef]]
    var records: [OccurrenceRecord]
    var checkins: [CheckinDef]
    var device: [String: CheckinDevice]
    var later: [String: [String]]
    var pausedUntil: String?
    var pauses: [PauseStretch]?

    init(_ variant: String = "artboard") throws {
        let time = switch variant {
        case "evening:3": "2040"
        case "evening:done": "2114"
        default: "2020"
        }
        let file = try TrackerJSON.decode(Fixtures.data("preview-london-2026-10-18T\(time).json"))
        let v = try #require(file.objectValue?["variants"]?.objectValue?[variant]?.objectValue)
        let snapshot = try #require(v["snapshot"]?.objectValue)
        func record(_ r: JSONValue) throws -> (uri: String, rkey: String, collection: String, value: JSONObject) {
            let r = try #require(r.objectValue)
            let uri = try #require(r["uri"]?.stringValue)
            return try (uri, #require(r["rkey"]?.stringValue), String(uri.split(separator: "/")[2]), #require(r["value"]?.objectValue))
        }
        trackers = try #require(snapshot["trackers"]?.arrayValue).map {
            let r = try record($0)
            return TrackerRef(uri: r.uri, rkey: r.rkey, collection: r.collection, value: r.value)
        }
        entriesByTracker = try #require(snapshot["entriesByTracker"]?.objectValue).mapValues { list in
            try #require(list.arrayValue).map {
                let r = try record($0)
                return EntryRef(uri: r.uri, rkey: r.rkey, collection: r.collection, value: r.value)
            }
        }
        records = try #require(snapshot["checkinRecords"]?.arrayValue).map {
            let r = try record($0)
            return OccurrenceRecord(uri: r.uri, rkey: r.rkey, value: r.value)
        }
        let setup = try #require(snapshot["checkins"]?.objectValue?["value"]?.objectValue)
        checkins = try #require(setup["checkins"]?.arrayValue).map { try CheckinDef(raw: #require($0.objectValue)) }
        pausedUntil = setup["pausedUntil"]?.stringValue
        pauses = setup["pauses"]?.arrayValue?.compactMap { $0.objectValue.map(PauseStretch.init) }
        let kept = try #require(v["device"]?.objectValue)
        device = try (kept["settings"]?.objectValue ?? [:])
            .mapValues { try JSONDecoder().decode(CheckinDevice.self, from: TrackerJSON.encode($0)) }
        later = (kept["later"]?.objectValue ?? [:]).mapValues { ($0.arrayValue ?? []).compactMap(\.stringValue) }
    }

    func tracker(_ name: String) throws -> TrackerRef { try #require(trackers.first { $0.value["name"] == .string(name) }) }
    func checkin(_ id: String) throws -> CheckinDef { try #require(checkins.first { $0.id == id }) }
    func entries(_ t: TrackerRef) -> [EntryRef] { entriesByTracker[t.uri] ?? [] }
    func occurrence(_ rkey: String) throws -> OccurrenceRecord { try #require(records.first { $0.rkey == rkey }) }

    func context(_ id: String) -> FlowContext {
        let later = later
        return FlowContext(device: device[id], records: records, trackers: trackers, entriesByTracker: entriesByTracker,
                           laterFor: { later["\($0)|\($1)"] ?? [] }, pausedUntil: pausedUntil, pauses: pauses)
    }
}

@Suite struct CheckinFlowTests {
    typealias B = CheckinBench
    typealias F = CheckinFlow
    typealias W = WorkoutFixtures

    let TODAY = B.TODAY, MONDAY = B.MONDAY, NOW = B.NOW, MON_AM = B.MON_AM
    let a: CheckinFlowAccount
    let run, water, stretch, mood, strength, garden, reading, weight, reno: TrackerRef

    init() throws {
        a = try CheckinFlowAccount()
        run = try a.tracker("Run")
        water = try a.tracker("Water")
        stretch = try a.tracker("Stretch")
        mood = try a.tracker("Mood")
        strength = try a.tracker("Strength")
        garden = try a.tracker("Garden log")
        reading = try a.tracker("Reading")
        weight = try a.tracker("Weight")
        reno = try a.tracker("Kitchen reno")
    }

    // MARK: Builders

    /// The flow read as `system` by `did`; the bench reads en-US where it names
    /// no locale.
    static func flow(_ locale: String = "en_US", system: UnitSystem = .metric, did: String = "did:plc:reader") -> CheckinFlow {
        let locale = Locale(identifier: locale)
        return CheckinFlow(model: B.model, words: DateWords(locale: locale, cal: B.london), locale: locale,
                           viewer: UnitsViewer(system: system, did: did))
    }

    /// The flow read by a tracker's owner.
    static func owner(_ t: TrackerRef, _ system: UnitSystem = .metric) -> CheckinFlow {
        flow(system: system, did: String(t.uri.dropFirst(5).prefix { $0 != "/" }))
    }

    let us = flow(), gb = flow("en_GB")

    /// `{ ...t, value: { ...t.value, ...over } }`; `nil` takes the key out.
    static func with(_ t: TrackerRef, _ over: KeyValuePairs<String, JSONValue?>) -> TrackerRef {
        var t = t
        for (key, value) in over { t.value[key] = value }
        return t
    }

    static func made(_ substrate: String, _ value: JSONObject) -> TrackerRef {
        let nsid = "to.atpota.tracker.\(substrate)"
        return TrackerRef(uri: "at://did:plc:me/\(nsid)/made", rkey: "made", collection: nsid, value: value)
    }

    static func entry(_ rkey: String, _ value: JSONObject) -> EntryRef {
        let nsid = "to.atpota.tracker.entry"
        return EntryRef(uri: "at://did:plc:me/\(nsid)/\(rkey)", rkey: rkey, collection: nsid, value: value)
    }

    static func row(_ rkey: String, _ date: String, _ fields: KeyValuePairs<String, Int>) -> EntryRef {
        entry(rkey, ["date": .string(date), "trackerKind": "dataset",
                     "fields": .array(fields.map { ["key": .string($0), "value": .int($1)] })])
    }

    static func fields(_ t: TrackerRef) -> [FieldDef] {
        (t.value["fields"]?.arrayValue ?? []).compactMap { $0.objectValue.map(FieldDef.init(raw:)) }
    }

    static func values(_ e: EntryRef) -> [FieldValue] {
        (e.value["fields"]?.arrayValue ?? []).compactMap { $0.objectValue.map(FieldValue.init(raw:)) }
    }

    static func pick(_ value: Double, _ label: String, _ sub: String? = nil, stored: Int? = nil) -> QuickPick {
        QuickPick(value: value, label: label, sub: sub, stored: stored)
    }

    static func read(_ strip: String, _ value: String, _ extra: String? = nil) -> AnswerReading {
        AnswerReading(strip: strip, value: value, extra: extra)
    }

    func number(_ value: JSONObject) -> TrackerRef { Self.made("number", ["name": "Sleep"].merging(value) { $1 }) }

    // MARK: Card kinds (2.2.1)

    @Test func cardKinds() {
        let kinds: [(TrackerRef, CardKind)] = [
            (water, .count), (stretch, .yesno), (mood, .rating), (run, .amount), (weight, .amount), (strength, .workout),
            (garden, .note), (reading, .time), (reno, .project), (Self.made("game", [:]), .game),
            (Self.made("list", ["inputMethod": "choice"]), .note),
        ]
        for (t, kind) in kinds { #expect(F.cardKind(t) == kind, "\(t.uri)") }
        #expect(CardKind.allCases.count == 10)
        let choice = Self.made("list", ["name": "Lunch", "inputMethod": "choice", "vocabulary": [" Soup ", "Salad", "Soup", ""]])
        #expect(F.cardKind(choice) == .choice)
        #expect(F.vocabulary(choice) == ["Soup", "Salad"])
    }

    @Test func ratings() {
        #expect(F.ratingOptions(mood).map(\.label) == ["Awful", "Low", "Okay", "Good", "Great"])
        #expect(F.ratingOptions(number([:])).map(\.value) == [1, 2, 3, 4, 5])
        #expect(F.ratingOptions(number(["rating": ["min": 0, "max": 20]])).map(\.value) == Array(0 ... 9))
        #expect(F.ratingOptions(number(["rating": ["min": 3, "max": 2]])).map(\.value) == [3, 4, 5, 6, 7])
    }

    @Test func steps() {
        #expect(us.step(run) == 0.1 && us.step(water) == 1)
        #expect(us.step(number(["scale": 3])) == 0.001 && us.step(number(["scale": 9])) == 0.000001)
        #expect(us.step(number([:])) == 1)
    }

    // MARK: The question, the hint, the real no (2.2.2)

    @Test func questions() {
        #expect(us.question(run) == "How far did you run?")
        #expect(us.question(mood) == "How was today, overall?")
        #expect(us.question(number(["inputMethod": "rating"])) == "How was sleep today?")
        #expect(us.question(number(["inputMethod": "value", "unit": "hours"])) == "How many hours today?")
        #expect(us.question(number(["inputMethod": "toggle"])) == "Sleep today?")
        #expect(us.question(Self.made("project", ["name": "Kitchen reno"])) == "Any progress on kitchen reno?")
    }

    /// A catch-up card asks about its own day.
    @Test func questionsOnAnotherDay() {
        let rating = number(["inputMethod": "rating"]), toggle = number(["inputMethod": "toggle"])
        #expect(us.question(rating, kind: .rating, day: "yesterday") == "How was sleep yesterday?")
        #expect(us.question(Self.made("list", ["name": "Sleep", "inputMethod": "note"]), kind: .note, day: "Thursday")
            == "Anything for sleep on Thursday?")
        #expect(us.question(garden, kind: .note, day: "yesterday") == "Anything from the garden yesterday?")
        #expect(us.question(run, kind: .amount, day: "yesterday") == "How far did you run?")
        #expect(us.question(toggle, kind: .yesno, day: "today") == "Sleep today?")
        #expect(us.question(number(["prompt": "Today, how did it go?"]), kind: .note, day: "Thursday") == "On Thursday, how did it go?")
        #expect(us.question(number(["prompt": "Did you run today? TODAY!"]), kind: .note, day: "Thursday")
            == "Did you run on Thursday? On Thursday!")
    }

    @Test func realNos() {
        let nos: [(TrackerRef, String?)] = [
            (run, "No run today"), (strength, "No training today"), (garden, "Nothing today"), (mood, nil), (stretch, nil),
            (water, nil), (reading, "No reading today"),
        ]
        for (t, no) in nos { #expect(F.noLabel(t) == no, "\(t.uri)") }
        #expect(F.noLabel(run, kind: .amount, day: "yesterday") == "No run yesterday")
        #expect(F.noLabel(garden, kind: .note, day: "Thursday") == "Nothing on Thursday")
        let last = us.answerReading(run, kind: .amount, answer: AnswerInput(status: .skipped, date: "2026-10-17", today: TODAY))
        #expect(last.value == "No run yesterday")
    }

    @Test func hints() {
        #expect(F.takesNote(.rating) && F.takesNote(.amount) && !F.takesNote(.note) && !F.takesNote(.project))
        #expect(F.hint(.rating) == "Tap an answer to log it and move on.")
        #expect(F.hint(.rating, desktop: true) == "Pick one to log it and move on.")
        #expect(F.hint(.yesno, desktop: true) == "Pick one to log it.")
        #expect(F.hint(.choice, desktop: true) == "Pick one to log it.")
        #expect(F.hint(.yesno) == "Tap to log it.")
        #expect(F.hint(.amount) == nil)
        #expect(F.hint(.note, dayLabel: "Sunday") == "It’s logged for Sunday.")
        #expect(F.footHint(.amount, run) == "Drag the number, or tap it to type")
        #expect(F.footHint(.workout, strength, rows: 2) == "Each lift is saved as its own row")
        #expect(F.footHint(.workout, strength, rows: 1) == nil)
    }

    @Test func keysLines() {
        let off = "You can turn keys off in Settings."
        #expect(F.keysLine(rating: 5)
            == "Keys: 1 to 5 answers, ← goes back, N adds a note, L saves it for later, Esc leaves. \(off)")
        #expect(F.keysLine(note: false) == "Keys: ← goes back, L saves it for later, Esc leaves. \(off)")
        #expect(F.keysLine(reviewing: true) == "Keys: ← goes back, N adds a note, L goes to the next, Esc leaves. \(off)")
    }

    // MARK: The card header (2.2.6)

    @Test func headers() {
        func meta(_ t: TrackerRef) -> String? { us.cardMeta(t, kind: F.cardKind(t), entries: a.entries(t), date: TODAY) }
        #expect(meta(run) == "This week: 14.1 of 20 km")
        #expect(meta(strength) == "2 of 3 this week")
        #expect(meta(water) == "Goal 8 a day")
        #expect(meta(stretch) == "5-day streak")
        #expect(meta(garden) == "Last note Thursday")
        #expect(meta(weight) == nil && meta(reading) == nil)
        #expect(meta(reno) == "5 of 9 steps")
        #expect(us.cardMeta(water, kind: .count, entries: [], date: TODAY) == "Goal 8 a day")
    }

    @Test func runsOfDays() {
        let kept = (13 ... 17).map { B.entry(stretch, "2026-10-\($0)", 1) }
        #expect(us.runOfDays(kept, date: TODAY) == 5)
        #expect(us.runOfDays([B.entry(stretch, TODAY, 1), B.entry(stretch, "2026-10-17", 1), B.entry(stretch, "2026-10-16", 0)],
                             date: TODAY) == 2)
    }

    // MARK: Quick picks and where an amount starts (2.2.4)

    @Test func picks() throws {
        let want = [Self.pick(5, "5 km"), Self.pick(5.9, "5.9 km", "reaches 20"), Self.pick(10, "10 km")]
        #expect(us.amountPicks(run, a.entries(run), date: TODAY) == want)
        #expect(us.amountPicks(weight, a.entries(weight), date: TODAY) == [])
        #expect(us.countPicks(water) == [Self.pick(6, "6"), Self.pick(8, "8", "your goal"), Self.pick(10, "10")])
        let twenty = Self.with(water, ["goal": ["type": "reach", "aggregation": "latest", "targetValue": 20,
                                                "cadence": ["frequency": "daily"]]])
        #expect(us.countPicks(twenty).map(\.value) == [15, 20, 25])
        // Tonight's answer leaves the picks as they were.
        let done = try CheckinFlowAccount("evening:done")
        let ran = try done.tracker("Run")
        #expect(us.amountPicks(ran, done.entries(ran), date: TODAY) == want)
        #expect(us.amountStart(ran, done.entries(ran), date: TODAY) == 5.9)
    }

    @Test func starts() {
        #expect(us.amountStart(run, a.entries(run), date: TODAY) == 5.9)
        #expect(us.amountStart(weight, a.entries(weight), date: MONDAY) == 71.4)
        let fresh = Self.made("number", ["name": "Swim", "inputMethod": "value", "unit": "km", "scale": 1])
        #expect(us.amountStart(fresh, [], date: TODAY) == 0)
        let picked = Self.with(fresh, ["presets": [["id": "b", "label": "2 km", "value": 20, "op": "set"],
                                                   ["id": "a", "label": "1 km", "value": 10, "op": "set"]]])
        #expect(us.amountStart(picked, [], date: TODAY) == 1)
        #expect(us.amountStart(picked, [Self.entry("a", ["date": "2026-10-12", "value": 15])], date: TODAY) == 1.5)
    }

    @Test func targets() {
        #expect(F.weeklySumGoal(run) == 20 && F.dailyTarget(run) == nil && F.dailyTarget(water) == 8)
        #expect(us.weekSum(run, a.entries(run), date: TODAY) == 14.1)
        #expect(us.weekSum(run, a.entries(run), date: TODAY, excludeDate: "2026-10-17") == 8)
    }

    // MARK: The workout card (2.2.5)

    @Test func theLastSession() throws {
        let entries = a.entries(strength)
        let previous = try #require(F.lastSessionBefore(entries, date: TODAY))
        #expect(previous.date == "2026-10-15")
        #expect(us.sameAsTitle(previous.date, today: TODAY) == "Same as Thursday?")
        #expect(us.sameAsTitle("2026-10-17", today: TODAY) == "Same as yesterday?")
        #expect(gb.sameAsTitle("2026-10-01", today: TODAY) == "Same as 1 October?")
        let rows = us.sessionRows(strength, previous.rows)
        #expect(rows.map(\.name) == ["Squat", "Bench"])
        #expect(rows.map(\.detail) == ["5 × 5 · 80 kg", "5 × 5 · 55 kg"])
        #expect(rows.map(\.id) == previous.rows.map(\.rkey))
        #expect(us.rowDetail(Self.fields(strength), previous.rows[0]) == "Squat · 5 × 5 · 80 kg")
        #expect(us.rowDetail(Self.fields(strength), previous.rows[0], skipKey: "exercise") == "5 × 5 · 80 kg")
        let bare = Self.entry("bare", ["date": "2026-10-12", "fields": [["key": "exercise", "text": "Squat"]]])
        #expect(us.sessionRows(strength, [bare] + previous.rows).map { [$0.id, $0.name, $0.detail] }
            == [["bare", "Squat", ""], [previous.rows[0].rkey, "Squat", "5 × 5 · 80 kg"],
                [previous.rows[1].rkey, "Bench", "5 × 5 · 55 kg"]])

        let copies = previous.rows.map { EntryRef(uri: $0.uri, rkey: "other", collection: $0.collection, value: $0.value) }
        #expect(F.sameRows(previous.rows, copies))
        #expect(!F.sameRows(previous.rows, Array(previous.rows.prefix(1))) && !F.sameRows([], []))
        let before = try #require(F.lastSessionBefore(entries, date: TODAY, exclude: previous.rows.map(\.rkey)))
        #expect(before.date < previous.date)
    }

    /// Changing a workout in place keeps each row's rkey.
    @Test func changingRows() throws {
        let done = try CheckinFlowAccount("evening:done")
        let t = try done.tracker("Strength")
        let rows = try us.occurrenceEntries(done.occurrence("evening-\(TODAY)-1"), tracker: t, entries: done.entries(t))
        try #require(rows.count == 2)
        let same = rows.map(Self.values)
        func counts(_ c: RowChanges) -> [Int] { [c.keep.count, c.edit.count, c.add.count, c.remove.count] }
        #expect(counts(F.rowChanges(rows, rows: same)) == [2, 0, 0, 0])
        let heavier = same[1].map { f in
            var f = f
            if f.key == "weight" { f.value = 600 }
            return f
        }
        let edited = F.rowChanges(rows, rows: [same[0], heavier])
        #expect(counts(edited) == [1, 1, 0, 0])
        #expect(edited.keep.map(\.rkey) == [rows[0].rkey] && edited.edit.map(\.entry.rkey) == [rows[1].rkey])
        #expect(edited.edit[0].fields == heavier)
        #expect(F.rowChanges(rows, rows: [same[0]]).remove.map(\.rkey) == [rows[1].rkey])
        let more = F.rowChanges(rows, rows: same + [same[0]])
        #expect(counts(more) == [2, 0, 1, 0] && more.add == [same[0]])
    }

    // MARK: This week and the last note (2.2.6)

    @Test func theWeek() {
        let w = us.weekSeries(mood, a.entries(mood), date: TODAY)
        #expect(w.labels == ["M", "T", "W", "T", "F", "S", "Today"])
        #expect(w.longLabels == ["Monday", "Tuesday", "Wednesday", "Thursday", "Friday", "Saturday", "Today"])
        #expect(w.values == [3, 4, 2, 3, 4, 4, nil])
        #expect(w.todayEmpty && w.todayIndex == 6 && w.beforeWord == "Yesterday")
        #expect(us.ratingWeekNote(mood, w) == "Average 3.3. Yesterday: Good.")
        #expect(us.weekSeries(mood, a.entries(mood), date: TODAY, today: TODAY) == w)
        #expect(us.weekSeries(reading, a.entries(reading), date: TODAY).values == [40, nil, 55, 30, nil, 80, 66])
        #expect(us.weekSeries(mood, a.entries(mood), date: "2026-10-14").labels == ["M", "T", "Today"])
        // Last night's catch-up, on Monday: the last column is Sunday.
        let last = us.weekSeries(mood, a.entries(mood), date: TODAY, today: MONDAY)
        #expect(last.labels[last.todayIndex] == "S" && last.longLabels[last.todayIndex] == "Sunday")
        #expect(last.beforeWord == "Saturday")
        #expect(us.ratingWeekNote(mood, last) == "Average 3.3. Saturday: Good.")
    }

    @Test func theLastNote() throws {
        let note = try #require(F.lastNoteBefore(a.entries(mood), date: TODAY))
        #expect(note.text == "Long day, good dinner with Sam." && note.date == "2026-10-17")
        #expect(us.noteTitle(note.date, date: TODAY) == "Your note yesterday")
        #expect(us.noteTitle("2026-10-15", date: TODAY) == "Your note on Thursday")
        #expect(us.noteTitle("2026-09-01", date: TODAY) == "Your last note")
    }

    // MARK: Days in words (2.2.3)

    @Test func days() {
        #expect(us.dayWord(TODAY, today: TODAY) == "today" && us.dayWord("2026-10-17", today: TODAY) == "yesterday")
        #expect(us.dayWord("2026-10-15", today: TODAY) == "Thursday" && gb.dayWord("2026-10-12", today: TODAY) == "Monday")
        #expect(gb.dayWord("2026-10-11", today: TODAY) == "11 October" && us.dayWord("2026-10-11", today: TODAY) == "October 11")
        #expect(gb.dayWord("2026-10-20", today: TODAY) == "20 October" && us.dayWord("x", today: TODAY) == "")
        #expect(gb.longDate(TODAY) == "Sunday 18 October")
        #expect(us.queueTitle(TODAY, today: TODAY, now: NOW) == "Tonight")
        #expect(us.queueTitle(TODAY, today: TODAY, now: B.at(TODAY, "07:00")) == "This morning")
        #expect(us.queueTitle("2026-10-17", today: TODAY, now: MON_AM) == "Last night")
    }

    // MARK: Which occurrence opens (2.2.9)

    @Test func whatOpens() throws {
        func opens(_ account: CheckinFlowAccount, _ id: String, _ now: Date) throws -> FlowAction {
            try us.resolveOccurrence(account.checkin(id), now: now, ctx: account.context(id))
        }
        let tonight = "evening-\(TODAY)-1"
        #expect(try opens(a, "evening", NOW) == .start(date: TODAY, n: 1))
        #expect(try opens(a, "morning", NOW) == .summary(rkey: "morning-\(TODAY)-1", date: TODAY))
        #expect(try opens(a, "mood-sample", NOW) == .none(next: nil, logged: false))
        #expect(try opens(CheckinFlowAccount("evening:2"), "evening", NOW) == .resume(rkey: tonight, date: TODAY, n: 1))
        // Finished with a card put off: carry on with it, and before noon on
        // the next day too.
        let done = try CheckinFlowAccount("evening:done")
        #expect(try opens(done, "evening", NOW) == .resume(rkey: tonight, date: TODAY, n: 1))
        #expect(try opens(done, "evening", MON_AM) == .resume(rkey: tonight, date: TODAY, n: 1))
        #expect(try opens(done, "evening", B.at(MONDAY, "12:30")) == .start(date: MONDAY, n: 1))
        #expect(us.resolveOccurrence(nil, now: NOW, ctx: a.context("evening")) == .none(next: nil, logged: false))
    }

    /// A count check-in whose trackers are all logged today never starts one
    /// more occurrence per visit.
    @Test func aCountWithNothingToAsk() throws {
        let count = try CheckinFlowAccount("count")
        let weighIn = try count.checkin("weigh-in"), weight = try count.tracker("Weight")
        let ctx = count.context("weigh-in")
        #expect(us.resolveOccurrence(weighIn, now: NOW, ctx: ctx) == .none(next: nil, logged: true))
        var opened = ctx
        opened.records.append(B.occ("weigh-in", TODAY, 1, answered: B.answers(weight), start: "08:06", finish: "08:07"))
        #expect(us.resolveOccurrence(weighIn, now: NOW, ctx: opened) == .summary(rkey: "weigh-in-\(TODAY)-1", date: TODAY))
        var unlogged = ctx
        unlogged.entriesByTracker[weight.uri] = count.entries(weight).filter { $0.value["date"] != .string(TODAY) }
        #expect(us.resolveOccurrence(weighIn, now: NOW, ctx: unlogged) == .start(date: TODAY, n: 1))
    }

    @Test func whichSummary() throws {
        let done = try CheckinFlowAccount("evening:done")
        func rkey(_ id: String, _ records: [OccurrenceRecord]) -> String? {
            us.summaryOccurrence(checkinId: id, records: records, today: TODAY)?.rkey
        }
        #expect(rkey("evening", done.records) == "evening-\(TODAY)-1")
        #expect(rkey("evening", a.records) == "evening-2026-10-17-1")
        #expect(rkey("nope", a.records) == nil)
    }

    // MARK: Clock answers, games, imports, catch-up times (2.2.7, D-19)

    @Test func aClockAnswerFindsItsSession() throws {
        let done = try CheckinFlowAccount("evening:done")
        let r = try done.tracker("Reading"), occ = try done.occurrence("evening-\(TODAY)-1")
        func session(_ rkey: String, _ hm: String, _ minutes: Int) -> EntryRef {
            let start = JSONValue.string(B.iso(TODAY, hm))
            return Self.entry(rkey, ["tracker": .string(r.uri), "trackerKind": "time", "date": .string(TODAY),
                                     "value": .int(minutes * 60), "startedAt": start, "endedAt": start, "createdAt": start])
        }
        let before = session("3before", "20:00", 30), mine = session("3mine", "20:40", 25), later = session("3later", "22:00", 10)
        var clock = occ
        clock.value["answered"] = .array((occ.value["answered"]?.arrayValue ?? []) + [.string(r.uri)])
        func found(_ o: OccurrenceRecord, _ sessions: [EntryRef]) -> [String] {
            us.occurrenceEntries(o, tracker: r, entries: sessions).map(\.rkey)
        }
        #expect(found(clock, [before, mine, later]) == ["3mine"])
        #expect(found(clock, [before]) == [])
        #expect(found(occ, [mine]) == [])
        var linked = clock
        linked.value["entries"] = .array((clock.value["entries"]?.arrayValue ?? []) + ["at://did:example/to.atpota.tracker.entry/3later"])
        #expect(found(linked, [mine, later]) == ["3later"])
        let unread = ReadOccurrence(checkin: "evening", date: TODAY, n: 1, rkey: "evening-\(TODAY)-1", startedAt: "nope", record: occ)
        #expect(us.clockSession(unread, entries: [mine]) == nil)

        #expect(us.answerReading(r, kind: .time, answer: AnswerInput()).value == "Clock stopped")
        #expect(us.answerReading(r, kind: .time, answer: AnswerInput(running: true)).value == "Clock running")
    }

    @Test func theNewestGame() {
        let games = [("a", "2026-10-17"), ("b", TODAY), ("c", TODAY)].map { Self.entry($0, ["date": .string($1)]) }
        #expect(F.gameSessionOn(games, date: TODAY)?.rkey == "c")
        #expect(F.gameSessionOn([], date: TODAY) == nil && F.gameSessionOn(nil, date: TODAY) == nil)
    }

    /// A workout imported from a file that day answers the card.
    @Test func importedRows() {
        func row(_ rkey: String, _ value: JSONObject) -> EntryRef {
            Self.entry(rkey, ["date": .string(TODAY), "trackerKind": "dataset", "fields": [["key": "distance", "value": 5_000_000]]]
                .merging(value) { $1 })
        }
        let rows = [
            row("3imp9", ["auto": true, "startedAt": "2026-10-18T18:00:00.000Z"]),
            row("3hand", [:]),
            row("3imp1", ["auto": true, "startedAt": "2026-10-18T07:00:00.000Z"]),
            row("3arch", ["auto": true, "backfill": true, "startedAt": "2026-10-18T06:00:00.000Z"]),
            row("3yday", ["auto": true, "date": "2026-10-17", "startedAt": "2026-10-17T07:00:00.000Z"]),
        ]
        #expect(F.importedRowsOn(rows, date: TODAY).map(\.rkey) == ["3imp1", "3imp9"])
        #expect(F.importedRowsOn(rows, date: TODAY, exclude: ["3imp1"]).map(\.rkey) == ["3imp9"])
        #expect(F.importedRowsOn(rows, date: TODAY, exclude: ["3imp1", "3imp9"]).isEmpty)
        #expect(F.importedRowsOn(nil, date: TODAY).isEmpty)
    }

    /// The entries another occurrence of the day already lists.
    @Test func claimedEntries() {
        let records = [B.occ("evening", TODAY, 1, entries: ["at://x/e/1", "at://x/e/2"]), B.occ("morning", TODAY, 1, entries: ["at://x/e/3"]),
                       B.occ("evening", "2026-10-17", 1, entries: ["at://x/e/4"])]
        #expect(us.claimedOn(records, checkinId: "evening", date: TODAY).sorted() == ["1", "2"])
        #expect(us.claimedOn(records, checkinId: "evening", date: TODAY, except: "evening-\(TODAY)-1") == [])
    }

    @Test func whenATypedTimeTookPlace() throws {
        func times(_ seconds: Double, now: Date, startedAt: Date? = nil) -> [Date]? {
            us.sessionTimes(date: TODAY, seconds: seconds, now: now, startedAt: startedAt.map(ISOTime.string)).map { [$0.startedAt, $0.endedAt] }
        }
        let tonight = try #require(times(1800, now: B.at(TODAY, "21:30")))
        #expect(tonight.map(ISOTime.string) == ["2026-10-18T20:00:00.000Z", "2026-10-18T20:30:00.000Z"])
        #expect(times(1800, now: MON_AM, startedAt: B.at(TODAY, "20:31")) == [B.at(TODAY, "20:01"), B.at(TODAY, "20:31")])
        #expect(times(1800, now: MON_AM, startedAt: MON_AM) == [B.at(TODAY, "20:30"), B.at(TODAY, "21:00")])
        #expect(times(23 * 3600, now: MON_AM)?.first == B.at(TODAY, "00:00"))
        #expect(times(0, now: B.at(TODAY, "21:30")) == nil)
    }

    @Test func whoseClockItIs() {
        func clock(_ day: String, _ hm: String) -> RunningClock {
            RunningClock(trackerUri: reading.uri, startedAt: B.iso(day, hm), category: "Fiction")
        }
        let sunday = clock(TODAY, "20:40"), monday = clock(MONDAY, "06:48")
        #expect(us.clockOnCard(sunday, uri: reading.uri, date: TODAY))
        #expect(!us.clockOnCard(monday, uri: reading.uri, date: TODAY))
        #expect(us.clockOnCard(clock(TODAY, "23:50"), uri: reading.uri, date: TODAY))
        #expect(!us.clockOnCard(sunday, uri: reading.uri, date: MONDAY))
        #expect(us.clockOnCard(monday, uri: reading.uri, date: MONDAY))
        #expect(!us.clockOnCard(sunday, uri: run.uri, date: TODAY))
        #expect(!us.clockOnCard(nil, uri: reading.uri, date: TODAY) && !us.clockOnCard(sunday, uri: reading.uri, date: nil))
        #expect(!us.clockOnCard(RunningClock(trackerUri: reading.uri, startedAt: "nope"), uri: reading.uri, date: TODAY))
    }

    // MARK: The sequence (2.2.8)

    @Test func theSequence() throws {
        func sequence(_ c: CheckinFlowAccount, _ id: String, _ occ: OccurrenceRecord?, later: [String] = [], checkinOrder: Bool = false)
            throws -> [SequenceItem] {
            try us.sequenceFor(c.checkin(id), occurrence: occ, trackers: c.trackers, entriesByTracker: c.entriesByTracker,
                               later: later, day: TODAY, checkinOrder: checkinOrder)
        }
        func names(_ s: [SequenceItem]) -> [String] { s.map { $0.tracker.value["name"]?.stringValue ?? "" } }
        let order = ["Water", "Stretch", "Mood", "Run", "Strength", "Garden log"]
        let fresh = try sequence(a, "evening", nil)
        #expect(names(fresh) == order && fresh.allSatisfy { $0.status == .ask })

        let b = try CheckinFlowAccount("evening:3")
        let occ = try b.occurrence("evening-\(TODAY)-1"), ran = try b.tracker("Run")
        #expect(try sequence(b, "evening", occ).map(\.status) == [.answered, .answered, .answered, .ask, .ask, .ask])
        let later = try sequence(b, "evening", occ, later: [ran.uri]).dropFirst(3)
        #expect(names(Array(later)) == ["Strength", "Garden log", "Run"] && later.map(\.later) == [false, false, true])
        #expect(try names(sequence(b, "evening", occ, later: [ran.uri], checkinOrder: true)) == order)
        var skipped = occ
        skipped.value["skipped"] = [.string(ran.uri)]
        #expect(try sequence(b, "evening", skipped)[3].status == .skipped)
        #expect(try sequence(a, "morning", a.occurrence("morning-\(TODAY)-1")).map(\.status) == [.answered, .answered])
    }

    /// A number said no to, then logged on its page, reads as logged; a
    /// list's no stands.
    @Test func aNoThenALog() throws {
        let b = try CheckinFlowAccount("evening:3")
        let evening = try b.checkin("evening"), occ = try b.occurrence("evening-\(TODAY)-1")
        let (run, garden, water) = try (b.tracker("Run"), b.tracker("Garden log"), b.tracker("Water"))
        func status(_ t: TrackerRef, _ o: OccurrenceRecord, _ entries: [String: [EntryRef]], checkinOrder: Bool = false) -> QueueStatus? {
            us.sequenceFor(evening, occurrence: o, trackers: b.trackers, entriesByTracker: entries, later: [], day: TODAY,
                           checkinOrder: checkinOrder).first { $0.uri == t.uri }?.status
        }
        var said = occ
        said.value["skipped"] = [.string(run.uri), .string(garden.uri)]
        #expect(status(run, said, b.entriesByTracker) == .skipped && status(garden, said, b.entriesByTracker) == .skipped)

        let at = JSONValue.string(B.iso(TODAY, "21:40"))
        var logged = b.entriesByTracker
        logged[run.uri, default: []].append(Self.entry("outside-run", [
            "tracker": .string(run.uri), "trackerKind": "number", "date": .string(TODAY), "value": 52, "createdAt": at]))
        logged[garden.uri, default: []].append(Self.entry("outside-garden", [
            "tracker": .string(garden.uri), "trackerKind": "list", "date": .string(TODAY), "value": 1, "note": "Watered.", "createdAt": at]))
        #expect(status(run, said, logged) == .logged && status(run, said, logged, checkinOrder: true) == .logged)
        #expect(status(garden, said, logged) == .skipped)
        let runs = logged[run.uri] ?? []
        let reading = us.answerReading(run, kind: .amount, answer: AnswerInput(
            entries: us.occurrenceEntries(said, tracker: run, entries: runs), allEntries: runs, date: TODAY, today: TODAY))
        #expect(reading.value == "5.2 km")
        let progress = B.model.progressFor(evening, occurrence: said, trackers: b.trackers, entriesByTracker: logged, later: [], day: TODAY)
        #expect(progress.skipped == 1 && progress.logged == 1 && progress.done == 5)
        #expect(!B.model.queueFor(evening, occurrence: said, trackers: b.trackers, entriesByTracker: logged, later: [], day: TODAY)
            .contains { $0.uri == run.uri })

        var noWater = occ
        noWater.value["answered"] = .array((occ.value["answered"]?.arrayValue ?? []).filter { $0 != .string(water.uri) })
        noWater.value["skipped"] = [.string(water.uri)]
        #expect(status(water, noWater, b.entriesByTracker) == .logged)
        var none = b.entriesByTracker
        none[water.uri] = b.entries(water).filter { $0.value["date"] != .string(TODAY) }
        #expect(status(water, noWater, none) == .skipped)
    }

    // MARK: Answers in words (2.2.10)

    @Test func answersInWords() throws {
        let done = try CheckinFlowAccount("evening:done")
        let occ = try done.occurrence("evening-\(TODAY)-1")
        func read(_ name: String, _ status: AnswerStatus = .answered) throws -> AnswerReading {
            let t = try done.tracker(name), all = done.entries(t), kind = F.cardKind(t)
            let mine = us.occurrenceEntries(occ, tracker: t, entries: all)
            let previous = kind == .workout ? F.lastSessionBefore(all, date: TODAY, exclude: mine.map(\.rkey)) : nil
            return us.answerReading(t, kind: kind, answer: AnswerInput(status: status, entries: mine, allEntries: all, previous: previous,
                                                                       date: TODAY, today: TODAY))
        }
        #expect(try read("Water") == Self.read("8 of 8", "8 of 8", "goal reached"))
        #expect(try read("Stretch") == Self.read("done", "Done"))
        #expect(try read("Mood") == Self.read("Good", "Good"))
        #expect(try read("Run") == Self.read("5.9 km", "5.9 km", "20.0 of 20 this week"))
        #expect(try read("Strength") == Self.read("same as Thursday", "Same as Thursday"))
        #expect(try read("Run", .skipped) == Self.read("no run today", "No run today"))
        #expect(try read("Garden log", .later).value == "Later")
        let (lifts, ran) = try (done.tracker("Strength"), done.tracker("Run"))
        #expect(us.occurrenceEntries(occ, tracker: lifts, entries: done.entries(lifts)).count == 2)
        #expect(us.occurrenceEntries(occ, tracker: ran, entries: done.entries(ran)).map { $0.value["date"] } == [.string(TODAY)])
        #expect(us.occurrenceEntries(nil, tracker: lifts, entries: done.entries(lifts)).isEmpty)
    }

    @Test func moreAnswers() {
        func read(_ t: TrackerRef, _ entries: [EntryRef], _ status: AnswerStatus = .answered) -> AnswerReading {
            us.answerReading(t, kind: F.cardKind(t), answer: AnswerInput(status: status, entries: entries, date: TODAY, today: TODAY))
        }
        #expect(read(water, [B.entry(water, TODAY, 8)]) == Self.read("8 of 8", "8 of 8", "goal reached"))
        #expect(read(mood, [B.entry(mood, TODAY, 4)]) == Self.read("Good", "Good"))
        #expect(read(mood, [], .skipped) == Self.read("not today", "Not today"))
        #expect(read(stretch, [B.entry(stretch, TODAY, 0)]) == Self.read("not today", "Not today"))
        let note = Self.entry("n", ["date": .string(TODAY), "value": 1, "note": "Staked tomatoes along the south fence before the rain"])
        #expect(read(garden, [note]) == Self.read("noted", "Staked tomatoes along the s…"))
        var fiction = B.entry(reading, TODAY, 1500)
        fiction.value["choice"] = "Fiction"
        #expect(read(reading, [fiction, B.entry(reading, TODAY, 3960)]) == Self.read("1h 31m", "1h 31m"))
    }

    // MARK: The summary's words (2.2.11)

    @Test func theSummaryLine() {
        #expect(F.summaryLine(answered: 5, later: 1) == "Five answered, one for later. Tap any to change it.")
        #expect(F.summaryLine(answered: 2, open: 4) == "Two answered, four still to ask. Tap any to change it.")
        #expect(F.summaryLine(answered: 4, skipped: 1, later: 1)
            == "Four answered, one said no to, one for later. Tap any to change it.")
        #expect(F.summaryLine() == "Nothing answered yet.")
        #expect(F.summaryLine(answered: 5, later: 1, desktop: true) == "Five answered, one for later. Choose any to change it.")
        #expect(F.numberWord(10) == "ten" && F.numberWord(12) == "12")
    }

    @Test func challenges() {
        #expect(gb.challengePeriodWords(start: "2026-10-01T12:00:00.000Z", end: "2026-10-31T12:00:00.000Z") == "in October")
        #expect(us.challengePeriodWords(start: "2026-10-20", end: "2026-11-20") == "so far")
        #expect(us.challengePeriodWords(start: nil, end: nil) == "so far")
        #expect(F.raceRank([(1, false), (2, true), (3, false)]) == 2)
        #expect(F.raceRank([(1, true)]) == nil && F.raceRank([]) == nil && F.raceRank([(1, false), (2, false)]) == nil)
        #expect(F.raceRank([(1, false), (1, true)]) == 1)
        #expect(F.raceTitle("Autumn kilometres", rank: 2) == "Now 2nd in Autumn kilometres")
        #expect(F.raceTitle("Autumn kilometres", rank: nil) == "Autumn kilometres")
        #expect(F.raceTitle("", rank: 11) == "Now 11th in A challenge")
    }

    @Test func laterAndTheStreak() throws {
        func scheduled(_ schedule: JSONObject) -> CheckinDef { B.checkin("c", schedule) }
        let evening = try a.checkin("evening")
        #expect(F.laterWords(evening) == "Later, open till noon")
        #expect(F.laterWords(scheduled(["kind": "anytime"])) == "Later, open today")
        #expect(F.laterWords(scheduled(["kind": "count", "count": 2, "period": "week"])) == "Later, open this week")
        #expect(F.laterWords(scheduled(["kind": "random", "count": 3])) == "Later, open today")

        let done = try CheckinFlowAccount("evening:done")
        func streak(_ account: CheckinFlowAccount) throws -> StreakResult {
            try B.model.streak(account.checkin("evening"), records: account.records, now: NOW,
                               opts: CheckinOptions(device: account.device["evening"]))
        }
        let tonight = try streak(done)
        #expect(tonight.length == 24)
        #expect(try streak(a).length == 23)
        let rest = "One rest day a week is fine."
        #expect(F.streakWords(evening, tonight) == StreakWordsResult(value: "24 days", rule: "Days you checked in. \(rest)"))
        func words(_ schedule: JSONObject, _ length: Int, _ unit: SchedulePeriod) -> [String]? {
            var r = tonight
            (r.length, r.unit) = (length, unit)
            return F.streakWords(scheduled(schedule), r).map { [$0.value, $0.rule] }
        }
        #expect(words(["kind": "count", "count": 2, "period": "week"], 6, .week) == ["6 weeks", "Weeks you checked in twice."])
        #expect(words(["kind": "anytime"], 1, .day) == ["1 day", "Days you checked in."])
        #expect(words(["kind": "times", "count": 1], 0, .day) == nil)
        #expect(words(["kind": "count", "count": 3, "period": "day"], 2, .day) == ["2 days", "Days you checked in 3 times. \(rest)"])
        #expect(words(["kind": "count", "count": 3, "period": "week"], 1, .week) == ["1 week", "Weeks you checked in 3 times."])
    }

    // MARK: Who can see the answers (2.2.11, P8.3)

    @Test func privacy() {
        func says(_ ts: TrackerRef...) -> [String]? { F.privacySentence(ts).map { [$0.kind, $0.text] } }
        #expect(says(water, stretch, mood, run, strength) == ["public", "Mood is off your profile. The rest is public."])
        #expect(says(water, stretch) == ["public", "Your answers are public."])
        #expect(says(mood) == ["off-profile", "Mood is off your profile."])
        let off = Self.with(weight, ["visibility": "unlisted"])
        #expect(says(mood, off, run) == ["public", "Mood and Weight are off your profile. The rest is public."])
        #expect(F.privacySentence([]) == nil)
        #expect(says(mood, off, mood, off, run) == ["public", "Four of these are off your profile. The rest is public."])
    }

    /// A form's own columns are named, so "The rest is public" stays true.
    @Test func columnPrivacy() {
        let distance: JSONValue = ["key": "distance", "label": "Distance", "type": "number"]
        let hr: JSONValue = ["key": "hr", "label": "Heart rate", "type": "number", "visibility": "private"]
        let calories: JSONValue = ["key": "calories", "label": "Calories", "type": "number", "visibility": "unlisted"]
        func ride(_ fields: [JSONValue], _ visibility: String = "public") -> TrackerRef {
            Self.made("dataset", ["name": "Ride", "visibility": .string(visibility), "fields": .array(fields)])
        }
        func says(_ ts: TrackerRef...) -> [String]? { F.privacySentence(ts).map { [$0.kind, $0.text] } }
        let all = [distance, hr, calories], NE = SpaceCopy.notEncrypted
        let kept = "Ride’s Heart rate is kept in your private space."
        #expect(says(ride(all)) == ["public", "Ride’s Calories is off your profile, and \(kept) The rest is public. \(NE)"])
        #expect(says(mood, water, ride(all))
            == ["public", "Mood and Ride’s Calories are off your profile, and \(kept) The rest is public. \(NE)"])
        #expect(says(water, ride([distance, hr])) == ["public", "\(kept) The rest is public. \(NE)"])
        #expect(says(mood, ride(all, "unlisted")) == ["off-profile", "Your answers are off your profile, and \(kept) \(NE)"])
        #expect(says(ride(all, "unlisted")) == ["off-profile", "Ride is off your profile, and \(kept) \(NE)"])
        let shown: JSONValue = ["key": "distance", "label": "Distance", "type": "number", "visibility": "public"]
        #expect(says(water, ride([shown])) == ["public", "Your answers are public."])
        let four = ["a", "b", "c", "d"].map { k -> JSONValue in
            ["key": .string(k), "label": .string(k.uppercased()), "type": "number", "visibility": "private"]
        }
        #expect(says(water, ride(four)) == ["public", "Four columns are kept in your private space. The rest is public. \(NE)"])
        #expect(says(water, ride([distance, calories])) == ["public", "Ride’s Calories is off your profile. The rest is public."])
    }
}
