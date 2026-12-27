// A check-in's rows form (docs/ios/port/11-screens-home-checkin.md §4.5
// "WorkoutFormView"; `src/screens/checkin/WorkoutForm.jsx`), against what the
// component does with the same rows (run in Node).

import Foundation
import Testing
@testable import TrackerKit

@Suite struct WorkoutFormTests {
    typealias T = CheckinFlowTests
    typealias W = WorkoutFixtures

    static func lifts(_ over: [String: JSONObject] = [:]) -> TrackerRef {
        let columns: [JSONObject] = [
            ["key": "exercise", "label": "Exercise", "type": "text", "required": true],
            ["key": "sets", "label": "Sets", "type": "number", "scale": 0],
            ["key": "weight", "label": "Weight", "type": "number", "scale": 1, "unit": "g", "dimension": "mass"],
        ]
        return T.made("dataset", ["name": "Strength", "inputMethod": "form", "visibility": "public",
                                  "fields": .array(columns.map { .object($0.merging(over[$0["key"]!.stringValue!] ?? [:]) { $1 }) })])
    }

    static func lift(_ rkey: String, _ name: String, _ sets: Int, grams: Int) -> EntryRef {
        T.entry(rkey, ["date": "2026-10-15", "trackerKind": "dataset", "fields": [
            ["key": "exercise", "text": .string(name)], ["key": "sets", "value": .int(sets)], ["key": "weight", "value": .int(grams)],
        ]])
    }

    static let squat = lift("a", "Squat", 5, grams: 800_000), bench = lift("b", "Bench", 5, grams: 550_000)

    func form(_ t: TrackerRef, _ seeds: [EntryRef] = [], changes: Bool = false, locks: InputLocks = .empty, _ system: UnitSystem = .metric) -> WorkoutForm {
        WorkoutForm(T.flow(system: system), t, seeds: seeds, changes: changes, locks: locks)
    }

    static func rows(_ s: WorkoutForm.Submit) -> [[JSONObject]]? {
        if case .log(.rows(let rows)) = s { rows } else { nil }
    }

    // MARK: Lifts

    @Test func lastSessionOpenToChange() {
        var f = form(Self.lifts(), [Self.squat, Self.bench])
        #expect(f.rows.map(f.name) == ["Squat", "Bench"] && !f.showsRowNames && !f.isWorkout)
        #expect(f.label == "Change the rows" && f.addLabel == "Add a row" && f.submitLabel(locale: Units.enUS) == "Log 2 rows")
        #expect(f.cells.map(\.label) == ["Exercise", "Sets", "Weight (kg)"])
        #expect(f.cells.map(\.input) == [.text, .number, .number] && f.cells.map(\.isWide) == [true, false, false])
        #expect(f.cells.map(\.isRequired) == [true, false, false])
        #expect(f.text("weight", in: f.rows[0].id) == "80")
        // Untouched rows go back as they were stored.
        #expect(Self.rows(f.submit()) == [T.values(Self.squat).map(\.raw), T.values(Self.bench).map(\.raw)])
        f.set("weight", in: f.rows[1].id, to: .text("57.5"))
        #expect(Self.rows(f.submit())?[1].last == ["key": "weight", "value": 575_000])
    }

    @Test func savingAnAnswer() {
        let f = form(Self.lifts(), [Self.squat], changes: true)
        #expect(f.submitLabel(locale: Units.enUS) == "Save 1 row" && !f.canRemove)
    }

    @Test func aRowMissingWhatItNeeds() {
        var f = form(Self.lifts(["sets": ["required": true]]))
        #expect(f.submitLabel(locale: Units.enUS) == "Log" && f.rows.map(f.name) == ["Row 1"])
        #expect(f.submit() == .fix(nil) && f.error == "Fill in at least one row.")
        let row = f.rows[0].id
        f.set("weight", in: row, to: .text("80"))
        #expect(f.error.isEmpty && f.submitLabel(locale: Units.enUS) == "Log 1 row")
        #expect(f.submit() == .fix(.cell(row: row, key: "exercise")) && f.error == "Row 1 needs exercise and sets.")
        f.set("exercise", in: row, to: .text(" Squat "))
        #expect(f.submit() == .fix(.cell(row: row, key: "sets")) && f.error == "Squat needs sets.")
        f.set("sets", in: row, to: .text("5"))
        #expect(Self.rows(f.submit())?.count == 1)
    }

    /// A row holding only a figure too large to keep is no blank one, to be
    /// skipped without a word.
    @Test func aFigureTooLargeToKeep() {
        var f = form(Self.lifts(), [Self.squat])
        let added = f.addRow(), row = f.rows[1].id
        #expect(added != nil)
        f.set("sets", in: row, to: .text("1e400"))
        #expect(f.submit() == .fix(.cell(row: row, key: "exercise")) && f.error == "Row 2 needs exercise.")
        f.set("exercise", in: row, to: .text("Bench"))
        #expect(f.submit() == .fix(.cell(row: row, key: "sets")) && f.error == "Bench: Sets needs a number, like 12 or 7.5.")
        f.set("sets", in: row, to: .text("5"))
        #expect(Self.rows(f.submit())?.count == 2)
    }

    @Test func rowsComeAndGo() {
        var f = form(Self.lifts(), [Self.squat])
        let first = f.rows[0].id, focus = f.addRow(), second = f.rows[1].id
        #expect(focus == .cell(row: second, key: "exercise") && f.canRemove && f.submitLabel(locale: Units.enUS) == "Log 1 row")
        #expect(f.rows.map(f.name) == ["Squat", "Row 2"])
        #expect(f.removeRow(second) == .cell(row: first, key: "exercise"))
        #expect(f.removeRow(first) == nil && f.rows.count == 1)
    }

    /// Each cell moves through its stored integer: one left as it read keeps
    /// it, one typed is what it would have been stored as.
    @Test func theUnitsChangeUnderTheForm() {
        let t = Self.lifts()
        var f = form(t, [Self.squat, Self.bench])
        f.set("weight", in: f.rows[1].id, to: .text("60"))
        f.update(T.flow(system: .imperial), t, seeds: [Self.squat, Self.bench], locks: .empty)
        #expect(f.cells[2].label == "Weight (lb)")
        #expect(f.rows.map { f.text("weight", in: $0.id) } == ["176.4", "132.3"])
        #expect(Self.rows(f.submit())?.map(\.last) == [["key": "weight", "value": 800_000], ["key": "weight", "value": 600_103]])
    }

    // MARK: Workouts

    @Test func aRun() {
        var f = form(W.workout("run"), [W.runs[3]])
        #expect(f.isWorkout && !f.showsRowNames && f.label == "Change the runs" && f.addLabel == "Add another run")
        #expect(f.submitLabel(locale: Units.enUS) == "Log the run")
        #expect(f.cells.prefix(2).map(\.label) == ["Distance (km)", "Moving time"] && f.cells[1].input == .movingTime)
        #expect(f.text("moving", in: f.rows[0].id) == "52:10" && f.text("distance", in: f.rows[0].id) == "10.2")
        _ = f.addRow()
        #expect(f.rows.map(f.name) == ["Run", "Run 2"] && f.showsRowNames && f.submitLabel(locale: Units.enUS) == "Log the run")
        f.set("distance", in: f.rows[1].id, to: .text("5"))
        #expect(f.submitLabel(locale: Units.enUS) == "Log 2 runs")
        f.set("moving", in: f.rows[1].id, to: .text("5:75"))
        let second = f.rows[1].id
        #expect(f.submit() == .fix(.cell(row: second, key: "moving")))
        #expect(f.error == "Run 2: Moving time needs h:mm:ss, mm:ss or minutes." && f.badMoving == second)
        f.set("distance", in: f.rows[0].id, to: .text("10"))
        #expect(f.error.isEmpty && f.badMoving == nil)
        f.set("moving", in: second, to: .text("25"))
        #expect(Self.rows(f.submit())?.last == [["key": "distance", "value": 5_000_000], ["key": "moving", "value": 1500]])
    }

    @Test func oneRunsMovingTime() {
        var f = form(W.workout("run"))
        f.set("moving", in: f.rows[0].id, to: .text("soon"))
        _ = f.submit()
        #expect(f.error == "Moving time needs h:mm:ss, mm:ss or minutes.")
    }

    @Test func sportsWords() {
        let words: [(String, String, String, String)] = [
            ("swim", "Log the swim", "Add another swim", "Change the swims"), ("ride", "Log the ride", "Add another ride", "Change the rides"),
            ("odd", "Log the workout", "Add another workout", "Change the workouts"),
        ]
        for (sport, log, add, label) in words {
            let f = form(W.workout(sport == "odd" ? "run" : sport, extra: ["sport": .string(sport)]))
            #expect(f.submitLabel(locale: Units.enUS) == log && f.addLabel == add && f.label == label, "\(sport)")
        }
        #expect(form(W.workout("swim"), [W.runs[0]], changes: true).submitLabel(locale: Units.enUS) == "Save the swim")
    }

    // MARK: Choices and marks

    @Test func otherColumns() {
        let t = T.made("dataset", ["name": "Meals", "fields": [
            ["key": "kind", "label": "Kind", "type": "choice", "vocabulary": ["Soup", "Salad"]],
            ["key": "feel", "label": "Feel", "type": "rating", "min": 1, "max": 3, "labels": ["Bad", "", "Good"]],
            ["key": "out", "label": "Out", "type": "toggle"],
        ]])
        var f = form(t)
        #expect(f.cells[0].input == .options([.init(id: "Soup", label: "Soup"), .init(id: "Salad", label: "Salad")]) && f.cells[0].isWide)
        #expect(f.cells[1].input == .options([.init(id: "1", label: "Bad"), .init(id: "2", label: "2"), .init(id: "3", label: "Good")]))
        #expect(f.cells[2].input == .toggle && f.showsRowNames)
        let row = f.rows[0].id
        f.set("out", in: row, to: .flag(true))
        f.set("feel", in: row, to: .text("3"))
        #expect(f.isOn("out", in: row) && f.text("feel", in: row) == "3")
        #expect(Self.rows(f.submit()) == [[["key": "feel", "value": 3], ["key": "out", "value": 1]]])
    }

    // MARK: Private columns

    @Test func aLockedColumn() {
        let t = Self.lifts(["weight": ["visibility": "private", "required": true]])
        let closed = FieldPrivacy.privateInputLocks(t, writable: false), why = "Kept in your private space, which isn’t available here."
        var f = form(t, [Self.squat], locks: closed)
        #expect(f.cells[2].input == .locked(why) && f.cells[2].isWide && f.cells[2].label == "Weight (kg)")
        #expect(f.text("weight", in: f.rows[0].id) == "")
        // Never written and never asked for.
        #expect(Self.rows(f.submit()) == [Array(T.values(Self.squat).map(\.raw).prefix(2))])
        // Opened, it takes its row's value back.
        f.update(T.flow(), t, seeds: [Self.squat], locks: .empty)
        #expect(f.cells[2].input == .number && f.text("weight", in: f.rows[0].id) == "80")
        f.update(T.flow(), t, seeds: [Self.squat], locks: closed)
        #expect(f.text("weight", in: f.rows[0].id) == "")
    }

    /// Changing a stored answer waits for the row's part, and then shows the
    /// row as the store holds it.
    @Test func aRowWhosePartArrives() {
        let t = Self.lifts(["weight": ["visibility": "private"]])
        var bare = Self.squat
        bare.value["fields"] = .array(T.values(bare).prefix(2).map { .object($0.raw) })
        var whole = Self.squat
        whole.part = JoinedPart(uri: "at://p", rkey: "a", space: nil, value: ["fields": [["key": "weight", "value": 800_000]]], entryFields: bare.value["fields"]?.arrayValue)
        #expect(WorkoutForm.lockedRow([whole, bare], changes: true) == bare && WorkoutForm.lockedRow([whole], changes: true) == whole)
        #expect(WorkoutForm.lockedRow([bare], changes: false) == nil)
        var f = form(t, [bare], changes: true, locks: FieldPrivacy.privateInputLocks(t, writable: true, loaded: false, row: bare))
        #expect(f.cells[2].input == .locked("Kept in your private space, which hasn’t loaded yet."))
        f.update(T.flow(), t, seeds: [whole], locks: FieldPrivacy.privateInputLocks(t, writable: true, loaded: true, row: whole))
        #expect(f.text("weight", in: f.rows[0].id) == "80")
        #expect(Self.rows(f.submit()) == [T.values(Self.squat).map(\.raw)])
    }
}
