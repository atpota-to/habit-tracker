// services/supporterService.js (03 §2.4.10, §2.8.14, §3.8; 24 §6.6): who
// supports the app. The signed-in person's own support, which the backend
// answers (`GET /api/stripe/status`: the union of their entitlements
// through Stripe, the App Store and Patreon), and the public supporter
// badge for a list of people, which the AppView's `trackerapp_supporters`
// view answers.
//
// Neither read throws, and each tells "not a supporter" from "don't know":
// `fetchSupportInfo` answers `ok: false` for a status it could not read,
// and `readSupporterSet` nil for a set it could not ask for, so a caller
// keeps what it knew and asks again later.
//
// What the web has and iOS does not (00 C-91, C-93; 24 §6.6): the Stripe
// checkout and billing portal (`startCheckout`, `openBillingPortal`, a
// form posted from the browser), the Patreon link and `stripeEnabled`.
// iOS sells support through the App Store; K3.8 adds its two calls here
// (`appAccountToken(token:)`, `verifyAppStore(...)`).

import Foundation
#if canImport(FoundationNetworking)
import FoundationNetworking
#endif

/// Someone's support as the backend's status answers it: whether it is
/// active, its plan (`monthly`, `yearly` or nil), the provider of the
/// entitlement changed last (`stripe`, `apple` or `patreon`), and every
/// provider active now.
///
/// Read leniently, as the web reads the object it hands on whole: see
/// `init(json:)`. As JSON it is that object.
public struct SupporterInfo: Sendable, Equatable, Codable {
    /// The web's `!!supporter?.active`.
    public var active: Bool
    public var tier: String?
    public var source: String?
    /// Providers with an active entitlement now. An older backend sends
    /// none, which reads as `[source]` when active (24 §6.6).
    public var sources: [String]

    public init(active: Bool, tier: String? = nil, source: String? = nil, sources: [String] = []) {
        self.active = active
        self.tier = tier
        self.source = source
        self.sources = sources
    }

    /// The status's `supporter` object, read as the web reads it: `active`
    /// by its truthiness; `tier` and `source` when they are text, else nil;
    /// `sources` the texts of its list, and with no list (an older backend,
    /// or `null`), `[source ?? "stripe"]` when active and `[]` when not.
    /// Nothing in it makes the reading fail.
    public init(json: JSONObject) {
        let active = jsTruthy(json["active"])
        let source = json["source"]?.stringValue
        let sources: [String]
        if let list = json["sources"]?.arrayValue {
            sources = list.compactMap(\.stringValue)
        } else {
            sources = active ? [source ?? "stripe"] : []
        }
        self.init(active: active, tier: json["tier"]?.stringValue, source: source, sources: sources)
    }

    /// The object, a nil `tier` or `source` left out.
    public var json: JSONObject {
        var out: JSONObject = ["active": .bool(active), "sources": .array(sources.map(JSONValue.string))]
        out["tier"] = tier.map(JSONValue.string)
        out["source"] = source.map(JSONValue.string)
        return out
    }

    /// Decodes the object itself, as one value, through `init(json:)`.
    public init(from decoder: any Decoder) throws {
        self.init(json: try decoder.singleValueContainer().decode(JSONObject.self))
    }

    public func encode(to encoder: any Encoder) throws {
        var container = encoder.singleValueContainer()
        try container.encode(json)
    }
}

/// `fetchSupportInfo`'s answer. `ok` is true only for a status the backend
/// answered: then `supporter` nil means "not a supporter". With `ok` false
/// (`unknown`), `supporter` nil means "don't know", and a caller keeps what
/// it knew. `stripeConfigured` is nil when unknown, so the sheet stays as it
/// was on a passing error.
public struct SupportInfo: Sendable, Equatable {
    public var ok: Bool
    public var supporter: SupporterInfo?
    public var stripeConfigured: Bool?

    public init(ok: Bool, supporter: SupporterInfo? = nil, stripeConfigured: Bool? = nil) {
        self.ok = ok
        self.supporter = supporter
        self.stripeConfigured = stripeConfigured
    }

    /// `{ ok: false, supporter: null, stripeConfigured: null }`.
    public static let unknown = SupportInfo(ok: false)
}

public struct SupporterService: Sendable {
    /// The status route (no `vercel.json` rewrite, so it keeps `/api`).
    static let statusPath = "/api/stripe/status"
    /// `SUPPORTER_TABLE`: since sql/025 a public view of `did` and
    /// `status`, one row per DID that supports the app now.
    static let supportersView = "trackerapp_supporters"

    private let config: AppConfig
    private let transport: any HTTPTransport
    private let db: AppViewClient?

    /// `db` nil is the dark AppView.
    public init(config: AppConfig, transport: any HTTPTransport, db: AppViewClient?) {
        self.config = config
        self.transport = transport
        self.db = db
    }

    /// supporterService.js#fetchSupportInfo: the signed-in person's
    /// support.
    ///
    /// `GET <backend>/api/stripe/status` with `Authorization: Bearer
    /// <token>`. `unknown`, with no request, for no backend or no token
    /// (nil or ""); `unknown` too for no answer, a status that is not 2xx
    /// (a 503 included), a body that is not JSON or is JSON but no object
    /// or list, and `success: false`. Otherwise `ok`, with the `supporter`
    /// read by `SupporterInfo(json:)` when it is truthy (one that is no
    /// object reads as an object with nothing in it) and nil when not, and
    /// `stripeConfigured` when it is `true` or `false`.
    public func fetchSupportInfo(token: String?) async -> SupportInfo {
        guard config.backendBase != nil, let token, !token.isEmpty,
              let url = config.backendEndpoint(Self.statusPath)
        else { return .unknown }
        let response: HTTPResponse
        do {
            response = try await transport.send(HTTPRequest(method: .GET, url: url, headers: ["Authorization": "Bearer \(token)"]))
        } catch {
            return .unknown
        }
        guard response.ok, let data = try? TrackerJSON.decode(response.body) else { return .unknown }
        // `!data || typeof data !== 'object' || data.success === false`: a
        // list is an object to `typeof`, with no `success` or `supporter`.
        let answer: JSONObject
        switch data {
        case .object(let object):
            if object["success"] == .bool(false) { return .unknown }
            answer = object
        case .array:
            answer = [:]
        default:
            return .unknown
        }
        let supporter = answer["supporter"]
        return SupportInfo(ok: true, supporter: jsTruthy(supporter) ? SupporterInfo(json: supporter?.objectValue ?? [:]) : nil,
                           stripeConfigured: answer["stripeConfigured"]?.boolValue)
    }

    /// supporterService.js#readSupporterSet: which of `dids` wear the
    /// supporter badge (the strict twin of `FeedService.loadSupporterSet`).
    ///
    /// The DIDs are taken once each, nil and "" left out. nil with no
    /// request for no AppView, asked before the empty list is (so `[]`
    /// with no AppView is still nil); `[]` with no request when none is
    /// left. Otherwise one read (`select=did`, `status=eq.active`,
    /// `did=in.(…)`): nil when it failed, else the `did` of each row that
    /// is text. Where the JS's `map` throws (an answer that is truthy and
    /// no list, or a `null` row), its catch makes it nil, and so does this.
    ///
    /// DIDs are ASCII by the DID syntax, so a `Set` comparing them by
    /// canonical equivalence holds what the JS `Set` holds.
    public func readSupporterSet(_ dids: [String?]) async -> Set<String>? {
        let unique = jsUniqueTexts(dids)
        guard let db else { return nil }
        guard !unique.isEmpty else { return [] }
        let response = await db.execute(PostgRESTQuery(Self.supportersView).select("did").eq("status", "active").in("did", unique))
        guard response.error == nil else { return nil }
        guard jsTruthy(response.data) else { return [] }
        guard let rows = response.data?.arrayValue, !rows.contains(.null) else { return nil }
        return Set(rows.compactMap { $0.objectValue?["did"]?.stringValue })
    }
}
