// `AuthSession` when its trips and changes of account overlap or go wrong
// (docs/ios/port/03-services.md §3.4, §2.2a; 02-store.md §3.9, §3.10). The web
// reloads its page at each of these, so nothing there can overlap; here the
// client, the stores and what the screens watch have to end on one account.

import Foundation
import Synchronization
import Testing
@testable import TrackerKit
#if canImport(FoundationNetworking)
import FoundationNetworking
#endif

private let a = "did:plc:a"
private let b = "did:plc:b"
private let c = "did:plc:c"
private let home = "to.atpota.tracker://oauth/callback"

@MainActor struct AuthFaultTests {
    private typealias Stage = AuthSessionTests.Stage

    /// Launched as a, with b and c signed in here too, each token answering for its account.
    private func launched(_ held: @escaping @Sendable (HTTPRequest) async throws -> HTTPResponse? = { _ in nil }) async -> Stage {
        let rig = BFFRig(tokens: [a: "tok-a", b: "tok-b", c: "tok-c"], active: a) { request in
            if let answer = try await held(request) { return answer }
            switch request.path {
            case "/oauth/session":
                let did = ["tok-a": a, "tok-b": b, "tok-c": c][request.bearer ?? ""] ?? a
                return try MockTransport.Answer.json(BFFRig.session(did)).get()
            case "/oauth/login", "/oauth/step-up":
                return try MockTransport.Answer.json(["success": true, "authUrl": "https://pds.test/authorize"]).get()
            default:
                return try MockTransport.Answer.json(["success": true, "data": [:]]).get()
            }
        }
        rig.setAccounts([AccountEntry(did: b, handle: "b.test", lastUsed: 10), AccountEntry(did: c, handle: "c.test", lastUsed: 5)])
        let stage = Stage(rig)
        await stage.auth.start()
        await stage.auth.othersCheck?.value
        #expect(stage.auth.isAuthenticated && stage.auth.session?.did == a)
        return stage
    }

    private func until(_ holds: () -> Bool) async {
        for _ in 0 ..< 10_000 {
            if holds() { return }
            try? await Task.sleep(for: .milliseconds(1))
        }
        Issue.record("it never came")
    }

    /// The client, the stores, the pointer and the screens are all on `did`.
    private func isWhole(_ stage: Stage, _ did: String, sourceLocation: SourceLocation = #_sourceLocation) async {
        #expect(await stage.rig.client.session?.did == did, sourceLocation: sourceLocation)
        #expect(stage.rig.tokens.activeDid() == did, sourceLocation: sourceLocation)
        #expect(stage.auth.session?.did == did && stage.auth.isAuthenticated, sourceLocation: sourceLocation)
        #expect(stage.auth.accounts.filter(\.active).map(\.id) == [did], sourceLocation: sourceLocation)
        #expect(stage.coordinator.calls.last { $0.hasPrefix("switchStores") } == "switchStores(\(did))", sourceLocation: sourceLocation)
        #expect(!stage.auth.offline && !stage.auth.needsSignIn, sourceLocation: sourceLocation)
    }

    // MARK: Changes of account that overlap

    /// Two switches at once: the second one waits for the first to be over.
    @Test func twoSwitchesAtOnce() async {
        let stage = await launched()
        var within = 0
        stage.coordinator.onSwitch = { did in
            within += 1
            #expect(within == 1)
            #expect(await stage.rig.client.session?.did == did)
            for _ in 0 ..< 50 { await Task.yield() }
            #expect(await stage.rig.client.session?.did == did)
            within -= 1
        }
        let first = Task { await stage.auth.switchAccount(b) }
        let second = Task { await stage.auth.switchAccount(c) }
        #expect(await first.value == AccountSwitch(ok: true))
        #expect(await second.value == AccountSwitch(ok: true))
        await isWhole(stage, c)
    }

    @Test func aSignOutDuringASwitch() async {
        let stage = await launched()
        stage.coordinator.onSwitch = { _ in for _ in 0 ..< 50 { await Task.yield() } }
        let move = Task { await stage.auth.switchAccount(b) }
        await until { stage.coordinator.calls.contains("switchStores(did:plc:b)") }
        // It was a's sign-out: b isn't signed out for it.
        #expect(stage.auth.session?.did == a)
        #expect(await stage.auth.logout() == SignOutResult(ok: false))
        #expect(await move.value.ok)
        await isWhole(stage, b)
        #expect(stage.rig.tokens.tokenDids() == [a, b, c])
    }

    /// Sign out pressed twice signs out once: the account carried on as stays.
    @Test func signingOutTwiceAtOnce() async {
        let stage = await launched { request in
            if request.path == "/oauth/logout" { for _ in 0 ..< 50 { await Task.yield() } }
            return nil
        }
        let first = Task { await stage.auth.logout() }
        let second = Task { await stage.auth.logout() }
        #expect(await first.value == SignOutResult(ok: true, next: b))
        #expect(await second.value == SignOutResult(ok: true, next: b))
        #expect(stage.rig.net.requests.filter { $0.path == "/oauth/logout" }.map(\.bearer) == ["tok-a"])
        await isWhole(stage, b)
    }

    /// The account signed out of was the one a switch had just been told to go to.
    @Test func signingAnotherOutWhileMovingToIt() async {
        let stage = await launched()
        let move = Task { await stage.auth.switchAccount(b) }
        let out = Task { await stage.auth.signOutAccount(b) }
        #expect(await move.value.ok)
        #expect(await out.value == SignOutResult(ok: false))
        await isWhole(stage, b)
        #expect(!stage.coordinator.calls.contains("forgetAccountOnDevice(did:plc:b)"))
    }

    /// The person leaves the screen that asked: the change it started still ends whole.
    @Test func aSwitchWhoseCallerIsGone() async {
        let stage = await launched { request in
            guard request.bearer == "tok-b" else { return nil }
            try await Task.sleep(for: .milliseconds(5))
            return nil
        }
        let move = Task { await stage.auth.switchAccount(b) }
        await until { stage.rig.net.requests.last?.bearer == "tok-b" }
        move.cancel()
        #expect(await move.value == AccountSwitch(ok: true))
        await isWhole(stage, b)
    }

    // MARK: What the screens hear

    /// A refusal that comes in while the launch is telling the screens who is signed in.
    @Test func aRefusalDuringTheLaunch() async {
        for turns in 0 ..< 12 {
            let over = MockTransport.Answer.json(["authenticated": false, "code": "FRONTEND_SESSION_INVALID"], status: 401)
            let rig = BFFRig(.json(BFFRig.session(a)), over, over, tokens: [a: "tok-a"], active: a)
            let stage = Stage(rig)
            let launch = Task { await stage.auth.start() }
            let call = Task.detached {
                while await rig.client.session == nil { await Task.yield() }
                for _ in 0 ..< turns { await Task.yield() }
                _ = await rig.refusal { _ = try await rig.client.proxyCall(.GET, "x.y.z") }
            }
            await launch.value
            await call.value
            await until { stage.auth.needsSignIn }
            #expect(stage.auth.signInReason == .expired, "\(turns)")
        }
    }

    /// Signed in, but the check that followed got no answer: an earlier trip's error isn't this one's.
    @Test func anEarlierTripsError() async {
        let sheet = MockTransport.Answer.json(["authUrl": "https://pds.test/authorize"])
        let rig = BFFRig(sheet, sheet, .status(503), .status(200))
        let stage = Stage(rig)
        await stage.auth.start()
        stage.web.then(.address("\(home)?error=Denied"))
        await stage.auth.login("a.test")
        #expect(stage.auth.authError == "Denied" && !stage.auth.isAuthenticated)
        stage.web.then(.address("\(home)?session=tok-a&did=did%3Aplc%3Aa"))
        await stage.auth.login("a.test")
        #expect(stage.auth.isAuthenticated && stage.auth.offline && stage.auth.authError == nil)
    }

    /// Back online through a sign-in as the same account: the stores stay, and spaces are asked about again.
    @Test func backOnlineThroughASignIn() async {
        let rig = BFFRig(.offline, .json(["authUrl": "https://pds.test/authorize"]), .json(BFFRig.session(a)), tokens: [a: "tok-a"], active: a)
        let stage = Stage(rig)
        await stage.auth.start()
        #expect(stage.auth.offline)
        stage.web.then(.address("\(home)?session=tok-a2&did=did%3Aplc%3Aa"))
        await stage.auth.login("a.test")
        #expect(!stage.auth.offline && stage.coordinator.calls == ["signedIn(did:plc:a)", "spacesNeedRefresh"])
        for _ in 0 ..< 200 { await Task.yield() }
        #expect(stage.coordinator.calls == ["signedIn(did:plc:a)", "spacesNeedRefresh"])
    }

    /// A refused trip back to a session that is over signs the app out with
    /// the stores still on that account: the next sign-in, as someone else,
    /// moves them.
    @Test func someoneElseAfterASessionThatEnded() async {
        let sheet = MockTransport.Answer.json(["authUrl": "https://pds.test/authorize"])
        let rig = BFFRig(.json(BFFRig.session(a)), sheet, .json(["authenticated": false], status: 401), sheet, .json(BFFRig.session(b)), tokens: [a: "tok-a"], active: a)
        let stage = Stage(rig)
        await stage.auth.start()
        stage.web.then(.address("\(home)?error=Denied"))
        await stage.auth.login("a.test")
        #expect(!stage.auth.isAuthenticated && stage.auth.authError == "Denied" && !stage.auth.needsSignIn)
        #expect(stage.coordinator.calls.isEmpty)
        stage.web.then(.address("\(home)?session=tok-b&did=did%3Aplc%3Ab"))
        await stage.auth.login("b.test")
        await isWhole(stage, b)
    }

    /// Whoever asks finds the answer here once told, whoever else is reading it then.
    @Test func twoWhoAskAtOnce() async {
        let refusing = Mutex(false)
        let stage = await launched { request in
            guard request.path == "/oauth/session", refusing.withLock({ $0 }) else { return nil }
            return try MockTransport.Answer.json(["authenticated": false, "code": "FRONTEND_SESSION_INVALID"], status: 401).get()
        }
        for round in 0 ..< 30 {
            let over = round.isMultiple(of: 2)
            refusing.withLock { $0 = over }
            let asked = (0 ..< 3).map { _ in
                Task {
                    await stage.auth.revalidate()
                    return stage.auth.needsSignIn
                }
            }
            for ask in asked { #expect(await ask.value == over, "round \(round)") }
        }
    }

    // MARK: Signing out

    /// The warning about a clock was about the account it was given for.
    @Test func aClockWarningIsForItsAccount() async {
        let stage = await launched()
        stage.coordinator.clockSettles = false
        #expect(await stage.auth.logout() == SignOutResult(ok: false, reason: "clock"))
        #expect(await stage.auth.switchAccount(b).ok)
        #expect(await stage.auth.logout() == SignOutResult(ok: false, reason: "clock"))
        #expect(stage.auth.session?.did == b)
        stage.rig.device.pass(1)
        #expect(await stage.auth.logout().ok)
    }

    /// Pressed twice at once, neither loses the clock unwarned; meant, it does.
    @Test func aClockAndTwoPresses() async {
        let refused = SignOutResult(ok: false, reason: "clock")
        let stage = await launched()
        stage.coordinator.clockSettles = false
        let first = Task { await stage.auth.logout() }
        let second = Task { await stage.auth.logout() }
        #expect(await (first.value, second.value) == (refused, refused))
        stage.rig.device.pass(120)
        // Tasks begin in the order they are made; two `async let`s needn't.
        let press = Task { await stage.auth.logout() }
        let meant = Task { await stage.auth.logout(discardClock: true) }
        #expect(await (press.value, meant.value) == (refused, SignOutResult(ok: true, next: b)))
        await isWhole(stage, b)
    }

    // MARK: The sheet

    /// A sheet closed twice, a task cancelled under it: nothing moves and nothing is kept.
    @Test func aSheetSomebodyClosed() async {
        let stage = await launched()
        stage.web.then(.error(WebAuthError.cancelled))
        await stage.auth.login("b.test")
        #expect(stage.auth.authError == "access_denied")
        stage.web.then(.error(CancellationError()))
        #expect(await stage.auth.requestAccess(["x.y.z"]) == .cancelled)
        stage.web.then(.error(WebAuthError.cancelled))
        #expect(await stage.auth.requestAccess(["x.y.z"]) == .cancelled)
        #expect(stage.auth.session?.did == a && stage.rig.tokens.token(for: a) == "tok-a")
        #expect(stage.coordinator.calls.isEmpty)
        #expect(stage.asked.map { $0.prefix { $0 != " " } } == ["/oauth/login", "/oauth/step-up", "/oauth/step-up"])
    }

    /// Left before the host's page was found: nothing opens over whatever came next, and nothing is said.
    @Test func aTripGivenUp() async {
        let held = Held()
        let stage = await launched { request in
            if request.path == "/oauth/login" { await held.wait() }
            return nil
        }
        let trip = Task { await stage.auth.login("b.test") }
        await until { stage.rig.net.requests.last?.path == "/oauth/login" }
        trip.cancel()
        held.letGo()
        await trip.value
        #expect(stage.web.opened.isEmpty && stage.auth.authError == nil)
        await stillA(stage)
    }

    /// Two trips, the first one's host slow to be found: its sheet doesn't take the second one's place.
    @Test func aTripOvertaken() async {
        let held = Held()
        let stage = await launched { request in
            if request.url.absoluteString.contains("handle=slow.test") { await held.wait() }
            return nil
        }
        let slow = Task { await stage.auth.login("slow.test") }
        await until { stage.rig.net.requests.last?.path == "/oauth/login" }
        stage.web.then(.address("\(home)?session=tok-b&did=did%3Aplc%3Ab"))
        await stage.auth.login("b.test")
        held.letGo()
        await slow.value
        #expect(stage.web.opened.count == 1 && stage.auth.authError == nil)
        await isWhole(stage, b)
    }

    /// The system hands over any address of the app's scheme. Only the one the
    /// trip was sent to is an answer, whatever another one says it carries.
    @Test(arguments: [
        "to.atpota.tracker://elsewhere/callback", "to.atpota.tracker://oauth/callback/", "to.atpota.tracker://oauth/callback/x",
        "to.atpota.tracker:oauth/callback", "to.atpota.tracker://me@oauth/callback", "https://oauth/callback",
    ])
    func anotherAddress(_ address: String) async {
        let stage = await launched()
        stage.web.then(.address("\(address)?session=tok-b&did=did%3Aplc%3Aa"))
        await stage.auth.login("a.test")
        #expect(AuthWords.signInErrorWords(stage.auth.authError) == AuthWords.generic)
        stage.web.then(.address("\(address)?session=tok-b&did=did%3Aplc%3Aa"))
        guard case .failed = await stage.auth.requestAccess(["x.y.z"]) else { Issue.record("it was taken"); return }
        await stillA(stage)
        #expect(!stage.asked.contains { $0.hasPrefix("/oauth/session") && $0 != "/oauth/session tok-a" })
    }

    private func stillA(_ stage: Stage, sourceLocation: SourceLocation = #_sourceLocation) async {
        #expect(await stage.rig.client.session?.did == a, sourceLocation: sourceLocation)
        #expect(stage.rig.tokens.token(for: a) == "tok-a" && stage.rig.tokens.activeDid() == a, sourceLocation: sourceLocation)
        #expect(stage.auth.session?.did == a && stage.coordinator.calls.isEmpty, sourceLocation: sourceLocation)
    }

    /// An error from the system can carry the address it was about, with its session.
    @Test func anErrorThatCarriesAnAddress() async {
        let address = "\(home)?session=s3cr3t-token&did=did%3Aplc%3Aa"
        let error = NSError(domain: "WebKitErrorDomain", code: 102, userInfo: [
            "NSErrorFailingURLKey": URL(string: address)!, "NSErrorFailingURLStringKey": address,
            NSLocalizedDescriptionKey: "Frame load interrupted",
        ])
        let stage = await launched()
        stage.web.then(.error(error))
        await stage.auth.login("b.test")
        #expect(stage.auth.authError == "Frame load interrupted")
        stage.web.then(.error(error))
        #expect(await stage.auth.requestAccess(["x.y.z"]) == .failed(XRPCError(status: nil, code: nil, message: "Frame load interrupted")))
    }
}

/// An answer kept back until it is let go.
private final class Held: Sendable {
    private let isOpen = Mutex(false)

    func letGo() { isOpen.withLock { $0 = true } }

    func wait() async {
        while !isOpen.withLock({ $0 }) { try? await Task.sleep(for: .milliseconds(1)) }
    }
}
