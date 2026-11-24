// services/referralService.js (03 §2.8.12, §3.8): referral counts and what
// a count is worth, the invite link, and the `?ref=` a link brought.
//
// The reward ladder came first (unit 2w), and is pure: `ReferralTier` and
// `ReferralLadder.tiers`, which 06's `Referrals` builds the invites page's
// steps from, and the three functions over them (`referralTier`,
// `nextReferralReward`, `referralPerks`). Unit 3f added `ReferralService`:
// the AppView reads, the invite link and the pending `?ref=`.
//
// Attribution is a record (`to.atpota.tracker.referral`) that the person
// who came through a link writes, and only when they accept
// (`TrackerStore.acceptReferral`, 02): nothing here writes to a repo. The
// AppView's `trackerapp_referrals` view counts them per referrer. None of
// the reads throws, as none in the JS does; each says "unknown" or "none"
// its own way (see each).

import Foundation

/// A referral rank: the count it starts at, and its name.
public struct ReferralTier: Sendable, Equatable {
    public var min: Int
    public var name: String

    public init(min: Int, name: String) {
        self.min = min
        self.name = name
    }
}

/// The next rung of the old ladder: the count it is reached at, and the
/// words for it. Nothing in the app shows one (D-23).
public struct ReferralReward: Sendable, Equatable {
    public var at: Int
    public var reward: String

    public init(at: Int, reward: String) {
        self.at = at
        self.reward = reward
    }
}

/// What a referral count is worth. The invites page shows `xp` and `tier`;
/// `premiumSchemes` and `supporter` are the old ladder's two rungs, which
/// nothing shows (D-23).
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

/// The thresholds that turn a referral count into rewards.
public enum ReferralLadder {
    /// REFERRAL_XP: the XP one confirmed referral is worth.
    public static let xpPerReferral = 100
    /// PREMIUM_SCHEMES_AT and SUPPORTER_AT: the old ladder's two rungs.
    public static let premiumSchemesAt = 3
    public static let supporterAt = 10

    /// REFERRAL_TIERS: the rank names by count, lowest first.
    public static let tiers: [ReferralTier] = [
        ReferralTier(min: 1, name: "Friend"),
        ReferralTier(min: 3, name: "Advocate"),
        ReferralTier(min: 10, name: "Ambassador"),
        ReferralTier(min: 25, name: "Champion"),
    ]

    /// referralTier: the name of the last tier the count has reached, nil
    /// below the first.
    public static func tier(_ count: Int) -> String? {
        tiers.last { count >= $0.min }?.name
    }

    /// nextReferralReward: the old ladder's next rung, nil past both.
    /// Ported for parity; the invites page must not print it.
    public static func nextReward(_ count: Int) -> ReferralReward? {
        if count < premiumSchemesAt { return ReferralReward(at: premiumSchemesAt, reward: "all premium color schemes") }
        if count < supporterAt { return ReferralReward(at: supporterAt, reward: "supporter perks, free") }
        return nil
    }

    /// referralPerks. A count below zero reads as zero.
    public static func perks(_ count: Int) -> ReferralPerks {
        let c = max(0, count)
        // The count comes from the AppView: one too large to multiply
        // stops at the largest Int, where the JS's double would carry on.
        let (xp, overflowed) = c.multipliedReportingOverflow(by: xpPerReferral)
        return ReferralPerks(count: c, xp: overflowed ? .max : xp, premiumSchemes: c >= premiumSchemesAt, supporter: c >= supporterAt,
                             tier: tier(c))
    }
}

public struct ReferralService: Sendable {
    /// `PENDING_REF_KEY`: where a `?ref=` waits until the person accepts or
    /// declines it, past the sign-in.
    public static let pendingRefKey = "tracker-pending-ref"
    /// `REFERRALS_VIEW`: one row per referrer.
    static let referralsView = "trackerapp_referrals"

    private let db: AppViewClient?
    private let kv: any KeyValueStore
    private let links: AppLinks

    /// `db` nil is the dark AppView. `webAppURL` is the origin invite links
    /// point at (`AppConfig.webAppURL`): other people open them, so they are
    /// the web app's, which hands over to this app by a universal link.
    public init(db: AppViewClient?, kv: any KeyValueStore, webAppURL: URL?) {
        self.db = db
        self.kv = kv
        self.links = AppLinks(origin: webAppURL?.absoluteString)
    }

    // MARK: The AppView's counts

    /// referralService.js#loadReferralCount: how many people `did`
    /// referred, the lenient way: 0 for none, and 0 too for no AppView, no
    /// `did` (both with no request) and a read that failed.
    /// (`Number(referrals) || 0`, cut toward zero to a whole number.)
    public func loadReferralCount(_ did: String?) async -> Int {
        guard let response = await countRead(did), response.error == nil else { return 0 }
        return jsInt(saturating: Self.figure(response.data?.objectValue?["referrals"]))
    }

    /// referralService.js#readReferralCount: the same count, telling
    /// "nobody" from "couldn't ask": nil for no AppView or no `did` (no
    /// request) and for a read that failed; 0 when the view has no row for
    /// `did` (a real "nobody yet" once the AppView answers). Never below 0.
    /// The invites page reads this one, so a failed read is hedged and
    /// never printed as 0.
    public func readReferralCount(_ did: String?) async -> Int? {
        guard let response = await countRead(did), response.error == nil else { return nil }
        return jsInt(saturating: max(0, Self.figure(response.data?.objectValue?["referrals"])))
    }

    /// referralService.js#loadReferralStats: `loadReferralCount`'s count and
    /// what it is worth. (No caller on the web.)
    public func loadReferralStats(_ did: String?) async -> ReferralPerks {
        ReferralLadder.perks(await loadReferralCount(did))
    }

    /// referralService.js#loadReferralLeaderboard: the top referrers, most
    /// first, at most `limit`, each with at least one referral: who
    /// referred, their handle (nil when the AppView has none) and how many
    /// people they brought.
    ///
    /// `[]` with no request for no AppView, and `[]` for a read that
    /// failed. A row is `{ did: referrer_did, handle: handle || null,
    /// referrals: Number(referrals) || 0 }`, kept when that figure is above
    /// 0 and then cut toward zero to a whole number. Where the JS's `map`
    /// throws (an answer that is truthy and no list, or a `null` row), its
    /// catch makes the whole answer `[]`, and so does this. A `referrer_did`
    /// that is not text is "" and a `handle` that is not text is nil, where
    /// the JS hands them on.
    public func loadReferralLeaderboard(limit: Int = 25) async -> [(did: String, handle: String?, referrals: Int)] {
        guard let db else { return [] }
        let query = PostgRESTQuery(Self.referralsView).select("referrer_did,handle,referrals").order("referrals", ascending: false)
            .limit(limit)
        let response = await db.execute(query)
        guard response.error == nil, jsTruthy(response.data) else { return [] }
        guard let rows = response.data?.arrayValue, !rows.contains(.null) else { return [] }
        return rows.compactMap { row -> (did: String, handle: String?, referrals: Int)? in
            let object = row.objectValue
            let referrals = Self.figure(object?["referrals"])
            guard referrals > 0 else { return nil }
            let handle = object?["handle"]?.stringValue
            return (did: object?["referrer_did"]?.stringValue ?? "", handle: handle?.isEmpty == false ? handle : nil,
                    referrals: jsInt(saturating: referrals))
        }
    }

    /// The one read both counts make: `referrer_did=eq.<did>`, at most one
    /// row. nil with no AppView or no `did`.
    private func countRead(_ did: String?) async -> PostgRESTResponse? {
        guard let db, let did, !did.isEmpty else { return nil }
        return await db.execute(PostgRESTQuery(Self.referralsView).select("referrals").eq("referrer_did", did).maybeSingle())
    }

    /// `Number(x) || 0`: NaN is 0.
    static func figure(_ value: JSONValue?) -> Double {
        let number = jsNumber(value)
        return number.isNaN ? 0 : number
    }

    // MARK: The invite link

    /// referralService.js#buildInviteLink: the link someone shares to
    /// bring people in, `<origin><path>?ref=<who>&<params>`
    /// (`AppLinks.buildAppLink`).
    ///
    /// `who` is the handle, else the DID (`handle || did`), without one
    /// leading `@`; neither writes no `ref`. `path` is "/" when nil or "",
    /// and gains a leading "/" when it has none. A param whose value is nil
    /// or "" is left out.
    public func buildInviteLink(handle: String?, did: String?, path: String? = nil, params: [(String, String?)] = []) -> String {
        let ref = handle.flatMap { $0.isEmpty ? nil : $0 } ?? did
        let place = path.flatMap { $0.isEmpty ? nil : $0 } ?? "/"
        return links.buildAppLink(ref: ref, path: place, params: params)
    }

    // MARK: The pending `?ref=`

    /// referralService.js#captureRefFromUrl, for an address the app was
    /// opened with: its `ref` parameter, kept under `pendingRefKey` (it must
    /// last through the sign-in) and returned; with none (or an empty one),
    /// the one kept from before, or nil.
    ///
    /// The address is read as the web reads `location.href`: the query is
    /// what lies between the first "?" and the first "#", read as form data
    /// (`URLSearchParams`), and the first `ref` in it counts. It writes
    /// nothing to a repo: the referral record is written only when the
    /// person accepts. The web also takes `ref` off the address bar; the
    /// app has none, and its router reads the address after this (00 C-96:
    /// after `CallbackQuery.stripped`, before the route).
    @discardableResult
    public func captureRef(from url: URL) -> String? {
        guard let ref = Self.refParameter(url), !ref.isEmpty else { return pendingRef() }
        kv.setString(ref, forKey: Self.pendingRefKey)
        return ref
    }

    /// referralService.js#getPendingRef: the kept `?ref=`, nil when there
    /// is none or it is "".
    public func pendingRef() -> String? {
        guard let ref = kv.string(forKey: Self.pendingRefKey), !ref.isEmpty else { return nil }
        return ref
    }

    /// referralService.js#clearPendingRef.
    public func clearPendingRef() {
        kv.setString(nil, forKey: Self.pendingRefKey)
    }

    /// `new URL(href).searchParams.get('ref')`: the first `ref` of the
    /// address's query, decoded; nil when it has none.
    ///
    /// The query is handed over with its "?", which `decodeForm` drops, so
    /// a query that itself starts with "?" (`??ref=x`) keeps it, and its
    /// first name is `?ref`, as `searchParams` reads it.
    static func refParameter(_ url: URL) -> String? {
        let text = Array(url.absoluteString.utf8)
        let hash = text.firstIndex(of: UInt8(ascii: "#")) ?? text.endIndex
        guard let mark = text[..<hash].firstIndex(of: UInt8(ascii: "?")) else { return nil }
        let pairs = FormURLEncoding.decodeForm(String(decoding: text[mark..<hash], as: UTF8.self))
        return pairs.first { JSText.utf8Equal($0.0, "ref") }?.1
    }
}
