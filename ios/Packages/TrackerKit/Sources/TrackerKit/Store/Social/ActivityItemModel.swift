// The entry behind an activity address (docs/ios/port/13-screens-social-you.md
// §2.8; `src/hooks/useActivityItem.js`): the card it was opened from, else your
// own from the store, else someone's read cold off their own host, which needs
// no AppView.

import Foundation
import Observation

@MainActor @Observable public final class ActivityItemModel {
    public let did: String
    public let rkey: String
    public let uri: String
    /// The feed item it was opened from.
    @ObservationIgnored private let given: FeedItem?

    @ObservationIgnored private let cx: SocialContext
    @ObservationIgnored private let watch = SocialWatch()
    @ObservationIgnored private let reads = LatestRead()
    private var cold: Cold?
    private var isReading = false
    private var tries = 0

    private struct Cold { var item: FeedItem?, failed: Bool }

    /// - Parameter uri: the entry's address, when the route names one (an
    ///   entry in a space); otherwise the public one.
    public init(_ cx: SocialContext, did: String, rkey: String, uri: String? = nil, given: FeedItem? = nil) {
        self.cx = cx
        self.did = did
        self.rkey = rkey
        self.uri = uri ?? "at://\(did)/\(TrackerCollection.entry.nsid)/\(rkey)"
        self.given = given
    }

    private struct MineKey: Equatable { var tracker: RepoRecord, entries: [RepoRecord], handle: String? }
    @ObservationIgnored private let mineOnce = Memo<MineKey, FeedItem?>()

    /// Your own, off your profile or not: it is your thread, and it reads offline.
    private var mine: FeedItem? {
        let store = cx.store
        guard given == nil, did == store.did else { return nil }
        guard let (tracker, entries) = store.trackers.lazy.map({ ($0, store.entries(for: $0.uri)) })
            .first(where: { $0.1.contains { $0.uri == self.uri } }) else { return nil }
        let key = MineKey(tracker: tracker, entries: entries, handle: cx.me()?.handle)
        return mineOnce.value(for: key) {
            FeedItem.mine(trackers: [tracker], entriesByTracker: [tracker.uri: entries], did: did, handle: key.handle, now: cx.clock.now(),
                          includeUnlisted: true).first { $0.uri == uri }
        }
    }

    /// nil until something lands; the thread reads by `uri` either way.
    public var item: FeedItem? { given ?? mine ?? cold?.item }

    private var isCold: Bool { given == nil && mine == nil && !did.isEmpty && !rkey.isEmpty }

    /// Until the read answers for this entry: never a moment of "gone" first.
    public var isLoading: Bool { isCold && cold == nil }
    /// No answer at all, which isn't the entry being gone.
    public var hasFailed: Bool { isCold && cold?.item == nil && cold?.failed == true }
    /// Try again is reading.
    public var isRetrying: Bool { hasFailed && isReading }

    private struct Ask: Equatable { var isCold: Bool, did: String?, tries: Int }

    public func start() {
        guard !watch.isRunning else { return }
        watch.follow({ [weak self] in self.map { Ask(isCold: $0.isCold, did: $0.cx.store.did, tries: $0.tries) } }) { [weak self] ask in
            if let ask { self?.read(ask.isCold) }
        }
        watch.whenBackOnline(cx.sync) { [weak self] in
            if self?.hasFailed == true { self?.retry() }
        }
    }

    public func stop() {
        watch.stop()
        reads.drop()
        isReading = false
    }

    public func retry() { tries += 1 }

    private func read(_ isCold: Bool) {
        guard isCold else {
            isReading = false
            return reads.drop()
        }
        isReading = true
        reads.run(cx, { [cx, did, rkey] () -> Result<FeedItem?, any Error> in
            do { return .success(try await Self.cold(did, rkey, cx.services)) } catch { return .failure(error) }
        }) { [weak self] answer in
            guard let self else { return }
            isReading = false
            switch answer {
            case .success(let item): cold = Cold(item: item, failed: false)
            // What an earlier read found stays.
            case .failure where cold?.item != nil: break
            case .failure(let error): cold = Cold(item: nil, failed: TrackerPage.remoteReadFailure(error) == .failed)
            }
        }
    }

    @concurrent private static func cold(_ did: String, _ rkey: String, _ services: SocialServices) async throws -> FeedItem? {
        let entry = try await services.identity.getRecordFromPds(did, collection: TrackerCollection.entry.nsid, rkey: rkey)
        let at = (entry.value["tracker"]?.stringValue).flatMap(Permalinks.splitAtUri).flatMap { $0.space == nil ? $0 : nil }
        async let tracker = Self.record(at, services.identity)
        async let profile = services.bsky.getProfiles([did])[did]
        let (held, person) = (await tracker, await profile)
        return FeedItem.fromRecords(entryURI: entry.uri, entry: EntryValue(raw: entry.value), tracker: held.map { TrackerValue(raw: $0.value) },
                                    trackerURI: held?.uri,
                                    profile: person.map { ActorSummary(did: $0.did, handle: $0.handle, displayName: $0.displayName, avatar: $0.avatar) },
                                    did: did, rkey: rkey)
    }

    private nonisolated static func record(_ at: SplitURI?, _ identity: IdentityResolver) async -> PdsRecord? {
        guard let at else { return nil }
        return try? await identity.getRecordFromPds(at.did, collection: at.collection, rkey: at.rkey)
    }
}
