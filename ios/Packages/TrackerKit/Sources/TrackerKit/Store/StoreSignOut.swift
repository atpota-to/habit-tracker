// What a sign-out and an account change do to everything kept per account
// (docs/ios/port/02-store.md §2.30, §3.10, vectors §5.37; 00-conventions.md
// C-47, C-103, C-127, C-129; `src/hooks/useAuth.js#signOutEverywhere`).
//
// The web reloads its page, which empties every module at once. Here the same
// stores are let go of one account and bound to the next, in one order, and
// whatever else keeps something per account hears of it through `leaving` and
// `arrived` alone: the app's account-change hub.

import Foundation

@MainActor public final class StoreSignOut: SignOutCoordinator {
    /// Why an account is left.
    public enum Leaving: Sendable, Hashable {
        /// It was signed out of: this device forgets it, but for its queued writes.
        case signedOut
        /// Another took its place. What it has here waits for it.
        case switched
        /// Another account than the bound one, signed out of or taken off this device.
        case forgotten
    }

    private let store: TrackerStore
    private let spaces: SpaceStore
    private let device: CheckinDeviceStore
    private let notifications: NotificationStore
    private let toasts: ToastCenter
    private let compose: ComposeRequests
    private let celebrations: CelebrationCenter
    private let onboarding: OnboardingState

    /// Runs first on every path, before anything of the account left is reset:
    /// for `.signedOut` and `.switched` the store is still bound to it.
    public var leaving: (@MainActor (_ did: String, _ why: Leaving) async -> Void)?
    /// Runs last in a switch, once the stores are the next account's. Never at
    /// launch, nor at a sign-in with nothing bound.
    public var arrived: (@MainActor (_ did: String) async -> Void)?

    public init(store: TrackerStore, spaces: SpaceStore, device: CheckinDeviceStore, notifications: NotificationStore,
                toasts: ToastCenter, compose: ComposeRequests, celebrations: CelebrationCenter, onboarding: OnboardingState) {
        self.store = store
        self.spaces = spaces
        self.device = device
        self.notifications = notifications
        self.toasts = toasts
        self.compose = compose
        self.celebrations = celebrations
        self.onboarding = onboarding
    }

    // MARK: Before leaving

    public func settleLocalClock() -> Bool {
        store.settleLocalClock()
    }

    /// `unsyncedChanges()`: sends what is queued, waiting at most 4 s, and says
    /// how many writes are left. The pass itself goes on.
    public func flushPending() async -> Int {
        await flushPending(limit: .seconds(4))
    }

    func flushPending(limit: Duration) async -> Int {
        guard let did = store.did else { return 0 }
        await withCheckedContinuation { (continuation: CheckedContinuation<Void, Never>) in
            var waiting: CheckedContinuation<Void, Never>? = continuation
            let goOn: @MainActor () -> Void = {
                waiting?.resume()
                waiting = nil
            }
            let timer = store.timers.after(limit, goOn)
            Task {
                await store.flush()
                timer.cancel()
                goOn()
            }
        }
        return store.outbox.count(for: did)
    }

    /// `deviceClockOf(did)`: whether this device holds a clock of that account's
    /// running on a tracker in a space, the one place it lives. Another
    /// account's is read from the one field of its snapshot, whatever the rest
    /// of the file says.
    public func deviceClock(of did: String) -> Bool {
        if did.isEmpty { return false }
        if did == store.did { return store.isLocalClock() }
        guard let uri = store.snapshots.json(did: did)?["runningTimer"]?.objectValue?["trackerUri"]?.stringValue else { return false }
        return SpaceURI.isSpace(uri)
    }

    /// The probe ran while the backend couldn't be reached: ask again.
    public func spacesNeedRefresh() {
        // The space store's own reading of the account comes with the spaces.
    }

    // MARK: The changes

    /// The account you're in is signed out. `carryOn` (another one takes its
    /// place next) changes nothing here: a `switchStores` follows.
    public func resetAfterSignOut(carryOn: Bool) async {
        if let left = store.did { await leaving?(left, .signedOut) }
        clearShared()
        notifications.reset()
        store.reset(forgetSnapshot: true)
        spaces.letGo()
        await device.settleSignOut()
    }

    /// The host ended the session under the account and nobody is signed in:
    /// the stores let go of it as a switch does, keeping what this device has
    /// of it, since it was never signed out of here. The next sign-in finds
    /// nothing bound.
    public func sessionEnded() async {
        guard let left = store.did else { return }
        await leaving?(left, .switched)
        clearShared()
        notifications.reset()
        store.reset()
        spaces.letGo()
    }

    /// Binds every per-account store to another account.
    public func switchStores(to did: String) async {
        guard !did.isEmpty, did != store.did else { return }
        if let left = store.did { await leaving?(left, .switched) }
        clearShared()
        store.reset()
        spaces.letGo()
        store.initialize(did: did, handle: nil)
        notifications.initialize(did: did)
        await arrived?(did)
    }

    /// Drops what this device keeps of another account, but its queued writes.
    public func forgetAccountOnDevice(_ did: String) async {
        guard !did.isEmpty, did != store.did else { return }
        await leaving?(did, .forgotten)
        store.snapshots.remove(did: did)
        device.forgetAccount(did)
    }

    /// A toast's Undo, a queued post or a celebration of the account left would
    /// act on, post as or speak for the next one.
    private func clearShared() {
        toasts.clear()
        compose.clear()
        celebrations.reset()
        onboarding.close()
    }
}

/// One module's part in an account change (C-129). Both do nothing unless the
/// module says otherwise. It never throws, and starts what waits on the network
/// or on Apple Health in a `Task`: the change waits for it.
@MainActor public protocol AccountChangeHandler: AnyObject {
    func leaving(_ did: String, _ why: StoreSignOut.Leaving) async
    func arrived(_ did: String) async
}

public extension AccountChangeHandler {
    func leaving(_ did: String, _ why: StoreSignOut.Leaving) async {}
    func arrived(_ did: String) async {}
}

private extension SpaceStore {
    /// Nothing of the account left: one's personal space never reads as the next's.
    func letGo() {
        update {
            $0.status = .idle
            $0.supported = false
            $0.reason = nil
            $0.personal = nil
            $0.groups = []
            $0.error = nil
            $0.errorStatus = nil
        }
    }
}
