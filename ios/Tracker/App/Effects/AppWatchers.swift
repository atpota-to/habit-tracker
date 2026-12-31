// The watchers of the account that speak wherever you are (docs/ios/port/
// 11-screens-home-checkin.md §2.11; `src/app/AppRoot.jsx`): a goal met, its
// celebration, a level reached, a clock two devices stopped. One of each for
// the app; `AppEffects` runs them while there is a window to say it in.

import TrackerKit

@MainActor final class AppWatchers {
    let goals: GoalWatcher
    let celebration: CelebrationEffect
    let levels: LevelWatcher
    let stops: ReconcileTimerWatcher
    let limits: LimitsWatcher
    private let leveling: LevelingModel

    init(store: TrackerStore, celebrations: CelebrationCenter, toasts: ToastCenter, router: AppRouter, leveling: LevelingModel,
         limits: LimitsWatcher, clock: any StoreClock) {
        self.leveling = leveling
        self.limits = limits
        goals = GoalWatcher(store: store, celebrations: celebrations, clock: clock)
        celebration = CelebrationEffect(celebrations: celebrations, toasts: toasts)
        levels = LevelWatcher(store: store, celebrations: celebrations, toasts: toasts, router: router,
                              level: { leveling.status == .ready ? (leveling.level, leveling.publicLevel) : nil })
        stops = ReconcileTimerWatcher(store: store, toasts: toasts, router: router)
    }

    /// Until the task it is called from is cancelled.
    func run() async {
        leveling.start()
        limits.start()
        defer {
            leveling.stop()
            limits.stop()
        }
        async let goals: Void = goals.run()
        async let celebration: Void = celebration.run()
        async let levels: Void = levels.run()
        async let stops: Void = stops.run()
        _ = await (goals, celebration, levels, stops)
    }

    /// The account is changing.
    func startOver() {
        goals.startOver()
        celebration.startOver()
        levels.startOver()
        stops.startOver()
    }
}
