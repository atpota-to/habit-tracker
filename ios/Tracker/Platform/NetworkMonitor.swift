// Whether the device is online (docs/ios/port/02-store.md §3.9): the web's
// `navigator.onLine` and its `online` event. True until the system says
// otherwise, as the web's is.

import Network
import Observation
import Synchronization
import TrackerKit

@MainActor final class NetworkMonitor: ConnectivityProvider {
    /// The last word, for whoever asks off the main actor (`BFFClient`).
    private nonisolated let last = Mutex(true)
    private var watching: Task<Void, Never>?

    var isOnline: Bool { last.withLock { $0 } }
    nonisolated var isKnownOffline: Bool { last.withLock { !$0 } }

    /// Says each change, the first reading only when it is "offline".
    func start(_ changed: @escaping @MainActor (_ online: Bool) -> Void) {
        guard watching == nil else { return }
        watching = Task { [weak self] in
            for await path in NWPathMonitor() {
                guard let self else { return }
                set(online: path.status == .satisfied, changed)
            }
        }
    }

    private func set(online: Bool, _ changed: @MainActor (Bool) -> Void) {
        let was = last.withLock { state in
            defer { state = online }
            return state
        }
        if was != online { changed(online) }
    }

    deinit { watching?.cancel() }
}
