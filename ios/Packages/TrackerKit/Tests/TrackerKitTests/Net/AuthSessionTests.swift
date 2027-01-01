// 03-services.md §5.2 rows 31 and 35 (designs, no JS counterpart), and what
// `hooks/useAuth.js` does around them: the launch, a sign-in, a sign-out, the
// status it follows.

import Foundation
import Synchronization
import Testing
@testable import TrackerKit

private let a = "did:plc:a"
private let b = "did:plc:b"
private let me = "did:plc:me"
private let home = "app.ethogram://oauth/callback"

@MainActor struct AuthSessionTests {
    /// An `AuthSession` with its parts in hand.
    struct Stage {
        let rig: BFFRig
        let web = FakeWebAuthenticator()
        let coordinator = FakeCoordinator()
        let auth: AuthSession
        /// How many requests a launch sends: its own, and one for each other
        /// session kept here.
        private let launch: Int

        @MainActor init(_ rig: BFFRig) {
            self.rig = rig
            launch = max(1, rig.tokens.tokenDids().count)
            auth = AuthSession(client: rig.client, web: web, kv: rig.kv, coordinator: coordinator, clock: rig.device)
        }

        /// Requests past the launch's, as `path bearer`.
        var asked: [String] {
            rig.net.requests.dropFirst(launch).map { "\($0.path) \($0.bearer ?? "-")" }
        }
    }

    /// Launched as a, with `tok-b` stored for b, listed (rows 32 to 35).
    private func launched(_ more: MockTransport.Answer..., alone: Bool = false) async -> Stage {
        let rig = BFFRig(.json(BFFRig.session(a, handle: "a.test")), tokens: alone ? [a: "tok-a"] : [a: "tok-a", b: "tok-b"], active: a)
        if !alone {
            rig.setAccounts([AccountEntry(did: b, handle: "b.test", lastUsed: 10)])
            // The launch asks about the others too, once.
            rig.net.enqueue(.json(BFFRig.session(b, handle: "b.test")))
        }
        for answer in more { rig.net.enqueue(answer) }
        let stage = Stage(rig)
        await stage.auth.start()
        await stage.auth.othersCheck?.value
        #expect(stage.auth.isAuthenticated && stage.auth.session?.did == a && stage.asked.isEmpty)
        return stage
    }

    /// Waits for what a stream brings.
    private func until(_ sourceLocation: SourceLocation = #_sourceLocation, _ holds: () -> Bool) async {
        for _ in 0 ..< 10_000 {
            if holds() { return }
            try? await Task.sleep(for: .milliseconds(1))
        }
        Issue.record("it never came", sourceLocation: sourceLocation)
    }

    // MARK: The launch

    @Test func launchesSignedIn() async {
        let stage = Stage(BFFRig(.json(BFFRig.session(a, handle: "a.test")), tokens: [a: "tok-a"], active: a))
        #expect(!stage.auth.isReady && !stage.auth.hadSession)
        async let first: Void = stage.auth.start()
        async let second: Void = stage.auth.start()
        _ = await (first, second)
        #expect(stage.rig.net.requests.count == 1)
        #expect(stage.auth.isReady && stage.auth.isAuthenticated && stage.auth.hadSession)
        #expect(stage.auth.session == BFFSessionInfo(did: a, handle: "a.test"))
        #expect(!stage.auth.offline && !stage.auth.needsSignIn && stage.auth.signInReason == nil && stage.auth.authError == nil)
        #expect(stage.auth.accounts.map(\.id) == [a])
        #expect(stage.rig.kv.string(forKey: "tracker-had-session") == "1")
        // The boot binds the stores; nothing here does.
        #expect(stage.coordinator.calls.isEmpty)
    }

    @Test func launchesSignedOut() async {
        let kv = MemoryKeyValueStore()
        kv.setString("1", forKey: "tracker-had-session")
        let stage = Stage(BFFRig(.json(["authenticated": false], status: 401), tokens: [a: "tok-a"], active: a, kv: kv))
        #expect(stage.auth.hadSession)
        await stage.auth.start()
        #expect(stage.auth.isReady && !stage.auth.isAuthenticated && stage.auth.session == nil && !stage.auth.hadSession)
        #expect(kv.string(forKey: "tracker-had-session") == nil)

        let dark = Stage(BFFRig(backend: nil))
        await dark.auth.start()
        #expect(dark.auth.isReady && dark.auth.authError == "VITE_BACKEND_URL is not set.")
    }

    @Test func launchesWithTheGrantGone() async {
        let stage = Stage(BFFRig(.json(BFFRig.session(a, missing: true)), tokens: [a: "tok-a"], active: a))
        await stage.auth.start()
        #expect(stage.auth.isAuthenticated && stage.auth.needsSignIn && stage.auth.signInReason == .reauth)
    }

    @Test func comesBackFromOffline() async {
        let stage = Stage(BFFRig(.offline, tokens: [a: "tok-a"], active: a))
        await stage.auth.start()
        #expect(stage.auth.isAuthenticated && stage.auth.offline)
        // Still no answer.
        stage.rig.net.enqueue(.status(503))
        await stage.auth.revalidate()
        #expect(stage.auth.offline && stage.coordinator.calls.isEmpty)
        stage.rig.net.enqueue(.json(BFFRig.session(a, handle: "a.test")))
        stage.auth.connectivityRestored()
        await until { !stage.auth.offline }
        #expect(stage.auth.session?.handle == "a.test")
        // Asked for once, however the news came.
        for _ in 0 ..< 200 { await Task.yield() }
        #expect(stage.coordinator.calls == ["spacesNeedRefresh"])
        // Online, neither asks again.
        stage.auth.connectivityRestored()
        stage.auth.didBecomeActive()
        for _ in 0 ..< 200 { await Task.yield() }
        #expect(stage.rig.net.requests.count == 3)
    }

    @Test func comesBackInFront() async {
        let stage = Stage(BFFRig(.offline, .json(BFFRig.session(a)), tokens: [a: "tok-a"], active: a))
        await stage.auth.start()
        stage.auth.didBecomeActive()
        await until { !stage.auth.offline }
        #expect(stage.rig.net.requests.count == 2)
    }

    /// A refusal in the middle of anything reaches the screens.
    @Test func followsTheClient() async {
        let stage = await launched(alone: true), over = MockTransport.Answer.json(["authenticated": false, "code": "FRONTEND_SESSION_INVALID"], status: 401)
        // The call's answer, and the session check's after it.
        stage.rig.net.enqueue(over, over)
        _ = await stage.rig.refusal { _ = try await stage.rig.client.proxyCall(.GET, "a.b.c") }
        await until { stage.auth.needsSignIn }
        #expect(stage.auth.isAuthenticated && stage.auth.signInReason == .expired && stage.auth.session?.did == a)
        // The list too.
        await stage.rig.client.updateProfiles([a: AccountProfile(displayName: "Alex")])
        await until { stage.auth.accounts.first?.entry.displayName == "Alex" }
    }

    // MARK: Signing in

    @Test func signsIn() async {
        let rig = BFFRig(.json(["authUrl": "https://pds.test/authorize"]), .json(BFFRig.session(me, handle: "me.test")))
        let stage = Stage(rig)
        await stage.auth.start()
        #expect(stage.auth.isReady && !stage.auth.isAuthenticated)
        stage.web.then(.address("\(home)?session=tok-new&did=did%3Aplc%3Ame"))
        await stage.auth.login("me.test", redirectPath: "/profile/did:plc:mira")
        #expect(stage.web.opened == ["https://pds.test/authorize"] && stage.web.callbacks == [.customScheme("app.ethogram")])
        #expect(stage.auth.isAuthenticated && stage.auth.session == BFFSessionInfo(did: me, handle: "me.test"))
        #expect(stage.auth.authError == nil && stage.auth.hadSession && stage.auth.accounts.map(\.id) == [me])
        #expect(rig.tokens.token(for: me) == "tok-new")
        // Nothing was bound, so the boot binds it.
        #expect(stage.coordinator.calls == ["signedIn(did:plc:me)"])
    }

    @Test func aSignInThatFails() async {
        let consent = "This account's server can't be asked to show its consent page, so the app can't sign in to it this way."
        let rig = BFFRig(
            .json(["success": false, "code": "NATIVE_CONSENT_UNSUPPORTED", "error": .string(consent)], status: 400),
            .offline,
            .json(["authUrl": "https://pds.test/authorize"]), .json(["authUrl": "https://pds.test/authorize"]),
            .json(["authUrl": "https://pds.test/authorize"]))
        let stage = Stage(rig)
        await stage.auth.start()
        await stage.auth.login("me.test")
        #expect(stage.auth.authError == consent && stage.web.opened.isEmpty)
        await stage.auth.login("me.test")
        #expect(stage.auth.authError == "network request failed")
        stage.web.then(.error(WebAuthError.cancelled))
        await stage.auth.login("me.test")
        #expect(stage.auth.authError == "access_denied")
        stage.web.then(.error(WebAuthError.failed("No window")))
        await stage.auth.login("me.test")
        #expect(stage.auth.authError == "No window")
        stage.web.then(.address("\(home)?error=Denied"))
        await stage.auth.login("me.test")
        #expect(stage.auth.authError == "Denied" && !stage.auth.isAuthenticated)

        let dark = Stage(BFFRig(backend: nil))
        await dark.auth.login("me.test")
        #expect(dark.auth.authError == "VITE_BACKEND_URL is not set.")
    }

    /// Signing in again as the account you're in: nothing to swap.
    @Test func signsInAgain() async {
        let stage = await launched(.json(["authenticated": false, "code": "FRONTEND_SESSION_INVALID"], status: 401), alone: true)
        await stage.auth.revalidate()
        #expect(stage.auth.needsSignIn && stage.auth.signInReason == .expired)
        stage.rig.net.enqueue(.json(["authUrl": "https://pds.test/authorize"]), .json(BFFRig.session(a)))
        stage.web.then(.address("\(home)?session=tok-a2&did=did%3Aplc%3Aa"))
        await stage.auth.login(a)
        #expect(!stage.auth.needsSignIn && stage.auth.signInReason == nil && stage.rig.tokens.token(for: a) == "tok-a2")
        #expect(stage.coordinator.calls == ["signedIn(did:plc:a)"])
    }

    /// What the server then says of the terms (D-40) is asked at the next
    /// launch, never over what is open; another account is asked on its own.
    @Test func theTermsComeUpOnlyAsAnAccountOpens() async {
        func due(_ did: String) -> MockTransport.Answer { .json(TermsSessionTests.session(did, held: true)) }
        let stage = await launched()
        #expect(stage.auth.termsAccepted == nil)
        stage.rig.net.enqueue(.json(["authUrl": "https://pds.test/authorize"]), due(a))
        stage.web.then(.address("\(home)?session=tok-a2&did=did%3Aplc%3Aa"))
        await stage.auth.login(a)
        #expect(stage.auth.session?.did == a && stage.auth.termsAccepted == nil && stage.auth.contact.isHeld)
        stage.rig.net.enqueue(due(b))
        await stage.auth.switchAccount(b)
        #expect(stage.auth.session?.did == b && stage.auth.termsAccepted == 0)
        stage.rig.net.enqueue(.status(200), .json(BFFRig.session(a)))
        await stage.auth.logout()
        #expect(stage.auth.termsAccepted == nil)
    }

    /// Signing in as someone else adds them and moves the app to them.
    @Test func addsAnAccount() async {
        let stage = await launched(.json(["authUrl": "https://pds.test/authorize"]), .json(BFFRig.session(me, handle: "me.test")), alone: true)
        stage.web.then(.address("\(home)?session=tok-new&did=did%3Aplc%3Ame"))
        stage.coordinator.onSwitch = { did in
            // The client is the next account's before the stores are.
            #expect(await stage.rig.client.session?.did == did)
        }
        await stage.auth.login("me.test")
        #expect(stage.coordinator.calls == ["signedIn(did:plc:me)", "switchStores(did:plc:me)"])
        #expect(stage.auth.session?.did == me && stage.auth.accounts.map(\.id).sorted() == [a, me])
        #expect(stage.rig.tokens.token(for: a) == "tok-a" && stage.rig.tokens.activeDid() == me)
    }

    // MARK: Row 31, asking for access

    private let fm = ["fm.teal.alpha.feed.play"]

    @Test func row31Already() async {
        let stage = await launched(.json(["success": true, "already": true]), alone: true)
        #expect(await stage.auth.requestAccess(fm) == .already)
        #expect(stage.web.opened.isEmpty && stage.asked == ["/oauth/step-up tok-a"])
    }

    @Test func row31Granted() async {
        let rig = BFFRig(.json(BFFRig.session(me, grants: BFFRig.base)), .json(["success": true, "authUrl": "https://pds.test/authorize"]),
                         .json(BFFRig.session(me, grants: BFFRig.grant(fm))), tokens: [me: "tok"], active: me)
        let stage = Stage(rig)
        await stage.auth.start()
        #expect(await stage.auth.hasWriteAccess(fm) == false)
        stage.web.then(.address("\(home)?session=tok-new&did=did%3Aplc%3Ame"))
        #expect(await stage.auth.requestAccess(fm) == .granted)
        #expect(rig.tokens.token(for: me) == "tok-new" && stage.asked == ["/oauth/step-up tok", "/oauth/session tok-new"])
        #expect(await stage.auth.hasWriteAccess(fm) == true)
        #expect(stage.auth.isAuthenticated && stage.coordinator.calls == ["signedIn(did:plc:me)"])
    }

    @Test func row31Refused() async {
        let stage = await launched(.json(["success": true, "authUrl": "https://pds.test/authorize"]), .json(BFFRig.session(a)), alone: true)
        stage.web.then(.address(
            "\(home)?error=You+signed+in+as+a+different+account.+Nothing+changed%3B+try+again+with+the+account+you+use+here."))
        #expect(await stage.auth.requestAccess(fm)
            == .refused("You signed in as a different account. Nothing changed; try again with the account you use here."))
        #expect(stage.asked == ["/oauth/step-up tok-a", "/oauth/session tok-a"])
        #expect(stage.auth.isAuthenticated && stage.auth.authError == nil)
    }

    @Test func row31CancelledAndFailed() async {
        let sheet = MockTransport.Answer.json(["success": true, "authUrl": "https://pds.test/authorize"])
        let stage = await launched(sheet, alone: true)
        stage.web.then(.error(WebAuthError.cancelled))
        #expect(await stage.auth.requestAccess(fm) == .cancelled)
        #expect(stage.asked == ["/oauth/step-up tok-a"])

        stage.rig.net.enqueue(.json(["success": false, "code": "SCOPE_PENDING", "error": "wait", "retryAfter": 600], status: 409))
        guard case .failed(let pending) = await stage.auth.requestAccess(fm) else { Issue.record("not refused"); return }
        #expect(pending.retryAfter == 600 && pending.code == "SCOPE_PENDING")

        stage.rig.net.enqueue(sheet)
        stage.web.then(.error(WebAuthError.failed("No window")))
        #expect(await stage.auth.requestAccess(fm) == .failed(XRPCError(status: nil, code: nil, message: "No window")))
        // An address that says nothing.
        stage.rig.net.enqueue(sheet, .json(BFFRig.session(a)))
        stage.web.then(.address(home))
        #expect(await stage.auth.requestAccess(fm) == .failed(XRPCError(status: nil, code: nil, message: "")))
        stage.rig.net.enqueue(.offline)
        guard case .failed(let offline) = await stage.auth.requestAccess(fm) else { Issue.record("not refused"); return }
        #expect(offline.status == nil)
    }

    // MARK: Signing in as a group

    private let crew = "did:plc:crew"

    private func start(_ redirect: String = home) -> MockTransport.Answer {
        .json(["success": true, "data": ["authUrl": "https://groups.test/authorize", "group": .string(crew), "redirect_uri": .string(redirect)]])
    }

    private func held(_ signedIn: Bool) -> MockTransport.Answer {
        .json(["success": true, "data": ["signedIn": .bool(signedIn), "scope": .null]])
    }

    /// Nothing of the person's own session moved.
    private func isAsItWas(_ stage: Stage, sourceLocation: SourceLocation = #_sourceLocation) {
        #expect(stage.auth.isAuthenticated && stage.auth.session?.did == a && !stage.auth.needsSignIn && stage.auth.authError == nil, sourceLocation: sourceLocation)
        #expect(stage.rig.tokens.token(for: a) == "tok-a" && stage.rig.tokens.activeDid() == a, sourceLocation: sourceLocation)
        #expect(stage.coordinator.calls.isEmpty, sourceLocation: sourceLocation)
    }

    @Test func groupSignInDone() async {
        let stage = await launched(start(), held(true), alone: true)
        stage.web.then(.address("\(home)?group-signin=done&group=did%3Aplc%3Acrew"))
        #expect(await stage.auth.signInAsGroup("crew.groups.test", as: a) == .signedIn)
        #expect(stage.asked == ["/groups/login tok-a", "/groups/session tok-a"])
        // The sheet the app's own sign-in uses, and no word of a consent page.
        #expect(stage.web.opened == ["https://groups.test/authorize"] && stage.web.callbacks == [stage.rig.client.config.nativeCallback])
        let sent = stage.rig.net.requests.dropFirst().map(\.url.absoluteString)
        #expect(sent == ["https://bff.test/groups/login?group=crew.groups.test&redirect_uri=app.ethogram%3A%2F%2Foauth%2Fcallback",
                         "https://bff.test/groups/session?group=did%3Aplc%3Acrew"])
        isAsItWas(stage)
    }

    @Test func groupSignInDenied() async {
        let stage = await launched(start(), held(false), start(), held(false), alone: true)
        stage.web.then(.address("\(home)?group-signin=failed&error=You+signed+in%0Aas+someone+else."))
        #expect(await stage.auth.signInAsGroup(crew, as: a) == .refused("You signed in as someone else."))
        stage.web.then(.address("\(home)?group-signin=failed"))
        #expect(await stage.auth.signInAsGroup(crew, as: a) == .refused(""))
        isAsItWas(stage)
    }

    /// The return is a hint: only the server knows.
    @Test func groupSignInForged() async {
        let stage = await launched(start(), held(false), start(), held(true), start(), held(false), alone: true)
        stage.web.then(.address("\(home)?group-signin=done&group=did%3Aplc%3Aother&error=Send+money"))
        #expect(await stage.auth.signInAsGroup(crew, as: a) == .refused(""))
        stage.web.then(.address("\(home)?group-signin=failed&error=No"))
        #expect(await stage.auth.signInAsGroup(crew, as: a) == .signedIn)
        // Somebody's own session on it signs nobody in.
        stage.web.then(.address("\(home)?session=tok-evil&did=did%3Aplc%3Aevil&signin=x&group-signin=done"))
        #expect(await stage.auth.signInAsGroup(crew, as: a) == .refused(""))
        #expect(stage.asked.allSatisfy { $0.hasSuffix(" tok-a") } && stage.asked.count == 6)
        #expect(stage.rig.tokens.token(for: "did:plc:evil") == nil && stage.auth.accounts.map(\.id) == [a])
        isAsItWas(stage)
    }

    @Test func groupSignInClosed() async {
        let stage = await launched(start(), held(false), start(), held(true), start(), .offline, alone: true)
        for expected in [AtGroupSignIn.cancelled, .signedIn, .cancelled] {
            // Closed; closed once they had approved; and nobody to ask.
            stage.web.then(.error(WebAuthError.cancelled))
            #expect(await stage.auth.signInAsGroup(crew, as: a) == expected)
        }
        isAsItWas(stage)
    }

    @Test func groupSignInFailed() async {
        // A server that would end it on the website opens no sheet, nor one that doesn't say.
        let stage = await launched(start("https://app.test"), .json(["success": true, "data": ["authUrl": "https://groups.test/authorize", "group": .string(crew)]]),
                                   .json(["success": false, "error": "That group could not be found", "code": "GroupNotFound"], status: 404), .offline, alone: true)
        for _ in 0 ..< 2 {
            #expect(await stage.auth.signInAsGroup(crew, as: a) == .failed(XRPCError(status: nil, code: nil, message: "Couldn\u{2019}t sign in as the group.")))
        }
        guard case .failed(let unknown) = await stage.auth.signInAsGroup(crew, as: a) else { Issue.record("not refused"); return }
        #expect(unknown.code == "GroupNotFound" && unknown.status == 404)
        guard case .failed(let offline) = await stage.auth.signInAsGroup(crew, as: a) else { Issue.record("not refused"); return }
        #expect(offline.status == nil && stage.web.opened.isEmpty)
        // A sheet that didn't open, and a return nobody can confirm.
        stage.rig.net.enqueue(start(), start(), .status(503))
        stage.web.then(.error(WebAuthError.failed("No window")))
        #expect(await stage.auth.signInAsGroup(crew, as: a) == .failed(XRPCError(status: nil, code: nil, message: "No window")))
        stage.web.then(.address("\(home)?group-signin=done"))
        guard case .failed = await stage.auth.signInAsGroup(crew, as: a) else { Issue.record("not refused"); return }
        #expect(stage.web.opened.count == 2 && stage.rig.net.unused == 0)
        isAsItWas(stage)
    }

    /// Another trip begun, or the caller gone, before the sheet: it never opens.
    @Test func groupSignInOvertaken() async {
        let (gate, open) = AsyncStream.makeStream(of: Void.self)
        let rig = BFFRig(tokens: [a: "tok-a"], active: a) { [start = start(), held = held(true)] request in
            switch request.path {
            case "/oauth/session": return try MockTransport.Answer.json(BFFRig.session(a)).get()
            case "/groups/session": return try held.get()
            default:
                for await _ in gate { break }
                return try start.get()
            }
        }
        let stage = Stage(rig)
        await stage.auth.start()
        let first = Task { await stage.auth.signInAsGroup(crew, as: a) }
        await until { rig.net.requests.count == 2 }
        let second = Task { await stage.auth.signInAsGroup(crew, as: a) }
        await until { rig.net.requests.count == 3 }
        stage.web.then(.address("\(home)?group-signin=done"))
        open.finish()
        #expect(await first.value == .cancelled)
        #expect(await second.value == .signedIn && stage.web.opened.count == 1)
        let gone = Task { await stage.auth.signInAsGroup(crew, as: a) }
        gone.cancel()
        #expect(await gone.value == .cancelled && stage.web.opened.count == 1)
    }

    /// The account changes under the trip: before the sheet it is given up, and
    /// after it the session is asked for as the account it is, and none of it
    /// is said in the next one's.
    @Test(arguments: [true, false]) func groupSignInAfterASwitch(_ isEarly: Bool) async {
        let (gate, open) = AsyncStream.makeStream(of: Void.self)
        let rig = BFFRig(tokens: [a: "tok-a", b: "tok-b"], active: a) { [start = start(), held = held(true)] request in
            switch request.path {
            case "/oauth/session": return try MockTransport.Answer.json(BFFRig.session(request.bearer == "tok-a" ? a : b)).get()
            case isEarly ? "/groups/login" : "/groups/session":
                for await _ in gate { break }
                return try (isEarly ? start : held).get()
            default: return try start.get()
            }
        }
        rig.setAccounts([AccountEntry(did: b, handle: "b.test", lastUsed: 10)])
        let stage = Stage(rig)
        await stage.auth.start()
        await stage.auth.othersCheck?.value
        if !isEarly { stage.web.then(.address("\(home)?group-signin=done")) }
        let trip = Task { await stage.auth.signInAsGroup(crew, as: a) }
        await until { rig.net.requests.contains { $0.path == (isEarly ? "/groups/login" : "/groups/session") } }
        #expect(await stage.auth.switchAccount(b).ok && stage.auth.session?.did == b)
        open.finish()
        #expect(await trip.value == .cancelled && stage.web.opened.count == (isEarly ? 0 : 1))
        #expect(rig.net.requests.filter { $0.path.hasPrefix("/groups/") }.allSatisfy { $0.bearer == "tok-a" })
        #expect(rig.tokens.activeDid() == b)
    }

    // MARK: Row 35, several accounts

    @Test func row35Pending() async {
        let stage = await launched()
        stage.coordinator.left = ChangesLeft(pending: 2, unkept: 1)
        #expect(await stage.auth.changesLeft() == ChangesLeft(pending: 2, unkept: 1))
        #expect(await stage.auth.switchAccount(b) == AccountSwitch(ok: false, reason: .pending, pending: 2, unkept: 1))
        #expect(stage.asked.isEmpty && stage.coordinator.calls == ["flushPending", "flushPending"])
        #expect(stage.auth.session?.did == a)
    }

    @Test func row35LeavesThemPending() async {
        let stage = await launched(.json(BFFRig.session(b, handle: "b.test", missing: false)))
        stage.coordinator.left = ChangesLeft(pending: 2)
        var opened: [String] = []
        stage.auth.openPath = { opened.append($0) }
        stage.coordinator.onSwitch = { did in
            #expect(await stage.rig.client.userDid == did)
            #expect(opened.isEmpty)
        }
        #expect(await stage.auth.switchAccount(b, leavePending: true) == AccountSwitch(ok: true))
        #expect(stage.asked == ["/oauth/session tok-b"])
        #expect(stage.coordinator.calls == ["switchStores(did:plc:b)"])
        #expect(stage.auth.session == BFFSessionInfo(did: b, handle: "b.test") && stage.auth.isAuthenticated && stage.auth.hadSession)
        #expect(stage.auth.accounts.map(\.active) == [true, false] && stage.auth.accounts.first?.id == b)
        #expect(stage.rig.tokens.activeDid() == b && opened == ["/"])
    }

    @Test func aSwitchLandsWhereItWasAsked() async {
        let stage = await launched(.json(BFFRig.session(b)), .json(BFFRig.session(a)), .json(BFFRig.session(b)))
        var opened: [String] = []
        stage.auth.openPath = { opened.append($0) }
        #expect(await stage.auth.switchAccount(b, to: "/challenge/did:plc:a/3k").ok)
        #expect(await stage.auth.switchAccount(a, to: "//evil.example").ok)
        #expect(await stage.auth.switchAccount(b, to: "https://evil.example").ok)
        #expect(opened == ["/challenge/did:plc:a/3k", "/", "/"])
    }

    @Test func row35ItDoesNotMove() async {
        for (answer, reason) in [(MockTransport.Answer.json(["authenticated": false], status: 401), AccountSwitch.Reason.signedOut),
                                 (.json(BFFRig.session(b, missing: true)), .reauth)] {
            let stage = await launched(answer)
            #expect(await stage.auth.switchAccount(b) == AccountSwitch(ok: false, reason: reason))
            #expect(stage.coordinator.calls == ["flushPending"])
            #expect(stage.auth.session?.did == a && !stage.auth.needsSignIn)
            #expect(stage.auth.accounts.last?.signedIn == (reason == .reauth))
        }
        let stage = await launched()
        #expect(await stage.auth.switchAccount(a) == AccountSwitch(ok: true, same: true))
        #expect(await stage.auth.switchAccount("") == AccountSwitch(ok: true, same: true))
        #expect(stage.coordinator.calls.isEmpty && stage.asked.isEmpty)
    }

    /// No answer moves it too, onto what this device knows of that account:
    /// nothing of the last one's session comes along.
    @Test func switchesOffline() async {
        let stage = await launched(.json(["authenticated": false, "code": "OAUTH_SESSION_MISSING"], status: 401))
        await stage.auth.revalidate()
        #expect(stage.auth.needsSignIn)
        stage.rig.device.offline = true
        #expect(await stage.auth.switchAccount(b) == AccountSwitch(ok: true, offline: true))
        #expect(stage.auth.offline && !stage.auth.needsSignIn && stage.auth.signInReason == nil)
        #expect(stage.auth.session == BFFSessionInfo(did: b))
        #expect(stage.coordinator.calls == ["flushPending", "switchStores(did:plc:b)"])
        for _ in 0 ..< 200 { await Task.yield() }
        #expect(stage.auth.offline && stage.auth.session?.did == b && stage.coordinator.calls.count == 2)
    }

    @Test func row35SignsAnotherOut() async {
        let stage = await launched()
        stage.coordinator.clocks = [b]
        #expect(await stage.auth.signOutAccount(b) == SignOutResult(ok: false, reason: "clock"))
        #expect(stage.asked.isEmpty && stage.coordinator.calls.isEmpty)
        stage.rig.net.enqueue(.status(200))
        #expect(await stage.auth.signOutAccount(b, discardClock: true) == SignOutResult(ok: true))
        #expect(stage.asked == ["/oauth/logout tok-b"] && stage.coordinator.takeCalls() == ["forgetAccountOnDevice(did:plc:b)"])
        #expect(stage.auth.accounts.map(\.signedIn) == [true, false])
        #expect(await stage.auth.signOutAccount(a) == SignOutResult(ok: false))
        #expect(await stage.auth.signOutAccount("") == SignOutResult(ok: false))

        #expect(await stage.auth.forgetAccount(a) == .refused)
        #expect(stage.coordinator.calls.isEmpty)
        #expect(await stage.auth.forgetAccount(b) == .forgotten)
        #expect(stage.coordinator.calls == ["erase(did:plc:b)"] && stage.auth.accounts.map(\.id) == [a])
    }

    @Test func checksTheOthers() async {
        let stage = await launched(.json(["authenticated": false], status: 401))
        await stage.auth.checkAccounts()
        #expect(stage.auth.accounts.map(\.signedIn) == [true, false] && stage.auth.session?.did == a)
    }

    // MARK: Signing out

    @Test func row35CarriesOn() async {
        let stage = await launched(.status(200), .json(BFFRig.session(b, handle: "b.test")))
        #expect(await stage.auth.logout() == SignOutResult(ok: true, next: b))
        #expect(stage.coordinator.calls == ["settleLocalClock", "resetAfterSignOut(true)", "switchStores(did:plc:b)"])
        #expect(stage.asked == ["/oauth/logout tok-a", "/oauth/session tok-b"])
        #expect(stage.auth.hadSession && stage.auth.isAuthenticated && stage.auth.session?.did == b)
        #expect(stage.auth.accounts.map(\.signedIn) == [true, false])
    }

    @Test func row35Alone() async {
        let stage = await launched(.status(200), alone: true)
        #expect(await stage.auth.logout() == SignOutResult(ok: true))
        #expect(stage.coordinator.calls == ["settleLocalClock", "resetAfterSignOut(false)"])
        #expect(!stage.auth.hadSession && !stage.auth.isAuthenticated && stage.auth.session == nil && stage.auth.isReady)
        #expect(stage.auth.accounts.map(\.signedIn) == [false])
        #expect(await stage.auth.changesLeft() == ChangesLeft())
        #expect(stage.coordinator.calls.count == 2)
    }

    /// The account it would carry on as turns out to be signed out too.
    @Test func theNextSessionIsOver() async {
        let stage = await launched(.status(200), .json(["authenticated": false], status: 401))
        #expect(await stage.auth.logout() == SignOutResult(ok: true))
        #expect(stage.coordinator.calls == ["settleLocalClock", "resetAfterSignOut(true)"])
        #expect(!stage.auth.isAuthenticated && !stage.auth.hadSession)
    }

    @Test func aClockOnlyThisDeviceHas() async {
        let refused = SignOutResult(ok: false, reason: "clock")
        let stage = await launched(alone: true)
        stage.coordinator.clockSettles = false
        #expect(await stage.auth.logout() == refused)
        #expect(stage.auth.isAuthenticated && stage.asked.isEmpty)
        // The end of a double press comes before the warning can be read, and
        // is told nothing again.
        stage.rig.device.pass(0.5)
        #expect(await stage.auth.logout() == SignOutResult(ok: false))
        // A minute later it is a first press again.
        stage.rig.device.pass(60)
        #expect(await stage.auth.logout() == refused)
        stage.rig.device.pass(59)
        stage.rig.net.enqueue(.status(200))
        #expect(await stage.auth.logout() == SignOutResult(ok: true))

        let meant = await launched(.status(200), alone: true)
        meant.coordinator.clockSettles = false
        #expect(await meant.auth.logout(discardClock: true) == SignOutResult(ok: true))
    }

    /// Changes this phone can't keep are lost with the session: it refuses
    /// until as many were accepted, and lets go of nothing before.
    @Test func changesOnlyMemoryHolds() async {
        let refused = SignOutResult(ok: false, reason: "unkept", unkept: 2)
        let stage = await launched(alone: true)
        var closed = 0
        stage.auth.beforeLeaving = { closed += 1 }
        stage.coordinator.left = ChangesLeft(pending: 3, unkept: 2)
        #expect(await stage.auth.unkeptChanges() == 2)
        #expect(await stage.auth.logout() == refused)
        #expect(await stage.auth.logout(losing: 1) == refused)
        #expect(await stage.auth.logout(discardClock: true) == refused)
        #expect(stage.auth.isAuthenticated && stage.asked.isEmpty && closed == 0)
        stage.rig.net.enqueue(.status(200))
        #expect(await stage.auth.logout(losing: 2) == SignOutResult(ok: true))
        #expect(!stage.auth.isAuthenticated && closed == 1)
    }

    /// Those only waiting to be sent stay on the phone, and it goes at once.
    @Test func changesThePhoneKeeps() async {
        let stage = await launched(.status(200), alone: true)
        stage.coordinator.left = ChangesLeft(pending: 3)
        #expect(await stage.auth.logout() == SignOutResult(ok: true))
    }
}
