// Stands where the notification centre is while the app runs over a sample
// account (`-push`, docs/ios/README.md A4.3): it keeps what it is given,
// shows nothing, and answers as it was told to.

#if DEBUG
import Synchronization
import TrackerKit

nonisolated final class PreviewNotifications: NotificationSystem {
    private struct State {
        var permission: NotificationPermission
        var waiting: [ReminderNotice] = []
        var shown: [ReminderNotice] = []
        var open: (@MainActor (String) -> Void)?
        /// Everything it was asked to change, in order.
        var log: [String] = []
        /// Every number the app's icon was given.
        var badges: [Int] = []
    }

    private let state: Mutex<State>

    init(_ push: PreviewArguments.Push = .granted) {
        let permission: NotificationPermission = switch push {
        case .granted, .system: .granted
        case .notAsked: .notAsked
        case .denied: .denied
        }
        state = Mutex(State(permission: permission))
    }

    var log: [String] { state.withLock(\.log) }
    var badges: [Int] { state.withLock(\.badges) }

    /// As Settings would.
    func set(_ permission: NotificationPermission) { state.withLock { $0.permission = permission } }

    /// The moment came.
    func show(_ identifier: String) {
        state.withLock { state in
            guard let at = state.waiting.firstIndex(where: { $0.identifier == identifier }) else { return }
            state.shown.append(state.waiting.remove(at: at))
        }
    }

    @MainActor func press(_ path: String) { state.withLock(\.open)?(path) }

    @MainActor func start(open: @escaping @MainActor (String) -> Void) { state.withLock { $0.open = open } }

    func permission() async -> NotificationPermission { state.withLock(\.permission) }

    /// Allowed, the first time it asks.
    func requestPermission() async -> NotificationPermission {
        state.withLock { state in
            if state.permission == .notAsked { state.permission = .granted }
            return state.permission
        }
    }

    func waiting() async -> [ReminderNotice] { state.withLock(\.waiting) }
    func shown() async -> [ReminderNotice] { state.withLock(\.shown) }

    func add(_ reminder: PlannedReminder) async -> Bool {
        state.withLock { state in
            guard state.permission == .granted else { return false }
            state.waiting.removeAll { $0.identifier == reminder.identifier }
            state.waiting.append(ReminderNotice(reminder))
            state.log.append("+ \(reminder.identifier)")
            return true
        }
    }

    func removeWaiting(_ identifiers: [String]) {
        state.withLock { state in
            state.waiting.removeAll { identifiers.contains($0.identifier) }
            state.log += identifiers.sorted().map { "- \($0)" }
        }
    }

    func removeShown(_ identifiers: [String]) {
        state.withLock { state in
            state.shown.removeAll { identifiers.contains($0.identifier) }
            state.log += identifiers.sorted().map { "x \($0)" }
        }
    }

    func setBadge(_ count: Int) { state.withLock { $0.badges.append(count) } }
}
#endif
