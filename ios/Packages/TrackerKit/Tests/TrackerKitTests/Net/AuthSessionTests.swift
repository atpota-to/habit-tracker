import Foundation
import Synchronization
import Testing
@testable import TrackerKit

/// The session the screens observe (03 §3.4; hooks/useAuth.js), over a real
/// `BFFClient` on a scripted transport, with a fake web sign-in sheet and a
/// fake sign-out coordinator.
///
/// 03 §5 has no table for it: the cases are useAuth.js's own, each against
/// the client's behaviour that §5.2 pins (rows 3, 9, 10, 20 and 21 are the
/// ones it wraps). No web check drives useAuth.js itself; check-shell's
/// `auth ·` groups cover the client under it.
///
/// The client's statuses reach the session through a loop on the main
/// actor, so a case that waits for one waits on `statusesRead`, the count
/// of statuses that loop has read, mirrored or not.
@MainActor @Suite(.timeLimit(.minutes(10))) struct AuthSessionTests {
    static let did = "did:plc:x"
    static let callback = "to.atpota.tracker://oauth/callback"
    static let authURL = "https://pds.test/oauth/authorize?request_uri=urn%3Aietf%3Aparams%3Aoauth%3Arequest_uri%3Areq-1"
    static let hintKey = "tracker-had-session"
    /// The cached profile `BFFClientTests.cachedProfile` holds.
    static let cachedSession = BFFSessionInfo(did: "did:plc:x", sub: "did:plc:x", handle: "cached.test")
    /// 2023-11-14T22:13:20Z: a moment for the clock window.
    static let t0 = Date(timeIntervalSince1970: 1_700_000_000)

    // MARK: Doubles

    /// The web sign-in sheet: each time it is shown it ends the way the
    /// test queued, and it keeps where it was shown.
    @MainActor final class FakeWebAuthenticator: WebAuthenticator {
        enum Ending {
            case callback(String)
            case error(any Error)
        }

        struct Shown: Equatable {
            var url: URL
            var callbackScheme: String
        }

        var endings: [Ending] = []
        private(set) var shown: [Shown] = []
        /// Runs as the sheet is shown, before it ends.
        var onShow: (() -> Void)?

        func authenticate(url: URL, callbackScheme: String) async throws -> URL {
            shown.append(Shown(url: url, callbackScheme: callbackScheme))
            onShow?()
            guard !endings.isEmpty else {
                Issue.record("the sheet was shown with no ending queued")
                throw WebAuthError.failed("unscripted")
            }
            switch endings.removeFirst() {
            case .callback(let text):
                return try #require(URL(string: text), "\(text) is no URL")
            case .error(let error):
                throw error
            }
        }
    }

    /// The stores' side of a sign-out: it keeps what it was asked, in
    /// order, and settles the clock as the test says.
    @MainActor final class FakeSignOutCoordinator: SignOutCoordinator {
        var clockSettles = true
        private(set) var calls: [String] = []
        /// Runs inside `resetAfterSignOut`.
        var onReset: (() -> Void)?

        var refreshes: Int {
            calls.filter { $0 == "spacesNeedRefresh" }.count
        }

        func settleLocalClock() -> Bool {
            calls.append("settleLocalClock")
            return clockSettles
        }

        func resetAfterSignOut() async {
            calls.append("resetAfterSignOut")
            onReset?()
        }

        func spacesNeedRefresh() {
            calls.append("spacesNeedRefresh")
        }

        func signedInAgain() {
            calls.append("signedInAgain")
        }
    }

    struct Boom: Error {}

    /// A session over a client with everything in memory, the app's own
    /// callback (C-15) and a backend at `https://bff.test`.
    @MainActor final class Bench {
        let transport = MockTransport()
        let tokens = InMemorySessionTokenStore()
        let kv = MemoryKeyValueStore()
        let knownOffline = BFFClientTests.Flag(false)
        let web = FakeWebAuthenticator()
        let coordinator = FakeSignOutCoordinator()
        let auth: AuthSession

        init(backend: String? = "https://bff.test") throws {
            let config = AppConfig(backendURL: try backend.map { try #require(URL(string: $0)) }, supabaseURL: nil, supabaseAnonKey: nil,
                                   webAppURL: nil)
            let flag = knownOffline
            let client = BFFClient(config: config, transport: transport, tokens: tokens, kv: kv, isKnownOffline: { flag.isOn })
            auth = AuthSession(client: client, web: web, kv: kv, coordinator: coordinator)
        }

        /// A session an earlier launch left.
        func save(token: String = "abc", profile: String? = nil) {
            tokens.setToken(token, for: AuthSessionTests.did)
            if let profile { kv.setString(profile, forKey: "tracker-backend-profile-" + AuthSessionTests.did) }
        }

        /// Starts on the saved session with the backend answering `answer`
        /// (nil: no answer, so the launch is offline).
        func start(_ answer: JSONValue? = BFFClientTests.confirmed, status: Int = 200) async {
            if let answer {
                transport.enqueue(.json(status, answer))
            } else {
                transport.enqueue(throwing: URLError(.notConnectedToInternet))
            }
            await auth.start()
        }

        /// Waits until the session has read `count` of the client's
        /// statuses in all, and checks it has read no more.
        func read(_ count: Int, sourceLocation: SourceLocation = #_sourceLocation) async {
            let auth = auth
            await AuthSessionTests.eventually("\(count) statuses read", sourceLocation: sourceLocation) { auth.statusesRead >= count }
            #expect(auth.statusesRead == count, sourceLocation: sourceLocation)
        }

        /// A call through the proxy that the backend answers with a 401 for
        /// an expired session: the client raises `needsSignIn` and says so.
        func expireByCall() async {
            transport.enqueue(.json(401, BFFClientTests.expired))
            _ = try? await auth.client.proxyCall(.GET, "com.atproto.repo.getRecord")
        }

        /// The paths asked for, in order.
        var paths: [String] {
            transport.requests.map(\.url.path)
        }
    }

    /// Waits until `done` holds, checking each millisecond, for what the
    /// main actor's loop or a check in flight brings. Records an issue if it
    /// does not within `seconds` (long on purpose: in a whole run on a
    /// shared machine a task can wait two minutes and more for a free core;
    /// unit 3e saw a 124-second stall). A passing wait returns at once.
    @discardableResult
    static func eventually(_ what: String, within seconds: Double = 600, sourceLocation: SourceLocation = #_sourceLocation,
                           _ done: () -> Bool) async -> Bool {
        let clock = ContinuousClock()
        let deadline = clock.now.advanced(by: .seconds(seconds))
        while !done() {
            if clock.now >= deadline {
                Issue.record("not within \(seconds) s: \(what)", sourceLocation: sourceLocation)
                return false
            }
            try? await Task.sleep(for: .milliseconds(1))
        }
        return true
    }

    // MARK: The launch (ensureInit)

    /// `ensureInit` runs once: two calls at the same time, and one after,
    /// make one check of the saved session.
    @Test func startChecksTheSavedSessionOnce() async throws {
        let bench = try Bench()
        bench.save()
        bench.transport.enqueue(.json(200, BFFClientTests.confirmed))
        let auth = bench.auth
        #expect(!auth.isReady && !auth.isAuthenticated && auth.session == nil && !auth.hadSession)

        let first = Task { await auth.start() }
        let second = Task { await auth.start() }
        await first.value
        await second.value
        await auth.start()

        #expect(bench.paths == ["/oauth/session"])
        #expect(bench.transport.requests.first?.headers["Authorization"] == "Bearer abc")
        #expect(auth.isReady && auth.isAuthenticated)
        #expect(auth.session == BFFClientTests.confirmedSession)
        #expect(auth.authError == nil && !auth.offline && !auth.needsSignIn && auth.signInReason == nil)
        // An authenticated launch writes the hint.
        #expect(auth.hadSession && bench.kv.string(forKey: Self.hintKey) == "1")
        #expect(bench.coordinator.calls.isEmpty)
    }

    /// No saved session: nothing is asked, and the hint is removed.
    @Test func aLaunchSignedOutRemovesTheHint() async throws {
        let bench = try Bench()
        bench.kv.setString("1", forKey: Self.hintKey)
        #expect(bench.auth.hadSession)
        await bench.auth.start()
        #expect(bench.transport.requests.isEmpty)
        #expect(bench.auth.isReady && !bench.auth.isAuthenticated && bench.auth.session == nil && bench.auth.authError == nil)
        #expect(!bench.auth.hadSession && bench.kv.string(forKey: Self.hintKey) == nil)
    }

    /// `=== '1'`: nothing else reads as a session.
    @Test func onlyAOneIsTheHint() throws {
        let bench = try Bench()
        for value in ["true", "01", "1 ", " 1", "", "yes"] {
            bench.kv.setString(value, forKey: Self.hintKey)
            #expect(!bench.auth.hadSession, "\(value)")
        }
        bench.kv.setString("1", forKey: Self.hintKey)
        #expect(bench.auth.hadSession)
        bench.kv.setData(Data("1".utf8), forKey: Self.hintKey)
        #expect(!bench.auth.hadSession)
    }

    /// 03 §5.2 rows 5 and 6: no answer at launch is signed in offline, on
    /// the cached profile, and still a session for the hint.
    @Test func anOfflineLaunchIsSignedInOffline() async throws {
        // The device knows it is offline: nothing is asked.
        let known = try Bench()
        known.save(profile: BFFClientTests.cachedProfile)
        known.knownOffline.set(true)
        await known.auth.start()
        #expect(known.transport.requests.isEmpty)
        #expect(known.auth.isAuthenticated && known.auth.offline && !known.auth.needsSignIn)
        #expect(known.auth.session == Self.cachedSession && known.auth.hadSession)

        // The check gets no answer, or a 503.
        for answer: JSONValue? in [nil, ["error": "down"]] {
            let bench = try Bench()
            bench.save()
            await bench.start(answer, status: 503)
            #expect(bench.paths == ["/oauth/session"])
            #expect(bench.auth.isReady && bench.auth.isAuthenticated && bench.auth.offline)
            #expect(bench.auth.session == BFFSessionInfo(did: Self.did) && bench.auth.hadSession)
        }
    }

    /// 03 §5.2 row 9: the token is good but the grant behind it is gone.
    @Test func aSessionWhoseGrantIsGoneNeedsSignIn() async throws {
        let bench = try Bench()
        bench.save()
        await bench.start(BFFClientTests.grantGone)
        #expect(bench.auth.isAuthenticated && !bench.auth.offline)
        #expect(bench.auth.needsSignIn && bench.auth.signInReason == .reauth)
        #expect(bench.auth.session == BFFSessionInfo(did: Self.did) && bench.auth.hadSession)
    }

    /// 03 §5.2 rows 7 and 8: the backend does not know the session.
    @Test func aSessionTheBackendDoesNotKnowIsSignedOut() async throws {
        for (status, answer): (Int, JSONValue) in [(401, ["code": "FRONTEND_SESSION_INVALID", "authenticated": false]), (200, ["authenticated": false])] {
            let bench = try Bench()
            bench.save()
            bench.kv.setString("1", forKey: Self.hintKey)
            await bench.start(answer, status: status)
            #expect(bench.auth.isReady && !bench.auth.isAuthenticated && bench.auth.session == nil, "\(status)")
            #expect(!bench.auth.offline && !bench.auth.needsSignIn && bench.auth.signInReason == nil && bench.auth.authError == nil)
            #expect(!bench.auth.hadSession && bench.tokens.activeDid() == nil)
        }
    }

    /// 03 §5.2 row 1: with no backend the launch says so, as the client
    /// does.
    @Test func withNoBackendTheLaunchSaysSo() async throws {
        let bench = try Bench(backend: nil)
        bench.save()
        await bench.auth.start()
        #expect(bench.transport.requests.isEmpty)
        #expect(bench.auth.isReady && !bench.auth.isAuthenticated)
        #expect(bench.auth.authError == "VITE_BACKEND_URL is not set.")
        #expect(AuthWords.signInErrorWords(bench.auth.authError) == AuthWords.SignInWords.notSetUp)
    }

    // MARK: The client's statuses (watchClient)

    /// 03 §5.2 row 11: a call that finds the session over raises
    /// `needsSignIn`, and the session shown stays.
    @Test func aSessionThatEndsIsMirrored() async throws {
        let bench = try Bench()
        bench.save()
        await bench.start()
        await bench.expireByCall()
        await bench.read(1)
        #expect(bench.auth.isAuthenticated && bench.auth.needsSignIn && bench.auth.signInReason == .expired)
        #expect(!bench.auth.offline && bench.auth.session == BFFClientTests.confirmedSession)
        #expect(bench.coordinator.refreshes == 0)
        // The same failure again changes nothing, so it says nothing (row 11).
        await bench.expireByCall()
        await bench.revalidateTo(BFFClientTests.grantGone)
        await bench.read(2)
        #expect(bench.auth.signInReason == .reauth)
    }

    /// The network back after an offline launch: the session is asked
    /// about, the answer is shown, and spaces are asked about again once.
    @Test func comingBackOnlineAsksAboutSpacesOnce() async throws {
        let bench = try Bench()
        bench.save()
        await bench.start(nil)
        #expect(bench.auth.offline && bench.auth.recheckTask == nil)

        bench.transport.enqueue(.json(200, BFFClientTests.confirmed))
        bench.auth.connectivityRestored()
        let recheck = try #require(bench.auth.recheckTask)
        await recheck.value
        await bench.read(1)
        #expect(bench.paths == ["/oauth/session", "/oauth/session"])
        #expect(bench.auth.isAuthenticated && !bench.auth.offline && !bench.auth.needsSignIn)
        #expect(bench.auth.session == BFFClientTests.confirmedSession)
        #expect(bench.coordinator.calls == ["spacesNeedRefresh"])

        // Online now: the network coming back again asks nothing.
        bench.auth.connectivityRestored()
        bench.auth.didBecomeActive()
        #expect(bench.auth.recheckTask == recheck)
        // A later status is read after the first, and asks about spaces no
        // more: it was once.
        await bench.expireByCall()
        await bench.read(2)
        #expect(bench.auth.needsSignIn && bench.coordinator.calls == ["spacesNeedRefresh"])
        #expect(bench.paths == ["/oauth/session", "/oauth/session", "/oauth/proxy"])
    }

    /// The app in front again asks only about an offline session, and an
    /// answer that is no answer changes nothing.
    @Test func comingToTheFrontAsksOnlyWhenOffline() async throws {
        // Signed out: nothing.
        let signedOut = try Bench()
        await signedOut.auth.start()
        signedOut.auth.didBecomeActive()
        signedOut.auth.connectivityRestored()
        #expect(signedOut.auth.recheckTask == nil && signedOut.transport.requests.isEmpty)
        // Signed in and online: nothing.
        let online = try Bench()
        online.save()
        await online.start()
        online.auth.didBecomeActive()
        #expect(online.auth.recheckTask == nil && online.paths == ["/oauth/session"])

        // Offline: asked, and a 503 is still no answer (no status, no change).
        let bench = try Bench()
        bench.save()
        await bench.start(nil)
        bench.transport.enqueue(.json(503, ["error": "down"]))
        bench.auth.didBecomeActive()
        await bench.auth.recheckTask?.value
        #expect(bench.paths == ["/oauth/session", "/oauth/session"])
        #expect(bench.auth.offline && bench.coordinator.refreshes == 0)
        // Again, answered this time.
        bench.transport.enqueue(.json(200, BFFClientTests.confirmed))
        bench.auth.didBecomeActive()
        await bench.auth.recheckTask?.value
        await bench.read(1)
        #expect(!bench.auth.offline && bench.coordinator.refreshes == 1)
    }

    /// `wasOffline && !s.offline`: a check that finds the session over
    /// also ends offline, so spaces are asked about then too, as the web
    /// does.
    @Test func anEndedSessionFoundOfflineIsBackOnlineToo() async throws {
        let bench = try Bench()
        bench.save()
        await bench.start(nil)
        await bench.revalidateTo(["success": false, "code": "OAUTH_SESSION_MISSING"], status: 401)
        await bench.read(1)
        #expect(bench.auth.isAuthenticated && !bench.auth.offline)
        #expect(bench.auth.needsSignIn && bench.auth.signInReason == .reauth)
        #expect(bench.coordinator.refreshes == 1)
    }

    /// `if (!_state.isAuthenticated) return`: signed out, the client's
    /// statuses are read and change nothing.
    @Test func statusesAreIgnoredSignedOut() async throws {
        let bench = try Bench()
        await bench.auth.start()
        await bench.auth.client.signOut()
        await bench.read(1)
        #expect(bench.auth.isReady && !bench.auth.isAuthenticated && !bench.auth.offline && bench.auth.session == nil)
        #expect(bench.coordinator.calls.isEmpty)
    }

    /// `s.session || _state.session`: a status with no session (the
    /// client's own sign-out, called around `logout`) leaves the session
    /// shown, and only its flags are taken: it does not sign out.
    @Test func aStatusWithoutASessionKeepsTheOneShown() async throws {
        let bench = try Bench()
        bench.save(profile: BFFClientTests.cachedProfile)
        await bench.start(nil)
        #expect(bench.auth.offline && bench.auth.session == Self.cachedSession)
        bench.transport.enqueue(.json(200, ["success": true]))
        await bench.auth.client.signOut()
        await bench.read(1)
        #expect(bench.auth.isAuthenticated && !bench.auth.offline && bench.auth.session == Self.cachedSession)
        #expect(bench.coordinator.calls == ["spacesNeedRefresh"])
    }

    /// `revalidate()` asks now, and what it finds comes through the
    /// statuses.
    @Test func revalidateAsksNow() async throws {
        let bench = try Bench()
        bench.save()
        await bench.start()
        await bench.revalidateTo(["success": false, "code": "OAUTH_SESSION_MISSING"], status: 401)
        await bench.read(1)
        #expect(bench.paths == ["/oauth/session", "/oauth/session"])
        #expect(bench.auth.needsSignIn && bench.auth.signInReason == .reauth && !bench.auth.offline)
        #expect(bench.coordinator.refreshes == 0)
        // Signed in again: cleared.
        await bench.revalidateTo(BFFClientTests.confirmed)
        await bench.read(2)
        #expect(!bench.auth.needsSignIn && bench.auth.signInReason == nil)
    }

    // MARK: Sign-in (login)

    /// 03 §2.5's flow, with §5.2 rows 2 and 21: the backend gives the
    /// address, the sheet shows it and comes back on the callback, and the
    /// session is shown as a launch shows it.
    @Test func aSignInRunsThroughTheSheet() async throws {
        let bench = try Bench()
        await bench.auth.start()
        bench.transport.enqueue(.json(200, ["authUrl": .string(Self.authURL)]))
        bench.transport.enqueue(.json(200, BFFClientTests.confirmed))
        bench.web.endings = [.callback(Self.callback + "?session=abc&did=did%3Aplc%3Ax")]

        await bench.auth.login(handle: "alice.test")

        let requests = bench.transport.requests
        try #require(requests.count == 2)
        #expect(requests[0].method == .GET && requests[0].headers == ["Accept": "application/json"])
        #expect(requests[0].url.absoluteString
            == "https://bff.test/oauth/login?handle=alice.test&redirect_uri=to.atpota.tracker%3A%2F%2Foauth%2Fcallback")
        #expect(requests[1].url.absoluteString == "https://bff.test/oauth/session" && requests[1].headers["Authorization"] == "Bearer abc")
        #expect(bench.web.shown == [.init(url: try #require(URL(string: Self.authURL)), callbackScheme: "to.atpota.tracker")])
        #expect(bench.auth.isReady && bench.auth.isAuthenticated && bench.auth.session == BFFClientTests.confirmedSession)
        #expect(bench.auth.authError == nil && !bench.auth.offline && !bench.auth.needsSignIn && bench.auth.signInReason == nil)
        #expect(bench.auth.hadSession && bench.tokens.token(for: Self.did) == "abc" && bench.tokens.activeDid() == Self.did)
        // A sign-in from signed out is the boot's, and not the watcher's
        // "back online".
        #expect(bench.coordinator.calls.isEmpty)
    }

    /// 03 §2.5 step 2: closing the sheet is `access_denied`, which 11 words
    /// as cancelled. Nothing else changes and nothing more is asked.
    @Test func aClosedSheetIsAccessDenied() async throws {
        let bench = try Bench()
        await bench.auth.start()
        bench.transport.enqueue(.json(200, ["authUrl": .string(Self.authURL)]))
        bench.web.endings = [.error(WebAuthError.cancelled)]
        await bench.auth.login(handle: "alice.test")
        #expect(bench.auth.authError == "access_denied")
        #expect(AuthWords.signInErrorWords(bench.auth.authError) == AuthWords.SignInWords.cancelled)
        #expect(bench.paths == ["/oauth/login"] && bench.web.shown.count == 1)
        #expect(bench.auth.isReady && !bench.auth.isAuthenticated && bench.auth.session == nil && !bench.auth.hadSession)
        #expect(bench.tokens.activeDid() == nil)
    }

    /// 03 §5.2 row 21 and §2.5 step 1: a backend that will not start a
    /// sign-in is said in the app, and no sheet opens.
    @Test func aRefusedStartIsSaidWithoutTheSheet() async throws {
        let cases: [(HTTPResponse?, any Error, String)] = [
            (.json(400, ["error": "Invalid redirect_uri. Must be an allowed frontend URL."]), Boom(),
             "Invalid redirect_uri. Must be an allowed frontend URL."),
            (.json(500, ["success": false]), Boom(), "Sign-in could not be started (500)"),
            (.text(502, "<html>Bad gateway</html>"), Boom(), "Sign-in could not be started (502)"),
            (.json(200, ["success": true]), Boom(), "Sign-in could not be started (200)"),
            (nil, URLError(.notConnectedToInternet), "fetch failed"),
            (nil, URLError(.timedOut), "The request timed out"),
        ]
        for (answer, thrown, words) in cases {
            let bench = try Bench()
            await bench.auth.start()
            if let answer { bench.transport.enqueue(answer) } else { bench.transport.enqueue(throwing: thrown) }
            await bench.auth.login(handle: "alice.test")
            #expect(bench.auth.authError == words)
            #expect(bench.web.shown.isEmpty && bench.paths == ["/oauth/login"])
            #expect(bench.auth.isReady && !bench.auth.isAuthenticated)
        }
        // No answer reads as the host not answering (11 §11.1).
        #expect(AuthWords.signInErrorWords("fetch failed") == AuthWords.SignInWords.unavailable)
        #expect(AuthWords.signInErrorWords("The request timed out") == AuthWords.SignInWords.unavailable)
    }

    @Test func withNoBackendASignInSaysSo() async throws {
        let bench = try Bench(backend: nil)
        await bench.auth.start()
        await bench.auth.login(handle: "alice.test")
        #expect(bench.auth.authError == "VITE_BACKEND_URL is not set.")
        #expect(bench.transport.requests.isEmpty && bench.web.shown.isEmpty)
    }

    /// A sheet that fails says its words; one with none, or any other
    /// error, is `error` (`err?.message || 'error'`), the generic words.
    @Test func aSheetThatFailsSaysItsWords() async throws {
        let cases: [(any Error, String)] = [
            (WebAuthError.failed("The sheet could not be shown."), "The sheet could not be shown."),
            (WebAuthError.failed(""), "error"),
            (Boom(), "error"),
            (CancellationError(), "error"),
        ]
        for (error, words) in cases {
            let bench = try Bench()
            await bench.auth.start()
            bench.transport.enqueue(.json(200, ["authUrl": .string(Self.authURL)]))
            bench.web.endings = [.error(error)]
            await bench.auth.login(handle: "alice.test")
            #expect(bench.auth.authError == words, "\(error)")
            #expect(bench.paths == ["/oauth/login"])
        }
        #expect(AuthWords.signInErrorWords("error") == AuthWords.SignInWords.generic)
        #expect(AuthSession.words(of: XRPCError(status: 500, code: nil, message: "")) == "error")
        #expect(AuthSession.words(of: XRPCError(status: 400, code: "X", message: "Bad handle")) == "Bad handle")
        #expect(AuthSession.words(of: WebAuthError.cancelled) == "access_denied")
    }

    /// Each attempt starts with no error, as the page each one comes back
    /// to does, so the same words a second time are a change a screen
    /// hears.
    @Test func eachAttemptStartsWithNoError() async throws {
        let bench = try Bench()
        await bench.auth.start()
        bench.transport.enqueue(.json(200, ["authUrl": .string(Self.authURL)]))
        bench.web.endings = [.error(WebAuthError.cancelled)]
        await bench.auth.login(handle: "alice.test")
        #expect(bench.auth.authError == "access_denied")

        let auth = bench.auth
        var whileShown: [String?] = []
        bench.web.onShow = { whileShown.append(auth.authError) }
        let changes = SmallStoresTests.Changes()
        changes.watch { _ = auth.authError }
        bench.transport.enqueue(.json(200, ["authUrl": .string(Self.authURL)]))
        bench.web.endings = [.error(WebAuthError.cancelled)]
        await bench.auth.login(handle: "alice.test")
        #expect(whileShown == [nil])
        #expect(changes.count == 1)
        #expect(bench.auth.authError == "access_denied")
    }

    /// 03 §5.2 rows 3 and 4: a host's refusal comes back on the callback.
    /// With no saved session it is the error; with one it is stale.
    @Test func aRefusalOnTheCallbackIsTheClients() async throws {
        let bench = try Bench()
        await bench.auth.start()
        bench.transport.enqueue(.json(200, ["authUrl": .string(Self.authURL)]))
        bench.web.endings = [.callback(Self.callback + "?error=access_denied")]
        await bench.auth.login(handle: "alice.test")
        #expect(bench.auth.authError == "access_denied" && !bench.auth.isAuthenticated && bench.auth.isReady)
        #expect(bench.paths == ["/oauth/login"])

        let saved = try Bench()
        saved.save()
        await saved.start()
        saved.transport.enqueue(.json(200, ["authUrl": .string(Self.authURL)]))
        saved.transport.enqueue(.json(200, BFFClientTests.confirmed))
        saved.web.endings = [.callback(Self.callback + "?error=access_denied")]
        await saved.auth.login(handle: "alice.test")
        #expect(saved.auth.authError == nil && saved.auth.isAuthenticated)
        #expect(saved.auth.session == BFFClientTests.confirmedSession)
        #expect(saved.paths == ["/oauth/session", "/oauth/login", "/oauth/session"])
        // The page the web comes back to boots that account again.
        #expect(saved.coordinator.calls == ["signedInAgain"])
    }

    /// 03 §5.2 row 22, through the session: signing in again after the
    /// session ended, with a check that gets no answer, is offline on the
    /// new token and no longer asks for a sign-in. A closed sheet before
    /// that leaves the ended session as it was.
    @Test func signingInAgainAfterTheSessionEnded() async throws {
        let bench = try Bench()
        bench.save()
        await bench.start()
        await bench.expireByCall()
        await bench.read(1)
        #expect(bench.auth.needsSignIn && bench.auth.signInReason == .expired)

        bench.transport.enqueue(.json(200, ["authUrl": .string(Self.authURL)]))
        bench.web.endings = [.error(WebAuthError.cancelled)]
        await bench.auth.login(handle: "x.test")
        #expect(bench.auth.authError == "access_denied")
        #expect(bench.auth.isAuthenticated && bench.auth.needsSignIn && bench.auth.signInReason == .expired)
        #expect(bench.coordinator.calls.isEmpty)

        bench.transport.enqueue(.json(200, ["authUrl": .string(Self.authURL)]))
        bench.transport.enqueue(throwing: URLError(.timedOut))
        bench.web.endings = [.callback(Self.callback + "?session=fresh&did=did:plc:x")]
        await bench.auth.login(handle: "x.test")
        #expect(bench.auth.isAuthenticated && bench.auth.offline && !bench.auth.needsSignIn && bench.auth.signInReason == nil)
        #expect(bench.auth.authError == nil && bench.tokens.token(for: Self.did) == "fresh")
        // Offline on the profile the first launch confirmed and cached.
        #expect(bench.auth.session == BFFClientTests.confirmedSession && bench.auth.hadSession)
        // The web's new page boots the account whatever its check answered.
        #expect(bench.coordinator.calls == ["signedInAgain"])
        #expect(bench.paths == ["/oauth/session", "/oauth/proxy", "/oauth/login", "/oauth/login", "/oauth/session"])
    }

    /// A handler of useAuth runs only after ensureInit: a sign-in before
    /// `start()` waits for the launch's check first.
    @Test func aSignInWaitsForTheLaunch() async throws {
        let bench = try Bench()
        bench.save()
        bench.transport.enqueue(.json(200, BFFClientTests.grantGone))
        bench.transport.enqueue(.json(200, ["authUrl": .string(Self.authURL)]))
        bench.transport.enqueue(.json(200, BFFClientTests.confirmed))
        bench.web.endings = [.callback(Self.callback + "?session=abc&did=did:plc:x")]
        await bench.auth.login(handle: "x.test")
        #expect(bench.paths == ["/oauth/session", "/oauth/login", "/oauth/session"])
        #expect(bench.auth.isReady && bench.auth.isAuthenticated && !bench.auth.needsSignIn)
        #expect(bench.auth.session == BFFClientTests.confirmedSession)
        #expect(bench.coordinator.calls == ["signedInAgain"])
        // The launch ran once.
        await bench.auth.start()
        #expect(bench.transport.requests.count == 3)
    }

    /// 03 §5.2 row 9's session (the grant gone), signed in again from the
    /// prompt: the web comes back to a page that resyncs the store and
    /// probes spaces through the new grant, which a once-per-account boot
    /// does not do again, so the coordinator is asked, once. No "back
    /// online" is reported beside it.
    @Test func aSignInOverAGoneGrantAsksTheStoresAgain() async throws {
        let bench = try Bench()
        bench.save()
        await bench.start(BFFClientTests.grantGone)
        #expect(bench.auth.needsSignIn && bench.auth.signInReason == .reauth && !bench.auth.offline)
        bench.transport.enqueue(.json(200, ["authUrl": .string(Self.authURL)]))
        bench.transport.enqueue(.json(200, BFFClientTests.confirmed))
        bench.web.endings = [.callback(Self.callback + "?session=fresh&did=did:plc:x")]
        await bench.auth.login(handle: "x.test")
        #expect(bench.auth.isAuthenticated && !bench.auth.offline && !bench.auth.needsSignIn && bench.auth.signInReason == nil)
        #expect(bench.auth.session == BFFClientTests.confirmedSession && bench.tokens.token(for: Self.did) == "fresh")
        #expect(bench.coordinator.calls == ["signedInAgain"])
    }

    /// An offline launch whose session then ends (a proxy 401), signed in
    /// again with a check that answers: online now, and the coordinator is
    /// asked once. Nothing asks again after: the session is online.
    @Test func aSignInOverAnOfflineEndedSessionAsksTheStoresAgain() async throws {
        let bench = try Bench()
        bench.save()
        await bench.start(nil)
        await bench.expireByCall()
        await bench.read(1)
        #expect(bench.auth.offline && bench.auth.needsSignIn && bench.auth.signInReason == .expired)
        bench.transport.enqueue(.json(200, ["authUrl": .string(Self.authURL)]))
        bench.transport.enqueue(.json(200, BFFClientTests.confirmed))
        bench.web.endings = [.callback(Self.callback + "?session=fresh&did=did:plc:x")]
        await bench.auth.login(handle: "x.test")
        #expect(bench.auth.isAuthenticated && !bench.auth.offline && !bench.auth.needsSignIn)
        #expect(bench.coordinator.calls == ["signedInAgain"])
        bench.auth.connectivityRestored()
        bench.auth.didBecomeActive()
        #expect(bench.auth.recheckTask == nil)
        #expect(bench.paths == ["/oauth/session", "/oauth/proxy", "/oauth/login", "/oauth/session"])
    }

    /// The same account signed in again over a session that was fine is a
    /// new page on the web too. Another account (whose boot runs as for any
    /// new account), a sign-in that ends signed out, and an attempt that
    /// fails before its callback ask nothing.
    @Test func onlyTheSameAccountSignedInAgainAsksTheStores() async throws {
        let same = try Bench()
        same.save()
        await same.start()
        same.transport.enqueue(.json(200, ["authUrl": .string(Self.authURL)]))
        same.transport.enqueue(.json(200, BFFClientTests.confirmed))
        same.web.endings = [.callback(Self.callback + "?session=fresh&did=did:plc:x")]
        await same.auth.login(handle: "x.test")
        #expect(same.coordinator.calls == ["signedInAgain"])

        let other = try Bench()
        other.save()
        await other.start(BFFClientTests.grantGone)
        other.transport.enqueue(.json(200, ["authUrl": .string(Self.authURL)]))
        other.transport.enqueue(.json(200, ["authenticated": true, "user": ["did": "did:plc:y", "handle": "y.test"]]))
        other.web.endings = [.callback(Self.callback + "?session=other&did=did:plc:y")]
        await other.auth.login(handle: "y.test")
        #expect(other.auth.isAuthenticated && other.auth.session?.did == "did:plc:y" && !other.auth.needsSignIn)
        #expect(other.coordinator.calls.isEmpty)

        // The new token is refused at once: signed out, so the boot's.
        let refused = try Bench()
        refused.save()
        await refused.start(BFFClientTests.grantGone)
        refused.transport.enqueue(.json(200, ["authUrl": .string(Self.authURL)]))
        refused.transport.enqueue(.json(401, ["code": "FRONTEND_SESSION_INVALID", "authenticated": false]))
        refused.web.endings = [.callback(Self.callback + "?session=bad&did=did:plc:x")]
        await refused.auth.login(handle: "x.test")
        #expect(!refused.auth.isAuthenticated && refused.coordinator.calls.isEmpty)

        // A refused start, a closed sheet and a sheet that fails.
        let endings: [(HTTPResponse, FakeWebAuthenticator.Ending?)] = [
            (.json(400, ["error": "Bad handle"]), nil),
            (.json(200, ["authUrl": .string(Self.authURL)]), .error(WebAuthError.cancelled)),
            (.json(200, ["authUrl": .string(Self.authURL)]), .error(WebAuthError.failed("no window"))),
        ]
        for (answer, ending) in endings {
            let bench = try Bench()
            bench.save()
            await bench.start(BFFClientTests.grantGone)
            bench.transport.enqueue(answer)
            bench.web.endings = ending.map { [$0] } ?? []
            await bench.auth.login(handle: "x.test")
            #expect(bench.auth.authError != nil && bench.auth.needsSignIn)
            #expect(bench.coordinator.calls.isEmpty)
        }
    }

    // MARK: Sign-out (logout)

    /// `signOutEverywhere`, in its order: the clock, the backend's sign-out
    /// (the client clears first, then asks the backend), then the session
    /// shown, with no error left (the page the web reloads to has none),
    /// and the stores' reset in the same turn, so the device's clean-up
    /// runs signed out.
    @Test func aSignOutGoesInOrder() async throws {
        let bench = try Bench()
        bench.save()
        await bench.start()
        // An error left from a sign-in that was closed meanwhile.
        bench.transport.enqueue(.json(200, ["authUrl": .string(Self.authURL)]))
        bench.web.endings = [.error(WebAuthError.cancelled)]
        await bench.auth.login(handle: "x.test")
        #expect(bench.auth.authError == "access_denied" && bench.auth.isAuthenticated)

        let auth = bench.auth
        let tokens = bench.tokens
        let transport = bench.transport
        var atReset: [String] = []
        var phase: GatePhase?
        bench.coordinator.onReset = {
            atReset = ["active: \(tokens.activeDid() ?? "none")", "last: \(transport.requests.last?.url.path ?? "none")",
                       "authenticated: \(auth.isAuthenticated)", "hint: \(auth.hadSession)", "error: \(auth.authError ?? "none")"]
            // The stores are reset there: the gate draws the signed-out
            // page, as the web's does once it has reset them.
            phase = GatePhase.of(auth: GateAuth(isReady: auth.isReady, isAuthenticated: auth.isAuthenticated, offline: auth.offline),
                                 store: GateStore(status: .idle), sync: GateSync(online: true), onboardingOpen: false)
        }
        bench.transport.enqueue(.json(200, ["success": true]))
        let result = await bench.auth.logout(now: Self.t0)

        #expect(result == SignOutResult(ok: true, reason: nil))
        #expect(bench.coordinator.calls == ["settleLocalClock", "resetAfterSignOut"])
        // signOutEverywhere: `signOut()`, the resets, `rememberSession(false)`
        // and `setState` in one turn, then `await settleDeviceSignOut()`.
        #expect(atReset == ["active: none", "last: /oauth/logout", "authenticated: false", "hint: false", "error: none"])
        #expect(phase == .signedOut)
        let logout = try #require(bench.transport.requests.last)
        #expect(logout.method == .POST && logout.url.absoluteString == "https://bff.test/oauth/logout")
        #expect(logout.headers == ["Authorization": "Bearer abc"])
        #expect(bench.auth.isReady && !bench.auth.isAuthenticated && bench.auth.session == nil && bench.auth.authError == nil)
        #expect(!bench.auth.offline && !bench.auth.needsSignIn && bench.auth.signInReason == nil)
        #expect(!bench.auth.hadSession && bench.kv.string(forKey: Self.hintKey) == nil)
        #expect(bench.tokens.token(for: Self.did) == nil && bench.kv.string(forKey: "tracker-backend-profile-" + Self.did) == nil)
        #expect(bench.coordinator.refreshes == 0)
    }

    /// The status the client reports as it signs out, which it does before
    /// the backend's sign-out answers, is no "back online": an offline
    /// session signed out asks nothing about spaces.
    @Test func aSignOutOfflineIsNoReturnOnline() async throws {
        let bench = try Bench()
        bench.save()
        await bench.start(nil)
        let gate = MockGate()
        bench.transport.enqueue(.json(200, ["success": true]), after: gate)
        let auth = bench.auth
        let leaving = Task { await auth.logout(now: Self.t0) }
        await bench.read(1)
        // Still waiting on the backend: the status was read and not shown.
        #expect(bench.auth.isAuthenticated && bench.auth.offline && bench.coordinator.calls == ["settleLocalClock"])
        gate.open()
        #expect(await leaving.value == SignOutResult(ok: true))
        #expect(!bench.auth.isAuthenticated && !bench.auth.offline)
        #expect(bench.coordinator.calls == ["settleLocalClock", "resetAfterSignOut"])
    }

    /// Signed out already, a sign-out still resets the stores and asks the
    /// backend nothing.
    @Test func aSignOutSignedOutStillResets() async throws {
        let bench = try Bench()
        await bench.auth.start()
        #expect(await bench.auth.logout(now: Self.t0) == SignOutResult(ok: true))
        #expect(bench.transport.requests.isEmpty)
        #expect(bench.coordinator.calls == ["settleLocalClock", "resetAfterSignOut"])
    }

    /// A clock only this device holds that cannot be saved: the first
    /// sign-out is refused, with no toast here (the caller shows
    /// `clockWarning`), and one within 60 s of it goes ahead.
    @Test func aSecondSignOutWithinAMinuteLosesTheClock() async throws {
        let bench = try Bench()
        bench.save()
        await bench.start()
        bench.coordinator.clockSettles = false

        #expect(await bench.auth.logout(now: Self.t0) == SignOutResult(ok: false, reason: "clock"))
        #expect(bench.coordinator.calls == ["settleLocalClock"] && bench.paths == ["/oauth/session"])
        #expect(bench.auth.isAuthenticated && bench.auth.hadSession && bench.tokens.activeDid() == Self.did)

        bench.transport.enqueue(.json(200, ["success": true]))
        #expect(await bench.auth.logout(now: Self.t0.addingTimeInterval(59.999)) == SignOutResult(ok: true))
        #expect(bench.coordinator.calls == ["settleLocalClock", "settleLocalClock", "resetAfterSignOut"])
        #expect(!bench.auth.isAuthenticated && bench.paths == ["/oauth/session", "/oauth/logout"])
    }

    /// 60 s or more after the refusal it is refused again, and that
    /// refusal starts the minute anew.
    @Test func aMinuteLaterTheClockIsAskedAboutAgain() async throws {
        let bench = try Bench()
        bench.save()
        await bench.start()
        bench.coordinator.clockSettles = false
        #expect(await bench.auth.logout(now: Self.t0) == SignOutResult(ok: false, reason: "clock"))
        #expect(await bench.auth.logout(now: Self.t0.addingTimeInterval(60)) == SignOutResult(ok: false, reason: "clock"))
        #expect(await bench.auth.logout(now: Self.t0.addingTimeInterval(600)) == SignOutResult(ok: false, reason: "clock"))
        #expect(bench.auth.isAuthenticated && bench.paths == ["/oauth/session"])
        bench.transport.enqueue(.json(200, ["success": true]))
        #expect(await bench.auth.logout(now: Self.t0.addingTimeInterval(659)) == SignOutResult(ok: true))
        #expect(!bench.auth.isAuthenticated)
    }

    /// `Date.now()` is whole milliseconds: two moments 59.9996 s apart that
    /// are 60 000 ms apart that way are a minute apart.
    @Test func theMinuteIsCountedInWholeMilliseconds() async throws {
        let bench = try Bench()
        bench.save()
        await bench.start()
        bench.coordinator.clockSettles = false
        #expect(await bench.auth.logout(now: Date(timeIntervalSince1970: 1_700_000_000.0009)).ok == false)
        #expect(await bench.auth.logout(now: Date(timeIntervalSince1970: 1_700_000_060.0005)).ok == false)
        bench.transport.enqueue(.json(200, ["success": true]))
        #expect(await bench.auth.logout(now: Date(timeIntervalSince1970: 1_700_000_119.9999)).ok == true)
    }

    /// `{ discardClock: true }` signs out at once.
    @Test func discardClockSignsOutAtOnce() async throws {
        let bench = try Bench()
        bench.save()
        await bench.start()
        bench.coordinator.clockSettles = false
        bench.transport.enqueue(.json(200, ["success": true]))
        #expect(await bench.auth.logout(discardClock: true, now: Self.t0) == SignOutResult(ok: true))
        #expect(bench.coordinator.calls == ["settleLocalClock", "resetAfterSignOut"] && !bench.auth.isAuthenticated)
    }

    /// `_clockWarnedAt = 0` after a sign-out: a refusal before it does not
    /// confirm the next account's.
    @Test func aSignOutForgetsTheRefusal() async throws {
        let bench = try Bench()
        bench.save()
        await bench.start()
        bench.coordinator.clockSettles = false
        #expect(await bench.auth.logout(now: Self.t0).ok == false)
        bench.transport.enqueue(.json(200, ["success": true]))
        #expect(await bench.auth.logout(now: Self.t0.addingTimeInterval(10)).ok == true)

        bench.transport.enqueue(.json(200, ["authUrl": .string(Self.authURL)]))
        bench.transport.enqueue(.json(200, BFFClientTests.confirmed))
        bench.web.endings = [.callback(Self.callback + "?session=abc&did=did:plc:x")]
        await bench.auth.login(handle: "x.test")
        #expect(bench.auth.isAuthenticated)
        #expect(await bench.auth.logout(now: Self.t0.addingTimeInterval(20)) == SignOutResult(ok: false, reason: "clock"))
        #expect(bench.auth.isAuthenticated)
    }

    /// `_clockWarnedAt` is the page's, and a sign-in comes back to a new
    /// page: a sign-out refused for the clock, then any sign-in that leaves
    /// for the backend (signed in, refused by the host, refused by the
    /// backend, the sheet closed), then a sign-out within the minute is
    /// refused again, with its warning, and starts the minute anew.
    @Test func aSignInForgetsTheRefusal() async throws {
        let attempts: [(String, [HTTPResponse], FakeWebAuthenticator.Ending?)] = [
            ("signed in", [.json(200, ["authUrl": .string(Self.authURL)]), .json(200, BFFClientTests.confirmed)],
             .callback(Self.callback + "?session=abc&did=did:plc:x")),
            ("refused by the host", [.json(200, ["authUrl": .string(Self.authURL)]), .json(200, BFFClientTests.confirmed)],
             .callback(Self.callback + "?error=access_denied")),
            ("refused by the backend", [.json(400, ["error": "Bad handle"])], nil),
            ("the sheet closed", [.json(200, ["authUrl": .string(Self.authURL)])], .error(WebAuthError.cancelled)),
        ]
        for (name, answers, ending) in attempts {
            let bench = try Bench()
            bench.save()
            await bench.start()
            bench.coordinator.clockSettles = false
            #expect(await bench.auth.logout(now: Self.t0) == SignOutResult(ok: false, reason: "clock"), "\(name)")
            for answer in answers { bench.transport.enqueue(answer) }
            bench.web.endings = ending.map { [$0] } ?? []
            await bench.auth.login(handle: "x.test")
            #expect(bench.auth.isAuthenticated, "\(name)")
            #expect(await bench.auth.logout(now: Self.t0.addingTimeInterval(30)) == SignOutResult(ok: false, reason: "clock"), "\(name)")
            #expect(bench.auth.isAuthenticated && bench.tokens.activeDid() == Self.did, "\(name)")
            // That refusal is the one a second sign-out confirms.
            bench.transport.enqueue(.json(200, ["success": true]))
            #expect(await bench.auth.logout(now: Self.t0.addingTimeInterval(89.999)) == SignOutResult(ok: true), "\(name)")
            #expect(!bench.auth.isAuthenticated, "\(name)")
        }
    }

    /// With no backend `signIn` throws before it leaves the page, so the
    /// refusal stands and a sign-out within the minute goes ahead.
    @Test func aSignInWithNoBackendKeepsTheRefusal() async throws {
        let bench = try Bench(backend: nil)
        await bench.auth.start()
        bench.coordinator.clockSettles = false
        #expect(await bench.auth.logout(now: Self.t0) == SignOutResult(ok: false, reason: "clock"))
        await bench.auth.login(handle: "x.test")
        #expect(bench.auth.authError == "VITE_BACKEND_URL is not set.")
        #expect(await bench.auth.logout(now: Self.t0.addingTimeInterval(10)) == SignOutResult(ok: true))
        #expect(bench.transport.requests.isEmpty)
    }

    /// The JS starts `_clockWarnedAt` at 0, so a moment within a minute of
    /// 1970 reads as confirmed: kept as it is.
    @Test func theFirstWarningIsCountedFrom1970() async throws {
        let bench = try Bench()
        bench.save()
        await bench.start()
        bench.coordinator.clockSettles = false
        bench.transport.enqueue(.json(200, ["success": true]))
        #expect(await bench.auth.logout(now: Date(timeIntervalSince1970: 59)) == SignOutResult(ok: true))
    }

    /// The toast's words and time are useAuth.js's, and so are the hint's
    /// key and the window.
    @Test func theWordsAreTheWebs() throws {
        #expect(SignOutResult.clockWarning
            == "The running clock is only on this device and can\u{2019}t be saved yet. Sign out again to discard it.")
        #expect(SignOutResult.clockWarningTTL == .milliseconds(6000))
        #expect(AuthSession.sessionHintKey == "tracker-had-session" && AuthSession.discardClockWindowMs == 60_000)
        // The JS, read from the checkout the tests were built in.
        var folder = URL(fileURLWithPath: #filePath).deletingLastPathComponent()
        var source: String?
        for _ in 0..<8 {
            let file = folder.appendingPathComponent("src/hooks/useAuth.js")
            if FileManager.default.fileExists(atPath: file.path) {
                source = try String(contentsOf: file, encoding: .utf8)
                break
            }
            folder = folder.deletingLastPathComponent()
        }
        guard let source else { return }    // the tests were moved out of the checkout
        #expect(source.contains("pushToast('\(SignOutResult.clockWarning)', 'info', 6000)"))
        #expect(source.contains("const SESSION_HINT = 'tracker-had-session'"))
        #expect(source.contains("const DISCARD_CLOCK_WINDOW_MS = 60 * 1000"))
        #expect(source.contains("return { ok: false, reason: 'clock' }"))
    }

    // MARK: Lifetime

    /// The loop over the client's statuses holds the session weakly: a
    /// session let go is gone, and so is its client, whose stream ends.
    @Test func aSessionLetGoIsGone() async throws {
        weak var gone: AuthSession?
        weak var goneClient: BFFClient?
        let transport = MockTransport()
        do {
            let tokens = InMemorySessionTokenStore()
            tokens.setToken("abc", for: Self.did)
            transport.enqueue(.json(200, BFFClientTests.confirmed))
            let config = AppConfig(backendURL: URL(string: "https://bff.test"), supabaseURL: nil, supabaseAnonKey: nil, webAppURL: nil)
            let client = BFFClient(config: config, transport: transport, tokens: tokens, kv: MemoryKeyValueStore(), isKnownOffline: { false })
            let auth = AuthSession(client: client, web: FakeWebAuthenticator(), kv: MemoryKeyValueStore(), coordinator: FakeSignOutCoordinator())
            await auth.start()
            #expect(auth.isAuthenticated)
            gone = auth
            goneClient = client
        }
        await Self.eventually("the session and its client are gone") { gone == nil && goneClient == nil }
        #expect(transport.requests.count == 1)
    }
}

extension AuthSessionTests.Bench {
    /// `revalidate()` with the backend answering `answer`.
    func revalidateTo(_ answer: JSONValue, status: Int = 200) async {
        transport.enqueue(.json(status, answer))
        await auth.revalidate()
    }
}
