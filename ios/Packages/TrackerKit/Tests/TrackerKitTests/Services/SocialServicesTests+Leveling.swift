import Foundation
import Testing
@testable import TrackerKit
#if canImport(FoundationNetworking)
import FoundationNetworking
#endif

/// `LevelingService` and `UserLevelCache` (unit 3f; 03 §2.8.10, §3.8):
/// 03 §5.12's leveling rows written out, the readings the JS gives an odd
/// answer, the cache's rules (hooks/useUserLevel.js), and every row of
/// `js-services-social.json`'s `level`, `levels` and `leaderboard`,
/// request by request. The suite's other half (referrals, reports,
/// supporters) is in SocialServicesTests.swift.
extension SocialServicesTests {
    static let levelsURL = "https://appview.supabase.test/rest/v1/trackerapp_levels"
    static let viewer = "did:plc:a"

    /// With an AppView unless `dark`; a retry's wait returns at once.
    static func leveling(_ transport: MockTransport, dark: Bool = false) -> LevelingService {
        let config = AppConfig(backendURL: nil, supabaseURL: URL(string: "https://appview.supabase.test"), supabaseAnonKey: "anon", webAppURL: nil)
        return LevelingService(db: dark ? nil : AppViewClient(config: config, transport: transport, sleep: { _ in }))
    }

    // MARK: toLevel (03 §5.12)

    @Test func aLevelRowIsReadAsTheJSReadsIt() {
        #expect(LevelingService.toLevel(["did": "d", "handle": .null, "xp": "120", "equipped_badge": .null])
            == UserLevel(did: "d", handle: nil, xp: 120, equippedBadge: ""))
        #expect(LevelingService.toLevel(["did": "d", "xp": "abc"]) == UserLevel(did: "d", xp: 0))
        #expect(LevelingService.toLevel(nil) == nil)
        #expect(LevelingService.toLevel(["did": "d", "handle": "d.test", "xp": 340, "equipped_badge": "sprout"])
            == UserLevel(did: "d", handle: "d.test", xp: 340, equippedBadge: "sprout"))
        // `Number(xp) || 0`, then cut toward zero to a whole number.
        let xps: [(JSONValue?, Int)] = [
            (nil, 0), (.null, 0), ("", 0), (" 42 ", 42), ("1e3", 1000), ("0x10", 16), (true, 1), (false, 0), ([7], 7), ([1, 2], 0),
            (["xp": 1], 0), (1.5, 1), (-1.5, -1), (-5, -5), (1e20, .max), (-1e20, .min),
        ]
        for (xp, want) in xps {
            var row: JSONObject = ["did": "d"]
            row["xp"] = xp
            #expect(LevelingService.toLevel(row)?.xp == want, "\(String(describing: xp))")
        }
        // `handle || null`, `equipped_badge || ''`; text only.
        #expect(LevelingService.toLevel(["did": "d", "handle": ""])?.handle == nil)
        #expect(LevelingService.toLevel(["did": "d", "handle": 5, "equipped_badge": 5]) == UserLevel(did: "d", xp: 0))
        #expect(LevelingService.toLevel([:]) == UserLevel(did: "", xp: 0))
    }

    /// `if (!row) return null`: a falsy answer is no level, and a truthy
    /// one that is no object a level with nothing in it.
    @Test func anAnswerThatIsNoRowIsReadAsTheJSReadsIt() {
        for falsy: JSONValue? in [nil, .null, 0, false, ""] { #expect(LevelingService.toLevel(value: falsy) == nil) }
        for odd: JSONValue in [5, "x", true, [], [:]] { #expect(LevelingService.toLevel(value: odd) == UserLevel(did: "", xp: 0)) }
        #expect(LevelingService.toLevel(value: ["did": "d", "xp": 3]) == UserLevel(did: "d", xp: 3))
    }

    /// As JSON a level is its four fields under their own names. One with
    /// no `handle`, `xp` or `equippedBadge` reads them as the memberwise
    /// defaults, not a `keyNotFound` (00 §6.4 pitfall 5); only `did` must
    /// be there.
    @Test func aLevelDecodesWithoutItsOptionalKeys() throws {
        let decode = { (json: String) in try JSONDecoder().decode(UserLevel.self, from: Data(json.utf8)) }
        #expect(try decode(#"{"did":"did:plc:a","xp":5}"#) == UserLevel(did: "did:plc:a", xp: 5))
        #expect(try decode(#"{"did":"did:plc:a"}"#) == UserLevel(did: "did:plc:a", xp: 0))
        #expect(try decode(#"{"did":"did:plc:a","handle":null,"xp":7,"equippedBadge":null}"#) == UserLevel(did: "did:plc:a", xp: 7))
        #expect(try decode(#"{"did":"did:plc:a","handle":"a.test","equippedBadge":"sprout"}"#)
            == UserLevel(did: "did:plc:a", handle: "a.test", xp: 0, equippedBadge: "sprout"))
        #expect(throws: DecodingError.self) { try decode(#"{"xp":5}"#) }
        let level = UserLevel(did: "did:plc:a", handle: "a.test", xp: 340, equippedBadge: "sprout")
        #expect(try JSONDecoder().decode(UserLevel.self, from: JSONEncoder().encode(level)) == level)
        #expect(try JSONDecoder().decode(UserLevel.self, from: JSONEncoder().encode(UserLevel(did: "d", xp: 1))) == UserLevel(did: "d", xp: 1))
    }

    // MARK: loadLevel (03 §5.12)

    /// A 500 answers nil and is heard once; no row answers nil and is not
    /// heard ("no level yet" is an answer).
    @Test func aFailedLevelReadIsHeardOnce() async throws {
        let transport = MockTransport()
        transport.enqueue(.json(500, ["code": "XX000", "message": "boom"]))
        let heard = HeardErrors()
        #expect(await Self.leveling(transport).loadLevel(Self.viewer, onError: heard.handler) == nil)
        #expect(heard.errors.count == 1)
        #expect(heard.errors.first as? PostgRESTError == PostgRESTError(code: "XX000", message: "boom"))
        #expect(transport.requests.map(\.url.absoluteString) == [Self.levelsURL + "?select=did%2Chandle%2Cxp%2Cequipped_badge&did=eq.did%3Aplc%3Aa"])

        let empty = MockTransport()
        empty.enqueue(.json(200, []))
        let none = HeardErrors()
        #expect(await Self.leveling(empty).loadLevel(Self.viewer, onError: none.handler) == nil)
        #expect(none.errors.isEmpty && empty.requests.count == 1)

        // A read that never answered is retried three times, then heard.
        let offline = MockTransport()
        for _ in 0..<4 { offline.enqueue(throwing: URLError(.notConnectedToInternet)) }
        let lost = HeardErrors()
        #expect(await Self.leveling(offline).loadLevel(Self.viewer, onError: lost.handler) == nil)
        #expect(offline.requests.count == 4 && lost.errors.count == 1)
        #expect((lost.errors.first as? PostgRESTError)?.message == "TypeError: fetch failed")

        // Two rows is an error too (maybeSingle).
        let two = MockTransport()
        two.enqueue(.json(200, [["did": "did:plc:a", "xp": 1], ["did": "did:plc:a", "xp": 2]]))
        let both = HeardErrors()
        #expect(await Self.leveling(two).loadLevel(Self.viewer, onError: both.handler) == nil)
        #expect((both.errors.first as? PostgRESTError)?.code == "PGRST116")
    }

    @Test func aLevelIsRead() async {
        let transport = MockTransport()
        transport.enqueue(.json(200, [["did": "did:plc:a", "handle": "a.test", "xp": 1234, "equipped_badge": "sprout"]]))
        #expect(await Self.leveling(transport).loadLevel(Self.viewer) == UserLevel(did: "did:plc:a", handle: "a.test", xp: 1234, equippedBadge: "sprout"))
    }

    @Test func noDidOrNoAppViewAsksForNoLevel() async {
        let transport = MockTransport()
        let heard = HeardErrors()
        for did in [nil, ""] as [String?] { #expect(await Self.leveling(transport).loadLevel(did, onError: heard.handler) == nil) }
        #expect(await Self.leveling(transport, dark: true).loadLevel(Self.viewer, onError: heard.handler) == nil)
        #expect(await Self.leveling(transport, dark: true).loadLevels([Self.viewer]).isEmpty)
        #expect(await Self.leveling(transport, dark: true).loadLeaderboard(onError: heard.handler).isEmpty)
        #expect(transport.requests.isEmpty && heard.errors.isEmpty)
        #expect(!Self.leveling(transport, dark: true).isConfigured && Self.leveling(transport).isConfigured)
    }

    // MARK: loadLevels

    /// One read for every DID (each once, nil and "" left out); a DID
    /// with no row is not in the answer, and a failed read is `[:]`.
    @Test func levelsAreReadInOneQuery() async {
        let transport = MockTransport()
        transport.enqueue(.json(200, [
            ["did": "did:plc:a", "handle": "a.test", "xp": 10], ["did": 7, "xp": 99], ["xp": 98], "x",
            ["did": "did:plc:b", "xp": "20"], ["did": "did:plc:a", "xp": 11],
        ]))
        let levels = await Self.leveling(transport).loadLevels(["did:plc:a", nil, "", "did:plc:b", "did:plc:a", "did:plc:c"])
        #expect(levels == ["did:plc:a": UserLevel(did: "did:plc:a", xp: 11), "did:plc:b": UserLevel(did: "did:plc:b", xp: 20)])
        #expect(transport.requests.map(\.url.absoluteString)
            == [Self.levelsURL + "?select=did%2Chandle%2Cxp%2Cequipped_badge&did=in.%28did%3Aplc%3Aa%2Cdid%3Aplc%3Ab%2Cdid%3Aplc%3Ac%29"])

        // A `null` row ends the reading, the rows before it kept.
        let broken = MockTransport()
        broken.enqueue(.json(200, [["did": "did:plc:a", "xp": 1], .null, ["did": "did:plc:b", "xp": 2]]))
        #expect(await Self.leveling(broken).loadLevels(["did:plc:a", "did:plc:b"]) == ["did:plc:a": UserLevel(did: "did:plc:a", xp: 1)])

        for answer: HTTPResponse in [.json(400, ["code": "42703", "message": "bad"]), .json(200, [:]), .json(200, "abc"), .json(200, 5), .json(200, .null)] {
            let failed = MockTransport()
            failed.enqueue(answer)
            #expect(await Self.leveling(failed).loadLevels(["did:plc:a"]).isEmpty)
        }

        let none = MockTransport()
        #expect(await Self.leveling(none).loadLevels([]).isEmpty && none.requests.isEmpty)
        #expect(await Self.leveling(none).loadLevels([nil, ""]).isEmpty && none.requests.isEmpty)
    }

    // MARK: loadLeaderboard (03 §5.12)

    /// A 500 answers `[]` and is heard once; the query is the JS's.
    @Test func aFailedLeaderboardIsHeardOnce() async {
        let transport = MockTransport()
        transport.enqueue(.json(500, ["code": "XX000", "message": "boom"]))
        let heard = HeardErrors()
        #expect(await Self.leveling(transport).loadLeaderboard(onError: heard.handler).isEmpty)
        #expect(heard.errors.count == 1)
        #expect(transport.requests.map(\.url.absoluteString) == [Self.levelsURL + "?select=did%2Chandle%2Cxp%2Cequipped_badge&order=xp.desc&limit=50"])
    }

    /// 03 §5.12: the leaderboard drops rows with no XP; the rows keep the
    /// AppView's order.
    @Test func theLeaderboardDropsRowsWithNoXP() async {
        let transport = MockTransport()
        transport.enqueue(.json(200, [
            ["did": "did:plc:1", "xp": 300], ["did": "did:plc:2", "xp": 0], ["did": "did:plc:3", "xp": "120"], ["did": "did:plc:4", "xp": "abc"],
            .null, ["did": "did:plc:5", "xp": -1], ["did": "did:plc:6", "xp": 0.5], ["did": "did:plc:7"],
        ]))
        let heard = HeardErrors()
        let board = await Self.leveling(transport).loadLeaderboard(limit: 10, onError: heard.handler)
        // 0.5 is above 0 as the JS judges it, and cut to 0 as a whole number.
        #expect(board == [UserLevel(did: "did:plc:1", xp: 300), UserLevel(did: "did:plc:3", xp: 120), UserLevel(did: "did:plc:6", xp: 0)])
        #expect(heard.errors.isEmpty)
        #expect(transport.requests.first?.url.absoluteString.hasSuffix("&order=xp.desc&limit=10") == true)
    }

    /// `(data || []).map`: an answer that is truthy and no list is heard
    /// as a TypeError; one that is falsy is an empty board.
    @Test func aLeaderboardThatIsNoListIsHeard() async {
        for answer: HTTPResponse in [.json(200, ["did": "did:plc:1", "xp": 3]), .json(200, "abc"), .json(200, 5)] {
            let transport = MockTransport()
            transport.enqueue(answer)
            let heard = HeardErrors()
            #expect(await Self.leveling(transport).loadLeaderboard(onError: heard.handler).isEmpty)
            #expect(heard.errors.count == 1 && (heard.errors.first as? URLError)?.code == .badServerResponse)
        }
        let transport = MockTransport()
        transport.enqueue(.json(200, .null))
        let heard = HeardErrors()
        #expect(await Self.leveling(transport).loadLeaderboard(onError: heard.handler).isEmpty && heard.errors.isEmpty)
    }

    // MARK: UserLevelCache (hooks/useUserLevel.js)

    @Test func aLevelReadIsKept() async {
        let transport = MockTransport()
        transport.enqueue(.json(200, [["did": "did:plc:a", "xp": 40]]))
        let cache = UserLevelCache()
        let loader = Self.leveling(transport)
        #expect(await cache.cached("did:plc:a") == .none)
        #expect(await cache.level(for: "did:plc:a", loader: loader) == UserLevel(did: "did:plc:a", xp: 40))
        #expect(await cache.level(for: "did:plc:a", loader: loader) == UserLevel(did: "did:plc:a", xp: 40))
        #expect(await cache.cached("did:plc:a") == .some(UserLevel(did: "did:plc:a", xp: 40)))
        #expect(transport.requests.count == 1)
    }

    /// No row is known: nil, kept, never read again.
    @Test func noLevelRowIsKeptAsKnownNone() async {
        let transport = MockTransport()
        transport.enqueue(.json(200, []))
        let cache = UserLevelCache()
        let heard = HeardErrors()
        #expect(await cache.level(for: "did:plc:a", loader: Self.leveling(transport), onError: heard.handler) == nil)
        #expect(await cache.cached("did:plc:a") == .some(nil))
        #expect(await cache.level(for: "did:plc:a", loader: Self.leveling(transport), onError: heard.handler) == nil)
        #expect(transport.requests.count == 1 && heard.errors.isEmpty)
    }

    /// A read that failed is heard and not kept: the next call reads
    /// again (`retry()`, the next mount, coming back online).
    @Test func aFailedReadIsNotKept() async {
        let transport = MockTransport()
        transport.enqueue(.json(500, ["code": "XX000", "message": "boom"]))
        transport.enqueue(.json(200, [["did": "did:plc:a", "xp": 7]]))
        let cache = UserLevelCache()
        let heard = HeardErrors()
        #expect(await cache.level(for: "did:plc:a", loader: Self.leveling(transport), onError: heard.handler) == nil)
        #expect(heard.errors.count == 1)
        #expect(await cache.cached("did:plc:a") == .none)
        #expect(await cache.level(for: "did:plc:a", loader: Self.leveling(transport), onError: heard.handler) == UserLevel(did: "did:plc:a", xp: 7))
        #expect(transport.requests.count == 2 && heard.errors.count == 1)
    }

    /// `primeUserLevels`: only the DIDs in the map are set; one with no
    /// row stays unknown and is read when asked for.
    @Test func primeSetsOnlyTheDidsGiven() async {
        let transport = MockTransport()
        transport.enqueue(.json(200, []))
        let cache = UserLevelCache()
        await cache.prime(["did:plc:a": UserLevel(did: "did:plc:a", xp: 5)])
        #expect(await cache.cached("did:plc:a") == .some(UserLevel(did: "did:plc:a", xp: 5)))
        #expect(await cache.cached("did:plc:b") == .none)
        #expect(await cache.level(for: "did:plc:a", loader: Self.leveling(transport)) == UserLevel(did: "did:plc:a", xp: 5))
        #expect(transport.requests.isEmpty)
        #expect(await cache.level(for: "did:plc:b", loader: Self.leveling(transport)) == nil)
        #expect(transport.requests.count == 1)
        // A later prime replaces what was kept, as `cache.set` does.
        await cache.prime(["did:plc:a": UserLevel(did: "did:plc:a", xp: 6), "did:plc:b": UserLevel(did: "did:plc:b", xp: 1)])
        #expect(await cache.cached("did:plc:a") == .some(UserLevel(did: "did:plc:a", xp: 6)))
        #expect(await cache.cached("did:plc:b") == .some(UserLevel(did: "did:plc:b", xp: 1)))
    }

    /// With no AppView nothing is read and nothing kept; an empty DID is
    /// never known and never read.
    @Test func aDarkAppViewOrNoDidKeepsNothing() async {
        let transport = MockTransport()
        let cache = UserLevelCache()
        let heard = HeardErrors()
        #expect(await cache.level(for: "did:plc:a", loader: Self.leveling(transport, dark: true), onError: heard.handler) == nil)
        #expect(await cache.cached("did:plc:a") == .none)
        #expect(await cache.level(for: "", loader: Self.leveling(transport), onError: heard.handler) == nil)
        await cache.prime(["": UserLevel(did: "", xp: 1)])
        #expect(await cache.cached("") == .none)
        #expect(transport.requests.isEmpty && heard.errors.isEmpty)
    }

    /// DIDs are kept by their code units, as the JS `Map` keeps them.
    @Test func theCacheIsKeyedByCodeUnits() async {
        let cache = UserLevelCache()
        await cache.prime(["did:plc:caf\u{E9}": UserLevel(did: "one", xp: 1)])
        #expect(await cache.cached("did:plc:caf\u{E9}") == .some(UserLevel(did: "one", xp: 1)))
        #expect(await cache.cached("did:plc:cafe\u{301}") == .none)
    }

    // MARK: Against levelingService.js

    @Test func everyLevelReadIsTheJSs() async throws {
        let js = try JSServicesSocialFixture.load()
        var wrong = Mismatches()
        for (n, row) in js.level.enumerated() {
            let transport = JSServicesSocialFixture.transport(row.answers)
            let heard = HeardErrors()
            let got = await LevelingService(db: js.appView(transport, dark: row.dark)).loadLevel(row.did, onError: heard.handler)
            wrong.check(JSServicesSocialFixture.sameRequests(transport, row.requests), true,
                        "level[\(n)] requests \(transport.requests.map(\.url.absoluteString)), JS \(row.requests)")
            let want = row.result.map(JSServicesSocialFixture.level)
            wrong.check(got, want, "level[\(n)]")
            wrong.check(JSServicesSocialFixture.texts(got), JSServicesSocialFixture.texts(want), "level[\(n)] texts")
            wrong.check(JSServicesSocialFixture.sameErrors(heard.errors, row.errors), true, "level[\(n)] heard \(heard.errors), JS \(row.errors)")
        }
        #expect(js.level.count >= 50 && js.level.contains { !$0.errors.isEmpty } && js.level.contains { $0.result != nil })
        wrong.report("loadLevel")
    }

    @Test func everyLevelsReadIsTheJSs() async throws {
        let js = try JSServicesSocialFixture.load()
        var wrong = Mismatches()
        for (n, row) in js.levels.enumerated() {
            let transport = JSServicesSocialFixture.transport(row.answers)
            let got = await LevelingService(db: js.appView(transport, dark: row.dark)).loadLevels(row.dids)
            wrong.check(JSServicesSocialFixture.sameRequests(transport, row.requests), true,
                        "levels[\(n)] requests \(transport.requests.map(\.url.absoluteString)), JS \(row.requests)")
            wrong.check(got, Dictionary(row.result.map { ($0.key, JSServicesSocialFixture.level($0.value)) }) { _, later in later }, "levels[\(n)]")
            for pair in row.result {
                wrong.check(JSServicesSocialFixture.texts(got[pair.key]), JSServicesSocialFixture.texts(JSServicesSocialFixture.level(pair.value)),
                            "levels[\(n)] \(pair.key) texts")
            }
        }
        #expect(js.levels.count >= 40 && js.levels.contains { $0.result.count > 2 })
        wrong.report("loadLevels")
    }

    @Test func everyLeaderboardIsTheJSs() async throws {
        let js = try JSServicesSocialFixture.load()
        var wrong = Mismatches()
        for (n, row) in js.leaderboard.enumerated() {
            let transport = JSServicesSocialFixture.transport(row.answers)
            let heard = HeardErrors()
            let got = await LevelingService(db: js.appView(transport, dark: row.dark)).loadLeaderboard(limit: row.limit ?? 50, onError: heard.handler)
            wrong.check(JSServicesSocialFixture.sameRequests(transport, row.requests), true,
                        "leaderboard[\(n)] requests \(transport.requests.map(\.url.absoluteString)), JS \(row.requests)")
            let want = row.result.map(JSServicesSocialFixture.level)
            wrong.check(got, want, "leaderboard[\(n)]")
            wrong.check(got.map(JSServicesSocialFixture.texts), want.map(JSServicesSocialFixture.texts), "leaderboard[\(n)] texts")
            wrong.check(JSServicesSocialFixture.sameErrors(heard.errors, row.errors), true, "leaderboard[\(n)] heard \(heard.errors), JS \(row.errors)")
        }
        #expect(js.leaderboard.count >= 40 && js.leaderboard.contains { $0.result.count > 2 } && js.leaderboard.contains { !$0.errors.isEmpty })
        wrong.report("loadLeaderboard")
    }
}
