// Services/SupporterService.swift (owner 03; docs/ios/port/03-services.md
// §2.8.14, §3.8; 24-supporters-storekit.md §5.7, §6.6;
// `src/services/supporterService.js`): the supporter's badge. The backend
// says whether you are one, whichever way you pay; this asks it, and hands it
// what the App Store sold. Paying through Stripe or Patreon stays on the web
// (C-93).

import Foundation

/// Someone's support, over every provider.
public struct SupporterInfo: Sendable, Equatable, Codable {
    public var active: Bool
    public var tier: String?
    public var source: String?
    /// Providers with an active entitlement now: "apple", "patreon", "stripe".
    public var sources: [String]
    /// When support that is over ended; nil while active.
    public var endedAt: String?

    public init(active: Bool, tier: String? = nil, source: String? = nil, sources: [String] = [], endedAt: String? = nil) {
        self.active = active
        self.tier = tier
        self.source = source
        self.sources = sources
        self.endedAt = endedAt
    }

    private enum CodingKeys: String, CodingKey { case active, tier, source, sources, endedAt }

    /// Lenient: an older backend sends no `sources`, which reads as its one
    /// `source` while active.
    public init(from decoder: any Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        active = try c.decodeIfPresent(Bool.self, forKey: .active) ?? false
        tier = try c.decodeIfPresent(String.self, forKey: .tier)
        source = try c.decodeIfPresent(String.self, forKey: .source)
        endedAt = try c.decodeIfPresent(String.self, forKey: .endedAt)
        if let s = try c.decodeIfPresent([String].self, forKey: .sources) {
            sources = s
        } else {
            sources = active ? [source ?? "stripe"] : []
        }
    }
}

/// `fetchSupportInfo`'s answer. With `ok` false nothing is known, so a caller
/// keeps what it knew; with it true, no `supporter` means not one.
public struct SupportInfo: Sendable, Equatable {
    public var ok: Bool
    public var supporter: SupporterInfo?
    /// nil: the backend didn't say.
    public var stripeConfigured: Bool?
    /// Every way this account's support is paid for that isn't over, badge or
    /// not; nil when the backend didn't say.
    public var billing: [SupportBill]?
    /// What the app allows without supporting it (D-43), the same for everyone;
    /// nil for no limits.
    public var limits: FreeLimits?

    public init(ok: Bool, supporter: SupporterInfo? = nil, stripeConfigured: Bool? = nil, billing: [SupportBill]? = nil,
                limits: FreeLimits? = nil) {
        self.ok = ok
        self.supporter = supporter
        self.stripeConfigured = stripeConfigured
        self.billing = billing
        self.limits = limits
    }

    static let unknown = SupportInfo(ok: false)
}

/// What the backend made of an App Store purchase.
public enum SupportVerifyAnswer: Sendable, Equatable {
    /// Taken: the support this account has now.
    case supporter(SupporterInfo?)
    /// The subscription belongs to another account.
    case otherAccount
    /// It belongs to no account: the one it was bought for deleted its data.
    /// Restore alone claims it (docs/design/account-deletion.md §9.6).
    case unclaimed(SupporterInfo?)
    /// It never will be taken: `invalid`, `not_ours`, `family_shared`,
    /// `not_purchased` or `no_transaction`.
    case rejected(String)
    /// Nothing was decided (offline, a lapsed session, the server down): try
    /// later, and leave the transaction unfinished.
    case unavailable
}

public struct SupporterService: Sendable {
    private let config: AppConfig
    private let transport: any HTTPTransport
    private let db: AppViewClient?

    public init(config: AppConfig, transport: any HTTPTransport, db: AppViewClient?) {
        self.config = config
        self.transport = transport
        self.db = db
    }

    /// Whether the signed-in account supports the app.
    public func fetchSupportInfo(token: String?) async -> SupportInfo {
        guard let request = request("/api/stripe/status", method: .GET, token: token),
              let response = try? await transport.send(request), response.ok,
              let data = (try? response.json())?.objectValue, data["success"] != .bool(false) else { return .unknown }
        var supporter: SupporterInfo?
        if let sent = data["supporter"], jsTruthy(sent) {
            guard let info = Self.info(sent) else { return .unknown }
            supporter = info
        }
        return SupportInfo(ok: true, supporter: supporter, stripeConfigured: data["stripeConfigured"]?.boolValue,
                           billing: SupportBill.list(json: data["billing"]), limits: FreeLimits(json: data["limits"]))
    }

    /// Which of `dids` support the app now, from the public list; nil when it
    /// couldn't be asked, so a caller can tell "not one" from "don't know".
    /// `FeedService.loadSupporterSet` is the lenient twin the cards use.
    public func readSupporterSet(_ dids: [String?]) async -> Set<String>? {
        guard let db else { return nil }
        let unique = SocialRows.unique(dids)
        if unique.isEmpty { return [] }
        let answer = await db.execute(Self.supporters(among: unique))
        return answer.error == nil ? Set(answer.rows.compactMap { SocialRows.text($0, "did") }) : nil
    }

    /// The view's current supporters among `dids` (sql/027: DID and status alone).
    static func supporters(among dids: [String]) -> PostgRESTQuery {
        PostgRESTQuery("trackerapp_supporters").select("did").eq("status", "active").in("did", dids)
    }

    // MARK: The App Store

    /// The token that ties a purchase to this account, for
    /// `Product.purchase(options: [.appAccountToken(…)])`: a lower-case UUID
    /// the backend makes once per account and keeps. Throws an `XRPCError`
    /// with the status for any answer but a 200, and without one when there is
    /// no backend, nobody is signed in or the answer names no token.
    public func appAccountToken(token: String?) async throws -> String {
        guard let request = request("/api/appstore/account-token", method: .POST, token: token) else {
            throw config.backendURL == nil
                ? XRPCError(status: nil, code: "not_configured", message: "No backend configured")
                : XRPCError.notAuthenticated
        }
        let response = try await transport.send(request)
        let data = (try? response.json())?.objectValue
        guard response.status == 200 else {
            throw XRPCError(status: response.status, code: SocialRows.text(data, "code"),
                            message: "No account token (\(response.status))")
        }
        guard let issued = data?["appAccountToken"]?.stringValue, !issued.isEmpty else {
            throw XRPCError(status: nil, code: nil, message: "No account token (200)")
        }
        return issued.lowercased()
    }

    /// Hands the backend a subscription the App Store sold or still holds, so
    /// the badge shows at once. Both are StoreKit's `jwsRepresentation`.
    /// `claim`: Restore was pressed, so one that belongs to no account becomes
    /// this one's.
    public func verifyAppStore(token: String?, signedTransaction: String, signedRenewalInfo: String?,
                               claim: Bool = false) async -> SupportVerifyAnswer {
        var body = [OrderedJSON.Member("signedTransaction", .string(signedTransaction))]
        if let signedRenewalInfo { body.append(.init("signedRenewalInfo", .string(signedRenewalInfo))) }
        if claim { body.append(.init("claim", .bool(true))) }
        guard let request = request("/api/appstore/verify", method: .POST, token: token, body: .object(body)),
              let response = try? await transport.send(request),
              let data = (try? response.json())?.objectValue else { return .unavailable }
        let code = data["code"]?.stringValue.flatMap { $0.isEmpty ? nil : $0 }
        // In the endpoint's own words, or it hasn't been asked: a purchase it
        // never saw is kept to hand over again.
        switch response.status {
        case 200 where data["success"] == .bool(true):
            let supporter = data["supporter"].flatMap(Self.info)
            return data["unclaimed"] == .bool(true) ? .unclaimed(supporter) : .supporter(supporter)
        case 409 where code == "other_account":
            return .otherAccount
        case 400, 422:
            return code.map(SupportVerifyAnswer.rejected) ?? .unavailable
        default:
            return .unavailable
        }
    }

    // MARK: Pieces

    /// nil without a backend or somebody signed in: there is nobody to ask.
    private func request(_ path: String, method: HTTPMethod, token: String?, body: OrderedJSON? = nil) -> HTTPRequest? {
        guard let backend = config.backendURL, let token, !token.isEmpty,
              let url = URL(string: backend.absoluteString + path) else { return nil }
        var headers = ["Authorization": "Bearer \(token)"]
        if body != nil { headers["Content-Type"] = "application/json" }
        return HTTPRequest(method: method, url: url, headers: headers, body: body.map { Data($0.stringify().utf8) })
    }

    private static func info(_ json: JSONValue) -> SupporterInfo? {
        guard json.objectValue != nil, let data = try? TrackerJSON.encode(json) else { return nil }
        return try? TrackerJSON.decoder.decode(SupporterInfo.self, from: data)
    }
}
