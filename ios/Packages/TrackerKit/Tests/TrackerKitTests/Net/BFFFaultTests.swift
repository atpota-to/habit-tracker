// What the backend client makes of answers no backend should give and of
// calls that overlap (docs/ios/port/03-services.md §2.2, §2.3, §2.4.5; 00
// architecture rule 9): a page where JSON belongs, a session that ends in the
// middle of a check, an account that changes in the middle of a call. A read
// that failed is never an empty answer, and only an answer signs anyone out.

import Foundation
import Synchronization
import Testing
@testable import TrackerKit
#if canImport(FoundationNetworking)
import FoundationNetworking
#endif

private let a = "did:plc:a"
private let b = "did:plc:b"
private let home = "to.atpota.tracker://oauth/callback"

struct BFFFaultTests {
    /// 2xx bodies that aren't the backend's: another server's page, an answer
    /// cut short, a value that is no object.
    static let pages = ["<html><body>Sign in to the network</body></html>", #"{"success":true,"data":{"rec"#, "[]", "null", "\"ok\"", ""]

    private typealias Call = @Sendable (BFFRig) async throws -> Void

    private static let calls: [(String, Call)] = [
        ("listRecords", { _ = try await $0.client.agent.listRecords(repo: a, collection: "x.y.z") }),
        ("getRecord", { _ = try await $0.client.agent.getRecord(repo: a, collection: "x.y.z", rkey: "1") }),
        ("describeRepo", { _ = try await $0.client.agent.describeRepo(repo: a) }),
        ("putRecord", { try await $0.client.agent.putRecord(repo: a, collection: "x.y.z", rkey: "1", record: [:]) }),
        ("deleteRecord", { try await $0.client.agent.deleteRecord(repo: a, collection: "x.y.z", rkey: "1") }),
        ("as another", { try await $0.client.agent(as: a).putRecord(repo: a, collection: "x.y.z", rkey: "1", record: [:]) }),
        ("spaceListRecords", { _ = try await $0.client.agent.spaceListRecords(space: "at://s", repo: a, collection: "x.y.z") }),
        ("spaceGetRecord", { _ = try await $0.client.agent.spaceGetRecord(space: "at://s", repo: a, collection: "x.y.z", rkey: "1") }),
        ("listSpaces", { _ = try await $0.client.agent.listSpaces(limit: 1) }),
        ("listMembers", { _ = try await $0.client.agent.listMembers(space: "at://s") }),
        ("getSpace", { _ = try await $0.client.agent.getSpace(space: "at://s") }),
        ("queryOrdered", { _ = try await $0.client.agent.queryOrdered("x.y.z", params: [], atprotoProxy: nil) }),
        ("readSpace", { _ = try await $0.client.readSpace(space: "at://s", collections: ["x.y.z"]) }),
        ("uploadBlob", { _ = try await $0.client.uploadBlob(Data([1]), encoding: "image/png") }),
        ("requestAccess", { _ = try await $0.client.requestAccess(collections: ["x.y.z"]) }),
    ]

    // MARK: A page where JSON belongs

    /// Every call fails, and as one worth trying again (no status): a write is
    /// kept in the outbox, a read says it didn't load.
    @Test(arguments: pages) func aPageIsNoAnswer(_ page: String) async {
        for (name, call) in Self.calls {
            let rig = await BFFRig.signedIn(a, token: "tok-a", missing: true)
            rig.net.enqueue(.text(page))
            let error = await rig.refusal { try await call(rig) }
            #expect(error != nil && error?.status == nil && error?.code == nil && error?.isRecordNotFound == false, "\(name)")
            // Nor does it say the session works.
            #expect(await rig.client.signInReason == .reauth, "\(name)")
        }
    }

    /// The backend answered, but with nothing the host said (its own reading
    /// of a space call whose answer wasn't JSON is `{}`).
    @Test func anAnswerWithoutItsList() async throws {
        let none: [JSONValue] = [["success": true], ["success": true, "data": .null], ["success": true, "data": [:]],
                                 ["success": true, "data": ["records": "x", "spaces": 1, "members": [:]]]]
        for (i, body) in none.enumerated() {
            for (name, call) in Self.calls where ["listRecords", "spaceListRecords", "listSpaces", "listMembers", "readSpace"].contains(name) {
                let rig = await BFFRig.signedIn(a, token: "tok-a")
                rig.net.enqueue(.json(body))
                #expect(await rig.refusal { try await call(rig) }?.status == nil, "\(name) \(i)")
            }
        }
        // A record without its value was not read: a merge written over it would lose the rest.
        for body: JSONValue in [["success": true, "data": [:]], ["success": true, "data": ["uri": "at://1", "value": "x"]]] {
            for (name, call) in Self.calls where ["getRecord", "spaceGetRecord"].contains(name) {
                let rig = await BFFRig.signedIn(a, token: "tok-a")
                rig.net.enqueue(.json(body))
                #expect(await rig.refusal { try await call(rig) }?.isRecordNotFound == false, "\(name)")
            }
        }
        // `null` is some hosts' empty list.
        let rig = await BFFRig.signedIn(a, token: "tok-a")
        rig.net.enqueue(.json(["success": true, "data": ["records": .null]]))
        #expect(try await rig.client.agent.listRecords(repo: a, collection: "x.y.z") == ListRecordsOutput())
    }

    /// Only an answer signs anyone out: a page at the session's address isn't one.
    @Test(arguments: pages) func aPageSignsNobodyOut(_ page: String) async {
        let launch = BFFRig(.text(page), tokens: [a: "tok-a"], active: a)
        #expect(await launch.client.initialize() == InitializeResult(authenticated: true, session: BFFSessionInfo(did: a), offline: true))
        #expect(launch.tokens.token(for: a) == "tok-a")

        let rig = await BFFRig.signedIn(a, token: "tok-a", others: [b: "tok-b"])
        rig.setAccounts([AccountEntry(did: b, handle: "b.test", lastUsed: 1)])
        rig.net.enqueue(.text(page), .text(page), .text(page))
        #expect(await rig.client.revalidate() == AuthStatus(session: BFFSessionInfo(did: a)))
        await rig.client.checkAccounts()
        #expect(rig.tokens.token(for: b) == "tok-b" && rig.entry(b)?.signedOut == nil)
        #expect(await rig.client.switchTo(b) == AccountSwitch(ok: true, offline: true))
        #expect(rig.tokens.token(for: b) == "tok-b")
    }

    /// A redirect nobody followed, a page beside a refusal: the status says no.
    @Test(arguments: [302, 403, 404]) func aPageBesideARefusal(_ status: Int) async {
        let rig = await BFFRig.signedIn(a, token: "tok-a")
        rig.net.enqueue(.text("<html>", status: status, headers: ["Location": "https://elsewhere.test"]))
        #expect(await rig.refusal { _ = try await rig.client.agent.listRecords(repo: a, collection: "x.y.z") }
            == XRPCError(status: nil, code: nil, message: "Proxy call failed (\(status))"))
        #expect(await rig.client.needsSignIn == false)

        // Nor is it an answer about anyone's session.
        let launch = BFFRig(.text("<html>", status: status), tokens: [a: "tok-a"], active: a)
        #expect(await launch.client.initialize().offline == true)
        #expect(launch.tokens.token(for: a) == "tok-a")
    }

    /// Try later says so, and a body too big to pass would be too big again.
    @Test(arguments: [408, 413, 429, 502]) func aPageThatSaysWhy(_ status: Int) async {
        let rig = await BFFRig.signedIn(a, token: "tok-a")
        rig.net.enqueue(.text("<html>", status: status))
        #expect(await rig.refusal { try await rig.client.agent.putRecord(repo: a, collection: "x.y.z", rkey: "1", record: [:]) }
            == XRPCError(status: status, code: nil, message: "Proxy call failed (\(status))"))
    }

    // MARK: Where a trip starts

    /// An address no sheet can open is a failed start, never "nothing to add".
    @Test(arguments: ["javascript:alert(1)", "file:///etc/hosts", "to.atpota.tracker://oauth/callback?session=x&did=y", "/oauth/authorize", "https://"])
    func anAddressNoSheetOpens(_ address: String) async {
        let rig = await BFFRig.signedIn(a, token: "tok-a")
        rig.net.enqueue(.json(["success": true, "authUrl": .string(address)]), .json(["success": true, "authUrl": .string(address)]))
        #expect(await rig.refusal { _ = try await rig.client.requestAccess(collections: ["x.y.z"]) }?.message == "Couldn’t ask for access (200)")
        #expect(await rig.refusal { _ = try await rig.client.resolveAuthURL(handle: "a.test") }?.message == "Sign-in failed (200)")
    }

    // MARK: What a trip leaves

    /// A trip's error is that trip's: the next one, with no answer about its session, has none.
    @Test func anErrorIsItsOwnTrips() async {
        let rig = BFFRig(.offline, .offline, .status(200))
        #expect(await rig.client.completeSignIn(callbackURL: URL(string: "\(home)?error=Denied")!).authenticated == false)
        #expect(await rig.client.authError == "Denied")
        #expect(await rig.client.completeSignIn(callbackURL: URL(string: "\(home)?session=tok-a&did=\(a)")!).offline == true)
        #expect(await rig.client.authError == nil)
        #expect(await rig.client.completeSignIn(callbackURL: URL(string: "\(home)?error=Denied")!).offline == true)
        #expect(await rig.client.authError == "Denied")
        await rig.client.signOut()
        #expect(await rig.client.authError == nil)
    }

    /// A trip that was refused, back to a session that is over: signed out, with nothing left of it.
    @Test func aRefusedTripBackToAnEndedSession() async {
        let rig = await BFFRig.signedIn(a, token: "tok-a", grants: BFFRig.base)
        rig.net.enqueue(.json(["authenticated": false, "code": "FRONTEND_SESSION_INVALID"], status: 401), .json(["authenticated": false], status: 401))
        #expect(await rig.client.revalidate().needsSignIn)
        #expect(await rig.client.completeSignIn(callbackURL: URL(string: "\(home)?error=Denied")!) == InitializeResult(authenticated: false))
        #expect(await rig.client.status() == AuthStatus())
        #expect(await rig.client.grants == nil)
        #expect(await rig.client.capabilities == BFFCapabilities())
        #expect(await rig.client.authError == "Denied")
        // Its queued writes are still its own.
        #expect(await rig.client.userDid == a)
    }

    /// The same address twice, the second after signing out: its session is over, and nobody is signed in.
    @Test func anAddressUsedAgain() async {
        let address = URL(string: "\(home)?session=tok-a&did=\(a)")!
        let rig = BFFRig(.json(BFFRig.session(a)), .status(200), .json(["authenticated": false], status: 401))
        #expect(await rig.client.completeSignIn(callbackURL: address).authenticated)
        await rig.client.signOut()
        #expect(await rig.client.completeSignIn(callbackURL: address) == InitializeResult(authenticated: false))
        #expect(rig.tokens.tokenDids().isEmpty && rig.tokens.activeDid() == nil)
    }

    /// An address a page in the sheet made up: b's own session under a's
    /// name, or one that is nobody's. a stays signed in as it was, its token
    /// with it, and nothing of b's is kept.
    @Test func anAddressSomebodyMadeUp() async {
        for answer in [MockTransport.Answer.json(BFFRig.session(b)), .json(["authenticated": false], status: 401), .json(["authenticated": false])] {
            let rig = await BFFRig.signedIn(a, token: "tok-a", grants: BFFRig.base)
            rig.net.enqueue(answer, .json(BFFRig.session(a)))
            let result = await rig.client.completeSignIn(callbackURL: URL(string: "\(home)?session=tok-x&did=\(a)")!)
            #expect(result.session?.did == a && result.authenticated)
            #expect(rig.net.requests.suffix(2).map(\.bearer) == ["tok-x", "tok-a"])
            #expect(rig.tokens.token(for: a) == "tok-a" && rig.tokens.tokenDids() == [a] && rig.tokens.activeDid() == a)
            #expect(await rig.client.sessionToken == "tok-a" && rig.list.map(\.did) == [a])
        }
        // Signed out there is nobody to go back to, and it says so.
        let out = BFFRig(.json(BFFRig.session(b)))
        #expect(await out.client.completeSignIn(callbackURL: URL(string: "\(home)?session=tok-x&did=\(a)")!) == InitializeResult(authenticated: false))
        #expect(out.tokens.tokenDids().isEmpty && out.tokens.activeDid() == nil && out.list.isEmpty)
        #expect(AuthWords.signInErrorWords(await out.client.authError) == AuthWords.generic)
    }

    /// One that couldn't be asked about is taken, and found out as soon as it can be.
    @Test func aSessionFoundOutLater() async {
        let rig = BFFRig(.offline, .json(BFFRig.session(b)), .json(BFFRig.session(b)))
        #expect(await rig.client.completeSignIn(callbackURL: URL(string: "\(home)?session=tok-x&did=\(a)")!).offline == true)
        let status = await rig.client.revalidate()
        #expect(status.needsSignIn && status.signInReason == .expired && status.session?.did == a)
        #expect(await rig.client.initialize() == InitializeResult(authenticated: false))
        #expect(rig.tokens.tokenDids().isEmpty)
    }

    // MARK: Calls that overlap

    /// Answers held until they are let go, one gate per path and token.
    private final class Gates: Sendable {
        private let state = Mutex<[String: (stream: AsyncStream<Void>, open: AsyncStream<Void>.Continuation)]>([:])

        private func gate(_ key: String) -> (stream: AsyncStream<Void>, open: AsyncStream<Void>.Continuation) {
            state.withLock { s in
                if let made = s[key] { return made }
                let (stream, open) = AsyncStream.makeStream(of: Void.self)
                s[key] = (stream, open)
                return (stream, open)
            }
        }

        func wait(_ key: String) async { for await _ in gate(key).stream { return } }
        func open(_ key: String) { gate(key).open.yield() }
    }

    private func waitFor(_ rig: BFFRig, _ count: Int) async {
        while rig.net.requests.count < count { await Task.yield() }
    }

    @Test func twoCallsThatBothFindItOver() async {
        let rig = await BFFRig.signedIn(a, token: "tok-a")
        let over = MockTransport.Answer.json(["authenticated": false, "code": "FRONTEND_SESSION_INVALID", "error": "Invalid or expired session"], status: 401)
        // Two calls, and one check of the session that both wait for.
        rig.net.enqueue(over, over, over)
        let codes = await withTaskGroup(of: String?.self) { group in
            for _ in 0 ..< 2 { group.addTask { await rig.refusal { _ = try await rig.client.proxyCall(.GET, "x.y.z") }?.code } }
            return await group.reduce(into: []) { $0.append($1) }
        }
        #expect(codes == ["FRONTEND_SESSION_INVALID", "FRONTEND_SESSION_INVALID"])
        #expect(rig.tokens.token(for: a) == "tok-a")
        #expect(await rig.yields().map(\.signInReason) == [.expired])
    }

    /// Signing out twice at once signs out of one account, not of the next one too.
    @Test func signingOutTwiceAtOnce() async {
        let gates = Gates()
        let rig = BFFRig(tokens: [a: "tok-a", b: "tok-b"], active: a) { request in
            if request.path == "/oauth/logout" { await gates.wait("logout") }
            return try MockTransport.Answer.json(BFFRig.session(a)).get()
        }
        _ = await rig.client.initialize()
        rig.setAccounts(rig.list + [AccountEntry(did: b, handle: "b.test", lastUsed: 1)])
        let (first, second) = await rig.client.twice { await $0.signOut() }
        await waitFor(rig, 2)
        for _ in 0 ..< 50 { await Task.yield() }
        gates.open("logout")
        gates.open("logout")
        #expect(await (first.value, second.value) == (b, b))
        #expect(rig.net.requests.dropFirst().map(\.bearer) == ["tok-a"])
        #expect(rig.tokens.activeDid() == b && rig.tokens.token(for: b) == "tok-b" && rig.tokens.token(for: a) == nil)
        #expect(await rig.client.accounts().map(\.signedIn) == [false, true])
    }

    /// A sign-out whose request is still on its way when another account's session comes in.
    @Test func aSignInWhileSigningOut() async {
        let gates = Gates()
        let rig = BFFRig(tokens: [a: "tok-a"], active: a) { request in
            if request.path == "/oauth/logout" { await gates.wait("logout") }
            return try MockTransport.Answer.json(BFFRig.session(request.bearer == "tok-b" ? b : a)).get()
        }
        _ = await rig.client.initialize()
        let out = Task { await rig.client.signOut() }
        await waitFor(rig, 2)
        #expect(await rig.client.completeSignIn(callbackURL: URL(string: "\(home)?session=tok-b&did=\(b)")!).session?.did == b)
        gates.open("logout")
        _ = await out.value
        #expect(await rig.client.session?.did == b)
        #expect(rig.tokens.activeDid() == b && rig.tokens.token(for: b) == "tok-b" && rig.tokens.token(for: a) == nil)
        #expect(rig.entry(a)?.signedOut == true && rig.entry(b)?.signedOut == nil)
    }

    /// A refusal of the token that was asked about says nothing of the one
    /// signed in with since, a deletion of the account's data least of all.
    @Test(arguments: [nil, "DATA_DELETED"]) func aTokenReplacedWhileItIsAskedAbout(_ code: String?) async {
        let over: JSONObject = ["authenticated": false].merging(code.map { ["code": .string($0)] } ?? [:]) { $1 }
        let gates = Gates()
        let rig = BFFRig(tokens: [a: "tok-a", b: "tok-b"], active: a) { request in
            if request.bearer == "tok-b" {
                await gates.wait(request.path)
                return try MockTransport.Answer.json(.object(over), status: 401).get()
            }
            return try MockTransport.Answer.json(BFFRig.session(a)).get()
        }
        rig.setAccounts([AccountEntry(did: b, handle: "b.test", lastUsed: 1)])
        _ = await rig.client.initialize()
        let move = Task { await rig.client.switchTo(b) }
        await waitFor(rig, 2)
        rig.tokens.setToken("tok-b2", for: b)
        gates.open("/oauth/session")
        let answer = await move.value
        #expect(!answer.ok && answer.reason != .deleted)
        #expect(await rig.client.deletedAccounts().isEmpty)
        #expect(rig.tokens.token(for: b) == "tok-b2" && rig.entry(b)?.signedOut == nil)

        rig.tokens.setToken("tok-b", for: b)
        let out = Task { await rig.client.signOutAccount(b) }
        await waitFor(rig, 3)
        rig.tokens.setToken("tok-b2", for: b)
        gates.open("/oauth/logout")
        await out.value
        #expect(rig.tokens.token(for: b) == "tok-b2" && rig.entry(b)?.signedOut == nil)
    }

    /// A write sent as one account, answered once the app is another's: its
    /// refusal is that account's, and nobody is asked to sign in.
    @Test(arguments: [401, 403]) func aWriteInFlightAcrossASwitch(_ status: Int) async {
        let gates = Gates()
        let rig = BFFRig(tokens: [a: "tok-a", b: "tok-b"], active: a) { request in
            guard request.path == "/oauth/proxy" else { return try MockTransport.Answer.json(BFFRig.session(request.bearer == "tok-a" ? a : b)).get() }
            await gates.wait("write")
            return try MockTransport.Answer.json(status == 401 ? ["code": "FRONTEND_SESSION_INVALID"]
                : ["code": "SCOPE_MISSING", "base": true, "collection": "to.atpota.tracker.entry"], status: status).get()
        }
        _ = await rig.client.initialize()
        let agent = rig.client.agent(as: a)
        let write = Task { await rig.refusal { try await agent.putRecord(repo: a, collection: "to.atpota.tracker.entry", rkey: "1", record: [:]) } }
        await waitFor(rig, 2)
        #expect(await rig.client.switchTo(b).ok)
        #expect(await rig.client.open(b).session?.did == b)
        gates.open("write")
        #expect(await write.value?.status == status)
        #expect(rig.net.requests[1].bearer == "tok-a")
        #expect(await rig.client.status() == AuthStatus(session: BFFSessionInfo(did: b)))
        // And what it sends next still goes out as its own account.
        gates.open("write")
        _ = await rig.refusal { try await agent.putRecord(repo: a, collection: "x", rkey: "2", record: [:]) }
        #expect(rig.net.requests.last?.bearer == "tok-a")
    }

    /// The session ends in a call's answer while a check of it is still out:
    /// the call waits for that one, and what it answers last is what stands.
    @Test func a401InTheMiddleOfACheck() async {
        let gates = Gates()
        let asked = Mutex(0)
        let rig = BFFRig(tokens: [a: "tok-a"], active: a) { request in
            if request.path == "/oauth/proxy" { return try MockTransport.Answer.json(["code": "FRONTEND_SESSION_INVALID"], status: 401).get() }
            if asked.withLock({ $0 += 1; return $0 }) > 1 {
                await gates.wait("check")
                return try MockTransport.Answer.json(["authenticated": false, "code": "FRONTEND_SESSION_INVALID"], status: 401).get()
            }
            return try MockTransport.Answer.json(BFFRig.session(a)).get()
        }
        _ = await rig.client.initialize()
        let check = Task { await rig.client.revalidate() }
        await waitFor(rig, 2)
        let call = Task { await rig.refusal { _ = try await rig.client.proxyCall(.GET, "x.y.z") } }
        await waitFor(rig, 3)
        let again = Task { await rig.client.revalidate() }
        for _ in 0 ..< 50 { await Task.yield() }
        #expect(await rig.client.signInReason == nil, "nobody is asked to sign in before the check is over")
        gates.open("check")
        #expect(await call.value?.code == "FRONTEND_SESSION_INVALID")
        #expect(await rig.client.signInReason == .expired)
        #expect(await check.value.signInReason == .expired)
        #expect(await again.value.signInReason == .expired)
        #expect(rig.net.requests.count == 3 && rig.tokens.token(for: a) == "tok-a")
    }

    // MARK: Tokens

    /// A token is in its header and its store: never in an address, an
    /// error's words, the settings, or what a value says of itself.
    @Test func aTokenIsNowhereElse() async {
        let secret = "s3cr3t-token"
        for answer in [MockTransport.Answer.offline, .text("<html>"), .status(401), .status(500),
                       .json(["success": false, "code": "SCOPE_MISSING"], status: 403)] {
            for (name, call) in Self.calls {
                let rig = await BFFRig.signedIn(a, token: secret)
                rig.net.enqueue(answer)
                do {
                    try await call(rig)
                } catch {
                    #expect(!"\(error) \(String(reflecting: error)) \(error.localizedDescription)".contains(secret), "\(name)")
                }
                #expect(rig.net.urls.allSatisfy { !$0.contains(secret) }, "\(name)")
                #expect(rig.net.requests.last?.bearer == secret, "\(name)")
                #expect(rig.kvKeys.allSatisfy { !(rig.kv.string(forKey: $0) ?? "").contains(secret) })
            }
        }
        let rig = await BFFRig.signedIn(a, token: secret)
        let trip = CallbackQuery.read("session=\(secret)&did=\(a)&error=no")
        #expect(trip.session == secret)
        for said in ["\(rig.net.requests[0])", String(reflecting: rig.net.requests[0]), "\(trip)", String(reflecting: trip), "\(rig.client)",
                     "\(rig.tokens)", "\([rig.net.requests[0]])"] {
            #expect(!said.contains(secret), "\(said)")
        }
        var dumped = ""
        dump(rig.net.requests[0], to: &dumped)
        dump(trip, to: &dumped)
        #expect(!dumped.contains(secret))
    }
}
