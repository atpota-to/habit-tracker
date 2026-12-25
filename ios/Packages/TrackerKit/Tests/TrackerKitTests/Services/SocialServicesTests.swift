// 03-services.md §5.12, and 24-supporters-storekit.md §10.1's cases for
// `SupporterService`: levels, referrals, supporters and reports. The rows
// beyond them come from driving `src/services/*.js` with a fake `fetch`
// (node 22).

import Foundation
import Synchronization
import Testing
@testable import TrackerKit
#if canImport(FoundationNetworking)
import FoundationNetworking
#endif

/// What an `onError` heard.
final class HeardErrors: Sendable {
    private let log = Mutex<[any Error]>([])
    var all: [any Error] { log.withLock { $0 } }
    var count: Int { log.withLock { $0.count } }
    var handler: ReadErrorHandler { { error in self.log.withLock { $0.append(error) } } }
}

enum ServiceRig {
    static let backend = AppConfig(backendURL: URL(string: "https://bff.example/"), supabaseURL: nil, supabaseAnonKey: nil,
                                   webAppURL: nil, oauthCallbackURL: AppConfig.defaultOAuthCallback)

    static func body(_ request: HTTPRequest?) -> String {
        String(decoding: request?.body ?? Data(), as: UTF8.self)
    }
}

// MARK: - Levels

struct LevelingServiceTests {
    @Test func aRowAsALevel() {
        #expect(LevelingService.toLevel(["did": "d", "handle": .null, "xp": "120", "equipped_badge": .null])
            == UserLevel(did: "d", handle: nil, xp: 120, equippedBadge: ""))
        #expect(LevelingService.toLevel(["did": "d", "handle": "h.test", "xp": "abc", "equipped_badge": "streak-7"])
            == UserLevel(did: "d", handle: "h.test", xp: 0, equippedBadge: "streak-7"))
        #expect(LevelingService.toLevel(["did": "d", "handle": "", "xp": .null]) == UserLevel(did: "d", xp: 0))
        #expect(LevelingService.toLevel(nil) == nil)
        #expect(LevelingService.toLevel(["xp": 5]) == nil)
    }

    @Test func oneLevel() async throws {
        let net = MockTransport(.json([["did": "did:plc:a", "handle": "a.test", "xp": 340, "equipped_badge": "starter"]]),
                                .json([]), .json(["message": "down"], status: 500))
        let service = LevelingService(db: try AppViewClientTests.client(net)), heard = HeardErrors()
        #expect(await service.loadLevel("did:plc:a", onError: heard.handler)
            == UserLevel(did: "did:plc:a", handle: "a.test", xp: 340, equippedBadge: "starter"))
        #expect(await service.loadLevel("did:plc:a", onError: heard.handler) == nil)
        #expect(heard.count == 0)
        #expect(await service.loadLevel("did:plc:a", onError: heard.handler) == nil)
        #expect(heard.all.map { ($0 as? PostgRESTError)?.message } == ["down"])
        #expect(net.urls[0] == "https://db.example/rest/v1/trackerapp_levels?select=did%2Chandle%2Cxp%2Cequipped_badge&did=eq.did%3Aplc%3Aa")
        #expect(await service.loadLevel(nil, onError: heard.handler) == nil)
        #expect(await service.loadLevel("", onError: heard.handler) == nil)
        #expect(net.requests.count == 3 && heard.count == 1)
    }

    @Test func several() async throws {
        let net = MockTransport(.json([["did": "did:plc:a", "xp": 1], ["did": "did:plc:b", "xp": 0]]), .status(500))
        let service = LevelingService(db: try AppViewClientTests.client(net))
        let dids = ["did:plc:a", nil, "", "did:plc:b", "did:plc:a", "did:plc:c"]
        #expect(await service.loadLevels(dids) == ["did:plc:a": UserLevel(did: "did:plc:a", xp: 1),
                                                   "did:plc:b": UserLevel(did: "did:plc:b", xp: 0)])
        #expect(await service.loadLevels(dids) == [:])
        #expect(net.urls[0].hasSuffix("&did=in.%28did%3Aplc%3Aa%2Cdid%3Aplc%3Ab%2Cdid%3Aplc%3Ac%29"))
        #expect(await service.loadLevels([nil, ""]) == [:])
        #expect(net.requests.count == 2)
    }

    @Test func theLeaderboard() async throws {
        let net = MockTransport(.json([["did": "did:plc:a", "xp": 900], ["did": "did:plc:b", "xp": "40"], ["did": "did:plc:c", "xp": 0]]),
                                .status(500))
        let service = LevelingService(db: try AppViewClientTests.client(net)), heard = HeardErrors()
        #expect(await service.loadLeaderboard(onError: heard.handler)
            == [UserLevel(did: "did:plc:a", xp: 900), UserLevel(did: "did:plc:b", xp: 40)])
        #expect(net.urls[0] == "https://db.example/rest/v1/trackerapp_levels?select=did%2Chandle%2Cxp%2Cequipped_badge&order=xp.desc&limit=50")
        #expect(heard.count == 0)
        #expect(await service.loadLeaderboard(limit: 5, onError: heard.handler) == [])
        #expect(net.urls[1].hasSuffix("&limit=5"))
        #expect(heard.count == 1)
    }

    @Test func noAppView() async {
        let service = LevelingService(db: nil), heard = HeardErrors()
        #expect(!service.isConfigured)
        #expect(await service.loadLevel("did:plc:a", onError: heard.handler) == nil)
        #expect(await service.loadLevels(["did:plc:a"]) == [:])
        #expect(await service.loadLeaderboard(onError: heard.handler) == [])
        #expect(heard.count == 0)
    }

    // MARK: The cache

    @Test func aLevelIsReadOnce() async throws {
        let net = MockTransport(.json([["did": "did:plc:a", "xp": 5]]), .json([]))
        let service = LevelingService(db: try AppViewClientTests.client(net)), cache = UserLevelCache()
        #expect(await cache.cached("did:plc:a") == nil)
        for _ in 0..<2 { #expect(await cache.level(for: "did:plc:a", loader: service)?.xp == 5) }
        for _ in 0..<2 { #expect(await cache.level(for: "did:plc:none", loader: service) == nil) }
        #expect(net.requests.count == 2)
        #expect(await cache.cached("did:plc:none") == .some(nil))
        #expect(await cache.cached("did:plc:a") == .some(UserLevel(did: "did:plc:a", xp: 5)))
    }

    @Test func aFailedReadIsNeverKept() async throws {
        let net = MockTransport(.status(500), .json([["did": "did:plc:a", "xp": 5]]))
        let service = LevelingService(db: try AppViewClientTests.client(net)), cache = UserLevelCache()
        #expect(await cache.level(for: "did:plc:a", loader: service) == nil)
        #expect(await cache.cached("did:plc:a") == nil)
        #expect(await cache.level(for: "did:plc:a", loader: service)?.xp == 5)
    }

    @Test func aPageOfLevelsAnswersForEachOfThem() async throws {
        let net = MockTransport()
        let service = LevelingService(db: try AppViewClientTests.client(net)), cache = UserLevelCache()
        await cache.prime(["did:plc:a": UserLevel(did: "did:plc:a", xp: 7)])
        #expect(await cache.level(for: "did:plc:a", loader: service)?.xp == 7)
        #expect(await cache.cached("did:plc:b") == nil)
        #expect(net.requests.isEmpty)
    }

    /// A page's levels landing while one person's own read is out and fails.
    @Test func aFailedReadGivesWhatLandedMeanwhile() async throws {
        let cache = UserLevelCache()
        let net = MockTransport { _ in
            await cache.prime(["did:plc:a": UserLevel(did: "did:plc:a", xp: 7)])
            return HTTPResponse(status: 500)
        }
        #expect(await cache.level(for: "did:plc:a", loader: LevelingService(db: try AppViewClientTests.client(net)))?.xp == 7)
    }

    @Test func darkIsNotKnown() async {
        let cache = UserLevelCache()
        #expect(await cache.level(for: "did:plc:a", loader: LevelingService(db: nil)) == nil)
        #expect(await cache.level(for: "", loader: LevelingService(db: nil)) == nil)
        #expect(await cache.cached("did:plc:a") == nil)
    }
}

// MARK: - Referrals

struct ReferralServiceTests {
    static func service(_ net: MockTransport? = nil, kv: any KeyValueStore = MemoryKeyValueStore(),
                        origin: String? = "https://app.example") throws -> ReferralService {
        ReferralService(db: try net.map { try AppViewClientTests.client($0) }, kv: kv, webAppURL: origin.flatMap { URL(string: $0) })
    }

    @Test(arguments: [(0, nil), (1, "Friend"), (2, "Friend"), (3, "Advocate"), (9, "Advocate"), (10, "Ambassador"),
                      (24, "Ambassador"), (25, "Champion"), (99, "Champion"), (-4, nil)] as [(Int, String?)])
    func tiers(_ count: Int, _ name: String?) {
        #expect(ReferralLadder.tier(count) == name)
    }

    @Test func theLadder() {
        #expect(ReferralLadder.tiers == [ReferralTier(min: 1, name: "Friend"), ReferralTier(min: 3, name: "Advocate"),
                                         ReferralTier(min: 10, name: "Ambassador"), ReferralTier(min: 25, name: "Champion")])
        #expect(ReferralLadder.perks(3)
            == ReferralPerks(count: 3, xp: 300, premiumSchemes: true, supporter: false, tier: "Advocate"))
        #expect(ReferralLadder.perks(10)
            == ReferralPerks(count: 10, xp: 1000, premiumSchemes: true, supporter: true, tier: "Ambassador"))
        #expect(ReferralLadder.perks(-4) == ReferralPerks(count: 0, xp: 0, premiumSchemes: false, supporter: false, tier: nil))
        for n in [0, 2] { #expect(ReferralLadder.nextReward(n) == ReferralReward(at: 3, reward: "all premium color schemes")) }
        for n in [3, 9] { #expect(ReferralLadder.nextReward(n) == ReferralReward(at: 10, reward: "supporter perks, free")) }
        #expect(ReferralLadder.nextReward(10) == nil)
    }

    @Test func counts() async throws {
        let net = MockTransport(.status(500), .json([]), .json([["referrals": 4]]), .json([["referrals": -2]]), .json([["referrals": "7"]]))
        let service = try Self.service(net)
        #expect(await service.readReferralCount("did:plc:a") == nil)
        #expect(await service.readReferralCount("did:plc:a") == 0)
        #expect(await service.readReferralCount("did:plc:a") == 4)
        #expect(await service.readReferralCount("did:plc:a") == 0)
        #expect(await service.readReferralCount("did:plc:a") == 7)
        #expect(net.urls[0] == "https://db.example/rest/v1/trackerapp_referrals?select=referrals&referrer_did=eq.did%3Aplc%3Aa")
        #expect(await service.readReferralCount(nil) == nil)
        #expect(await service.readReferralCount("") == nil)
        #expect(await (try Self.service()).readReferralCount("did:plc:a") == nil)
        #expect(net.requests.count == 5)
    }

    /// A request that never reached the AppView is tried four times, then unknown.
    @Test func aCountNobodyAnswered() async throws {
        let net = MockTransport(.offline, .offline, .offline, .offline)
        #expect(await (try Self.service(net)).readReferralCount("did:plc:a") == nil)
        #expect(net.requests.count == 4)
    }

    @Test func aCountThatFallsBackToNone() async throws {
        let net = MockTransport(.status(500), .json([["referrals": 3]]), .json([]))
        let service = try Self.service(net)
        #expect(await service.loadReferralCount("did:plc:a") == 0)
        #expect(await service.loadReferralStats("did:plc:a") == ReferralLadder.perks(3))
        #expect(await service.loadReferralCount("did:plc:a") == 0)
        #expect(await (try Self.service()).loadReferralCount("did:plc:a") == 0)
    }

    @Test func whoReferredMost() async throws {
        let net = MockTransport(.json([
            ["referrer_did": "did:plc:a", "handle": "a.test", "referrals": 12],
            ["referrer_did": "did:plc:b", "handle": .null, "referrals": "3"],
            ["referrer_did": "did:plc:c", "handle": "c.test", "referrals": 0],
        ]), .status(500))
        let service = try Self.service(net)
        let top = await service.loadReferralLeaderboard()
        #expect(top.map(\.did) == ["did:plc:a", "did:plc:b"])
        #expect(top.map(\.handle) == ["a.test", nil])
        #expect(top.map(\.referrals) == [12, 3])
        #expect(net.urls[0] == "https://db.example/rest/v1/trackerapp_referrals"
            + "?select=referrer_did%2Chandle%2Creferrals&order=referrals.desc&limit=25")
        #expect(await service.loadReferralLeaderboard().isEmpty)
        #expect(await (try Self.service()).loadReferralLeaderboard().isEmpty)
    }

    @Test func inviteLinks() throws {
        let service = try Self.service()
        #expect(service.buildInviteLink(handle: "@alex.bsky.social", did: nil) == "https://app.example/?ref=alex.bsky.social")
        #expect(service.buildInviteLink(handle: "@alex.bsky.social", did: "did:plc:a", path: "challenge/x", params: [
            ("c", "at://did:plc:a/to.atpota.tracker.challenge/1"), ("e", ""), ("n", nil),
        ]) == "https://app.example/challenge/x?ref=alex.bsky.social&c=at%3A%2F%2Fdid%3Aplc%3Aa%2Fto.atpota.tracker.challenge%2F1")
        #expect(service.buildInviteLink(handle: "", did: "did:plc:a", path: "") == "https://app.example/?ref=did%3Aplc%3Aa")
        #expect(service.buildInviteLink(handle: nil, did: nil) == "https://app.example/")
        #expect(try Self.service(origin: "https://app.example/").buildInviteLink(handle: "a.test", did: nil) == "https://app.example/?ref=a.test")
        #expect(try Self.service(origin: nil).buildInviteLink(handle: "a.test", did: nil) == "/?ref=a.test")
    }

    @Test func aLinkThatOpenedTheApp() throws {
        let kv = MemoryKeyValueStore()
        let service = try Self.service(kv: kv)
        func capture(_ link: String) throws -> String? { service.captureRef(from: try #require(URL(string: link))) }
        #expect(try capture("https://app.example/") == nil)
        #expect(service.pendingRef() == nil)
        #expect(try capture("https://app.example/?ref=mira.bsky.social") == "mira.bsky.social")
        #expect(kv.string(forKey: "tracker-pending-ref") == "mira.bsky.social")
        #expect(try capture("https://app.example/challenge/x?c=1") == "mira.bsky.social")
        #expect(try capture("https://app.example/?ref=") == "mira.bsky.social")
        #expect(try capture("https://app.example/?a=1&ref=did%3Aplc%3Ajonas&ref=other") == "did:plc:jonas")
        #expect(service.pendingRef() == "did:plc:jonas")
        service.clearPendingRef()
        #expect(service.pendingRef() == nil)
        #expect(kv.string(forKey: "tracker-pending-ref") == nil)
    }

    /// A sign-in's parameters come off first, so what is kept is the invite.
    @Test func aLinkCarryingASession() throws {
        let service = try Self.service()
        let link = try #require(URL(string: "https://app.example/?session=TOKEN&did=did:plc:evil&signin=n1?ref=jonas"))
        #expect(service.captureRef(from: link) == "jonas")
    }
}

// MARK: - Supporters

struct SupporterServiceTests {
    static func service(_ net: MockTransport, config: AppConfig = ServiceRig.backend, db: AppViewClient? = nil) -> SupporterService {
        SupporterService(config: config, transport: net, db: db)
    }

    static let noBackend = AppViewClientTests.config()

    // MARK: Who supports the app

    @Test func currentSupporters() async throws {
        let net = MockTransport(.json([["did": "did:plc:a"]]), .status(500))
        let service = Self.service(net, db: try AppViewClientTests.client(net))
        #expect(await service.readSupporterSet(["did:plc:a", "did:plc:b", nil, "", "did:plc:a"]) == ["did:plc:a"])
        #expect(net.urls == ["https://db.example/rest/v1/trackerapp_supporters?select=did&status=eq.active"
                             + "&did=in.%28did%3Aplc%3Aa%2Cdid%3Aplc%3Ab%29"])
        #expect(await service.readSupporterSet(["did:plc:a"]) == nil)
        #expect(await service.readSupporterSet([]) == [])
        #expect(net.requests.count == 2)
    }

    @Test func supportersNobodyAnsweredFor() async throws {
        let net = MockTransport(.offline, .offline, .offline, .offline)
        #expect(await Self.service(net, db: try AppViewClientTests.client(net)).readSupporterSet(["did:plc:a"]) == nil)
        #expect(await Self.service(net).readSupporterSet(["did:plc:a"]) == nil)
        #expect(await Self.service(net).readSupporterSet([]) == nil)
    }

    // MARK: Your own status

    static func status(_ answer: MockTransport.Answer) async -> SupportInfo {
        await service(MockTransport(answer)).fetchSupportInfo(token: "tok")
    }

    @Test func yourSupport() async {
        let net = MockTransport(.json([
            "success": true, "authenticated": true, "stripeConfigured": true, "appStoreConfigured": false,
            "supporter": ["active": true, "tier": "monthly", "source": "stripe", "sources": ["stripe"]],
        ]))
        #expect(await Self.service(net).fetchSupportInfo(token: "tok") == SupportInfo(
            ok: true, supporter: SupporterInfo(active: true, tier: "monthly", source: "stripe", sources: ["stripe"]),
            stripeConfigured: true))
        #expect(net.urls == ["https://bff.example/api/stripe/status"])
        #expect(net.requests.first?.method == .GET)
        #expect(net.requests.first?.headers == ["Authorization": "Bearer tok"])
    }

    @Test func anOlderBackendNamesOneSource() async {
        func supporter(_ json: JSONValue) async -> SupporterInfo? {
            await Self.status(.json(["success": true, "supporter": json])).supporter
        }
        #expect(await supporter(["active": true, "tier": "monthly", "source": "patreon"])?.sources == ["patreon"])
        #expect(await supporter(["active": true, "tier": .null])?.sources == ["stripe"])
        #expect(await supporter(["active": false, "source": "stripe"])?.sources == [])
        #expect(await supporter([:]) == SupporterInfo(active: false))
    }

    @Test func notASupporter() async {
        #expect(await Self.status(.json(["success": true, "supporter": .null, "stripeConfigured": true]))
            == SupportInfo(ok: true, supporter: nil, stripeConfigured: true))
        #expect(await Self.status(.json(["success": true, "stripeConfigured": "yes"])) == SupportInfo(ok: true))
    }

    @Test(arguments: [
        MockTransport.Answer.status(503), .status(401), .text("<html>"), .json(["success": false]), .json(.null), .offline,
        .json(["success": true, "supporter": ["active": "yes"]]),
    ])
    func supportThatIsNotKnown(_ answer: MockTransport.Answer) async {
        #expect(await Self.status(answer) == SupportInfo(ok: false, supporter: nil, stripeConfigured: nil))
    }

    @Test func nobodyToAsk() async {
        let net = MockTransport()
        #expect(await Self.service(net).fetchSupportInfo(token: nil) == SupportInfo(ok: false))
        #expect(await Self.service(net).fetchSupportInfo(token: "") == SupportInfo(ok: false))
        #expect(await Self.service(net, config: Self.noBackend).fetchSupportInfo(token: "tok") == SupportInfo(ok: false))
        #expect(net.requests.isEmpty)
    }

    // MARK: The App Store

    @Test func theAccountToken() async throws {
        let net = MockTransport(.json(["success": true, "appAccountToken": "8F6C0B1E-5B0B-4C7C-9C5F-0A5B6E1F2D3C"]))
        #expect(try await Self.service(net).appAccountToken(token: "tok") == "8f6c0b1e-5b0b-4c7c-9c5f-0a5b6e1f2d3c")
        #expect(net.urls == ["https://bff.example/api/appstore/account-token"])
        #expect(net.requests.first?.method == .POST)
        #expect(net.requests.first?.headers == ["Authorization": "Bearer tok"])
    }

    @Test(arguments: [
        (MockTransport.Answer.json(["success": false, "authenticated": false], status: 401), 401, nil),
        (.json(["success": false, "code": "not_configured"], status: 503), 503, "not_configured"),
        (.status(405), 405, nil), (.text("<html>", status: 502), 502, nil),
        (.text("<html>"), nil, nil), (.json(["success": true]), nil, nil),
    ] as [(MockTransport.Answer, Int?, String?)])
    func noAccountToken(_ answer: MockTransport.Answer, _ status: Int?, _ code: String?) async {
        let error = await #expect(throws: XRPCError.self) {
            try await Self.service(MockTransport(answer)).appAccountToken(token: "tok")
        }
        #expect(error?.status == status)
        #expect(error?.code == code)
    }

    @Test func aTokenForNobody() async {
        let net = MockTransport()
        await #expect(throws: XRPCError.self) { try await Self.service(net).appAccountToken(token: nil) }
        await #expect(throws: XRPCError.self) { try await Self.service(net).appAccountToken(token: "") }
        await #expect(throws: XRPCError.self) { try await Self.service(net, config: Self.noBackend).appAccountToken(token: "tok") }
        #expect(net.requests.isEmpty)
        await #expect(throws: URLError.self) { try await Self.service(MockTransport(.offline)).appAccountToken(token: "tok") }
    }

    static func verify(_ answer: MockTransport.Answer) async -> SupportVerifyAnswer {
        await service(MockTransport(answer)).verifyAppStore(token: "tok", signedTransaction: "a.b.c", signedRenewalInfo: nil)
    }

    @Test func aPurchaseTaken() async {
        let apple = SupporterInfo(active: true, tier: "monthly", source: "apple", sources: ["apple"])
        let answer = MockTransport.Answer.json([
            "success": true, "supporter": ["active": true, "tier": "monthly", "source": "apple", "sources": ["apple"]],
        ])
        let net = MockTransport(answer, answer)
        let service = Self.service(net)
        #expect(await service.verifyAppStore(token: "tok", signedTransaction: "a.b.c", signedRenewalInfo: "d.e.f") == .supporter(apple))
        #expect(await service.verifyAppStore(token: "tok", signedTransaction: "a.b/c", signedRenewalInfo: nil) == .supporter(apple))
        #expect(net.urls.allSatisfy { $0 == "https://bff.example/api/appstore/verify" })
        #expect(net.requests.allSatisfy { $0.method == .POST })
        #expect(net.requests.allSatisfy { $0.headers == ["Authorization": "Bearer tok", "Content-Type": "application/json"] })
        #expect(net.requests.map(ServiceRig.body) == [#"{"signedTransaction":"a.b.c","signedRenewalInfo":"d.e.f"}"#, #"{"signedTransaction":"a.b/c"}"#])
        #expect(await Self.verify(.json(["success": true, "supporter": .null])) == .supporter(nil))
    }

    @Test(arguments: [
        (MockTransport.Answer.json(["success": false, "code": "other_account"], status: 409), SupportVerifyAnswer.otherAccount),
        (.json(["success": false, "code": "not_ours"], status: 422), .rejected("not_ours")),
        (.json(["success": false, "code": "family_shared"], status: 422), .rejected("family_shared")),
        (.json(["success": false, "code": "not_purchased"], status: 422), .rejected("not_purchased")),
        (.json(["success": false, "code": "no_transaction"], status: 422), .rejected("no_transaction")),
        (.json(["success": false, "code": "invalid"], status: 400), .rejected("invalid")),
        (.json(["success": false, "authenticated": false], status: 401), .unavailable),
        (.json(["success": false, "code": "not_configured"], status: 503), .unavailable),
        (.json(["success": false], status: 500), .unavailable),
        (.json(["success": false, "error": "Method not allowed"], status: 405), .unavailable),
        (.offline, .unavailable), (.text("<html>"), .unavailable), (.text("<html>", status: 400), .unavailable),
        // Not the endpoint's own words, so nobody has the purchase: whatever
        // stood in between said them.
        (.json(["success": false]), .unavailable), (.json([:]), .unavailable), (.json(["ok": true]), .unavailable),
        (.json([:], status: 400), .unavailable), (.json(["error": ["code": "400"]], status: 400), .unavailable),
        (.json([:], status: 409), .unavailable), (.json([:], status: 422), .unavailable),
    ])
    func whatThePurchaseCameTo(_ answer: MockTransport.Answer, _ expected: SupportVerifyAnswer) async {
        #expect(await Self.verify(answer) == expected)
    }

    @Test func aPurchaseWithNobodyToTellAboutIt() async {
        let net = MockTransport()
        #expect(await Self.service(net).verifyAppStore(token: nil, signedTransaction: "a.b.c", signedRenewalInfo: nil) == .unavailable)
        #expect(await Self.service(net, config: Self.noBackend)
            .verifyAppStore(token: "tok", signedTransaction: "a.b.c", signedRenewalInfo: nil) == .unavailable)
        #expect(net.requests.isEmpty)
    }
}

// MARK: - Reports

struct ReportServiceTests {
    static let entry = ReportSubject(type: .entry, did: "did:plc:a", uri: "at://did:plc:a/to.atpota.tracker.entry/1",
                                     collection: "to.atpota.tracker.entry")

    static func service(_ net: MockTransport, config: AppConfig = ServiceRig.backend) -> ReportService {
        ReportService(config: config, transport: net)
    }

    @Test func theWords() {
        #expect(ReportService.reasons.map(\.value) == ["spam", "harassment", "inappropriate", "misleading", "other"])
        #expect(ReportService.reasons.map(\.label) == ["Spam", "Harassment", "Inappropriate", "Misleading", "Something else"])
        #expect(ReportService.reasons.map(\.help) == [
            "Ads, scams or the same thing over and over", "Aimed at someone, or abusive", "Something that doesn’t belong here",
            "Pretending to be someone else, or false claims", "Tell us what in the note, if you can",
        ])
        #expect(ReportService.detailsMax == 1000)
        #expect(ReportService.subjectLabels == ["account": "account", "tracker": "tracker", "entry": "entry", "challenge": "challenge"])
        #expect(ReportService.subjectLabel("entry") == "entry")
        #expect(ReportService.subjectLabel("comment") == "content")
        #expect(ReportService.subjectLabel("nope") == "content")
        #expect(ReportService.subjectLabel(nil) == "content")
    }

    @Test func aReport() async throws {
        let kept = MockTransport.Answer.json(["success": true, "duplicate": true, "report": ["id": 7]])
        let net = MockTransport(kept, kept, kept)
        let service = Self.service(net)
        #expect(service.reportingEnabled)
        #expect(try await service.submitReport(token: "tok", subject: Self.entry, reason: "spam",
                                               details: String(repeating: "x", count: 1200)) == ["id": 7])
        _ = try await service.submitReport(token: "tok", subject: ReportSubject(type: .account, did: "did:plc:a"), reason: "other", details: "")
        _ = try await service.submitReport(token: "tok", subject: nil, reason: "other")
        #expect(net.urls == Array(repeating: "https://bff.example/moderation/report", count: 3))
        #expect(net.requests.allSatisfy { $0.method == .POST })
        #expect(net.requests.allSatisfy { $0.headers == ["Authorization": "Bearer tok", "Content-Type": "application/json"] })
        #expect(net.requests.map(ServiceRig.body) == [
            #"{"subjectType":"entry","reason":"spam","subjectUri":"at://did:plc:a/to.atpota.tracker.entry/1","subjectDid":"did:plc:a","#
                + #""subjectCollection":"to.atpota.tracker.entry","details":""# + String(repeating: "x", count: 1000) + #""}"#,
            #"{"subjectType":"account","reason":"other","subjectUri":null,"subjectDid":"did:plc:a","subjectCollection":null,"details":null}"#,
            #"{"reason":"other","subjectUri":null,"subjectDid":null,"subjectCollection":null,"details":null}"#,
        ])
    }

    /// The note is cut in UTF-16 units, as the backend counts it.
    @Test func aLongNoteOfEmoji() async throws {
        let net = MockTransport(.json(["success": true, "report": ["id": 1]]))
        _ = try await Self.service(net).submitReport(token: "tok", subject: nil, reason: "other", details: String(repeating: "🏃", count: 501))
        #expect(ServiceRig.body(net.requests.first).hasSuffix(#""details":""# + String(repeating: "🏃", count: 500) + #""}"#))
    }

    @Test(arguments: [
        (MockTransport.Answer.json(["code": "rate_limited", "error": "Too many reports. Try again later."], status: 429),
         XRPCError(status: 429, code: "rate_limited", message: "Too many reports. Try again later."), ReportFailure.rateLimited),
        (.json(["code": "not_configured", "error": "Reporting is not set up here"], status: 503),
         XRPCError(status: 503, code: "not_configured", message: "Reporting is not set up here"), .unavailable),
        (.json(["authenticated": false], status: 401), XRPCError(status: 401, code: nil, message: "Report failed (401)"), .signedOut),
        (.status(500), XRPCError(status: 500, code: nil, message: "Report failed (500)"), .error),
        (.json(["success": false, "error": "No"]), XRPCError(status: 200, code: nil, message: "No"), .error),
        // A page with a good status is a report nobody took.
        (.text("<html>"), XRPCError(status: nil, code: nil, message: "Report failed (200)"), .error),
    ])
    func aReportNotTaken(_ answer: MockTransport.Answer, _ expected: XRPCError, _ read: ReportFailure) async {
        let error = await #expect(throws: XRPCError.self) {
            try await Self.service(MockTransport(answer)).submitReport(token: "tok", subject: Self.entry, reason: "spam")
        }
        #expect(error == expected)
        #expect(Moderation.reportFailure(status: error?.status, code: error?.code) == read)
    }

    @Test func aReportNobodyAnswered() async {
        await #expect(throws: URLError.self) {
            try await Self.service(MockTransport(.offline)).submitReport(token: "tok", subject: Self.entry, reason: "spam")
        }
        #expect(Moderation.reportFailure(status: nil, code: nil) == .error)
        #expect(Moderation.reportFailure(status: nil, code: nil, online: false) == .offline)
    }

    @Test func nowhereToSendOne() async {
        let net = MockTransport()
        let dark = Self.service(net, config: AppViewClientTests.config())
        #expect(!dark.reportingEnabled)
        let none = await #expect(throws: XRPCError.self) { try await dark.submitReport(token: "tok", subject: Self.entry, reason: "spam") }
        #expect(none == XRPCError(status: nil, code: "not_configured", message: "Reporting is not configured."))
        for token in [nil, ""] {
            let out = await #expect(throws: XRPCError.self) {
                try await Self.service(net).submitReport(token: token, subject: Self.entry, reason: "spam")
            }
            #expect(out == XRPCError(status: 401, code: nil, message: "You must be signed in to report."))
        }
        #expect(net.requests.isEmpty)
    }
}
