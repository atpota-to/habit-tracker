// The Accounts sheet's presses (docs/ios/port/11-screens-home-checkin.md §11.3;
// `src/screens/accounts/AccountsSheet.jsx`). TrackerKit's `AccountsFlow` keeps
// the steps and the words; this asks the session, the lookup and the page
// behind, and hands the answers back. `OverlayCenter` keeps it while the sheet
// is open, since the sheet stands aside for a page with unsaved changes.
//
// Moving to another account ends in the account-change hub, which closes every
// sheet and starts the app over on Home.

import Observation
import TrackerKit

@MainActor @Observable final class AccountsViewModel {
    private(set) var flow: AccountsFlow
    /// Counts the times the handle is where focus goes.
    private(set) var fieldTurn = 0

    @ObservationIgnored private let id: String
    @ObservationIgnored private let auth: AuthSession
    @ObservationIgnored private let router: AppRouter
    @ObservationIgnored private let sync: SyncStatus
    @ObservationIgnored private let people: IdentityService?
    @ObservationIgnored private let clock: any StoreClock
    @ObservationIgnored private let lookup = IdentityLookup()
    @ObservationIgnored private var faces: Task<Void, Never>?
    @ObservationIgnored private var hasOpened = false
    /// When an account was signed out of or forgotten last. The next row comes
    /// up under the finger: the end of a double press is no press of that one's.
    @ObservationIgnored private var moved: ContinuousClock.Instant?

    init(intent: AccountsIntent?, id: String, auth: AuthSession, router: AppRouter, sync: SyncStatus, people: IdentityService?, clock: any StoreClock) {
        flow = AccountsFlow(intent: intent)
        self.id = id
        self.auth = auth
        self.router = router
        self.sync = sync
        self.people = people
        self.clock = clock
    }

    var listing: AccountsFlow.Listing { AccountsFlow.Listing(auth.accounts) }
    var standing: AccountsFlow.Standing? { flow.standing(in: auth.accounts) }
    /// Accounts whose deletion has begun and isn't over.
    func isBeingDeleted(_ account: AccountEntry) -> Bool { auth.marks.isFlagged(account.did) }
    private var isOpen: Bool { router.overlays.open.contains { $0.id == id } }

    // MARK: Opening and closing

    /// Asks which of the saved sessions still stand, which is left to finish,
    /// and for the faces the signed-out accounts are missing.
    func opened() {
        guard !hasOpened else { return }
        hasOpened = true
        Task { await auth.checkAccounts() }
        let missing = auth.accounts.filter { !$0.signedIn && AccountList.needsRefresh($0.entry) }.map(\.entry.did)
        guard !missing.isEmpty, let people else { return }
        faces = Task {
            let profiles = await people.loadAccountProfiles(missing)
            guard !Task.isCancelled, !profiles.isEmpty else { return }
            await auth.updateProfiles(profiles)
        }
    }

    func close() {
        guard !flow.isSwitching else { return }
        router.overlays.close(id)
        closed()
    }

    /// The sheet left the screen: for good, unless it only stands aside.
    func left() {
        if !isOpen { closed() }
    }

    private func closed() {
        lookup.cancel()
        faces?.cancel()
    }

    // MARK: Steps

    func go(_ step: AccountsFlow.Step) {
        lookup.cancel()
        flow.go(step)
    }

    func type(_ text: String) { flow.type(text) }

    func submit() {
        switch flow.submit(online: sync.online) {
        case .stay: break
        case .problem: fieldTurn += 1
        case .leave(let host): leave(by: .typed(host))
        case .lookUp(let value):
            guard let people else { return }
            Task {
                if flow.looked(up: value, await lookup.lookup(value, in: people)) { fieldTurn += 1 }
            }
        }
    }

    // MARK: Leaving the account you're in

    /// A switch, or a trip to a host. The page behind asks about its unsaved
    /// changes first, then what this account queued is sent, and a question
    /// stands in the sheet's place when some of it couldn't be.
    func leave(by departure: AccountsFlow.Departure) {
        guard flow.leave(by: departure, online: sync.online) else { return }
        findHost(of: departure)
        Task {
            guard await router.canLeave(under: id) else { return closed() }
            let left = await auth.changesLeft()
            guard isOpen, flow.sent(leaving: left, by: departure) else { return }
            await go(by: departure)
        }
    }

    /// On from the account found.
    func goOn() {
        if let departure = flow.departure(in: auth.accounts) { leave(by: departure) }
    }

    func stay() { flow.stay() }

    func confirm() {
        guard let departure = flow.confirm() else { return }
        findHost(of: departure)
        Task { await go(by: departure) }
    }

    private func go(by departure: AccountsFlow.Departure) async {
        if case .switching(let account) = departure {
            if await auth.switchAccount(account.did, leavePending: true).ok { return }
            guard flow.refused(online: sync.online) else { return }
        }
        await auth.login(departure.signInId, redirectPath: Paths.homePath)
        // Back as another account, the app has started over and this is closed.
        guard isOpen else { return }
        let error = AuthWords.signInErrorWords(auth.authError)
        flow.cameBack(error: error)
        if error.isEmpty {
            // Back as the account you were in: the app opens on Home as it.
            close()
            router.open(address: Paths.homePath)
        }
    }

    /// The host a signed-out account's trip goes to, for its row's words.
    private func findHost(of departure: AccountsFlow.Departure) {
        guard case .back(let account) = departure, let people else { return }
        Task {
            if let host = try? await people.resolveSignInHost(account.did) { flow.found(host: host, for: account.did) }
        }
    }

    // MARK: Editing the list

    func toggleEditing() { flow.toggleEditing() }

    func signOut(of account: AccountEntry) {
        let now = ContinuousClock.now
        if let moved, !AskedAgain.wasRead(since: moved, at: now) { return }
        Task {
            let result = await auth.signOutAccount(account.did, discardClock: flow.discardsClock(of: account.did, at: now))
            if !result.ok, result.reason == "clock" { return flow.refusedForClock(account, at: .now) }
            moved = .now
            flow.edited(listing)
        }
    }

    func forget(_ account: AccountEntry) {
        let now = ContinuousClock.now
        if let moved, !AskedAgain.wasRead(since: moved, at: now) { return }
        Task {
            let answer = await auth.forgetAccount(account.did, losing: flow.losesRest(of: account.did, at: now))
            if let words = AccountDeletionWords.forget(answer, account, locale: clock.locale) {
                return flow.refusedForLoss(account, words, at: .now)
            }
            moved = .now
            flow.edited(listing)
        }
    }
}
