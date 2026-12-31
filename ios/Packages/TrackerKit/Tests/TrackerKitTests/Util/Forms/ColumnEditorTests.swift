// ColumnEditor against `src/screens/tracker/settings/FieldsEditor.jsx`: the
// vectors of docs/ios/port/12-screens-trackers.md §10.5.3.

import Testing
@testable import TrackerKit

@Suite struct ColumnEditorTests {
    static func row(_ text: String) -> FieldDraftRow { FieldDraftRow(js: StoreVectors.object(text)) }
    static func total(_ expr: String) -> RollupDraftRow { RollupDraftRow(id: "t", expr: expr) }

    @Test func aNewColumn() {
        let c = ColumnEditor.blank(id: "x")
        #expect(c.id == "x" && c.type == "number" && c.key.isEmpty && c.label.isEmpty)
        #expect(ColumnEditor.name(c, index: 1, noun: .column) == "Column 2")
        #expect(ColumnEditor.name(c, index: 0, noun: .score) == "Score 1")
        #expect(ColumnEditor.name(Self.row(#"{"label":" Sets "}"#), index: 0, noun: .column) == "Sets")
        #expect(ColumnEditor.Noun.column.addLabel == "Add a column" && ColumnEditor.Noun.score.plural == "Scores")
    }

    /// A stored column keeps its key, which its rows, totals and goal name.
    @Test func renaming() {
        #expect(ColumnEditor.rename(ColumnEditor.blank(id: "x"), "Sets done", stored: false).key == DatasetSchema.slug("Sets done"))
        let stored = ColumnEditor.rename(Self.row(#"{"key":"sets","label":"Sets"}"#), "Rounds", stored: true)
        #expect(stored.key == "sets" && stored.label == "Rounds")
        let total = ColumnEditor.rename(ColumnEditor.newTotal(id: "t"), "Volume", stored: false)
        #expect(total.key == "volume" && ColumnEditor.totalName(total, index: 0) == "Volume")
        #expect(ColumnEditor.totalName(ColumnEditor.newTotal(id: "t"), index: 2) == "Total 3")
        #expect(ColumnEditor.rename(total, "Load", stored: true).key == "volume")
    }

    /// Only a number measures; a form's duration counts minutes unless its unit
    /// names a time already, a game's is left alone.
    @Test func anotherType() {
        let km = Self.row(#"{"label":"Distance","unit":"km","dimension":"distance","unitPick":"km"}"#)
        let time = ColumnEditor.retype(km, "duration", noun: .column)
        #expect(time.type == "duration" && time.dimension == nil && time.unitPick == nil && time.unit == "min")
        #expect(ColumnEditor.retype(Self.row(#"{"unit":"h"}"#), "duration", noun: .column).unit == "h")
        #expect(ColumnEditor.retype(Self.row(#"{"unit":"points"}"#), "duration", noun: .score).unit == "points")
        #expect(ColumnEditor.retype(km, "number", noun: .column) == km)
        #expect(ColumnEditor.typeWord(time) == "Duration")
        #expect(ColumnEditor.typeWord(Self.row(#"{"type":"odd"}"#)) == "Number")
        #expect(ColumnEditor.types.count == 6)
    }

    @Test func whatHoldsAndWhatGoes() {
        let sets = Self.row(#"{"key":"sets","label":"Sets"}"#)
        #expect(!ColumnEditor.canRemove(sets, of: 1))
        #expect(ColumnEditor.canRemove(sets, of: 2))
        // The one a game's matches are scored by stays.
        #expect(!ColumnEditor.canRemove(sets, of: 2, kept: "sets"))
        #expect(ColumnEditor.canRemove(ColumnEditor.blank(id: "x"), of: 2, kept: ""))
        #expect(ColumnEditor.holds(sets, ["sets"]))
        #expect(!ColumnEditor.holds(sets, ["reps"]) && !ColumnEditor.holds(ColumnEditor.blank(id: "x"), [""]))
    }

    @Test func theLockLine() {
        func note(_ row: String, _ noun: ColumnEditor.Noun = .column) -> String { ColumnEditor.lockNote(Self.row(row), noun: noun, system: .metric) }
        #expect(note(#"{"type":"number"}"#) == "Type and precision are fixed once you log")
        #expect(note(#"{"type":"number","dimension":"mass","unitPick":"kg"}"#) == "Type and what it measures are fixed once you log")
        #expect(note(#"{"type":"duration","unit":"min"}"#) == "Type, unit and precision are fixed once you log")
        #expect(note(#"{"type":"duration"}"#) == "Type and precision are fixed once you log")
        #expect(note(#"{"type":"text"}"#) == "Fixed once you log")
        #expect(note(#"{"type":"number"}"#, .score) == "Type and precision are fixed once you play")
        #expect(note(#"{"type":"toggle"}"#, .score) == "Fixed once you play")
        #expect(ColumnEditor.rangeWords(Self.row(#"{"type":"rating","rating":{"min":0,"max":10}}"#)) == "0 to 10")
        #expect(ColumnEditor.rangeWords(Self.row(#"{"type":"rating"}"#)) == "1 to 5" && ColumnEditor.rangeWords(Self.row(#"{"type":"number"}"#)) == nil)
    }

    @Test func theExamples() {
        #expect((0 ..< 5).map { ColumnEditor.nameExample($0, noun: .column) } == ["Exercise", "Sets", "Reps", "Weight", nil])
        #expect(ColumnEditor.nameExample(3, noun: .score) == "Points")
        let blank = ColumnEditor.blank(id: "x")
        // No "kg" under Sets or Reps.
        #expect((0 ..< 5).map { ColumnEditor.unitExample(blank, index: $0, noun: .column) } == [nil, nil, nil, "kg", nil])
        #expect(ColumnEditor.unitExample(Self.row(#"{"label":"Total distance"}"#), index: 0, noun: .column) == "km")
        #expect(ColumnEditor.unitExample(Self.row(#"{"label":"Calories"}"#), index: 0, noun: .column) == "kcal")
        #expect(ColumnEditor.unitExample(blank, index: 0, noun: .score) == "points")
    }

    @Test func aRatingColumn() {
        let row = Self.row(#"{"type":"rating"}"#)
        #expect(ColumnEditor.rating(row) == (1, 5))
        let raised = ColumnEditor.setLowest(row, 6)
        #expect(ColumnEditor.rating(raised) == (6, 7))
        #expect(ColumnEditor.rating(ColumnEditor.setHighest(raised, 10)) == (6, 10))
        var unset = row
        unset.rating = FieldRating(min: .null, max: .null, labels: [])
        #expect(ColumnEditor.rating(unset) == (1, 5))
        // Ends that are no numbers can't be stepped between.
        unset.rating = FieldRating(min: "low", max: "high", labels: [])
        #expect(ColumnEditor.rating(unset) == (1, 5))
        #expect(ColumnEditor.rating(ColumnEditor.setLowest(unset, 6)) == (6, 7))
    }

    /// `rollup-editor.mjs`'s vectors.
    @Test func aTotalThatDoesNotRead() {
        let keys = ["sets", "reps", "weight"], three = "Use the number columns with + - * /, like sets * reps * weight."
        #expect(ColumnEditor.totalError(Self.total("sets * reps * weight"), keys: keys).isEmpty)
        #expect(ColumnEditor.totalError(Self.total("reps +"), keys: keys) == three)
        #expect(ColumnEditor.totalError(Self.total("reps * exercise"), keys: keys) == three)
        #expect(ColumnEditor.totalError(Self.total("(reps"), keys: ["reps"]) == "Use the number columns with + - * /, like reps.")
        #expect(ColumnEditor.totalError(Self.total("reps +"), keys: []) == "Use the number columns with + - * /, like sets * reps.")
        #expect(ColumnEditor.totalError(Self.total("  "), keys: keys).isEmpty)
        #expect(ColumnEditor.totalExample(keys: keys) == "sets * reps" && ColumnEditor.totalExample(keys: ["laps", "length"]) == "laps * length")
        #expect(ColumnEditor.totalExample(keys: ["laps"]) == "sets * reps")
    }

    @Test func theTotalsLine() {
        let words = Self.row(#"{"key":"note","label":"Note","type":"text"}"#)
        let sets = Self.row(#"{"key":"sets","label":"Sets"}"#), reps = Self.row(#"{"key":"reps","label":"Reps"}"#)
        #expect(ColumnEditor.totalsNote([words]) == "Add a number column to work out a total, like sets times reps.")
        #expect(ColumnEditor.totalsNote([words, sets, reps]) == "Worked out for each row from the number columns: sets, reps.")
        var d = TrackerDraft()
        d.config.fields = [words]
        #expect(!ColumnEditor.offersTotal(d))
        d.config.fields = [words, sets]
        #expect(ColumnEditor.offersTotal(d))
        d.config.rollups = (0 ..< 16).map { ColumnEditor.newTotal(id: "\($0)") }
        #expect(!ColumnEditor.offersTotal(d))
    }
}
