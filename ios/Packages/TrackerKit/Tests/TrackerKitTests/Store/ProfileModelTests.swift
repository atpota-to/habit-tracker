// 13-screens-social-you.md §5.2, §5.8, §10.1: someone's profile, the people on
// a list, your own counts and a level: what a block leaves of each, what a
// failure says, and what another account sees.

import Foundation
import Testing
@testable import TrackerKit

private let me = StoreVectors.me, mira = "did:plc:mira", jonas = "did:plc:jonas"
private let entries = "trackerapp_entry_records", trackers = "trackerapp_tracker_records", blocks = "trackerapp_block_edges"
private let follows = "trackerapp_follow_edges", discovery = "trackerapp_tracker_discovery", levels = "trackerapp_levels"
private let supporters = "trackerapp_supporters", profiles = "app.bsky.actor.getProfiles"

@MainActor struct ProfileModelTests {
    private static let swim = "at://did:plc:mira/app.ethogram.number/swim"

    private func entry(_ rkey: String, day: String = "2026-10-18", at time: String = "08:00", did: String = mira) -> JSONValue {
        let when = "\(day)T\(time):00.000Z"
        return ["uri": .string("at://\(did)/\(TrackerCollection.entry.nsid)/\(rkey)"), "rkey": .string(rkey), "did": .string(did), "handle": "mira.test",
                "tracker_uri": .string(Self.swim), "tracker_kind": "number", "entry_date": .string(day), "value": 1, "created_at": .string(when),
                "indexed_at": .string(when), "visibility": "public", "backfill": false,
                "record": ["tracker": .string(Self.swim), "trackerKind": "number", "date": .string(day), "value": 1, "createdAt": .string(when)]]
    }

    private func person(_ did: String, _ handle: String, _ name: String) -> JSONValue {
        ["did": .string(did), "handle": .string(handle), "displayName": .string(name)]
    }

    /// Mira: two followers, one followed, a public tracker, a check-in, a level.
    private func world() async throws -> SocialWorld {
        let social = try await SocialWorld()
        let people = [person(mira, "mira.test", "Mira Okafor"), person(jonas, "jonas.test", "Jonas Berg")]
        social.net.answer(profiles) { request in
            let asked = request.url.absoluteString.removingPercentEncoding ?? ""
            return ["profiles": .array(people.filter { asked.contains($0.objectValue?["did"]?.stringValue ?? "?") })]
        }
        social.net.rows(follows, [["did": .string(jonas), "subject_did": .string(mira)], ["did": "did:plc:c", "subject_did": .string(mira)],
                                  ["did": .string(mira), "subject_did": .string(jonas)]])
        social.net.rows(discovery, [["uri": .string(Self.swim), "did": .string(mira), "handle": "mira.test", "name": "Swim", "kind": "number",
                                     "input_method": "toggle", "save_count": 0, "created_at": "2026-10-01T08:00:00.000Z",
                                     "record": ["name": "Swim", "inputMethod": "toggle"]]])
        social.net.rows(trackers, [["uri": .string(Self.swim), "did": .string(mira), "name": "Swim", "input_method": "toggle", "kind": "number", "scale": 0,
                                    "record": ["name": "Swim", "inputMethod": "toggle"]]])
        social.net.rows(entries, [entry("a"), entry("old", day: "2026-10-05")])
        social.net.rows(levels, [["did": .string(mira), "handle": "mira.test", "xp": 640, "equipped_badge": ""]])
        social.net.rows(supporters, [["did": .string(mira), "status": "active"]])
        return social
    }

    // MARK: The page

    @Test func someonesProfile() async throws {
        let social = try await world()
        await social.world.signIn()
        let page = ProfileModel(social.cx, did: mira, hint: ActorSummary(did: mira, handle: "mira.test", displayName: "Mira", avatar: ""))
        #expect(page.name == "Mira" && page.handle == "mira.test" && page.isLoading && !page.knowsFollowers && page.level == nil && page.isLevelLoading)
        page.start()
        await social.until { !page.isLoading && page.level != nil && !page.isWeekLoading }
        #expect(page.name == "Mira Okafor" && page.isSupporter && page.followerCount == 2 && page.followingCount == 1)
        #expect(page.knowsFollowers && page.knowsFollowing && page.level?.xp == 640 && !page.isLevelLoading && page.trust == .live)
        #expect(page.followers == CountWords(figure: "2", noun: "followers") && page.following == CountWords(figure: "1", noun: "following"))
        #expect(page.publicTrackers.map(\.name) == ["Swim"] && page.feed.count == 2 && !page.hasOlder && page.failed == .init())
        // This week's alone, from Monday.
        #expect(page.entries(for: page.publicTrackers[0]).compactMap { $0.value["date"]?.stringValue } == ["2026-10-18"])
        #expect(page.cards.count == 2 && page.cards.allSatisfy(\.gate.allowed) && social.appView.live)
        page.stop()
    }

    /// Their own record goes over Bluesky's, field by field.
    @Test func theirOwnRecordWins() async throws {
        let social = try await world()
        social.net.put(mira, .profile, "self", ["displayName": "Mira O", "description": "Swims"])
        await social.world.signIn()
        let page = ProfileModel(social.cx, did: mira)
        #expect(page.name.hasSuffix("…"))
        page.start()
        await social.until { page.name == "Mira O" }
        #expect(page.profile.description == "Swims" && page.handle == "mira.test")
        page.stop()
    }

    @Test func aBlockEitherWay() async throws {
        let social = try await world()
        social.net.rows(blocks, [["did": .string(mira), "subject_did": .string(me)]])
        await social.world.signIn()
        let page = ProfileModel(social.cx, did: mira)
        // Until the read says, nothing that a block would hide is asked for.
        #expect(page.blocks.held && !page.blocks.open)
        page.start()
        await social.until { page.blocks.theyBlocked && !page.isLoading }
        await social.settle()
        #expect(page.blocks.hidden && page.level == nil && page.streak == nil && !page.isLevelLoading && page.feed.isEmpty)
        #expect(social.net.asked(levels).isEmpty)
        page.stop()

        social.net.rows(blocks, [["did": .string(me), "subject_did": .string(mira)]])
        await social.change(to: nil)
        await social.world.signIn()
        social.store.blockUser(mira)
        let yours = ProfileModel(social.cx, did: mira)
        yours.start()
        await social.until { !yours.isLoading }
        #expect(yours.blocks.iBlocked && yours.level == nil && yours.feed.isEmpty)
        yours.unblock()
        #expect(!yours.blocks.hidden)
        await social.until { yours.level != nil }
        yours.stop()
    }

    /// A block read that failed closes the page's own reads and says so.
    @Test func whatFailedAndTryAgain() async throws {
        let social = try await world()
        social.net.fail(blocks, follows, levels)
        await social.world.signIn()
        let page = ProfileModel(social.cx, did: mira)
        page.start()
        await social.until { !page.isLoading && page.blocks.failed }
        #expect(page.failed == .init(counts: true, feed: true, trackers: false, people: true))
        #expect(!page.knowsFollowers && page.level == nil && page.publicTrackers.count == 1)
        social.net.mend(blocks)
        page.retry()
        await social.until { page.hasLevelFailed }
        #expect(page.blocks.open && !page.isLevelLoading)
        social.net.mend(follows, levels)
        page.retry()
        await social.until { page.level != nil && page.failed == .init() && !page.isLoading }
        #expect(page.followerCount == 2 && page.feed.count == 2)
        page.stop()
    }

    @Test func aReadThatFailedIsMadeAgainOnReconnect() async throws {
        let social = try await world()
        await social.world.signIn()
        await social.set(online: false)
        let page = ProfileModel(social.cx, did: mira)
        page.start()
        await social.until { !page.isLoading }
        #expect(page.failed.any && page.trust == .offline)
        await social.set(online: true)
        await social.until { page.failed == .init() && !page.isLoading && page.level != nil }
        #expect(page.feed.count == 2 && !page.hasWeekFailed)
        page.stop()
    }

    @Test func olderCheckIns() async throws {
        let social = try await world()
        social.net.rows(entries, (0 ..< 35).map { entry("e\($0)", day: "2026-10-1\($0 % 8)", at: String(format: "%02d:30", $0 % 24)) })
        await social.world.signIn()
        let page = ProfileModel(social.cx, did: mira, tab: .checkIns)
        page.start()
        await social.until { !page.isLoading }
        #expect(page.feed.count == 30 && page.hasOlder && social.net.asked(entries).count == 1)
        social.net.fail(entries)
        page.loadOlder()
        #expect(page.isLoadingOlder)
        await social.until { page.hasOlderFailed }
        #expect(page.feed.count == 30 && !page.isLoadingOlder && page.hasOlder)
        social.net.mend(entries)
        page.loadOlder()
        await social.until { page.feed.count == 35 }
        #expect(!page.hasOlder && !page.hasOlderFailed)
        page.stop()
    }

    /// The week is read through at most eight pages of fifty.
    @Test func aWeekLongerThanTheReadIsPartial() async throws {
        let social = try await world()
        await social.world.signIn()
        social.net.rows(entries, (0 ..< 420).map { entry("e\($0)", at: String(format: "%02d:%02d", $0 / 60, $0 % 60)) })
        let page = ProfileModel(social.cx, did: mira)
        page.start()
        await social.until { !page.isWeekLoading && page.isWeekPartial }
        #expect(page.entries(for: DiscoveryRow(row: ["uri": .string(Self.swim), "did": .string(mira), "kind": "number"])!).count == 400)
        // Another tab asks for no week.
        page.tab = .badges
        await social.settle()
        #expect(!page.isWeekPartial && !page.isWeekLoading)
        page.stop()
    }

    // MARK: Another account

    @Test func anotherAccountStartsOver() async throws {
        let social = try await world()
        await social.world.signIn()
        let page = ProfileModel(social.cx, did: mira)
        page.start()
        await social.until { !page.isLoading && page.level != nil }
        social.net.rows(blocks, [["did": .string(mira), "subject_did": "did:plc:two"]])
        let gate = social.net.hold(discovery)
        await social.change(to: "did:plc:two")
        #expect(page.isLoading && page.feed.isEmpty && page.publicTrackers.isEmpty && page.followerCount == 0)
        await social.until { page.blocks.theyBlocked }
        gate.open()
        await social.until { !page.isLoading }
        #expect(page.feed.isEmpty && page.level == nil && page.entries(for: page.publicTrackers[0]).isEmpty)
        page.stop()
    }

    @Test func theAnswerForTheAccountLeftLandsNowhere() async throws {
        let social = try await world()
        await social.world.signIn()
        let page = ProfileModel(social.cx, did: mira), gate = social.net.hold(entries)
        page.start()
        await social.until { gate.waiting >= 1 }
        social.net.release(entries)
        social.net.rows(entries, [])
        await social.change(to: "did:plc:two")
        await social.until { !page.isLoading }
        social.net.rows(entries, [entry("a")])
        gate.open()
        await social.settle()
        #expect(page.feed.isEmpty)
        page.stop()
    }

    // MARK: People

    @Test func aListOfFollowers() async throws {
        let social = try await world()
        social.net.rows(blocks, [["did": "did:plc:c", "subject_did": .string(me)]])
        await social.world.signIn()
        let list = PeopleListModel(social.cx, did: mira, following: false)
        #expect(list.state == .loading)
        list.start()
        await social.until { list.rows.first?.displayName == "Jonas Berg" && list.rows.count == 1 }
        #expect(list.rows == [.init(did: jonas, displayName: "Jonas Berg", handle: "jonas.test", avatar: "", you: false)] && list.state == .people)
        // The head counts as many as the list it opens shows.
        #expect(list.profile.followerCount == 2 && list.profile.followers == CountWords(figure: "1", noun: "follower"))
        // A list of people reads no level for the head.
        #expect(!social.net.asked(levels).contains { $0.contains("did=eq.") })
        list.stop()
    }

    @Test func yourOwnFollowingKeepsWhoYouUnfollow() async throws {
        let social = try await world()
        await social.world.signIn()
        social.store.followUser(mira)
        social.store.followUser(jonas)
        let list = PeopleListModel(social.cx, did: me, following: true)
        list.start()
        await social.until { list.rows.allSatisfy { !$0.displayName.isEmpty } && list.rows.count == 2 }
        social.store.unfollowUser(jonas)
        #expect(list.rows.count == 2 && list.profile.followingCount == 1)
        social.store.blockUser(mira)
        #expect(list.rows.map(\.did) == [jonas])
        list.stop()
    }

    @Test func namesKeepEveryoneOnTheList() async throws {
        let social = try await world()
        let list = Shown([jonas, "did:plc:gone"])
        let names = PeopleNamesModel(social.cx) { list.value }
        names.start()
        await social.until { names.rows[0].displayName == "Jonas Berg" }
        #expect(names.rows.map(\.did) == list.value && names.rows[1] == BskyProfile(did: "did:plc:gone", handle: "", displayName: "", avatar: ""))
        list.value = [mira, jonas]
        await social.set(online: false)
        await social.set(online: true)
        await social.until { names.person(mira).displayName == "Mira Okafor" }
        names.stop()
    }

    // MARK: Yours

    @Test func yourCounts() async throws {
        let social = try await world()
        social.net.rows(blocks, [["did": .string(mira), "subject_did": .string(me)]])
        await social.world.signIn()
        let you = YouFollowsModel(social.cx)
        // Not known: no figure.
        #expect(you.followers == CountWords(figure: "", noun: "Followers") && you.following == CountWords(figure: "0", noun: "following"))
        you.start()
        await social.settle()
        // A 0 from an AppView nobody has seen answering isn't one.
        #expect(you.followers.figure == "")
        you.stop()
        social.net.rows(follows, [["did": .string(jonas), "subject_did": .string(me)], ["did": .string(mira), "subject_did": .string(me)]])
        social.store.followUser(jonas)
        social.store.followUser(mira)
        you.start()
        await social.until { you.followers.figure == "1" }
        #expect(you.followers.noun == "follower" && you.following == CountWords(figure: "1", noun: "following"))
        await social.change(to: "did:plc:two")
        #expect(you.following.figure != "1" && you.followers.figure != "1")
        you.stop()
    }

    /// Bluesky's blocks may be thousands (D-36): whom to leave out is worked out
    /// once for the count, not once a follower.
    @Test func yourCountWithManyBlocks() async throws {
        let social = try await world()
        await social.world.signIn()
        let blocked = (0 ..< 2000).map { "did:plc:blocked\($0)" }
        social.world.bluesky(blocks: blocked, here: [])
        #expect(await social.store.setBskyGraph(follows: false, blocks: true, read: .init(follows: [], blocks: blocked, here: [])))
        social.net.rows(follows, (0 ..< 200).map { ["did": .string("did:plc:follower\($0)"), "subject_did": .string(me)] })
        // Someone who blocked you, so that there are two lists to put together.
        social.net.rows(blocks, [["did": .string(mira), "subject_did": .string(me)]])
        let you = YouFollowsModel(social.cx), people = BlocksModel(social.cx)
        you.start()
        people.start()
        await social.until { you.followers.figure == "200" && people.both.count == 2001 }
        func best(_ read: () -> Void) -> Duration { (0 ..< 3).map { _ in ContinuousClock().measure(read) }.min() ?? .zero }
        #expect(best { _ = you.followers } < best { _ = people.both } * 20)
        you.stop()
        people.stop()
    }

    @Test func aLevelOnceASession() async throws {
        let social = try await world()
        await social.world.signIn()
        social.net.fail(levels)
        let level = UserLevelModel(social.cx) { mira }
        #expect(level.isLoading)
        level.start()
        await social.until { level.hasFailed }
        #expect(level.level == nil && !level.isLoading && !level.isRetrying)
        let gate = social.net.hold(levels)
        social.net.mend(levels)
        level.retry()
        await social.until { gate.waiting == 1 }
        #expect(level.isRetrying && level.hasFailed)
        gate.open()
        await social.until { level.level?.xp == 640 }
        #expect(!level.hasFailed && !level.isRetrying)
        // None is an answer too.
        let none = UserLevelModel(social.cx) { jonas }, nobody = UserLevelModel(social.cx) { nil }
        none.start()
        nobody.start()
        await social.until { !none.isLoading }
        #expect(none.level == nil && !none.hasFailed && !nobody.isLoading && nobody.level == nil)
        for it in [level, none, nobody] { it.stop() }
    }
}
