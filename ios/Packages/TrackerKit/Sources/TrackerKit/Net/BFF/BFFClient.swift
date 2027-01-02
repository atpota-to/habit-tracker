// Net/BFF/BFFClient.swift (owner 03; docs/ios/port/03-services.md §3.4, §2.2,
// §2.2a, §2.3; `oauth-client-backend.js`): the app's session with its backend.
//
// The backend holds the account's OAuth tokens; the app holds one opaque
// session token per account (`SessionTokenStore`) and sends it as a Bearer.
// Everything to the account's own host goes through the backend's proxy, so
// nothing here speaks OAuth.
//
// Beyond signed in and signed out there are two states, neither of which
// drops anything:
//   - `offline`: signed in on the saved session, because the backend didn't
//     answer. Asked again when the network or the app comes back, or once a
//     call goes through.
//   - `needsSignIn` with its `signInReason`: the session is over, or its
//     grant is out of date. The app stays usable and its writes keep queuing.
//
// A launch may open on the saved session with its check still out
// (`initialize(ahead:)`). Until that is answered nothing that carries the
// session's token is sent but a sign-out: every call waits (`token(for:)`),
// and whoever sends the token itself asks for it with `settledToken`.
//
// The web reloads its page to change account; here the same client moves
// (`moveIn`), so an answer that arrives late never speaks for the next one:
// it touches the sign-in state only while the token it was asked with is
// still the session's. No part of a token is ever logged.

import Foundation

public actor BFFClient {
    public nonisolated let config: AppConfig

    /// The session's token; nil signed out.
    public private(set) var sessionToken: String?
    /// The account the app is in. A session refused at launch keeps it, for
    /// its queued writes, with no token.
    public private(set) var userDid: String?
    public private(set) var session: BFFSessionInfo?
    public private(set) var capabilities = BFFCapabilities()
    /// What went wrong with the last sign-in trip, as the host or the backend said it.
    public private(set) var authError: String?
    public private(set) var offline = false
    public private(set) var needsSignIn = false
    public private(set) var signInReason: SignInReason?
    /// What the session may write; nil when the backend couldn't say.
    public private(set) var grants: BFFGrants?
    /// Where this session's account signs in; nil until the backend says.
    public private(set) var issuer: String?
    /// The origin of the account's host, which answers its public records with
    /// no sign-in (`ownReads`); nil until the backend says, and once it
    /// refuses the session. Never kept on the device.
    private(set) var pds: String?
    /// The newest version of the terms the account had accepted when this
    /// launch's own check, or the sign-in or change of account that opened the
    /// app on it, asked; nil when that isn't known. A later check never moves
    /// it, so nothing comes up over a page already drawn (`termsAtLaunch`).
    public private(set) var termsAccepted: Int?
    /// Whether the server keeps an email address for the account.
    public private(set) var isEmailHeld = false

    /// Offline, needs-sign-in and session changes after the first check, as
    /// they happen. One reader: `AuthSession`.
    public nonisolated let statusUpdates: AsyncStream<AuthStatus>
    /// The accounts on this device, each time the list is written. One reader: `AuthSession`.
    public nonisolated let accountUpdates: AsyncStream<[DeviceAccount]>
    private let statusOut: AsyncStream<AuthStatus>.Continuation
    private let accountsOut: AsyncStream<[DeviceAccount]>.Continuation

    let transport: any HTTPTransport
    private let tokens: any SessionTokenStore
    private let kv: any KeyValueStore
    private let isKnownOffline: @Sendable () -> Bool
    private let clock: any StoreClock

    /// The check under way, and the token it asks about.
    private var revalidating: (token: String, task: Task<AuthStatus, Never>)?
    /// The token the launch's own check asks about, until that is answered.
    private var launchAsks: String?
    /// The launch opened on the saved session, and its check is still out:
    /// whoever waits to hear whether the session stands (`settled`).
    private var settling: [CheckedContinuation<Bool, Never>]?
    private var checkingAccounts: Task<Void, Never>?
    /// The sign-out under way, and the token it ends: asked for twice at
    /// once, it leaves one account, not the next one too.
    private var signingOut: (token: String?, task: Task<String?, Never>)?
    /// Accounts whose data was deleted, as the session check said, by the
    /// token it said it of (docs/design/account-deletion.md §4.6).
    private var emptied: [String: String] = [:]
    /// Those of them this device couldn't let go of whole, until the next launch.
    private var aside: Set<String> = []
    /// What `switchTo` just heard about the account it moved the pointer to.
    private var confirmed: (did: String, answer: SessionResponse)?

    /// How long the session check may take before the launch goes ahead
    /// offline: a connection that hangs would hold the app on its boot screen.
    private static let sessionCheckTimeout: TimeInterval = 8
    private typealias SessionAnswer = (response: HTTPResponse, said: SessionResponse)
    private static let profilePrefix = "tracker-backend-profile-"
    static let notConfigured = "VITE_BACKEND_URL is not set."
    static let notItsSession = "The sign-in came back without a session of its account."

    /// `isKnownOffline` is JS `navigator.onLine === false`.
    public init(config: AppConfig, transport: any HTTPTransport, tokens: any SessionTokenStore, kv: any KeyValueStore,
                isKnownOffline: @escaping @Sendable () -> Bool, clock: any StoreClock = SystemStoreClock()) {
        self.config = config
        self.transport = transport
        self.tokens = tokens
        self.kv = kv
        self.isKnownOffline = isKnownOffline
        self.clock = clock
        (statusUpdates, statusOut) = AsyncStream.makeStream(of: AuthStatus.self)
        (accountUpdates, accountsOut) = AsyncStream.makeStream(of: [DeviceAccount].self)
    }

    deinit {
        statusOut.finish()
        accountsOut.finish()
    }

    // MARK: Status

    /// `getStatus()`.
    public func status() -> AuthStatus {
        AuthStatus(offline: offline, needsSignIn: needsSignIn, signInReason: signInReason, session: session)
    }

    /// The status, and what the server said with it.
    func heard() -> BFFHeard {
        BFFHeard(status: status(), can: capabilities, termsAccepted: termsAccepted, isEmailHeld: isEmailHeld)
    }

    /// `_setSignIn`: says so only when it changes.
    private func setSignIn(_ reason: SignInReason?) {
        guard needsSignIn != (reason != nil) || signInReason != reason else { return }
        needsSignIn = reason != nil
        signInReason = reason
        statusOut.yield(status())
    }

    // MARK: Launch and return

    /// The launch: restores the active account's session and asks the backend
    /// about it. Only a definite answer signs out; no answer (offline, a
    /// timeout, a 5xx) launches offline on the saved session.
    ///
    /// - Parameter ahead: whether the app may open on the account with the
    ///   answer still out, by what this device kept of its session
    ///   (`LaunchAhead`). Asked while the backend is. An answer that comes
    ///   first is waited for no longer, and goes the ordinary way.
    public func initialize(ahead: (@Sendable (_ did: String, _ saved: SavedSession) async -> Bool)? = nil) async -> InitializeResult {
        guard config.backendURL != nil else {
            authError = Self.notConfigured
            return InitializeResult(authenticated: false)
        }
        if sessionToken == nil, let did = tokens.activeDid(), let token = tokens.token(for: did) {
            sessionToken = token
            userDid = did
        }
        guard let token = sessionToken, let did = userDid else { return InitializeResult(authenticated: false) }
        if isKnownOffline() { return enterOffline(did) }
        launchAsks = token
        // From here on, whether or not the app opens before the answer.
        settling = settling ?? []
        let check = Task { await self.askForLaunch(token) }
        if let ahead, let saved = savedSession(did), await ahead(did, saved), token == sessionToken, launchAsks == token {
            return openAhead(did, token: token, check)
        }
        guard let (response, answer) = await check.value, !isTransientStatus(response.status) else {
            guard token == sessionToken else { return current }
            defer { settle(true) }
            return enterOffline(did)
        }
        guard token == sessionToken else { return current }
        guard response.ok, answer.isSignedIn(as: did) else {
            if hearsDeleted(answer, token: token, of: did) {
                clearSession()
                return InitializeResult(authenticated: false)
            }
            // The session is over. Its queued writes stay in the outbox, keyed
            // by DID, and the account stays on the list, signed out.
            tokens.clearToken(for: did)
            clearProfile(did)
            clearSession()
            writeAccounts(AccountList.markSignedOut(readAccounts(), did))
            return InitializeResult(authenticated: false)
        }
        apply(answer, for: did)
        termsAccepted = answer.termsAccepted
        // An error the trip brought back is stale once the session checks out.
        authError = nil
        settle(true)
        return InitializeResult(authenticated: true, session: session, offline: false)
    }

    /// The address the web auth sheet came back to: takes its session (or its
    /// error), then checks it as a launch does. Nothing else may call this
    /// with an address the app was handed (`CallbackQuery`).
    ///
    /// Any page the sheet passed through can send it back with an address of
    /// its own making, and a native address has no nonce to tell by. So the
    /// session is filed under the account it came with only once the backend
    /// has been asked whose it is: one that is somebody else's, or over, never
    /// takes the place of one already here, whose queue would go out on it.
    public func completeSignIn(callbackURL: URL) async -> InitializeResult {
        guard config.backendURL != nil else { return await initialize() }
        let trip = CallbackQuery.read(url: callbackURL)
        authError = trip.error.isEmpty ? nil : trip.error
        guard !trip.session.isEmpty, !trip.did.isEmpty else { return await initialize() }
        let result = isKnownOffline() ? nil : try? await checkSession(trip.session)
        guard let (response, answer) = result, !isTransientStatus(response.status) else {
            tokens.setToken(trip.session, for: trip.did)
            moveIn(did: trip.did, token: trip.session)
            return enterOffline(trip.did)
        }
        guard response.ok, answer.isSignedIn(as: trip.did) else {
            if authError == nil { authError = Self.notItsSession }
            return await initialize()
        }
        tokens.setToken(trip.session, for: trip.did)
        // Signing in again to the account already open: nothing new comes up over it.
        let wasOpen = session?.did == trip.did, asked = termsAccepted
        moveIn(did: trip.did, token: trip.session)
        apply(answer, for: trip.did)
        termsAccepted = wasOpen ? asked : answer.termsAccepted
        // An error the trip brought back is stale once the session checks out.
        authError = nil
        return InitializeResult(authenticated: true, session: session, offline: false)
    }

    /// Asks about the saved session again: after an offline launch, when the
    /// network or the app comes back. Never signs out: a session that is over
    /// says so (`needsSignIn`) and keeps its token and the queue. Callers at
    /// once share one request.
    @discardableResult
    public func revalidate() async -> AuthStatus {
        guard let token = sessionToken, config.backendURL != nil else { return status() }
        if let revalidating, revalidating.token == token { return await revalidating.task.value }
        let task = Task { await self.askAgain(token) }
        revalidating = (token, task)
        return await task.value
    }

    private func askAgain(_ token: String) async -> AuthStatus {
        takeIn(try? await checkSession(token), of: token)
        return status()
    }

    /// What a check says of the session the app is open on. No answer leaves
    /// everything as it was, but for a launch that opened ahead: that one is
    /// an offline launch from then on.
    private func takeIn(_ answer: SessionAnswer?, of token: String) {
        if revalidating?.token == token { revalidating = nil }
        guard token == sessionToken, let did = userDid else { return }
        guard let (response, answer) = answer, !isTransientStatus(response.status) else {
            guard settling != nil else { return }
            offline = true
            statusOut.yield(status())
            return settle(true)
        }
        var stands = response.ok && answer.isSignedIn(as: did)
        if stands {
            apply(answer, for: did)
        } else {
            pds = nil
            if !hearsDeleted(answer, token: token, of: did) {
                offline = false
                needsSignIn = true
                signInReason = SignInReason.ofCode(answer.code) ?? .expired
                // The server still has the session where it is the host that asks.
                stands = signInReason != .expired
                noteEnded(did)
            }
        }
        statusOut.yield(status())
        settle(stands)
    }

    // MARK: A launch that didn't wait for its check

    private func askForLaunch(_ token: String) async -> SessionAnswer? {
        let answer = try? await checkSession(token)
        if launchAsks == token { launchAsks = nil }
        return answer
    }

    /// `_openAhead`: signed in on the saved session while the backend is still
    /// being asked. What it says is taken in as any later check's is, and
    /// `revalidate` shares it.
    private func openAhead(_ did: String, token: String, _ check: Task<SessionAnswer?, Never>) -> InitializeResult {
        launchAsks = nil
        settling = settling ?? []
        let session = useSaved(did)
        termsAccepted = savedSession(did)?.termsAccepted
        revalidating = (token, Task {
            self.takeIn(await check.value, of: token)
            return self.status()
        })
        return InitializeResult(authenticated: true, session: session, offline: false)
    }

    /// Lets go of everything that waited for the launch's check. Nothing goes
    /// out with a session on its way out of here.
    private func settle(_ stands: Bool) {
        guard let waiting = settling else { return }
        settling = nil
        let isLeaving = sessionToken != nil && signingOut?.token == sessionToken
        for call in waiting { call.resume(returning: stands && !isLeaving) }
    }

    /// Waits while the launch's check is out: whether its session stands. No
    /// answer stands, as an offline launch's does.
    private func stands() async -> Bool {
        guard settling != nil else { return true }
        return await withCheckedContinuation { settling?.append($0) }
    }

    /// Whether what goes out as `did` may go: at once, but for an account the
    /// launch opened ahead, whose check is waited for. False when that said
    /// the session is over, or the app has left the account since: nothing of
    /// it is to be sent or read then.
    public func settled(as did: String) async -> Bool {
        guard settling != nil, inSession(did) else { return true }
        let waited = sessionToken, isFine = await stands()
        // One signed in to again meanwhile has a session just confirmed.
        return inSession(did) && (isFine || sessionToken != waited)
    }

    /// The token for a service that sends it itself (support, reports); nil
    /// when there is none to send, or it isn't to be.
    public func settledToken(as did: String? = nil) async -> String? { try? await token(for: did) }

    // MARK: An account whose data was deleted (§4.6)

    /// Reads a refusal of the session check, whichever account it was asked
    /// about, before that account's token is dropped: whether the person
    /// deleted what the app kept of it, from here or from another device. The
    /// token is kept until this device has let go of everything
    /// (`eraseAccount`), so one that can't is met again at the next launch.
    ///
    /// No other endpoint is believed: a host's own error comes through the
    /// proxy, and could say anything.
    private func hearsDeleted(_ answer: SessionResponse, token: String, of did: String) -> Bool {
        // A sign-in since took the refused token's place: nothing was said of it.
        guard answer.isDataDeleted, tokens.token(for: did) == token else { return false }
        emptied[did] = token
        return true
    }

    /// The accounts this device must let go of: said to be deleted, and with
    /// no sign-in since.
    func deletedAccounts() -> [String] {
        emptied.filter { tokens.token(for: $0.key) == $0.value }.keys.sorted()
    }

    /// Nothing of the account is left on this device but its session: that
    /// goes too, with its place on the list, and the next account's is next.
    /// Nothing is sent: there is no session left to end, or the person's own
    /// deletion ended it.
    ///
    /// - Returns: whether the session went, read back.
    func eraseAccount(_ did: String) -> Bool {
        guard !did.isEmpty else { return false }
        emptied[did] = nil
        clearProfile(did)
        // The session last: with it still here the next launch hears of the
        // account again, and a place on the list alone nothing would clear.
        AccountList.writeAccounts(kv, AccountList.forgetAccountEntry(readAccounts(), did))
        tokens.dropToken(for: did)
        stepAside(from: did)
        accountsOut.yield(accounts())
        return tokens.token(for: did) == nil
    }

    /// This device couldn't let go of all of it. The token stays, so the next
    /// launch tries again; meanwhile the app goes on as another account.
    func setAside(_ did: String) {
        emptied[did] = nil
        aside.insert(did)
        stepAside(from: did)
    }

    /// Whether the app is in that account, or would open in it.
    func isActive(_ did: String) -> Bool { inSession(did) || tokens.activeDid() == did }

    /// The name of the server this session's account signs in at; nil for
    /// another account, or when the backend hasn't said.
    func signInHost(of did: String) -> String? { inSession(did) ? SignInIdentity.hostnameOf(issuer) : nil }

    private func stepAside(from did: String) {
        if tokens.activeDid() == did {
            let next = accounts().first { $0.signedIn && $0.entry.did != did && !aside.contains($0.entry.did) }
            tokens.setActive(next?.entry.did)
        }
        guard userDid == did else { return }
        clearSession()
        userDid = nil
        authError = nil
    }

    // MARK: Deleting an account

    /// Whether our server can delete what it keeps of `did`, asked now and not
    /// remembered: a deletion that couldn't be finished never begins.
    func canDelete(_ did: String) async -> Bool {
        guard await settled(as: did), inSession(did), let token = sessionToken, let (response, answer) = try? await checkSession(token),
              token == sessionToken else { return false }
        guard response.ok, answer.isSignedIn(as: did) else {
            if hearsDeleted(answer, token: token, of: did) { statusOut.yield(status()) }
            return false
        }
        apply(answer, for: did)
        statusOut.yield(status())
        return answer.capabilities.accountDeletion
    }

    /// What the session says of `did`, for its deletion; nil while the backend
    /// hasn't confirmed it, which is asked for here.
    func deletionSession(_ did: String) async -> DeletionSession? {
        guard await settled(as: did) else { return nil }
        if inSession(did), offline { await revalidate() }
        guard inSession(did), !offline, session != nil else { return nil }
        return DeletionSession(spaces: capabilities.spaces, uncovered: grants?.missingAppCollections ?? [])
    }

    /// The signed-in state as an answer to a check that was overtaken.
    private var current: InitializeResult {
        sessionToken == nil ? InitializeResult(authenticated: false)
            : InitializeResult(authenticated: session != nil, session: session, offline: session == nil ? nil : offline)
    }

    /// Points the client at an account, with nothing of the last one's left:
    /// what the web's reload starts from.
    private func moveIn(did: String, token: String) {
        clearSession()
        sessionToken = token
        userDid = did
    }

    /// Nothing of the session is left in memory but whose it was.
    private func clearSession() {
        settle(false)
        launchAsks = nil
        sessionToken = nil
        session = nil
        capabilities = BFFCapabilities()
        grants = nil
        issuer = nil
        pds = nil
        termsAccepted = nil
        isEmailHeld = false
        offline = false
        needsSignIn = false
        signInReason = nil
        revalidating = nil
    }

    /// `_enterOffline`: signed in on the saved token without the backend's
    /// word, as the last confirmed answer left the account.
    private func enterOffline(_ did: String) -> InitializeResult {
        let session = useSaved(did)
        offline = true
        return InitializeResult(authenticated: true, session: session, offline: true)
    }

    /// `_useSaved`: the session as the last confirmed answer left it. What it
    /// said of the terms is the caller's to take: a launch asks nobody on an
    /// old answer.
    private func useSaved(_ did: String) -> BFFSessionInfo {
        let cached = readProfile(did)
        let saved = BFFSessionInfo(json: cached?["session"])
        let session = saved?.did == did ? saved! : BFFSessionInfo(did: did)
        self.session = session
        capabilities = BFFCapabilities(json: cached?["capabilities"])
        grants = BFFGrants(json: cached?["grants"])
        issuer = cached?["issuer"]?.stringValue
        isEmailHeld = cached?["email"]?.objectValue?["held"] == .bool(true)
        remember(session)
        return session
    }

    /// `_applySession`: a confirmed answer.
    private func apply(_ answer: SessionResponse, for did: String) {
        let session = answer.session(orDid: did)
        userDid = session.did
        self.session = session
        capabilities = answer.capabilities
        grants = answer.grants
        issuer = answer.issuer
        pds = answer.oauthSessionMissing ? nil : answer.pds
        isEmailHeld = answer.isEmailHeld
        offline = false
        // The token is good but the grant behind it is gone: every read and
        // write will be refused until someone signs in again, so say so now.
        needsSignIn = answer.oauthSessionMissing
        signInReason = answer.oauthSessionMissing ? .reauth : nil
        writeProfile(session, termsAccepted: answer.termsAccepted)
        remember(session)
    }

    /// GET /oauth/session with a saved token. Throws when nothing answered the
    /// question: no response, or a page some other server put there, which
    /// must not sign anyone out.
    private func checkSession(_ token: String) async throws -> SessionAnswer {
        let request = HTTPRequest(method: .GET, url: try endpoint("/oauth/session"), headers: ["Authorization": "Bearer \(token)"],
                                  timeout: Self.sessionCheckTimeout)
        let response = try await transport.send(request)
        let data = Self.object(response)
        // Our server always says `authenticated`, yes or no. Without it, whoever
        // answered isn't our server, and nobody is signed out on their word.
        if data?["authenticated"]?.boolValue == nil, !isTransientStatus(response.status) {
            throw Self.unreadable("The session check wasn't answered")
        }
        return (response, SessionResponse(json: .object(data ?? [:])))
    }

    // MARK: Signing in and out

    /// Where a sign-in starts: `<backend>/oauth/login`, coming back to the
    /// app's own address. No nonce rides on it (a native address matches
    /// exactly): only the sheet that opened it is handed the answer (03 §2.5).
    public func loginURL(handle: String) throws -> URL {
        try endpoint("/oauth/login", query: [
            ("handle", .string(handle)), ("redirect_uri", .string(config.oauthCallbackURL.absoluteString)),
        ])
    }

    /// Asks the backend for the account's own sign-in page, so a refusal (a
    /// handle nobody has, a host with no consent page) is said in the app
    /// rather than on a page of its own.
    public func resolveAuthURL(handle: String) async throws -> URL {
        let response = try await transport.send(
            HTTPRequest(method: .GET, url: try loginURL(handle: handle), headers: ["Accept": "application/json"]))
        let data = Self.object(response) ?? [:]
        if response.ok, let url = Self.webAddress(data["authUrl"]) { return url }
        throw XRPCError(status: response.status, code: data["code"]?.stringValue,
                        message: Self.message(data) ?? "Sign-in failed (\(response.status))")
    }

    /// Ends the session on the backend (best effort) and here. The account
    /// stays listed, signed out; when another is signed in on this device the
    /// active pointer moves to it. Its DID, or nil.
    @discardableResult
    public func signOut() async -> String? {
        let token = sessionToken
        if let signingOut, signingOut.token == token { return await signingOut.task.value }
        let task = Task { await self.leave(token) }
        signingOut = (token, task)
        return await task.value
    }

    private func leave(_ token: String?) async -> String? {
        defer { if signingOut?.token == token { signingOut = nil } }
        let (did, left) = (userDid, session)
        if let token {
            await endSession(token)
            // Someone else signed in while that was on its way: only the account left goes.
            guard token == sessionToken else {
                if let did { forgetToken(token, of: did) }
                return userDid
            }
        }
        let next = nextAccount()?.entry.did
        tokens.clearToken(for: did)
        if let did { clearProfile(did) }
        tokens.setActive(next)
        clearSession()
        userDid = nil
        authError = nil
        if let did {
            var list = readAccounts()
            if let left, !list.contains(where: { $0.did == did }) {
                list = AccountList.rememberAccount(list, left, now: now)
            }
            writeAccounts(AccountList.markSignedOut(list, did))
        }
        statusOut.yield(status())
        return next
    }

    /// Another account's token, refused or signed out of: its account stays
    /// listed, signed out. One stored since (a sign-in in between) is kept.
    private func forgetToken(_ token: String, of did: String) {
        guard !inSession(did), tokens.token(for: did) == token else { return }
        tokens.dropToken(for: did)
        clearProfile(did)
        writeAccounts(AccountList.markSignedOut(readAccounts(), did))
    }

    private func endSession(_ token: String) async {
        guard let url = try? endpoint("/oauth/logout") else { return }
        _ = try? await transport.send(HTTPRequest(method: .POST, url: url, headers: ["Authorization": "Bearer \(token)"]))
    }

    // MARK: The accounts on this device

    /// The accounts this device has signed in with, newest first. A token
    /// with no entry is listed with what its cached profile knows, until
    /// `checkAccounts` asks about it.
    public func accounts() -> [DeviceAccount] {
        var list = readAccounts()
        let held = tokenDids()
        let unlisted = held.subtracting(list.map(\.did)).sorted()
        if !unlisted.isEmpty {
            list = AccountList.sortAccounts(list + unlisted.map { did in
                let saved = BFFSessionInfo(json: readProfile(did)?["session"])
                return AccountEntry(did: did, handle: saved?.handle, displayName: saved?.displayName, avatar: saved?.avatar)
            })
        }
        return list.map { e in
            DeviceAccount(entry: e, signedIn: held.contains(e.did) && e.signedOut != true, active: inSession(e.did))
        }
    }

    /// Moves the active pointer to another account signed in here, once the
    /// backend has said its session stands. No answer moves it too, as a
    /// launch offline would open it. `open` then moves the client.
    public func switchTo(_ did: String?) async -> AccountSwitch {
        guard let did, !did.isEmpty else { return AccountSwitch(ok: false, reason: .signedOut) }
        if inSession(did) { return AccountSwitch(ok: true, same: true) }
        confirmed = nil
        guard let token = tokens.token(for: did) else {
            writeAccounts(AccountList.markSignedOut(readAccounts(), did))
            return AccountSwitch(ok: false, reason: .signedOut)
        }
        let result = isKnownOffline() ? nil : try? await checkSession(token)
        guard let (response, answer) = result, !isTransientStatus(response.status) else {
            tokens.setActive(did)
            return AccountSwitch(ok: true, offline: true)
        }
        guard response.ok, answer.authenticated else {
            if hearsDeleted(answer, token: token, of: did) { return AccountSwitch(ok: false, reason: .deleted) }
            forgetToken(token, of: did)
            return AccountSwitch(ok: false, reason: .signedOut)
        }
        if let named = answer.user?.did, named != did { return AccountSwitch(ok: false, reason: .signedOut) }
        remember(answer.session(orDid: did))
        if answer.oauthSessionMissing { return AccountSwitch(ok: false, reason: .reauth) }
        tokens.setActive(did)
        confirmed = (did, answer)
        return AccountSwitch(ok: true)
    }

    /// Moves the client to the account `switchTo` answered for: what the
    /// web's reload does, without asking again what was just heard. With no
    /// answer it opens offline, on what this device knows.
    func open(_ did: String) -> InitializeResult {
        let heard = confirmed
        confirmed = nil
        guard let token = tokens.token(for: did) else {
            // Signed out of since: the pointer goes back to the account still open.
            tokens.setActive(sessionToken == nil ? nil : userDid)
            return current
        }
        moveIn(did: did, token: token)
        authError = nil
        guard let heard, heard.did == did else { return enterOffline(did) }
        apply(heard.answer, for: did)
        termsAccepted = heard.answer.termsAccepted
        return InitializeResult(authenticated: true, session: session, offline: false)
    }

    /// Asks the backend about every other token held here: a refused one is
    /// dropped and its account marked signed out, an answer refreshes its
    /// name and face, no answer leaves it as it was. Callers at once share it.
    public func checkAccounts() async {
        guard config.backendURL != nil else { return }
        if let checkingAccounts { return await checkingAccounts.value }
        let task = Task { await self.askAboutOthers() }
        checkingAccounts = task
        await task.value
    }

    private func askAboutOthers() async {
        defer { checkingAccounts = nil }
        let others = tokenDids().filter { $0 != userDid }.sorted().compactMap { did in
            tokens.token(for: did).map { (did: did, token: $0) }
        }
        typealias Answer = (did: String, token: String, ok: Bool, answer: SessionResponse)
        let answers = await withTaskGroup(of: (Int, Answer?).self) { group in
            for (i, other) in others.enumerated() {
                group.addTask {
                    guard let (response, answer) = try? await self.checkSession(other.token),
                          !isTransientStatus(response.status) else { return (i, nil) }
                    let named = answer.user?.did ?? other.did
                    return (i, (other.did, other.token, response.ok && answer.authenticated && named == other.did, answer))
                }
            }
            var out = [Answer?](repeating: nil, count: others.count)
            for await (i, answer) in group { out[i] = answer }
            return out.compactMap(\.self)
        }
        var list = readAccounts()
        var changed = false
        // An account signed out of or back into while it was being asked about keeps what that did.
        for a in answers where tokens.token(for: a.did) == a.token && !inSession(a.did) {
            let old = list.first { $0.did == a.did }
            if a.ok {
                // Keeps when it was last used: a check is not a visit.
                var session = a.answer.session(orDid: a.did)
                session.did = a.did
                list = AccountList.rememberAccount(list, session, now: old?.lastUsed ?? 0)
            } else if hearsDeleted(a.answer, token: a.token, of: a.did) {
                continue
            } else {
                tokens.dropToken(for: a.did)
                clearProfile(a.did)
                if old != nil { list = AccountList.markSignedOut(list, a.did) }
            }
            changed = true
        }
        if changed { writeAccounts(list) }
    }

    /// Ends another account's session on this device (`signOut` is for the
    /// one you're in). It stays listed, signed out.
    public func signOutAccount(_ did: String) async {
        guard !did.isEmpty, !inSession(did) else { return }
        if let token = tokens.token(for: did) {
            await endSession(token)
            forgetToken(token, of: did)
        } else {
            clearProfile(did)
            writeAccounts(AccountList.markSignedOut(readAccounts(), did))
        }
    }

    /// Takes a signed-out account off this device's list. False for one still signed in.
    @discardableResult
    public func forgetAccount(_ did: String) -> Bool {
        guard mayForget(did) else { return false }
        clearProfile(did)
        writeAccounts(AccountList.forgetAccountEntry(readAccounts(), did))
        return true
    }

    /// Whether an account may be taken off the list: nobody is signed in to it here.
    func mayForget(_ did: String) -> Bool { !did.isEmpty && !inSession(did) && tokens.token(for: did) == nil }

    /// Who signing out of the account you're in carries on as.
    public func nextAccount() -> DeviceAccount? {
        AccountList.nextAccountAfter(accounts(), userDid, tokenDids())
    }

    /// Fresher public faces for listed accounts (`IdentityService`).
    public func updateProfiles(_ profiles: [String: AccountProfile]) {
        guard !profiles.isEmpty else { return }
        writeAccounts(AccountList.refreshAccounts(readAccounts(), profiles))
    }

    /// Is `did` the account the app is in? One refused at launch keeps
    /// `userDid` but has no token: it is signed out, not current.
    private func inSession(_ did: String) -> Bool {
        did == userDid && sessionToken != nil
    }

    private func tokenDids() -> Set<String> {
        var out = tokens.tokenDids()
        if let userDid, sessionToken != nil { out.insert(userDid) }
        return out
    }

    private var now: Double { Double(JSEpoch.ms(clock.now())) }

    private func remember(_ session: BFFSessionInfo) {
        writeAccounts(AccountList.rememberAccount(readAccounts(), session, now: now))
    }

    private func readAccounts() -> [AccountEntry] {
        AccountList.readAccounts(kv)
    }

    private func writeAccounts(_ list: [AccountEntry]) {
        AccountList.writeAccounts(kv, list)
        accountsOut.yield(accounts())
    }

    // MARK: The confirmed profile, for a launch with no answer yet, or none

    private func readProfile(_ did: String) -> JSONObject? {
        kv.string(forKey: Self.profilePrefix + did).flatMap { try? TrackerJSON.decode(Data($0.utf8)) }?.objectValue
    }

    /// What the account last accepted goes in as the server has it now, which
    /// the next launch goes by, whatever this one's gate does
    /// (`termsAccepted`).
    private func writeProfile(_ session: BFFSessionInfo, termsAccepted: Int?) {
        let profile = OrderedJSON.object([
            .init("session", session.json), .init("capabilities", capabilities.json), .init("grants", grants?.json ?? .null),
            .init("issuer", issuer.map(OrderedJSON.string) ?? .null), .init("terms", Self.terms(termsAccepted)),
            .init("email", .object([.init("held", .bool(isEmailHeld))])),
        ])
        kv.setString(profile.stringify(), forKey: Self.profilePrefix + session.did)
    }

    private static func terms(_ accepted: Int?) -> OrderedJSON {
        accepted.map { .object([.init("accepted", .int($0))]) } ?? .null
    }

    /// Puts one more thing in it; nothing where there is none.
    private func addToProfile(_ did: String, _ key: String, _ value: OrderedJSON) {
        guard var profile = readProfile(did) else { return }
        profile[key] = value.json
        kv.setString(OrderedJSON(.object(profile)).stringify(), forKey: Self.profilePrefix + did)
    }

    /// `_noteEnded`: the server said this session is over, so no launch opens
    /// on it until it has answered again. A confirmed one writes the profile
    /// anew.
    private func noteEnded(_ did: String) { addToProfile(did, "ended", .bool(true)) }

    /// What a launch may judge the saved session by; nil with none kept.
    private func savedSession(_ did: String) -> SavedSession? {
        readProfile(did).map {
            SavedSession(did: BFFSessionInfo(json: $0["session"])?.did, hasEnded: $0["ended"] == .bool(true),
                         termsAccepted: $0["terms"]?.objectValue?["accepted"]?.intValue)
        }
    }

    private func clearProfile(_ did: String) {
        kv.setString(nil, forKey: Self.profilePrefix + did)
    }

    // MARK: Calls

    /// One XRPC call through the backend: its output, `.null` when it has
    /// none. `did` sends it as that account, with its own token, whichever
    /// account the app is in by then (C-128). An answer of no throws an
    /// `XRPCError`; no answer throws what the transport threw.
    public func proxyCall(_ method: HTTPMethod, _ nsid: String, params: QueryItems = [], body: JSONObject? = nil,
                          atprotoProxy: String? = nil, as did: String? = nil) async throws -> JSONValue {
        try await proxy(method, nsid, params: params, body: body, atprotoProxy: atprotoProxy, as: did).data["data"] ?? .null
    }

    /// A write, and where the account's limit at its host stands after it.
    public func proxyWrite(_ nsid: String, body: JSONObject, as did: String? = nil) async throws -> (output: JSONValue, limit: RateLimit?) {
        let data = try await proxy(.POST, nsid, params: [], body: body, atprotoProxy: nil, as: did).data
        return (data["data"] ?? .null, RateLimit(json: data["limit"]))
    }

    /// The same call's whole answer as it came, for a reader that needs the
    /// order of its keys: the output is its `data` member.
    public func proxyCallData(_ method: HTTPMethod, _ nsid: String, params: QueryItems = [], atprotoProxy: String? = nil,
                              as did: String? = nil) async throws -> Data {
        try await proxy(method, nsid, params: params, body: nil, atprotoProxy: atprotoProxy, as: did).response.body
    }

    private func proxy(_ method: HTTPMethod, _ nsid: String, params: QueryItems, body: JSONObject?, atprotoProxy: String?,
                       as did: String?) async throws -> (response: HTTPResponse, data: JSONObject) {
        let token = try await token(for: did)
        var headers = ["Authorization": "Bearer \(token)", "X-XRPC-Method": nsid]
        if let atprotoProxy, !atprotoProxy.isEmpty { headers["X-Atproto-Proxy"] = atprotoProxy }
        var request = HTTPRequest(method: method, url: try endpoint("/oauth/proxy", query: method == .POST ? [] : params))
        if method == .POST {
            headers["Content-Type"] = "application/json"
            request.body = try TrackerJSON.encode(.object(body ?? [:]))
        }
        request.headers = headers
        let answer = try await ask(request, token: token) { "Proxy call failed (\($0))" }
        if token == sessionToken { noteSuccess() }
        return answer
    }

    /// One or more collections across the repos of everyone in a space. The
    /// backend reads the other members' (it holds the key a space's
    /// credentials are bound to). `partial`: at least one host failed.
    public func readSpace(space: String, collections: [String], dids: [String]? = nil, as did: String? = nil) async throws -> SpaceReadResult {
        var body: [OrderedJSON.Member] = [
            .init("space", .string(space)), .init("collections", .array(collections.map(OrderedJSON.string))),
        ]
        if let dids { body.append(.init("dids", .array(dids.map(OrderedJSON.string)))) }
        let reader = did ?? userDid
        let answer = try await post("/spaces/read", body, token: try await token(for: did)) { "Space read failed (\($0))" }
        guard let read = SpaceReadResult(json: answer["data"], reader: reader) else { throw Self.unreadable("The space wasn't read") }
        return read
    }

    /// `POST /account/delete` as `did` (docs/design/account-deletion.md §9.1):
    /// everything the server keeps under that account, once its host lists
    /// nothing of ours. `recordsKept`: the person chose to leave the rest.
    /// Only the deletion's own runner calls it.
    func deleteAccount(_ did: String, recordsKept: Bool) async throws -> DeletionAnswer {
        var body: [OrderedJSON.Member] = [.init("did", .string(did))]
        if recordsKept { body.append(.init("recordsKept", .bool(true))) }
        return DeletionAnswer(json: try await post("/account/delete", body, token: try await token(for: did), timeout: 120) {
            "Delete failed (\($0))"
        })
    }

    // MARK: The terms and the account's email (D-40, D-41; docs/EMAIL.md)

    /// How long the backend gets to answer.
    private static let accountTimeout: TimeInterval = 20

    /// Keeps that `did` accepted the terms as this build shows them
    /// (`POST /account/terms`). `news`: the newsletter's tick, which the server
    /// turns on where it keeps an address for the account.
    ///
    /// - Returns: the newest version now kept, which is the gate's too.
    @discardableResult
    func acceptTerms(version: Int, policyDate: String, news: Bool, as did: String) async throws -> Int {
        var body: [OrderedJSON.Member] = [
            .init("version", .int(version)), .init("policyDate", .string(policyDate)), .init("client", .string("ios")),
        ]
        if news { body.append(.init("news", .bool(true))) }
        let answer = try await post("/account/terms", body, token: try await token(for: did), timeout: Self.accountTimeout) { "No answer (\($0))" }
        guard answer["success"] == .bool(true) else { throw Self.unreadable("The terms weren't answered") }
        let accepted = answer["accepted"]?.intValue ?? version
        if inSession(did) {
            termsAccepted = accepted
            addToProfile(did, "terms", Self.terms(accepted))
            statusOut.yield(status())
        }
        return accepted
    }

    /// The address kept for `did` and its two choices (`GET /account/email`).
    /// It is never kept on the device.
    func emailChoices(as did: String) async throws -> EmailChoices {
        let token = try await token(for: did)
        return try Self.choices(await ask(HTTPRequest(method: .GET, url: try endpoint("/account/email"), headers: ["Authorization": "Bearer \(token)"],
                                                      timeout: Self.accountTimeout), token: token) { "No answer (\($0))" }.data)
    }

    /// Turns one of them on or off.
    func setEmailChoice(_ key: EmailChoices.Key, _ on: Bool, as did: String) async throws -> EmailChoices {
        try Self.choices(await post("/account/email", [.init(key.rawValue, .bool(on))], token: try await token(for: did), timeout: Self.accountTimeout) {
            "No answer (\($0))"
        })
    }

    private static func choices(_ answer: JSONObject) throws -> EmailChoices {
        guard let choices = EmailChoices(json: answer) else { throw unreadable("The email choices weren't answered") }
        return choices
    }

    /// Uploads bytes to the account's host: `{ blob }`. Pass an image's own
    /// type: the grant covers `image/*` only.
    ///
    /// The backend words most refusals of the bytes themselves as a session
    /// that ran out. The session is asked before that is believed: one that is
    /// over raises the sign-in and keeps those words, and otherwise the error
    /// has none (`message` is ""), so the screen says its own (00 C-77).
    public func uploadBlob(_ bytes: Data, encoding: String?, as did: String? = nil) async throws -> JSONValue {
        let type = encoding.flatMap { $0.isEmpty ? nil : $0 } ?? "application/octet-stream", token = try await token(for: did)
        do {
            let answer = try await post("/oauth/upload-blob", [
                .init("blob", .string(bytes.base64EncodedString())), .init("encoding", .string(type)),
            ], token: token) { _ in "uploadBlob failed" }
            return answer["data"] ?? .null
        } catch var error as XRPCError where error.status == 401 && SignInReason.ofCode(error.code) == nil {
            if token == sessionToken { await revalidate() }
            let isOver = token == sessionToken && (signInReason == .expired || signInReason == .reauth)
            if !isOver { error.message = "" }
            throw error
        }
    }

    /// Whether this session may write records of `collection`; nil when it
    /// isn't known: try, and read a `SCOPE_MISSING`.
    public func hasWriteAccess(_ collection: String) -> Bool? {
        grantAllowsWrite(grants, collection)
    }

    /// Asks to write more kinds of record: the backend registers them and
    /// answers where the account's server shows the person what is being
    /// added. The error's `code` says why not: `SCOPE_PENDING` (with
    /// `retryAfter`), `TOO_MANY_NEW`, `REGISTRY_FULL`, `REGISTRY_UNAVAILABLE`,
    /// `COLLECTION_REFUSED`, or a session's.
    public func requestAccess(collections: [String]) async throws -> StepUpAnswer {
        guard config.backendURL != nil else { throw Self.noBackend }
        let answer = try await post("/oauth/step-up", [
            .init("collections", .array(collections.map(OrderedJSON.string))),
            .init("redirect_uri", .string(config.oauthCallbackURL.absoluteString)),
        ], token: try await token(for: nil), stepUp: true) { "Couldn’t ask for access (\($0))" }
        guard !jsTruthy(answer["already"]), jsTruthy(answer["authUrl"]) else { return .already }
        guard let url = Self.webAddress(answer["authUrl"]) else {
            throw XRPCError(status: nil, code: nil, message: "Couldn’t ask for access (200)")
        }
        return .authURL(url)
    }

    /// The signed-in account's calls.
    public nonisolated var agent: XRPCAgent { XRPCAgent(client: self, did: nil) }

    /// The same calls as the account they name (C-128): all of the store's.
    public nonisolated func agent(as did: String) -> XRPCAgent { XRPCAgent(client: self, did: did) }

    // MARK: One request

    private static let noBackend = XRPCError(status: nil, code: nil, message: notConfigured)

    private static let accountChanged = XRPCError(status: nil, code: "ACCOUNT_CHANGED", message: "Signed out of that account.")

    /// The token a call goes out with, before anything is sent. The account
    /// the app is in goes by the one in hand: this device may not have kept it.
    /// Nothing goes out with one the launch is still asking about: when that
    /// says it is over, the call is refused as the server would refuse it, so
    /// the outbox keeps its op; and the app gone to another account meanwhile,
    /// this one's call is dropped.
    func token(for did: String?) async throws -> String {
        if settling != nil, let account = userDid, did == nil || did == account {
            let waited = sessionToken, isFine = await stands()
            guard account == userDid, let sessionToken else { throw did == nil ? XRPCError.notAuthenticated : Self.accountChanged }
            guard isFine || sessionToken != waited else { throw XRPCError.sessionEnded }
            return sessionToken
        }
        if let sessionToken, did == nil || did == userDid { return sessionToken }
        guard let did else { throw XRPCError.notAuthenticated }
        guard let token = tokens.token(for: did) else { throw Self.accountChanged }
        return token
    }

    func endpoint(_ path: String, query: QueryItems = []) throws -> URL {
        guard let backend = config.backendURL else { throw Self.noBackend }
        let q = FormURLEncoding.query(items: query)
        guard let url = URL(string: backend.absoluteString + path + (q.isEmpty ? "" : "?\(q)")) else { throw URLError(.badURL) }
        return url
    }

    func post(_ path: String, _ body: [OrderedJSON.Member], token: String, stepUp: Bool = false,
              timeout: TimeInterval? = nil, fallback: (Int) -> String) async throws -> JSONObject {
        try await ask(HTTPRequest(method: .POST, url: try endpoint(path),
                                  headers: ["Authorization": "Bearer \(token)", "Content-Type": "application/json"],
                                  body: Data(OrderedJSON.object(body).stringify().utf8), timeout: timeout),
                      token: token, stepUp: stepUp, fallback: fallback).data
    }

    func ask(_ request: HTTPRequest, token: String, stepUp: Bool = false,
             fallback: (Int) -> String) async throws -> (response: HTTPResponse, data: JSONObject) {
        let response = try await transport.send(request)
        let read = Self.object(response)
        // The backend answers in JSON. A page in its place (a network's
        // sign-in, a firewall's 403, a missing deployment's 404) says nothing
        // of the call, so it is thrown with no status, as no answer is: the
        // write is kept, and the read isn't "no such record". What asks to be
        // tried later keeps its status, and so does a body too big to pass.
        if read == nil, !isTransientStatus(response.status), response.status != 413 {
            throw Self.unreadable(fallback(response.status))
        }
        let data = read ?? [:]
        guard response.ok, data["success"] != .bool(false) else {
            var error = failure(response.status, data, fallback: fallback(response.status), token: token)
            if response.status == 401, let reason = SignInReason.ofCode(error.code) { await sessionEnded(reason, token: token) }
            if stepUp || response.status == 429, let after = data["retryAfter"]?.doubleValue, after != 0, after.magnitude < 1e9 {
                error.retryAfter = Int(after.rounded(.up))
            }
            if stepUp {
                if let collection = Self.collection(data) { error.collection = collection }
            } else {
                error.limit = RateLimit(json: data["limit"])
                error.collections = data["collections"]?.arrayValue?.compactMap(\.stringValue) ?? []
                error.reason = data["reason"]?.stringValue
            }
            throw error
        }
        return (response, data)
    }

    /// `_failure`: a refusal as an error with the backend's `code`. Only a 401
    /// that is about the session ends it (`sessionEnded`): one of the two
    /// session codes, or the backend's own `authenticated: false`. Any other
    /// 401 is about that one call.
    func failure(_ status: Int, _ data: JSONObject, fallback: String, token: String) -> XRPCError {
        let mine = token == sessionToken
        var code = data["code"]?.stringValue
        if status == 401, SignInReason.ofCode(code) == nil, data["authenticated"] == .bool(false) { code = "FRONTEND_SESSION_INVALID" }
        var error = XRPCError(status: status, code: code, message: Self.message(data) ?? fallback)
        guard code == "SCOPE_MISSING" else { return error }
        error.collection = Self.collection(data)
        if let actions = data["actions"]?.arrayValue {
            let named = actions.compactMap(\.stringValue)
            error.actions = named.count == actions.count ? named : []
        }
        error.base = data["base"] == .bool(true)
        guard mine else { return error }
        if error.base {
            // One of the app's own collections: an ordinary sign-in grants it.
            setSignIn(.scope)
        } else if let collection = error.collection {
            // What the grant was thought to cover was wrong, until the next session check.
            grants?.collections.removeAll { $0 == collection }
        }
        return error
    }

    /// A call was told that the session is over. The session check is asked
    /// once before anybody is asked to sign in: the account's data may have
    /// been deleted from another device, and only that endpoint says so. Calls
    /// at once share the question, and one already out. Otherwise the call's
    /// own word stands.
    func sessionEnded(_ reason: SignInReason, token: String) async {
        guard token == sessionToken, !(needsSignIn && signInReason == reason) else { return }
        await revalidate()
        guard token == sessionToken, let did = userDid, emptied[did] != token else { return }
        setSignIn(reason)
    }

    /// `_noteSuccess`: the backend is reachable and the session works. An
    /// expired token can't succeed, so only `reauth` clears here. The session
    /// is asked about again after either: the last answer said nothing of
    /// where the account's host is.
    func noteSuccess() {
        let isGranted = signInReason == .reauth
        if isGranted { setSignIn(nil) }
        if offline || isGranted { Task { await self.revalidate() } }
    }

    /// A body as an object; nil for anything else.
    static func object(_ response: HTTPResponse) -> JSONObject? {
        (try? response.json())?.objectValue
    }

    static func unreadable(_ message: String) -> XRPCError {
        XRPCError(status: nil, code: nil, message: message)
    }

    /// An address the web auth sheet can open: http or https, with a host.
    static func webAddress(_ value: JSONValue?) -> URL? {
        guard let url = value?.stringValue.flatMap({ URL(string: $0) }), ["https", "http"].contains(url.scheme?.lowercased() ?? ""),
              url.host()?.isEmpty == false else { return nil }
        return url
    }

    private static func message(_ data: JSONObject) -> String? {
        jsTruthy(data["error"]) ? jsString(data["error"]) : nil
    }

    private static func collection(_ data: JSONObject) -> String? {
        data["collection"]?.stringValue.flatMap { $0.isEmpty ? nil : $0 }
    }
}
