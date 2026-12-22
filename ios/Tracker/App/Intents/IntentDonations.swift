// What the system is told of your own logging, so it can offer the next one
// (docs/ios/port/21-appintents-siri.md §9). A donation is kept outside the
// app's reach: never a note's words, a form's figures, or a figure that shows
// only in the app. What an intent did is known already, and said to nobody.

import AppIntents
import TrackerIntents
import TrackerKit

@MainActor final class IntentDonations {
    private let store: TrackerStore
    private let donate: (any AppIntent) -> Void
    /// Told of a yes or no ticked by hand.
    var didTick: (() -> Void)?
    /// More than nothing while an intent, or what one asked for, is being done.
    private var quiet = 0

    init(_ store: TrackerStore, donate: @escaping (any AppIntent) -> Void) {
        self.store = store
        self.donate = donate
        store.didLog = { [weak self] in self?.logged($0, $1) }
    }

    /// Does what an intent asked for, telling nobody.
    func withoutDonating<T>(_ work: () throws -> T) rethrows -> T {
        quiet += 1
        defer { quiet -= 1 }
        return try work()
    }

    func startedClock(_ tracker: RepoRecord, category: String?) {
        guard let snapshot = snapshot(tracker) else { return }
        donate(StartTimerIntent(tracker: TimeTrackerEntity(snapshot: snapshot), category: category))
    }

    func stoppedClock() {
        if quiet == 0 { donate(StopTimerIntent()) }
    }

    private func snapshot(_ tracker: RepoRecord) -> TrackerSnapshot? {
        guard quiet == 0 else { return nil }
        let snapshot = store.trackerSnapshot(store.tracker(byUri: tracker.uri) ?? tracker)
        return snapshot.figuresInApp ? nil : snapshot
    }

    private func logged(_ tracker: RepoRecord, _ value: Int?) {
        guard let snapshot = snapshot(tracker) else { return }
        switch snapshot.substrate {
        case .number:
            guard let value else { return }
            if snapshot.inputMethod == InputMethod.toggle.rawValue {
                guard value >= 1 else { return }
                donate(MarkHabitDoneIntent(habit: HabitEntity(snapshot: snapshot)))
                didTick?()
                return
            }
            guard let figure = Figures.storedToDisplayNumber(FigureHolder(tracker), Double(value), viewer: store.unitsViewer) else { return }
            donate(LogValueIntent(tracker: NumberTrackerEntity(snapshot: snapshot), value: figure,
                                  unit: snapshot.dimension == nil ? nil : snapshot.unit.flatMap(IntentUnit.init(rawValue:))))
        case .list:
            let intent = AddNoteIntent()
            intent.tracker = ListTrackerEntity(snapshot: snapshot)
            donate(intent)
        case .dataset where snapshot.entryMode == "workout": donate(LogWorkoutIntent(tracker: WorkoutTrackerEntity(snapshot: snapshot)))
        case .time, .dataset, .game, .project: break
        }
    }
}
