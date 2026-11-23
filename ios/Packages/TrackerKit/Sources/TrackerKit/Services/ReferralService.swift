// services/referralService.js (03 §2.8.12, §3.8): referral counts and what
// a count is worth.
//
// For now this file holds only the reward ladder, which is pure:
// `ReferralTier` and `ReferralLadder.tiers`, which 06's `Referrals` builds
// the invites page's steps from, and the three functions over them, which
// it and its vectors call (`referralTier`, `referralPerks`) (unit 2w). K3.2
// adds the rest: `ReferralService`, with the AppView reads, the invite link
// and the pending `?ref=`.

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
