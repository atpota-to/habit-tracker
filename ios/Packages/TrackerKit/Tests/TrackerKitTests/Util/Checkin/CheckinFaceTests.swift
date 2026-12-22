// What the check-in's screen draws around an input (docs/ios/port/
// 11-screens-home-checkin.md §4.2 to §4.4, §4.6; `src/screens/checkin/
// Checkin.jsx`), over the bench's preview account.

import Foundation
import Testing
@testable import TrackerKit

@Suite struct CheckinFaceTests {
    typealias T = CheckinFlowTests

    let TODAY = CheckinBench.TODAY, NOW = CheckinBench.NOW
    let us = CheckinFlowTests.flow()
    let a: CheckinFlowAccount

    init() throws { a = try CheckinFlowAccount() }

    private func face(_ name: String, _ status: QueueStatus = .ask, date: String = CheckinBench.TODAY, running: RunningClock? = nil,
                      desktop: Bool = false, pending: Bool = false) throws -> CheckinFace {
        let t = try a.tracker(name)
        return CheckinFace(us, .init(item: SequenceItem(uri: t.uri, tracker: t, status: status), occurrence: nil, entries: a.entries(t),
                                     date: date, today: TODAY, running: running, desktop: desktop, hasPendingNote: pending))
    }

    // MARK: The card

    @Test func anAmount() throws {
        let phone = try face("Run"), pad = try face("Run", desktop: true)
        #expect(phone.name == "Run" && phone.kind == .amount && !phone.offProfile)
        #expect(phone.meta == "This week: 14.1 of 20 km" && phone.question == "How far did you run?" && phone.hint == nil)
        #expect(phone.noLabel == "No run today" && phone.laterLabel == "Later" && phone.noteLabel == "Add a note")
        #expect(phone.footHint == "Drag the number, or tap it to type" && pad.footHint == nil)
        // The no takes the note's place on a phone; the undo strip offers it.
        #expect(phone.takesNote && !phone.showsNote && pad.showsNote)
        #expect(try face("Run", pending: true).noteLabel == "Edit the note")
        #expect(try face("Run", .answered, pending: true).noteLabel == "Add a note")
    }

    @Test func aRating() throws {
        let mood = try face("Mood")
        #expect(mood.offProfile && mood.showsNote && mood.noLabel == nil && mood.footHint == nil)
        #expect(mood.hint == "Tap an answer to log it and move on.")
        #expect(try face("Mood", desktop: true).hint == "Pick one to log it and move on.")
    }

    @Test func aWorkout() throws {
        #expect(try face("Strength").footHint == "Each lift is saved as its own row")
        #expect(try face("Strength").meta == "2 of 3 this week")
        // Reviewing, the rows are its own.
        #expect(try face("Strength", .answered).footHint == nil)
    }

    @Test func aCardGoneBackTo() throws {
        let no = try face("Run", .skipped)
        #expect(no.reviewing && no.hint == "You said no run today." && no.noLabel == nil && !no.takesNote && no.laterLabel == "Next")
        #expect(try face("Mood", .skipped).hint == "You said not today.")
        #expect(try face("Water", .logged).hint == "Logged earlier today. Change it here if you like.")
        #expect(try face("Run", .answered).noLabel == "No run today")
        #expect(try face("Run", .logged).noLabel == nil)
    }

    @Test func aCatchUp() throws {
        let night = "2026-10-17"
        #expect(try face("Run", date: night).noLabel == "No run yesterday")
        #expect(try face("Run", date: night).hint == "It’s logged for Saturday.")
        #expect(try face("Water", .logged, date: night).hint == "Logged on Saturday. Change it here if you like.")
        #expect(try face("Mood", date: night).question == "How was yesterday, overall?")
        #expect(try face("Run", .skipped, date: night).hint == "You said no run yesterday.")
    }

    /// Stop is a running clock's answer, so there is no no.
    @Test func aRunningClock() throws {
        let reading = try a.tracker("Reading")
        func clock(_ at: String) -> RunningClock { RunningClock(trackerUri: reading.uri, startedAt: at) }
        let mine = try face("Reading", running: clock("2026-10-18T18:40:00Z"))
        #expect(mine.clockRunning && mine.noLabel == nil)
        let earlier = try face("Reading", date: "2026-10-17", running: clock("2026-10-18T07:00:00Z"))
        #expect(!earlier.clockRunning && earlier.noLabel == "No reading yesterday")
    }

    @Test func words() throws {
        #expect(CheckinFace.position(.init(total: 6, current: 3, done: [])) == "Question 3 of 6" && CheckinFace.position(nil) == nil)
        #expect(CheckinFlow.screenName(try a.checkin("evening")) == "Evening check-in")
        #expect(CheckinFlow.screenName(CheckinDef(raw: ["id": "x"])) == "Your check-in" && CheckinFlow.screenName(nil) == "Check-in")
    }

    // MARK: The queue

    @Test func theQueue() throws {
        let b = try CheckinFlowAccount("evening:3"), record = try b.occurrence("evening-\(TODAY)-1")
        let items = us.sequenceFor(try b.checkin("evening"), occurrence: record, trackers: b.trackers, entriesByTracker: b.entriesByTracker,
                                   later: [], day: TODAY)
        let current = try #require(items.first { $0.status == .ask })
        let rows = items.map {
            us.queueRow($0, current: current, occurrence: record, entries: b.entries($0.tracker), date: TODAY, today: TODAY, running: nil)
        }
        #expect(rows.map(\.state) == [.done, .done, .done, .current, .todo, .todo])
        #expect(rows.map(\.name) == ["Water", "Stretch", "Mood", "Run", "Strength", "Garden log"])
        #expect(rows.prefix(3).map(\.reading) == ["8 of 8", "Done", "Good"] && rows[3].reading == nil && rows[4].reading == nil)
        #expect(rows[2].color == .plum)
    }

    // MARK: The context

    @Test func aRatingsWeek() throws {
        let mood = try a.tracker("Mood"), panels = us.contextPanels(mood, kind: .rating, entries: a.entries(mood), date: TODAY, today: TODAY)
        #expect(panels.map(\.title) == ["Mood, this week", "Your note yesterday"])
        #expect(panels[0].note == "Average 3.3. Yesterday: Good." && panels[1].text == "Long day, good dinner with Sam.")
        guard case .line(let week, 1, 5) = panels[0].kind else { return #expect(Bool(false), "a line from 1 to 5") }
        #expect(week.values == [3, 4, 2, 3, 4, 4, nil] && week.todayEmpty)
        #expect(us.weekFigure(mood, kind: .rating, 4) == "Good")
    }

    @Test func otherWeeks() throws {
        let run = try a.tracker("Run"), stretch = try a.tracker("Stretch"), strength = try a.tracker("Strength")
        guard case .bars(let week)? = us.contextPanels(run, kind: .amount, entries: a.entries(run), date: TODAY, today: TODAY).first?.kind
        else { return #expect(Bool(false), "bars") }
        #expect(week.values.last == .some(nil) && us.weekFigure(run, kind: .amount, 6.1) == "6.1 km")
        #expect(us.weekFigure(run, kind: .time, 42) == "42m")
        // No bars for a week with nothing in it, nor a yes or no's on a Monday.
        #expect(us.contextPanels(run, kind: .amount, entries: [], date: TODAY, today: TODAY).isEmpty)
        let kept = [T.entry("a", ["date": "2026-10-19", "value": 1]), T.entry("b", ["date": "2026-10-20", "value": 0])]
        func days(_ date: String) -> [String?] { us.contextPanels(stretch, kind: .yesno, entries: kept, date: date, today: date).map(\.text) }
        #expect(days("2026-10-19").isEmpty && days("2026-10-20") == ["Done 1 of 1 day so far."])
        #expect(days("2026-10-22") == ["Done 1 of 3 days so far."])
        #expect(us.contextPanels(strength, kind: .workout, entries: a.entries(strength), date: TODAY, today: TODAY).isEmpty)
    }

    // MARK: Nothing to ask

    private func words(_ phase: CheckinFlowEngine.Phase, _ nothing: CheckinFlowEngine.Nothing? = nil, online: Bool = true,
                       reminds: Bool = false) -> CheckinNotAsking? {
        CheckinNotAsking(phase, nothing, online: online, reminds: reminds, now: NOW, flow: us)
    }

    @Test func notLoaded() {
        #expect(words(.loading) == nil && words(.ready) == nil)
        let failed = words(.unloaded), offline = words(.unloaded, online: false)
        #expect(failed?.title == "Your trackers didn’t load" && failed?.text == "Check the connection and try again.")
        #expect(failed?.alert == true && failed?.isLive == true && failed?.saysLoadFailed == true)
        #expect(failed?.buttons == [.init(label: "Try again", press: .tryAgain, isPrimary: true), .init(label: "Home", press: .home, isPrimary: false)])
        #expect(offline?.text == "They load when you’re back online." && offline?.buttons == [.init(label: "Home", press: .home, isPrimary: true)])
        #expect(words(.unread)?.title == "Your check-ins haven’t loaded yet")
        #expect(words(.unread)?.text == "This device couldn’t read them just now.")
        #expect(words(.unread, online: false)?.text == "You’re offline, so this device can’t read them yet.")
    }

    @Test func notHere() {
        let lost = words(.lost), missing = words(.missing), empty = words(.empty), paused = words(.nothing, .init(paused: true))
        #expect(lost?.title == "This check-in couldn’t be saved" && lost?.text == "Try again, or leave and come back to it later.")
        #expect(lost?.alert == true && lost?.isLive == false && lost?.buttons.map(\.press) == [.tryAgain])
        #expect(missing?.title == "This check-in isn’t here" && missing?.text == "It may have been deleted.")
        #expect(missing?.buttons == [.init(label: "See your check-ins", press: .checkins, isPrimary: true)] && missing?.alert == false)
        #expect(empty?.title == "Nothing to ask in this check-in" && empty?.buttons == [.init(label: "Change what it asks", press: .setup, isPrimary: true)])
        #expect(empty?.text == "Its trackers are archived, auto-tracked or gone. Choose what it asks in its settings.")
        #expect(paused?.title == "This check-in is paused" && paused?.text == "It won’t ask until you resume it.")
        #expect(paused?.buttons == [.init(label: "Open its settings", press: .setup, isPrimary: true)])
    }

    @Test func nothingNow() {
        func text(_ nothing: CheckinFlowEngine.Nothing?, reminds: Bool = false) -> String? { words(.nothing, nothing, reminds: reminds)?.text }
        func next(_ day: String, _ hm: String) -> CheckinFlowEngine.Nothing { .init(next: CheckinBench.at(day, hm)) }
        #expect(words(.nothing, nil)?.title == "Nothing to ask right now" && words(.nothing, nil)?.buttons.map(\.press) == [.home])
        #expect(text(nil) == "There’s nothing more to ask today.")
        #expect(text(.init(logged: true)) == "Everything it asks is logged today.")
        #expect(text(next(TODAY, "21:15")) == "It asks next at 21:15.")
        #expect(text(next("2026-10-19", "20:30"), reminds: true) == "It asks next at 20:30 tomorrow. This device will remind you.")
        #expect(text(next("2026-10-21", "08:00")) == "It asks next at 08:00 on Wednesday.")
    }

    // MARK: The note sheet

    /// `NoteSheet.jsx`.
    @Test func aNote() throws {
        func words(_ name: String, _ status: QueueStatus = .ask) throws -> CheckinNoteWords {
            let t = try a.tracker(name)
            return CheckinNoteWords(SequenceItem(uri: t.uri, tracker: t, status: status))
        }
        let mood = try words("Mood"), run = try words("Run"), logged = try words("Run", .answered)
        #expect(mood.title == "A note on Mood" && mood.description == "It’s saved with your answer." && mood.save == "Keep the note")
        #expect(!mood.isPublic && mood.privacy == "The note is off your profile, like the answer.")
        // A no keeps no note.
        #expect(run.description == "It’s saved with your answer. Saying no drops it." && run.isPublic)
        #expect(run.privacy == "The note is public, like the answer.")
        #expect(logged.description == nil && logged.save == "Save the note")
        var nameless = try a.tracker("Run")
        nameless.value["name"] = "  "
        #expect(CheckinNoteWords(SequenceItem(uri: nameless.uri, tracker: nameless, status: .answered)).title == "A note on this answer")
    }
}
