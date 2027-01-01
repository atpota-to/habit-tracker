// Services/ChallengeService.swift (owner 03; docs/ios/port/03-services.md
// §2.8.8, §3.8; `src/services/challengeService.js`): what the AppView knows of
// public challenges: a board, how many are in one, the ones open to join, and
// the first person you follow in one.
//
// Nothing here throws. `answered` says the AppView replied and `failed` that
// it couldn't, so a screen can tell "nobody has logged yet" (answered, empty)
// from "not on yet" (neither) and "couldn't read it just now" (failed). A
// challenge in a space is off the firehose, so for one every call answers as
// if there were no AppView: its board comes from its members' own repos.

import Foundation

/// One person's place on a public challenge's board, as the
/// `trackerapp_challenge_leaderboard` view gives it, in no order: `rankBy`
/// says which figure ranks them.
public struct StandingRow: Sendable, Equatable, Codable {
    public var participantDid: String
    public var participantHandle: String?
    /// The sum inside the window, as stored: a scaled whole number, or seconds
    /// for a time tracker. nil when it is only counted in days.
    public var total: Double?
    public var daysLogged: Int
    public var rankBy: String

    public init(participantDid: String, participantHandle: String? = nil, total: Double? = nil, daysLogged: Int = 0,
                rankBy: String = "") {
        self.participantDid = participantDid
        self.participantHandle = participantHandle
        self.total = total
        self.daysLogged = daysLogged
        self.rankBy = rankBy
    }

    private enum CodingKeys: String, CodingKey {
        case participantDid = "participant_did"
        case participantHandle = "participant_handle"
        case total
        case daysLogged = "days_logged"
        case rankBy = "rank_by"
    }

    /// The view's row; nil for one that names nobody.
    init?(row: JSONObject) {
        guard let did = SocialRows.text(row, "participant_did") else { return nil }
        let total = row["total"].flatMap { $0.isNull ? nil : jsNumber($0) }
        self.init(participantDid: did, participantHandle: SocialRows.text(row, "participant_handle"),
                  total: total.flatMap { $0.isFinite ? $0 : nil }, daysLogged: SocialRows.whole(row["days_logged"]),
                  rankBy: SocialRows.text(row, "rank_by") ?? "")
    }
}

/// A public challenge someone could join.
public struct OpenChallenge: Sendable, Equatable {
    public var uri: String
    public var did: String
    /// "" when the AppView has none.
    public var handle: String
    /// The challenge's record.
    public var value: JSONObject
    /// How many have joined; 0 when that couldn't be read.
    public var joined: Int

    public init(uri: String, did: String, handle: String = "", value: JSONObject, joined: Int = 0) {
        self.uri = uri
        self.did = did
        self.handle = handle
        self.value = value
        self.joined = joined
    }
}

public struct ChallengeService: Sendable {
    /// A follow list goes in the query; past this it is read in part.
    public static let maxInList = 100
    public static let columns = "uri,did,handle,name,start_date,end_date,visibility,record"

    private static let leaderboard = "trackerapp_challenge_leaderboard"
    private static let challenges = "trackerapp_challenge_records"
    /// A board's own view, which leaves out a participant a moderator stopped
    /// showing and a hidden challenge's rows (sql/036, web D-52); on an index
    /// without it, the leaderboard itself.
    static let standings = "trackerapp_challenge_standings"
    /// Starting soon's own view, which leaves out challenges made by accounts
    /// a moderator keeps off the feeds; on an index without it, the table.
    static let openChallenges = "trackerapp_challenge_discovery"
    private static let participants = "trackerapp_challenge_participant_records"
    /// `CHALLENGE_SUBSTRATES`: what a challenge can count.
    private static let countable: Set<String> = ["number", "time", "list", "dataset", "project"]

    private let db: AppViewClient?

    public init(db: AppViewClient?) {
        self.db = db
    }

    /// Whether there is an AppView to ask (it may still hold nothing yet).
    public var readsConfigured: Bool { db != nil }

    /// `db`, for a challenge it could know: one named, and not in a space.
    private func db(for uri: String?) -> (AppViewClient, String)? {
        guard let db, let uri, !uri.isEmpty, !SpaceURI.isSpace(uri) else { return nil }
        return (db, uri)
    }

    /// A public challenge's board, unordered. A measured challenge's `total`
    /// is in its dimension's base unit, and nobody measuring something else is
    /// on it.
    public func loadChallengeStandings(_ uri: String?, limit: Int = 200) async
        -> (rows: [StandingRow], answered: Bool, failed: Bool) {
        guard let (db, uri) = db(for: uri) else { return ([], false, false) }
        let answer = await db.execute(
            PostgRESTQuery(Self.leaderboard).select("participant_did,participant_handle,total,days_logged,rank_by")
                .eq("challenge_uri", uri).limit(limit), onView: Self.standings)
        guard answer.error == nil else { return ([], false, true) }
        return (answer.rows.compactMap(StandingRow.init(row:)), true, false)
    }

    /// How many are in a public challenge: those who joined, whether or not
    /// they have logged. nil unless the AppView answered.
    public func countChallengePeople(_ uri: String?) async -> (count: Int?, answered: Bool, failed: Bool) {
        guard let (db, uri) = db(for: uri) else { return (nil, false, false) }
        let answer = await db.execute(
            PostgRESTQuery(Self.participants).select("challenge_uri", count: .exact, head: true).eq("challenge_uri", uri))
        guard answer.error == nil else { return (nil, false, true) }
        // An answer without a count reads as nobody, as the web's `Number(null)` does.
        return (max(0, answer.count ?? 0), true, false)
    }

    /// Public challenges to join: those still to start, soonest first, then,
    /// while there is room, those running now, the latest started first. Left
    /// out: `exclude` (yours and the ones you are in), `blocked` accounts',
    /// invite-only ones that don't name `viewerDid`, and kinds a challenge
    /// can't count (games). `page` is how many of each the AppView is asked for.
    public func loadOpenChallenges(exclude: [String] = [], blocked: Set<String>? = nil, viewerDid: String? = nil,
                                   limit: Int = 6, page: Int = 24, now: Date) async
        -> (items: [OpenChallenge], answered: Bool, failed: Bool) {
        guard let db else { return ([], false, false) }
        let nowISO = ISOTime.string(now)
        let skip = Set(exclude)
        func open(_ rows: [JSONObject]) -> [OpenChallenge] {
            rows.compactMap { row in
                guard let uri = SocialRows.text(row, "uri"), !skip.contains(uri),
                      let record = row["record"]?.objectValue,
                      let substrate = record["substrate"]?.stringValue, Self.countable.contains(substrate) else { return nil }
                let did = SocialRows.text(row, "did") ?? ""
                if blocked?.contains(did) == true { return nil }
                let allowed = record["allowlist"]?.arrayValue ?? []
                guard allowed.isEmpty || viewerDid.map({ !$0.isEmpty && allowed.contains(.string($0)) }) == true else { return nil }
                return OpenChallenge(uri: uri, did: did, handle: SocialRows.text(row, "handle") ?? "", value: record)
            }
        }
        let published = PostgRESTQuery(Self.challenges).select(Self.columns).eq("visibility", "public")
        let upcoming = await db.execute(published.gt("start_date", nowISO).order("start_date").limit(page), onView: Self.openChallenges)
        guard upcoming.error == nil else { return ([], false, true) }
        var picked = Array(open(upcoming.rows).prefix(max(0, limit)))
        if picked.count < limit {
            // This one failing only leaves the list shorter.
            let running = await db.execute(
                published.lte("start_date", nowISO).gte("end_date", nowISO).order("start_date", ascending: false).limit(page),
                onView: Self.openChallenges)
            let have = Set(picked.map(\.uri))
            picked += open(running.rows).filter { !have.contains($0.uri) }.prefix(limit - picked.count)
        }
        let counts = await withTaskGroup(of: (Int, Int).self) { group in
            for (i, item) in picked.enumerated() {
                group.addTask { (i, await self.countChallengePeople(item.uri).count ?? 0) }
            }
            return await group.reduce(into: [Int: Int]()) { $0[$1.0] = $1.1 }
        }
        for i in picked.indices { picked[i].joined = counts[i] ?? 0 }
        return (picked, true, false)
    }

    /// The first of `dids` (people you follow) to have joined a public
    /// challenge: "214 people in, including Jonas". nil when none has, or
    /// while the AppView can't say. Only the first `maxInList` are asked about.
    public func firstFollowedIn(_ uri: String?, dids: [String]) async -> String? {
        let list = Array(SocialRows.dids(dids).prefix(Self.maxInList))
        guard let (db, uri) = db(for: uri), !list.isEmpty else { return nil }
        let answer = await db.execute(
            PostgRESTQuery(Self.participants).select("did,created_at").eq("challenge_uri", uri).in("did", list)
                .order("created_at").limit(1))
        return answer.error == nil ? SocialRows.text(answer.rows.first, "did") : nil
    }
}
