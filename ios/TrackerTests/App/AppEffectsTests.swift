// What the app says on its own (docs/ios/port/11-screens-home-checkin.md §2.10,
// §2.11): the goal, celebration, level and double-stop watchers, and the toasts
// that stand for a state. The table of goals is `GoalWatcher.jsx` run over
// check-timeprojgame's fixture.

import Foundation
import Testing
import TrackerKit

@testable import Tracker

/// An account to read, at the table's moment, that nothing has loaded into.
@MainActor private struct Stage {
    let container: AppContainer
    var store: TrackerStore { container.store }
    var toasts: ToastCenter { container.toasts }
    var words: [String] { toasts.toasts.filter { !$0.leaving }.map(\.message) }

    init() throws {
        let arguments = try #require(try PreviewArguments(launch: ["Tracker", "-fixture", "default", "-now", "2026-12-17T12:00"]))
        container = .preview(try PreviewFixture.world(arguments, timeZone: try #require(TimeZone(identifier: "Europe/London"))))
    }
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
        let nsid = "to.atpota.tracker.number"
        return RepoRecord(uri: "at://did:plc:me/\(nsid)/\(rkey)", rkey: rkey, collection: nsid, value: [
            "name": .string(name), "inputMethod": "value", "unit": "books", "scale": 0, "createdAt": "2025-06-01T10:00:00Z",
            "goal": .object(["type": "reach", "aggregation": "sum", "direction": "increase", "targetValue": 24,
                             "deadline": "2026-12-31T12:00:00.000Z", "startDate": "2026-01-01T12:00:00.000Z", "checkpoints": .array(marks)]),
        ])
    }

    private func log(_ tracker: TrackerRef, _ day: String, _ value: Int) -> EntryRef {
        let nsid = "to.atpota.tracker.entry"
        return RepoRecord(uri: "at://did:plc:me/\(nsid)/\(tracker.rkey)-\(day)", rkey: "\(tracker.rkey)-\(day)", collection: nsid, value: [
            "tracker": .string(tracker.uri), "trackerKind": "number", "date": .string(day), "value": .int(value),
            "createdAt": .string("\(day)T09:00:00.000Z"),
        ])
    }

    private func reading(_ rows: [(TrackerRef, [Int])], held: Bool = false, status: LoadStatus = .ready) -> GoalWatcher.Reading {
        let entries = rows.map { tracker, values in
            (tracker.uri, zip(["2026-02-01", "2026-12-16", "2026-12-17"], values).map { log(tracker, $0, $1) })
        }
        return GoalWatcher.Reading(status: status, trackers: rows.map(\.0), entries: Dictionary(uniqueKeysWithValues: entries),
                                   partsState: PartsState(), viewer: stage.store.unitsViewer, held: held)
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

    /// The whole way: the account changes, the watcher reads it, the toast says it.
    @Test func aGoalMetIsSaid() async throws {
        let run = Task { await stage.container.watchers.run() }
        defer { run.cancel() }
        await stage.container.start()
        for _ in 0..<1000 where stage.store.loadedAt == nil { try await Task.sleep(for: .milliseconds(10)) }
        #expect(stage.words.isEmpty)
        // The undo of what was said takes the toast with it.
        let id = stage.container.celebrations.celebrate(["title": "Goal reached · Run"])
        for _ in 0..<500 where stage.words.isEmpty { try await Task.sleep(for: .milliseconds(10)) }
        #expect(stage.words == ["Goal reached · Run"])
        stage.container.celebrations.retract(id)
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
        // The first is no longer the last one said: it stands.
        effect.read(pending: nil, retracted: first)
        #expect(toasts.toasts.allSatisfy { !$0.leaving })
        effect.read(pending: nil, retracted: second)
        #expect(toasts.toasts.map(\.leaving) == [false, true])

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
        // The same title still: the level's own.
        watcher.read(.init(level: 7, held: false))
        await waits.end()
        #expect(stage.words.last == "Level 7 · Committed")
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
        SessionConflict(trackerUri: "at://did:plc:me/to.atpota.tracker.time/\(rkey)", startedAt: at, sessions: [])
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
