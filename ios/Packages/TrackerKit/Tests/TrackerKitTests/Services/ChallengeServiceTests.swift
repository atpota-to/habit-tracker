// 03-services.md §5.11: public challenges off the AppView. The rows beyond it
// come from driving `src/services/challengeService.js` through supabase-js
// 2.108.2 with a fake `fetch` (node 22).

import Foundation
import Testing
@testable import TrackerKit
#if canImport(FoundationNetworking)
import FoundationNetworking
#endif

struct ChallengeServiceTests {
    static let uri = "at://did:plc:a/app.ethogram.challenge/1"
    static let space = "at:space/did:plc:a/app.ethogram.group/3k/did:plc:a/app.ethogram.challenge/1"
    static let now = Date(timeIntervalSince1970: 1_792_351_200)   // 2026-10-18T19:20:00.000Z

    static func service(_ net: MockTransport) throws -> ChallengeService {
        ChallengeService(db: try AppViewClientTests.client(net))
    }

    static func count(_ range: String) -> MockTransport.Answer { .status(200, headers: ["Content-Range": range]) }

    // MARK: Dark

    @Test(arguments: [nil, "", ChallengeServiceTests.space])
    func aChallengeTheAppViewNeverSees(_ uri: String?) async throws {
        let net = MockTransport()
        let service = try Self.service(net)
        #expect(service.readsConfigured)
        let board = await service.loadChallengeStandings(uri)
        #expect(board.rows.isEmpty && !board.answered && !board.failed)
        let people = await service.countChallengePeople(uri)
        #expect(people.count == nil && !people.answered && !people.failed)
        #expect(await service.firstFollowedIn(uri, dids: ["did:plc:a"]) == nil)
        #expect(net.requests.isEmpty)
    }

    @Test func noAppView() async {
        let service = ChallengeService(db: nil)
        #expect(!service.readsConfigured)
        let board = await service.loadChallengeStandings(Self.uri)
        #expect(board.rows.isEmpty && !board.answered && !board.failed)
        let people = await service.countChallengePeople(Self.uri)
        #expect(people.count == nil && !people.answered && !people.failed)
        let open = await service.loadOpenChallenges(now: Self.now)
        #expect(open.items.isEmpty && !open.answered && !open.failed)
        #expect(await service.firstFollowedIn(Self.uri, dids: ["did:plc:a"]) == nil)
    }

    // MARK: The board

    @Test func standings() async throws {
        let net = MockTransport(.json([
            ["participant_did": "did:plc:a", "participant_handle": "a.test", "total": 10_200_000, "days_logged": 4, "rank_by": "total"],
            ["participant_did": "did:plc:b", "participant_handle": .null, "total": 7.5, "days_logged": 2, "rank_by": "days"],
            ["participant_did": "did:plc:c", "participant_handle": "", "total": .null, "days_logged": 1, "rank_by": "days"],
            ["participant_did": "did:plc:d", "total": "120", "days_logged": "3", "rank_by": "total"],
        ]))
        let board = await (try Self.service(net)).loadChallengeStandings(Self.uri)
        #expect(board.answered && !board.failed)
        #expect(board.rows == [
            StandingRow(participantDid: "did:plc:a", participantHandle: "a.test", total: 10_200_000, daysLogged: 4, rankBy: "total"),
            StandingRow(participantDid: "did:plc:b", total: 7.5, daysLogged: 2, rankBy: "days"),
            StandingRow(participantDid: "did:plc:c", daysLogged: 1, rankBy: "days"),
            StandingRow(participantDid: "did:plc:d", total: 120, daysLogged: 3, rankBy: "total"),
        ])
        // The view of sql/038 first (web D-65); the older name where an index
        // has none is `ModeratedViewsTests`'.
        #expect(net.urls == ["https://db.example/rest/v1/trackerapp_challenge_standings"
                             + "?select=participant_did%2Cparticipant_handle%2Ctotal%2Cdays_logged%2Crank_by"
                             + "&challenge_uri=eq.at%3A%2F%2Fdid%3Aplc%3Aa%2Fapp.ethogram.challenge%2F1"
                             + "&order=score.desc.nullslast%2Cparticipant_did.asc&limit=200"])
        #expect(board.of == 4 && board.place == nil)
    }

    /// A board longer than one read keeps its leaders, and says where you are
    /// though you are past them.
    @Test func aLongBoard() async throws {
        func row(_ did: String, _ total: Int) -> JSONValue {
            ["participant_did": .string(did), "total": .int(total), "days_logged": 1, "rank_by": "total", "score": .int(total)]
        }
        func net(own: JSONValue = .array([row("did:plc:me", 12)]), ahead: MockTransport.Answer = Self.count("*/346")) -> MockTransport {
            MockTransport(.json(.array([row("did:plc:a", 400), row("did:plc:b", 399)]), headers: ["Content-Range": "0-1/512"]), .json(own), ahead)
        }
        let long = net()
        let board = await (try Self.service(long)).loadChallengeStandings(Self.uri, viewerDid: "did:plc:me", limit: 2)
        #expect(board.rows.map(\.participantDid) == ["did:plc:a", "did:plc:b", "did:plc:me"])
        #expect(board.of == 512 && board.place == 347 && board.answered)
        #expect(long.urls.dropFirst().map { String($0.split(separator: "&", maxSplits: 1, omittingEmptySubsequences: false)[1]) } == [
            "challenge_uri=eq.at%3A%2F%2Fdid%3Aplc%3Aa%2Fapp.ethogram.challenge%2F1&participant_did=eq.did%3Aplc%3Ame&limit=1",
            "challenge_uri=eq.at%3A%2F%2Fdid%3Aplc%3Aa%2Fapp.ethogram.challenge%2F1&score=gt.12",
        ])
        // The lowest wins: the other way round.
        let least = net()
        _ = await (try Self.service(least)).loadChallengeStandings(Self.uri, viewerDid: "did:plc:me", least: true, limit: 2)
        #expect(least.urls[0].contains("order=score.asc.nullslast") && least.urls[2].hasSuffix("&score=lt.12"))
        // On the page already, nobody signed in, not on it at all, or a place that couldn't be read: the top as it is.
        let others: [(String?, MockTransport, Int)] = [("did:plc:a", net(), 1), (nil, net(), 1), ("did:plc:me", net(own: []), 2), ("did:plc:me", net(ahead: .status(500)), 3)]
        for (viewer, answers, asked) in others {
            let top = await (try Self.service(answers)).loadChallengeStandings(Self.uri, viewerDid: viewer, limit: 2)
            #expect(top.rows.count == 2 && top.of == 512 && top.place == nil && top.answered && answers.requests.count == asked)
        }
    }

    @Test func aStandingKeepsTheViewsNames() throws {
        let row = StandingRow(participantDid: "did:plc:a", participantHandle: "a.test", total: 5, daysLogged: 2, rankBy: "total")
        let json = try TrackerJSON.decode(TrackerJSON.encoder.encode(row))
        #expect(json == ["participant_did": "did:plc:a", "participant_handle": "a.test", "total": 5, "days_logged": 2, "rank_by": "total"])
        #expect(try TrackerJSON.decoder.decode(StandingRow.self, from: TrackerJSON.encode(json)) == row)
    }

    @Test(arguments: [MockTransport.Answer.status(500), .json(["message": "no"], status: 400), .text("<html>"), .json(["a": 1])])
    func aBoardThatCouldNotBeRead(_ answer: MockTransport.Answer) async throws {
        let board = await (try Self.service(MockTransport(answer))).loadChallengeStandings(Self.uri)
        #expect(board.rows.isEmpty && !board.answered && board.failed)
    }

    // MARK: How many

    @Test(arguments: [("*/214", 214), ("*/2.7", 2), ("*/-3", 0), ("*/0", 0)])
    func people(_ range: String, _ expected: Int) async throws {
        let net = MockTransport(Self.count(range))
        let people = await (try Self.service(net)).countChallengePeople(Self.uri)
        #expect(people.count == expected && people.answered && !people.failed)
        let sent = try #require(net.requests.first)
        #expect(sent.method == .HEAD)
        #expect(sent.headers["Prefer"] == "count=exact")
        #expect(sent.url.absoluteString == "https://db.example/rest/v1/trackerapp_challenge_participant_records"
            + "?select=challenge_uri&challenge_uri=eq.at%3A%2F%2Fdid%3Aplc%3Aa%2Fapp.ethogram.challenge%2F1")
    }

    /// An answer that carries no count reads as nobody.
    @Test func noCountInTheAnswer() async throws {
        let people = await (try Self.service(MockTransport(.status(200)))).countChallengePeople(Self.uri)
        #expect(people.count == 0 && people.answered && !people.failed)
    }

    @Test func aCountThatFailed() async throws {
        let people = await (try Self.service(MockTransport(.status(500)))).countChallengePeople(Self.uri)
        #expect(people.count == nil && !people.answered && people.failed)
    }

    // MARK: Open to join

    static func row(_ uri: String, by did: String = "did:plc:maker", _ record: JSONValue) -> JSONValue {
        ["uri": .string(uri), "did": .string(did), "handle": .null, "name": "Easy rides", "record": record]
    }

    /// Answers the upcoming and the running reads, and each challenge's count.
    static func net(upcoming: MockTransport.Answer, running: MockTransport.Answer = .json([]),
                    counts: [String: MockTransport.Answer] = [:]) -> MockTransport {
        MockTransport { request in
            let url = request.url.absoluteString
            if request.method == .HEAD {
                return try (counts.first { url.hasSuffix("eq.\($0.key)") }?.value ?? .status(500)).get()
            }
            return try (url.contains("start_date=gt.") ? upcoming : running).get()
        }
    }

    @Test func challengesToJoin() async throws {
        let net = Self.net(upcoming: .json([
            Self.row("u1", ["substrate": "game"]),
            Self.row("u2", ["substrate": "number", "allowlist": ["did:plc:v"]]),
            Self.row("u3", by: "did:plc:blocked", ["substrate": "number"]),
            Self.row("u4", ["substrate": "number"]),
            Self.row("u5", ["substrate": "time", "allowlist": []]),
            Self.row("u6", ["substrate": "list", "allowlist": ["did:plc:z"]]),
        ]), running: .json([
            Self.row("u5", ["substrate": "time"]),
            Self.row("r1", ["substrate": "project"]),
            Self.row("r2", ["substrate": "dataset", "allowlist": "everyone"]),
            Self.row("r3", ["substrate": "list"]),
            Self.row("r4", ["substrate": "number"]),
            Self.row("r5", ["substrate": "number"]),
        ]), counts: ["u2": Self.count("*/3"), "r1": Self.count("*/214")])
        let open = await (try Self.service(net)).loadOpenChallenges(
            exclude: ["u4", ""], blocked: ["did:plc:blocked"], viewerDid: "did:plc:v", now: Self.now)
        #expect(open.answered && !open.failed)
        #expect(open.items.map(\.uri) == ["u2", "u5", "r1", "r2", "r3", "r4"])
        #expect(open.items.map(\.joined) == [3, 0, 214, 0, 0, 0])
        #expect(open.items.first == OpenChallenge(uri: "u2", did: "did:plc:maker", value: [
            "substrate": "number", "allowlist": ["did:plc:v"],
        ], joined: 3))
        let select = "https://db.example/rest/v1/trackerapp_challenge_discovery"
            + "?select=uri%2Cdid%2Chandle%2Cname%2Cstart_date%2Cend_date%2Cvisibility%2Crecord&visibility=eq.public"
        #expect(Array(net.urls.prefix(2)) == [
            select + "&start_date=gt.2026-10-18T19%3A20%3A00.000Z&order=start_date.asc&limit=24",
            select + "&start_date=lte.2026-10-18T19%3A20%3A00.000Z&end_date=gte.2026-10-18T19%3A20%3A00.000Z&order=start_date.desc&limit=24",
        ])
        #expect(net.requests.count == 8)
    }

    /// Enough still to start: the running ones aren't asked for.
    @Test func upcomingFillTheList() async throws {
        let rows = (0..<8).map { Self.row("u\($0)", ["substrate": "number"]) }
        let net = Self.net(upcoming: .json(.array(rows)))
        let open = await (try Self.service(net)).loadOpenChallenges(now: Self.now)
        #expect(open.items.map(\.uri) == ["u0", "u1", "u2", "u3", "u4", "u5"])
        #expect(net.requests.count == 7)
    }

    /// Invite only, and nobody signed in to be named.
    @Test func inviteOnlyForSomebodyElse() async throws {
        let net = Self.net(upcoming: .json([Self.row("u1", ["substrate": "number", "allowlist": ["did:plc:v"]])]))
        let open = await (try Self.service(net)).loadOpenChallenges(now: Self.now)
        #expect(open.items.isEmpty && open.answered)
    }

    /// A row with no record can't say what it counts, so it isn't offered.
    @Test func aRowWithNoRecord() async throws {
        let net = Self.net(upcoming: .json([Self.row("u1", .null), Self.row("", ["substrate": "number"])]))
        let open = await (try Self.service(net)).loadOpenChallenges(now: Self.now)
        #expect(open.items.isEmpty && open.answered && !open.failed)
    }

    @Test func theFirstReadFailingIsAFailure() async throws {
        let net = Self.net(upcoming: .status(500))
        let open = await (try Self.service(net)).loadOpenChallenges(now: Self.now)
        #expect(open.items.isEmpty && !open.answered && open.failed)
        #expect(net.requests.count == 1)
    }

    @Test func theRunningReadFailingLeavesTheRest() async throws {
        let net = Self.net(upcoming: .json([Self.row("u1", ["substrate": "number"])]), running: .status(500))
        let open = await (try Self.service(net)).loadOpenChallenges(now: Self.now)
        #expect(open.items.map(\.uri) == ["u1"])
        #expect(open.answered && !open.failed)
    }

    // MARK: Someone you follow

    @Test func whoYouFollowIsInIt() async throws {
        let net = MockTransport(.json([["did": "did:plc:a", "created_at": "2026-10-18"]]), .json([]), .status(500))
        let service = try Self.service(net)
        #expect(await service.firstFollowedIn(Self.uri, dids: ["x", "did:plc:a", "did:plc:a"]) == "did:plc:a")
        #expect(await service.firstFollowedIn(Self.uri, dids: ["x", "did:plc:a", "did:plc:a"]) == nil)
        #expect(await service.firstFollowedIn(Self.uri, dids: ["did:plc:a"]) == nil)
        #expect(net.urls.first == "https://db.example/rest/v1/trackerapp_challenge_participant_records?select=did%2Ccreated_at"
            + "&challenge_uri=eq.at%3A%2F%2Fdid%3Aplc%3Aa%2Fapp.ethogram.challenge%2F1&did=in.%28did%3Aplc%3Aa%29"
            + "&order=created_at.asc&limit=1")
        #expect(await service.firstFollowedIn(Self.uri, dids: ["x", ""]) == nil)
        #expect(net.requests.count == 3)
    }

    @Test func onlyTheFirstHundredAreAskedAbout() async throws {
        let net = MockTransport(.json([]))
        _ = await (try Self.service(net)).firstFollowedIn(Self.uri, dids: (0..<130).map { "did:plc:\($0)" })
        let list = try #require(net.urls.first?.split(separator: "&").first { $0.hasPrefix("did=in.") })
        #expect(list.split(separator: "%2C").count == 100)
        #expect(list.hasSuffix("did%3Aplc%3A99%29"))
    }
}
