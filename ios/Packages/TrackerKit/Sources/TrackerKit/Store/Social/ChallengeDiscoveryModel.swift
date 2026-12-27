// Public challenges you could join (docs/ios/port/13-screens-social-you.md
// §2.4, §6.2; `src/hooks/useChallengeDiscovery.js`, `useFeaturedChallenge.js`):
// Starting soon in Groups, and the one Friends features. Until the AppView has
// some there are none, and never a sample.

import Foundation
import Observation

@MainActor @Observable public final class ChallengeDiscoveryModel {
    /// The ones that are yours or that you are in.
    public var exclude: [String]
    /// False while your own list isn't known: `exclude` would leave yours in.
    public var isEnabled: Bool

    @ObservationIgnored private let limit: Int
    @ObservationIgnored private let cx: SocialContext
    @ObservationIgnored private let blocks: BlocksModel
    @ObservationIgnored private let watch = SocialWatch()
    @ObservationIgnored private let reads = LatestRead()
    private var held: ChallengeDiscovery.Reading?
    /// Whose answer `held` is.
    private var heldFor: String?

    public init(_ cx: SocialContext, limit: Int = ChallengeDiscovery.limit, exclude: [String] = [], isEnabled: Bool = true) {
        self.cx = cx
        self.limit = limit
        self.exclude = exclude
        self.isEnabled = isEnabled
        blocks = BlocksModel(cx)
    }

    public var isConfigured: Bool { cx.services.challenges.readsConfigured }
    private var isOn: Bool { ChallengeDiscovery.reads(enabled: isEnabled, configured: isConfigured) }

    private var reading: ChallengeDiscovery.Reading {
        guard isOn, let held, heldFor == cx.store.did else { return ChallengeDiscovery.Reading(on: isOn) }
        return held
    }

    public var items: [OpenChallenge] { reading.items }
    public var isLoading: Bool { reading.loading }
    public var hasAnswered: Bool { reading.answered }
    public var hasFailed: Bool { reading.failed }

    /// What is shown stays while a change to what is left out is read.
    public func start() {
        guard !watch.isRunning else { return }
        blocks.start()
        watch.follow({ [weak self] () -> ChallengeDiscovery.Ask? in
            guard let self, isOn else { return nil }
            return ChallengeDiscovery.Ask(exclude: exclude, blocked: blocks.both, viewerDid: cx.store.did, limit: limit)
        }) { [weak self] ask in
            guard let self else { return }
            guard let ask else {
                held = nil
                return reads.drop()
            }
            reads.run(cx, { [cx] in
                await cx.services.challenges.loadOpenChallenges(exclude: ask.exclude, blocked: Set(ask.blocked), viewerDid: ask.viewerDid,
                                                                limit: ask.limit, now: cx.clock.now())
            }) { [weak self] answer in
                guard let self else { return }
                var reading = ChallengeDiscovery.Reading(on: true)
                reading.land(answer.items, answered: answer.answered, failed: answer.failed)
                held = reading
                heldFor = ask.viewerDid
            }
        }
    }

    public func stop() {
        watch.stop()
        reads.drop()
        blocks.stop()
    }
}

/// The challenge Friends features: the next one of yours to start that you
/// haven't joined, else the soonest public one you could, with the first person
/// you follow who is in it.
@MainActor @Observable public final class FeaturedChallengeModel {
    @ObservationIgnored private let cx: SocialContext
    @ObservationIgnored private let entries: @MainActor () -> [ChallengeEntry]
    @ObservationIgnored private let discovery: ChallengeDiscoveryModel
    @ObservationIgnored private let watch = SocialWatch()
    @ObservationIgnored private let reads = LatestRead()
    /// The first person this account follows who is in one.
    private var including: (did: String?, uri: String, name: String)?

    /// - Parameter entries: every challenge you can see.
    public init(_ cx: SocialContext, entries: @escaping @MainActor () -> [ChallengeEntry]) {
        self.cx = cx
        self.entries = entries
        discovery = ChallengeDiscoveryModel(cx, limit: 3, isEnabled: false)
    }

    /// nil until your own list is known: it could be one you are in.
    public var featured: ChallengeEntry? {
        guard cx.store.ownRecords == .known else { return nil }
        if let own = FriendsGroups.featuredChallenge(entries()) { return own }
        guard var found else { return nil }
        if let including, including.uri == found.uri, including.did == cx.store.did { found.including = including.name }
        return found
    }

    private var found: ChallengeEntry? {
        FriendsGroups.featuredFromDiscovery(discovery.items, now: cx.clock.now(), cal: cx.clock.cal)
    }

    private struct Ask: Equatable { var did: String?, uri: String?, follows: [String] }
    private struct Yours: Equatable { var known: Bool, uris: [String] }

    public func start() {
        guard !watch.isRunning else { return }
        watch.follow({ [weak self] () -> Yours? in
            self.map { Yours(known: $0.cx.store.ownRecords == .known, uris: $0.entries().map(\.uri)) }
        }) { [weak self] yours in
            guard let self, let yours else { return }
            discovery.exclude = yours.uris
            discovery.isEnabled = yours.known
        }
        discovery.start()
        watch.follow({ [weak self] () -> Ask? in
            guard let self else { return nil }
            let own = FriendsGroups.featuredChallenge(entries()) != nil
            return Ask(did: cx.store.did, uri: own ? nil : found?.uri, follows: Self.followed(cx.store))
        }) { [weak self] ask in
            guard let self, let ask, let uri = ask.uri, !ask.follows.isEmpty else {
                self?.reads.drop()
                return
            }
            reads.run(cx, { [cx] in
                guard let did = await cx.services.challenges.firstFollowedIn(uri, dids: ask.follows) else { return "" }
                let profile = await cx.services.bsky.getProfiles([did])[did]
                return FriendsGroups.firstName(displayName: profile?.displayName, handle: profile?.handle)
            }) { [weak self] name in
                if !name.isEmpty { self?.including = (ask.did, uri, name) }
            }
        }
    }

    public func stop() {
        watch.stop()
        reads.drop()
        discovery.stop()
    }

    /// The accounts you follow, in order, each once.
    static func followed(_ store: TrackerStore) -> [String] {
        Set(store.follows.compactMap { $0.value["subject"]?.stringValue }.filter { $0.hasPrefix("did:") }).sorted(by: Analytics.precedes)
    }
}
