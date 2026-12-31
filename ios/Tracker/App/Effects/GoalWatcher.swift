// Says when something is finished (docs/ios/port/11-screens-home-checkin.md
// §2.11; `src/app/effects/GoalWatcher.jsx`): a goal first met, a project's last
// step, a streak's milestone, a checkpoint first reached. Each change of the
// account is compared with the one before by TrackerKit's `Completions`; the
// first is only where things stand.
//
// While celebrations are held (the check-in's cards) nothing is said, so what a
// check-in completed is said once, on its summary. Outside a hold, a
// celebration whose completion is undone (a second tap, a write refused and put
// back, a checkpoint deleted) is taken back.
//
// What a load brings in is never said: the app opens on its snapshot, so a goal
// met on the web or by another device arrives a moment later, done hours ago
// somewhere else. Each finished load (the store's `settledAt`) moves the
// baseline to where it left things (`Completions.rebaseOnLoad`); what a
// connected tracker or Apple Health writes after it still counts, as that is the
// first anyone hears of it.

import Foundation
import Observation
import TrackerKit

@MainActor final class GoalWatcher {
    private let store: TrackerStore
    private let celebrations: CelebrationCenter
    private let clock: any StoreClock
    /// The baseline: what has been said, or was never news.
    private var previous: CompletionSnapshot?
    /// Where things stood at the last look, held or not.
    private var latest: CompletionSnapshot?
    /// The load `latest` was read after.
    private var settled: Date?
    private let memory = Completions.Memory()
    /// The last celebration, while it can still be taken back.
    private var said: (id: Int, events: [CompletionEvent])?

    init(store: TrackerStore, celebrations: CelebrationCenter, clock: any StoreClock) {
        self.store = store
        self.celebrations = celebrations
        self.clock = clock
        settled = store.settledAt
    }

    /// What it reads of the account.
    struct Reading {
        var status: LoadStatus
        var trackers: [TrackerRef]
        var entries: [String: [EntryRef]]
        var partsState: PartsState
        var viewer: UnitsViewer
        var held: Bool
        /// When the last load came back; never left out, or what it brought in
        /// would be said.
        let settledAt: Date?
    }

    /// Follows the account until the task is cancelled.
    func run() async {
        let store = store, celebrations = celebrations
        let readings = Observations {
            Reading(status: store.status, trackers: store.trackers, entries: store.effectiveEntriesByTracker, partsState: store.partsState,
                    viewer: store.unitsViewer, held: celebrations.held, settledAt: store.settledAt)
        }
        for await reading in readings { read(reading) }
    }

    func read(_ now: Reading) {
        guard now.status == .ready else { return }
        let engine = GoalEngine(cal: clock.cal, viewer: now.viewer)
        let completions = Completions(engine: engine, project: ProjectModel(engine: engine, log: .silent), metrics: Metrics(cal: clock.cal))
        let next = completions.snapshot(now.trackers, now.entries, now: clock.now(), partsState: now.partsState, prev: latest ?? previous, memory: memory)
        if settled != now.settledAt {
            settled = now.settledAt
            previous = Completions.rebaseOnLoad(previous, before: latest, after: next)
        }
        latest = next
        if now.held, previous != nil { return }
        if let said, said.events.contains(where: { Self.isUndone($0, in: next) }) {
            celebrations.retract(said.id)
            self.said = nil
        }
        let events = Completions.events(prev: previous, next: next, trackers: now.trackers)
        previous = next
        guard let title = Self.title(events, trackers: now.trackers) else { return }
        said = (celebrations.celebrate(["title": title]), events)
    }

    /// Another account's: the next reading is only where it stands.
    func startOver() {
        previous = nil
        latest = nil
        said = nil
    }

    /// `completionUndone`: a goal or project no longer met, or its tracker
    /// gone; a streak back under its milestone; a checkpoint no longer reached,
    /// or gone from the goal.
    static func isUndone(_ event: CompletionEvent, in snapshot: CompletionSnapshot) -> Bool {
        switch event.kind {
        case .streak: (snapshot.streaks[event.uri] ?? 0) < (event.milestone ?? 0)
        case .checkpoint: snapshot.checkpoints[event.uri]?.first { $0.key == event.key }?.reached != true
        case .goal, .project: snapshot.met[event.uri] != true
        }
    }

    /// "Halfway reached · Books, and 1 more"; nil for nothing finished.
    static func title(_ events: [CompletionEvent], trackers: [TrackerRef]) -> String? {
        guard let first = events.first else { return nil }
        let name = trackers.first { $0.uri == first.uri }?.tracker.name ?? ""
        let title = name.isEmpty ? Completions.title(first) : "\(Completions.title(first)) · \(name)"
        return events.count > 1 ? "\(title), and \(events.count - 1) more" : title
    }
}
