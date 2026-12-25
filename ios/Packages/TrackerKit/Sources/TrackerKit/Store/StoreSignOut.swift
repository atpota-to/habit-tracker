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
    private let libraries: LibraryStore

    /// Runs first on every path, before anything of the account left is reset:
    /// for `.signedOut` and `.switched` the store is still bound to it.
    public var leaving: (@MainActor (_ did: String, _ why: Leaving) async -> Void)?
    /// Runs last in a switch, once the stores are the next account's. Never at
    /// launch, nor at a sign-in with nothing bound.
    public var arrived: (@MainActor (_ did: String) async -> Void)?

    public init(store: TrackerStore, spaces: SpaceStore, device: CheckinDeviceStore, notifications: NotificationStore,
                toasts: ToastCenter, compose: ComposeRequests, celebrations: CelebrationCenter, onboarding: OnboardingState,
                libraries: LibraryStore) {
        self.store = store
        self.spaces = spaces
        self.device = device
        self.notifications = notifications
        self.toasts = toasts
        self.compose = compose
        self.celebrations = celebrations
        self.onboarding = onboarding
        self.libraries = libraries
    }

    // MARK: Before leaving

    public func settleLocalClock() -> Bool {
        store.settleLocalClock()
    }

    /// `unsyncedChanges()`: how many writes are left after trying to send them
    /// for at most 4 s.
    public func flushPending() async -> Int {
        await store.unsyncedChanges()
    }

    public func deviceClock(of did: String) -> Bool {
        store.deviceClock(of: did)
    }

    /// The probe ran while the backend couldn't be reached: ask again.
    public func spacesNeedRefresh() {
        Task { await spaces.refresh() }
    }

    // MARK: The changes

    /// The account you're in is signed out. `carryOn` (another one takes its
    /// place next) changes nothing here: a `switchStores` follows.
    public func resetAfterSignOut(carryOn: Bool) async {
        let left = store.did
        if let left { await leaving?(left, .signedOut) }
        clearShared()
        notifications.reset()
        if let left, store.did == nil {
            // Its session ended while the others were being told, and
            // `sessionEnded` let go of it as one that stays.
            store.forgetAccountOnDevice(left)
            spaces.forgetCache(of: left)
        }
        store.reset(forgetSnapshot: true)
        spaces.reset(forgetCache: true)
        libraries.reset()
        await device.settleSignOut()
    }

    /// The host ended the session under the account and nobody is signed in:
    /// the stores let go of it as a switch does, keeping what this device has
    /// of it, since it was never signed out of here. The next sign-in finds
    /// nothing bound.
    ///
    /// Nobody asked for this, so a sign-in or a sign-out may be under way too:
    /// what they did while this waited stands.
    public func sessionEnded() async {
        guard let left = store.did else { return }
        await leaving?(left, .switched)
        guard store.did == left else { return }
        clearShared()
        notifications.reset()
        letGo()
    }

    /// Binds every per-account store to another account: a switch, one added
    /// at a sign-in, or the next one after a sign-out.
    public func switchStores(to did: String) async {
        guard !did.isEmpty, did != store.did else { return }
        // Beside what the others do about the account left.
        async let isRead: Void = store.readAhead(did: did)
        if let left = store.did { await leaving?(left, .switched) }
        await isRead
        clearShared()
        letGo()
        store.initialize(did: did, handle: nil)
        notifications.initialize(did: did)
        spaces.start(did: did)
        await arrived?(did)
    }

    /// The account left keeps its snapshot, its queued writes and its spaces'
    /// cache on this device. Its books and films go: a read of them still under
    /// way would count the next account's trackers from this one's records.
    private func letGo() {
        store.reset()
        spaces.reset()
        libraries.reset()
    }

    /// Drops what this device keeps of another account, but its queued writes.
    /// The libraries read are the bound account's alone, so they stay.
    public func forgetAccountOnDevice(_ did: String) async {
        guard !did.isEmpty, did != store.did else { return }
        await leaving?(did, .forgotten)
        store.forgetAccountOnDevice(did)
        spaces.forgetCache(of: did)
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
