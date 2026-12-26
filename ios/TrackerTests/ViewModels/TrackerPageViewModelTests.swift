// A tracker's page (docs/ios/port/12-screens-trackers.md §7, §8.5, §8.6;
// `Tracker.jsx`, `TrackerBody.jsx`, `TrackerFoot.jsx`, `History.jsx`): what its
// address leads to, what the page puts together from the store, and what each
// press writes and says. The figures and words are TrackerKit's, tested there;
// the ones here are the spec's, from the web's own fixture at 20:20 on 18
// October 2026.

import Foundation
import Testing
import TrackerKit

@testable import Tracker

/// The clock with none running.
private let idle = ClockReading(running: nil, liveSeconds: 0)

@MainActor struct TrackerPageViewModelTests {
    /// The fixture's account, its page, and the page's clock.
    @MainActor final class Desk {
        let container: AppContainer
        let page: TrackerPageViewModel

        var store: TrackerStore { container.store }
        /// The fixture's moment, its dates in the American order the spec writes.
        let clock: FixedStoreClock
        var now: Date { clock.now() }
        var toasts: [ToastCenter.Toast] { container.toasts.toasts.filter { !$0.leaving } }
        /// The sheet up, with what it was opened on.
        var sheet: Sheet? {
            switch container.router.overlays.presented?.payload {
            case .log(let uri, let date, let rkey, let edit): .log(uri, date, rkey, edit)
            case .library(let uri, _, _): .library(uri)
            default: nil
            }
        }

        enum Sheet: Equatable { case log(String?, String?, String?, Bool), library(String) }

        init(_ variant: String = "default", _ more: String..., waits: Bool = true) async throws {
            let words = ["Tracker", "-fixture", variant, "-now", "2026-10-18T20:20"] + more
            let arguments = try #require(try PreviewArguments(launch: words))
            let container = AppContainer.preview(
                try PreviewFixture.world(arguments, timeZone: try #require(TimeZone(identifier: "Europe/London"))))
            self.container = container
            clock = FixedStoreClock(now: container.clock.now(), timeZone: container.clock.cal.timeZone, locale: Locale(identifier: "en_US"))
            page = TrackerPageViewModel(
                store: container.store, sync: container.sync, toasts: container.toasts, clocks: container.clocks,
                router: container.router, clock: clock)
            await container.start()
            container.router.gate(.ready)
            if waits { try await until { container.store.loadedAt != nil } }
        }

        func tracker(_ name: String) throws -> TrackerRef { try #require(store.trackers.first { $0.tracker.name == name }) }
        func entries(_ name: String) throws -> [EntryRef] { store.entries(for: try tracker(name).uri) }

        func tiles(_ name: String) throws -> [MetricTile] { page.tiles(try tracker(name), now: now, clock: idle) }
        func hero(_ name: String) throws -> HeroModel { page.hero(try tracker(name), now: now, clock: idle) }

        func month(_ name: String, back: Int = 0) throws -> MonthModel {
            let t = try tracker(name)
            let isShown = TrackerPage.metricYields(t, try tiles(name)).monthTotal
            var month = page.month(t, anchor: now, now: now, totalIsShown: isShown)
            for _ in 0..<back {
                month = page.month(t, anchor: try #require(page.shiftMonth(month, by: -1)), now: now, totalIsShown: isShown)
            }
            return month
        }

        func about(_ name: String, editable: Bool = true) throws -> [String] {
            page.about(try tracker(name), now: now, editable: editable).map { "\($0.title): \($0.value)" }
        }

        func until(_ done: () -> Bool) async throws {
            for _ in 0..<1000 where !done() { try await Task.sleep(for: .milliseconds(10)) }
            #expect(done())
        }
    }

    private func record(_ uri: String?, _ status: RecordUriFacts.Status = .ready) -> RecordUriState {
        RecordUriState(uri: uri, status: status, retry: {})
    }

    // MARK: - The address (§7.1)

    @Test func aHandleThatDidntResolve() async throws {
        let page = try await Desk().page
        #expect(page.state(of: record(nil, .resolving), suffix: nil) == .loading)
        #expect(page.state(of: record(nil, .ready), suffix: nil) == .loading)
        for (status, title, message) in [
            (RecordUriFacts.Status.missing, "No account has that handle", "The link may be mistyped, or the handle may have changed."),
            (.offline, "This tracker needs a connection", "It opens once you’re back online."),
        ] {
            guard case .unresolved(let missing) = page.state(of: record(nil, status), suffix: nil) else {
                Issue.record("\(status) isn't unresolved"); continue
            }
            #expect(missing.title == title && missing.line == message)
        }
        guard case .unresolved(let failed) = page.state(of: record(nil, .failed), suffix: nil) else {
            Issue.record("a failed lookup isn't unresolved"); return
        }
        #expect(failed.title == "This tracker didn’t load")
    }

    @Test func anAddressLeadsToItsPage() async throws {
        let desk = try await Desk()
        let run = try desk.tracker("Run")
        #expect(desk.page.state(of: record(run.uri), suffix: nil) == .page(run))
        #expect(desk.page.state(of: record(run.uri), suffix: .log) == .page(run))
        #expect(desk.page.state(of: record(run.uri), suffix: .history) == .history(run))
        let theirs = "at://did:plc:someoneelse/to.atpota.tracker.number/abc"
        #expect(desk.page.state(of: record(theirs), suffix: .history) == .remote(theirs))
    }

    /// Gone is said only once a whole load came back without it.
    @Test func oneOfYoursThatIsntHere() async throws {
        let desk = try await Desk()
        let did = try #require(desk.store.did)
        let uri = "at://\(did)/to.atpota.tracker.number/nothere"
        guard case .missing(let gone) = desk.page.state(of: record(uri), suffix: nil) else {
            Issue.record("it isn't missing"); return
        }
        #expect(gone.why == .gone && gone.title == "This tracker is gone")
        #expect(!desk.page.saysLoadError(uri))

        let held = try await Desk("default", "-first-load", "hold", waits: false)
        #expect(held.page.state(of: record(uri), suffix: nil) == .loading)

        let failed = try await Desk("default", "-first-load", "fail", waits: false)
        try await failed.until { failed.store.status == .error }
        let mine = "at://\(try #require(failed.store.did))/to.atpota.tracker.number/nothere"
        guard case .missing(let unread) = failed.page.state(of: record(mine), suffix: nil) else {
            Issue.record("a failed load isn't said"); return
        }
        #expect(unread.why == .failed && unread.title == "This tracker didn’t load")
        #expect(failed.page.saysLoadError(mine) && !failed.page.saysLoadError("at://did:plc:other/a.b/c"))
        #expect(!failed.page.saysLoadError(nil))
        // The first load's failure is the app's toast, never this line.
        #expect(failed.page.loadNotice(stale: "These figures may be out of date.") == nil)
    }

    // MARK: - What the page shows (§7.3, §7.6)

    /// "This week, 14.1 of 20 km. 5.9 km to go this week."
    private func read(_ head: HeroModel) -> String {
        "\(head.label), \([head.value, head.unit].compactMap(\.self).filter { !$0.isEmpty }.joined(separator: " ")). \(head.note)"
    }

    @Test func theHead() async throws {
        let desk = try await Desk()
        #expect(read(try desk.hero("Run")) == "This week, 14.1 of 20 km. 5.9 km to go this week.")
        #expect(try desk.page.importSport(desk.tracker("Strength")) == nil)

        let library = try await Desk("library")
        #expect(read(try library.hero("Books")) == "This year, 5 books. 1 this month.")
        #expect(read(try library.hero("Films")) == "This year, 9 films. 3 this month.")
    }

    @Test func aPacesHead() async throws {
        let desk = try await Desk("pace")
        let books = try desk.hero("Books"), films = try desk.hero("Films")
        #expect(read(books) == "So far, 15 of 24 books. 9 books to go, on pace for Dec 27.")
        #expect(books.progress?.value == 15 && books.progress?.max == 24 && books.progress?.mark == 14.0 / 24)
        #expect(read(films) == "Since Jul 10, 9 of 12 films. 3 films to go, past Oct 8.")
        #expect(films.progress?.value == 9 && films.progress?.max == 12 && films.progress?.mark == nil)
    }

    @Test func aWorkoutsHead() async throws {
        let desk = try await Desk("workouts")
        #expect(read(try desk.hero("Running")) == "This week, 27.5 km. 4 runs.")
        #expect(read(try desk.hero("Cycling")) == "This week, 83.6 km. 2 rides.")
        #expect(read(try desk.hero("Pool swims")) == "This week, 2,200 m. 1 swim.")
        #expect(desk.page.importSport(try desk.tracker("Running"))?.plural == "runs")

        let running = try desk.tracker("Running")
        func head(_ change: (inout TrackerRef) -> Void) -> HeroModel {
            var t = running
            change(&t)
            return desk.page.hero(t, now: desk.now, clock: idle)
        }
        let reach = head {
            $0.value["goal"] = ["type": "reach", "scope": "current", "aggregation": "sum", "comparison": "atLeast", "basis": "field",
                                "key": "distance", "targetValue": 40_000_000, "period": "week"]
        }
        #expect(read(reach) == "This week, 27.5 of 40 km. 12.5 km to go this week.")
        #expect(reach.progress?.value == 0.6875)
        let streak = head {
            $0.value["goal"] = ["type": "streak", "cadence": ["frequency": "weekly", "timesPerPeriod": 6]]
        }
        #expect(read(streak) == "This week, 4 of 6 runs. 2 runs to go this week.")
        let noDistance = head { t in
            t.value["fields"] = .array((t.value["fields"]?.arrayValue ?? []).filter { $0.objectValue?["key"] != "distance" })
        }
        #expect(read(noDistance) == "This week, 4 runs. Last run yesterday.")

        let imperial = try await Desk("workouts", "-units", "imperial")
        #expect(read(try imperial.hero("Running")).hasPrefix("This week, 17.09 mi."))
        #expect(read(try imperial.hero("Pool swims")).hasPrefix("This week, 2,406 yd."))
    }

    /// A tile the head already prints is left out, and what a tile prints the
    /// month and the week leave to it.
    @Test func theTiles() async throws {
        #expect(try await Desk().tiles("Run").isEmpty)

        let desk = try await Desk("metrics")
        #expect(try desk.tiles("Run").map(\.label) == ["This month", "Longest day"])
        #expect(try desk.tiles("Run").map(\.text) == ["47.6 km", "10.0 km"])
        #expect(try desk.month("Run").meta == "7 days")
        #expect(try desk.month("Run", back: 1).meta.contains(" km · "))
        #expect(try desk.tiles("Ride").map(\.text) == ["57.50 km", "44.30 km", "22.5 km/h", "2:35 /km"])
        #expect(try desk.tiles("Reading").map(\.text) == ["2h 37m"])

        let workouts = try await Desk("workouts")
        #expect(try workouts.tiles("Running").map(\.label) == ["Pace this month", "Longest run"])
        #expect(try workouts.tiles("Cycling").map(\.text) == ["26.3 km/h", "80.2 km"])
        #expect(try workouts.tiles("Pool swims").map(\.text) == ["1:54 /100 m", "2,500 m"])
        #expect(try workouts.month("Running").meta == "67.4 km · 8 runs")
    }

    /// A clock running here counts toward the time tracked.
    @Test func aRunningClockIsInTheFigures() async throws {
        let desk = try await Desk("metrics")
        let reading = try desk.tracker("Reading")
        let before = desk.page.hero(reading, now: desk.now, clock: idle)
        desk.page.act(try #require(desk.page.foot(reading, now: desk.now).main), on: reading)
        let running = try #require(desk.store.runningTimer)
        #expect(running.trackerUri == reading.uri)
        let clock = ClockReading(running: running, liveSeconds: 3600)
        #expect(desk.page.hero(reading, now: desk.now, clock: clock).value != before.value)
        // On another tracker's page it adds nothing.
        let meditate = try desk.tracker("Meditate")
        #expect(desk.page.hero(meditate, now: desk.now, clock: clock) == desk.page.hero(meditate, now: desk.now, clock: idle))
        #expect(desk.page.foot(reading, now: desk.now).main?.kind == .stop)
    }

    /// A category the last session has in another spelling isn't the
    /// tracker's: a start in one tap begins with none, as its page's does.
    @Test func aStartWithTheLastCategory() async throws {
        let desk = try await Desk(), clocks = desk.container.clocks
        let study = try #require(desk.store.createTracker(.time, fields: ["name": "Study", "categories": ["Caf\u{E9}", "Desk"]]))
        func ran(_ category: String, at hour: Int) {
            desk.store.addTimeEntry(study, startedAt: "2026-10-18T0\(hour):00:00.000Z", endedAt: "2026-10-18T0\(hour):30:00.000Z", category: category)
        }
        ran("Desk", at: 7)
        #expect(clocks.lastCategory(of: study) == "Desk")
        ran("Cafe\u{301}", at: 8)
        #expect(clocks.lastCategory(of: study) == nil)
    }

    /// While the private parts are out a tile waits; where they can't be read
    /// it says so, and History leaves it to the tile.
    @Test func privateColumnsWait() async throws {
        let off = try await Desk("private-fields", "-spaces", "off")
        let ride = try off.tracker("Ride")
        #expect(try off.tiles("Ride").contains { $0.unavailable })
        #expect(off.page.recent(ride, now: off.now, compact: false).note == nil)
        let whole = off.page.history(ride, now: off.now, first: TrackerPageViewModel.olderRows)
        #expect(whole.note?.hasSuffix("which isn’t available here.") == true)

        let on = try await Desk("private-fields", "-spaces")
        let read = try on.tracker("Ride")
        try await on.until { on.store.privatePartsHold(for: read, entries: on.page.entries(of: read)) == nil }
        #expect(try !on.tiles("Ride").contains { $0.unavailable || $0.pending })
        #expect(on.page.history(read, now: on.now, first: 50).note == nil)
    }

    @Test func theMonth() async throws {
        let desk = try await Desk()
        let month = try desk.month("Run")
        #expect(desk.page.monthTitle(month, now: desk.now) == "October" && month.meta == "47.6 km · 7 days")
        #expect(month.hasPrev && !month.hasNext)
        let before = try desk.month("Run", back: 1)
        #expect(desk.page.monthTitle(before, now: desk.now) == "September" && before.hasNext)
        #expect(desk.page.isThisMonth(month.key, now: desk.now) && !desk.page.isThisMonth(before.key, now: desk.now))
        var past = month
        past.year = 2025
        #expect(desk.page.monthTitle(past, now: desk.now) == "October 2025")
    }

    @Test func aboutTheTracker() async throws {
        let desk = try await Desk()
        #expect(try desk.about("Run") == ["Asked in: Evening check-in", "Goal: 20 km a week", "Who can see it: Public"])
        #expect(try desk.about("Mood").last == "Who can see it: Off your profile")
        let run = desk.page.about(try desk.tracker("Run"), now: desk.now, editable: true)
        #expect(run.map(\.target) == [.checkin("evening"), .settings(.goal), .settings(.sharing)])
        #expect(run.map(\.visibility) == [nil, nil, .public])
        let kitchen = try desk.about("Kitchen reno")
        #expect(kitchen.contains { $0.hasPrefix("Finish by: ") } && !kitchen.contains { $0.hasPrefix("Goal") })

        // One that counts itself isn't asked for, and says where from.
        let connected = try await Desk("connected")
        #expect(try connected.about("Posts").contains("Counts: Bluesky posts"))
        #expect(try !connected.about("Posts").contains { $0.hasPrefix("Asked in") })
        let library = try await Desk("library")
        #expect(try library.about("Books").contains("Kept in: Bookhive"))
        #expect(try library.about("Films").contains("Kept in: Popfeed"))
    }

    /// A finish-by date never set is a row only where it can be set.
    @Test func aProjectWithNoDate() async throws {
        let desk = try await Desk()
        var project = try desk.tracker("Kitchen reno")
        project.value["targetDate"] = nil
        let editable = desk.page.about(project, now: desk.now, editable: true)
        #expect(editable.contains { $0.id == .finishBy && $0.value == "Not set" && $0.target == .settings(.input) })
        #expect(!desk.page.about(project, now: desk.now, editable: false).contains { $0.id == .finishBy })
    }

    @Test func aFormsRows() async throws {
        let desk = try await Desk("metrics")
        let strength = try desk.tracker("Strength")
        let last = try #require(desk.page.lastSession(strength))
        #expect(last.rows.contains { $0.words == "Squat 5×5 · 80 kg" } && last.day.contains("15"))
        #expect(desk.page.bests(strength, tiles: try desk.tiles("Strength"))
            == ["Deadlift 107.5 kg (Oct 3)", "Squat 80 kg (Oct 15)", "Row 57.5 kg (Oct 1)"])
        #expect(desk.page.bests(try desk.tracker("Ride"), tiles: try desk.tiles("Ride")) == ["Moving time 128 min"])
    }

    @Test func aNumbersWeek() async throws {
        let desk = try await Desk()
        let run = try desk.tracker("Run")
        #expect(desk.page.week(run, now: desk.now, without: []).map { "\($0.label) \($0.value)" }
            == ["Total 14.1 km", "Best day 8.0 km", "Days logged 2 of 7"])
        #expect(desk.page.week(run, now: desk.now, without: [.total, .bestDay]).map(\.label) == ["Days logged"])
        for (name, rows) in [
            ("Stretch", ["Days done 5 of 7", "Days missed 1"]), ("Mood", ["Average 3.3", "Days rated 6 of 7"]),
            ("Weight", ["Average 71.6 kg", "Lowest to highest 71.4 to 71.9 kg", "Days logged 7 of 7"]),
        ] {
            #expect(desk.page.week(try desk.tracker(name), now: desk.now, without: []).map { "\($0.label) \($0.value)" } == rows)
        }
    }

    // MARK: - The goal's pace (§7.14)

    /// "At this rate: 18 notes by Nov 27", "Halfway (12 books by Sep 28): Reached Sep 21".
    private func read(_ plan: GoalPlanSections) -> (pace: [String], checkpoints: [String]) {
        ((plan.pace?.rows ?? []).map { "\($0.title): \($0.value)" }, (plan.checkpoints?.rows ?? []).map {
            "\($0.title)\($0.subtitle.isEmpty ? "" : " (\($0.subtitle))"): \($0.value)"
        })
    }

    @Test func pace() async throws {
        let desk = try await Desk("pace")
        func plan(_ name: String) throws -> GoalPlanSections { try #require(desk.page.plan(try desk.tracker(name), now: desk.now)) }

        // The head says a number's pace, so its section has no line of it.
        let books = try plan("Books")
        #expect(books.pace?.meta == "" && books.pace?.line == "" && books.pace?.again == nil)
        #expect(read(books).pace == ["To get there: 3.9 books a month"])
        #expect(read(books).checkpoints == [
            "8 books by Aug 19: Reached Aug 20", "Halfway (12 books by Sep 28): Reached Sep 21", "18 books by Nov 17: 3 books to go",
        ])
        #expect(!books.restart && !books.addNext)

        let sketches = try plan("Sketchbook")
        #expect(sketches.pace?.meta == "8 of 40 notes" && sketches.pace?.line == "4 notes behind the pace for Nov 27.")
        #expect(read(sketches).pace == ["At this rate: 18 notes by Nov 27", "To get there: 5.5 notes a week"])
        #expect(read(sketches).checkpoints == ["10 notes by Oct 3: Missed by 6 notes", "Half the book (20 notes by Oct 28): 12 notes to go"])
        #expect(!sketches.restart && !sketches.addNext)

        let films = try plan("Films")
        #expect(films.pace?.rows.isEmpty == true && films.pace?.again == "Started again, it would run from Oct 9 to Jan 7, 2027.")
        #expect(read(films).checkpoints == ["6 films by Aug 24: Reached Sep 3"] && films.restart && !films.addNext)
        #expect(try desk.about("Films").contains("Goal: 12 films from Jul 10 to Oct 8"))

        #expect(desk.page.plan(try desk.tracker("Run"), now: desk.now) == nil)
        #expect(desk.page.plan(try desk.tracker("Kitchen reno"), now: desk.now) == nil)
    }

    /// A goal on a private column whose values aren't here draws no pace.
    @Test func aPaceIsHeld() async throws {
        let desk = try await Desk("private-fields", "-spaces", "off")
        var ride = try desk.tracker("Ride")
        let column = try #require((ride.value["fields"]?.arrayValue ?? []).first { $0.objectValue?["visibility"] == "private" })
        ride.value["goal"] = ["type": "reach", "scope": "overall", "aggregation": "sum", "comparison": "atLeast", "basis": "field",
                              "key": column.objectValue?["key"] ?? "", "target": 100_000, "endDate": "2026-12-31"]
        #expect(desk.page.plan(ride, now: desk.now) == nil)
    }

    /// Films' date has gone by: it starts over from the day after, and Undo
    /// puts back the goal it replaced.
    @Test func startAgain() async throws {
        let desk = try await Desk("pace")
        let films = try desk.tracker("Films")
        #expect(desk.page.plan(films, now: desk.now)?.restart == true)
        desk.page.startAgain(films, now: desk.now)
        let toast = try #require(desk.toasts.last)
        #expect(toast.message == "Started again: 12 films from Oct 9 to Jan 7, 2027." && toast.kind == .info)
        #expect(try desk.tracker("Films").goal != films.goal)
        let head = try desk.hero("Films")
        #expect(read(head) == "Since Oct 9, 0 of 12 films. 12 films to go, 1 films behind the pace for Jan 7, 2027.")
        #expect(abs((head.progress?.mark ?? 0) - 0.0833) < 0.0001)
        let plan = read(try #require(desk.page.plan(try desk.tracker("Films"), now: desk.now)))
        #expect(plan.pace == ["At this rate: 0 films by Jan 7, 2027", "To get there: 1 films a week"])
        #expect(plan.checkpoints == ["6 films by Nov 23: 6 films to go"])
        toast.action?.perform()
        #expect(try desk.tracker("Films").goal == films.goal)

        // With nothing to start over it writes nothing and says nothing.
        let count = desk.toasts.count
        desk.page.startAgain(try desk.tracker("Run"), now: desk.now)
        #expect(desk.toasts.count == count)
    }

    // MARK: - The foot (§7.4)

    @Test func whatTheFootOffers() async throws {
        let desk = try await Desk()
        func foot(_ name: String) throws -> PageFoot { desk.page.foot(try desk.tracker(name), now: desk.now) }
        #expect(try foot("Run").main?.label == "Log Run" && foot("Run").quick?.label == "5 km")
        #expect(try foot("Strength").quick?.ariaLabel == "Same again: Thursday’s session")
        #expect(try foot("Kitchen reno").main?.label == "Mark Splashback done")
        #expect(try foot("Garden log").quick == nil)
        let connected = try await Desk("connected")
        let posts = try connected.tracker("Posts")
        #expect(connected.page.foot(posts, now: connected.now).main == nil)
        #expect(connected.page.foot(posts, now: connected.now).reason == "It logs itself, so there’s nothing to log by hand.")
        #expect(connected.page.hasFoot(posts, now: connected.now))
        #expect(!connected.page.canEdit(posts) && !connected.page.canChange(posts))
    }

    /// Under a weekly total "5 km" adds to the day. A pick answers whether its
    /// button is felt: the store has its own haptic for a yes or no and a counter.
    @Test func aPresetLogs() async throws {
        let desk = try await Desk()
        let run = try desk.tracker("Run")
        let before = try desk.entries("Run").reduce(0) { $0 + ($1.value["value"]?.intValue ?? 0) }
        let runPick = try #require(desk.page.foot(run, now: desk.now).quick)
        #expect(desk.page.pick(runPick, of: run))
        #expect(try desk.entries("Run").reduce(0) { $0 + ($1.value["value"]?.intValue ?? 0) } == before + 50)
        #expect(desk.toasts.last?.message == "Added 5 km to Run" && desk.toasts.last?.kind == .success)
    }

    @Test func aYesNoTurnsOnAndOff() async throws {
        let desk = try await Desk()
        let stretch = try desk.tracker("Stretch")
        let quick = try #require(desk.page.foot(stretch, now: desk.now).quick)
        #expect(quick.label == "Mark done" && quick.pressed == false)
        #expect(desk.page.pick(quick, of: stretch) == false)
        let done = try #require(desk.page.foot(stretch, now: desk.now).quick)
        #expect(done.label == "Done" && done.pressed == true && done.ariaLabel == "Done: Stretch today. Undo")
        #expect(desk.page.pick(done, of: stretch) == false)
        #expect(desk.page.foot(stretch, now: desk.now).quick?.pressed == false)
        #expect(desk.toasts.isEmpty)
    }

    @Test func aCounterSteps() async throws {
        let desk = try await Desk()
        let water = try desk.tracker("Water")
        let before = try #require(desk.page.hero(water, now: desk.now, clock: idle).value.flatMap(Int.init))
        let waterPick = try #require(desk.page.foot(water, now: desk.now).quick)
        #expect(desk.page.pick(waterPick, of: water) == false)
        #expect(desk.page.hero(water, now: desk.now, clock: idle).value == String(before + 1))
    }

    /// Same again is each of the last session's rows once more.
    @Test func sameAgain() async throws {
        let desk = try await Desk()
        let strength = try desk.tracker("Strength")
        let last = try #require(desk.page.lastSession(strength)).rows.count, before = try desk.entries("Strength").count
        let strengthPick = try #require(desk.page.foot(strength, now: desk.now).quick)
        #expect(desk.page.pick(strengthPick, of: strength))
        #expect(try desk.entries("Strength").count == before + last)
        #expect(desk.toasts.last?.message == "Logged the same \(last) rows again")

        let workouts = try await Desk("workouts")
        let running = try workouts.tracker("Running")
        let runningPick = try #require(workouts.page.foot(running, now: workouts.now).quick)
        #expect(workouts.page.pick(runningPick, of: running))
        #expect(workouts.toasts.last?.message == "Logged the same run again")
    }

    @Test func whatTheMainActionOpens() async throws {
        let desk = try await Desk("library")
        let run = try desk.tracker("Run"), books = try desk.tracker("Books")
        desk.page.act(try #require(desk.page.foot(run, now: desk.now).main), on: run)
        #expect(desk.sheet == .log(run.uri, nil, nil, false))
        let add = try #require(desk.page.foot(books, now: desk.now).main)
        #expect(add.label == "Add a book")
        desk.page.act(add, on: books)
        #expect(desk.sheet == .library(books.uri))
    }

    @Test func aProjectsNextStepAndArchived() async throws {
        let desk = try await Desk()
        let kitchen = try desk.tracker("Kitchen reno")
        desk.page.act(try #require(desk.page.foot(kitchen, now: desk.now).main), on: kitchen)
        #expect(desk.page.foot(try desk.tracker("Kitchen reno"), now: desk.now).main?.label != "Mark Splashback done")

        desk.store.toggleArchive(try desk.tracker("Run"))
        let run = try desk.tracker("Run")
        #expect(desk.page.isArchived(run) && !desk.page.canEdit(run) && desk.page.canChange(run))
        let foot = desk.page.foot(run, now: desk.now)
        #expect(foot.main?.label == "Unarchive" && foot.quick == nil)
        desk.page.act(try #require(foot.main), on: run)
        #expect(!desk.page.isArchived(try desk.tracker("Run")))
    }

    // MARK: - History (§7.5)

    @Test func historyIsCutToThePage() async throws {
        let desk = try await Desk()
        let run = try desk.tracker("Run")
        let page = desk.page.recent(run, now: desk.now, compact: false), panel = desk.page.recent(run, now: desk.now, compact: true)
        #expect(page.items.count == 10 && page.hasMore && panel.items.count == 3 && panel.hasMore)
        #expect(page.items.prefix(3).map(\.day) == ["Yesterday", "Thu 15", "Sun 11"])
        let all = desk.page.history(run, now: desk.now, first: 1000)
        #expect(!all.hasMore && all.total == all.items.count && all.total == page.total)
        #expect(desk.page.countWords(run, 12) == "12 entries" && desk.page.countWords(run, 1) == "1 entry")
        let workouts = try await Desk("workouts")
        #expect(workouts.page.countWords(try workouts.tracker("Running"), 12) == "12 runs")
    }

    /// `at` tells two entries of a day apart; a number has one a day.
    @Test func whenEachRowWas() async throws {
        let desk = try await Desk()
        func rows(_ name: String) throws -> [HistoryItem] {
            desk.page.recent(try desk.tracker(name), now: desk.now, compact: false).items
        }
        #expect(try rows("Run").prefix(3).map(\.at) == ["", "", ""])
        #expect(try rows("Reading").prefix(2).map { "\($0.day) \($0.at)" } == ["Today 17:30", "Today 12:35"])
        #expect(try rows("Reading").prefix(2).allSatisfy { $0.time.isEmpty })
        #expect(try rows("Strength").prefix(2).map { "\($0.day) \($0.time) \($0.at)" } == ["Thu 15 20:41 20:41", "Thu 15 20:40 20:40"])
    }

    @Test func aWorkoutsRowsWithTheirRoutes() async throws {
        let desk = try await Desk("routes", "-spaces")
        let cycling = try desk.tracker("Cycling")
        try await desk.until { desk.store.privatePartsHold(for: cycling, entries: desk.page.entries(of: cycling)) == nil
            && desk.page.recent(cycling, now: desk.now, compact: false).items.contains { $0.route != nil } }
        let runs = desk.page.recent(try desk.tracker("Running"), now: desk.now, compact: false).items
        let first = try #require(runs.first)
        #expect(first.day == "Yesterday" && first.time == "09:00" && first.reading == "6.1 km · 31:47 · 5:13 /km")
        #expect(first.flag == .imported)
        #expect(runs.prefix(3).compactMap { $0.route?.label } == [
            "Route of the run yesterday, 6.1 km", "Route of the run on Thursday, 6 km", "Route of the run on Thursday, 5.2 km",
        ])
        #expect(desk.page.recent(cycling, now: desk.now, compact: false).items.compactMap { $0.route?.label } == [
            "Route of the ride on Friday, 55.6 km", "Route of the ride on Monday, 28 km", "Route of the ride on 9 Oct, 80.2 km",
        ])

        let off = try await Desk("routes", "-spaces", "off")
        #expect(off.page.recent(try off.tracker("Cycling"), now: off.now, compact: false).items.allSatisfy { $0.route == nil })
    }

    /// The newest route first under a workout's head: a public one from its
    /// entry, a private one from its part, and none where there is none.
    @Test func theNewestRoute() async throws {
        func label(_ desk: Desk, _ name: String) throws -> String? {
            guard case .route(let route) = desk.page.route(try desk.tracker(name), now: desk.now) else { return nil }
            return route.label
        }
        let desk = try await Desk("routes", "-spaces")
        let cycling = try desk.tracker("Cycling")
        try await desk.until { desk.page.route(cycling, now: desk.now).map { $0 != .loading } == true }
        #expect(try label(desk, "Running") == "Route of the run yesterday, 6.1 km")
        #expect(try label(desk, "Cycling") == "Route of the ride on Friday, 55.6 km")
        #expect(try label(desk, "Run") == nil)

        let off = try await Desk("routes", "-spaces", "off")
        #expect(off.page.route(try off.tracker("Cycling"), now: off.now) == nil)
        #expect(try label(off, "Running") == "Route of the run yesterday, 6.1 km")

        let plain = try await Desk("workouts")
        #expect(plain.page.route(try plain.tracker("Running"), now: plain.now) == nil)
    }

    /// While the parts are out only a private route is waited for, and only
    /// where there may be one.
    @Test func aPrivateRouteWaitsForItsPart() async throws {
        func waits(_ t: TrackerRef, _ rows: [EntryRef]) -> Bool {
            TrackerPageViewModel.waitsForRoute(FieldPrivacy.routeHold(t, entries: rows), rows)
        }
        // No parts yet, as on a device that has just signed in.
        let desk = try await Desk("routes")
        let cycling = try desk.tracker("Cycling"), rides = try desk.entries("Cycling")
        #expect(waits(cycling, rides))
        #expect(!waits(cycling, rides.filter { $0.value["auto"] != true }))
        #expect(!waits(try desk.tracker("Running"), try desk.entries("Running")))
    }

    /// The best of a workout, less what a tile over it says.
    @Test func aWorkoutsBest() async throws {
        func best(_ desk: Desk, _ name: String, tiles: [MetricTile]? = nil) throws -> [[String]] {
            desk.page.workoutBests(try desk.tracker(name), tiles: try tiles ?? desk.tiles(name), now: desk.now).map { [$0.label, $0.value, $0.meta] }
        }
        let desk = try await Desk("workouts")
        #expect(try best(desk, "Running") == [["Fastest", "4:45 /km", "Oct 15"]])
        #expect(try best(desk, "Cycling") == [["Fastest", "29.5 km/h", "Oct 12"]])
        #expect(try best(desk, "Pool swims") == [["Fastest", "1:45 /100 m", "Oct 14"]])
        #expect(try best(desk, "Running", tiles: []) == [["Longest", "21.1 km", "Oct 5"], ["Fastest", "4:45 /km", "Oct 15"]])
        #expect(try best(desk, "Cycling", tiles: []).first == ["Longest", "80.2 km", "Oct 9"])
        #expect(try best(desk, "Pool swims", tiles: []).first == ["Longest", "2,500 m", "Oct 7"])
        #expect(try best(desk, "Run").isEmpty)

        let imperial = try await Desk("workouts", "-units", "imperial")
        #expect(try best(imperial, "Running") == [["Fastest", "7:39 /mi", "Oct 15"]])
    }

    @Test func nothingLogged() async throws {
        let desk = try await Desk()
        #expect(desk.page.nothingWords(try desk.tracker("Run")) == "Nothing logged yet.")
        #expect(desk.page.nothingWords(try desk.tracker("Garden log")) == "Nothing written yet.")
        var picks = try desk.tracker("Garden log")
        picks.value["inputMethod"] = "choice"
        #expect(desk.page.nothingWords(picks) == "Nothing picked yet.")
    }

    /// A number's entry opens by its day, anything else by its rkey.
    @Test func editOpensTheEntry() async throws {
        let desk = try await Desk()
        let run = try desk.tracker("Run"), strength = try desk.tracker("Strength")
        let day = try #require(desk.page.recent(run, now: desk.now, compact: false).items.first).entry
        desk.page.edit(day, of: run)
        #expect(desk.sheet == .log(run.uri, "2026-10-17", nil, true))
        let row = try #require(desk.page.recent(strength, now: desk.now, compact: false).items.first).entry
        desk.page.edit(row, of: strength)
        #expect(desk.sheet == .log(strength.uri, "2026-10-15", row.rkey, true))
    }

    @Test func deleteAndItsUndo() async throws {
        let desk = try await Desk()
        let run = try desk.tracker("Run")
        let entry = try #require(desk.page.recent(run, now: desk.now, compact: false).items.first).entry
        let isGone = await desk.page.delete(entry, of: run) { _ in Issue.record("it asked"); return false }
        #expect(isGone)
        #expect(try !desk.entries("Run").contains { $0.rkey == entry.rkey })
        let toast = try #require(desk.toasts.last)
        #expect(toast.message == "Entry deleted" && toast.action?.label == "Undo")
        toast.action?.perform()
        try await desk.until { desk.store.entries(for: run.uri).contains { $0.rkey == entry.rkey } }
        // One already gone is nothing to delete, and nothing is said.
        let count = desk.toasts.count
        var ghost = entry
        ghost.rkey += "x"
        #expect(await !desk.page.delete(ghost, of: run) { _ in true })
        #expect(desk.toasts.count == count)
    }

    /// Photos can't be put back, so an entry with any asks first.
    @Test func anEntryWithPhotosAsks() async throws {
        let desk = try await Desk("journal")
        let withPhotos = desk.store.trackers.lazy.compactMap { t in
            desk.store.entries(for: t.uri).first { EntryActions.photoCount($0) > 0 }.map { (t, $0) }
        }.first
        let (tracker, entry) = try #require(withPhotos)
        var asked: [Int] = []
        #expect(await !desk.page.delete(entry, of: tracker) { asked.append($0); return false })
        #expect(desk.store.entries(for: tracker.uri).contains { $0.rkey == entry.rkey })
        #expect(await desk.page.delete(entry, of: tracker) { asked.append($0); return true })
        #expect(!desk.store.entries(for: tracker.uri).contains { $0.rkey == entry.rkey })
        #expect(asked == [EntryActions.photoCount(entry), EntryActions.photoCount(entry)])
        #expect(desk.toasts.last?.message.hasSuffix("deleted") == true && desk.toasts.last?.action == nil)
    }

    /// `it.text.length > 120 ? `${it.text.slice(0, 119)}…` : it.text`, in
    /// UTF-16 units as JS counts.
    @Test func aLongNoteIsCutInTheInspector() {
        let short = String(repeating: "a", count: 120)
        #expect(TrackerPageViewModel.cut(short) == short)
        #expect(TrackerPageViewModel.cut(short + "b") == String(repeating: "a", count: 119) + "…")
        #expect(TrackerPageViewModel.cut(String(repeating: "é", count: 121)) == String(repeating: "é", count: 119) + "…")
        #expect(TrackerPageViewModel.cut(String(repeating: "🏃", count: 60)) == String(repeating: "🏃", count: 60))
        #expect(TrackerPageViewModel.cut("a" + String(repeating: "🏃", count: 60)) == "a" + String(repeating: "🏃", count: 59) + "…")
    }

    @Test func theInspectorsFigureIsReadWhole() async throws {
        let desk = try await Desk()
        #expect(TrackerFigure.spoken(try desk.hero("Run")) == "This week, 14.1 of 20 km. 5.9 km to go this week.")
        #expect(TrackerFigure.spoken(HeroModel(label: "Weight", value: nil, unit: "", progress: nil, note: "Nothing yet.")) == "Weight. Nothing yet.")
    }

    /// What stands where someone else's figures would (`MetricTiles.jsx`).
    @Test func whereTheFiguresAre() {
        #expect(MetricHold.failed.words == "These figures didn’t load." && MetricHold.partial.words == MetricHold.failed.words)
        #expect(MetricHold.offline.words == "These figures load once you’re back online.")
        #expect(MetricHold.loading.words == nil && MetricHold.idle.words == nil)
    }

    /// An answer comes once; put away unanswered, it is no.
    @Test func aQuestionAboutPhotos() async {
        for answer in [true, false, nil] as [Bool?] {
            let got = await PhotoQuestion.ask(title: "Tomatoes", photos: 2) { question in
                #expect(question.title == "Tomatoes" && question.photos == 2)
                if let answer { question.settle(answer) }
                question.settle(false)
            }
            #expect(got == (answer ?? false))
        }
    }
}
