import Foundation
import Observation

// hooks/useAuth.js (03 §2.2, §2.5, §3.4; 02 §3.9 "Sign-out"): the session as
// the screens see it. The app builds one at launch over the backend client,
// the web sign-in sheet, the device's key-value store and the sign-out
// coordinator, which is built first (00 §3.15, C-47).
//
// Beyond signed in and signed out, two flags the shell shows, neither of
// which drops the queued writes (BFFClient.swift has the whole story):
// - `offline`: signed in on the saved session because the backend could not
//   be reached at launch. Asked again when the network or the app comes back.
// - `needsSignIn` (with `signInReason`): the session is over. Writes keep
//   queuing; the shell offers `login(handle:)` with the session's handle or
//   DID.
//
// What differs from the web, each on purpose:
// - A sign-in runs in place: the backend is asked for the authorization
//   address, the web sheet shows it, and its callback is read here. The web
//   leaves the page and comes back to a new one, so each attempt starts with
//   no `authError` and no sign-out refused for the clock, as each new page
//   does, and ends with the `authError` it brought. A closed sheet is the
//   `access_denied` a refused sign-in comes back with. What the new page's
//   boot redoes for the account the old page was signed in on (the store
//   resyncs, spaces are probed again) is the coordinator's `signedInAgain()`,
//   since the app's boot runs once per account.
// - Nothing reloads after a sign-out. The web reloads to `/`, and that page
//   holds nothing; `logout` leaves the state it has, signed out and with no
//   `authError` either. What else a reload clears (the caches with no reset
//   of their own) is the coordinator's to clear.
// - `logout` is handed the time, as TrackerKit reads no clock of its own
//   (00 C-31), and pushes no toast: a refused sign-out answers
//   `reason: "clock"` and the caller shows `SignOutResult.clockWarning`
//   (03's Build corrections).
// - A status the client reports while a sign-out runs is not mirrored: the
//   sign-out sets every flag itself, and it is no "back online" that should
//   ask about spaces again.

/// What a sign-out leaves to the stores (C-47): the store's `StoreSignOut`
/// implements it, and is built before the `AuthSession` that takes it.
///
/// Every requirement is `@MainActor`: the implementer is a main-actor object
/// over the main-actor stores (00 §6.1).
public protocol SignOutCoordinator: Sendable {
    /// trackerStore.js#settleLocalClock: commits a clock running only on
    /// this device (one on a tracker in a space), whose session would be
    /// lost with the device's state. true when there is none left running
    /// here; false when it could not be committed (its tracker is not
    /// loaded, or is archived).
    @MainActor func settleLocalClock() -> Bool
    /// After the backend's sign-out, called once the session is shown signed
    /// out: `resetTrackers({ forgetSnapshot: true })` and
    /// `resetSpaces({ forgetCache: true })` before its first suspension, so
    /// they land in the turn the session was cleared in, as the web's run
    /// beside its `setState`; then `settleDeviceSignOut()` (this device's
    /// reminders removed), with what 25 and 21 add (C-47, C-103; what must
    /// read the account first, such as the Spotlight ids, reads it before
    /// the resets). Queued writes stay, kept by DID, for the next time the
    /// account signs in.
    @MainActor func resetAfterSignOut() async
    /// spaceStore.js#refreshSpaces after an offline launch is answered: the
    /// spaces probe ran without the backend, so it asks again.
    @MainActor func spacesNeedRefresh()
    /// A sign-in finished over a session already signed in on the same
    /// account (Sign in once `needsSignIn` is up, or while offline). The web
    /// comes back from it to a new page whose boot resyncs the store
    /// (initTrackers' `resync()`: the writes the ended session held drain)
    /// and probes spaces through the new grant (initSpaces'
    /// `refreshSpaces()`). The app's boot runs once per account and does
    /// neither again, so this does: `store.refresh()` and `spaces.refresh()`,
    /// neither awaited (02 §3.9).
    @MainActor func signedInAgain()
}

/// What `AuthSession.logout` answers: `signOutEverywhere`'s `{ ok }`, or
/// `{ ok: false, reason: 'clock' }` for a sign-out refused because a clock
/// running only on this device could not be saved.
public struct SignOutResult: Sendable, Hashable {
    public var ok: Bool
    /// `"clock"` when refused for the clock; nil when signed out.
    public var reason: String?

    public init(ok: Bool, reason: String? = nil) {
        self.ok = ok
        self.reason = reason
    }

    /// The toast a refused sign-out shows (`info`, for `clockWarningTTL`).
    /// The web's `signOutEverywhere` pushes it; here the caller does, with
    /// the `ToastCenter` it has.
    public static let clockWarning = "The running clock is only on this device and can\u{2019}t be saved yet. Sign out again to discard it."
    /// How long `clockWarning` shows: 6000 ms.
    public static let clockWarningTTL: Duration = .milliseconds(6000)
}

/// The session the app's screens observe: useAuth.js's shared state and its
/// `login`, `logout` and `revalidate`.
@MainActor @Observable
public final class AuthSession {
    /// `SESSION_HINT`.
    nonisolated static let sessionHintKey = "tracker-had-session"
    /// `DISCARD_CLOCK_WINDOW_MS`: within this long of a sign-out refused for
    /// the clock, another one goes ahead and loses the clock.
    nonisolated static let discardClockWindowMs = 60_000.0

    /// The saved session has been checked (`start()` has answered).
    public private(set) var isReady = false
    public private(set) var isAuthenticated = false
    public private(set) var session: BFFSessionInfo?
    /// Why the last sign-in failed, as it was said: an OAuth code
    /// (`access_denied`), the backend's or the host's words. 11 words it
    /// with `AuthWords.signInErrorWords`.
    public private(set) var authError: String?
    public private(set) var offline = false
    public private(set) var needsSignIn = false
    public private(set) var signInReason: SignInReason?

    /// A session was confirmed at the last launch or sign-in (the key
    /// `tracker-had-session` is `"1"`), so the shell can draw its chrome
    /// before the check answers. A paint hint, never a sign of being signed
    /// in.
    public var hadSession: Bool {
        kv.string(forKey: Self.sessionHintKey) == "1"
    }

    public let client: BFFClient

    @ObservationIgnored private let web: any WebAuthenticator
    @ObservationIgnored private let kv: any KeyValueStore
    @ObservationIgnored private let coordinator: any SignOutCoordinator
    /// `_initPromise`: the launch's check, which runs once.
    @ObservationIgnored private var initializing: Task<Void, Never>?
    /// `_watching`.
    @ObservationIgnored private var watching = false
    /// `_clockWarnedAt`: when a sign-out was last refused for the clock, as
    /// a JS time value (whole milliseconds); 0 for not since the last
    /// sign-out, as the JS starts.
    @ObservationIgnored private var clockWarnedAt = 0.0
    /// Sign-outs between their first await and their last.
    @ObservationIgnored private var signOutsRunning = 0
    /// How many statuses the watcher has read, mirrored or not. For the
    /// tests, which wait on it.
    @ObservationIgnored private(set) var statusesRead = 0
    /// The check `connectivityRestored()` or `didBecomeActive()` last
    /// started. For the tests.
    @ObservationIgnored private(set) var recheckTask: Task<Void, Never>?

    /// - Parameters:
    ///   - web: the web sign-in sheet (`ASWebAuthenticator` in the app).
    ///   - kv: holds `tracker-had-session`.
    ///   - coordinator: what a sign-out leaves to the stores (`StoreSignOut`).
    public init(client: BFFClient, web: any WebAuthenticator, kv: any KeyValueStore, coordinator: any SignOutCoordinator) {
        self.client = client
        self.web = web
        self.kv = kv
        self.coordinator = coordinator
    }

    // MARK: - Launch

    /// `ensureInit`: watches the client, then checks the saved session once
    /// and shows what it found. Every later call, and one made while the
    /// check runs, waits for that same check: it runs once.
    public func start() async {
        if initializing == nil {
            watchClient()
            // `initialize()` does not throw, so ensureInit's `catch` has no
            // counterpart.
            initializing = Task { self.adopt(await self.client.settle(callbackURL: nil)) }
        }
        await initializing?.value
    }

    // MARK: - Sign-in and sign-out

    /// Signs in with a handle, a DID, or a host's address for a new account
    /// (03 §2.5 "Recommended native flow"): the backend is asked for the
    /// authorization address, the web sheet shows it, and the address it
    /// ends on finishes the sign-in (`completeSignIn(callbackURL:)`), which
    /// is then shown as a launch is.
    ///
    /// It never throws. An attempt that fails before the callback sets
    /// `authError`: the backend's words when it would not start one (a 400
    /// for a callback it does not allow, a handle it cannot resolve), the
    /// client's when it got no answer, `access_denied` for a closed sheet.
    /// The rest of the state is left as it was.
    ///
    /// A callback that leaves the same account signed in as before (a
    /// session that had ended, or was offline) asks the coordinator to do
    /// what the web's new page does for it (`signedInAgain()`). Another
    /// account, or one signed in from signed out, is the app's boot's.
    public func login(handle: String) async {
        // On the web a handler of useAuth runs only once ensureInit has.
        await start()
        // `signIn` leaves the page here (`window.location.href`) unless the
        // build has no backend (it throws first), and the page it comes back
        // to starts with `_clockWarnedAt = 0`.
        if client.config.backendBase != nil { clockWarnedAt = 0 }
        update { $0.authError = nil }
        let callbackURL: URL
        do {
            let authURL = try await client.resolveAuthURL(handle: handle)
            callbackURL = try await web.authenticate(url: authURL, callbackScheme: client.config.callbackScheme)
        } catch {
            update { $0.authError = AuthSession.words(of: error) }
            return
        }
        let reading = await client.settle(callbackURL: callbackURL)
        // Who is signed in as the callback is shown, read in its turn.
        let before = isAuthenticated ? session?.did : nil
        adopt(reading)
        if let before, isAuthenticated, let did = session?.did, JSText.utf8Equal(before, did) {
            coordinator.signedInAgain()
        }
    }

    /// `signOutEverywhere`: signs out on this device and the backend and
    /// leaves nothing of the account behind but its queued writes, which
    /// sync the next time it signs in here.
    ///
    /// A clock running only on this device is committed first. When it
    /// cannot be, the first call refuses (`reason: "clock"`, and the caller
    /// shows `SignOutResult.clockWarning`), and a second within 60 s of it,
    /// or one with `discardClock`, signs out and loses the clock.
    ///
    /// - Parameter now: the time, from the store's clock.
    public func logout(discardClock: Bool = false, now: Date) async -> SignOutResult {
        if !coordinator.settleLocalClock() {
            let at = JSTime.ms(now)
            let confirmed = discardClock || at - clockWarnedAt < AuthSession.discardClockWindowMs
            if !confirmed {
                clockWarnedAt = at
                return SignOutResult(ok: false, reason: "clock")
            }
        }
        clockWarnedAt = 0
        signOutsRunning += 1
        defer { signOutsRunning -= 1 }
        await client.signOut()
        // The web resets the stores, removes the hint and clears its state
        // in one turn, and only then awaits the device's sign-out. The
        // coordinator's resets run before its first suspension, in this
        // turn (a main-actor call from the main actor), so clearing first
        // shows no signed-in session over reset stores, and the awaited
        // clean-up runs signed out.
        rememberSession(false)
        // What the page the web reloads to shows: `authError` too.
        update {
            $0.isAuthenticated = false
            $0.session = nil
            $0.authError = nil
            $0.offline = false
            $0.needsSignIn = false
            $0.signInReason = nil
        }
        await coordinator.resetAfterSignOut()
        return SignOutResult(ok: true)
    }

    // MARK: - Asking again

    /// Asks the backend about the session now (the shell's Retry, a
    /// resync). What it finds comes through the client's statuses.
    public func revalidate() async {
        _ = await client.revalidate()
    }

    /// The network is back (the web's `online` event): an offline session
    /// is asked about again. Nothing otherwise.
    public func connectivityRestored() {
        recheck()
    }

    /// The app is in front again (`visibilitychange` to `visible`): an
    /// offline session is asked about again. Nothing otherwise.
    public func didBecomeActive() {
        recheck()
    }

    // MARK: - Private

    /// `watchClient`'s listeners, `recheck`.
    private func recheck() {
        guard isAuthenticated, offline else { return }
        let client = client
        recheckTask = Task { _ = await client.revalidate() }
    }

    /// `watchClient`: mirrors the client's statuses, attached once. The
    /// loop holds the session weakly, so it ends with it, and with the
    /// client, whose stream ends when it goes.
    private func watchClient() {
        guard !watching else { return }
        watching = true
        let updates = client.statusUpdates
        Task { [weak self] in
            for await status in updates {
                guard let self else { return }
                self.clientChanged(status)
            }
        }
    }

    /// `client.onChange`: signed in, the flags follow the client's, and
    /// coming back from offline asks about spaces again.
    private func clientChanged(_ status: AuthStatus) {
        statusesRead += 1
        guard isAuthenticated, signOutsRunning == 0 else { return }
        let wasOffline = offline
        update {
            $0.offline = status.offline
            $0.needsSignIn = status.needsSignIn
            $0.signInReason = status.signInReason
            // `s.session || _state.session`.
            $0.session = status.session ?? $0.session
        }
        if wasOffline, !status.offline { coordinator.spacesNeedRefresh() }
    }

    /// ensureInit's `setState` after `initialize()`: the answer and what the
    /// client says beside it. A sign-in's return is a launch on the web, so
    /// it is shown the same way.
    private func adopt(_ reading: ClientReading) {
        let authenticated = reading.result.authenticated
        rememberSession(authenticated)
        update {
            $0.isReady = true
            $0.isAuthenticated = authenticated
            $0.session = reading.result.session
            // `client.authError || null`.
            $0.authError = reading.authError.flatMap { $0.isEmpty ? nil : $0 }
            $0.offline = authenticated && reading.offline
            $0.needsSignIn = authenticated && reading.needsSignIn
            $0.signInReason = authenticated ? reading.signInReason : nil
        }
    }

    /// `rememberSession`.
    private func rememberSession(_ authenticated: Bool) {
        kv.setString(authenticated ? "1" : nil, forKey: AuthSession.sessionHintKey)
    }

    /// `setState(patch)`: writes only what changed, so a status that
    /// changes nothing redraws nothing. Text is compared by code unit, so
    /// a name spelled another way is still written.
    private func update(_ change: (inout AuthMirror) -> Void) {
        var next = AuthMirror(isReady: isReady, isAuthenticated: isAuthenticated, session: session, authError: authError,
                              offline: offline, needsSignIn: needsSignIn, signInReason: signInReason)
        change(&next)
        if next.isReady != isReady { isReady = next.isReady }
        if next.isAuthenticated != isAuthenticated { isAuthenticated = next.isAuthenticated }
        if !AuthMirror.same(next.session, session) { session = next.session }
        if !AuthMirror.same(next.authError, authError) { authError = next.authError }
        if next.offline != offline { offline = next.offline }
        if next.needsSignIn != needsSignIn { needsSignIn = next.needsSignIn }
        if next.signInReason != signInReason { signInReason = next.signInReason }
    }

    /// What `authError` says for a sign-in that ended before its callback:
    /// `access_denied` for a closed sheet, else the error's words, or
    /// `error` with none (SignIn.jsx's `err?.message || 'error'`).
    nonisolated static func words(of error: any Error) -> String {
        let words: String
        if let error = error as? WebAuthError {
            switch error {
            case .cancelled: return "access_denied"
            case .failed(let text): words = text
            }
        } else if let error = error as? XRPCError {
            words = error.message
        } else {
            words = ""
        }
        return words.isEmpty ? "error" : words
    }
}

/// The state `AuthSession` shows, as one value to patch.
private struct AuthMirror {
    var isReady: Bool
    var isAuthenticated: Bool
    var session: BFFSessionInfo?
    var authError: String?
    var offline: Bool
    var needsSignIn: Bool
    var signInReason: SignInReason?

    static func same(_ a: String?, _ b: String?) -> Bool {
        switch (a, b) {
        case (nil, nil): true
        case let (a?, b?): JSText.utf8Equal(a, b)
        default: false
        }
    }

    static func same(_ a: BFFSessionInfo?, _ b: BFFSessionInfo?) -> Bool {
        switch (a, b) {
        case (nil, nil): true
        case let (a?, b?):
            JSText.utf8Equal(a.did, b.did) && JSText.utf8Equal(a.sub, b.sub) && same(a.handle, b.handle)
                && same(a.displayName, b.displayName) && same(a.avatar, b.avatar)
        default: false
        }
    }
}

/// What useAuth's ensureInit reads off the client once `initialize()` has
/// answered.
private struct ClientReading: Sendable {
    var result: InitializeResult
    var authError: String?
    var offline: Bool
    var needsSignIn: Bool
    var signInReason: SignInReason?
}

extension BFFClient {
    /// `initialize()`, or with an address `completeSignIn(callbackURL:)`,
    /// and the client as it stands when that answers, read in the same turn
    /// of the actor: nothing that answers meanwhile comes between the two.
    fileprivate func settle(callbackURL: URL?) async -> ClientReading {
        let result: InitializeResult
        if let callbackURL {
            result = await completeSignIn(callbackURL: callbackURL)
        } else {
            result = await initialize()
        }
        return ClientReading(result: result, authError: authError, offline: offline, needsSignIn: needsSignIn, signInReason: signInReason)
    }
}
