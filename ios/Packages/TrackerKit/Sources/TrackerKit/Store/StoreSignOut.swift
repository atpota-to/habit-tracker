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
        /// Nothing of it may stay on this device: its data was deleted, or it
        /// was taken off the list (docs/design/account-deletion.md §8).
        /// `inUse`: the app was in it.
        case erased(inUse: Bool)

        /// The app was in it, or in nobody's.
        public var isInUse: Bool {
            switch self {
            case .signedOut, .switched: true
            case .forgotten: false
            case .erased(let inUse): inUse
            }
        }

        /// Nothing of it stays, not even what a sign-out leaves.
        public var isErased: Bool { if case .erased = self { true } else { false } }
    }

    private let store: TrackerStore
    private let spaces: SpaceStore
    private let groups: AtGroupStore
    private let device: CheckinDeviceStore
    private let notifications: NotificationStore
    private let toasts: ToastCenter
    private let compose: ComposeRequests
    private let celebrations: CelebrationCenter
    private let onboarding: OnboardingState
    private let libraries: LibraryStore
    /// The account the app is in while its deletion keeps the stores closed
    /// (§7): bound to nothing, and still the one that leaves in a switch.
    private var held: String?

    /// Runs first on every path, before anything of the account left is reset:
    /// for `.signedOut` and `.switched` the store is still bound to it, unless
    /// its deletion had begun.
    public var leaving: (@MainActor (_ did: String, _ why: Leaving) async -> Void)?
    /// Whether whoever heard `.erased` still keeps something of the account.
    public var stillHolds: (@MainActor (_ did: String) async -> Bool)?
    /// Runs last in a switch, once the stores are the next account's. Never at
    /// launch, nor at a sign-in with nothing bound.
    public var arrived: (@MainActor (_ did: String) async -> Void)?

    public init(store: TrackerStore, spaces: SpaceStore, groups: AtGroupStore, device: CheckinDeviceStore, notifications: NotificationStore,
                toasts: ToastCenter, compose: ComposeRequests, celebrations: CelebrationCenter, onboarding: OnboardingState,
                libraries: LibraryStore) {
        self.store = store
        self.spaces = spaces
        self.groups = groups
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

    /// `changesLeft()`: the writes left after trying to send them for at most 4 s.
    public func flushPending() async -> ChangesLeft {
        await store.changesLeft()
    }

    public func unkeptChanges() async -> Int {
        await store.unkeptChanges()
    }

    public func deviceClock(of did: String) -> Bool {
        store.deviceClock(of: did)
    }

    public func copyAhead(of did: String) async -> OnboardingFacts? {
        store.mayWrite(did) ? await store.copyAhead(of: did) : nil
    }

    /// The probe ran while the backend couldn't be reached: ask again. Then
    /// the groups, which need the spaces' answer and the server's own.
    public func spacesNeedRefresh() {
        Task {
            await spaces.refresh()
            await groups.recheck()
        }
    }

    // MARK: The changes

    /// The account you're in is signed out. `carryOn` (another one takes its
    /// place next) changes nothing here: a `switchStores` follows.
    public func resetAfterSignOut(carryOn: Bool) async {
        let left = store.did ?? held
        if let left { await leaving?(left, .signedOut) }
        clearShared()
        notifications.reset()
        held = nil
        if let left, store.did == nil {
            // Its session ended while the others were being told, and
            // `sessionEnded` let go of it as one that stays; or its deletion
            // kept it unbound.
            store.forgetAccountOnDevice(left)
            groups.forgetCache(of: left)
            spaces.forgetCache(of: left)
        }
        store.reset(forgetSnapshot: true)
        groups.reset(forgetCache: true)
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
    ///
    /// One whose deletion has begun isn't bound: the stores stay closed, and
    /// nobody is told that it arrived (`reopen`).
    public func switchStores(to did: String) async {
        guard !did.isEmpty, did != store.did, store.did != nil || did != held else { return }
        // Beside what the others do about the account left.
        async let isRead: Void = readAhead(did)
        if let left = store.did ?? held { await leaving?(left, .switched) }
        await isRead
        clearShared()
        letGo()
        held = nil
        guard store.mayWrite(did) else {
            held = did
            return
        }
        store.initialize(did: did, handle: nil)
        notifications.initialize(did: did)
        spaces.start(did: did)
        groups.start(did: did)
        await arrived?(did)
    }

    /// The account left keeps its snapshot, its queued writes and its spaces'
    /// and groups' caches on this device. Its books and films go: a read of them still under
    /// way would count the next account's trackers from this one's records.
    private func letGo() {
        store.reset()
        groups.reset()
        spaces.reset()
        libraries.reset()
    }

    private func readAhead(_ did: String) async {
        if store.mayWrite(did) { await store.readAhead(did: did) }
    }

    // MARK: Deleting an account (docs/design/account-deletion.md §7, §8)

    /// The app is in an account whose deletion had begun before this launch:
    /// nothing is bound, and nothing of it is read or written.
    public func hold(_ did: String) {
        if store.did == nil { held = did }
    }

    /// At Confirm, once the flag is written: every store lets go of the
    /// account, and what was being sent is waited for. Its queue, its reminders
    /// and its widgets stay as they are until it is erased or a Stop.
    public func closeForDeletion(_ did: String) async {
        guard store.did == did else { return hold(did) }
        clearShared()
        notifications.reset()
        let sending = store.closeForDeletion()
        groups.reset()
        spaces.reset()
        libraries.reset()
        held = did
        await store.settle(sending)
    }

    /// Stop: the flag is gone, and the account is bound again as one that
    /// arrives. What was waiting to be sent goes out.
    public func reopen(_ did: String) async {
        guard held == did else { return }
        held = nil
        await switchStores(to: did)
    }

    /// Takes everything of an account off this device but its session, its
    /// place on the list and the deletion's flag, which go after it. A part
    /// that fails doesn't keep the others from going.
    ///
    /// - Returns: whether all of it is gone, read back.
    public func eraseAccountOnDevice(_ did: String, inUse: Bool) async -> Bool {
        guard !did.isEmpty else { return false }
        await leaving?(did, .erased(inUse: inUse))
        if inUse {
            clearShared()
            notifications.reset()
            libraries.reset()
            held = nil
        }
        if store.did == did {
            let sending = store.closeForDeletion()
            groups.reset(forgetCache: true)
            spaces.reset(forgetCache: true)
            await store.settle(sending)
        }
        groups.forgetCache(of: did)
        spaces.forgetCache(of: did)
        if inUse { await device.clearReminders() }
        let isErased = store.erase(did)
        let isHeld = await stillHolds?(did) ?? false
        return isErased && !isHeld
    }

    /// How many of an account's changes were never sent.
    public func unsent(of did: String) -> Int { store.unsent(of: did) }

    /// Someone has just signed in as `did`, and nothing of it is bound yet.
    public func signedIn(_ did: String) { store.signedIn(did) }

    /// An account's data was deleted from another device, and it is gone from
    /// this one. Several can be heard of at once, each said.
    public func sayErased(_ handle: String?, unsent: Int) {
        toasts.push(AccountDeletionWords.heard(handle: handle, unsent: unsent, locale: store.clock.locale), ttl: AccountDeletionWords.heardTTL,
                    tellsOfLoss: true)
    }

    /// Drops what this device keeps of another account, but its queued writes.
    /// The libraries read are the bound account's alone, so they stay.
    public func forgetAccountOnDevice(_ did: String) async {
        guard !did.isEmpty, did != store.did else { return }
        await leaving?(did, .forgotten)
        store.forgetAccountOnDevice(did)
        groups.forgetCache(of: did)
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

/// One module's part in an account change (C-129). Each does nothing unless the
/// module says otherwise. It never throws, and starts what waits on the network
/// or on Apple Health in a `Task`: the change waits for it.
@MainActor public protocol AccountChangeHandler: AnyObject {
    func leaving(_ did: String, _ why: StoreSignOut.Leaving) async
    func arrived(_ did: String) async
    /// Whether anything of an account just erased is still here.
    func stillHolds(_ did: String) async -> Bool
}

public extension AccountChangeHandler {
    func stillHolds(_ did: String) async -> Bool { false }
    func leaving(_ did: String, _ why: StoreSignOut.Leaving) async {}
    func arrived(_ did: String) async {}
}
