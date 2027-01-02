// What a hook's effects do with their dependencies: read some observable state
// and act each time it has changed (docs/ios/port/13-screens-social-you.md
// §1.3). A model starts one when its screen appears and stops it when the
// screen goes, so nothing is read for a screen nobody sees.

import Observation

@MainActor final class SocialWatch {
    /// One value followed, until it is replaced or the watch stops.
    private var checks: [Int: @MainActor () -> Void] = [:]
    private var last = 0

    var isRunning: Bool { !checks.isEmpty }

    /// Calls `act` with what `read` gives now, and again after each change to
    /// it. `read` must read observable state only, and `act` isn't watched.
    func follow<Value: Equatable>(_ read: @escaping @MainActor () -> Value, _ act: @escaping @MainActor (Value) -> Void) {
        last += 1
        let id = last
        var known: Value?
        checks[id] = { [weak self] in
            guard let self else { return }
            let value = withObservationTracking(read) { [weak self] in
                // Before the change is made, so the value is read again after it.
                Task { @MainActor in self?.checks[id]?() }
            }
            guard known != value else { return }
            known = value
            act(value)
        }
        checks[id]?()
    }

    /// Calls `act` each time the device comes back online, not at the start.
    func whenBackOnline(_ sync: SyncStatus, _ act: @escaping @MainActor () -> Void) {
        var was: Bool?
        follow({ [weak sync] in sync?.online ?? false }) { online in
            if online, was == false { act() }
            was = online
        }
    }

    /// Has the members of this account's groups counted, for a screen that says
    /// how many there are: once its groups are known, and again as the device
    /// comes back online.
    func followMemberCounts(_ cx: SocialContext) {
        follow({ [groups = cx.groups, sync = cx.sync] in sync.online && groups.status == .ready ? groups.mine : [] }) { [groups = cx.groups] mine in
            if !mine.isEmpty { Task { await groups.loadMemberCounts() } }
        }
    }

    func stop() {
        checks = [:]
    }
}
