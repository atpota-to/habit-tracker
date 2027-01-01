// CheckinFlowEngine: `src/hooks/useCheckinFlow.js` (docs/ios/port/
// 11-screens-home-checkin.md §4.7, §5). The engine was also run beside the
// web's own hook, under React, on 2,550 random check-ins (62,000 steps), and
// every step's store calls, state and carried undo were the same.
//
// Sunday 18 October 2026, 20:20 in London, the Evening check-in at 20:00. The
// store is `CheckinFlowFakeStore`.

import Foundation
import Testing
@testable import TrackerKit

@MainActor @Suite struct CheckinFlowEngineTests {
    typealias B = CheckinBench
    typealias Engine = CheckinFlowEngine

    static let evening = "evening-2026-10-18-1"

    // MARK: The account

    static func tracker(_ rkey: String, _ substrate: String, _ value: JSONObject) -> TrackerRef {
        let collection = "app.ethogram.\(substrate)"
        return TrackerRef(uri: "at://did:plc:me/\(collection)/\(rkey)", rkey: rkey, collection: collection, value: value)
    }

    static func field(_ key: String, _ type: String, _ more: JSONObject = [:]) -> JSONValue {
        .object(["key": .string(key), "type": .string(type), "label": .string(key.capitalized)].merging(more) { $1 })
    }

    let mood = tracker("mood", "number", ["name": "Mood", "inputMethod": "rating", "scale": 0])
    let stretch = tracker("stretch", "number", ["name": "Stretch", "inputMethod": "toggle", "scale": 0])
    let water = tracker("water", "number", ["name": "Water", "inputMethod": "counter", "unit": "glasses", "scale": 0])
    let run = tracker("run", "number", ["name": "Run", "inputMethod": "value", "unit": "km", "scale": 1])
    let walk = tracker("walk", "number", ["name": "Walk", "inputMethod": "value", "dimension": "distance", "unit": "m", "scale": 3])
    let garden = tracker("garden", "list", ["name": "Garden log", "inputMethod": "note"])
    let film = tracker("film", "list", ["name": "Films", "inputMethod": "choice", "vocabulary": ["Good", "Bad"]])
    let lifts = tracker("lifts", "dataset", ["name": "Strength", "fields": [
        field("exercise", "text"), field("reps", "number", ["scale": 0]), field("hr", "number", ["scale": 0, "visibility": "private"]),
    ]])
    let running = tracker("running", "dataset", ["name": "Running", "entryMode": "workout", "sport": "run", "fields": [
        field("distance", "number", ["dimension": "distance", "unit": "m", "scale": 3]), field("moving", "duration", ["unit": "s"]),
    ]])
    let reading = tracker("reading", "time", ["name": "Reading", "categories": ["Fiction", "Work"]])
    let piano = tracker("piano", "time", ["name": "Piano"])
    let chess = tracker("chess", "game", ["name": "Chess", "format": "versus"])
    let reno = tracker("reno", "project", ["name": "Kitchen reno", "milestones": [["id": "a", "title": "Demo", "done": false], ["id": "b", "title": "Tiles", "done": false]]])

    /// An account whose Evening asks `trackers`, with the check-in open.
    func store(_ trackers: [TrackerRef], schedule: JSONValue = ["kind": "times", "count": 1], system: UnitSystem = .metric,
               open: Bool = true, _ set: (CheckinFlowFakeStore) -> Void = { _ in }) -> CheckinFlowFakeStore {
        let s = CheckinFlowFakeStore(flow: CheckinFlowTests.flow(system: system, did: CheckinFlowFakeStore.did), now: B.NOW)
        s.trackers = trackers
        s.checkins = Self.setup(trackers, schedule)
        s.device = ["evening": CheckinDevice(times: ["20:00"])]
        set(s)
        if open { s.open() }
        return s
    }

    static func setup(_ trackers: [TrackerRef], _ schedule: JSONValue, more: JSONObject = [:], _ value: JSONObject = [:]) -> CheckinsValue {
        let evening: JSONObject = ["id": "evening", "name": "Evening", "trackers": .array(trackers.map { .string($0.uri) }), "schedule": schedule]
        return CheckinsValue(raw: ["checkins": [.object(evening.merging(more) { $1 })]].merging(value) { $1 })
    }

    static func entry(_ rkey: String, _ t: TrackerRef, _ value: JSONObject) -> EntryRef {
        EntryRef(uri: CheckinFlowFakeStore.entryUri(rkey), rkey: rkey, collection: "app.ethogram.entry",
                 value: ["tracker": .string(t.uri), "date": "2026-10-18", "createdAt": "2026-10-18T19:10:00.000Z"].merging(value) { $1 })
    }

    static func occurrence(_ n: Int = 1, date: String = "2026-10-18", answered: [TrackerRef] = [], skipped: [TrackerRef] = [],
                           entries: [String] = [], more: JSONObject = [:]) -> (String, JSONObject) {
        ("evening-\(date)-\(n)", [
            "checkin": "evening", "date": .string(date), "n": .int(n), "answered": .array(answered.map { .string($0.uri) }),
            "skipped": .array(skipped.map { .string($0.uri) }), "entries": .array(entries.map { .string(CheckinFlowFakeStore.entryUri($0)) }),
            "startedAt": .string("\(date)T19:00:00.000Z"), "createdAt": .string("\(date)T19:00:00.000Z"),
        ].merging(more) { $1 })
    }

    static func fields(_ pairs: KeyValuePairs<String, JSONValue>) -> [JSONObject] {
        pairs.map { key, value in ["key": .string(key), value.stringValue == nil ? "value" : "text": value] }
    }
}

// MARK: - Reading what happened

@MainActor extension CheckinFlowFakeStore {
    /// The names of the calls since the last look, and an empty list after.
    func took() -> [String] {
        defer { calls = [] }
        return calls.compactMap { $0.arrayValue?.first?.stringValue }
    }

    var card: String? { engine.current?.tracker.rkey }
    var order: [String] { engine.sequence.map { "\($0.tracker.rkey) \($0.status.rawValue)" } }
    func item(_ t: TrackerRef) -> SequenceItem { engine.sequence.first { $0.uri == t.uri }! }
    func answer(_ answer: CheckinFlowEngine.Answer) { send(.answer(engine.current!, answer)) }
    func value(_ t: TrackerRef) -> JSONValue? { entries(t.uri).last?.value["value"] }
    func listed(_ rkey: String, _ key: String) -> [String] {
        (record(rkey)?.value[key]?.arrayValue ?? []).compactMap(\.stringValue).map { String($0.split(separator: "/").last!) }
    }
}

// MARK: - Opening

@MainActor extension CheckinFlowEngineTests {
    @Test("The next occurrence is started once and its first card is up")
    func start() {
        let s = store([mood, stretch])
        #expect(s.engine.phase == .ready)
        #expect(s.engine.rkey == Self.evening)
        #expect(s.engine.date == B.TODAY)
        #expect(s.engine.today == B.TODAY)
        #expect(s.took() == ["startOccurrence"])
        #expect(s.order == ["mood ask", "stretch ask"])
        #expect(s.card == "mood")
        #expect(s.engine.index == 0)
        #expect(s.engine.nextAsk?.uri == stretch.uri)
        #expect(s.engine.progress == Engine.Progress(total: 2, current: 1, done: [false, false]))
        #expect(!s.engine.canBack)
        #expect(!s.engine.reviewing)
        #expect(s.engine.enter == nil)
        #expect(s.engine.strip == nil)
        s.send(.update)
        #expect(s.took().isEmpty)
    }

    @Test("Online, it waits for this session's first load; offline or after 8 s it doesn't")
    func waits() {
        let s = store([mood], open: false) { $0.settledAt = nil }
        s.open()
        #expect(s.engine.phase == .loading)
        #expect(s.took().isEmpty)
        s.settledAt = s.now
        s.send(.update)
        #expect(s.engine.phase == .ready)

        #expect(store([mood]) { ($0.settledAt, $0.online) = (nil, false) }.engine.phase == .ready)

        let hung = store([mood]) { $0.settledAt = nil }
        #expect(hung.engine.phase == .loading)
        hung.waited = true
        hung.send(.update)
        #expect(hung.engine.phase == .ready)
        #expect(CheckinFlowEngine.loadWait == .seconds(8))
    }

    @Test("A first load that failed says so; Try again loads, and the load that lands opens it")
    func unloaded() {
        let s = store([mood]) { ($0.status, $0.settledAt) = (.error, nil) }
        #expect(s.engine.phase == .unloaded)
        s.send(.retry)
        #expect(s.took() == ["refresh"])
        #expect(s.engine.phase == .unloaded)
        (s.status, s.settledAt) = (.ready, s.now)
        s.send(.update)
        #expect(s.engine.phase == .ready)
    }

    @Test("Missing only when the check-ins record was read; unread opens once it is")
    func missing() {
        #expect(store([mood]) { $0.checkins = Self.setup([], [:], more: ["id": "morning"]) }.engine.phase == .missing)

        let s = store([mood]) { ($0.checkins, $0.checkinsKnown) = (nil, false) }
        #expect(s.engine.phase == .unread)
        s.send(.retry)
        #expect(s.took() == ["refresh"])
        s.checkins = Self.setup([mood], ["kind": "times", "count": 1])
        s.send(.update)
        #expect(s.engine.phase == .ready)
    }

    @Test("Missing and empty look again when a load lands")
    func looksAgain() {
        let archived = CheckinFlowTests.with(mood, ["archivedAt": "2026-10-01T09:00:00.000Z"])
        let s = store([archived])
        #expect(s.engine.phase == .empty)
        #expect(s.took().isEmpty)
        s.trackers = [mood]
        s.send(.update)
        #expect(s.engine.phase == .empty)
        s.settledAt = s.now.addingTimeInterval(5)
        s.send(.update)
        #expect(s.engine.phase == .ready)
    }

    @Test("Nothing to ask says when it asks next, or that it is paused, or all logged")
    func nothing() throws {
        let early = store([mood]) { $0.now = B.at(B.TODAY, "12:00") }
        #expect(early.engine.phase == .ready)

        let paused = store([mood]) { $0.checkins = Self.setup([mood], ["kind": "times", "count": 1], more: ["paused": true]) }
        #expect(paused.engine.phase == .nothing)
        #expect(paused.engine.nothing == Engine.Nothing(paused: true))

        let refused = store([mood], open: false) { $0.refuse = [0] }
        refused.open()
        #expect(refused.engine.phase == .nothing)
        #expect(refused.engine.nothing == Engine.Nothing())

        let logged = store([chess], schedule: ["kind": "anytime"]) {
            $0.putEntry(chess.uri, Self.entry("g1", chess, ["startedAt": "2026-10-18T15:00:00.000Z", "rounds": []]))
        }
        #expect(logged.engine.phase == .nothing)
        #expect(logged.engine.nothing?.logged == true)
        #expect(logged.took().isEmpty)
    }

    @Test("Under way it is resumed, done it is the summary")
    func resume() {
        let s = store([mood, stretch], open: false)
        let (rkey, value) = Self.occurrence(answered: [mood])
        s.putRecord(rkey, value)
        s.putEntry(mood.uri, Self.entry("d1", mood, ["value": 4]))
        s.open()
        #expect(s.took().isEmpty)
        #expect(s.order == ["mood answered", "stretch ask"])
        #expect(s.card == "stretch")
        #expect(s.engine.progress == Engine.Progress(total: 2, current: 2, done: [true, false]))

        s.putRecord(rkey, value.merging(["answered": .array([.string(mood.uri), .string(stretch.uri)]), "finishedAt": "2026-10-18T19:15:00.000Z"]) { $1 })
        s.open()
        #expect(s.took() == ["summary"])
        #expect(s.done?.rkey == rkey)
    }

    @Test("Last night's, let go on this device, reads as finished")
    func letGo() {
        let (rkey, value) = Self.occurrence(answered: [mood])
        func morning(_ letGo: Set<String>) -> CheckinFlowFakeStore {
            store([mood, stretch]) {
                $0.now = B.MON_AM
                $0.letGo = letGo
                $0.putRecord(rkey, value)
            }
        }
        #expect(morning([]).engine.rkey == rkey)
        #expect(morning([]).engine.date == B.TODAY)
        #expect(morning([]).engine.today == B.MONDAY)
        #expect(morning(["evening|2026-10-18|1"]).engine.rkey == "evening-2026-10-19-1")
    }

    @Test("An occurrence named is opened, whatever it says; one that isn't there finds the right one")
    func named() {
        let s = store([mood], open: false)
        let (rkey, value) = Self.occurrence(date: "2026-10-14", answered: [mood], more: ["finishedAt": "2026-10-14T19:10:00.000Z"])
        s.putRecord(rkey, value)
        s.open(CheckinStart(rkey: rkey, card: mood.uri, fromSummary: true))
        #expect(s.engine.rkey == rkey)
        #expect(s.card == "mood")
        #expect(s.engine.reviewing)
        #expect(s.took().isEmpty)
        s.open(CheckinStart(rkey: "evening-2026-01-01-1"))
        #expect(s.engine.rkey == Self.evening)
    }

    @Test("Turned down by the server it is lost, and Try again opens it afresh")
    func lost() {
        let s = store([mood])
        s.records = []
        s.status = .loading
        s.send(.update)
        #expect(s.engine.phase == .ready)
        s.status = .ready
        s.send(.update)
        #expect(s.engine.phase == .lost)
        #expect(s.engine.rkey == nil)
        _ = s.took()
        s.send(.update)
        #expect(s.took().isEmpty)
        s.send(.retry)
        #expect(s.took() == ["startOccurrence"])
        #expect(s.engine.phase == .ready)
    }
}

// MARK: - Answering

@MainActor extension CheckinFlowEngineTests {
    @Test("A number is the day's total: logged once, then rewritten, never added")
    func numbers() {
        let s = store([mood, water, stretch])
        _ = s.took()
        s.answer(.number(4))
        #expect(s.calls == [
            ["logNumber", .string(mood.uri), 4, "2026-10-18", .null],
            ["answerOccurrence", .string(Self.evening), .string(mood.uri), .null],
        ])
        #expect(s.engine.strip?.text == "Mood: 4")
        #expect(s.engine.strip?.undoable == true)
        #expect(s.engine.strip?.noteItem?.uri == mood.uri)
        #expect(s.engine.enter == .forward)
        #expect(s.card == "water")

        s.send(.back)
        #expect(s.card == "mood")
        #expect(s.engine.enter == .back)
        #expect(s.engine.reviewing)
        s.calls = []
        s.answer(.number(2))
        // Answered already: only the day is rewritten.
        #expect(s.calls == [["editDay", .string(mood.uri), "2026-10-18", 2, .null]])
        #expect(s.value(mood) == 2)
        #expect(s.card == "water")

        s.answer(.number(0))
        #expect(s.value(water) == 0)
        s.answer(.number(1))
        #expect(s.value(stretch) == 1)
    }

    @Test("An amount of 0 is refused: the no is the real no")
    func amounts() {
        let s = store([run, mood])
        _ = s.took()
        s.answer(.number(0))
        s.answer(.number(-1))
        s.answer(.number(.nan))
        #expect(s.took().isEmpty)
        #expect(s.card == "run")
        s.answer(.number(5.9))
        #expect(s.value(run) == 59)
        #expect(s.engine.strip?.text == "Run: 5.9 km")
    }

    @Test("A measured amount is typed in the reader's unit; a figure the card offered is written as it is")
    func measured() {
        let typed = store([walk, mood], system: .imperial)
        typed.answer(.number(3.67))
        #expect(typed.value(walk) == 5_906_292)
        let offered = store([walk, mood], system: .imperial)
        offered.answer(.number(3.67, stored: 5_906_000))
        #expect(offered.value(walk) == 5_906_000)
        #expect(offered.engine.strip?.text == "Walk: 3.67 mi")
        // The day's own value, saved as it read, keeps its integer.
        offered.send(.back)
        offered.answer(.number(3.67))
        #expect(offered.value(walk) == 5_906_000)
    }

    @Test("A note, a choice and a step")
    func otherKinds() {
        let s = store([garden, film, reno, mood])
        s.answer(.note("Staked tomatoes"))
        #expect(s.listed(Self.evening, "entries") == ["m1"])
        #expect(s.entries(garden.uri).first?.value["note"] == "Staked tomatoes")
        s.send(.saveNote(s.item(film), "  Twice  "))
        s.calls = []
        s.answer(.choice("Good"))
        #expect(s.calls.first == ["addListEntry", .string(film.uri), "Twice", "Good", "2026-10-18"])
        s.calls = []
        s.answer(.step(""))
        #expect(s.took().isEmpty)
        s.answer(.step("a"))
        #expect(s.took() == ["toggleMilestone", "answerOccurrence"])
        #expect(s.engine.strip?.text == "Kitchen reno: a step done")
        // Edited in place.
        s.send(.show(garden.uri))
        s.answer(.note("Watered"))
        #expect(s.took() == ["editListEntry"])
        #expect(s.listed(Self.evening, "entries") == ["m1", "m2"])
    }

    @Test("A write the store refuses leaves the card up")
    func refused() {
        let s = store([mood, garden])
        _ = s.took()
        (s.asked, s.refuse) = (0, [0])
        s.answer(.number(4))
        #expect(s.took() == ["logNumber"])
        #expect(s.card == "mood")
        #expect(s.engine.last == nil)
        #expect(!s.engine.busy)
    }

    @Test("An answer of another kind than the card's writes nothing")
    func wrongKind() {
        let s = store([mood])
        _ = s.took()
        s.answer(.note("Good"))
        s.answer(.rows([Self.fields(["reps": 5])]))
        s.answer(.stopClock)
        #expect(s.took().isEmpty)
        #expect(s.card == "mood")
    }

    @Test("A form writes a row at a time, the note on the first, each listed on the occurrence")
    func rows() {
        let s = store([lifts, mood])
        s.send(.saveNote(s.item(lifts), "Heavy"))
        _ = s.took()
        s.answer(.rows([[], []]))
        #expect(s.took().isEmpty)
        let squat = Self.fields(["exercise": "Squat", "reps": 5]), bench = Self.fields(["exercise": "Bench", "reps": 8])
        s.answer(.rows([squat, [], bench]))
        #expect(s.took() == ["addRow", "addRow", "answerOccurrence", "answerOccurrence"])
        #expect(s.entries(lifts.uri).map { $0.value["note"] } == ["Heavy", nil])
        #expect(s.listed(Self.evening, "entries") == ["m1", "m2"])
        #expect(s.engine.pendingNotes.isEmpty)

        // One changed, one gone, one new.
        s.send(.back)
        s.answer(.rows([Self.fields(["exercise": "Squat", "reps": 6])]))
        #expect(s.took() == ["editRow", "deleteRow"])
        s.send(.back)
        s.answer(.rows([Self.fields(["exercise": "Squat", "reps": 6]), bench]))
        #expect(s.took() == ["addRow", "answerOccurrence"])
        s.send(.undo)
        #expect(s.entries(lifts.uri).count == 1)
    }

    @Test("A row refused is left out; all of them refused leaves the card up")
    func rowsRefused() {
        let s = store([lifts, mood])
        let row = Self.fields(["reps": 5])
        (s.asked, s.refuse) = (0, [0, 1])
        s.answer(.rows([row, row]))
        #expect(s.card == "lifts")
        (s.asked, s.refuse) = (0, [0])
        s.answer(.rows([row, row]))
        #expect(s.listed(Self.evening, "entries") == ["m1"])
        #expect(s.card == "mood")
    }

    @Test("Where a private column can't be written, its values ride once, so the store says so once")
    func locked() {
        let s = store([lifts, mood]) { $0.partSpace = false }
        func row(_ reps: JSONValue) -> [JSONObject] { Self.fields(["reps": reps, "hr": 140]) }
        s.answer(.rows([row(5), row(6), row(7)]))
        let keys = s.entries(lifts.uri).map { ($0.value["fields"]?.arrayValue ?? []).compactMap { $0.objectValue?["key"]?.stringValue } }
        #expect(keys == [["reps", "hr"], ["reps"], ["reps"]])

        let kept = store([lifts, mood])
        kept.answer(.rows([row(5), row(6)]))
        #expect(kept.entries(lifts.uri).allSatisfy { $0.value["fields"]?.arrayValue?.count == 2 })
    }
}

// MARK: - Time

@MainActor extension CheckinFlowEngineTests {
    @Test("A length ends now today; an edit moves its end and lets the others go")
    func length() {
        let s = store([reading, mood])
        _ = s.took()
        s.answer(.time(seconds: 0.4))
        #expect(s.took().isEmpty)
        s.answer(.time(seconds: 2700, category: "Fiction"))
        #expect(s.calls.first == ["addTimeEntry", .string(reading.uri), "2026-10-18T18:35:00.000Z", "2026-10-18T19:20:00.000Z", 2700, "Fiction", .null])
        #expect(s.engine.strip?.text == "Reading: 45m")

        // The answer lists a second session.
        s.putEntry(reading.uri, Self.entry("x1", reading, ["value": 600, "startedAt": "2026-10-18T10:00:00.000Z", "endedAt": "2026-10-18T10:10:00.000Z"]))
        var value = s.record(Self.evening)!.value
        value["entries"] = .array(["m1", "x1"].map { .string(CheckinFlowFakeStore.entryUri($0)) })
        s.putRecord(Self.evening, value)
        s.send(.back)
        s.calls = []
        s.answer(.time(seconds: 3600))
        #expect(s.took() == ["editTimeEntry", "deleteTimeEntry"])
        #expect(s.entries(reading.uri).map { $0.value["value"] } == [3600])
        #expect(s.entries(reading.uri).first?.value["choice"] == "Fiction")
        s.send(.undo)
        #expect(s.entries(reading.uri).map { $0.value["value"] } == [2700, 600])
    }

    @Test("A clock started on a card answers it, and its session is linked wherever it stops")
    func clock() {
        let s = store([reading, mood])
        _ = s.took()
        s.answer(.startClock(category: "Work"))
        #expect(s.took() == ["startClock", "answerOccurrence"])
        #expect(s.running?.category == "Work")
        #expect(s.engine.strip?.text == "Reading: clock started")
        #expect(s.order == ["reading answered", "mood ask"])
        s.now += 1800
        s.endClock()
        s.send(.update)
        #expect(s.calls == [["answerOccurrence", .string(Self.evening), .string(reading.uri), "m1"]])
        #expect(s.listed(Self.evening, "entries") == ["m1"])
        #expect(s.engine.strip?.text == "Reading: 30m")
        s.calls = []
        s.send(.update)
        #expect(s.took().isEmpty)
    }

    @Test("Stopping the card's clock answers it, with nothing to undo; another day's clock is not this card's")
    func stops() {
        let s = store([reading, mood]) { $0.running = RunningClock(trackerUri: reading.uri, startedAt: "2026-10-18T18:50:00.000Z") }
        s.answer(.stopClock)
        #expect(s.engine.strip?.text == "Reading: 30m")
        #expect(s.engine.strip?.undoable == false)
        #expect(s.running == nil)
        _ = s.took()
        s.send(.undo)
        #expect(s.took().isEmpty)

        let old = store([reading, mood]) { $0.running = RunningClock(trackerUri: reading.uri, startedAt: "2026-10-17T18:50:00.000Z") }
        _ = old.took()
        old.answer(.stopClock)
        #expect(old.took().isEmpty)
    }

    @Test("A clock can't start on last night's card")
    func startsToday() {
        let s = store([reading, mood], open: false) { $0.now = B.MON_AM }
        let (rkey, value) = Self.occurrence(answered: [mood])
        s.putRecord(rkey, value)
        s.open()
        #expect(s.card == "reading")
        s.answer(.startClock())
        #expect(s.took().isEmpty)
        // A length there ends when the check-in was started that night.
        s.answer(.time(seconds: 600))
        #expect(s.entries(reading.uri).first?.value["endedAt"] == "2026-10-18T19:00:00.000Z")
    }

    @Test("Undoing a start puts back the clock it stopped, and takes that session out")
    func undoStart() {
        let was = RunningClock(trackerUri: piano.uri, startedAt: "2026-10-18T18:50:00.000Z", note: "Scales")
        let s = store([reading, piano, mood]) { $0.running = was }
        s.answer(.startClock())
        #expect(s.engine.last?.plan.stopped == UndoPlan.StoppedClock(running: was, rkey: "m1"))
        #expect(s.entries(piano.uri).count == 1)
        _ = s.took()
        s.send(.undo)
        #expect(s.took() == ["unanswerOccurrence", "cancelClock", "deleteTimeEntry", "restoreClock"])
        #expect(s.running == was)
        #expect(s.entries(piano.uri).isEmpty)
        #expect(s.card == "reading")
    }
}

// MARK: - The no, Later and Undo

@MainActor extension CheckinFlowEngineTests {
    @Test("A no is a skip, never an entry; on an answered card its entry goes first")
    func skip() {
        let s = store([run, garden, mood])
        _ = s.took()
        s.send(.skip(s.item(run)))
        #expect(s.calls == [["skipOccurrence", .string(Self.evening), .string(run.uri)]])
        #expect(s.engine.strip?.text == "Run: no run today")
        #expect(s.engine.strip?.noteItem == nil)
        s.answer(.note("Staked tomatoes"))
        s.send(.back)
        _ = s.took()
        s.send(.skip(s.item(garden)))
        #expect(s.took() == ["deleteListEntry", "skipOccurrence"])
        #expect(s.entries(garden.uri).isEmpty)
        #expect(s.order == ["run skipped", "garden skipped", "mood ask"])
        s.send(.undo)
        #expect(s.took() == ["unanswerOccurrence", "restoreEntry", "answerOccurrence"])
        #expect(s.listed(Self.evening, "entries") == ["m1"])
        #expect(s.card == "garden")
        #expect(s.engine.strip == nil)
    }

    @Test("A card logged outside the check-in has no real no")
    func skipLogged() {
        let s = store([mood, run, stretch]) { $0.putEntry(mood.uri, Self.entry("d1", mood, ["value": 4])) }
        #expect(s.order == ["mood logged", "run ask", "stretch ask"])
        #expect(s.card == "run")
        s.send(.back)
        #expect(s.card == "mood")
        _ = s.took()
        s.send(.skip(s.item(mood)))
        #expect(s.took().isEmpty)
        // Its answer rewrites the day, and Undo puts the day back.
        s.answer(.number(2))
        #expect(s.took() == ["editDay", "answerOccurrence"])
        s.send(.undo)
        #expect(s.took() == ["unanswerOccurrence", "clearDay", "restoreEntry"])
        #expect(s.value(mood) == 4)
    }

    @Test("Later moves a card to the end, on this device only, and Undo brings it back")
    func later() {
        let s = store([mood, run, stretch])
        _ = s.took()
        s.send(.later(s.item(mood)))
        #expect(s.calls == [["setLater", "evening", "2026-10-18", .string(mood.uri), true]])
        #expect(s.order == ["run ask", "stretch ask", "mood ask"])
        #expect(s.card == "run")
        #expect(s.engine.strip?.text == "Mood: saved for later")
        #expect(s.engine.strip?.noteItem == nil)
        s.send(.undo)
        #expect(s.card == "mood")
        #expect(s.order == ["mood ask", "run ask", "stretch ask"])
        #expect(s.later["evening|2026-10-18"] == [])
    }

    @Test("With only Later cards left it is finished; opened again, it carries on with those")
    func laterFinishes() {
        let s = store([mood, run])
        s.send(.later(s.item(mood)))
        s.answer(.number(5))
        #expect(s.took().suffix(2) == ["finishOccurrence", "done"])
        #expect(s.engine.current == nil)
        s.open(CheckinStart(rkey: Self.evening))
        #expect(s.took().isEmpty)
        #expect(s.card == "mood")
        // Finished already, nothing is "the last answer".
        #expect(s.engine.strip == nil)
    }

    @Test("Undo puts a number's day back as it was before")
    func undoNumber() {
        let s = store([mood, run], open: false)
        s.open()
        s.answer(.number(4))
        s.send(.back)
        s.answer(.number(2))
        _ = s.took()
        s.send(.undo)
        #expect(s.took() == ["unanswerOccurrence", "clearDay", "restoreEntry", "answerOccurrence"])
        #expect(s.value(mood) == 4)
        #expect(s.engine.last == nil)
        s.send(.undo)
        #expect(s.took().isEmpty)
    }

    @Test("A day another app wrote too: Undo leaves it its record, after an answer and after a no (D-59)")
    func undoKeepsAnotherAppsRecord() {
        func rkeys(_ s: CheckinFlowFakeStore) -> [String] { s.entries(mood.uri).map(\.rkey).sorted() }
        // Answered, then written by another app, then answered again over it.
        let s = store([mood, run])
        s.answer(.number(4))
        let theirs = Self.entry("z1", mood, ["value": 1])
        s.putEntry(mood.uri, theirs)
        s.send(.back)
        s.answer(.number(2))
        #expect(rkeys(s) == ["d-mood-2026-10-18"])
        s.calls = []
        s.send(.undo)
        #expect(s.calls.contains(["clearDay", .string(mood.uri), "2026-10-18", true]), "only what the answer wrote")
        #expect(rkeys(s) == ["d-mood-2026-10-18", "z1"] && s.value(mood) == 4)
        // A no takes the whole day, and its Undo brings the whole day back.
        s.answer(.number(3))
        s.send(.back)
        s.send(.skip(s.item(mood)))
        #expect(rkeys(s).isEmpty && s.order.first == "mood skipped")
        s.send(.undo)
        #expect(rkeys(s) == ["d-mood-2026-10-18", "z1"] && s.entries(mood.uri).contains(theirs))
    }

    @Test("Undo unticks a step")
    func undoStep() {
        let s = store([reno, mood])
        s.answer(.step("b"))
        _ = s.took()
        s.send(.undo)
        #expect(s.took() == ["unanswerOccurrence", "toggleMilestone"])
        #expect(s.trackers.first == reno)
    }

    @Test("Back, Next and any card of the queue")
    func moves() {
        let s = store([mood, run, stretch])
        s.send(.back)
        #expect(s.card == "mood")
        s.answer(.number(4))
        s.send(.skip(s.item(run)))
        #expect(s.engine.index == 2)
        #expect(s.engine.progress == Engine.Progress(total: 3, current: 3, done: [true, true, false]))
        s.send(.back)
        #expect(s.card == "run")
        s.send(.back)
        #expect(s.card == "mood")
        #expect(s.engine.nextAsk?.uri == stretch.uri)
        s.send(.next)
        #expect(s.card == "stretch")
        #expect(s.engine.enter == .forward)
        s.send(.show(run.uri))
        #expect(s.card == "run")
        #expect(s.engine.enter == .back)
    }
}

// MARK: - Notes

@MainActor extension CheckinFlowEngineTests {
    @Test("A note waits for its answer, then goes on the entry; empty, it is cleared")
    func notes() {
        let s = store([mood, garden, reading, run])
        _ = s.took()
        s.send(.saveNote(s.item(mood), " A long day "))
        #expect(s.took().isEmpty)
        #expect(s.engine.note(for: s.item(mood), s.reading()) == "A long day")
        s.answer(.number(4))
        #expect(s.entries(mood.uri).first?.value["note"] == "A long day")
        #expect(s.engine.pendingNotes.isEmpty)
        _ = s.took()
        s.send(.saveNote(s.engine.strip!.noteItem!, " Better "))
        #expect(s.calls == [["editDay", .string(mood.uri), "2026-10-18", 4, "Better"]])
        #expect(s.engine.note(for: s.item(mood), s.reading()) == "Better")
        s.send(.saveNote(s.item(mood), ""))
        #expect(s.entries(mood.uri).first?.value["note"] == nil)
    }

    @Test("A no drops the note that waited, and a running clock takes one")
    func moreNotes() {
        let s = store([mood, reading, run])
        s.send(.saveNote(s.item(mood), "Never sent"))
        s.send(.skip(s.item(mood)))
        #expect(s.engine.pendingNotes.isEmpty)
        s.answer(.startClock())
        _ = s.took()
        s.send(.saveNote(s.item(reading), "Chapter 4"))
        #expect(s.took() == ["setClockNote"])
        #expect(s.running?.note == "Chapter 4")
        #expect(s.engine.note(for: s.item(reading), s.reading()) == "Chapter 4")
    }
}

// MARK: - What happened elsewhere

@MainActor extension CheckinFlowEngineTests {
    static func imported(_ rkey: String, _ t: TrackerRef, at: String, _ more: JSONObject = [:]) -> EntryRef {
        entry(rkey, t, ["auto": true, "startedAt": .string(at), "createdAt": .string(at), "fields": [["key": "distance", "value": 5_000_000]]].merging(more) { $1 })
    }

    @Test("A workout imported that day answers its card, every one, oldest first; never an archive's")
    func imports() {
        let s = store([running, mood], open: false)
        s.putEntry(running.uri, Self.imported("r2", running, at: "2026-10-18T16:00:00.000Z"))
        s.putEntry(running.uri, Self.imported("r1", running, at: "2026-10-18T07:00:00.000Z"))
        s.putEntry(running.uri, Self.imported("old", running, at: "2026-10-18T06:00:00.000Z", ["backfill": true]))
        s.open()
        #expect(s.took() == ["startOccurrence", "answerOccurrence", "answerOccurrence"])
        #expect(s.listed(Self.evening, "entries") == ["r1", "r2"])
        #expect(s.order == ["running answered", "mood ask"])
        #expect(s.card == "mood")
        // Linked, not written here: there is nothing to undo.
        #expect(s.engine.strip == nil)
        s.open()
        #expect(s.engine.strip == nil)
        #expect(s.took().isEmpty)
    }

    @Test("One import answers one check-in; one logged by hand answers none")
    func importOnce() {
        let s = store([running, mood], open: false)
        s.putEntry(running.uri, Self.imported("r1", running, at: "2026-10-18T07:00:00.000Z"))
        s.putEntry(running.uri, Self.entry("hand", running, ["fields": [["key": "distance", "value": 3_000_000]]]))
        var other = Self.occurrence(entries: ["r1"]).1
        other["checkin"] = "morning"
        s.putRecord("morning-2026-10-18-1", other)
        s.open()
        #expect(s.card == "running")
        #expect(s.took() == ["startOccurrence"])
    }

    @Test("A plain form's rows are left to its card")
    func plainForm() {
        let s = store([lifts, mood]) { $0.putEntry(lifts.uri, Self.imported("r1", lifts, at: "2026-10-18T07:00:00.000Z")) }
        #expect(s.card == "lifts")
    }

    @Test("A game played on its page answers its card")
    func game() {
        let s = store([chess, mood])
        #expect(s.card == "chess")
        _ = s.took()
        s.putEntry(chess.uri, Self.entry("g1", chess, ["startedAt": "2026-10-18T19:15:00.000Z", "rounds": []]))
        s.send(.update)
        #expect(s.calls == [["answerOccurrence", .string(Self.evening), .string(chess.uri), "g1"]])
        #expect(s.card == "mood")
    }

    @Test("Resumed, the strip offers the newest answer written since it started")
    func seeded() {
        let s = store([mood, garden, water, run], open: false)
        s.putEntry(garden.uri, Self.entry("n1", garden, ["note": "Watered", "value": 1, "createdAt": "2026-10-18T19:12:00.000Z"]))
        s.putEntry(mood.uri, Self.entry("d1", mood, ["value": 4, "createdAt": "2026-10-18T19:11:00.000Z"]))
        s.putEntry(water.uri, Self.entry("d2", water, ["value": 6, "createdAt": "2026-10-18T09:00:00.000Z"]))
        let (rkey, value) = Self.occurrence(answered: [mood, garden, water], entries: ["n1"])
        s.putRecord(rkey, value)
        s.open()
        #expect(s.engine.strip?.text == "Garden log: noted")
        s.send(.undo)
        #expect(s.took() == ["unanswerOccurrence", "deleteListEntry"])
        #expect(s.card == "garden")

        // A count may have been logged before: no Undo.
        s.putEntry(water.uri, Self.entry("d2", water, ["value": 6, "createdAt": "2026-10-18T19:14:00.000Z"]))
        s.open()
        #expect(s.engine.strip?.text == "Water: 6 glasses")
        #expect(s.engine.strip?.undoable == false)
    }
}

// MARK: - Finishing

@MainActor extension CheckinFlowEngineTests {
    @Test("The last card finishes it and its undo rides to the summary, which opens it again")
    func finish() throws {
        let s = store([mood, garden])
        s.answer(.number(4))
        _ = s.took()
        s.answer(.note("Watered"))
        #expect(s.took() == ["addListEntry", "answerOccurrence", "finishOccurrence", "done"])
        let last = try #require(s.done?.last)
        #expect(s.done?.rkey == Self.evening)
        #expect(last.text == "Garden log: noted")
        #expect(last.name == "Garden log")
        #expect(last.reopen)

        s.open(CheckinStart(rkey: Self.evening, card: last.plan.uri, undo: last))
        #expect(s.took() == ["unanswerOccurrence", "deleteListEntry"])
        #expect(s.record(Self.evening)?.value["finishedAt"] == nil)
        #expect(s.card == "garden")
        #expect(s.order == ["mood answered", "garden ask"])
        #expect(s.engine.strip == nil)
        s.answer(.note("Again"))
        #expect(s.done?.last?.reopen == true)
    }

    @Test("A card reopened from the summary goes back there, passed or answered")
    func returns() throws {
        let s = store([mood, garden])
        s.answer(.number(4))
        s.answer(.note("Watered"))
        s.open(CheckinStart(rkey: Self.evening, card: mood.uri, fromSummary: true))
        #expect(s.card == "mood")
        #expect(s.engine.strip == nil)
        _ = s.took()
        s.answer(.number(2))
        #expect(s.took() == ["editDay", "done"])
        let last = try #require(s.done?.last)
        #expect(last.text == "Mood: 2")
        // It was finished before this answer.
        #expect(!last.reopen)

        s.open(CheckinStart(rkey: Self.evening, card: last.plan.uri, undo: last))
        #expect(s.value(mood) == 4)
        #expect(s.record(Self.evening)?.value["finishedAt"] != nil)

        s.open(CheckinStart(rkey: Self.evening, card: mood.uri, fromSummary: true))
        _ = s.took()
        s.send(.next)
        #expect(s.took() == ["done"])
        #expect(s.done?.last == nil)
    }

    @Test("What can't be undone doesn't ride")
    func carriesNothing() {
        let s = store([reading]) { $0.running = RunningClock(trackerUri: reading.uri, startedAt: "2026-10-18T18:50:00.000Z") }
        s.answer(.stopClock)
        #expect(s.done?.rkey == Self.evening)
        #expect(s.done?.last == nil)
    }

    @Test("An anytime check-in with nothing answered in it is no check-in")
    func untouched() {
        let s = store([mood], schedule: ["kind": "anytime"])
        #expect(s.engine.phase == .ready)
        s.putEntry(mood.uri, Self.entry("d1", mood, ["value": 4]))
        _ = s.took()
        s.send(.update)
        #expect(s.took() == ["done"])
        #expect(s.record(Self.evening)?.value["finishedAt"] == nil)
    }

    @Test("Nothing is asked of a list while it is out")
    func oneAtATime() {
        var engine = CheckinFlowEngine(checkin: "evening")
        let s = store([mood, run], open: false)
        #expect(engine.send(.update, s.reading()) == [.startOccurrence(checkin: "evening", date: "2026-10-18", n: 1)])
        #expect(engine.send(.update, s.reading()).isEmpty)
        #expect(engine.send(.retry, s.reading()).isEmpty)
        #expect(!engine.busy)
        let results = [s.perform(.startOccurrence(checkin: "evening", date: "2026-10-18", n: 1))]
        #expect(engine.performed(results, s.reading()).isEmpty)
        let first = engine.send(.answer(engine.current!, .number(4)), s.reading())
        #expect(first == [.logNumber(mood, value: 4, date: "2026-10-18", note: nil)])
        #expect(engine.busy)
        #expect(engine.send(.skip(engine.current!), s.reading()).isEmpty)
        let then = engine.performed(first.map(s.perform), s.reading())
        #expect(then == [.answerOccurrence(rkey: Self.evening, tracker: mood.uri, entryRkey: nil)])
        #expect(engine.performed(then.map(s.perform), s.reading()).isEmpty)
        #expect(!engine.busy)
        #expect(engine.current?.uri == run.uri)
    }
}
