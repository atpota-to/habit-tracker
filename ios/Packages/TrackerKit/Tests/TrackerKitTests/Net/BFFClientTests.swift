import Foundation
import Synchronization
import Testing
import TrackerKit

/// The backend client and what it throws (00 §3.5, §3.6; 03 §2.2, §2.3,
/// §3.4).
///
/// First the error values, which unit 2w declared ahead of the client:
/// `XRPCError`, `HTTPStatusError`, `isRecordNotFound` and
/// `isTransientStatus`, with 03 §5.2's two cases about the value alone (16
/// and 19) and §5.3's list read by status (`RetryableTests`, K3.3,
/// classifies that list). Then `BFFClient` itself: 03 §5.1's three rows
/// about it and §5.2's rows 1 to 21, each against a scripted transport.
///
/// The suite goes on in four more files: `+NetPrimitives` (what the client
/// is built from), `+SessionResponse` (how a session answer is read),
/// `+Agent` (the repo agent, its typed calls and the test double
/// `FakeRepoAgent`) and `+Differential` (the client against the web's own,
/// step by step).
@Suite(.timeLimit(.minutes(10))) struct BFFClientTests {
    // MARK: XRPCError

    /// 03 §5.2 case 16: a PDS's answer for a record that is not there, as
    /// the proxy forwards it.
    @Test func aMissingRecordIsNamedByItsCodeItsStatusOrItsMessage() {
        let forwarded = XRPCError(status: 400, code: "RecordNotFound",
                                  message: "Could not locate record: at://did:plc:x/to.atpota.tracker.profile/self")
        #expect(forwarded.isRecordNotFound)
        // Each of the three says it alone.
        #expect(XRPCError(status: 400, code: "RecordNotFound", message: "x").isRecordNotFound)
        #expect(XRPCError(status: 404, code: nil, message: "x").isRecordNotFound)
        #expect(XRPCError(status: 400, code: "InvalidRequest", message: "Could not locate record: at://did:plc:x/a.b/c").isRecordNotFound)
        #expect(XRPCError(status: nil, code: nil, message: "upstream said: COULD NOT LOCATE RECORD").isRecordNotFound)
        // And nothing else does.
        #expect(!XRPCError(status: 400, code: "InvalidRequest", message: "Bad request").isRecordNotFound)
        #expect(!XRPCError(status: 400, code: "recordnotfound", message: "x").isRecordNotFound)        // `===`: the code as sent
        #expect(!XRPCError(status: 400, code: "RecordNotFound ", message: "x").isRecordNotFound)
        #expect(!XRPCError(status: 400, code: nil, message: "Could not locate  record").isRecordNotFound)
        #expect(!XRPCError(status: 400, code: nil, message: "could not locate recor").isRecordNotFound)
        #expect(!XRPCError(status: 400, code: nil, message: "").isRecordNotFound)
        #expect(!XRPCError(status: 500, code: nil, message: "Upstream failure").isRecordNotFound)
        #expect(!XRPCError(status: nil, code: nil, message: "The network connection was lost.").isRecordNotFound)
    }

    /// JS `/could not locate record/i`: the letters in either case, found
    /// by code unit, so a mark after the last letter does not hide it.
    @Test func theMessageIsMatchedAsTheJSRegexMatchesIt() {
        #expect(XRPCError(status: 400, code: nil, message: "CoUlD NoT LoCaTe ReCoRd").isRecordNotFound)
        #expect(XRPCError(status: 400, code: nil, message: "é could not locate record é").isRecordNotFound)
        #expect(XRPCError(status: 400, code: nil, message: "Could not locate record\u{301}").isRecordNotFound)
        #expect(!XRPCError(status: 400, code: nil, message: "could not locate re\u{301}cord").isRecordNotFound)
        #expect(!XRPCError(status: 400, code: nil, message: "could not locate re\u{441}ord").isRecordNotFound)    // a Cyrillic es
        #expect(!XRPCError(status: 400, code: nil, message: "could not locate\u{A0}record").isRecordNotFound)
    }

    /// 03 §5.2 case 19: a call with no token, thrown before anything is sent.
    @Test func notAuthenticatedHasNoStatusAndNoCode() {
        let error = XRPCError.notAuthenticated
        #expect(error == XRPCError(status: nil, code: nil, message: "Not authenticated"))
        #expect(error.status == nil && error.code == nil)
        #expect(!error.isRecordNotFound)
        #expect(error.description == "Not authenticated" && "\(error)" == "Not authenticated")
    }

    /// The status and the code are kept as they were sent: the store reads
    /// both to decide what happens to a queued write (03 §2.3, §5.3).
    @Test func anErrorKeepsItsStatusAndItsCode() {
        let expired = XRPCError(status: 401, code: "FRONTEND_SESSION_INVALID", message: "Session expired")
        #expect(expired.status == 401 && expired.code == "FRONTEND_SESSION_INVALID" && expired.message == "Session expired")
        #expect(expired != XRPCError(status: 401, code: "OAUTH_SESSION_MISSING", message: "Session expired"))
        #expect(expired != XRPCError(status: 403, code: "FRONTEND_SESSION_INVALID", message: "Session expired"))
        #expect(Set([expired, expired, .notAuthenticated]).count == 2)
        // It is thrown and caught as itself.
        #expect(throws: expired) { throw expired }
        let caught: any Error = expired
        #expect((caught as? XRPCError)?.code == "FRONTEND_SESSION_INVALID")
    }

    // MARK: isTransientStatus

    /// `status >= 500 || status === 408 || status === 429`. The statuses
    /// are 03 §5.3's: the ones the store retries by status, and the ones it
    /// drops a write for.
    @Test func aStatusThatIsNoAnswer() {
        for status in [500, 502, 503, 504, 599, 600, 408, 429] { #expect(isTransientStatus(status), "\(status)") }
        for status in [400, 401, 403, 404, 407, 409, 410, 428, 430, 499, 200, 204, 303, 0, -1] { #expect(!isTransientStatus(status), "\(status)") }
        #expect((0..<700).filter(isTransientStatus) == [408, 429] + Array(500..<700))
    }

    // MARK: HTTPStatusError, isRecordNotFound(_:)

    @Test func aPublicHostsErrorKeepsItsStatusAndItsMessage() {
        // 03 §5.13: a public PDS read of a record that is not there.
        let missing = HTTPStatusError(status: 400, message: "getRecord 400 for did:plc:x/to.atpota.tracker.number/3k")
        #expect(missing.status == 400 && missing.message == "getRecord 400 for did:plc:x/to.atpota.tracker.number/3k")
        // The resolver's own errors carry the status only in their words (05 §2.5.8).
        let lookup = HTTPStatusError(status: nil, message: "PLC directory lookup failed: HTTP 404")
        #expect(lookup.status == nil && lookup != missing)
        #expect(Set([missing, missing, lookup]).count == 2)
        #expect(throws: missing) { throw missing }
    }

    private struct Other: Error {}

    @Test func whetherAnyErrorSaysARecordIsNotThere() {
        #expect(isRecordNotFound(XRPCError(status: 400, code: "RecordNotFound", message: "x")))
        #expect(isRecordNotFound(XRPCError(status: 404, code: nil, message: "x")))
        #expect(!isRecordNotFound(XRPCError(status: 500, code: nil, message: "x")))
        #expect(!isRecordNotFound(XRPCError.notAuthenticated))
        #expect(isRecordNotFound(HTTPStatusError(status: 404, message: "HTTP 404")))
        // Only its status speaks for a public host's error.
        #expect(!isRecordNotFound(HTTPStatusError(status: 400, message: "Could not locate record: at://did:plc:x/a.b/c")))
        #expect(!isRecordNotFound(HTTPStatusError(status: nil, message: "PLC directory lookup failed: HTTP 404")))
        #expect(!isRecordNotFound(Other()))
        #expect(!isRecordNotFound(CancellationError()))
    }
}

// MARK: - The client

/// Everything a client holds, read in one turn of the actor.
struct ClientState: Sendable, Hashable {
    var token: String?
    var did: String?
    var session: BFFSessionInfo?
    var spaces = false
    var authError: String?
    var offline = false
    var needsSignIn = false
    var reason: SignInReason?
}

extension BFFClient {
    func state() -> ClientState {
        ClientState(token: sessionToken, did: userDid, session: session, spaces: capabilities.spaces, authError: authError,
                    offline: offline, needsSignIn: needsSignIn, reason: signInReason)
    }

    /// Two calls of `revalidate()` made in one turn of the actor, as the
    /// JS makes two in one tick: the second is made while the first is in
    /// flight, whatever the scheduler does next.
    func revalidateTwice() -> [Task<AuthStatus, Never>] {
        [Task { await self.revalidate() }, Task { await self.revalidate() }]
    }
}

extension BFFClientTests {
    /// Whether the device knows it is offline, which a test can change
    /// under a client.
    final class Flag: Sendable {
        private let value: Mutex<Bool>

        init(_ value: Bool) {
            self.value = Mutex(value)
        }

        var isOn: Bool { value.withLock { $0 } }
        func set(_ on: Bool) { value.withLock { $0 = on } }
    }

    /// One client with everything it is handed kept in memory: a scripted
    /// transport, a token store, the profile cache, and the device's word
    /// on whether it is offline.
    ///
    /// The statuses the client reported are read at the end, with
    /// `finish()`, which lets go of the client: the stream ends when the
    /// client is gone. So a test never keeps the client in a `let` of its
    /// own across `finish()`; it asks the bench for it each time.
    final class Bench {
        static let did = "did:plc:x"
        static let profileKey = "tracker-backend-profile-did:plc:x"

        let transport = MockTransport()
        let tokens = InMemorySessionTokenStore()
        let kv = MemoryKeyValueStore()
        let knownOffline = Flag(false)
        private var held: BFFClient?
        private let statuses: AsyncStream<AuthStatus>

        /// 03's vectors are written with `tracker://oauth/callback`, so the
        /// bench names it (the app's own default is 00 C-15's).
        init(backend: String? = "https://bff.test", callback: String = "tracker://oauth/callback") throws {
            let config = AppConfig(backendURL: try backend.map { try #require(URL(string: $0)) }, supabaseURL: nil, supabaseAnonKey: nil,
                                   webAppURL: nil, oauthCallbackURL: try #require(URL(string: callback)))
            let flag = knownOffline
            let client = BFFClient(config: config, transport: transport, tokens: tokens, kv: kv, isKnownOffline: { flag.isOn })
            held = client
            statuses = client.statusUpdates
        }

        var client: BFFClient {
            guard let held else { preconditionFailure("the bench was finished") }
            return held
        }

        /// A session an earlier launch left: the token, the pointer, and
        /// the profile cache when `profile` is given.
        func save(token: String = "abc", did: String = Bench.did, profile: String? = nil) {
            tokens.setToken(token, for: did)
            if let profile { kv.setString(profile, forKey: "tracker-backend-profile-" + did) }
        }

        /// Launches on the saved session with the backend answering
        /// `answer` (nil: the request fails, so the launch is offline).
        @discardableResult
        func launch(_ answer: JSONValue? = BFFClientTests.confirmed, status: Int = 200) async -> InitializeResult {
            if let answer {
                transport.enqueue(.json(status, answer))
            } else {
                transport.enqueue(throwing: URLError(.notConnectedToInternet))
            }
            return await client.initialize()
        }

        /// Every status the client reported, in order. The client is gone
        /// afterwards.
        func finish() async -> [AuthStatus] {
            held = nil
            var all: [AuthStatus] = []
            for await status in statuses { all.append(status) }
            return all
        }
    }

    /// 03 §5.2 row 2's session answer.
    static let confirmed: JSONValue = [
        "success": true, "authenticated": true, "oauthSessionMissing": false, "capabilities": ["spaces": true],
        "user": ["did": "did:plc:x", "handle": "x.test", "displayName": "X", "avatar": "a", "followersCount": 3],
    ]
    static let confirmedSession = BFFSessionInfo(did: "did:plc:x", sub: "did:plc:x", handle: "x.test", displayName: "X", avatar: "a")
    static let grantGone: JSONValue = ["authenticated": true, "oauthSessionMissing": true, "user": ["did": "did:plc:x"]]
    static let expired: JSONValue = ["success": false, "error": "Invalid or expired session", "code": "FRONTEND_SESSION_INVALID"]
    static let cachedProfile = #"{"session":{"did":"did:plc:x","sub":"did:plc:x","handle":"cached.test"},"capabilities":{"spaces":true}}"#

    private func url(_ text: String) throws -> URL {
        try #require(URL(string: text), "\(text) is no URL")
    }

    /// The error a call threw, which must be an `XRPCError`.
    private func thrown<T>(_ call: () async throws -> T) async -> XRPCError? {
        do {
            _ = try await call()
            Issue.record("the call answered")
            return nil
        } catch let error as XRPCError {
            return error
        } catch {
            Issue.record("the call threw \(error), which is no XRPCError")
            return nil
        }
    }

    // MARK: 03 §5.1, the three rows about the client

    /// Proxy GET for `listRecords(repo: "did:plc:alex", collection:
    /// "to.atpota.tracker.entry", limit: 100, cursor: nil)`.
    @Test func aQueryGoesThroughTheProxyAsAGET() async throws {
        let bench = try Bench()
        bench.save(token: "t")
        await bench.launch()
        bench.transport.enqueue(.json(200, ["success": true, "data": ["records": [], "cursor": .null]]))
        let page = try await bench.client.agent.listRecords(repo: "did:plc:alex", collection: "to.atpota.tracker.entry", limit: 100, cursor: nil)
        #expect(page == ListRecordsOutput())

        let request = try #require(bench.transport.requests.last)
        #expect(request.method == .GET)
        #expect(request.url.absoluteString
            == "https://bff.test/oauth/proxy?repo=did%3Aplc%3Aalex&collection=to.atpota.tracker.entry&limit=100")
        #expect(request.headers == ["Authorization": "Bearer t", "X-XRPC-Method": "com.atproto.repo.listRecords"])
        #expect(request.body == nil && request.timeout == nil)
        #expect(await bench.finish().isEmpty)
    }

    @Test func theLoginAddressNamesTheHandleAndTheCallback() async throws {
        let bench = try Bench()
        #expect(try await bench.client.loginURL(handle: "alice.bsky.social").absoluteString
            == "https://bff.test/oauth/login?handle=alice.bsky.social&redirect_uri=tracker%3A%2F%2Foauth%2Fcallback")
        // The backend's address with a slash at its end, and the app's own callback (00 C-15).
        let own = try Bench(backend: "https://bff.test/", callback: "to.atpota.tracker://oauth/callback")
        #expect(try await own.client.loginURL(handle: "did:plc:alice").absoluteString
            == "https://bff.test/oauth/login?handle=did%3Aplc%3Aalice&redirect_uri=to.atpota.tracker%3A%2F%2Foauth%2Fcallback")
        // A host's address, for a new account, and a "+" that must not read as a space.
        #expect(try await bench.client.loginURL(handle: "https://pds.example.com").absoluteString
            == "https://bff.test/oauth/login?handle=https%3A%2F%2Fpds.example.com&redirect_uri=tracker%3A%2F%2Foauth%2Fcallback")
        #expect(try await bench.client.loginURL(handle: "a+b c").absoluteString
            == "https://bff.test/oauth/login?handle=a%2Bb+c&redirect_uri=tracker%3A%2F%2Foauth%2Fcallback")
        // No backend: nowhere to start.
        let none = try Bench(backend: nil)
        let error = await thrown { try await none.client.loginURL(handle: "alice.bsky.social") }
        #expect(error == XRPCError(status: nil, code: nil, message: "VITE_BACKEND_URL is not set."))
        #expect(bench.transport.requests.isEmpty && none.transport.requests.isEmpty)
    }

    /// uploadBlob body for bytes `[0,1,2,250,251,252,253,254,255]`, no
    /// encoding.
    @Test func anUploadIsBase64InAJSONBody() async throws {
        let bench = try Bench()
        bench.save()
        await bench.launch()
        let blob: JSONValue = ["blob": ["$type": "blob", "ref": ["$link": "bafkrei"], "mimeType": "application/octet-stream", "size": 9]]
        bench.transport.enqueue(.json(200, ["success": true, "data": blob]))
        #expect(try await bench.client.uploadBlob(Data([0, 1, 2, 250, 251, 252, 253, 254, 255]), encoding: nil) == blob)

        let request = try #require(bench.transport.requests.last)
        #expect(request.method == .POST && request.url.absoluteString == "https://bff.test/oauth/upload-blob")
        #expect(request.headers == ["Authorization": "Bearer abc", "Content-Type": "application/json"])
        #expect(request.bodyText == #"{"blob":"AAEC+vv8/f7/","encoding":"application/octet-stream"}"#)
        #expect(request.timeout == nil)

        // A named type is sent; "" is the default again (`opts.encoding || …`).
        bench.transport.enqueue(.json(200, ["success": true, "data": blob]))
        bench.transport.enqueue(.json(200, ["success": true]))
        _ = try await bench.client.agent.uploadBlob(Data([255, 216, 255]), encoding: "image/jpeg")
        #expect(bench.transport.requests.last?.bodyJSON == ["blob": "/9j/", "encoding": "image/jpeg"])
        // An answer with no `data` is `.null`, not a failure.
        #expect(try await bench.client.uploadBlob(Data(), encoding: "") == .null)
        #expect(bench.transport.requests.last?.bodyJSON == ["blob": "", "encoding": "application/octet-stream"])
    }

    // MARK: 03 §5.2, rows 1 to 9: the launch and the sign-in

    /// Row 1.
    @Test func withNoBackendNothingIsAsked() async throws {
        let bench = try Bench(backend: nil)
        bench.save()
        #expect(await bench.client.initialize() == InitializeResult(authenticated: false, session: nil))
        #expect(await bench.client.authError == "VITE_BACKEND_URL is not set.")
        // The callback is not read either, and nothing is restored.
        #expect(await bench.client.completeSignIn(callbackURL: try url("tracker://oauth/callback?session=new&did=did:plc:y")) == .signedOut)
        #expect(await bench.client.state() == ClientState(authError: "VITE_BACKEND_URL is not set."))
        #expect(bench.tokens.token(for: "did:plc:y") == nil)
        #expect(bench.tokens.activeDid() == Bench.did)
        #expect(await bench.client.revalidate() == AuthStatus())
        #expect(bench.transport.requests.isEmpty)
        #expect(await bench.finish().isEmpty)
    }

    /// Row 2, and 03 §5.16's reading of the callback.
    @Test func aSignInComesBackWithASession() async throws {
        for callback in ["tracker://oauth/callback?session=abc&did=did:plc:x", "tracker://oauth/callback?session=abc&did=did%3Aplc%3Ax"] {
            let bench = try Bench()
            bench.transport.enqueue(.json(200, Self.confirmed))
            let result = await bench.client.completeSignIn(callbackURL: try url(callback))
            #expect(result == InitializeResult(authenticated: true, session: Self.confirmedSession, offline: false))

            #expect(bench.tokens.token(for: "did:plc:x") == "abc" && bench.tokens.activeDid() == "did:plc:x")
            let session = BFFSessionInfo(did: "did:plc:x", sub: "did:plc:x", handle: "x.test", displayName: "X", avatar: "a")
            #expect(await bench.client.session == session)
            #expect(await bench.client.capabilities.spaces == true)
            #expect(await bench.client.authError == nil)
            #expect(await bench.client.state() == ClientState(token: "abc", did: "did:plc:x", session: session, spaces: true))
            // The profile cache: what a launch without the backend shows.
            let cached = try TrackerJSON.decode(Data(try #require(bench.kv.string(forKey: "tracker-backend-profile-did:plc:x")).utf8))
            #expect(cached == [
                "session": ["did": "did:plc:x", "sub": "did:plc:x", "handle": "x.test", "displayName": "X", "avatar": "a"],
                "capabilities": ["spaces": true],
            ])
            // One request: the session check, with the new token and the 8 s limit.
            #expect(bench.transport.requests == [
                HTTPRequest(method: .GET, url: try url("https://bff.test/oauth/session"), headers: ["Authorization": "Bearer abc"], timeout: 8),
            ])
            // The port has no nonce to keep.
            #expect(bench.kv.string(forKey: "tracker-backend-signin") == nil)
            #expect(await bench.finish().isEmpty)
        }
    }

    /// Row 3.
    @Test func aRefusedSignInWithNothingSavedIsSignedOut() async throws {
        let bench = try Bench()
        let result = await bench.client.completeSignIn(callbackURL: try url("tracker://oauth/callback?error=access_denied"))
        #expect(result == InitializeResult(authenticated: false))
        #expect(await bench.client.authError == "access_denied")
        #expect(bench.transport.requests.isEmpty)
        // The backend's own words, form encoded (callback.js#withError).
        let words = "tracker://oauth/callback?error=This+sign-in+link+has+expired+or+was+already+used.+Please+sign+in+again."
        _ = await bench.client.completeSignIn(callbackURL: try url(words))
        #expect(await bench.client.authError == "This sign-in link has expired or was already used. Please sign in again.")
        // An empty `error` is none. A return is a new page on the web, so
        // the last one's words are gone too.
        _ = await bench.client.completeSignIn(callbackURL: try url("tracker://oauth/callback?error="))
        #expect(await bench.client.authError == nil)
        #expect(bench.transport.requests.isEmpty && bench.tokens.activeDid() == nil)
        #expect(await bench.finish().isEmpty)
    }

    /// Row 4.
    @Test func aRefusedSignInOverAGoodSessionDropsTheError() async throws {
        let bench = try Bench()
        bench.save()
        bench.transport.enqueue(.json(200, Self.confirmed))
        let result = await bench.client.completeSignIn(callbackURL: try url("tracker://oauth/callback?error=access_denied"))
        #expect(result.authenticated && result.offline == false && result.session == Self.confirmedSession)
        #expect(await bench.client.authError == nil)
        #expect(bench.transport.requests.count == 1 && bench.transport.requests.first?.headers == ["Authorization": "Bearer abc"])
        #expect(await bench.finish().isEmpty)
    }

    /// A callback with only one of the two signs nobody in.
    @Test func aSessionIsTakenOnlyWithItsDID() async throws {
        let bench = try Bench()
        for callback in ["tracker://oauth/callback?session=abc", "tracker://oauth/callback?did=did:plc:x",
                         "tracker://oauth/callback?session=&did=did:plc:x", "tracker://oauth/callback?session=abc&did=",
                         "tracker://oauth/callback", "tracker://oauth/callback?signin=n1&x=1"] {
            #expect(await bench.client.completeSignIn(callbackURL: try url(callback)) == .signedOut, "\(callback)")
        }
        #expect(await bench.client.state() == ClientState())
        #expect(bench.tokens.activeDid() == nil && bench.tokens.token(for: "did:plc:x") == nil && bench.tokens.token(for: "") == nil)
        #expect(bench.transport.requests.isEmpty)
    }

    /// Row 5.
    @Test func knownOfflineLaunchesOnTheSavedSessionWithoutARequest() async throws {
        // The cache is this account's.
        let cached = try Bench()
        cached.save(profile: Self.cachedProfile)
        cached.knownOffline.set(true)
        let cachedSession = BFFSessionInfo(did: "did:plc:x", sub: "did:plc:x", handle: "cached.test")
        #expect(await cached.client.initialize() == InitializeResult(authenticated: true, session: cachedSession, offline: true))
        #expect(await cached.client.state() == ClientState(token: "abc", did: "did:plc:x", session: cachedSession, spaces: true, offline: true))
        #expect(cached.transport.requests.isEmpty)
        #expect(await cached.finish().isEmpty)

        // The cache names another account, there is none, or it is not an
        // object: the DID alone, and no spaces.
        let other = #"{"session":{"did":"did:plc:other","sub":"did:plc:other","handle":"other.test"},"capabilities":{"spaces":true}}"#
        for profile in [other, nil, "not json", "null", "[]", #"{"session":null}"#] {
            let bench = try Bench()
            bench.save(profile: profile)
            bench.knownOffline.set(true)
            let result = await bench.client.initialize()
            #expect(result == InitializeResult(authenticated: true, session: BFFSessionInfo(did: "did:plc:x", sub: "did:plc:x"), offline: true),
                    "\(profile ?? "nil")")
            // `cached?.capabilities || { spaces: false }`: the capabilities are read whoever the cached session is.
            #expect(await bench.client.capabilities.spaces == (profile == other), "\(profile ?? "nil")")
            #expect(bench.transport.requests.isEmpty)
        }
        // A cached session with no capabilities beside it.
        let bare = try Bench()
        bare.save(profile: #"{"session":{"did":"did:plc:x","sub":"did:plc:x","handle":"cached.test"}}"#)
        bare.knownOffline.set(true)
        #expect(await bare.client.initialize().session == cachedSession)
        #expect(await bare.client.capabilities.spaces == false)
    }

    /// Row 6.
    @Test func noAnswerLaunchesOnTheSavedSession() async throws {
        let transient: JSONValue = ["success": false, "error": "Session validation temporarily unavailable, please retry",
                                    "authenticated": false, "code": "VALIDATION_TRANSIENT_ERROR"]
        let answers: [HTTPResponse?] = [nil, .json(500, ["success": false, "error": "boom", "authenticated": false]), .json(503, transient),
                                        .empty(408), .json(429, ["error": "slow down"]), .text(502, "<html>Bad gateway</html>")]
        for answer in answers {
            let bench = try Bench()
            bench.save(profile: Self.cachedProfile)
            if let answer {
                bench.transport.enqueue(answer)
            } else {
                bench.transport.enqueue(throwing: URLError(.timedOut))
            }
            let result = await bench.client.initialize()
            let name = answer.map { "\($0.status)" } ?? "a request that fails"
            #expect(result == InitializeResult(authenticated: true, session: BFFSessionInfo(did: "did:plc:x", handle: "cached.test"), offline: true),
                    "\(name)")
            #expect(await bench.client.state() == ClientState(token: "abc", did: "did:plc:x",
                                                              session: BFFSessionInfo(did: "did:plc:x", handle: "cached.test"), spaces: true,
                                                              offline: true), "\(name)")
            // The token is kept, and the check was the one request.
            #expect(bench.tokens.token(for: "did:plc:x") == "abc" && bench.tokens.activeDid() == "did:plc:x", "\(name)")
            #expect(bench.transport.requests.count == 1 && bench.transport.requests.first?.timeout == 8, "\(name)")
            #expect(await bench.finish().isEmpty, "\(name)")
        }
    }

    /// Rows 7 and 8.
    @Test func aDefiniteNoEndsTheSessionAndKeepsTheDID() async throws {
        let answers: [HTTPResponse] = [
            .json(401, ["code": "FRONTEND_SESSION_INVALID", "authenticated": false]),   // row 7
            .json(200, ["authenticated": false]),                                        // row 8
            .json(401, ["success": false, "error": "Missing or invalid authorization header", "authenticated": false]),
            .text(401, "Unauthorized"), .json(400, ["error": "bad"]), .json(404, ["authenticated": true]), .json(200, [:]),
            .text(200, "<html></html>"), .empty(204),
        ]
        for answer in answers {
            let bench = try Bench()
            bench.save(profile: Self.cachedProfile)
            bench.transport.enqueue(answer)
            #expect(await bench.client.initialize() == InitializeResult(authenticated: false, session: nil), "\(answer.status)")
            // The token and the pointer are gone.
            #expect(bench.tokens.token(for: "did:plc:x") == nil && bench.tokens.activeDid() == nil, "\(answer.status)")
            // The DID and the profile cache stay: queued writes are kept by DID.
            #expect(await bench.client.userDid == "did:plc:x", "\(answer.status)")
            #expect(await bench.client.state() == ClientState(did: "did:plc:x"), "\(answer.status)")
            #expect(bench.kv.string(forKey: Bench.profileKey) == Self.cachedProfile, "\(answer.status)")
            // The next launch has nothing to restore.
            #expect(await bench.client.initialize() == .signedOut)
            #expect(bench.transport.requests.count == 1)
            #expect(await bench.finish().isEmpty)
        }
    }

    /// Row 9.
    @Test func aSessionWhoseGrantIsGoneAsksForSignInWithoutAStatus() async throws {
        let bench = try Bench()
        bench.save()
        let result = await bench.launch(["authenticated": true, "oauthSessionMissing": true, "user": ["did": "did:plc:x"]])
        #expect(result == InitializeResult(authenticated: true, session: BFFSessionInfo(did: "did:plc:x"), offline: false))
        #expect(await bench.client.needsSignIn == true)
        #expect(await bench.client.signInReason == .reauth)
        #expect(await bench.client.status() == AuthStatus(needsSignIn: true, signInReason: .reauth, session: BFFSessionInfo(did: "did:plc:x")))
        // No capabilities in the answer: none.
        #expect(await bench.client.state() == ClientState(token: "abc", did: "did:plc:x", session: BFFSessionInfo(did: "did:plc:x"),
                                                          needsSignIn: true, reason: .reauth))
        // Nothing yielded by initialize itself.
        #expect(await bench.finish().isEmpty)
    }

    // MARK: 03 §5.2, row 10: revalidate

    @Test func revalidateSaysWhyADeadSessionIsDead() async throws {
        let cases: [(HTTPResponse, SignInReason)] = [
            (.json(401, ["code": "OAUTH_SESSION_MISSING"]), .reauth),
            (.json(401, ["success": false, "error": "Missing or invalid authorization header", "authenticated": false]), .expired),
            (.json(401, Self.expired), .expired),
            (.json(400, ["error": "bad"]), .expired),
            (.json(200, ["authenticated": false]), .expired),
            (.text(200, "<html></html>"), .expired),
            (.json(403, ["code": "SESSION_EXPIRED"]), .expired),
        ]
        for (answer, reason) in cases {
            let bench = try Bench()
            bench.save(profile: Self.cachedProfile)
            await bench.launch(nil)
            bench.transport.enqueue(answer)
            let session = BFFSessionInfo(did: "did:plc:x", handle: "cached.test")
            let want = AuthStatus(offline: false, needsSignIn: true, signInReason: reason, session: session)
            #expect(await bench.client.revalidate() == want, "\(answer.status)")
            #expect(await bench.client.status() == want)
            // It never signs out: the token, the pointer and the session stay.
            #expect(await bench.client.sessionToken == "abc")
            #expect(bench.tokens.token(for: "did:plc:x") == "abc" && bench.tokens.activeDid() == "did:plc:x")
            #expect(bench.transport.requests.count == 2 && bench.transport.requests.last?.timeout == 8)
            // One yield.
            #expect(await bench.finish() == [want], "\(answer.status)")
        }
    }

    @Test func revalidateWithNoAnswerChangesNothing() async throws {
        let answers: [HTTPResponse?] = [.json(503, ["authenticated": false, "code": "VALIDATION_TRANSIENT_ERROR"]), nil, .empty(500), .empty(408),
                                        .empty(429)]
        for answer in answers {
            let bench = try Bench()
            bench.save(profile: Self.cachedProfile)
            await bench.launch(nil)
            let before = await bench.client.status()
            #expect(before == AuthStatus(offline: true, session: BFFSessionInfo(did: "did:plc:x", handle: "cached.test")))
            if let answer {
                bench.transport.enqueue(answer)
            } else {
                bench.transport.enqueue(throwing: URLError(.networkConnectionLost))
            }
            #expect(await bench.client.revalidate() == before)
            #expect(await bench.client.status() == before)
            #expect(bench.transport.requests.count == 2)
            // No yield.
            #expect(await bench.finish().isEmpty)
        }
    }

    @Test func revalidateAppliesAConfirmedSessionAndYieldsOnce() async throws {
        let bench = try Bench()
        bench.save(profile: Self.cachedProfile)
        await bench.launch(nil)
        bench.transport.enqueue(.json(200, Self.confirmed))
        let want = AuthStatus(offline: false, needsSignIn: false, signInReason: nil, session: Self.confirmedSession)
        #expect(await bench.client.revalidate() == want)
        #expect(await bench.client.state() == ClientState(token: "abc", did: "did:plc:x", session: Self.confirmedSession, spaces: true))
        // The profile cache now holds what the backend said.
        let cached = try TrackerJSON.decode(Data(try #require(bench.kv.string(forKey: Bench.profileKey)).utf8))
        #expect(cached.objectValue?["session"]?.objectValue?["handle"] == "x.test")
        #expect(await bench.finish() == [want])
    }

    @Test func twoRevalidatesAtOnceMakeOneRequest() async throws {
        let bench = try Bench()
        bench.save()
        await bench.launch(nil)
        bench.transport.enqueue(.json(200, Self.confirmed))
        let both = await bench.client.revalidateTwice()
        let want = AuthStatus(session: Self.confirmedSession)
        #expect(await both[0].value == want)
        #expect(await both[1].value == want)
        // The launch's check and one more.
        #expect(bench.transport.requests.count == 2 && bench.transport.unused == 0)
        // A later call is a new check.
        bench.transport.enqueue(.json(200, Self.confirmed))
        #expect(await bench.client.revalidate() == want)
        #expect(bench.transport.requests.count == 3)
        #expect(await bench.finish() == [want, want])
    }

    /// A call made while a check is held in flight shares it.
    @Test func aRevalidateInFlightIsShared() async throws {
        let bench = try Bench()
        bench.save()
        await bench.launch(nil)
        let gate = MockGate()
        bench.transport.enqueue(.json(401, ["code": "OAUTH_SESSION_MISSING"]), after: gate)
        let want = AuthStatus(needsSignIn: true, signInReason: .reauth, session: BFFSessionInfo(did: "did:plc:x"))
        do {
            let both = await bench.client.revalidateTwice()
            #expect(await bench.transport.waitForRequests(2))
            gate.open()
            #expect(await both[0].value == want)
            #expect(await both[1].value == want)
        }
        #expect(bench.transport.requests.count == 2)
        #expect(await bench.finish() == [want])
    }

    @Test func revalidateWithNoSessionAsksNothing() async throws {
        let bench = try Bench()
        #expect(await bench.client.revalidate() == AuthStatus())
        // After a dead session too: the token is gone.
        bench.save()
        await bench.launch(Self.expired, status: 401)
        #expect(await bench.client.revalidate() == AuthStatus())
        #expect(bench.transport.requests.count == 1)
        #expect(await bench.finish().isEmpty)
    }

    // MARK: 03 §5.2, rows 11 to 19: calls

    private static let list: QueryItems = [
        ("repo", .string("did:plc:alex")), ("collection", .string("to.atpota.tracker.entry")), ("limit", .int(100)), ("cursor", nil),
    ]

    /// Row 11.
    @Test func anExpiredSessionOnACallAsksForSignInOnce() async throws {
        let bench = try Bench()
        bench.save()
        await bench.launch()
        let body: JSONValue = ["success": false, "error": "Invalid or expired session", "code": "FRONTEND_SESSION_INVALID"]
        let want = XRPCError(status: 401, code: "FRONTEND_SESSION_INVALID", message: "Invalid or expired session")
        bench.transport.enqueue(.json(401, body))
        #expect(await thrown { try await bench.client.proxyCall(.GET, "com.atproto.repo.listRecords", params: Self.list) } == want)
        #expect(await bench.client.status() == AuthStatus(needsSignIn: true, signInReason: .expired, session: Self.confirmedSession))
        // The same failure again: thrown again, and no second yield.
        bench.transport.enqueue(.json(401, body))
        #expect(await thrown { try await bench.client.proxyCall(.POST, "com.atproto.repo.putRecord", body: ["repo": "did:plc:x"]) } == want)
        // The token is kept: the same account signing in again drains the queue.
        #expect(await bench.client.sessionToken == "abc")
        #expect(bench.tokens.token(for: "did:plc:x") == "abc")
        #expect(await bench.finish() == [AuthStatus(needsSignIn: true, signInReason: .expired, session: Self.confirmedSession)])
    }

    /// Row 12.
    @Test func aSpaceReadThatSaysNotAuthenticatedIsAnExpiredSession() async throws {
        let bench = try Bench()
        bench.save()
        await bench.launch()
        bench.transport.enqueue(.json(401, ["success": false, "authenticated": false]))
        let space = "at://did:plc:x/space/to.atpota.tracker.group/3kg"
        let error = await thrown { try await bench.client.readSpace(space: space, collections: ["to.atpota.tracker.entry"]) }
        #expect(error == XRPCError(status: 401, code: "FRONTEND_SESSION_INVALID", message: "Space read failed (401)"))
        #expect(await bench.client.status() == AuthStatus(needsSignIn: true, signInReason: .expired, session: Self.confirmedSession))

        let request = try #require(bench.transport.requests.last)
        #expect(request.method == .POST && request.url.absoluteString == "https://bff.test/spaces/read" && request.timeout == nil)
        #expect(request.headers == ["Authorization": "Bearer abc", "Content-Type": "application/json"])
        #expect(request.bodyJSON == ["space": .string(space), "collections": ["to.atpota.tracker.entry"]])
        #expect(await bench.finish().count == 1)
    }

    /// Row 13.
    @Test func a401AboutOneCallLeavesTheSessionAlone() async throws {
        let bench = try Bench()
        bench.save()
        await bench.launch()
        let answers: [(JSONValue, XRPCError)] = [
            (["code": "SESSION_EXPIRED"], XRPCError(status: 401, code: "SESSION_EXPIRED", message: "Proxy call failed (401)")),
            (["success": false, "error": "Missing or invalid authorization header"],
             XRPCError(status: 401, code: nil, message: "Missing or invalid authorization header")),
            (["authenticated": 0], XRPCError(status: 401, code: nil, message: "Proxy call failed (401)")),
        ]
        for (body, want) in answers {
            bench.transport.enqueue(.json(401, body))
            #expect(await thrown { try await bench.client.proxyCall(.GET, "com.atproto.repo.listRecords", params: Self.list) } == want)
            #expect(await bench.client.status() == AuthStatus(session: Self.confirmedSession))
        }
        // A session code on another status is that call's own too.
        bench.transport.enqueue(.json(403, ["code": "FRONTEND_SESSION_INVALID", "authenticated": false]))
        #expect(await thrown { try await bench.client.proxyCall(.GET, "m") }?.code == "FRONTEND_SESSION_INVALID")
        #expect(await !bench.client.needsSignIn)
        #expect(await bench.finish().isEmpty)
    }

    /// Row 14.
    @Test func aCallThatWorksClearsReauthAndLeavesExpired() async throws {
        let listed: JSONValue = ["records": [], "cursor": "c1"]
        // While `.reauth`: the PDS grant came back.
        let reauth = try Bench()
        reauth.save()
        await reauth.launch(Self.grantGone)
        #expect(await reauth.client.signInReason == .reauth)
        reauth.transport.enqueue(.json(200, ["success": true, "data": listed]))
        #expect(try await reauth.client.proxyCall(.GET, "com.atproto.repo.listRecords", params: Self.list) == listed)
        #expect(await reauth.client.status() == AuthStatus(session: BFFSessionInfo(did: "did:plc:x")))
        #expect(await reauth.finish() == [AuthStatus(session: BFFSessionInfo(did: "did:plc:x"))])

        // While `.expired`: an expired token cannot succeed, so nothing clears.
        let expired = try Bench()
        expired.save()
        await expired.launch()
        expired.transport.enqueue(.json(401, Self.expired))
        _ = await thrown { try await expired.client.proxyCall(.GET, "m") }
        expired.transport.enqueue(.json(200, ["success": true, "data": listed]))
        #expect(try await expired.client.proxyCall(.GET, "m") == listed)
        #expect(await expired.client.status() == AuthStatus(needsSignIn: true, signInReason: .expired, session: Self.confirmedSession))
        #expect(await expired.finish().count == 1)
    }

    /// Row 15.
    @Test func aCallThatWorksWhileOfflineAsksAboutTheSessionAgain() async throws {
        let bench = try Bench()
        bench.save(profile: Self.cachedProfile)
        await bench.launch(nil)
        #expect(await bench.client.offline)
        let gate = MockGate()
        bench.transport.enqueue(.json(200, ["success": true, "data": ["uri": "at://did:plc:x/a.b/c"]]))
        bench.transport.enqueue(.json(200, Self.confirmed), after: gate)
        // The call answers without waiting for the check.
        #expect(try await bench.client.proxyCall(.POST, "com.atproto.repo.putRecord", body: ["repo": "did:plc:x"]) == ["uri": "at://did:plc:x/a.b/c"])
        #expect(await bench.transport.waitForRequests(3))
        #expect(bench.transport.requests.map(\.url.path) == ["/oauth/session", "/oauth/proxy", "/oauth/session"])
        #expect(bench.transport.requests.map(\.timeout) == [8, nil, 8])
        #expect(await bench.client.offline)
        // Joining the check: if it has ended already, the join is a second
        // check, which gets no answer here and changes nothing.
        bench.transport.setHandler { _ in throw URLError(.timedOut) }
        gate.open()
        let want = AuthStatus(session: Self.confirmedSession)
        #expect(await bench.client.revalidate() == want)
        #expect(await !bench.client.offline)
        #expect(await bench.finish() == [want])
    }

    /// Rows 16 to 18, and the rest of what a call can fail with.
    @Test func aFailedCallKeepsItsStatusItsCodeAndItsWords() async throws {
        let bench = try Bench()
        bench.save()
        await bench.launch()
        func failure(_ answer: HTTPResponse) async -> XRPCError? {
            bench.transport.enqueue(answer)
            return await thrown { try await bench.client.proxyCall(.GET, "com.atproto.repo.getRecord", params: [("rkey", .string("self"))]) }
        }
        // Row 16.
        let missing = await failure(.json(400, [
            "success": false, "error": "Could not locate record: at://did:plc:x/to.atpota.tracker.profile/self", "code": "RecordNotFound",
        ]))
        #expect(missing?.isRecordNotFound == true && missing?.status == 400 && missing?.code == "RecordNotFound")
        #expect(isRecordNotFound(try #require(missing)))
        // Row 17: a gateway's page reads as an answer with no keys.
        #expect(await failure(.text(502, "<html><body>502 Bad Gateway</body></html>"))
            == XRPCError(status: 502, code: nil, message: "Proxy call failed (502)"))
        // Row 18.
        #expect(await failure(.json(200, ["success": false, "error": "x"])) == XRPCError(status: 200, code: nil, message: "x"))
        #expect(await failure(.json(200, ["success": false])) == XRPCError(status: 200, code: nil, message: "Proxy call failed (200)"))
        // The store's list (03 §5.3): each as it was sent.
        #expect(await failure(.json(503, ["success": false, "error": "later", "code": "VALIDATION_TRANSIENT_ERROR"]))
            == XRPCError(status: 503, code: "VALIDATION_TRANSIENT_ERROR", message: "later"))
        #expect(await failure(.json(400, ["success": false, "error": "", "code": "InvalidRequest"]))
            == XRPCError(status: 400, code: "InvalidRequest", message: "Proxy call failed (400)"))
        #expect(await failure(.json(500, ["success": false, "error": "Unknown XRPC method: x.y"]))
            == XRPCError(status: 500, code: nil, message: "Unknown XRPC method: x.y"))
        #expect(await failure(.empty(429)) == XRPCError(status: 429, code: nil, message: "Proxy call failed (429)"))
        // A request with no answer: no status and no code.
        bench.transport.enqueue(throwing: URLError(.notConnectedToInternet))
        let offline = await thrown { try await bench.client.proxyCall(.GET, "m") }
        #expect(offline?.status == nil && offline?.code == nil && offline?.message.isEmpty == false && offline?.isRecordNotFound == false)
        // None of them touched the session.
        #expect(await bench.client.state() == ClientState(token: "abc", did: "did:plc:x", session: Self.confirmedSession, spaces: true))
        #expect(await bench.finish().isEmpty)
    }

    /// Row 19, and the upload's deliberate difference (03 §2.3).
    @Test func aCallWithNoSessionThrowsBeforeAnythingIsSent() async throws {
        let bench = try Bench()
        #expect(await thrown { try await bench.client.proxyCall(.GET, "com.atproto.repo.listRecords", params: Self.list) } == .notAuthenticated)
        #expect(await thrown { try await bench.client.proxyCall(.POST, "com.atproto.repo.putRecord", body: [:]) } == .notAuthenticated)
        #expect(await thrown { try await bench.client.proxyCallData(.GET, "m") } == .notAuthenticated)
        #expect(await thrown { try await bench.client.readSpace(space: "at://did:plc:x/space/a.b/c", collections: ["a.b"]) } == .notAuthenticated)
        // The web sends `Bearer null` here; the port does not send.
        #expect(await thrown { try await bench.client.uploadBlob(Data([1]), encoding: "image/png") } == .notAuthenticated)
        #expect(await thrown { try await bench.client.agent.getRecord(repo: "did:plc:x", collection: "a.b", rkey: "c") } == .notAuthenticated)
        // After a dead session too.
        bench.save()
        await bench.launch(Self.expired, status: 401)
        #expect(await thrown { try await bench.client.proxyCall(.GET, "m") } == .notAuthenticated)
        #expect(bench.transport.requests.count == 1)
        #expect(await bench.finish().isEmpty)
    }

    // MARK: 03 §5.2, rows 20 and 21

    /// Row 20.
    @Test func signingOutRevokesAndForgets() async throws {
        for answer in [HTTPResponse.json(200, ["success": true, "message": "Logged out successfully"]), nil, .text(500, "<html></html>")] {
            let bench = try Bench()
            bench.save(profile: Self.cachedProfile)
            // A second account's token is not this sign-out's to remove.
            bench.tokens.setToken("def", for: "did:plc:other")
            bench.tokens.setToken("abc", for: "did:plc:x")
            await bench.launch(Self.grantGone)
            #expect(await bench.client.needsSignIn)
            if let answer {
                bench.transport.enqueue(answer)
            } else {
                bench.transport.enqueue(throwing: URLError(.notConnectedToInternet))
            }
            await bench.client.signOut()

            // One POST with the bearer.
            #expect(bench.transport.requests.count == 2)
            #expect(bench.transport.requests.last
                == HTTPRequest(method: .POST, url: try url("https://bff.test/oauth/logout"), headers: ["Authorization": "Bearer abc"]))
            // The token, the pointer and the profile cache are gone.
            #expect(bench.tokens.token(for: "did:plc:x") == nil && bench.tokens.activeDid() == nil)
            #expect(bench.kv.string(forKey: Bench.profileKey) == nil)
            #expect(bench.tokens.token(for: "did:plc:other") == "def")
            #expect(await bench.client.capabilities == BFFCapabilities(spaces: false))
            #expect(await bench.client.state() == ClientState())
            // Signed out again: nothing to revoke, and still a yield.
            await bench.client.signOut()
            #expect(bench.transport.requests.count == 2)
            #expect(await bench.finish() == [AuthStatus(), AuthStatus()])
        }
    }

    /// Row 21.
    @Test func theAuthorizationAddressIsAskedForAsJSON() async throws {
        let bench = try Bench()
        let authURL = "https://pds.example/oauth/authorize?client_id=https%3A%2F%2Fbff.test%2Fclient-metadata.json&request_uri=urn%3Aietf%3Aparams%3Aoauth%3Arequest_uri%3Areq-1"
        bench.transport.enqueue(.json(200, [
            "success": true, "authUrl": .string(authURL), "handle": "alice.bsky.social", "message": "Visit the authUrl to complete authentication",
        ]))
        #expect(try await bench.client.resolveAuthURL(handle: "alice.bsky.social").absoluteString == authURL)
        #expect(bench.transport.requests == [
            HTTPRequest(method: .GET,
                        url: try url("https://bff.test/oauth/login?handle=alice.bsky.social&redirect_uri=tracker%3A%2F%2Foauth%2Fcallback"),
                        headers: ["Accept": "application/json"]),
        ])

        // The callback is not one the backend allows.
        bench.transport.enqueue(.json(400, ["success": false, "error": "Invalid redirect_uri. Must be an allowed frontend URL."]))
        #expect(await thrown { try await bench.client.resolveAuthURL(handle: "alice.bsky.social") }
            == XRPCError(status: 400, code: nil, message: "Invalid redirect_uri. Must be an allowed frontend URL."))
        // A handle that does not resolve, in the backend's words.
        bench.transport.enqueue(.json(500, ["success": false, "error": "Failed to initiate OAuth flow: Failed to resolve identity: nope.test"]))
        #expect(await thrown { try await bench.client.resolveAuthURL(handle: "nope.test") }
            == XRPCError(status: 500, code: nil, message: "Failed to initiate OAuth flow: Failed to resolve identity: nope.test"))
        // The backend is down: a page, no answer at all, or an answer that names no address.
        bench.transport.enqueue(.text(502, "<html></html>"))
        #expect(await thrown { try await bench.client.resolveAuthURL(handle: "a.test") }
            == XRPCError(status: 502, code: nil, message: "Sign-in could not be started (502)"))
        bench.transport.enqueue(throwing: URLError(.cannotFindHost))
        #expect(await thrown { try await bench.client.resolveAuthURL(handle: "a.test") }?.status == nil)
        for odd in [JSONValue.object(["success": true]), ["success": true, "authUrl": ""], ["success": true, "authUrl": 7], ["success": false]] {
            bench.transport.enqueue(.json(200, odd))
            #expect(await thrown { try await bench.client.resolveAuthURL(handle: "a.test") }
                == XRPCError(status: 200, code: nil, message: "Sign-in could not be started (200)"))
        }
        // A 401 here is about no session: nothing is asked of the person.
        bench.transport.enqueue(.json(401, ["code": "FRONTEND_SESSION_INVALID", "authenticated": false]))
        #expect(await thrown { try await bench.client.resolveAuthURL(handle: "a.test") }?.code == "FRONTEND_SESSION_INVALID")
        #expect(await bench.client.state() == ClientState())
        // No request carries a token, a timeout or anything saved.
        #expect(bench.transport.requests.allSatisfy { $0.headers == ["Accept": "application/json"] && $0.timeout == nil && $0.body == nil })
        #expect(bench.tokens.activeDid() == nil)
        #expect(await bench.finish().isEmpty)
    }

    // MARK: 03 §5.16, the design check: only the callback carries a session

    /// A link carrying someone's session, whatever hands it to the client,
    /// writes no token and asks the backend nothing.
    @Test func anAddressThatIsNotTheCallbackHasNothingReadOffIt() async throws {
        let bench = try Bench()
        let strangers = [
            "https://app.example/profile/did:plc:mira?session=abc&did=did:plc:x",          // a universal link
            "https://bff.test/oauth/callback?session=abc&did=did:plc:x",                    // the backend's own callback
            "other://oauth/callback?session=abc&did=did:plc:x",                             // another app's scheme
            "tracker://oauth/other?session=abc&did=did:plc:x",
            "tracker://evil/callback?session=abc&did=did:plc:x",
            "tracker://oauth/callback/more?session=abc&did=did:plc:x",
            "tracker://oauth/callbac?session=abc&did=did:plc:x",
            "tracker:oauth/callback?session=abc&did=did:plc:x",
            "to.atpota.tracker://oauth/callback?session=abc&did=did:plc:x",                 // not the one this client was given
            "https://app.example/?error=access_denied",                                      // the web reads this one; the port does not
        ]
        for stranger in strangers {
            #expect(await bench.client.completeSignIn(callbackURL: try url(stranger)) == .signedOut, "\(stranger)")
            #expect(await bench.client.state() == ClientState(), "\(stranger)")
        }
        #expect(bench.tokens.activeDid() == nil && bench.tokens.token(for: "did:plc:x") == nil)
        #expect(bench.transport.requests.isEmpty)

        // Signed in already: the saved session stands, on its own token.
        bench.save(token: "MINE", did: "did:plc:me")
        bench.transport.enqueue(.json(200, ["authenticated": true, "user": ["did": "did:plc:me", "handle": "me.test"]]))
        let result = await bench.client.completeSignIn(callbackURL: try url("https://app.example/profile/did:plc:mira?session=EVIL&did=did:plc:evil"))
        #expect(result.authenticated && result.session?.did == "did:plc:me")
        #expect(bench.transport.requests.count == 1 && bench.transport.requests.first?.headers == ["Authorization": "Bearer MINE"])
        #expect(bench.tokens.activeDid() == "did:plc:me" && bench.tokens.token(for: "did:plc:evil") == nil)

        // The callback itself, however its scheme and host are cased, and with a fragment.
        for own in ["TRACKER://OAuth/callback?session=abc&did=did:plc:x", "tracker://oauth/callback?session=abc&did=did:plc:x#top"] {
            let fresh = try Bench()
            fresh.transport.enqueue(.json(200, Self.confirmed))
            #expect(await fresh.client.completeSignIn(callbackURL: try url(own)).authenticated, "\(own)")
            #expect(fresh.tokens.token(for: "did:plc:x") == "abc", "\(own)")
        }
        #expect(await bench.finish().isEmpty)
    }

    /// The launch reads no address at all: the stripped link of
    /// `CallbackQueryTests` reaches the router, and the client is asked
    /// only to restore what it saved.
    @Test func aLaunchRestoresOnlyWhatWasSaved() async throws {
        let bench = try Bench()
        #expect(await bench.client.initialize() == .signedOut)
        #expect(bench.tokens.activeDid() == nil && bench.transport.requests.isEmpty)
        // A pointer with no token, and a token that is empty: nothing to restore.
        bench.tokens.setToken("", for: "did:plc:x")
        #expect(await bench.client.initialize() == .signedOut)
        #expect(bench.transport.requests.isEmpty)
        // Launched twice on a good session: the second asks again with the token it holds.
        bench.save()
        await bench.launch()
        bench.tokens.setToken("zzz", for: "did:plc:x")
        #expect(await bench.launch().authenticated)
        #expect(bench.transport.requests.map { $0.headers["Authorization"] } == ["Bearer abc", "Bearer abc"])
        #expect(await bench.finish().isEmpty)
    }

    // MARK: An answer about a token the client no longer holds

    /// The web's client lives for one page, and a sign-in is a page load.
    /// This one lives through a sign-out and the next sign-in, so an answer
    /// that comes back late must not be read as being about the session
    /// the client has now.
    @Test func aSessionCheckThatOutlivesItsSessionChangesNothing() async throws {
        let bench = try Bench()
        bench.save(token: "old")
        await bench.launch(nil)
        let gate = MockGate()
        bench.transport.enqueue(.json(401, Self.expired), after: gate)
        do {
            let check = Task { [client = bench.client] in await client.revalidate() }
            #expect(await bench.transport.waitForRequests(2))
            // Signed out while the check is in flight.
            bench.transport.enqueue(.json(200, ["success": true]))
            await bench.client.signOut()
            gate.open()
            #expect(await check.value == AuthStatus())
        }
        #expect(await bench.client.state() == ClientState())
        #expect(bench.transport.requests.map(\.url.path) == ["/oauth/session", "/oauth/session", "/oauth/logout"])
        // The sign-out's yield and no other.
        #expect(await bench.finish() == [AuthStatus()])
    }

    @Test func aSlowAnswerAboutTheOldTokenDoesNotEndTheNewSession() async throws {
        let bench = try Bench()
        bench.save(token: "old")
        await bench.launch(nil)
        let gate = MockGate()
        // The old token's check says it is dead, late.
        bench.transport.enqueue(.json(401, Self.expired), after: gate)
        // An old call of the store's says the same, late.
        bench.transport.enqueue(.json(401, Self.expired), after: gate)
        do {
            let check = Task { [client = bench.client] in await client.revalidate() }
            #expect(await bench.transport.waitForRequests(2))
            let call = Task { [client = bench.client] in try await client.proxyCall(.GET, "m") }
            #expect(await bench.transport.waitForRequests(3))
            // The same account signs in again meanwhile.
            bench.transport.enqueue(.json(200, Self.confirmed))
            let result = await bench.client.completeSignIn(callbackURL: try url("tracker://oauth/callback?session=new&did=did:plc:x"))
            #expect(result == InitializeResult(authenticated: true, session: Self.confirmedSession, offline: false))
            gate.open()
            #expect(await check.value == AuthStatus(session: Self.confirmedSession))
            // The call still fails as it failed: the store keeps its write.
            await #expect(throws: XRPCError(status: 401, code: "FRONTEND_SESSION_INVALID", message: "Invalid or expired session")) {
                try await call.value
            }
        }
        #expect(await bench.client.state() == ClientState(token: "new", did: "did:plc:x", session: Self.confirmedSession, spaces: true))
        #expect(bench.transport.requests.map { $0.headers["Authorization"] } == ["Bearer old", "Bearer old", "Bearer old", "Bearer new"])
        #expect(await bench.finish().isEmpty)
    }

    @Test func aLaunchWhoseSessionWasSignedOutMeanwhileIsSignedOut() async throws {
        for late in [HTTPResponse.json(200, Self.confirmed), nil, .json(401, Self.expired), .empty(503)] {
            let bench = try Bench()
            bench.save(profile: Self.cachedProfile)
            let gate = MockGate()
            if let late {
                bench.transport.enqueue(late, after: gate)
            } else {
                bench.transport.enqueue(throwing: URLError(.timedOut), after: gate)
            }
            do {
                let launch = Task { [client = bench.client] in await client.initialize() }
                #expect(await bench.transport.waitForRequests(1))
                bench.transport.enqueue(.json(200, ["success": true]))
                await bench.client.signOut()
                gate.open()
                #expect(await launch.value == .signedOut)
            }
            #expect(await bench.client.state() == ClientState())
            #expect(bench.kv.string(forKey: Bench.profileKey) == nil && bench.tokens.activeDid() == nil)
            #expect(await bench.finish() == [AuthStatus()])
        }
    }

    /// A launch whose token was replaced while it asked answers what the
    /// client stands at, and touches nothing.
    @Test func aLaunchWhoseTokenWasReplacedAnswersTheNewStanding() async throws {
        let bench = try Bench()
        bench.save(token: "old")
        let gate = MockGate()
        bench.transport.enqueue(.json(401, Self.expired), after: gate)
        do {
            let launch = Task { [client = bench.client] in await client.initialize() }
            #expect(await bench.transport.waitForRequests(1))
            bench.transport.enqueue(.json(200, Self.confirmed))
            _ = await bench.client.completeSignIn(callbackURL: try url("tracker://oauth/callback?session=new&did=did:plc:x"))
            gate.open()
            #expect(await launch.value == InitializeResult(authenticated: true, session: Self.confirmedSession, offline: false))
        }
        #expect(await bench.client.sessionToken == "new")
        #expect(bench.tokens.token(for: "did:plc:x") == "new" && bench.tokens.activeDid() == "did:plc:x")
        #expect(await bench.finish().isEmpty)
    }

    // MARK: A sign-in's return and a sign-out start from a new page

    /// On the web a sign-in comes back to a page load: a new client, which
    /// holds nothing but what the browser saved. So the flags of the
    /// session that ended do not stay on the one that begins, even when
    /// the backend cannot be asked about it.
    @Test func aSignInComesBackToWhatANewPageHolds() async throws {
        let transient: HTTPResponse = .json(503, ["success": false, "error": "Session validation temporarily unavailable, please retry",
                                                  "authenticated": false, "code": "VALIDATION_TRANSIENT_ERROR"])
        for late in [nil, transient] {
            let bench = try Bench()
            bench.save()
            await bench.launch()
            // The session ends on a call.
            bench.transport.enqueue(.json(401, Self.expired))
            _ = await thrown { try await bench.client.proxyCall(.GET, "m") }
            let ended = AuthStatus(needsSignIn: true, signInReason: .expired, session: Self.confirmedSession)
            #expect(await bench.client.status() == ended)
            // Sign in again, and the check of the new token gets no answer.
            if let late { bench.transport.enqueue(late) } else { bench.transport.enqueue(throwing: URLError(.timedOut)) }
            let result = await bench.client.completeSignIn(callbackURL: try url("tracker://oauth/callback?session=fresh&did=did:plc:x"))
            let name = late.map { "\($0.status)" } ?? "no answer"
            // Offline on the new token, with the profile the launch cached, and nothing asked of the person.
            #expect(result == InitializeResult(authenticated: true, session: Self.confirmedSession, offline: true), "\(name)")
            #expect(await bench.client.state()
                == ClientState(token: "fresh", did: "did:plc:x", session: Self.confirmedSession, spaces: true, offline: true), "\(name)")
            // The sign-in yields nothing: the 401's status is the one there was.
            #expect(await bench.finish() == [ended], "\(name)")
        }

        // Another account signs in and the backend does not know its token:
        // signed out, with nothing of the first account's session left.
        let other = try Bench()
        other.save()
        await other.launch(Self.grantGone)
        #expect(await other.client.signInReason == .reauth)
        other.transport.enqueue(.json(401, Self.expired))
        #expect(await other.client.completeSignIn(callbackURL: try url("tracker://oauth/callback?session=fresh&did=did:plc:y")) == .signedOut)
        #expect(await other.client.state() == ClientState(did: "did:plc:y"))
        #expect(other.tokens.token(for: "did:plc:y") == nil && other.tokens.token(for: "did:plc:x") == "abc")

        // A return with nothing on it restores the saved session afresh.
        let again = try Bench()
        again.save()
        await again.launch(nil)
        again.transport.enqueue(.json(401, ["code": "OAUTH_SESSION_MISSING"]))
        #expect(await again.client.revalidate().signInReason == .reauth)
        again.transport.enqueue(throwing: URLError(.notConnectedToInternet))
        #expect(await again.client.completeSignIn(callbackURL: try url("tracker://oauth/callback?error=access_denied"))
            == InitializeResult(authenticated: true, session: BFFSessionInfo(did: "did:plc:x"), offline: true))
        #expect(await again.client.state()
            == ClientState(token: "abc", did: "did:plc:x", session: BFFSessionInfo(did: "did:plc:x"), authError: "access_denied", offline: true))
        #expect(again.transport.requests.map { $0.headers["Authorization"] } == ["Bearer abc", "Bearer abc", "Bearer abc"])
    }

    /// The web reloads to `/` after a sign-out, so words an earlier sign-in
    /// left are gone with everything else.
    @Test func aSignOutLeavesWhatANewPageHolds() async throws {
        let bench = try Bench()
        bench.save()
        // Refused over a session the backend could not confirm: the words stay.
        bench.transport.enqueue(throwing: URLError(.notConnectedToInternet))
        _ = await bench.client.completeSignIn(callbackURL: try url("tracker://oauth/callback?error=access_denied"))
        #expect(await bench.client.authError == "access_denied")
        #expect(await bench.client.offline)
        bench.transport.enqueue(.json(200, ["success": true]))
        await bench.client.signOut()
        #expect(await bench.client.state() == ClientState())
        #expect(await bench.finish() == [AuthStatus()])
    }

    /// The sign-out forgets the session before it asks the backend to, so
    /// a sign-in that ends while the logout request is still out is left
    /// as it is.
    @Test func aSlowLogoutLeavesTheNextSignInAlone() async throws {
        let bench = try Bench()
        bench.save(token: "old", did: "did:plc:old")
        bench.transport.enqueue(.json(200, ["authenticated": true, "user": ["did": "did:plc:old"]]))
        #expect(await bench.client.initialize().authenticated)
        let gate = MockGate()
        bench.transport.enqueue(.json(200, ["success": true]), after: gate)
        do {
            let out = Task { [client = bench.client] in await client.signOut() }
            #expect(await bench.transport.waitForRequests(2))
            // Signed out here while the request is still out.
            #expect(await bench.client.state() == ClientState())
            #expect(bench.tokens.activeDid() == nil && bench.tokens.token(for: "did:plc:old") == nil)
            // Another account signs in meanwhile.
            bench.transport.enqueue(.json(200, ["authenticated": true, "user": ["did": "did:plc:new"]]))
            let result = await bench.client.completeSignIn(callbackURL: try url("tracker://oauth/callback?session=NEW&did=did:plc:new"))
            #expect(result == InitializeResult(authenticated: true, session: BFFSessionInfo(did: "did:plc:new"), offline: false))
            gate.open()
            await out.value
        }
        #expect(await bench.client.state() == ClientState(token: "NEW", did: "did:plc:new", session: BFFSessionInfo(did: "did:plc:new")))
        #expect(bench.tokens.activeDid() == "did:plc:new" && bench.tokens.token(for: "did:plc:new") == "NEW")
        #expect(bench.kv.string(forKey: "tracker-backend-profile-did:plc:new") != nil)
        // The logout carried the old token.
        #expect(bench.transport.requests.map { $0.headers["Authorization"] } == ["Bearer old", "Bearer old", "Bearer NEW"])
        #expect(await bench.finish() == [AuthStatus()])
    }

    /// A check in flight is shared only by calls about the token it was
    /// sent with. Here the token changes at a launch (the old one dies,
    /// another is saved), which starts no page of its own.
    @Test func aCheckInFlightIsSharedOnlyAboutItsOwnToken() async throws {
        let bench = try Bench()
        bench.save(token: "old")
        await bench.launch(nil)
        let gate = MockGate()
        bench.transport.enqueue(.json(200, Self.confirmed), after: gate)
        do {
            let check = Task { [client = bench.client] in await client.revalidate() }
            #expect(await bench.transport.waitForRequests(2))
            bench.transport.enqueue(.json(401, Self.expired))
            #expect(await bench.client.initialize() == .signedOut)
            bench.tokens.setToken("new", for: "did:plc:x")
            bench.transport.enqueue(throwing: URLError(.timedOut))
            #expect(await bench.client.initialize().offline == true)
            // The new token's check is a request of its own.
            bench.transport.enqueue(.json(401, ["code": "OAUTH_SESSION_MISSING"]))
            let fresh = Task { [client = bench.client] in await client.revalidate() }
            #expect(await bench.transport.waitForRequests(5, within: 10))
            gate.open()
            let want = AuthStatus(needsSignIn: true, signInReason: .reauth, session: BFFSessionInfo(did: "did:plc:x"))
            #expect(await fresh.value == want)
            // The old check's answer is about a token the client no longer holds.
            #expect(await check.value == want)
        }
        #expect(bench.transport.requests.map { $0.headers["Authorization"] } == ["Bearer old", "Bearer old", "Bearer old", "Bearer new", "Bearer new"])
        #expect(bench.transport.unused == 0)
        #expect(await bench.finish() == [AuthStatus(needsSignIn: true, signInReason: .reauth, session: BFFSessionInfo(did: "did:plc:x"))])
    }

    // MARK: A request with no answer

    /// Fixed words, whatever the platform and the device's language: the
    /// sign-in screen words a failure from them (`AuthWords`), and the
    /// system's own description of an error differs between the two.
    @Test func aRequestWithNoAnswerIsWordedTheSameEverywhere() async throws {
        let bench = try Bench()
        bench.save()
        await bench.launch()
        let cases: [(any Error, String)] = [
            (URLError(.timedOut), "The request timed out"),
            (URLError(.notConnectedToInternet), "fetch failed"),
            (URLError(.networkConnectionLost), "fetch failed"),
            (URLError(.cannotFindHost), "fetch failed"),
            (URLError(.cancelled), "fetch failed"),
            (CancellationError(), "fetch failed"),
            (Other(), "fetch failed"),
        ]
        for (error, words) in cases {
            let want = XRPCError(status: nil, code: nil, message: words)
            bench.transport.enqueue(throwing: error)
            #expect(await thrown { try await bench.client.proxyCall(.GET, "m") } == want, "\(error)")
            bench.transport.enqueue(throwing: error)
            #expect(await thrown { try await bench.client.resolveAuthURL(handle: "a.test") } == want, "\(error)")
            bench.transport.enqueue(throwing: error)
            #expect(await thrown { try await bench.client.readSpace(space: "at://did:plc:x/space/a.b/c", collections: ["a.b"]) } == want, "\(error)")
            bench.transport.enqueue(throwing: error)
            #expect(await thrown { try await bench.client.uploadBlob(Data([1]), encoding: nil) } == want, "\(error)")
            // The sign-in screen says the host is not answering.
            #expect(AuthWords.signInErrorWords(words) == AuthWords.SignInWords.unavailable, "\(words)")
        }
        #expect(await bench.client.state() == ClientState(token: "abc", did: "did:plc:x", session: Self.confirmedSession, spaces: true))
        #expect(await bench.finish().isEmpty)
    }

    // MARK: The stream

    @Test func theStatusStreamEndsWhenTheClientIsGone() async throws {
        let bench = try Bench()
        bench.save()
        await bench.launch()
        bench.transport.enqueue(.json(401, Self.expired))
        _ = await thrown { try await bench.client.proxyCall(.GET, "m") }
        bench.transport.enqueue(.json(200, ["success": true]))
        await bench.client.signOut()
        // `finish()` lets go of the client, and returns only because the
        // stream then ends.
        let all = await bench.finish()
        #expect(all == [AuthStatus(needsSignIn: true, signInReason: .expired, session: Self.confirmedSession), AuthStatus()])
    }
}
