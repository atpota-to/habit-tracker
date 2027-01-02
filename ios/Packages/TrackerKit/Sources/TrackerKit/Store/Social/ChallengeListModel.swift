// The challenges you are in or made, and one read by its address (docs/ios/
// port/13-screens-social-you.md §6.2, §7.2; `src/hooks/useChallengeList.js`,
// `useChallengeRecord.js`).

import Foundation
import Observation

/// A challenge of yours in Groups and challenges.
public struct ChallengeListItem: Sendable, Hashable, Identifiable {
    public enum State: String, Sendable {
        case ready, loading
        /// It is gone: deleted, or in a group you are no longer in.
        case missing
        /// It couldn't be read just now.
        case unreachable
        /// A moderator hid it, or its maker isn't shown (web D-66): the row
        /// says so and carries no challenge.
        case down
    }

    public var uri: String
    public var challenge: ChallengeRef?
    /// nil for one you made and aren't in.
    public var participation: ParticipantRef?
    /// The tracker you count it with, while it is here.
    public var tracker: TrackerRef?
    /// You made it.
    public var mine: Bool
    public var state: State
    public var id: String { uri }

    public init(uri: String, challenge: ChallengeRef? = nil, participation: ParticipantRef? = nil, tracker: TrackerRef? = nil,
                mine: Bool = false, state: State) {
        self.uri = uri
        self.challenge = challenge
        self.participation = participation
        self.tracker = tracker
        self.mine = mine
        self.state = state
    }
}

@MainActor @Observable public final class ChallengeListModel {
    @ObservationIgnored private let cx: SocialContext
    @ObservationIgnored private let watch = SocialWatch()
    /// One a moderator hid, or whose maker isn't shown: it is read from its
    /// maker's own server, so the index is asked (`useTakenDown`).
    @ObservationIgnored private let taken: TakenDownList

    public init(_ cx: SocialContext) {
        self.cx = cx
        taken = TakenDownList(cx) { [store = cx.store] in Self.remote(store) }
    }

    private struct Ask: Equatable { var did: String?, uris: [String] }

    /// Reads the ones that aren't yours: once a session each.
    public func start() {
        guard !watch.isRunning else { return }
        watch.follow({ [weak self] () -> Ask? in
            guard let self else { return nil }
            return Ask(did: cx.store.did, uris: Self.remote(cx.store))
        }) { [weak self] ask in
            guard let self, let ask else { return }
            for uri in ask.uris { Task { [caches = cx.caches] in await caches.remoteChallenges.readChallenge(uri, did: ask.did) } }
        }
        taken.start()
    }

    public func stop() {
        watch.stop()
        taken.stop()
    }

    /// Those you joined that aren't in the store's own list, each once.
    static func remote(_ store: TrackerStore) -> [String] {
        let own = Set(store.challenges.map(\.uri))
        return Set(store.participations.compactMap { Analytics.truthyString($0.value["challenge"]) }).subtracting(own).sorted(by: Analytics.precedes)
    }

    /// Running ones first, ending soonest; then those to come, starting
    /// soonest; then the finished, the latest first.
    public var items: [ChallengeListItem] {
        let store = cx.store, did = store.did, remote = cx.caches.remoteChallenges
        let own = Dictionary(store.challenges.lazy.map { ($0.uri, $0) }, uniquingKeysWith: { $1 })
        let trackers = Dictionary(store.trackers.lazy.map { ($0.uri, $0) }, uniquingKeysWith: { first, _ in first })
        let down = taken.down
        var seen: Set<String> = [], items: [ChallengeListItem] = []
        for p in store.participations {
            guard let uri = Analytics.truthyString(p.value["challenge"]), seen.insert(uri).inserted else { continue }
            let local = own[uri]
            let read = local == nil ? remote.readState(uri, did: did) : .ready
            let isDown = local == nil && down.contains(uri)
            // One read before shows while it is read again, unless the read
            // says it is gone. Nothing of one taken down is drawn.
            let challenge = local ?? (isDown || read == .gone ? nil : remote.cachedChallenge(uri, did: did))
            let state: ChallengeListItem.State = challenge != nil ? .ready : isDown ? .down : read == .gone ? .missing
                : read == .unreachable ? .unreachable : .loading
            items.append(ChallengeListItem(uri: uri, challenge: challenge, participation: p,
                                           tracker: Analytics.truthyString(p.value["tracker"]).flatMap { trackers[$0] },
                                           mine: local != nil, state: state))
        }
        for c in store.challenges where seen.insert(c.uri).inserted {
            items.append(ChallengeListItem(uri: c.uri, challenge: c, mine: true, state: .ready))
        }
        return Self.sorted(items, now: cx.clock.now(), cal: cx.clock.cal)
    }

    /// A row's record is still being read.
    public var isLoading: Bool { items.contains { $0.state == .loading } }

    /// `sortChallengeItems`.
    public static func sorted(_ items: [ChallengeListItem], now: Date, cal: JSCalendar) -> [ChallengeListItem] {
        struct Key { var phase: Int, day: String, made: String, name: String }
        func key(_ item: ChallengeListItem) -> Key {
            let v = item.challenge?.challenge
            let made = Analytics.truthyString(item.participation?.value["createdAt"]) ?? Analytics.truthyString(item.challenge?.value["createdAt"])
            var key = Key(phase: 3, day: "", made: made ?? "", name: Analytics.truthyString(item.challenge?.value["name"]) ?? item.uri)
            guard let v else { return key }
            func day(_ iso: String?) -> String? { let day = Groups.dayOf(iso); return day.isEmpty ? nil : day }
            switch Groups.phaseOf(v, now: now, cal: cal) {
            case .active: (key.phase, key.day) = (0, day(v.endDate) ?? "9999-12-31")
            case .upcoming: (key.phase, key.day) = (1, day(v.startDate) ?? "9999-12-31")
            case .ended:
                // Counted down from the largest day, so the latest sorts first.
                let ended = day(v.endDate).flatMap { Int($0.replacing("-", with: "")) } ?? 0
                (key.phase, key.day) = (2, String(99_999_999 - ended))
            }
            return key
        }
        return items.map { ($0, key($0)) }.stableSorted { a, b in
            if a.1.phase != b.1.phase { return a.1.phase < b.1.phase }
            for (x, y) in [(a.1.day, b.1.day), (a.1.made, b.1.made)] {
                let order = jsLocaleCompare(x, y)
                if order != 0 { return order < 0 }
            }
            return jsLocaleCompare(a.1.name, b.1.name) < 0
        }.map(\.0)
    }
}

/// A challenge by its address: yours from the store, else read off its owner's
/// host, or across the group it is in.
@MainActor @Observable public final class ChallengeRecordModel {
    public let uri: String
    /// What the caller already held of it, shown until the record is read.
    @ObservationIgnored private let initial: JSONObject?
    @ObservationIgnored private let cx: SocialContext
    @ObservationIgnored private let watch = SocialWatch()
    private var tries = 0

    public init(_ cx: SocialContext, uri: String, initial: JSONObject? = nil) {
        self.cx = cx
        self.uri = uri
        self.initial = initial
    }

    private struct Ask: Equatable { var did: String?, isRead: Bool, tries: Int }

    public func start() {
        guard !watch.isRunning, !uri.isEmpty else { return }
        watch.follow({ [weak self] () -> Ask? in
            guard let self else { return nil }
            return Ask(did: cx.store.did, isRead: !isLocal && !isMembersOnly, tries: tries)
        }) { [weak self] ask in
            guard let self, let ask, ask.isRead else { return }
            let force = ask.tries > 0
            Task { [caches = cx.caches, uri] in await caches.remoteChallenges.readChallenge(uri, did: ask.did, force: force) }
        }
    }

    public func stop() { watch.stop() }

    public func retry() { tries += 1 }

    private var local: RepoRecord? { cx.store.challenges.first { $0.uri == uri } }
    private var state: RemoteChallenges.State { cx.caches.remoteChallenges.readState(uri, did: cx.store.did) }
    private var read: RepoRecord? { cx.caches.remoteChallenges.cachedChallenge(uri, did: cx.store.did) }

    /// It is yours: the store has it.
    public var isLocal: Bool { local != nil }

    /// It is in a group and nobody is signed in: only its members can read it,
    /// so nothing was asked.
    public var isMembersOnly: Bool { cx.store.did == nil && SpaceURI.isSpace(uri) }

    public var challenge: RepoRecord? {
        if isMembersOnly { return nil }
        if let known = local ?? read { return known }
        guard let initial, !uri.isEmpty, state != .gone else { return nil }
        return RepoRecord(uri: uri, rkey: Permalinks.splitAtUri(uri)?.rkey ?? "", collection: TrackerCollection.challenge.nsid,
                          space: SpaceURI.spaceOf(uri), value: initial)
    }

    public var isLoading: Bool { isUnread && (state == .loading || state == .unread) }

    /// It is gone: deleted, or not in a group you are in.
    public var isMissing: Bool { !uri.isEmpty && !isMembersOnly && !isLocal && state == .gone }

    /// It couldn't be read just now.
    public var isUnreachable: Bool { isUnread && state == .unreachable }

    private var isUnread: Bool { !uri.isEmpty && !isMembersOnly && !isLocal && read == nil }
}
