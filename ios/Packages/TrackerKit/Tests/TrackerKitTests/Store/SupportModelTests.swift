// SupportModel (docs/ios/port/24-supporters-storekit.md §6.7, §10.1; 13
// §12.7; 00 C-89, C-229; `src/hooks/useSupportInfo.js`): the status's reads,
// the token, a purchase handed over, and a change of account.

import Foundation
import Testing
@testable import TrackerKit

@MainActor @Suite struct SupportModelTests {
    final class Connection: ConnectivityProvider {
        var isOnline = true
    }

    /// The backend, by account: what each call answers, or one held open.
    @MainActor final class Backend {
        var status: [String: MockTransport.Answer] = [:]
        var token: [String: MockTransport.Answer] = [:]
        var verify: [String: MockTransport.Answer] = [:]
        /// Calls (as `log` names them) that wait for `release`.
        var held: Set<String> = []
        private(set) var log: [String] = []
        private var waiting: [String: [CheckedContinuation<Void, Never>]] = [:]

        func answer(_ request: HTTPRequest) async throws -> HTTPResponse {
            let did = String((request.headers["Authorization"] ?? "").dropFirst("Bearer session-".count))
            let call = String(request.url.path.split(separator: "/").last ?? "")
            let name = "\(call) \(did)"
            log.append(name)
            let answers = call == "status" ? status : call == "account-token" ? token : verify
            let answer = answers[did] ?? .status(503)
            if held.contains(name) { await withCheckedContinuation { waiting[name, default: []].append($0) } }
            return try answer.get()
        }

        func release(_ name: String) {
            held.remove(name)
            waiting.removeValue(forKey: name)?.forEach { $0.resume() }
        }

        func waits(_ name: String) -> Bool { waiting[name] != nil }
        func count(_ name: String) -> Int { log.count { $0 == name } }
    }

    static let config = AppConfig(backendURL: URL(string: "https://backend.example"), supabaseURL: nil, supabaseAnonKey: nil,
                                  webAppURL: nil, oauthCallbackURL: AppConfig.defaultOAuthCallback)
    nonisolated static let a = "did:plc:a", b = "did:plc:b"
    static let tokenA = "8f6c2a4e-6b1d-4c7e-9a43-2f0d3b1e5c77", tokenB = "00000000-0000-4000-8000-00000000000b"
    nonisolated static let notOne: MockTransport.Answer = .json(["success": true, "supporter": .null, "stripeConfigured": true])
    nonisolated static let other: MockTransport.Answer = .json(["success": false, "code": "other_account"], status: 409)

    static func supports(_ sources: JSONValue...) -> MockTransport.Answer {
        .json(["success": true, "supporter": ["active": true, "tier": "monthly", "source": sources[0], "sources": .array(sources)]])
    }

    static func issued(_ token: String) -> MockTransport.Answer { .json(["success": true, "appAccountToken": .string(token)]) }

    static func subscription(_ token: String?, id: String = "2000000000000001") -> AppStoreSubscription {
        AppStoreSubscription(plan: .monthly, originalTransactionID: id, renewal: .subscribed, willAutoRenew: true,
                             expiresAt: Date(timeIntervalSince1970: 1_792_972_800), appAccountToken: token,
                             environment: "Production", signedTransaction: "tx.\(id).x", signedRenewalInfo: "rn.\(id).x")
    }

    let connection = Connection()
    let backend = Backend()
    let timers = ManualStoreTimers()

    private func make() -> SupportModel {
        backend.status = [Self.a: Self.notOne, Self.b: Self.notOne]
        backend.token = [Self.a: Self.issued(Self.tokenA), Self.b: Self.issued(Self.tokenB)]
        let transport = MockTransport { [backend] in try await backend.answer($0) }
        return SupportModel(service: SupporterService(config: Self.config, transport: transport, db: nil), connectivity: connection,
                            sessionToken: { "session-\($0)" }, timers: timers)
    }

    /// Lets every call that isn't held come back.
    private func settle() async {
        for _ in 0 ..< 200 { await Task.yield() }
    }

    private func advance(_ ms: Int) async {
        timers.advance(ms: ms)
        await settle()
    }

    /// `a` signed in, and its first two reads done.
    private func signedIn() async -> SupportModel {
        let model = make()
        model.accountChanged(to: Self.a)
        await settle()
        await advance(3000)
        return model
    }

    // MARK: The status

    @Test func beforeAnyone() async {
        let model = make()
        model.readStatusTwice()
        await model.readStatus(force: true)
        await model.loadToken()
        #expect(await model.verify(Self.subscription(nil)) == .retryLater)
        #expect(backend.log.isEmpty && timers.count == 0)
        #expect(model.server == .unknown && model.token == .unknown && model.offers == .unavailable && !model.isSupporter)
        model.storeChanged(.subscription(Self.subscription(nil)))
        #expect(!model.isSupporter, "nobody is signed in to wear it")
    }

    @Test func aFailedReadWithNothingKnown() async {
        let model = make()
        backend.status[Self.a] = .status(503)
        model.accountChanged(to: Self.a)
        await settle()
        #expect(model.server == .failed)
        connection.isOnline = false
        backend.status[Self.a] = .offline
        await model.readStatus(force: true)
        #expect(model.server == .unknown)
        connection.isOnline = true
        await model.readStatus(force: true)
        #expect(model.server == .failed)
        backend.status[Self.a] = Self.notOne
        await model.readStatus(force: true)
        #expect(model.server == .answered(nil))
    }

    /// check-referrals: "a failed read keeps a known supporter".
    @Test func aFailedReadKeepsWhatWasKnown() async {
        let model = make()
        backend.status[Self.a] = Self.supports("stripe")
        model.accountChanged(to: Self.a)
        await settle()
        let known = SupportServerReading.answered(SupporterInfo(active: true, tier: "monthly", source: "stripe", sources: ["stripe"]))
        #expect(model.server == known && model.isSupporter)
        for (online, answer) in [(true, MockTransport.Answer.status(503)), (false, .offline), (true, .json(["success": false]))] {
            connection.isOnline = online
            backend.status[Self.a] = answer
            await model.readStatus(force: true)
            #expect(model.server == known)
        }
        backend.status[Self.a] = Self.notOne
        await model.readStatus(force: true)
        #expect(model.server == .answered(nil) && !model.isSupporter, "only an answer says not one")
    }

    @Test func readsAreShared() async {
        let model = make()
        backend.held = ["status \(Self.a)"]
        model.accountChanged(to: Self.a)
        await settle()
        model.readStatusTwice()
        async let forced: Void = model.readStatus(force: true)
        await settle()
        #expect(backend.count("status \(Self.a)") == 1, "one at a time, a forced one too")
        backend.release("status \(Self.a)")
        await forced
        #expect(model.server == .answered(nil))

        timers.advance(ms: 1499)
        await model.readStatus()
        #expect(backend.count("status \(Self.a)") == 1, "a moment ago")
        await model.readStatus(force: true)
        #expect(backend.count("status \(Self.a)") == 2)
        timers.advance(ms: 1500)
        await model.readStatus()
        #expect(backend.count("status \(Self.a)") == 3)
    }

    @Test func readsAgainThreeSecondsLater() async {
        let model = make()
        model.accountChanged(to: Self.a)
        await settle()
        await advance(2999)
        #expect(backend.count("status \(Self.a)") == 1 && timers.count == 1)
        await advance(1)
        #expect(backend.count("status \(Self.a)") == 2 && timers.count == 0)
        // You, then the sheet over it: the later one's second read serves both.
        await advance(5000)
        model.readStatusTwice()
        await settle()
        await advance(1000)
        model.readStatusTwice()
        await settle()
        #expect(timers.count == 1)
        await advance(10_000)
        #expect(backend.count("status \(Self.a)") == 4)
    }

    // MARK: The token

    @Test func aTokenedSubscriptionAsksForTheToken() async {
        let model = await signedIn()
        #expect(backend.count("account-token \(Self.a)") == 0)
        model.storeChanged(.subscription(Self.subscription(Self.tokenA)))
        #expect(!model.isSupporter, "it may be another account's until this one's token is here")
        model.storeChanged(.subscription(Self.subscription(Self.tokenA)))
        await settle()
        #expect(model.token == .ready(Self.tokenA) && model.isSupporter)
        model.storeChanged(.subscription(Self.subscription(Self.tokenA)))
        await model.loadToken()
        #expect(backend.count("account-token \(Self.a)") == 1)
    }

    @Test func noTokenNeededForOneWithout() async {
        let model = await signedIn()
        model.storeChanged(.none)
        model.storeChanged(.subscription(Self.subscription(nil)))
        await settle()
        #expect(backend.count("account-token \(Self.a)") == 0 && model.token == .unknown && model.isSupporter)
    }

    /// StoreKit may answer before anyone is bound at launch.
    @Test func theAppStoreFirst() async {
        let model = make()
        model.offersChanged(.loading)
        model.storeChanged(.subscription(Self.subscription(Self.tokenA)))
        await settle()
        #expect(backend.log.isEmpty)
        model.accountChanged(to: Self.a)
        await settle()
        #expect(model.token == .ready(Self.tokenA) && model.isSupporter)
        #expect(backend.log.sorted() == ["account-token \(Self.a)", "status \(Self.a)"])
    }

    @Test func aTokenThatFailed() async {
        let model = await signedIn()
        for answer in [MockTransport.Answer.status(503), .offline, .status(401), .json(["success": true]), Self.issued("mine")] {
            backend.token[Self.a] = answer
            await model.loadToken()
            #expect(model.token == .failed)
        }
        // Opening the sheet again asks again.
        backend.token[Self.a] = Self.issued(Self.tokenA.uppercased())
        await model.loadToken()
        #expect(model.token == .ready(Self.tokenA))
        #expect(backend.count("account-token \(Self.a)") == 6)
    }

    /// With no connection it isn't a failure, which the sheet would call
    /// "Supporting isn’t available right now" over its own offline line.
    @Test func noTokenOffline() async {
        let model = await signedIn()
        connection.isOnline = false
        backend.token[Self.a] = .offline
        await model.loadToken()
        #expect(model.token == .unknown)
        connection.isOnline = true
        backend.token[Self.a] = Self.issued(Self.tokenA)
        await model.loadToken()
        #expect(model.token == .ready(Self.tokenA))
    }

    // MARK: A purchase

    @Test func verified() async {
        let model = await signedIn()
        model.storeChanged(.subscription(Self.subscription(nil)))
        backend.verify[Self.a] = Self.other
        #expect(await model.verify(Self.subscription(nil)) == .otherAccount)
        #expect(model.linkedElsewhere && !model.isSupporter && model.server == .answered(nil))
        backend.verify[Self.a] = Self.supports("apple")
        #expect(await model.verify(Self.subscription(nil)) == .verified)
        #expect(!model.linkedElsewhere && model.isSupporter)
        #expect(model.server.supporter?.sources == ["apple"])
        #expect(timers.count == 0)
    }

    @Test(arguments: [(400, "invalid"), (422, "family_shared"), (422, "not_ours")]) func rejected(_ status: Int, _ code: String) async {
        let model = await signedIn()
        backend.verify[Self.a] = .json(["success": false, "code": .string(code)], status: status)
        #expect(await model.verify(Self.subscription(nil)) == .rejected)
        #expect(!model.linkedElsewhere && model.server == .answered(nil) && timers.count == 0)
    }

    @Test func whatVerifySends() async throws {
        let transport = MockTransport { request in
            try MockTransport.Answer.json(["success": true, "supporter": .null], status: request.method == .POST ? 200 : 503).get()
        }
        let model = SupportModel(service: SupporterService(config: Self.config, transport: transport, db: nil), connectivity: connection,
                                 sessionToken: { $0 == Self.a ? "tok" : nil }, timers: timers)
        model.accountChanged(to: Self.a)
        #expect(await model.verify(Self.subscription(nil)) == .verified)
        let sent = try #require(transport.requests.first { $0.method == .POST })
        #expect(sent.url.absoluteString == "https://backend.example/api/appstore/verify")
        #expect(sent.headers["Authorization"] == "Bearer tok")
        #expect(sent.body.map { String(decoding: $0, as: UTF8.self) }
            == #"{"signedTransaction":"tx.2000000000000001.x","signedRenewalInfo":"rn.2000000000000001.x"}"#)
        // Restore alone says that it may take one that is nobody's.
        _ = await model.verify(Self.subscription(nil), claim: true)
        #expect(transport.requests.last?.body.map { String(decoding: $0, as: UTF8.self) }
            == #"{"signedTransaction":"tx.2000000000000001.x","signedRenewalInfo":"rn.2000000000000001.x","claim":true}"#)
        // An account whose session is gone from here sends nothing.
        model.accountChanged(to: Self.b)
        let before = transport.requests.count
        #expect(await model.verify(Self.subscription(nil)) == .retryLater)
        #expect(transport.requests.count == before)
    }

    /// check-referrals: "the re-check stops once the status is active".
    @Test func rechecks() async {
        let model = await signedIn()
        await advance(2000)
        let first = backend.count("status \(Self.a)")
        #expect(await model.verify(Self.subscription(nil)) == .retryLater)
        #expect(timers.count == 3)
        for (ms, reads) in [(2999, 0), (1, 1), (4999, 1), (1, 2), (6999, 2), (1, 3), (60_000, 3)] {
            await advance(ms)
            #expect(backend.count("status \(Self.a)") == first + reads)
        }

        #expect(await model.verify(Self.subscription(nil)) == .retryLater)
        await advance(3000)
        backend.status[Self.a] = Self.supports("apple")
        await advance(5000)
        #expect(model.isSupporter && timers.count == 0)
        await advance(60_000)
        #expect(backend.count("status \(Self.a)") == first + 5)
    }

    /// Another purchase while the first's re-checks run starts them over.
    @Test func rechecksStartOver() async {
        let model = await signedIn()
        _ = await model.verify(Self.subscription(nil))
        await advance(2000)
        _ = await model.verify(Self.subscription(nil))
        #expect(timers.count == 3)
        let reads = backend.count("status \(Self.a)")
        for ms in [3000, 5000, 7000] { await advance(ms) }
        #expect(backend.count("status \(Self.a)") == reads + 3 && timers.count == 0)
    }

    /// A status read sent before the backend took the purchase says nothing of it.
    @Test func aVerifyOutranksAnEarlierRead() async {
        let model = await signedIn()
        backend.held = ["status \(Self.a)"]
        await advance(5000)
        model.readStatusTwice()
        await settle()
        #expect(backend.waits("status \(Self.a)"))
        backend.verify[Self.a] = Self.supports("apple")
        #expect(await model.verify(Self.subscription(nil)) == .verified)
        backend.release("status \(Self.a)")
        await settle()
        #expect(model.isSupporter)
        backend.status[Self.a] = Self.supports("apple", "stripe")
        await advance(3000)
        #expect(model.server.supporter?.sources == ["apple", "stripe"])
    }

    // MARK: A change of account

    @Test func theNextAccountStartsOver() async {
        let model = await signedIn()
        model.offersChanged(.loaded([SupportOffer(plan: .monthly, displayPrice: "$3.99")]))
        model.canMakePaymentsChanged(false)
        model.storeChanged(.subscription(Self.subscription(nil)))
        await model.loadToken()
        #expect(model.token == .ready(Self.tokenA))
        backend.verify[Self.a] = Self.other
        _ = await model.verify(Self.subscription(nil))
        backend.verify[Self.a] = .status(503)
        _ = await model.verify(Self.subscription(nil))
        model.activityChanged(.pending)
        #expect(model.linkedElsewhere && timers.count == 3)

        let mine = backend.count("status \(Self.a)")
        model.accountChanged(to: Self.b)
        #expect(model.server == .unknown && model.token == .unknown && !model.linkedElsewhere && model.activity == .idle)
        #expect(model.offers == .loaded([SupportOffer(plan: .monthly, displayPrice: "$3.99")]))
        #expect(!model.canMakePayments && model.store == .subscription(Self.subscription(nil)))
        await settle()
        await advance(15_000)
        #expect(backend.count("status \(Self.a)") == mine, "nothing more is asked for the account left")
        #expect(backend.count("status \(Self.b)") == 2)
        #expect(model.server == .answered(nil) && timers.count == 0)

        let log = backend.log
        model.accountChanged(to: Self.b)
        model.accountChanged(to: "")
        await settle()
        await advance(15_000)
        #expect(backend.log == log && model.server == .answered(nil))
    }

    @Test func anAnswerForTheAccountLeft() async {
        let model = make()
        backend.status[Self.a] = Self.supports("stripe")
        backend.held = ["status \(Self.a)", "status \(Self.b)", "account-token \(Self.a)", "verify \(Self.a)"]
        model.accountChanged(to: Self.a)
        model.storeChanged(.subscription(Self.subscription(Self.tokenA)))
        backend.verify[Self.a] = Self.supports("apple")
        let verifying = Task { await model.verify(Self.subscription(Self.tokenA)) }
        await settle()
        #expect(backend.waits("status \(Self.a)") && backend.waits("account-token \(Self.a)") && backend.waits("verify \(Self.a)"))

        model.accountChanged(to: Self.b)
        await settle()
        backend.release("status \(Self.a)")
        await settle()
        #expect(model.server == .unknown)
        backend.release("verify \(Self.a)")
        #expect(await verifying.value == .verified, "its transaction is finished all the same")
        #expect(model.server == .unknown && !model.isSupporter)
        backend.release("account-token \(Self.a)")
        await settle()
        #expect(model.token == .ready(Self.tokenB), "its own")
        #expect(model.inputs(online: true, signedIn: true, backendConfigured: true).token == .ready(Self.tokenB))
        backend.release("status \(Self.b)")
        await settle()
        #expect(model.server == .answered(nil) && !model.isSupporter)

        // What came for the account left was kept for it.
        model.accountChanged(to: Self.a)
        #expect(model.token == .ready(Self.tokenA))
        await settle()
        #expect(backend.count("account-token \(Self.a)") == 1)
    }

    @Test(arguments: [MockTransport.Answer.status(503), other]) func aVerifyThatFailsForTheAccountLeft(_ answer: MockTransport.Answer) async {
        let model = await signedIn()
        backend.verify[Self.a] = answer
        backend.held = ["verify \(Self.a)"]
        let verifying = Task { await model.verify(Self.subscription(nil)) }
        await settle()
        model.accountChanged(to: Self.b)
        await settle()
        await advance(3000)
        backend.release("verify \(Self.a)")
        _ = await verifying.value
        #expect(timers.count == 0 && !model.linkedElsewhere)
    }

    /// There, back, and there again before the first read answers: only the
    /// visit that asked reads its answer.
    @Test func thereAndBack() async {
        let model = make()
        backend.status[Self.a] = Self.supports("stripe")
        backend.held = ["status \(Self.a)"]
        model.accountChanged(to: Self.a)
        await settle()
        model.accountChanged(to: Self.b)
        await settle()
        model.accountChanged(to: Self.a)
        await settle()
        #expect(backend.count("status \(Self.a)") == 2)
        backend.release("status \(Self.a)")
        await settle()
        #expect(model.isSupporter)
    }

    @Test func tokensAreKeptByAccount() async {
        let model = await signedIn()
        let held = AppStoreReading.subscription(Self.subscription(Self.tokenA))
        model.storeChanged(held)
        await settle()
        model.accountChanged(to: Self.b)
        #expect(!model.isSupporter && model.token == .unknown)
        model.storeChanged(held)
        await settle()
        #expect(model.token == .ready(Self.tokenB) && !model.isSupporter)

        model.accountChanged(to: Self.a)
        model.storeChanged(held)
        await settle()
        #expect(model.token == .ready(Self.tokenA) && model.isSupporter)
        #expect(backend.count("account-token \(Self.a)") == 1)

        model.accountChanged(to: Self.b)
        model.forgetToken(of: Self.a)
        model.accountChanged(to: Self.a)
        model.storeChanged(held)
        await settle()
        #expect(backend.count("account-token \(Self.a)") == 2 && model.token == .ready(Self.tokenA))
        #expect(backend.count("account-token \(Self.b)") == 1)

        model.signedOut()
        #expect(model.server == .unknown && model.token == .unknown && model.store == .unknown && !model.isSupporter)
        for (did, token) in [(Self.a, Self.tokenA), (Self.b, Self.tokenB)] {
            let asked = backend.count("account-token \(did)")
            model.accountChanged(to: did)
            #expect(model.token == .unknown)
            model.storeChanged(held)
            await settle()
            #expect(backend.count("account-token \(did)") == asked + 1 && model.token == .ready(token))
        }
    }

    @Test func aTokenForgottenWhileAsked() async {
        let model = await signedIn()
        backend.held = ["account-token \(Self.a)"]
        let first = Task { await model.loadToken() }
        await settle()
        model.accountChanged(to: Self.b)
        model.forgetToken(of: Self.a)
        backend.release("account-token \(Self.a)")
        await first.value
        model.accountChanged(to: Self.a)
        await model.loadToken()
        #expect(backend.count("account-token \(Self.a)") == 2 && model.token == .ready(Self.tokenA))
    }

    /// One bought without a token can't name its account, but the backend has:
    /// it isn't counted for the next account while that one is asked about.
    @Test func aSubscriptionWithNoToken() async {
        let model = await signedIn()
        let held = Self.subscription(nil)
        model.storeChanged(.subscription(held))
        backend.verify = [Self.a: Self.supports("apple"), Self.b: Self.other]
        #expect(await model.verify(held) == .verified)
        model.accountChanged(to: Self.b)
        #expect(model.linkedElsewhere && !model.isSupporter)
        model.storeChanged(.subscription(held))
        #expect(model.linkedElsewhere)
        #expect(await model.verify(held) == .otherAccount)
        // Another subscription is asked about afresh.
        model.storeChanged(.subscription(Self.subscription(nil, id: "2000000000000002")))
        #expect(!model.linkedElsewhere && model.isSupporter)
        model.accountChanged(to: Self.a)
        model.storeChanged(.subscription(held))
        #expect(!model.linkedElsewhere && model.isSupporter)
        // The backend moved it: the last word stands.
        model.accountChanged(to: Self.b)
        backend.verify[Self.b] = Self.supports("apple")
        #expect(await model.verify(held) == .verified)
        #expect(!model.linkedElsewhere)
        model.accountChanged(to: Self.a)
        #expect(model.linkedElsewhere)
    }

    /// A new start after a lapse keeps the original transaction and carries the
    /// token of the account that bought it: what the backend said of the one
    /// before it says nothing of this one, and nor does its silence.
    @Test func boughtAgainForAnotherAccount() async {
        let model = await signedIn()
        let first = Self.subscription(Self.tokenA), again = Self.subscription(Self.tokenB)
        model.storeChanged(.subscription(first))
        backend.verify = [Self.a: Self.supports("apple"), Self.b: Self.other]
        #expect(await model.verify(first) == .verified)
        model.accountChanged(to: Self.b)
        await model.loadToken()
        #expect(await model.verify(first) == .otherAccount)
        #expect(model.linkedElsewhere && !model.isSupporter)

        backend.verify[Self.b] = .status(503)
        model.storeChanged(.subscription(again))
        #expect(!model.linkedElsewhere && model.isSupporter, "this account just paid for it")
        #expect(await model.verify(again) == .retryLater)
        #expect(!model.linkedElsewhere && model.isSupporter)
        // And it is the other account's now.
        model.accountChanged(to: Self.a)
        await settle()
        #expect(model.token == .ready(Self.tokenA) && !model.isSupporter)
    }

    /// The App Store may hold another subscription by the time the backend has
    /// decided about one.
    @Test func anAnswerAboutTheSubscriptionBefore() async {
        let model = await signedIn()
        let before = Self.subscription(nil), now = Self.subscription(nil, id: "2000000000000002")
        backend.verify[Self.a] = Self.other
        backend.held = ["verify \(Self.a)"]
        model.storeChanged(.subscription(before))
        let refused = Task { await model.verify(before) }
        await settle()
        model.storeChanged(.subscription(now))
        backend.release("verify \(Self.a)")
        #expect(await refused.value == .otherAccount)
        #expect(!model.linkedElsewhere && model.isSupporter, "the one refused isn't the one held")

        // The other way round: taking one doesn't clear the one held.
        #expect(await model.verify(now) == .otherAccount)
        #expect(model.linkedElsewhere)
        backend.verify[Self.a] = Self.supports("stripe")
        #expect(await model.verify(before) == .verified)
        #expect(model.linkedElsewhere)
        model.storeChanged(.subscription(before))
        #expect(!model.linkedElsewhere)
    }

    /// The account a subscription was bought for deleted its data
    /// (docs/design/account-deletion.md §9.6): it is nobody's until a Restore
    /// here, and looking never takes it.
    @Test func nobodysUntilARestore() async {
        let model = await signedIn(), theirs = Self.subscription(Self.tokenB)
        await model.loadToken()
        backend.verify[Self.a] = .json(["success": true, "supporter": .null, "unclaimed": true])
        await model.askWhose()
        model.storeChanged(.subscription(Self.subscription(Self.tokenA)))
        await model.askWhose()
        #expect(backend.count("verify \(Self.a)") == 0, "none, or this account's own, needs no asking")
        model.storeChanged(.subscription(theirs))
        await model.askWhose()
        await model.askWhose()
        #expect(backend.count("verify \(Self.a)") == 1)
        #expect(model.unclaimed && !model.claimed && !model.linkedElsewhere && !model.isSupporter)
        #expect(await model.verify(theirs) == .unclaimed, "a purchase the App Store tells of again")

        backend.verify[Self.a] = Self.supports("appstore")
        #expect(await model.verify(theirs, claim: true) == .verified)
        #expect(model.claimed && !model.unclaimed && model.isSupporter)
        // Another account's answer is its own.
        backend.verify[Self.b] = Self.other
        model.accountChanged(to: Self.b)
        #expect(!model.claimed && !model.unclaimed && model.linkedElsewhere)
    }

    /// Every way the support is paid for, as the page that deletes the data
    /// says it: nil until the backend has said.
    @Test func whatIsBilled() async {
        let model = make()
        backend.status[Self.a] = .json(["success": true, "supporter": .null, "billing": [
            ["provider": "stripe", "renews": true, "until": "2027-03-03T00:00:00Z"], ["provider": "patreon", "renews": .null, "until": .null], 7,
        ]])
        model.accountChanged(to: Self.a)
        #expect(model.billing == nil)
        await settle()
        #expect(model.billing == [SupportBill(provider: "stripe", renews: true, until: "2027-03-03T00:00:00Z"), SupportBill(provider: "patreon")])
        // One from before the backend said it.
        backend.status[Self.a] = Self.notOne
        await model.readStatus(force: true)
        #expect(model.billing == nil)
        model.signedOut()
        #expect(model.billing == nil)
    }

    @Test func signedOutKeepsNoAccount() async {
        let model = await signedIn()
        model.offersChanged(.loaded([]))
        #expect(model.offers == .unavailable)
        model.offersChanged(.loading)
        model.storeChanged(.subscription(Self.subscription(nil)))
        backend.verify[Self.a] = Self.other
        _ = await model.verify(Self.subscription(nil))
        backend.verify[Self.a] = .status(503)
        _ = await model.verify(Self.subscription(nil))
        model.activityChanged(.purchasing(.yearly))
        backend.held = ["status \(Self.a)"]
        async let reading: Void = model.readStatus(force: true)
        await settle()
        backend.status[Self.a] = Self.supports("stripe")

        model.signedOut()
        #expect(model.server == .unknown && model.store == .unknown && model.token == .unknown)
        #expect(!model.linkedElsewhere && model.activity == .idle && timers.count == 0)
        #expect(model.offers == .loading, "what the App Store sells is nobody's")
        backend.release("status \(Self.a)")
        await reading
        await advance(15_000)
        #expect(model.server == .unknown && timers.count == 0)
        // Signing in again as the same account starts over.
        model.accountChanged(to: Self.a)
        await settle()
        #expect(model.isSupporter)
    }
}
