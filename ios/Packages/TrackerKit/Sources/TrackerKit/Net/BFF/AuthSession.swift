// Net/BFF/AuthSession.swift (owner 03; docs/ios/port/03-services.md §3.4,
// §2.2, §2.2a; `hooks/useAuth.js`): who is signed in, as the screens watch it,
// and the trips that change it.
//
// The web reloads its page to change account. Here the client moves and the
// stores are rebound in process (`SignOutCoordinator.switchStores`, 02 §3.10),
// always in that order: the client first, then the stores, then what this
// object says, so nothing drawn for one account reads another's.

import Foundation
import Observation

/// What a sign-out and an account change do beyond the session itself: 02's
/// `StoreSignOut`.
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

    // MARK: Launch

    /// `ensureInit`: checks the saved session, once, and starts following the
    /// client. Every caller waits for the same check.
    public func start() async {
        if let starting { return await starting.value }
        watch()
        let task = Task {
            let result = await self.client.initialize()
            await self.publish(result)
        }
        starting = task
        await task.value
    }

    private func watch() {
        let statuses = client.statusUpdates
        let accountLists = client.accountUpdates
        // An update says something changed; what is read is the client as it
        // is now, so one left over from the last account can't be taken for this one's.
        Task { [weak self] in
            for await _ in statuses {
                guard let self else { return }
                self.follow(await self.client.status())
            }
        }
        Task { [weak self] in
            for await _ in accountLists {
                guard let self else { return }
                self.accounts = await self.client.accounts()
            }
        }
    }

    private func follow(_ s: AuthStatus) {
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
        authError = await client.authError
        accounts = await client.accounts()
        remember(result.authenticated)
        session = result.session
        offline = result.authenticated && status.offline
        needsSignIn = result.authenticated && status.needsSignIn
        signInReason = result.authenticated ? status.signInReason : nil
        isAuthenticated = result.authenticated
        isReady = true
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
        follow(await client.revalidate())
    }

    // MARK: The trips

    /// Signs in at the account's own host. Never throws: what went wrong is in
    /// `authError` once it returns. `redirectPath` is where the caller will
    /// go after it, which nothing here needs: the sheet comes back to the app
    /// as it was. Coming back as another account than the one you're in adds
    /// it and moves the app to it.
    public func login(_ handle: String, redirectPath: String? = nil) async {
        do {
            let url = try await client.resolveAuthURL(handle: handle)
            let back = try await authenticate(url)
            await arrive(back)
        } catch WebAuthError.cancelled {
            authError = Self.cancelledError
        } catch is CancellationError {
            authError = Self.cancelledError
        } catch {
            authError = Self.words(error)
        }
    }

    private func authenticate(_ url: URL) async throws -> URL {
        guard let callback = client.config.nativeCallback else { throw WebAuthError.failed("The sign-in has no address to return to.") }
        return try await web.authenticate(url: url, callback: callback)
    }

    /// Takes the address a sheet came back to, and moves the stores when it
    /// came back as another account.
    private func arrive(_ callbackURL: URL) async {
        let left = isAuthenticated ? session?.did : nil
        let result = await client.completeSignIn(callbackURL: callbackURL)
        if let left, let did = result.session?.did, did != left { await coordinator.switchStores(to: did) }
        await publish(result)
    }

    /// An error as the raw text `authError` holds.
    private static func words(_ error: any Error) -> String {
        let text = switch error {
        case let e as XRPCError: e.message
        case WebAuthError.failed(let text): text
        case is URLError: noAnswerError
        default: String(describing: error)
        }
        return text.isEmpty ? "error" : text
    }

    /// Asks to write more kinds of record, in one trip through the account's
    /// server. What comes back is always taken in: a new session with the
    /// wider grant, or an error, after which the old one is checked again.
    public func requestAccess(_ collections: [String]) async -> RequestAccessOutcome {
        do {
            guard case .authURL(let url) = try await client.requestAccess(collections: collections) else { return .already }
            let back = try await authenticate(url)
            let trip = CallbackQuery.read(url: back)
            await arrive(back)
            if !trip.session.isEmpty, !trip.did.isEmpty { return .granted }
            return trip.error.isEmpty ? .failed(XRPCError(status: nil, code: nil, message: "")) : .refused(trip.error)
        } catch WebAuthError.cancelled {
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
    public func logout(discardClock: Bool = false) async -> SignOutResult {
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
        guard !did.isEmpty, did != (await client.userDid) else { return SignOutResult(ok: false) }
        if !discardClock, coordinator.deviceClock(of: did) { return SignOutResult(ok: false, reason: "clock") }
        await client.signOutAccount(did)
        await coordinator.forgetAccountOnDevice(did)
        accounts = await client.accounts()
        return SignOutResult(ok: true)
    }

    /// Takes a signed-out account off this device, with what it left here.
    /// False for one still signed in.
    public func forgetAccount(_ did: String) async -> Bool {
        guard await client.forgetAccount(did) else { return false }
        await coordinator.forgetAccountOnDevice(did)
        accounts = await client.accounts()
        return true
    }

    /// Asks the backend which saved sessions still stand.
    public func checkAccounts() async {
        await client.checkAccounts()
        accounts = await client.accounts()
    }
}
