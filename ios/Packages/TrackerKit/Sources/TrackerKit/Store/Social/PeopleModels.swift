// People by their DIDs (docs/ios/port/13-screens-social-you.md §1.3, §10.1):
// names for a list, your own followers and following, and someone's level
// (`src/hooks/useProfiles.js`, `useYouFollows.js`, `useUserLevel.js`).

import Foundation
import Observation

/// Names and pictures for a list of accounts, from their Bluesky profiles. An
/// account it doesn't find keeps a blank row, so a list never loses anyone.
@MainActor @Observable public final class PeopleNamesModel {
    @ObservationIgnored private let cx: SocialContext
    @ObservationIgnored private let dids: @MainActor () -> [String]
    @ObservationIgnored private let watch = SocialWatch()
    @ObservationIgnored private let reads = LatestRead()
    private var known: [String: BskyProfile] = [:]

    public init(_ cx: SocialContext, dids: @escaping @MainActor () -> [String]) {
        self.cx = cx
        self.dids = dids
    }

    public func start() {
        guard !watch.isRunning else { return }
        watch.follow({ [weak self] in self?.missing ?? [] }) { [weak self] in self?.read($0) }
        watch.whenBackOnline(cx.sync) { [weak self] in
            if let self { read(missing) }
        }
    }

    public func stop() {
        watch.stop()
        reads.drop()
    }

    private var missing: [String] { SocialRows.unique(dids()).filter { known[$0] == nil } }

    private func read(_ wanted: [String]) {
        guard !wanted.isEmpty else { return }
        reads.run(cx, { [bsky = cx.services.bsky] in await bsky.getProfiles(wanted) }) { [weak self] found in
            for did in wanted { if let profile = found[did] { self?.known[did] = profile } }
        }
    }

    /// Blank until it is read, and for one Bluesky doesn't know.
    public func person(_ did: String) -> BskyProfile { known[did] ?? BskyProfile(did: did, handle: "", displayName: "", avatar: "") }
    /// In the list's order.
    public var rows: [BskyProfile] { dids().map(person) }
}

/// You's "212 followers" and "48 following". A count that isn't known prints
/// no figure.
@MainActor @Observable public final class YouFollowsModel {
    /// The follower rows looked through for someone either side of a block.
    nonisolated static let followersRead = 200

    @ObservationIgnored private let cx: SocialContext
    @ObservationIgnored private let blocks: BlocksModel
    @ObservationIgnored private let watch = SocialWatch()
    @ObservationIgnored private let reads = LatestRead()
    private var held: (did: String, count: Int, dids: [String])?

    private struct Counts: Sendable { var followers: Int, following: Int, dids: [String] }

    public init(_ cx: SocialContext) {
        self.cx = cx
        blocks = BlocksModel(cx)
    }

    public func start() {
        guard !watch.isRunning else { return }
        blocks.start()
        watch.follow({ [weak self] () -> String? in
            guard let self, cx.appView.configured, cx.sync.online else { return nil }
            return cx.store.did
        }) { [weak self] did in
            guard let self else { return }
            // Offline: what was read stays.
            guard let did else { return reads.drop() }
            reads.run(cx, proof: { (counts: Counts?) in counts.map { $0.followers > 0 || $0.following > 0 } ?? false }, { [feed = cx.services.feed] in
                let failure = HeardError()
                async let counts = feed.loadFollowCounts(did, onError: failure.note)
                async let dids = feed.loadFollowerDids(did, limit: Self.followersRead, onError: failure.note)
                let (read, followers) = (await counts, await dids)
                return failure.failed ? nil : Counts(followers: read.followers, following: read.following, dids: followers)
            }) { [weak self] counts in
                self?.held = counts.map { (did, $0.followers, $0.dids) }
            }
        }
    }

    public func stop() {
        watch.stop()
        reads.drop()
        blocks.stop()
    }

    /// Without anyone either side of a block.
    public var followers: CountWords {
        let count = held.flatMap { held in
            held.did == cx.store.did ? max(0, held.count - held.dids.count { blocks.both.contains($0) }) : nil
        }
        return FriendsProfile.countWords(count.map(Double.init), known: count.map { cx.appView.live || $0 > 0 } ?? false, noun: "followers",
                                         locale: cx.clock.locale)
    }

    /// The store's follow records, which count offline and at once.
    public var following: CountWords {
        let both = blocks.both
        let count = cx.store.follows.count { Analytics.truthyString($0.value["subject"]).map { !both.contains($0) } ?? false }
        return FriendsProfile.countWords(Double(count), known: cx.store.ownRecords == .known || count > 0, noun: "following",
                                         locale: cx.clock.locale)
    }
}

/// Someone's level, once a session.
@MainActor @Observable public final class UserLevelModel {
    @ObservationIgnored private let cx: SocialContext
    @ObservationIgnored private let did: @MainActor () -> String?
    @ObservationIgnored private let watch = SocialWatch()
    @ObservationIgnored private let reads = LatestRead()
    /// Whose last read failed.
    private var failedFor: String?
    private var reading: String?
    private var tries = 0

    /// - Parameter did: whose; nil reads nobody's.
    public init(_ cx: SocialContext, did: @escaping @MainActor () -> String?) {
        self.cx = cx
        self.did = did
    }

    private var asked: String? {
        guard cx.services.levels.isConfigured, let did = did(), !did.isEmpty else { return nil }
        return did
    }
    private var cached: UserLevel?? { asked.flatMap { cx.caches.userLevels.level(of: $0) } }

    /// nil while it isn't known, and for someone with none yet.
    public var level: UserLevel? { cached ?? nil }
    public var hasFailed: Bool { cached == nil && asked != nil && failedFor == asked }
    public var isLoading: Bool { cached == nil && asked != nil && !hasFailed }
    /// Try again is reading; the failure stays until it lands.
    public var isRetrying: Bool { hasFailed && reading == asked }

    private struct Ask: Equatable { var did: String?, tries: Int }

    public func start() {
        guard !watch.isRunning else { return }
        watch.follow({ [weak self] in self.map { Ask(did: $0.cached == nil ? $0.asked : nil, tries: $0.tries) } }) { [weak self] ask in
            guard let self else { return }
            guard let did = ask?.did else {
                reading = nil
                return reads.drop()
            }
            if failedFor != did { failedFor = nil }
            reading = did
            reads.run(cx, { [caches = cx.caches] in await caches.userLevels.read(did) }) { [weak self] answered in
                self?.reading = nil
                self?.failedFor = answered ? nil : did
            }
        }
        watch.whenBackOnline(cx.sync) { [weak self] in
            if self?.hasFailed == true { self?.retry() }
        }
    }

    public func stop() {
        watch.stop()
        reads.drop()
        reading = nil
    }

    public func retry() { tries += 1 }
}
