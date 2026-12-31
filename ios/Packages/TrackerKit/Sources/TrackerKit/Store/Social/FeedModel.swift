// The AppView's feeds, paged (docs/ios/port/13-screens-social-you.md §2.5;
// `src/hooks/useFeed.js`, `useFriendsCounts.js`). An empty page from an AppView
// that isn't live proves nothing; a page that failed says so and keeps what was
// shown.

import Foundation
import Observation

/// One of the feeds, newest first.
@MainActor @Observable final class FeedModel {
    enum Scope: Sendable { case global, following }

    /// `FEED_PAGE`: a full page has probably an older one behind it.
    nonisolated static let page = 40

    /// Which to read; nil reads none.
    @ObservationIgnored private let scope: @MainActor () -> Scope?
    /// Coming back online reads again even when the last read came back: what
    /// was logged meanwhile counts today.
    @ObservationIgnored private let readsOnReconnect: Bool
    @ObservationIgnored private let cx: SocialContext
    @ObservationIgnored private let watch = SocialWatch()
    @ObservationIgnored private let first = LatestRead()
    @ObservationIgnored private let older = LatestRead()

    private struct Subject: Hashable { var did: String?, scope: Scope }

    private var held: [FeedItem] = []
    /// Whose first page has come back.
    private var settledFor: Subject?
    /// What the last read was made with, once it has come back.
    @ObservationIgnored private var landed: Ask?
    private(set) var isLoading = false
    private(set) var isLoadingMore = false
    private var more = false
    private var failed = false
    private var olderFailed = false
    private var count = 0

    init(_ cx: SocialContext, readsOnReconnect: Bool = false, scope: @escaping @MainActor () -> Scope?) {
        self.cx = cx
        self.readsOnReconnect = readsOnReconnect
        self.scope = scope
    }

    private var subject: Subject? { scope().map { Subject(did: cx.store.did, scope: $0) } }

    /// A read of this scope has come back. Until then the last scope's items
    /// aren't shown for this one's.
    var isSettled: Bool { settledFor != nil && settledFor == subject }
    var items: [FeedItem] { isSettled ? held : [] }
    var hasMore: Bool { isSettled && more }
    /// The next older page can be asked for now, and hasn't just failed.
    var canReadOlder: Bool { hasMore && !isLoading && !olderFailed && held.last?.indexedAt?.isEmpty == false }
    /// The last first page didn't come back.
    var hasFailed: Bool { isSettled && failed }
    /// The last older one didn't: the same page can be asked for again.
    var hasOlderFailed: Bool { isSettled && olderFailed }
    /// How many accounts Following read; 0 for nobody followed yet.
    var followingCount: Int { isSettled ? count : 0 }

    /// Whom you follow and block here is part of what is asked, so a fresh one
    /// counts at once.
    private struct Ask: Equatable {
        var subject: Subject, followees: [String], blocked: [String]
    }

    private var ask: Ask? {
        subject.map { it in
            Ask(subject: it, followees: it.scope == .following ? cx.store.graph.follows : [],
                blocked: cx.store.graph.blocks)
        }
    }

    func start() {
        guard !watch.isRunning else { return }
        watch.follow({ [weak self] in self?.ask }) { [weak self] ask in
            guard let self else { return }
            // Shown again with nothing changed: what it holds stands.
            if let ask, ask == landed, isSettled, !failed { return }
            read(ask)
        }
        watch.whenBackOnline(cx.sync) { [weak self] in
            if let self, hasFailed || readsOnReconnect { read(ask) }
        }
    }

    func stop() {
        watch.stop()
        first.drop()
        older.drop()
        isLoading = false
        isLoadingMore = false
    }

    /// The first page again.
    func refresh() async { await read(ask)?.value }

    private struct Page: Sendable {
        var items: [FeedItem], followingCount: Int?, failed: Bool
    }

    private func page(_ ask: Ask, before: String?) -> @MainActor () async -> Page {
        let own = cx.store.ownBlockRead()
        return { [feed = cx.services.feed] in
            let failure = HeardError()
            switch ask.subject.scope {
            case .global:
                let items = await feed.loadGlobalFeed(viewerDid: ask.subject.did, blockedDids: own.blockedDids, localOutgoing: own.localOutgoing,
                                                      limit: Self.page, before: before, onError: failure.note)
                return Page(items: items, followingCount: nil, failed: failure.failed)
            case .following:
                let read = await feed.loadFollowingFeed(did: ask.subject.did, followees: ask.followees, blockedDids: own.blockedDids,
                                                        localOutgoing: own.localOutgoing, limit: Self.page, before: before, onError: failure.note)
                return Page(items: read.items, followingCount: read.followingCount, failed: failure.failed)
            }
        }
    }

    @discardableResult private func read(_ ask: Ask?) -> Task<Void, Never>? {
        older.drop()
        isLoadingMore = false
        guard let ask else {
            first.drop()
            isLoading = false
            return nil
        }
        isLoading = true
        landed = nil
        return first.run(cx, proof: { !$0.items.isEmpty }, page(ask, before: nil)) { [weak self] page in
            guard let self else { return }
            if settledFor != ask.subject {
                (held, more, count) = ([], false, 0)
                settledFor = ask.subject
            }
            isLoading = false
            (failed, olderFailed) = (page.failed, false)
            landed = ask
            if let count = page.followingCount { self.count = count }
            // A refresh that failed keeps what was shown.
            if !page.failed || held.isEmpty {
                held = page.items
                // One asked for meanwhile is of the list that went: it would leave a gap.
                older.drop()
                isLoadingMore = false
            }
            if !page.failed { more = page.items.count == Self.page }
        }
    }

    /// The page before the last one held, without the items already here.
    func loadMore() {
        guard isSettled, !isLoadingMore, let ask, let cursor = held.last?.indexedAt, !cursor.isEmpty else { return }
        isLoadingMore = true
        older.run(cx, page(ask, before: cursor)) { [weak self] page in
            guard let self else { return }
            isLoadingMore = false
            olderFailed = page.failed
            guard !page.failed else { return }
            let seen = Set(held.map(\.id))
            held += page.items.filter { !seen.contains($0.id) }
            more = page.items.count == Self.page
        }
    }
}

/// The likes and replies of entries that came without any: a check-in's other
/// entries on its own page.
@MainActor @Observable public final class FriendsCountsModel {
    public var items: [FeedItem]

    @ObservationIgnored private let cx: SocialContext
    @ObservationIgnored private let watch = SocialWatch()
    @ObservationIgnored private let reads = LatestRead()
    private var held: (ask: Ask, counts: [String: ItemCounts])?

    private struct Ask: Equatable { var did: String?, uris: [String] }

    public init(_ cx: SocialContext, items: [FeedItem] = []) {
        self.cx = cx
        self.items = items
    }

    private var ask: Ask? {
        guard cx.appView.configured else { return nil }
        let uris = Set(items.lazy.filter { FriendsFeed.answerableItem($0) && !FriendsFeed.hasCounts($0) }.compactMap(\.uri))
            .filter { !$0.isEmpty && !SpaceURI.isSpace($0) }
        return uris.isEmpty ? nil : Ask(did: cx.store.did, uris: uris.sorted(by: Analytics.precedes))
    }

    /// By entry URI, for `FriendsFeed.withCounts`.
    public var counts: [String: ItemCounts] { held.flatMap { $0.ask == ask ? $0.counts : nil } ?? [:] }
    /// False while they are read, offline, and after a read that failed: its 0
    /// would be a figure nobody knows.
    public var isReady: Bool { ask == nil || held?.ask == ask }

    private struct Due: Equatable { var ask: Ask?, online: Bool }

    public func start() {
        guard !watch.isRunning else { return }
        watch.follow({ [weak self] in self.map { Due(ask: $0.ask, online: $0.cx.sync.online) } }) { [weak self] due in
            guard let self else { return }
            guard let ask = due?.ask, due?.online == true else { return reads.drop() }
            let own = cx.store.ownBlockRead()
            reads.run(cx, proof: { $0?.values.contains { $0.likeCount > 0 || $0.commentCount > 0 } ?? false }, { [feed = cx.services.feed] in
                let failure = HeardError()
                let rows = await ask.uris.inParallel { uri in
                    let read = await feed.loadEngagement(subjectUri: uri, viewerDid: ask.did, blockedDids: own.blockedDids,
                                                         localOutgoing: own.localOutgoing, onError: failure.note)
                    return (uri, ItemCounts(likeCount: read.likeCount, likedByMe: read.likedByMe, commentCount: read.comments.count))
                }
                return failure.failed ? nil : Dictionary(rows, uniquingKeysWith: { $1 })
            }) { [weak self] counts in
                if let counts { self?.held = (ask, counts) }
            }
        }
    }

    public func stop() {
        watch.stop()
        reads.drop()
    }
}
