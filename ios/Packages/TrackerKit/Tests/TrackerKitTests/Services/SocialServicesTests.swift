import Foundation
import Testing
@testable import TrackerKit
#if canImport(FoundationNetworking)
import FoundationNetworking
#endif

/// The smaller social services (03 §2.8.9 to §2.8.14, §3.8, §5.12).
///
/// First the value types unit 2w declared ahead of the services: the
/// referral ladder (03 §5.12's three ladder rows, then every row of
/// `js-value-types.json`) and a discovery row. Then unit 3f's services:
/// `DiscoveryService`, `ReferralService`, `ReportService` and
/// `SupporterService`, 03 §5.12's rows written out, the readings the JS
/// gives an odd answer, and every row of `js-services-social-2.json`,
/// request by request. The leveling rows are in
/// SocialServicesTests+Leveling.swift.
@Suite struct SocialServicesTests {
    // MARK: ReferralLadder (03 §5.12)

    @Test func theTierIsTheLastOneReached() {
        let want: [(Int, String?)] = [
            (0, nil), (1, "Friend"), (2, "Friend"), (3, "Advocate"), (9, "Advocate"), (10, "Ambassador"), (24, "Ambassador"),
            (25, "Champion"), (99, "Champion"),
        ]
        for (count, tier) in want { #expect(ReferralLadder.tier(count) == tier, "\(count)") }
        // The ranks `referralSteps()` reads.
        #expect(ReferralLadder.tiers == [
            ReferralTier(min: 1, name: "Friend"), ReferralTier(min: 3, name: "Advocate"), ReferralTier(min: 10, name: "Ambassador"),
            ReferralTier(min: 25, name: "Champion"),
        ])
    }

    @Test func whatACountIsWorth() {
        #expect(ReferralLadder.perks(3) == ReferralPerks(count: 3, xp: 300, premiumSchemes: true, supporter: false, tier: "Advocate"))
        let ten = ReferralLadder.perks(10)
        #expect(ten.supporter && ten.tier == "Ambassador")
        #expect(ReferralLadder.perks(-4) == ReferralPerks(count: 0, xp: 0, premiumSchemes: false, supporter: false, tier: nil))
    }

    @Test func theOldLaddersNextRung() {
        let schemes = ReferralReward(at: 3, reward: "all premium color schemes")
        let supporter = ReferralReward(at: 10, reward: "supporter perks, free")
        #expect(ReferralLadder.nextReward(0) == schemes && ReferralLadder.nextReward(2) == schemes)
        #expect(ReferralLadder.nextReward(3) == supporter && ReferralLadder.nextReward(9) == supporter)
        #expect(ReferralLadder.nextReward(10) == nil)
    }

    // MARK: The ladder against referralService.js

    private struct Fixture: Decodable {
        var referrals: Referrals

        struct Referrals: Decodable {
            var xp: Int
            var premiumSchemesAt: Int
            var supporterAt: Int
            var tiers: [Tier]
            var counts: [Count]
        }

        struct Tier: Decodable { var min: Int; var name: String }
        struct Reward: Decodable { var at: Int; var reward: String }
        struct Perks: Decodable { var count: Int; var xp: Int; var premiumSchemes: Bool; var supporter: Bool; var tier: String? }
        struct Count: Decodable { var n: Int; var tier: String?; var next: Reward?; var perks: Perks }
    }

    @Test func theLadderIsReferralServices() throws {
        let js = try JSCoreFixture.load("js-value-types", as: Fixture.self).referrals
        #expect(ReferralLadder.xpPerReferral == js.xp)
        #expect(ReferralLadder.premiumSchemesAt == js.premiumSchemesAt)
        #expect(ReferralLadder.supporterAt == js.supporterAt)
        #expect(ReferralLadder.tiers == js.tiers.map { ReferralTier(min: $0.min, name: $0.name) })

        var wrong = Mismatches()
        for row in js.counts {
            wrong.check(ReferralLadder.tier(row.n), row.tier, "referralTier(\(row.n))")
            wrong.check(ReferralLadder.nextReward(row.n), row.next.map { ReferralReward(at: $0.at, reward: $0.reward) }, "nextReferralReward(\(row.n))")
            wrong.check(ReferralLadder.perks(row.n),
                        ReferralPerks(count: row.perks.count, xp: row.perks.xp, premiumSchemes: row.perks.premiumSchemes,
                                      supporter: row.perks.supporter, tier: row.perks.tier),
                        "referralPerks(\(row.n))")
        }
        #expect(wrong.checked == js.counts.count * 3 && js.counts.count >= 38)
        wrong.report("the referral ladder")
    }

    /// A count no ladder was written for neither traps nor wraps.
    @Test func aCountPastAnyLadder() {
        let most = ReferralLadder.perks(.max)
        #expect(most == ReferralPerks(count: .max, xp: .max, premiumSchemes: true, supporter: true, tier: "Champion"))
        #expect(ReferralLadder.perks(.min) == ReferralLadder.perks(0))
        #expect(ReferralLadder.tier(.min) == nil && ReferralLadder.nextReward(.max) == nil)
        #expect(ReferralLadder.nextReward(.min) == ReferralReward(at: 3, reward: "all premium color schemes"))
    }

    // MARK: DiscoveryRow

    private static let run: JSONObject = [
        "uri": "at://did:plc:jonasberg/to.atpota.tracker.number/3krun",
        "did": "did:plc:jonasberg",
        "handle": "jonasberg.bsky.social",
        "kind": "number",
        "name": "Run",
        "description": "Every morning.",
        "icon": "🏃",
        "unit": "km",
        "save_count": 31,
        "created_at": "2026-09-01T07:00:00+00:00",
        "record": ["$type": "to.atpota.tracker.number", "name": "Run", "unit": "km", "scale": 1, "visibility": "public"],
    ]

    /// The columns `loadDiscoverTrackers` and `loadPublicTrackers` select.
    @Test func aDiscoveryRowReadsTheViewsColumns() {
        let row = DiscoveryRow(row: Self.run)
        #expect(row == DiscoveryRow(
            uri: "at://did:plc:jonasberg/to.atpota.tracker.number/3krun", did: "did:plc:jonasberg", handle: "jonasberg.bsky.social",
            kind: "number", name: "Run", description: "Every morning.", icon: "🏃", unit: "km", saveCount: 31,
            createdAt: "2026-09-01T07:00:00+00:00",
            record: ["$type": "to.atpota.tracker.number", "name": "Run", "unit": "km", "scale": 1, "visibility": "public"]))
        #expect(row.row == Self.run)
        // The record is what a tile reads through the tracker lens (06 §3.5).
        #expect(TrackerValue(raw: row.record ?? [:]).name == "Run")
    }

    @Test func aDiscoveryRowReadsWhatIsThere() {
        // Nothing at all: the row 06's vectors write `{}`.
        let none = DiscoveryRow(row: [:])
        #expect(none == DiscoveryRow())
        #expect(none.uri == "" && none.did == "" && none.saveCount == 0 && none.record == nil && none.handle == nil)
        #expect(none.row == ["uri": "", "did": "", "save_count": 0])

        // A column that is null, as a tracker with no handle, icon or unit has.
        var nulls = Self.run
        for column in ["handle", "kind", "name", "description", "icon", "unit", "created_at", "record"] { nulls[column] = .null }
        let bare = DiscoveryRow(row: nulls)
        #expect(bare == DiscoveryRow(uri: "at://did:plc:jonasberg/to.atpota.tracker.number/3krun", did: "did:plc:jonasberg", saveCount: 31))

        // A column holding another kind of value reads as missing.
        let odd = DiscoveryRow(row: ["uri": 5, "did": ["did:plc:a"], "handle": true, "name": 12, "save_count": "31", "record": "{}", "created_at": 0])
        #expect(odd == DiscoveryRow())
        // The count as a whole number, however PostgREST writes it.
        #expect(DiscoveryRow(row: ["save_count": .double(31)]).saveCount == 31)
        #expect(DiscoveryRow(row: ["save_count": .double(31.5)]).saveCount == 0)
        // An empty record is still a record.
        #expect(DiscoveryRow(row: ["record": [:]]).record == [:])
    }

    /// As JSON a row is the view's row, whatever the coder does to keys.
    @Test func aDiscoveryRowIsCodedAsTheViewsRow() throws {
        let text = try TrackerJSON.encode(.array([.object(Self.run), [:]]))
        let snake = JSONDecoder()
        snake.keyDecodingStrategy = .convertFromSnakeCase
        for decoder in [JSONDecoder(), snake] {
            #expect(try decoder.decode([DiscoveryRow].self, from: text) == [DiscoveryRow(row: Self.run), DiscoveryRow()])
        }
        let encoder = JSONEncoder()
        encoder.keyEncodingStrategy = .convertToSnakeCase
        for encoder in [JSONEncoder(), encoder] {
            #expect(try TrackerJSON.decode(encoder.encode(DiscoveryRow(row: Self.run))) == .object(Self.run))
        }
    }
}

// MARK: - Unit 3f: the services

/// `js-services-social-2.json` (ios/Tools/trackerkit-data/services-social-2.mjs):
/// discoveryService.js, referralService.js, reportService.js and
/// supporterService.js run against a `fetch` that answered from each row's
/// script. Each answer is replayed through `JSServicesSocialFixture.transport`.
private struct JSSocialCallsFixture: Decodable {
    typealias Answer = JSServicesSocialFixture.Answer

    var supabaseURL: String
    var anonKey: String
    var discover: [DiscoverRow]
    var savers: [SaversRow]
    var referralCount: [CountRow]
    var leaderboard: [LeaderboardRow]
    var inviteLinks: [LinkRow]
    var captureRef: [CaptureRow]
    var reports: [ReportRow]
    var supportInfo: [SupportRow]
    var supporterSet: [SetRow]

    /// The committed file, or the one in the folder
    /// `TRACKERKIT_SERVICES_SOCIAL_FIXTURES` names (a larger run of the
    /// same exporter).
    static func load() throws -> JSSocialCallsFixture {
        if let folder = ProcessInfo.processInfo.environment["TRACKERKIT_SERVICES_SOCIAL_FIXTURES"], !folder.isEmpty {
            let url = URL(fileURLWithPath: folder).appendingPathComponent("js-services-social-2.json")
            return try JSONDecoder().decode(Self.self, from: Data(contentsOf: url))
        }
        return try JSCoreFixture.load("js-services-social-2")
    }

    /// A thrown AppView read: the PostgREST error the JS rethrew.
    struct Thrown: Decodable { var code: String; var message: String }

    struct DiscoverRow: Decodable {
        struct Args: Decodable { var kind: String?; var search: String?; var sort: String?; var limit: Int? }
        struct Result: Decodable { var configured: Bool; var items: JSONValue }
        var args: Args
        var dark: Bool?
        var answers: [Answer]
        var requests: [String]
        var result: Result?
        var thrown: Thrown?
    }

    struct SaversRow: Decodable {
        var uri: String?
        var limit: Int?
        var dark: Bool?
        var answers: [Answer]
        var requests: [String]
        var result: JSONValue?
        var thrown: Thrown?
    }

    /// `load` and `read` as the JS figures: a count may be fractional or
    /// past `Int`.
    struct CountRow: Decodable {
        var did: String?
        var dark: Bool?
        var answers: [Answer]
        var requests: [String]
        var load: Double
        var read: Double?
    }

    struct LeaderboardRow: Decodable {
        struct Leader: Decodable { var did: JSONValue?; var handle: JSONValue?; var referrals: Double }
        var limit: Int?
        var dark: Bool?
        var answers: [Answer]
        var requests: [String]
        var result: [Leader]
    }

    struct LinkRow: Decodable {
        var origin: String?
        var handle: String?
        var did: String?
        var path: String?
        var params: [[String?]]
        var result: String
    }

    struct CaptureRow: Decodable {
        var href: String
        var stored: String?
        var result: String?
        var storedAfter: String?
    }

    /// A request to the backend, as fetch was handed it.
    struct BackendRequest: Decodable {
        var method: String
        var url: String
        var headers: [String: String]
        var body: String?
    }

    struct ReportRow: Decodable {
        struct Subject: Decodable { var type: String; var uri: String?; var did: String; var collection: String? }
        /// `failure` is `utils/moderation.js#reportFailure(err)` online.
        struct Thrown: Decodable { var message: String; var status: Int?; var code: JSONValue?; var failure: String }
        var backend: String?
        var token: String?
        var subject: Subject?
        var reason: String
        var details: String?
        var answers: [Answer]
        var requests: [BackendRequest]
        var result: JSONValue?
        var thrown: Thrown?
    }

    struct SupportRow: Decodable {
        struct Result: Decodable { var ok: Bool; var supporter: JSONValue?; var stripeConfigured: Bool? }
        var backend: String?
        var token: String?
        var answers: [Answer]
        var requests: [BackendRequest]
        var result: Result
    }

    struct SetRow: Decodable {
        var dids: [String?]
        var dark: Bool?
        var answers: [Answer]
        var requests: [String]
        var result: [String]?
    }
}

extension SocialServicesTests {
    static let discoveryURL = "https://appview.supabase.test/rest/v1/trackerapp_tracker_discovery"
    static let discoverySelect = "select=uri%2Cdid%2Chandle%2Ckind%2Cname%2Cdescription%2Cicon%2Cunit%2Csave_count%2Ccreated_at%2Crecord"
    static let referralsURL = "https://appview.supabase.test/rest/v1/trackerapp_referrals"
    static let supportersURL = "https://appview.supabase.test/rest/v1/trackerapp_supporters"
    static let mira = "did:plc:mira"
    static let entryURI = "at://did:plc:mira/to.atpota.tracker.entry/3kentry"

    /// The AppView client the fixture's rows were run against, nil when
    /// `dark`. A retry's wait returns at once.
    static func callsDB(_ transport: MockTransport, dark: Bool = false) -> AppViewClient? {
        guard !dark else { return nil }
        let config = AppConfig(backendURL: nil, supabaseURL: URL(string: "https://appview.supabase.test"),
                               supabaseAnonKey: "anon-key.for-tests", webAppURL: nil)
        return AppViewClient(config: config, transport: transport, sleep: { _ in })
    }

    /// A configuration with only a backend (nil: none).
    static func backendConfig(_ backend: String?) -> AppConfig {
        AppConfig(backendURL: backend.flatMap { URL(string: $0) }, supabaseURL: nil, supabaseAnonKey: nil, webAppURL: nil)
    }

    static func referrals(_ transport: MockTransport, dark: Bool = false, kv: any KeyValueStore = MemoryKeyValueStore(),
                          web: String? = "https://app.example") -> ReferralService {
        ReferralService(db: callsDB(transport, dark: dark), kv: kv, webAppURL: web.flatMap { URL(string: $0) })
    }

    static func reporting(_ transport: MockTransport, backend: String? = "https://bff.example") -> ReportService {
        ReportService(config: backendConfig(backend), transport: transport)
    }

    static func supporters(_ transport: MockTransport, backend: String? = "https://bff.example/", dark: Bool = false) -> SupporterService {
        SupporterService(config: backendConfig(backend), transport: transport, db: callsDB(transport, dark: dark))
    }

    /// Texts compared by their code units, as JS compares them.
    static func sameText(_ a: String?, _ b: String?) -> Bool {
        a.map { Array($0.utf8) } == b.map { Array($0.utf8) }
    }

    // MARK: DiscoveryService (03 §2.8.9)

    @Test func discoverAsksForWhatItIsGiven() async throws {
        let transport = MockTransport()
        transport.enqueue(.json(200, [.object(Self.run), .null, 5]))
        transport.enqueue(.json(200, []))
        transport.enqueue(.json(200, []))
        let service = DiscoveryService(db: Self.callsDB(transport))
        #expect(service.isConfigured)
        let page = try await service.loadDiscoverTrackers()
        // A row that is no object is an empty row (no `uri`): the count is the JS's.
        #expect(page.configured && page.items == [DiscoveryRow(row: Self.run), DiscoveryRow(), DiscoveryRow()])
        _ = try await service.loadDiscoverTrackers(kind: "number", search: "  run ", sort: .recent, limit: 10)
        _ = try await service.loadDiscoverTrackers(kind: "", search: "\u{00A0}\u{FEFF}", sort: .popular, limit: 0)
        #expect(transport.requests.map(\.url.absoluteString) == [
            Self.discoveryURL + "?" + Self.discoverySelect + "&order=save_count.desc%2Ccreated_at.desc&limit=60",
            Self.discoveryURL + "?" + Self.discoverySelect + "&kind=eq.number&name=ilike.%25run%25&order=created_at.desc&limit=10",
            Self.discoveryURL + "?" + Self.discoverySelect + "&order=save_count.desc%2Ccreated_at.desc&limit=0",
        ])
        #expect(transport.requests.allSatisfy { $0.method == .GET })
    }

    /// Unlike every other social read, a failed one throws.
    @Test func aFailedDiscoveryReadThrows() async throws {
        let transport = MockTransport()
        transport.enqueue(.json(400, ["code": "42703", "message": "column does not exist"]))
        let service = DiscoveryService(db: Self.callsDB(transport))
        await #expect(throws: PostgRESTError(code: "42703", message: "column does not exist")) {
            try await service.loadDiscoverTrackers()
        }
        // An answer that is truthy and no list: the web's screen cannot read it.
        transport.enqueue(.json(200, ["uri": "at://did:plc:a/to.atpota.tracker.number/1"]))
        let odd = await #expect(throws: URLError.self) { try await service.loadDiscoverTrackers() }
        #expect(odd?.code == .badServerResponse)
        // JSON's `null`, and a falsy answer, are no rows.
        transport.enqueue(.json(200, .null))
        transport.enqueue(.json(200, false))
        #expect(try await service.loadDiscoverTrackers().items.isEmpty)
        #expect(try await service.loadDiscoverTrackers().items.isEmpty)
    }

    @Test func aDarkAppViewDiscoversNothing() async throws {
        let transport = MockTransport()
        let dark = DiscoveryService(db: nil)
        #expect(!dark.isConfigured)
        let page = try await dark.loadDiscoverTrackers(kind: "number", search: "run")
        #expect(!page.configured && page.items.isEmpty)
        #expect(try await dark.loadTrackerSavers("at://did:plc:a/to.atpota.tracker.number/1").isEmpty)
        let live = DiscoveryService(db: Self.callsDB(transport))
        #expect(try await live.loadTrackerSavers(nil).isEmpty)
        #expect(try await live.loadTrackerSavers("").isEmpty)
        #expect(transport.requests.isEmpty)
    }

    @Test func theSaversOfATracker() async throws {
        let transport = MockTransport()
        let saver: JSONObject = ["did": "did:plc:s1", "handle": "s1.test", "created_at": "2026-10-01T08:00:00+00:00"]
        transport.enqueue(.json(200, [.object(saver), .null, "x"]))
        let service = DiscoveryService(db: Self.callsDB(transport))
        // A row that is no object is left out (nothing calls this yet).
        #expect(try await service.loadTrackerSavers("at://did:plc:a/to.atpota.tracker.number/1", limit: 3) == [saver])
        #expect(transport.requests.map(\.url.absoluteString) == [
            "https://appview.supabase.test/rest/v1/trackerapp_tracker_records?select=did%2Chandle%2Ccreated_at"
                + "&source_uri=eq.at%3A%2F%2Fdid%3Aplc%3Aa%2Fto.atpota.tracker.number%2F1&order=created_at.desc&limit=3",
        ])
        transport.enqueue(.json(500, ["message": "boom"]))
        await #expect(throws: PostgRESTError(code: "", message: "boom")) {
            try await service.loadTrackerSavers("at://did:plc:a/to.atpota.tracker.number/1")
        }
    }

    // MARK: ReferralService: the counts (03 §5.12)

    /// The strict count says nil where it couldn't ask; the lenient one 0.
    @Test func theReferralCountTellsNobodyFromUnknown() async {
        let a = "did:plc:a"
        func answered(_ answers: [HTTPResponse?]) -> MockTransport {
            let transport = MockTransport()
            for answer in answers {
                if let answer { transport.enqueue(answer) } else { transport.enqueue(throwing: URLError(.notConnectedToInternet)) }
            }
            return transport
        }
        let error: HTTPResponse = .json(400, ["code": "XX000", "message": "boom"])
        #expect(await Self.referrals(answered([error])).readReferralCount(a) == nil)
        #expect(await Self.referrals(answered([error])).loadReferralCount(a) == 0)
        // A read that never answered is retried three times.
        let offline = answered([nil, nil, nil, nil])
        #expect(await Self.referrals(offline).readReferralCount(a) == nil)
        #expect(offline.requests.count == 4)
        #expect(await Self.referrals(answered([nil, nil, nil, nil])).loadReferralCount(a) == 0)
        // No row is a real 0 once the AppView answers.
        #expect(await Self.referrals(answered([.json(200, [])])).readReferralCount(a) == 0)
        let four = answered([.json(200, [["referrals": 4]])])
        #expect(await Self.referrals(four).readReferralCount(a) == 4)
        #expect(four.requests.map(\.url.absoluteString) == [Self.referralsURL + "?select=referrals&referrer_did=eq.did%3Aplc%3Aa"])
        #expect(await Self.referrals(answered([.json(200, [["referrals": 4]])])).loadReferralCount(a) == 4)
        // No AppView, or no DID: unknown, and nothing asked.
        let none = MockTransport()
        #expect(await Self.referrals(none, dark: true).readReferralCount(a) == nil)
        #expect(await Self.referrals(none, dark: true).loadReferralCount(a) == 0)
        for did in [nil, ""] as [String?] {
            #expect(await Self.referrals(none).readReferralCount(did) == nil)
            #expect(await Self.referrals(none).loadReferralCount(did) == 0)
        }
        #expect(none.requests.isEmpty)
    }

    /// `Number(referrals) || 0`, cut toward zero; the strict count never
    /// goes below 0, the lenient one does.
    @Test func aCountIsReadAsTheJSReadsIt() async {
        let counts: [(JSONValue?, load: Int, read: Int)] = [
            ("7", 7, 7), (" 12 ", 12, 12), (-3, -3, 0), (2.5, 2, 2), (.null, 0, 0), ("abc", 0, 0), (true, 1, 1), ([3], 3, 3),
            (1e20, .max, .max), ("0x10", 16, 16), ("", 0, 0), (nil, 0, 0),
        ]
        for (value, load, read) in counts {
            var row: JSONObject = ["referrer_did": "did:plc:a"]
            row["referrals"] = value
            let transport = MockTransport()
            transport.enqueue(.json(200, [.object(row)]))
            transport.enqueue(.json(200, [.object(row)]))
            let service = Self.referrals(transport)
            #expect(await service.loadReferralCount("did:plc:a") == load, "\(String(describing: value))")
            #expect(await service.readReferralCount("did:plc:a") == read, "\(String(describing: value))")
        }
        // A row that is no object counts nobody; two rows are an error.
        let odd = MockTransport()
        odd.enqueue(.json(200, ["x"]))
        odd.enqueue(.json(200, [["referrals": 1], ["referrals": 2]]))
        #expect(await Self.referrals(odd).readReferralCount("did:plc:a") == 0)
        #expect(await Self.referrals(odd).readReferralCount("did:plc:a") == nil)
    }

    @Test func referralStatsAreTheLenientCountsPerks() async {
        let transport = MockTransport()
        transport.enqueue(.json(200, [["referrals": 10]]))
        transport.enqueue(.json(500, ["message": "boom"]))
        let service = Self.referrals(transport)
        #expect(await service.loadReferralStats("did:plc:a") == ReferralLadder.perks(10))
        #expect(await service.loadReferralStats("did:plc:a") == ReferralLadder.perks(0))
    }

    @Test func theReferralLeaderboard() async {
        let transport = MockTransport()
        transport.enqueue(.json(200, [
            ["referrer_did": "did:plc:a", "handle": "a.test", "referrals": 12], ["referrer_did": "did:plc:b", "handle": .null, "referrals": "3"],
            ["referrer_did": "did:plc:c", "referrals": 0], ["referrer_did": "did:plc:d", "handle": "", "referrals": 0.5],
            ["handle": 5, "referrals": 2], 7,
        ]))
        let rows = await Self.referrals(transport).loadReferralLeaderboard()
        // Kept on the JS's figure (0.5 > 0), then cut toward zero.
        #expect(rows.map(\.did) == ["did:plc:a", "did:plc:b", "did:plc:d", ""])
        #expect(rows.map(\.handle) == ["a.test", nil, nil, nil])
        #expect(rows.map(\.referrals) == [12, 3, 0, 2])
        #expect(transport.requests.map(\.url.absoluteString) == [Self.referralsURL + "?select=referrer_did%2Chandle%2Creferrals&order=referrals.desc&limit=25"])

        // A `null` row, an answer that is no list, and a failed read: all `[]`.
        for answer: HTTPResponse in [.json(200, [["referrer_did": "did:plc:a", "referrals": 2], .null]), .json(200, ["referrals": 2]),
                                     .json(400, ["message": "boom"])] {
            let one = MockTransport()
            one.enqueue(answer)
            #expect(await Self.referrals(one).loadReferralLeaderboard(limit: 3).isEmpty)
            #expect(one.requests.first?.url.query?.hasSuffix("limit=3") == true)
        }
        let none = MockTransport()
        #expect(await Self.referrals(none, dark: true).loadReferralLeaderboard().isEmpty)
        #expect(none.requests.isEmpty)
    }

    // MARK: ReferralService: the invite link and the pending ref (03 §5.12)

    @Test func theInviteLink() {
        let service = Self.referrals(MockTransport())
        #expect(service.buildInviteLink(handle: "@alex.bsky.social", did: nil) == "https://app.example/?ref=alex.bsky.social")
        #expect(service.buildInviteLink(handle: "@alex.bsky.social", did: nil, path: "challenge/x",
                                        params: [("c", "at://did:plc:a/to.atpota.tracker.challenge/1"), ("e", "")])
            == "https://app.example/challenge/x?ref=alex.bsky.social&c=at%3A%2F%2Fdid%3Aplc%3Aa%2Fto.atpota.tracker.challenge%2F1")
        // `handle || did`, and `path || '/'`.
        #expect(service.buildInviteLink(handle: "", did: "did:plc:alex", path: "") == "https://app.example/?ref=did%3Aplc%3Aalex")
        #expect(service.buildInviteLink(handle: nil, did: nil) == "https://app.example/")
        // An origin with "/" at its end, and none.
        #expect(Self.referrals(MockTransport(), web: "https://app.example//").buildInviteLink(handle: "a", did: nil) == "https://app.example/?ref=a")
        #expect(Self.referrals(MockTransport(), web: nil).buildInviteLink(handle: "a", did: nil, path: "x") == "/x?ref=a")
    }

    @Test func aRefIsKeptUntilItIsDecided() throws {
        let kv = MemoryKeyValueStore()
        let service = Self.referrals(MockTransport(), kv: kv)
        let link = try #require(URL(string: "https://app.example/?ref=mira.bsky.social"))
        #expect(service.captureRef(from: link) == "mira.bsky.social")
        #expect(kv.string(forKey: "tracker-pending-ref") == "mira.bsky.social")
        #expect(ReferralService.pendingRefKey == "tracker-pending-ref")
        // An address without one answers the one kept.
        let home = try #require(URL(string: "https://app.example/friends"))
        #expect(service.captureRef(from: home) == "mira.bsky.social" && service.pendingRef() == "mira.bsky.social")
        // The first `ref`, read as form data; one after "#" is not in the query.
        let two = try #require(URL(string: "https://app.example/challenge/x?c=at%3A%2F%2Fx&ref=jo+nas&ref=b#ref=z"))
        #expect(service.captureRef(from: two) == "jo nas")
        let hashed = try #require(URL(string: "https://app.example/#?ref=z"))
        #expect(service.captureRef(from: hashed) == "jo nas")
        // An empty one is none.
        let empty = try #require(URL(string: "https://app.example/?ref="))
        #expect(service.captureRef(from: empty) == "jo nas")
        service.clearPendingRef()
        #expect(service.pendingRef() == nil && kv.string(forKey: "tracker-pending-ref") == nil)
        #expect(service.captureRef(from: home) == nil)
        // A kept "" is none.
        kv.setString("", forKey: "tracker-pending-ref")
        #expect(service.pendingRef() == nil && service.captureRef(from: home) == nil)
    }

    // MARK: ReportService (03 §2.8.13, §5.12)

    @Test func theReportReasonsAndLabels() {
        #expect(ReportService.reasons == [
            ReportReason(value: "spam", label: "Spam", help: "Ads, scams or the same thing over and over"),
            ReportReason(value: "harassment", label: "Harassment", help: "Aimed at someone, or abusive"),
            ReportReason(value: "inappropriate", label: "Inappropriate", help: "Something that doesn’t belong here"),
            ReportReason(value: "misleading", label: "Misleading", help: "Pretending to be someone else, or false claims"),
            ReportReason(value: "other", label: "Something else", help: "Tell us what in the note, if you can"),
        ])
        // The backend's REASONS.
        #expect(ReportService.reasons.map(\.value) == ["spam", "harassment", "inappropriate", "misleading", "other"])
        #expect(ReportService.detailsMax == 1000)
        #expect(ReportService.subjectLabels == ["account": "account", "tracker": "tracker", "entry": "entry", "challenge": "challenge"])
        #expect(ReportService.subjectLabel("entry") == "entry" && ReportService.subjectLabel("nope") == "content")
        #expect(ReportService.subjectLabel(nil) == "content" && ReportService.subjectLabel("comment") == "content")
        #expect(ReportService.subjectLabel("Entry") == "content" && ReportService.subjectLabel("toString") == "content")
        #expect(ReportService.subjectLabel("account") == "account")
    }

    /// 03 §5.12's bodies: the note cut to 1000 units, "" sent as `null`, and
    /// no `subjectType` with no subject.
    @Test func aReportsBody() async throws {
        let transport = MockTransport()
        transport.setHandler { _ in .json(200, ["success": true, "report": ["id": 7]]) }
        let service = Self.reporting(transport)
        #expect(service.reportingEnabled)
        let entry = ReportSubject(type: .entry, did: Self.mira, uri: Self.entryURI, collection: "to.atpota.tracker.entry")
        #expect(try await service.submitReport(token: "tok", subject: entry, reason: "spam", details: String(repeating: "x", count: 1200)) == ["id": 7])
        #expect(try await service.submitReport(token: "tok", subject: entry, reason: "spam", details: "") == ["id": 7])
        #expect(try await service.submitReport(token: "tok", subject: nil, reason: "spam") == ["id": 7])

        let sent = transport.requests
        try #require(sent.count == 3)
        for request in sent {
            #expect(request.method == .POST && request.url.absoluteString == "https://bff.example/moderation/report")
            #expect(request.headers == ["Authorization": "Bearer tok", "Content-Type": "application/json"])
        }
        let head = #"{"subjectType":"entry","reason":"spam","subjectUri":"at://did:plc:mira/to.atpota.tracker.entry/3kentry","subjectDid":"did:plc:mira","subjectCollection":"to.atpota.tracker.entry","details":"#
        #expect(sent[0].bodyText == head + "\"" + String(repeating: "x", count: 1000) + "\"}")
        #expect(sent[0].bodyJSON?.objectValue?["details"]?.stringValue?.utf16.count == 1000)
        #expect(sent[1].bodyText == head + "null}")
        // `subject?.type` is undefined, which JSON leaves out.
        #expect(sent[2].bodyText == #"{"reason":"spam","subjectUri":null,"subjectDid":null,"subjectCollection":null,"details":null}"#)

        // An account: no URI or collection; an empty field is `null`.
        transport.clearRequests()
        _ = try await service.submitReport(token: "tok", subject: ReportSubject(type: .account, did: Self.mira), reason: "harassment",
                                           details: " Mean \"words\"\n")
        _ = try await service.submitReport(token: "tok", subject: ReportSubject(type: .tracker, did: "", uri: "", collection: ""), reason: "other",
                                           details: "x")
        #expect(transport.requests.map(\.bodyText) == [
            #"{"subjectType":"account","reason":"harassment","subjectUri":null,"subjectDid":"did:plc:mira","subjectCollection":null,"details":" Mean \"words\"\n"}"#,
            #"{"subjectType":"tracker","reason":"other","subjectUri":null,"subjectDid":null,"subjectCollection":null,"details":"x"}"#,
        ])
    }

    /// A note cut inside a surrogate pair loses the half too, where the JS
    /// sends it alone (and the backend cannot save it).
    @Test func aNoteIsNeverCutInsideAPair() async throws {
        let transport = MockTransport()
        transport.setHandler { _ in .json(200, ["success": true, "report": ["id": 1]]) }
        let note = "x" + String(repeating: "🏃", count: 500)
        #expect(note.utf16.count == 1001)
        _ = try await Self.reporting(transport).submitReport(token: "tok", subject: nil, reason: "spam", details: note)
        let details = try #require(transport.requests.first?.bodyJSON?.objectValue?["details"]?.stringValue)
        #expect(details == "x" + String(repeating: "🏃", count: 499) && details.utf16.count == 999)
        #expect(ReportService.clipped(String(repeating: "🏃", count: 500) + "x") == String(repeating: "🏃", count: 500))
        #expect(ReportService.clipped("é") == "é")
    }

    /// 03 §5.12's failures, and how the sheet reads each (06's
    /// `Moderation.reportFailure`).
    @Test func aReportThatFailsSaysHow() async throws {
        let entry = ReportSubject(type: .entry, did: Self.mira, uri: Self.entryURI, collection: "to.atpota.tracker.entry")
        func failure(_ answer: HTTPResponse?, token: String? = "tok", backend: String? = "https://bff.example") async -> XRPCError? {
            let transport = MockTransport()
            if let answer { transport.enqueue(answer) } else { transport.enqueue(throwing: URLError(.notConnectedToInternet)) }
            do {
                _ = try await Self.reporting(transport, backend: backend).submitReport(token: token, subject: entry, reason: "spam")
                return nil
            } catch {
                return error as? XRPCError
            }
        }
        let none = await failure(nil, backend: nil)
        #expect(none == XRPCError(status: nil, code: "not_configured", message: "Reporting is not configured."))
        #expect(!Self.reporting(MockTransport(), backend: nil).reportingEnabled)
        for token in [nil, ""] as [String?] {
            #expect(await failure(nil, token: token) == XRPCError(status: 401, code: nil, message: "You must be signed in to report."))
        }
        let limited = await failure(.json(429, ["success": false, "code": "rate_limited", "error": "Too many reports. Try again later."]))
        #expect(limited == XRPCError(status: 429, code: "rate_limited", message: "Too many reports. Try again later."))
        let unset = await failure(.json(503, ["success": false, "code": "not_configured", "error": "Reporting is not set up here"]))
        #expect(unset == XRPCError(status: 503, code: "not_configured", message: "Reporting is not set up here"))
        let lapsed = await failure(.json(401, ["success": false, "authenticated": false]))
        #expect(lapsed == XRPCError(status: 401, code: nil, message: "Report failed (401)"))
        // 03 §5.12's rows as it writes them: bodies with no `success`, and a
        // 503 with a code and no `error`, which words its own message.
        #expect(await failure(.json(429, ["code": "rate_limited", "error": "Too many reports. Try again later."]))
            == XRPCError(status: 429, code: "rate_limited", message: "Too many reports. Try again later."))
        let bare = await failure(.json(503, ["code": "not_configured"]))
        #expect(bare == XRPCError(status: 503, code: "not_configured", message: "Report failed (503)"))
        #expect(await failure(.json(401, ["authenticated": false])) == XRPCError(status: 401, code: nil, message: "Report failed (401)"))
        // A `code` that is not text is left out: the JS keeps it, and
        // `reportFailure`'s `===` never matches it (node: a 400 with
        // `code: ['not_configured']` reads as 'error', and so does
        // `['rate_limited']` at 500).
        let listed = await failure(.json(400, ["success": false, "code": ["not_configured"], "error": "e"]))
        #expect(listed == XRPCError(status: 400, code: nil, message: "e"))
        let listedLimit = await failure(.json(500, ["success": false, "code": ["rate_limited"]]))
        #expect(listedLimit == XRPCError(status: 500, code: nil, message: "Report failed (500)"))
        for code: JSONValue in [5, true, ["a": 1], ""] {
            #expect(await failure(.json(503, ["code": code]))?.code == nil, "\(code)")
        }
        let broken = await failure(.json(500, ["success": false, "error": "Could not save report"]))
        let page = await failure(.text(502, "<html>Bad gateway</html>"))
        #expect(page == XRPCError(status: 502, code: nil, message: "Report failed (502)"))
        let offline = await failure(nil)
        #expect(offline == XRPCError(status: nil, code: nil, message: "fetch failed"))
        // A 2xx saying `success: false` is a failure too, and `null` the JS's TypeError.
        #expect(await failure(.json(200, ["success": false])) == XRPCError(status: 200, code: nil, message: "Report failed (200)"))
        #expect(await failure(.json(200, .null)) == XRPCError(status: nil, code: nil, message: "Cannot read properties of null (reading 'report')"))

        let read = { (e: XRPCError?, online: Bool) in Moderation.reportFailure(status: e?.status, code: e?.code, online: online) }
        #expect(read(offline, false) == .offline)
        #expect(read(none, true) == .unavailable && read(unset, true) == .unavailable && read(bare, true) == .unavailable)
        #expect(read(listed, true) == .error && read(listedLimit, true) == .error)
        #expect(read(lapsed, true) == .signedOut)
        #expect(read(limited, true) == .rateLimited)
        #expect(read(broken, true) == .error && read(offline, true) == .error)
    }

    /// A duplicate within a day is a success; a `report` that is no object
    /// is `[:]`, and so is none.
    @Test func whatAReportAnswers() async throws {
        let transport = MockTransport()
        let service = Self.reporting(transport)
        let account = ReportSubject(type: .account, did: Self.mira)
        let answers: [(HTTPResponse, JSONObject)] = [
            (.json(200, ["success": true, "duplicate": true, "report": ["id": 7]]), ["id": 7]),
            (.json(200, ["success": true, "duplicate": true, "report": ["id": .null]]), ["id": .null]),
            (.json(201, ["success": true, "report": ["id": 1]]), ["id": 1]),
            (.json(200, ["report": 5]), [:]), (.json(200, ["success": true]), [:]), (.json(200, []), [:]),
            (.text(200, "not json"), [:]), (.empty(204), [:]), (.json(200, ["success": "false", "report": ["id": "a"]]), ["id": "a"]),
        ]
        for (answer, want) in answers {
            transport.enqueue(answer)
            #expect(try await service.submitReport(token: "tok", subject: account, reason: "spam") == want)
        }
    }

    // MARK: SupporterService (03 §2.8.14, §5.12; 24 §6.6)

    /// 03 §5.12's status reads.
    @Test func theSupportStatus() async throws {
        func info(_ answer: HTTPResponse?, token: String? = "tok", backend: String? = "https://bff.example/") async -> (SupportInfo, MockTransport) {
            let transport = MockTransport()
            if let answer { transport.enqueue(answer) } else { transport.enqueue(throwing: URLError(.notConnectedToInternet)) }
            return (await Self.supporters(transport, backend: backend).fetchSupportInfo(token: token), transport)
        }
        let (stripe, asked) = await info(.json(200, ["success": true, "authenticated": true, "stripeConfigured": true,
                                                      "supporter": ["active": true, "tier": "monthly", "source": "stripe"]]))
        #expect(stripe == SupportInfo(ok: true, supporter: SupporterInfo(active: true, tier: "monthly", source: "stripe", sources: ["stripe"]),
                                      stripeConfigured: true))
        let request = try #require(asked.requests.first)
        #expect(request.method == .GET && request.url.absoluteString == "https://bff.example/api/stripe/status")
        #expect(request.headers == ["Authorization": "Bearer tok"] && request.body == nil)

        #expect(await info(.json(200, ["success": true, "supporter": .null, "stripeConfigured": true])).0
            == SupportInfo(ok: true, supporter: nil, stripeConfigured: true))
        #expect(await info(.json(503, ["success": false, "authenticated": true, "error": "Supporter status unavailable"])).0 == .unknown)
        #expect(await info(.text(200, "not json")).0 == .unknown)
        #expect(await info(.json(200, ["success": false])).0 == .unknown)
        #expect(await info(.json(200, ["success": true, "supporter": .null, "stripeConfigured": "yes"])).0
            == SupportInfo(ok: true, supporter: nil, stripeConfigured: nil))
        #expect(await info(nil).0 == .unknown)
        // No token, or no backend: unknown, and nothing asked.
        for (token, backend) in [(nil, "https://bff.example/"), ("", "https://bff.example/"), ("tok", nil)] as [(String?, String?)] {
            let (unknown, transport) = await info(.json(200, ["success": true]), token: token, backend: backend)
            #expect(unknown == .unknown && transport.requests.isEmpty)
        }
        // `typeof data !== 'object'`: a list is an object, with no supporter in it.
        #expect(await info(.json(200, [])).0 == SupportInfo(ok: true))
        for body: JSONValue in [.null, false, 0, "", "x", 5, true] { #expect(await info(.json(200, body)).0 == .unknown) }
        // 24 §10.1: with `sources`.
        let apple = await info(.json(200, ["success": true, "stripeConfigured": false,
                                           "supporter": ["active": true, "tier": "yearly", "source": "apple", "sources": ["apple", "stripe"]]])).0
        #expect(apple == SupportInfo(ok: true, supporter: SupporterInfo(active: true, tier: "yearly", source: "apple", sources: ["apple", "stripe"]),
                                     stripeConfigured: false))
    }

    /// The supporter object is read as the web reads what it hands on:
    /// `!!active`, texts only, and `sources` from the list or else from
    /// `source` (24 §6.6).
    @Test func aSupporterIsReadLeniently() throws {
        let decoded = { (text: String) in try JSONDecoder().decode(SupporterInfo.self, from: Data(text.utf8)) }
        #expect(try decoded(#"{"active":true,"tier":"monthly","source":"stripe"}"#).sources == ["stripe"])
        #expect(try decoded(#"{"active":true,"tier":"yearly","source":"apple","sources":["apple","stripe"]}"#).sources == ["apple", "stripe"])
        #expect(try decoded(#"{"active":false}"#).sources.isEmpty)
        #expect(try decoded(#"{"active":true}"#) == SupporterInfo(active: true, sources: ["stripe"]))
        #expect(try decoded(#"{"active":"yes","tier":5,"source":null,"sources":"apple"}"#) == SupporterInfo(active: true, sources: ["stripe"]))
        #expect(try decoded(#"{"active":0,"sources":[5,"apple",null]}"#) == SupporterInfo(active: false, sources: ["apple"]))
        #expect(try decoded(#"{"active":true,"sources":null,"source":"apple"}"#) == SupporterInfo(active: true, source: "apple", sources: ["apple"]))
        #expect(try decoded(#"{"active":true,"sources":[]}"#) == SupporterInfo(active: true, sources: []))
        // As JSON it is the object, round trip included.
        let info = SupporterInfo(active: true, tier: "monthly", source: "stripe", sources: ["stripe", "apple"])
        #expect(info.json == ["active": true, "tier": "monthly", "source": "stripe", "sources": ["stripe", "apple"]])
        #expect(try JSONDecoder().decode(SupporterInfo.self, from: JSONEncoder().encode(info)) == info)
        #expect(SupporterInfo(active: false).json == ["active": false, "sources": []])
    }

    /// 03 §5.12's badge reads.
    @Test func whoWearsTheBadge() async {
        let two = MockTransport()
        two.enqueue(.json(200, [["did": "did:plc:a"]]))
        #expect(await Self.supporters(two).readSupporterSet(["did:plc:a", "did:plc:b"]) == ["did:plc:a"])
        #expect(two.requests.map(\.url.absoluteString) == [
            Self.supportersURL + "?select=did&status=eq.active&did=in.%28did%3Aplc%3Aa%2Cdid%3Aplc%3Ab%29",
        ])
        let error = MockTransport()
        error.enqueue(.json(400, ["message": "boom"]))
        #expect(await Self.supporters(error).readSupporterSet(["did:plc:a"]) == nil)
        let offline = MockTransport()
        for _ in 0..<4 { offline.enqueue(throwing: URLError(.notConnectedToInternet)) }
        #expect(await Self.supporters(offline).readSupporterSet(["did:plc:a"]) == nil)
        // No AppView is nil even for no DIDs; with one, no DIDs is `[]` and no request.
        let quiet = MockTransport()
        #expect(await Self.supporters(quiet, dark: true).readSupporterSet(["did:plc:a"]) == nil)
        #expect(await Self.supporters(quiet, dark: true).readSupporterSet([]) == nil)
        #expect(await Self.supporters(quiet).readSupporterSet([]) == [])
        #expect(await Self.supporters(quiet).readSupporterSet([nil, ""]) == [])
        #expect(quiet.requests.isEmpty)
        // Each DID once; a `null` row or an answer that is no list is nil.
        let odd = MockTransport()
        odd.enqueue(.json(200, [["did": "did:plc:a"], 5, ["did": 7], ["x": 1]]))
        odd.enqueue(.json(200, [["did": "did:plc:a"], .null]))
        odd.enqueue(.json(200, ["did": "did:plc:a"]))
        odd.enqueue(.json(200, .null))
        let service = Self.supporters(odd)
        #expect(await service.readSupporterSet(["did:plc:a", nil, "did:plc:a", ""]) == ["did:plc:a"])
        #expect(odd.requests.first?.url.absoluteString.hasSuffix("did=in.%28did%3Aplc%3Aa%29") == true)
        #expect(await service.readSupporterSet(["did:plc:a"]) == nil)
        #expect(await service.readSupporterSet(["did:plc:a"]) == nil)
        #expect(await service.readSupporterSet(["did:plc:a"]) == [])
    }

    // MARK: Against the JS (js-services-social-2.json)

    @Test func everyDiscoveryReadIsTheJSs() async throws {
        let js = try JSSocialCallsFixture.load()
        var wrong = Mismatches()
        for (n, row) in js.discover.enumerated() {
            let transport = JSServicesSocialFixture.transport(row.answers)
            let service = DiscoveryService(db: Self.callsDB(transport, dark: row.dark == true))
            let sort = row.args.sort.flatMap(DiscoverySort.init(rawValue:)) ?? .popular
            var got: (configured: Bool, items: [DiscoveryRow])?
            var thrown: (any Error)?
            do {
                got = try await service.loadDiscoverTrackers(kind: row.args.kind ?? "all", search: row.args.search ?? "", sort: sort,
                                                             limit: row.args.limit ?? 60)
            } catch {
                thrown = error
            }
            wrong.check(JSServicesSocialFixture.sameRequests(transport, row.requests), true,
                        "discover[\(n)] requests \(transport.requests.map(\.url.absoluteString)), JS \(row.requests)")
            wrong.check(Self.sameOutcome(got.map { ($0.configured, $0.items.map(\.row)) }, thrown, js: row.result.map { ($0.configured, $0.items) },
                                         jsThrown: row.thrown, discovery: true),
                        true, "discover[\(n)] got \(String(describing: got)) \(String(describing: thrown)), JS \(String(describing: row.result)) \(String(describing: row.thrown))")
        }
        #expect(js.discover.count >= 40 && js.discover.contains { $0.thrown != nil } && js.discover.contains { $0.result?.items.arrayValue?.isEmpty == false })
        wrong.report("loadDiscoverTrackers")
    }

    @Test func everySaversReadIsTheJSs() async throws {
        let js = try JSSocialCallsFixture.load()
        var wrong = Mismatches()
        for (n, row) in js.savers.enumerated() {
            let transport = JSServicesSocialFixture.transport(row.answers)
            let service = DiscoveryService(db: Self.callsDB(transport, dark: row.dark == true))
            var got: [JSONObject]?
            var thrown: (any Error)?
            do {
                got = try await service.loadTrackerSavers(row.uri, limit: row.limit ?? 12)
            } catch {
                thrown = error
            }
            wrong.check(JSServicesSocialFixture.sameRequests(transport, row.requests), true,
                        "savers[\(n)] requests \(transport.requests.map(\.url.absoluteString)), JS \(row.requests)")
            wrong.check(Self.sameOutcome(got.map { (true, $0) }, thrown, js: row.result.map { (true, $0) }, jsThrown: row.thrown, discovery: false),
                        true, "savers[\(n)] got \(String(describing: got)) \(String(describing: thrown)), JS \(String(describing: row.result))")
        }
        #expect(js.savers.count >= 20 && js.savers.contains { $0.thrown != nil } && js.savers.contains { $0.result?.arrayValue?.isEmpty == false })
        wrong.report("loadTrackerSavers")
    }

    /// Whether a discovery read came out as the JS's did: the same rows
    /// (each read as `DiscoveryRow` reads one, for Discover; the objects,
    /// for savers), compared as the bytes they are written as; the
    /// PostgREST error the JS threw; or `URLError(.badServerResponse)`
    /// where the JS handed on a truthy answer that is no list.
    private static func sameOutcome(_ got: (Bool, [JSONObject])?, _ thrown: (any Error)?, js: (Bool, JSONValue)?,
                                    jsThrown: JSSocialCallsFixture.Thrown?, discovery: Bool) -> Bool {
        if let jsThrown {
            guard let thrown else { return false }
            return JSServicesSocialFixture.matches(thrown, JSServicesSocialFixture.Heard(kind: "postgrest", message: jsThrown.message, code: jsThrown.code))
        }
        guard let js else { return false }
        guard let list = js.1.arrayValue else {
            return got == nil && (thrown as? URLError)?.code == .badServerResponse
        }
        guard let got, thrown == nil, got.0 == js.0 else { return false }
        let gotRows = got.1
        let want = discovery ? list.map { DiscoveryRow(row: $0.objectValue ?? [:]).row } : list.compactMap(\.objectValue)
        let text = { (rows: [JSONObject]) in try? TrackerJSON.encode(.array(rows.map(JSONValue.object))) }
        return text(gotRows) == text(want)
    }

    @Test func everyReferralCountIsTheJSs() async throws {
        let js = try JSSocialCallsFixture.load()
        var wrong = Mismatches()
        for (n, row) in js.referralCount.enumerated() {
            let loading = JSServicesSocialFixture.transport(row.answers)
            let load = await Self.referrals(loading, dark: row.dark == true).loadReferralCount(row.did)
            let reading = JSServicesSocialFixture.transport(row.answers)
            let read = await Self.referrals(reading, dark: row.dark == true).readReferralCount(row.did)
            wrong.check(JSServicesSocialFixture.sameRequests(loading, row.requests) && JSServicesSocialFixture.sameRequests(reading, row.requests), true,
                        "referralCount[\(n)] requests \(loading.requests.map(\.url.absoluteString)), JS \(row.requests)")
            wrong.check(load, jsInt(saturating: row.load), "loadReferralCount[\(n)]")
            wrong.check(read, row.read.map { jsInt(saturating: $0) }, "readReferralCount[\(n)]")
        }
        #expect(js.referralCount.count >= 40 && js.referralCount.contains { $0.read == nil } && js.referralCount.contains { ($0.read ?? 0) > 0 })
        wrong.report("the referral counts")
    }

    @Test func everyReferralLeaderboardIsTheJSs() async throws {
        struct Leader: Equatable { var did: [UInt8]; var handle: [UInt8]?; var referrals: Int }
        let js = try JSSocialCallsFixture.load()
        var wrong = Mismatches()
        for (n, row) in js.leaderboard.enumerated() {
            let transport = JSServicesSocialFixture.transport(row.answers)
            let got = await Self.referrals(transport, dark: row.dark == true).loadReferralLeaderboard(limit: row.limit ?? 25)
            wrong.check(JSServicesSocialFixture.sameRequests(transport, row.requests), true,
                        "leaderboard[\(n)] requests \(transport.requests.map(\.url.absoluteString)), JS \(row.requests)")
            // A `did` or `handle` the JS handed on that is not text reads as "" and nil.
            let want = row.result.map {
                Leader(did: Array(($0.did?.stringValue ?? "").utf8), handle: $0.handle?.stringValue.map { Array($0.utf8) },
                       referrals: jsInt(saturating: $0.referrals))
            }
            wrong.check(got.map { Leader(did: Array($0.did.utf8), handle: $0.handle.map { Array($0.utf8) }, referrals: $0.referrals) }, want,
                        "leaderboard[\(n)]")
        }
        #expect(js.leaderboard.count >= 30 && js.leaderboard.contains { $0.result.count > 2 })
        wrong.report("loadReferralLeaderboard")
    }

    @Test func everyInviteLinkIsTheJSs() throws {
        let js = try JSSocialCallsFixture.load()
        var wrong = Mismatches()
        for (n, row) in js.inviteLinks.enumerated() {
            let service = Self.referrals(MockTransport(), web: row.origin)
            let params = row.params.map { pair in (pair.first.flatMap { $0 } ?? "", pair.count > 1 ? pair[1] : nil) }
            wrong.checkText(service.buildInviteLink(handle: row.handle, did: row.did, path: row.path, params: params), row.result, "inviteLinks[\(n)]")
        }
        #expect(js.inviteLinks.count >= 50)
        wrong.report("buildInviteLink")
    }

    @Test func everyCapturedRefIsTheJSs() throws {
        let js = try JSSocialCallsFixture.load()
        var wrong = Mismatches()
        for (n, row) in js.captureRef.enumerated() {
            let url = try #require(URL(string: row.href), "captureRef[\(n)] \(row.href) is no URL here")
            let kv = MemoryKeyValueStore()
            kv.setString(row.stored, forKey: ReferralService.pendingRefKey)
            let service = Self.referrals(MockTransport(), kv: kv)
            wrong.checkText(service.captureRef(from: url), row.result, "captureRef[\(n)] \(row.href)")
            wrong.checkText(kv.string(forKey: ReferralService.pendingRefKey), row.storedAfter, "captureRef[\(n)] kept \(row.href)")
        }
        #expect(js.captureRef.count >= 50)
        wrong.report("captureRefFromUrl")
    }

    @Test func everyReportIsTheJSs() async throws {
        let js = try JSSocialCallsFixture.load()
        var wrong = Mismatches()
        for (n, row) in js.reports.enumerated() {
            let transport = JSServicesSocialFixture.transport(row.answers)
            let subject = try row.subject.map { s in
                ReportSubject(type: try #require(ReportType(rawValue: s.type)), did: s.did, uri: s.uri, collection: s.collection)
            }
            var got: JSONObject?
            var thrown: (any Error)?
            do {
                got = try await Self.reporting(transport, backend: row.backend).submitReport(token: row.token, subject: subject, reason: row.reason,
                                                                                         details: row.details ?? "")
            } catch {
                thrown = error
            }
            wrong.check(Self.sameBackendRequests(transport, row.requests), true,
                        "reports[\(n)] requests \(transport.requests.map { "\($0.method) \($0.url) \($0.headers) \($0.bodyText ?? "")" }), JS \(row.requests)")
            if let want = row.thrown {
                let error = thrown as? XRPCError
                // A `code` that is not text is left out (the JS keeps it; no
                // reader of it can tell, as the failure word shows).
                let same = error.map { $0.status == want.status && Self.sameText($0.code, want.code?.stringValue) && Self.sameText($0.message, want.message) }
                wrong.check(same, true, "reports[\(n)] threw \(String(describing: thrown)), JS \(want)")
                let failure = Moderation.reportFailure(status: error?.status, code: error?.code)
                wrong.check(failure.rawValue, want.failure, "reports[\(n)] reads as \(failure), JS \(want.failure)")
            } else {
                // `return data.report`: an object, or what no caller reads.
                let text = { (object: JSONObject?) in object.flatMap { try? TrackerJSON.encode(.object($0)) } }
                wrong.check(text(got), text(row.result?.objectValue ?? [:]), "reports[\(n)] answered \(String(describing: got)), JS \(String(describing: row.result))")
            }
        }
        #expect(js.reports.count >= 60 && js.reports.contains { $0.thrown?.status == nil && $0.requests.count == 1 })
        // Codes that are not text, among them lists whose String() spells a known one.
        #expect(js.reports.contains { $0.thrown?.code?.arrayValue != nil && $0.thrown?.failure == "error" })
        wrong.report("submitReport")
    }

    @Test func everySupportStatusIsTheJSs() async throws {
        let js = try JSSocialCallsFixture.load()
        var wrong = Mismatches()
        for (n, row) in js.supportInfo.enumerated() {
            let transport = JSServicesSocialFixture.transport(row.answers)
            let got = await Self.supporters(transport, backend: row.backend).fetchSupportInfo(token: row.token)
            wrong.check(Self.sameBackendRequests(transport, row.requests), true,
                        "supportInfo[\(n)] requests \(transport.requests.map { "\($0.method) \($0.url) \($0.headers)" }), JS \(row.requests)")
            // `data.supporter || null`, handed on whole: read as the web reads it.
            let supporter = row.result.supporter
            let want = SupportInfo(ok: row.result.ok, supporter: jsTruthy(supporter) ? SupporterInfo(json: supporter?.objectValue ?? [:]) : nil,
                                   stripeConfigured: row.result.stripeConfigured)
            wrong.check(got, want, "supportInfo[\(n)]")
        }
        #expect(js.supportInfo.count >= 40 && js.supportInfo.contains { $0.result.ok } && js.supportInfo.contains { !$0.result.ok && !$0.requests.isEmpty })
        wrong.report("fetchSupportInfo")
    }

    @Test func everySupporterSetIsTheJSs() async throws {
        let js = try JSSocialCallsFixture.load()
        var wrong = Mismatches()
        for (n, row) in js.supporterSet.enumerated() {
            let transport = JSServicesSocialFixture.transport(row.answers)
            let got = await Self.supporters(transport, dark: row.dark == true).readSupporterSet(row.dids)
            wrong.check(JSServicesSocialFixture.sameRequests(transport, row.requests), true,
                        "supporterSet[\(n)] requests \(transport.requests.map(\.url.absoluteString)), JS \(row.requests)")
            wrong.check(got.map { Set($0.map { Array($0.utf8) }) }, row.result.map { Set($0.map { Array($0.utf8) }) }, "supporterSet[\(n)]")
        }
        #expect(js.supporterSet.count >= 40 && js.supporterSet.contains { $0.result == nil } && js.supporterSet.contains { ($0.result?.count ?? 0) > 1 })
        wrong.report("readSupporterSet")
    }

    /// Whether the backend requests were the row's, in order (method,
    /// address, headers, body as bytes), and every scripted answer taken.
    private static func sameBackendRequests(_ transport: MockTransport, _ want: [JSSocialCallsFixture.BackendRequest]) -> Bool {
        let got = transport.requests
        guard got.count == want.count, transport.unused == 0 else { return false }
        return zip(got, want).allSatisfy { got, want in
            got.method.rawValue == want.method && sameText(got.url.absoluteString, want.url) && got.headers == want.headers
                && sameText(got.bodyText, want.body)
        }
    }
}
