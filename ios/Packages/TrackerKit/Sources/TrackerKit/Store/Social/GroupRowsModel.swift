// Your private groups (docs/ios/port/13-screens-social-you.md §6.2, §6.4;
// `src/hooks/useGroups.js`): each with its name, how many are in it and what
// it is doing together, and one group's own page. What the store and this
// session read stays through a lost connection.

import Foundation
import Observation

/// A group in Groups and challenges.
public struct GroupRow: Sendable, Hashable, Identifiable {
    public enum ChallengesState: String, Sendable { case loading, ready, error }

    public var uri: String
    /// "" while it hasn't been read, and for a group with none.
    public var name: String
    /// You made it.
    public var mine: Bool
    /// Who is in it; nil while that isn't known. A host may tell only the
    /// group's owner, so it is never a 0.
    public var memberList: [SpaceMember]?
    public var members: Int? { memberList?.count }
    /// The one the row names: one you joined that hasn't ended, else the first
    /// of `challenges`.
    public var challenge: RepoRecord?
    /// Running, ending soonest; then to come, starting soonest; then the latest
    /// to end.
    public var challenges: [RepoRecord]
    public var challengesState: ChallengesState
    public var id: String { uri }

    public init(uri: String, name: String, mine: Bool, memberList: [SpaceMember]? = nil, challenge: RepoRecord? = nil,
                challenges: [RepoRecord] = [], challengesState: ChallengesState) {
        self.uri = uri
        self.name = name
        self.mine = mine
        self.memberList = memberList
        self.challenge = challenge
        self.challenges = challenges
        self.challengesState = challengesState
    }
}

@MainActor @Observable public final class GroupRowsModel {
    @ObservationIgnored private let cx: SocialContext
    @ObservationIgnored private let watch = SocialWatch()

    public init(_ cx: SocialContext) { self.cx = cx }

    private struct Ask: Equatable { var did: String?, uris: [String] }

    public func start() {
        guard !watch.isRunning else { return }
        watch.follow({ [weak self] in self.map { Ask(did: $0.cx.store.did, uris: $0.cx.spaces.groups.map(\.uri)) } }) { [weak self] ask in
            if let ask { self?.read(ask) }
        }
        watch.whenBackOnline(cx.sync) { [weak self] in
            if let self { read(Ask(did: cx.store.did, uris: cx.spaces.groups.map(\.uri))) }
        }
    }

    public func stop() { watch.stop() }

    /// A group's name and members once a session; its challenges until a read
    /// of them lands.
    private func read(_ ask: Ask) {
        let groups = cx.caches.groupChallenges, spaces = cx.spaces
        for uri in ask.uris {
            if groups.isFirstAsk(uri, did: ask.did) {
                Task { await spaces.loadLabel(uri) }
                Task { await spaces.loadMembers(uri) }
            }
            if groups.of(uri, did: ask.did)?.status != .ready { Task { await groups.load(uri, did: ask.did) } }
        }
    }

    public var isSupported: Bool { cx.spaces.supported }
    public var status: SpaceStore.Status { cx.spaces.status }
    /// A space is being made or deleted.
    public var isBusy: Bool { cx.spaces.busy }

    public var groups: [GroupRow] {
        let store = cx.store, spaces = cx.spaces, now = cx.clock.now(), cal = cx.clock.cal
        guard !spaces.groups.isEmpty else { return [] }
        // Yours in each, so one just made shows before the read.
        let own = Dictionary(grouping: store.challenges) { store.spaceOf($0) ?? "" }
        let joined = Set(store.participations.compactMap { Analytics.truthyString($0.value["challenge"]) })
        return spaces.groups.map { group in
            let read = cx.caches.groupChallenges.of(group.uri, did: store.did)
            var all = read?.challenges ?? [], places: [String: Int] = [:]
            for (i, c) in all.enumerated() { places[c.uri] = i }
            for c in own[group.uri] ?? [] {
                if let i = places[c.uri] { all[i] = c } else { all.append(c) }
            }
            let challenges = Self.sorted(all, now: now, cal: cal)
            let running = challenges.first { joined.contains($0.uri) && Groups.phaseOf($0.challenge, now: now, cal: cal) != .ended }
            let members = spaces.membersBySpace[group.uri] ?? []
            return GroupRow(uri: group.uri, name: (spaces.labelsBySpace[group.uri] ?? nil) ?? "", mine: group.mine,
                            memberList: members.isEmpty ? nil : members, challenge: running ?? challenges.first, challenges: challenges,
                            challengesState: read.map { $0.status == .ready ? .ready : .error } ?? .loading)
        }
    }

    /// `sortGroupChallenges`.
    public static func sorted(_ challenges: [RepoRecord], now: Date, cal: JSCalendar) -> [RepoRecord] {
        func rank(_ phase: Groups.Phase) -> Int {
            switch phase {
            case .active: 0
            case .upcoming: 1
            case .ended: 2
            }
        }
        return challenges.map { c -> (c: RepoRecord, phase: Int, day: String) in
            let v = c.challenge, phase = Groups.phaseOf(v, now: now, cal: cal)
            return (c, rank(phase), phase == .upcoming ? Groups.startDay(v) : Groups.endDay(v))
        }.stableSorted { a, b in
            if a.phase != b.phase { return a.phase < b.phase }
            let order = jsLocaleCompare(a.day, b.day)
            return a.phase == 2 ? order > 0 : order < 0
        }.map(\.c)
    }
}

/// One group's page: its row, with its members and challenges read again when
/// the page opens.
@MainActor @Observable public final class GroupModel {
    public let uri: String
    @ObservationIgnored private let cx: SocialContext
    @ObservationIgnored private let rows: GroupRowsModel
    @ObservationIgnored private let watch = SocialWatch()
    @ObservationIgnored private let reads = LatestRead()
    private var tries = 0
    /// The account the members were read for this visit.
    private var loadedFor: String?

    public init(_ cx: SocialContext, uri: String) {
        self.cx = cx
        self.uri = uri
        rows = GroupRowsModel(cx)
    }

    private struct Ask: Equatable { var did: String?, tries: Int }

    public func start() {
        guard !watch.isRunning, !uri.isEmpty else { return }
        rows.start()
        // Nothing to ask before the account's spaces are bound.
        watch.follow({ [weak self] in
            self.map { Ask(did: $0.cx.spaces.status == .idle ? nil : $0.cx.store.did, tries: $0.tries) }
        }) { [weak self] ask in
            guard let self, let did = ask?.did else { return }
            Task { [caches = cx.caches, uri] in await caches.groupChallenges.load(uri, did: did, force: true) }
            reads.run(cx, { [spaces = cx.spaces, uri] in await spaces.loadMembers(uri) }) { [weak self] _ in self?.loadedFor = did }
        }
    }

    public func stop() {
        watch.stop()
        reads.drop()
        rows.stop()
    }

    /// Reads its members and its challenges again.
    public func retry() { tries += 1 }

    public var isSupported: Bool { rows.isSupported }
    public var status: SpaceStore.Status { rows.status }
    public var isBusy: Bool { rows.isBusy }
    /// nil when it isn't one of yours.
    public var group: GroupRow? { rows.groups.first { $0.uri == uri } }
    /// The host has answered about the members, whatever it said.
    public var hasReadMembers: Bool { loadedFor != nil && loadedFor == cx.store.did }
}
