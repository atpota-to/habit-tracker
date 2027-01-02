// 03-services.md §5.2 rows 1 to 30, and §5.1's backend rows. Rows 32 to 34 and
// 36 are BFFAccountsTests; 31 and 35 AuthSessionTests.

import Foundation
import Synchronization
import Testing
@testable import TrackerKit
#if canImport(FoundationNetworking)
import FoundationNetworking
#endif

private let x = "did:plc:x"
private let fm = "fm.teal.alpha.feed.play"
private let profileKey = "tracker-backend-profile-did:plc:x"

struct BFFClientTests {
    // MARK: §5.1

    @Test func proxyQueryAddress() async throws {
        let rig = await BFFRig.signedIn()
        rig.net.enqueue(.json(["success": true, "data": ["records": []]]))
        let page = try await rig.client.agent.listRecords(repo: "did:plc:alex", collection: "app.ethogram.entry")
        #expect(page == ListRecordsOutput())
        let request = try #require(rig.net.requests.last)
        #expect(request.url.absoluteString
            == "https://bff.test/oauth/proxy?repo=did%3Aplc%3Aalex&collection=app.ethogram.entry&limit=100")
        #expect(request.method == .GET && request.body == nil)
        #expect(request.headers == ["Authorization": "Bearer tok", "X-XRPC-Method": "com.atproto.repo.listRecords"])
        #expect(request.timeout == nil)
    }

    @Test func loginAddress() async throws {
        let url = try await BFFRig().client.loginURL(handle: "alice.bsky.social")
        #expect(url.absoluteString
            == "https://bff.test/oauth/login?handle=alice.bsky.social&redirect_uri=app.ethogram%3A%2F%2Foauth%2Fcallback")
        let https = BFFRig(callback: URL(string: "https://app.example/oauth/native")!)
        #expect(try await https.client.loginURL(handle: "alice.bsky.social").absoluteString
            == "https://bff.test/oauth/login?handle=alice.bsky.social&redirect_uri=https%3A%2F%2Fapp.example%2Foauth%2Fnative")
        // A backend given with trailing slashes, and none.
        #expect(try await BFFRig(backend: "https://bff.test//").client.loginURL(handle: "a").absoluteString
            .hasPrefix("https://bff.test/oauth/login?handle=a&"))
        let none = BFFRig(backend: nil)
        #expect(await none.refusal { _ = try await none.client.loginURL(handle: "a") }?.message == "VITE_BACKEND_URL is not set.")
    }

    @Test func uploadBody() async throws {
        let rig = await BFFRig.signedIn()
        rig.net.enqueue(.json(["success": true, "data": ["blob": ["size": 9]]]), .json(["success": true, "data": [:]]))
        let answer = try await rig.client.agent.uploadBlob(Data([0, 1, 2, 250, 251, 252, 253, 254, 255]), encoding: nil)
        #expect(answer == ["blob": ["size": 9]])
        let request = try #require(rig.net.requests.last)
        #expect(request.url.absoluteString == "https://bff.test/oauth/upload-blob" && request.method == .POST)
        #expect(request.bodyText == #"{"blob":"AAEC+vv8/f7/","encoding":"application/octet-stream"}"#)
        #expect(request.headers == ["Authorization": "Bearer tok", "Content-Type": "application/json"])
        _ = try await rig.client.uploadBlob(Data([1]), encoding: "image/png")
        #expect(rig.net.requests.last?.bodyText == #"{"blob":"AQ==","encoding":"image/png"}"#)
    }

    // MARK: The launch, rows 1 to 9

    @Test func row1NoBackend() async {
        let rig = BFFRig(tokens: [x: "tok"], active: x, backend: nil)
        #expect(await rig.client.initialize() == InitializeResult(authenticated: false))
        #expect(await rig.client.authError == "VITE_BACKEND_URL is not set.")
        #expect(rig.net.requests.isEmpty)
        // Nor does a trip leave anything.
        _ = await rig.client.completeSignIn(callbackURL: URL(string: "app.ethogram://oauth/callback?session=abc&did=did:plc:y")!)
        #expect(rig.tokens.tokenDids() == [x] && rig.net.requests.isEmpty)
    }

    @Test func row2AFreshSignIn() async throws {
        let rig = BFFRig(.json([
            "success": true, "authenticated": true, "oauthSessionMissing": false, "capabilities": ["spaces": true],
            "user": ["did": "did:plc:x", "handle": "x.test", "displayName": "X", "avatar": "a", "followersCount": 3],
        ]))
        let result = await rig.client.completeSignIn(
            callbackURL: URL(string: "app.ethogram://oauth/callback?session=abc&did=did:plc:x")!)
        let session = BFFSessionInfo(did: x, sub: x, handle: "x.test", displayName: "X", avatar: "a")
        #expect(result == InitializeResult(authenticated: true, session: session, offline: false))
        #expect(rig.tokens.token(for: x) == "abc" && rig.tokens.activeDid() == x)
        #expect(await rig.client.session == session)
        #expect(await rig.client.capabilities.spaces)
        #expect(await rig.client.authError == nil)
        #expect(rig.kvKeys.contains(profileKey))
        #expect(rig.list == [AccountEntry(did: x, handle: "x.test", displayName: "X", avatar: "a", lastUsed: BFFRig.nowMs)])
        let request = try #require(rig.net.requests.first)
        #expect(rig.net.requests.count == 1 && request.method == .GET && request.timeout == 8)
        #expect(request.url.absoluteString == "https://bff.test/oauth/session" && request.headers == ["Authorization": "Bearer abc"])
        // The token is in the token store alone.
        #expect(rig.kvKeys.allSatisfy { !(rig.kv.string(forKey: $0) ?? "").contains("abc") })
    }

    @Test func row3ARefusedTrip() async {
        let rig = BFFRig()
        let result = await rig.client.completeSignIn(callbackURL: URL(string: "app.ethogram://oauth/callback?error=access_denied")!)
        #expect(result == InitializeResult(authenticated: false))
        #expect(await rig.client.authError == "access_denied")
        #expect(rig.net.requests.isEmpty)
    }

    @Test func row4AStaleError() async {
        let rig = BFFRig(.json(BFFRig.session(x)), tokens: [x: "tok"], active: x)
        let result = await rig.client.completeSignIn(callbackURL: URL(string: "app.ethogram://oauth/callback?error=access_denied")!)
        #expect(result.authenticated)
        #expect(await rig.client.authError == nil)
        #expect(rig.net.requests.map(\.bearer) == ["tok"])
    }

    @Test func row5KnownOffline() async {
        // Nothing cached.
        let bare = BFFRig(tokens: [x: "tok"], active: x, offline: true)
        #expect(await bare.client.initialize()
            == InitializeResult(authenticated: true, session: BFFSessionInfo(did: x), offline: true))
        #expect(await bare.client.capabilities == BFFCapabilities())
        #expect(await bare.client.status() == AuthStatus(offline: true, session: BFFSessionInfo(did: x)))
        #expect(bare.net.requests.isEmpty)
        #expect(bare.entry(x)?.lastUsed == BFFRig.nowMs)

        // This account's cached profile.
        let kv = MemoryKeyValueStore()
        kv.setString(#"{"session":{"did":"did:plc:x","sub":"did:plc:x","handle":"x.test"},"capabilities":{"spaces":true}}"#, forKey: profileKey)
        let cached = BFFRig(tokens: [x: "tok"], active: x, offline: true, kv: kv)
        #expect(await cached.client.initialize().session == BFFSessionInfo(did: x, handle: "x.test"))
        #expect(await cached.client.capabilities.spaces)
        #expect(await cached.client.grants == nil)

        // A profile that names someone else says nothing about who this is.
        kv.setString(#"{"session":{"did":"did:plc:y","handle":"y.test"},"capabilities":{"spaces":true}}"#, forKey: profileKey)
        let other = BFFRig(tokens: [x: "tok"], active: x, offline: true, kv: kv)
        #expect(await other.client.initialize().session == BFFSessionInfo(did: x))
    }

    @Test(arguments: [500, 503, 408, 429, 0])
    func row6NoAnswer(_ status: Int) async {
        let answer: MockTransport.Answer = status == 0 ? .offline
            : .json(["success": false, "code": "VALIDATION_TRANSIENT_ERROR"], status: status)
        let rig = BFFRig(answer, tokens: [x: "tok"], active: x)
        #expect(await rig.client.initialize()
            == InitializeResult(authenticated: true, session: BFFSessionInfo(did: x), offline: true))
        #expect(rig.net.requests.count == 1)
        #expect(rig.tokens.token(for: x) == "tok")
    }

    @Test(arguments: [401, 200])
    func rows7And8TheSessionIsOver(_ status: Int) async {
        let answer: JSONValue = status == 401 ? ["code": "FRONTEND_SESSION_INVALID", "authenticated": false] : ["authenticated": false]
        for listed in [true, false] {
            let rig = BFFRig(.json(answer, status: status), tokens: [x: "tok"], active: x)
            rig.kv.setString(#"{"session":{"did":"did:plc:x"}}"#, forKey: profileKey)
            if listed { rig.setAccounts([AccountEntry(did: x, handle: "x.test", lastUsed: 5)]) }
            #expect(await rig.client.initialize() == InitializeResult(authenticated: false))
            #expect(rig.tokens.tokenDids().isEmpty && rig.tokens.activeDid() == nil)
            #expect(await rig.client.userDid == x)
            #expect(await rig.client.sessionToken == nil)
            #expect(rig.kvKeys == (listed ? ["tracker-accounts"] : []))
            let entry = AccountEntry(did: x, handle: "x.test", lastUsed: 5, signedOut: true)
            #expect(await rig.client.accounts() == (listed ? [DeviceAccount(entry: entry, signedIn: false, active: false)] : []))
        }
    }

    @Test func row9TheGrantIsGone() async {
        let rig = await BFFRig.signedIn(missing: true)
        #expect(await rig.client.needsSignIn)
        #expect(await rig.client.signInReason == .reauth)
        #expect(await rig.yields().isEmpty)
    }

    @Test func nobodySignedIn() async {
        let rig = BFFRig()
        #expect(await rig.client.initialize() == InitializeResult(authenticated: false))
        // A pointer with no token behind it.
        let lost = BFFRig(active: x)
        #expect(await lost.client.initialize() == InitializeResult(authenticated: false))
        #expect(rig.net.requests.isEmpty && lost.net.requests.isEmpty)
    }

    /// An answer missing what it should hold. Our server always says
    /// `authenticated`, yes or no: without it somebody else answered, and
    /// nobody is signed out by it, nor anything of theirs dropped.
    @Test func thinAnswers() async {
        for answer in [MockTransport.Answer.json([:]), .text("<html>", status: 401), .status(401), .status(400),
                       .json(["authenticated": "false"], status: 401), .json(["code": "DATA_DELETED"], status: 401)] {
            let rig = BFFRig(answer, tokens: [x: "tok"], active: x)
            let result = await rig.client.initialize()
            #expect(result.authenticated && result.offline == true && rig.tokens.token(for: x) == "tok")
            #expect(await rig.client.deletedAccounts() == [])
        }
        let rig = BFFRig(.json(["authenticated": true, "grants": "none", "capabilities": ["spaces": "yes"]]), tokens: [x: "tok"], active: x)
        #expect(await rig.client.initialize().session == BFFSessionInfo(did: x))
        #expect(await rig.client.grants == nil)
        #expect(await rig.client.capabilities.spaces == false)
    }

    /// What the backend can serve is as it said, now and at the next launch
    /// with no connection.
    @Test func capabilitiesAreKept() async throws {
        let answers: [(said: JSONValue, can: BFFCapabilities)] = [
            (["spaces": true], BFFCapabilities(spaces: true)), (["spaces": false], BFFCapabilities()), ([:], BFFCapabilities()),
            (["spaces": true, "accountDeletion": true], BFFCapabilities(spaces: true, accountDeletion: true)),
            // Groups. Only a server's own false says the sign-in lacks their
            // grants; one from before it said so, or that couldn't tell, has them.
            (["spaces": true, "groups": true, "groupHost": "groups.test", "groupGrant": false],
             BFFCapabilities(spaces: true, groups: true, groupHost: "groups.test", groupGrant: false)),
            (["spaces": true, "groups": true, "groupHost": .null, "groupGrant": .null], BFFCapabilities(spaces: true, groups: true)),
            (["terms": true, "email": true], BFFCapabilities(terms: true, email: true)), (["terms": 1, "email": "yes"], BFFCapabilities()),
            (["groups": 1, "groupHost": "", "groupGrant": 0], BFFCapabilities()), (["groups": "yes", "groupHost": 7], BFFCapabilities()),
        ]
        for (said, can) in answers {
            var session = BFFRig.session(x).objectValue ?? [:]
            session["capabilities"] = said
            let rig = BFFRig(.json(.object(session)), tokens: [x: "tok"], active: x)
            #expect(await rig.client.initialize().offline == false)
            #expect(await rig.client.capabilities == can, "\(said)")
            let later = BFFRig(tokens: [x: "tok"], active: x, offline: true, kv: rig.kv)
            #expect(await later.client.initialize().offline == true)
            #expect(await later.client.capabilities == can, "\(said)")
            #expect(try BFFCapabilities(json: TrackerJSON.decode(Data(can.json.stringify().utf8))) == can)
        }
    }

    /// Groups live in spaces: neither alone will do.
    @Test func whatTakesGroups() {
        #expect(BFFCapabilities(spaces: true, groups: true, groupGrant: false).takesGroups)
        #expect(!BFFCapabilities(spaces: true).takesGroups && !BFFCapabilities(groups: true).takesGroups && !BFFCapabilities().takesGroups)
    }

    // MARK: Asking again, row 10

    @Test func row10Revalidate() async {
        func asked(_ answer: MockTransport.Answer) async -> (AuthStatus, [AuthStatus], BFFRig) {
            let rig = await BFFRig.signedIn()
            rig.net.enqueue(answer)
            let status = await rig.client.revalidate()
            return (status, await rig.yields(), rig)
        }
        let session = BFFSessionInfo(did: x)
        let reauth = AuthStatus(needsSignIn: true, signInReason: .reauth, session: session)
        let expired = AuthStatus(needsSignIn: true, signInReason: .expired, session: session)

        var (status, yields, rig) = await asked(.json(["authenticated": false, "code": "OAUTH_SESSION_MISSING"], status: 401))
        #expect(status == reauth && yields == [reauth])
        for refusal in [401, 400] {
            (status, yields, _) = await asked(.json(["authenticated": false], status: refusal))
            #expect(status == expired && yields == [expired])
            (status, yields, _) = await asked(.status(refusal))
            #expect(status == AuthStatus(session: session) && yields.isEmpty)
        }
        (status, yields, _) = await asked(.status(503))
        #expect(status == AuthStatus(session: session) && yields.isEmpty)
        (status, yields, _) = await asked(.offline)
        #expect(status == AuthStatus(session: session) && yields.isEmpty)
        (status, yields, rig) = await asked(.json(BFFRig.session(x, handle: "new.test")))
        #expect(status == AuthStatus(session: BFFSessionInfo(did: x, handle: "new.test")) && yields == [status])
        #expect(rig.net.requests.map(\.path) == ["/oauth/session", "/oauth/session", "/oauth/logout"])

        // A session that is over keeps its token.
        let over = await BFFRig.signedIn()
        over.net.enqueue(.json(["authenticated": false], status: 401))
        await over.client.revalidate()
        #expect(over.tokens.token(for: x) == "tok")
        #expect(await over.client.sessionToken == "tok")

        let none = BFFRig()
        #expect(await none.client.revalidate() == AuthStatus())
        #expect(none.net.requests.isEmpty)
    }

    @Test func row10TwoAtOnceShareOneRequest() async {
        let (gate, open) = AsyncStream.makeStream(of: Void.self)
        let asked = Mutex(0)
        let rig = BFFRig(tokens: [x: "tok"], active: x) { _ in
            let n = asked.withLock { $0 += 1; return $0 }
            if n == 2 { for await _ in gate { break } }
            return try MockTransport.Answer.json(BFFRig.session(x)).get()
        }
        _ = await rig.client.initialize()
        let (first, second) = await rig.client.twice { await $0.revalidate() }
        open.yield()
        #expect(await first.value == AuthStatus(session: BFFSessionInfo(did: x)))
        #expect(await second.value == AuthStatus(session: BFFSessionInfo(did: x)))
        #expect(rig.net.requests.count == 2)
        // The next one asks again.
        await rig.client.revalidate()
        #expect(rig.net.requests.count == 3)
    }

    // MARK: Refusals and successes, rows 11 to 19

    /// - Parameter check: what the session check says, which is asked once
    ///   when a call is told that the session is over.
    private func proxy(_ rig: BFFRig, _ answer: MockTransport.Answer, check: MockTransport.Answer? = nil) async -> XRPCError? {
        rig.net.enqueue(answer)
        if let check { rig.net.enqueue(check) }
        return await rig.refusal { _ = try await rig.client.proxyCall(.POST, "com.atproto.repo.putRecord", body: ["rkey": "1"]) }
    }

    @Test func row11TheTokenIsGone() async {
        let rig = await BFFRig.signedIn()
        let answer = MockTransport.Answer.json(
            ["success": false, "error": "Invalid or expired session", "code": "FRONTEND_SESSION_INVALID"], status: 401)
        let error = XRPCError(status: 401, code: "FRONTEND_SESSION_INVALID", message: "Invalid or expired session")
        // The session check is asked once, before anybody is told to sign in.
        #expect(await proxy(rig, answer, check: .status(503)) == error)
        #expect(rig.net.requests.map(\.path) == ["/oauth/session", "/oauth/proxy", "/oauth/session"])
        #expect(await rig.client.needsSignIn)
        #expect(await rig.client.signInReason == .expired)
        #expect(await proxy(rig, answer) == error)
        #expect(rig.net.requests.count == 4)
        #expect(await rig.yields().map(\.signInReason) == [.expired])
    }

    /// docs/design/account-deletion.md §9.1: what the deletion sends, as the
    /// account it is about, and how each refusal comes back.
    @Test func deletingAnAccount() async throws {
        let rig = await BFFRig.signedIn()
        rig.net.enqueue(.json(["success": true, "again": false, "recordsLeft": [],
                               "support": ["stripe": "cancelled", "billing": [["provider": "stripe", "renews": true, "until": .null]]]]),
                        .json(["success": true, "again": true, "recordsLeft": ["a.b.c"], "support": .null]))
        let answer = try await rig.client.deleteAccount(x, recordsKept: false)
        #expect(answer == DeletionAnswer(support: .init(stripe: .cancelled, billing: [SupportBill(provider: "stripe", renews: true)])))
        let sent = try #require(rig.net.requests.last)
        #expect(sent.url.absoluteString == "https://bff.test/account/delete" && sent.method == .POST && sent.timeout == 120)
        #expect(sent.headers == ["Authorization": "Bearer tok", "Content-Type": "application/json"])
        #expect(sent.bodyText == #"{"did":"did:plc:x"}"#)
        #expect(try await rig.client.deleteAccount(x, recordsKept: true) == DeletionAnswer(again: true, recordsLeft: ["a.b.c"]))
        #expect(rig.net.requests.last?.bodyText == #"{"did":"did:plc:x","recordsKept":true}"#)

        for (status, code) in [(409, "RECORDS_LEFT"), (409, "WRONG_ACCOUNT"), (409, "HOST_REFUSES"), (401, "FRONTEND_SESSION_INVALID"),
                               (503, "HOST_UNREACHABLE"), (503, "not_configured"), (500, "SERVER_DELETE_FAILED")] {
            rig.net.enqueue(.json(["success": false, "code": .string(code)], status: status))
            if status == 401 { rig.net.enqueue(.status(503)) }
            let error = await rig.refusal { _ = try await rig.client.deleteAccount(x, recordsKept: false) }
            #expect(error?.status == status && error?.code == code)
        }
        // Never as another account, and never with nobody's session.
        let before = rig.net.requests.count
        #expect(await rig.refusal { _ = try await rig.client.deleteAccount("did:plc:y", recordsKept: false) } != nil)
        #expect(rig.net.requests.count == before)
    }

    @Test func row12ASpaceRead() async {
        let rig = await BFFRig.signedIn()
        rig.net.enqueue(.json(["success": false, "authenticated": false], status: 401), .offline)
        let error = await rig.refusal { _ = try await rig.client.readSpace(space: "at://s", collections: ["a.b.c"]) }
        #expect(error == XRPCError(status: 401, code: "FRONTEND_SESSION_INVALID", message: "Space read failed (401)"))
        #expect(await rig.client.signInReason == .expired)
        #expect(rig.net.requests.map(\.path) == ["/oauth/session", "/spaces/read", "/oauth/session"])
        #expect(rig.net.requests[1].bodyText == #"{"space":"at://s","collections":["a.b.c"]}"#)
        #expect(rig.net.requests[1].url.absoluteString == "https://bff.test/spaces/read")
    }

    @Test func row13ACallsOwn401() async {
        let rig = await BFFRig.signedIn()
        let error = await proxy(rig, .json(["success": false, "error": "Session expired. Please re-authenticate.", "code": "SESSION_EXPIRED"],
                                           status: 401))
        #expect(error == XRPCError(status: 401, code: "SESSION_EXPIRED", message: "Session expired. Please re-authenticate."))
        #expect(await rig.client.needsSignIn == false)
        #expect(await rig.yields().isEmpty)
    }

    @Test func row14ASuccessClearsOnlyReauth() async throws {
        let rig = await BFFRig.signedIn(missing: true)
        rig.net.enqueue(.json(["success": true, "data": ["uri": "at://1"]]), .status(503))
        #expect(try await rig.client.proxyCall(.POST, "a.b.c", body: [:]) == ["uri": "at://1"])
        // The session is asked about again, for where the host is.
        while rig.net.requests.count < 3 { await Task.yield() }
        #expect(rig.net.requests.map(\.path) == ["/oauth/session", "/oauth/proxy", "/oauth/session"])
        #expect(await rig.yields() == [AuthStatus(session: BFFSessionInfo(did: x))])

        let expired = await BFFRig.signedIn()
        _ = await proxy(expired, .json(["code": "FRONTEND_SESSION_INVALID"], status: 401), check: .offline)
        expired.net.enqueue(.json(["success": true]))
        #expect(try await expired.client.proxyCall(.GET, "a.b.c") == .null)
        #expect(await expired.client.signInReason == .expired)
        #expect(await expired.yields().count == 1)
    }

    @Test func row15ASuccessWhileOfflineAsksAgain() async throws {
        let rig = BFFRig(.offline, .json(["success": true, "data": [:]]), .json(BFFRig.session(x)), tokens: [x: "tok"], active: x)
        #expect(await rig.client.initialize().offline == true)
        _ = try await rig.client.proxyCall(.GET, "a.b.c")
        for await status in rig.client.statusUpdates {
            #expect(status == AuthStatus(session: BFFSessionInfo(did: x)))
            break
        }
        #expect(rig.net.requests.map(\.path) == ["/oauth/session", "/oauth/proxy", "/oauth/session"])
    }

    @Test func rows16To19() async {
        let rig = await BFFRig.signedIn()
        let missing = await proxy(rig, .json([
            "success": false, "error": "Could not locate record: at://did:plc:x/app.ethogram.profile/self", "code": "RecordNotFound",
        ], status: 400))
        #expect(missing?.isRecordNotFound == true && missing?.status == 400)
        #expect(await proxy(rig, .text("<html>Bad gateway</html>", status: 502))
            == XRPCError(status: 502, code: nil, message: "Proxy call failed (502)"))
        #expect(await proxy(rig, .json(["success": false, "error": "x"])) == XRPCError(status: 200, code: nil, message: "x"))
        // No answer: what the transport threw, never a status.
        rig.net.enqueue(.offline)
        await #expect(throws: URLError.self) { try await rig.client.proxyCall(.GET, "a.b.c") }

        let none = BFFRig()
        #expect(await none.refusal { _ = try await none.client.proxyCall(.GET, "a.b.c") } == .notAuthenticated)
        #expect(await none.refusal { _ = try await none.client.readSpace(space: "s", collections: []) } == .notAuthenticated)
        #expect(await none.refusal { _ = try await none.client.uploadBlob(Data(), encoding: "image/png") } == .notAuthenticated)
        #expect(none.net.requests.isEmpty)
    }

    /// An answer that comes back after the account has gone says nothing about the next one's session.
    @Test func aLateAnswerIsNobodysNow() async {
        let (gate, open) = AsyncStream.makeStream(of: Void.self)
        let rig = BFFRig(tokens: [x: "tok", "did:plc:b": "tok-b"], active: x) { request in
            if request.path == "/oauth/proxy" {
                for await _ in gate { break }
                return try MockTransport.Answer.json(["code": "FRONTEND_SESSION_INVALID"], status: 401).get()
            }
            return try MockTransport.Answer.json(BFFRig.session(request.bearer == "tok" ? x : "did:plc:b")).get()
        }
        _ = await rig.client.initialize()
        let call = Task { await rig.refusal { _ = try await rig.client.proxyCall(.GET, "a.b.c") } }
        while rig.net.requests.count < 2 { await Task.yield() }
        await rig.client.signOut()
        #expect(await rig.client.initialize().session?.did == "did:plc:b")
        open.yield()
        #expect(await call.value?.code == "FRONTEND_SESSION_INVALID")
        #expect(await rig.client.needsSignIn == false)
    }

    // MARK: Signing out and in, rows 20 and 21

    @Test(arguments: [false, true])
    func row20SignOut(_ unreachable: Bool) async {
        let rig = await BFFRig.signedIn(grants: BFFRig.base)
        rig.setAccounts([])
        rig.net.enqueue(unreachable ? .offline : .json(["success": true]))
        #expect(await rig.client.signOut() == nil)
        #expect(rig.net.requests.map(\.path) == ["/oauth/session", "/oauth/logout"])
        #expect(rig.net.requests.last?.method == .POST && rig.net.requests.last?.bearer == "tok")
        #expect(rig.tokens.tokenDids().isEmpty && rig.tokens.activeDid() == nil)
        #expect(rig.kvKeys == ["tracker-accounts"])
        #expect(await rig.client.session == nil)
        #expect(await rig.client.userDid == nil)
        #expect(await rig.client.capabilities == BFFCapabilities())
        #expect(await rig.client.grants == nil)
        #expect(rig.list == [AccountEntry(did: x, lastUsed: BFFRig.nowMs, signedOut: true)])
        var updates = rig.client.statusUpdates.makeAsyncIterator()
        #expect(await updates.next() == AuthStatus())
    }

    @Test func row20CarriesOn() async {
        let (a, b) = ("did:plc:a", "did:plc:b")
        let rig = await BFFRig.signedIn(a, token: "tok-a", others: [b: "tok-b"])
        rig.setAccounts(rig.list + [AccountEntry(did: b, handle: "b.test", lastUsed: 10)])
        #expect(await rig.client.nextAccount()?.entry.did == b)
        rig.net.enqueue(.status(200))
        #expect(await rig.client.signOut() == b)
        #expect(rig.net.requests.last?.bearer == "tok-a")
        #expect(rig.tokens.activeDid() == b && rig.tokens.token(for: b) == "tok-b" && rig.tokens.token(for: a) == nil)
        #expect(rig.entry(a)?.signedOut == true)
        // The next launch, or the same one going on, is b's.
        rig.net.enqueue(.json(BFFRig.session(b)))
        #expect(await rig.client.initialize().session?.did == b)
        #expect(rig.net.requests.last?.bearer == "tok-b")
    }

    @Test func row21ResolveAuthURL() async throws {
        let rig = BFFRig(
            .json(["success": true, "authUrl": "https://pds.test/oauth/authorize?request_uri=urn%3Ax"]),
            .json(["success": false, "error": "Invalid redirect_uri. Must be an allowed frontend URL."], status: 400),
            .json(["success": false, "code": "NATIVE_CONSENT_UNSUPPORTED",
                   "error": "This account's server can't be asked to show its consent page, so the app can't sign in to it this way."], status: 400),
            .text("<html>", status: 502), .json(["success": true]))
        let url = try await rig.client.resolveAuthURL(handle: "x.test")
        #expect(url.absoluteString == "https://pds.test/oauth/authorize?request_uri=urn%3Ax")
        #expect(rig.net.requests[0].headers == ["Accept": "application/json"])
        #expect(rig.net.urls[0] == "https://bff.test/oauth/login?handle=x.test&redirect_uri=app.ethogram%3A%2F%2Foauth%2Fcallback")
        func refusal() async -> XRPCError? { await rig.refusal { _ = try await rig.client.resolveAuthURL(handle: "x.test") } }
        #expect(await refusal()?.message == "Invalid redirect_uri. Must be an allowed frontend URL.")
        #expect(await refusal() == XRPCError(
            status: 400, code: "NATIVE_CONSENT_UNSUPPORTED",
            message: "This account's server can't be asked to show its consent page, so the app can't sign in to it this way."))
        #expect(await refusal()?.status == 502)
        #expect(await refusal()?.status == 200)
    }

    // MARK: Grants, rows 22 to 27

    @Test func row22Grants() async throws {
        let rig = await BFFRig.signedIn(grants: BFFRig.base)
        let grants = try #require(await rig.client.grants)
        #expect(grants.collections == ["app.bsky.feed.post"] && grants.missingAppCollections.isEmpty && grants.images)
        #expect(!grants.generic && !grants.anyCollection && grants.scope?.split(separator: " ").count == 26)
        let saved = try OrderedJSON.parse(Data(#require(rig.kv.string(forKey: profileKey)).utf8))
        guard case .object(let members) = saved else { Issue.record("not an object"); return }
        #expect(members.map(\.key) == ["session", "capabilities", "grants", "issuer", "terms", "email"])
        #expect(saved["grants"]?.json == BFFRig.base)
        for (nsid, may) in [("app.ethogram.entry", true), ("app.bsky.feed.post", true), (fm, false),
                            ("app.ethogram.entryPart", true), ("", nil)] as [(String, Bool?)] {
            #expect(await rig.client.hasWriteAccess(nsid) == may, "\(nsid)")
        }
        for none in [JSONValue.null, nil] {
            let older = await BFFRig.signedIn(grants: none)
            #expect(await older.client.grants == nil)
            #expect(await older.client.hasWriteAccess("app.ethogram.entry") == nil)
        }
    }

    @Test func row23AnAppCollectionIsMissing() async throws {
        let rig = await BFFRig.signedIn(grants: BFFRig.base)
        let refused = MockTransport.Answer.json([
            "success": false, "error": "This sign-in can't write app.ethogram.number records yet.", "code": "SCOPE_MISSING",
            "collection": "app.ethogram.number", "actions": ["create", "update"], "base": true,
        ], status: 403)
        let error = XRPCError(status: 403, code: "SCOPE_MISSING", message: "This sign-in can't write app.ethogram.number records yet.",
                              collection: "app.ethogram.number", actions: ["create", "update"], base: true)
        #expect(await proxy(rig, refused) == error)
        #expect(await rig.client.needsSignIn)
        #expect(await rig.client.signInReason == .scope)
        #expect(await proxy(rig, refused) == error)
        rig.net.enqueue(.json(["success": true, "data": [:]]))
        _ = try await rig.client.proxyCall(.GET, "a.b.c")
        #expect(await rig.client.signInReason == .scope)
        rig.net.enqueue(.json(BFFRig.session(x, grants: BFFRig.base)))
        let status = await rig.client.revalidate()
        #expect(!status.needsSignIn && status.signInReason == nil)
        #expect(await rig.yields().map(\.signInReason) == [.scope, nil])
    }

    @Test func row24AnOutsideCollectionIsMissing() async {
        let rig = await BFFRig.signedIn(grants: BFFRig.grant([fm]))
        #expect(await rig.client.hasWriteAccess(fm) == true)
        let error = await proxy(rig, .json(["success": false, "error": .string("This sign-in can't write \(fm) records yet."), "code": "SCOPE_MISSING",
                                            "collection": .string(fm), "actions": ["create", "update"], "base": false], status: 403))
        #expect(error?.base == false && error?.collection == fm && error?.actions == ["create", "update"])
        #expect(await rig.client.hasWriteAccess(fm) == false)
        #expect(await rig.client.grants?.collections == ["app.bsky.feed.post"])
        #expect(await rig.client.needsSignIn == false)
        #expect(await rig.yields().isEmpty)
    }

    @Test func rows25And26OtherScopes() async throws {
        let rig = await BFFRig.signedIn(grants: BFFRig.base)
        let before = await rig.client.grants
        #expect(await proxy(rig, .json(["success": false, "error": "Missing required scope \"blob:video/*\"", "code": "SCOPE_MISSING"], status: 403))
            == XRPCError(status: 403, code: "SCOPE_MISSING", message: "Missing required scope \"blob:video/*\""))
        rig.net.enqueue(.json(["success": false, "error": "This sign-in can't upload application/octet-stream files.",
                               "code": "SCOPE_MISSING", "blob": "application/octet-stream"], status: 403))
        #expect(await rig.refusal { _ = try await rig.client.uploadBlob(Data([1, 2, 3]), encoding: nil) }
            == XRPCError(status: 403, code: "SCOPE_MISSING", message: "This sign-in can't upload application/octet-stream files."))
        #expect(rig.net.requests.last?.bodyText == #"{"blob":"AQID","encoding":"application/octet-stream"}"#)
        #expect(await rig.client.grants == before)
        #expect(await rig.client.needsSignIn == false)
        #expect(await rig.yields().isEmpty)
        // An upload with no message of its own.
        let bare = await BFFRig.signedIn()
        bare.net.enqueue(.status(500))
        #expect(await bare.refusal { _ = try await bare.client.uploadBlob(Data(), encoding: "image/png") }
            == XRPCError(status: 500, code: nil, message: "uploadBlob failed"))
    }

    /// Refused bytes are answered as a session that ran out, in the same words
    /// as one that did: only the session's own answer tells them apart.
    @Test(arguments: [
        ["success": false, "error": "Session expired. Please re-authenticate.", "code": "SESSION_EXPIRED"],
        ["success": false, "error": "Invalid or expired session"],
    ] as [JSONValue]) func aRefusedUploadIsNoSignOut(_ refusal: JSONValue) async throws {
        func upload(_ rig: BFFRig, _ session: MockTransport.Answer...) async -> XRPCError? {
            rig.net.enqueue(.json(refusal, status: 401))
            for answer in session { rig.net.enqueue(answer) }
            return await rig.refusal { _ = try await rig.client.uploadBlob(Data([1]), encoding: "image/jpeg") }
        }
        let words = refusal.objectValue?["error"]?.stringValue
        // The session stands, or nobody can say: the picture is what failed.
        for answer in [MockTransport.Answer.json(BFFRig.session(x)), .offline, .status(503), .text("<html>")] {
            let rig = await BFFRig.signedIn()
            let error = await upload(rig, answer)
            #expect(error?.status == 401 && error?.message == "")
            #expect(rig.net.requests.suffix(2).map(\.url.path) == ["/oauth/upload-blob", "/oauth/session"])
            #expect(await rig.client.needsSignIn == false)
        }
        // It is over, as the session's own answer says.
        let over = await BFFRig.signedIn()
        #expect(await upload(over, .json(["success": false, "authenticated": false, "code": "FRONTEND_SESSION_INVALID"], status: 401))?.message == words)
        #expect(await over.client.signInReason == .expired)
        let ended = await BFFRig.signedIn()
        #expect(await upload(ended, .json(BFFRig.session(x, missing: true)))?.message == words)
        #expect(await ended.client.signInReason == .reauth)
        // Another account's upload says nothing of this one's session.
        let other = await BFFRig.signedIn(others: ["did:plc:b": "tok-b"])
        other.net.enqueue(.json(refusal, status: 401))
        #expect(await other.refusal { _ = try await other.client.uploadBlob(Data([1]), encoding: "image/jpeg", as: "did:plc:b") }?.message == "")
        #expect(other.net.requests.last?.url.path == "/oauth/upload-blob")
        #expect(await other.client.needsSignIn == false)
    }

    @Test func row27GrantsOffline() async {
        let kv = MemoryKeyValueStore()
        _ = await BFFRig.signedIn(grants: BFFRig.base, kv: kv)
        let rig = BFFRig(.status(200), tokens: [x: "tok"], active: x, offline: true, kv: kv)
        _ = await rig.client.initialize()
        #expect(await rig.client.offline)
        #expect(await rig.client.grants?.collections == ["app.bsky.feed.post"])
        await rig.client.signOut()
        #expect(await rig.client.grants == nil)
    }

    // MARK: Step-up, rows 28 and 29

    @Test func row28RequestAccess() async throws {
        let rig = await BFFRig.signedIn()
        rig.net.enqueue(.json(["success": true, "already": true, "collections": []]),
                        .json(["success": true, "authUrl": "https://pds.test/oauth/authorize?request_uri=urn%3Ax", "collections": [.string(fm)]]),
                        .json(["success": true]))
        #expect(try await rig.client.requestAccess(collections: [fm]) == .already)
        let request = try #require(rig.net.requests.last)
        #expect(rig.net.requests.count == 2 && request.method == .POST && request.url.absoluteString == "https://bff.test/oauth/step-up")
        #expect(request.headers == ["Authorization": "Bearer tok", "Content-Type": "application/json"])
        #expect(request.bodyText == #"{"collections":["fm.teal.alpha.feed.play"],"redirect_uri":"app.ethogram://oauth/callback"}"#)
        #expect(try await rig.client.requestAccess(collections: [fm])
            == .authURL(URL(string: "https://pds.test/oauth/authorize?request_uri=urn%3Ax")!))
        #expect(try await rig.client.requestAccess(collections: [fm]) == .already)
        // A library's four, in the order they were named (§5.17's `ask()`).
        rig.net.enqueue(.json(["success": true, "already": true]))
        let films = ["log", "review", "listItem", "list"].map { "social.popfeed.feed.\($0)" }
        #expect(try await rig.client.requestAccess(collections: films) == .already)
        #expect(rig.net.requests.last?.bodyJSON?.objectValue?["collections"] == .array(films.map(JSONValue.string)))
    }

    @Test func row29RequestAccessRefused() async {
        let pending = "Your account’s server hasn’t picked up this connection yet. Try again in a few minutes."
        let tooMany = "You’ve connected a lot of new kinds of records today. Try again tomorrow."
        let rows: [(MockTransport.Answer, XRPCError, SignInReason?)] = [
            (.json(["success": false, "code": "SCOPE_PENDING", "error": .string(pending), "collections": ["xyz.new.thing"], "retryAfter": 600], status: 409),
             XRPCError(status: 409, code: "SCOPE_PENDING", message: pending, retryAfter: 600), nil),
            (.json(["success": false, "error": "Can't connect com.atproto.x.y.", "code": "COLLECTION_REFUSED", "collection": "com.atproto.x.y",
                    "reason": "reserved"], status: 400),
             XRPCError(status: 400, code: "COLLECTION_REFUSED", message: "Can't connect com.atproto.x.y.", collection: "com.atproto.x.y"), nil),
            (.json(["success": false, "error": .string(tooMany), "code": "TOO_MANY_NEW"], status: 429),
             XRPCError(status: 429, code: "TOO_MANY_NEW", message: tooMany), nil),
            (.json(["success": false, "error": "Invalid or expired session", "code": "FRONTEND_SESSION_INVALID"], status: 401),
             XRPCError(status: 401, code: "FRONTEND_SESSION_INVALID", message: "Invalid or expired session"), .expired),
            (.text("Service unavailable", status: 503), XRPCError(status: 503, code: nil, message: "Couldn’t ask for access (503)"), nil),
        ]
        for (answer, error, reason) in rows {
            let rig = await BFFRig.signedIn()
            rig.net.enqueue(answer)
            if reason != nil { rig.net.enqueue(.status(503)) }
            #expect(await rig.refusal { _ = try await rig.client.requestAccess(collections: ["com.atproto.x.y"]) } == error)
            #expect(await rig.client.signInReason == reason)
            #expect(await rig.yields().count == (reason == nil ? 0 : 1))
        }
        let none = BFFRig()
        #expect(await none.refusal { _ = try await none.client.requestAccess(collections: [fm]) } == .notAuthenticated)
        let dark = BFFRig(backend: nil)
        #expect(await dark.refusal { _ = try await dark.client.requestAccess(collections: [fm]) }?.message == "VITE_BACKEND_URL is not set.")
        #expect(none.net.requests.isEmpty && dark.net.requests.isEmpty)
    }

    // MARK: Reading a space

    @Test func readsASpace() async throws {
        let rig = await BFFRig.signedIn()
        let space = "at:space/did:plc:x/app.ethogram.group/3k"
        rig.net.enqueue(.json(["success": true, "data": [
            "space": .string(space),
            "records": [
                ["did": "did:plc:y", "collection": "a.b.c", "rkey": "1", "cid": "bafy", "uri": .string("\(space)/did:plc:y/a.b.c/1"),
                 "value": ["n": 1]],
                ["did": "did:plc:y", "collection": "a.b.c"],
            ],
            "members": ["did:plc:x", "did:plc:y"], "partial": true,
            "failures": [["did": "did:plc:z", "error": "fetch failed"], ["did": "did:plc:y", "collection": "d.e.f", "error": "HTTP 500"]],
        ]]), .json(["success": true, "data": ["records": []]]))
        let read = try await rig.client.readSpace(space: space, collections: ["a.b.c", "d.e.f"], dids: ["did:plc:y"])
        // The row that names no record is a failed read of whose it is.
        #expect(read == SpaceReadResult(
            space: space,
            records: [SpaceReadRecord(did: "did:plc:y", collection: "a.b.c", rkey: "1", cid: "bafy", uri: "\(space)/did:plc:y/a.b.c/1",
                                      value: ["n": 1])],
            members: ["did:plc:x", "did:plc:y"], partial: true,
            failures: [.init(did: "did:plc:z", error: "fetch failed"), .init(did: "did:plc:y", collection: "d.e.f", error: "HTTP 500"),
                       .init(did: "did:plc:y", collection: "a.b.c", error: "unreadable")]))
        #expect(rig.net.requests.last?.bodyText == #"{"space":"\#(space)","collections":["a.b.c","d.e.f"],"dids":["did:plc:y"]}"#)
        #expect(try await rig.client.readSpace(space: space, collections: []) == SpaceReadResult())
        // It survives being kept.
        #expect(try TrackerJSON.decoder.decode(SpaceReadResult.self, from: TrackerJSON.encoder.encode(read)) == read)
    }

    /// The others' records are held to what one can say; this account's own are
    /// kept whole, as every other read of them is.
    @Test func yourOwnRowsAreWhole() async throws {
        let rig = await BFFRig.signedIn("did:plc:x", token: "tok", others: ["did:plc:y": "tok-y"])
        let space = "at:space/did:plc:x/app.ethogram.group/3k"
        // Longer than any host takes: a foreign one is cut.
        let long = String(repeating: "a", count: 20_000)
        func row(_ did: String) -> JSONValue {
            ["did": .string(did), "collection": "app.ethogram.number", "rkey": "1", "uri": .string("\(space)/\(did)/app.ethogram.number/1"),
             "value": ["$type": "app.ethogram.number", "name": .string(long)]]
        }
        let answer = MockTransport.Answer.json(["success": true, "data": ["records": [row("did:plc:x"), row("did:plc:y")]]])
        func lengths(as did: String?) async throws -> [Int?] {
            rig.net.enqueue(answer)
            return try await rig.client.readSpace(space: space, collections: [], as: did).records.map { $0.value?.objectValue?["name"]?.stringValue?.count }
        }
        let mine = try await lengths(as: nil)
        #expect(mine[0] == 20_000 && mine[1].map { $0 < 20_000 } == true)
        // For another account here, the other way round.
        let theirs = try await lengths(as: "did:plc:y")
        #expect(theirs[0] == mine[1] && theirs[1] == 20_000)
    }

    /// Someone's row the app can't name isn't the whole group either: said, as a host that failed is.
    @Test func aMembersRowThatCantBeRead() async throws {
        let rig = await BFFRig.signedIn()
        rig.net.enqueue(.json(["success": true, "data": [
            "records": [["did": "did:plc:y", "collection": "a.b.c", "uri": "at://s/did:plc:y/a.b.c/undefined", "value": [:]]],
            "members": ["did:plc:y"], "partial": false,
        ]]))
        let read = try await rig.client.readSpace(space: "at://s", collections: ["a.b.c"])
        #expect(read.records.isEmpty && read.partial)
    }
}
