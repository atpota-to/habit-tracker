// LogSheetState: `src/screens/log/LogSheet.jsx`, `LogBodies.jsx` and
// `JournalBody.jsx` (docs/ios/port/11-screens-home-checkin.md §8.2 to §8.4).
// It was also run beside the web's own sheet, under React, on 6,000 random
// sheets in four time zones (66,500 steps): what it showed, wrote and said was
// the same. Sunday 18 October 2026, 20:20, unless a test says so.

import Foundation
import Testing
@testable import TrackerKit

@Suite struct LogSheetStateTests {
    typealias B = PageBench
    typealias Sheet = LogSheetState

    /// The store and this device, as the app would hold them.
    struct World {
        var trackers: [TrackerRef]
        var entries: [String: [EntryRef]] = [:]
        var status = LoadStatus.ready
        var parts = PartsState(read: true, reachable: true)
        var online = true
        var writable = true
        var system = UnitSystem.metric
        var locale = Locale(identifier: "en_GB")
        var now = B.utc.make(2026, 9, 18, 20, 20)

        init(_ trackers: TrackerRef..., entries: [EntryRef] = []) {
            self.trackers = trackers
            if let first = trackers.first { self.entries = [first.uri: entries] }
        }

        var reading: Sheet.Reading {
            Sheet.Reading(context: ProjectContext(trackers: trackers, entriesByTracker: entries, partsState: parts),
                          load: LoadFacts(status: status, loadedAt: nil, settledAt: now), checkinsKnown: true, online: online,
                          writable: writable, now: now, cal: B.utc, locale: locale,
                          viewer: UnitsViewer(system: system, did: B.me))
        }

        func open(date: String? = nil, rkey: String? = nil, edit: Bool = false) -> Sheet {
            Sheet(.init(tracker: trackers.first?.uri, date: date, rkey: rkey, edit: edit), reading)
        }
    }

    /// check-checkin-flow's Run: 20 km a week, 14.1 logged.
    static let run = B.mRun(["visibility": "public"])
    static let ran = [B.day("2026-10-13", 8_000_000), B.day("2026-10-17", 6_100_000)]
    static let mood = B.record("number", "mood", ["name": "Mood", "inputMethod": "rating", "scale": 0,
        "rating": ["min": 1, "max": 5, "labels": ["Awful", "Low", "Okay", "Good", "Great"]]], did: B.me)
    static let stretch = B.record("number", "stretch", ["name": "Stretch", "inputMethod": "toggle"], did: B.me)
    static let water = B.record("number", "water", ["name": "Water", "inputMethod": "counter", "unit": "glasses",
        "goal": ["type": "reach", "aggregation": "latest", "targetValue": 8, "cadence": ["frequency": "daily"]]], did: B.me)
    static let garden = B.record("list", "garden", ["name": "Garden log", "inputMethod": "note", "visibility": "public"], did: B.me)
    static let film = B.record("list", "film", ["name": "Film", "inputMethod": "choice", "vocabulary": ["Good", "Bad"]], did: B.me)
    static let reading = B.record("time", "reading", ["name": "Reading", "categories": ["Fiction", "Work"]], did: B.me)
    static let lifts = B.record("dataset", "lifts", ["name": "Strength", "fields": [
        ["key": "exercise", "type": "text", "label": "Exercise"], ["key": "reps", "type": "number", "label": "Reps", "required": true],
        ["key": "weight", "type": "number", "label": "Weight", "required": true, "dimension": "mass", "unit": "g", "scale": 1],
        ["key": "hr", "type": "number", "label": "Heart rate", "unit": "bpm", "visibility": "private"],
    ]], did: B.me)

    static func lift(_ rkey: String, _ exercise: String?, _ reps: Int, _ more: JSONValue...) -> EntryRef {
        B.entry(["date": "2026-10-15", "createdAt": .string("2026-10-15T10:0\(rkey.count):00.000Z"),
                 "fields": .array((exercise.map { [["key": "exercise", "text": .string($0)]] } ?? []) + [["key": "reps", "value": .int(reps)]] + more)],
                rkey: rkey)
    }

    static func number(_ s: Sheet.Start) -> TrackerPageLog.Write? {
        if case .write(.number(let w)) = s { w } else { nil }
    }

    // MARK: Which body is up

    @Test func whatTheSheetIs() {
        var world = World()
        #expect(world.open().face == .picker && world.open().title == "Log something")
        var gone = Sheet(.init(tracker: Self.run.uri), world.reading)
        #expect(gone.face == .gone && gone.goneWords == "This tracker is gone." && gone.title == "Log something" && gone.detail == "")
        world.status = .loading
        gone.update(world.reading)
        #expect(gone.goneWords == "Loading the tracker…" && !gone.canSave)
        // It loads under the sheet, filled as it lands.
        world.trackers = [Self.run]
        gone.update(world.reading)
        #expect(gone.face == .input && gone.title == "Log Run" && gone.amount == 20)
        world.trackers[0].value["archivedAt"] = "2026-10-01T00:00:00Z"
        gone.update(world.reading)
        #expect(gone.face == .refused && gone.refusal == "Run is archived. Unarchive it to log again." && !gone.canSave)
    }

    @Test func pickingOneFillsIt() {
        let world = World(Self.water, Self.run)
        var s = Sheet(.init(), world.reading)
        #expect(s.picker.trackers.map(\.rkey) == ["water", "run"] && s.detail == "Pick a tracker.")
        s.pick(Self.water.uri)
        #expect(s.face == .input && s.kind == .count && s.amount == 1 && s.title == "Log Water")
    }

    // MARK: The day

    @Test func theDay() {
        let world = World(Self.run, entries: Self.ran)
        var s = world.open()
        #expect(s.day == .today && s.date == "2026-10-18" && s.picked == "2026-10-17" && s.fixedDay == nil && s.dateHint == nil)
        s.choose(.pick)
        #expect(s.date == "2026-10-17", "Pick a day starts on yesterday")
        s.choose(date: "2026-10-19")
        #expect(s.date == nil && s.dateHint == "Pick a day up to today." && !s.canSave)
        #expect(world.open(date: "2026-10-17").day == .yesterday)
        let back = world.open(date: "2026-10-13")
        #expect(back.day == .pick && back.picked == "2026-10-13" && back.date == "2026-10-13")
        #expect(world.open(date: "2026-10-17", edit: true).fixedDay == "Saturday 17 October")
    }

    @Test("Another day fills the inputs again; the store moving on doesn't")
    func fills() {
        var world = World(Self.run, entries: Self.ran)
        var s = world.open()
        s.amount = 3
        s.note = "windy"
        world.entries[Self.run.uri]?.insert(B.day("2026-10-12", 1_000_000), at: 0)
        world.now += 60
        s.update(world.reading)
        #expect(s.amount == 3 && s.note == "windy")
        s.choose(.yesterday)
        #expect(s.amount == 6.1 && s.note == "")
        // Midnight moves today, as another day does, while nothing is typed
        // (`LogSheetMidnightTests` has the rest).
        s.choose(.today)
        #expect(s.amount == 4.9)
        world.now = B.utc.make(2026, 9, 19, 0, 1)
        s.update(world.reading)
        #expect(s.date == "2026-10-19" && s.amount != 4.9)
    }

    // MARK: An amount

    /// 11 §8.2's measured vectors: a 20 km weekly sum with 14.1 km logged.
    @Test func anAmountAddsUp() throws {
        var world = World(Self.run, entries: Self.ran)
        var s = world.open()
        #expect(s.plan?.mode == .add && s.amount == 5.9 && s.plan?.step == 0.1 && s.plan?.decimals == 2 && s.plan?.unit == "km")
        #expect(s.inputLabel == "Run in km" && s.label == "Log 5.90 km" && s.hint == "")
        let w = try #require(Self.number(s.save()))
        #expect(w.call == .logNumber && w.op == .add && w.value == 5_900_000 && w.optsDate == "2026-10-18" && w.note == nil)
        #expect(s.busy && !s.canSave && s.save() == .refused, "one write at a time")
        #expect(s.saved(true) == "Logged 5.90 km of Run" && !s.busy)

        s = world.open(date: "2026-10-17")
        #expect(s.hint == "Yesterday has 6.10 km already. This adds to it.")
        s.amount = 0
        #expect(!s.canSave, "adding nothing")
        world.system = .imperial
        s = world.open()
        #expect(s.label == "Log 3.67 mi")
        s.amount = 1
        #expect(Self.number(s.save())?.value == 1_609_344)
        _ = s.saved(true)
        s = world.open(date: "2026-10-17")
        s.amount = 2
        _ = s.save()
        #expect(s.saved(true) == "Logged 2.00 mi of Run, Saturday 17 October")
    }

    @Test func historyEditsTheDay() throws {
        var day = B.day("2026-10-17", 5_230_000)
        day.value["note"] = "slow"
        var world = World(Self.run, entries: [day])
        world.system = .imperial
        var s = world.open(date: "2026-10-17", edit: true)
        #expect(s.title == "Edit Run" && s.amount == 3.25 && s.note == "slow" && s.label == "Save 3.25 mi" && s.hint == "")
        var w = try #require(Self.number(s.save()))
        #expect(w.call == .editDay && w.value == 5_230_000 && w.date == "2026-10-17", "left as shown, it keeps its figure")
        #expect(s.saved(true) == "Saved 3.25 mi of Run, Saturday 17 October")
        s = world.open(date: "2026-10-17", edit: true)
        s.amount = 3.3
        s.note = ""
        w = try #require(Self.number(s.save()))
        #expect(w.value == 5_310_835 && w.note == .some(.some("")), "an emptied note clears it")
    }

    @Test func aCountStartsOneMore() {
        var s = World(Self.water, entries: [B.day("2026-10-18", 5)]).open()
        #expect(s.amount == 6 && s.countTarget == "of 8 glasses" && s.inputLabel == "Water, glasses for the day")
        #expect(s.label == "Set to 6 glasses" && s.hint == "Today has 5 glasses already. Saving changes it.")
        _ = s.save()
        #expect(s.saved(true) == "Logged 6 glasses of Water")
        var plain = Self.water
        plain.value["goal"] = nil
        #expect(World(plain).open().countTarget == "glasses")
        plain.value["unit"] = nil
        plain.value["name"] = nil
        #expect(World(plain).open().countTarget == nil && World(plain).open().inputLabel == "Count for the day")
    }

    // MARK: A rating, a yes or no

    @Test func aRating() {
        var s = World(Self.mood).open()
        #expect(s.inputLabel == "How was Mood?" && s.rating == nil && !s.canSave && s.hint == "" && s.notePlaceholder == "Anything to add?")
        #expect(s.ratingChoices.map(\.label) == ["Awful", "Low", "Okay", "Good", "Great"])
        s.rating = 4
        #expect(s.label == "Log Good" && s.canSave)
        #expect(Self.number(s.save())?.value == 4)
        #expect(s.saved(true) == "Logged Good for Mood")
        // One kept from outside its range has no word.
        s = World(Self.mood, entries: [B.day("2026-10-18", 9)]).open()
        #expect(s.label == "Log")
        _ = s.save()
        #expect(s.saved(true) == "Logged Mood")
        s = World(Self.mood, entries: [B.day("2026-10-18", 2)]).open()
        #expect(s.rating == 2 && s.hint == "Today is rated already. Saving changes it.")
        s = World(Self.mood, entries: [B.day("2026-10-17", 2)]).open(date: "2026-10-17")
        #expect(s.hint == "That day is rated already. Saving changes it.")
        // At most eleven, a missing word shows its number.
        var wide = Self.mood
        wide.value["rating"] = ["min": 0, "max": 20, "labels": ["None"]]
        #expect(Sheet.ratingChoices(wide).map(\.label) == ["None"] + (1 ... 10).map(String.init))
        #expect(Sheet.ratingChoices(Self.stretch).map(\.label) == ["1", "2", "3", "4", "5"])
    }

    @Test func aYesOrNo() {
        var s = World(Self.stretch).open()
        #expect(s.inputLabel == "Did you do Stretch?" && s.yes == nil && !s.canSave)
        s.yes = false
        #expect(s.label == "Log not done")
        #expect(Self.number(s.save())?.value == 0)
        #expect(s.saved(true) == "Stretch logged as not done")
        s = World(Self.stretch, entries: [B.day("2026-10-17", 1)]).open(date: "2026-10-17")
        #expect(s.yes == true && s.label == "Log done" && s.hint == "That day is logged already. Saving changes it.")
        _ = s.save()
        #expect(s.saved(true) == "Stretch done, Saturday 17 October")
    }

    // MARK: A journal

    @Test func aJournalSaysWhatIsMissing() {
        var s = World(Self.garden).open()
        #expect(s.title == "Add a note to Garden log" && s.label == "Log it" && s.canSave && s.wordsError == "" && s.notePlaceholder == nil)
        #expect(s.save() == .focus(.words) && s.wordsError == "Write something to save." && !s.busy)
        s.text = "Staked the tomatoes"
        #expect(s.wordsError == "")
        #expect(s.save() == .write(.addEntry(text: "Staked the tomatoes", title: "", choice: nil, date: "2026-10-18")))
        #expect(s.saved(true) == "Added to Garden log")

        var pick = World(Self.film).open()
        #expect(pick.title == "Pick one for Film" && pick.vocabulary == ["Good", "Bad"])
        #expect(pick.save() == .focus(.words) && pick.wordsError == "Pick one, or write a note.")
        pick.choice = "Good"
        #expect(pick.save() == .write(.addEntry(text: "", title: "", choice: "Good", date: "2026-10-18")))
    }

    @Test func editingAnEntry() {
        let e = B.entry(["date": "2026-10-17", "note": "First frost", "title": "Cold", "choice": "Gone"], rkey: "n1")
        var s = World(Self.film, entries: [e]).open(rkey: "n1", edit: true)
        #expect(s.title == "Edit Film" && s.fixedDay == "Saturday 17 October" && s.label == "Save")
        #expect(s.text == "First frost" && s.entryTitle == "Cold" && s.vocabulary == ["Gone", "Good", "Bad"], "a word since taken away stays")
        s.choice = ""
        #expect(s.save() == .write(.editEntry(e, text: "First frost", title: "Cold", choice: "")))
        #expect(s.saved(true) == "Saved the entry")
    }

    // MARK: A form

    @Test func aFormAsksForWhatItNeeds() {
        var s = World(Self.lifts).open()
        #expect(s.columns.count == 4 && s.label == "Log the row" && !s.canSave && s.repeatLabel == nil && s.notePlaceholder == "How did it go?")
        s.draft["exercise"] = .text("Squat")
        #expect(s.canSave && s.missingWords == "")
        #expect(s.save() == .refused && s.missingWords == "Fill in Reps and Weight to log this row.")
        s.draft["reps"] = .text("5")
        #expect(s.missingWords == "Fill in Weight to log this row.")
        s.draft["weight"] = .text("80")
        s.draft["hr"] = .text("120")
        guard case .write(.addRow(let fields, let date, let note)) = s.save() else {
            Issue.record("no row")
            return
        }
        #expect(fields.map(\.raw) == [["key": "exercise", "text": "Squat"], ["key": "reps", "value": 5], ["key": "weight", "value": 800_000],
                                      ["key": "hr", "value": 120]])
        #expect(date == "2026-10-18" && note == "")
        #expect(s.saved(true) == "Logged Strength")
    }

    /// A figure too large to keep keeps the button live, so pressing it says
    /// which: it is never dropped without a word.
    @Test func aFigureTooLargeToKeep() {
        var s = World(Self.lifts).open()
        s.draft["hr"] = .text("1e400")
        #expect(s.canSave && s.save() == .refused && s.missingWords == "Fill in Reps and Weight to log this row. Heart rate needs a number, like 12 or 7.5.")
        s.draft = ["exercise": .text("Squat"), "reps": .text("5"), "weight": .text("80"), "hr": .text("1e400")]
        #expect(s.save() == .refused && s.missingWords == "Heart rate needs a number, like 12 or 7.5.")
    }

    /// A figure that is there and can't be read isn't asked for as if it were
    /// empty.
    @Test func aFigureThatDoesntRead() {
        var s = World(Self.lifts).open()
        s.draft = ["exercise": .text("Squat"), "reps": .text("5 kg"), "weight": .text("lots"), "hr": .text("")]
        #expect(s.save() == .refused && s.missingWords == "Reps and Weight need a number, like 12 or 7.5.")
        s.draft["weight"] = .text(" ")
        #expect(s.missingWords == "Fill in Weight to log this row. Reps needs a number, like 12 or 7.5.")
    }

    /// 11 §8.2's `repeatWords` vectors, last session on Thursday.
    @Test func sameAgain() {
        let squat = Self.lift("a", "Squat", 5, ["key": "weight", "value": 801_237]), bench = Self.lift("bb", "Bench", 8)
        #expect(World(Self.lifts, entries: [squat]).open().repeatLabel == "Same as Thursday")
        #expect(World(Self.lifts, entries: [squat, bench]).open().repeatLabel == "Same as Thursday’s Squat")
        #expect(World(Self.lifts, entries: [Self.lift("a", nil, 5), bench]).open().repeatLabel == "Same as Thursday’s first row")
        let runs = [B.row(1, "2026-10-15", 5, 1500), B.row(2, "2026-10-15", 3, 900)]
        #expect(World(B.workout(), entries: runs).open().repeatLabel == "Same as Thursday’s first run")
        #expect(World(Self.lifts, entries: [squat]).open(rkey: "a").repeatLabel == nil, "not on an edit")

        // A measured cell left as it reads writes the figure it came from.
        var s = World(Self.lifts, entries: [squat, bench]).open()
        s.repeatLast()
        #expect(s.draft["exercise"] == .text("Squat") && s.draft["weight"] == .text("80.1"))
        guard case .write(.addRow(let fields, _, _)) = s.save() else {
            Issue.record("no row")
            return
        }
        #expect(fields.last?.raw == ["key": "weight", "value": 801_237])
    }

    @Test func aLockedColumn() throws {
        var world = World(Self.lifts, entries: [Self.lift("a", "Squat", 5, ["key": "weight", "value": 800_000], ["key": "hr", "value": 120])])
        world.writable = false
        var s = world.open()
        let why = try #require(s.locks["hr"]), hr = s.columns[3]
        #expect(why.isEmpty == false && s.locks["reps"] == nil && s.heldText(hr) == "")
        s.repeatLast()
        #expect(s.draft["hr"] == .text("") && s.draft["reps"] == .text("5"), "a new row logs nothing of it")
        s.draft["hr"] = .text("99")
        guard case .write(.addRow(let fields, _, _)) = s.save() else {
            Issue.record("no row")
            return
        }
        #expect(!fields.contains { $0.raw["key"] == "hr" })
        // An edit shows what the row holds, and passes it on.
        var edit = world.open(rkey: "a", edit: true)
        #expect(edit.heldText(hr) == "120")
        guard case .write(.editRow(let row, let held, _)) = edit.save() else {
            Issue.record("no edit")
            return
        }
        #expect(row.rkey == "a" && held.contains { $0.raw == ["key": "hr", "value": 120] })
        #expect(edit.saved(true) == "Saved the row")
    }

    @Test func whatALockedColumnShows() {
        let secret = B.record("dataset", "day", ["name": "Day", "fields": [
            ["key": "slept", "type": "toggle", "label": "Slept in", "visibility": "private"],
            ["key": "mood", "type": "rating", "label": "Mood", "visibility": "private", "labels": ["Low", "Okay", "Good"]],
            ["key": "what", "type": "text", "label": "What"],
        ]], did: B.me)
        let row = B.entry(["date": "2026-10-15", "fields": [["key": "slept", "value": 1], ["key": "mood", "value": 3]]], rkey: "a")
        var world = World(secret, entries: [row])
        world.writable = false
        let edit = world.open(rkey: "a", edit: true), new = world.open()
        #expect(edit.columns.map(edit.heldText) == ["Yes", "Good", ""] && new.columns.map(new.heldText) == ["", "", ""])
        #expect(edit.locks["slept"] != nil && edit.locks["mood"] != nil && !new.canSave, "a locked toggle is nothing to save")
    }

    @Test("One that unlocks takes the row's value, so an edit never saves it blank")
    func unlocks() {
        let row = Self.lift("a", "Squat", 5, ["key": "weight", "value": 800_000])
        var world = World(Self.lifts, entries: [row])
        world.parts = PartsState(read: false, reachable: true)
        var s = world.open(rkey: "a", edit: true)
        #expect(s.locks["hr"] != nil && s.draft["hr"] == .text(""))
        s.draft["reps"] = .text("6")
        world.parts = PartsState(read: true, reachable: true)
        world.entries[Self.lifts.uri] = [Self.lift("a", "Squat", 5, ["key": "weight", "value": 800_000], ["key": "hr", "value": 131])]
        s.update(world.reading)
        #expect(s.locks["hr"] == nil && s.draft["hr"] == .text("131") && s.draft["reps"] == .text("6"))
    }

    // MARK: A workout

    @Test func aWorkout() {
        var s = World(B.workout()).open()
        #expect(s.title == "Log a run" && s.label == "Log the run" && Array(s.columns.prefix(2)).map { $0.raw["key"] } == ["distance", "moving"])
        s.draft["moving"] = .text("1:99")
        #expect(s.movingError == "" && s.canSave, "live, so pressing it says why")
        #expect(s.save() == .focus(.movingTime) && !s.busy)
        #expect(s.movingError == "Moving time needs h:mm:ss, mm:ss or minutes.")
        s.draft["moving"] = .text("52:10")
        s.draft["distance"] = .text("10.2")
        #expect(s.movingError == "")
        guard case .write(.addRow(let fields, _, _)) = s.save() else {
            Issue.record("no run")
            return
        }
        #expect(fields.map(\.raw) == [["key": "distance", "value": 10_200_000], ["key": "moving", "value": 3130]])
        #expect(s.saved(true) == "Logged a run")

        var left = World(B.workout()).open()
        left.draft["moving"] = .text("x")
        left.movingLeft = true
        #expect(left.movingError != "", "leaving the field says it too")

        var edit = World(B.workout("swim", "Pool"), entries: [B.row(1, "2026-10-14", 1.5, 1680)]).open(rkey: "w001", edit: true)
        #expect(edit.draft["moving"] == .text("28:00") && edit.draft["distance"] == .text("1500") && edit.label == "Save the swim")
        _ = edit.save()
        #expect(edit.saved(true) == "Saved the swim")
    }

    // MARK: A session

    @Test func aSession() {
        var s = World(Self.reading).open()
        #expect(s.session == Sheet.Session(start: 1190, end: 1220, category: "Fiction") && s.sessionWords == "30m" && s.label == "Log 30m")
        #expect(s.title == "Add a session to Reading" && s.categories == ["Fiction", "Work"] && s.notePlaceholder == "What was it?")
        s.setStart(1410)
        s.setEnd(15)
        #expect(s.sessionWords == "45m · past midnight, so it counts on the day it started")
        s.tapCategory("Fiction")
        #expect(s.session.category == "")
        #expect(s.save() == .write(.addSession(TypedSessionTimes(startedAt: "2026-10-18T23:30:00.000Z", endedAt: "2026-10-19T00:15:00.000Z",
                                                                 durationSeconds: 2700), category: nil, note: nil)))
        #expect(s.saved(true) == "Logged 45m of Reading")
        s.setStart(600)
        s.setEnd(600)
        #expect(s.sessionWords == "0m" && !s.canSave)
    }

    @Test func editingASession() {
        let e = B.entry(["date": "2026-10-18", "value": 90, "startedAt": "2026-10-18T10:00:20.000Z", "endedAt": "2026-10-18T10:01:50.000Z",
                         "choice": "Old", "note": "Ch 3"], rkey: "s1")
        var s = World(Self.reading, entries: [e]).open(rkey: "s1", edit: true)
        #expect(s.categories == ["Old", "Fiction", "Work"] && s.canSave)
        s.note = ""
        #expect(s.save() == .write(.editSession(e, times: nil, category: "Old", note: "")), "untouched times stay to the second")
        #expect(s.saved(false) == "Saved the session", "it closes whatever the store said")
        s.setEnd(630)
        guard case .write(.editSession(_, let times?, _, _)) = s.save() else {
            Issue.record("no times")
            return
        }
        #expect(times.durationSeconds == 1800)
    }

    // MARK: A match

    @Test func aMatch() {
        func game(_ extra: JSONObject) -> TrackerRef {
            B.record("game", "chess", (["name": "Chess", "format": "versus", "scoring": ["key": "pts", "winner": "high"],
                                        "roundFields": [["key": "pts", "type": "number", "scale": 1]]] as JSONObject).merging(extra) { $1 }, did: B.me)
        }
        var s = World(game([:])).open()
        #expect(s.matchAsks == (true, true, true) && !s.canSave && s.label == "Log the match" && s.notePlaceholder == nil)
        s.match.mine = "3.5"
        s.match.theirs = "2"
        s.match.opponent = "Alex"
        guard case .write(.addMatch(let rounds, let opponent, let result, let date)) = s.save() else {
            Issue.record("no match")
            return
        }
        #expect(rounds.count == 1 && rounds[0].fields?.map(\.raw) == [["key": "pts", "value": 35]] && rounds[0].oppFields?.map(\.raw) == [["key": "pts", "value": 20]])
        #expect(opponent == "Alex" && result == nil && date == "2026-10-18")
        var typed = World(game([:])).open()
        (typed.match.mine, typed.match.theirs) = ("7,5", "6,2")
        guard case .write(.addMatch(let commas, _, _, _)) = typed.save() else {
            Issue.record("no match")
            return
        }
        #expect(commas.first?.fields?.map(\.raw) == [["key": "pts", "value": 75]] && commas.first?.oppFields?.map(\.raw) == [["key": "pts", "value": 62]], "7,5 is 7.5, never 0")
        for (id, mine, theirs) in [("en_GB", 15000, 15), ("de_DE", 15, 15000)] {
            var world = World(game([:]))
            world.locale = Locale(identifier: id)
            var s = world.open()
            (s.match.mine, s.match.theirs) = ("1,500", "1.500")
            guard case .write(.addMatch(let rounds, _, _, _)) = s.save() else {
                Issue.record("no match")
                continue
            }
            #expect(rounds.first?.fields?.first?.value == mine && rounds.first?.oppFields?.first?.value == theirs, "\(id): thousands are its own")
        }
        #expect(s.saved(true) == "Logged a match of Chess")
        #expect(World(game(["resultMode": "none"])).open().matchAsks == (false, true, true))
        #expect(World(game(["resultMode": "none", "scoring": .null, "format": "solo"])).open().matchAsks == (true, false, false))
        #expect(World(game(["entryMode": "cricket"])).open().matchAsks == (true, true, false))
    }

    /// A score that isn't a number, or no record can hold, is said under its
    /// field: never stored as 0.
    @Test func aScoreThatDoesntRead() {
        var world = World(B.record("game", "chess", ["name": "Chess", "format": "versus", "scoring": ["key": "pts", "winner": "high"],
                                                     "roundFields": [["key": "pts", "type": "number", "scale": 1]]], did: B.me))
        world.locale = Locale(identifier: "en_US")
        var s = world.open()
        s.match.result = .win
        for (mine, theirs, bad) in [("1.234,5", "6", (true, false)), ("21", "six", (false, true)), ("1e400", "1e30", (true, true)), ("", "six", (false, true))] {
            (s.match.mine, s.match.theirs) = (mine, theirs)
            #expect(s.canSave && s.save() == .refused && !s.busy && s.error.isEmpty, "\(mine), \(theirs)")
            #expect((s.scoreErrors.mine == RoundFormState.notANumber(world.locale), s.scoreErrors.theirs == RoundFormState.notANumber(world.locale)) == bad)
        }
        // Their score alone was left out, and the match saved without a word.
        s.match = LogSheetState.Match()
        s.match.theirs = "6"
        #expect(s.canSave && s.save() == .refused && !s.busy && s.scoreErrors == ("Fill in your score too", nil))
        s.match.result = .win
        #expect(s.save() == .refused && s.scoreErrors == ("Fill in your score too", nil))
        (s.match.mine, s.match.theirs) = ("1,234.5", " ")
        #expect(s.scoreErrors == (nil, nil))
        guard case .write(.addMatch(let rounds, _, _, _)) = s.save() else {
            Issue.record("no match")
            return
        }
        #expect(rounds.map(\.raw) == [["fields": [["key": "pts", "value": 12345]]]])
    }

    // MARK: Who sees it, and photos

    @Test func theWordsUnderIt() {
        #expect(World(Self.run).open().privacy?.text == "Run is public, so this entry and its note will be too.")
        var s = World(Self.garden).open()
        #expect(s.privacy?.text == "Garden log is public, so this entry will be too.")
        _ = s.photos.add(["a"])
        #expect(s.privacy?.text == "Garden log is public, so this entry and its photos will be too.")
        #expect(s.photosLine == "1 of 4. Room for 3 more." && s.tooManyPhotos == "Up to 4 images an entry.")
        var world = World(B.workout())
        #expect(world.open().photosLine == "" && world.open().tooManyPhotos == "Up to 4 images a run.")
        world.online = false
        #expect(world.open().photosLine == "Photos need a connection. You can save this run without them.")
        let secret = TrackerRef(uri: "at://\(B.me)/space/to.atpota.tracker.personal/self/\(B.me)/to.atpota.tracker.dataset/l", rkey: "l",
                                collection: "to.atpota.tracker.dataset", space: "at://\(B.me)/space/to.atpota.tracker.personal/self",
                                value: Self.lifts.value)
        let inside = World(secret).open()
        #expect(inside.inSpace && inside.photosLine == "Photos can’t go in a private space yet." && inside.privacy?.kind == "space")
        #expect(World(Self.lifts).open().tooManyPhotos == "Up to 4 images a row.")
    }

    @Test func aSaveThatFails() {
        var s = World(Self.garden).open()
        s.text = "x"
        _ = s.photos.add(["a"])
        _ = s.save()
        s.failed(EntryPhotos.offlineWords)
        #expect(s.error == "Images need a connection. Remove them or reconnect." && !s.busy && s.text == "x" && s.photos.total == 1)
        _ = s.save()
        #expect(s.error == "" && s.busy)
        s.failed()
        #expect(s.error == "That did not save. Try again.")
        _ = s.save()
        #expect(s.saved(false) == nil && s.photos.total == 1, "the store says why itself")
        _ = s.save()
        #expect(s.saved(true) == "Added to Garden log" && s.photos.total == 0)
    }

    // MARK: The reader's units change

    @Test func unitsMoveWhatIsTyped() {
        var world = World(Self.run, entries: Self.ran)
        var s = world.open()
        s.note = "windy"
        world.system = .imperial
        s.update(world.reading)
        #expect(s.amount == 3.67 && s.note == "windy" && s.label == "Log 3.67 mi")
        #expect(Self.number(s.save())?.value == 5_900_000, "still what was offered")
        _ = s.saved(false)
        s.amount = 5
        world.system = .metric
        s.update(world.reading)
        #expect(s.amount == 8.05)

        // A figure to add is a difference, so °F moves a true step.
        let sauna = B.record("number", "t", ["name": "Sauna", "inputMethod": "value", "dimension": "temperature", "unit": "C", "scale": 2,
            "goal": ["type": "reach", "aggregation": "sum", "targetValue": 9000, "cadence": ["frequency": "daily"]]], did: B.me)
        world = World(sauna)
        s = world.open()
        s.amount = 10
        world.system = .imperial
        s.update(world.reading)
        #expect(s.amount == 18)

        world = World(Self.lifts, entries: [Self.lift("a", "Squat", 5, ["key": "weight", "value": 801_237])])
        s = world.open(rkey: "a", edit: true)
        world.system = .imperial
        s.update(world.reading)
        #expect(s.draft["weight"] == .text("176.6") && s.draft["reps"] == .text("5"))
        guard case .write(.editRow(_, let fields, _)) = s.save() else {
            Issue.record("no edit")
            return
        }
        #expect(fields.last?.raw == ["key": "weight", "value": 801_237])

        // One typed with a decimal comma moves as its number does, and so do
        // thousands.
        s.draft["weight"] = .text("176,5")
        world.system = .metric
        s.update(world.reading)
        #expect(s.draft["weight"] == .text("80.1"))
        s.draft["weight"] = .text("1,500")
        world.system = .imperial
        s.update(world.reading)
        #expect(s.draft["weight"] == .text("3306.9"))
    }
}
