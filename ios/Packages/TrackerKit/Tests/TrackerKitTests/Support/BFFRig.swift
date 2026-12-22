// A `BFFClient` over a scripted backend, with the device's storage in hand
// (docs/ios/port/03-services.md §5.2; 00-conventions.md §4.6). A helper, not a
// suite.
//
//     let rig = BFFRig(.json(BFFRig.session("did:plc:x")), tokens: ["did:plc:x": "abc"], active: "did:plc:x")
//     let result = await rig.client.initialize()

import Foundation
import Synchronization
import Testing
@testable import TrackerKit

struct BFFRig {
    static let backend = "https://bff.test"
    /// 2026-10-18T19:20:00Z.
    static let now = JSEpoch.date(ms: 1792351200000)
    static let nowMs = 1792351200000.0
    static let callback = AppConfig.defaultOAuthCallback

    /// What the device says about its network, and what time it is.
    final class Device: StoreClock {
        private let state: Mutex<(offline: Bool, now: Date)>

        init(offline: Bool, now: Date) {
            state = Mutex((offline, now))
        }

        var offline: Bool {
            get { state.withLock { $0.offline } }
            set { state.withLock { $0.offline = newValue } }
        }

        func now() -> Date { state.withLock { $0.now } }
        func pass(_ seconds: TimeInterval) { state.withLock { $0.now += seconds } }
        var cal: JSCalendar { JSCalendar(timeZone: TimeZone(identifier: "Europe/London")!) }
        var locale: Locale { Locale(identifier: "en_GB") }
    }

    let net: MockTransport
    let tokens: InMemorySessionTokenStore
    let kv: MemoryKeyValueStore
    let device: Device
    let client: BFFClient

    init(_ answers: MockTransport.Answer..., tokens held: [String: String] = [:], active: String? = nil, offline: Bool = false,
         backend: String? = BFFRig.backend, callback: URL = BFFRig.callback, kv: MemoryKeyValueStore = MemoryKeyValueStore(),
         handler: (@Sendable (HTTPRequest) async throws -> HTTPResponse)? = nil) {
        net = handler.map { MockTransport(handler: $0) } ?? MockTransport()
        for answer in answers { net.enqueue(answer) }
        tokens = InMemorySessionTokenStore(tokens: held, active: active)
        self.kv = kv
        let device = Device(offline: offline, now: BFFRig.now)
        self.device = device
        client = BFFClient(config: Self.config(backend: backend, callback: callback), transport: net, tokens: tokens, kv: kv,
                           isKnownOffline: { device.offline }, clock: device)
    }

    static func config(backend: String? = BFFRig.backend, callback: URL = BFFRig.callback) -> AppConfig {
        AppConfig(backendURL: backend.flatMap { URL(string: $0) }, supabaseURL: nil, supabaseAnonKey: nil,
                  webAppURL: URL(string: "https://app.test"), oauthCallbackURL: callback)
    }

    /// Signed in as `did` on a confirmed session, with nothing of that check
    /// left in `net`'s script (its request is `net.requests[0]`).
    static func signedIn(_ did: String = "did:plc:x", token: String = "tok", grants: JSONValue? = nil,
                         others: [String: String] = [:], missing: Bool = false, callback: URL = BFFRig.callback,
                         kv: MemoryKeyValueStore = MemoryKeyValueStore()) async -> BFFRig {
        let rig = BFFRig(.json(session(did, grants: grants, missing: missing)), tokens: others.merging([did: token]) { $1 },
                         active: did, callback: callback, kv: kv)
        let result = await rig.client.initialize()
        #expect(result.authenticated && result.offline == false)
        return rig
    }

    /// GET /oauth/session's answer for someone signed in.
    static func session(_ did: String, handle: String? = nil, grants: JSONValue? = nil, missing: Bool = false) -> JSONValue {
        var user: JSONObject = ["did": .string(did)]
        if let handle { user["handle"] = .string(handle) }
        var body: JSONObject = ["success": true, "authenticated": true, "oauthSessionMissing": .bool(missing), "user": .object(user)]
        if let grants { body["grants"] = grants }
        return .object(body)
    }

    /// The base grant as `/oauth/session` gives it (`describeGrant` of the
    /// sign-in's own scope, `backend/lib/scopes.js`).
    static let base: JSONValue = grant()

    static func grant(_ more: [String] = []) -> JSONValue {
        let own = ["block", "challenge", "challengeParticipant", "checkin", "checkins", "comment", "dashboard", "dashboard.widget",
                   "dataset", "entry", "folder", "follow", "game", "like", "list", "number", "preferences", "profile", "progress",
                   "project", "referral", "time", "timer"]
        let words = ["atproto"] + own.map { "repo:to.atpota.tracker.\($0)" }
            + ["blob:image/*", "repo:app.bsky.feed.post?action=create&action=update"] + more.map { "repo:\($0)" }
        return ["scope": .string(words.joined(separator: " ")), "generic": false, "anyCollection": false,
                "collections": .array((["app.bsky.feed.post"] + more).sorted().map(JSONValue.string)),
                "missingAppCollections": [], "images": true]
    }

    var kvKeys: [String] { kv.keys }

    /// A stored value as JSON; nil when there is none.
    func saved(_ key: String) -> JSONValue? {
        kv.string(forKey: key).flatMap { try? TrackerJSON.decode(Data($0.utf8)) }
    }

    /// The saved accounts, newest first.
    var list: [AccountEntry] { AccountList.readAccounts(kv) }

    func entry(_ did: String) -> AccountEntry? { list.first { $0.did == did } }

    func setAccounts(_ entries: [AccountEntry]) {
        AccountList.writeAccounts(kv, entries)
    }

    /// What `statusUpdates` has carried since it was last read. Signs out to
    /// know where to stop (its own update ends the list), so it comes last.
    /// Every update before it had a session.
    func yields() async -> [AuthStatus] {
        net.enqueue(.status(200))
        await client.signOut()
        var out: [AuthStatus] = []
        for await status in client.statusUpdates {
            guard status.session != nil else { break }
            out.append(status)
        }
        return out
    }

    /// The error a call throws; nil (and a failure) when it doesn't throw an `XRPCError`.
    func refusal(_ call: () async throws -> Void, sourceLocation: SourceLocation = #_sourceLocation) async -> XRPCError? {
        do {
            try await call()
        } catch let error as XRPCError {
            return error
        } catch {
            Issue.record("threw \(error), not an XRPCError", sourceLocation: sourceLocation)
            return nil
        }
        Issue.record("didn't throw", sourceLocation: sourceLocation)
        return nil
    }
}

extension BFFClient {
    /// Two calls at the same moment: each runs up to its first wait before
    /// anything else reaches the client.
    func twice<T: Sendable>(_ call: @escaping @Sendable (isolated BFFClient) async -> T) -> (Task<T, Never>, Task<T, Never>) {
        (Task.immediate { await call(self) }, Task.immediate { await call(self) })
    }
}

extension HTTPRequest {
    var bearer: String? {
        headers["Authorization"].flatMap { $0.hasPrefix("Bearer ") ? String($0.dropFirst(7)) : nil }
    }

    /// The path under the backend.
    var path: String { url.path() }

    var bodyText: String? { body.map { String(decoding: $0, as: UTF8.self) } }

    var bodyJSON: JSONValue? { body.flatMap { try? TrackerJSON.decode($0) } }
}
