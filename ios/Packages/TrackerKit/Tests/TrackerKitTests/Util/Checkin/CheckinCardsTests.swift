// The check-in's inputs (docs/ios/port/11-screens-home-checkin.md §4.5;
// `src/screens/checkin/CardInput.jsx`): the amount, the count, the time, last
// session's rows, and the cards that are a line and one button. The words and
// figures expected are what CardInput.jsx draws from the same records (run in
// Node), the bench's evening of Sunday 18 October 2026.

import Foundation
import Testing
@testable import TrackerKit

@Suite struct CheckinCardsTests {
    typealias T = CheckinFlowTests

    let TODAY = CheckinBench.TODAY
    let a: CheckinFlowAccount
    let us = CheckinFlowTests.flow()

    init() throws { a = try CheckinFlowAccount() }

    // MARK: An amount

    @Test func anAmountStartsWhereItReachesTheGoal() throws {
        let run = try a.tracker("Run")
        var card = AmountCard(us, run, entries: a.entries(run), date: TODAY)
        #expect(card.value == 5.9 && card.step == 0.1 && card.decimals == 1)
        #expect(card.lower == 0 && card.upper == nil)
        #expect(card.unit == "km" && card.label == "Run, in km")
        #expect(card.picks.map(\.label) == ["5 km", "5.9 km", "10 km"])
        #expect(card.log() == .number(5.9, stored: nil))
    }

    /// "No" on an amount is the real no (D-2), so a 0 says so until it isn't one.
    @Test func aZeroIsNeverLogged() throws {
        let run = try a.tracker("Run")
        var card = AmountCard(us, run, entries: a.entries(run), date: TODAY)
        card.value = 0
        #expect(!card.saysZero)
        #expect(card.log() == nil && card.saysZero)
        card.value = 0
        #expect(card.saysZero)
        card.value = 0.1
        #expect(!card.saysZero && card.log() == .number(0.1, stored: nil))
    }

    private func measured(_ over: KeyValuePairs<String, JSONValue?> = [:]) -> TrackerRef {
        T.with(T.made("number", ["name": "Run", "inputMethod": "value", "dimension": "distance", "unit": "m", "scale": 3,
                                 "visibility": "public",
                                 "presets": [["id": "a", "label": "5 km", "value": 5_000_000, "op": "set"],
                                             ["id": "b", "label": "10 km", "value": 10_000_000, "op": "set"]]]), over)
    }

    @Test func aMeasuredAmountKeepsItsStoredFigure() {
        let run = measured(), ran = [T.entry("a", ["date": "2026-10-17", "value": 6_100_000])]
        var card = AmountCard(T.owner(run), run, entries: ran, date: TODAY)
        #expect(card.value == 6.1 && card.unit == "km" && card.decimals == 2)
        #expect(card.log() == .number(6.1, stored: 6_100_000))
        card.value = 5
        #expect(card.log() == .number(5, stored: 5_000_000))
        card.value = 5.25
        #expect(card.log() == .number(5.25, stored: nil))
    }

    /// The account's Units choice arriving under the card moves the figure,
    /// never re-reads it.
    @Test func anAmountFollowsTheUnits() {
        let run = measured(["entry": ["min": 1_000_000, "max": 42_195_000]]), ran = [T.entry("a", ["date": "2026-10-17", "value": 6_100_000])]
        var card = AmountCard(T.owner(run), run, entries: ran, date: TODAY)
        #expect(card.lower == 1 && card.upper == 42.195)
        card.update(T.owner(run, .imperial), run, entries: ran, date: TODAY)
        #expect(card.unit == "mi" && card.label == "Run, in mi" && card.value == 3.79)
        #expect(card.picks.map(\.label) == ["3.11 mi", "6.21 mi"])
        #expect(card.log() == .number(3.79, stored: 6_100_000))
        card.update(T.owner(run), run, entries: ran, date: TODAY)
        #expect(card.value == 6.1)
        // A figure typed by hand goes through the integer it would be stored as.
        card.value = 8
        card.update(T.owner(run, .imperial), run, entries: ran, date: TODAY)
        #expect(card.value == 4.97)
    }

    // MARK: A count

    @Test func counts() throws {
        let water = try a.tracker("Water")
        #expect(CheckinFlow.countStart(water, [], date: TODAY) == 0)
        #expect(CheckinFlow.countStart(water, [T.entry("a", ["date": .string(TODAY), "value": 5])], date: TODAY) == 5)
        #expect(CheckinFlow.countStep(water) == 1 && us.countTarget(water) == "of 8")
        #expect(CheckinFlow.countLabel(water) == "Water, glasses today")
        #expect(CheckinFlow.countLabel(T.with(water, ["unit": nil])) == "Water today")
        #expect(CheckinFlow.countStep(T.with(water, ["entry": ["step": 5]])) == 5)
        #expect(CheckinFlow.countStep(T.with(water, ["entry": ["step": 0]])) == 1)
        #expect(us.countTarget(T.with(water, ["goal": nil])) == nil)
    }

    @Test func notePrompts() throws {
        #expect(CheckinFlow.notePrompt(try a.tracker("Garden log")) == "A line for garden log")
        #expect(CheckinFlow.notePrompt(T.made("list", [:])) == "A line for today")
        // A sigma that ends a word, as JS lowers it.
        #expect(CheckinFlow.notePrompt(T.made("list", ["name": "ΗΜΕΡΟΛΟΓΙΟΣ"])) == "A line for ημερολογιος")
        #expect(CheckinNotAsking.opening("ΒΡΑΔΥ ΜΑΣ") == "Opening βραδυ μας")
    }

    // MARK: A time

    private func session(_ rkey: String, _ minutes: Int, _ category: String? = "Fiction", _ day: String = CheckinBench.TODAY) -> EntryRef {
        var e = T.entry(rkey, ["date": .string(day), "value": .int(minutes * 60)])
        if let category { e.value["choice"] = .string(category) }
        return e
    }

    @Test func aClockCard() throws {
        let reading = try a.tracker("Reading")
        var card = TimeCard(us, reading, answered: [], date: TODAY, today: TODAY, reviewing: false, running: nil)
        func face(_ entries: [EntryRef] = [], running: RunningClock? = nil, other: TimeCard.OtherClock? = nil) -> TimeCard.Face {
            card.face(us, reading, entries: entries, answered: [], date: TODAY, today: TODAY, reviewing: false, running: running, other: other)
        }
        #expect(card.mode == .clock && card.category == CheckinFlow.categories(reading).first)
        #expect(face() == .clock(line: "Nothing yet today"))
        #expect(face([session("a", 66), session("b", 9, nil, "2026-10-17")]) == .clock(line: "1h 06m today"))
        #expect(face(other: TimeCard.OtherClock(name: "Study", seconds: 2520)) == .clock(line: "Starting it stops Study at 42m."))
        let clock = RunningClock(trackerUri: reading.uri, startedAt: "2026-10-18T18:40:00.000Z", category: "Non-fiction")
        card.follow(us, reading, date: TODAY, running: clock)
        #expect(card.category == "Non-fiction")
        #expect(face(running: clock) == .running(line: "Since 19:40", category: "Non-fiction"))
        card.show(.amount)
        #expect(face() == .amount(logLabel: "Log 30m", back: .clock))
        #expect(TimeCard.backLabel(.clock) == "Use the clock instead" && TimeCard.amountLabel(reading) == "Reading, in minutes")
        #expect(card.answer == .time(seconds: 1800, category: "Non-fiction"))
        card.minutes = 0
        #expect(face() == .amount(logLabel: "Log", back: .clock) && card.answer == nil)
    }

    /// A clock started now can't belong to last night, and one begun this
    /// morning isn't its answer.
    @Test func aTimeForAnotherDay() throws {
        let reading = try a.tracker("Reading"), clock = RunningClock(trackerUri: reading.uri, startedAt: "2026-10-18T07:30:00Z", category: "Fiction")
        let card = TimeCard(us, reading, answered: [], date: "2026-10-17", today: TODAY, reviewing: false, running: clock)
        #expect(card.face(us, reading, entries: [], answered: [], date: "2026-10-17", today: TODAY, reviewing: false, running: clock, other: nil)
            == .amount(logLabel: "Log 30m", back: nil))
    }

    @Test func aLoggedTime() throws {
        let reading = try a.tracker("Reading"), mine = [session("a", 40), session("b", 26, nil)]
        var card = TimeCard(us, reading, answered: mine, date: TODAY, today: TODAY, reviewing: true, running: nil)
        func face() -> TimeCard.Face {
            card.face(us, reading, entries: mine, answered: mine, date: TODAY, today: TODAY, reviewing: true, running: nil, other: nil)
        }
        #expect(face() == .logged([RepeatCard.Row(id: "a", name: "Fiction", detail: "40m"), RepeatCard.Row(id: "b", name: "Session", detail: "26m")]))
        card.show(.amount)
        #expect(card.minutes == 66)
        #expect(face() == .amount(logLabel: "Save 1h 06m", back: .logged) && TimeCard.backLabel(.logged) == "Cancel")
    }

    @Test func minutePicks() { #expect(TimeCard.minutePicks.map(\.label) == ["15m", "30m", "1h"]) }

    // MARK: Rows to repeat or keep

    @Test func theLastSessionAgain() throws {
        let strength = try a.tracker("Strength"), entries = a.entries(strength)
        let card = try #require(us.repeatCard(strength, entries: entries, answered: [], date: TODAY, today: TODAY, reviewing: false))
        #expect(card.title == "Same as Thursday?" && card.primary == "Log the same again" && card.change == "Change it first" && !card.keeps)
        #expect(card.rows.map(\.name) == ["Squat", "Bench"] && card.rows.map(\.detail) == ["5 × 5 · 80 kg", "5 × 5 · 55 kg"])
        #expect(card.answer == .rows(card.entries.map { T.values($0).map(\.raw) }))
        #expect(us.repeatCard(strength, entries: [], answered: [], date: TODAY, today: TODAY, reviewing: false) == nil)
    }

    @Test func ownRowsAreKept() throws {
        let done = try CheckinFlowAccount("evening:done"), t = try done.tracker("Strength")
        let mine = try us.occurrenceEntries(done.occurrence("evening-\(TODAY)-1"), tracker: t, entries: done.entries(t))
        let card = try #require(us.repeatCard(t, entries: done.entries(t), answered: mine, date: TODAY, today: TODAY, reviewing: true))
        #expect(card.title == "What you logged" && card.primary == "Keep it" && card.change == "Change it" && card.keeps)
        #expect(card.entries == mine)
    }

    /// A workout's rows read as their one-line figure (P8.5).
    @Test func aWorkoutsRows() throws {
        let t = WorkoutFixtures.workout("run")
        let metric = try #require(us.repeatCard(t, entries: WorkoutFixtures.runs, answered: [], date: "2026-10-15", today: "2026-10-15", reviewing: false))
        #expect(metric.title == "Same as yesterday?")
        #expect(metric.rows.map(\.name) == ["Run", "Run 2"])
        #expect(metric.rows.map(\.detail) == ["5 km · 25:00 · 5:00 /km", "3 km · 16:00 · 5:20 /km"])
        let miles = T.flow(system: .imperial).repeatCard(t, entries: Array(WorkoutFixtures.runs.prefix(4)), answered: [], date: TODAY, today: TODAY, reviewing: false)
        #expect(miles?.rows.map(\.detail) == ["6.34 mi · 52:10 · 8:14 /mi"])
    }

    // MARK: A line and one button

    @Test func projects() throws {
        let t = try a.tracker("Kitchen reno")
        func step(_ id: String, _ title: String, order: Int?, done: Bool = false, linked: Bool = false) -> MilestoneStatus {
            var raw: JSONObject = ["id": .string(id), "title": .string(title)]
            if let order { raw["order"] = .int(order) }
            return MilestoneStatus(milestone: Milestone(raw: raw), done: done, linked: linked)
        }
        let steps = [step("d", "Lights", order: 3), step("a", "Plan", order: 0, done: true), step("b", "Run 100 km", order: 1, linked: true), step("c", "Tiles", order: 2)]
        #expect(CheckinFlow.projectCard(t, steps: steps, reviewing: false)
            == LineCard(text: "Next step: Tiles", button: "Mark Tiles done", press: .step(id: "c")))
        #expect(CheckinFlow.projectCard(t, steps: Array(steps[1 ... 2]), reviewing: false)
            == LineCard(text: "No step to tick off here. Its page has every step.", button: "Open Kitchen reno", press: .open))
        #expect(CheckinFlow.projectCard(t, steps: steps, reviewing: true)
            == LineCard(text: "A step is ticked off. Change steps on its page.", button: "Keep it", press: .keep))
    }

    @Test func games() {
        let darts = T.made("game", ["name": "Darts"])
        func card(_ date: String, _ reviewing: Bool = false) -> LineCard { us.gameCard(darts, date: date, today: TODAY, reviewing: reviewing) }
        #expect(card(TODAY) == LineCard(text: "Scores are kept on its page. A game you log there today counts here.", button: "Open Darts", press: .open))
        #expect(card("2026-10-17").text == "Scores are kept on its page. A game you log there for yesterday counts here.")
        #expect(card(TODAY, true) == LineCard(text: "Played today. Scores are on its page.", button: "Keep it", press: .keep))
        #expect(card("2026-10-17", true).text == "Played yesterday. Scores are on its page.")
        #expect(card("2026-10-15", true).text == "Played on Thursday. Scores are on its page.")
    }
}
