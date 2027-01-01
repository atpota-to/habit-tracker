// The week that ended, in figures, and what may be written of it
// (docs/ios/port/22-foundation-models.md §11.3, §16.1). Each figure is the
// tracker's own engine's, so these hold which one is asked and the words
// around it.

import Foundation
import Testing
@testable import TrackerKit

@Suite struct WeekFactsTests {
    typealias V = StoreVectors
    private static let locale = Locale(identifier: "en_GB")
    /// Tuesday 13 October 2026 in London: the week before ran from the 5th to
    /// the 11th.
    private static let now = Date(timeIntervalSince1970: 1_791_882_000)

    private func entry(_ day: Int, _ value: JSONObject) -> EntryRef {
        var raw: JSONObject = ["date": .string("2026-10-\(day < 10 ? "0" : "")\(day)")]
        raw.merge(value) { $1 }
        return V.row("entry", "e\(day)-\(abs(value.hashValue))", raw)
    }

    private func facts(_ trackers: [(TrackerRef, [EntryRef])], system: UnitSystem = .metric, checkins: CheckinsValue? = nil,
                       occurrences: [OccurrenceRecord] = [], now: Date = now) -> WeekFacts {
        WeekFacts(ProjectContext(trackers: trackers.map(\.0), entriesByTracker: Dictionary(uniqueKeysWithValues: trackers.map { ($0.0.uri, $0.1) }),
                                 partsState: PartsState()),
                  checkins: checkins, occurrences: occurrences, now: now, cal: V.london, locale: Self.locale,
                  viewer: UnitsViewer(system: system, did: V.me, locale: Self.locale))
    }

    private func line(_ tracker: TrackerRef, _ entries: [EntryRef], system: UnitSystem = .metric) -> String? {
        facts([(tracker, entries)], system: system).facts.first?.line
    }

    private static let run = V.row("number", "run", [
        "name": "Run", "inputMethod": "value", "dimension": "distance", "unit": "m", "scale": 3,
        "goal": ["type": "reach", "aggregation": "sum", "period": "week", "scope": "current", "targetValue": 15_000_000],
    ])

    @Test func numbers() {
        let runs = [entry(4, ["value": 9_000_000]), entry(5, ["value": 5_000_000]), entry(7, ["value": 5_200_000]), entry(11, ["value": 4_000_000]),
                    entry(12, ["value": 8_000_000])]
        #expect(line(Self.run, runs) == "Run: 3 days, 14.20 km, goal 15 km a week, 0.80 km short")
        #expect(line(Self.run, runs, system: .imperial) == "Run: 3 days, 8.82 mi, goal 9.32 mi a week, 0.50 mi short")
        #expect(line(Self.run, runs + [entry(9, ["value": 1_000_000])]) == "Run: 4 days, 15.20 km, goal 15 km a week, reached")
        // Nothing that week, whatever is on either side of it.
        #expect(line(Self.run, [runs[0], runs[4]]) == nil)
        let weight = V.row("number", "weight", ["name": "Weight", "inputMethod": "value", "dimension": "mass", "unit": "g", "scale": 1])
        #expect(line(weight, [entry(6, ["value": 712_000]), entry(9, ["value": 708_000])]) == "Weight: 2 days, last 70.8 kg")
        let water = V.row("number", "water", ["name": "Water", "inputMethod": "counter", "unit": "glasses"])
        #expect(line(water, [entry(6, ["value": 6]), entry(7, ["value": 7])]) == "Water: 2 days, 13 glasses")
        var daily = water
        daily.value["goal"] = ["type": "reach", "aggregation": "latest", "period": "day", "targetValue": 8]
        #expect(line(daily, [entry(6, ["value": 6]), entry(7, ["value": 7])]) == "Water: 2 days, average 6.5 glasses")
        let posts = V.row("number", "posts", ["name": "Posts", "unit": "posts", "connection": ["collection": "app.bsky.feed.post", "metric": "count"]])
        #expect(line(posts, [entry(6, ["value": 3, "auto": true]), entry(7, ["value": 2, "auto": true])]) == "Posts: 2 days, 5 posts")
    }

    @Test func ratingsAndYeses() {
        let sleep = V.row("number", "sleep", ["name": "Sleep", "inputMethod": "rating", "rating": ["min": 1, "max": 5]])
        #expect(line(sleep, [(5, 4), (6, 2), (7, 4), (8, 3)].map { entry($0.0, ["value": .int($0.1)]) })
            == "Sleep: 4 days, average 3.3 of 5, lowest on Tuesday (2)")
        // No one lowest.
        #expect(line(sleep, [(5, 4), (6, 2), (7, 2)].map { entry($0.0, ["value": .int($0.1)]) }) == "Sleep: 3 days, average 2.7 of 5")
        let stretch = V.row("number", "stretch", ["name": "Stretch", "inputMethod": "toggle",
                                                  "goal": ["type": "streak", "cadence": ["frequency": "weekly", "timesPerPeriod": 3]]])
        #expect(line(stretch, [entry(5, ["value": 1]), entry(6, ["value": 0]), entry(8, ["value": 1])])
            == "Stretch: 2 of 7 days, goal 3 times a week, 1 short")
        #expect(line(stretch, [entry(6, ["value": 0])]) == nil)
    }

    @Test func theOthers() {
        let reading = V.row("time", "reading", ["name": "Reading", "inputMethod": "clock", "categories": ["Book", "Article"]])
        #expect(line(reading, [entry(5, ["value": 9000, "choice": "Book"]), entry(5, ["value": 4200, "choice": "Article"]), entry(7, ["value": 1800, "choice": "Book"])])
            == "Reading: 2 days, 4h 10m, mostly Book")
        #expect(line(reading, [entry(5, ["value": 1800, "choice": "Book"])]) == "Reading: 1 day, 30m")
        let weather = V.row("list", "weather", ["name": "Weather", "inputMethod": "choice", "vocabulary": ["Sunny", "Rain"]])
        #expect(line(weather, [entry(5, ["value": 1, "choice": "Rain"]), entry(6, ["value": 1, "choice": "Sunny"]), entry(7, ["value": 1, "choice": "Rain"])])
            == "Weather: 3 picks, mostly Rain")
        let darts = V.row("game", "darts", ["name": "Darts"])
        #expect(line(darts, [entry(5, ["result": "win"]), entry(6, ["result": "loss"])]) == "Darts: 2 matches, 1 won")
        #expect(line(V.row("dataset", "lift", ["name": "Lift", "fields": [["key": "sets", "label": "Sets", "type": "number"]]]),
                     [entry(5, ["fields": []]), entry(5, ["fields": []])]) == "Lift: 2 rows")
        let shed = V.row("project", "shed", ["name": "Shed", "milestones": [["id": "a", "title": "Floor", "done": true, "doneAt": "2026-10-06T10:00:00.000Z"],
                                                                         ["id": "b", "title": "Roof", "done": true, "doneAt": "2026-10-12T10:00:00.000Z"]]])
        #expect(line(shed, []) == "Shed: 1 step done")
        var value = OnboardingPresets.preset("workout-run")?.raw ?? [:]
        value["name"] = "Running"
        let running = V.row("dataset", "running", value)
        func row(_ day: Int, _ metres: Int) -> EntryRef { entry(day, ["fields": [["key": "distance", "value": .int(metres)]]]) }
        #expect(line(running, [row(5, 10_200_000), row(7, 9_000_000), row(7, 8_300_000)]) == "Running: 3 runs, 27.5 km")
    }

    @Test func checkinsAndTheWeek() {
        let checkins = CheckinsValue(raw: ["checkins": [["id": "am", "name": "Morning"], ["id": "pm", "name": "Evening"]]])
        func occurrence(_ id: String, _ day: String, done: Bool = true) -> OccurrenceRecord {
            OccurrenceRecord(rkey: "\(id)-\(day)-1", value: [
                "checkin": .string(id), "date": .string(day), "startedAt": .string("\(day)T08:00:00.000Z"),
                "finishedAt": done ? .string("\(day)T08:02:00.000Z") : .null,
            ])
        }
        let facts = facts([(Self.run, [entry(5, ["value": 5_000_000])])], checkins: checkins,
                          occurrences: [occurrence("pm", "2026-10-05"), occurrence("pm", "2026-10-11"), occurrence("pm", "2026-10-12"),
                                        occurrence("am", "2026-10-06", done: false)])
        #expect(facts.facts.map(\.line).last == "Evening check-in: 2 days" && facts.facts.count == 2)
        #expect(facts.monday == "2026-10-05" && facts.dates == "5 Oct to 11 Oct")
        // On its Sunday the week isn't over; on the Monday after, it is.
        #expect(self.facts([], now: Self.now.addingTimeInterval(-2 * 86400)).monday == "2026-09-28")
        #expect(self.facts([], now: Self.now.addingTimeInterval(-86400)).monday == "2026-10-05" && self.facts([]).isEmpty)
    }

    /// The card lists the busiest four, as the person has them.
    @Test func whichItLists() {
        let counted = (1...6).map { n in
            (V.row("number", "t\(n)", ["name": .string("T\(n)"), "inputMethod": "counter"]), (5..<5 + [1, 4, 2, 5, 1, 3][n - 1]).map { entry($0, ["value": 1]) })
        }
        #expect(facts(counted).main.map(\.name) == ["T2", "T3", "T4", "T6"] && facts(counted).facts.count == 6)
        var archived = counted
        archived[1].0.value["archivedAt"] = "2026-10-12T00:00:00.000Z"
        #expect(facts(archived).main.map(\.name) == ["T1", "T3", "T4", "T6"])
    }

    @Test func whatWasWritten() {
        let journal = V.row("list", "journal", ["name": "Journal", "inputMethod": "composer"])
        let long = String(repeating: "long ", count: 100)
        let facts = facts([(journal, [entry(5, ["value": 1, "title": "Monday", "note": "Slept  in.\nWalked."]), entry(8, ["value": 1, "note": .string(long)])]),
                           (Self.run, [entry(6, ["value": 1_000_000, "note": "Hills"]), entry(12, ["value": 1_000_000, "note": "After"])])])
        #expect(facts.notes.map(\.name) == ["Journal", "Run", "Journal"] && facts.notes[1].line == "Run: Hills")
        #expect(facts.notes[2].text == "Monday Slept in. Walked." && facts.notes[0].text.count == 280)
    }

    // MARK: What is written of it

    private var week: WeekFacts {
        facts([(Self.run, [entry(5, ["value": 5_000_000]), entry(7, ["value": 5_200_000]), entry(11, ["value": 4_000_000])]),
               (V.row("number", "water", ["name": "Water", "inputMethod": "counter"]), [entry(6, ["value": 12])])])
    }

    @Test func itsFigures() {
        #expect(week.signature == "Run: 3 days, 14.20 km, goal 15 km a week, 0.80 km short\nWater: 1 day, 12")
        for (text, holds) in [("You ran 14.2 km over three days.", true), ("You ran 14 km.", false), ("You ran 14.20 km.", true), ("You ran 14.02 km.", false), ("You ran on four days.", false),
                              ("One more run would have done it.", true), ("You were 0.8 km short of 15 km.", true), ("Water twice.", false)] {
            #expect(WeekReflection.numberGuard(text, week) == holds, "\(text)")
        }
    }

    @Test func whatIsKept() {
        let kept = WeekReflection.accept(notes: ["You ran 14.2 km over 3 days!", "You ran 20 km.", "Water came to 12 on one day", "water came to 12 on one day."],
                                         question: "What would make a third glass easy?", facts: week)
        #expect(kept == WeekReflection(notes: ["You ran 14.2 km over 3 days.", "Water came to 12 on one day."], question: "What would make a third glass easy?"))
        // A question with a figure of its own isn't asked.
        #expect(WeekReflection.accept(notes: kept?.notes ?? [], question: "Could you run 30 km?", facts: week)?.question == nil)
        // One sentence of two lines isn't the week.
        #expect(WeekReflection.accept(notes: ["You ran 14.2 km.", "You ran 99 km."], question: "", facts: week) == nil)
        let one = facts([(Self.run, [entry(5, ["value": 5_000_000])])])
        #expect(WeekReflection.accept(notes: ["You ran once."], question: "", facts: one)?.notes == ["You ran once."])
        #expect(WeekReflection.accept(notes: [], question: "How was it?", facts: one) == nil)
    }

    @Test func whatTheDeviceKeeps() throws {
        let kept = KeptReflection(WeekReflection(notes: ["You ran."], question: nil), of: week)
        let read = try JSONDecoder().decode(KeptReflection.self, from: JSONEncoder().encode(kept))
        #expect(read == kept && read.isOf(week))
        // A log added to it since, and the week after.
        #expect(!kept.isOf(facts([(Self.run, [entry(5, ["value": 5_000_000])])])))
        #expect(!kept.isOf(facts([], now: Self.now.addingTimeInterval(7 * 86400))))
    }
}
