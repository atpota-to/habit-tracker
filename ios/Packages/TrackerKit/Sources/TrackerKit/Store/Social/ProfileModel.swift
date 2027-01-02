// Someone's profile (docs/ios/port/13-screens-social-you.md §5.2, §5.8;
// `src/hooks/useUserProfile.js`, `usePeopleWeek.js`, `usePeopleStreak.js` and
// `Profile.jsx`'s own state): the Bluesky profile, the counts, the public
// trackers and check-ins, the level, the streak and this week, with a block
// either way deciding how much of it is read. `ProfilePage` has the words.

import Foundation
import Observation

@MainActor @Observable public final class ProfileModel {
    /// `PROFILE_FEED_PAGE`.
    nonisolated static let feedPage = 30
    nonisolated static let trackersRead = 30
    nonisolated static let followersRead = 200

    /// Which AppView reads came back with an error, which isn't nothing to show.
    public struct Failed: Sendable, Hashable {
        public var counts = false, feed = false, trackers = false
        /// Either list of people.
        public var people = false

        public init(counts: Bool = false, feed: Bool = false, trackers: Bool = false, people: Bool = false) {
            self.counts = counts
            self.feed = feed
            self.trackers = trackers
            self.people = people
        }

        var any: Bool { counts || feed || trackers || people }
    }

    public let did: String
    /// Which part is shown: this week is read for the trackers alone, and a
    /// list of people reads no level and no streak.
    public var tab: ProfileTab

    /// What the row it was opened from knew of them.
    @ObservationIgnored private let hint: ActorSummary?
    @ObservationIgnored private let cx: SocialContext
    @ObservationIgnored private let watch = SocialWatch()
    @ObservationIgnored private let base = LatestRead()
    @ObservationIgnored private let older = LatestRead()
    @ObservationIgnored private let customReads = LatestRead()
    @ObservationIgnored private let weekReads = LatestRead()
    @ObservationIgnored private let edge: BlocksModel
    /// Whether a moderator stopped showing the account (web D-66).
    @ObservationIgnored private let taken: TakenDownModel
    @ObservationIgnored private lazy var levels = UserLevelModel(cx) { [weak self] in
        guard let self, showsPage, blocks.open else { return nil }
        return did
    }

    private var held = Held()
    private var custom: ProfileValue?
    @ObservationIgnored private var customAnswered = false
    private var week = Week()
    private var tries = 0
    /// The entries already shown as a card's lead, which keep their cards.
    @ObservationIgnored private var leads: Set<String> = []

    private struct Held {
        /// Whose read it is; nil before the first.
        var viewer: String??
        var answer = Answer()
        var hasLanded = false, isLoading = true, isLoadingOlder = false, olderFailed = false
    }

    private struct Answer: Sendable {
        var profile: BskyProfile?
        var followers = 0, following = 0
        var isSupporter = false
        var feed: [FeedItem] = [], more = false
        var trackers: [DiscoveryRow] = []
        var followerDids: [String] = [], followingDids: [String] = []
        var failed = Failed()
    }

    private struct WeekAsk: Equatable { var viewer: String?, from: String }
    private struct Week {
        var ask: WeekAsk?
        var byTracker: [String: [EntryRef]] = [:]
        var isLoading = false, isPartial = false, hasFailed = false
    }

    public init(_ cx: SocialContext, did: String, tab: ProfileTab = .trackers, hint: ActorSummary? = nil) {
        self.cx = cx
        self.did = did
        self.tab = tab
        // A hint with nothing in it doesn't stand for a profile.
        self.hint = hint.flatMap { $0.handle.isEmpty && $0.displayName.isEmpty && $0.avatar.isEmpty ? nil : $0 }
        edge = BlocksModel(cx) { [store = cx.store] in BlockSet.asks(viewer: store.did, owner: did) ? store.did : nil }
        // Never asked about your own (`ModeratedReads.keys`).
        taken = TakenDownModel(cx) { TakenDownModel.Asked(did: did) }
    }

    // MARK: Who it is

    public var isMe: Bool { cx.store.did == did }
    private var showsPage: Bool { !FriendsProfile.isPeopleTab(tab) }
    private var isRead: Bool { held.viewer.map { $0 == cx.store.did } ?? false }
    private var answer: Answer { isRead ? held.answer : Answer() }

    private var session: ProfileSessionLite {
        if let p = answer.profile {
            return ProfileSessionLite(handle: p.handle, displayName: p.displayName, avatar: p.avatar, description: p.description)
        }
        return ProfileSessionLite(handle: hint?.handle, displayName: hint?.displayName, avatar: hint?.avatar)
    }

    /// Their own profile record over their Bluesky one, field by field.
    public var profile: EffectiveProfile {
        if isNameless { return EffectiveProfile(hasCustom: false, handle: "", displayName: "", description: "") }
        return EffectiveProfile.resolve(isMe ? cx.store.profile.map { ProfileValue(raw: $0.value) } : custom, session: session)
    }

    /// Their handle, without the `@`; "" while it isn't known.
    public var handle: String {
        if isNameless { return "" }
        let read = answer.profile?.handle ?? ""
        if !read.isEmpty { return read }
        if let hinted = hint?.handle, !hinted.isEmpty { return hinted }
        return isMe ? cx.me()?.handle ?? "" : ""
    }

    /// As a list or a post names them: never nothing.
    public var name: String {
        let name = profile.displayName
        return name.isEmpty ? "\(JSText.utf16Prefix(did, 18))…" : name
    }

    public var person: PersonRef {
        let name = profile.displayName
        return PersonRef(did: did, handle: handle, name: name.isEmpty ? nil : name)
    }

    public var isSupporter: Bool { answer.isSupporter }

    // MARK: Blocks

    /// What a block between the two of you, or a moderator, leaves of the page.
    public var blocks: ProfilePage.Blocks {
        ProfilePage.Blocks(stored: !isMe && cx.store.isBlocked(did), own: cx.store.ownGraph(.block, fresh: true), by: edge.blockedBy(did),
                           taken: isMe ? .nothing : taken.state)
    }

    /// An account a moderator stopped showing has no name, face or handle
    /// here for anyone but a moderator, who has to know whose it is to undo it.
    public var isNameless: Bool { blocks.down && cx.staff == nil }

    /// What the page that stands in its place is of, once it is taken down.
    public var takenTarget: ReportTarget {
        let person = person
        return ReportTarget(type: ReportType.account.rawValue, did: did, handle: person.handle, name: person.name)
    }

    /// What stands against the account, for a moderator alone, while its
    /// page still opens: "Kept off feeds". Stopped, the page itself says it.
    public var standingLine: String? {
        cx.staffIndex.accounts[did]?.action == "limit" ? Moderator.standingWords("limit") : nil
    }

    /// Unblock counts at once, whichever half said it.
    public func unblock() { edge.unblock(did) }

    // MARK: Counts

    public var followerCount: Int { max(answer.followers, answer.followerDids.count) }
    public var followingCount: Int { isMe ? cx.store.graph.follows.count : max(answer.following, answer.followingDids.count) }
    private var countsRead: Bool { cx.appView.configured && !isLoading && !answer.failed.counts && !answer.failed.people }
    public var knowsFollowers: Bool { countsRead }
    public var knowsFollowing: Bool { isMe || countsRead }
    public var followerDids: [String] { answer.followerDids }
    public var followingDids: [String] { answer.followingDids }

    /// The head's "212 followers": as many as the list it opens shows, so
    /// without anyone either side of a block with you.
    public var followers: CountWords {
        ProfilePage.followers(followerCount, listed: followerDids, blocked: edge.both, trust: trust, known: knowsFollowers,
                              youFollow: cx.store.isFollowing(did), locale: cx.clock.locale)
    }
    public var following: CountWords {
        ProfilePage.following(followingCount, listed: followingDids, blocked: edge.both, trust: trust, known: knowsFollowing,
                              locale: cx.clock.locale)
    }

    // MARK: What was read

    /// Until the first read of them lands, and while one runs again.
    public var isLoading: Bool { !isRead || held.isLoading }
    public var failed: Failed { answer.failed }
    /// A moderator's own hides leave the list as they are done.
    public var publicTrackers: [DiscoveryRow] { Moderator.trackersShown(answer.trackers, cx.staffIndex, feed: false) }
    public var feed: [FeedItem] { answer.feed }
    public var hasOlder: Bool { answer.more }
    public var isLoadingOlder: Bool { isRead && held.isLoadingOlder }
    /// The last older page didn't come back; it can be asked for again.
    public var hasOlderFailed: Bool { isRead && held.olderFailed }

    /// This page's own proof that the AppView is up. Your own follows are the
    /// store's, so they prove nothing.
    private var hasFound: Bool {
        if showsPage {
            return ProfilePage.found(followers: followerCount, following: max(answer.following, answer.followingDids.count),
                                     feed: answer.feed.count, trackers: answer.trackers.count, xp: level.map { Double($0.xp) })
        }
        return !answer.followerDids.isEmpty || !answer.followingDids.isEmpty
    }

    public var trust: ProfilePage.Trust {
        ProfilePage.trust(configured: cx.appView.configured, live: cx.appView.live, found: hasFound, online: cx.sync.online)
    }

    /// nil while a block hides it or it isn't known, and for someone with none.
    public var level: UserLevel? { blocks.open ? levels.level : nil }
    /// The head's chip waits: for the block read, then for the level.
    public var isLevelLoading: Bool { blocks.held || blocks.open && levels.isLoading }
    /// It couldn't be read, which isn't having none.
    public var hasLevelFailed: Bool { blocks.open && levels.hasFailed }
    /// Try again is reading it.
    public var isLevelRetrying: Bool { hasLevelFailed && levels.isRetrying }
    public var streak: PeopleStreakCache.Streak? { blocks.open ? cx.caches.peopleStreaks.streak(of: did) : nil }

    // MARK: Their trackers this week

    /// A tile's entries: this week's, and for a journal the ones its latest
    /// note may be among too.
    public func entries(for row: DiscoveryRow) -> [EntryRef] {
        let own = week.byTracker[row.uri] ?? []
        return row.kind == "list" ? own + (recentByTracker[row.uri] ?? []) : own
    }

    @ObservationIgnored private let recentOnce = Memo<[FeedItem], [String: [EntryRef]]>()
    private var recentByTracker: [String: [EntryRef]] { recentOnce.value(for: feed) { FeedItem.entries(from: feed) } }

    public var isWeekLoading: Bool { week.isLoading }
    /// There was more than the read looks through: tiles say "lately".
    public var isWeekPartial: Bool { week.isPartial }
    /// It couldn't all be read, so a tile with nothing on it proves nothing.
    /// `retry()` reads it again, as does the connection coming back.
    public var hasWeekFailed: Bool { week.hasFailed }

    // MARK: Their check-ins

    private struct ClusterKey: Equatable { var feed: [FeedItem], viewer: String?, theirs: Int }
    /// Their check-ins, less what a moderator's own actions took down.
    private var shownFeed: [FeedItem] { Moderator.itemsShown(feed, cx.staffIndex, feed: false, viewerDid: cx.store.did) }
    @ObservationIgnored private let clusteredOnce = Memo<ClusterKey, [FeedCardModel]>()

    public var cards: [GatedCard] {
        let store = cx.store, cal = cx.clock.cal, viewer = store.did, occurrences = cx.caches.occurrences
        let feed = shownFeed
        let clustered = clusteredOnce.value(for: ClusterKey(feed: feed, viewer: viewer, theirs: occurrences.version)) {
            let cards = FriendsFeed.clusterItems(feed.map(FriendsFeed.decorateAppItem),
                                                 occurrenceOf: { occurrences.occurrence(of: $0, viewerDid: viewer) }, leads: leads, cal: cal)
            leads.formUnion(cards.compactMap { $0.lead.uri }.filter { !$0.isEmpty })
            return cards
        }
        let now = cx.clock.now(), locale = cx.clock.locale, own = store.ownGraph(.follow), units = store.unitsViewer
        let edge = viewer.flatMap { cx.caches.edges.ownerFollowsViewer(viewer: $0, owner: did) }
        return clustered.compactMap { card in
            guard FriendsFeed.cardWords(card, now: now, cal: cal, locale: locale, viewer: units).shown else { return nil }
            return GatedCard(card: card, gate: FriendsFeed.cardGate(card, viewerDid: viewer, follows: { $0.map(store.isFollowing) ?? false },
                                                                    edge: edge, own: own))
        }
    }

    // MARK: Reading

    private struct Ask: Equatable { var viewer: String?, tries: Int }

    public func start() {
        guard !watch.isRunning, !did.isEmpty else { return }
        edge.start()
        taken.start()
        levels.start()
        watch.follow({ [weak self] in self.map { Ask(viewer: $0.cx.store.did, tries: $0.tries) } }) { [weak self] ask in
            guard let self, let ask, !isRead || !held.hasLanded || held.answer.failed.any || held.isLoading else { return }
            read(as: ask.viewer)
        }
        watch.follow({ [weak self] in self?.isMe == false }) { [weak self] isSomeoneElse in
            if isSomeoneElse { self?.readCustom() }
        }
        watch.follow({ [weak self] in self?.hasFound ?? false }) { [weak self] found in
            if found { self?.cx.appView.markLive() }
        }
        watch.follow({ [weak self] in self.map { $0.showsPage && $0.blocks.open } ?? false }) { [weak self] open in
            guard let self, open else { return }
            Task { [caches = cx.caches, did] in await caches.peopleStreaks.read(did) }
        }
        watch.follow({ [weak self] in self?.weekAsk }) { [weak self] in self?.readWeek($0) }
        watch.follow({ [weak self] in self.map { $0.tab == .checkIns ? $0.feed : [] } ?? [] }) { [weak self] items in
            guard let self, !items.isEmpty else { return }
            cx.caches.occurrences.want(for: items, viewerDid: cx.store.did)
        }
        watch.follow({ [weak self] () -> String? in
            guard let self, tab == .checkIns, let viewer = cx.store.did, viewer != did,
                  feed.contains(where: { $0.engagement == "following" || $0.engagement == "mutuals" }) else { return nil }
            return viewer
        }) { [weak self] viewer in
            guard let self, let viewer else { return }
            Task { [caches = cx.caches, did] in await caches.edges.read(viewer: viewer, owner: did) }
        }
        watch.whenBackOnline(cx.sync) { [weak self] in
            guard let self else { return }
            if failed.any { readAgain() } else if week.hasFailed { readWeek(weekAsk) }
        }
    }

    public func stop() {
        watch.stop()
        edge.stop()
        taken.stop()
        levels.stop()
        for reads in [base, older, customReads, weekReads] { reads.drop() }
        held.isLoadingOlder = false
        if week.isLoading { week = Week() }
    }

    /// The page's Try again: whatever of it didn't answer, and all of theirs.
    public func retry() {
        if !edge.blockedBy(did).known { edge.retry() }
        taken.retry()
        if levels.hasFailed { levels.retry() }
        readAgain()
    }

    private func readAgain() {
        if !customAnswered, !isMe { readCustom() }
        if week.hasFailed { readWeek(weekAsk) }
        held.isLoading = true
        tries += 1
    }

    private func read(as viewer: String?) {
        // The same person keeps the page while it is read again.
        if isRead { held.isLoading = true } else { held = Held(viewer: .some(viewer)) }
        older.drop()
        held.isLoadingOlder = false
        held.olderFailed = false
        let own = cx.store.ownBlockRead()
        base.run(cx, { [services = cx.services, did] in
            await Self.read(did, viewer: viewer, own.blockedDids, own.localOutgoing, services)
        }) { [weak self] answer in
            self?.held.answer = answer
            self?.held.hasLanded = true
            self?.held.isLoading = false
        }
    }

    @concurrent private static func read(_ did: String, viewer: String?, _ blocked: [String], _ localOutgoing: Bool,
                                         _ services: SocialServices) async -> Answer {
        let counts = HeardError(), feed = HeardError(), trackers = HeardError(), people = HeardError()
        async let profile = services.bsky.getProfiles([did])[did]
        async let count = services.feed.loadFollowCounts(did, onError: counts.note)
        async let supporters = services.feed.loadSupporterSet([did])
        async let items = services.feed.loadUserFeed(did: did, viewerDid: viewer, blockedDids: blocked, localOutgoing: localOutgoing,
                                                     limit: feedPage, onError: feed.note)
        async let rows = services.feed.loadPublicTrackers(did, limit: trackersRead, onError: trackers.note)
        async let followers = services.feed.loadFollowerDids(did, limit: followersRead, onError: people.note)
        async let following = services.feed.loadFollowingDids(did, onError: people.note)
        var answer = Answer()
        answer.profile = await profile
        (answer.followers, answer.following) = await count
        answer.isSupporter = await supporters.contains(did)
        answer.feed = await items
        answer.more = answer.feed.count == feedPage
        answer.trackers = await rows
        answer.followerDids = await followers
        answer.followingDids = await following
        answer.failed = Failed(counts: counts.failed, feed: feed.failed, trackers: trackers.failed, people: people.failed)
        return answer
    }

    /// Their profile record, off their own host. Without one, or while it
    /// can't be read, their Bluesky profile is what shows.
    private func readCustom() {
        guard !customAnswered else { return }
        customReads.run(cx, { [identity = cx.services.identity, did] () -> Result<JSONObject?, any Error> in
            do {
                return .success(try await identity.getRecordFromPds(did, collection: TrackerCollection.profile.nsid, rkey: "self").value)
            } catch {
                return TrackerPage.remoteReadFailure(error) == .missing ? .success(nil) : .failure(error)
            }
        }) { [weak self] answer in
            guard case .success(let value) = answer else { return }
            self?.customAnswered = true
            self?.custom = value.map(ProfileValue.init(raw:))
        }
    }

    /// The page of check-ins before the last one held, without those already here.
    public func loadOlder() {
        guard isRead, !held.isLoadingOlder, let cursor = held.answer.feed.last?.indexedAt, !cursor.isEmpty else { return }
        held.isLoadingOlder = true
        let own = cx.store.ownBlockRead(), viewer = cx.store.did
        older.run(cx, { [feed = cx.services.feed, did] () -> [FeedItem]? in
            let failure = HeardError()
            let page = await feed.loadUserFeed(did: did, viewerDid: viewer, blockedDids: own.blockedDids, localOutgoing: own.localOutgoing,
                                               limit: Self.feedPage, before: cursor, onError: failure.note)
            return failure.failed ? nil : page
        }) { [weak self] page in
            guard let self else { return }
            held.isLoadingOlder = false
            held.olderFailed = page == nil
            guard let page else { return }
            let seen = Set(held.answer.feed.map(\.id))
            held.answer.feed += page.filter { !seen.contains($0.id) }
            held.answer.more = page.count == Self.feedPage
        }
    }

    // MARK: This week

    /// `WEEK_PAGE`, `WEEK_MAX_PAGES`.
    nonisolated static let weekPage = 50, weekPages = 8

    private var weekAsk: WeekAsk? {
        let blocks = blocks
        guard tab == .trackers, !blocks.hidden, !blocks.held else { return nil }
        let cal = cx.clock.cal
        return WeekAsk(viewer: cx.store.did, from: cal.dayKey(cal.startOfWeek(cx.clock.now())))
    }

    private func readWeek(_ ask: WeekAsk?) {
        guard let ask else {
            week = Week()
            return weekReads.drop()
        }
        guard week.ask != ask || week.isLoading || week.hasFailed else { return }
        week = Week(ask: ask, isLoading: true)
        let own = cx.store.ownBlockRead(), cal = cx.clock.cal
        let monday = Double(JSEpoch.ms(cal.startOfWeek(cx.clock.now())))
        weekReads.run(cx, proof: { !$0.items.isEmpty }, { [feed = cx.services.feed, did] in
            await Self.week(of: did, since: monday, cal: cal, viewer: ask.viewer, own.blockedDids, own.localOutgoing, feed)
        }) { [weak self] read in
            let since = read.items.filter { $0.date.map { !Analytics.precedes($0, ask.from) } ?? false }
            self?.week = Week(ask: ask, byTracker: FeedItem.entries(from: since), isPartial: read.isPartial, hasFailed: read.hasFailed)
        }
    }

    private struct WeekRead: Sendable { var items: [FeedItem] = [], isPartial = false, hasFailed = false }

    /// Their public activity until a page reaches back past Monday.
    @concurrent private static func week(of did: String, since monday: Double, cal: JSCalendar, viewer: String?, _ blocked: [String],
                                         _ localOutgoing: Bool, _ feed: FeedService) async -> WeekRead {
        var read = WeekRead(), before: String?
        let failure = HeardError()
        for page in 0 ..< weekPages {
            let got = await feed.loadUserFeed(did: did, viewerDid: viewer, blockedDids: blocked, localOutgoing: localOutgoing, limit: weekPage,
                                              before: before, onError: failure.note)
            read.items += got
            guard got.count == weekPage, let last = got.last, let cursor = last.indexedAt, !cursor.isEmpty else { break }
            if let at = JSDate.parseMs(cursor, cal: cal), at < monday { break }
            before = cursor
            read.isPartial = page == weekPages - 1
        }
        read.hasFailed = failure.failed
        return read
    }
}

/// Someone's followers, or whom they follow (13 §5.8; `Profile.jsx#PeopleList`).
@MainActor @Observable public final class PeopleListModel {
    /// One row: a name with nothing known of them is their DID's.
    public struct Row: Sendable, Hashable, Identifiable {
        public var did: String
        public var displayName: String
        public var handle: String
        public var avatar: String
        public var you: Bool
        public var id: String { did }

        public init(did: String, displayName: String, handle: String, avatar: String, you: Bool) {
            self.did = did
            self.displayName = displayName
            self.handle = handle
            self.avatar = avatar
            self.you = you
        }
    }

    public let profile: ProfileModel
    public let isFollowing: Bool
    @ObservationIgnored private let cx: SocialContext
    @ObservationIgnored private let blocks: BlocksModel
    @ObservationIgnored private lazy var names = PeopleNamesModel(cx) { [weak self] in self?.dids ?? [] }
    /// Whom your own following has shown this visit: an Unfollow turns the
    /// button and leaves the row.
    @ObservationIgnored private var shown: [String] = []

    /// - Parameter following: whom they follow, rather than who follows them.
    public init(_ cx: SocialContext, did: String, following: Bool, hint: ActorSummary? = nil) {
        self.cx = cx
        isFollowing = following
        profile = ProfileModel(cx, did: did, tab: following ? .following : .followers, hint: hint)
        blocks = BlocksModel(cx)
    }

    public var list: ProfilePage.People { ProfilePage.People(following: isFollowing, mine: profile.isMe) }

    /// Without anyone either side of a block with you.
    private var dids: [String] {
        let both = blocks.both
        let all: [String]
        if list.fromStore {
            shown = ProfilePage.keeping(shown, cx.store.graph.follows)
            all = shown
        } else {
            all = isFollowing ? profile.followingDids : profile.followerDids
        }
        return all.filter { !both.contains($0) }
    }

    public var rows: [Row] {
        dids.map { did in
            let person = names.person(did), you = did == cx.store.did, me = you ? cx.me() : nil
            return Row(did: did, displayName: person.displayName.isEmpty ? me?.displayName ?? "" : person.displayName,
                       handle: person.handle.isEmpty ? me?.handle ?? "" : person.handle, avatar: person.avatar, you: you)
        }
    }

    /// What it draws when no block hides it (`profile.blocks.hidden`).
    public var state: ProfilePage.PeopleState {
        let name = profile.profile.displayName
        return ProfilePage.people(list, blocks: profile.blocks, count: dids.count, loading: profile.isLoading, failed: profile.failed.people,
                                  trust: profile.trust, online: cx.sync.online,
                                  sayName: !name.isEmpty ? name : profile.handle.isEmpty ? "" : "@\(profile.handle)")
    }

    public func start() {
        blocks.start()
        profile.start()
        names.start()
    }

    public func stop() {
        names.stop()
        profile.stop()
        blocks.stop()
    }

    public func retry() { profile.retry() }
}
