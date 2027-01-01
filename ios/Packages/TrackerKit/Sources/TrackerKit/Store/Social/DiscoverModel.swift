// Discover: other people's public trackers, each a Track this too away
// (docs/ios/port/13-screens-social-you.md §2.10; `src/hooks/
// useFriendsDiscover.js`). The AppView is asked by substrate; which of the
// kinds a row is, the app tells.

import Foundation
import Observation

@MainActor @Observable public final class DiscoverModel {
    /// `DISCOVER_PAGE`.
    nonisolated public static let page = 60
    /// `SEARCH_DELAY`: how long the search waits after a keystroke.
    nonisolated static let searchDelay: Duration = .milliseconds(300)

    public enum Status: Sendable, Hashable {
        /// No AppView is set.
        case dark
        /// No connection, and nothing held for this question.
        case offline
        case loading, ready
        /// The list didn't come back.
        case failed
    }

    /// What the field holds.
    public var search = "" { didSet { typed() } }
    /// One of `FriendsProfile.discoverKinds`' values.
    public var kind = "all"
    public var sort: DiscoverySort = .popular

    @ObservationIgnored private let cx: SocialContext
    @ObservationIgnored private let blocks: BlocksModel
    @ObservationIgnored private let watch = SocialWatch()
    @ObservationIgnored private let reads = LatestRead()
    @ObservationIgnored private var waiting: StoreTimer?
    /// What is asked for: `search` once typing has stopped.
    private var query = ""
    private var more: (question: Question, limit: Int)?
    private var tries = 0
    private var held: Held

    private struct Question: Equatable { var query: String, substrate: String, sort: DiscoverySort }
    private struct Held {
        var status: Status, items: [DiscoveryRow] = [], limit = DiscoverModel.page
        /// Whose read it is, and of what.
        var did: String?, question: Question?
        /// What it came back for: not asked again when the screen is back.
        /// A failure is, and so is anything the device was offline since.
        var landed: Ask?
    }
    private struct Ask: Equatable { var did: String?, question: Question, limit: Int, online: Bool, tries: Int }

    public init(_ cx: SocialContext) {
        self.cx = cx
        blocks = BlocksModel(cx)
        held = Held(status: cx.services.discovery.isConfigured ? .loading : .dark)
    }

    private var question: Question {
        let kinds = FriendsProfile.discoverKinds
        return Question(query: query, substrate: (kinds.first { $0.value == kind } ?? kinds[0]).substrate, sort: sort)
    }

    /// A new question starts again from one page.
    private var limit: Int { more.flatMap { $0.question == question ? $0.limit : nil } ?? Self.page }
    private var ask: Ask { Ask(did: cx.store.did, question: question, limit: limit, online: cx.sync.online, tries: tries) }
    private var term: String { JSText.trim(search) }

    private func typed() {
        waiting?.cancel()
        waiting = nil
        let term = term
        guard !JSText.utf8Equal(term, query) else { return }
        waiting = cx.timers.after(Self.searchDelay) { [weak self] in
            self?.waiting = nil
            self?.query = term
        }
    }

    public func start() {
        guard !watch.isRunning else { return }
        blocks.start()
        watch.follow({ [weak self] in self?.ask }) { [weak self] ask in
            guard let self, let ask, held.landed != ask else { return }
            read(ask)
        }
    }

    public func stop() {
        watch.stop()
        reads.drop()
        blocks.stop()
        waiting?.cancel()
        waiting = nil
        // Left mid-word: what the field holds is what it is asked next time.
        query = term
    }

    /// Reads it again.
    public func retry() { tries += 1 }

    private func read(_ ask: Ask) {
        guard cx.services.discovery.isConfigured else {
            held = Held(status: .dark, limit: ask.limit, did: ask.did, question: ask.question)
            return
        }
        let same = held.did == ask.did && held.question == ask.question
        held.landed = nil
        guard ask.online else {
            held.status = same && !held.items.isEmpty ? .ready : .offline
            return reads.drop()
        }
        if !same { held.items = [] }
        held.status = held.items.isEmpty ? .loading : .ready
        reads.run(cx, proof: { (rows: [DiscoveryRow]?) in rows?.isEmpty == false }, { [discovery = cx.services.discovery] in
            try? await discovery.loadDiscoverTrackers(kind: ask.question.substrate, search: ask.question.query, sort: ask.question.sort,
                                                      limit: ask.limit).items
        }) { [weak self] rows in
            self?.held = Held(status: rows == nil ? .failed : .ready, items: rows ?? [], limit: ask.limit, did: ask.did, question: ask.question,
                              landed: rows == nil ? nil : ask)
        }
    }

    // MARK: What it shows

    public var status: Status { held.status }
    /// Typed since, and not asked for yet.
    public var isSearching: Bool { !JSText.utf8Equal(term, query) }

    /// Without yours, anyone either side of a block, and the rows of another
    /// kind that share its substrate.
    public var items: [DiscoveryRow] {
        let me = cx.store.did, both = blocks.both
        let rows = held.items.filter { !$0.uri.isEmpty && $0.did != me && !both.contains($0.did) && FriendsProfile.matchesKind($0, kind: kind) }
        // A moderator's own actions leave the list as they are done (web D-64).
        return Moderator.trackersShown(rows, cx.staffIndex)
    }

    /// The last answer was full.
    public var hasMore: Bool { held.status == .ready && held.question == question && held.items.count >= held.limit }
    /// A longer list is on its way.
    public var isLoadingMore: Bool { held.question == question && limit > held.limit && held.status != .failed }

    public func loadMore() {
        if hasMore, !isLoadingMore { more = (question, limit + Self.page) }
    }
}

public extension TrackerStore {
    /// Your tracker made from someone's: `useFriendsDiscover`'s `savedCopy`,
    /// which a profile's tiles read too, so the same one is never offered twice.
    func savedCopy(of uri: String) -> RepoRecord? {
        trackers.first { $0.value["source"]?.objectValue?["uri"]?.stringValue == uri }
    }

    /// Every copy you have, by the tracker it was made from: `savedCopy` for a
    /// page of someone's.
    var copiesBySource: [String: RepoRecord] {
        var copies: [String: RepoRecord] = [:]
        for tracker in trackers {
            guard let uri = tracker.value["source"]?.objectValue?["uri"]?.stringValue, !uri.isEmpty, copies[uri] == nil else { continue }
            copies[uri] = tracker
        }
        return copies
    }
}

/// "You follow them on Bluesky" (13 §2.11; `useFriendsBluesky.js`): up to three
/// people you follow there who keep a public tracker here. Nobody until all of
/// it is known, so never a guess.
@MainActor @Observable public final class BlueskySuggestionsModel {
    @ObservationIgnored private let cx: SocialContext
    @ObservationIgnored private let blocks: BlocksModel
    @ObservationIgnored private let watch = SocialWatch()
    @ObservationIgnored private let reads = LatestRead()
    private var held: (viewer: String, read: BlueskySuggestionCache.Read)?
    /// Whom it has listed this visit: a follow from the card turns the button,
    /// and the row stays.
    @ObservationIgnored private var shown: (viewer: String?, dids: Set<String>) = (nil, [])

    public init(_ cx: SocialContext) {
        self.cx = cx
        blocks = BlocksModel(cx)
    }

    /// Whom you don't follow here yet is known only once your follows are.
    /// With your Bluesky follows counted here (D-36) there is nobody left to
    /// offer.
    private var viewer: String? {
        cx.appView.configured && cx.store.ownRecords == .known && !cx.store.graphSettings.follows ? cx.store.did : nil
    }

    public func start() {
        guard !watch.isRunning else { return }
        blocks.start()
        watch.follow({ [weak self] in self?.viewer }) { [weak self] viewer in
            guard let self else { return }
            guard let viewer, held?.viewer != viewer else { return reads.drop() }
            let following = following
            reads.run(cx, { [caches = cx.caches] in await caches.blueskySuggestions.read(viewer, skipping: following) }) { [weak self] read in
                self?.held = (viewer, read)
            }
        }
    }

    public func stop() {
        watch.stop()
        reads.drop()
        blocks.stop()
        shown = (nil, [])
    }

    private var following: Set<String> { Set(cx.store.graph.follows) }

    public var isReady: Bool { viewer == nil || held?.viewer == viewer }

    public var people: [BlueskySuggestion] {
        guard let viewer, let held, held.viewer == viewer else { return [] }
        if shown.viewer != viewer { shown = (viewer, []) }
        let list = FriendsBluesky.blueskySuggestions(follows: held.read.follows, trackersByDid: held.read.trackersByDid, viewerDid: viewer,
                                                     following: following.subtracting(shown.dids), blocked: blocks.both)
        shown.dids.formUnion(list.map(\.did))
        return list
    }
}
