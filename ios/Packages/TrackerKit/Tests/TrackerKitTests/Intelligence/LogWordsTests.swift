// Log in your own words (docs/ios/port/22-foundation-models.md §11.1, §12,
// §16.1): which trackers a note can go to and how each is named to the model,
// what the rules read by themselves, and what each proposal writes or why it
// can't. The table of units is §11.1's.

import Foundation
import Testing
@testable import TrackerKit

@Suite struct LogWordsTests {
    typealias V = StoreVectors
    private static let locale = Locale(identifier: "en_GB")
    private static let now = Date(timeIntervalSince1970: 1_792_246_800) // Sat 17 Oct 2026, 15:20 in London

    private static let trackers: [TrackerRef] = [
        V.row("number", "run", ["name": "Run", "inputMethod": "value", "dimension": "distance", "unit": "m", "scale": 3, "entry": ["max": 50_000_000],
                                "goal": ["type": "reach", "aggregation": "sum", "scope": "week", "targetValue": 20_000_000]]),
        V.row("number", "sleep", ["name": "Sleep", "inputMethod": "rating", "rating": ["min": 1, "max": 5]]),
        V.row("number", "coffee", ["name": "Coffee", "inputMethod": "counter", "unit": "cups"]),
        V.row("number", "weight", ["name": "Weight", "inputMethod": "value", "dimension": "mass", "unit": "g", "scale": 1]),
        V.row("number", "meditate", ["name": "Meditate", "inputMethod": "toggle"]),
        V.row("number", "steps", ["name": "Steps", "inputMethod": "value"]),
        V.row("time", "reading", ["name": "Reading", "inputMethod": "clock", "categories": ["Book", "Article"]]),
        V.row("list", "journal", ["name": "Journal", "inputMethod": "note"]),
        V.row("list", "weather", ["name": "Weather", "inputMethod": "choice", "vocabulary": ["Sunny", "Rain"]]),
        V.row("dataset", "lift", ["name": "Lift", "inputMethod": "form", "fields": [
            ["key": "exercise", "label": "Exercise", "type": "choice", "vocabulary": ["Squat", "Bench"]],
            ["key": "sets", "label": "Sets", "type": "number"], ["key": "reps", "label": "Reps", "type": "number", "required": true],
            ["key": "weight", "label": "Weight", "type": "number", "dimension": "mass", "unit": "g", "scale": 1],
            ["key": "rest", "label": "Rest", "type": "duration", "unit": "h", "scale": 2],
            ["key": "pain", "label": "Pain", "type": "rating", "min": 0, "max": 10, "visibility": "private"],
        ]]),
    ]
    private static let cycling: TrackerRef = {
        var value = OnboardingPresets.preset("workout-ride")?.raw ?? [:]
        value["name"] = "Cycling"
        return V.row("dataset", "cycling", value)
    }()

    private func reading(_ trackers: [TrackerRef] = trackers + [cycling], _ entries: [String: [EntryRef]] = [:], system: UnitSystem = .metric,
                         writable: Bool = true, now: Date = now) -> LogSheetState.Reading {
        LogSheetState.Reading(context: ProjectContext(trackers: trackers, entriesByTracker: entries),
                              load: LoadFacts(status: .ready, loadedAt: Date(timeIntervalSince1970: 1), settledAt: Date(timeIntervalSince1970: 1)), checkinsKnown: true, online: true,
                              writable: writable, now: now, cal: V.london, locale: Self.locale,
                              viewer: UnitsViewer(system: system, did: V.me, locale: Self.locale))
    }

    private func proposed(_ logs: [ProposedLog], _ r: LogSheetState.Reading) -> LogWordsState {
        var state = LogWordsState(r)
        state.propose(LogPlan(logs: logs), suggested: false)
        return state
    }

    private func line(_ tracker: String, _ said: String, _ r: LogSheetState.Reading, day: ProposedLog.Day = .today, category: String? = nil,
                      adds: Bool? = nil) throws -> LogLine {
        let uri = try #require(r.context.trackers.first { $0.rkey == tracker }).uri
        return try #require(proposed([ProposedLog(uri: uri, day: day, said, category: category, adds: adds)], r).lines.first)
    }

    // MARK: The trackers

    @Test func howEachIsNamed() {
        #expect(LogWordsState(reading()).catalog.items.map(\.line) == [
            "t1 Run: distance in km", "t2 Sleep: rating 1 to 5", "t3 Coffee: count of cups", "t4 Weight: weight in kg", "t5 Meditate: done or not done",
            "t6 Steps: amount", "t7 Reading: time spent, categories Book, Article", "t8 Journal: notes", "t9 Weather: one of Sunny, Rain",
            "t10 Lift: form with exercise (Squat, Bench), sets, reps, weight kg, rest in minutes, pain 0 to 10",
            "t11 Cycling: a ride with distance km, moving time h:mm:ss, elevation gain m, average heart rate bpm, cadence rpm",
        ])
        let away = LogWordsState(reading(system: .imperial, writable: false)).catalog.items.map(\.line)
        #expect(away[0] == "t1 Run: distance in mi" && away[3] == "t4 Weight: weight in lb")
        // What can't be written here is never asked for.
        #expect(away[9] == "t10 Lift: form with exercise (Squat, Bench), sets, reps, weight lb, rest in minutes")
    }

    /// Those the log sheet lists, less the games: one in a space is among them,
    /// though Agent access leaves it out.
    @Test func whichAreThere() throws {
        let others: [TrackerRef] = [
            V.row("number", "old", ["name": "Old", "archivedAt": "2026-01-01T00:00:00.000Z"]),
            V.row("number", "posts", ["name": "Posts", "connection": ["collection": "app.bsky.feed.post", "metric": "count"]]),
            V.row("game", "darts", ["name": "Darts"]), V.row("project", "shed", ["name": "Shed"]),
            V.row("number", "kept", space: V.personal, ["name": "Kept", "inputMethod": "counter"]),
            V.row("list", "open", ["name": "Open", "inputMethod": "choice"]), V.row("dataset", "bare", ["name": "Bare", "fields": []]),
        ]
        let catalog = LogWordsState(reading(others)).catalog
        #expect(catalog.items.map(\.name) == ["Kept", "Open"] && catalog.items.map(\.shape) == [.count, .note])
        #expect(AgentInstructions.loggableTrackers(others).contains { $0.rkey == "kept" } == false)
        // More than the model can be told of: what the rules found comes first.
        let all = LogWordsState(reading()).catalog
        #expect(all.cut(to: 3, first: [Self.cycling.uri]).items.map(\.name) == ["Cycling", "Run", "Sleep"])
        #expect(all.cut(to: 20, first: []) == all && all.cut(to: 3, first: [Self.cycling.uri])["t11"]?.name == "Cycling")
    }

    // MARK: What a proposal comes to

    /// §11.1's table.
    @Test func units() throws {
        func run(_ said: String, _ system: UnitSystem = .metric, _ tracker: String = "run") throws -> LogLine {
            try line(tracker, said, reading(system: system))
        }
        func stored(_ line: LogLine) -> Int? { if case .number(let write)? = line.write { write.value } else { nil } }
        for (said, system, tracker, value, figure) in [
            ("5", UnitSystem.metric, "run", 5_000_000, "5 km"), ("3 miles", .metric, "run", 4_828_032, "3 mi"), ("10 kms", .metric, "run", 10_000_000, "10 km"),
            ("5k", .metric, "run", 5_000_000, "5 km"), ("5k", .imperial, "run", 5_000_000, "5 km"), ("5", .imperial, "run", 8_046_720, "5 mi"),
            ("150 lbs", .metric, "weight", 680_389, "150 lb"), ("2 cups", .metric, "coffee", 2, "2 cups"), ("1 cup", .metric, "coffee", 1, "1 cups"),
            ("10k", .metric, "steps", 10_000, "10,000"),
        ] {
            let line = try run(said, system, tracker)
            #expect(stored(line) == value && line.figure == figure && line.problem.isEmpty && line.isOn, "\(said) \(system)")
        }
        for (said, system, tracker, why) in [
            ("60", UnitSystem.imperial, "run", "Over the daily cap of 31.07 mi"),
            ("5 feet", .metric, "run", "Check the unit: you said feet, Run takes kilometres, miles, metres or yards."),
            ("2 mugs", .metric, "coffee", "Check the unit: you said mugs, Coffee counts cups."),
            ("20 km", .metric, "steps", "Check the unit: you said km, Steps has no unit."),
            ("a few", .metric, "run", "Run needs a number, like 12 or 7.5."), ("-2", .metric, "coffee", "Coffee takes 0 or more."),
        ] {
            let line = try run(said, system, tracker)
            #expect(line.problem == why && line.write == nil && !line.isOn, "\(said) \(system)")
        }
    }

    /// More of what the day holds, or its whole, as the log sheet would have it.
    @Test func aDayWithSomethingOnIt() throws {
        let today = V.london.dayKey(Self.now)
        func entry(_ value: Int, _ note: String? = nil) -> EntryRef {
            V.row("entry", today, ["date": .string(today), "value": .int(value), "note": note.map(JSONValue.string) ?? .null])
        }
        let r = reading(Self.trackers, [V.uri("number", "run"): [entry(48_000_000, "Hills")], V.uri("number", "coffee"): [entry(2)],
                                        V.uri("number", "weight"): [entry(700_000)], V.uri("number", "sleep"): [entry(4)]])
        let coffee = try line("coffee", "1", r)
        #expect(coffee.write == .number(.init(call: .logNumber, value: 1, optsDate: today, op: .add)))
        #expect(coffee.hint == "Today has 2 cups already. This adds to it.")
        #expect(try line("coffee", "3", r, adds: false).write == .number(.init(call: .editDay, value: 3, date: today)))
        #expect(try line("coffee", "3", r, adds: false).hint == "Today has 2 cups already. Saving changes it.")
        // The cap is the day's, not the log's. The day's note stays.
        #expect(try line("run", "3", r).problem == "Over the daily cap of 50 km")
        #expect(try line("run", "1", r).write == .number(.init(call: .logNumber, value: 1_000_000, optsDate: today, op: .add, note: .some("Hills"))))
        #expect(try line("weight", "71", r).write == .number(.init(call: .editDay, value: 710_000, date: today)))
        let sleep = try line("sleep", "2", r)
        #expect(sleep.write == .number(.init(call: .editDay, value: 2, date: today)) && sleep.hint == "Today is rated already. Saving changes it.")
        #expect(try line("sleep", "2", r, day: .yesterday).write == .number(.init(call: .logNumber, value: 2, optsDate: "2026-10-16", op: .set)))
    }

    @Test func theOtherKinds() throws {
        let r = reading(), today = "2026-10-17"
        #expect(try line("sleep", "2", r).detail == "2 of 5 · today")
        #expect(try line("sleep", "9", r).problem == "Sleep takes 1 to 5.")
        #expect(try line("meditate", "yes", r, day: .yesterday).detail == "Yes · yesterday")
        #expect(try line("meditate", "maybe", r).problem == "Meditate takes yes or no.")
        #expect(try line("journal", " Felt good ", r).write == .addEntry(text: "Felt good", title: "", choice: nil, date: today))
        #expect(try line("weather", "rain", r).write == .addEntry(text: "", title: "", choice: "Rain", date: today))
        #expect(try line("weather", "snow", r).problem == "Weather takes Sunny or Rain.")
        // A session ends now, or at this time yesterday.
        let book = try line("reading", "45 min", r, category: "book")
        #expect(book.detail == "45m · Book · today")
        #expect(book.write == .addSession(.init(startedAt: "2026-10-17T13:35:00.000Z", endedAt: "2026-10-17T14:20:00.000Z", durationSeconds: 2700),
                                          category: "Book", note: nil))
        let before = try line("reading", "1h 30m", r, day: .yesterday)
        #expect(before.write == .addSession(.init(startedAt: "2026-10-16T12:50:00.000Z", endedAt: "2026-10-16T14:20:00.000Z", durationSeconds: 5400),
                                            category: nil, note: nil))
        #expect(try line("reading", "a while", r).problem == "Say how long, like 45 min or 1h 30m.")
        #expect(try line("reading", "30 hours", r).problem == "A session can’t be a whole day or more.")
        // One that began before midnight is that day's.
        #expect(try line("reading", "45", reading(now: Date(timeIntervalSince1970: 1_792_192_800))).when == "Friday 16 October")
    }

    @Test func aRow() throws {
        let uri = V.uri("dataset", "lift")
        func lift(_ answers: [(String, String)], _ r: LogSheetState.Reading) throws -> LogLine {
            try #require(proposed([ProposedLog(uri: uri, answers: answers.map { .init($0.1, column: $0.0) })], r).lines.first)
        }
        let row = try lift([("reps", "8"), ("weight", "60 kg"), ("exercise", "squat"), ("rest", "45 min"), ("pain", "2")], reading())
        #expect(row.figure == "Squat · 8 · 60.0 kg · 0.75 h · 2")
        guard case .addRow(let fields, "2026-10-17", "")? = row.write else { Issue.record("no row"); return }
        #expect(fields.map(\.raw) == [["key": "exercise", "choice": "Squat"], ["key": "reps", "value": 8], ["key": "weight", "value": 600_000],
                                      ["key": "rest", "value": 75], ["key": "pain", "value": 2]])
        #expect(try lift([("weight", "60")], reading()).problem == "Fill in Reps to log this row.")
        #expect(try lift([("reps", " ")], reading()).problem == "Fill in something to log this row.")
        // Its column locked since it was proposed.
        #expect(try lift([("reps", "8"), ("pain", "2")], reading(writable: false)).problem
            == "Pain is kept in your private space, which isn’t available here.")
        let ride = try #require(proposed([ProposedLog(uri: Self.cycling.uri, answers: [.init("20 km", column: "distance"), .init("52:10", column: "moving")])],
                                         reading()).lines.first)
        #expect(ride.figure == "20 km · 52:10 · 23.0 km/h")
        // What the note left out is there to fill in, all but what can't be kept here.
        var part = LogWordsState(reading(writable: false))
        part.propose(LogPlan(logs: [ProposedLog(uri: uri, answers: [.init("8", column: "reps")])]), suggested: false)
        #expect(part.lines[0].log.answers.map { "\($0.column) \($0.text)" } == ["exercise ", "sets ", "reps 8", "weight ", "rest "])
        part.setAnswer(0, "weight", "60 kg")
        #expect(part.lines[0].figure == "8 · 60.0 kg")
    }

    // MARK: The sheet

    @Test func goingOverThem() throws {
        let r = reading(), run = V.uri("number", "run"), coffee = V.uri("number", "coffee")
        var state = LogWordsState(r)
        #expect(!state.isRead && !state.canLog)
        state.propose(LogPlan(logs: [.init(uri: run, "5 feet"), .init(uri: coffee, "2"), .init(uri: "at://gone", "1")],
                              left: [.init("felt meh"), .init("went for it", uri: run)]), suggested: true)
        #expect(state.isRead && state.isSuggested && state.lines.count == 2 && state.logLabel == "Log 1")
        #expect(state.left.map(state.words) == ["Not logged: “felt meh”. No tracker matches.", "Not logged: “went for it”. It doesn’t say what to log for Run."])
        // What is typed over is read again, and a switch can't log what can't be.
        state.setOn(0, true)
        #expect(!state.lines[0].isOn && state.label(state.lines[0], state.lines[0].log.answers[0]) == "Run")
        state.setAnswer(0, "", "5 km")
        #expect(state.lines[0].isOn && state.logLabel == "Log 2")
        state.setDay(0, .yesterday)
        state.setOn(1, false)
        #expect(state.lines[0].detail == "5 km · yesterday" && state.logLabel == "Log 1" && state.writes.map(\.tracker.uri) == [run])
        state.setOn(0, false)
        #expect(!state.canLog && state.logLabel == "Log")
        // One of two was refused: it stays, and isn't logged with the other again.
        var part = proposed([ProposedLog(uri: run, "5"), ProposedLog(uri: coffee, "2")], r)
        part.logged([0])
        #expect(part.writes.map(\.line) == [1] && part.logLabel == "Log 1")
        // Archived meanwhile, and the other gone.
        state.setOn(0, true)
        state.update(reading([V.row("number", "run", ["name": "Run", "archivedAt": "2026-10-17T00:00:00.000Z"])]))
        #expect(state.lines.map(\.problem) == ["Run is archived. Unarchive it to log again."] && !state.canLog)
        state.reword()
        #expect(!state.isRead && state.lines.isEmpty && state.left.isEmpty)
    }

    /// The day turns with the sheet up: "today" is the day it is pressed.
    @Test func theDayTurns() throws {
        var state = proposed([ProposedLog(uri: V.uri("number", "coffee"), "2")], reading())
        state.update(reading(now: Self.now.addingTimeInterval(86400)))
        guard case .number(let write)? = state.lines.first?.write else { Issue.record("nothing"); return }
        #expect(write.optsDate == "2026-10-18")
    }

    /// A model's own additions are left out.
    @Test func onlyWhatWasSaid() {
        let catalog = LogWordsState(reading()).catalog, journal = V.uri("list", "journal"), lift = V.uri("dataset", "lift")
        let plan = LogPlan(logs: [.init(uri: journal, "Felt good"), .init(uri: journal, "A wonderful day"), .init(uri: V.uri("number", "run"), "5 km"),
                                  .init(uri: V.uri("number", "run"), "5 km"), .init(uri: "at://none", "1"), .init(uri: lift, answers: [.init("8", column: "reps")])],
                           left: [.init("felt  Good"), .init("call mum"), .init(" ")])
        let kept = plan.said(in: "Ran 5k, felt good", catalog: catalog)
        #expect(kept.logs.map(\.uri) == [journal, V.uri("number", "run"), lift] && kept.left == [.init("felt  Good")])
    }

    // MARK: Read by rules alone

    private func quick(_ note: String) -> [String] {
        let state = LogWordsState(reading())
        let plan = QuickParse.plan(note, state.catalog)
        func name(_ uri: String?) -> String { state.catalog.items.first { $0.uri == uri }?.name ?? "-" }
        return plan.logs.map { log in
            let said = log.answers.map { $0.column.isEmpty ? $0.text : "\($0.column)=\($0.text)" } + (log.category.map { [$0] } ?? [])
            return "\(name(log.uri)): \(said.joined(separator: ", "))\(log.day == .yesterday ? " (yesterday)" : "")"
        } + plan.left.map { "left \(name($0.uri)): \($0.words)" }
    }

    @Test func aPlainNote() {
        for (note, lines) in [
            ("ran 5k and slept badly, 2 coffees", ["Run: 5 k", "Sleep: 2", "Coffee: 2"]),
            ("Ran 5k, slept badly", ["Run: 5 k", "Sleep: 2"]),
            ("Ran 3 miles yesterday, had a coffee", ["Run: 3 miles (yesterday)", "Coffee: 1"]),
            ("Yesterday I ran 10 km and drank two cups of coffee", ["Run: 10 km (yesterday)", "Coffee: 2 cups (yesterday)"]),
            ("Meditated. Read a book for 45 minutes", ["Meditate: yes", "Reading: 45 minutes, Book"]),
            ("reading 1 hour and 20 min", ["Reading: 1 hour 20 min"]), ("Read for half an hour", ["Reading: 30 min"]),
            ("sleep 4/5", ["Sleep: 4"]), ("slept 3 out of 5", ["Sleep: 3"]), ("Slept great", ["Sleep: 5"]),
            ("weighed 71,4 kg", ["Weight: 71,4 kg"]), ("1,250 steps", ["Steps: 1,250"]),
            ("journal: Felt good about it", ["Journal: Felt good about it"]), ("rain", ["Weather: Rain"]),
            ("didn't meditate", ["Meditate: no"]), ("2 mugs of coffee", ["Coffee: 2 mugs"]),
            ("Bench 60 kg, 3 sets, 8 reps", ["Lift: exercise=Bench, sets=3, reps=8, weight=60 kg"]),
            ("cycled 20 km in 52:10", ["Cycling: distance=20 km, moving=52:10"]), ("cycling 30", ["Cycling: distance=30"]),
        ] {
            #expect(quick(note) == lines, "\(note)")
        }
    }

    /// What it can't tell is set aside, never made up.
    @Test func whatItLeaves() {
        #expect(quick("went running, felt meh") == ["left Run: went running", "left -: felt meh"])
        #expect(quick("called mum") == ["left -: called mum"])
        #expect(quick("didn't run") == ["left Run: didn't run"])
        #expect(quick("slept") == ["left Sleep: slept"])
        #expect(quick("") == [] && quick(" , and ") == [])
    }

    /// All of it: typed to written.
    @Test func typedToWritten() {
        let r = reading()
        var state = LogWordsState(r)
        state.propose(QuickParse.plan("Ran 5k, slept badly and 2 coffees", state.catalog), suggested: false)
        #expect(state.lines.map { "\($0.name) · \($0.detail)" } == ["Run · 5 km · today", "Sleep · 2 of 5 · today", "Coffee · 2 cups · today"])
        #expect(state.logLabel == "Log 3" && !state.isSuggested)
    }

    @Test func itsWords() {
        #expect(IntelligenceWords.logged(1) == "Logged 1 entry" && IntelligenceWords.logged(3) == "Logged 3 entries")
        #expect(IntelligenceWords.withoutTheModel(.preparing, language: "English", .iPad) == "Apple Intelligence is still getting ready on this iPad.")
        #expect(IntelligenceWords.withoutTheModel(.languageUnsupported, language: "Welsh", .iPhone) == "Apple Intelligence doesn’t read notes in Welsh yet.")
        for state in [IntelligenceState.ready, .notThisDevice, .unknown] {
            #expect(IntelligenceWords.withoutTheModel(state, language: "English", .iPhone) == nil)
        }
    }
}
