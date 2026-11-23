// The backend (BFF) client (03 §2.2, §2.3, §3.4; 00 §3.6):
// oauth-client-backend.js#BackendOAuthClient.
//
// The app never holds OAuth tokens. It holds the backend's session token,
// which it sends as a bearer on every call; the backend holds the grant
// with the person's PDS and makes the XRPC calls (`/oauth/proxy`).
//
// Two states sit between signed in and signed out, and neither drops the
// queued writes:
// - `offline`: a saved session the backend could not confirm (no network,
//   a timeout, a 5xx). The app runs signed in on the saved DID and the last
//   confirmed profile; `revalidate()` asks again.
// - `needsSignIn`: the backend said the session is over. `signInReason` is
//   `.expired` (the app's own token is gone) or `.reauth` (the token is
//   good, the PDS grant behind it died). The token is kept, so the same
//   account signing in again drains what was queued.
//
// What differs from the web's client, each on purpose:
// - There is no sign-in nonce (03 §2.5). The web takes a session off its
//   address only with the nonce its own sign-in wrote. Here the session
//   comes only from the callback address the web sign-in sheet hands back:
//   `completeSignIn(callbackURL:)` is the one function that reads an
//   address, and it reads nothing off one that is not the configured
//   callback.
// - `uploadBlob` with no session throws `notAuthenticated` before sending,
//   where the web sends `Bearer null` and gets the endpoint's 401 (§2.3).
// - One client lives through a sign-out and the next sign-in, where the web
//   loads a page for each: the sign-in comes back to a new page, and the
//   sign-out reloads to `/`. So `completeSignIn(callbackURL:)` starts from
//   what a new client holds (nothing in memory, the saved session left for
//   step 3), and `signOut()` leaves the client that way. And an answer
//   changes the session's state only while the client still holds the
//   token its request carried: a slow answer about the old token must not
//   end, or stand in for, the new session.
// - Every thrown error is an `XRPCError`. A request with no answer is one
//   with no status, as a thrown `fetch` is to the web's callers, and fixed
//   words (`noAnswerWords`).

import Foundation

public actor BFFClient {
    /// `PROFILE_PREFIX`: the last `{ session, capabilities }` the backend
    /// confirmed, per DID, for a launch without it.
    static let profilePrefix = "tracker-backend-profile-"
    /// `SESSION_CHECK_TIMEOUT_MS`: how long the session check may take
    /// before the launch goes ahead offline. A connection that hangs would
    /// otherwise hold the app on its loading screen.
    static let sessionCheckTimeout: TimeInterval = 8
    /// What `authError` says with no backend configured.
    static let noBackend = "VITE_BACKEND_URL is not set."

    /// Where the backend is, and where a sign-in comes back to.
    public nonisolated let config: AppConfig
    private let transport: any HTTPTransport
    private let tokens: any SessionTokenStore
    private let kv: any KeyValueStore
    private let isKnownOffline: @Sendable () -> Bool

    public private(set) var sessionToken: String?
    public private(set) var userDid: String?
    public private(set) var session: BFFSessionInfo?
    public private(set) var capabilities = BFFCapabilities()
    /// Why the last sign-in failed, in the backend's words. Cleared when a
    /// session is confirmed anyway.
    public private(set) var authError: String?
    public private(set) var offline = false
    public private(set) var needsSignIn = false
    public private(set) var signInReason: SignInReason?

    /// The web's `onChange`: the status each time `offline`, `needsSignIn`
    /// or the session changed outside a call that answers with it.
    /// `initialize()` and `completeSignIn(callbackURL:)` yield nothing:
    /// their caller reads the answer and the client. It ends when the
    /// client is gone. One reader: a second loop over it would share the
    /// values with the first.
    public nonisolated let statusUpdates: AsyncStream<AuthStatus>
    private let statusContinuation: AsyncStream<AuthStatus>.Continuation
    /// The session check `revalidate()` has in flight, shared by everyone
    /// who asks about the same token meanwhile.
    private var revalidating: Revalidation?
    /// How many checks have been started, which names each one.
    private var revalidations = 0

    private struct Revalidation {
        /// The token the check was sent with.
        var token: String
        var id: Int
        var task: Task<AuthStatus, Never>
    }

    /// - Parameters:
    ///   - tokens: the session tokens and which account is in use (the
    ///     Keychain, in the app).
    ///   - kv: holds the profile cache, `tracker-backend-profile-<did>`.
    ///   - isKnownOffline: true when the device knows it has no network
    ///     (`navigator.onLine === false`). Asked at launch only.
    public init(config: AppConfig, transport: any HTTPTransport, tokens: any SessionTokenStore, kv: any KeyValueStore,
                isKnownOffline: @escaping @Sendable () -> Bool) {
        self.config = config
        self.transport = transport
        self.tokens = tokens
        self.kv = kv
        self.isKnownOffline = isKnownOffline
        (statusUpdates, statusContinuation) = AsyncStream.makeStream(of: AuthStatus.self, bufferingPolicy: .unbounded)
    }

    deinit {
        statusContinuation.finish()
    }

    /// The agent the services call through. It is there signed out too:
    /// its calls then throw `XRPCError.notAuthenticated`.
    public nonisolated var agent: XRPCAgent {
        XRPCAgent(client: self)
    }

    /// `getStatus()`.
    public func status() -> AuthStatus {
        AuthStatus(offline: offline, needsSignIn: needsSignIn, signInReason: signInReason, session: session)
    }

    // MARK: - Launch and sign-in

    /// Restores the saved session and asks the backend about it (03 §2.2
    /// steps 1 and 3 to 9). It reads no address.
    ///
    /// Only a definite answer signs out. No answer (known offline, a
    /// request that fails or takes 8 s, a 5xx, 408 or 429) launches on the
    /// saved session with `offline: true`.
    public func initialize() async -> InitializeResult {
        guard config.backendBase != nil else {
            authError = BFFClient.noBackend
            return .signedOut
        }
        return await restoreAndValidate()
    }

    /// Finishes a sign-in from the address the web sign-in sheet handed
    /// back (03 §2.2 step 2, then 3 to 9): `error` becomes `authError`, and
    /// `session` with `did`, both there, become the saved session.
    ///
    /// It starts from what the page the web's sign-in comes back to holds:
    /// a new client, so nothing of the session before (its token in
    /// memory, `offline`, `needsSignIn`, `authError`, the capabilities, a
    /// check in flight) carries over, and step 3 restores the saved session
    /// when the trip brings none. It yields nothing for that.
    ///
    /// Call it only with the callback the sheet's completion gave. An
    /// address that is not the configured callback (`config.oauthCallbackURL`,
    /// compared up to its query) has nothing read off it, as the web drops
    /// a returned session that lacks its nonce: the saved session, if any,
    /// stands. Every other address the app receives goes through
    /// `CallbackQuery.stripped` and never comes here.
    public func completeSignIn(callbackURL: URL) async -> InitializeResult {
        startAfresh()
        guard config.backendBase != nil else {
            authError = BFFClient.noBackend
            return .signedOut
        }
        if isCallbackAddress(callbackURL) {
            let trip = CallbackQuery.read(url: callbackURL)
            if !trip.error.isEmpty { authError = trip.error }
            if !trip.session.isEmpty, !trip.did.isEmpty {
                tokens.setToken(trip.session, for: trip.did)
                sessionToken = trip.session
                userDid = trip.did
            }
        }
        return await restoreAndValidate()
    }

    /// `${backend}/oauth/login?handle=<handle>&redirect_uri=<the callback>`:
    /// where a sign-in starts. `handle` is a handle, a DID, or a PDS's
    /// address for a new account.
    ///
    /// - Throws: `XRPCError` with no status when no backend is configured.
    public func loginURL(handle: String) throws -> URL {
        try endpoint("/oauth/login", query: FormURLEncoding.query(items: [
            ("handle", .string(handle)), ("redirect_uri", .string(config.oauthCallbackURL.absoluteString)),
        ]))
    }

    /// Asks the backend for the authorization address of a sign-in
    /// (`loginURL` with `Accept: application/json`, 03 §2.5), so a handle
    /// that does not resolve or a backend that is down is said in the app
    /// and no web sheet opens on an error page.
    ///
    /// - Throws: `XRPCError` with the backend's status and words (a 400 for
    ///   a callback the backend does not allow, a 500 for a handle it could
    ///   not resolve), or with no status when there was no answer.
    public func resolveAuthURL(handle: String) async throws -> URL {
        let url = try loginURL(handle: handle)
        let response = try await send(HTTPRequest(method: .GET, url: url, headers: ["Accept": "application/json"]))
        let json = try? TrackerJSON.decode(response.body)
        let answer = SessionResponse(json: json)
        let fallback = "Sign-in could not be started (\(response.status))"
        guard response.ok, answer.success != false else {
            // No session is in question here, so no 401 ends one.
            throw XRPCError(status: response.status, code: answer.code, message: BFFClient.words(answer.error) ?? fallback)
        }
        guard let text = json?.objectValue?["authUrl"]?.stringValue, !text.isEmpty, let authURL = URL(string: text) else {
            throw XRPCError(status: response.status, code: nil, message: fallback)
        }
        return authURL
    }

    /// Asks the backend about the saved session again: after a launch
    /// without it, when the network or the app comes back, or on Retry.
    ///
    /// It never signs out. A dead session sets `needsSignIn` and keeps the
    /// token and the queue. Callers that ask while a check is in flight
    /// share it. With no session, or no backend, it answers the status as
    /// it is.
    public func revalidate() async -> AuthStatus {
        guard let check = startRevalidating() else { return status() }
        return await check.value
    }

    /// Forgets the session here (the token, the pointer, the profile cache,
    /// every flag and `authError`, as the page the web reloads to holds
    /// none) and yields, then revokes it on the backend, best effort. The
    /// backend signs out every device of the account (03 §2.4.4).
    ///
    /// The web revokes first. Here the request is the last thing, so that
    /// nothing after it touches the client: a sign-in that ends while it is
    /// out keeps its session.
    public func signOut() async {
        let did = userDid
        let token = heldToken
        tokens.clearToken(for: did)
        clearProfile(did)
        startAfresh()
        emit()
        if let token, let url = config.backendEndpoint("/oauth/logout") {
            _ = try? await transport.send(HTTPRequest(method: .POST, url: url, headers: ["Authorization": "Bearer \(token)"]))
        }
    }

    // MARK: - Calls

    /// One XRPC call through `/oauth/proxy`: the answer's `data`, `.null`
    /// when it has none.
    ///
    /// A query (`.GET`) sends `params` as its query string, a nil value
    /// left out; anything else sends `body` (`{}` for nil) as JSON.
    ///
    /// - Throws: `XRPCError`. `notAuthenticated` with no session, before
    ///   anything is sent. Otherwise the answer's status, its `code` as it
    ///   was sent and its `error` words (or `Proxy call failed (<status>)`).
    ///   A 401 that names a session code raises `needsSignIn`.
    public func proxyCall(_ method: HTTPMethod, _ nsid: String, params: QueryItems = [], body: JSONObject? = nil,
                          atprotoProxy: String? = nil) async throws -> JSONValue {
        try await proxy(method, nsid, params: params, body: body, atprotoProxy: atprotoProxy).json?.objectValue?["data"] ?? .null
    }

    /// The same call, answering the reply's bytes as they came,
    /// `{ "success": true, "data": … }`, so the order of every object's
    /// keys survives for `OrderedJSON` (00 C-33). The request, the status
    /// and the errors are `proxyCall`'s.
    public func proxyCallData(_ method: HTTPMethod, _ nsid: String, params: QueryItems = [],
                              atprotoProxy: String? = nil) async throws -> Data {
        try await proxy(method, nsid, params: params, body: nil, atprotoProxy: atprotoProxy).body
    }

    /// One or more collections across every member's repo in a space
    /// (`POST /spaces/read`). Reading another member's permissioned repo
    /// needs a credential bound to a key only the backend holds, so the
    /// backend assembles the view. `partial` in the answer means a
    /// member's host failed: show it.
    ///
    /// - Throws: `XRPCError`, as `proxyCall`, with `Space read failed (<status>)`
    ///   for an answer without words.
    public func readSpace(space: String, collections: [String], dids: [String]? = nil) async throws -> SpaceReadResult {
        guard let token = heldToken else { throw XRPCError.notAuthenticated }
        var body: JSONObject = ["space": .string(space), "collections": .array(collections.map(JSONValue.string))]
        if let dids { body["dids"] = .array(dids.map(JSONValue.string)) }
        let response = try await send(HTTPRequest(
            method: .POST, url: try endpoint("/spaces/read"),
            headers: ["Authorization": "Bearer \(token)", "Content-Type": "application/json"], body: BFFClient.encoded(body)))
        let json = await BFFClient.parse(response.body)
        let answer = SessionResponse(json: json)
        guard response.ok, answer.success != false else {
            throw failure(response.status, answer, fallback: "Space read failed (\(response.status))", sentWith: token)
        }
        return SpaceReadResult(json: json?.objectValue?["data"])
    }

    /// Uploads a blob (`POST /oauth/upload-blob`): the answer's `data`,
    /// `{ blob }`. nil or "" for `encoding` sends `application/octet-stream`.
    /// A blob is addressed by its content, so sending one again is safe.
    ///
    /// - Throws: `XRPCError`, as `proxyCall`, with `uploadBlob failed` for
    ///   an answer without words.
    public func uploadBlob(_ bytes: Data, encoding: String?) async throws -> JSONValue {
        guard let token = heldToken else { throw XRPCError.notAuthenticated }
        let body: JSONObject = [
            "blob": .string(bytes.base64EncodedString()),
            "encoding": .string(BFFClient.words(encoding) ?? "application/octet-stream"),
        ]
        let response = try await send(HTTPRequest(
            method: .POST, url: try endpoint("/oauth/upload-blob"),
            headers: ["Authorization": "Bearer \(token)", "Content-Type": "application/json"], body: BFFClient.encoded(body)))
        let json = await BFFClient.parse(response.body)
        let answer = SessionResponse(json: json)
        guard response.ok, answer.success != false else {
            throw failure(response.status, answer, fallback: "uploadBlob failed", sentWith: token)
        }
        return json?.objectValue?["data"] ?? .null
    }

    // MARK: - Private: the launch

    /// 03 §2.2 steps 3 to 9.
    private func restoreAndValidate() async -> InitializeResult {
        // 3. No token yet: the saved one of the account in use.
        if heldToken == nil, let active = BFFClient.words(tokens.activeDid()), let saved = BFFClient.words(tokens.token(for: active)) {
            sessionToken = saved
            userDid = active
        }
        // 4.
        guard let token = heldToken, let did = userDid else { return .signedOut }
        // 5. to 7. Only a definite answer signs out.
        if isKnownOffline() { return enterOffline(did) }
        guard let request = sessionCheck(token), let response = try? await transport.send(request) else {
            return holds(token) ? enterOffline(userDid ?? did) : standing()
        }
        guard holds(token) else { return standing() }
        if isTransientStatus(response.status) { return enterOffline(userDid ?? did) }
        let answer = SessionResponse(json: try? TrackerJSON.decode(response.body))
        guard response.ok, answer.authenticated == true else {
            // 8. The backend does not know this token, or said plainly that
            // it is not signed in. The DID and the profile cache stay, and
            // so do the queued writes, which are kept by DID.
            tokens.clearToken(for: userDid)
            sessionToken = nil
            session = nil
            return .signedOut
        }
        // 9. An `error` on the callback describes the sign-in that just
        // ended. Signed in anyway, it is stale.
        applySession(answer)
        authError = nil
        return InitializeResult(authenticated: true, session: session, offline: false)
    }

    /// `_enterOffline`: signed in on the saved token without the backend's
    /// word, as the last confirmed profile had it. `needsSignIn` is left
    /// as it is.
    private func enterOffline(_ did: String) -> InitializeResult {
        let cached = readProfile(did)
        let held = BFFSessionInfo(json: cached?["session"])
        session = held.flatMap { JSText.utf8Equal($0.did, did) ? $0 : nil } ?? BFFSessionInfo(did: did)
        // `cached?.capabilities || { spaces: false }`, whoever the cached
        // session is.
        capabilities = BFFCapabilities(json: cached?["capabilities"])
        offline = true
        return InitializeResult(authenticated: true, session: session, offline: true)
    }

    /// `_applySession`: a confirmed `/oauth/session` answer. It yields
    /// nothing: `initialize()`'s caller reads the answer, and `revalidate()`
    /// yields after it.
    private func applySession(_ answer: SessionResponse) {
        // `data.user || { did: this.userDid }`.
        guard let did = answer.user?.did ?? userDid else { return }
        userDid = did
        capabilities = answer.capabilities ?? BFFCapabilities()
        session = BFFSessionInfo(did: did, handle: answer.user?.handle, displayName: answer.user?.displayName, avatar: answer.user?.avatar)
        offline = false
        // The token is good but the PDS grant behind it is gone: reads and
        // writes will 401 until the person signs in again.
        let grantGone = answer.oauthSessionMissing == true
        needsSignIn = grantGone
        signInReason = grantGone ? .reauth : nil
        writeProfile(did)
    }

    /// What a new `BackendOAuthClient` holds: nothing in memory. What is
    /// saved (the tokens, the pointer, the profile cache) is left as it is.
    private func startAfresh() {
        sessionToken = nil
        userDid = nil
        session = nil
        capabilities = BFFCapabilities()
        authError = nil
        offline = false
        needsSignIn = false
        signInReason = nil
        revalidating = nil
    }

    /// What the client stands at, for a launch whose answer came back
    /// after the token it asked about was replaced or signed out: that
    /// answer is about nothing the client holds.
    private func standing() -> InitializeResult {
        heldToken == nil ? .signedOut : InitializeResult(authenticated: true, session: session, offline: offline)
    }

    /// Whether `url` is the configured callback: everything before its
    /// query is that address (letters compared without case, as a scheme
    /// and a host are).
    private func isCallbackAddress(_ url: URL) -> Bool {
        func head(_ url: URL) -> [UInt8] {
            let text = Array(url.absoluteString.utf8)
            let end = text.firstIndex { $0 == UInt8(ascii: "?") || $0 == UInt8(ascii: "#") } ?? text.endIndex
            return text[..<end].map { $0 >= 0x41 && $0 <= 0x5A ? $0 | 0x20 : $0 }
        }
        return head(url) == head(config.oauthCallbackURL)
    }

    // MARK: - Private: revalidate

    /// The check in flight about the token held now, or a new one. nil with
    /// no session or no backend. The request is made here, with the token
    /// as it is now, and sent by the task. A check about another token is
    /// not shared: its answer would change nothing here.
    private func startRevalidating() -> Task<AuthStatus, Never>? {
        guard let token = heldToken, let request = sessionCheck(token) else { return nil }
        if let revalidating, JSText.utf8Equal(revalidating.token, token) { return revalidating.task }
        revalidations += 1
        let id = revalidations
        let check = Task { await self.finishRevalidating(request, sentWith: token, id: id) }
        revalidating = Revalidation(token: token, id: id, task: check)
        return check
    }

    /// The token the check in flight was sent with; nil with none. For the
    /// tests.
    var revalidatingToken: String? {
        revalidating?.token
    }

    private func finishRevalidating(_ request: HTTPRequest, sentWith token: String, id: Int) async -> AuthStatus {
        // Only this check's own place: a sign-in or a sign-out may have
        // started afresh, and another check taken it.
        defer { if revalidating?.id == id { revalidating = nil } }
        // Still no answer, or an answer about a session that is gone: stay
        // as we are.
        guard let response = try? await transport.send(request), holds(token), !isTransientStatus(response.status) else {
            return status()
        }
        let answer = SessionResponse(json: try? TrackerJSON.decode(response.body))
        if response.ok, answer.authenticated == true {
            applySession(answer)
        } else {
            offline = false
            needsSignIn = true
            signInReason = SignInReason(code: answer.code) ?? .expired
        }
        emit()
        return status()
    }

    // MARK: - Private: calls

    private struct Reply {
        var body: Data
        var json: JSONValue?
    }

    /// `proxyCall`, up to where the answer's `data` is taken.
    private func proxy(_ method: HTTPMethod, _ nsid: String, params: QueryItems, body: JSONObject?,
                       atprotoProxy: String?) async throws -> Reply {
        guard let token = heldToken else { throw XRPCError.notAuthenticated }
        var headers = ["Authorization": "Bearer \(token)", "X-XRPC-Method": nsid]
        if let atprotoProxy = BFFClient.words(atprotoProxy) { headers["X-Atproto-Proxy"] = atprotoProxy }
        let request: HTTPRequest
        if method == .GET {
            request = HTTPRequest(method: method, url: try endpoint("/oauth/proxy", query: FormURLEncoding.query(items: params)),
                                  headers: headers)
        } else {
            headers["Content-Type"] = "application/json"
            request = HTTPRequest(method: method, url: try endpoint("/oauth/proxy"), headers: headers, body: BFFClient.encoded(body ?? [:]))
        }
        let response = try await send(request)
        let json = await BFFClient.parse(response.body)
        let answer = SessionResponse(json: json)
        guard response.ok, answer.success != false else {
            throw failure(response.status, answer, fallback: "Proxy call failed (\(response.status))", sentWith: token)
        }
        noteSuccess(sentWith: token)
        return Reply(body: response.body, json: json)
    }

    /// `_failure`: a failed answer as an error with its status and code.
    ///
    /// Only a 401 about the session ends it: one of the two session codes,
    /// or the backend's own `authenticated: false` (the space read's
    /// session check, which names no code and is given the expired one
    /// here so the outbox keeps the write). Any other 401 is about that
    /// call alone, and signing in again could not fix it.
    private func failure(_ status: Int, _ answer: SessionResponse, fallback: String, sentWith token: String) -> XRPCError {
        var code = answer.code
        if status == 401, SignInReason(code: code) == nil, answer.authenticated == false { code = SignInReason.expired.code }
        if status == 401, let reason = SignInReason(code: code), holds(token) { setSignIn(reason) }
        return XRPCError(status: status, code: code, message: BFFClient.words(answer.error) ?? fallback)
    }

    /// `_noteSuccess`: a call went through, so the backend is reachable and
    /// the session works. A `.reauth` is cleared (the PDS grant came back)
    /// and an offline session is checked again, without waiting for it. An
    /// expired token cannot succeed, so `.expired` never clears here.
    private func noteSuccess(sentWith token: String) {
        guard holds(token) else { return }
        if signInReason == .reauth { setSignIn(nil) }
        if offline { _ = startRevalidating() }
    }

    /// `_setSignIn`: yields only when something changed.
    private func setSignIn(_ reason: SignInReason?) {
        let needs = reason != nil
        if needsSignIn == needs, signInReason == reason { return }
        needsSignIn = needs
        signInReason = reason
        emit()
    }

    /// `_emit`.
    private func emit() {
        statusContinuation.yield(status())
    }

    // MARK: - Private: requests

    /// The session token, when there is one to send.
    private var heldToken: String? {
        BFFClient.words(sessionToken)
    }

    /// Whether the client's token is still the one a request was sent with.
    private func holds(_ token: String) -> Bool {
        heldToken.map { JSText.utf8Equal($0, token) } ?? false
    }

    /// `GET /oauth/session`, which may take 8 s and no longer.
    private func sessionCheck(_ token: String) -> HTTPRequest? {
        guard let url = config.backendEndpoint("/oauth/session") else { return nil }
        return HTTPRequest(method: .GET, url: url, headers: ["Authorization": "Bearer \(token)"], timeout: BFFClient.sessionCheckTimeout)
    }

    private func endpoint(_ path: String, query: String = "") throws -> URL {
        guard let url = config.backendEndpoint(path, query: query) else {
            throw XRPCError(status: nil, code: nil, message: BFFClient.noBackend)
        }
        return url
    }

    /// Sends a request. One that got no answer (offline, a timeout, a
    /// cancelled task) is an error with no status, which every caller
    /// reads as "try again later", worded by `noAnswerWords`.
    private func send(_ request: HTTPRequest) async throws -> HTTPResponse {
        do {
            return try await transport.send(request)
        } catch {
            throw XRPCError(status: nil, code: nil, message: BFFClient.noAnswerWords(error))
        }
    }

    /// The words of a request with no answer: fixed English, never the
    /// error's `localizedDescription`, which differs between Linux and
    /// Apple's platforms and follows the device's language. The sign-in
    /// screen words a failure from them (`AuthWords.signInErrorWords`), and
    /// both read as the host not answering there. "fetch failed" is what
    /// Node's `fetch` throws with, which that rule was written for.
    static func noAnswerWords(_ error: any Error) -> String {
        (error as? URLError)?.code == .timedOut ? "The request timed out" : "fetch failed"
    }

    /// `JSON.stringify(body)`. The package's writer does not fail.
    private static func encoded(_ body: JSONObject) -> Data {
        (try? TrackerJSON.encode(.object(body))) ?? Data("{}".utf8)
    }

    /// `res.json().catch(() => ({}))`: nil for a body that is not JSON (a
    /// gateway's HTML page), which then reads as an answer with no keys.
    /// A page of records is parsed off the actor, so calls in flight do
    /// not wait on one another's answers (00 §6.1).
    @concurrent
    private static func parse(_ body: Data) async -> JSONValue? {
        try? TrackerJSON.decode(body)
    }

    /// A text the JS reads with `||`: nil when it is missing or empty.
    private static func words(_ text: String?) -> String? {
        guard let text, !text.isEmpty else { return nil }
        return text
    }

    // MARK: - Private: the profile cache

    /// `_readProfile`: the cached `{ session, capabilities }`, nil when
    /// there is none or it is no object.
    private func readProfile(_ did: String) -> JSONObject? {
        guard let text = kv.string(forKey: BFFClient.profilePrefix + did) else { return nil }
        return (try? TrackerJSON.decode(Data(text.utf8)))?.objectValue
    }

    /// `_writeProfile`: `JSON.stringify({ session, capabilities })`, a key
    /// the session does not have left out.
    private func writeProfile(_ did: String) {
        var cached: JSONObject = ["capabilities": ["spaces": .bool(capabilities.spaces)]]
        if let session {
            var held: JSONObject = ["did": .string(session.did), "sub": .string(session.sub)]
            if let handle = session.handle { held["handle"] = .string(handle) }
            if let displayName = session.displayName { held["displayName"] = .string(displayName) }
            if let avatar = session.avatar { held["avatar"] = .string(avatar) }
            cached["session"] = .object(held)
        }
        kv.setString(String(decoding: BFFClient.encoded(cached), as: UTF8.self), forKey: BFFClient.profilePrefix + did)
    }

    /// `_clearProfile`.
    private func clearProfile(_ did: String?) {
        guard let did = BFFClient.words(did) else { return }
        kv.setString(nil, forKey: BFFClient.profilePrefix + did)
    }
}
