// The one row shape every social surface reads (docs/ios/port/
// 06-utils-social.md §3.3, §3.4; `src/utils/feed.js`, `src/utils/feedItem.js`;
// C-151, C-160): an entry of someone's with its tracker's words and who
// logged it. Built by `FeedService.enrichEntries`, `buildFeed` and the
// Friends feed; read by 04's `Readings`, which is why the shape lives here
// before 06's functions on it.
//
// Strings stay raw where the JS compares raw strings. `Codable` keys are the
// property names, the JS keys; `init(from:)` is written by hand because rows
// and snapshots leave out any key at its default, a JSON null reads as the
// default (JS `|| ''`), and `scale` and `value` may be any JSON number.

import Foundation

public enum FeedItemKind: String, Codable, Sendable, Hashable, CaseIterable { case entry, milestone }

public struct FeedItem: Sendable, Hashable, Codable, Identifiable {
    public var id: String
    public var type: FeedItemKind
    /// The entry's at-uri (a `buildFeed` row's: the tracker's).
    public var uri: String?
    public var rkey: String?
    public var trackerUri: String?
    public var milestoneId: String?
    // Who.
    public var actorDid: String?
    public var actorHandle: String?
    public var actorName: String?
    public var actorAvatar: String
    public var actorXp: Int?
    public var actorFlair: String?
    /// nil: not said (only AppView rows say).
    public var actorSupporter: Bool?
    // The tracker's words.
    /// Raw (`number`, `time`, …).
    public var substrate: String?
    public var inputMethod: String?
    /// The raw mode.
    public var engagement: String?
    public var name: String
    public var icon: String
    /// A raw label id or a legacy hex.
    public var color: String?
    public var unit: String
    public var scale: Int
    public var goal: Goal?
    public var rating: RatingDef?
    public var fieldSchema: [FieldDef]?
    // What `FigureHelpers.itemTracker` reads (C-160), each only when the JS
    // sets its key.
    /// Raw; never on a connected tracker's item.
    public var dimension: String?
    /// The owner's pin, raw; read only for the owner.
    public var unitOverride: String?
    /// `workout` only (a cricket game's never rides).
    public var entryMode: String?
    /// Raw as stored; only with `entryMode` `workout`.
    public var sport: String?
    /// A PUBLIC route's polyline only.
    public var route: String?
    // The entry.
    public var date: String?
    public var createdAt: String?
    public var startedAt: String?
    public var endedAt: String?
    public var indexedAt: String?
    /// nil: absent (a dataset row).
    public var value: Double?
    public var title: String
    public var note: String
    public var choice: String
    public var fields: [FieldValue]?
    public var result: String
    public var images: [EntryImage]
    // Counts (nil: not read).
    public var likeCount: Int?
    public var likedByMe: Bool?
    public var commentCount: Int?
    // Your own item's extras.
    public var total: String?
    public var mine: Bool
    public var live: Bool
    /// A counter's daily target, a real number.
    public var target: Double?
    public var ratingLabels: [String]?
    public var ratingMin: Int?
    public var tracker: TrackerRef?
    public var entry: EntryRef?

    public init(id: String, type: FeedItemKind = .entry, uri: String? = nil, rkey: String? = nil,
                trackerUri: String? = nil, milestoneId: String? = nil, actorDid: String? = nil,
                actorHandle: String? = nil, actorName: String? = nil, actorAvatar: String = "",
                actorXp: Int? = nil, actorFlair: String? = nil, actorSupporter: Bool? = nil,
                substrate: String? = nil, inputMethod: String? = nil, engagement: String? = nil,
                name: String = "Untitled", icon: String = "", color: String? = nil, unit: String = "",
                scale: Int = 0, goal: Goal? = nil, rating: RatingDef? = nil, fieldSchema: [FieldDef]? = nil,
                dimension: String? = nil, unitOverride: String? = nil, entryMode: String? = nil,
                sport: String? = nil, route: String? = nil, date: String? = nil, createdAt: String? = nil,
                startedAt: String? = nil, endedAt: String? = nil, indexedAt: String? = nil, value: Double? = nil,
                title: String = "", note: String = "", choice: String = "", fields: [FieldValue]? = nil,
                result: String = "", images: [EntryImage] = [], likeCount: Int? = nil, likedByMe: Bool? = nil,
                commentCount: Int? = nil, total: String? = nil, mine: Bool = false, live: Bool = false,
                target: Double? = nil, ratingLabels: [String]? = nil, ratingMin: Int? = nil,
                tracker: TrackerRef? = nil, entry: EntryRef? = nil) {
        self.id = id
        self.type = type
        self.uri = uri
        self.rkey = rkey
        self.trackerUri = trackerUri
        self.milestoneId = milestoneId
        self.actorDid = actorDid
        self.actorHandle = actorHandle
        self.actorName = actorName
        self.actorAvatar = actorAvatar
        self.actorXp = actorXp
        self.actorFlair = actorFlair
        self.actorSupporter = actorSupporter
        self.substrate = substrate
        self.inputMethod = inputMethod
        self.engagement = engagement
        self.name = name
        self.icon = icon
        self.color = color
        self.unit = unit
        self.scale = scale
        self.goal = goal
        self.rating = rating
        self.fieldSchema = fieldSchema
        self.dimension = dimension
        self.unitOverride = unitOverride
        self.entryMode = entryMode
        self.sport = sport
        self.route = route
        self.date = date
        self.createdAt = createdAt
        self.startedAt = startedAt
        self.endedAt = endedAt
        self.indexedAt = indexedAt
        self.value = value
        self.title = title
        self.note = note
        self.choice = choice
        self.fields = fields
        self.result = result
        self.images = images
        self.likeCount = likeCount
        self.likedByMe = likedByMe
        self.commentCount = commentCount
        self.total = total
        self.mine = mine
        self.live = live
        self.target = target
        self.ratingLabels = ratingLabels
        self.ratingMin = ratingMin
        self.tracker = tracker
        self.entry = entry
    }

    public init(from decoder: any Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        let number = { (key: CodingKeys) in FeedItem.number(try c.decodeIfPresent(JSONValue.self, forKey: key)) }
        self.init(id: try c.decode(String.self, forKey: .id))
        type = try c.decodeIfPresent(String.self, forKey: .type).flatMap(FeedItemKind.init(rawValue:)) ?? .entry
        uri = try c.decodeIfPresent(String.self, forKey: .uri)
        rkey = try c.decodeIfPresent(String.self, forKey: .rkey)
        trackerUri = try c.decodeIfPresent(String.self, forKey: .trackerUri)
        milestoneId = try c.decodeIfPresent(String.self, forKey: .milestoneId)
        actorDid = try c.decodeIfPresent(String.self, forKey: .actorDid)
        actorHandle = try c.decodeIfPresent(String.self, forKey: .actorHandle)
        actorName = try c.decodeIfPresent(String.self, forKey: .actorName)
        actorAvatar = try c.decodeIfPresent(String.self, forKey: .actorAvatar) ?? actorAvatar
        actorXp = try c.decodeIfPresent(Int.self, forKey: .actorXp)
        actorFlair = try c.decodeIfPresent(String.self, forKey: .actorFlair)
        actorSupporter = try c.decodeIfPresent(Bool.self, forKey: .actorSupporter)
        substrate = try c.decodeIfPresent(String.self, forKey: .substrate)
        inputMethod = try c.decodeIfPresent(String.self, forKey: .inputMethod)
        engagement = try c.decodeIfPresent(String.self, forKey: .engagement)
        name = try c.decodeIfPresent(String.self, forKey: .name) ?? name
        icon = try c.decodeIfPresent(String.self, forKey: .icon) ?? icon
        color = try c.decodeIfPresent(String.self, forKey: .color)
        unit = try c.decodeIfPresent(String.self, forKey: .unit) ?? unit
        scale = try number(.scale).flatMap { Int(exactly: $0.rounded(.towardZero)) } ?? 0
        goal = try c.decodeIfPresent(Goal.self, forKey: .goal)
        rating = try c.decodeIfPresent(RatingDef.self, forKey: .rating)
        fieldSchema = try c.decodeIfPresent([FieldDef].self, forKey: .fieldSchema)
        dimension = try c.decodeIfPresent(String.self, forKey: .dimension)
        unitOverride = try c.decodeIfPresent(String.self, forKey: .unitOverride)
        entryMode = try c.decodeIfPresent(String.self, forKey: .entryMode)
        sport = try c.decodeIfPresent(String.self, forKey: .sport)
        route = try c.decodeIfPresent(String.self, forKey: .route)
        date = try c.decodeIfPresent(String.self, forKey: .date)
        createdAt = try c.decodeIfPresent(String.self, forKey: .createdAt)
        startedAt = try c.decodeIfPresent(String.self, forKey: .startedAt)
        endedAt = try c.decodeIfPresent(String.self, forKey: .endedAt)
        indexedAt = try c.decodeIfPresent(String.self, forKey: .indexedAt)
        value = try number(.value)
        title = try c.decodeIfPresent(String.self, forKey: .title) ?? title
        note = try c.decodeIfPresent(String.self, forKey: .note) ?? note
        choice = try c.decodeIfPresent(String.self, forKey: .choice) ?? choice
        fields = try c.decodeIfPresent([FieldValue].self, forKey: .fields)
        result = try c.decodeIfPresent(String.self, forKey: .result) ?? result
        images = try c.decodeIfPresent([EntryImage].self, forKey: .images) ?? images
        likeCount = try c.decodeIfPresent(Int.self, forKey: .likeCount)
        likedByMe = try c.decodeIfPresent(Bool.self, forKey: .likedByMe)
        commentCount = try c.decodeIfPresent(Int.self, forKey: .commentCount)
        total = try c.decodeIfPresent(String.self, forKey: .total)
        mine = try c.decodeIfPresent(Bool.self, forKey: .mine) ?? mine
        live = try c.decodeIfPresent(Bool.self, forKey: .live) ?? live
        target = try number(.target)
        ratingLabels = try c.decodeIfPresent([String].self, forKey: .ratingLabels)
        ratingMin = try c.decodeIfPresent(Int.self, forKey: .ratingMin)
        tracker = try c.decodeIfPresent(TrackerRef.self, forKey: .tracker)
        entry = try c.decodeIfPresent(EntryRef.self, forKey: .entry)
    }

    /// `Number(x)`; nil for an absent or null one, or one that isn't finite.
    private static func number(_ v: JSONValue?) -> Double? {
        guard !Units.isNullish(v) else { return nil }
        let n = jsNumber(v)
        return n.isFinite ? n : nil
    }

    /// What the figures read of a row (`FigureHelpers.itemTracker(figureFields)`
    /// is the JS `itemTracker(item)`).
    public var figureFields: FigureItemFields {
        FigureItemFields(tracker: tracker, trackerUri: trackerUri, uri: uri, inputMethod: inputMethod, unit: unit,
                         scale: scale, dimension: dimension, unitOverride: unitOverride,
                         fieldSchema: fieldSchema?.map(\.json), entryMode: entryMode, sport: sport)
    }

    /// The same holder as a record, for the privacy rules and the workout
    /// words: your own item's tracker, else a record of the row's own words
    /// with no collection, which they read by its fields and its `entryMode`,
    /// as the JS reads one with no `substrate`.
    public var holderRecord: TrackerRef {
        tracker ?? RepoRecord(uri: trackerUri ?? uri ?? "", rkey: "", collection: "",
                              value: FigureHelpers.itemTracker(figureFields).value)
    }
}
