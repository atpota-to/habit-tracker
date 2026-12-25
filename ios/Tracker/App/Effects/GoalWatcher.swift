// Says when something is finished (docs/ios/port/11-screens-home-checkin.md
// §2.11; `src/app/effects/GoalWatcher.jsx`): a goal first met, a project's last
// step, a streak's milestone, a checkpoint first reached. Each change of the
// account is compared with the one before by TrackerKit's `Completions`; the
// first is only where things stand.
//
// While celebrations are held (the check-in's cards) nothing is read, so what a
// check-in completed is said once, on its summary. Outside a hold, a
// celebration whose completion is undone (a second tap, a write refused and put
// back, a checkpoint deleted) is taken back.

import Observation
import TrackerKit

@MainActor final class GoalWatcher {
    private let store: TrackerStore
    private let celebrations: CelebrationCenter
    private let clock: any StoreClock
    private var previous: CompletionSnapshot?
    private let memory = Completions.Memory()
    /// The last celebration, while it can still be taken back.
    private var said: (id: Int, events: [CompletionEvent])?

    init(store: TrackerStore, celebrations: CelebrationCenter, clock: any StoreClock) {
        self.store = store
        self.celebrations = celebrations
        self.clock = clock
    }

    /// What it reads of the account.
    struct Reading {
        var status: LoadStatus
        var trackers: [TrackerRef]
        var entries: [String: [EntryRef]]
        var partsState: PartsState
        var viewer: UnitsViewer
        var held: Bool
    }

    /// Follows the account until the task is cancelled.
    func run() async {
        let store = store, celebrations = celebrations
        let readings = Observations {
            Reading(status: store.status, trackers: store.trackers, entries: store.effectiveEntriesByTracker, partsState: store.partsState,
                    viewer: store.unitsViewer, held: celebrations.held)
        }
        for await reading in readings { read(reading) }
    }

    func read(_ now: Reading) {
        guard now.status == .ready, !(now.held && previous != nil) else { return }
        let engine = GoalEngine(cal: clock.cal, viewer: now.viewer)
        let completions = Completions(engine: engine, project: ProjectModel(engine: engine, log: .silent), metrics: Metrics(cal: clock.cal))
        let next = completions.snapshot(now.trackers, now.entries, now: clock.now(), partsState: now.partsState, prev: previous, memory: memory)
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
