// A launch that doesn't wait for its session's check
// (docs/ios/port/03-services.md §2.2, "Opening ahead"; C-332; the web's
// `_openAhead`, `_settle` and `_afterCheck` in `oauth-client-backend.js`): what
// the client opens with, and that nothing carrying the token leaves before
// the answer.

import Foundation
import Synchronization
import Testing
@testable import TrackerKit

private typealias Gate = FakeStoreServices.Gate

/// A device whose last launch confirmed `did`'s session, opened again with
/// the check held.
private struct Launch {
    static let did = "did:plc:x", other = "did:plc:y"
    /// What the server says of a session in good order.
    static let session: JSONValue = .object(BFFRig.session(did, handle: "x.test", grants: BFFRig.base).objectValue!.merging([
        "capabilities": ["spaces": true, "groups": true, "terms": true, "email": true], "issuer": "https://pds.test",
        "terms": ["accepted": .int(Terms.version)], "email": ["held": true],
    ]) { $1 })
    static let over: MockTransport.Answer = .json(["authenticated": false, "code": "FRONTEND_SESSION_INVALID"], status: 401)

    let rig: BFFRig
    /// Opened, the check is answered with what `answer` was last given.
    let gate = Gate()
    private let said: Box

    private final class Box: Sendable {
        let answer = Mutex<MockTransport.Answer>(.json(Launch.session))
    }

    init(_ session: JSONValue = session, others: [String: String] = [:]) async {
        let box = Box(), gate = gate, kv = MemoryKeyValueStore()
        said = box
        // The launch before.
        let first = BFFRig(.json(session), tokens: [Self.did: "tok"], active: Self.did, kv: kv)
        #expect(await first.client.initialize().authenticated)
        rig = BFFRig(tokens: others.merging([Self.did: "tok"]) { $1 }, active: Self.did, kv: kv) { request in
            if request.path == "/oauth/session", request.bearer == "tok" {
                try await gate.wait()
                return try box.answer.withLock { $0 }.get()
            }
            if request.path == "/oauth/session" { return try MockTransport.Answer.json(BFFRig.session(Self.other)).get() }
            return try MockTransport.Answer.json(["success": true, "data": ["records": []]]).get()
        }
    }

    var client: BFFClient { rig.client }

    func answer(_ answer: MockTransport.Answer) {
        said.answer.withLock { $0 = answer }
        gate.open()
    }

    /// The app opens ahead wherever the client would let it.
    @discardableResult
    func open() async -> InitializeResult { await client.initialize { _, _ in true } }

    /// What has left the phone, the check aside.
    var sent: [String] { rig.net.requests.map(\.path).filter { $0 != "/oauth/session" } }

    /// What this device keeps of the session between launches.
    var profile: JSONObject? { rig.saved("tracker-backend-profile-\(Self.did)")?.objectValue }

    /// Lets whatever can go, go.
    func settle() async {
        for _ in 0 ..< 200 { await Task.yield() }
        try? await Task.sleep(for: .milliseconds(5))
    }

    /// One read through the host, and what came of it.
    func read(as did: String? = nil) -> Task<XRPCError?, Never> {
        Task { [client] in
            do {
                _ = try await client.agent(as: did ?? Self.did).listRecords(repo: Self.did, collection: "app.ethogram.number", limit: 1)
                return nil
            } catch { return XRPCError(error) }
        }
    }
}

@Suite struct LaunchAheadClientTests {
    private let did = Launch.did

    @Test func opensOnWhatTheLastAnswerLeft() async {
        let launch = await Launch()
        let result = await launch.open()
        #expect(result == InitializeResult(authenticated: true, session: BFFSessionInfo(did: did, handle: "x.test"), offline: false))
        let heard = await launch.client.heard()
        #expect(heard.can.spaces && heard.can.groups && heard.isEmailHeld && heard.termsAccepted == Terms.version)
        #expect(!heard.status.offline && !heard.status.needsSignIn)
        #expect(await launch.client.grants == BFFGrants(json: BFFRig.base))
        #expect(await launch.client.signInHost(of: did) == "pds.test")
        #expect(launch.rig.net.requests.count == 1 && launch.sent.isEmpty)
    }

    /// The rule is given what was kept, and its no is a launch that waits.
    @Test func asksWhetherItMay() async {
        let launch = await Launch(), heard = Mutex<[SavedSession]>([])
        let opening = Task {
            await launch.client.initialize { _, saved in
                heard.withLock { $0.append(saved) }
                return false
            }
        }
        await launch.settle()
        #expect(heard.withLock { $0 } == [SavedSession(did: did, termsAccepted: Terms.version)])
        #expect(await launch.client.session == nil)
        launch.answer(.json(Launch.session))
        #expect(await opening.value.authenticated)
        #expect(launch.rig.net.requests.count == 1)
    }

    /// An answer that is in before this device's copy is read goes the
    /// ordinary way: a session that is over shows the sign-in.
    @Test func anAnswerThatComesFirstIsTaken() async {
        let launch = await Launch(), reading = Gate()
        let opening = Task { await launch.client.initialize { _, _ in (try? await reading.wait()) != nil } }
        launch.answer(Launch.over)
        await launch.settle()
        reading.open()
        #expect(await opening.value == InitializeResult(authenticated: false))
        #expect(await launch.client.sessionToken == nil)
        #expect(launch.rig.tokens.token(for: did) == nil)
    }

    @Test func holdsEveryCallUntilTheAnswer() async throws {
        let launch = await Launch()
        await launch.open()
        let client = launch.client, did = did
        let calls: [Task<Void, Never>] = [
            Task { _ = await launch.read().value },
            Task { _ = try? await client.agent(as: did).putRecord(repo: did, collection: "app.ethogram.entry", rkey: "1", record: [:]) },
            Task { _ = try? await client.uploadBlob(Data([1]), encoding: "image/png", as: did) },
            Task { _ = try? await client.requestAccess(collections: ["a.b.c"]) },
            Task { _ = try? await client.emailChoices(as: did) },
            Task { _ = try? await client.groupSession("did:plc:crew", as: did) },
            Task { _ = await client.settledToken(as: did) },
            Task { _ = await client.settled(as: did) },
            Task { _ = await client.canDelete(did) },
            Task { _ = await client.deletionSession(did) },
        ]
        await launch.settle()
        #expect(launch.rig.net.requests.map(\.path) == ["/oauth/session"])
        launch.answer(.json(Launch.session))
        for call in calls { await call.value }
        #expect(Set(launch.sent) == ["/oauth/proxy", "/oauth/upload-blob", "/oauth/step-up", "/account/email", "/groups/session"])
        #expect(await launch.client.settledToken(as: did) == "tok")
    }

    /// So does one made before the app has opened, while this device's copy is
    /// read or where the launch waits for the answer anyway.
    @Test(arguments: [true, false], ["stands", "over", "no answer"])
    func holdsACallMadeBeforeTheAppIsOpen(_ opens: Bool, _ said: String) async {
        let launch = await Launch(), reading = Gate(), isOver = said == "over"
        let opening = Task {
            await launch.client.initialize { _, _ in
                try? await reading.wait()
                return opens
            }
        }
        await launch.settle()
        let read = launch.read(), token = Task { await launch.client.settledToken(as: did) }
        await launch.settle()
        #expect(launch.sent.isEmpty)
        reading.open()
        await launch.settle()
        #expect(launch.sent.isEmpty)
        launch.answer(isOver ? Launch.over : said == "stands" ? .json(Launch.session) : .offline)
        #expect(await opening.value.authenticated == (opens || !isOver))
        #expect(await (read.value == nil) == !isOver)
        #expect(await token.value == (isOver ? nil : "tok"))
        #expect(launch.sent == (isOver ? [] : ["/oauth/proxy"]))
    }

    /// A call refused here looks as the server's own refusal does, so the
    /// outbox keeps its op and waits for a sign-in.
    @Test func sendsNothingOfASessionThatIsOver() async {
        let launch = await Launch()
        await launch.open()
        let read = launch.read(), settled = Task { await launch.client.settled(as: did) }, token = Task { await launch.client.settledToken() }
        await launch.settle()
        launch.answer(Launch.over)
        let heard = (read: await read.value, settled: await settled.value, token: await token.value)
        #expect(heard.read == .sessionEnded && !heard.settled && heard.token == nil)
        #expect(launch.sent.isEmpty)
        // The app stays on the account, whose queue waits.
        let status = await launch.client.status()
        #expect(status.needsSignIn && status.signInReason == .expired && !status.offline && status.session?.did == did)
        #expect(launch.rig.tokens.token(for: did) == "tok")

        // And the next launch hears it before it opens.
        let next = BFFRig(Launch.over, tokens: [did: "tok"], active: did, kv: launch.rig.kv), asked = Mutex<[SavedSession]>([])
        let result = await next.client.initialize { _, saved in
            asked.withLock { $0.append(saved) }
            return !saved.hasEnded
        }
        #expect(!result.authenticated && asked.withLock { $0 } == [SavedSession(did: did, hasEnded: true, termsAccepted: Terms.version)])
    }

    /// Confirmed again, the profile no longer says that it ended.
    @Test func aSessionThatStandsAgainOpensAheadAgain() async {
        let launch = await Launch()
        await launch.open()
        launch.answer(Launch.over)
        _ = await launch.client.settled(as: did)
        #expect(launch.profile?["ended"] == true)
        launch.answer(.json(Launch.session))
        #expect(await !launch.client.revalidate().needsSignIn)
        #expect(launch.profile?["ended"] == nil)
    }

    /// A launch offline from then on, as one that had waited would be.
    @Test(arguments: [.offline, .status(503), .status(429)] as [MockTransport.Answer])
    func noAnswerIsAnOfflineLaunch(_ answer: MockTransport.Answer) async {
        let launch = await Launch()
        await launch.open()
        let read = launch.read()
        await launch.settle()
        #expect(await !launch.client.offline)
        #expect(launch.sent.isEmpty)
        launch.answer(answer)
        #expect(await read.value == nil)
        let status = await launch.client.status()
        #expect(status.session?.did == did && status.offline && !status.needsSignIn && launch.sent == ["/oauth/proxy"])
    }

    /// The server still holds the session, and its host wants the account
    /// signed in again: that is a session, and everything goes.
    @Test(arguments: [.json(BFFRig.session(Launch.did, missing: true)), .json(["authenticated": false, "code": "OAUTH_SESSION_MISSING"], status: 401)]
        as [MockTransport.Answer])
    func aHostThatWantsASignInIsNoEnd(_ answer: MockTransport.Answer) async {
        let launch = await Launch()
        await launch.open()
        let read = launch.read()
        await launch.settle()
        launch.answer(answer)
        #expect(await read.value == nil)
        #expect(launch.sent == ["/oauth/proxy"])
    }

    @Test func anAccountDeletedElsewhereIsHeardOf() async {
        let launch = await Launch()
        await launch.open()
        let read = launch.read()
        await launch.settle()
        launch.answer(.json(["success": false, "authenticated": false, "code": "DATA_DELETED"], status: 401))
        #expect(await read.value == .sessionEnded)
        #expect(await launch.client.deletedAccounts() == [did])
        #expect(await !launch.client.needsSignIn)
        #expect(launch.sent.isEmpty)
    }

    /// Asked again meanwhile, it is the same request.
    @Test func sharesTheLaunchsCheck() async {
        let launch = await Launch()
        await launch.open()
        let again = Task { await launch.client.revalidate() }
        await launch.settle()
        #expect(launch.rig.net.requests.count == 1)
        launch.answer(.json(Launch.session))
        #expect(await again.value.session?.handle == "x.test")
        #expect(launch.rig.net.requests.count == 1)
    }

    /// What the answer says of the terms is for the next launch: nothing comes
    /// up over the page already there.
    @Test func termsThatHaveComeDueWaitForTheNextLaunch() async {
        let launch = await Launch()
        await launch.open()
        launch.answer(.json(.object(Launch.session.objectValue!.merging(["terms": ["accepted": 0]]) { $1 })))
        #expect(await launch.client.settled(as: did))
        #expect(await launch.client.termsAccepted == Terms.version)
        #expect(launch.profile?["terms"] == ["accepted": 0])
    }

    // MARK: Leaving in the gap

    /// The sign-out is the one thing that doesn't wait, and what waited for the
    /// account never leaves, whatever the answer then says.
    @Test func aSignOutSendsNothingElse() async {
        let launch = await Launch()
        await launch.open()
        let read = launch.read(), settled = Task { await launch.client.settled(as: did) }
        await launch.settle()
        #expect(await launch.client.signOut() == nil)
        #expect(await read.value?.code == "ACCOUNT_CHANGED")
        #expect(await !settled.value)
        launch.answer(.json(Launch.session))
        await launch.settle()
        #expect(launch.sent == ["/oauth/logout"])
        // Nothing the launch wrote, or the answer would write, stays.
        #expect(launch.profile == nil && launch.rig.tokens.token(for: did) == nil)
        #expect(launch.rig.entry(did)?.signedOut == true)
        #expect(await launch.client.session == nil)
        #expect(await !launch.client.needsSignIn)
    }

    /// An answer that arrives while the sign-out is on its way lets nothing go.
    @Test func anAnswerDuringTheSignOutLetsNothingGo() async {
        let launch = await Launch(), leaving = Gate()
        let rig = BFFRig(tokens: [did: "tok"], active: did, kv: launch.rig.kv) { request in
            if request.path == "/oauth/logout" { try await leaving.wait() }
            if request.path == "/oauth/session" { try await launch.gate.wait() }
            return try MockTransport.Answer.json(Launch.session).get()
        }
        let did = did
        _ = await rig.client.initialize { _, _ in true }
        let read = Task { await rig.refusal { _ = try await rig.client.agent(as: did).listRecords(repo: did, collection: "app.ethogram.number", limit: 1) } }
        await launch.settle()
        let out = Task { await rig.client.signOut() }
        await launch.settle()
        launch.gate.open()
        #expect(await read.value == .sessionEnded)
        leaving.open()
        _ = await out.value
        #expect(rig.net.requests.map(\.path) == ["/oauth/session", "/oauth/logout"])
        #expect(launch.profile == nil)
    }

    /// Moved to another account: that one's calls go at once, and the one left's
    /// are dropped, though its token is still here.
    @Test func aSwitchLeavesNothingOfTheOldAccounts() async {
        let launch = await Launch(others: [Launch.other: "tok-y"])
        await launch.open()
        let read = launch.read()
        await launch.settle()
        #expect(await launch.client.switchTo(Launch.other).ok)
        _ = await launch.client.open(Launch.other)
        #expect(await read.value?.code == "ACCOUNT_CHANGED")
        #expect(launch.sent.isEmpty)
        #expect(await launch.read(as: Launch.other).value == nil)
        #expect(launch.rig.net.requests.last?.bearer == "tok-y")
        launch.answer(Launch.over)
        await launch.settle()
        #expect(await launch.client.session?.did == Launch.other)
        #expect(await !launch.client.needsSignIn)
        #expect(launch.profile?["ended"] == nil)
    }

    /// Signed in again to the same account before the answer: the new session
    /// is the one that is sent.
    @Test func aSignInMeanwhileTakesItsPlace() async {
        let launch = await Launch()
        let did = did
        let rig = BFFRig(tokens: [did: "tok"], active: did, kv: launch.rig.kv) { request in
            if request.path == "/oauth/session", request.bearer == "tok" {
                try await launch.gate.wait()
                return try Launch.over.get()
            }
            return try MockTransport.Answer.json(request.path == "/oauth/session" ? Launch.session : ["success": true, "data": ["records": []]]).get()
        }
        _ = await rig.client.initialize { _, _ in true }
        let read = Task { _ = try? await rig.client.agent(as: did).listRecords(repo: did, collection: "app.ethogram.number", limit: 1) }
        await launch.settle()
        let back = await rig.client.completeSignIn(callbackURL: URL(string: "app.ethogram://oauth/callback?session=tok-2&did=\(did)")!)
        #expect(back.authenticated)
        await read.value
        launch.gate.open()
        await launch.settle()
        #expect(rig.net.requests.filter { $0.path == "/oauth/proxy" }.map(\.bearer) == ["tok-2"])
        #expect(await !rig.client.needsSignIn)
        #expect(await rig.client.sessionToken == "tok-2")
    }
}
