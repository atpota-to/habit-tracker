// "A timer was stopped on two devices" (docs/ios/port/
// 11-screens-home-checkin.md §2.11; `src/app/effects/
// ReconcileTimerWatcher.jsx`): said once a session for each clock two devices
// stopped, except on its own tracker's page, which shows the two itself.

import Observation
import TrackerKit

@MainActor final class ReconcileTimerWatcher {
    private let store: TrackerStore
    private let toasts: ToastCenter
    private let router: AppRouter
    private var seen: Set<String> = []

    init(store: TrackerStore, toasts: ToastCenter, router: AppRouter) {
        self.store = store
        self.toasts = toasts
        self.router = router
    }

    func run() async {
        let store = store
        for await conflicts in Observations({ store.timerConflicts }) { read(conflicts) }
    }

    /// The page is read as the conflict arrives, not watched: moving between
    /// pages never says it.
    func read(_ conflicts: [SessionConflict]) {
        let fresh = conflicts.filter { seen.insert("\($0.trackerUri)::\($0.startedAt)").inserted }
        // The page a link is still waiting to open counts as the one showing.
        let page = HostSettings.withoutTrailingSlashes(router.gatePath)
        guard let away = fresh.first(where: { HostSettings.withoutTrailingSlashes(Paths.trackerPath($0.trackerUri)) != page }) else { return }
        let uri = away.trackerUri
        toasts.push("A timer was stopped on two devices", .info, ttl: .milliseconds(8000),
                    action: ToastAction(label: "Resolve") { [weak router] in router?.openReconcile(uri) })
    }

    func startOver() { seen = [] }
}
