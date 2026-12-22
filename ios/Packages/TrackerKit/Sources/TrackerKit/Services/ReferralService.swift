// Services/ReferralService.swift (owner 03; docs/ios/port/03-services.md
// §2.8.12, §3.8; `src/services/referralService.js`): who invited whom. An
// invite link carries its sender's handle as `?ref=`; the app keeps it on the
// device until someone signs in and accepts it (02's `acceptReferral` writes
// the record), and the AppView's `trackerapp_referrals` view counts them.

import Foundation

public struct ReferralTier: Sendable, Equatable {
    public var min: Int
    public var name: String

    public init(min: Int, name: String) {
        self.min = min
        self.name = name
    }
}

public struct ReferralReward: Sendable, Equatable {
    /// How many referrals earn it.
    public var at: Int
    public var reward: String

    public init(at: Int, reward: String) {
        self.at = at
        self.reward = reward
    }
}

/// What a number of referrals comes to. The invites page shows `xp` and
/// `tier`; the two flags are rungs of an older ladder that nothing offers
/// (D-23), and no screen may promise them.
public struct ReferralPerks: Sendable, Equatable {
    public var count: Int
    public var xp: Int
    public var premiumSchemes: Bool
    public var supporter: Bool
    public var tier: String?

    public init(count: Int, xp: Int, premiumSchemes: Bool, supporter: Bool, tier: String?) {
        self.count = count
        self.xp = xp
        self.premiumSchemes = premiumSchemes
        self.supporter = supporter
        self.tier = tier
    }
}

public enum ReferralLadder {
    public static let xpPerReferral = 100
    public static let premiumSchemesAt = 3
    public static let supporterAt = 10
    /// `REFERRAL_TIERS`, fewest first.
    public static let tiers = [
        ReferralTier(min: 1, name: "Friend"),
        ReferralTier(min: 3, name: "Advocate"),
        ReferralTier(min: 10, name: "Ambassador"),
        ReferralTier(min: 25, name: "Champion"),
    ]

    /// `referralTier`: the highest tier reached, or nil.
    public static func tier(_ count: Int) -> String? {
        tiers.last { count >= $0.min }?.name
    }

    /// `nextReferralReward`: the older ladder's next rung. Its words promise
    /// what isn't there, so nothing shows them (D-23).
    public static func nextReward(_ count: Int) -> ReferralReward? {
        if count < premiumSchemesAt { return ReferralReward(at: premiumSchemesAt, reward: "all premium color schemes") }
        if count < supporterAt { return ReferralReward(at: supporterAt, reward: "supporter perks, free") }
        return nil
    }

    /// `referralPerks`.
    public static func perks(_ count: Int) -> ReferralPerks {
        let c = max(0, count)
        return ReferralPerks(count: c, xp: c * xpPerReferral, premiumSchemes: c >= premiumSchemesAt,
                             supporter: c >= supporterAt, tier: tier(c))
    }
}

public struct ReferralService: Sendable {
    /// The web's localStorage key.
    public static let pendingRefKey = "tracker-pending-ref"
    private static let view = "trackerapp_referrals"

    private let db: AppViewClient?
    private let kv: any KeyValueStore
    private let links: AppLinks

    /// `webAppURL`: where an invite link points (`AppConfig.webAppURL`).
    public init(db: AppViewClient?, kv: any KeyValueStore, webAppURL: URL?) {
        self.db = db
        self.kv = kv
        links = AppLinks(origin: webAppURL?.absoluteString)
    }

    // MARK: Counts

    /// How many someone has referred; 0 for none, and when it couldn't be read.
    public func loadReferralCount(_ did: String?) async -> Int {
        await readCount(did) ?? 0
    }

    /// The same count, telling nobody (0) from couldn't ask (nil).
    public func readReferralCount(_ did: String?) async -> Int? {
        await readCount(did).map { max(0, $0) }
    }

    private func readCount(_ did: String?) async -> Int? {
        guard let db, let did, !did.isEmpty else { return nil }
        let answer = await db.execute(
            PostgRESTQuery(Self.view).select("referrals").eq("referrer_did", did).maybeSingle())
        return answer.error == nil ? SocialRows.whole(answer.data?.objectValue?["referrals"]) : nil
    }

    public func loadReferralStats(_ did: String?) async -> ReferralPerks {
        ReferralLadder.perks(await loadReferralCount(did))
    }

    /// Who has referred the most, first to last; empty when it couldn't be read.
    public func loadReferralLeaderboard(limit: Int = 25) async -> [(did: String, handle: String?, referrals: Int)] {
        guard let db else { return [] }
        let answer = await db.execute(
            PostgRESTQuery(Self.view).select("referrer_did,handle,referrals").order("referrals", ascending: false).limit(limit))
        guard answer.error == nil else { return [] }
        return answer.rows.compactMap { row in
            let referrals = SocialRows.whole(row["referrals"])
            guard referrals > 0, let did = SocialRows.text(row, "referrer_did") else { return nil }
            return (did, SocialRows.text(row, "handle"), referrals)
        }
    }

    // MARK: Links

    /// The link to share: the app's `path` (the front page when nil) carrying
    /// who invited, by handle, else by DID.
    public func buildInviteLink(handle: String?, did: String?, path: String? = nil,
                                params: [(String, String?)] = []) -> String {
        let named = handle.flatMap { $0.isEmpty ? nil : $0 }
        let to = path.flatMap { $0.isEmpty ? nil : $0 }
        return links.buildAppLink(ref: named ?? did, path: to ?? "/", params: params)
    }

    /// `captureRefFromUrl`: keeps the `ref` of a link that opened the app, and
    /// gives the one now pending (this link's, else an earlier one's). It
    /// writes nothing to the repo. A sign-in's own parameters are taken off the
    /// link before it is read (C-96).
    public func captureRef(from url: URL) -> String? {
        let query = URLComponents(url: CallbackQuery.stripped(url), resolvingAgainstBaseURL: false)?.percentEncodedQuery
        let pairs = FormURLEncoding.decodeForm(query ?? "")
        guard let ref = pairs.first(where: { JSText.utf8Equal($0.0, "ref") })?.1, !ref.isEmpty else { return pendingRef() }
        kv.setString(ref, forKey: Self.pendingRefKey)
        return ref
    }

    /// `getPendingRef`: the invite waiting to be answered.
    public func pendingRef() -> String? {
        kv.string(forKey: Self.pendingRefKey).flatMap { $0.isEmpty ? nil : $0 }
    }

    public func clearPendingRef() {
        kv.setString(nil, forKey: Self.pendingRefKey)
    }
}
