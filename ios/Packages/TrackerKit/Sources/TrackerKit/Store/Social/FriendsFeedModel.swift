// Friends' feed (docs/ios/port/13-screens-social-you.md §2.5; `src/hooks/
// useFriendsFeed.js`): the AppView's Following or All as one card per person
// per check-in, with your own public check-ins among All's from this device,
// and whether each card may be liked and answered.

import Foundation
import Observation

/// A card and whether you may like and answer it.
public struct GatedCard: Sendable, Hashable, Identifiable {
    public var card: FeedCardModel
    public var gate: CardGate
    public var id: String { card.id }

    public init(card: FeedCardModel, gate: CardGate) {
        self.card = card
        self.gate = gate
    }
}

@MainActor @Observable public final class FriendsFeedModel {
    public enum Scope: String, Sendable, CaseIterable { case following, all }

    /// `OWN_DAYS`: how far back your own entries reach before Show older, and
    /// how much further each press goes.
    public static let ownDays = 7
    private static let day = 86_400_000.0

    /// A switch of scope starts over.
    public var scope: Scope {
        didSet { if scope != oldValue { ownDays = Self.ownDays } }
    }

    @ObservationIgnored private let cx: SocialContext
    @ObservationIgnored private let feed: FeedModel
    @ObservationIgnored private let watch = SocialWatch()
    private var ownDays = FriendsFeedModel.ownDays
    /// The entries already shown as a card's lead. They keep their cards, so
    /// Show older or a refresh never moves a like's target or an open thread.
    @ObservationIgnored private var leads: Set<String> = []
    /// Your trackers with a check-in on the page that this model has seen in the
    /// store: only one of these can be deleted. One made on another device since
    /// the last load is only not here yet.
    @ObservationIgnored private var known: Set<String> = []

    /// A box, so that the feed inside can ask which scope this one shows.
    @MainActor private final class Asked { weak var model: FriendsFeedModel? }

    public init(_ cx: SocialContext, scope: Scope = .following) {
        self.cx = cx
        self.scope = scope
        let asked = Asked()
        feed = FeedModel(cx) { asked.model.flatMap { cx.appView.configured ? $0.scope == .all ? .global : .following : nil } }
        asked.model = self
    }

    public func start() {
        guard !watch.isRunning else { return }
        feed.start()
        // Other people's check-ins, off their own hosts: the AppView has none.
        watch.follow({ [weak self] in self.map { $0.isSettled ? $0.merged.items : [] } ?? [] }) { [weak self] items in
            guard let self, !items.isEmpty else { return }
            cx.caches.occurrences.want(for: items, viewerDid: cx.store.did)
        }
        watch.follow({ [weak self] in self.map { $0.allGone && $0.feed.canReadOlder && !$0.feed.isLoadingMore } ?? false }) { [weak self] reads in
            if reads { self?.feed.loadMore() }
        }
        readOnAgain()
        watch.whenBackOnline(cx.sync) { [weak self] in self?.readOnAgain() }
        watch.follow({ [weak self] in self?.edgesWanted ?? [] }) { [weak self] owners in
            guard let self, let viewer = cx.store.did else { return }
            for owner in owners { Task { [caches = cx.caches] in await caches.edges.read(viewer: viewer, owner: owner) } }
        }
    }

    public func stop() {
        watch.stop()
        feed.stop()
    }

    // MARK: The items

    /// Your own public entries as this device has them.
    @ObservationIgnored private lazy var own = OwnFeedItems(cx)

    /// `app`: what is left of the AppView's own rows.
    private struct Merged { var items: [FeedItem], app: [FeedItem], ownOlder: Bool }
    private struct MergeKey: Equatable {
        var app: [FeedItem], hasMore: Bool, blocked: Set<String>, did: String?, gone: Set<String>, own: [FeedItem]?, ownDays: Int, minute: Int
        /// What a moderator's own actions took down (web D-64).
        var staff = StandingIndex.empty
    }
    @ObservationIgnored private let mergedOnce = Memo<MergeKey, Merged>()

    /// Your trackers among the page's that are deleted or no longer on your
    /// profile: each takes what the page already held of it (D-38), before the
    /// AppView has heard. By the tracker alone: a check-in just taken off by
    /// itself keeps its card, and its way back.
    private var goneFromProfile: Set<String> {
        let store = cx.store
        guard let did = store.did else { return [] }
        return Set(feed.items.lazy.filter { $0.actorDid == did }.compactMap(\.trackerUri)).filter { uri in
            guard let tracker = store.tracker(byUri: uri) else { return store.isTrackerGone(uri) && known.contains(uri) }
            known.insert(uri)
            return !FeedItem.isPublic(tracker.value)
        }
    }

    private var merged: Merged {
        let now = JSEpoch.ms(cx.clock.now()), cal = cx.clock.cal
        // The page held from the scope before isn't this one's: `feed.items` is empty until its own lands.
        let key = MergeKey(app: feed.items, hasMore: feed.hasMore, blocked: cx.store.graph.allBlocks, did: cx.store.did, gone: goneFromProfile,
                           own: scope == .all ? own.items : nil, ownDays: ownDays, minute: Int(now) / 60_000, staff: cx.staffIndex)
        return mergedOnce.value(for: key) {
            // A moderator's own actions leave the feed as they are done.
            let app = Moderator.itemsShown(key.app.filter { item in
                !key.blocked.contains(item.actorDid ?? "") && !(item.actorDid == key.did && item.trackerUri.map(key.gone.contains) ?? false)
            }, key.staff, viewerDid: key.did).map(FriendsFeed.decorateAppItem)
            guard let own = key.own else { return Merged(items: app, app: app, ownOlder: false) }
            func time(_ item: FeedItem) -> Double { FriendsFeed.itemTime(item, cal: cal) ?? 0 }
            // Yours reach as far back as the AppView's pages do, so no gap opens
            // between them, else the last `ownDays` days.
            let oldest = app.map { FriendsFeed.itemTime($0, cal: cal) ?? Double(now) }.min()
            let floor = Double(now) - Double(key.ownDays) * Self.day
            let cutoff = key.hasMore ? oldest ?? floor : min(floor, oldest ?? floor)
            var mine: [FeedItem] = [], older = false
            for item in own { if time(item) >= cutoff { mine.append(item) } else { older = true } }
            return Merged(items: FriendsFeed.mergeOwnItems(app, mine), app: app, ownOlder: !key.hasMore && older)
        }
    }

    // MARK: The cards

    private struct ClusterKey: Equatable {
        var items: [FeedItem], did: String?, checkins: JSONObject?, records: [RepoRecord], theirs: Int
    }
    @ObservationIgnored private let clusteredOnce = Memo<ClusterKey, [FeedCardModel]>()

    private var clustered: [FeedCardModel] {
        let store = cx.store, cal = cx.clock.cal, occurrences = cx.caches.occurrences
        let key = ClusterKey(items: merged.items, did: store.did, checkins: store.checkins?.value, records: store.checkinRecords,
                             theirs: occurrences.version)
        return clusteredOnce.value(for: key) {
            let records = key.records.map { OccurrenceRecord(uri: $0.uri, rkey: $0.rkey, value: $0.value) }
            let mine = FriendsFeed.occurrenceIndex(records: records, config: key.checkins.map(CheckinsValue.init(raw:)), model: CheckinModel(cal: cal))
            let cards = FriendsFeed.clusterItems(key.items, occurrenceOf: { item in
                key.did != nil && item.actorDid == key.did ? mine(item) : occurrences.occurrence(of: item, viewerDid: key.did)
            }, leads: leads, cal: cal)
            leads.formUnion(cards.compactMap { $0.lead.uri }.filter { !$0.isEmpty })
            return cards
        }
    }

    /// The owners whose follow of you a card's gate turns on.
    private var edgesWanted: [String] {
        let store = cx.store
        guard let viewer = store.did, cx.appView.configured else { return [] }
        return Set(clustered.compactMap { card in
            guard let owner = card.actorDid, !owner.isEmpty, owner != viewer else { return nil }
            return FriendsFeed.cardGate(card, viewerDid: viewer, follows: { $0.map(store.isFollowing) ?? false }).needsEdge ? owner : nil
        }).sorted(by: Analytics.precedes)
    }

    /// The cards to show, newest first. One that holds only a recorded "No" is
    /// left out.
    public var cards: [GatedCard] {
        let store = cx.store, now = cx.clock.now(), cal = cx.clock.cal, locale = cx.clock.locale
        let viewer = store.did, own = store.ownGraph(.follow), units = store.unitsViewer
        return clustered.compactMap { card in
            guard FriendsFeed.cardWords(card, now: now, cal: cal, locale: locale, viewer: units).shown else { return nil }
            let edge = viewer.flatMap { viewer in card.actorDid.flatMap { cx.caches.edges.ownerFollowsViewer(viewer: viewer, owner: $0) } }
            return GatedCard(card: card, gate: FriendsFeed.cardGate(card, viewerDid: viewer, follows: { $0.map(store.isFollowing) ?? false },
                                                                    edge: edge, own: own))
        }
    }

    // MARK: What the page says

    public var isConfigured: Bool { cx.appView.configured }
    public var isLive: Bool { cx.appView.live }
    public var isOnline: Bool { cx.sync.online }

    /// The scope's first read has come back: until then the page shows its
    /// loading shape, never your own cards alone.
    public var isSettled: Bool {
        !isConfigured || (feed.isSettled && !(allGone && !feed.hasFailed && !feed.hasOlderFailed
            && (feed.canReadOlder || (feed.hasMore && feed.isLoading))))
    }
    /// Nothing the pages held can be shown, as when it all went from your profile:
    /// the ones before them are read before the page says there is nothing. Of the
    /// AppView's rows alone: one of yours from this device is newer or older than
    /// what other people have on the page before.
    private var allGone: Bool { !feed.items.isEmpty && drawsNothing(merged.app) }
    /// A "No" alone is no card (`cardWords`' `shown`).
    private func drawsNothing(_ items: [FeedItem]) -> Bool {
        let locale = cx.clock.locale, viewer = cx.store.unitsViewer
        return !items.contains { FriendsFeed.itemReading($0, locale: locale, viewer: viewer) != nil }
    }
    /// The older page that didn't come, asked for again: on the way back here, or
    /// back online. Not beside a first page, which clears it as it lands.
    private func readOnAgain() {
        if allGone, feed.hasOlderFailed, !feed.hasFailed, !feed.isLoading { feed.loadMore() }
    }
    /// The first page is being read again, or the older one whose failure is the
    /// page's own.
    public var isRefreshing: Bool { isSettled && (feed.isLoading || (feed.isLoadingMore && hasFailed && drawsNothing(merged.items))) }
    /// An older page that failed is the page's own failure when nothing is left
    /// over it; under a card, Show older says so.
    public var hasFailed: Bool { feed.hasFailed || (feed.hasOlderFailed && allGone && drawsNothing(merged.items)) }
    public var isLoadingMore: Bool { feed.isLoadingMore }
    /// The last older page didn't come back.
    public var hasOlderFailed: Bool { feed.hasOlderFailed }
    public var hasMore: Bool { isSettled && (feed.hasMore || merged.ownOlder) }
    /// The next older page is the AppView's; otherwise it is your own, which
    /// reads offline.
    public var moreNeedsNet: Bool { feed.hasMore }
    /// How many accounts Following read; while it is dark, how many you follow.
    public var followingCount: Int { isConfigured ? feed.followingCount : cx.store.graph.follows.count }
    /// All shows nobody else's: the AppView is dark, or came back with nothing.
    public var isOwnOnly: Bool { scope == .all && isSettled && !hasFailed && feed.items.isEmpty }

    public func refresh() async { await feed.refresh() }

    /// Show older: the AppView's next page, or a week more of your own.
    public func loadMore() {
        if feed.hasMore { feed.loadMore() } else if merged.ownOlder { ownDays += Self.ownDays }
    }
}

/// `useOwnItems`: your public entries as feed items, with what the store knows
/// of them. Never one in a space.
@MainActor final class OwnFeedItems {
    private struct Key: Equatable {
        var trackers: [RepoRecord], entries: [String: [RepoRecord]], did: String, handle: String?, name: String, avatar: String,
            engagement: String
    }

    private let cx: SocialContext
    private let made = Memo<Key, [FeedItem]>()

    init(_ cx: SocialContext) { self.cx = cx }

    var items: [FeedItem] {
        let store = cx.store
        guard let did = store.did else { return [] }
        let me = cx.me(), handle = me?.handle.flatMap { $0.isEmpty ? nil : $0 }
        let name = EffectiveProfile.resolve(store.profile.map { ProfileValue(raw: $0.value) }, session: me).displayName
        let key = Key(trackers: store.trackers, entries: store.entriesByTracker, did: did, handle: handle, name: name, avatar: me?.avatar ?? "",
                      engagement: store.defaultEngagement)
        return made.value(for: key) {
            let shown = key.trackers.filter { store.spaceOf($0) == nil }
            let byUri = Dictionary(shown.map { ($0.uri, TrackerValue(raw: $0.value)) }, uniquingKeysWith: { $1 })
            return FeedItem.mine(trackers: shown, entriesByTracker: key.entries, did: did, handle: handle, now: cx.clock.now()).compactMap { item in
                Self.decorated(item, key.name, key.avatar, did, tracker: item.trackerUri.flatMap { byUri[$0] }, engagement: key.engagement)
            }
        }
    }

    /// An entry with your name, its tracker's colour and gate; nil for a step.
    static func decorated(_ item: FeedItem, _ name: String, _ avatar: String, _ did: String, tracker: TrackerValue?, engagement: String) -> FeedItem? {
        guard item.type == .entry else { return nil }
        var item = item
        // One just logged has no address until the next load.
        let known = item.entry.flatMap { $0.uri.isEmpty ? nil : $0.uri }
        guard let uri = known ?? item.rkey.flatMap({ $0.isEmpty ? nil : "at://\(did)/\(TrackerCollection.entry.nsid)/\($0)" }) else { return nil }
        item.uri = uri
        item.id = uri
        item.actorName = name
        item.actorAvatar = avatar
        return FriendsFeed.decorateOwnItem(item, tracker: tracker, defaultEngagement: engagement)
    }
}

/// The people you follow who logged something today, for Home's strip and rail
/// card (`useHomeFriends.js`).
@MainActor @Observable public final class HomeFriendsModel {
    @ObservationIgnored private let cx: SocialContext
    @ObservationIgnored private let feed: FeedModel

    public init(_ cx: SocialContext) {
        self.cx = cx
        feed = FeedModel(cx, readsOnReconnect: true) { cx.appView.configured && !cx.store.graph.follows.isEmpty ? .following : nil }
    }

    public func start() { feed.start() }
    public func stop() { feed.stop() }

    /// What the people you follow shared lately, newest first. Whoever you
    /// block goes at once, whether or not the read that leaves them out comes
    /// back.
    public var items: [FeedItem] {
        let blocked = cx.store.graph.allBlocks
        return blocked.isEmpty ? feed.items : feed.items.filter { !blocked.contains($0.actorDid ?? "") }
    }
    public var isConfigured: Bool { cx.appView.configured }
    /// An empty day means no one checked in only once it is.
    public var isLive: Bool { cx.appView.live }
    public var isOnline: Bool { cx.sync.online }
    public var followingCount: Int { cx.store.graph.follows.count }
    public var isLoading: Bool { feed.isLoading }
    public var hasFailed: Bool { feed.hasFailed }
    public func retry() async { await feed.refresh() }
}
