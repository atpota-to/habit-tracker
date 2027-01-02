// The activity page's model (docs/ios/port/13-screens-social-you.md §2.8;
// `src/screens/friends/Activity.jsx`): the entry its address names, who is
// either side of a block, and the likes and replies of the rest of its card.
// `ActivityPage` has the rules; the thread under the card is `ThreadModel`'s.

import Foundation
import Observation

@MainActor @Observable public final class ActivityPageModel {
    public let uri: String

    @ObservationIgnored private let cx: SocialContext
    @ObservationIgnored private let did: String
    /// The card it was opened from.
    @ObservationIgnored private let given: FeedCardModel?
    @ObservationIgnored private let read: ActivityItemModel
    @ObservationIgnored private let blocks: BlocksModel
    /// Whether a moderator hid it or its tracker, or stopped showing its owner (web D-66).
    @ObservationIgnored private let taken: TakenDownModel
    @ObservationIgnored private let counts: FriendsCountsModel
    @ObservationIgnored private let watch = SocialWatch()
    @ObservationIgnored private let own: OwnFeedItems

    /// - Parameters:
    ///   - uri: the entry's address, public or in a space.
    ///   - given: the feed's card, whose lead is this entry.
    public init(_ cx: SocialContext, uri: String, given: FeedCardModel? = nil) {
        self.cx = cx
        self.uri = uri
        self.given = given
        let at = Permalinks.splitAtUri(uri)
        let named = at?.did ?? ""
        did = named
        let read = ActivityItemModel(cx, did: named, rkey: at?.rkey ?? "", uri: uri, given: given?.lead)
        self.read = read
        blocks = BlocksModel(cx)
        // The page reads it from its owner's own server, so the index is
        // asked. Never about your own (`ModeratedReads.keys`).
        taken = TakenDownModel(cx) {
            let item = read.item
            return TakenDownModel.Asked(did: item?.actorDid.flatMap { $0.isEmpty ? nil : $0 } ?? named, uris: [uri] + [item?.trackerUri].compactMap { $0 })
        }
        counts = FriendsCountsModel(cx)
        own = OwnFeedItems(cx)
    }

    public func start() {
        guard !watch.isRunning else { return }
        read.start()
        blocks.start()
        taken.start()
        counts.start()
        watch.follow({ [weak self] in self?.base.map { card in card.items.filter { $0.uri != card.lead.uri } } ?? [] }) { [weak self] others in
            self?.counts.items = others
        }
    }

    public func stop() {
        watch.stop()
        read.stop()
        blocks.stop()
        taken.stop()
        counts.stop()
    }

    // MARK: The card

    private var owner: String { read.item?.actorDid.flatMap { $0.isEmpty ? nil : $0 } ?? did }
    private var isMine: Bool { cx.store.did.map { !$0.isEmpty && $0 == owner } ?? false }

    private struct Key: Equatable {
        var item: FeedItem?, isMine: Bool, trackers: [RepoRecord], own: [FeedItem], checkins: JSONObject?, records: [RepoRecord],
            handle: String?, avatar: String?, profile: JSONObject?, engagement: String
    }
    @ObservationIgnored private let baseOnce = Memo<Key, FeedCardModel?>()

    private var base: FeedCardModel? {
        guard let item = read.item else { return nil }
        let store = cx.store, me = cx.me(), cal = cx.clock.cal, isMine = isMine
        let key = Key(item: item, isMine: isMine, trackers: isMine ? store.trackers : [], own: isMine && given == nil ? own.items : [],
                      checkins: isMine ? store.checkins?.value : nil, records: isMine ? store.checkinRecords : [],
                      handle: me?.handle, avatar: me?.avatar, profile: store.profile?.value, engagement: store.defaultEngagement)
        return baseOnce.value(for: key) {
            guard key.isMine else { return ActivityPage.card(item, given: given, mine: nil, cal: cal) }
            let profile = EffectiveProfile.resolve(key.profile.map(ProfileValue.init(raw:)), session: me)
            let occurrenceOf = FriendsFeed.occurrenceIndex(
                records: key.records.map { OccurrenceRecord(uri: $0.uri, rkey: $0.rkey, value: $0.value) },
                config: key.checkins.map(CheckinsValue.init(raw:)), model: CheckinModel(cal: cal))
            let mine = ActivityPage.Mine(name: profile.displayName, avatar: key.avatar ?? "", trackers: key.trackers,
                                         defaultEngagement: key.engagement, items: key.own, occurrenceOf: { occurrenceOf($0) })
            return ActivityPage.card(item, given: given, mine: mine, cal: cal)
        }
    }

    /// The other entries' counts are in; until then the card's figures would be
    /// smaller than the feed's.
    public var areCountsReady: Bool { counts.isReady }

    // MARK: What the page shows

    public var state: ActivityPage.State {
        let store = cx.store, viewer = store.did, item = read.item, isMine = isMine
        let card = base.map { base in
            var card = base
            card.items = FriendsFeed.withCounts(base.items, counts: counts.counts)
            card.lead = card.items.first { $0.uri == base.lead.uri } ?? base.lead
            return GatedCard(card: card, gate: FriendsFeed.cardGate(card, viewerDid: viewer, follows: { $0.map(store.isFollowing) ?? false },
                                                                    own: store.ownGraph(.follow)))
        }
        return ActivityPage.state(
            card: card, isMine: isMine, youBlocked: store.isBlocked(owner), blocks: isMine ? BlockSet.BlockedBy() : blocks.blockedBy(owner),
            taken: isMine ? .nothing : taken.state, own: store.ownGraph(.block, fresh: true), signedIn: viewer?.isEmpty == false,
            person: PersonRef(did: owner, handle: item?.actorHandle, name: item?.actorName), isLoading: read.isLoading,
            hasFailed: read.hasFailed, online: cx.sync.online)
    }

    public var title: String { ActivityPage.title(state, viewerDid: cx.store.did) }

    /// Whether what Try again reads is being read.
    public func isBusy(_ again: ActivityPage.Again) -> Bool {
        switch again {
        case .blocks: blocks.blockedBy(owner).with(taken.state).busy
        case .item: read.isRetrying
        }
    }

    public func retry(_ again: ActivityPage.Again) {
        switch again {
        case .blocks:
            blocks.retry()
            taken.retry()
        case .item: read.retry()
        }
    }

    /// What the page that stands in its place is of, once it is taken down.
    public var takenTarget: ReportTarget {
        let item = read.item
        return ReportTarget(type: ReportType.entry.rawValue, did: owner, uri: uri, handle: item?.actorHandle, name: item?.actorName)
    }

    /// Unblock, on the page of someone you blocked.
    public func unblock() {
        guard case .blockedByYou(let who) = state else { return }
        blocks.unblock(owner, who: who)
    }
}

public extension ThreadModel {
    /// What the card over it shows of it too.
    var word: ThreadWord {
        let gate = gate
        return ThreadWord(allowed: gate.allowed, ready: gate.ready, reason: gate.reason, liked: isLiked, likeCount: likeCount,
                          replies: replies.count, loaded: isLoaded, failed: hasFailed, readOnline: wasReadOnline)
    }
}
