// services/levelingService.js (03 §2.8.10, §3.8): the AppView's reads for
// account levels. The jetstream consumer indexes everyone's activity, and
// the `trackerapp_levels` view sums it into XP per DID with the weights of
// `Leveling.xp` (04): anyone's level, the authoritative figure for the
// signed-in account, other people's on cards and profiles, and the
// leaderboard.
//
// Nothing here throws, as nothing in the JS does. With no AppView (`db`
// nil, `supabase === null`) every read answers its empty value without a
// request; so does one the consumer has not filled yet (an empty view).
// `onError` hears a read that failed, which still answers empty, so a
// screen can tell "couldn't load" from "no level yet".
//
// Where the JS throws a TypeError reading an answer (rows that are no
// list, a `null` row in `loadLevels`), the port reads it as the JS's catch
// does, and hands `URLError(.badServerResponse)` to an `onError`.

import Foundation

/// One account's row of `trackerapp_levels`, as `toLevel` reads it.
public struct UserLevel: Sendable, Equatable, Codable {
    public var did: String
    /// nil when the AppView has none for them.
    public var handle: String?
    public var xp: Int
    /// The badge they wear, "" for none.
    public var equippedBadge: String

    public init(did: String, handle: String? = nil, xp: Int, equippedBadge: String = "") {
        self.did = did
        self.handle = handle
        self.xp = xp
        self.equippedBadge = equippedBadge
    }

    private enum CodingKeys: String, CodingKey {
        case did, handle, xp, equippedBadge
    }

    /// Decodes a level under the keys it encodes to, a missing `handle`,
    /// `xp` or `equippedBadge` read as the memberwise defaults: none, 0 and
    /// "" (00 §6.4 pitfall 5). `did` must be there.
    public init(from decoder: any Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        self.init(did: try container.decode(String.self, forKey: .did),
                  handle: try container.decodeIfPresent(String.self, forKey: .handle),
                  xp: try container.decodeIfPresent(Int.self, forKey: .xp) ?? 0,
                  equippedBadge: try container.decodeIfPresent(String.self, forKey: .equippedBadge) ?? "")
    }
}

public struct LevelingService: Sendable {
    /// `COLS`: the columns the screens read (the per-source counts are
    /// left out).
    public static let columns = "did,handle,xp,equipped_badge"
    /// `LEVELS_VIEW`.
    static let levelsView = "trackerapp_levels"

    private let db: AppViewClient?

    /// `db` nil is the dark AppView.
    public init(db: AppViewClient?) {
        self.db = db
    }

    /// Whether there is an AppView to read (`!!supabase`).
    public var isConfigured: Bool { db != nil }

    /// levelingService.js#loadLevel: one account's level, or nil.
    ///
    /// nil with no request for no AppView or no `did`. One read of
    /// `trackerapp_levels` (`did=eq.<did>`, at most one row). No row is
    /// nil and no error ("no level yet" is an answer); a read that failed
    /// is nil and calls `onError` once with its `PostgRESTError`.
    public func loadLevel(_ did: String?, onError: ReadErrorHandler? = nil) async -> UserLevel? {
        let (level, error) = await levelRead(did)
        if let error { onError?(error) }
        return level
    }

    /// `loadLevel`'s read, with what went wrong returned beside the level
    /// rather than told to a closure, so `UserLevelCache` can tell a failed
    /// read from no row (03 §3.8's rule for `blockEdgesRead`).
    func levelRead(_ did: String?) async -> (level: UserLevel?, error: (any Error)?) {
        guard let db, let did, !did.isEmpty else { return (nil, nil) }
        let response = await db.execute(PostgRESTQuery(Self.levelsView).select(Self.columns).eq("did", did).maybeSingle())
        if let error = response.error { return (nil, error) }
        return (Self.toLevel(value: response.data), nil)
    }

    /// levelingService.js#loadLevels: the levels of `dids` by DID. A DID
    /// with no indexed activity is not in it.
    ///
    /// The DIDs are taken once each (nil and "" left out) and asked for in
    /// one read (`did=in.(…)`). No AppView, none to ask about or a read
    /// that failed answer `[:]` (no `onError`: the feed shows no level).
    /// A `null` row ends the reading with the rows before it kept, as the
    /// JS's `Map` holds them when its TypeError comes; a row whose `did`
    /// is not text is passed over (the JS keys it under that value, which
    /// no caller asks for). A DID listed twice takes its later row.
    public func loadLevels(_ dids: [String?]) async -> [String: UserLevel] {
        var out: [String: UserLevel] = [:]
        let unique = jsUniqueTexts(dids)
        guard let db, !unique.isEmpty else { return out }
        let response = await db.execute(PostgRESTQuery(Self.levelsView).select(Self.columns).in("did", unique))
        guard response.error == nil, let data = response.data else { return out }
        // `for (const row of data || [])`: an object is not iterable, and
        // text is walked character by character, keying each under
        // `undefined`.
        guard let rows = data.arrayValue else { return out }
        for row in rows {
            if row.isNull { break }
            guard let object = row.objectValue, let did = object["did"]?.stringValue else { continue }
            out[did] = Self.toLevel(object)
        }
        return out
    }

    /// levelingService.js#loadLeaderboard: the accounts with the most XP,
    /// most first, at most `limit`, each with some XP.
    ///
    /// `[]` with no request for no AppView. One read (`order=xp.desc`,
    /// `limit`; no tie-break, though the JS's comment promises one by DID:
    /// 03 §2.8.10 keeps the query). A read that failed is `[]` and calls
    /// `onError` once: the `PostgRESTError`, or
    /// `URLError(.badServerResponse)` for an answer that is no list.
    /// A row whose XP is not above 0 is left out, judged on the JS's own
    /// figure (`Number(xp) || 0`) before it is cut to a whole number.
    public func loadLeaderboard(limit: Int = 50, onError: ReadErrorHandler? = nil) async -> [UserLevel] {
        guard let db else { return [] }
        let response = await db.execute(PostgRESTQuery(Self.levelsView).select(Self.columns).order("xp", ascending: false).limit(limit))
        if let error = response.error {
            onError?(error)
            return []
        }
        // `(data || []).map(toLevel)`: `.map` of a truthy value that is no
        // list is a TypeError.
        guard jsTruthy(response.data) else { return [] }
        guard let rows = response.data?.arrayValue else {
            onError?(URLError(.badServerResponse))
            return []
        }
        return rows.compactMap { row in
            guard let level = Self.toLevel(value: row), jsNumberOrZero(row.objectValue?["xp"]) > 0 else { return nil }
            return level
        }
    }

    /// levelingService.js#toLevel: `{ did, handle: handle || null,
    /// xp: Number(xp) || 0, equippedBadge: equipped_badge || '' }`, nil
    /// for no row. XP is cut toward zero to a whole number (the view sums
    /// whole weights, so it is one); a `did` that is not text is "", and a
    /// `handle` or `equipped_badge` that is not text reads as none.
    static func toLevel(_ row: JSONObject?) -> UserLevel? {
        guard let row else { return nil }
        let handle = row["handle"]?.stringValue
        return UserLevel(did: row["did"]?.stringValue ?? "", handle: handle?.isEmpty == false ? handle : nil,
                         xp: jsInt(saturating: jsNumberOrZero(row["xp"])), equippedBadge: row["equipped_badge"]?.stringValue ?? "")
    }

    /// `toLevel` of an answer's `data` as the JS has it: `if (!row) return
    /// null`, and a truthy row that is no object read as one with no keys
    /// (`(5).did` is undefined).
    static func toLevel(value: JSONValue?) -> UserLevel? {
        guard jsTruthy(value) else { return nil }
        return toLevel(value?.objectValue ?? [:])
    }
}
