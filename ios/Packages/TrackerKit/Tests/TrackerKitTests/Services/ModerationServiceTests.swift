// 28-moderation.md §3 and §4: the index's probe, the five reads that go by a
// view of sql/038 where there is one, and a moderator's calls to the backend
// (`src/services/moderationService.js`, `views.js`; web D-66).

import Foundation
import Synchronization
import Testing
@testable import TrackerKit
#if canImport(FoundationNetworking)
import FoundationNetworking
#endif

private let a = "did:plc:a", b = "did:plc:b"
private let entry = "at://did:plc:a/app.ethogram.entry/3kaaa"
private let probe = "https://db.example/rest/v1/rpc/trackerapp_moderated"
private let noFunction = MockTransport.Answer.json(
    ["code": "PGRST202", "details": .null, "hint": .null, "message": "Could not find the function trackerapp.trackerapp_moderated"], status: 404)
private let noView = MockTransport.Answer.json(
    ["code": "PGRST205", "details": .null, "hint": .null, "message": "Could not find the table in the schema cache"], status: 404)

private let closed = MockTransport.Answer.json(
    ["code": "42501", "details": .null, "hint": .null, "message": "permission denied for materialized view"], status: 401)

/// The index client's clock, moved by a test.
final class ViewClock: Sendable {
    private let at = Mutex(Date(timeIntervalSince1970: 1_800_000_000))

    var now: Date { at.withLock { $0 } }
    func advance(_ seconds: TimeInterval) { at.withLock { $0 += seconds } }

    func client(_ net: MockTransport) throws -> AppViewClient {
        // Made outside `#require`, whose expansion can't carry the two closures.
        let made = AppViewClient(config: AppViewClientTests.config("https://db.example"), transport: net, sleep: { _ in }, now: { self.now })
        return try #require(made)
    }
}

struct ModerationProbeTests {
    static func service(_ net: MockTransport, db: Bool = true, config: AppConfig = ServiceRig.backend, token: String? = "tok") throws -> ModerationService {
        ModerationService(config: config, transport: net, db: db ? try AppViewClientTests.client(net) : nil) { _ in token }
    }

    /// A read, asked as one: the lists in the address, as the web's client
    /// writes them. Only what was asked comes back.
    @Test func aFewAreAskedInTheAddress() async throws {
        let net = MockTransport(.json(["dids": [.string(b), "did:plc:stranger"], "uris": [.string(entry), "at://did:plc:z/app.ethogram.entry/1"]]))
        let said = try await Self.service(net).loadModerated(
            dids: [a, b, a, ""], uris: [entry, "at:space/did:plc:a/app.ethogram.personal/self/did:plc:a/app.ethogram.number/1", entry])
        #expect(said == ModerationService.Moderated(dids: [b], uris: [entry]))
        let sent = try #require(net.requests.first)
        #expect(sent.method == .GET && sent.body == nil)
        #expect(sent.url.absoluteString == probe
            + "?p_dids=%7Bdid%3Aplc%3Aa%2Cdid%3Aplc%3Ab%7D&p_uris=%7Bat%3A%2F%2Fdid%3Aplc%3Aa%2Fapp.ethogram.entry%2F3kaaa%7D")
        #expect(sent.headers == ["apikey": "anon", "Authorization": "Bearer anon", "Accept-Profile": "trackerapp"])
        #expect(net.requests.count == 1)
    }

    @Test func anAccountAloneLeavesTheOtherListEmpty() async throws {
        let net = MockTransport(.json(["dids": [], "uris": []]))
        #expect(try await Self.service(net).loadModerated(dids: [a]) == .none)
        #expect(net.urls == [probe + "?p_dids=%7Bdid%3Aplc%3Aa%7D&p_uris=%7B%7D"])
    }

    /// A long list wouldn't fit an address: it goes in a body.
    @Test func aLongListGoesInABody() async throws {
        let many = (0 ..< 21).map { "did:plc:n\($0)" }
        let net = MockTransport(.json(["dids": ["did:plc:n7"], "uris": []]), .json(["dids": [], "uris": []]))
        let service = try Self.service(net)
        #expect(try await service.loadModerated(dids: many).dids == ["did:plc:n7"])
        let sent = try #require(net.requests.first)
        #expect(sent.method == .POST && sent.url.absoluteString == probe)
        #expect(sent.headers["Content-Profile"] == "trackerapp" && sent.headers["Content-Type"] == "application/json")
        #expect(try TrackerJSON.decode(sent.body ?? Data()) == ["p_dids": .array(many.map(JSONValue.string)), "p_uris": []])
        // Twenty still fit.
        _ = try await service.loadModerated(dids: Array(many.prefix(19)), uris: [entry])
        #expect(net.requests.last?.method == .GET)
    }

    @Test func noMoreThanTwoHundredOfEach() async throws {
        let net = MockTransport(.json(["dids": [], "uris": []]))
        _ = try await Self.service(net).loadModerated(dids: (0 ..< 260).map { "did:plc:n\($0)" })
        let asked = try TrackerJSON.decode(net.requests.first?.body ?? Data()).objectValue?["p_dids"]?.arrayValue
        #expect(asked?.count == 200 && asked?.last == "did:plc:n199")
    }

    /// An index from before sql/038 has no probe: nothing is hidden there,
    /// and it isn't asked again for five minutes (`NO_PROBE_FOR_MS`). Then it
    /// is: an app left open starts honouring what moderators hid soon after
    /// the migration goes in.
    @Test func anIndexWithoutTheProbe() async throws {
        #expect(AppViewClient.missingFor == 5 * 60)
        for code in ["PGRST202", "42883"] {
            let missing = MockTransport.Answer.json(["code": .string(code), "message": "no such function"], status: 404)
            let net = MockTransport(missing, missing, .json(["dids": [.string(a)], "uris": []]), .json(["dids": [], "uris": []]))
            let clock = ViewClock()
            let service = ModerationService(config: ServiceRig.backend, transport: net, db: try clock.client(net)) { _ in "tok" }
            #expect(try await service.loadModerated(dids: [a]) == .none)
            #expect(try await service.loadModerated(dids: [b], uris: [entry]) == .none)
            clock.advance(AppViewClient.missingFor - 1)
            #expect(try await service.loadModerated(dids: [a]) == .none)
            #expect(net.requests.count == 1, "\(code)")
            // Five minutes on it is asked for again; still missing, five more.
            clock.advance(1)
            #expect(try await service.loadModerated(dids: [a]) == .none)
            #expect(net.requests.count == 2, "\(code)")
            clock.advance(AppViewClient.missingFor - 1)
            #expect(try await service.loadModerated(dids: [a]) == .none && net.requests.count == 2)
            // The migration went in: the answer is the index's from then on.
            clock.advance(1)
            #expect(try await service.loadModerated(dids: [a]).dids == [a])
            #expect(try await service.loadModerated(dids: [a]) == .none)
            #expect(net.requests.count == 4, "\(code)")
        }
    }

    /// A refusal is an answer, and a failed read: never "nothing is hidden",
    /// and nothing is remembered.
    @Test func aRefusalIsNotAMissingProbe() async throws {
        let net = MockTransport(closed, .json(["dids": [.string(a)], "uris": []]))
        let service = try Self.service(net)
        let error = await #expect(throws: PostgRESTError.self) { try await service.loadModerated(dids: [a]) }
        #expect(error?.code == "42501")
        #expect(try await service.loadModerated(dids: [a]).dids == [a])
    }

    /// A failed read is never read as "nothing is hidden".
    @Test func aFailedReadThrows() async throws {
        let net = MockTransport(.json(["code": "XX000", "message": "down"], status: 500), .json(["dids": [.string(a)], "uris": []]))
        let service = try Self.service(net)
        let error = await #expect(throws: PostgRESTError.self) { try await service.loadModerated(dids: [a]) }
        #expect(error?.code == "XX000")
        // The next one asks again.
        #expect(try await service.loadModerated(dids: [a]).dids == [a])
    }

    @Test func nothingAnswered() async throws {
        let net = MockTransport(.offline, .offline, .offline, .offline)
        await #expect(throws: PostgRESTError.self) { try await Self.service(net).loadModerated(dids: [a]) }
        #expect(net.requests.count == 4, "a read by address is tried again, as every read of the index is")
    }

    @Test func nothingToAskAndNoIndex() async throws {
        let net = MockTransport()
        #expect(try await Self.service(net).loadModerated() == .none)
        #expect(try await Self.service(net).loadModerated(dids: ["", ""], uris: ["at:space/x"]) == .none)
        #expect(try await Self.service(net, db: false).loadModerated(dids: [a], uris: [entry]) == .none)
        #expect(net.requests.isEmpty)
    }
}

// MARK: - The views of sql/038

/// `services/views.js#onView`: the new view first, the old name where the
/// index has none, remembered for five minutes (`MISSING_FOR_MS`).
struct ModeratedViewsTests {
    @Test func theViewIsAskedFirst() async throws {
        let net = MockTransport(.json([["did": .string(a), "xp": 5]]))
        let rows = await LevelingService(db: try AppViewClientTests.client(net)).loadLeaderboard(limit: 10)
        #expect(rows.map(\.did) == [a])
        #expect(net.urls == ["https://db.example/rest/v1/trackerapp_xp_leaderboard?select=did%2Chandle%2Cxp%2Cequipped_badge&order=xp.desc&limit=10"])
    }

    @Test func anIndexWithoutItIsAskedTheOldWayForFiveMinutes() async throws {
        for missing in [noView, .json(["code": "42P01", "message": "relation does not exist"], status: 404)] {
            let net = MockTransport(missing, .json([["did": .string(a), "xp": 5]]), .json([["did": .string(b), "xp": 3]]),
                                    .json([["did": .string(a), "xp": 9]]), .json([["did": .string(b), "xp": 9]]))
            let clock = ViewClock()
            let service = LevelingService(db: try clock.client(net))
            #expect(await service.loadLeaderboard(limit: 10).map(\.did) == [a])
            clock.advance(AppViewClient.missingFor - 1)
            #expect(await service.loadLeaderboard(limit: 10).map(\.did) == [b])
            #expect(net.urls.map { URL(string: $0)?.lastPathComponent } == ["trackerapp_xp_leaderboard", "trackerapp_levels", "trackerapp_levels"])
            #expect(Set(net.urls.map { URL(string: $0)?.query }).count == 1, "the same question of either")
            // Five minutes on, the view is asked for again, and read from then on.
            clock.advance(1)
            #expect(await service.loadLeaderboard(limit: 10).map(\.did) == [a])
            #expect(await service.loadLeaderboard(limit: 10).map(\.did) == [b])
            #expect(net.urls.suffix(2).map { URL(string: $0)?.lastPathComponent } == ["trackerapp_xp_leaderboard", "trackerapp_xp_leaderboard"])
        }
    }

    /// A refusal is an answer: the older name isn't tried, and nothing is
    /// remembered.
    @Test func aRefusalIsNotAMissingView() async throws {
        let net = MockTransport(closed, .json([["did": .string(a), "xp": 5]]))
        let service = LevelingService(db: try AppViewClientTests.client(net)), heard = HeardErrors()
        #expect(await service.loadLeaderboard(limit: 10, onError: heard.handler).isEmpty)
        #expect(heard.count == 1 && net.urls.count == 1)
        #expect(await service.loadLeaderboard(limit: 10).map(\.did) == [a])
        #expect(net.urls.allSatisfy { $0.contains("/trackerapp_xp_leaderboard?") })
    }

    /// sql/038 closes the challenge board to the app's key. Where the older
    /// name refuses inside the five minutes, the migration went in since the
    /// view was found missing: the view is asked for at once, so a board open
    /// while the migration is applied never says it didn't load.
    @Test func theOlderNameClosedMeansTheViewIsThere() async throws {
        let uri = "at://did:plc:a/app.ethogram.challenge/1"
        let row: JSONValue = ["participant_did": .string(b), "participant_handle": "b.test", "total": 3, "days_logged": 2, "rank_by": "total"]
        let net = MockTransport(noView, .json([]), closed, .json([row]), .json([row]))
        let clock = ViewClock()
        let service = ChallengeService(db: try clock.client(net))
        _ = await service.loadChallengeStandings(uri)
        clock.advance(60)
        #expect(await service.loadChallengeStandings(uri).rows.map(\.participantDid) == [b])
        // And it is the view that is read from then on.
        #expect(await service.loadChallengeStandings(uri).rows.map(\.participantDid) == [b])
        #expect(net.urls.map { URL(string: $0)?.lastPathComponent } == [
            "trackerapp_challenge_standings", "trackerapp_challenge_leaderboard", "trackerapp_challenge_leaderboard",
            "trackerapp_challenge_standings", "trackerapp_challenge_standings",
        ])

        // Closed, and still no view: the refusal is the answer.
        let dark = MockTransport(noView, .json([]), closed, noView)
        let other = ViewClock(), db = try other.client(dark)
        _ = await db.execute(PostgRESTQuery("old").select(), onView: "new")
        let refused = await db.execute(PostgRESTQuery("old").select(), onView: "new")
        #expect(refused.error?.code == "42501")
        #expect(dark.urls.map { URL(string: $0)?.lastPathComponent } == ["new", "old", "old", "new"])
    }

    /// Any other failure is the read's own: nothing is remembered.
    @Test func aFailureIsNotAMissingView() async throws {
        let net = MockTransport(.json(["code": "XX000", "message": "down"], status: 500), .json([["did": .string(a), "xp": 5]]))
        let service = LevelingService(db: try AppViewClientTests.client(net)), heard = HeardErrors()
        #expect(await service.loadLeaderboard(limit: 10, onError: heard.handler).isEmpty)
        #expect(heard.count == 1)
        #expect(await service.loadLeaderboard(limit: 10).map(\.did) == [a])
        #expect(net.urls.allSatisfy { $0.contains("/trackerapp_xp_leaderboard?") })
    }

    @Test func whatIsRememberedCanBeForgotten() async throws {
        let net = MockTransport(noView, .json([]), .json([]))
        let db = try AppViewClientTests.client(net)
        _ = await db.execute(PostgRESTQuery("old").select(), onView: "new")
        db.forgetViews()
        _ = await db.execute(PostgRESTQuery("old").select(), onView: "new")
        #expect(net.urls.map { URL(string: $0)?.lastPathComponent } == ["new", "old", "new"])
    }

    /// Each of the five reads, and the view it goes by.
    @Test func theFiveReads() async throws {
        let net = MockTransport(handler: { _ in try MockTransport.Answer.json([]).get() })
        let db = try AppViewClientTests.client(net)
        let bsky = BskyService(appView: PublicAppView(hosts: HostSettings(kv: MemoryKeyValueStore()), transport: net))
        let levels = LevelingService(db: db)
        let feed = FeedService(db: db, bsky: bsky, levels: levels, levelCache: UserLevelCache())
        let challenges = ChallengeService(db: db)
        _ = await feed.loadUserFeed(did: a, viewerDid: nil)
        _ = await feed.loadPublicTrackers(a)
        _ = await levels.loadLeaderboard()
        _ = await challenges.loadOpenChallenges(now: Date(timeIntervalSince1970: 1_800_000_000))
        _ = await challenges.loadChallengeStandings("at://did:plc:a/app.ethogram.challenge/1")
        let asked = Set(net.urls.compactMap { URL(string: $0)?.lastPathComponent }.filter { $0.hasPrefix("trackerapp_") })
        for view in ["trackerapp_profile_entries", "trackerapp_profile_trackers", "trackerapp_xp_leaderboard", "trackerapp_challenge_discovery",
                     "trackerapp_challenge_standings"] {
            #expect(asked.contains(view), "\(view)")
        }
        for old in ["trackerapp_tracker_discovery", "trackerapp_levels", "trackerapp_challenge_records", "trackerapp_challenge_leaderboard"] {
            #expect(!asked.contains(old), "\(old)")
        }
    }
}

// MARK: - A moderator's calls

struct ModerationReviewTests {
    private static let review = "https://bff.example/moderation/review"

    private static let action: JSONValue = [
        "id": 7, "action": "hide", "type": "entry", "did": .string(a), "uri": .string(entry), "collection": "app.ethogram.entry",
        "by": "did:plc:mod", "note": .null, "reports": ["spam": 2], "at": "2027-01-01T10:00:00.000Z", "liftedAt": .null, "liftedBy": .null,
    ]

    @Test func theQueue() async throws {
        let net = MockTransport(.json([
            "success": true,
            "reports": [["id": 41, "type": "entry", "did": .string(a), "uri": .string(entry), "collection": "app.ethogram.entry",
                         "reason": "spam", "details": "Again.", "reporter": .string(b), "reporterHandle": "b.test", "at": "2027-01-01T09:00:00.000Z"]],
            "standing": [Self.action], "log": [Self.action, ["id": "x"]],
            "excerpts": [.init(entry): ["title": "Run", "text": "5 km", "day": "2027-01-01", "handle": "a.test"]],
        ]))
        let service = try ModerationProbeTests.service(net)
        #expect(service.isEnabled)
        let queue = try await service.loadQueue(as: "did:plc:mod")
        #expect(queue.reports.map(\.id) == ["41"] && queue.reports.first?.reporterHandle == "b.test")
        #expect(queue.standing.map(\.id) == ["7"] && queue.standing.first?.reports == ["spam": 2])
        #expect(queue.log.count == 1, "a row with no action is no action")
        #expect(queue.excerpts[entry] == ModerationExcerpt(title: "Run", text: "5 km", day: "2027-01-01", handle: "a.test"))
        let sent = try #require(net.requests.first)
        #expect(sent.method == .GET && sent.url.absoluteString == Self.review && sent.body == nil)
        #expect(sent.headers == ["Authorization": "Bearer tok"])
    }

    @Test func whatIsAsked() async throws {
        let done = MockTransport.Answer.json(["success": true, "already": false, "action": Self.action])
        let net = MockTransport(done, done, done, .json(["success": true, "already": true, "action": Self.action]), done)
        let service = try ModerationProbeTests.service(net)
        let record = ModerationSubject(type: "entry", did: a, uri: entry, collection: "app.ethogram.entry")
        #expect(try await service.moderate(as: "did:plc:mod", .act(action: "hide", subject: record))
            == ModerationService.Done(action: ModerationAction(json: Self.action), already: false))
        _ = try await service.moderate(as: "did:plc:mod", .act(action: "limit", subject: .account(a), note: "Spam, twice."))
        _ = try await service.moderate(as: "did:plc:mod", .act(action: "dismiss", subject: .account(a), note: ""))
        #expect(try await service.moderate(as: "did:plc:mod", .lift(id: .int(7), reopen: true)).already)
        _ = try await service.moderate(as: "did:plc:mod", .lift(id: Moderator.idJSON("12")))
        #expect(net.urls == Array(repeating: Self.review, count: 5))
        #expect(net.requests.allSatisfy { $0.method == .POST && $0.headers == ["Authorization": "Bearer tok", "Content-Type": "application/json"] })
        #expect(net.requests.map(ServiceRig.body) == [
            #"{"action":"hide","subject":{"type":"entry","did":"did:plc:a","uri":"at://did:plc:a/app.ethogram.entry/3kaaa"}}"#,
            #"{"action":"limit","subject":{"type":"account","did":"did:plc:a"},"note":"Spam, twice."}"#,
            #"{"action":"dismiss","subject":{"type":"account","did":"did:plc:a"}}"#,
            #"{"action":"lift","id":7,"reopen":true}"#,
            #"{"action":"lift","id":12,"reopen":false}"#,
        ])
    }

    @Test(arguments: [
        (MockTransport.Answer.json(["success": false, "code": "not_moderator", "error": "Not a moderator"], status: 403),
         XRPCError(status: 403, code: "not_moderator", message: "Not a moderator"), "This account isn’t a moderator."),
        (.json(["success": false, "code": "not_configured", "error": "Nowhere to keep it"], status: 503),
         XRPCError(status: 503, code: "not_configured", message: "Nowhere to keep it"), "Moderation isn’t set up on this server yet."),
        (.json(["success": false, "code": "protected", "error": "No"], status: 400),
         XRPCError(status: 400, code: "protected", message: "No"), "A moderator can’t be moderated here."),
        (.json(["success": false, "code": "not_found", "error": "No such action"], status: 404),
         XRPCError(status: 404, code: "not_found", message: "No such action"), "That was already undone."),
        (.json(["success": false, "code": "invalid", "error": "Unknown action"], status: 400),
         XRPCError(status: 400, code: "invalid", message: "Unknown action"), "That didn’t go through. Try again."),
        (.json(["authenticated": false], status: 401), XRPCError(status: 401, code: nil, message: "That didn’t go through."),
         "Sign in again to do that."),
        (.status(500), XRPCError(status: 500, code: nil, message: "That didn’t go through."), "That didn’t go through. Try again."),
        (.json(["success": false]), XRPCError(status: 200, code: nil, message: "That didn’t go through."), "That didn’t go through. Try again."),
        // A page with a good status is no answer.
        (.text("<html>"), XRPCError(status: nil, code: nil, message: "That didn’t go through."), "That didn’t go through. Try again."),
    ])
    func aRefusal(_ answer: MockTransport.Answer, _ expected: XRPCError, _ words: String) async throws {
        for post in [false, true] {
            let service = try ModerationProbeTests.service(MockTransport(answer))
            let error = await #expect(throws: XRPCError.self) {
                if post { _ = try await service.moderate(as: "did:plc:mod", .lift(id: .int(1))) } else { _ = try await service.loadQueue(as: "did:plc:mod") }
            }
            #expect(error == expected)
            #expect(Moderator.moderationFailure(error) == words)
        }
    }

    @Test func nobodyAnswered() async throws {
        let service = try ModerationProbeTests.service(MockTransport(.offline))
        let error = await #expect(throws: URLError.self) { try await service.loadQueue(as: "did:plc:mod") }
        #expect(Moderator.moderationFailure(error) == "That didn’t go through. Try again.")
        #expect(Moderator.moderationFailure(error, online: false) == "You’re offline. Try again when you’re back online.")
    }

    @Test func nowhereToAskAndNobodySignedIn() async throws {
        let net = MockTransport()
        let dark = try ModerationProbeTests.service(net, config: AppViewClientTests.config())
        #expect(!dark.isEnabled)
        let none = await #expect(throws: XRPCError.self) { try await dark.loadQueue(as: "did:plc:mod") }
        #expect(none == XRPCError(status: nil, code: "not_configured", message: "Moderation is not configured."))
        for token in [nil, ""] as [String?] {
            let out = await #expect(throws: XRPCError.self) {
                try await ModerationProbeTests.service(net, token: token).moderate(as: "did:plc:mod", .lift(id: .int(1)))
            }
            #expect(out == XRPCError(status: 401, code: nil, message: "Not signed in."))
        }
        #expect(net.requests.isEmpty)
    }
}
