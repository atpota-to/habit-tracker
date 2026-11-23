import Foundation
import Testing
import TrackerKit
#if canImport(FoundationNetworking)
import FoundationNetworking
#endif

/// What the backend client is built from (unit 3a's first half): the rest
/// of the error file, `AppConfig`, the HTTP values and `URLSessionTransport`,
/// the session token store, the client's public models, and the test
/// double `MockTransport` itself. The client's own cases (03 §5.2) are in
/// `BFFClientTests.swift`; the session answer's reading is in
/// `BFFClientTests+SessionResponse.swift`.
///
/// No test here reaches the network: `URLSessionTransport` is run against
/// `StubURLProtocol`, which answers inside the process. The tests that
/// wait carry a time limit only so that a broken wait fails and does not
/// hang; none asserts that something was quick, because a whole run keeps
/// every core busy for seconds at a time.
extension BFFClientTests {
    // MARK: PostgRESTError, WebAuthError, ReadErrorHandler

    @Test func anAppViewErrorKeepsWhatPostgRESTSaid() {
        let none = PostgRESTError(code: "PGRST116", message: "JSON object requested, multiple (or no) rows returned")
        #expect(none.code == "PGRST116" && none.details == nil && none.hint == nil)
        let full = PostgRESTError(code: "42P01", message: "relation does not exist", details: "d", hint: "h")
        #expect(full.details == "d" && full.hint == "h")
        // A reply with no code: a body that is not JSON, a request that got no answer.
        let bare = PostgRESTError(code: "", message: "TypeError: fetch failed")
        #expect(bare.code.isEmpty && bare != none)
        #expect(Set([none, none, full, bare]).count == 3)
        #expect(throws: full) { throw full }
    }

    @Test func aWebSignInEndsCancelledOrFailed() {
        #expect(WebAuthError.cancelled == .cancelled)
        #expect(WebAuthError.failed("no window") == .failed("no window"))
        #expect(WebAuthError.failed("a") != .failed("b") && WebAuthError.failed("") != .cancelled)
        #expect(Set<WebAuthError>([.cancelled, .cancelled, .failed("a"), .failed("a"), .failed("b")]).count == 3)
        #expect(throws: WebAuthError.cancelled) { throw WebAuthError.cancelled }
    }

    @Test func aReadsOnErrorIsASendableClosureOverAnyError() async {
        let seen = MockGate()
        let onError: ReadErrorHandler = { error in
            if error is XRPCError { seen.open() }
        }
        // It crosses into another task, as a service calls it.
        await Task.detached { onError(XRPCError(status: 500, code: nil, message: "x")) }.value
        await seen.wait()
    }

    // MARK: AppConfig

    private var backend: URL { URL(string: "https://bff.test")! }

    @Test func theCallbackDefaultsToTheAppsOwnScheme() throws {
        // 00 §4.1 and C-15 over 03 §3.2.
        let config = AppConfig(backendURL: backend, supabaseURL: nil, supabaseAnonKey: nil, webAppURL: nil)
        #expect(config.oauthCallbackURL.absoluteString == "to.atpota.tracker://oauth/callback")
        #expect(config.oauthCallbackURL == AppConfig.defaultOAuthCallbackURL)
        #expect(config.callbackScheme == "to.atpota.tracker")
        #expect(config.oauthCallbackURL.host == "oauth" && config.oauthCallbackURL.path == "/callback")
        #expect(config.supabaseSchema == "trackerapp")

        // 03's vectors are written with `tracker://`: a test passes it.
        let old = AppConfig(backendURL: backend, supabaseURL: nil, supabaseAnonKey: nil, webAppURL: nil,
                            oauthCallbackURL: try #require(URL(string: "tracker://oauth/callback")))
        #expect(old.callbackScheme == "tracker" && old != config)
        // A callback with no scheme has none to watch for.
        var broken = config
        broken.oauthCallbackURL = try #require(URL(string: "/oauth/callback"))
        #expect(broken.callbackScheme.isEmpty)
    }

    @Test func theAppViewNeedsItsAddressAndItsKey() throws {
        let project = try #require(URL(string: "https://project.supabase.co"))
        func config(_ url: URL?, _ key: String?) -> AppConfig {
            AppConfig(backendURL: nil, supabaseURL: url, supabaseAnonKey: key, webAppURL: nil)
        }
        #expect(config(project, "anon").appViewConfigured)
        #expect(!config(project, nil).appViewConfigured)
        #expect(!config(project, "").appViewConfigured)
        #expect(!config(nil, "anon").appViewConfigured)
        #expect(!config(nil, nil).appViewConfigured)
        #expect(config(project, "anon") == config(project, "anon") && config(project, "anon") != config(project, "other"))
        #expect(Set([config(project, "anon"), config(project, "anon"), config(nil, nil)]).count == 2)
    }

    /// `(VITE_BACKEND_URL || '').replace(/\/+$/, '')`, as every JS module
    /// that calls the backend keeps it.
    @Test func theBackendsAddressLosesItsTrailingSlashes() throws {
        func base(_ address: String?) throws -> String? {
            let url = try address.map { try #require(URL(string: $0), "\($0) is no URL") }
            return AppConfig(backendURL: url, supabaseURL: nil, supabaseAnonKey: nil, webAppURL: nil).backendBase
        }
        #expect(try base("https://bff.test") == "https://bff.test")
        #expect(try base("https://bff.test/") == "https://bff.test")
        #expect(try base("https://bff.test///") == "https://bff.test")
        #expect(try base("https://bff.test/api/") == "https://bff.test/api")
        #expect(try base("http://127.0.0.1:3001/") == "http://127.0.0.1:3001")
        #expect(try base(nil) == nil)
        // Nothing left of it: the JS's `''`, which is "not set".
        #expect(try base("/") == nil)
        #expect(try base("//") == nil)
    }

    @Test func aBackendRouteIsTheBaseThePathAndTheQuery() throws {
        let config = AppConfig(backendURL: URL(string: "https://bff.test/"), supabaseURL: nil, supabaseAnonKey: nil,
                               webAppURL: nil, oauthCallbackURL: try #require(URL(string: "tracker://oauth/callback")))
        #expect(config.backendURL != nil)
        #expect(config.backendEndpoint("/oauth/session")?.absoluteString == "https://bff.test/oauth/session")
        #expect(config.backendEndpoint("/oauth/proxy", query: "")?.absoluteString == "https://bff.test/oauth/proxy")
        // 03 §5.1's proxy GET for listRecords: the query stays as it was encoded.
        let list = FormURLEncoding.query(items: [
            ("repo", .string("did:plc:alex")), ("collection", .string("to.atpota.tracker.entry")), ("limit", .int(100)), ("cursor", nil),
        ])
        #expect(config.backendEndpoint("/oauth/proxy", query: list)?.absoluteString
            == "https://bff.test/oauth/proxy?repo=did%3Aplc%3Aalex&collection=to.atpota.tracker.entry&limit=100")
        // 03 §5.1's sign-in address.
        let login = FormURLEncoding.query(items: [
            ("handle", .string("alice.bsky.social")), ("redirect_uri", .string(config.oauthCallbackURL.absoluteString)),
        ])
        #expect(config.backendEndpoint("/oauth/login", query: login)?.absoluteString
            == "https://bff.test/oauth/login?handle=alice.bsky.social&redirect_uri=tracker%3A%2F%2Foauth%2Fcallback")
        // A cursor with a "+", which `URLComponents.queryItems` would leave to read as a space.
        let cursor = FormURLEncoding.query(items: [("cursor", .string("2026-10-18T19:20:00.123+00:00")), ("q", .string("c++ a&b"))])
        #expect(config.backendEndpoint("/oauth/proxy", query: cursor)?.absoluteString
            == "https://bff.test/oauth/proxy?cursor=2026-10-18T19%3A20%3A00.123%2B00%3A00&q=c%2B%2B+a%26b")
        // No backend: nothing to call.
        let none = AppConfig(backendURL: nil, supabaseURL: nil, supabaseAnonKey: nil, webAppURL: nil)
        #expect(none.backendBase == nil && none.backendEndpoint("/oauth/session") == nil)
    }

    // MARK: HTTPRequest, HTTPResponse

    @Test func aRequestIsAFetchCallsArguments() {
        #expect([HTTPMethod.GET, .POST, .HEAD].map(\.rawValue) == ["GET", "POST", "HEAD"])
        let plain = HTTPRequest(method: .GET, url: backend)
        #expect(plain.headers.isEmpty && plain.body == nil && plain.timeout == nil && plain.followRedirects)
        let check = HTTPRequest(method: .GET, url: backend, headers: ["Authorization": "Bearer t"], timeout: 8)
        #expect(check.headers == ["Authorization": "Bearer t"] && check.timeout == 8)
        let post = HTTPRequest(method: .POST, url: backend, headers: ["Content-Type": "application/json"], body: Data("{}".utf8),
                               followRedirects: false)
        #expect(post.bodyText == "{}" && post.bodyJSON == .object([:]) && !post.followRedirects)
        #expect(plain == HTTPRequest(method: .GET, url: backend) && plain != check && plain != post)
        #expect(Set([plain, plain, check, post]).count == 3)
    }

    @Test func anAnswersHeaderNamesAreLowercased() {
        var response = HTTPResponse(status: 200, headers: ["Content-Type": "application/json", "CONTENT-RANGE": "0-9/42", "etag": "abc"],
                                    body: Data("[]".utf8))
        #expect(response.headers == ["content-type": "application/json", "content-range": "0-9/42", "etag": "abc"])
        #expect(response.header("Content-Range") == "0-9/42")
        #expect(response.header("content-range") == "0-9/42")
        #expect(response.header("CONTENT-TYPE") == "application/json")
        #expect(response.header("Location") == nil)
        // However the headers are handed over later.
        response.headers["X-Mixed-Case"] = "1"
        #expect(response.headers["x-mixed-case"] == "1" && response.headers["X-Mixed-Case"] == nil)
        response.headers = ["Location": "https://a.test/"]
        #expect(response.headers == ["location": "https://a.test/"])
        // Two names that differ only in case are one header, in the names' order.
        let twice = HTTPResponse(status: 200, headers: ["x-a": "lower", "X-A": "upper", "X-a": "mixed"])
        #expect(twice.headers == ["x-a": "upper, mixed, lower"])
        // Only A to Z is lowered: no Unicode table decides a header's name.
        #expect(HTTPResponse(status: 200, headers: ["\u{C9}TAG-X": "1"]).headers == ["\u{C9}tag-x": "1"])
        // The defaults, and equality.
        let empty = HTTPResponse(status: 204)
        #expect(empty.headers.isEmpty && empty.body.isEmpty)
        #expect(empty == HTTPResponse(status: 204, headers: [:], body: Data()) && empty != HTTPResponse(status: 200))
        #expect(HTTPResponse(status: 200, headers: ["A": "1"]) == HTTPResponse(status: 200, headers: ["a": "1"]))
    }

    @Test func anAnswerIsOKFrom200To299() {
        for status in [200, 201, 204, 206, 299] { #expect(HTTPResponse(status: status).ok, "\(status)") }
        for status in [0, 100, 199, 300, 304, 307, 400, 401, 404, 500, 503] { #expect(!HTTPResponse(status: status).ok, "\(status)") }
    }

    // MARK: URLSessionTransport

    /// What `StubURLProtocol` saw of a request.
    private func seen(_ response: HTTPResponse) throws -> JSONObject {
        try #require(try TrackerJSON.decode(response.body).objectValue)
    }

    @Test(.timeLimit(.minutes(5))) func theSessionTransportSendsARequestAndReadsItsAnswer() async throws {
        let transport = URLSessionTransport(configuration: StubURLProtocol.configuration())
        let url = try #require(URL(string: "https://stub.test/oauth/proxy?repo=did%3Aplc%3Aalex&limit=100"))
        let response = try await transport.send(HTTPRequest(method: .GET, url: url, headers: [
            "Authorization": "Bearer t", "X-XRPC-Method": "com.atproto.repo.listRecords",
        ]))
        #expect(response.status == 200 && response.ok)
        // Foundation hands the names back in its own casing; they are lowered here.
        #expect(response.headers == ["content-type": "application/json", "x-mixed-case": "Yes", "content-range": "0-0/42"])
        #expect(response.header("Content-Range") == "0-0/42")
        let request = try seen(response)
        #expect(request["method"] == "GET")
        #expect(request["url"] == "https://stub.test/oauth/proxy?repo=did%3Aplc%3Aalex&limit=100")
        #expect(request["headers"]?.objectValue?["authorization"] == "Bearer t")
        #expect(request["headers"]?.objectValue?["x-xrpc-method"] == "com.atproto.repo.listRecords")
        #expect(request["body"] == "")
    }

    @Test(.timeLimit(.minutes(5))) func theSessionTransportSendsABodyAndEveryMethod() async throws {
        let transport = URLSessionTransport(configuration: StubURLProtocol.configuration())
        let url = try #require(URL(string: "https://stub.test/oauth/upload-blob"))
        let body = #"{"blob":"AAEC+vv8/f7/","encoding":"application/octet-stream"}"#
        let post = try seen(try await transport.send(HTTPRequest(method: .POST, url: url, headers: ["Content-Type": "application/json"],
                                                                  body: Data(body.utf8))))
        #expect(post["method"] == "POST" && post["body"] == .string(body))
        #expect(post["headers"]?.objectValue?["content-type"] == "application/json")
        // The session that refuses redirects sends the same request.
        let stopped = try seen(try await transport.send(HTTPRequest(method: .POST, url: url, body: Data("x".utf8), followRedirects: false)))
        #expect(stopped["method"] == "POST" && stopped["body"] == "x")
        let head = try await transport.send(HTTPRequest(method: .HEAD, url: url))
        #expect(head.status == 200 && head.header("content-range") == "0-0/42")
    }

    /// A status that is no success is an answer, not an error.
    @Test(.timeLimit(.minutes(5))) func theSessionTransportReturnsEveryStatus() async throws {
        let transport = URLSessionTransport(configuration: StubURLProtocol.configuration())
        for status in [201, 400, 401, 404, 429, 500, 503] {
            let url = try #require(URL(string: "https://stub.test/status/\(status)"))
            let response = try await transport.send(HTTPRequest(method: .GET, url: url))
            #expect(response.status == status && response.ok == (status == 201), "\(status)")
            #expect(try seen(response)["url"] == .string(url.absoluteString))
        }
    }

    @Test(.timeLimit(.minutes(5))) func theSessionTransportThrowsOnlyWithoutAnAnswer() async throws {
        let transport = URLSessionTransport(configuration: StubURLProtocol.configuration())
        let offline = try #require(URL(string: "https://stub.test/offline"))
        await #expect(throws: URLError.self) { try await transport.send(HTTPRequest(method: .GET, url: offline)) }
        do {
            _ = try await transport.send(HTTPRequest(method: .GET, url: offline, timeout: 8))
            Issue.record("a request with no answer returned one")
        } catch {
            #expect((error as? URLError)?.code == .notConnectedToInternet)
        }
    }

    /// The limit is on the whole request, as the web's abort timer is: a
    /// request that never answers ends as one that timed out.
    @Test(.timeLimit(.minutes(5))) func theSessionTransportGivesUpAtTheTimeout() async throws {
        let transport = URLSessionTransport(configuration: StubURLProtocol.configuration())
        let hang = try #require(URL(string: "https://stub.test/hang"))
        let clock = ContinuousClock()
        let start = clock.now
        do {
            _ = try await transport.send(HTTPRequest(method: .GET, url: hang, timeout: 0.2))
            Issue.record("a request that never answers returned")
        } catch {
            #expect((error as? URLError)?.code == .timedOut)
        }
        #expect(clock.now - start >= .milliseconds(200))
        // One that answers in time is not held to the clock.
        let quick = try #require(URL(string: "https://stub.test/oauth/session"))
        #expect(try await transport.send(HTTPRequest(method: .GET, url: quick, timeout: 300)).status == 200)
    }

    @Test(.timeLimit(.minutes(5))) func aCancelledTaskEndsItsRequest() async throws {
        let transport = URLSessionTransport(configuration: StubURLProtocol.configuration())
        let hang = try #require(URL(string: "https://stub.test/hang"))
        for timeout in [nil, 30.0] {
            let task = Task { try await transport.send(HTTPRequest(method: .GET, url: hang, timeout: timeout)) }
            try await Task.sleep(for: .milliseconds(50))
            task.cancel()
            let result = await task.result
            #expect(throws: (any Error).self) { try result.get() }
        }
    }

    // MARK: SessionTokenStore

    /// oauth-client-backend.js#_setToken, #_tokenFor and #_clearToken.
    @Test func aTokenIsKeptPerDIDWithOnePointer() {
        let tokens = InMemorySessionTokenStore()
        #expect(tokens.activeDid() == nil && tokens.token(for: "did:plc:x") == nil)

        tokens.setToken("abc", for: "did:plc:x")
        #expect(tokens.token(for: "did:plc:x") == "abc" && tokens.activeDid() == "did:plc:x")
        // A second account: the pointer moves, the first token stays.
        tokens.setToken("def", for: "did:plc:y")
        #expect(tokens.activeDid() == "did:plc:y")
        #expect(tokens.token(for: "did:plc:x") == "abc" && tokens.token(for: "did:plc:y") == "def")
        // A new token for the same DID replaces the old one.
        tokens.setToken("ghi", for: "did:plc:y")
        #expect(tokens.token(for: "did:plc:y") == "ghi")

        // Clearing one DID removes its token and the pointer, whoever it pointed at.
        tokens.clearToken(for: "did:plc:x")
        #expect(tokens.token(for: "did:plc:x") == nil && tokens.activeDid() == nil)
        #expect(tokens.token(for: "did:plc:y") == "ghi")
        tokens.clearToken(for: "did:plc:never")
        #expect(tokens.token(for: "did:plc:y") == "ghi" && tokens.activeDid() == nil)
    }

    /// `if (did) removeItem(...)`: with no DID, or an empty one, only the
    /// pointer goes.
    @Test func clearingWithNoDIDForgetsOnlyThePointer() {
        let tokens = InMemorySessionTokenStore()
        tokens.setToken("abc", for: "did:plc:x")
        tokens.clearToken(for: nil)
        #expect(tokens.activeDid() == nil && tokens.token(for: "did:plc:x") == "abc")

        tokens.setToken("empty", for: "")
        #expect(tokens.activeDid() == "" && tokens.token(for: "") == "empty")
        tokens.clearToken(for: "")
        #expect(tokens.activeDid() == nil && tokens.token(for: "") == "empty")
        #expect(tokens.token(for: "did:plc:x") == "abc")
    }

    /// A DID is its code units, as a localStorage key is.
    @Test func twoSpellingsOfADIDAreTwoAccounts() {
        let tokens = InMemorySessionTokenStore()
        tokens.setToken("composed", for: "did:web:caf\u{E9}.test")
        tokens.setToken("decomposed", for: "did:web:cafe\u{301}.test")
        #expect(tokens.token(for: "did:web:caf\u{E9}.test") == "composed")
        #expect(tokens.token(for: "did:web:cafe\u{301}.test") == "decomposed")
        tokens.clearToken(for: "did:web:cafe\u{301}.test")
        #expect(tokens.token(for: "did:web:caf\u{E9}.test") == "composed")
        #expect(tokens.token(for: "did:web:cafe\u{301}.test") == nil)
    }

    @Test func aTokenStoreIsSharedBetweenTasks() async {
        let tokens: any SessionTokenStore = InMemorySessionTokenStore()
        await withTaskGroup(of: Void.self) { group in
            for index in 0..<64 {
                group.addTask {
                    tokens.setToken("t\(index)", for: "did:plc:\(index)")
                    _ = tokens.activeDid()
                    if index.isMultiple(of: 2) { tokens.clearToken(for: "did:plc:\(index)") }
                }
            }
        }
        for index in 0..<64 {
            #expect(tokens.token(for: "did:plc:\(index)") == (index.isMultiple(of: 2) ? nil : "t\(index)"))
        }
    }

    // MARK: SignInReason, AuthStatus, InitializeResult

    /// oauth-client-backend.js#SIGN_IN_CODES.
    @Test func twoCodesMeanSignInAgain() {
        #expect(SignInReason(code: "FRONTEND_SESSION_INVALID") == .expired)
        #expect(SignInReason(code: "OAUTH_SESSION_MISSING") == .reauth)
        for other in ["SESSION_EXPIRED", "VALIDATION_TRANSIENT_ERROR", "RecordNotFound", "", "expired", "reauth",
                      "frontend_session_invalid", "FRONTEND_SESSION_INVALID ", "constructor", "toString"] {
            #expect(SignInReason(code: other) == nil, "\(other)")
        }
        #expect(SignInReason(code: nil) == nil)
        #expect(SignInReason.expired.code == "FRONTEND_SESSION_INVALID" && SignInReason.reauth.code == "OAUTH_SESSION_MISSING")
        // The words the web's status carries.
        #expect(SignInReason.expired.rawValue == "expired" && SignInReason.reauth.rawValue == "reauth")
        #expect(SignInReason(rawValue: "reauth") == .reauth && SignInReason(rawValue: "other") == nil)
    }

    @Test func aStatusStartsWithNothingHappening() {
        let fresh = AuthStatus()
        #expect(!fresh.offline && !fresh.needsSignIn && fresh.signInReason == nil && fresh.session == nil)
        let session = BFFSessionInfo(did: "did:plc:x", handle: "x.test")
        let reauth = AuthStatus(offline: false, needsSignIn: true, signInReason: .reauth, session: session)
        #expect(reauth != fresh && reauth == AuthStatus(needsSignIn: true, signInReason: .reauth, session: session))
        #expect(reauth != AuthStatus(needsSignIn: true, signInReason: .expired, session: session))
        #expect(Set([fresh, fresh, reauth]).count == 2)
    }

    @Test func whatInitializeAnswers() {
        // `{ authenticated: false, session: null }`: no `offline` at all.
        #expect(InitializeResult.signedOut == InitializeResult(authenticated: false, session: nil, offline: nil))
        let session = BFFSessionInfo(did: "did:plc:x")
        let confirmed = InitializeResult(authenticated: true, session: session, offline: false)
        let saved = InitializeResult(authenticated: true, session: session, offline: true)
        #expect(confirmed != saved && confirmed != .signedOut && confirmed.offline == false && saved.offline == true)
    }

    // MARK: BFFCapabilities, BFFSessionInfo

    private func decode<T: Decodable>(_ type: T.Type, _ json: String) throws -> T {
        try TrackerJSON.decoder.decode(T.self, from: Data(json.utf8))
    }

    /// `capabilities.spaces !== true` is the web's one reading of it.
    @Test func onlyTheBooleanTrueTurnsSpacesOn() throws {
        #expect(!BFFCapabilities().spaces && BFFCapabilities(spaces: true).spaces)
        #expect(try decode(BFFCapabilities.self, #"{"spaces":true}"#) == BFFCapabilities(spaces: true))
        #expect(try decode(BFFCapabilities.self, #"{"spaces":true,"later":{"a":1}}"#).spaces)
        for off in [#"{"spaces":false}"#, "{}", #"{"spaces":null}"#, #"{"spaces":1}"#, #"{"spaces":"true"}"#, #"{"spaces":[true]}"#,
                    #"{"Spaces":true}"#] {
            #expect(try !decode(BFFCapabilities.self, off).spaces, "\(off)")
        }
        // Something that is no object reads as `{ spaces: false }` and does not fail.
        #expect(try decode([BFFCapabilities].self, #"[true, null, [], "spaces", 1, {"spaces":true}]"#).map(\.spaces)
            == [false, false, false, false, false, true])
        #expect(String(decoding: try TrackerJSON.encoder.encode(BFFCapabilities(spaces: true)), as: UTF8.self) == #"{"spaces":true}"#)
    }

    @Test func aSessionIsADIDAndWhatIsKnownOfTheProfile() throws {
        // `{ did: u.did, sub: u.did, handle, displayName, avatar }`.
        let whole = BFFSessionInfo(did: "did:plc:x", handle: "x.test", displayName: "X", avatar: "a")
        #expect(whole.sub == "did:plc:x" && whole.handle == "x.test" && whole.displayName == "X" && whole.avatar == "a")
        // `{ did: this.userDid, sub: this.userDid }`: an offline launch with nothing cached.
        let bare = BFFSessionInfo(did: "did:plc:x")
        #expect(bare.sub == "did:plc:x" && bare.handle == nil && bare.displayName == nil && bare.avatar == nil)
        #expect(BFFSessionInfo(did: "did:plc:x", sub: "other").sub == "other")
        #expect(whole != bare && Set([whole, whole, bare]).count == 2)
    }

    /// The profile cache is `JSON.stringify({ session, capabilities })`
    /// and is read back key by key.
    @Test func aCachedSessionIsReadBackKeyByKey() throws {
        struct Cached: Codable, Equatable {
            var session: BFFSessionInfo?
            var capabilities: BFFCapabilities?
        }
        let whole = BFFSessionInfo(did: "did:plc:x", handle: "x.test", displayName: "X", avatar: "a")
        let written = try TrackerJSON.encoder.encode(Cached(session: whole, capabilities: BFFCapabilities(spaces: true)))
        #expect(try TrackerJSON.decoder.decode(Cached.self, from: written) == Cached(session: whole, capabilities: BFFCapabilities(spaces: true)))
        // As the JS writes one: a key that is undefined is not written.
        let bare = try TrackerJSON.encoder.encode(BFFSessionInfo(did: "did:plc:x"))
        #expect(try TrackerJSON.decode(bare) == ["did": "did:plc:x", "sub": "did:plc:x"])
        #expect(try decode(Cached.self, #"{"session":{"did":"did:plc:x","sub":"did:plc:x"},"capabilities":{"spaces":false}}"#)
            == Cached(session: BFFSessionInfo(did: "did:plc:x"), capabilities: BFFCapabilities()))

        // Keys it does not know are passed over; a `sub` that is missing is the DID;
        // a name, a handle or an avatar that is not text is missing.
        let odd = try decode(BFFSessionInfo.self,
                             #"{"did":"did:plc:x","handle":7,"displayName":null,"avatar":["a"],"followersCount":3,"banner":"b"}"#)
        #expect(odd == BFFSessionInfo(did: "did:plc:x"))
        #expect(try decode(BFFSessionInfo.self, #"{"did":"did:plc:x","sub":"did:plc:other","handle":"x.test"}"#)
            == BFFSessionInfo(did: "did:plc:x", sub: "did:plc:other", handle: "x.test"))
        // Without a DID there is no session to check against (`s.did === this.userDid`).
        for broken in ["{}", #"{"did":7}"#, #"{"did":null,"sub":"did:plc:x"}"#, #"{"sub":"did:plc:x","handle":"x.test"}"#, "[]"] {
            #expect(throws: DecodingError.self, "\(broken)") { try decode(BFFSessionInfo.self, broken) }
        }
    }

    // MARK: SpaceReadResult

    /// 03 §2.4.7's success `data`.
    @Test func aSpaceReadIsItsRecordsItsMembersAndWhatFailed() throws {
        let space = "at://did:plc:a/space/to.atpota.tracker.group/3kg"
        let json = """
        {"space":"\(space)",
         "records":[
           {"did":"did:plc:a","collection":"to.atpota.tracker.entry","rkey":"3k1","cid":"bafy1","uri":"\(space)/did:plc:a/to.atpota.tracker.entry/3k1","value":{"tracker":"\(space)/did:plc:a/to.atpota.tracker.number/3kt","value":5}},
           {"did":"did:plc:b","collection":"to.atpota.tracker.challengeParticipant","rkey":"3k2","uri":"\(space)/did:plc:b/to.atpota.tracker.challengeParticipant/3k2","value":null}
         ],
         "members":["did:plc:a","did:plc:b","did:plc:c"],
         "partial":true,
         "failures":[{"did":"did:plc:c","error":"fetch failed"}],
         "later":1}
        """
        let read = try decode(SpaceReadResult.self, json)
        #expect(read.space == space)
        #expect(read.records == [
            SpaceReadRecord(did: "did:plc:a", collection: "to.atpota.tracker.entry", rkey: "3k1", cid: "bafy1",
                            uri: "\(space)/did:plc:a/to.atpota.tracker.entry/3k1",
                            value: ["tracker": .string("\(space)/did:plc:a/to.atpota.tracker.number/3kt"), "value": 5]),
            // No cid, and the backend's `value: null` for a host that gave none.
            SpaceReadRecord(did: "did:plc:b", collection: "to.atpota.tracker.challengeParticipant", rkey: "3k2",
                            uri: "\(space)/did:plc:b/to.atpota.tracker.challengeParticipant/3k2"),
        ])
        #expect(read.records[1].cid == nil && read.records[1].value == nil)
        #expect(read.members == ["did:plc:a", "did:plc:b", "did:plc:c"])
        #expect(read.partial)
        #expect(read.failures == [SpaceReadResult.Failure(did: "did:plc:c", error: "fetch failed")])
        // It is written and read back the same.
        #expect(try TrackerJSON.decoder.decode(SpaceReadResult.self, from: try TrackerJSON.encoder.encode(read)) == read)
    }

    /// `out?.records || []`, `out?.members || []`, `!!out?.partial`: an
    /// answer that lacks a key, or `data` altogether, is an empty read.
    @Test func aSpaceReadWithKeysMissingIsEmptyNotAFailure() throws {
        #expect(try decode(SpaceReadResult.self, "{}") == SpaceReadResult())
        #expect(SpaceReadResult() == SpaceReadResult(space: nil, records: [], members: [], partial: false, failures: []))
        #expect(try decode([SpaceReadResult].self, #"[null, [], "x", 1, {"records":null,"members":"did:plc:a","partial":0,"failures":{}}]"#)
            == Array(repeating: SpaceReadResult(), count: 5))
        // `partial` is read as `!!x`.
        for on in ["true", "1", #""yes""#, "[]", "{}"] {
            #expect(try decode(SpaceReadResult.self, #"{"partial":\#(on)}"#).partial, "\(on)")
        }
        for off in ["false", "0", #""""#, "null"] {
            #expect(try !decode(SpaceReadResult.self, #"{"partial":\#(off)}"#).partial, "\(off)")
        }
        // A row that is no record, a member that is no text and a failure with no DID are left out.
        let mixed = try decode(SpaceReadResult.self, """
        {"records":[null, 7, {"did":"did:plc:a"}, {"did":"did:plc:a","collection":"a.b","rkey":7,"uri":"u"},
                    {"did":"did:plc:a","collection":"a.b","rkey":"r","uri":"u","cid":7,"value":[1]}],
         "members":["did:plc:a", 7, null, "did:plc:b"],
         "failures":[{"error":"x"}, {"did":"did:plc:c"}, "did:plc:d"]}
        """)
        #expect(mixed.records == [SpaceReadRecord(did: "did:plc:a", collection: "a.b", rkey: "r", uri: "u", value: [1])])
        #expect(mixed.members == ["did:plc:a", "did:plc:b"])
        #expect(mixed.failures == [SpaceReadResult.Failure(did: "did:plc:c", error: "")])
        // A record by itself is a record or it is nothing.
        #expect(throws: DecodingError.self) { try decode(SpaceReadRecord.self, #"{"did":"did:plc:a","collection":"a.b","rkey":"r"}"#) }
        #expect(throws: DecodingError.self) { try decode(SpaceReadResult.Failure.self, #"{"error":"x"}"#) }
    }

    // MARK: MockTransport

    @Test func theMockAnswersInOrderAndKeepsWhatItWasAsked() async throws {
        let transport = MockTransport()
        transport.enqueue(.json(200, ["success": true, "data": ["uri": "at://did:plc:x/a.b/c"]]))
        transport.enqueue(.text(502, "<html>Bad gateway</html>"))
        transport.enqueue(throwing: URLError(.notConnectedToInternet))
        #expect(transport.unused == 3 && transport.requests.isEmpty)

        let session = try #require(URL(string: "https://bff.test/oauth/session"))
        let proxy = try #require(URL(string: "https://bff.test/oauth/proxy"))
        let first = try await transport.send(HTTPRequest(method: .GET, url: session, headers: ["Authorization": "Bearer t"], timeout: 8))
        #expect(first.status == 200 && first.header("content-type") == "application/json")
        #expect(try TrackerJSON.decode(first.body) == ["success": true, "data": ["uri": "at://did:plc:x/a.b/c"]])
        let second = try await transport.send(HTTPRequest(method: .POST, url: proxy, body: Data(#"{"a":1}"#.utf8)))
        #expect(second.status == 502 && String(decoding: second.body, as: UTF8.self) == "<html>Bad gateway</html>")
        await #expect(throws: URLError.self) { try await transport.send(HTTPRequest(method: .GET, url: session)) }

        #expect(transport.unused == 0)
        #expect(transport.requests.map(\.method) == [.GET, .POST, .GET])
        #expect(transport.requests.map(\.url) == [session, proxy, session])
        #expect(transport.requests[0] == HTTPRequest(method: .GET, url: session, headers: ["Authorization": "Bearer t"], timeout: 8))
        #expect(transport.requests[1].bodyJSON == ["a": 1] && transport.requests[1].bodyText == #"{"a":1}"#)
        #expect(transport.requests[2].body == nil && transport.requests[2].bodyJSON == nil)
        transport.clearRequests()
        #expect(transport.requests.isEmpty)
    }

    @Test func theMocksHandlerAnswersWhatTheQueueDoesNot() async throws {
        let transport = MockTransport { request in
            request.url.path == "/oauth/session" ? .json(200, ["authenticated": true]) : .empty(404)
        }
        let session = try #require(URL(string: "https://bff.test/oauth/session"))
        let other = try #require(URL(string: "https://bff.test/other"))
        // A queued answer comes first, whatever the request.
        transport.enqueue(.empty(503))
        #expect(try await transport.send(HTTPRequest(method: .GET, url: session)).status == 503)
        #expect(try await transport.send(HTTPRequest(method: .GET, url: session)).status == 200)
        #expect(try await transport.send(HTTPRequest(method: .GET, url: other)).status == 404)
        // A handler can fail a request, and can be changed or taken away.
        transport.setHandler { _ in throw URLError(.timedOut) }
        await #expect(throws: URLError.self) { try await transport.send(HTTPRequest(method: .GET, url: other)) }
        #expect(transport.requests.count == 4)
    }

    /// A request nothing was scripted for fails the test that sent it: a
    /// client would read the thrown error as "offline" and carry on.
    @Test func anUnscriptedRequestIsAnIssue() async throws {
        let transport = MockTransport()
        let url = try #require(URL(string: "https://bff.test/oauth/session"))
        await withKnownIssue {
            await #expect(throws: MockTransport.Unscripted.self) { try await transport.send(HTTPRequest(method: .GET, url: url)) }
        } matching: { issue in
            issue.description.contains("MockTransport has no answer for GET https://bff.test/oauth/session")
        }
        #expect(transport.requests.count == 1)
    }

    @Test(.timeLimit(.minutes(5))) func aGateHoldsAnAnswerUntilItIsOpened() async throws {
        let transport = MockTransport()
        let gate = MockGate()
        transport.enqueue(.empty(200), after: gate)
        transport.enqueue(.empty(201))
        let url = try #require(URL(string: "https://bff.test/oauth/session"))
        let held = Task { try await transport.send(HTTPRequest(method: .GET, url: url)).status }
        // The request is logged when it arrives, while its answer is still held.
        #expect(await transport.waitForRequests(1))
        // A request behind it takes the next answer and is not held.
        #expect(try await transport.send(HTTPRequest(method: .GET, url: url)).status == 201)
        #expect(transport.requests.count == 2)
        gate.open()
        #expect(try await held.value == 200)
        // An open gate holds nothing.
        transport.enqueue(.empty(202), after: gate)
        #expect(try await transport.send(HTTPRequest(method: .GET, url: url)).status == 202)
        await gate.wait()
    }

    @Test func waitingForRequestsThatNeverComeIsAnIssue() async {
        let transport = MockTransport()
        await withKnownIssue {
            #expect(await !transport.waitForRequests(1, within: 0.05))
        } matching: { issue in
            issue.description.contains("0 of 1 requests arrived")
        }
    }
}
