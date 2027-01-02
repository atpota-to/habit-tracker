// Your circles (the code's private groups, C-336; docs/ios/port/13-screens-social-you.md §6.2, §6.4;
// `src/hooks/useGroups.js`): each with its name, how many are in it and what
// it is doing together, and one group's own page. What the store and this
// session read stays through a lost connection.
//
// An Atmosphere Group's tracker space is a space of the same type. It isn't
// one of these: `AtGroupsListModel` and `AtGroupPageModel` have it.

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
    /// Who is in it; nil while that isn't known. A group may publish no list,
    /// so it is never a 0.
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
        watch.follow({ [weak self] in self?.ask }) { [weak self] ask in
            if let ask { self?.read(ask) }
        }
        watch.whenBackOnline(cx.sync) { [weak self] in
            if let self { read(ask) }
        }
    }

    public func stop() { watch.stop() }

    private var ask: Ask { Ask(did: cx.store.did, uris: privateGroups.map(\.uri)) }

    private var privateGroups: [SpaceStore.Group] { cx.spaces.groups.filter { !cx.groups.isKnown($0.authority) } }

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
        let groups = privateGroups
        guard !groups.isEmpty else { return [] }
        // Yours in each, so one just made shows before the read.
        let own = Dictionary(grouping: store.challenges) { store.spaceOf($0) ?? "" }
        let joined = Set(store.participations.compactMap { Analytics.truthyString($0.value["challenge"]) })
        return groups.map { group in
            let (challenges, state) = Self.challenges(in: group.uri, own: own[group.uri] ?? [], cx)
            let running = challenges.first { joined.contains($0.uri) && Groups.phaseOf($0.challenge, now: now, cal: cal) != .ended }
            let members = spaces.membersBySpace[group.uri] ?? []
            return GroupRow(uri: group.uri, name: (spaces.labelsBySpace[group.uri] ?? nil) ?? "", mine: group.mine,
                            memberList: members.isEmpty ? nil : members, challenge: running ?? challenges.first, challenges: challenges,
                            challengesState: state)
        }
    }

    /// What the last read of a space found, in order, with yours from the store
    /// over it: a circle's, or an Atmosphere Group's tracker space.
    static func challenges(in space: String, own: [RepoRecord],
                           _ cx: SocialContext) -> (all: [RepoRecord], state: GroupRow.ChallengesState) {
        let read = cx.caches.groupChallenges.of(space, did: cx.store.did)
        var all = read?.challenges ?? [], places: [String: Int] = [:]
        for (i, c) in all.enumerated() { places[c.uri] = i }
        for c in own {
            if let i = places[c.uri] { all[i] = c } else { all.append(c) }
        }
        return (sorted(all, now: cx.clock.now(), cal: cx.clock.cal), read.map { $0.status == .ready ? .ready : .error } ?? .loading)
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
    /// It didn't, the last time it was asked.
    public var didMembersFail: Bool { cx.spaces.membersFailed.contains(uri) }
}
