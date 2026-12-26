// The session's caches of people (docs/ios/port/13-screens-social-you.md §1.3,
// §20): blocks, follows of you, supporters, levels, handles, streaks and the
// check-ins behind their cards. A read that failed is never kept as an answer.

import Foundation
import Observation

/// The AppView's block rows on either side of each viewer
/// (`useChallengeBlocks.js`), read once a session. A read that failed isn't
/// kept, so one hiccup never stands for "nobody blocked you".
@MainActor @Observable public final class BlockEdgeCache {
    private var byViewer: [String: BlockEdges] = [:]
    @ObservationIgnored private let reads = SharedReads<String, BlockEdges?>()
    @ObservationIgnored private let feed: FeedService

    init(_ feed: FeedService) { self.feed = feed }

    /// nil until a read has answered.
    public func edges(of viewer: String) -> BlockEdges? { byViewer[viewer] }

    /// nil when the read failed.
    public func read(_ viewer: String) async -> BlockEdges? {
        if let known = byViewer[viewer] { return known }
        return await reads.value(for: viewer) { [self] in
            let failure = HeardError()
            let edges = await feed.loadBlockEdges(viewerDid: viewer, onError: failure.note)
            guard !failure.failed else { return nil }
            byViewer[viewer] = edges
            return edges
        }
    }

    /// `unblockAccount`'s other half: the AppView's row of the block outlasts
    /// the Unblock until it is indexed, so it is forgotten here.
    public func forgetBlock(of did: String, by viewer: String) {
        if byViewer[viewer]?.outgoing.contains(did) == true { byViewer[viewer] = BlockSet.unblocking(did, in: byViewer[viewer]) }
    }
}

/// Whether an owner follows a viewer (`useFriendsFeed.js#readEdge`), which a
/// tracker open to the people its owner follows turns on. Unknown isn't kept.
@MainActor @Observable public final class FollowEdgeCache {
    private var known: [String: Bool] = [:]
    @ObservationIgnored private let reads = SharedReads<String, Bool?>()
    @ObservationIgnored private let feed: FeedService

    init(_ feed: FeedService) { self.feed = feed }

    /// nil: the AppView hasn't said, which refuses.
    public func ownerFollowsViewer(viewer: String, owner: String) -> Bool? { known["\(viewer) \(owner)"] }

    @discardableResult public func read(viewer: String, owner: String) async -> Bool? {
        let key = "\(viewer) \(owner)"
        if let edge = known[key] { return edge }
        return await reads.value(for: key) { [self] in
            let failure = HeardError()
            let edge = await feed.loadRelationship(viewerDid: viewer, ownerDid: owner, onError: failure.note).ownerFollowsViewer
            guard let edge, !failure.failed else { return nil }
            known[key] = edge
            return edge
        }
    }
}

/// Who supports the app, for the badge beside a name (`useSupporters.js`).
@MainActor @Observable public final class SupporterCache {
    /// `TTL_MS`.
    public static let keptFor: TimeInterval = 5 * 60

    private var known: [String: (yes: Bool, at: Date)] = [:]
    @ObservationIgnored private var asking: Set<String> = []
    @ObservationIgnored private let services: SocialServices
    @ObservationIgnored private let clock: any StoreClock

    init(_ services: SocialServices, clock: any StoreClock) {
        self.services = services
        self.clock = clock
    }

    /// `primeSupporters`: what a feed read already knows. Prime the ones it
    /// found and never a "no": that read turns its own failure into one.
    public func prime(_ pairs: [(did: String, supports: Bool)]) {
        for (did, yes) in pairs where !did.isEmpty && known[did]?.yes != yes { known[did] = (yes, clock.now()) }
    }

    /// `requestSupporters`: asks once, together, about everyone not known, not
    /// being asked about and not answered for in the last five minutes. A read
    /// that failed records nothing, so the next list asks again.
    public func request(_ dids: [String]) {
        guard services.levels.isConfigured else { return }
        var wanted: [String] = []
        for did in dids where did.hasPrefix("did:") && !isFresh(did) && asking.insert(did).inserted { wanted.append(did) }
        guard !wanted.isEmpty else { return }
        Task { [wanted] in
            let found = await services.supporters.readSupporterSet(wanted)
            asking.subtract(wanted)
            guard let found else { return }
            let at = clock.now()
            for did in wanted { known[did] = (found.contains(did), at) }
        }
    }

    private func isFresh(_ did: String) -> Bool {
        known[did].map { clock.now().timeIntervalSince($0.at) < Self.keptFor } ?? false
    }

    /// `isKnownSupporter`: false while it isn't known.
    public func isSupporter(_ did: String?) -> Bool { did.flatMap { known[$0]?.yes } ?? false }

    /// `useSupporterSet(…, { ask: false })`: the ones known to, asking nobody.
    public func among(_ dids: [String]) -> Set<String> { Set(dids.filter { isSupporter($0) }) }
}

/// Other people's levels (`useUserLevel.js`), over the one level cache the
/// feed's cards fill (00 C-38), so a view can read them and hear of a change.
@MainActor @Observable public final class UserLevelReads {
    /// A nil value: known to have none.
    private var known: [String: UserLevel?] = [:]
    @ObservationIgnored private let services: SocialServices
    @ObservationIgnored private let reads = SharedReads<String, Bool>()

    init(_ services: SocialServices) { self.services = services }

    /// nil while it isn't known, and `.some(nil)` for someone with none yet.
    public func level(of did: String) -> UserLevel?? { known[did] }

    /// `primeUserLevels`: a page's levels. Whoever it didn't find stays unknown.
    public func prime(_ levels: [String: UserLevel]) {
        for (did, level) in levels { known.updateValue(level, forKey: did) }
        Task { [services] in await services.levelCache.prime(levels) }
    }

    /// False when the read failed, which isn't kept.
    @discardableResult public func read(_ did: String) async -> Bool {
        if known[did] != nil { return true }
        guard services.levels.isConfigured, !did.isEmpty else { return false }
        return await reads.value(for: did) { [self] in
            _ = await services.levelCache.level(for: did, loader: services.levels)
            guard let level = await services.levelCache.cached(did) else { return false }
            known.updateValue(level, forKey: did)
            return true
        }
    }
}

/// The handles looked up this session (`usePeopleActor.js`,
/// `useResolvedDid.js`). A lookup under way is shared, and a miss isn't kept.
@MainActor @Observable public final class HandleCache {
    private var found: [String: String] = [:]
    @ObservationIgnored private let reads = SharedReads<String, Result<String?, any Error>>()
    @ObservationIgnored private let identity: IdentityResolver

    init(_ identity: IdentityResolver) { self.identity = identity }

    /// - Parameter actor: as `RecordUriRule.actor` leaves it.
    public func did(of actor: String) -> String? { found[RecordUriRule.cacheKey(actor)] }

    /// nil when the answer names no account; throws when there was none.
    public func look(up actor: String) async throws -> String? {
        let key = RecordUriRule.cacheKey(actor)
        return try await reads.value(for: key) { [self] in
            do {
                let did = try await identity.resolveHandleToDid(actor)
                if let did, SignInIdentity.isDid(did) { found[key] = did }
                return .success(did)
            } catch {
                return .failure(error)
            }
        }.get()
    }
}

/// Someone's check-in streak, shown only when they chose to show it (D-10,
/// D-16; `usePeopleStreak.js`): public reads off their own host. A failed read
/// is no streak for now, and is asked again on the next visit.
@MainActor @Observable public final class PeopleStreakCache {
    public struct Streak: Sendable, Hashable {
        public var length: Int
        public var unit: SchedulePeriod

        public init(length: Int, unit: SchedulePeriod) {
            self.length = length
            self.unit = unit
        }
    }

    /// `MAX_PAGES`, a hundred occurrences each: enough for any streak a
    /// profile prints.
    nonisolated static let maxPages = 5

    private var known: [String: Streak?] = [:]
    @ObservationIgnored private let reads = SharedReads<String, Bool>()
    @ObservationIgnored private let identity: IdentityResolver
    @ObservationIgnored private let clock: any StoreClock

    init(_ identity: IdentityResolver, clock: any StoreClock) {
        self.identity = identity
        self.clock = clock
    }

    /// nil until it is read, and when there is none to show.
    public func streak(of did: String) -> Streak? { known[did] ?? nil }

    public func read(_ did: String) async {
        guard known[did] == nil, !did.isEmpty else { return }
        _ = await reads.value(for: did) { [self] in
            guard let streak = try? await Self.load(did, identity, clock) else { return false }
            known.updateValue(streak.value, forKey: did)
            return true
        }
    }

    private struct Answer: Sendable { var value: Streak? }

    @concurrent private static func load(_ did: String, _ identity: IdentityResolver, _ clock: any StoreClock) async throws -> Answer {
        let preferences = try await identity.getRecordFromPds(did, collection: TrackerCollection.preferences.nsid, rkey: "self")
        guard preferences.value["showStreak"]?.boolValue == true else { return Answer() }
        async let singleton = try? identity.getRecordFromPds(did, collection: TrackerCollection.checkins.nsid, rkey: "self")
        async let host = identity.resolvePdsEndpoint(did)
        let (config, endpoint) = (await singleton, try await host.pdsEndpoint)
        guard let config else { return Answer() }
        var records: [OccurrenceRecord] = [], cursor: String?
        for _ in 0 ..< maxPages {
            let page = try await identity.listRecordsFromPds(pdsEndpoint: endpoint, did: did, collection: TrackerCollection.checkin.nsid,
                                                             cursor: cursor, limit: 100)
            let rows = page["records"]?.arrayValue ?? []
            records += rows.compactMap(OccurrenceRecord.init(listed:))
            cursor = page["cursor"]?.stringValue
            if cursor?.isEmpty != false || rows.isEmpty { break }
        }
        let best = FriendsProfile.bestStreak(showStreak: true, config: CheckinsValue(raw: config.value), records: records,
                                             now: clock.now(), model: CheckinModel(cal: clock.cal))
        return Answer(value: best.map { Streak(length: $0.length, unit: $0.unit) })
    }
}

extension OccurrenceRecord {
    /// One row of a public listing; nil for one that carries no record.
    init?(listed row: JSONValue) {
        guard let row = row.objectValue, let value = row["value"]?.objectValue else { return nil }
        self.init(uri: row["uri"]?.stringValue, rkey: row["rkey"]?.stringValue, value: value)
    }
}

/// The check-in each of someone else's feed items was answered in
/// (`useFriendsOccurrences.js`): their check-ins singleton for the names and a
/// page of each one's occurrences, off their own host. One who has none, or
/// whose host doesn't answer, keeps their cards grouped by time.
@MainActor @Observable public final class AuthorOccurrences {
    /// `PAGE`: occurrences read for each check-in.
    nonisolated static let page = 40
    /// `MAX_AUTHORS`.
    nonisolated static let maxAuthors = 30

    typealias Index = @Sendable (FeedItem?) -> FeedOccurrence?

    private struct Held {
        var upTo: String
        var index: Index?
    }

    private var known: [String: Held] = [:]
    /// Up by one each time an author's lands.
    public private(set) var version = 0
    @ObservationIgnored private var reading: Set<String> = []
    @ObservationIgnored private let identity: IdentityResolver
    @ObservationIgnored private let clock: any StoreClock

    init(_ identity: IdentityResolver, clock: any StoreClock) {
        self.identity = identity
        self.clock = clock
    }

    /// Reads what these items' authors still need: theirs, and again when a
    /// card from a newer day turns up. A read that failed is asked again at
    /// the next change to them.
    public func want(for items: [FeedItem], viewerDid: String?) {
        let cal = clock.cal
        let authors = FriendsOccurrences.authorsToRead(items, viewerDid: viewerDid, timeOf: { FriendsFeed.itemTime($0, cal: cal) }, cal: cal)
        for (did, day) in authors.prefix(Self.maxAuthors) { read(did, upTo: day) }
    }

    /// nil for your own items, which the store's occurrences place.
    public func occurrence(of item: FeedItem, viewerDid: String?) -> FeedOccurrence? {
        guard let did = item.actorDid, !did.isEmpty, did != viewerDid else { return nil }
        return known[did]?.index?(item)
    }

    private func read(_ did: String, upTo day: String) {
        if let held = known[did], !Analytics.precedes(held.upTo, day) { return }
        guard reading.insert(did).inserted else { return }
        Task {
            let index = try? await Self.load(did, upTo: day, identity, cal: clock.cal)
            reading.remove(did)
            guard let index else { return }
            known[did] = Held(upTo: day, index: index.value)
            version += 1
        }
    }

    private struct Answer: Sendable { var value: Index? }

    @concurrent private static func load(_ did: String, upTo day: String, _ identity: IdentityResolver, cal: JSCalendar) async throws -> Answer {
        let host = try await identity.resolvePdsEndpoint(did).pdsEndpoint
        // A listing finds the singleton without a not-found for the many who have none.
        let single = try await identity.listRecordsFromPds(pdsEndpoint: host, did: did, collection: TrackerCollection.checkins.nsid, limit: 1)
        let config = (single["records"]?.arrayValue ?? []).compactMap(OccurrenceRecord.init(listed:))
            .first { $0.uri?.hasSuffix("/self") == true }.map { CheckinsValue(raw: $0.value) }
        let ids = FriendsOccurrences.checkinIds(config)
        guard let config, !ids.isEmpty else { return Answer() }
        let records = await ids.inParallel { id -> [OccurrenceRecord] in
            let listed = try? await identity.listRecordsFromPds(
                pdsEndpoint: host, did: did, collection: TrackerCollection.checkin.nsid,
                cursor: FriendsOccurrences.occurrenceCursor(id: id, latest: day), limit: AuthorOccurrences.page)
            return FriendsOccurrences.pageFor(id: id, records: (listed?["records"]?.arrayValue ?? []).compactMap(OccurrenceRecord.init(listed:)))
        }.flatMap(\.self)
        guard !records.isEmpty else { return Answer() }
        return Answer(value: FriendsFeed.occurrenceIndex(records: records, config: config, model: CheckinModel(cal: cal)))
    }
}
