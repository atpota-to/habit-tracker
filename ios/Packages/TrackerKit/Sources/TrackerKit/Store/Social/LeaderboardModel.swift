// The leaderboard (docs/ios/port/13-screens-social-you.md §9.2; `src/hooks/
// useLeaderboard.js` with `Leaderboard.jsx`'s block filter): the accounts with
// the most XP, named, a page at a time.

import Foundation
import Observation

public struct LeaderboardRow: Sendable, Hashable, Identifiable {
    public var rank: Int
    public var did: String
    public var xp: Int
    public var level: Int
    public var title: String
    /// The worn badge's emoji; no screen draws it.
    public var flair: String
    public var name: String
    public var handle: String
    public var avatar: String
    public var you: Bool
    public var id: String { did }

    public init(rank: Int, did: String, xp: Int, level: Int, title: String, flair: String, name: String, handle: String, avatar: String,
                you: Bool) {
        self.rank = rank
        self.did = did
        self.xp = xp
        self.level = level
        self.title = title
        self.flair = flair
        self.name = name
        self.handle = handle
        self.avatar = avatar
        self.you = you
    }
}

@MainActor @Observable public final class LeaderboardModel {
    nonisolated static let limit = 50, page = 20

    @ObservationIgnored private let cx: SocialContext
    @ObservationIgnored private let blocks: BlocksModel
    @ObservationIgnored private let watch = SocialWatch()
    @ObservationIgnored private let reads = LatestRead()
    private var list: [UserLevel] = []
    private var profiles = OrderedProfiles()
    private var shown = LeaderboardModel.page
    public private(set) var isLoading = true
    /// The last read didn't come back, which isn't an empty board. The rows it
    /// had stay.
    public private(set) var hasFailed = false
    /// The first read has come back.
    public private(set) var isSettled = false

    public init(_ cx: SocialContext) {
        self.cx = cx
        blocks = BlocksModel(cx)
    }

    public var isConfigured: Bool { cx.services.levels.isConfigured }

    public func start() {
        guard !watch.isRunning else { return }
        blocks.start()
        // The board is everyone's, but an answer to the account left is dropped.
        watch.follow({ [weak self] in self?.cx.store.did }) { [weak self] _ in
            guard let self, !isSettled || hasFailed || isLoading else { return }
            read()
        }
        watch.whenBackOnline(cx.sync) { [weak self] in
            if self?.hasFailed == true { self?.read() }
        }
        watch.follow({ [weak self] in self?.rows.map(\.did) ?? [] }) { [weak self] dids in
            if !dids.isEmpty { self?.cx.caches.supporters.request(dids) }
        }
    }

    public func stop() {
        watch.stop()
        reads.drop()
        blocks.stop()
    }

    public func refresh() async { await read().value }

    private struct Answer: Sendable { var rows: [UserLevel], profiles: OrderedProfiles }

    @discardableResult private func read() -> Task<Void, Never> {
        isLoading = true
        return reads.run(cx, proof: { (answer: Answer?) in answer?.rows.isEmpty == false }, { [services = cx.services] in
            let failure = HeardError()
            let rows = await services.levels.loadLeaderboard(limit: Self.limit, onError: failure.note)
            guard !failure.failed else { return nil }
            return Answer(rows: rows, profiles: await services.bsky.getProfiles(rows.map(\.did)))
        }) { [weak self] answer in
            guard let self else { return }
            isLoading = false
            isSettled = true
            hasFailed = answer == nil
            guard let answer else { return }
            (list, profiles, shown) = (answer.rows, answer.profiles, Self.page)
        }
    }

    /// Without anyone either side of a block, the ranks closed up. They are
    /// taken from the rows shown, so a page can hold fewer than a page's.
    public var rows: [LeaderboardRow] {
        let me = cx.store.did, both = blocks.both
        return list.prefix(shown).filter { !both.contains($0.did) }.enumerated().map { i, row in
            let person = profiles[row.did], level = Leveling.fromXp(row.xp)
            func first(_ values: String?...) -> String { values.lazy.compactMap(\.self).first { !$0.isEmpty } ?? "" }
            let name = first(person?.displayName, person?.handle, row.handle)
            return LeaderboardRow(
                rank: i + 1, did: row.did, xp: row.xp, level: level.level, title: level.title,
                flair: Leveling.badgesById[row.equippedBadge]?.icon ?? "",
                name: name.isEmpty ? "\(JSText.utf16Prefix(row.did, 16))…" : name,
                handle: first(person?.handle, row.handle), avatar: person?.avatar ?? "", you: row.did == me)
        }
    }

    public var hasMore: Bool { shown < list.count }
    public func showMore() { shown += Self.page }
}
