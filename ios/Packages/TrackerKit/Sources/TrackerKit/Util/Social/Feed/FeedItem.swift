import Foundation

// utils/feed.js and utils/feedItem.js (06 §1.1, §1.2, §2.1, §2.2, §3.3): the
// one row shape every social surface reads, the rows built from your own
// records, someone's records read cold, the running clock and the AppView's
// discovery rows, and the words a row prints.
//
// `FeedItem.mine` is one of the social port's privacy gates (06 §0 fact 14):
// by default it keeps only a public tracker outside any space, and an entry
// whose own visibility, else its tracker's, is public.
//
// The string fields hold a record's value when it is a string; where the JS
// writes `x || fallback` a value that is truthy and no string is its text
// (`String(x)`). Numbers are read through `JSONValue` (`FeedItem.number`,
// `FeedItem.scaleOf`), never as an `Int` straight off the wire.

/// What a feed row is: an entry, or a project's finished step.
public enum FeedItemKind: String, Codable, Sendable {
    case entry, milestone
}

/// The one row shape every social surface reads (data-map §3.15), under the
/// JS's keys.
///
/// Built by `FeedService.enrichEntries` (03), `mine`, `fromRecords`,
/// `running`, `buildFeed` and `forEntry`, and decorated by `FriendsFeed`.
/// Raw strings where the JS compares raw strings.
///
/// The defaults read as the JS reads a key that is not there: `""`, 0,
/// false and `[]` are what its `x || ''`, `x || 0` and `x || []` make of
/// one. `type` is the exception: a row that says none (an AppView row, the
/// running clock) is `.entry`, where the JS's is `undefined`. Every JS
/// reader that asks for an entry by its type asks it of `mine`'s rows,
/// which always say.
///
/// As JSON it is the row itself (`row`); reading is lenient (`init(row:)`):
/// a key that is missing, `null` or of the wrong kind reads as its default.
/// `==` holds a NaN `value` or `target` equal to itself.
public struct FeedItem: Sendable, Hashable, Codable, Identifiable {
    public var id: String
    public var type: FeedItemKind = .entry
    /// The entry's at-uri (a `buildFeed` row: the tracker's URI).
    public var uri: String?
    public var rkey: String?
    public var trackerUri: String?
    public var milestoneId: String?
    // actor
    public var actorDid: String?
    public var actorHandle: String?
    public var actorName: String?
    public var actorAvatar: String = ""
    public var actorXp: Int?
    public var actorFlair: String?
    /// nil = not said (only AppView rows say).
    public var actorSupporter: Bool?
    // tracker words
    /// Raw (`number`, `time`, …); nil = absent.
    public var substrate: String?
    public var inputMethod: String?
    /// The tracker's raw engagement mode; nil = absent.
    public var engagement: String?
    public var name: String = ""
    public var icon: String = ""
    /// A raw label id or a legacy hex.
    public var color: String?
    public var unit: String = ""
    /// The tracker's scale (`scaleOf`).
    public var scale: Int = 0
    public var goal: Goal?
    public var rating: RatingDef?
    public var fieldSchema: [FieldDef]?
    // entry
    public var date: String?
    public var createdAt: String?
    public var startedAt: String?
    public var endedAt: String?
    public var indexedAt: String?
    /// The stored value (`number`); nil = absent (a dataset row).
    public var value: Double?
    /// The row held `value: null` (an AppView row of an entry indexed with
    /// no value). `value` is nil then, as for a missing key, but a JS reader
    /// tells the two apart: `Number(null)` is 0 where a missing key's is
    /// NaN (TrackerPage's `realOf`, a range goal's day). `row` and
    /// `entries(from:)` write it back as `null`. `setValue(json:)` sets the
    /// two together.
    public var valueIsNull: Bool = false
    public var title: String = ""
    public var note: String = ""
    public var choice: String = ""
    public var fields: [FieldValue]?
    public var result: String = ""
    public var images: [EntryImage] = []
    // counts (nil = not read: hasCounts is false)
    public var likeCount: Int?
    public var likedByMe: Bool?
    public var commentCount: Int?
    // own-item extras
    public var total: String?
    public var mine: Bool = false
    public var live: Bool = false
    /// decorateOwnItem: a counter's daily target (real).
    public var target: Double?
    public var ratingLabels: [String]?
    public var ratingMin: Int?
    public var tracker: TrackerRef?
    public var entry: EntryRef?

    public init(id: String, type: FeedItemKind = .entry) {
        self.id = id
        self.type = type
    }
}

/// One day of `buildFeed`: its items, newest first.
public struct FeedDay: Sendable, Hashable {
    public var date: String
    public var items: [FeedItem]

    public init(date: String, items: [FeedItem]) {
        self.date = date
        self.items = items
    }
}

// MARK: - Reading a record's values

public extension FeedItem {
    /// A stored number as the JS holds it: nil for a missing key and for
    /// `null`, else `Number(x)` (`"5"` is 5, `"x"` NaN, `true` 1).
    static func number(_ v: JSONValue?) -> Double? {
        guard let v, !v.isNull else { return nil }
        return jsNumber(v)
    }

    /// A tracker's `scale || 0`, as one whole number every reader of a row
    /// can take: a whole number as it is (held to `Int`), anything else as
    /// `fromStored` reads it (`Scale.clamp`: a fraction cut and held to
    /// 0...6, a string 0). For a whole number every JS reader agrees with
    /// this (`fromStored`, `amountText`, `fmtReal`, `!item.scale`); for a
    /// fraction or a numeric string, which the lexicon does not allow, the
    /// JS's `amountText` rounds and `fmtReal` reads the string, where this
    /// gives what `fromStored` reads.
    static func scaleOf(_ v: JSONValue?) -> Int {
        switch v {
        case .int(let whole)?: return whole
        case .double(let d)? where d.isFinite && d == d.rounded(.towardZero): return jsInt(saturating: d)
        default: return Scale.clamp(v)
        }
    }

    /// A count or a level as a whole number: any finite number, cut toward
    /// zero; nil for anything else.
    internal static func wholeNumber(_ v: JSONValue?) -> Int? {
        switch v {
        case .int(let whole)?: return whole
        case .double(let d)? where d.isFinite: return jsInt(saturating: d)
        default: return nil
        }
    }

    /// The objects of a list, as `T`; nil when the value is no list.
    internal static func objects<T: LexiconObject>(_ v: JSONValue?, as type: T.Type = T.self) -> [T]? {
        v?.arrayValue.map { list in list.compactMap { $0.objectValue.map(T.init(raw:)) } }
    }

    /// JS `x || fallback` of a value read as text.
    internal static func text(_ v: JSONValue?, or fallback: String) -> String {
        jsTruthyText(v) ?? fallback
    }

    /// JS `x || null` of a value read as text.
    internal static func textOrNil(_ v: JSONValue?) -> String? {
        jsTruthyText(v)
    }

    /// JS `x ?? null` of a string-typed value: the string, `""` included.
    internal static func raw(_ v: JSONValue?) -> String? {
        v?.stringValue
    }

    /// `value: x` of a stored value as the JS copies it: `value` as
    /// `number(x)` reads it, and `valueIsNull` when `x` is `null`.
    internal mutating func setValue(json v: JSONValue?) {
        value = Self.number(v)
        valueIsNull = v?.isNull ?? false
    }
}

// MARK: - The row as JSON

public extension FeedItem {
    /// A row as JSON holds it (an AppView row of `FeedService.enrichEntries`,
    /// a cached item), under the JS's keys. nil without a string `id`. Every
    /// other key is lenient: missing, `null` or of the wrong kind reads as
    /// the property's default. `tracker` and `entry` are records in the
    /// snapshot's form (`RepoRecord.persisted`).
    init?(row: JSONObject) {
        guard let id = row["id"]?.stringValue else { return nil }
        self.init(id: id, type: row["type"]?.stringValue == FeedItemKind.milestone.rawValue ? .milestone : .entry)
        func string(_ key: String) -> String? { row[key]?.stringValue }
        uri = string("uri")
        rkey = string("rkey")
        trackerUri = string("trackerUri")
        milestoneId = string("milestoneId")
        actorDid = string("actorDid")
        actorHandle = string("actorHandle")
        actorName = string("actorName")
        actorAvatar = string("actorAvatar") ?? ""
        actorXp = Self.wholeNumber(row["actorXp"])
        actorFlair = string("actorFlair")
        actorSupporter = row["actorSupporter"]?.boolValue
        substrate = string("substrate")
        inputMethod = string("inputMethod")
        engagement = string("engagement")
        name = string("name") ?? ""
        icon = string("icon") ?? ""
        color = string("color")
        unit = string("unit") ?? ""
        scale = Self.scaleOf(row["scale"])
        goal = row["goal"]?.objectValue.map(Goal.init(raw:))
        rating = row["rating"]?.objectValue.map(RatingDef.init(raw:))
        fieldSchema = Self.objects(row["fieldSchema"])
        date = string("date")
        createdAt = string("createdAt")
        startedAt = string("startedAt")
        endedAt = string("endedAt")
        indexedAt = string("indexedAt")
        setValue(json: row["value"])
        title = string("title") ?? ""
        note = string("note") ?? ""
        choice = string("choice") ?? ""
        fields = Self.objects(row["fields"])
        result = string("result") ?? ""
        images = Self.objects(row["images"]) ?? []
        likeCount = Self.wholeNumber(row["likeCount"])
        likedByMe = row["likedByMe"]?.boolValue
        commentCount = Self.wholeNumber(row["commentCount"])
        total = string("total")
        mine = jsTruthy(row["mine"])
        live = jsTruthy(row["live"])
        target = Self.number(row["target"])
        ratingLabels = row["ratingLabels"]?.arrayValue?.compactMap(\.stringValue)
        ratingMin = Self.wholeNumber(row["ratingMin"])
        tracker = Self.record(row["tracker"])
        entry = Self.record(row["entry"])
    }

    /// The row under the JS's keys: every property, a nil one left out.
    var row: JSONObject {
        var out: JSONObject = ["id": .string(id), "type": .string(type.rawValue)]
        func put(_ key: String, _ value: String?) {
            if let value { out[key] = .string(value) }
        }
        func put(_ key: String, _ value: Int?) {
            if let value { out[key] = .int(value) }
        }
        func put(_ key: String, _ value: Bool?) {
            if let value { out[key] = .bool(value) }
        }
        func put(_ key: String, _ value: Double?) {
            if let value { out[key] = Self.json(value) }
        }
        func put<T: LexiconObject>(_ key: String, _ value: [T]?) {
            if let value { out[key] = .array(value.map(\.json)) }
        }
        put("uri", uri)
        put("rkey", rkey)
        put("trackerUri", trackerUri)
        put("milestoneId", milestoneId)
        put("actorDid", actorDid)
        put("actorHandle", actorHandle)
        put("actorName", actorName)
        put("actorAvatar", actorAvatar)
        put("actorXp", actorXp)
        put("actorFlair", actorFlair)
        put("actorSupporter", actorSupporter)
        put("substrate", substrate)
        put("inputMethod", inputMethod)
        put("engagement", engagement)
        put("name", name)
        put("icon", icon)
        put("color", color)
        put("unit", unit)
        put("scale", scale)
        if let goal { out["goal"] = goal.json }
        if let rating { out["rating"] = rating.json }
        put("fieldSchema", fieldSchema)
        put("date", date)
        put("createdAt", createdAt)
        put("startedAt", startedAt)
        put("endedAt", endedAt)
        put("indexedAt", indexedAt)
        if let value { out["value"] = Self.json(value) } else if valueIsNull { out["value"] = .null }
        put("title", title)
        put("note", note)
        put("choice", choice)
        put("fields", fields)
        put("result", result)
        put("images", images)
        put("likeCount", likeCount)
        put("likedByMe", likedByMe)
        put("commentCount", commentCount)
        put("total", total)
        put("mine", mine)
        put("live", live)
        put("target", target)
        if let ratingLabels { out["ratingLabels"] = .array(ratingLabels.map(JSONValue.string)) }
        put("ratingMin", ratingMin)
        if let tracker { out["tracker"] = .object(tracker.persisted) }
        if let entry { out["entry"] = .object(entry.persisted) }
        return out
    }

    /// Decodes the row object itself, as one value, through `init(row:)`.
    ///
    /// - Throws: `DecodingError.dataCorrupted` for a row with no string `id`.
    init(from decoder: any Decoder) throws {
        let container = try decoder.singleValueContainer()
        guard let item = Self(row: try container.decode(JSONObject.self)) else {
            throw DecodingError.dataCorruptedError(in: container, debugDescription: "A feed item has no id.")
        }
        self = item
    }

    func encode(to encoder: any Encoder) throws {
        var container = encoder.singleValueContainer()
        try container.encode(row)
    }

    /// Field by field (through `row`), with a NaN `value` or `target` equal
    /// to itself.
    static func == (a: FeedItem, b: FeedItem) -> Bool {
        guard FigureEquality.same(a.value, b.value), FigureEquality.same(a.target, b.target) else { return false }
        var x = a
        var y = b
        (x.value, x.target, y.value, y.target) = (nil, nil, nil, nil)
        return x.row == y.row
    }

    func hash(into hasher: inout Hasher) {
        hasher.combine(id)
        hasher.combine(uri)
        hasher.combine(rkey)
        FigureEquality.hash(value, into: &hasher)
    }

    /// A number as JSON holds it: a whole one as an integer.
    internal static func json(_ x: Double) -> JSONValue {
        if let whole = Int(exactly: x) { return .int(whole) }
        return .double(x)
    }

    /// A record in the snapshot's form, or nil when it is none.
    private static func record(_ v: JSONValue?) -> RepoRecord? {
        guard let object = v?.objectValue else { return nil }
        // The persisted form names its collection; one that does not and
        // has no URI is no record.
        return try? RepoRecord(persisted: object, defaultCollection: "", did: nil)
    }
}

// MARK: - Building items

public extension FeedItem {
    /// feed.js#buildFeed: your entries (imports, `backfill`, left out) and
    /// finished manual project steps as items, newest first (`createdAt`,
    /// compared as `localeCompare` compares it), grouped by `date`, days
    /// newest first.
    ///
    /// An entry with no `date` is left out, and so is one whose `date` is
    /// no string (the JS's day sort throws on one, unless it is the only
    /// day). A step is in when it is `done` and has a `doneAt` string; its
    /// day is the first ten characters of that stamp (the UTC date, not the
    /// local day). A linked step never stores either, so a derived
    /// completion is never here.
    ///
    /// The JS walks `Object.entries(entriesByTracker)`; a Swift dictionary
    /// has no order, so this walks `trackers` (each URI once, at its first
    /// place, with the last record of that URI, as the JS's `byUri` keeps
    /// it). The two orders differ only for two items whose `createdAt` is
    /// the same text, from different trackers (06 §6 item 7).
    static func buildFeed(trackers: [TrackerRef], entriesByTracker: [String: [EntryRef]]) -> [FeedDay] {
        var byUri: [String: TrackerRef] = [:]
        for t in trackers { byUri[t.uri] = t }
        var items: [FeedItem] = []
        var walked = Set<String>()
        for t in trackers where walked.insert(t.uri).inserted {
            guard let list = entriesByTracker[t.uri], let tracker = byUri[t.uri] else { continue }
            for e in list {
                guard let date = e.value["date"]?.stringValue, !date.isEmpty, !jsTruthy(e.value["backfill"]) else { continue }
                items.append(entryRow(tracker, e, date: date))
            }
        }
        for t in trackers where t.substrate == .project {
            for case .object(let m) in t.value["milestones"]?.arrayValue ?? [] {
                guard jsTruthy(m["done"]), let doneAt = m["doneAt"]?.stringValue, !doneAt.isEmpty else { continue }
                var it = FeedItem(id: "\(t.uri)-ms-\(jsString(m["id"]))", type: .milestone)
                it.uri = t.uri
                it.milestoneId = m["id"]?.stringValue
                it.substrate = Substrate.project.rawValue
                it.icon = text(t.value["icon"], or: "")
                it.name = text(t.value["name"], or: "Untitled")
                it.date = JSText.utf16Prefix(doneAt, 10)
                it.createdAt = doneAt
                it.title = text(m["title"], or: "")
                items.append(it)
            }
        }
        // String(b.createdAt).localeCompare(String(a.createdAt)), a stable sort.
        let sorted = items.stableSorted { jsLocaleCompare($1.createdAt ?? "", $0.createdAt ?? "") < 0 }
        var days: [FeedDay] = []
        var at: [String: Int] = [:]
        for it in sorted {
            let date = it.date ?? ""
            if let i = at[date] {
                days[i].items.append(it)
            } else {
                at[date] = days.count
                days.append(FeedDay(date: date, items: [it]))
            }
        }
        return days.stableSorted { jsLocaleCompare($1.date, $0.date) < 0 }
    }

    /// feedItem.js#feedItemFor: one of your entries as the row `buildFeed`
    /// would make of it (the tracker's URI as `uri`, the same defaults), or
    /// nil without both records. An entry with no `date` is still a row:
    /// its `createdAt` falls back to `undefinedT12:00:00`, as in the JS.
    static func forEntry(_ tracker: TrackerRef?, _ entry: EntryRef?) -> FeedItem? {
        guard let tracker, let entry else { return nil }
        return entryRow(tracker, entry, date: entry.value["date"]?.stringValue)
    }

    /// The entry row of `buildFeed` and `feedItemFor`.
    private static func entryRow(_ t: TrackerRef, _ e: EntryRef, date: String?) -> FeedItem {
        let ev = e.value
        // `${uri}-${e.rkey || ev.date}`
        var it = FeedItem(id: "\(t.uri)-\(e.rkey.isEmpty ? jsString(ev["date"]) : e.rkey)")
        it.uri = t.uri
        it.rkey = e.rkey
        it.substrate = t.substrate?.rawValue
        it.inputMethod = raw(t.value["inputMethod"])
        it.icon = text(t.value["icon"], or: "")
        it.name = text(t.value["name"], or: "Untitled")
        it.date = date
        it.createdAt = textOrNil(ev["createdAt"]) ?? "\(jsString(ev["date"]))T12:00:00"
        it.setValue(json: ev["value"])
        it.title = text(ev["title"], or: "")
        it.note = text(ev["note"], or: "")
        it.choice = text(ev["choice"], or: "")
        it.images = objects(ev["images"]) ?? []
        it.scale = scaleOf(t.value["scale"])
        it.unit = text(t.value["unit"], or: "")
        return it
    }

    /// feedItem.js#feedItemFromRecords: someone's entry read cold off their
    /// PDS (its URI and value), its tracker's value and their Bluesky
    /// profile, as a feed item. `did` and `rkey` default to the entry URI's
    /// (an empty one is none). nil without the entry.
    static func fromRecords(entryURI: String, entry: EntryValue?, tracker: TrackerValue?, profile: ActorSummary?,
                            did: String? = nil, rkey: String? = nil) -> FeedItem? {
        guard let entry else { return nil }
        let ev = entry.raw
        let tv = tracker?.raw ?? [:]
        var it = FeedItem(id: entryURI)
        it.uri = entryURI
        it.actorDid = did.flatMap { $0.isEmpty ? nil : $0 } ?? didOfUri(entryURI)
        let handle = profile.flatMap { $0.handle.isEmpty ? nil : $0.handle }
        it.actorHandle = handle
        it.actorName = profile.flatMap { $0.displayName.isEmpty ? nil : $0.displayName } ?? handle
        it.actorAvatar = profile?.avatar ?? ""
        it.trackerUri = textOrNil(ev["tracker"])
        it.engagement = textOrNil(tv["engagement"])
        it.substrate = text(ev["trackerKind"], or: Substrate.number.rawValue)
        it.inputMethod = raw(tv["inputMethod"])
        it.name = text(tv["name"], or: "a tracker")
        it.icon = text(tv["icon"], or: "")
        it.color = text(tv["color"], or: "")
        it.unit = text(tv["unit"], or: "")
        it.scale = scaleOf(tv["scale"])
        it.goal = tv["goal"]?.objectValue.map(Goal.init(raw:))
        it.rating = tv["rating"]?.objectValue.map(RatingDef.init(raw:))
        it.fieldSchema = objects(tv["fields"])
        it.date = raw(ev["date"])
        it.setValue(json: ev["value"])
        it.title = text(ev["title"], or: "")
        it.note = text(ev["note"], or: "")
        it.choice = text(ev["choice"], or: "")
        it.fields = jsTruthy(ev["fields"]) ? objects(ev["fields"]) : nil
        it.startedAt = textOrNil(ev["startedAt"])
        it.endedAt = textOrNil(ev["endedAt"])
        it.images = objects(ev["images"]) ?? []
        it.createdAt = textOrNil(ev["createdAt"])
        it.rkey = rkey.flatMap { $0.isEmpty ? nil : $0 } ?? rkeyOfUri(entryURI)
        return it
    }

    /// feedItem.js#myFeedItems: your own entries and finished project steps
    /// as feed items, newest first, shaped like the AppView's rows, with
    /// `result`, `total`, `mine` and the `tracker` and `entry` records.
    /// Imports (`backfill`) never appear.
    ///
    /// The privacy gate (06 §0 fact 14): by default only what the public
    /// feed could show, a tracker whose `visibility` is `public` and that is
    /// in no space (its `space`, or a space URI), and an entry whose own
    /// `visibility`, when it has one, else its tracker's, is `public`.
    /// `includeUnlisted` keeps everything (your own thread page reads your
    /// unlisted entries too). A finished step has no entry, so it shows
    /// whenever its project does.
    ///
    /// `from` and `to` bound the days (key text, inclusive). `totalOf`
    /// gives the running-total words for an item's day (`""` without it).
    /// An item's entry is the first of its tracker's entries with its rkey
    /// (the same code units), as the JS's `find` gives it; each tracker's
    /// entries are indexed by rkey once, not scanned for every item.
    static func mine(trackers: [TrackerRef], entriesByTracker: [String: [EntryRef]], did: String? = nil,
                     handle: String? = nil, from: String? = nil, to: String? = nil, now: Date,
                     includeUnlisted: Bool = false,
                     totalOf: ((TrackerRef, [EntryRef], String, Date) -> String?)? = nil) -> [FeedItem] {
        func isPublic(_ v: JSONObject) -> Bool { v["visibility"]?.stringValue == TrackerVisibility.public.rawValue }
        let shown = includeUnlisted ? trackers : trackers.filter { isPublic($0.value) && $0.spaceURI == nil }
        var byUri: [String: TrackerRef] = [:]
        for t in shown { byUri[t.uri] = t }
        // The first entry of each rkey, by tracker URI, made when first asked.
        var byRkey: [String: JSStringMap<EntryRef>] = [:]
        func firstEntry(_ uri: String, _ rkey: String, in list: [EntryRef]) -> EntryRef? {
            if let index = byRkey[uri] { return index[rkey] }
            var index = JSStringMap<EntryRef>()
            for e in list where index[e.rkey] == nil { index.set(e.rkey, e) }
            byRkey[uri] = index
            return index[rkey]
        }
        var out: [FeedItem] = []
        for day in buildFeed(trackers: shown, entriesByTracker: entriesByTracker) {
            if let from, !from.isEmpty, jsTextAfter(from, day.date) { continue }
            if let to, !to.isEmpty, jsTextAfter(day.date, to) { continue }
            for it in day.items {
                guard let uri = it.uri, let t = byUri[uri] else { continue }
                let list = entriesByTracker[uri] ?? []
                let entry = it.rkey.flatMap { rkey in rkey.isEmpty ? nil : firstEntry(uri, rkey, in: list) }
                let ev = entry?.value ?? [:]
                // `ev.visibility ? ev : t.value`: the entry's own, when truthy.
                if !includeUnlisted, entry != nil, !isPublic(jsTruthy(ev["visibility"]) ? ev : t.value) { continue }
                var item = FeedItem(id: it.id, type: it.type)
                item.uri = entry.flatMap { $0.uri.isEmpty ? nil : $0.uri } ?? uri
                item.actorDid = did
                item.actorHandle = handle
                item.actorName = nil
                item.actorAvatar = ""
                item.trackerUri = uri
                item.substrate = it.substrate
                item.inputMethod = it.inputMethod.flatMap { $0.isEmpty ? nil : $0 }
                item.name = it.name
                item.icon = it.icon
                item.unit = it.unit
                item.scale = it.scale
                item.color = textOrNil(t.value["color"])
                item.date = it.date
                item.createdAt = it.createdAt
                item.startedAt = textOrNil(ev["startedAt"])
                item.endedAt = textOrNil(ev["endedAt"])
                item.value = it.value
                item.valueIsNull = it.valueIsNull
                item.title = it.title
                item.note = it.note
                item.choice = it.choice
                item.fields = jsTruthy(ev["fields"]) ? objects(ev["fields"]) : nil
                item.result = text(ev["result"], or: "")
                item.images = it.images
                item.rkey = it.rkey.flatMap { $0.isEmpty ? nil : $0 }
                let total = totalOf?(t, list, it.date ?? "", now) ?? ""
                item.total = total
                item.mine = true
                item.tracker = t
                item.entry = entry
                out.append(item)
            }
        }
        return out
    }

    /// feedItem.js#runningItem: the running clock as one live item (`id`
    /// `<uri>:live`, `live`). It is not a record yet: no entry URI, nothing
    /// to like or reply to until the clock stops and files it. nil without a
    /// clock on a tracker in `trackers`, or with a start that is no date.
    ///
    /// Its seconds are `Math.round` of the time since the start (never
    /// below 0, and +0 for a start up to half a second ahead of `now`, as
    /// `Math.max` gives it), its day is the start's local day in `cal`, and
    /// `createdAt` and `endedAt` are `now` as `toISOString()` writes it.
    /// The JS's item has no `type`; this one's is `.entry`.
    static func running(_ clock: RunningClock?, trackers: [TrackerRef], now: Date, did: String? = nil,
                        cal: JSCalendar) -> FeedItem? {
        guard let clock, !clock.trackerUri.isEmpty,
              let t = trackers.first(where: { JSText.utf8Equal($0.uri, clock.trackerUri) }),
              let start = JSDate.parse(clock.startedAt, cal: cal) else { return nil }
        let secs = jsMathMax(0, jsRound((JSTime.ms(now) - JSTime.ms(start)) / 1000))
        let stamp = ISOTime.string(now)
        var it = FeedItem(id: "\(t.uri):live")
        it.uri = t.uri
        it.trackerUri = t.uri
        it.actorDid = did
        it.substrate = Substrate.time.rawValue
        it.name = text(t.value["name"], or: "Untitled")
        it.color = textOrNil(t.value["color"])
        it.choice = clock.category ?? ""
        it.date = cal.dayKey(start)
        it.createdAt = stamp
        it.startedAt = clock.startedAt
        it.endedAt = stamp
        it.value = secs
        it.live = true
        it.mine = true
        it.total = "\(DurationText.formatDurationPadded(secs)) today"
        return it
    }

    /// feedItem.js#entriesFromItems: feed items regrouped by tracker URI in
    /// the store's entry shape, so the kept derivations can run over
    /// someone else's public entries. An item with no `trackerUri` is left
    /// out.
    ///
    /// Each entry's `rkey` is the last `/` piece of the item's `uri` (else
    /// its `id`), and its `uri` that same text, as the JS's entry has none
    /// and a `RepoRecord` holds one. Its value holds `date`, `value` and
    /// `createdAt` when the item has them, `note`, `title` and `choice`
    /// always, and `fields` when the item has them. A `value` the item held
    /// as `null` (`valueIsNull`) is written `null`, as the JS copies it. A
    /// `createdAt` the row held as `null` is left out, where the JS writes
    /// `null`: every reader of an entry's `createdAt` reads the two alike
    /// (06 §6).
    static func entries(from items: [FeedItem]) -> [String: [EntryRef]] {
        var out: [String: [EntryRef]] = [:]
        for it in items {
            guard let trackerUri = it.trackerUri, !trackerUri.isEmpty else { continue }
            let source = it.uri.flatMap { $0.isEmpty ? nil : $0 } ?? it.id
            let rkey = slashPieces(source).last ?? ""
            var value: JSONObject = ["note": .string(it.note), "title": .string(it.title), "choice": .string(it.choice)]
            if let date = it.date { value["date"] = .string(date) }
            if let v = it.value { value["value"] = json(v) } else if it.valueIsNull { value["value"] = .null }
            if let createdAt = it.createdAt { value["createdAt"] = .string(createdAt) }
            if let fields = it.fields { value["fields"] = .array(fields.map(\.json)) }
            out[trackerUri, default: []].append(
                RepoRecord(uri: source, rkey: rkey, collection: TrackerCollection.entry.nsid, value: value))
        }
        return out
    }

    /// feedItem.js#trackerFromRow: a discovery row as a tracker record, nil
    /// without a URI. Its substrate is the row's `kind`, else the record's
    /// `$type`, else the URI's collection; nil when none of them names one
    /// (the JS's tracker would have no substrate, and every reader of one
    /// passes it over). Its `rkey` is the URI's.
    static func tracker(fromRow row: DiscoveryRow?) -> TrackerRef? {
        guard let row, !row.uri.isEmpty else { return nil }
        let value = row.record ?? [:]
        let uriCollection = SpaceURI.isSpace(row.uri) ? SpaceURI.parse(row.uri)?.collection : collectionOfPublicUri(row.uri)
        guard let substrate = row.kind.flatMap(Substrate.init(rawValue:))
            ?? value["$type"]?.stringValue.flatMap(Substrate.init(collection:))
            ?? uriCollection.flatMap(Substrate.init(collection:))
        else { return nil }
        return RepoRecord(uri: row.uri, rkey: SpaceURI.rkeyOf(row.uri) ?? "", collection: substrate.collection.nsid,
                          space: SpaceURI.spaceOf(row.uri), value: value)
    }

    /// feedItem.js's local `rkeyOfUri`: the last `/` piece when there are
    /// five or more, else nil.
    internal static func rkeyOfUri(_ uri: String) -> String? {
        let parts = slashPieces(uri)
        return parts.count >= 5 ? parts.last : nil
    }

    /// feedItem.js's local `didOfUri`: what follows `at://` up to the next
    /// `/`, nil when that is empty or the text is no `at://` URI.
    internal static func didOfUri(_ uri: String) -> String? {
        let scheme = "at://".utf8
        guard uri.utf8.starts(with: scheme) else { return nil }
        let did = slashPieces(String(decoding: uri.utf8.dropFirst(scheme.count), as: UTF8.self)).first ?? ""
        return did.isEmpty ? nil : did
    }

    /// JS `s.split('/')`: cut at each `/` byte. Swift's `split` goes by
    /// character, and a mark typed after a slash joins it.
    private static func slashPieces(_ s: String) -> [String] {
        s.utf8.split(separator: UInt8(ascii: "/"), omittingEmptySubsequences: false).map { String(decoding: $0, as: UTF8.self) }
    }
}

// MARK: - The words a row prints

/// feedItem.js's readers: the words of a feed row.
///
/// `clock` and `stamp` write their weekday and clock in English and 24-hour
/// `HH:MM`, not the locale's (06 §0 fact 16); `entryText` writes a figure
/// in the locale.
public enum FeedWords {
    /// `DAY_SHORT`, by `getDay()`: Sunday first.
    public static let dayShort = ["Sun", "Mon", "Tue", "Wed", "Thu", "Fri", "Sat"]

    /// feedItem.js#words: `s` with each run of whitespace one space,
    /// trimmed, and cut to `max` UTF-16 units with an ellipsis (the first
    /// `max - 1` units, trimmed at the end, then `…`).
    ///
    /// Where the cut falls inside a surrogate pair the JS keeps the pair's
    /// first half, which a Swift string cannot hold; and that half stops its
    /// `trimEnd`. So the half is left out and nothing before it trimmed: the
    /// answer is the JS's without that one unit (06 §6 item 3).
    public static func words(_ s: String?, max: Int = 22) -> String {
        let t = JSText.trim(JSText.collapseWS(s ?? ""))
        let units = t.utf16
        guard units.count > max else { return t }
        // t.slice(0, max - 1)
        let n = max - 1
        let end = n < 0 ? Swift.max(units.count + n, 0) : Swift.min(n, units.count)
        let index = units.index(units.startIndex, offsetBy: end)
        if end > 0, UTF16.isLeadSurrogate(units[units.index(before: index)]) {
            return String(t[..<units.index(before: index)]) + "…"
        }
        return JSText.trimEnd(String(t[..<index])) + "…"
    }

    /// feedItem.js#isTextPayload: list and dataset entries carry words as
    /// their payload, never a figure.
    public static func isTextPayload(_ item: FeedItem?) -> Bool {
        item?.substrate == Substrate.list.rawValue || item?.substrate == Substrate.dataset.rawValue
    }

    /// feedItem.js#isNotes: words rather than a result: a note, a dataset
    /// row, a match, a project step.
    public static func isNotes(_ item: FeedItem?) -> Bool {
        guard let item else { return false }
        return isTextPayload(item) || item.substrate == Substrate.game.rawValue || item.type == .milestone
    }

    /// feedItem.js#feedEntryText: what was logged, as a figure with its unit
    /// (`8.4 km`, full precision, never compact), a session's length
    /// (`1h 06m`), `Done` or `Not done`, a match's result in words, or the
    /// first words of the note, a row, a step.
    public static func entryText(_ item: FeedItem?, locale: Locale) -> String {
        guard let item else { return "" }
        func first(_ texts: [String], or fallback: String) -> String { texts.first { !$0.isEmpty } ?? fallback }
        if item.type == .milestone { return words(first([item.title], or: "Step done"), max: 26) }
        switch item.substrate {
        case Substrate.time.rawValue?:
            return DurationText.formatDurationPadded(item.value ?? 0)
        case Substrate.list.rawValue?:
            return words(first([item.choice, item.title, item.note], or: "A note"), max: 26)
        case Substrate.dataset.rawValue?:
            // (fields || []).find((x) => x && (x.text || x.choice))
            let f = (item.fields ?? []).first { jsTruthy($0.raw["text"]) || jsTruthy($0.raw["choice"]) }
            return words(jsTruthyText(f?.raw["text"]) ?? jsTruthyText(f?.raw["choice"]) ?? "A row", max: 24)
        case Substrate.game.rawValue?:
            let said = item.result.isEmpty
                ? "A match" : GameResult(rawValue: item.result).flatMap { GameModel.resultWord[$0] } ?? item.result
            return words(said, max: 20)
        case Substrate.project.rawValue?:
            return words(first([item.title], or: "A step"), max: 24)
        default:
            break
        }
        // `(item.value || 0) >= 1`: a value that is no number is NaN, never 1.
        if item.inputMethod == InputMethod.toggle.rawValue { return (item.value ?? 0) >= 1 ? "Done" : "Not done" }
        let real = jsRound(fromStored(item.value ?? 0, scale: item.scale) * 1000) / 1000
        return JSFormat.formatReading(real, unit: item.unit, locale: locale)
    }

    /// feedItem.js#feedDetailText: the quiet second line: a row's note and
    /// its cells' words (a figure as stored, not scaled), a note's title and
    /// words, else the category and the note.
    public static func detailText(_ item: FeedItem?) -> String {
        guard let item else { return "" }
        func joined(_ parts: [String]) -> String { parts.filter { !$0.isEmpty }.joined(separator: " · ") }
        if item.substrate == Substrate.dataset.rawValue {
            // f?.text || f?.choice || (f?.value != null ? String(f.value) : '')
            let parts = (item.fields ?? []).map { f -> String in
                if let text = jsTruthyText(f.raw["text"]) ?? jsTruthyText(f.raw["choice"]) { return text }
                guard let value = f.raw["value"], !value.isNull else { return "" }
                return jsString(value)
            }
            return joined([item.note, joined(parts)])
        }
        if item.substrate == Substrate.list.rawValue { return joined([item.title, item.note]) }
        return joined([item.choice, item.note])
    }

    /// feedItem.js#whoOf: `you` for your own row, `@handle`, their name, the
    /// first 18 UTF-16 units of their DID and `…`, or `someone`.
    public static func who(_ item: FeedItem?, myDid: String?) -> String {
        if let myDid, !myDid.isEmpty, let did = item?.actorDid, JSText.utf8Equal(did, myDid) { return "you" }
        if let handle = item?.actorHandle, !handle.isEmpty { return "@\(handle)" }
        if let name = item?.actorName, !name.isEmpty { return name }
        if let did = item?.actorDid, !did.isEmpty { return JSText.utf16Prefix(did, 18) + "…" }
        return "someone"
    }

    /// feedItem.js#trackOf: `Garden log`, or `Reading · Papers` for a timed
    /// session's category.
    public static func track(_ item: FeedItem?) -> String {
        let name = item.map(\.name).flatMap { $0.isEmpty ? nil : $0 } ?? "a tracker"
        let category = item?.substrate == Substrate.time.rawValue ? item?.choice ?? "" : ""
        return category.isEmpty ? name : "\(name) · \(category)"
    }

    /// feedItem.js#clockOf: `08:20`, the local clock an item happened at (a
    /// session's start, else when it was written), or `""`.
    public static func clock(_ item: FeedItem?, cal: JSCalendar) -> String {
        guard let at = JSDate.parse(item?.startedAt, cal: cal) ?? JSDate.parse(item?.createdAt, cal: cal) else { return "" }
        return hhmm(at, cal: cal)
    }

    /// feedItem.js#stampOf: `Sat 08:20`, an ISO stamp's local weekday and
    /// clock, or `""` for text that is no date.
    public static func stamp(_ iso: String?, cal: JSCalendar) -> String {
        guard let d = JSDate.parse(iso, cal: cal) else { return "" }
        return "\(dayShort[cal.parts(of: d).weekday0]) \(hhmm(d, cal: cal))"
    }

    /// feedItem.js#engagementWord: `2 likes · 1 reply`, or `""` when nobody
    /// answered.
    public static func engagementWord(_ item: FeedItem?) -> String {
        let likes = item?.likeCount ?? 0
        let replies = item?.commentCount ?? 0
        var parts: [String] = []
        if likes > 0 { parts.append("\(likes) \(likes == 1 ? "like" : "likes")") }
        if replies > 0 { parts.append("\(replies) \(replies == 1 ? "reply" : "replies")") }
        return parts.joined(separator: " · ")
    }

    private static func hhmm(_ d: Date, cal: JSCalendar) -> String {
        let p = cal.parts(of: d)
        return JSTime.padded(p.hour, 2) + ":" + JSTime.padded(p.minute, 2)
    }
}
