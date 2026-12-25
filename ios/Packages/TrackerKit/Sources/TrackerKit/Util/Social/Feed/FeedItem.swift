// Feed items (docs/ios/port/06-utils-social.md §2.1, §2.2, §3.3;
// `src/utils/feed.js`, `src/utils/feedItem.js`): the one row shape every
// social surface reads, however it was made (an AppView row, a record read
// cold off a PDS, your own store, the running clock), and the words a row
// prints (`FeedWords`).
//
// Every item is for a broadcast surface (the Friends feeds and their cards,
// Activity, public profiles and their tiles), so a form's `fields` hold only
// its public columns' values and `route` only a public route, both read
// through `FieldPrivacy`. Your own item keeps the store's `entry`, joined
// with its private part, for Edit, Delete and Undo: nothing prints from it.

import Foundation

public enum FeedItemKind: String, Codable, Sendable, CaseIterable { case entry, milestone }

/// One row of a social surface. The keys it encodes are the web's, so an
/// AppView row and a snapshot read the same way; a raw string stands where the
/// web compares one.
public struct FeedItem: Sendable, Hashable, Identifiable {
    public var id: String
    public var type: FeedItemKind
    /// The entry's URI; a `buildFeed` row's and a project step's is the tracker's.
    public var uri: String?
    public var rkey: String?
    public var trackerUri: String?
    public var milestoneId: String?

    // Who logged it.
    public var actorDid: String?
    public var actorHandle: String?
    public var actorName: String?
    public var actorAvatar: String
    public var actorXp: Int?
    public var actorFlair: String?
    /// nil: not said (only the AppView's rows say).
    public var actorSupporter: Bool?

    // The tracker's words.
    /// "number", "time", …, as stored.
    public var substrate: String?
    public var inputMethod: String?
    /// The tracker's own mode; nil when it has none.
    public var engagement: String?
    public var name: String
    public var icon: String
    /// A label id, or an old hex.
    public var color: String?
    public var unit: String
    public var scale: Int
    public var goal: Goal?
    public var rating: RatingDef?
    public var fieldSchema: [FieldDef]?
    /// What an amount measures; never on a connected tracker's item.
    public var dimension: String?
    /// The owner's display unit, read only for them.
    public var unitOverride: String?
    /// "workout", or nil.
    public var entryMode: String?
    /// A workout's sport, as stored.
    public var sport: String?
    /// A public route's encoded polyline; nil for every other row.
    public var route: String?

    // What was logged.
    public var date: String?
    public var createdAt: String?
    public var startedAt: String?
    public var endedAt: String?
    public var indexedAt: String?
    /// The stored value; nil for a form's row.
    public var value: Double?
    public var title: String
    public var note: String
    public var choice: String
    /// A form's public columns' values.
    public var fields: [FieldValue]?
    public var result: String
    public var images: [EntryImage]

    // The AppView's counts; nil when nobody read them (`FriendsFeed.hasCounts`).
    public var likeCount: Int?
    public var likedByMe: Bool?
    public var commentCount: Int?

    // Your own item.
    /// The day's running total in words.
    public var total: String?
    public var mine: Bool
    /// The running clock, not a record yet.
    public var live: Bool
    /// A counter's daily target, real (`FriendsFeed.decorateOwnItem`).
    public var target: Double?
    public var ratingLabels: [String]?
    /// The value `ratingLabels` starts at.
    public var ratingMin: Int?
    public var tracker: TrackerRef?
    public var entry: EntryRef?

    public init(id: String, type: FeedItemKind = .entry, uri: String? = nil, rkey: String? = nil,
                trackerUri: String? = nil, milestoneId: String? = nil, actorDid: String? = nil,
                actorHandle: String? = nil, actorName: String? = nil, actorAvatar: String = "", actorXp: Int? = nil,
                actorFlair: String? = nil, actorSupporter: Bool? = nil, substrate: String? = nil,
                inputMethod: String? = nil, engagement: String? = nil, name: String = "Untitled", icon: String = "",
                color: String? = nil, unit: String = "", scale: Int = 0, goal: Goal? = nil, rating: RatingDef? = nil,
                fieldSchema: [FieldDef]? = nil, dimension: String? = nil, unitOverride: String? = nil,
                entryMode: String? = nil, sport: String? = nil, route: String? = nil, date: String? = nil,
                createdAt: String? = nil, startedAt: String? = nil, endedAt: String? = nil, indexedAt: String? = nil,
                value: Double? = nil, title: String = "", note: String = "", choice: String = "",
                fields: [FieldValue]? = nil, result: String = "", images: [EntryImage] = [], likeCount: Int? = nil,
                likedByMe: Bool? = nil, commentCount: Int? = nil, total: String? = nil, mine: Bool = false,
                live: Bool = false, target: Double? = nil, ratingLabels: [String]? = nil, ratingMin: Int? = nil,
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
}

// MARK: - Codable

extension FeedItem: Codable {
    private enum CodingKeys: String, CodingKey {
        case id, type, uri, rkey, trackerUri, milestoneId
        case actorDid, actorHandle, actorName, actorAvatar, actorXp, actorFlair, actorSupporter
        case substrate, inputMethod, engagement, name, icon, color, unit, scale, goal, rating, fieldSchema
        case dimension, unitOverride, entryMode, sport, route
        case date, createdAt, startedAt, endedAt, indexedAt, value, title, note, choice, fields, result, images
        case likeCount, likedByMe, commentCount
        case total, mine, live, target, ratingLabels, ratingMin, tracker, entry
    }

    /// Lenient, as the web reads a row: a missing key, a `null` and a value of
    /// the wrong type all read as the default. Only `id` is required. A figure
    /// is read as `Number(x)` reads it, so one sent as text counts. Encoding
    /// leaves a nil key out.
    public init(from decoder: any Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        func json(_ key: CodingKeys) throws -> JSONValue? {
            try c.decodeIfPresent(JSONValue.self, forKey: key)
        }
        func read<T: JSONConvertible>(_ key: CodingKeys) throws -> T? {
            try json(key).flatMap(T.init(json:))
        }
        func number(_ key: CodingKeys) throws -> Double? {
            guard let v = try json(key), v != .null else { return nil }
            let n = jsNumber(v)
            return n.isFinite ? n : nil
        }
        func integer(_ key: CodingKeys) throws -> Int? {
            try number(key).flatMap { Int(exactly: $0.rounded(.towardZero)) }
        }
        self.init(
            id: try c.decode(String.self, forKey: .id),
            type: (try read(.type) as String?).flatMap(FeedItemKind.init(rawValue:)) ?? .entry,
            uri: try read(.uri), rkey: try read(.rkey), trackerUri: try read(.trackerUri),
            milestoneId: try read(.milestoneId),
            actorDid: try read(.actorDid), actorHandle: try read(.actorHandle), actorName: try read(.actorName),
            actorAvatar: try read(.actorAvatar) ?? "", actorXp: try integer(.actorXp),
            actorFlair: try read(.actorFlair), actorSupporter: try read(.actorSupporter),
            substrate: try read(.substrate), inputMethod: try read(.inputMethod), engagement: try read(.engagement),
            name: try read(.name) ?? "Untitled", icon: try read(.icon) ?? "", color: try read(.color),
            unit: try read(.unit) ?? "", scale: try integer(.scale) ?? 0, goal: try read(.goal),
            rating: try read(.rating), fieldSchema: try read(.fieldSchema),
            dimension: try read(.dimension), unitOverride: try read(.unitOverride), entryMode: try read(.entryMode),
            sport: try read(.sport), route: try read(.route),
            date: try read(.date), createdAt: try read(.createdAt), startedAt: try read(.startedAt),
            endedAt: try read(.endedAt), indexedAt: try read(.indexedAt), value: try number(.value),
            title: try read(.title) ?? "", note: try read(.note) ?? "", choice: try read(.choice) ?? "",
            fields: try read(.fields), result: try read(.result) ?? "", images: try read(.images) ?? [],
            likeCount: try integer(.likeCount), likedByMe: try read(.likedByMe),
            commentCount: try integer(.commentCount),
            total: try read(.total), mine: try read(.mine) ?? false, live: try read(.live) ?? false,
            target: try number(.target), ratingLabels: try read(.ratingLabels), ratingMin: try integer(.ratingMin),
            tracker: try c.decodeIfPresent(TrackerRef.self, forKey: .tracker),
            entry: try c.decodeIfPresent(EntryRef.self, forKey: .entry))
    }
}

// MARK: - The item's tracker

public extension FeedItem {
    /// What `FigureHelpers.itemTracker` reads to print this item's figures in
    /// the reader's units.
    var figureFields: FigureItemFields {
        FigureItemFields(tracker: tracker, trackerUri: trackerUri, uri: uri, inputMethod: inputMethod, unit: unit,
                         scale: scale, dimension: dimension, unitOverride: unitOverride,
                         fieldSchema: fieldSchema?.map(\.json), entryMode: entryMode, sport: sport)
    }

    /// The item's tracker as `FieldPrivacy` and `Workout` read one: the store's
    /// record on your own item, else one made of what the item carries. That
    /// one names no collection, so both read it by its columns and its mode.
    var holderRecord: TrackerRef {
        if let tracker { return tracker }
        let holder = FigureHelpers.itemTracker(figureFields)
        return TrackerRef(uri: holder.uri ?? "", rkey: "", collection: "", value: holder.value)
    }
}

// MARK: - Building items

/// One local day of a timeline.
public struct FeedDay: Sendable, Hashable {
    public var date: String
    /// Newest first.
    public var items: [FeedItem]

    public init(date: String, items: [FeedItem]) {
        self.date = date
        self.items = items
    }
}

public extension FeedItem {
    /// `buildFeed`: the trackers' entries and their projects' finished steps by
    /// day, newest day first and newest item first within one. An entry with no
    /// date and an imported one (`backfill`) never appear. An entry's item is
    /// keyed by its rkey, since a day may hold many, and its `uri` is the
    /// tracker's.
    static func buildFeed(trackers: [TrackerRef], entriesByTracker: [String: [EntryRef]]) -> [FeedDay] {
        rows(trackers, entriesByTracker).map { FeedDay(date: $0.date, items: $0.rows.map(\.item)) }
    }

    /// `feedItemFor`: one of your entries as the row `buildFeed` makes; nil
    /// without both records.
    static func forEntry(_ tracker: TrackerRef?, _ entry: EntryRef?) -> FeedItem? {
        guard let tracker, let entry else { return nil }
        return row(TrackerWords(tracker), entry)
    }

    /// `feedItemFromRecords`: someone's entry read cold off their PDS, with its
    /// tracker (its value, URI and space) and their profile. `did` and `rkey`
    /// default to the entry URI's. This is Activity's head, a broadcast
    /// surface: only the public columns' values, and only a public route.
    static func fromRecords(entryURI: String, entry: EntryValue?, tracker: TrackerValue?, trackerURI: String? = nil,
                            trackerSpace: String? = nil, profile: ActorSummary?, did: String? = nil,
                            rkey: String? = nil) -> FeedItem? {
        guard let entry else { return nil }
        let tv = tracker ?? TrackerValue()
        let trackerUri = text(entry.raw["tracker"])
        let holder = TrackerRef(uri: nonEmpty(trackerURI) ?? trackerUri ?? "", rkey: "", collection: "",
                                space: nonEmpty(trackerSpace), value: tv.raw)
        let row = EntryRef(uri: entryURI, rkey: "", collection: TrackerCollection.entry.nsid, value: entry.raw)
        var item = FeedItem(
            id: entryURI, uri: entryURI, rkey: nonEmpty(rkey) ?? lastSegment(ofRecord: entryURI),
            trackerUri: trackerUri, actorDid: nonEmpty(did) ?? ownerDid(entryURI),
            actorHandle: nonEmpty(profile?.handle),
            actorName: nonEmpty(profile?.displayName) ?? nonEmpty(profile?.handle),
            actorAvatar: profile?.avatar ?? "",
            substrate: text(entry.raw["trackerKind"]) ?? "number", inputMethod: tv.raw["inputMethod"]?.stringValue,
            engagement: text(tv.raw["engagement"]), name: text(tv.raw["name"]) ?? "a tracker",
            icon: text(tv.raw["icon"]) ?? "", color: text(tv.raw["color"]) ?? "", unit: text(tv.raw["unit"]) ?? "",
            scale: tv.scale ?? 0, goal: tv.goal, rating: tv.read("rating"), fieldSchema: tv.read("fields"),
            date: entry.date, createdAt: text(entry.raw["createdAt"]), startedAt: text(entry.raw["startedAt"]),
            endedAt: text(entry.raw["endedAt"]), value: entry.raw["value"]?.doubleValue,
            title: text(entry.raw["title"]) ?? "", note: text(entry.raw["note"]) ?? "",
            choice: text(entry.raw["choice"]) ?? "",
            fields: fieldValues(broadcastItemFields(schema: tv.raw["fields"]?.arrayValue,
                                                    entry.raw["fields"]?.arrayValue)),
            images: entry.images ?? [])
        item.setMeasure(tv)
        if FormEntryMode.workout.rawValue == tv.raw["entryMode"]?.stringValue {
            item.entryMode = FormEntryMode.workout.rawValue
            item.sport = text(tv.raw["sport"])
        }
        item.route = publicRoute(holder, row)
        return item
    }

    /// `myFeedItems`: your own entries and finished project steps as items,
    /// newest first, each with its store records and `mine`. Imports never
    /// appear.
    ///
    /// By default only what the public feed could show: a public tracker
    /// outside any space, and an entry whose own visibility (else its
    /// tracker's) is public. `includeUnlisted` keeps the unlisted entries and
    /// trackers too, never an unlisted column. `from` and `to` are day keys,
    /// both included. `totalOf(tracker, entries, day, now)` gives a day's
    /// running total in words.
    static func mine(trackers: [TrackerRef], entriesByTracker: [String: [EntryRef]], did: String? = nil,
                     handle: String? = nil, from: String? = nil, to: String? = nil, now: Date,
                     includeUnlisted: Bool = false,
                     totalOf: ((TrackerRef, [EntryRef], String, Date) -> String?)? = nil) -> [FeedItem] {
        let shown = includeUnlisted ? trackers : trackers.filter {
            isPublic($0.value) && !FieldPrivacy.inSpace($0)
        }
        var out: [FeedItem] = []
        for day in rows(shown, entriesByTracker, from: nonEmpty(from), to: nonEmpty(to)) {
            // One total a tracker a day, however many entries it holds.
            var totals: [String: String] = [:]
            for row in day.rows {
                let tracker = row.tracker
                if !includeUnlisted, let entry = row.entry,
                   !isPublic(jsTruthy(entry.value["visibility"]) ? entry.value : tracker.value) { continue }
                var item = row.item
                item.uri = row.entry?.uri ?? tracker.uri
                item.trackerUri = tracker.uri
                item.milestoneId = nil
                item.actorDid = did
                item.actorHandle = handle
                item.color = text(tracker.value["color"])
                item.inputMethod = nonEmpty(item.inputMethod)
                item.startedAt = text(row.entry?.value["startedAt"])
                item.endedAt = text(row.entry?.value["endedAt"])
                item.result = text(row.entry?.value["result"]) ?? ""
                // A row with no fields has none to leave out.
                item.fields = row.entry.flatMap { entry in
                    entry.value["fields"] == nil ? nil
                        : fieldValues(FieldPrivacy.broadcastValue(tracker, entry)?["fields"]?.arrayValue)
                }
                if let totalOf {
                    let total = totals[tracker.uri]
                        ?? totalOf(tracker, entriesByTracker[tracker.uri] ?? [], day.date, now) ?? ""
                    totals[tracker.uri] = total
                    item.total = total
                } else {
                    item.total = ""
                }
                item.mine = true
                item.tracker = tracker
                item.entry = row.entry
                item.route = row.entry.flatMap { publicRoute(tracker, $0) }
                out.append(item)
            }
        }
        return out
    }

    /// `runningItem`: the running clock as one live item. It is not a record
    /// yet: nothing to like or reply to until it stops. nil without a clock on
    /// a tracker given, or with a start that isn't a time.
    static func running(_ clock: RunningClock?, trackers: [TrackerRef], now: Date, did: String? = nil,
                        cal: JSCalendar) -> FeedItem? {
        guard let clock, !clock.trackerUri.isEmpty,
              let tracker = trackers.first(where: { JSText.utf8Equal($0.uri, clock.trackerUri) }),
              let start = JSDate.parseMs(clock.startedAt, cal: cal) else { return nil }
        let seconds = max(0, jsRound((Double(JSEpoch.ms(now)) - start) / 1000))
        let stamp = ISOTime.string(now)
        return FeedItem(
            id: "\(tracker.uri):live", uri: tracker.uri, trackerUri: tracker.uri, actorDid: did,
            substrate: Substrate.time.rawValue, name: text(tracker.value["name"]) ?? "Untitled",
            color: text(tracker.value["color"]), date: cal.dayKey(JSEpoch.date(ms: Int(start))), createdAt: stamp,
            startedAt: clock.startedAt, endedAt: stamp, value: seconds, choice: clock.category ?? "",
            total: "\(DurationText.formatDurationPadded(seconds)) today", mine: true, live: true)
    }

    /// `entriesFromItems`: items regrouped by tracker as entry records, so the
    /// goals, streaks and readings can run over someone else's public entries.
    /// An item without a tracker is left out.
    static func entries(from items: [FeedItem]) -> [String: [EntryRef]] {
        var out: [String: [EntryRef]] = [:]
        for item in items {
            guard let trackerUri = nonEmpty(item.trackerUri) else { continue }
            var value: JSONObject = ["note": .string(item.note), "title": .string(item.title),
                                     "choice": .string(item.choice)]
            if let date = item.date { value["date"] = .string(date) }
            if let number = item.value { value["value"] = number.json }
            if let createdAt = item.createdAt { value["createdAt"] = .string(createdAt) }
            if let fields = item.fields { value["fields"] = fields.json }
            let uri = nonEmpty(item.uri) ?? item.id
            let rkey = uri.split(separator: "/", omittingEmptySubsequences: false).last.map(String.init) ?? ""
            out[trackerUri, default: []].append(
                EntryRef(uri: uri, rkey: rkey, collection: TrackerCollection.entry.nsid, value: value))
        }
        return out
    }

    /// `trackerFromRow`: a discovery row as a tracker record. nil without a
    /// URI, or where neither the row's kind, the record's `$type` nor the URI
    /// says what kind of tracker it is.
    static func tracker(fromRow row: DiscoveryRow?) -> TrackerRef? {
        guard let row, !row.uri.isEmpty else { return nil }
        let value = row.record ?? [:]
        let inUri = SpaceURI.parse(row.uri)?.collection
            ?? row.uri.split(separator: "/", omittingEmptySubsequences: false).dropFirst(3).first.map(String.init)
        guard let substrate = row.kind.flatMap(Substrate.init(rawValue:))
            ?? value["$type"]?.stringValue.flatMap(Substrate.init(collection:))
            ?? inUri.flatMap(Substrate.init(collection:)) else { return nil }
        return TrackerRef(uri: row.uri, rkey: SpaceURI.rkeyOf(row.uri) ?? "", collection: substrate.collection.nsid,
                          value: value)
    }

    /// `broadcastItemFields`: a row's values without the columns its form
    /// (`schema`, the tracker's `#field[]`) keeps off a broadcast surface. nil
    /// stays nil, and a form with no column visibility gives every value back.
    static func broadcastItemFields(schema: [JSONValue]?, _ fields: [JSONValue]?) -> [JSONValue]? {
        guard let fields else { return nil }
        let form = TrackerRef(uri: "", rkey: "", collection: "", value: schema.map { ["fields": .array($0)] } ?? [:])
        return FieldPrivacy.broadcastFields(form, fields)
    }
}

// MARK: - Private pieces

private extension FeedItem {
    /// What every item of one tracker repeats, read off its record once.
    struct TrackerWords {
        let tracker: TrackerRef
        let value: TrackerValue
        let substrate: String?
        let inputMethod: String?
        let icon: String
        let name: String
        let scale: Int
        let unit: String

        init(_ tracker: TrackerRef) {
            self.tracker = tracker
            value = tracker.tracker
            substrate = tracker.substrate?.rawValue
            inputMethod = tracker.value["inputMethod"]?.stringValue
            icon = text(tracker.value["icon"]) ?? ""
            name = text(tracker.value["name"]) ?? "Untitled"
            scale = value.scale ?? 0
            unit = text(tracker.value["unit"]) ?? ""
        }
    }

    /// A built item with the records it came from.
    struct Row {
        var item: FeedItem
        let tracker: TrackerRef
        let entry: EntryRef?
    }

    static func row(_ words: TrackerWords, _ entry: EntryRef) -> FeedItem {
        let v = entry.value
        let date = v["date"]?.stringValue
        var item = FeedItem(
            id: "\(words.tracker.uri)-\(entry.rkey.isEmpty ? date ?? "undefined" : entry.rkey)", uri: words.tracker.uri,
            rkey: entry.rkey, substrate: words.substrate, inputMethod: words.inputMethod, name: words.name,
            icon: words.icon, unit: words.unit, scale: words.scale, date: date,
            createdAt: text(v["createdAt"]) ?? "\(date ?? "undefined")T12:00:00", value: v["value"]?.doubleValue,
            title: text(v["title"]) ?? "", note: text(v["note"]) ?? "", choice: text(v["choice"]) ?? "",
            images: entry.entry.images ?? [])
        item.setMeasure(words.value)
        return item
    }

    static func step(_ words: TrackerWords, _ step: Milestone, doneAt: String) -> FeedItem {
        FeedItem(id: "\(words.tracker.uri)-ms-\(jsString(step.raw["id"]))", type: .milestone, uri: words.tracker.uri,
                 milestoneId: step.raw["id"]?.stringValue, substrate: Substrate.project.rawValue, name: words.name,
                 icon: words.icon, date: JSText.utf16Prefix(doneAt, 10), createdAt: doneAt,
                 title: text(step.raw["title"]) ?? "")
    }

    /// `buildFeed` with each item's records beside it, only the days from
    /// `from` to `to`. The trackers are walked in their order (the web walks
    /// its entries' map), which only orders items of the same instant.
    static func rows(_ trackers: [TrackerRef], _ entriesByTracker: [String: [EntryRef]], from: String? = nil,
                     to: String? = nil) -> [(date: String, rows: [Row])] {
        func inRange(_ day: String) -> Bool {
            if let from, Analytics.precedes(day, from) { return false }
            if let to, Analytics.precedes(to, day) { return false }
            return true
        }
        var found: [Row] = []
        var seen: Set<String> = []
        for tracker in trackers where seen.insert(tracker.uri).inserted {
            guard let entries = entriesByTracker[tracker.uri], !entries.isEmpty else { continue }
            let words = TrackerWords(tracker)
            for entry in entries {
                guard let day = text(entry.value["date"]), inRange(day), !jsTruthy(entry.value["backfill"]) else {
                    continue
                }
                found.append(Row(item: row(words, entry), tracker: tracker, entry: entry))
            }
        }
        for tracker in trackers where tracker.substrate == .project {
            let words = TrackerWords(tracker)
            // Only a step ticked by hand stores `done`: a linked one derives it.
            for milestone in tracker.tracker.milestones ?? [] where jsTruthy(milestone.raw["done"]) {
                guard let doneAt = text(milestone.raw["doneAt"]), inRange(JSText.utf16Prefix(doneAt, 10)) else {
                    continue
                }
                found.append(Row(item: step(words, milestone, doneAt: doneAt), tracker: tracker, entry: nil))
            }
        }
        var days: [(date: String, rows: [Row])] = []
        var place: [String: Int] = [:]
        for row in newestFirst(found, by: { $0.item.createdAt ?? "" }) {
            let day = row.item.date ?? ""
            if let at = place[day] {
                days[at].rows.append(row)
            } else {
                place[day] = days.count
                days.append((day, [row]))
            }
        }
        return newestFirst(days, by: \.date)
    }

    /// Descending by `localeCompare`, equal keys in the order given. The
    /// places are sorted, not the items, which are large to move.
    static func newestFirst<T>(_ list: [T], by text: (T) -> String) -> [T] {
        list.indices.map { (SortText(text(list[$0])), $0) }
            .stableSorted { $0.0.compare($1.0) > 0 }
            .map { list[$0.1] }
    }

    /// A text's place under `localeCompare`. A day or a UTC time as the app
    /// writes it is ordered by its characters, which is the order collation
    /// gives it (the marks stand at the same places, so a digit or the shorter
    /// text decides); any other text by its collation key, worked out once.
    final class SortText {
        let text: String
        let isStamp: Bool
        private lazy var key = JSCollation.key(text)

        init(_ text: String) {
            self.text = text
            isStamp = Self.stamp(text)
        }

        func compare(_ other: SortText) -> Int {
            guard isStamp, other.isStamp else { return key.compare(other.key) }
            return text == other.text ? 0 : text < other.text ? -1 : 1
        }

        /// `YYYY-MM-DD`, or that and a time: `THH:mm:ss`, then nothing, `Z` or
        /// `.SSSZ`.
        private static func stamp(_ s: String) -> Bool {
            let marks: StaticString = "0000-00-00T00:00:00.000Z"
            var s = s
            return s.withUTF8 { bytes in
                guard [10, 19, 20, 24].contains(bytes.count) else { return false }
                for i in bytes.indices {
                    let mark = bytes.count == 20 && i == 19 ? UInt8(ascii: "Z") : marks.utf8Start[i]
                    let digit = bytes[i] >= UInt8(ascii: "0") && bytes[i] <= UInt8(ascii: "9")
                    guard mark == UInt8(ascii: "0") ? digit : bytes[i] == mark else { return false }
                }
                return true
            }
        }
    }

    /// A measured tracker's dimension and its owner's pin; neither for a
    /// connected one, which never measures.
    mutating func setMeasure(_ value: TrackerValue) {
        guard !jsTruthy(value.raw["connection"]) else { return }
        dimension = FeedItem.text(value.raw["dimension"])
        unitOverride = FeedItem.text(value.raw["unitOverride"])
    }

    /// The polyline of a route a broadcast surface may draw. Nothing of an
    /// entry in a space, whatever its tracker says.
    static func publicRoute(_ tracker: TrackerRef, _ entry: EntryRef) -> String? {
        guard entry.value["route"] != nil, SpaceURI.spaceOf(entry.uri) == nil else { return nil }
        return FieldPrivacy.broadcastRoute(tracker, entry)?.polyline
    }

    static func isPublic(_ value: JSONObject) -> Bool {
        value["visibility"]?.stringValue == TrackerVisibility.public.rawValue
    }

    static func fieldValues(_ fields: [JSONValue]?) -> [FieldValue]? {
        fields?.compactMap(FieldValue.init(json:))
    }

    /// `x || null` for a string.
    static func text(_ value: JSONValue?) -> String? { nonEmpty(value?.stringValue) }

    static func nonEmpty(_ s: String?) -> String? {
        guard let s, !s.isEmpty else { return nil }
        return s
    }

    /// `rkeyOfUri`: the last part of a URI with five or more.
    static func lastSegment(ofRecord uri: String) -> String? {
        let parts = uri.split(separator: "/", omittingEmptySubsequences: false)
        return parts.count >= 5 ? parts.last.map(String.init) : nil
    }

    /// `didOfUri`: the authority of an `at://` URI.
    static func ownerDid(_ uri: String) -> String? {
        guard uri.hasPrefix("at://") else { return nil }
        return nonEmpty(uri.dropFirst(5).split(separator: "/", omittingEmptySubsequences: false).first.map(String.init))
    }
}

// MARK: - The words a row prints

public enum FeedWords {
    /// By `getDay()`: 0 is Sunday.
    public static let dayShort = ["Sun", "Mon", "Tue", "Wed", "Thu", "Fri", "Sat"]

    /// Text on one line, cut to `max` UTF-16 units with an ellipsis.
    public static func words(_ s: String?, max: Int = 22) -> String {
        let text = JSText.trim(JSText.collapseWS(s ?? ""))
        if JSText.utf16Count(text) <= max { return text }
        return JSText.trimEnd(JSText.utf16Prefix(text, Swift.max(0, max - 1))) + "…"
    }

    /// A list or a form entry carries words, never one figure.
    public static func isTextPayload(_ item: FeedItem?) -> Bool {
        item?.substrate == "list" || item?.substrate == "dataset"
    }

    /// Words rather than a result: a note, a form's row, a match, a project's
    /// step.
    public static func isNotes(_ item: FeedItem?) -> Bool {
        isTextPayload(item) || item?.substrate == "game" || item?.type == .milestone
    }

    /// `feedEntryText`: what was logged, as a figure with its unit ("8.4 km")
    /// or the first words of the note; a workout's row in its sport's words
    /// ("10.2 km · 52:10 · 5:07 /km"), or "A run" with nothing public. A
    /// measured amount reads in the viewer's units.
    public static func entryText(_ item: FeedItem?, locale: Locale, viewer: UnitsViewer) -> String {
        guard let item else { return "" }
        if item.type == .milestone { return words(first(item.title, "Step done"), max: 26) }
        switch item.substrate {
        case "time":
            return DurationText.formatDurationPadded(Analytics.numberOr0(item.value))
        case "list":
            return words(first(item.choice, item.title, item.note, "A note"), max: 26)
        case "dataset":
            if let workout = workoutText(item, locale: locale, viewer: viewer) { return workout }
            let row = shownFields(item).lazy.compactMap { rowText($0) }.first
            return words(row ?? "A row", max: 24)
        case "game":
            return words(item.result.isEmpty ? "A match" : resultWord(item.result) ?? item.result, max: 20)
        case "project":
            return words(first(item.title, "A step"), max: 24)
        default:
            break
        }
        let value = Analytics.numberOr0(item.value)
        if item.inputMethod == InputMethod.toggle.rawValue { return value >= 1 ? "Done" : "Not done" }
        if let measured = Figures.measuredFigureStored(FigureHelpers.itemTracker(item.figureFields), value,
                                                       viewer: viewer) { return measured }
        let real = jsRound(fromStored(value, scale: item.scale) * 1000) / 1000
        return JSFormat.formatReading(real, unit: item.unit, locale: locale)
    }

    /// `feedDetailText`: the quiet second line: the category, the note, a
    /// row's words.
    public static func detailText(_ item: FeedItem?, locale: Locale, viewer: UnitsViewer) -> String {
        guard let item else { return "" }
        switch item.substrate {
        case "dataset":
            if let workout = workoutText(item, locale: locale, viewer: viewer) { return dotted([item.note, workout]) }
            let holder = FigureHelpers.itemTracker(item.figureFields)
            let row = shownFields(item).map { field -> String in
                if let text = rowText(field) { return text }
                guard let value = field.raw["value"], !Units.isNullish(value) else { return "" }
                return Figures.measuredFigureStored(holder, value, FigureOpts(field: .column(field.key)), viewer: viewer)
                    ?? jsString(value)
            }
            return dotted([item.note, dotted(row)])
        case "list":
            return dotted([item.title, item.note])
        default:
            return dotted([item.choice, item.note])
        }
    }

    /// `whoOf`: "you" for your own row, else "@tomas.dev", their name, or the
    /// start of a DID.
    public static func who(_ item: FeedItem?, myDid: String?) -> String {
        if let myDid, !myDid.isEmpty, let did = item?.actorDid, JSText.utf8Equal(did, myDid) { return "you" }
        if let handle = item?.actorHandle, !handle.isEmpty { return "@\(handle)" }
        if let name = item?.actorName, !name.isEmpty { return name }
        guard let did = item?.actorDid, !did.isEmpty else { return "someone" }
        return JSText.utf16Prefix(did, 18) + "…"
    }

    /// `trackOf`: "Garden log", or "Reading · Papers" for a session's category.
    public static func track(_ item: FeedItem?) -> String {
        dotted([first(item?.name ?? "", "a tracker"), item?.substrate == "time" ? item?.choice ?? "" : ""])
    }

    /// `clockOf`: "08:20", when an item happened (a session's start), or "".
    public static func clock(_ item: FeedItem?, cal: JSCalendar) -> String {
        guard let at = JSDate.parseMs(item?.startedAt, cal: cal) ?? JSDate.parseMs(item?.createdAt, cal: cal) else {
            return ""
        }
        return time(cal.parts(of: JSEpoch.date(ms: Int(at))))
    }

    /// `stampOf`: "Sat 08:20", or "".
    public static func stamp(_ iso: String?, cal: JSCalendar) -> String {
        guard let at = JSDate.parseMs(iso, cal: cal) else { return "" }
        let parts = cal.parts(of: JSEpoch.date(ms: Int(at)))
        return "\(dayShort[parts.weekday0]) \(time(parts))"
    }

    /// "2 likes · 1 reply", or "" when nobody answered.
    public static func engagementWord(_ item: FeedItem?) -> String {
        let likes = item?.likeCount ?? 0
        let replies = item?.commentCount ?? 0
        return dotted([likes > 0 ? "\(likes) \(likes == 1 ? "like" : "likes")" : "",
                       replies > 0 ? "\(replies) \(replies == 1 ? "reply" : "replies")" : ""])
    }

    // MARK: Shared with the Friends cards

    /// `RESULT_WORD[result]`: "Won", "Lost" or "Drew"; nil for anything else.
    static func resultWord(_ result: String) -> String? {
        GameResult(rawValue: result).flatMap { GameModel.resultWord[$0] }
    }

    /// The parts that say something, joined with " · ".
    static func dotted(_ parts: [String]) -> String {
        parts.filter { !$0.isEmpty }.joined(separator: " · ")
    }

    static func time(_ parts: JSDateParts) -> String {
        "\(JSEpoch.pad2(parts.hour)):\(JSEpoch.pad2(parts.minute))"
    }

    // MARK: Private

    /// JS `a || b || c`.
    private static func first(_ parts: String...) -> String {
        parts.first { !$0.isEmpty } ?? ""
    }

    /// A row's values as a broadcast surface may print them. Defence in depth:
    /// the items are built that way already.
    private static func shownFields(_ item: FeedItem) -> [FieldValue] {
        guard let fields = item.fields, !fields.isEmpty else { return [] }
        var form = item.holderRecord
        form.value = (item.fieldSchema?.json ?? form.value["fields"]).map { ["fields": $0] } ?? [:]
        return FieldPrivacy.broadcastFields(form, fields.map(\.json)).compactMap(FieldValue.init(json:))
    }

    /// A workout's row in its sport's words, else "A run"; nil for an item
    /// that isn't a workout's.
    private static func workoutText(_ item: FeedItem, locale: Locale, viewer: UnitsViewer) -> String? {
        let holder = item.holderRecord
        guard Workout.isWorkout(holder) else { return nil }
        let figure = Workout.rowFigure(holder, fields: shownFields(item).map(\.json), locale: locale, viewer: viewer) ?? ""
        return figure.isEmpty ? "A \(Workout.sportEntry(of: holder).noun)" : figure
    }

    /// `f.text || f.choice`.
    private static func rowText(_ field: FieldValue) -> String? {
        [field.text, field.choice].compactMap { $0 }.first { !$0.isEmpty }
    }
}
