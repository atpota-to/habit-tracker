// A rise in level (docs/ios/port/11-screens-home-checkin.md §2.11;
// `src/app/effects/LevelWatcher.jsx`): "Level 7 · Sapling", with See it, once
// the level has held for a moment. The first level ever read is claimed
// without a word. When to wait and what to do are TrackerKit's `LevelClaim`.

import Observation
import TrackerKit

@MainActor final class LevelWatcher {
    private let store: TrackerStore
    private let celebrations: CelebrationCenter
    private let toasts: ToastCenter
    private let router: AppRouter
    private let level: () -> Int?
    private let sleep: (Duration) async throws -> Void
    private var holding: Task<Void, Never>?
    /// What the wait under way is for: only another one starts it again.
    private var last: Reading?

    /// - Parameter level: the level as it stands; nil until it can be worked out.
    init(store: TrackerStore, celebrations: CelebrationCenter, toasts: ToastCenter, router: AppRouter, level: @escaping () -> Int?,
         sleep: @escaping (Duration) async throws -> Void = { try await Task.sleep(for: $0) }) {
        self.store = store
        self.celebrations = celebrations
        self.toasts = toasts
        self.router = router
        self.level = level
        self.sleep = sleep
    }

    struct Reading: Equatable {
        var level: Int?
        var held: Bool
    }

    func run() async {
        let level = level, celebrations = celebrations
        for await reading in Observations({ Reading(level: level(), held: celebrations.held) }) { read(reading) }
        startOver()
    }

    func read(_ now: Reading) {
        guard now != last else { return }
        last = now
        holding?.cancel()
        holding = nil
        guard let level = now.level, LevelClaim.isWaiting(level: level, claimed: claimed, celebrationsHeld: now.held) else { return }
        holding = Task { [weak self, sleep] in
            try? await sleep(LevelClaim.settle)
            guard !Task.isCancelled else { return }
            self?.settle(at: level)
        }
    }

    private var claimed: Int? { store.progress?.progress.claimedLevel }

    /// The level has held.
    private func settle(at level: Int) {
        let was = claimed, step = LevelClaim.step(level: level, claimed: was, loaded: store.loadedAt != nil)
        if case .raise = step, let was {
            let title = LevelCurve.titleUnlocked(from: was, to: level) ?? LevelCurve.title(forLevel: level)
            toasts.push(LevelClaim.words(level: level, title: title), .info, ttl: LevelClaim.toastTTL,
                        action: ToastAction(label: LevelClaim.toastAction) { [weak router] in router?.openAchievements() })
        }
        // Its own task: another level read meanwhile doesn't call the claim off.
        if let level = step.claims { Task { [store] in await store.markLevelClaimed(Double(level)) } }
    }

    /// Another account's: a level still settling is not said under it.
    func startOver() {
        holding?.cancel()
        holding = nil
        last = nil
    }
}
