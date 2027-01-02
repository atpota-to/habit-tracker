// 13-screens-social-you.md §2.5, §2.8, §3: Friends' feed, who logged today for
// Home, and the entry behind an activity address.

import Foundation
import Testing
@testable import TrackerKit

private let me = StoreVectors.me, mira = "did:plc:mira", jonas = "did:plc:jonas"
private let entries = "trackerapp_feed_entries", trackers = "trackerapp_tracker_records", blocks = "trackerapp_block_edges"
private let follows = "trackerapp_follow_edges", likes = "trackerapp_like_records", getRecord = "com.atproto.repo.getRecord"

@MainActor struct FriendsFeedModelTests {
    private static func uri(_ did: String, _ rkey: String) -> String { "at://\(did)/\(TrackerCollection.entry.nsid)/\(rkey)" }
    private static func swim(_ did: String) -> String { "at://\(did)/\(TrackerCollection.number.nsid)/swim" }

    private func entry(_ did: String, _ rkey: String, day: String = "2026-10-18", at time: String = "08:00", tracker: String? = nil, value: Int = 1,
                       note: String = "") -> JSONValue {
        let when = "\(day)T\(time):00.000Z", tracker = tracker ?? Self.swim(did)
        return ["uri": .string(Self.uri(did, rkey)), "rkey": .string(rkey), "did": .string(did), "handle": .string("\(did.suffix(4)).test"), "tracker_uri": .string(tracker),
                "tracker_kind": "number", "entry_date": .string(day), "value": .int(value), "created_at": .string(when), "indexed_at": .string(when),
                "visibility": "public", "backfill": false, "note": .string(note),
                "record": ["tracker": .string(tracker), "trackerKind": "number", "date": .string(day), "value": .int(value), "createdAt": .string(when)]]
    }

    private func tracker(_ did: String, engagement: String? = nil) -> JSONValue {
        ["uri": .string(Self.swim(did)), "did": .string(did), "name": "Swim", "unit": "", "scale": 0, "color": "slate", "icon": "",
         "engagement": engagement.map(JSONValue.string) ?? .null, "input_method": "toggle", "kind": "number", "visibility": "public",
         "record": ["name": "Swim", "inputMethod": "toggle", "color": "slate"]]
    }

    private func world(_ people: [String] = [mira, jonas]) async throws -> SocialWorld {
        let social = try await SocialWorld()
        social.net.rows(trackers, people.map { tracker($0) })
        return social
    }

    // MARK: The scopes

    @Test func followingIsWhoYouFollow() async throws {
        let social = try await world()
        social.net.rows(entries, [entry(mira, "a"), entry(jonas, "b"), entry("did:plc:c", "c")])
        await social.world.signIn()
        social.store.followUser(mira)
        let feed = FriendsFeedModel(social.cx)
        #expect(!feed.isSettled && feed.cards.isEmpty)
        feed.start()
        await social.until { feed.isSettled }
        #expect(feed.cards.map(\.card.actorDid) == [mira] && feed.followingCount == 1 && !feed.hasMore && feed.isLive)
        // A follow just tapped is asked about at once.
        social.store.followUser(jonas)
        await social.until { feed.cards.count == 2 }
        #expect(feed.followingCount == 2)
        feed.stop()
    }

    @Test func allIsEveryoneButBothSidesOfABlock() async throws {
        let social = try await world([mira, jonas, "did:plc:c"])
        social.net.rows(entries, [entry(mira, "a"), entry(jonas, "b", at: "09:00"), entry("did:plc:c", "c", at: "10:00")])
        social.net.rows(blocks, [["did": .string(jonas), "subject_did": .string(me)]])
        await social.world.signIn()
        let feed = FriendsFeedModel(social.cx, scope: .all)
        feed.start()
        await social.until { feed.isSettled }
        #expect(feed.cards.map(\.card.actorDid) == ["did:plc:c", mira] && !feed.isOwnOnly)
        let gate = social.net.hold(entries)
        social.store.blockUser("did:plc:c")
        #expect(feed.cards.map(\.card.actorDid) == [mira])
        gate.open()
        await social.settle()
        #expect(feed.cards.map(\.card.actorDid) == [mira])
        feed.stop()
    }

    /// A feed that can't say whom to leave out shows nobody.
    @Test func aBlockReadThatFailedIsAFailedPage() async throws {
        let social = try await world()
        social.net.rows(entries, [entry(mira, "a")])
        social.net.fail(blocks)
        await social.world.signIn()
        let feed = FriendsFeedModel(social.cx, scope: .all)
        feed.start()
        await social.until { feed.hasFailed }
        #expect(feed.cards.isEmpty && feed.isSettled && !feed.isOwnOnly && !feed.isLive)
        social.net.mend(blocks)
        await social.set(online: false)
        await social.set(online: true)
        await social.until { !feed.cards.isEmpty }
        // A refresh that failed keeps what was shown.
        social.net.fail(entries)
        await feed.refresh()
        #expect(feed.hasFailed && feed.cards.count == 1)
        feed.stop()
    }

    @Test func aSwitchOfScopeNeverShowsTheLastOnes() async throws {
        let social = try await world()
        social.net.rows(entries, [entry(mira, "a"), entry(jonas, "b")])
        await social.world.signIn()
        social.store.followUser(mira)
        let feed = FriendsFeedModel(social.cx)
        feed.start()
        await social.until { feed.cards.count == 1 }
        let gate = social.net.hold(entries)
        feed.scope = .all
        #expect(!feed.isSettled && feed.cards.isEmpty)
        gate.open()
        await social.until { feed.cards.count == 2 }
        feed.stop()
    }

    /// Back before the other scope's page has come: that answer is nobody's,
    /// and this one is read again.
    @Test func aSwitchTakenBack() async throws {
        let social = try await world()
        social.net.rows(entries, [entry(mira, "a"), entry(jonas, "b")])
        await social.world.signIn()
        social.store.followUser(mira)
        let feed = FriendsFeedModel(social.cx)
        feed.start()
        await social.until { feed.cards.count == 1 }
        let gate = social.net.hold(entries)
        feed.scope = .all
        await social.until { gate.waiting > 0 }
        feed.scope = .following
        // What it held of this scope stays meanwhile.
        #expect(feed.cards.count == 1)
        await social.settle()
        gate.open()
        await social.until { !feed.isRefreshing }
        await social.settle()
        #expect(feed.isSettled && feed.cards.map(\.card.actorDid) == [mira] && !feed.isRefreshing)
        feed.stop()
    }

    // MARK: Older

    /// Each entry has a note of its own: the same yes said again is one (D-59).
    @Test func olderPages() async throws {
        let social = try await world()
        let hours = (0 ..< 45).map { String(format: "%02d:%02d", 23 - $0 / 4, 59 - ($0 % 4) * 10) }
        social.net.rows(entries, hours.enumerated().map { entry($0 % 2 == 0 ? mira : jonas, "e\($0)", day: "2026-10-17", at: $1, note: "\($0)") })
        await social.world.signIn()
        let feed = FriendsFeedModel(social.cx, scope: .all)
        feed.start()
        await social.until { feed.isSettled }
        func shown() -> Int { feed.cards.reduce(0) { $0 + $1.card.items.count } }
        #expect(shown() == 40 && feed.hasMore && feed.moreNeedsNet)
        social.net.fail(entries)
        feed.loadMore()
        #expect(feed.isLoadingMore)
        await social.until { feed.hasOlderFailed }
        #expect(shown() == 40 && feed.hasMore && !feed.isLoadingMore)
        social.net.mend(entries)
        feed.loadMore()
        await social.until { shown() == 45 }
        #expect(!feed.hasMore && !feed.hasOlderFailed)
        feed.stop()
    }

    /// Show older pressed while the first page is read again: the page asked for
    /// is of the list that goes, and would leave the ones between out.
    @Test func showOlderDuringARefresh() async throws {
        let social = try await world()
        let times = (0 ..< 100).map { String(format: "%02d:%02d", 23 - $0 / 10, 59 - ($0 % 10) * 5) }
        social.net.rows(entries, times.enumerated().map { entry($0 % 2 == 0 ? mira : jonas, "e\($0)", day: "2026-10-17", at: $1, note: "\($0)") })
        await social.world.signIn()
        let feed = FriendsFeedModel(social.cx, scope: .all)
        feed.start()
        func shown() -> Set<String> { Set(feed.cards.flatMap { $0.card.items.compactMap(\.uri) }) }
        func newest(_ n: Int) -> Set<String> { Set((0 ..< n).map { Self.uri($0 % 2 == 0 ? mira : jonas, "e\($0)") }) }
        await social.until { shown().count == 40 }
        feed.loadMore()
        await social.until { shown().count == 80 }
        let first = social.net.hold(entries)
        await feed.refreshing(social, until: first)
        let older = social.net.hold(entries)
        feed.loadMore()
        await social.until { older.waiting == 1 }
        first.open()
        await social.until { !feed.isRefreshing }
        #expect(!feed.isLoadingMore && feed.hasMore)
        older.open()
        await social.settle()
        #expect(shown() == newest(40))
        feed.loadMore()
        await social.until { shown().count == 80 }
        #expect(shown() == newest(80))
        feed.stop()
    }

    /// With the AppView dark, All is your own: a week, then a week more.
    @Test func yourOwnWhileItIsDark() async throws {
        let social = try await SocialWorld(dark: true)
        await social.world.signIn()
        let run = StoreVectors.row("number", "run", ["name": "Run", "inputMethod": "toggle", "visibility": "public"])
        social.store.trackers = [run]
        var log: [RepoRecord] = []
        for day in ["2026-10-18", "2026-10-12", "2026-10-08", "2026-09-20"] {
            log.append(StoreVectors.row("entry", "e\(day)", ["tracker": .string(run.uri), "trackerKind": "number", "date": .string(day), "value": 1,
                                                            "visibility": "public", "createdAt": .string("\(day)T08:00:00.000Z")]))
        }
        social.store.entriesByTracker = [run.uri: log.inEntryOrder()]
        let feed = FriendsFeedModel(social.cx, scope: .all)
        feed.start()
        #expect(!feed.isConfigured && feed.isSettled && feed.isOwnOnly && feed.cards.count == 2 && feed.hasMore && !feed.moreNeedsNet)
        feed.loadMore()
        #expect(feed.cards.count == 3)
        feed.loadMore()
        feed.loadMore()
        feed.loadMore()
        #expect(feed.cards.count == 4 && !feed.hasMore)
        #expect(feed.cards.allSatisfy { $0.card.actorDid == me } && feed.cards[0].card.lead.actorName == "Sam Reed")
        feed.scope = .following
        #expect(feed.cards.isEmpty && !feed.isOwnOnly)
        feed.scope = .all
        #expect(feed.cards.count == 2)
        // Off your profile, or in a space, it is never here.
        social.store.trackers = [StoreVectors.row("number", "run", ["name": "Run", "visibility": "unlisted"])]
        #expect(feed.cards.isEmpty)
        feed.stop()
    }

    /// The page already held of a tracker goes with it as it leaves your
    /// profile, before the AppView has heard, and comes back with it (D-38).
    @Test func aTrackerTakenOffYourProfileTakesItsCards() async throws {
        let social = try await world([mira, me])
        social.net.rows(entries, [entry(mira, "a"), entry(me, "mine"), entry(me, "old", day: "2026-10-12")])
        await social.world.signIn()
        func swim(_ visibility: String) -> RepoRecord {
            StoreVectors.row("number", "swim", ["name": "Swim", "inputMethod": "toggle", "visibility": .string(visibility)])
        }
        func logged(_ visibility: String) -> RepoRecord {
            StoreVectors.row("entry", "mine", ["tracker": .string(Self.swim(me)), "trackerKind": "number", "date": "2026-10-18", "value": 1,
                                               "visibility": .string(visibility), "createdAt": "2026-10-18T08:00:00.000Z"])
        }
        social.store.trackers = [swim("public")]
        social.store.entriesByTracker = [Self.swim(me): [logged("public")]]
        let feed = FriendsFeedModel(social.cx, scope: .all)
        feed.start()
        await social.until { feed.isSettled }
        func mine() -> Int { feed.cards.count { $0.card.actorDid == me } }
        #expect(feed.cards.count == 3 && mine() == 2)
        let asked = social.net.asked(entries).count
        social.store.trackers = [swim("unlisted")]
        #expect(feed.cards.map(\.card.actorDid) == [mira])
        social.store.trackers = [swim("public")]
        #expect(mine() == 2)
        // One check-in alone keeps its card, where it can be made public again.
        social.store.entriesByTracker = [Self.swim(me): [logged("unlisted")]]
        #expect(mine() == 2 && social.net.asked(entries).count == asked, "nothing is asked again")
        // Deleted, it takes them too; one not read yet is only missing.
        (social.store.trackers, social.store.entriesByTracker) = ([], [:])
        social.store.trackerReads = []
        #expect(mine() == 2)
        social.store.trackerReads = [TrackerCollection.number.nsid]
        #expect(feed.cards.map(\.card.actorDid) == [mira])
        feed.stop()
    }

    /// One made on another device since the last load isn't here yet, and isn't
    /// deleted either: its cards stay.
    @Test func aTrackerNotHereYetKeepsItsCards() async throws {
        let social = try await world([me])
        social.net.rows(entries, [entry(me, "mine")])
        await social.world.signIn()
        #expect(social.store.isTrackerGone(Self.swim(me)))
        let feed = FriendsFeedModel(social.cx, scope: .all)
        feed.start()
        await social.until { feed.isSettled }
        #expect(feed.cards.count == 1)
        feed.stop()
    }

    /// All, over a whole page of yours with one of Mira's behind it.
    private func pageOfMine(with more: [JSONValue] = []) async throws -> (social: SocialWorld, feed: FriendsFeedModel) {
        let social = try await world([mira, me])
        let mine = more + (0..<(FeedModel.page - more.count)).map { entry(me, "mine\($0)", at: String(format: "09:%02d", $0)) }
        social.net.rows(entries, mine + [entry(mira, "a", at: "08:00")])
        await social.world.signIn()
        social.store.trackers = [Self.mySwim("public")]
        let feed = FriendsFeedModel(social.cx, scope: .all)
        feed.start()
        await social.until { feed.isSettled }
        #expect(!feed.cards.isEmpty && feed.cards.allSatisfy { $0.card.actorDid == me } && feed.hasMore)
        return (social, feed)
    }

    private static func mySwim(_ visibility: String) -> RepoRecord {
        StoreVectors.row("number", "swim", ["name": "Swim", "inputMethod": "toggle", "visibility": .string(visibility)])
    }

    /// Water, with one check-in this device has and the page doesn't: logged
    /// since it was read, or before everything on it.
    private static func addWater(to store: TrackerStore, day: String) {
        let water = StoreVectors.row("number", "water", ["name": "Water", "inputMethod": "toggle", "visibility": "public"])
        store.trackers.append(water)
        store.entriesByTracker[water.uri] = [StoreVectors.row("entry", "w", [
            "tracker": .string(water.uri), "trackerKind": "number", "date": .string("\(day)T12:00:00.000Z"), "value": 1,
            "createdAt": .string("\(day)T12:00:00.000Z"),
        ])]
    }

    /// A check-in of yours from another tracker is no page: Mira's are read all
    /// the same, and yours isn't shown without them.
    @Test(arguments: ["2026-10-18", "2026-10-15"]) func oneOfYoursStandsForNoPage(_ day: String) async throws {
        let (social, feed) = try await pageOfMine()
        Self.addWater(to: social.store, day: day)
        let gate = social.net.hold(entries)
        social.store.trackers = [Self.mySwim("unlisted")] + social.store.trackers.filter { !$0.uri.hasSuffix("/swim") }
        #expect(!feed.isSettled)
        await social.until { feed.isLoadingMore }
        #expect(!feed.isSettled)
        gate.open()
        await social.until { feed.isSettled }
        #expect(Set(feed.cards.compactMap(\.card.actorDid)) == [mira, me] && !feed.hasMore && !feed.hasFailed)
        feed.stop()
    }

    /// With no page before it, a card of yours is all there is, and it stays while
    /// the page is read again.
    @Test func oneOfYoursStaysThroughARefresh() async throws {
        let social = try await world([mira, me])
        social.net.rows(entries, [entry(me, "mine")])
        await social.world.signIn()
        social.store.trackers = [Self.mySwim("public")]
        let feed = FriendsFeedModel(social.cx, scope: .all)
        feed.start()
        await social.until { feed.isSettled }
        Self.addWater(to: social.store, day: "2026-10-18")
        social.store.trackers = [Self.mySwim("unlisted")] + social.store.trackers.filter { !$0.uri.hasSuffix("/swim") }
        #expect(feed.cards.count == 1 && feed.isSettled && !feed.hasMore)
        let gate = social.net.hold(entries)
        await feed.refreshing(social, until: gate)
        #expect(feed.cards.count == 1 && feed.isSettled && feed.isRefreshing)
        gate.open()
        await social.until { !feed.isRefreshing }
        feed.stop()
    }

    /// That read failed with a card of yours up: Show older says so, under it, and
    /// the page isn't called stale as well.
    @Test func oneOfYoursOverAPageThatDidntCome() async throws {
        let (social, feed) = try await pageOfMine()
        Self.addWater(to: social.store, day: "2026-10-18")
        social.net.fail(entries)
        social.store.trackers = [Self.mySwim("unlisted")] + social.store.trackers.filter { !$0.uri.hasSuffix("/swim") }
        await social.until { feed.hasOlderFailed }
        #expect(feed.cards.map(\.card.actorDid) == [me] && feed.isSettled && !feed.hasFailed && feed.hasMore)
        // A pull to refresh keeps it up.
        let gate = social.net.hold(entries)
        let again = Task { await feed.refresh() }
        await social.until { feed.isRefreshing }
        #expect(feed.cards.map(\.card.actorDid) == [me] && feed.isSettled)
        gate.open()
        await again.value
        // The refresh failed too, and the older page is asked for again by
        // itself. Show older pressed while that is out does nothing more.
        await social.until { feed.hasOlderFailed }
        social.net.mend(entries)
        feed.loadMore()
        await social.until { feed.cards.count == 2 }
        #expect(!feed.hasOlderFailed)
        feed.stop()
    }

    /// A whole page of yours went: the ones before it are read, and the page
    /// never says meanwhile that nobody has shared anything, read again or not.
    @Test func aPageThatWentReadsTheOneBeforeIt() async throws {
        let (social, feed) = try await pageOfMine()
        let gate = social.net.hold(entries)
        social.store.trackers = [Self.mySwim("unlisted")]
        #expect(feed.cards.isEmpty && !feed.isSettled)
        await social.until { feed.isLoadingMore }
        #expect(!feed.isSettled)
        let again = Task { await feed.refresh() }
        await social.until { !feed.isLoadingMore }
        #expect(feed.cards.isEmpty && !feed.isSettled, "a pull to refresh")
        gate.open()
        await again.value
        await social.until { feed.isSettled }
        #expect(feed.cards.map(\.card.actorDid) == [mira] && !feed.hasMore && !feed.hasFailed)
        feed.stop()
    }

    /// That page didn't come: it is a failure to load, never an empty feed, and
    /// Try again or a connection gets it.
    @Test(arguments: ReadsOn.allCases) func aPageThatWentAndCouldntReadOn(_ way: ReadsOn) async throws {
        let (social, feed) = try await pageOfMine()
        social.net.fail(entries)
        social.store.trackers = [Self.mySwim("unlisted")]
        await social.until { feed.hasFailed }
        #expect(feed.cards.isEmpty && feed.isSettled && !feed.isLoadingMore)
        social.net.mend(entries)
        switch way {
        case .tryAgain:
            let gate = social.net.hold(entries)
            let again = Task { await feed.refresh() }
            await social.until { feed.isRefreshing }
            #expect(feed.hasFailed, "its words stay while Try again is busy")
            gate.open()
            await again.value
        case .online, .comingBack:
            if way == .online { await social.set(online: false) } else { feed.stop() }
            let gate = social.net.hold(entries)
            if way == .online { await social.set(online: true) } else { feed.start() }
            await social.until { feed.isLoadingMore }
            #expect(feed.hasFailed && feed.isRefreshing, "Try again is busy with it")
            gate.open()
        }
        await social.until { !feed.cards.isEmpty }
        #expect(feed.cards.map(\.card.actorDid) == [mira] && !feed.hasFailed)
        feed.stop()
    }

    enum ReadsOn: CaseIterable { case tryAgain, online, comingBack }

    /// The first page and the one before it both failed. Back online the first is
    /// read, and the other only after it.
    @Test func bothPagesFailedReadOneAtATime() async throws {
        let (social, feed) = try await pageOfMine()
        social.net.fail(entries)
        social.store.trackers = [Self.mySwim("unlisted")]
        await social.until { feed.hasFailed }
        await feed.refresh()
        await social.settle()
        #expect(feed.hasFailed && !feed.isRefreshing && !feed.isLoadingMore)
        await social.set(online: false)
        social.net.mend(entries)
        let gate = social.net.hold(entries), asked = social.net.asked(entries).count
        await social.set(online: true)
        #expect(social.net.asked(entries).count == asked + 1 && !feed.isLoadingMore)
        gate.open()
        await social.until { !feed.cards.isEmpty }
        #expect(feed.cards.map(\.card.actorDid) == [mira] && !feed.hasFailed)
        feed.stop()
    }

    /// A "No" is no card: one left alone on the page still reads the page before it.
    @Test func aNoAloneIsNothingToShow() async throws {
        let (social, feed) = try await pageOfMine(with: [entry(mira, "no", at: "09:59", value: 0)])
        social.store.trackers = [Self.mySwim("unlisted")]
        await social.until { !feed.cards.isEmpty }
        #expect(feed.cards.map(\.card.actorDid) == [mira] && feed.isSettled && !feed.hasMore)
        feed.stop()
    }

    // MARK: Who may answer

    @Test func eachCardsGate() async throws {
        let social = try await SocialWorld()
        social.net.rows(trackers, [tracker(mira, engagement: "following"), tracker(jonas, engagement: "following"), tracker("did:plc:c", engagement: "nobody")])
        social.net.rows(entries, [entry(mira, "a"), entry(jonas, "b", at: "07:00"), entry("did:plc:c", "c", at: "06:00")])
        social.net.rows(follows, [["did": .string(mira), "subject_did": .string(me)]])
        await social.world.signIn()
        let feed = FriendsFeedModel(social.cx, scope: .all)
        feed.start()
        await social.until { feed.cards.count == 3 && feed.cards[0].gate.allowed }
        #expect(feed.cards.map(\.gate.allowed) == [true, false, false] && feed.cards[2].gate.reason == "Responses are turned off here.")
        await social.settle()
        #expect(feed.cards[1].gate.reason == "Only people the owner follows can respond here.")
        feed.stop()
    }

    // MARK: Another account

    @Test func anotherAccountStartsOver() async throws {
        let social = try await world()
        social.net.rows(entries, [entry(mira, "a"), entry(jonas, "b")])
        social.net.rows(blocks, [["did": .string(mira), "subject_did": "did:plc:two"]])
        await social.world.signIn()
        social.store.followUser(mira)
        let feed = FriendsFeedModel(social.cx), home = HomeFriendsModel(social.cx), all = FriendsFeedModel(social.cx, scope: .all)
        for start in [feed.start, home.start, all.start] { start() }
        await social.until { feed.cards.count == 1 && home.items.count == 1 && all.cards.count == 2 }
        let gate = social.net.hold(entries)
        await all.refreshing(social, until: gate)
        await social.change(to: "did:plc:two")
        #expect(feed.cards.isEmpty && home.items.isEmpty && all.cards.isEmpty && feed.followingCount == 0 && home.followingCount == 0)
        #expect(!all.isSettled && !social.appView.live)
        gate.open()
        await social.until { all.isSettled }
        await social.settle()
        // Mira blocked the next account, which follows nobody.
        #expect(all.cards.map(\.card.actorDid) == [jonas] && feed.cards.isEmpty && home.items.isEmpty)
        for stop in [feed.stop, home.stop, all.stop] { stop() }
    }

    // MARK: Home

    @Test func homeReadsOnlyOnceYouFollowSomeone() async throws {
        let social = try await world()
        social.net.rows(entries, [entry(mira, "a"), entry(jonas, "b")])
        await social.world.signIn()
        let home = HomeFriendsModel(social.cx)
        home.start()
        await social.settle()
        #expect(social.net.asked(entries).isEmpty && !home.isLoading && home.items.isEmpty && !home.isLive)
        social.store.followUser(mira)
        await social.until { home.items.count == 1 }
        #expect(home.items[0].actorDid == mira && home.isLive && home.followingCount == 1)
        social.net.fail(entries)
        await home.retry()
        #expect(home.hasFailed && home.items.count == 1)
        social.net.mend(entries)
        await home.retry()
        #expect(!home.hasFailed)
        // What was logged while the device was offline counts today, though the last read came back.
        await social.set(online: false)
        social.net.rows(entries, [entry(mira, "a"), entry(mira, "c")])
        await social.set(online: true)
        #expect(home.items.count == 2)
        home.stop()
    }

    /// Someone you block goes from Home at once, whether or not the read that
    /// leaves them out comes back.
    @Test func homeLeavesOutWhomYouBlock() async throws {
        let social = try await world()
        social.net.rows(entries, [entry(mira, "a"), entry(jonas, "b")])
        await social.world.signIn()
        for did in [mira, jonas] { social.store.followUser(did) }
        let home = HomeFriendsModel(social.cx)
        home.start()
        await social.until { home.items.count == 2 }
        social.net.fail(entries)
        social.store.blockUser(mira)
        #expect(home.items.map(\.actorDid) == [jonas])
        await social.until { home.hasFailed }
        #expect(home.items.map(\.actorDid) == [jonas])
        home.stop()
    }

    // MARK: One entry

    @Test func anEntryByItsAddress() async throws {
        let social = try await SocialWorld(dark: true)
        social.net.put(mira, .entry, "a", ["tracker": .string(Self.swim(mira)), "trackerKind": "number", "date": "2026-10-18", "value": 1,
                                          "createdAt": "2026-10-18T08:00:00.000Z"])
        social.net.put(mira, .number, "swim", ["name": "Swim", "inputMethod": "toggle"])
        social.net.answer("app.bsky.actor.getProfiles") { _ in ["profiles": [["did": .string(mira), "handle": "mira.test", "displayName": "Mira"]]] }
        await social.world.signIn()
        let page = ActivityItemModel(social.cx, did: mira, rkey: "a")
        #expect(page.uri == Self.uri(mira, "a") && page.isLoading)
        page.start()
        await social.until { page.item != nil }
        #expect(page.item?.name == "Swim" && page.item?.actorName == "Mira" && !page.isLoading && !page.hasFailed)
        page.stop()

        let gone = ActivityItemModel(social.cx, did: mira, rkey: "b")
        gone.start()
        await social.until { !gone.isLoading }
        #expect(gone.item == nil && !gone.hasFailed)
        gone.stop()

        social.net.fail(getRecord)
        let failing = ActivityItemModel(social.cx, did: mira, rkey: "a")
        failing.start()
        await social.until { failing.hasFailed }
        #expect(failing.item == nil && !failing.isRetrying)
        social.net.mend(getRecord)
        await social.set(online: false)
        await social.set(online: true)
        await social.until { failing.item != nil }
        // Once found, a later failure takes nothing away.
        social.net.fail(getRecord)
        failing.retry()
        await social.settle()
        #expect(failing.item != nil && !failing.hasFailed)
        failing.stop()
    }

    @Test func yourOwnEntryReadsOffline() async throws {
        let social = try await SocialWorld()
        await social.world.signInThenOffline()
        let run = social.world.create(.number, "run", name: "Run"), row = social.world.log(run, 1)
        let page = ActivityItemModel(social.cx, did: me, rkey: row.rkey)
        page.start()
        await social.settle()
        #expect(page.item?.uri == row.uri && page.item?.name == "Run" && !page.isLoading && social.net.count == 0)
        // It was opened from a card.
        let given = ActivityItemModel(social.cx, did: mira, rkey: "a", given: page.item)
        given.start()
        await social.settle()
        #expect(given.item == page.item && social.net.count == 0)
        page.stop()
        given.stop()
    }
}

private extension FriendsFeedModel {
    /// Sets a refresh going that waits at the gate.
    func refreshing(_ social: SocialWorld, until gate: SocialWorld.Net.Gate) async {
        Task { await refresh() }
        await social.until { gate.waiting == 1 }
    }
}
