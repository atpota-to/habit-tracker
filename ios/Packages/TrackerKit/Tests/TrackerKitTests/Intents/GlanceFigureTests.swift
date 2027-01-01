// A tracker's own widget and the Log widget (docs/ios/port/
// 21-appintents-siri.md §10.4, §10.5): what each tracker's figure says now and
// on the days to come, what the widgets draw from it, and where a press leads.
//
// The expected figures are the web's: `trackerPage.js#heroModel` over the
// sample account at the same moments, in Europe/London and en-GB (node, the
// web at `2b1fc737`).

import Foundation
import Testing
@testable import TrackerKit

@MainActor @Suite struct GlanceFigureTests {
    typealias V = StoreVectors

    let world = StoreWorld()
    var store: TrackerStore { world.store }
    private var now: Date { world.clock.now() }
    private var cal: JSCalendar { world.clock.cal }
    private static func at(_ text: String) -> Date { HomeBench.at(text) }

    /// Alex's account, signed in and read.
    private func alex(_ variant: String = "artboard") async throws -> PreviewAccount {
        let account = try PreviewAccount(variant)
        world.host.add(account.state, did: account.did)
        await world.signIn(account.did)
        return account
    }

    private func same(_ a: Double?, _ b: Double?) -> Bool {
        guard let a, let b else { return a == nil && b == nil }
        return abs(a - b) < 1e-9
    }

    /// `[label, value, unit, note]` and the bar, as the web's head says them.
    private func expect(_ figure: GlanceFigure?, _ words: [String?], bar: Double? = nil, _ comment: Comment) {
        #expect([figure?.label, figure?.value, figure?.unit, figure?.note] == words, comment)
        #expect(same(figure?.progress, bar), comment)
    }

    // MARK: The figures

    @Test func whatEachTrackerSaysNow() async throws {
        let account = try await alex()
        let snapshot = store.widgetSnapshot(now: now)
        func figure(_ name: String) throws -> GlanceFigure? { try snapshot.figure(of: account.tracker(name).uri, at: now) }
        try expect(figure("Run"), ["This week", "14.1", "of 20 km", "5.9 km to go this week."], bar: 14.1 / 20, "Run")
        try expect(figure("Water"), ["Today", "5", "of 8 glasses", "3 glasses to go today."], bar: 5.0 / 8, "Water")
        try expect(figure("Strength"), ["This week", "2", "of 3 sessions", "1 session to go this week."], bar: 2.0 / 3, "Strength")
        try expect(figure("Meditate"), ["Streak", "13", "days", "Done today."], "Meditate")
        try expect(figure("Stretch"), ["Streak", "5", "days", "Not done yet today."], "Stretch")
        try expect(figure("Reading"), ["This week", "4h 31m", "", "1h 06m today."], "Reading")
        try expect(figure("Weight"), ["Latest", "71.4", "kg", "−0.6 kg this month."], "Weight")
        try expect(figure("Garden log"), ["This week", "2", "notes", "Last note Thursday."], "Garden log")
        try expect(figure("Mood"), ["This week", "3.3", "average", "Not rated today."], "Mood")
        try expect(figure("Kitchen reno"), ["Steps", "5 of 9", "", "Next: Splashback, due 27 Oct."], bar: 5.0 / 9, "Kitchen reno")
        // Every live tracker has one, and each is the head of its page.
        #expect(Set(snapshot.figures?.keys.map { $0 } ?? []) == Set(snapshot.trackers.map(\.id)))
        let links = ProjectContext(trackers: store.trackers, entriesByTracker: store.glanceEntriesByTracker, now: now, partsState: store.partsState)
        for tracker in store.trackers where !tracker.tracker.isArchived {
            let head = TrackerPage.heroModel(tracker, store.glanceEntriesByTracker[tracker.uri] ?? [], now: now, cal: cal, locale: store.locale,
                                             context: links, viewer: store.unitsViewer)
            #expect(snapshot.figure(of: tracker.uri, at: now) == GlanceFigure(head), "\(tracker.uri)")
        }
    }

    /// With the app closed: Monday starts a week, a day missed ends a streak,
    /// a month ends.
    @Test func whatItSaysOnTheDaysToCome() async throws {
        let account = try await alex()
        let snapshot = store.widgetSnapshot(now: now)
        let monday = Self.at("2026-10-19T00:00"), tuesday = Self.at("2026-10-20T00:00"), november = Self.at("2026-11-01T00:00")
        func figure(_ name: String, _ at: Date) throws -> GlanceFigure? { try snapshot.figure(of: account.tracker(name).uri, at: at) }
        func turns(_ name: String) throws -> [Date] { try (snapshot.figures?[account.tracker(name).uri] ?? []).map(\.from) }
        try expect(figure("Run", monday), ["This week", "0.0", "of 20 km", "20.0 km to go this week."], bar: 0, "Run, Monday")
        try expect(figure("Water", monday), ["Today", "0", "of 8 glasses", "8 glasses to go today."], bar: 0, "Water, Monday")
        try expect(figure("Strength", monday), ["This week", "0", "of 3 sessions", "3 sessions to go this week."], bar: 0, "Strength, Monday")
        try expect(figure("Meditate", monday), ["Streak", "13", "days", "Not done yet today."], "Meditate, Monday")
        try expect(figure("Stretch", monday), ["Streak", "0", "days", "Not done yet today."], "Stretch, Monday")
        try expect(figure("Reading", monday), ["This week", "0m", "", "Nothing yet today."], "Reading, Monday")
        try expect(figure("Weight", monday), ["Latest", "71.4", "kg", "−0.6 kg this month."], "Weight, Monday")
        try expect(figure("Weight", november), ["Latest", "71.4", "kg", "Logged 18 Oct."], "Weight, November")
        try expect(figure("Garden log", monday), ["This week", "0", "notes", "Last note Thursday."], "Garden log, Monday")
        try expect(figure("Garden log", november), ["This week", "0", "notes", "Last note 15 Oct."], "Garden log, November")
        try expect(figure("Mood", monday), ["This week", nil, "", "Nothing rated this week."], "Mood, Monday")
        try expect(figure("Kitchen reno", november), ["Steps", "5 of 9", "", "Next: Splashback, due 27 Oct."], bar: 5.0 / 9, "Kitchen reno")
        // Only the moments it turns at: the day's start, never the moment it
        // was written, so a second snapshot of the day is the same file.
        let today = cal.startOfDay(now)
        #expect(try turns("Run") == [today, monday] && turns("Water") == [today, monday])
        #expect(try turns("Meditate") == [today, monday, tuesday], "done today: the streak holds a day more")
        #expect(try turns("Weight") == [today, november] && turns("Kitchen reno") == [today])
        #expect(try snapshot.figureTurns(of: account.tracker("Meditate").uri, after: now) == [monday, tuesday])
        // Long after the last turn, the last figure stands; before the first, the first.
        try expect(figure("Run", Self.at("2027-03-01T09:00")), ["This week", "0.0", "of 20 km", "20.0 km to go this week."], bar: 0, "Run, March")
        try expect(figure("Run", Self.at("2026-10-01T09:00")), ["This week", "14.1", "of 20 km", "5.9 km to go this week."], bar: 14.1 / 20, "Run, before")
        #expect(snapshot.figure(of: "at://did:plc:nobody/app.ethogram.number/x", at: now) == nil)
    }

    @Test func theTurnsOfAFigure() {
        let london = HomeBench.cal
        // A Sunday evening: seven days on, then the month and the year.
        #expect(GlanceFigure.turns(after: Self.at("2026-10-18T20:20"), cal: london) == [
            "2026-10-18T00:00", "2026-10-19T00:00", "2026-10-20T00:00", "2026-10-21T00:00", "2026-10-22T00:00", "2026-10-23T00:00",
            "2026-10-24T00:00", "2026-10-25T00:00", "2026-11-01T00:00", "2027-01-01T00:00",
        ].map(Self.at))
        // The month's and the year's first days fall inside the week: once each.
        #expect(GlanceFigure.turns(after: Self.at("2026-12-29T08:00"), cal: london) == [
            "2026-12-29T00:00", "2026-12-30T00:00", "2026-12-31T00:00", "2027-01-01T00:00", "2027-01-02T00:00", "2027-01-03T00:00",
            "2027-01-04T00:00", "2027-01-05T00:00",
        ].map(Self.at))
        let a = GlanceFigure(label: "Today", value: "1"), b = GlanceFigure(label: "Today", value: "0")
        let dates = ["2026-10-18T00:00", "2026-10-19T00:00", "2026-10-20T00:00"].map(Self.at), now = Self.at("2026-10-18T20:20")
        var asked: [Date] = []
        let moments = GlanceFigure.moments(at: dates, now: now) { at in
            asked.append(at)
            return at == now ? a : b
        }
        #expect(moments == [GlanceFigureMoment(from: dates[0], figure: a), GlanceFigureMoment(from: dates[1], figure: b)])
        #expect(asked == [now, dates[1], dates[2]], "today's is read at this moment, under the day's start")
    }

    @Test func aFiguresWords() {
        let run = GlanceFigure(label: "This week", value: "14.1", unit: "of 20 km", note: "5.9 km to go this week.", progress: 0.705)
        #expect(run.line == "14.1 of 20 km" && run.shortNote == "5.9 km to go this week")
        #expect(run.spoken == "This week, 14.1 of 20 km. 5.9 km to go this week.")
        let mood = GlanceFigure(label: "This week", note: "Nothing rated this week.")
        #expect(mood.line == nil && mood.spoken == "This week. Nothing rated this week.")
        #expect(GlanceFigure(label: "Latest", value: "71.4", unit: "kg").spoken == "Latest, 71.4 kg")
        #expect(GlanceFigure(label: "", value: "", unit: "kg").line == nil)
        // The bar: how far of the whole, never past either end, and none for a goal of nothing.
        func bar(_ value: Double, _ max: Double, mark: Double? = nil) -> GlanceFigure {
            GlanceFigure(HeroModel(label: "", value: nil, unit: "", progress: HeroProgress(value: value, max: max, mark: mark), note: ""))
        }
        #expect(bar(5, 8).progress == 0.625 && bar(12, 8).progress == 1 && bar(-1, 8).progress == 0)
        #expect(bar(5, 0).progress == nil && bar(.nan, 8).progress == nil)
        #expect(bar(5, 8, mark: 0.4).mark == 0.4 && bar(5, 8, mark: 1.4).mark == 1 && bar(5, 8).mark == nil)
    }

    // MARK: The week

    /// Which of its last seven days each tracker was logged on, today last.
    /// The days are the sample account's own entries, read from the fixture
    /// by hand for the week that ends on Sunday 18 October 2026; the figures
    /// above agree with them (Run's two runs, Strength's two sessions,
    /// Stretch's five days in a row and nothing yet today).
    @Test func theLastSevenDays() async throws {
        let account = try await alex()
        let snapshot = store.widgetSnapshot(now: now), monday = Self.at("2026-10-19T09:00")
        func week(_ snapshot: WidgetSnapshot, _ name: String, _ at: Date) throws -> String? {
            try snapshot.week(of: account.tracker(name).uri, at: at, cal: cal).map { $0.map { $0.isLogged ? "x" : "." }.joined() }
        }
        func letters(_ at: Date) throws -> String? {
            try snapshot.week(of: account.tracker("Run").uri, at: at, cal: cal).map { $0.map(\.letter).joined() }
        }
        #expect(try letters(now) == "MTWTFSS" && letters(monday) == "TWTFSSM")
        let sunday = ["Water": "xxxxxxx", "Stretch": ".xxxxx.", "Mood": "xxxxxx.", "Run": "...x.x.", "Meditate": "xxxxxxx", "Weight": "xxxxxxx",
                      "Reading": "x.xx.xx", "Garden log": ".x.x...", "Strength": "x..x..."]
        for (name, days) in sunday { #expect(try week(snapshot, name, now) == days, "\(name)") }
        // With the app closed, a day on: each day moves one to the left and today is empty.
        for (name, days) in sunday { #expect(try week(snapshot, name, monday) == String(days.dropFirst()) + ".", "\(name), Monday") }
        // Long after, nothing of it is in the week.
        #expect(try week(snapshot, "Water", Self.at("2026-11-02T09:00")) == ".......")
        // A project has no entries of its own, and nobody's tracker has none here.
        #expect(try week(snapshot, "Kitchen reno", now) == nil)
        #expect(snapshot.week(of: "at://did:plc:nobody/app.ethogram.number/x", at: now, cal: cal) == nil)
        // A yes or no that says no isn't a day logged; a yes is.
        let stretch = try #require(store.trackers.first { $0.tracker.name == "Stretch" })
        world.log(stretch, 0)
        #expect(try week(store.widgetSnapshot(now: now), "Stretch", now) == ".xxxxx.")
        world.log(stretch, 1)
        #expect(try week(store.widgetSnapshot(now: now), "Stretch", now) == ".xxxxxx")
        // The widget has it now and at midnight, when it has moved a day.
        let run = GlanceTimeline.tracker(snapshot, id: try account.tracker("Run").uri, now: now, cal: cal).map { $0.reading.value?.week }
        #expect(run.map { $0?.map(\.isLogged) } == [[false, false, false, true, false, true, false], [false, false, true, false, true, false, false]])
        #expect(run.first.flatMap { $0 }.map(GlanceDay.spoken) == "Logged on 2 of the last 7 days.")
        let reno = try #require(GlanceTimeline.tracker(snapshot, id: account.tracker("Kitchen reno").uri, now: now, cal: cal).first?.reading.value)
        #expect(reno.week == nil)
    }

    /// The seven days roll over a month's and a year's end.
    @Test func aWeekOfDays() {
        let week = GlanceDay.week(endingAt: Self.at("2027-01-02T08:00"), logged: ["2026-12-31", "2027-01-02", "2026-12-26"], cal: HomeBench.cal)
        // Sunday 27 December to Saturday 2 January; the 26th is a day too early.
        #expect(week.map(\.letter).joined() == "SMTWTFS")
        #expect(week.map(\.isLogged) == [false, false, false, false, true, false, true])
        #expect(GlanceDay.spoken(week) == "Logged on 2 of the last 7 days.")
    }

    // MARK: The file

    /// The figures are in the file and read back; a file from before them
    /// still reads, with none.
    @Test func theFile() async throws {
        _ = try await alex()
        let snapshot = store.widgetSnapshot(now: now), data = try snapshot.encoded()
        #expect(try JSONDecoder().decode(WidgetSnapshot.self, from: data) == snapshot)
        #expect(try data == store.widgetSnapshot(now: now).encoded(), "the same store is the same bytes")
        // A minute on, nothing logged: the same figures at the same moments.
        world.clock.advance(seconds: 60)
        #expect(store.widgetSnapshot(now: now).figures == snapshot.figures)
        var json = try #require(JSONSerialization.jsonObject(with: data) as? [String: Any])
        #expect(json["figures"] != nil)
        json["figures"] = nil
        let older = try JSONDecoder().decode(WidgetSnapshot.self, from: JSONSerialization.data(withJSONObject: json))
        #expect(older.figures == nil && older.trackers == snapshot.trackers && older.figure(of: snapshot.trackers[0].id, at: now) == nil)
        // The same of the week's days.
        #expect(json["loggedDays"] != nil)
        json["loggedDays"] = nil
        let oldest = try JSONDecoder().decode(WidgetSnapshot.self, from: JSONSerialization.data(withJSONObject: json))
        #expect(oldest.loggedDays == nil && oldest.week(of: snapshot.trackers[0].id, at: now, cal: cal) == nil)
    }

    /// A change to one tracker moves its figure and no other's.
    @Test func aLogMovesItsOwnFigure() async throws {
        let account = try await alex()
        let before = store.widgetSnapshot(now: now), water = try account.tracker("Water")
        world.log(try #require(store.trackers.first { $0.uri == water.uri }), 8)
        let after = store.widgetSnapshot(now: now)
        expect(after.figure(of: water.uri, at: now), ["Today", "8", "of 8 glasses", "Goal reached today."], bar: 1, "Water, logged")
        for (id, moments) in before.figures ?? [:] where id != water.uri { #expect(after.figures?[id] == moments, "\(id)") }
    }

    // MARK: A tracker's widget

    @Test func aTrackersWidget() async throws {
        let account = try await alex()
        let snapshot = store.widgetSnapshot(now: now), run = try account.tracker("Run"), monday = Self.at("2026-10-19T00:00")
        let moments = GlanceTimeline.tracker(snapshot, id: run.uri, now: now, cal: cal)
        #expect(moments.map(\.date) == [now, monday])
        let first = try #require(moments.first?.reading.value), second = try #require(moments.last?.reading.value)
        #expect(first.tracker.id == run.uri && first.figure?.value == "14.1" && second.figure?.value == "0.0")
        #expect(first.tap == .log && first.path == Paths.trackerPath(run.uri, suffix: "log") && !first.isHabit)
        #expect(first.spoken == "Run. This week, 14.1 of 20 km. 5.9 km to go this week.")
        let opens = try #require(GlanceTimeline.tracker(snapshot, id: run.uri, tap: .open, now: now, cal: cal).first?.reading.value)
        #expect(opens.path == Paths.trackerPath(run.uri))
        // A yes or no: ticked where it stands, done or not by the day.
        let meditate = try account.tracker("Meditate")
        let habit = GlanceTimeline.tracker(snapshot, id: meditate.uri, now: now, cal: cal)
        #expect(habit.map(\.date) == [now, monday, Self.at("2026-10-20T00:00")])
        #expect(habit.map { $0.reading.value?.isDone } == [true, false, false] && habit.first?.reading.value?.isHabit == true)
        #expect(habit.map { $0.reading.value?.figure?.value } == ["13", "13", "0"])
        // A project has no log sheet: its page.
        let reno = try account.tracker("Kitchen reno")
        let project = try #require(GlanceTimeline.tracker(snapshot, id: reno.uri, now: now, cal: cal).first?.reading.value)
        #expect(!project.tracker.takesLog && project.path == Paths.trackerPath(reno.uri))
        // None chosen: the account's first, so a widget just placed isn't empty.
        let unset = try #require(GlanceTimeline.tracker(snapshot, id: nil, now: now, cal: cal).first?.reading.value)
        #expect(unset.tracker.id == snapshot.trackers.first?.id)
    }

    @Test func aTrackersWidgetWithNothingToShow() {
        let now = Self.at("2026-10-24T20:20"), cal = HomeBench.cal
        func words(_ snapshot: WidgetSnapshot?, id: String?) -> [String?] {
            GlanceTimeline.tracker(snapshot, id: id, now: now, cal: cal).map { if case .nothing(let words, _) = $0.reading { words } else { nil } }
        }
        func paths(_ snapshot: WidgetSnapshot?, id: String?) -> [String?] {
            GlanceTimeline.tracker(snapshot, id: id, now: now, cal: cal).map { if case .nothing(_, let path) = $0.reading { path } else { nil } }
        }
        let teeth = TrackerSnapshot(id: "teeth", name: "Teeth", substrate: .number, inputMethod: "toggle")
        let read = WidgetSnapshot(did: "did:plc:me", writtenAt: "2026-10-24T19:00:00.000Z", day: "2026-10-24", isRead: true, trackers: [teeth])
        #expect(words(nil, id: "teeth") == ["Open the app and sign in first."])
        #expect(words(WidgetSnapshot(did: "did:plc:me", writtenAt: "", isRead: false), id: nil) == ["Your trackers haven’t loaded yet."])
        var none = read
        none.trackers = []
        #expect(Set(words(none, id: nil)) == ["No trackers yet."] && Set(paths(none, id: nil)) == [Paths.newTrackerPath])
        // Archived or deleted since: the list, the one view that shows what was put away.
        #expect(Set(words(read, id: "gone")) == ["This tracker is archived or gone. Edit the widget to choose another."])
        #expect(Set(paths(read, id: "gone")) == ["/trackers"])
        // A file from before the figures: the tracker, with nothing said of it.
        let bare = GlanceTimeline.tracker(read, id: "teeth", now: now, cal: cal)
        #expect(bare.map(\.date) == [now, Self.at("2026-10-25T00:00")] && bare.first?.reading.value?.figure == nil)
        #expect(bare.first?.reading.value?.spoken == "Teeth")
    }

    // MARK: The Log widget

    @Test func theLogWidget() async throws {
        let account = try await alex()
        let snapshot = store.widgetSnapshot(now: now)
        let all = QuickLogGlance(snapshot, now: now, cal: cal)
        // Every tracker logged by hand, what is still to do today first; a project isn't one.
        let byHand = snapshot.trackers.filter(\.takesLog), left = Set(snapshot.today.remaining.map(\.id))
        #expect(all.items.map(\.id) == byHand.filter { left.contains($0.id) }.map(\.id) + byHand.filter { !left.contains($0.id) }.map(\.id))
        #expect(try !all.items.contains { try $0.id == account.tracker("Kitchen reno").uri } && !left.isEmpty)
        #expect(all.items.filter(\.isDone).map(\.id) == all.items.map(\.id).filter(Set(snapshot.doneToday).contains))
        // Those chosen, in the order chosen: one gone is passed over, one twice is once.
        let run = try account.tracker("Run").uri, water = try account.tracker("Water").uri, reno = try account.tracker("Kitchen reno").uri
        let chosen = QuickLogGlance(snapshot, ids: [water, "gone", run, water, reno], now: now, cal: cal)
        #expect(chosen.items.map(\.id) == [water, run, reno])
        #expect(chosen.items.map(\.tracker.logPath) == [Paths.trackerPath(water, suffix: "log"), Paths.trackerPath(run, suffix: "log"), Paths.trackerPath(reno)])
        // Every one chosen is gone: what is to do, never an empty widget.
        #expect(QuickLogGlance(snapshot, ids: ["gone"], now: now, cal: cal) == all)
        let moments = GlanceTimeline.quickLog(snapshot, ids: [water], now: now, cal: cal)
        #expect(moments.map(\.date) == [now, Self.at("2026-10-19T00:00")])
        #expect(moments.map { $0.reading.value?.items.map(\.id) } == [[water], [water]])
        // Tomorrow nothing is done yet.
        let meditate = try account.tracker("Meditate").uri
        #expect(GlanceTimeline.quickLog(snapshot, ids: [meditate], now: now, cal: cal).map { $0.reading.value?.items.first?.isDone } == [true, false])
    }

    @Test func theLogWidgetWithNothingToLog() {
        let now = Self.at("2026-10-24T20:20"), cal = HomeBench.cal
        let steps = TrackerSnapshot(id: "steps", name: "Steps", substrate: .number, inputMethod: "value", isConnected: true)
        let plan = TrackerSnapshot(id: "plan", name: "Plan", substrate: .project)
        let snapshot = WidgetSnapshot(did: "did:plc:me", writtenAt: "", day: "2026-10-24", isRead: true, trackers: [steps, plan])
        #expect(!steps.takesLog && !plan.takesLog && steps.logPath == Paths.trackerPath("steps"))
        let moments = GlanceTimeline.quickLog(snapshot, now: now, cal: cal)
        #expect(moments.allSatisfy { if case .nothing("No trackers to log yet.", Paths.newTrackerPath) = $0.reading { true } else { false } })
        #expect(GlanceTimeline.quickLog(nil, now: now, cal: cal).count == 1)
    }
}
