// 03-services.md §5.2 rows 32 to 34 and 36, and check-shell's "auth · several
// accounts on one device (P9.1)" over the client.

import Foundation
import Synchronization
import Testing
@testable import TrackerKit

private let a = "did:plc:a"
private let b = "did:plc:b"
private let c = "did:plc:c"

/// A backend that answers each token's session check as it is told to.
private final class FakeBackend: Sendable {
    private let answers: Mutex<[String: MockTransport.Answer]>

    init(_ answers: [String: MockTransport.Answer]) {
        self.answers = Mutex(answers)
    }

    subscript(token: String) -> MockTransport.Answer? {
        get { answers.withLock { $0[token] } }
        set { answers.withLock { $0[token] = newValue } }
    }

    /// Everything but a session check goes through.
    @Sendable func answer(_ request: HTTPRequest) async throws -> HTTPResponse {
        guard request.path == "/oauth/session" else { return try MockTransport.Answer.json(["success": true, "data": [:]]).get() }
        return try (self[request.bearer ?? ""] ?? .json(["authenticated": false], status: 401)).get()
    }
}

struct BFFAccountsTests {
    /// Signed in as a (`tok-a`), with `tok-b` stored for b, listed.
    private func rig(_ more: [String: MockTransport.Answer] = [:], others: [String: String] = [:]) async -> (BFFRig, FakeBackend) {
        let backend = FakeBackend(["tok-a": .json(BFFRig.session(a, handle: "a.test")), "tok-b": .json(BFFRig.session(b, handle: "b.test"))]
            .merging(more) { $1 })
        let rig = BFFRig(tokens: ["did:plc:a": "tok-a", b: "tok-b"].merging(others) { $1 }, active: a, handler: backend.answer)
        rig.setAccounts([AccountEntry(did: b, handle: "b.test", lastUsed: 10)])
        #expect(await rig.client.initialize().session?.did == a)
        return (rig, backend)
    }

    private func bearers(_ rig: BFFRig) -> [String?] { rig.net.requests.dropFirst().map(\.bearer) }

    // MARK: Row 32

    @Test func row32NoRequest() async {
        let (rig, _) = await rig()
        #expect(await rig.client.switchTo(a) == AccountSwitch(ok: true, same: true))
        #expect(await rig.client.switchTo(nil) == AccountSwitch(ok: false, reason: .signedOut))
        #expect(await rig.client.switchTo("") == AccountSwitch(ok: false, reason: .signedOut))
        let before = rig.list
        #expect(await rig.client.switchTo("did:plc:zzz") == AccountSwitch(ok: false, reason: .signedOut))
        #expect(rig.list == before)
        #expect(bearers(rig).isEmpty)
    }

    @Test func row32ItsSessionStands() async {
        let (rig, _) = await rig()
        #expect(await rig.client.switchTo(b) == AccountSwitch(ok: true))
        #expect(rig.tokens.activeDid() == b && bearers(rig) == ["tok-b"])
        #expect(rig.net.requests.last?.timeout == 8)
        #expect(rig.entry(b)?.lastUsed == BFFRig.nowMs)
        // Only the pointer has moved: the client goes when it is told to.
        #expect(await rig.client.userDid == a)
        let result = await rig.client.open(b)
        #expect(result == InitializeResult(authenticated: true, session: BFFSessionInfo(did: b, handle: "b.test"), offline: false))
        #expect(await rig.client.sessionToken == "tok-b")
        #expect(bearers(rig) == ["tok-b"])
    }

    @Test(arguments: [503, 0, -1])
    func row32NoAnswer(_ status: Int) async {
        let (rig, backend) = await rig()
        backend["tok-b"] = status == 0 ? .offline : .status(503)
        rig.device.offline = status == -1
        #expect(await rig.client.switchTo(b) == AccountSwitch(ok: true, offline: true))
        #expect(rig.tokens.activeDid() == b && rig.tokens.token(for: b) == "tok-b")
        #expect(bearers(rig) == (status == -1 ? [] : ["tok-b"]))
        #expect(await rig.client.open(b) == InitializeResult(authenticated: true, session: BFFSessionInfo(did: b), offline: true))
    }

    /// Signed out of between the answer and the move: nothing moves.
    @Test func itsTokenGoesInBetween() async {
        let (rig, _) = await rig()
        #expect(await rig.client.switchTo(b).ok)
        rig.tokens.dropToken(for: b)
        #expect(await rig.client.open(b).session?.did == a)
        #expect(rig.tokens.activeDid() == a)
        #expect(await rig.client.sessionToken == "tok-a")
    }

    @Test func row32ItsSessionIsOver() async {
        let (rig, backend) = await rig()
        backend["tok-b"] = nil
        #expect(await rig.client.switchTo(b) == AccountSwitch(ok: false, reason: .signedOut))
        #expect(rig.tokens.activeDid() == a && rig.tokens.token(for: b) == nil)
        #expect(rig.entry(b) == AccountEntry(did: b, handle: "b.test", lastUsed: 10, signedOut: true))
        #expect(await rig.client.accounts().last?.signedIn == false)
    }

    @Test func row32ReauthAndAnotherAccount() async {
        let (rig, backend) = await rig()
        backend["tok-b"] = .json(BFFRig.session(b, handle: "b.test", missing: true))
        #expect(await rig.client.switchTo(b) == AccountSwitch(ok: false, reason: .reauth))
        #expect(rig.tokens.activeDid() == a && rig.tokens.token(for: b) == "tok-b")

        let (other, says) = await self.rig()
        let before = other.list
        says["tok-b"] = .json(BFFRig.session("did:plc:q"))
        #expect(await other.client.switchTo(b) == AccountSwitch(ok: false, reason: .signedOut))
        #expect(other.tokens.activeDid() == a && other.tokens.token(for: b) == "tok-b" && other.list == before)
    }

    // MARK: Row 33

    @Test func row33CheckAccounts() async {
        let (rig, _) = await rig(others: [c: "tok-c"])
        #expect(await rig.client.accounts().last
            == DeviceAccount(entry: AccountEntry(did: c), signedIn: true, active: false))
        await rig.client.checkAccounts()
        #expect(Set(bearers(rig)) == ["tok-b", "tok-c"] && bearers(rig).count == 2)
        #expect(rig.entry(b) == AccountEntry(did: b, handle: "b.test", lastUsed: 10))
        #expect(rig.tokens.tokenDids() == [a, b])
        #expect(await rig.client.accounts().map(\.id) == [a, b])
    }

    /// check-shell: one refused stays listed, one that didn't answer stays as it was.
    @Test func checkAccountsAsksAboutTheOthers() async {
        let d = "did:plc:d"
        let (rig, backend) = await rig(others: [c: "tok-c", d: "tok-d"])
        rig.setAccounts(rig.list + [AccountEntry(did: d, handle: "d.test", lastUsed: 5), AccountEntry(did: c, handle: "c.test", lastUsed: 4)])
        backend["tok-c"] = .offline
        backend["tok-b"] = .json(["authenticated": true, "user": ["did": .string(b), "displayName": "B"]])
        let (once, again) = await rig.client.twice { await $0.checkAccounts() }
        _ = await (once.value, again.value)
        #expect(bearers(rig).count == 3)
        #expect(rig.entry(b) == AccountEntry(did: b, handle: "b.test", displayName: "B", lastUsed: 10))
        #expect(rig.entry(d) == AccountEntry(did: d, handle: "d.test", lastUsed: 5, signedOut: true))
        #expect(rig.entry(c) == AccountEntry(did: c, handle: "c.test", lastUsed: 4))
        #expect(rig.tokens.tokenDids() == [a, b, c])

        let dark = BFFRig(tokens: [b: "tok-b"], backend: nil)
        await dark.client.checkAccounts()
        #expect(dark.net.requests.isEmpty)
    }

    // MARK: Row 34

    @Test func row34SignOutAndForget() async {
        let (rig, _) = await rig()
        #expect(await rig.client.forgetAccount(b) == false)
        #expect(await rig.client.forgetAccount(a) == false)
        #expect(await rig.client.forgetAccount("") == false)
        await rig.client.signOutAccount(a)
        #expect(bearers(rig).isEmpty && rig.tokens.token(for: a) == "tok-a")
        await rig.client.signOutAccount(b)
        #expect(bearers(rig) == ["tok-b"])
        #expect(rig.net.requests.last?.method == .POST && rig.net.requests.last?.url.absoluteString == "https://bff.test/oauth/logout")
        #expect(rig.tokens.token(for: b) == nil && rig.tokens.activeDid() == a && rig.entry(b)?.signedOut == true)
        #expect(await rig.client.forgetAccount(b))
        #expect(await rig.client.accounts().map(\.id) == [a])
    }

    // MARK: check-shell

    @Test func theListAndItsMarks() async {
        let (rig, _) = await rig()
        rig.setAccounts(rig.list + [AccountEntry(did: c, handle: "c.test", lastUsed: 3, signedOut: true)])
        let accounts = await rig.client.accounts()
        #expect(accounts.map(\.id) == [a, b, c])
        #expect(accounts.map(\.signedIn) == [true, true, false] && accounts.map(\.active) == [true, false, false])
        #expect(rig.kv.string(forKey: AccountList.key)?.contains("tok") == false)
        #expect(await rig.client.nextAccount()?.id == b)
        // A token from before the list, named by its cached profile.
        rig.tokens.setToken("tok-old", for: "did:plc:old")
        rig.kv.setString(#"{"session":{"did":"did:plc:old","handle":"old.test"}}"#, forKey: "tracker-backend-profile-did:plc:old")
        #expect(await rig.client.accounts().last
            == DeviceAccount(entry: AccountEntry(did: "did:plc:old", handle: "old.test"), signedIn: true, active: false))

        await rig.client.updateProfiles([:])
        await rig.client.updateProfiles([c: AccountProfile(handle: "c2.test", avatar: "https://cdn/c")])
        #expect(rig.entry(c) == AccountEntry(did: c, handle: "c2.test", avatar: "https://cdn/c", lastUsed: 3, signedOut: true))
    }

    @Test func aSessionRefusedAtLaunchCanBeForgotten() async {
        let rig = BFFRig(.json(["authenticated": false], status: 401), tokens: [a: "tok-a"], active: a)
        rig.setAccounts([AccountEntry(did: a, handle: "a.test", lastUsed: 1)])
        #expect(await rig.client.initialize().authenticated == false)
        #expect(await rig.client.accounts().map(\.active) == [false])
        #expect(await rig.client.forgetAccount(a))
        #expect(rig.list.isEmpty)
    }

    /// Everyone who watches the list hears of each write.
    @Test func theListIsFollowed() async {
        let (rig, _) = await rig()
        var updates = rig.client.accountUpdates.makeAsyncIterator()
        #expect(await updates.next()?.map(\.id) == [a, b])
        await rig.client.signOutAccount(b)
        #expect(await updates.next()?.map(\.signedIn) == [true, false])
        await rig.client.forgetAccount(b)
        #expect(await updates.next()?.map(\.id) == [a])
    }

    // MARK: Row 36

    @Test func row36AsTheirOwnAccount() async throws {
        let (rig, _) = await rig()
        let agent = rig.client.agent(as: b)
        try await agent.putRecord(repo: b, collection: "to.atpota.tracker.entry", rkey: "1", record: ["n": 1])
        let sent = try #require(rig.net.requests.last)
        #expect(rig.net.requests.count == 2 && sent.path == "/oauth/proxy" && sent.bearer == "tok-b" && sent.method == .POST)
        #expect(sent.headers["X-XRPC-Method"] == "com.atproto.repo.putRecord")
        #expect(sent.bodyJSON == ["repo": .string(b), "collection": "to.atpota.tracker.entry", "rkey": "1", "record": ["n": 1]])
        #expect(rig.tokens.activeDid() == a)
        _ = try await agent.uploadBlob(Data([1]), encoding: "image/jpeg")
        #expect(rig.net.requests.last?.bearer == "tok-b")
        // As the account the app is in, it is that account's call like any other.
        _ = try await rig.client.agent(as: a).query("a.b.c", params: [], atprotoProxy: nil)
        #expect(rig.net.requests.last?.bearer == "tok-a")

        await rig.client.signOutAccount(b)
        let sentSoFar = rig.net.requests.count
        let gone = XRPCError(status: nil, code: "ACCOUNT_CHANGED", message: "Signed out of that account.")
        #expect(await rig.refusal { try await agent.putRecord(repo: b, collection: "x", rkey: "1", record: [:]) } == gone)
        #expect(await rig.refusal { _ = try await agent.uploadBlob(Data(), encoding: nil) } == gone)
        #expect(await rig.refusal { _ = try await agent.queryOrdered("a.b.c", params: [], atprotoProxy: nil) } == gone)
        #expect(rig.net.requests.count == sentSoFar)
    }

    @Test func row36AnotherAccountsAnswerIsNotThisOnes() async throws {
        let rig = await BFFRig.signedIn(a, token: "tok-a", grants: BFFRig.grant(["x.y.z"]), others: [b: "tok-b"], missing: true)
        func write() async throws { try await rig.client.agent(as: b).putRecord(repo: b, collection: "x", rkey: "1", record: [:]) }
        rig.net.enqueue(.json(["success": true, "data": ["uri": "at://1", "cid": "c1"]]))
        #expect(try await rig.client.agent(as: b).putRecord(repo: b, collection: "x", rkey: "1", record: [:]) == WriteOutput(uri: "at://1", cid: "c1"))
        #expect(await rig.client.signInReason == .reauth)
        rig.net.enqueue(
            .json(["success": false, "error": "Invalid or expired session", "code": "FRONTEND_SESSION_INVALID"], status: 401),
            .json(["success": false, "error": "no", "code": "SCOPE_MISSING", "collection": "x.y.z", "base": false], status: 403),
            .json(["success": false, "error": "no", "code": "SCOPE_MISSING", "collection": "to.atpota.tracker.entry", "base": true], status: 403))
        #expect(await rig.refusal(write)
            == XRPCError(status: 401, code: "FRONTEND_SESSION_INVALID", message: "Invalid or expired session"))
        #expect(await rig.client.signInReason == .reauth)
        #expect(await rig.refusal(write)?.collection == "x.y.z")
        #expect(await rig.client.hasWriteAccess("x.y.z") == true)
        #expect(await rig.refusal(write)?.base == true)
        #expect(await rig.client.signInReason == .reauth)
        #expect(await rig.yields().isEmpty)
    }
}
