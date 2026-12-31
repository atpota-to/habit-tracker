// The invites page's ladder and count, and the invite prompt's words
// (docs/ios/port/06-utils-social.md §5.19; scripts/check-referrals.mjs).

import Foundation
import Testing
@testable import TrackerKit

@Suite struct ReferralsTests {
    typealias R = Referrals
    static let us = Locale(identifier: "en_US")

    static func words(_ count: Double?, _ state: AppViewState, online: Bool = true, loading: Bool = false, failed: Bool = false,
                      locale: Locale = us) -> ReferralCount {
        R.countWords(count: count, state: state, online: online, loading: loading, failed: failed, locale: locale)
    }
    static func model(_ count: Double?, _ state: AppViewState, online: Bool = true, loading: Bool = false, failed: Bool = false) -> InvitesModel {
        R.invitesModel(count: count, state: state, online: online, loading: loading, failed: failed, locale: us)
    }

    @Test("one step per count, badge and rank merged") func steps() {
        let steps = R.referralSteps()
        #expect(steps.map(\.at) == [1, 3, 10, 25])
        #expect(steps.map(\.badge?.id) == ["recruiter", "evangelist", "ambassador", nil])
        #expect(steps.map(\.tier) == ["Friend", "Advocate", "Ambassador", "Champion"])
        #expect(steps.map(R.stepWords) == ["Recruiter badge · Friend rank", "Evangelist badge · Advocate rank", "Ambassador badge and rank",
                                           "Champion rank"])
        #expect(R.stepWords(nil) == "")
        // The ranks are the service's own.
        #expect(steps.filter { $0.tier != nil }.map(\.at) == ReferralLadder.tiers.map(\.min))
        for n in [0, 1, 2, 3, 9, 10, 24, 25, 99] {
            #expect(steps.last { $0.tier != nil && n >= $0.at }?.tier == ReferralLadder.tier(n))
        }
    }

    @Test("a badge's count is read from its own test") func thresholds() throws {
        for id in R.badgeIds {
            let badge = try #require(Leveling.badges.first { $0.id == id }), at = try #require(R.badgeThreshold(badge))
            #expect(at > 0 && badge.test(LevelStats(referrals: at)) && !badge.test(LevelStats(referrals: at - 1)))
        }
        let entries = try #require(Leveling.badges.first { $0.id == "firstSteps" })
        #expect(R.badgeThreshold(entries, limit: 50) == nil)
        #expect(R.badgeThreshold(nil) == nil)
        let ambassador = Leveling.badges.first { $0.id == "ambassador" }
        #expect(R.badgeThreshold(ambassador, limit: 9) == nil && R.badgeThreshold(ambassador, limit: -1) == nil)
    }

    @Test("how many more, naming the badge first") func next() {
        let steps = R.referralSteps()
        func said(_ n: Double) -> String? { R.nextStep(n, steps: steps)?.words }
        #expect(said(0) == "One person for the Recruiter badge")
        #expect(said(1) == "2 more for the Evangelist badge")
        #expect(said(2) == "1 more for the Evangelist badge")
        #expect(said(3) == "7 more for the Ambassador badge")
        #expect(said(10) == "15 more for the Champion rank")
        #expect(R.nextStep(25, steps: steps) == nil)
        #expect(R.nextStep(-4, steps: steps)?.step.at == 1)
        #expect(R.nextStep(2.7, steps: steps)?.left == 1)
        #expect(R.nextStep(.infinity, steps: steps) == nil)
        #expect(R.nextStep(.nan, steps: steps)?.left == 1)
    }

    @Test("the count, honestly") func count() {
        let dark = Self.words(4, .dark)
        #expect(!dark.known && dark.figure.isEmpty && dark.line.contains("comes online soon"))
        #expect(Self.words(0, .live, loading: true) == ReferralCount(known: false, figure: "", noun: "", line: ""))
        let off = Self.words(0, .unknown, online: false)
        #expect(!off.known && off.line.contains("offline"))
        let unknown = Self.words(0, .unknown)
        #expect(!unknown.known && unknown.line.contains("may still be coming online"))
        #expect(Self.words(0, .live) == ReferralCount(known: true, line: "Nobody yet."))
        #expect(Self.words(3, .unknown) == ReferralCount(known: true, figure: "3", noun: "people"))
        #expect(Self.words(1, .live).noun == "person")
        for id in ["en_US", "en_GB"] { #expect(Self.words(1200, .live, locale: Locale(identifier: id)).figure == "1,200") }
        #expect(Self.words(1200, .live, locale: Locale(identifier: "de_DE")).figure == "1.200")
        #expect(Self.words(1_234_567, .live).figure == "1,234,567")
        #expect(Self.words(0, .offline) == Self.words(0, .live))
        for n in [0.0, 1, 4] {
            for state in [AppViewState.unknown, .live] {
                let r = Self.words(n, state)
                #expect(!"\(r.noun) \(r.line)".lowercased().contains("joined through your link"))
            }
        }
        // A failed read is never a count.
        let failed = Self.words(4, .live, failed: true)
        #expect(!failed.known && failed.figure.isEmpty && failed.line.contains("Couldn’t count"))
        #expect(Self.words(0, .unknown, online: false, failed: true).line.contains("offline"))
        let m = Self.model(5, .unknown, failed: true)
        #expect(!m.known && m.steps.allSatisfy { !$0.reached } && m.next == nil && m.xp == 0)
    }

    @Test("reached, current, next and progress from a known count") func invites() {
        let m = Self.model(3, .live)
        #expect(m.steps.map(\.reached) == [true, true, false, false])
        #expect(m.steps.map(\.current) == [false, true, false, false])
        #expect(m.next?.step.at == 10)
        #expect(m.progress == InvitesProgress(value: 3, max: 10, words: "3 of 10"))
        #expect(m.xp == 300 && m.tier == "Advocate" && m.xpEach == 100 && m.xp == ReferralLadder.perks(3).xp)
        #expect(m.xpWords == "Each person who joins also earns you 100 XP toward your level.")
        #expect(m.steps.map(\.people) == ["1 person", "3 people", "10 people", "25 people"])
        for m in [Self.model(7, .dark), Self.model(0, .unknown), Self.model(0, .unknown, online: false), Self.model(5, .live, loading: true)] {
            #expect(!m.known && m.steps.allSatisfy { !$0.reached && !$0.current } && m.next == nil && m.progress == nil && m.tier == nil && m.xp == 0)
        }
        let zero = Self.model(0, .live)
        #expect(zero.known && zero.next == nil)
        let top = Self.model(30, .live)
        #expect(top.steps.allSatisfy(\.reached) && top.next == nil && top.steps.last?.current == true)
        #expect(Self.model(.infinity, .live).known)
    }

    @Test("no premium schemes or supporter perks, ever") func honesty() {
        var said: [String] = []
        for n in 0 ... 30 {
            for state in [AppViewState.dark, .unknown, .live] { said.append("\(Self.model(Double(n), state))") }
            if let next = R.nextStep(Double(n), steps: R.referralSteps()) { said.append(next.words) }
        }
        #expect(said.joined(separator: "\n").lowercased().firstMatch(of: /premium|scheme|perk|supporter|free/) == nil)
        #expect(R.omittedRewards.map(\.id) == ["premiumSchemes", "supporter"])
        #expect(R.omittedRewards.map(\.at) == [ReferralLadder.premiumSchemesAt, ReferralLadder.supporterAt])
        #expect(ReferralLadder.nextReward(0)?.reward.contains("premium") == true)
    }

    @Test("what the prompt asks, and says once answered") func answers() {
        let mira = "Mira Okafor"
        #expect(R.answerWords(.yes, name: mira) == "Thanks. Mira Okafor gets the credit.")
        #expect(R.answerWords(.yes, name: mira, followed: true) == "Thanks. Mira Okafor gets the credit, and you’re following them.")
        #expect(R.answerWords(.yes, name: mira, offline: true) == "Thanks. Mira Okafor gets the credit. It saves when you’re back online.")
        #expect(R.answerWords(.yes, name: nil) == "Thanks. They get the credit.")
        #expect(R.answerWords(.no, name: mira) == "No problem. Nothing was saved.")
        #expect(R.answerWords(InviteAnswer.none, name: mira) == "That invite was already answered.")
        #expect(R.answerWords(InviteAnswer.`self`, name: mira) == "That link is your own, so there’s nothing to answer.")
        #expect(R.answerWords(.failed, name: mira) == "Couldn’t save that. Try again.")
        #expect(R.answerWords(.failed, name: mira, offline: true)
            == "Couldn’t save that while you’re offline. Try again once you’re back online.")
        #expect(R.answerWords(nil, name: mira) == "")
        #expect(R.inviteQuestion(mira) == "Did Mira Okafor invite you?")
        #expect(R.inviteQuestion(nil) == "Did someone invite you?")
        #expect(R.invitePublic.contains("public record") && R.invitePublic.contains("names who invited you"))
        for s in [R.invitePublic, R.invitesPublic, R.answerWords(.yes, name: "A", offline: true, followed: true),
                  R.answerWords(.failed, name: "A", offline: true)] {
            #expect(!s.contains("\u{2014}") && !s.contains("!"))
        }
    }
}
