import Observation

// state/toastStore.js (00 §3.12, 02 §1.17, §2.24, §3.8): the app's toasts.
//
// A toast is a line of words, with at most one button, that goes by itself
// after a while. 11's `ToastHost` draws `toasts` and calls `hold` while a
// toast has the focus, so it never times out under its reader (WCAG 2.2.1).

/// A toast's `type`: `info` is a plain notice and the default, `success` a
/// confirmation, `error` a failure.
public enum ToastKind: String, Sendable {
    case info, success, error
}

/// A toast's trailing button (Undo, See it): its label and what it does.
public struct ToastAction: Sendable {
    public let label: String
    public let perform: @MainActor @Sendable () -> Void

    public init(label: String, perform: @escaping @MainActor @Sendable () -> Void) {
        self.label = label
        self.perform = perform
    }
}

/// The toasts that are up, oldest first.
@MainActor @Observable public final class ToastCenter {
    /// One toast as it is drawn. `dismissible: false` draws no close
    /// button: a toast that stands for a state (signed out, the first load
    /// failed) and goes when the state does.
    public struct Toast: Identifiable, Sendable {
        public let id: Int
        public let message: String
        public let kind: ToastKind
        public let action: ToastAction?
        public let dismissible: Bool

        public init(id: Int, message: String, kind: ToastKind = .info, action: ToastAction? = nil, dismissible: Bool = true) {
            self.id = id
            self.message = message
            self.kind = kind
            self.action = action
            self.dismissible = dismissible
        }
    }

    /// `ACTION_TTL`: a toast with a button is up at least this long, so
    /// there is time to reach the button.
    public nonisolated static let actionTTL: Duration = .milliseconds(8000)

    public private(set) var toasts: [Toast] = []

    /// A timed toast's clock. `left` is what remains of its life, counted
    /// from `since` while it runs; held, it has no timer and `left` is what
    /// it will run on with.
    private struct Clock {
        var left: Duration
        var since: Duration = .zero
        var timer: StoreTimer?
        var held = false
    }

    @ObservationIgnored private var nextId = 1
    @ObservationIgnored private var clocks: [Int: Clock] = [:]
    @ObservationIgnored private let timers: any StoreTimers

    public init() {
        timers = SystemStoreTimers()
    }

    /// With timers of the caller's own: a test that moves time by hand.
    init(timers: any StoreTimers) {
        self.timers = timers
    }

    /// `pushToast`: puts a toast up and answers its id. Ids count from 1.
    ///
    /// The toast goes after `ttl`. A nil or zero `ttl` is no timer at all:
    /// the toast stays until it is dismissed, with an action or without.
    /// With a timer and an action it lives `max(ttl, actionTTL)`.
    @discardableResult
    public func push(_ message: String, _ kind: ToastKind = .info, ttl: Duration? = .milliseconds(3500),
                     action: ToastAction? = nil, dismissible: Bool = true) -> Int {
        let id = nextId
        nextId += 1
        toasts.append(Toast(id: id, message: message, kind: kind, action: action, dismissible: dismissible))
        // life = ttl && action ? Math.max(ttl, ACTION_TTL) : ttl
        if let ttl, ttl != .zero {
            clocks[id] = Clock(left: action == nil ? ttl : max(ttl, Self.actionTTL))
            run(id)
        }
        return id
    }

    /// `dismissToast`: takes a toast down now, and its timer with it.
    public func dismiss(_ id: Int) {
        clocks.removeValue(forKey: id)?.timer?.cancel()
        if let index = toasts.firstIndex(where: { $0.id == id }) {
            toasts.remove(at: index)
        }
    }

    /// `holdToast`: stops a toast's timer (`held`) or lets it go. Held, it
    /// stays up; let go, it runs on with the time it had left. A toast with
    /// no timer, or one that has gone, is unaffected.
    public func hold(_ id: Int, _ held: Bool) {
        guard var clock = clocks[id], clock.held != held else { return }
        clock.held = held
        if held, let timer = clock.timer {
            timer.cancel()
            clock.timer = nil
            clock.left = max(.zero, clock.left - (timers.now - clock.since))
        }
        clocks[id] = clock
        if !held { run(id) }
    }

    /// `toastShowing`: whether the toast is still up (not timed out, not
    /// closed).
    public func isShowing(_ id: Int) -> Bool {
        toasts.contains { $0.id == id }
    }

    /// Starts a clock's timer for what is left of it, unless it is held or
    /// already running.
    private func run(_ id: Int) {
        guard var clock = clocks[id], clock.timer == nil, !clock.held else { return }
        clock.since = timers.now
        clock.timer = timers.after(clock.left) { [weak self] in self?.dismiss(id) }
        clocks[id] = clock
    }
}
