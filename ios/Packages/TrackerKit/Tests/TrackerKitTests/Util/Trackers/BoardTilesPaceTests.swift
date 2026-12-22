// The pace on the rows and the tiles, and a total counting from its start
// (D-30): check-trackers.mjs' group of that name (docs/ios/port/
// 05-utils-trackers.md §5.9), pinned to Thursday 17 December 2026, noon UTC.

import Foundation
import Testing
@testable import TrackerKit

@Suite struct BoardTilesPaceTests {
    typealias B = PageBench
    static let now = B.utc.make(2026, 11, 17, 12)
    static let later = B.utc.make(2027, 0, 5, 12)
    static func stamp(_ day: String) -> JSONValue { .string(Dates.dayStamp(day)!) }
    private static func p2(_ n: Int) -> String { n < 10 ? "0\(n)" : "\(n)" }

    /// The bench's `num(name, unit, goal, over)`.
    static func num(_ name: String, _ unit: String, _ goal: JSONObject, _ over: JSONObject = [:]) -> TrackerRef {
        B.record("number", name.lowercased(), ([
            "name": .string(name), "inputMethod": "value", "unit": .string(unit), "scale": 0, "visibility": "public",
            "createdAt": "2025-06-01T10:00:00Z", "goal": .object(goal),
        ] as JSONObject).merging(over) { $1 }, did: B.me)
    }
    static func row(_ t: TrackerRef, _ entries: [EntryRef], at now: Date = now, _ ctx: ProjectContext? = nil) -> String {
        B.metric.at(now).row(t, entries, ctx)
    }
    static func tile(_ t: TrackerRef, _ entries: [EntryRef], at now: Date = now, week: Int = 0, _ ctx: ProjectContext? = nil) -> TileModel {
        B.metric.at(now).tile(t, entries, week: week, ctx)
    }

    // MARK: The trackers

    /// 3 before the plan, then 2 a month to August and 1 a month after.
    static let bookDays = [B.day("2025-09-01", 3)] + (1 ... 12).map { B.day("2026-\(p2($0))-10", $0 <= 8 ? 2 : 1) }
    static func booksGoal(drop: [String] = []) -> JSONObject {
        var goal: JSONObject = [
            "type": "reach", "aggregation": "sum", "direction": "increase", "targetValue": 24, "deadline": stamp("2026-12-31"),
            "startDate": stamp("2026-01-01"),
            "checkpoints": [["value": 10, "date": stamp("2026-06-30")], ["value": 20, "name": "Almost there"]],
        ]
        for key in drop { goal[key] = nil }
        return goal
    }
    static let books = num("Books", "books", booksGoal())
    static let weight = num("Weight", "kg", ["type": "reach", "aggregation": "latest", "direction": "decrease", "targetValue": 750,
                                             "deadline": stamp("2026-12-31"), "startDate": stamp("2026-10-01")], ["scale": 1])
    static let reads = [B.day("2026-09-28", 820), B.day("2026-10-15", 800), B.day("2026-11-15", 790), B.day("2026-12-15", 780)]
    static func total(_ n: Int) -> JSONObject {
        ["type": "reach", "aggregation": "sum", "direction": "increase", "targetValue": .int(n), "deadline": stamp("2026-12-10"),
         "startDate": stamp("2026-06-01")]
    }
    static let meditate = num("Meditate", "", total(100), ["inputMethod": "toggle"])
    static let sat = (1 ... 28).map { B.day("2026-06-\(p2($0))", 1) }
    static let pushups = num("Push-ups", "push-ups", total(3000), ["inputMethod": "counter"])
    static let pushed = [B.day("2026-07-01", 500), B.day("2026-12-17", 37)]

    static let sketches = B.record("list", "sketches", [
        "name": "Sketches", "inputMethod": "note", "visibility": "public", "createdAt": "2026-10-20T10:00:00Z", "goal": [
            "type": "reach", "basis": "count", "targetValue": 30, "deadline": stamp("2026-12-31"), "startDate": stamp("2026-11-01"),
            "checkpoints": [["value": 25], ["value": 20, "date": stamp("2026-12-15")], ["value": 10, "date": stamp("2026-11-30")]],
        ],
    ], did: B.me)
    static let notes = ((1 ... 8).map { "2026-11-\(p2($0 * 3))" } + ["2026-12-02", "2026-12-04", "2026-12-08", "2026-12-16"])
        .map { B.entry(["date": .string($0), "value": 1, "note": "A note"], rkey: $0) }
    static let fewer = notes.filter { $0.value["date"] != "2026-12-16" }

    static let piano = B.record("time", "piano", [
        "name": "Piano", "inputMethod": "clock", "visibility": "public", "createdAt": "2026-01-01T10:00:00Z", "categories": [], "goal": [
            "type": "reach", "aggregation": "sum", "direction": "increase", "targetValue": 360_000, "deadline": stamp("2026-12-31"),
            "startDate": stamp("2026-01-01"),
        ],
    ], did: B.me)
    static let sessions = (1 ... 12).map { m in
        let day = "2026-\(p2(m))-05"
        return B.entry(["date": .string(day), "value": .int(7 * 3600), "trackerKind": "time", "startedAt": .string("\(day)T10:00:00Z"),
                        "endedAt": .string("\(day)T17:00:00Z")], rkey: "s\(m)")
    }

    /// A goal over a private column waits for the parts.
    static let form = B.record("dataset", "pushups", [
        "name": "Push-ups", "inputMethod": "form", "visibility": "public", "createdAt": "2026-01-01T10:00:00Z",
        "fields": [["key": "reps", "label": "Reps", "type": "number", "scale": 0, "unit": "reps", "visibility": "private"]], "goal": [
            "type": "reach", "basis": "field", "key": "reps", "aggregation": "sum", "targetValue": 3000, "deadline": stamp("2026-12-31"),
            "startDate": stamp("2026-01-01"),
        ],
    ], did: B.me)
    static let formRows = (1 ... 12).map { m in
        B.entry(["date": .string("2026-\(p2(m))-05"), "trackerKind": "dataset", "fields": [["key": "reps", "value": 200]]], rkey: "r\(m)")
    }

    // MARK: A row: the figure, then the pace

    @Test func theRows() {
        #expect(Self.row(Self.books, Self.bookDays) == "23 of 24 books · on pace")
        #expect(Self.row(Self.books, Array(Self.bookDays.prefix(9))) == "19 of 24 books · 3 books behind the pace")
        // Past its date, the date alone: the row prints the figure.
        #expect(Self.row(Self.books, Self.bookDays, at: Self.later) == "23 of 24 books · past Dec 31, 2026")
        #expect(Self.row(Self.books, Self.bookDays + [B.day("2026-12-14", 2)]) == "25 of 24 books", "met: no pace")
        #expect(Self.row(Self.num("Books", "books", Self.booksGoal(drop: ["deadline", "checkpoints"])), Self.bookDays) == "23 of 24 books")
        #expect(Self.row(Self.num("Books", "books", Self.booksGoal(), ["visibility": "unlisted"]), Self.bookDays)
            == "23 of 24 books · on pace · off your profile", "the pace before who can see it")
        #expect(Self.row(Self.weight, Self.reads) == "78.0 of 75 kg · 1.9 kg behind the pace")
        // Past its date, a row that doesn't print the goal's figure keeps how
        // far off it is.
        #expect(Self.row(Self.meditate, Self.sat) == "Not done yet · 72 days to go, past Dec 10")
        #expect(Self.row(Self.pushups, Self.pushed) == "37 push-ups today · 2,463 push-ups to go, past Dec 10")
        // A journal's row is its last note; the pace follows in its own nouns.
        #expect(Self.row(Self.sketches, Self.notes) == "Last note yesterday · on pace")
        #expect(Self.row(Self.sketches, Self.fewer) == "Last note Dec 8 · 1 note behind the pace")
        #expect(Self.row(Self.piano, Self.sessions) == "Nothing this week · 11h 53m behind the pace")
        #expect(Self.row(Self.form, Self.formRows) == "0 sessions this week", "a private column not read: no pace")
        #expect(Self.row(Self.form, Self.formRows, B.read) == "0 sessions this week · 476 reps behind the pace")
    }

    // MARK: This week's tile: after what is left, as the note, or as the caption

    @Test func theTiles() {
        let books = Self.tile(Self.books, Self.bookDays)
        #expect(books.kind == .bars && books.figure == "23 of 24 books" && books.caption == "")
        #expect(books.note == "1 books to go, on pace" && books.summary == "Books, 23 of 24 books so far, 1 books to go, on pace")
        #expect(Self.tile(Self.books, Array(Self.bookDays.prefix(9))).note == "5 books to go, 3 books behind the pace")
        #expect(Self.tile(Self.books, Self.bookDays, at: Self.later).note == "1 books to go, past Dec 31, 2026")
        // Last week's is its own total, with no pace.
        let last = Self.tile(Self.books, Self.bookDays, week: -1)
        #expect(last.figure == "1 books" && last.note == "" && last.summary == "Books, 1 books last week")
        let archived = Self.tile(Self.num("Books", "books", Self.booksGoal(), ["archivedAt": "2026-12-01T00:00:00Z"]), Self.bookDays)
        #expect(archived.note == "1 books to go" && !archived.summary.contains("pace") && !archived.caption.contains("pace"))

        let weight = Self.tile(Self.weight, Self.reads)
        #expect(weight.kind == .text && weight.figure == "78.0 kg" && weight.note == "1.9 kg behind the pace" && weight.caption == "")
        #expect(weight.summary == "Weight, 78.0 kg, 1.9 kg behind the pace")

        let sat = Self.tile(Self.meditate, Self.sat)
        #expect(sat.kind == .boxes && sat.figure == "0 of 4 days" && sat.note == "72 days to go, past Dec 10" && sat.caption == "")
        #expect(sat.summary == "Meditate, 0 of 4 days done this week, 72 days to go, past Dec 10")

        // A journal's as its caption, capitalised there.
        let few = Self.tile(Self.sketches, Self.fewer), on = Self.tile(Self.sketches, Self.notes)
        #expect(few.kind == .quote && few.note == "" && few.caption == "1 note behind the pace")
        #expect(few.summary == "Sketches, last note Dec 8: A note, 1 note behind the pace")
        #expect(on.caption == "On pace" && on.summary == "Sketches, last note yesterday: A note, on pace")

        let piano = Self.tile(Self.piano, Self.sessions)
        #expect(piano.kind == .bars && piano.value == "0m" && piano.note == "11h 53m behind the pace")
        #expect(piano.summary == "Piano, 0m this week, 11h 53m behind the pace")

        let form = Self.tile(Self.form, Self.formRows), read = Self.tile(Self.form, Self.formRows, B.read)
        #expect(form.kind == .session && form.caption == "" && form.summary == "Push-ups, 0 sessions this week. Last session Dec 5: 200 reps")
        #expect(read.caption == "476 reps behind the pace")
        #expect(read.summary == "Push-ups, 0 sessions this week. Last session Dec 5: 200 reps, 476 reps behind the pace")

        let pushups = Self.tile(Self.pushups, Self.pushed)
        #expect(pushups.kind == .bars && pushups.figure == "37 push-ups" && pushups.note == "Today. 37 push-ups this week")
        #expect(pushups.caption == "2,463 push-ups to go, past Dec 10")
        #expect(pushups.summary == "Push-ups, 37 push-ups this week, 2,463 push-ups to go, past Dec 10")
    }

    // MARK: Counting from its start

    static func filmsGoal(_ over: JSONObject = [:], drop: [String] = []) -> JSONObject {
        var goal: JSONObject = ["type": "reach", "aggregation": "sum", "direction": "increase", "targetValue": 12, "countFrom": "start",
                                "startDate": stamp("2026-11-01"), "deadline": stamp("2027-01-31")]
        goal.merge(over) { $1 }
        for key in drop { goal[key] = nil }
        return goal
    }
    static let watched = [B.day("2026-09-01", 4), B.day("2026-11-05", 1), B.day("2026-11-20", 2), B.day("2026-12-10", 1)]
    static func films(_ goal: JSONObject, _ over: JSONObject = [:]) -> TrackerRef { num("Films", "films", goal, over) }

    @Test func aTotalCountingFromItsStart() {
        let films = Self.films(Self.filmsGoal()), tile = Self.tile(films, Self.watched)
        #expect(tile.figure == "4 of 12 films" && tile.note == "8 films to go, 2 films behind the pace")
        #expect(tile.summary == "Films, 4 of 12 films since Nov 1, 8 films to go, 2 films behind the pace")
        #expect(Self.row(films, Self.watched) == "4 of 12 films · 2 films behind the pace")
        let undated = Self.films(Self.filmsGoal(drop: ["deadline"]))
        #expect(Self.tile(undated, Self.watched).summary == "Films, 4 of 12 films since Nov 1, 8 films to go")
        #expect(Self.row(undated, Self.watched) == "4 of 12 films")
        let all = Self.films(Self.filmsGoal(drop: ["countFrom"])), counted = Self.tile(all, Self.watched)
        #expect(counted.value == "8" && counted.summary == "Films, 8 of 12 films so far, 4 films to go, on pace")
        // With no startDate, since the tracker's own start.
        let made = Self.films(Self.filmsGoal(drop: ["deadline", "startDate"]), ["createdAt": "2026-11-15T10:00:00Z"])
        #expect(Self.tile(made, Self.watched).figure == "3 of 12 films")
        #expect(Self.tile(made, Self.watched).summary == "Films, 3 of 12 films since Nov 15, 9 films to go")
        // A weekly total counts its week, never since.
        let weekly = Self.films(Self.filmsGoal(["targetValue": 3, "period": "week", "scope": "current"], drop: ["deadline"]))
        #expect(Self.tile(weekly, Self.watched + [B.day("2026-12-15", 1)]).summary == "Films, 1 of 3 films this week, 2 films to go")
        // The head says it too.
        let page = B.metric.at(Self.now)
        #expect(page.head(films, Self.watched) == "Since Nov 1|4|of 12 films|8 films to go, 2 films behind the pace for Jan 31, 2027.")
        #expect(page.hero(films, Self.watched).progress?.mark == 0.5 && page.hero(all, Self.watched).label == "So far")
    }
}
