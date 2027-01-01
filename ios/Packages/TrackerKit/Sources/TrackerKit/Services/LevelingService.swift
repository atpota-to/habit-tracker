// Services/LevelingService.swift (owner 03; docs/ios/port/03-services.md
// §2.8.10, §3.8; `src/services/levelingService.js`): anyone's level, from the
// AppView's `trackerapp_levels` view, which weighs their records as
// `utils/leveling.js` does. Nothing here answers until the consumer has
// indexed something; your own level then comes from the store's records.

import Foundation

/// One account's row of the levels view.
public struct UserLevel: Sendable, Equatable, Codable {
    public var did: String
    public var handle: String?
    public var xp: Int
    /// The badge they wear beside their name, or "".
    public var equippedBadge: String

    public init(did: String, handle: String? = nil, xp: Int, equippedBadge: String = "") {
        self.did = did
        self.handle = handle
        self.xp = xp
        self.equippedBadge = equippedBadge
    }
}

public struct LevelingService: Sendable {
    public static let columns = "did,handle,xp,equipped_badge"
    private static let view = "trackerapp_levels"
    /// The leaderboard's own view, which leaves out accounts a moderator
    /// keeps off the feeds (sql/038, web D-61); on an index without it, the
    /// levels view.
    static let leaderboard = "trackerapp_xp_leaderboard"

    private let db: AppViewClient?

    /// nil is the dark AppView: every read answers empty and asks nobody.
    public init(db: AppViewClient?) {
        self.db = db
    }

    /// Whether there is an AppView to ask.
    public var isConfigured: Bool { db != nil }

    /// One account's level; nil when nothing of theirs is indexed yet.
    /// `onError` hears a read that failed, which answers nil too.
    public func loadLevel(_ did: String?, onError: ReadErrorHandler? = nil) async -> UserLevel? {
        let (level, error) = await readLevel(did)
        if let error { onError?(error) }
        return level
    }

    /// `loadLevel` with its failure beside its answer.
    func readLevel(_ did: String?) async -> (level: UserLevel?, error: (any Error)?) {
        guard let db, let did, !did.isEmpty else { return (nil, nil) }
        let answer = await db.execute(PostgRESTQuery(Self.view).select(Self.columns).eq("did", did).maybeSingle())
        if let error = answer.error { return (nil, error) }
        return (Self.toLevel(answer.data?.objectValue), nil)
    }

    /// Several at once, by DID. Someone with nothing indexed isn't in it, and
    /// a read that failed is empty.
    public func loadLevels(_ dids: [String?]) async -> [String: UserLevel] {
        let unique = SocialRows.unique(dids)
        guard let db, !unique.isEmpty else { return [:] }
        let answer = await db.execute(PostgRESTQuery(Self.view).select(Self.columns).in("did", unique))
        guard answer.error == nil else { return [:] }
        return Dictionary(answer.rows.compactMap(Self.toLevel).map { ($0.did, $0) }, uniquingKeysWith: { _, last in last })
    }

    /// The accounts with the most XP, highest first; equal ones come as the
    /// view gives them. `onError` hears a read that failed, so the board can
    /// tell "couldn't load" from "not running yet".
    public func loadLeaderboard(limit: Int = 50, onError: ReadErrorHandler? = nil) async -> [UserLevel] {
        guard let db else { return [] }
        let answer = await db.execute(
            PostgRESTQuery(Self.view).select(Self.columns).order("xp", ascending: false).limit(limit), onView: Self.leaderboard)
        if let error = answer.error {
            onError?(error)
            return []
        }
        return answer.rows.compactMap(Self.toLevel).filter { $0.xp > 0 }
    }

    /// `toLevel`: nil for no row, or one that names nobody.
    static func toLevel(_ row: JSONObject?) -> UserLevel? {
        guard let row, let did = SocialRows.text(row, "did") else { return nil }
        return UserLevel(did: did, handle: SocialRows.text(row, "handle"), xp: SocialRows.whole(row["xp"]),
                         equippedBadge: SocialRows.text(row, "equipped_badge") ?? "")
    }
}
