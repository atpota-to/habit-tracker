// Services/FeedService.swift (owner 03; docs/ios/port/03-services.md §2.8.7,
// §3.8; `src/services/feedService.js`): the AppView's reads behind Friends, a
// profile, Activity and the like and reply counts.
//
// Nothing here throws, and a read that failed is never none: it answers empty
// and `onError` hears it, once, so a screen can say it couldn't load. The block
// read comes first in all of them: a page that can't say whom to leave out
// answers nothing (blocks fail closed). With no AppView every read is empty and
// asks nobody.
//
// `blockedDids` and `localOutgoing` are the store's `ownBlockRead()` in every
// one of them (00 C-99): your own blocks, and whether the store has loaded them
// and so speaks for them.

import Foundation

/// Who follows whom, between a viewer and an owner; nil when there was nothing
/// to ask (no AppView, someone unnamed, or your own tracker).
public struct Relationship: Sendable, Hashable {
    public var viewerFollowsOwner: Bool?
    public var ownerFollowsViewer: Bool?

    public init(viewerFollowsOwner: Bool? = nil, ownerFollowsViewer: Bool? = nil) {
        self.viewerFollowsOwner = viewerFollowsOwner
        self.ownerFollowsViewer = ownerFollowsViewer
    }
}

/// A public reply under one entry.
public struct ThreadComment: Sendable, Equatable, Codable {
    public var uri: String
    public var did: String
    public var handle: String?
    public var text: String?
    public var createdAt: String?

    public init(uri: String, did: String, handle: String? = nil, text: String? = nil, createdAt: String? = nil) {
        self.uri = uri
        self.did = did
        self.handle = handle
        self.text = text
        self.createdAt = createdAt
    }
}

/// What one entry got: its likes, and its replies, oldest first.
public struct EngagementCounts: Sendable, Equatable {
    public var likeCount: Int
    public var likedByMe: Bool
    public var comments: [ThreadComment]

    public init(likeCount: Int = 0, likedByMe: Bool = false, comments: [ThreadComment] = []) {
        self.likeCount = likeCount
        self.likedByMe = likedByMe
        self.comments = comments
    }
}

/// The blocks on either side of an account: who it blocked, and who blocked it.
public struct BlockEdges: Sendable, Hashable {
    public var outgoing: Set<String>
    public var incoming: Set<String>

    public init(outgoing: Set<String> = [], incoming: Set<String> = []) {
        self.outgoing = outgoing
        self.incoming = incoming
    }
}

public struct FeedService: Sendable {
    /// The record a like or a reply under a feed item names.
    public static let subjectCollection = TrackerCollection.entry.nsid

    private static let entries = "trackerapp_entry_records"
    private static let trackers = "trackerapp_tracker_records"
    private static let follows = "trackerapp_follow_records"
    private static let likes = "trackerapp_like_records"
    private static let comments = "trackerapp_comment_records"
    private static let blocks = "trackerapp_block_records"

    private let db: AppViewClient?
    private let bsky: BskyService
    private let levels: LevelingService
    private let levelCache: UserLevelCache

    public init(db: AppViewClient?, bsky: BskyService, levels: LevelingService, levelCache: UserLevelCache) {
        self.db = db
        self.bsky = bsky
        self.levels = levels
        self.levelCache = levelCache
    }

    // MARK: Blocks

    /// The AppView's blocks on either side of `viewerDid`. Both sides are empty
    /// for a read that failed, which `onError` hears: that answer isn't one to
    /// keep.
    public func loadBlockEdges(viewerDid: String?, onError: ReadErrorHandler? = nil) async -> BlockEdges {
        let (edges, error) = await blockEdgesRead(viewerDid: viewerDid)
        if let error { onError?(error) }
        return edges
    }

    /// The accounts to hide from `viewerDid`: a blocked pair sees nothing of
    /// each other, whichever of them blocked. `extra` is the viewer's own
    /// blocks from the store. With `localOutgoing` it is all of them, and the
    /// AppView's rows of whom you blocked, which outlive an Unblock until it is
    /// indexed, don't count; without, they do. A read that failed gives `extra`
    /// alone, and `onError` hears it.
    public func loadBlockExclusion(viewerDid: String?, extra: [String] = [], localOutgoing: Bool = false,
                                   onError: ReadErrorHandler? = nil) async -> Set<String> {
        let (exclude, error) = await blockExclusionRead(viewerDid: viewerDid, extra: extra, localOutgoing: localOutgoing)
        if let error { onError?(error) }
        return exclude
    }

    /// `loadBlockEdges` with its failure beside its answer, for the reads that
    /// are built on it.
    func blockEdgesRead(viewerDid: String?) async -> (edges: BlockEdges, error: (any Error)?) {
        guard let db, let viewer = Self.named(viewerDid) else { return (BlockEdges(), nil) }
        let value = PostgRESTQuery.quoted(viewer)
        let answer = await db.execute(PostgRESTQuery(Self.blocks).select("did,subject_did")
            .or("did.eq.\(value),subject_did.eq.\(value)"))
        if let error = answer.error { return (BlockEdges(), error) }
        var edges = BlockEdges()
        for row in answer.rows {
            let author = SocialRows.text(row, "did"), subject = SocialRows.text(row, "subject_did")
            if author == viewer, let subject {
                edges.outgoing.insert(subject)
            } else if subject == viewer, let author {
                edges.incoming.insert(author)
            }
        }
        return (edges, nil)
    }

    /// `loadBlockExclusion` with its failure beside its answer.
    func blockExclusionRead(viewerDid: String?, extra: [String], localOutgoing: Bool) async
        -> (exclude: Set<String>, error: (any Error)?) {
        var exclude = Set(extra.filter { !$0.isEmpty })
        let (edges, error) = await blockEdgesRead(viewerDid: viewerDid)
        if !localOutgoing { exclude.formUnion(edges.outgoing) }
        exclude.formUnion(edges.incoming)
        return (exclude, error)
    }

    // MARK: Who follows whom

    /// Whether a viewer and an owner follow each other, for the likes and
    /// replies gate; nil on both sides when there is nothing to ask. A count
    /// that couldn't be read is no follow, and `onError` hears it: that answer
    /// isn't one to keep. Your own follows are better read from the store.
    public func loadRelationship(viewerDid: String?, ownerDid: String?, onError: ReadErrorHandler? = nil) async -> Relationship {
        guard let db, let viewer = Self.named(viewerDid), let owner = Self.named(ownerDid), viewer != owner else {
            return Relationship()
        }
        async let following = db.execute(Self.followCount.eq("did", viewer).eq("subject_did", owner))
        async let followed = db.execute(Self.followCount.eq("did", owner).eq("subject_did", viewer))
        let (a, b) = await (following, followed)
        if let error = a.error ?? b.error { onError?(error) }
        return Relationship(viewerFollowsOwner: (a.count ?? 0) > 0, ownerFollowsViewer: (b.count ?? 0) > 0)
    }

    /// Whom `did` follows.
    public func loadFollowingDids(_ did: String?, onError: ReadErrorHandler? = nil) async -> [String] {
        guard let db, let did = Self.named(did) else { return [] }
        let answer = await db.execute(PostgRESTQuery(Self.follows).select("subject_did").eq("did", did))
        return Self.heard(answer, onError).map { rows in SocialRows.unique(rows.map { SocialRows.text($0, "subject_did") }) } ?? []
    }

    /// Who follows `did`, the latest first.
    public func loadFollowerDids(_ did: String?, limit: Int = 200, onError: ReadErrorHandler? = nil) async -> [String] {
        guard let db, let did = Self.named(did) else { return [] }
        let answer = await db.execute(PostgRESTQuery(Self.follows).select("did").eq("subject_did", did)
            .order("indexed_at", ascending: false).limit(limit))
        return Self.heard(answer, onError).map { rows in SocialRows.unique(rows.map { SocialRows.text($0, "did") }) } ?? []
    }

    /// How many follow `did`, and how many it follows. One that couldn't be
    /// counted is 0, and `onError` hears the first failure.
    public func loadFollowCounts(_ did: String?, onError: ReadErrorHandler? = nil) async -> (followers: Int, following: Int) {
        guard let db, let did = Self.named(did) else { return (0, 0) }
        async let followers = db.execute(Self.followCount.eq("subject_did", did))
        async let following = db.execute(Self.followCount.eq("did", did))
        let (a, b) = await (followers, following)
        if let error = a.error ?? b.error { onError?(error) }
        return (a.count ?? 0, b.count ?? 0)
    }

    // MARK: The feeds

    /// Everyone's public activity, newest first. `before` is the last item's
    /// `indexedAt`, for the page after it.
    public func loadGlobalFeed(viewerDid: String?, blockedDids: [String] = [], localOutgoing: Bool = false, limit: Int = 40,
                               before: String? = nil, onError: ReadErrorHandler? = nil) async -> [FeedItem] {
        guard let db else { return [] }
        let (exclude, failure) = await blockExclusionRead(viewerDid: viewerDid, extra: blockedDids, localOutgoing: localOutgoing)
        if let failure {
            onError?(failure)
            return []
        }
        var query = Self.publicEntries.order("indexed_at", ascending: false).limit(limit)
        if !exclude.isEmpty {
            let list = exclude.sorted().map(PostgRESTQuery.quoted).joined(separator: ",")
            query = query.not("did", "in", "(\(list))")
        }
        guard let rows = Self.heard(await db.execute(Self.page(query, before: before)), onError) else { return [] }
        return await enrichEntries(rows, viewerDid: viewerDid, exclude: exclude)
    }

    /// Public activity from the accounts `did` follows, newest first.
    /// `followees` is the store's own list, which has a Follow just tapped;
    /// without one the AppView's is read. `followingCount` is how many were
    /// asked about, so a screen can tell "you follow nobody" from "nobody you
    /// follow has logged".
    public func loadFollowingFeed(did: String?, followees: [String]? = nil, blockedDids: [String] = [], localOutgoing: Bool = false,
                                  limit: Int = 40, before: String? = nil, onError: ReadErrorHandler? = nil) async
        -> (items: [FeedItem], followingCount: Int) {
        let given = (followees ?? []).filter { !$0.isEmpty }.count
        guard let db else { return ([], given) }
        let (exclude, failure) = await blockExclusionRead(viewerDid: did, extra: blockedDids, localOutgoing: localOutgoing)
        if let failure {
            onError?(failure)
            return ([], given)
        }
        let all: [String]
        if let followees, !followees.isEmpty {
            all = SocialRows.unique(followees)
        } else {
            all = await loadFollowingDids(did)
        }
        let targets = all.filter { !exclude.contains($0) }
        guard !targets.isEmpty else { return ([], 0) }
        let query = Self.publicEntries.in("did", targets).order("indexed_at", ascending: false).limit(limit)
        guard let rows = Self.heard(await db.execute(Self.page(query, before: before)), onError) else { return ([], targets.count) }
        return (await enrichEntries(rows, viewerDid: did, exclude: exclude), targets.count)
    }

    /// One account's public activity, newest first; nothing across a block.
    public func loadUserFeed(did: String?, viewerDid: String?, blockedDids: [String] = [], localOutgoing: Bool = false,
                             limit: Int = 30, before: String? = nil, onError: ReadErrorHandler? = nil) async -> [FeedItem] {
        guard let db, let did = Self.named(did) else { return [] }
        let (exclude, failure) = await blockExclusionRead(viewerDid: viewerDid, extra: blockedDids, localOutgoing: localOutgoing)
        if let failure {
            onError?(failure)
            return []
        }
        if exclude.contains(did) { return [] }
        let query = PostgRESTQuery(Self.entries).select().eq("did", did).eq("visibility", "public").or(Self.notImported)
            .order("indexed_at", ascending: false).limit(limit)
        guard let rows = Self.heard(await db.execute(Self.page(query, before: before)), onError) else { return [] }
        return await enrichEntries(rows, viewerDid: viewerDid, exclude: exclude)
    }

    /// Which of `dids` support the app now. A read that failed is nobody: it is
    /// only a badge (`SupporterService.readSupporterSet` tells the two apart).
    public func loadSupporterSet(_ dids: [String?]) async -> Set<String> {
        let unique = SocialRows.unique(dids)
        guard let db, !unique.isEmpty else { return [] }
        return Set(await db.execute(SupporterService.supporters(among: unique)).rows.compactMap { SocialRows.text($0, "did") })
    }

    /// An account's public trackers, the newest first, each with its record.
    public func loadPublicTrackers(_ did: String?, limit: Int = 30, onError: ReadErrorHandler? = nil) async -> [DiscoveryRow] {
        guard let db, let did = Self.named(did) else { return [] }
        let answer = await db.execute(DiscoveryRow.view.eq("did", did).order("created_at", ascending: false).limit(limit))
        return Self.heard(answer, onError)?.compactMap(DiscoveryRow.init(row:)) ?? []
    }

    // MARK: One entry's likes and replies

    /// The likes and public replies on one record, less those of anyone on
    /// either side of a block. If any of the three reads fails the answer is
    /// zero, and `onError` hears one of them.
    public func loadEngagement(subjectUri: String?, viewerDid: String?, blockedDids: [String] = [], localOutgoing: Bool = false,
                               onError: ReadErrorHandler? = nil) async -> EngagementCounts {
        guard let db, let subject = Self.named(subjectUri) else { return EngagementCounts() }
        async let excluded = blockExclusionRead(viewerDid: viewerDid, extra: blockedDids, localOutgoing: localOutgoing)
        async let likesRead = db.execute(PostgRESTQuery(Self.likes).select("did").eq("subject", subject))
        async let commentsRead = db.execute(PostgRESTQuery(Self.comments).select("uri,did,handle,text,created_at,indexed_at")
            .eq("visibility", "public").eq("subject", subject).order("indexed_at"))
        let ((exclude, failure), likes, comments) = await (excluded, likesRead, commentsRead)
        if let error = failure ?? likes.error ?? comments.error {
            onError?(error)
            return EngagementCounts()
        }
        let likers = likes.rows.map { SocialRows.text($0, "did") }.filter { !Self.hidden($0, by: exclude) }
        let viewer = Self.named(viewerDid)
        return EngagementCounts(
            likeCount: likers.count, likedByMe: viewer != nil && likers.contains(viewer),
            comments: comments.rows.compactMap { row in
                guard let uri = SocialRows.text(row, "uri"), let did = SocialRows.text(row, "did"),
                      !exclude.contains(did) else { return nil }
                return ThreadComment(uri: uri, did: did, handle: row["handle"]?.stringValue, text: row["text"]?.stringValue,
                                     createdAt: SocialRows.text(row, "created_at") ?? SocialRows.text(row, "indexed_at"))
            })
    }

    // MARK: Rows as items

    /// Entry rows as the feeds' items: each with its tracker's words, who
    /// logged it, their level and badge, and what it got. The six reads go out
    /// together, and one that fails leaves only its own part out.
    ///
    /// Every item is for a broadcast surface: a form's row has its public
    /// columns' values alone, and a workout its route only while the tracker's
    /// routes are public and the line says it was trimmed.
    func enrichEntries(_ entries: [JSONObject], viewerDid: String?, exclude: Set<String>) async -> [FeedItem] {
        // The queries leave these out already; an old page's cursor might not.
        let rows = entries.compactMap { row in
            Self.hidden(SocialRows.text(row, "did"), by: exclude) ? nil : SocialRows.text(row, "uri").map { (uri: $0, row: row) }
        }
        guard let db, !rows.isEmpty else { return [] }
        let subjects = rows.map(\.uri)
        let actors = SocialRows.unique(rows.map { SocialRows.text($0.row, "did") })

        async let trackersRead = trackerWords(SocialRows.unique(rows.map { SocialRows.text($0.row, "tracker_uri") }), db)
        async let likesRead = db.execute(PostgRESTQuery(Self.likes).select("subject,did").in("subject", subjects))
        async let commentsRead = db.execute(PostgRESTQuery(Self.comments).select("subject,did").eq("visibility", "public")
            .in("subject", subjects))
        async let profilesRead = bsky.getProfiles(actors)
        async let levelsRead = levels.loadLevels(actors)
        async let supportersRead = loadSupporterSet(actors)
        let (trackers, likes, comments) = await (trackersRead, likesRead, commentsRead)
        let (profiles, xp, supporters) = await (profilesRead, levelsRead, supportersRead)
        // So a level chip elsewhere, a reply's, doesn't ask again.
        await levelCache.prime(xp)

        let viewer = Self.named(viewerDid)
        var likeCount: [String: Int] = [:], commentCount: [String: Int] = [:], mine = Set<String>()
        for like in likes.rows {
            let did = SocialRows.text(like, "did")
            guard let subject = SocialRows.text(like, "subject"), !Self.hidden(did, by: exclude) else { continue }
            likeCount[subject, default: 0] += 1
            if let viewer, did == viewer { mine.insert(subject) }
        }
        for comment in comments.rows {
            guard let subject = SocialRows.text(comment, "subject"),
                  !Self.hidden(SocialRows.text(comment, "did"), by: exclude) else { continue }
            commentCount[subject, default: 0] += 1
        }

        return rows.map { uri, row in
            let did = SocialRows.text(row, "did"), trackerUri = SocialRows.text(row, "tracker_uri")
            var item = (trackerUri.flatMap { trackers?[$0] } ?? TrackerWords()).item(uri, trackerUri, row)
            // Nothing says which columns are off their owner's profile.
            if trackers == nil { item.fields = nil }
            let person = did.flatMap { profiles[$0] }, level = did.flatMap { xp[$0] }
            item.actorDid = did
            item.actorHandle = Self.named(person?.handle) ?? SocialRows.text(row, "handle")
            item.actorName = Self.named(person?.displayName) ?? item.actorHandle
            item.actorAvatar = person?.avatar ?? ""
            item.actorXp = level?.xp
            item.actorFlair = level?.equippedBadge ?? ""
            item.actorSupporter = did.map(supporters.contains) ?? false
            item.likeCount = likeCount[uri] ?? 0
            item.likedByMe = mine.contains(uri)
            item.commentCount = commentCount[uri] ?? 0
            return item
        }
    }

    /// nil when they couldn't be read, which isn't trackers that are gone.
    private func trackerWords(_ uris: [String], _ db: AppViewClient) async -> [String: TrackerWords]? {
        if uris.isEmpty { return [:] }
        // No column sql/025 or later adds is named: on an AppView without it the
        // whole read would fail, and every card would lose its tracker. What
        // those hold is read from the record.
        let answer = await db.execute(PostgRESTQuery(Self.trackers)
            .select("uri,name,icon,kind,input_method,unit,scale,color,fields,engagement,record").in("uri", uris))
        if answer.error != nil { return nil }
        return answer.rows.reduce(into: [:]) { out, row in
            if let uri = SocialRows.text(row, "uri") { out[uri] = TrackerWords(uri: uri, row: row) }
        }
    }

    // MARK: Pieces

    private static let notImported = "backfill.is.null,backfill.eq.false"

    /// Everyone's public entries, less imported history.
    private static let publicEntries = PostgRESTQuery(entries).select().eq("visibility", "public").or(notImported)

    /// A query that only counts follows.
    private static let followCount = PostgRESTQuery(follows).select("*", count: .exact, head: true)

    private static func page(_ query: PostgRESTQuery, before: String?) -> PostgRESTQuery {
        named(before).map { query.lt("indexed_at", $0) } ?? query
    }

    /// An answer's rows, or nil once its failure has been heard.
    private static func heard(_ answer: PostgRESTResponse, _ onError: ReadErrorHandler?) -> [JSONObject]? {
        guard let error = answer.error else { return answer.rows }
        onError?(error)
        return nil
    }

    private static func hidden(_ did: String?, by exclude: Set<String>) -> Bool {
        did.map(exclude.contains) ?? false
    }

    private static func named(_ text: String?) -> String? {
        text.flatMap { $0.isEmpty ? nil : $0 }
    }
}

/// What every row of one tracker repeats, read off the AppView's tracker row
/// once; all of it empty for a row whose tracker isn't there.
private struct TrackerWords {
    var row: JSONObject = [:]
    /// The tracker's record, under its URI; nil without the row.
    var tracker: TrackerRef?
    var fieldSchema: [FieldDef]?
    var goal: Goal?
    var rating: RatingDef?

    init() {}

    init(uri: String, row: JSONObject) {
        self.row = row
        let record = TrackerValue(raw: row["record"]?.objectValue ?? [:])
        tracker = TrackerRef(uri: uri, rkey: "", collection: "", value: record.raw)
        fieldSchema = row["fields"]?.arrayValue?.compactMap(FieldDef.init(json:))
        goal = record.goal
        rating = record.read("rating")
    }

    /// The column, else what the record says: the consumer stopped filling some
    /// of them (sql/019), a `scale` of 0 among them.
    private func value(_ key: String) -> JSONValue? {
        row[key].flatMap { jsTruthy($0) ? $0 : nil } ?? tracker?.value[key].flatMap { jsTruthy($0) ? $0 : nil }
    }

    private func text(_ key: String) -> String? { value(key).map(jsString) }

    func item(_ uri: String, _ trackerUri: String?, _ e: JSONObject) -> FeedItem {
        let record = e["record"]?.objectValue ?? [:], says = tracker?.value ?? [:]
        let measured = !jsTruthy(says["connection"])
        let isWorkout = says["entryMode"]?.stringValue == FormEntryMode.workout.rawValue
        let values = [e["fields"], record["fields"]].compactMap { $0 }.first { jsTruthy($0) }
        return FeedItem(
            id: uri, uri: uri, trackerUri: trackerUri,
            substrate: SocialRows.text(e, "tracker_kind") ?? SocialRows.text(row, "kind") ?? Substrate.number.rawValue,
            inputMethod: SocialRows.text(row, "input_method"), engagement: SocialRows.text(row, "engagement"),
            name: SocialRows.text(row, "name") ?? "a tracker", icon: SocialRows.text(row, "icon") ?? "",
            color: text("color") ?? "", unit: text("unit") ?? "", scale: SocialRows.whole(value("scale")),
            goal: goal, rating: rating, fieldSchema: fieldSchema,
            dimension: measured ? SocialRows.text(says, "dimension") : nil,
            unitOverride: measured ? SocialRows.text(says, "unitOverride") : nil,
            entryMode: isWorkout ? FormEntryMode.workout.rawValue : nil,
            sport: isWorkout ? SocialRows.text(says, "sport") : nil,
            route: route(uri, record),
            date: SocialRows.text(e, "entry_date"),
            createdAt: SocialRows.text(e, "created_at") ?? SocialRows.text(e, "indexed_at"),
            startedAt: SocialRows.text(e, "started_at") ?? SocialRows.text(record, "startedAt"),
            endedAt: SocialRows.text(e, "ended_at") ?? SocialRows.text(record, "endedAt"),
            indexedAt: SocialRows.text(e, "indexed_at"), value: e["value"]?.doubleValue,
            title: SocialRows.text(e, "title") ?? "", note: SocialRows.text(e, "note") ?? "",
            choice: SocialRows.text(e, "choice") ?? "",
            fields: FeedItem.broadcastItemFields(schema: value("fields")?.arrayValue, values?.arrayValue)?
                .compactMap(FieldValue.init(json:)),
            images: record["images"]?.arrayValue?.compactMap(EntryImage.init(json:)) ?? [])
    }

    /// The polyline from the entry's whole record, never the AppView's `route`
    /// column, which says nothing of how it was trimmed; nil without the
    /// tracker to say its routes are public.
    private func route(_ uri: String, _ record: JSONObject) -> String? {
        guard let tracker, jsTruthy(record["route"]) else { return nil }
        return FieldPrivacy.broadcastRoute(tracker, EntryRef(uri: uri, rkey: "", collection: FeedService.subjectCollection,
                                                             value: record))?.polyline
    }
}
