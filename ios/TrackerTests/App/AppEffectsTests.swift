// What the app says on its own (docs/ios/port/11-screens-home-checkin.md §2.10,
// §2.11): the goal, celebration, level and double-stop watchers, and the toasts
// that stand for a state. The table of goals is `GoalWatcher.jsx` run over
// check-timeprojgame's fixture.

import Foundation
import Synchronization
import Testing
import TrackerKit

@testable import Tracker

/// An account to read, at the table's moment, that nothing has loaded into.
@MainActor private struct Stage {
    let world: PreviewWorld
    let clock: Moving
    let container: AppContainer
    var store: TrackerStore { container.store }
    var toasts: ToastCenter { container.toasts }
    var words: [String] { toasts.toasts.filter { !$0.leaving }.map(\.message) }

    init() throws {
        let arguments = try #require(try PreviewArguments(launch: ["Tracker", "-fixture", "default", "-now", "2026-12-17T12:00"]))
        world = try PreviewFixture.world(arguments, timeZone: try #require(TimeZone(identifier: "Europe/London")))
        clock = Moving(world.clock)
        container = .preview(world, clock: clock)
    }
}

/// The preview's clock, which a test can move: each load is told by its time.
nonisolated private final class Moving: StoreClock {
    private let instant: Mutex<Date>
    let cal: JSCalendar
    let locale: Locale

    init(_ clock: any StoreClock) {
        instant = Mutex(clock.now())
        cal = clock.cal
        locale = clock.locale
    }

    func now() -> Date { instant.withLock { $0 } }
    func go(on seconds: TimeInterval) { instant.withLock { $0 += seconds } }
}

@MainActor struct GoalWatcherTests {
    private let stage: Stage
    private let watcher: GoalWatcher

    init() throws {
        stage = try Stage()
        watcher = GoalWatcher(store: stage.store, celebrations: stage.container.celebrations, clock: stage.container.clock)
    }

    private static let marks: [JSONValue] = [
        .object(["value": 10, "date": "2026-06-30T12:00:00.000Z"]), .object(["value": 15, "name": "Halfway"]), .object(["value": 20, "name": "Almost there"]),
    ]

    private func books(_ name: String, rkey: String = "books", marks: [JSONValue] = marks) -> TrackerRef {
        let nsid = "app.ethogram.number"
        return RepoRecord(uri: "at://did:plc:me/\(nsid)/\(rkey)", rkey: rkey, collection: nsid, value: [
            "name": .string(name), "inputMethod": "value", "unit": "books", "scale": 0, "createdAt": "2025-06-01T10:00:00Z",
            "goal": .object(["type": "reach", "aggregation": "sum", "direction": "increase", "targetValue": 24,
                             "deadline": "2026-12-31T12:00:00.000Z", "startDate": "2026-01-01T12:00:00.000Z", "checkpoints": .array(marks)]),
        ])
    }

    private func log(_ tracker: TrackerRef, _ day: String, _ value: Int) -> EntryRef {
        let nsid = "app.ethogram.entry"
        return RepoRecord(uri: "at://did:plc:me/\(nsid)/\(tracker.rkey)-\(day)", rkey: "\(tracker.rkey)-\(day)", collection: nsid, value: [
            "tracker": .string(tracker.uri), "trackerKind": "number", "date": .string(day), "value": .int(value),
            "createdAt": .string("\(day)T09:00:00.000Z"),
        ])
    }

    private func reading(_ rows: [(TrackerRef, [Int])], held: Bool = false, status: LoadStatus = .ready, load: Int? = nil) -> GoalWatcher.Reading {
        let entries = rows.map { tracker, values in
            (tracker.uri, zip(["2026-02-01", "2026-12-16", "2026-12-17"], values).map { log(tracker, $0, $1) })
        }
        return GoalWatcher.Reading(status: status, trackers: rows.map(\.0), entries: Dictionary(uniqueKeysWithValues: entries),
                                   partsState: PartsState(), viewer: stage.store.unitsViewer, held: held,
                                   settledAt: load.map { Date(timeIntervalSince1970: Double($0)) } ?? stage.store.settledAt)
    }

    private var said: String? { stage.container.celebrations.pending?.payload["title"] }

    @Test(arguments: [
        (3, "Checkpoint reached · Books"), (8, "Halfway reached · Books"), (13, "Almost there reached · Books"), (20, "Goal reached · Books"),
    ])
    func oneLogSaysTheFurthestItReached(more: Int, title: String) {
        let tracker = books("Books")
        watcher.read(reading([(tracker, [8])]))
        // Where it stands as the account opens is nothing new.
        #expect(said == nil)
        watcher.read(reading([(tracker, [8, more])]))
        #expect(said == title)
    }

    @Test func aTrackerWithNoNameAndTwoAtOnce() {
        let bare = books("")
        watcher.read(reading([(bare, [8])]))
        watcher.read(reading([(bare, [8, 8])]))
        #expect(said == "Halfway reached")

        watcher.startOver()
        stage.container.celebrations.reset()
        let first = books("Books"), second = books("Films", rkey: "films")
        watcher.read(reading([(first, [8]), (second, [8])]))
        #expect(said == nil)
        watcher.read(reading([(first, [8, 3]), (second, [8, 8])]))
        #expect(said == "Checkpoint reached · Books, and 1 more")
    }

    /// Undone, it is taken back; more of the same leaves it; the checkpoint
    /// deleted while the toast may be up takes it back.
    @Test func whatIsUndoneIsTakenBack() throws {
        let celebrations = stage.container.celebrations, tracker = books("Books")
        func reach() throws -> Int {
            watcher.startOver()
            celebrations.reset()
            watcher.read(reading([(tracker, [8])]))
            watcher.read(reading([(tracker, [8, 8])]))
            let id = try #require(celebrations.pending?.id)
            celebrations.clear()
            return id
        }
        var id = try reach()
        watcher.read(reading([(tracker, [8])]))
        #expect(celebrations.retracted == id)
        // Forgotten: the same again retracts nothing.
        id = try reach()
        watcher.read(reading([(tracker, [8, 8, 1])]))
        #expect(celebrations.retracted == nil)
        watcher.read(reading([(books("Books", marks: [Self.marks[0], Self.marks[2]]), [8, 8, 1])]))
        #expect(celebrations.retracted == id)
        id = try reach()
        watcher.read(reading([]))
        #expect(celebrations.retracted == id)
    }

    /// During a check-in's cards the baseline stays, so its summary says once
    /// what the cards completed.
    @Test func aHoldSaysItOnceAfterwards() {
        let tracker = books("Books")
        watcher.read(reading([(tracker, [8])]))
        watcher.read(reading([(tracker, [8, 3])], held: true))
        watcher.read(reading([(tracker, [8, 8])], held: true))
        #expect(said == nil)
        watcher.read(reading([(tracker, [8, 8])]))
        #expect(said == "Halfway reached · Books")
        // A read that isn't whole is no reading.
        stage.container.celebrations.clear()
        watcher.read(reading([], status: .loading))
        #expect(stage.container.celebrations.retracted == nil)
    }

    /// Logged on the web, then brought in by a load: nothing just done here.
    @Test func whatALoadBringsInIsNeverSaid() {
        let tracker = books("Books")
        watcher.read(reading([(tracker, [8])]))
        watcher.read(reading([(tracker, [8, 8])], load: 1))
        #expect(said == nil)
        // A log here after it is said as ever, and so is one a later load leaves alone.
        watcher.read(reading([(tracker, [8, 8, 5])], load: 1))
        #expect(said == "Almost there reached · Books")
        // Two loads on, one that brings more.
        stage.container.celebrations.reset()
        watcher.read(reading([(tracker, [8, 8, 5])], load: 2))
        watcher.read(reading([(tracker, [8, 8, 8])], load: 3))
        #expect(said == nil)
    }

    /// A check-in's cards completed one, then a load came back with another: the
    /// summary says the first alone.
    @Test func aLoadDuringAHoldKeepsWhatWasDoneHere() {
        let first = books("Books"), second = books("Films", rkey: "films")
        watcher.read(reading([(first, [8]), (second, [8])]))
        watcher.read(reading([(first, [8, 8]), (second, [8])], held: true))
        watcher.read(reading([(first, [8, 8]), (second, [8, 8])], held: true, load: 1))
        #expect(said == nil)
        watcher.read(reading([(first, [8, 8]), (second, [8, 8])], load: 1))
        #expect(said == "Halfway reached · Books")
    }

    /// The first reading is taken under a hold too: an app that opens on a
    /// check-in has somewhere to start from.
    @Test func theFirstReadingIsNeverSaid() {
        let tracker = books("Books")
        watcher.read(reading([(tracker, [8, 8])], held: true))
        watcher.read(reading([(tracker, [8, 8])]))
        #expect(said == nil)
        watcher.read(reading([(tracker, [8, 8, 5])]))
        #expect(said == "Almost there reached · Books")
        // Another account's goal, met long ago, is only where it stands.
        stage.container.celebrations.reset()
        watcher.startOver()
        watcher.read(reading([(books("Theirs", rkey: "theirs"), [30])]))
        #expect(said == nil)
    }

    /// `completionUndone`, by kind.
    @Test func whatCountsAsUndone() {
        var snapshot = CompletionSnapshot()
        let goal = CompletionEvent(kind: .goal, uri: "a"), project = CompletionEvent(kind: .project, uri: "a")
        let streak = CompletionEvent(kind: .streak, uri: "a", milestone: 7)
        let mark = CompletionEvent(kind: .checkpoint, uri: "a", key: "15|", name: "Halfway")
        for event in [goal, project, streak, mark] { #expect(GoalWatcher.isUndone(event, in: snapshot)) }
        snapshot.met = ["a": true]
        snapshot.streaks = ["a": 7]
        snapshot.checkpoints = ["a": [CheckpointMark(key: "15|", reached: true, name: "")]]
        for event in [goal, project, streak, mark] { #expect(!GoalWatcher.isUndone(event, in: snapshot)) }
        snapshot.met = ["a": false]
        snapshot.streaks = ["a": 6]
        snapshot.checkpoints = ["a": [CheckpointMark(key: "15|", reached: false, name: "")]]
        for event in [goal, project, streak, mark] { #expect(GoalWatcher.isUndone(event, in: snapshot)) }
    }

    /// The whole way: the account changes, the watcher reads it, the toast says
    /// it. What a load brought in changes it too, and is not said.
    @Test func aGoalMetIsSaid() async throws {
        let store = stage.store
        let run = Task { await stage.container.watchers.run() }
        defer { run.cancel() }
        await stage.container.start()
        for _ in 0..<1000 where store.loadedAt == nil { try await Task.sleep(for: .milliseconds(10)) }
        try await Task.sleep(for: .milliseconds(200))
        func tracker(_ name: String) throws -> RepoRecord { try #require(store.trackers.first { $0.tracker.name == name }) }
        func isMet(_ tracker: RepoRecord) -> Bool? {
            GoalEngine(cal: stage.clock.cal, viewer: store.unitsViewer)
                .deriveGoalStatus(tracker, entries: store.effectiveEntriesByTracker[tracker.uri], now: stage.clock.now()).met
        }
        let ran = try tracker("Run"), water = try tracker("Water"), did = try #require(store.did)
        #expect(stage.words.isEmpty && isMet(ran) == false && isMet(water) == false)

        // Logged on the web, a second ago: this load brings it.
        stage.world.services.put(["tracker": .string(ran.uri), "trackerKind": "number", "date": "2026-12-17", "value": 300,
                                  "createdAt": "2026-12-17T11:59:00.000Z"], did: did, collection: "app.ethogram.entry", rkey: "ran-on-the-web")
        stage.clock.go(on: 60)
        await store.load()
        #expect(isMet(ran) == true)
        try await Task.sleep(for: .milliseconds(200))
        #expect(stage.toasts.toasts.isEmpty)

        // Logged here, it is the first thing said.
        #expect(store.logNumber(water, value: 50).ok)
        for _ in 0..<500 where stage.words.isEmpty { try await Task.sleep(for: .milliseconds(10)) }
        #expect(stage.words == ["Goal reached · Water"] && stage.toasts.toasts.map(\.id) == [1])
        // The undo of what was said takes the toast with it.
        #expect(store.logNumber(water, value: 0).ok)
        for _ in 0..<500 where !stage.words.isEmpty { try await Task.sleep(for: .milliseconds(10)) }
        #expect(stage.words.isEmpty)
    }
}

@MainActor struct CelebrationEffectTests {
    /// Once an id, with the haptic; taken back only while it is the last said.
    @Test func itIsSaidOnce() throws {
        let celebrations = CelebrationCenter(), toasts = ToastCenter()
        var felt = 0
        let effect = CelebrationEffect(celebrations: celebrations, toasts: toasts) { felt += 1 }
        let first = celebrations.celebrate(["title": "Goal reached · Run"])
        effect.read(pending: celebrations.pending, retracted: nil)
        effect.read(pending: CelebrationCenter.Pending(id: first, payload: ["title": "Goal reached · Run"]), retracted: nil)
        #expect(felt == 1 && toasts.toasts.map(\.message) == ["Goal reached · Run"])
        #expect(toasts.toasts.first?.kind == .success && celebrations.pending == nil)

        let second = celebrations.celebrate(["title": "Project complete · Deck"])
        effect.read(pending: celebrations.pending, retracted: nil)
        // It took the first one's place, and the first taken back leaves it be.
        effect.read(pending: nil, retracted: first)
        #expect(toasts.toasts.filter { !$0.leaving }.map(\.message) == ["Project complete · Deck"])
        effect.read(pending: nil, retracted: second)
        #expect(toasts.toasts.allSatisfy { $0.leaving })

        // Another account's is not taken back.
        let third = celebrations.celebrate(["title": "7-day streak · Read"])
        effect.read(pending: celebrations.pending, retracted: nil)
        effect.startOver()
        effect.read(pending: nil, retracted: third)
        #expect(toasts.toasts.last?.leaving == false)
    }
}

@MainActor struct LevelWatcherTests {
    /// A wait the test ends.
    @MainActor final class Waits {
        var asked: [Duration] = []
        private var going: [CheckedContinuation<Void, any Error>] = []

        func sleep(_ duration: Duration) async throws {
            asked.append(duration)
            try await withCheckedThrowingContinuation { going.append($0) }
        }

        func end() async {
            for _ in 0..<200 where going.isEmpty { await Task.yield() }
            going.forEach { $0.resume() }
            going = []
            for _ in 0..<200 { await Task.yield() }
        }
    }

    private func loaded() async throws -> Stage {
        let stage = try Stage()
        await stage.container.start()
        for _ in 0..<1000 where stage.store.loadedAt == nil { try await Task.sleep(for: .milliseconds(10)) }
        try #require(stage.store.loadedAt != nil)
        return stage
    }

    private func watcher(_ stage: Stage, _ waits: Waits) -> LevelWatcher {
        LevelWatcher(store: stage.store, celebrations: stage.container.celebrations, toasts: stage.toasts, router: stage.container.router,
                     level: { nil }, sleep: waits.sleep)
    }

    private func claim(_ level: Int, _ stage: Stage) async throws {
        await stage.store.markLevelClaimed(Double(level))
        for _ in 0..<200 where stage.store.progress?.progress.claimedLevel != level { try await Task.sleep(for: .milliseconds(5)) }
        #expect(stage.store.progress?.progress.claimedLevel == level)
    }

    @Test func aRiseThatHoldsIsSaidAndClaimed() async throws {
        let stage = try await loaded(), waits = Waits()
        stage.container.router.gate(.ready)
        try await claim(4, stage)
        let watcher = watcher(stage, waits)
        watcher.read(.init(level: 6, held: false))
        #expect(stage.words.isEmpty)
        await waits.end()
        #expect(waits.asked == [LevelClaim.settle])
        #expect(stage.words == ["Level 6 · Committed"] && stage.toasts.toasts.last?.action?.label == "See it")
        for _ in 0..<200 where stage.store.progress?.progress.claimedLevel != 6 { try await Task.sleep(for: .milliseconds(5)) }
        #expect(stage.store.progress?.progress.claimedLevel == 6)
        stage.toasts.toasts.last?.action?.perform()
        #expect(stage.container.router.currentPath == Paths.achievementsPath)
        // Claimed: nothing more to say.
        watcher.read(.init(level: 6, held: true))
        watcher.read(.init(level: 6, held: false))
        await waits.end()
        #expect(stage.words.count == 1)
        // This device's own mark, too.
        #expect(stage.store.levelSaid == 6)
        // The same title still: the level's own.
        watcher.read(.init(level: 7, held: false))
        await waits.end()
        #expect(stage.words.last == "Level 7 · Committed")
    }

    /// A level private spaces lifted is said, and kept on this device alone.
    @Test func aRisePrivateSpacesLifted() async throws {
        let stage = try await loaded(), waits = Waits()
        try await claim(1, stage)
        stage.store.markLevelSaid(12)
        let watcher = watcher(stage, waits)
        watcher.read(.init(level: 13, publicLevel: 1, held: false))
        await waits.end()
        #expect(stage.words == ["Level 13 · Dedicated"])
        #expect(stage.store.levelSaid == 13 && stage.store.progress?.progress.claimedLevel == 1)
    }

    /// One that doesn't hold, one under a check-in's cards and one lower.
    @Test func whatIsNotSaid() async throws {
        let stage = try await loaded(), waits = Waits()
        try await claim(6, stage)
        let watcher = watcher(stage, waits)
        watcher.read(.init(level: 7, held: false))
        watcher.read(.init(level: 6, held: false))
        await waits.end()
        #expect(stage.words.isEmpty)
        watcher.read(.init(level: 8, held: true))
        await waits.end()
        #expect(stage.words.isEmpty)
        watcher.read(.init(level: nil, held: false))
        watcher.read(.init(level: 3, held: false))
        await waits.end()
        #expect(stage.words.isEmpty && stage.store.progress?.progress.claimedLevel == 6)
        // The account changes while one settles.
        watcher.read(.init(level: 9, held: false))
        watcher.startOver()
        await waits.end()
        #expect(stage.words.isEmpty)
    }
}

@MainActor struct ReconcileTimerWatcherTests {
    private func conflict(_ rkey: String, _ at: String = "2026-12-16T09:00:00.000Z") -> SessionConflict {
        SessionConflict(trackerUri: "at://did:plc:me/app.ethogram.time/\(rkey)", startedAt: at, sessions: [])
    }

    @Test func eachIsSaidOnceAndNotOnItsOwnPage() async throws {
        let stage = try Stage(), router = stage.container.router
        await stage.container.start()
        router.gate(.ready)
        let watcher = ReconcileTimerWatcher(store: stage.store, toasts: stage.toasts, router: router)
        let guitar = conflict("guitar"), deep = conflict("deep")
        watcher.read([guitar])
        #expect(stage.words == ["A timer was stopped on two devices"])
        #expect(stage.toasts.toasts.first?.kind == .info && stage.toasts.toasts.first?.action?.label == "Resolve")
        // Still there, and once more from another load: said already.
        watcher.read([guitar])
        watcher.read([])
        watcher.read([guitar])
        #expect(stage.words.count == 1)

        stage.toasts.toasts.first?.action?.perform()
        #expect(router.currentPath == Paths.trackerPath(guitar.trackerUri))
        #expect(router.hints.takeReconcile(guitar.trackerUri))
        // On its page now, a second clock of the same tracker's is the page's to say.
        watcher.read([guitar, conflict("guitar", "2026-12-17T08:00:00.000Z")])
        #expect(stage.words.count == 1)
        // Two at once are one toast, for the one that is elsewhere.
        watcher.read([conflict("guitar", "2026-12-17T09:00:00.000Z"), deep, conflict("code")])
        #expect(stage.words.count == 2)
        stage.toasts.toasts.last?.action?.perform()
        #expect(router.currentPath == Paths.trackerPath(deep.trackerUri))

        watcher.startOver()
        watcher.read([guitar])
        #expect(stage.words.count == 3)
    }
}

@MainActor struct StateToastTests {
    private let toasts = ToastCenter()
    private let one = StateToast(message: "One", isError: false, action: "Go"), two = StateToast(message: "Two", isError: true, action: nil)

    private var up: [String] { toasts.toasts.filter { !$0.leaving }.map(\.message) }
    /// The 160 ms a toast takes to go.
    private func leave() async throws {
        for _ in 0..<500 where toasts.toasts.contains(where: \.leaving) { try await Task.sleep(for: .milliseconds(10)) }
    }

    @Test func oneWhileItHolds() async throws {
        let keeper = StateToastKeeper(toasts: toasts)
        keeper.update(show: false, toast: one)
        #expect(up.isEmpty && !keeper.isGone)
        keeper.update(show: true, toast: one)
        #expect(!keeper.isGone, "nothing for the view to hear in the frame it came")
        keeper.update(show: true, toast: one)
        #expect(up == ["One"])
        #expect(toasts.toasts.first?.dismissible == false && toasts.toasts.first?.kind == .info)
        // Other words replace it.
        keeper.update(show: true, toast: two)
        #expect(up == ["Two"] && toasts.toasts.last?.kind == .error)
        keeper.update(show: false, toast: two)
        #expect(up.isEmpty)
        try await leave()
        keeper.update(show: true, toast: one)
        keeper.end()
        #expect(up.isEmpty)
    }

    /// Its action ran and the state still holds: it comes back, once the first
    /// has gone, and runs this drawing's action.
    @Test func itComesBack() async throws {
        let keeper = StateToastKeeper(toasts: toasts)
        var ran: [String] = []
        keeper.perform = { ran.append("old") }
        keeper.update(show: true, toast: one)
        keeper.perform = { ran.append("new") }
        toasts.toasts.first?.action?.perform()
        #expect(ran == ["new"])
        toasts.dismiss(try #require(toasts.toasts.first?.id))
        #expect(keeper.isUp)
        keeper.update(show: true, toast: one)
        #expect(up.isEmpty)
        try await leave()
        #expect(!keeper.isUp && keeper.isGone)
        keeper.update(show: true, toast: one)
        #expect(up == ["One"] && !keeper.isGone)
    }
}

@MainActor struct PreferencesSyncTests {
    /// The account's own setting, and the next account's: one without a record
    /// of its own has haptics on, whatever the last one chose.
    @Test func hapticsFollowTheAccount() {
        let theme = ThemeController(kv: MemoryKeyValueStore())
        defer { Haptics.enabled = nil }
        PreferencesSync.apply(.init(theme: .dark, haptics: false), theme)
        #expect(Haptics.enabled == false && theme.choice == .dark)
        PreferencesSync.apply(nil, theme)
        #expect(Haptics.enabled == nil && theme.choice == .dark)
    }
}
