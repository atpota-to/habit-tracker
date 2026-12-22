// Invites and referrals (docs/ios/port/06-utils-social.md §2.14, §3.9; vectors
// §5.19; `src/utils/referrals.js`): the invites page's ladder, the "joined
// through your link" reading, and what the invite prompt says once answered.
//
// THE LADDER PROMISES ONLY WHAT EXISTS (D-23): the XP each person earns you,
// the three referral badges and the referral rank. `ReferralLadder` still names
// two older rungs, premium colour schemes at 3 and supporter perks at 10; no
// scheme changes anything you can see and no perk exists, so nothing here reads
// them (`omittedRewards` says why) and nothing calls `nextReward`, whose words
// promise them.
//
// A COUNT NOT KNOWN IS NEVER 0 (architecture rule 9): with the AppView dark,
// loading, offline or failed no figure prints, no step reads as reached and
// there is no next step, which would claim a count nobody has read.
//
// `InviteAnswer` has a case named `none`: on an optional, `case .none` means
// nil, so unwrap before switching.

import Foundation

/// A badge a step of the ladder earns.
public struct ReferralBadge: Sendable, Hashable {
    public var id: String
    public var name: String

    public init(id: String, name: String) {
        self.id = id
        self.name = name
    }
}

/// One step of the ladder: what a number of people earns.
public struct ReferralStep: Sendable, Hashable, Identifiable {
    /// How many people it takes.
    public var at: Int
    public var badge: ReferralBadge?
    /// The rank reached.
    public var tier: String?
    /// "3 people".
    public var people: String
    /// "Evangelist badge · Advocate rank".
    public var words: String
    public var reached: Bool
    /// The highest step reached: where you are.
    public var current: Bool

    public var id: Int { at }

    public init(at: Int, badge: ReferralBadge? = nil, tier: String? = nil, people: String = "", words: String = "",
                reached: Bool = false, current: Bool = false) {
        self.at = at
        self.badge = badge
        self.tier = tier
        self.people = people
        self.words = words
        self.reached = reached
        self.current = current
    }
}

/// The next step still to reach.
public struct NextStep: Sendable, Hashable {
    public var step: ReferralStep
    /// How many more people.
    public var left: Int
    /// "2 more for the Evangelist badge".
    public var words: String

    public init(step: ReferralStep, left: Int, words: String) {
        self.step = step
        self.left = left
        self.words = words
    }
}

/// The "joined through your link" reading. When it isn't `known` there is no
/// figure and `line` says why; the section's heading says the rest.
public struct ReferralCount: Sendable, Hashable {
    public var known: Bool
    public var figure: String
    /// "person" or "people".
    public var noun: String
    public var line: String

    public init(known: Bool = false, figure: String = "", noun: String = "", line: String = "") {
        self.known = known
        self.figure = figure
        self.noun = noun
        self.line = line
    }
}

/// The bar toward the next step.
public struct InvitesProgress: Sendable, Hashable {
    public var value: Int
    public var max: Int
    /// "3 of 10".
    public var words: String

    public init(value: Int, max: Int, words: String) {
        self.value = value
        self.max = max
        self.words = words
    }
}

/// Everything the invites page prints about the ladder and the count.
public struct InvitesModel: Sendable, Hashable {
    public var count: Int
    public var known: Bool
    public var reading: ReferralCount
    public var xp: Int
    public var xpEach: Int
    public var xpWords: String
    /// The rank, while the count is known.
    public var tier: String?
    public var steps: [ReferralStep]
    public var next: NextStep?
    public var progress: InvitesProgress?
}

/// How the invite prompt was answered: `self`, your own link, and `failed`, a
/// yes that couldn't be saved, which keeps the question.
public enum InviteAnswer: String, Sendable { case yes, no, none, `self`, failed }

public enum Referrals {
    /// The badges a referral count earns, in the catalogue's order.
    public static let badgeIds = ["recruiter", "evangelist", "ambassador"]

    /// The older ladder's rungs the invites page leaves out, and why.
    public static let omittedRewards: [(id: String, at: Int, why: String)] = [
        ("premiumSchemes", 3, "Colour schemes change nothing visible: the app has System, Light and Dark only."),
        ("supporter", 10, "There are no supporter perks yet."),
    ]

    /// Beside the prompt: a yes is a public record naming the inviter.
    public static let invitePublic = "Saying yes writes a public record that names who invited you."
    /// The invites page's one privacy sentence.
    public static let invitesPublic = "Who joined through your link is public: each yes is a record that names you."

    /// `max(0, floor(count || 0))`; past what a double counts exactly it stops,
    /// so its XP still fits.
    private static func whole(_ count: Double?) -> Int {
        guard let count, count > 0 else { return 0 }
        return Int(min(count, 9_007_199_254_740_991).rounded(.down))
    }

    // MARK: The ladder

    /// The lowest count a badge is earned at, probing 0 to `limit` with
    /// nothing but referrals; nil when it never is.
    public static func badgeThreshold(_ badge: Badge?, limit: Int = 1000) -> Int? {
        guard let badge, limit >= 0 else { return nil }
        return (0 ... limit).first { badge.test(LevelStats(referrals: $0)) }
    }

    /// The ladder, one step per count where something is earned, lowest first.
    /// A badge and a rank at the same count share a step.
    public static func referralSteps(badges: [Badge] = Leveling.badges, tiers: [ReferralTier] = ReferralLadder.tiers) -> [ReferralStep] {
        var byAt: [Int: ReferralStep] = [:]
        for id in badgeIds {
            guard let at = badgeThreshold(badges.first { $0.id == id }), at >= 1 else { continue }
            byAt[at, default: ReferralStep(at: at)].badge = ReferralBadge(id: id, name: YouSettings.badgeLook(id).name)
        }
        for tier in tiers where tier.min >= 1 && !tier.name.isEmpty {
            byAt[tier.min, default: ReferralStep(at: tier.min)].tier = tier.name
        }
        return byAt.values.sorted { $0.at < $1.at }
    }

    /// What one step earns: "Recruiter badge · Friend rank", or "Ambassador
    /// badge and rank" when the two share a name.
    public static func stepWords(_ s: ReferralStep?) -> String {
        guard let s else { return "" }
        if let badge = s.badge, let tier = s.tier, badge.name == tier { return "\(tier) badge and rank" }
        return [s.badge.map { "\($0.name) badge" }, s.tier.map { "\($0) rank" }].compactMap(\.self).joined(separator: " · ")
    }

    /// "1 person", "3 people": who a step needs.
    public static func peopleWords(_ n: Int) -> String { n == 1 ? "1 person" : "\(n) people" }

    /// The next step still to reach, naming its badge first ("2 more for the
    /// Evangelist badge"); nil once every step is reached.
    public static func nextStep(_ count: Double?, steps: [ReferralStep]) -> NextStep? {
        let c = whole(count)
        guard let step = steps.first(where: { $0.at > c }) else { return nil }
        let left = step.at - c
        let what = step.badge.map { "the \($0.name) badge" } ?? "the \(step.tier ?? "") rank"
        let more = c > 0 ? "\(left) more" : left == 1 ? "One person" : "\(left) people"
        return NextStep(step: step, left: left, words: "\(more) for \(what)")
    }

    // MARK: The count, honestly

    /// The "joined through your link" reading. `state` is the AppView's,
    /// `online` false means it can't be asked, and `failed` that the read
    /// itself failed, so the count isn't known whatever the AppView has shown
    /// elsewhere. A count above 0 proves itself.
    public static func countWords(count: Double? = 0, state: AppViewState = .dark, online: Bool = true, loading: Bool = false,
                                  failed: Bool = false, locale: Locale) -> ReferralCount {
        let c = failed ? 0 : whole(count)
        if state == .dark { return ReferralCount(line: "Counting who joined comes online soon. Your link works now.") }
        if loading { return ReferralCount() }
        if c > 0 {
            return ReferralCount(known: true, figure: JSFormat.formatNum(Double(c), locale: locale), noun: c == 1 ? "person" : "people")
        }
        if !online { return ReferralCount(line: "You’re offline. Counting who joined needs a connection.") }
        if failed { return ReferralCount(line: "Couldn’t count who joined just now.") }
        if state == .unknown {
            return ReferralCount(line: "Nobody yet, as far as the app can tell. The count may still be coming online.")
        }
        return ReferralCount(known: true, line: "Nobody yet.")
    }

    /// The ladder with where you are on it. At 0 there is no next step either:
    /// the ladder's first row already says what one person earns.
    public static func invitesModel(count: Double? = 0, state: AppViewState = .dark, online: Bool = true, loading: Bool = false,
                                    failed: Bool = false, badges: [Badge] = Leveling.badges,
                                    tiers: [ReferralTier] = ReferralLadder.tiers, locale: Locale) -> InvitesModel {
        let reading = countWords(count: count, state: state, online: online, loading: loading, failed: failed, locale: locale)
        let c = reading.known ? whole(count) : 0
        let perks = ReferralLadder.perks(c)
        var steps = referralSteps(badges: badges, tiers: tiers)
        let top = reading.known ? steps.last { c >= $0.at }?.at : nil
        for i in steps.indices {
            steps[i].people = peopleWords(steps[i].at)
            steps[i].words = stepWords(steps[i])
            steps[i].reached = reading.known && c >= steps[i].at
            steps[i].current = steps[i].at == top
        }
        let next = reading.known && c > 0 ? nextStep(Double(c), steps: steps) : nil
        return InvitesModel(count: c, known: reading.known, reading: reading, xp: perks.xp, xpEach: XPWeights.referral,
                            xpWords: "Each person who joins also earns you \(XPWeights.referral) XP toward your level.",
                            tier: reading.known ? perks.tier : nil, steps: steps, next: next,
                            progress: next.map { InvitesProgress(value: c, max: $0.step.at, words: "\(c) of \($0.step.at)") })
    }

    // MARK: The invite prompt

    /// What the prompt says once it is answered; `name` is the inviter in
    /// words. `followed` only when a follow was written.
    public static func answerWords(_ a: InviteAnswer?, name: String?, offline: Bool = false, followed: Bool = false) -> String {
        guard let a else { return "" }
        let named = name.flatMap { $0.isEmpty ? nil : $0 }
        switch a {
        case .yes:
            return "Thanks. \(named ?? "They") \(named == nil ? "get" : "gets") the credit"
                + (followed ? ", and you’re following them" : "") + (offline ? ". It saves when you’re back online." : ".")
        case .no: return "No problem. Nothing was saved."
        case InviteAnswer.none: return "That invite was already answered."
        case .`self`: return "That link is your own, so there’s nothing to answer."
        case .failed:
            return offline ? "Couldn’t save that while you’re offline. Try again once you’re back online." : "Couldn’t save that. Try again."
        }
    }

    /// The question the prompt asks.
    public static func inviteQuestion(_ name: String?) -> String {
        name.flatMap { $0.isEmpty ? nil : "Did \($0) invite you?" } ?? "Did someone invite you?"
    }
}
