// Transient words over the page (docs/ios/port/00-conventions.md §3.12;
// 02-store.md §1.17, §2.24, §3.8; `src/state/toastStore.js`): saved, undone,
// refused, with an optional action (Undo, See it). The app's `ToastHost`
// draws them and holds the one under the finger or in focus.
//
// Each timed toast has a clock: what is left of its life, counted while it
// runs. Held, it stops; let go, it runs on with what was left (WCAG 2.2.1).

import Foundation
import Observation

/// How a toast is drawn. A failure says `.error` itself; plain words are
/// never a scary red.
public enum ToastKind: String, Sendable { case info, success, error }

/// A toast's one button.
public struct ToastAction: Sendable {
    public let label: String
    public let perform: @MainActor @Sendable () -> Void

    public init(label: String, perform: @escaping @MainActor @Sendable () -> Void) {
        self.label = label
        self.perform = perform
    }
}

@MainActor @Observable public final class ToastCenter {
    /// `ACTION_TTL`: a toast with an action is up at least this long, so there
    /// is time to reach it.
    public static let actionTTL: Duration = .milliseconds(8000)
    /// `LEAVE_MS`: how long a dismissed toast is drawn fading out.
    public static let leaveInterval: Duration = .milliseconds(160)

    public struct Toast: Identifiable, Sendable {
        public let id: Int
        public let message: String
        public let kind: ToastKind
        public let action: ToastAction?
        /// false draws no close button: the toast stands for a state (signed
        /// out, the first load failed) and goes when the state does.
        public let dismissible: Bool
        /// It only confirms ("Logged 2 km"): timed, with nothing to press, no
        /// failure to say and nothing gone. The next toast takes its place.
        public let brief: Bool
        /// VoiceOver goes to its action once it is up: what it was on has gone.
        public let takesFocus: Bool
        /// Dismissed: fading out, taking no touch, about to be removed.
        public var leaving = false

        public init(id: Int, message: String, kind: ToastKind, action: ToastAction?, dismissible: Bool,
                    brief: Bool = false, takesFocus: Bool = false, leaving: Bool = false) {
            self.id = id
            self.message = message
            self.kind = kind
            self.action = action
            self.dismissible = dismissible
            self.brief = brief
            self.takesFocus = takesFocus
            self.leaving = leaving
        }
    }

    /// Oldest first, the leaving ones included.
    public private(set) var toasts: [Toast] = []

    /// A timed toast's clock: `left` counts down from `since` while `timer`
    /// runs.
    private struct Life {
        var left: Duration
        var since: Duration = .zero
        var timer: StoreTimer?
        var held = false
    }

    @ObservationIgnored private let timers: any StoreTimers
    @ObservationIgnored private var nextId = 1
    @ObservationIgnored private var lives: [Int: Life] = [:]
    @ObservationIgnored private var leaving: [Int: StoreTimer] = [:]

    public convenience init() {
        self.init(timers: SystemStoreTimers())
    }

    init(timers: any StoreTimers) {
        self.timers = timers
    }

    /// `pushToast`: shows `message` and answers its id (1, 2, …, never
    /// used again). `ttl` nil or zero: it stays until dismissed, action or not.
    /// With an action it lives at least `actionTTL`. One confirmation at a time:
    /// it takes the place of the brief ones before it, so a log that also meets a
    /// goal and raises the level never stacks three; an error, one with an action
    /// and one that stands for a state stay until their own time.
    ///
    /// `tellsOfLoss`: nothing else says that something is gone, so it takes no
    /// other's place and gives up its own to none.
    @discardableResult
    public func push(_ message: String, _ kind: ToastKind = .info, ttl: Duration? = .milliseconds(3500),
                     action: ToastAction? = nil, dismissible: Bool = true, takesFocus: Bool = false, tellsOfLoss: Bool = false) -> Int {
        let id = nextId
        nextId += 1
        let isTimed = ttl.map { $0 != .zero } ?? false
        let before = tellsOfLoss ? [] : toasts.filter { $0.brief && !$0.leaving }.map(\.id)
        toasts.append(Toast(id: id, message: message, kind: kind, action: action, dismissible: dismissible,
                            brief: isTimed && action == nil && dismissible && kind != .error && !tellsOfLoss, takesFocus: takesFocus))
        before.forEach(dismiss)
        if let ttl, isTimed {
            lives[id] = Life(left: action == nil ? ttl : max(ttl, Self.actionTTL))
            run(id)
        }
        return id
    }

    /// `dismissToast`: marks it leaving, and removes it `leaveInterval` later
    /// (the timer does, not the fade's end, so a scene in the background or
    /// Reduce Motion never leaves one behind). An unknown id, or one already
    /// leaving, changes nothing.
    public func dismiss(_ id: Int) {
        lives.removeValue(forKey: id)?.timer?.cancel()
        guard leaving[id] == nil, let index = toasts.firstIndex(where: { $0.id == id }) else { return }
        toasts[index].leaving = true
        leaving[id] = timers.after(Self.leaveInterval) { [weak self] in
            guard let self else { return }
            self.leaving.removeValue(forKey: id)
            self.toasts.removeAll { $0.id == id }
        }
    }

    /// `holdToast`: stops its clock while it is touched or focused, or lets it
    /// run on with what was left. A toast with no clock (it stays, or it is
    /// leaving) is unaffected.
    public func hold(_ id: Int, _ held: Bool) {
        guard var life = lives[id], life.held != held else { return }
        life.held = held
        if held, let timer = life.timer {
            timer.cancel()
            life.timer = nil
            life.left = max(.zero, life.left - (timers.now - life.since))
        }
        lives[id] = life
        if !held { run(id) }
    }

    /// `toastShowing`: up, and not on its way out.
    public func isShowing(_ id: Int) -> Bool {
        toasts.contains { $0.id == id && !$0.leaving }
    }

    /// An account change (P9.1): every toast gone at once with its timers, so
    /// no Undo acts on the next account. Ids run on.
    public func clear() {
        for life in lives.values { life.timer?.cancel() }
        for timer in leaving.values { timer.cancel() }
        lives.removeAll()
        leaving.removeAll()
        if !toasts.isEmpty { toasts.removeAll() }
    }

    private func run(_ id: Int) {
        guard var life = lives[id], life.timer == nil, !life.held else { return }
        life.since = timers.now
        life.timer = timers.after(life.left) { [weak self] in self?.dismiss(id) }
        lives[id] = life
    }
}
