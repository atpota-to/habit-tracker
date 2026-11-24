import Foundation
import Synchronization
import Testing
@testable import TrackerKit
#if canImport(FoundationNetworking)
import FoundationNetworking
#endif

// `js-services-social.json` (ios/Tools/trackerkit-data/services-social.mjs)
// and what replaying one of its rows takes: bskyService.js,
// friendsService.js and levelingService.js run against a `fetch` that
// answered from each row's script. BskyFriendsServiceTests and
// SocialServicesTests read it. Helpers, not suites.

/// What a social read's `onError` heard, in order (03 §2.8's `onError:`).
final class HeardErrors: Sendable {
    private let heard = Mutex<[any Error]>([])

    /// Keeps each error it is handed.
    var handler: ReadErrorHandler {
        { [self] error in heard.withLock { $0.append(error) } }
    }

    var errors: [any Error] {
        heard.withLock { $0 }
    }
}

struct JSServicesSocialFixture: Decodable {
    var appView: String
    var supabaseURL: String
    var anonKey: String
    var search: [SearchRow]
    var profiles: [ProfilesRow]
    var follows: [FollowsRow]
    var trackerNames: [NamesRow]
    var level: [LevelRow]
    var levels: [LevelsRow]
    var leaderboard: [LeaderboardRow]

    /// The committed file, or the one in the folder
    /// `TRACKERKIT_SERVICES_SOCIAL_FIXTURES` names (a larger run of the
    /// same exporter).
    static func load() throws -> JSServicesSocialFixture {
        if let folder = ProcessInfo.processInfo.environment["TRACKERKIT_SERVICES_SOCIAL_FIXTURES"], !folder.isEmpty {
            let url = URL(fileURLWithPath: folder).appendingPathComponent("js-services-social.json")
            return try JSONDecoder().decode(Self.self, from: Data(contentsOf: url))
        }
        return try JSCoreFixture.load("js-services-social")
    }

    // MARK: Rows

    /// What fetch answered one request: a status and a body, or a thrown
    /// fetch (no answer).
    struct Answer: Decodable {
        var status: Int?
        var body: String?
        var thrown: Bool?

        enum CodingKeys: String, CodingKey { case status, body, thrown = "throws" }
    }

    /// What an `onError` heard.
    struct Heard: Decodable {
        var kind: String
        var message: String?
        var code: String?
    }

    struct Actor: Decodable { var did: String; var handle: String; var displayName: String; var avatar: String }
    struct Profile: Decodable { var did: String; var handle: String?; var displayName: String; var avatar: String; var description: String }
    struct TrackerName: Decodable { var name: String; var createdAt: String? }
    struct Level: Decodable { var did: String?; var handle: String?; var xp: Double; var equippedBadge: String }

    /// A `[key, value]` pair of a JS `Map`, as the exporter writes one.
    struct Pair<Value: Decodable>: Decodable {
        var key: String
        var value: Value

        init(from decoder: any Decoder) throws {
            var pair = try decoder.unkeyedContainer()
            key = try pair.decode(String.self)
            value = try pair.decode(Value.self)
        }
    }

    struct SearchRow: Decodable {
        var query: String?
        var limit: Int?
        var override: String?
        var answers: [Answer]
        var requests: [String]
        var result: [Actor]
        var errors: [Heard]
    }

    struct ProfilesRow: Decodable {
        var dids: [String?]
        var override: String?
        var answers: [Answer]
        var requests: [String]
        var result: [Pair<Profile>]
    }

    struct FollowsRow: Decodable {
        var did: String?
        var max: Int?
        var override: String?
        var answers: [Answer]
        var requests: [String]
        var result: Follows

        struct Follows: Decodable { var follows: [Actor]; var answered: Bool }
    }

    struct NamesRow: Decodable {
        var dids: [String]
        var dark: Bool?
        var answers: [Answer]
        var requests: [String]
        var result: Names

        struct Names: Decodable { var byDid: [Pair<[TrackerName]>]; var answered: Bool }
    }

    struct LevelRow: Decodable {
        var did: String?
        var dark: Bool?
        var answers: [Answer]
        var requests: [String]
        var result: Level?
        var errors: [Heard]
    }

    struct LevelsRow: Decodable {
        var dids: [String?]
        var dark: Bool?
        var answers: [Answer]
        var requests: [String]
        var result: [Pair<Level>]
    }

    struct LeaderboardRow: Decodable {
        var limit: Int?
        var dark: Bool?
        var answers: [Answer]
        var requests: [String]
        var result: [Level]
        var errors: [Heard]
    }

    // MARK: Replaying a row

    /// The error a thrown fetch stands for.
    static let noAnswer = URLError(.notConnectedToInternet)

    /// A transport that answers `answers` in turn.
    static func transport(_ answers: [Answer]) -> MockTransport {
        let transport = MockTransport()
        for answer in answers {
            if answer.thrown == true {
                transport.enqueue(throwing: noAnswer)
            } else {
                transport.enqueue(HTTPResponse(status: answer.status ?? 0, body: Data((answer.body ?? "").utf8)))
            }
        }
        return transport
    }

    /// The public AppView, with `override` held where appViewService.js
    /// reads it.
    static func publicAppView(_ transport: MockTransport, override: String? = nil) -> PublicAppView {
        let kv = MemoryKeyValueStore()
        kv.setString(override, forKey: HostSettings.appViewKey)
        return PublicAppView(hosts: HostSettings(kv: kv), transport: transport)
    }

    /// The AppView client the rows were run against, nil for a dark row.
    /// A retry's wait returns at once.
    func appView(_ transport: MockTransport, dark: Bool? = nil) -> AppViewClient? {
        guard dark != true else { return nil }
        let config = AppConfig(backendURL: nil, supabaseURL: URL(string: supabaseURL), supabaseAnonKey: anonKey, webAppURL: nil)
        return AppViewClient(config: config, transport: transport, sleep: { _ in })
    }

    /// Whether the requests were the row's, in order, every one a GET, and
    /// every scripted answer taken.
    static func sameRequests(_ transport: MockTransport, _ want: [String]) -> Bool {
        let got = transport.requests
        return got.map(\.url.absoluteString) == want && got.allSatisfy { $0.method == .GET } && transport.unused == 0
    }

    /// Whether `error` is what the JS heard: `HTTPStatusError` worded
    /// "HTTP <status>", the thrown fetch's own error, `JSONSyntaxError`,
    /// `URLError(.badServerResponse)` for a TypeError, or the
    /// `PostgRESTError` with its code and message.
    static func matches(_ error: any Error, _ heard: Heard) -> Bool {
        switch heard.kind {
        case "http":
            guard let error = error as? HTTPStatusError, let message = heard.message else { return false }
            return JSText.utf8Equal(error.message, message) && error.status.map { "HTTP \($0)" } == message
        case "fetch":
            return (error as? URLError)?.code == noAnswer.code
        case "syntax":
            return error is JSONSyntaxError
        case "type":
            return (error as? URLError)?.code == .badServerResponse
        case "postgrest":
            guard let error = error as? PostgRESTError else { return false }
            return JSText.utf8Equal(error.code, heard.code ?? "") && JSText.utf8Equal(error.message, heard.message ?? "")
        default:
            return false
        }
    }

    /// Every error heard, as the JS heard them.
    static func sameErrors(_ got: [any Error], _ want: [Heard]) -> Bool {
        got.count == want.count && zip(got, want).allSatisfy { matches($0, $1) }
    }

    /// Texts compared by their code units, as JS compares them.
    static func units(_ texts: [String?]) -> [[UInt8]?] {
        texts.map { $0.map { Array($0.utf8) } }
    }

    /// A level as the JS wrote it, read as the port reads one: a `did` the
    /// JS left undefined is "", and the XP cut toward zero to a whole
    /// number.
    static func level(_ js: Level) -> UserLevel {
        UserLevel(did: js.did ?? "", handle: js.handle, xp: jsInt(saturating: js.xp), equippedBadge: js.equippedBadge)
    }

    /// A level's texts, for comparing by code unit.
    static func texts(_ level: UserLevel?) -> [[UInt8]?] {
        guard let level else { return [] }
        return units([level.did, level.handle, level.equippedBadge])
    }
}
