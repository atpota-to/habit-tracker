import Foundation
import Testing
@testable import TrackerKit

/// 04 §5.4 (scripts/check-checkin-flow.mjs on the preview account, with the
/// labelled Run presets, 04 correction 10), check-home's route row, and the
/// `js-checkin-flow-*.json` rows of checkinFlow.js.
@Suite struct CheckinFlowTests {
    typealias X = JSCheckinFlowFixture
    typealias F = JSAnalyticsFixture

    let flow = X.flow
    let gb = X.flowGB
    static let cal = X.london
    static let today = "2026-10-18"
    static let sunday = today
    static let monday = "2026-10-19"
    /// Sunday 18 October 2026, 20:20.
    static let now = cal.make(2026, 9, 18, 20, 20)
    static let monAM = cal.make(2026, 9, 19, 7, 30)

    private func entry(_ value: JSONObject, rkey: String = "e") -> EntryRef {
        X.entryRef(rkey: rkey, value: value)
    }

    // MARK: - Card kinds

    @Test func cardKinds() throws {
        let a = try X.account("artboard")
        let kinds = try ["Water", "Stretch", "Mood", "Run", "Weight", "Strength", "Garden log", "Reading", "Kitchen reno"].map {
            CheckinFlow.cardKind(try a.tracker($0))
        }
        #expect(kinds == [.count, .yesno, .rating, .amount, .amount, .workout, .note, .time, .project])
        let choice = X.trackerRef(.list, ["name": "Lunch", "inputMethod": "choice", "vocabulary": [" Soup ", "Salad", "Soup", ""]])
        #expect(CheckinFlow.cardKind(choice) == .choice)
        #expect(CheckinFlow.vocabulary(choice) == ["Soup", "Salad"])
        #expect(CheckinFlow.cardKind(X.trackerRef(.list, ["inputMethod": "choice"])) == .note)
        #expect(CheckinFlow.cardKind(X.trackerRef(.game, [:])) == .game)
        #expect(CardKind.allCases.count == 10)
        #expect(CheckinFlow.appendingKinds == [.note, .choice, .workout, .time])
        #expect(CheckinFlow.ratingOptions(try a.tracker("Mood")).map(\.label) == ["Awful", "Low", "Okay", "Good", "Great"])
        #expect(CheckinFlow.ratingOptions(X.trackerRef(.number, [:])).map(\.value) == [1, 2, 3, 4, 5])
        #expect(CheckinFlow.ratingOptions(X.trackerRef(.number, ["rating": ["min": 0, "max": 20]])).map(\.value) == Array(0...9))
        #expect(CheckinFlow.ratingOptions(X.trackerRef(.number, ["rating": ["min": 3, "max": 2]])).map(\.value) == Array(3...7))
        #expect(CheckinFlow.step(try a.tracker("Run")) == 0.1)
        #expect(CheckinFlow.step(try a.tracker("Water")) == 1)
        #expect(CheckinFlow.step(X.trackerRef(.number, ["scale": 3])) == 0.001)
        #expect(CheckinFlow.step(X.trackerRef(.number, ["scale": 9])) == 0.000001)
        #expect(CheckinFlow.step(X.trackerRef(.number, [:])) == 1)
    }

    // MARK: - The question, the hint, the real no

    @Test func theQuestionTheHintTheRealNo() throws {
        let a = try X.account("artboard")
        let run = try a.tracker("Run"), mood = try a.tracker("Mood"), garden = try a.tracker("Garden log")
        #expect(CheckinFlow.question(run) == "How far did you run?")
        #expect(CheckinFlow.question(mood) == "How was today, overall?")
        let plain = { (substrate: Substrate, value: JSONObject) in X.trackerRef(substrate, ["name": "Sleep"].merging(value) { $1 }) }
        #expect(CheckinFlow.question(plain(.number, ["inputMethod": "rating"])) == "How was sleep today?")
        #expect(CheckinFlow.question(plain(.number, ["inputMethod": "value", "unit": "hours"])) == "How many hours today?")
        #expect(CheckinFlow.question(plain(.number, ["inputMethod": "toggle"])) == "Sleep today?")
        #expect(CheckinFlow.question(X.trackerRef(.project, ["name": "Kitchen reno"])) == "Any progress on kitchen reno?")
        #expect(CheckinFlow.noLabel(run) == "No run today")
        #expect(CheckinFlow.noLabel(try a.tracker("Strength")) == "No training today")
        #expect(CheckinFlow.noLabel(garden) == "Nothing today")
        #expect(CheckinFlow.noLabel(mood) == nil)
        #expect(CheckinFlow.noLabel(try a.tracker("Stretch")) == nil)
        #expect(CheckinFlow.noLabel(try a.tracker("Water")) == nil)
        #expect(CheckinFlow.noLabel(try a.tracker("Reading")) == "No reading today")
        // 04 correction 4: the name is small for every kind.
        #expect(CheckinFlow.noLabel(X.trackerRef(.dataset, ["name": "Yoga", "fields": [["key": "pose", "type": "text"]]])) == "No yoga today")
        #expect(CheckinFlow.takesNote(.rating) && CheckinFlow.takesNote(.amount) && !CheckinFlow.takesNote(.note) && !CheckinFlow.takesNote(.project))
        #expect(!CheckinFlow.takesNote(.game))
        #expect(CheckinFlow.hint(.rating) == "Tap an answer to log it and move on.")
        #expect(CheckinFlow.hint(.rating, desktop: true) == "Pick one to log it and move on.")
        #expect(CheckinFlow.hint(.yesno, desktop: true) == "Pick one to log it.")
        #expect(CheckinFlow.hint(.choice, desktop: true) == "Pick one to log it.")
        #expect(CheckinFlow.hint(.yesno) == "Tap to log it.")
        #expect(CheckinFlow.question(plain(.number, ["inputMethod": "rating"]), kind: .rating, day: "yesterday") == "How was sleep yesterday?")
        #expect(CheckinFlow.question(plain(.list, ["inputMethod": "note"]), kind: .note, day: "Thursday") == "Anything for sleep on Thursday?")
        #expect(CheckinFlow.question(garden, kind: .note, day: "yesterday") == "Anything from the garden yesterday?")
        #expect(CheckinFlow.question(run, kind: .amount, day: "yesterday") == run.tracker.prompt)
        let prompt = { (text: String) in X.trackerRef(nil, ["prompt": .string(text)]) }
        #expect(CheckinFlow.question(prompt("Today, how did it go?"), kind: .note, day: "Thursday") == "On Thursday, how did it go?")
        #expect(CheckinFlow.question(prompt("Did you run today? TODAY!"), kind: .note, day: "Thursday") == "Did you run on Thursday? On Thursday!")
        #expect(CheckinFlow.noLabel(run, kind: .amount, day: "yesterday") == "No run yesterday")
        #expect(CheckinFlow.noLabel(garden, kind: .note, day: "Thursday") == "Nothing on Thursday")
        let skipped = flow.answerReading(run, kind: .amount, answer: AnswerInput(status: .skipped, date: "2026-10-17", today: Self.today))
        #expect(skipped.value == "No run yesterday")
        #expect(CheckinFlow.question(plain(.number, ["inputMethod": "toggle"]), kind: .yesno, day: "today") == "Sleep today?")
        #expect(CheckinFlow.keysLine(rating: 5)
            == "Keys: 1 to 5 answers, \u{2190} goes back, N adds a note, L saves it for later, Esc leaves. You can turn keys off in Settings.")
        #expect(CheckinFlow.keysLine(note: false) == "Keys: \u{2190} goes back, L saves it for later, Esc leaves. You can turn keys off in Settings.")
        #expect(CheckinFlow.keysLine(reviewing: true)
            == "Keys: \u{2190} goes back, N adds a note, L goes to the next, Esc leaves. You can turn keys off in Settings.")
        #expect(CheckinFlow.hint(.amount) == nil)
        #expect(CheckinFlow.hint(.note, dayLabel: "Sunday") == "It\u{2019}s logged for Sunday.")
        #expect(CheckinFlow.footHint(.amount, run) == "Drag the number, or tap it to type")
        #expect(CheckinFlow.footHint(.workout, try a.tracker("Strength"), rows: 2) == "Each lift is saved as its own row")
        #expect(CheckinFlow.footHint(.workout, try a.tracker("Strength"), rows: 1) == nil)
    }

    // MARK: - The card header

    @Test func theCardHeader() throws {
        let a = try X.account("artboard")
        let meta = { (name: String) throws -> String? in
            let t = try a.tracker(name)
            return flow.cardMeta(t, kind: CheckinFlow.cardKind(t), entries: a.entries(t), date: Self.today)
        }
        #expect(try meta("Run") == "This week: 14.1 of 20 km")
        #expect(try meta("Strength") == "2 of 3 this week")
        #expect(try meta("Water") == "Goal 8 a day")
        #expect(try meta("Stretch") == "5-day streak")
        #expect(try meta("Garden log") == "Last note Thursday")
        #expect(try meta("Weight") == nil)
        #expect(try meta("Reading") == nil)
        #expect(try meta("Kitchen reno") == "5 of 9 steps")
        #expect(flow.cardMeta(try a.tracker("Water"), kind: .count, entries: [], date: Self.today) == "Goal 8 a day")
    }

    // MARK: - Quick picks and where an amount starts

    @Test func quickPicksAndWhereAnAmountStarts() throws {
        let a = try X.account("artboard")
        let run = try a.tracker("Run"), weight = try a.tracker("Weight"), water = try a.tracker("Water")
        let reaching = [QuickPick(value: 5, label: "5 km"), QuickPick(value: 5.9, label: "5.9 km", sub: "reaches 20"), QuickPick(value: 10, label: "10 km")]
        #expect(flow.amountPicks(run, a.entries(run), date: Self.today) == reaching)
        // The same with 59 logged today: the reaching pick leaves today out.
        let with59 = a.entries(run) + [entry(["date": "2026-10-18", "value": 59], rkey: "today")]
        #expect(flow.amountPicks(run, with59, date: Self.today) == reaching)
        #expect(flow.amountStart(run, with59, date: Self.today) == 5.9)
        #expect(flow.amountPicks(weight, a.entries(weight), date: Self.today) == [])
        #expect(flow.countPicks(water) == [QuickPick(value: 6, label: "6"), QuickPick(value: 8, label: "8", sub: "your goal"),
                                           QuickPick(value: 10, label: "10")])
        var twenty = water
        twenty.value["goal"] = .object((water.value["goal"]?.objectValue ?? [:]).merging(["targetValue": 20]) { $1 })
        #expect(flow.countPicks(twenty) == [QuickPick(value: 15, label: "15"), QuickPick(value: 20, label: "20", sub: "your goal"),
                                            QuickPick(value: 25, label: "25")])
        #expect(flow.amountStart(run, a.entries(run), date: Self.today) == 5.9)
        #expect(flow.amountStart(weight, a.entries(weight), date: Self.monday) == 71.4)
        let fresh = X.trackerRef(.number, ["name": "Swim", "inputMethod": "value", "unit": "km", "scale": 1])
        #expect(flow.amountStart(fresh, [], date: Self.today) == 0)
        var picked = fresh
        picked.value["presets"] = [["id": "b", "label": "2 km", "value": 20, "op": "set"], ["id": "a", "label": "1 km", "value": 10, "op": "set"]]
        #expect(flow.amountStart(picked, [], date: Self.today) == 1)
        #expect(flow.amountStart(picked, [X.entryRef(rkey: "", value: ["date": "2026-10-12", "value": 15])], date: Self.today) == 1.5)
        let d = try X.account("evening:done")
        let dRun = try d.tracker("Run")
        #expect(flow.amountStart(dRun, d.entries(dRun), date: Self.today) == 5.9)
        #expect(flow.amountPicks(dRun, d.entries(dRun), date: Self.today)[1] == QuickPick(value: 5.9, label: "5.9 km", sub: "reaches 20"))
        #expect(CheckinFlow.weeklySumGoal(run) == 20)
        #expect(CheckinFlow.dailyTarget(run) == nil)
        #expect(CheckinFlow.dailyTarget(water) == 8)
        #expect(abs(flow.weekSum(run, a.entries(run), date: Self.today) - 14.1) < 1e-9)
        #expect(flow.weekSum(run, a.entries(run), date: Self.today, excludeDate: "2026-10-17") == 8)
    }

    // MARK: - The workout card

    @Test func theWorkoutCard() throws {
        let a = try X.account("artboard")
        let strength = try a.tracker("Strength")
        let es = a.entries(strength)
        let prev = try #require(CheckinFlow.lastSessionBefore(es, date: Self.today))
        #expect(prev.date == "2026-10-15")
        #expect(flow.sameAsTitle(prev.date, today: Self.today) == "Same as Thursday?")
        #expect(flow.sameAsTitle("2026-10-17", today: Self.today) == "Same as yesterday?")
        #expect(JSCoreFixture.loose(gb.sameAsTitle("2026-10-01", today: Self.today)) == "Same as 1 October?")
        let rows = flow.sessionRows(strength, prev.rows)
        #expect(rows.map { [$0.name, $0.detail] } == [["Squat", "5 \u{D7} 5 \u{B7} 80 kg"], ["Bench", "5 \u{D7} 5 \u{B7} 55 kg"]])
        #expect(rows.map(\.id) == prev.rows.map(\.rkey))
        // 04 §5.4's three rows: a row naming only its exercise has no detail.
        let only = X.entryRef(rkey: "x0", value: ["date": "2026-10-15", "fields": [["key": "exercise", "text": "Squat"]]])
        let three = flow.sessionRows(strength, [only] + prev.rows)
        #expect(three.map { [$0.name, $0.detail] } == [["Squat", ""], ["Squat", "5 \u{D7} 5 \u{B7} 80 kg"], ["Bench", "5 \u{D7} 5 \u{B7} 55 kg"]])
        #expect(three.map(\.id) == ["x0"] + prev.rows.map(\.rkey))
        let fields = strength.tracker.fields ?? []
        #expect(flow.rowDetail(fields, prev.rows[0]) == "Squat \u{B7} 5 \u{D7} 5 \u{B7} 80 kg")
        #expect(flow.rowDetail(fields, prev.rows[0], skipKey: "exercise") == "5 \u{D7} 5 \u{B7} 80 kg")
        let renamed = prev.rows.map { e in X.entryRef(rkey: "other", value: e.value) }
        #expect(CheckinFlow.sameRows(prev.rows, renamed))
        #expect(!CheckinFlow.sameRows(prev.rows, Array(prev.rows.prefix(1))))
        #expect(!CheckinFlow.sameRows([], []))
        let without = try #require(CheckinFlow.lastSessionBefore(es, date: Self.today, exclude: prev.rows.map(\.rkey)))
        #expect(without.date < prev.date)
    }

    // MARK: - This week and the last note

    @Test func thisWeekAndTheLastNote() throws {
        let a = try X.account("artboard")
        let mood = try a.tracker("Mood")
        let w = flow.weekSeries(mood, a.entries(mood), date: Self.today)
        #expect(w.labels == ["M", "T", "W", "T", "F", "S", "Today"])
        #expect(w.longLabels == ["Monday", "Tuesday", "Wednesday", "Thursday", "Friday", "Saturday", "Today"])
        #expect(w.values == [3, 4, 2, 3, 4, 4, nil])
        #expect(w.todayEmpty && w.todayIndex == 6 && w.beforeWord == "Yesterday")
        #expect(flow.ratingWeekNote(mood, w) == "Average 3.3. Yesterday: Good.")
        let note = try #require(CheckinFlow.lastNoteBefore(a.entries(mood), date: Self.today))
        #expect(note.text == "Long day, good dinner with Sam." && note.date == "2026-10-17")
        #expect(flow.noteTitle(note.date, date: Self.today) == "Your note yesterday")
        #expect(flow.noteTitle("2026-10-15", date: Self.today) == "Your note on Thursday")
        #expect(flow.noteTitle("2026-09-01", date: Self.today) == "Your last note")
        let reading = try a.tracker("Reading")
        #expect(flow.weekSeries(reading, a.entries(reading), date: Self.today).values == [40, nil, 55, 30, nil, 80, 66])
        #expect(flow.weekSeries(mood, a.entries(mood), date: "2026-10-14").labels == ["M", "T", "Today"])
        // Last night's catch-up, on Monday: the week's last bar is Sunday, not Today.
        let cw = flow.weekSeries(mood, a.entries(mood), date: Self.sunday, today: Self.monday)
        #expect([cw.labels[cw.todayIndex], cw.longLabels[cw.todayIndex], cw.beforeWord] == ["S", "Sunday", "Saturday"])
        #expect(flow.ratingWeekNote(mood, cw) == "Average 3.3. Saturday: Good.")
        let tw = flow.weekSeries(mood, a.entries(mood), date: Self.sunday, today: Self.sunday)
        #expect([tw.labels[tw.todayIndex], tw.beforeWord] == ["Today", "Yesterday"])
        // An invalid date: an empty series.
        #expect(flow.weekSeries(mood, a.entries(mood), date: "x") == WeekSeries())
    }

    // MARK: - Days in words

    @Test func daysInWords() {
        #expect(flow.dayWord(Self.today, today: Self.today) == "today")
        #expect(flow.dayWord("2026-10-17", today: Self.today) == "yesterday")
        #expect(flow.dayWord("2026-10-15", today: Self.today) == "Thursday")
        #expect(gb.dayWord("2026-10-12", today: Self.today) == "Monday")
        #expect(JSCoreFixture.loose(gb.dayWord("2026-10-11", today: Self.today)) == "11 October")
        #expect(JSCoreFixture.loose(flow.dayWord("2026-10-11", today: Self.today)) == "October 11")
        #expect(JSCoreFixture.loose(gb.dayWord("2026-10-20", today: Self.today)) == "20 October")
        #expect(flow.dayWord("x", today: Self.today) == "")
        #expect(JSCoreFixture.loose(gb.longDate(Self.today)) == "Sunday 18 October")
        #expect(flow.queueTitle(Self.today, today: Self.today, now: Self.now) == "Tonight")
        #expect(flow.queueTitle(Self.today, today: Self.today, now: Self.cal.make(2026, 9, 18, 7, 0)) == "This morning")
        #expect(flow.queueTitle("2026-10-17", today: Self.today, now: Self.monAM) == "Last night")
    }

    @Test func runOfDays() {
        let stretch = X.trackerRef(.number, ["name": "Stretch", "inputMethod": "toggle"])
        let kept = (13...17).map { entry(["date": .string("2026-10-\($0)"), "value": 1], rkey: "s\($0)") }
        #expect(flow.runOfDays(kept, date: Self.today) == 5)
        #expect(flow.cardMeta(stretch, kind: .yesno, entries: kept, date: Self.today) == "5-day streak")
        let gap = [entry(["date": "2026-10-18", "value": 1]), entry(["date": "2026-10-17", "value": 1]), entry(["date": "2026-10-16", "value": 0])]
        #expect(flow.runOfDays(gap, date: Self.today) == 2)
        // JS `while (d && kept.has(d))`: an empty day is never a run, even
        // when an entry is dated "".
        #expect(flow.runOfDays([entry(["date": "", "value": 1])], date: "") == 0)
    }

    /// A daily toggle kept for years: the JS looks each day up in a Set, so
    /// the run is linear in its length (review 2h2 r1: a list scan made it
    /// quadratic, about 2 s a call here at 3000 days).
    @Test func aLongRunIsCountedInLinearTime() {
        let stretch = X.trackerRef(.number, ["name": "Stretch", "inputMethod": "toggle"])
        let kept = (0..<3000).map { i in
            entry(["date": .string(Self.cal.dayKey(Self.cal.make(2026, 9, 18 - i, 12))), "value": 1], rkey: "s\(i)")
        }
        let started = ContinuousClock.now
        let n = flow.runOfDays(kept, date: Self.today)
        let meta = flow.cardMeta(stretch, kind: .yesno, entries: kept, date: Self.today)
        let took = ContinuousClock.now - started
        #expect(n == 3000)
        #expect(meta == "3000-day streak")
        #expect(took < .seconds(1), "took \(took)")
    }

    // MARK: - Which occurrence opens (P3.4)

    @Test func whichOccurrenceOpens() throws {
        let a = try X.account("artboard")
        #expect(flow.resolveOccurrence(try a.checkin("evening"), now: Self.now, ctx: a.ctx("evening"), healthDevice: nil)
            == .start(date: Self.today, n: 1))
        let r2 = flow.resolveOccurrence(try a.checkin("morning"), now: Self.now, ctx: a.ctx("morning"), healthDevice: nil)
        #expect(r2 == .summary(rkey: "morning-\(Self.today)-1", date: Self.today))
        guard case .none = flow.resolveOccurrence(try a.checkin("mood-sample"), now: Self.now, ctx: a.ctx("mood-sample"), healthDevice: nil) else {
            Issue.record("a paused check-in has nothing to ask")
            return
        }
        let b = try X.account("evening:2")
        #expect(flow.resolveOccurrence(try b.checkin("evening"), now: Self.now, ctx: b.ctx("evening"), healthDevice: nil)
            == .resume(rkey: "evening-\(Self.today)-1", date: Self.today, n: 1))
        let d = try X.account("evening:done")
        guard case .resume = flow.resolveOccurrence(try d.checkin("evening"), now: Self.now, ctx: d.ctx("evening"), healthDevice: nil) else {
            Issue.record("finished with a card for later: carry on with it")
            return
        }
        // D1b: last night's Later, before noon; after noon it is gone.
        #expect(flow.resolveOccurrence(try d.checkin("evening"), now: Self.monAM, ctx: d.ctx("evening"), healthDevice: nil)
            == .resume(rkey: "evening-\(Self.sunday)-1", date: Self.sunday, n: 1))
        guard case .start = flow.resolveOccurrence(try d.checkin("evening"), now: Self.cal.make(2026, 9, 19, 12, 30), ctx: d.ctx("evening"),
                                                   healthDevice: nil) else {
            Issue.record("after noon tonight starts early")
            return
        }
        #expect(flow.summaryOccurrence(checkinId: "evening", records: d.records, today: Self.today)?.rkey == "evening-\(Self.today)-1")
        #expect(flow.summaryOccurrence(checkinId: "evening", records: a.records, today: Self.today)?.rkey == "evening-2026-10-17-1")
        #expect(flow.summaryOccurrence(checkinId: "nope", records: a.records, today: Self.today) == nil)

        // A count check-in whose trackers are all logged today never starts one more.
        let c = try X.account("count")
        let weighIn = try c.checkin("weigh-in")
        #expect(flow.resolveOccurrence(weighIn, now: Self.now, ctx: c.ctx("weigh-in"), healthDevice: nil) == .none(next: nil, logged: true))
        let opened = OccurrenceRecord(
            uri: "at://did:example/to.atpota.tracker.checkin/weigh-in-2026-10-18-1", rkey: "weigh-in-\(Self.today)-1",
            value: ["checkin": "weigh-in", "date": .string(Self.today), "n": 1, "answered": [.string(try c.tracker("Weight").uri)], "skipped": [],
                    "startedAt": "2026-10-18T07:06:00.000Z", "finishedAt": "2026-10-18T07:07:00.000Z", "createdAt": "2026-10-18T07:06:00.000Z"])
        var withOpened = c.ctx("weigh-in")
        withOpened.records += [opened]
        guard case .summary = flow.resolveOccurrence(weighIn, now: Self.now, ctx: withOpened, healthDevice: nil) else {
            Issue.record("count: today's finished one is shown, not a third")
            return
        }
        var notLogged = c.ctx("weigh-in")
        let weight = try c.tracker("Weight")
        notLogged.entriesByTracker[weight.uri] = c.entries(weight).filter { $0.value["date"]?.stringValue != Self.today }
        guard case .start = flow.resolveOccurrence(weighIn, now: Self.now, ctx: notLogged, healthDevice: nil) else {
            Issue.record("count: with something to ask it starts")
            return
        }

        // check-home: Sunday's evening stopped at 2 of 6; Monday 09:00 resumes last night.
        let h = try X.account("evening:2", file: "preview-london-2026-10-18T2040")
        let route = flow.resolveOccurrence(try h.checkin("evening"), now: Self.cal.make(2026, 9, 19, 9, 0), ctx: h.ctx("evening"), healthDevice: nil)
        guard case .resume(_, let date, _) = route, date == Self.today else {
            Issue.record("before Let it go the route resumes last night: got \(route)")
            return
        }
    }

    // MARK: - Clock answers, games, catch-up times (D-19)

    @Test func clockAnswersGamesAndCatchUpTimes() throws {
        let d = try X.account("evening:done")
        let occ = try d.record("evening-\(Self.today)-1")
        let r = try d.tracker("Reading")
        var clockOcc = occ
        clockOcc.value["answered"] = .array((occ.value["answered"]?.arrayValue ?? []) + [.string(r.uri)])
        let at = { (h: Int, m: Int) in ISOTime.string(Self.cal.make(2026, 9, 18, h, m)) }
        let session = { (rkey: String, start: String, mins: Int) in
            X.entryRef(rkey: rkey, value: ["tracker": .string(r.uri), "trackerKind": "time", "date": .string(Self.today), "value": .int(mins * 60),
                                           "startedAt": .string(start), "endedAt": .string(start), "createdAt": .string(start)])
        }
        let before = session("3before", at(20, 0), 30)
        let mine = session("3mine", at(20, 40), 25)
        let later = session("3later", at(22, 0), 10)
        #expect(flow.occurrenceEntries(clockOcc, tracker: r, entries: [before, mine, later]).map(\.rkey) == ["3mine"])
        #expect(flow.occurrenceEntries(clockOcc, tracker: r, entries: [before]).isEmpty)
        #expect(flow.occurrenceEntries(occ, tracker: r, entries: [mine]).isEmpty)
        var linked = clockOcc
        linked.value["entries"] = .array((clockOcc.value["entries"]?.arrayValue ?? []) + ["at://did:example/to.atpota.tracker.entry/3later"])
        #expect(flow.occurrenceEntries(linked, tracker: r, entries: [mine, later]).map(\.rkey) == ["3later"])
        #expect(flow.answerReading(r, kind: .time, answer: AnswerInput(running: false)).value == "Clock stopped")
        #expect(flow.answerReading(r, kind: .time, answer: AnswerInput(running: true)).value == "Clock running")
        let games = [entry(["date": "2026-10-17"], rkey: "a"), entry(["date": .string(Self.today)], rkey: "b"), entry(["date": .string(Self.today)], rkey: "c")]
        #expect(CheckinFlow.gameSessionOn(games, date: Self.today)?.rkey == "c")
        #expect(CheckinFlow.gameSessionOn([], date: Self.today) == nil)
        let nope = ReadOccurrence(checkin: "evening", date: Self.today, n: 1, rkey: "evening-2026-10-18-1", startedAt: "nope",
                                  record: OccurrenceRecord(uri: nil, rkey: nil, value: [:]))
        #expect(flow.clockSession(nope, entries: [mine]) == nil)

        let ms = { (d: Date) in JSCoreFixture.ms(d) }
        let t1 = try #require(flow.sessionTimes(date: Self.today, seconds: 1800, now: Self.cal.make(2026, 9, 18, 21, 30)))
        #expect(ms(t1.startedAt) == ms(Self.cal.make(2026, 9, 18, 21, 0)) && ms(t1.endedAt) == ms(Self.cal.make(2026, 9, 18, 21, 30)))
        #expect(ISOTime.string(t1.startedAt) == "2026-10-18T20:00:00.000Z" && ISOTime.string(t1.endedAt) == "2026-10-18T20:30:00.000Z")
        let t2 = try #require(flow.sessionTimes(date: Self.today, seconds: 1800, now: Self.monAM,
                                                startedAt: ISOTime.string(Self.cal.make(2026, 9, 18, 20, 31))))
        #expect(ms(t2.startedAt) == ms(Self.cal.make(2026, 9, 18, 20, 1)))
        let t3 = try #require(flow.sessionTimes(date: Self.today, seconds: 1800, now: Self.monAM, startedAt: ISOTime.string(Self.monAM)))
        #expect(ms(t3.startedAt) == ms(Self.cal.make(2026, 9, 18, 20, 30)) && ms(t3.endedAt) == ms(Self.cal.make(2026, 9, 18, 21, 0)))
        let t4 = try #require(flow.sessionTimes(date: Self.today, seconds: 23 * 3600, now: Self.monAM))
        #expect(ms(t4.startedAt) == ms(Self.cal.make(2026, 9, 18, 0, 0)))
        #expect(flow.sessionTimes(date: Self.today, seconds: 0, now: Self.now) == nil)
    }

    @Test func aClockOnTheCardsDay() throws {
        let b = try X.account("evening:3")
        let r = try b.tracker("Reading")
        let run = try b.tracker("Run")
        let clock = { (d: Date) in RunningClock(trackerUri: r.uri, startedAt: ISOTime.string(d), category: "Fiction", note: nil) }
        let sunEve = clock(Self.cal.make(2026, 9, 18, 20, 40))
        let monAm = clock(Self.cal.make(2026, 9, 19, 6, 48))
        #expect(flow.clockOnCard(sunEve, uri: r.uri, date: Self.sunday))
        #expect(!flow.clockOnCard(monAm, uri: r.uri, date: Self.sunday))
        #expect(flow.clockOnCard(clock(Self.cal.make(2026, 9, 18, 23, 50)), uri: r.uri, date: Self.sunday))
        #expect(!flow.clockOnCard(sunEve, uri: r.uri, date: Self.monday))
        #expect(flow.clockOnCard(monAm, uri: r.uri, date: Self.monday))
        #expect(!flow.clockOnCard(sunEve, uri: run.uri, date: Self.sunday))
        #expect(!flow.clockOnCard(nil, uri: r.uri, date: Self.sunday))
        #expect(!flow.clockOnCard(RunningClock(trackerUri: r.uri, startedAt: "nope"), uri: r.uri, date: Self.sunday))
        #expect(!flow.clockOnCard(sunEve, uri: r.uri, date: nil))
    }

    // MARK: - Changing a workout in place (data-map §2.3)

    @Test func changingAWorkoutInPlace() throws {
        let d = try X.account("evening:done")
        let occ = try d.record("evening-\(Self.today)-1")
        let t = try d.tracker("Strength")
        let rows = flow.occurrenceEntries(occ, tracker: t, entries: d.entries(t))
        #expect(rows.count == 2)
        let same = rows.map { e in (e.value["fields"]?.arrayValue ?? []).compactMap(\.objectValue).map(FieldValue.init(raw:)) }
        let c1 = CheckinFlow.rowChanges(rows, rows: same)
        let counts: [Int] = [c1.keep.count, c1.edit.count, c1.add.count, c1.remove.count]
        #expect(counts == [2, 0, 0, 0])
        let heavier = [same[0], same[1].map { f in f.raw["key"] == "weight" ? FieldValue(raw: f.raw.merging(["value": 600]) { $1 }) : f }]
        let c2 = CheckinFlow.rowChanges(rows, rows: heavier)
        #expect(c2.keep.map(\.rkey) == [rows[0].rkey] && c2.edit.map(\.entry.rkey) == [rows[1].rkey])
        #expect(CheckinFlow.rowChanges(rows, rows: [same[0]]).remove.map(\.rkey) == [rows[1].rkey])
        #expect(CheckinFlow.rowChanges(rows, rows: same + [same[0]]).add.count == 1)
    }

    // MARK: - The sequence: progress, queue, summary order

    @Test func theSequence() throws {
        let a = try X.account("artboard")
        let names = { (items: [SequenceItem]) in items.map(\.tracker.tracker.name) }
        let s1 = flow.sequenceFor(try a.checkin("evening"), occurrence: nil, trackers: a.trackers, entriesByTracker: a.entriesByTracker, later: [],
                                  day: Self.today, healthDevice: nil)
        #expect(names(s1) == ["Water", "Stretch", "Mood", "Run", "Strength", "Garden log"])
        #expect(s1.allSatisfy { $0.status == .ask })
        let b = try X.account("evening:3")
        let ev = try b.checkin("evening")
        let occ3 = try b.record("evening-\(Self.today)-1")
        let s3 = flow.sequenceFor(ev, occurrence: occ3, trackers: b.trackers, entriesByTracker: b.entriesByTracker, later: [], day: Self.today,
                                  healthDevice: nil)
        #expect(s3.map(\.status) == [.answered, .answered, .answered, .ask, .ask, .ask])
        let run = try b.tracker("Run")
        let later = flow.sequenceFor(ev, occurrence: occ3, trackers: b.trackers, entriesByTracker: b.entriesByTracker, later: [run.uri],
                                     day: Self.today, healthDevice: nil)
        #expect(later.dropFirst(3).map { "\($0.tracker.tracker.name) \($0.later)" } == ["Strength false", "Garden log false", "Run true"])
        let ordered = flow.sequenceFor(ev, occurrence: occ3, trackers: b.trackers, entriesByTracker: b.entriesByTracker, later: [run.uri],
                                       day: Self.today, checkinOrder: true, healthDevice: nil)
        #expect(names(ordered) == ["Water", "Stretch", "Mood", "Run", "Strength", "Garden log"])
        var skipped = occ3
        skipped.value["skipped"] = [.string(run.uri)]
        #expect(flow.sequenceFor(ev, occurrence: skipped, trackers: b.trackers, entriesByTracker: b.entriesByTracker, later: [], day: Self.today,
                                 healthDevice: nil)[3].status == .skipped)
        let morningOcc = try a.record("morning-\(Self.today)-1")
        #expect(flow.sequenceFor(try a.checkin("morning"), occurrence: morningOcc, trackers: a.trackers, entriesByTracker: a.entriesByTracker,
                                 later: [], day: Self.today, healthDevice: nil).map(\.status) == [.answered, .answered])
    }

    // MARK: - A no, then a log on its page

    @Test func aNoThenALogOnItsPage() throws {
        let b = try X.account("evening:3")
        let ev = try b.checkin("evening")
        let occ3 = try b.record("evening-\(Self.today)-1")
        let runT = try b.tracker("Run"), gardenT = try b.tracker("Garden log"), waterT = try b.tracker("Water")
        let status = { (seq: [SequenceItem], t: TrackerRef) in seq.first { $0.uri == t.uri }?.status }
        var said = occ3
        said.value["skipped"] = [.string(runT.uri), .string(gardenT.uri)]
        let s0 = flow.sequenceFor(ev, occurrence: said, trackers: b.trackers, entriesByTracker: b.entriesByTracker, later: [], day: Self.today,
                                  healthDevice: nil)
        #expect(status(s0, runT) == .skipped && status(s0, gardenT) == .skipped)
        let at = ISOTime.string(Self.cal.make(2026, 9, 18, 21, 40))
        let runToday = X.entryRef(rkey: "outside-run", value: ["tracker": .string(runT.uri), "trackerKind": "number", "date": .string(Self.today),
                                                              "value": 52, "createdAt": .string(at)])
        let gardenToday = X.entryRef(rkey: "outside-garden", value: ["tracker": .string(gardenT.uri), "trackerKind": "list", "date": .string(Self.today),
                                                                    "value": 1, "note": "Watered.", "createdAt": .string(at)])
        var logged = b.entriesByTracker
        logged[runT.uri, default: []].append(runToday)
        logged[gardenT.uri, default: []].append(gardenToday)
        let s1 = flow.sequenceFor(ev, occurrence: said, trackers: b.trackers, entriesByTracker: logged, later: [], day: Self.today, healthDevice: nil)
        #expect(status(s1, runT) == .logged)
        #expect(status(flow.sequenceFor(ev, occurrence: said, trackers: b.trackers, entriesByTracker: logged, later: [], day: Self.today,
                                        checkinOrder: true, healthDevice: nil), runT) == .logged)
        let reading = flow.answerReading(runT, kind: .amount, answer: AnswerInput(
            entries: flow.occurrenceEntries(said, tracker: runT, entries: logged[runT.uri] ?? []), allEntries: logged[runT.uri] ?? [],
            date: Self.today, today: Self.today))
        #expect(reading.value == "5.2 km")
        #expect(status(s1, gardenT) == .skipped)
        var saidWater = occ3
        saidWater.value["answered"] = .array((occ3.value["answered"]?.arrayValue ?? []).filter { $0.stringValue != waterT.uri })
        saidWater.value["skipped"] = [.string(waterT.uri)]
        #expect(status(flow.sequenceFor(ev, occurrence: saidWater, trackers: b.trackers, entriesByTracker: b.entriesByTracker, later: [],
                                        day: Self.today, healthDevice: nil), waterT) == .logged)
        var noEntry = b.entriesByTracker
        noEntry[waterT.uri] = b.entries(waterT).filter { $0.value["date"]?.stringValue != Self.today }
        #expect(status(flow.sequenceFor(ev, occurrence: saidWater, trackers: b.trackers, entriesByTracker: noEntry, later: [], day: Self.today,
                                        healthDevice: nil), waterT) == .skipped)
    }

    // MARK: - Answers in words

    @Test func answersInWords() throws {
        let d = try X.account("evening:done")
        let occ = try d.record("evening-\(Self.today)-1")
        func read(_ name: String, _ status: AnswerStatus = .answered) throws -> AnswerReading {
            let t = try d.tracker(name)
            let es = d.entries(t)
            let mine = flow.occurrenceEntries(occ, tracker: t, entries: es)
            let kind = CheckinFlow.cardKind(t)
            let previous = kind == .workout ? CheckinFlow.lastSessionBefore(es, date: Self.today, exclude: mine.map(\.rkey)) : nil
            return flow.answerReading(t, kind: kind, answer: AnswerInput(status: status, entries: mine, allEntries: es, previous: previous,
                                                                         date: Self.today, today: Self.today))
        }
        #expect(try read("Water") == AnswerReading(strip: "8 of 8", value: "8 of 8", extra: "goal reached"))
        #expect(try read("Stretch") == AnswerReading(strip: "done", value: "Done"))
        #expect(try read("Mood") == AnswerReading(strip: "Good", value: "Good"))
        #expect(try read("Run") == AnswerReading(strip: "5.9 km", value: "5.9 km", extra: "20.0 of 20 this week"))
        #expect(try read("Strength") == AnswerReading(strip: "same as Thursday", value: "Same as Thursday"))
        #expect(try read("Run", .skipped) == AnswerReading(strip: "no run today", value: "No run today"))
        #expect(try read("Garden log", .later).value == "Later")
        let t = try d.tracker("Strength")
        #expect(flow.occurrenceEntries(occ, tracker: t, entries: d.entries(t)).count == 2)
        let run = try d.tracker("Run")
        #expect(flow.occurrenceEntries(occ, tracker: run, entries: d.entries(run)).map { $0.value["date"]?.stringValue } == [Self.today])
        #expect(flow.occurrenceEntries(nil, tracker: t, entries: d.entries(t)).isEmpty)

        // 04 §5.4's single answers.
        let mood = try d.tracker("Mood"), stretch = try d.tracker("Stretch"), garden = try d.tracker("Garden log"), reading = try d.tracker("Reading")
        #expect(flow.answerReading(mood, kind: .rating, answer: AnswerInput(entries: [entry(["value": 4])])) == AnswerReading(strip: "Good", value: "Good"))
        #expect(flow.answerReading(stretch, kind: .yesno, answer: AnswerInput(entries: [entry(["value": 0])]))
            == AnswerReading(strip: "not today", value: "Not today"))
        #expect(flow.answerReading(garden, kind: .note, answer: AnswerInput(entries: [entry(["note": "Staked tomatoes along the south fence before the rain"])]))
            == AnswerReading(strip: "noted", value: "Staked tomatoes along the s\u{2026}"))
        // The 28-unit cut splitting a pair (C-60 drops the lead half): the
        // JS's trimEnd stops at that half, so the space before it stays.
        let note = { (text: String) in
            flow.answerReading(garden, kind: .note, answer: AnswerInput(entries: [entry(["note": .string(text)])])).value
        }
        let a = { (n: Int) in String(repeating: "a", count: n) }
        #expect(note(a(25) + " \u{1F345} more") == a(25) + " \u{2026}")
        #expect(note(a(26) + "\u{1F345} more") == a(26) + "\u{2026}")
        #expect(note(a(24) + "  \u{1F345} more") == a(24) + " \u{1F345}\u{2026}")
        #expect(note(a(26) + " b more") == a(26) + "\u{2026}")
        #expect(flow.answerReading(reading, kind: .time, answer: AnswerInput(entries: [entry(["value": 1500, "choice": "Fiction"]), entry(["value": 3960])]))
            == AnswerReading(strip: "1h 31m", value: "1h 31m"))
        #expect(flow.answerReading(mood, kind: .rating, answer: AnswerInput(status: .skipped)) == AnswerReading(strip: "not today", value: "Not today"))
    }

    // MARK: - The summary's words (D3)

    @Test func theSummarysWords() throws {
        #expect(CheckinFlow.summaryLine(answered: 5, later: 1) == "Five answered, one for later. Tap any to change it.")
        #expect(CheckinFlow.summaryLine(answered: 2, open: 4) == "Two answered, four still to ask. Tap any to change it.")
        #expect(CheckinFlow.summaryLine(answered: 4, skipped: 1, later: 1) == "Four answered, one said no to, one for later. Tap any to change it.")
        #expect(CheckinFlow.summaryLine() == "Nothing answered yet.")
        #expect(CheckinFlow.summaryLine(answered: 5, later: 1, desktop: true) == "Five answered, one for later. Choose any to change it.")
        #expect(gb.challengePeriodWords(start: "2026-10-01T12:00:00.000Z", end: "2026-10-31T12:00:00.000Z") == "in October")
        #expect(flow.challengePeriodWords(start: "2026-10-20", end: "2026-11-20") == "so far")
        #expect(flow.challengePeriodWords(start: nil, end: nil) == "so far")
        let board: [(rank: Int?, you: Bool)] = [(1, false), (2, true), (3, false)]
        #expect(CheckinFlow.raceRank(board) == 2)
        #expect(CheckinFlow.raceTitle("Autumn kilometres", rank: CheckinFlow.raceRank(board)) == "Now 2nd in Autumn kilometres")
        #expect(CheckinFlow.raceRank([(1, true)]) == nil)
        #expect(CheckinFlow.raceRank([]) == nil)
        #expect(CheckinFlow.raceRank([(1, false), (2, false)]) == nil)
        #expect(CheckinFlow.raceRank([(1, false), (1, true)]) == 1)
        #expect(CheckinFlow.raceTitle("Autumn kilometres", rank: nil) == "Autumn kilometres")
        #expect(CheckinFlow.raceTitle("", rank: 11) == "Now 11th in A challenge")
        #expect(CheckinFlow.numberWord(10) == "ten")
        #expect(CheckinFlow.numberWord(12) == "12")
        let a = try X.account("artboard")
        #expect(CheckinFlow.laterWords(try a.checkin("evening")) == "Later, open till noon")
        #expect(CheckinFlow.laterWords(CheckinDef(raw: ["schedule": ["kind": "anytime"]])) == "Later, open today")
        #expect(CheckinFlow.laterWords(CheckinDef(raw: ["schedule": ["kind": "count", "count": 2, "period": "week"]])) == "Later, open this week")
        #expect(CheckinFlow.laterWords(CheckinDef(raw: ["schedule": ["kind": "random", "count": 3]])) == "Later, open today")
        let ev = try ["Water", "Stretch", "Mood", "Run", "Strength"].map(a.tracker)
        #expect(CheckinFlow.privacySentence(ev) == PrivacySentence(kind: "public", text: "Mood is off your profile. The rest is public."))
        #expect(CheckinFlow.privacySentence([try a.tracker("Water"), try a.tracker("Stretch")])
            == PrivacySentence(kind: "public", text: "Your answers are public."))
        #expect(CheckinFlow.privacySentence([try a.tracker("Mood")]) == PrivacySentence(kind: "off-profile", text: "Mood is off your profile."))
        var off = try a.tracker("Weight")
        off.value["visibility"] = "unlisted"
        #expect(CheckinFlow.privacySentence([try a.tracker("Mood"), off, try a.tracker("Run")])?.text
            == "Mood and Weight are off your profile. The rest is public.")
        #expect(CheckinFlow.privacySentence([]) == nil)
        let fourOff = ["A", "B", "C", "D"].map { X.trackerRef(.number, ["name": .string($0), "visibility": "unlisted"]) }
            + [X.trackerRef(.number, ["name": "E", "visibility": "public"])]
        #expect(CheckinFlow.privacySentence(fourOff)?.text == "Four of these are off your profile. The rest is public.")
        let words = [CheckinFlow.privacySentence(ev)?.text ?? "", CheckinFlow.summaryLine(answered: 5, later: 1)].joined()
        #expect(!words.contains("\u{2014}"))
    }

    // MARK: - The streak, with its rule (D3, spec §10.11)

    @Test func theStreakWithItsRule() throws {
        let d = try X.account("evening:done")
        let evening = try d.checkin("evening")
        let res = flow.model.streak(evening, records: d.records, now: Self.now, opts: CheckinOptions(device: d.devices["evening"]))
        #expect(res.length == 24)
        #expect(CheckinFlow.streakWords(evening, res)
            == StreakWordsResult(value: "24 days", rule: "Days you checked in. One rest day a week is fine."))
        let weekly = CheckinDef(raw: ["schedule": ["kind": "count", "count": 2, "period": "week"]])
        #expect(CheckinFlow.streakWords(weekly, StreakResult(length: 6, unit: .week))
            == StreakWordsResult(value: "6 weeks", rule: "Weeks you checked in twice."))
        #expect(CheckinFlow.streakWords(CheckinDef(raw: ["schedule": ["kind": "anytime"]]), StreakResult(length: 1, unit: .day))
            == StreakWordsResult(value: "1 day", rule: "Days you checked in."))
        #expect(CheckinFlow.streakWords(evening, StreakResult(length: 0, unit: .day)) == nil)
        #expect(CheckinFlow.streakWords(CheckinDef(raw: ["schedule": ["kind": "count", "count": 3, "period": "day"]]), StreakResult(length: 2, unit: .day))
            == StreakWordsResult(value: "2 days", rule: "Days you checked in 3 times. One rest day a week is fine."))
        #expect(CheckinFlow.streakWords(CheckinDef(raw: ["schedule": ["kind": "count", "count": 3, "period": "week"]]), StreakResult(length: 1, unit: .week))
            == StreakWordsResult(value: "1 week", rule: "Weeks you checked in 3 times."))
        let a = try X.account("artboard")
        let res0 = flow.model.streak(try a.checkin("evening"), records: a.records, now: Self.now, opts: CheckinOptions(device: a.devices["evening"]))
        #expect(res0.length == 23)
    }

    // MARK: - Apple Health (00 C-8)

    /// A tracker only this device's file links to Apple Health (a sensitive
    /// type's link is in no record) fills itself in: it is no card, and a
    /// count check-in with only it to ask has nothing to ask.
    @Test func aTrackerOnlyTheDeviceLinksIsNeverAsked() throws {
        let c = try X.account("count")
        let weight = try c.tracker("Weight")
        let link: JSONObject = ["metric": "bodyMass", "direction": "read", "linkedAt": "2026-10-12T08:00:00.000Z"]
        let device = HealthDeviceState(trackers: [weight.uri: HealthDeviceEntry(syncHere: true, metric: "bodyMass", localLink: link)])
        var notLogged = c.ctx("weigh-in")
        notLogged.entriesByTracker[weight.uri] = c.entries(weight).filter { $0.value["date"]?.stringValue != Self.today }
        let weighIn = try c.checkin("weigh-in")
        guard case .start = flow.resolveOccurrence(weighIn, now: Self.now, ctx: notLogged, healthDevice: nil) else {
            Issue.record("without the link Weight is asked")
            return
        }
        #expect(flow.resolveOccurrence(weighIn, now: Self.now, ctx: notLogged, healthDevice: device) == .none(next: nil, logged: true))
        let seq = flow.sequenceFor(weighIn, occurrence: nil, trackers: c.trackers, entriesByTracker: notLogged.entriesByTracker, later: [],
                                   day: Self.today, healthDevice: device)
        #expect(seq.isEmpty)
        #expect(flow.sequenceFor(weighIn, occurrence: nil, trackers: c.trackers, entriesByTracker: notLogged.entriesByTracker, later: [],
                                 day: Self.today, healthDevice: nil).map(\.uri) == [weight.uri])
        // A link that only saves leaves the tracker asked.
        let saving = HealthDeviceState(trackers: [weight.uri: HealthDeviceEntry(syncHere: true, localLink: link.merging(["direction": "write"]) { $1 })])
        #expect(flow.sequenceFor(weighIn, occurrence: nil, trackers: c.trackers, entriesByTracker: notLogged.entriesByTracker, later: [],
                                 day: Self.today, healthDevice: saving).map(\.uri) == [weight.uri])
    }
}
