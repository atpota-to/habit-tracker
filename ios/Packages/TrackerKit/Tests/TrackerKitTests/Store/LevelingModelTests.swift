// 11-achievements-leveling.md §10.2, §16; 13 §10.2: your level on this device
// and off the AppView, and your check-in streak.

import Foundation
import Testing
@testable import TrackerKit

private let me = StoreVectors.me
private let levels = "trackerapp_levels", referrals = "trackerapp_referrals"

@MainActor struct LevelingModelTests {
    /// Two days logged on one tracker.
    private func logged(_ social: SocialWorld) {
        let run = social.world.create(.number, "run")
        social.world.log(run, 1, on: "2026-10-17")
        social.world.log(run, 1)
    }

    @Test func onThisDeviceUntilTheAppViewSays() async throws {
        let social = try await SocialWorld()
        await social.world.signIn()
        logged(social)
        let model = LevelingModel(social.cx)
        // 1 tracker × 20, 2 logs × 12, 2 days × 4.
        #expect(model.summary.xp == 52 && model.level == 1 && model.source == .local && model.referrals == 0)
        social.net.rows(levels, [["did": .string(me), "xp": 1140, "equipped_badge": ""]])
        model.start()
        await social.until { model.source == .appView }
        // Its total, over the breakdown and the badges this device has.
        #expect(model.summary.xp == 1140 && model.level == Leveling.fromXp(1140).level && model.summary.title == Leveling.fromXp(1140).title)
        #expect(model.summary.sources == model.local.sources && model.summary.earnedIds == model.local.earnedIds && model.local.xp == 52)
        // No proof that it is up: a level can be read where a feed can't.
        #expect(!social.appView.live)
        model.stop()
    }

    @Test func itIsAskedAgainAsYouLog() async throws {
        let social = try await SocialWorld()
        await social.world.signIn()
        logged(social)
        let model = LevelingModel(social.cx)
        model.start()
        await social.settle()
        #expect(social.net.asked(levels).count == 1 && model.source == .local)
        // An edit that scores nothing more asks nothing.
        social.world.log(social.store.trackers[0], 3)
        await social.settle()
        #expect(social.net.asked(levels).count == 1)
        social.world.log(social.store.trackers[0], 1, on: "2026-10-16")
        await social.settle()
        #expect(social.net.asked(levels).count == 2 && model.local.xp == 68)
        await social.set(online: false)
        await social.set(online: true)
        #expect(social.net.asked(levels).count == 3 && social.net.asked(referrals).count == 2)
        model.stop()
    }

    /// 100 XP and the recruiter badge for each: only the AppView has seen them.
    @Test func whoYouInvited() async throws {
        let social = try await SocialWorld()
        social.net.rows(referrals, [["referrer_did": .string(me), "referrals": 2]])
        await social.world.signIn()
        let model = LevelingModel(social.cx)
        model.start()
        await social.until { model.referrals == 2 }
        #expect(model.local.xp == 200 && model.referralPerks == ReferralLadder.perks(2) && model.local.earnedIds.contains("recruiter"))
        // One that failed proves nothing against the last.
        social.net.fail(referrals)
        await social.set(online: false)
        await social.set(online: true)
        #expect(model.referrals == 2)
        model.stop()
    }

    @Test func anotherAccountHasItsOwn() async throws {
        let social = try await SocialWorld()
        social.net.rows(levels, [["did": .string(me), "xp": 1140, "equipped_badge": ""]])
        social.net.rows(referrals, [["referrer_did": .string(me), "referrals": 2]])
        await social.world.signIn()
        logged(social)
        let model = LevelingModel(social.cx)
        model.start()
        await social.until { model.source == .appView && model.referrals == 2 }
        await social.change(to: "did:plc:two")
        #expect(model.source == .local && model.summary.xp == 0 && model.referrals == 0 && model.level == 1)
        // And A's answer, asked for before the change, is not B's.
        await social.change(to: me)
        let gate = social.net.hold(levels)
        model.stop()
        model.start()
        await social.until { gate.waiting >= 1 }
        social.net.release(levels)
        await social.change(to: "did:plc:two")
        gate.open()
        await social.settle()
        #expect(model.source == .local && model.summary.xp == 0)
        model.stop()
    }

    @Test func withNoAppViewItAsksNothing() async throws {
        let social = try await SocialWorld(dark: true)
        await social.world.signIn()
        logged(social)
        let model = LevelingModel(social.cx)
        model.start()
        await social.settle()
        #expect(model.summary.xp == 52 && model.source == .local && social.net.count == 0)
        model.stop()
    }

    @Test func whatYouWearAndWhatYouWereTold() async throws {
        let social = try await SocialWorld()
        await social.world.signIn()
        let model = LevelingModel(social.cx)
        #expect(model.equippedBadge == "" && model.claimedLevel == nil && !model.hasProgressRecord && model.status == .ready)
        social.store.progress = StoreVectors.row("progress", "self", ["equippedBadge": "starter", "claimedLevel": 3])
        #expect(model.equippedBadge == "starter" && model.claimedLevel == 3 && model.hasProgressRecord)
    }

    // MARK: The hour

    @Test func theHourMovesOnByItself() async throws {
        let social = try await SocialWorld()
        let hours = HourTick(social.cx)
        var seen: [Date] = []
        let watch = SocialWatch()
        watch.follow({ hours.now }) { seen.append($0) }
        hours.start()
        social.world.clock.advance(seconds: 2400)
        social.world.timers.advance(ms: 2_399_999)
        await social.settle()
        #expect(seen.count == 1)
        // 20:00, then every hour after.
        social.world.timers.advance(ms: 1)
        await social.settle()
        #expect(seen.count == 2)
        social.world.clock.advance(seconds: 3600)
        social.world.timers.advance(ms: 3_600_000)
        await social.settle()
        #expect(seen.count == 3)
        hours.stop()
        social.world.clock.advance(seconds: 3600)
        social.world.timers.advance(ms: 3_600_000)
        await social.settle()
        #expect(seen.count == 3)
        watch.stop()
    }

    // MARK: Your streak

    @Test func yourStreak() async throws {
        let social = try await SocialWorld()
        await social.world.signIn()
        let model = YouStreakModel(social.cx)
        #expect(model.streak == nil)
        social.store.checkins = StoreVectors.row("checkins", "self", ["checkins": [["id": "am", "name": "Morning", "trackers": [], "schedule": ["kind": "anytime"]]]])
        social.store.checkinRecords = ["2026-10-16", "2026-10-17", "2026-10-18"].map { day in
            StoreVectors.row("checkin", "am-\(day)-1", ["checkin": "am", "date": .string(day), "answered": 1, "skipped": 0,
                                                       "finishedAt": .string("\(day)T08:00:00.000Z")])
        }
        #expect(model.streak?.length == 3)
        // The day after it still stands; the one after that it is over.
        model.start()
        social.world.clock.advance(seconds: 86_400)
        social.world.timers.advance(ms: 86_400_000)
        await social.settle()
        #expect(model.streak?.length == 3)
        social.world.clock.advance(seconds: 86_400)
        social.world.timers.advance(ms: 86_400_000)
        await social.settle()
        #expect(model.streak == nil)
        model.stop()
    }
}
