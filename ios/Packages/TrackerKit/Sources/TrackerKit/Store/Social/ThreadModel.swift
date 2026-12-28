// One entry's thread: its likes, its replies, and whether you may add to them
// (docs/ios/port/13-screens-social-you.md §2.7; `src/hooks/useThread.js`). The
// gate is `ThreadGate`'s; the AppView's word on an entry is read here.

import Foundation
import Observation

@MainActor @Observable public final class ThreadModel {
    public let uri: String
    /// The entry as a feed item, once it is known: who owns it, its tracker's
    /// mode, and whether it is a clock still running.
    public var item: FeedItem?

    @ObservationIgnored private let cx: SocialContext
    @ObservationIgnored private let watch = SocialWatch()
    @ObservationIgnored private let reads = LatestRead()
    @ObservationIgnored private let edgeReads = LatestRead()
    private var held = Held()
    private var edge: ThreadGate.Edge?
    private var tries = 0

    private struct Held {
        /// Whose read it is; nil before the first.
        var did: String??
        var counts = EngagementCounts()
        var loaded = false, failed = false, readOnline = false, reading = false
    }

    public init(_ cx: SocialContext, uri: String, item: FeedItem? = nil) {
        self.cx = cx
        self.uri = uri
        self.item = item
    }

    private var isRead: Bool { held.did.map { $0 == cx.store.did } ?? false }

    /// A running clock and anything in a space take no likes or replies, so
    /// nothing is asked of them.
    private var isAsked: Bool { !uri.isEmpty && item?.live != true && !SpaceURI.isSpace(uri) }

    // MARK: The gate

    public var gate: ThreadGate {
        let store = cx.store, owner = item?.actorDid
        return ThreadGate(uri: uri, item: item, viewerDid: store.did, blockedOwner: owner.map(store.isBlocked) ?? false,
                          follows: owner.map(store.isFollowing) ?? false, own: store.ownGraph(.follow), edge: edge)
    }

    // MARK: What it holds

    /// The read for this entry has come back. Until it has, the figures are
    /// only your own.
    public var isLoaded: Bool { isRead && held.loaded }
    /// It came back with a like or a reply.
    public var hasFound: Bool { isLoaded && !held.failed && (held.counts.likeCount > 0 || !held.counts.comments.isEmpty) }
    /// It didn't come back, which isn't nobody answering.
    public var hasFailed: Bool { isLoaded && held.failed }
    /// The one that landed was made online, so its figures stand while the
    /// device is offline afterwards.
    public var wasReadOnline: Bool { isLoaded && held.readOnline }
    public var isRetrying: Bool { isLoaded && held.reading }

    private var likes: (liked: Bool, count: Int) {
        let store = cx.store, counts = isRead ? held.counts : EngagementCounts()
        let known = Engagement.likeCountWithLocal(likeCount: counts.likeCount, likedByMe: counts.likedByMe, uri: uri, likes: store.likes,
                                                  known: store.ownRecords == .known, unliked: cx.caches.unliked.uris)
        return (known.liked, known.count)
    }

    public var isLiked: Bool { likes.liked }
    /// With your own fresh tap in it, counted once.
    public var likeCount: Int { likes.count }

    /// The AppView's, then yours it hasn't indexed yet.
    public var replies: [ThreadComment] {
        let did = cx.store.did, blocked = cx.store.graph.allBlocks
        let read = isRead ? held.counts.comments : []
        let indexed = Set(read.map(\.uri).filter { !$0.isEmpty })
        return read.filter { $0.did.isEmpty || $0.did == did || !blocked.contains($0.did) }
            + cx.caches.repliesKept.replies(did: did, to: uri).filter { $0.uri.isEmpty || !indexed.contains($0.uri) }
    }

    // MARK: Reading

    private struct Ask: Equatable { var did: String?, isAsked: Bool, tries: Int }

    public func start() {
        guard !watch.isRunning, !uri.isEmpty else { return }
        watch.follow({ [weak self] in self.map { Ask(did: $0.cx.store.did, isAsked: $0.isAsked, tries: $0.tries) } }) { [weak self] ask in
            if let ask { self?.read(ask) }
        }
        watch.follow({ [weak self] in self.flatMap { $0.isAsked ? $0.gate.edgeKey : nil } }) { [weak self] key in
            self?.readEdge(key)
        }
        watch.whenBackOnline(cx.sync) { [weak self] in
            if self?.hasFailed == true { self?.retry() }
        }
    }

    public func stop() {
        watch.stop()
        reads.drop()
        edgeReads.drop()
        held.reading = false
    }

    /// Reads it again, keeping what it shows.
    public func retry() { tries += 1 }

    private func read(_ ask: Ask) {
        if isRead { held.reading = true } else { held = Held(did: .some(ask.did)) }
        guard ask.isAsked else {
            held.reading = false
            return reads.drop()
        }
        let own = cx.store.ownBlockRead(), online = cx.sync.online
        reads.run(cx, proof: { ($0?.likeCount ?? 0) > 0 || $0?.comments.isEmpty == false }, { [cx, uri] () -> EngagementCounts? in
            let failure = HeardError()
            let counts = await cx.services.feed.loadEngagement(subjectUri: uri, viewerDid: ask.did, blockedDids: own.blockedDids,
                                                               localOutgoing: own.localOutgoing, onError: failure.note)
            return failure.failed ? nil : counts
        }) { [weak self] counts in
            guard let self else { return }
            held.loaded = true
            held.reading = false
            held.failed = counts == nil
            // A read that failed keeps what an earlier one showed.
            guard let counts else { return }
            held.counts = counts
            held.readOnline = online
        }
    }

    /// The owner's follow of you, only when the gate turns on it.
    private func readEdge(_ key: String?) {
        guard let key, let viewer = cx.store.did, let owner = item?.actorDid else { return edgeReads.drop() }
        edgeReads.run(cx, { [cx] () -> Bool? in
            let failure = HeardError()
            let edge = await cx.services.feed.loadRelationship(viewerDid: viewer, ownerDid: owner, onError: failure.note)
            return failure.failed ? nil : edge.ownerFollowsViewer
        }) { [weak self] follows in
            self?.edge = ThreadGate.Edge(key: key, ownerFollowsViewer: follows)
        }
    }

    // MARK: Answering

    /// Says why instead, where you may not.
    private func isOpen(_ gate: ThreadGate) -> Bool {
        if !gate.allowed { cx.toasts.push(gate.reason.isEmpty ? ThreadGate.limited : gate.reason, .info) }
        return gate.allowed
    }

    public func toggleLike() {
        guard let owner = item?.actorDid, !owner.isEmpty, cx.store.did != nil, isOpen(gate) else { return }
        if isLiked {
            cx.caches.unliked.unlike(uri, in: cx.store)
        } else {
            cx.store.likeSubject(subjectUri: uri, subjectDid: owner, subjectCollection: FeedService.subjectCollection)
        }
    }

    /// Posts a reply, which rides the outbox and shows at once.
    ///
    /// - Returns: false when nothing was posted.
    @discardableResult public func reply(_ raw: String) -> Bool {
        let text = JSText.trim(raw)
        guard !text.isEmpty, let owner = item?.actorDid, !owner.isEmpty, let did = cx.store.did, isOpen(gate) else { return false }
        guard let posted = cx.store.postComment(subjectUri: uri, subjectDid: owner, subjectCollection: FeedService.subjectCollection,
                                                text: text) else { return false }
        cx.caches.repliesKept.keep(ThreadComment(uri: posted.uri, did: did, handle: cx.me()?.handle, text: text,
                                                 createdAt: ISOTime.string(cx.clock.now())), did: did, on: uri)
        return true
    }
}
