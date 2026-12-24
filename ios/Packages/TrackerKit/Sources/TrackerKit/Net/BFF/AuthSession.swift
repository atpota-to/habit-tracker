// Net/BFF/AuthSession.swift (owner 03; docs/ios/port/03-services.md §3.4,
// §2.2, §2.2a; `hooks/useAuth.js`): who is signed in, as the screens watch it,
// and the trips that change it.
//
// The web reloads its page to change account. Here the client moves and the
// stores are rebound in process (`SignOutCoordinator.switchStores`, 02 §3.10),
// always in that order: the client first, then the stores, then what this
// object says, so nothing drawn for one account reads another's.
//
// A page that reloads can't be asked for two changes at once; this object
// can. They run one after another (`oneAtATime`), each whole: a second one
// starts on the account the first ended on, and a screen that goes away
// doesn't leave a change half made.

import Foundation
import Observation

/// What a sign-out and an account change do beyond the session itself: 02's
/// `StoreSignOut`. These run inside a change, and changes run one at a time,
/// so none of them may wait for another one (`login`, `logout`,
/// `switchAccount`…).
public protocol SignOutCoordinator: Sendable {
    /// Commits a clock running only on this device. False when it can't be saved yet.
    @MainActor func settleLocalClock() -> Bool
    /// Leaves nothing of the account you were in but its queued writes.
    @MainActor func resetAfterSignOut(carryOn: Bool) async
    /// Back from an offline launch: ask again whether spaces work.
    @MainActor func spacesNeedRefresh()
    /// Sends what is queued (at most 4 s); how many changes are left.
    @MainActor func flushPending() async -> Int
    /// Rebinds every per-account store.
    @MainActor func switchStores(to did: String) async
    /// Whether that account's snapshot holds a clock running only on this device.
    @MainActor func deviceClock(of did: String) -> Bool
    /// Drops another account's snapshot, check-in settings and spaces cache.
    @MainActor func forgetAccountOnDevice(_ did: String) async
}

public struct SignOutResult: Sendable, Hashable {
    public var ok: Bool
    /// `"clock"`: a clock running only on this device can't be saved yet.
    public var reason: String?
    /// The account carried on as (`logout` only).
    public var next: String? = nil

    public init(ok: Bool, reason: String? = nil, next: String? = nil) {
        self.ok = ok
        self.reason = reason
        self.next = next
    }
}

@MainActor @Observable
public final class AuthSession {
    /// The first check is over: `isAuthenticated` means something.
    public private(set) var isReady = false
    public private(set) var isAuthenticated = false
    public private(set) var session: BFFSessionInfo?
    /// What went wrong with the last sign-in, as it was said: 11's
    /// `AuthWords` turns it into words. nil after one that worked.
    public private(set) var authError: String?
    public private(set) var offline = false
    /// The session is over or out of date: prompt a sign-in; writes keep queuing.
    public private(set) var needsSignIn = false
    public private(set) var signInReason: SignInReason?
    /// The accounts this device has signed in with, newest first.
    public private(set) var accounts: [DeviceAccount] = []

    /// Whether the last launch ended signed in, readable before the first
    /// check is over: the boot screen's shape, never a security signal.
    public var hadSession: Bool { kv.string(forKey: Self.sessionHint) == "1" }

    @ObservationIgnored public let client: BFFClient
    /// Opens the page a switch lands on (`/` unless `switchAccount` was given
    /// one), once the stores are the new account's. The app's router sets it.
    @ObservationIgnored public var openPath: (@MainActor (String) -> Void)?

    @ObservationIgnored private let web: any WebAuthenticator
    @ObservationIgnored private let kv: any KeyValueStore
    @ObservationIgnored private let coordinator: any SignOutCoordinator
    @ObservationIgnored private let clock: any StoreClock
    @ObservationIgnored private var starting: Task<Void, Never>?
    /// The last change of who is signed in, and what a sign-out under way will answer.
    @ObservationIgnored private var changing: Task<Void, Never>?
    @ObservationIgnored private var leaving: Task<SignOutResult, Never>?
    /// Reads of the client's status begun, and the last begun of those taken in.
    @ObservationIgnored private var statusReads = 0
    @ObservationIgnored private var statusTaken = 0
    /// Trips to a host begun: only the last one opens a sheet and is spoken of.
    @ObservationIgnored private var trips = 0
    /// The account the stores were last bound to. It outlives a session that
    /// ended under it, so whoever signs in next is still swapped in for it.
    @ObservationIgnored private var storesDid: String?
    @ObservationIgnored private var clockWarnedAt: Date?

    private static let sessionHint = "tracker-had-session"
    /// `DISCARD_CLOCK_WINDOW_MS`: how soon a second sign-out counts as meant.
    private static let discardClockWindow: TimeInterval = 60
    /// What `AuthWords` reads as a sheet somebody closed, and as a host that didn't answer.
    private static let cancelledError = "access_denied"
    private static let noAnswerError = "network request failed"

    public init(client: BFFClient, web: any WebAuthenticator, kv: any KeyValueStore, coordinator: any SignOutCoordinator,
                clock: any StoreClock = SystemStoreClock()) {
        self.client = client
        self.web = web
        self.kv = kv
        self.coordinator = coordinator
        self.clock = clock
    }

    // MARK: One change at a time

    /// Runs a change of who is signed in once the one before it is over, to
    /// its end whatever becomes of the caller. Never call it inside itself.
    private func oneAtATime<T: Sendable>(_ change: @escaping @MainActor () async -> T) async -> T {
        let before = changing
        let task = Task {
            await before?.value
            return await change()
        }
        changing = Task { _ = await task.value }
        return await task.value
    }

    // MARK: Launch

    /// `ensureInit`: checks the saved session, once, and starts following the
    /// client. Every caller waits for the same check.
    public func start() async {
        if let starting { return await starting.value }
        watch()
        let task = Task {
            await self.oneAtATime { await self.publish(await self.client.initialize()) }
        }
        starting = task
        await task.value
    }

    private func watch() {
        let statuses = client.statusUpdates
        let accountLists = client.accountUpdates
        Task { [weak self] in
            for await _ in statuses {
                guard let self else { return }
                await self.follow()
            }
        }
        Task { [weak self] in
            for await _ in accountLists {
                guard let self else { return }
                self.accounts = await self.client.accounts()
            }
        }
    }

    /// Takes in the client as it is now. An update only says that something
    /// changed, so one left over from the last account can't be taken for
    /// this one's; and a read never undoes one begun after it. Once this
    /// returns, this read or a later one has been taken in, so whoever asked
    /// for news (`revalidate`) finds it here.
    private func follow() async {
        statusReads += 1
        let read = statusReads
        let s = await client.status()
        guard read > statusTaken else { return }
        statusTaken = read
        guard isAuthenticated, let now = s.session, now.did == session?.did else { return }
        let wasOffline = offline
        offline = s.offline
        needsSignIn = s.needsSignIn
        signInReason = s.signInReason
        session = now
        // The spaces probe ran without the backend, so ask again now that it answers.
        if wasOffline, !s.offline { coordinator.spacesNeedRefresh() }
    }

    /// The state after a launch, a trip or a change of account.
    private func publish(_ result: InitializeResult) async {
        let status = await client.status()
        let error = await client.authError
        let list = await client.accounts()
        // Reads begun before now are about what this replaces.
        statusTaken = statusReads
        let did = result.authenticated ? result.session?.did : nil
        let back = did != nil && isAuthenticated && offline && did == session?.did && !status.offline
        // A warning about a clock was about the account it was given for.
        if did != session?.did { clockWarnedAt = nil }
        if let did { storesDid = did }
        authError = error
        accounts = list
        remember(result.authenticated)
        session = result.session
        offline = result.authenticated && status.offline
        needsSignIn = result.authenticated && status.needsSignIn
        signInReason = result.authenticated ? status.signInReason : nil
        isAuthenticated = result.authenticated
        isReady = true
        // Back online by signing in again: what `follow` does when a check brings it back.
        if back { coordinator.spacesNeedRefresh() }
        // What the client said since it was read, while there was nobody here to follow it for.
        await follow()
    }

    private func remember(_ signedIn: Bool) {
        kv.setString(signedIn ? "1" : nil, forKey: Self.sessionHint)
    }

    /// The network is back (JS `online`).
    public func connectivityRestored() {
        recheck()
    }

    /// The app is in front again (JS `visibilitychange`).
    public func didBecomeActive() {
        recheck()
    }

    private func recheck() {
        guard isAuthenticated, offline else { return }
        Task { await self.revalidate() }
    }

    /// Asks the backend about the session now.
    public func revalidate() async {
        await client.revalidate()
        await follow()
    }

    // MARK: The trips

    /// Signs in at the account's own host. Never throws: what went wrong is in
    /// `authError` once it returns. `redirectPath` is where the caller will
    /// go after it, which nothing here needs: the sheet comes back to the app
    /// as it was. Coming back as another account than the one you're in adds
    /// it and moves the app to it.
    ///
    /// Cancel the task that calls it to give the trip up: no sheet opens then,
    /// and nothing is said. Once the sheet is up it is the person's to close,
    /// whatever becomes of the page under it. A trip begun over another takes
    /// its place.
    public func login(_ handle: String, redirectPath: String? = nil) async {
        let trip = beginTrip()
        authError = nil
        do {
            let url = try await client.resolveAuthURL(handle: handle)
            try stillWanted(trip)
            let back = try await Task { try await self.authenticate(url) }.value
            await arrive(back)
        } catch {
            guard trip == trips, !Task.isCancelled else { return }
            switch error {
            case WebAuthError.cancelled, is CancellationError: authError = Self.cancelledError
            default: authError = Self.words(error)
            }
        }
    }

    private func beginTrip() -> Int {
        trips += 1
        return trips
    }

    /// Before a sheet opens: throws for a trip given up, or overtaken by
    /// another, while its address was being asked for.
    private func stillWanted(_ trip: Int) throws {
        if trip != trips || Task.isCancelled { throw CancellationError() }
    }

    private func authenticate(_ url: URL) async throws -> URL {
        guard let callback = client.config.nativeCallback else { throw WebAuthError.failed("The sign-in has no address to return to.") }
        let back = try await web.authenticate(url: url, callback: callback)
        guard client.config.isOAuthCallback(back) else { throw WebAuthError.failed("The sign-in came back to another address.") }
        return back
    }

    /// Takes the address a sheet came back to, and moves the stores when it
    /// came back as another account than the one they are on.
    private func arrive(_ callbackURL: URL) async {
        await oneAtATime {
            let result = await self.client.completeSignIn(callbackURL: callbackURL)
            if let left = self.storesDid, let did = result.session?.did, did != left { await self.coordinator.switchStores(to: did) }
            await self.publish(result)
        }
    }

    /// An error as the raw text `authError` holds. Of one from the system only
    /// its own words: printed whole it names the address it was about, and
    /// the address a sheet comes back to carries a session.
    private static func words(_ error: any Error) -> String {
        let text = switch error {
        case let e as XRPCError: e.message
        case WebAuthError.failed(let text): text
        case is URLError: noAnswerError
        default: error.localizedDescription
        }
        return text.isEmpty ? "error" : text
    }

    /// Asks to write more kinds of record, in one trip through the account's
    /// server. What comes back is always taken in: a new session with the
    /// wider grant, or an error, after which the old one is checked again.
    public func requestAccess(_ collections: [String]) async -> RequestAccessOutcome {
        let trip = beginTrip()
        do {
            guard case .authURL(let url) = try await client.requestAccess(collections: collections) else { return .already }
            try stillWanted(trip)
            let back = try await authenticate(url)
            let answer = CallbackQuery.read(url: back)
            await arrive(back)
            if !answer.session.isEmpty, !answer.did.isEmpty { return .granted }
            return answer.error.isEmpty ? .failed(XRPCError(status: nil, code: nil, message: "")) : .refused(answer.error)
        } catch WebAuthError.cancelled {
            return .cancelled
        } catch is CancellationError {
            return .cancelled
        } catch let error as XRPCError {
            return .failed(error)
        } catch {
            return .failed(XRPCError(status: nil, code: nil, message: Self.words(error)))
        }
    }

    /// Whether every one of these may be written; nil when that isn't known.
    /// False signed out, or when none is named.
    public func hasWriteAccess(_ collections: [String]) async -> Bool? {
        let asked = collections.filter { !$0.isEmpty }
        guard isAuthenticated, !asked.isEmpty else { return false }
        let grants = await client.grants
        return allowedFor(asked) { grantAllowsWrite(grants, $0) }
    }

    // MARK: Signing out

    /// Signs out of the account you're in. With another signed in on this
    /// device the app carries on as it (`next`).
    ///
    /// A clock running only on this device is saved first. When it can't be,
    /// the first call refuses (`"clock"`), and a second within a minute, or
    /// `discardClock`, signs out and loses it.
    ///
    /// Asked again while it is under way, it is the same sign-out, never the
    /// next account's too; and when the app has moved to another account by
    /// the time it runs, it does nothing (`ok` false, no reason).
    public func logout(discardClock: Bool = false) async -> SignOutResult {
        while let leaving {
            let result = await leaving.value
            // Only a refusal over a clock this call is ready to lose goes on.
            if result.ok || !discardClock { return result }
        }
        let did = session?.did
        let task = Task {
            let result = await self.oneAtATime {
                self.session?.did == did ? await self.leave(discardClock: discardClock) : SignOutResult(ok: false)
            }
            self.leaving = nil
            return result
        }
        leaving = task
        return await task.value
    }

    private func leave(discardClock: Bool) async -> SignOutResult {
        if !coordinator.settleLocalClock() {
            let now = clock.now()
            let again = clockWarnedAt.map { now.timeIntervalSince($0) < Self.discardClockWindow } ?? false
            guard discardClock || again else {
                clockWarnedAt = now
                return SignOutResult(ok: false, reason: "clock")
            }
        }
        clockWarnedAt = nil
        let carryOn = await client.nextAccount() != nil
        let next = await client.signOut()
        await coordinator.resetAfterSignOut(carryOn: carryOn)
        storesDid = nil
        // The next account opens as at a launch; its session may turn out to be over too.
        let result = next == nil ? InitializeResult(authenticated: false) : await client.initialize()
        let did = result.session?.did
        if let did { await coordinator.switchStores(to: did) }
        await publish(result)
        return SignOutResult(ok: true, next: did)
    }

    // MARK: Several accounts

    /// How many changes the account you're in still has queued, after trying
    /// to send them: what leaving it would hold back until it is back.
    public func unsyncedChanges() async -> Int {
        guard await client.userDid != nil else { return 0 }
        return await coordinator.flushPending()
    }

    /// Moves to another account signed in on this device. What the account
    /// you're in has queued is sent first; when some of it can't be, it
    /// answers `.pending` and nothing moves, unless `leavePending` (the
    /// changes wait on this device for that account). `path` is where the
    /// app lands, else Home.
    public func switchAccount(_ did: String, leavePending: Bool = false, to path: String? = nil) async -> AccountSwitch {
        await oneAtATime { await self.move(to: did, leavePending: leavePending, path: path) }
    }

    private func move(to did: String, leavePending: Bool, path: String?) async -> AccountSwitch {
        let from = await client.userDid
        guard !did.isEmpty, did != from else { return AccountSwitch(ok: true, same: true) }
        if from != nil, !leavePending {
            let pending = await unsyncedChanges()
            if pending > 0 { return AccountSwitch(ok: false, reason: .pending, pending: pending) }
        }
        let answer = await client.switchTo(did)
        guard answer.ok else {
            accounts = await client.accounts()
            return answer
        }
        let result = await client.open(did)
        guard result.session?.did == did else {
            // Its token went while it was being asked about.
            await publish(result)
            return AccountSwitch(ok: false, reason: .signedOut)
        }
        await coordinator.switchStores(to: did)
        await publish(result)
        openPath?(path.flatMap { Self.isLocal($0) ? $0 : nil } ?? "/")
        return answer
    }

    /// `/^\/(?!\/)/`: a path on this app, never another host.
    private static func isLocal(_ path: String) -> Bool {
        path.utf8.starts(with: "/".utf8) && !path.utf8.starts(with: "//".utf8)
    }

    /// Signs out of another account on this device, with what it left here
    /// but its queued writes. `"clock"`: its snapshot holds a clock running
    /// only on this device; `discardClock` loses it.
    public func signOutAccount(_ did: String, discardClock: Bool = false) async -> SignOutResult {
        await oneAtATime {
            guard !did.isEmpty, did != (await self.client.userDid) else { return SignOutResult(ok: false) }
            if !discardClock, self.coordinator.deviceClock(of: did) { return SignOutResult(ok: false, reason: "clock") }
            await self.client.signOutAccount(did)
            await self.coordinator.forgetAccountOnDevice(did)
            self.accounts = await self.client.accounts()
            return SignOutResult(ok: true)
        }
    }

    /// Takes a signed-out account off this device, with what it left here.
    /// False for one still signed in.
    public func forgetAccount(_ did: String) async -> Bool {
        await oneAtATime {
            guard await self.client.forgetAccount(did) else { return false }
            await self.coordinator.forgetAccountOnDevice(did)
            self.accounts = await self.client.accounts()
            return true
        }
    }

    /// Asks the backend which saved sessions still stand.
    public func checkAccounts() async {
        await client.checkAccounts()
        accounts = await client.accounts()
    }

    /// Fresher names and faces for saved accounts, by DID.
    public func updateProfiles(_ profiles: [String: AccountProfile]) async {
        await client.updateProfiles(profiles)
        accounts = await client.accounts()
    }
}
