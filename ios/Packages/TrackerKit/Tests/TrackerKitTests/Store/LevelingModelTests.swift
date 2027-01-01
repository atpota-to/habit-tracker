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

    @Test func onThisDeviceUntilTheAppViewHasMore() async throws {
        let social = try await SocialWorld()
        await social.world.signIn()
        logged(social)
        let model = LevelingModel(social.cx)
        // A tracker × 20, and two days × 20.
        #expect(model.summary.xp == 60 && model.level == 1 && model.source == .local && model.referrals == 0)
        social.net.rows(levels, [["did": .string(me), "xp": 1140, "equipped_badge": ""]])
        model.start()
        await social.until { model.source == .appView }
        // Its total, over the breakdown and the badges this device has.
        #expect(model.summary.xp == 1140 && model.level == Leveling.fromXp(1140).level && model.summary.title == Leveling.fromXp(1140).title)
        #expect(model.summary.sources == model.local.sources && model.summary.earnedIds == model.local.earnedIds && model.local.xp == 60)
        // No proof that it is up: a level can be read where a feed can't.
        #expect(!social.appView.live)
        model.stop()
    }

    /// A log counts at once: the AppView is always a moment behind it.
    @Test func aServerThatIsBehindIsNotCounted() async throws {
        let social = try await SocialWorld()
        await social.world.signIn()
        logged(social)
        social.net.rows(levels, [["did": .string(me), "xp": 60, "equipped_badge": ""]])
        let model = LevelingModel(social.cx)
        model.start()
        await social.settle()
        #expect(model.source == .local && model.summary.xp == 60 && model.level == 1)
        for day in ["2026-10-14", "2026-10-15", "2026-10-16"] { social.world.log(social.store.trackers[0], 1, on: day) }
        #expect(model.summary.xp == 150 && model.level == 2 && model.publicLevel == 2, "before anything answers")
        await social.settle()
        #expect(model.summary.xp == 150 && model.level == 2 && model.source == .local, "the server still says 60")
        model.stop()
    }

    /// Higher than this device's count: other people's records, or a deleted
    /// one it hasn't heard of yet, so it is asked once more.
    @Test func aHigherOneIsAskedOnceMore() async throws {
        let social = try await SocialWorld()
        await social.world.signIn()
        logged(social)
        social.net.rows(levels, [["did": .string(me), "xp": 68, "equipped_badge": ""]])
        let model = LevelingModel(social.cx)
        model.start()
        await social.until { model.source == .appView }
        #expect(model.summary.xp == 68 && social.net.asked(levels).count == 1)
        social.net.rows(levels, [["did": .string(me), "xp": 60, "equipped_badge": ""]])
        social.world.timers.advance(ms: 5000)
        await social.settle()
        #expect(model.summary.xp == 60 && model.source == .local && social.net.asked(levels).count == 2)
        social.world.timers.advance(ms: 60_000)
        await social.settle()
        #expect(social.net.asked(levels).count == 2)
        model.stop()
    }

    /// What a private space holds counts for you, whatever the server has.
    @Test func whatPrivateSpacesEarn() async throws {
        let social = try await SocialWorld()
        await social.world.signIn()
        logged(social)
        let home = "at:space/\(me)/app.ethogram.personal/self/\(me)/app.ethogram"
        let sleep = RepoRecord(uri: "\(home).number/sleep", rkey: "sleep", collection: "app.ethogram.number", value: ["name": "Sleep"])
        social.store.trackers.append(sleep)
        social.store.entriesByTracker[sleep.uri] = (1...9).map {
            RepoRecord(uri: "\(home).entry/s\($0)", rkey: "s\($0)", collection: "app.ethogram.entry", value: ["date": .string("2026-10-0\($0)"), "value": 1])
        }
        let model = LevelingModel(social.cx)
        // 60, and a tracker × 20, nine days × 20, two weeks × 30.
        #expect(model.summary.xp == 320 && model.summary.publicXp == 60 && model.summary.privateXp == 260)
        #expect(model.level == 3 && model.publicLevel == 1)
        social.net.rows(levels, [["did": .string(me), "xp": 152, "equipped_badge": ""]])
        model.start()
        await social.until { model.source == .appView }
        #expect(model.summary.xp == 412 && model.level == 3 && model.summary.publicXp == 152 && model.publicLevel == 2)
        model.stop()
    }

    /// The mark this device keeps of the level it said, whole; the record has
    /// only what other people see.
    @Test func theLevelThisDeviceSaid() async throws {
        let social = try await SocialWorld()
        social.store.markLevelSaid(5)
        #expect(social.store.levelSaid == nil, "signed out")
        await social.world.signIn()
        social.store.markLevelSaid(13)
        #expect(social.store.levelSaid == 13 && social.store.snapshot.levelSaid == 13 && social.store.progress == nil)
        await social.change(to: "did:plc:two")
        #expect(social.store.levelSaid == nil)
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
        #expect(social.net.asked(levels).count == 2 && model.local.xp == 80)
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
        #expect(model.summary.xp == 60 && model.source == .local && social.net.count == 0)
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
