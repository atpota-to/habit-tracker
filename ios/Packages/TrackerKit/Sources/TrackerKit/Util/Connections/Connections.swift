// Auto-tracking's mapping (docs/ios/port/05-utils-trackers.md §1.21, §2.21;
// vectors §5.15; `src/utils/connection.js`): a number tracker that counts
// another collection in the owner's own repo (Bluesky posts a day, teal.fm
// plays, finished books in Bookhive) instead of manual logs. Pure: 03's
// `ConnectionService` reads the records, this turns their values into one
// figure per local day, and the store writes only what differs. Books and
// Films (14's `Library`) read their records' days through `recordLocalDate`
// too.
//
// SOMEONE ELSE'S RECORDS. A record here was written by another app, so it is
// read as the JS reads any value: `String(x)`, `Number(x)` and `!!x`
// (`jsString`, `jsNumber`, `jsTruthy`), a missing key as `undefined` (nil),
// text compared by its bytes (never Swift's canonical equivalence, 00 §6.4
// pitfall 28). `getByPath` reads own keys, an array's elements by index and
// a `length`, and through a list (`artists.artistName` is each artist's
// name); any other inherited JS name is nil (05 §6, question 7). The
// connection's keys are read raw for the same reason: a filter that isn't an
// object, or an operator this build doesn't know, counts as it does on the
// web (00 §6.4 pitfall 59).
//
// DAYS. A record's day is its local civil day in `cal`'s zone (C-31), except
// a bare `YYYY-MM-DD`, which is the day it names in every zone. `recordTime`
// says which texts read as a time.

import Foundation

/// An app the pickers can name (`KNOWN_SOURCES`), or, from
/// `ConnectionForm.sourceOf`, a collection of an app they can't, named by its
/// NSID with `known` false.
public struct KnownSource: Sendable, Hashable {
    /// The NSID.
    public var collection: String
    /// The records in the picker: "Bluesky posts".
    public var name: String
    /// One record in words ("post"), and several ("posts").
    public var one: String
    public var many: String
    /// The picker's line: "Each post you write".
    public var about: String
    /// The date each record carries: teal.fm plays are dated by when they
    /// played, not by when they were written.
    public var dateField: String
    public var known: Bool
    /// Other units the app writes on a tracker counting it, each with its
    /// singular (a Films tracker's).
    public var units: [UnitWords]

    public struct UnitWords: Sendable, Hashable {
        public var one: String
        public var many: String

        public init(one: String, many: String) {
            self.one = one
            self.many = many
        }
    }

    public init(collection: String, name: String, one: String, many: String, about: String, dateField: String,
                known: Bool = true, units: [UnitWords] = []) {
        self.collection = collection
        self.name = name
        self.one = one
        self.many = many
        self.about = about
        self.dateField = dateField
        self.known = known
        self.units = units
    }
}

/// One leaf of a sample record (`flattenPaths`).
public struct SamplePath: Sendable, Hashable {
    /// The dot path: "embed.$type".
    public var path: String
    /// The value's text, cut at 40 UTF-16 units; "[3]" for a list; "" for null.
    public var preview: String
    /// The path holds a list.
    public var array: Bool

    public init(path: String, preview: String, array: Bool = false) {
        self.path = path
        self.preview = preview
        self.array = array
    }
}

/// One day a connection counted (`deriveEntries`): JS `{ synthetic: true,
/// rkey: "conn-2026-10-18", value: { date, value } }`, never written as it is.
public struct SyntheticEntry: Sendable, Hashable {
    /// "conn-" and the date.
    public var rkey: String
    /// A local day key.
    public var date: String
    /// Scaled to the tracker's `scale`.
    public var value: Int

    public init(rkey: String, date: String, value: Int) {
        self.rkey = rkey
        self.date = date
        self.value = value
    }
}

/// `summarizeEntries`' result.
public struct EntriesSummary: Sendable, Hashable {
    /// Days that have a value.
    public var days: Int
    /// Their sum, still scaled.
    public var total: Double
    public var metric: String

    public init(days: Int, total: Double, metric: String) {
        self.days = days
        self.total = total
        self.metric = metric
    }
}

/// `summarizePreview`'s result: the preview, with its figures.
public struct PreviewSummary: Sendable, Hashable {
    public var records: Int
    public var entries: [SyntheticEntry]
    public var capped: Bool
    /// Days that have a value.
    public var days: Int
    /// The real, unscaled sum.
    public var total: Double
    /// Days before `previewWindowStart`, which arrive only through an import.
    public var past: Int

    public init(records: Int, entries: [SyntheticEntry], capped: Bool, days: Int, total: Double, past: Int) {
        self.records = records
        self.entries = entries
        self.capped = capped
        self.days = days
        self.total = total
        self.past = past
    }
}

/// A connection the rules read as the JS object it is: a stored one
/// (`ConnectionConfig`), or one being edited (`ConnectionDraft`).
public protocol ConnectionReading: Sendable {
    var raw: JSONObject { get }
}

extension ConnectionConfig: ConnectionReading {}

/// The condition operators, in `FILTER_OPS`' order (`allCases`).
public extension ConnectionFilterOp {
    /// "is", "is not", "contains", "exists", "is empty".
    var label: String {
        switch self {
        case .eq: "is"
        case .neq: "is not"
        case .contains: "contains"
        case .exists: "exists"
        case .absent: "is empty"
        }
    }

    /// The condition compares with a value.
    var needsValue: Bool {
        switch self {
        case .eq, .neq, .contains: true
        case .exists, .absent: false
        }
    }
}

public enum Connections {
    // MARK: The apps we can name

    /// `KNOWN_SOURCES`: the apps named in plain words, in the pickers' order.
    /// The last two are the Books and Films trackers' (D-31, 14).
    ///
    /// teal.fm keeps plays in two collections: `fm.teal.feed.play`, the one
    /// its scrobblers write now, and the older `fm.teal.alpha.feed.play`,
    /// which some still write (a few write both). Both are known under one
    /// name, the newer first, and the older one's line says which it is,
    /// since an account can hold both. Neither record carries a `createdAt`:
    /// a play has only its `playedTime`, so a teal.fm source that isn't
    /// known here counts nothing until its date field is changed by hand.
    public static let knownSources: [KnownSource] = [
        KnownSource(collection: "app.bsky.feed.post", name: "Bluesky posts", one: "post", many: "posts",
                    about: "Each post you write", dateField: "createdAt",
                    units: [.init(one: "reply", many: "replies")]),
        KnownSource(collection: "fm.teal.feed.play", name: "teal.fm plays", one: "play", many: "plays",
                    about: "Each song you play", dateField: "playedTime"),
        KnownSource(collection: "fm.teal.alpha.feed.play", name: "teal.fm plays", one: "play", many: "plays",
                    about: "Each song you play, in the older collection", dateField: "playedTime"),
        KnownSource(collection: "app.bsky.feed.like", name: "Bluesky likes", one: "like", many: "likes",
                    about: "Each post you like", dateField: "createdAt"),
        KnownSource(collection: "app.bsky.feed.repost", name: "Bluesky reposts", one: "repost", many: "reposts",
                    about: "Each post you repost", dateField: "createdAt"),
        KnownSource(collection: "app.bsky.graph.follow", name: "Bluesky follows", one: "follow", many: "follows",
                    about: "Each account you follow", dateField: "createdAt"),
        KnownSource(collection: "buzz.bookhive.book", name: "Bookhive books", one: "book", many: "books",
                    about: "Each book on your Bookhive shelf", dateField: "finishedAt"),
        KnownSource(collection: "social.popfeed.feed.log", name: "Popfeed diary", one: "entry", many: "entries",
                    about: "Each film, show or book in your Popfeed diary", dateField: "experiencedOn",
                    units: [.init(one: "film", many: "films"), .init(one: "episode", many: "episodes")]),
        // The other apps a tracker is suggested from (`AppSuggestions`), by
        // name here too. Not standard.site's documents: the landing's sample
        // shows that one by its NSID, as a source the form doesn't know.
        KnownSource(collection: "app.rocksky.scrobble", name: "Rocksky scrobbles", one: "scrobble", many: "scrobbles",
                    about: "Each song Rocksky scrobbled", dateField: "createdAt",
                    units: [.init(one: "play", many: "plays")]),
        KnownSource(collection: "network.cosmik.card", name: "Semble cards", one: "card", many: "cards",
                    about: "Each link or note you save in Semble", dateField: "createdAt",
                    units: [.init(one: "link", many: "links")]),
    ]

    /// The units the app writes for a source it has no name for: a tracker
    /// suggested from standard.site's documents (`AppSuggestions`).
    private static let unnamedUnits: [(collection: String, units: [KnownSource.UnitWords])] = [
        ("site.standard.document", [.init(one: "article", many: "articles")]),
    ]

    /// `knownSource(collection)`: a known app's entry, the NSID trimmed; nil
    /// for any other.
    public static func knownSource(_ collection: String?) -> KnownSource? {
        let id = JSText.trim(collection ?? "")
        return knownSources.first { JSText.utf8Equal($0.collection, id) }
    }

    // MARK: Records that name the owner

    /// `isLinked(connection)` (`utils/linkSources.js`): it counts the records
    /// in other people's repos that name the tracker's owner, new Bluesky
    /// followers, and not the owner's own of that collection. True for a
    /// `linkPath` of any shape.
    ///
    /// This app doesn't count one (00, I-172): the web does, and its days are
    /// read here as they are. Whatever reads a source asks this first. To take
    /// one for the owner's own records would write the accounts they follow
    /// over the people who follow them.
    public static func isLinked(_ connection: JSONObject?) -> Bool {
        guard let connection, jsTruthy(connection["collection"]) else { return false }
        return present(connection["linkPath"]) != nil
    }

    /// The links we can name (`LINK_SOURCES`), each with the places it is
    /// written at: a mention's facet is filed apart where it has no type.
    private static let linkSources: [(source: KnownSource, paths: [String])] = [
        (KnownSource(collection: "app.bsky.graph.follow", name: "Bluesky followers", one: "follower", many: "followers",
                     about: "Each person who follows you", dateField: "createdAt"), [".subject"]),
        (KnownSource(collection: "app.bsky.feed.post", name: "Bluesky mentions", one: "mention", many: "mentions",
                     about: "Each post that mentions you", dateField: "createdAt"),
         [".facets[app.bsky.richtext.facet].features[app.bsky.richtext.facet#mention].did",
          ".facets[].features[app.bsky.richtext.facet#mention].did"]),
    ]

    /// `knownSource(connection)`: the same for a whole connection, which may
    /// count records that name its owner.
    public static func knownSource(of connection: JSONObject?) -> KnownSource? {
        let collection = text(connection?["collection"])
        guard isLinked(connection) else { return knownSource(collection) }
        let path = text(connection?["linkPath"])
        return linkSources.first { $0.source.collection == JSText.trim(collection) && $0.paths.contains(path) }?.source
    }

    /// `usualDateField(collection)`: the field a source's records are dated by
    /// when none is given, `createdAt` for an app we don't know.
    public static func usualDateField(_ collection: String?) -> String {
        knownSource(collection)?.dateField ?? "createdAt"
    }

    // MARK: The field a connection reads

    /// The web's `OLD_FIELDS`: on either of teal.fm's collections, the field
    /// trackers were stored with before a play's artists were read as a list.
    private static let oldFields: [String: [String: String]] = [
        "fm.teal.feed.play": ["artistName": "artists.artistName"],
        "fm.teal.alpha.feed.play": ["artistName": "artists.artistName"],
    ]

    /// `fieldPath(collection, field)`: the path a connection's stored field
    /// reads. A play has no `artistName` of its own (its artists are a list),
    /// yet until 2026-12-31 the idea "Discover 100 new artists" and the
    /// field's placeholder named it, so trackers were stored with it and
    /// counted nothing. On either of teal.fm's collections it is the path it
    /// meant; any other field, and that one on any other collection, is
    /// itself. `deriveEntries` reads by it, `cleanConnection` stores it, and
    /// the form opens and words a connection by it (05 §2.21.2).
    public static func fieldPath(_ collection: String?, _ field: String) -> String {
        let id = JSText.trim(collection ?? "")
        guard let old = oldFields.first(where: { JSText.utf8Equal($0.key, id) })?.value,
              let path = old.first(where: { JSText.utf8Equal($0.key, field) })?.value else { return field }
        return path
    }

    // MARK: A connected tracker

    /// `hasConnection(tracker)`: it counts records from a collection, whatever
    /// its substrate.
    public static func hasConnection(_ t: TrackerRef?) -> Bool {
        hasConnection(value: t?.value)
    }

    /// The same for a tracker's value alone (a draft drawn as a tracker).
    public static func hasConnection(value: JSONObject?) -> Bool {
        connection(in: value) != nil
    }

    /// `logsItself`'s rule (C-8, C-214) over the Health link in force on this
    /// device: the tracker fills itself in when it is connected, or when it
    /// isn't a workout and its link reads (`read` or `both`). A workout's link
    /// never does: its rows are logged and answered by hand beside the ones
    /// that come in. `link` is 25's `HealthGate.effectiveLink(record:device:)`,
    /// nil where there is none.
    public static func logsItself(_ t: TrackerRef?, link: HealthLink?) -> Bool {
        if hasConnection(t) { return true }
        guard t != nil, !Workout.isWorkout(t), let direction = link?.direction else { return false }
        return direction == .read || direction == .both
    }

    /// The same over the link this device goes by (25 §9.4): the record's, or
    /// a sensitive type's kept in `HealthDeviceStore`. `device` is this
    /// tracker's entry there, nil when it has none; it is always asked for,
    /// since leaving it out would log over a tracker that fills in here.
    public static func logsItself(_ t: TrackerRef?, device: HealthDeviceEntry?) -> Bool {
        logsItself(t, link: HealthGate.effectiveLink(record: t?.tracker.health, device: device)?.link)
    }

    /// `countsRecords(tracker)`: connected, and it counts records (how many,
    /// or how many new ones) rather than adding up a number.
    public static func countsRecords(_ t: TrackerRef?) -> Bool {
        guard let c = connection(in: t?.value) else { return false }
        let metric = metricText(c)
        return metric == "count" || metric == "distinct"
    }

    /// `unitFor(tracker, n)`: a connected count's unit for one figure, "1
    /// post", "2 posts". The unit New tracker fills in is the source's plural,
    /// so one record reads singular, as does any other unit the app writes on
    /// one (`KnownSource.units`); any other unit, or tracker, comes back as
    /// stored ("" for none).
    public static func unitFor(_ t: TrackerRef?, _ n: Double?) -> String { unitFor(value: t?.value, n) }

    /// The same over a tracker's value alone, as a feed item's holder has it
    /// (`FigureHelpers.itemTracker`).
    public static func unitFor(value: JSONObject?, _ n: Double?) -> String {
        let unit = text(value?["unit"])
        guard n == 1, !unit.isEmpty, let c = connection(in: value) else { return unit }
        if isLinked(c) {
            let isPeople = metricText(c) == "distinct", known = knownSource(of: c)
            if let known, !isPeople || known.many == "followers" { return JSText.utf8Equal(unit, known.many) ? known.one : unit }
            return isPeople ? unit == "people" ? "person" : unit : unit == "records" ? "record" : unit
        }
        guard metricText(c) == "count" else { return unit }
        let collection = text(c["collection"]), k = knownSource(collection)
        if let k, JSText.utf8Equal(unit, k.many) { return k.one }
        let units = k?.units ?? unnamedUnits.first { JSText.utf8Equal($0.collection, JSText.trim(collection)) }?.units
        if let one = units?.first(where: { JSText.utf8Equal(unit, $0.many) })?.one { return one }
        return unit == "records" ? "record" : unit
    }

    // MARK: Reading a record

    /// `getByPath(obj, "a.b.c")`: the value at a dot path; nil (JS
    /// `undefined`) when a hop is missing. A segment is an object's own key,
    /// an array's index, or the `length` of an array or a text (UTF-16 units).
    /// A list on the way is read through (`member`, the web's `hop`): any
    /// other segment is read from each thing the list holds, so
    /// `artists.artistName` is the list of every artist's name.
    public static func getByPath(_ obj: JSONValue?, _ path: String?) -> JSONValue? {
        guard let path, !path.isEmpty else { return nil }
        // By scalar, not `Character`: a "." before a combining mark still splits.
        var value = obj
        for segment in path.unicodeScalars.split(separator: ".", omittingEmptySubsequences: false) {
            guard let v = value else { return nil }
            value = member(v, String(segment))
        }
        return value
    }

    /// `recordLocalDate(rec, dateField)`: the local day of the record's date
    /// field, else of its `createdAt`, else of its `indexedAt` (only a missing
    /// or null field falls back: an empty one gives nil). A bare `YYYY-MM-DD`
    /// is already the day it names, in every zone, and nil when there is no
    /// such day; a number is epoch milliseconds. nil when it reads as no time.
    public static func recordLocalDate(_ rec: JSONValue?, dateField: String = "createdAt", cal: JSCalendar) -> String? {
        guard let raw = present(getByPath(rec, dateField)) ?? present(getByPath(rec, "createdAt"))
            ?? present(getByPath(rec, "indexedAt")), jsTruthy(raw) else { return nil }
        if case .string(let s) = raw {
            let day = JSText.trim(s)
            if let ymd = JSEpoch.isoDay(day) {
                // `new Date(y, m - 1, d)` and read back: the constructor takes
                // a year 0…99 as 19xx, so those are no day, as in the JS.
                let p = cal.parts(of: cal.make(ymd.year, ymd.month - 1, ymd.day))
                return p.year == ymd.year && p.month0 == ymd.month - 1 && p.day == ymd.day ? day : nil
            }
        }
        return time(raw, cal: cal).map { cal.dayKey($0) }
    }

    /// `localDateOf(iso)`: the local day of a timestamp (a connection's
    /// `connectedAt`, where its past ends); nil for none or an invalid one.
    public static func localDateOf(_ iso: String?, cal: JSCalendar) -> String? {
        guard let iso, !iso.isEmpty else { return nil }
        return recordTime(iso, cal: cal).map { cal.dayKey($0) }
    }

    /// `matchesFilters(rec, filters)`: every condition passes (AND). `filters`
    /// is the connection's raw value: anything but a list, or an empty one,
    /// passes every record; a null condition passes none.
    public static func matchesFilters(_ rec: JSONValue?, _ filters: JSONValue?) -> Bool {
        guard let filters = filters?.arrayValue else { return true }
        return filters.allSatisfy { jsTruthy($0) && passes(rec, $0.objectValue ?? [:]) }
    }

    /// `valuesOf(f)`: what a condition compares with, `equals` and then the
    /// values beside it (`orEquals`), any of which will do. An empty one beside
    /// it is nothing to compare with.
    static func values(of f: JSONObject) -> [String] {
        let more = (f["orEquals"]?.arrayValue ?? []).compactMap { present($0).map(jsString) }.filter { !$0.isEmpty }
        return [present(f["equals"]).map(jsString) ?? ""] + more
    }

    /// One condition, on text: the value at `path` as `String(x)`, a list
    /// element by element for eq, neq and contains, against each of its
    /// values: one of them for eq and contains, none of them for neq. An
    /// unknown operator reads as eq.
    private static func passes(_ rec: JSONValue?, _ f: JSONObject) -> Bool {
        let value = getByPath(rec, text(f["path"]))
        let op = ConnectionFilterOp(rawValue: text(f["op"])) ?? .eq
        let empty = present(value) == nil || value == .string("")
        if op == .exists { return !empty }
        if op == .absent { return empty || value == .array([]) }
        let targets = values(of: f)
        let texts = (value?.arrayValue ?? [value ?? .null]).map { present($0).map(jsString) ?? "" }
        switch op {
        case .contains: return texts.contains { text in targets.contains { includes(text, $0) } }
        case .neq: return !texts.contains { text in targets.contains { JSText.utf8Equal(text, $0) } }
        default: return texts.contains { text in targets.contains { JSText.utf8Equal(text, $0) } }
        }
    }

    /// `flattenPaths(obj)`: a sample record as leaf dot paths with a short
    /// preview, in the record's own key order (`OrderedJSON`, C-33), for the
    /// fields a condition or a metric can read. A list is a leaf, "[n]", and
    /// the keys of its first element follow without an index
    /// (`facets.features`), so they can be found; five levels deep at most.
    public static func flattenPaths(_ obj: OrderedJSON?) -> [SamplePath] {
        var out: [SamplePath] = []
        if let obj { flatten(obj, prefix: "", seen: 0, into: &out) }
        return out
    }

    private static func flatten(_ value: OrderedJSON, prefix: String, seen: Int, into out: inout [SamplePath]) {
        if seen > 4 { return }
        switch value {
        case .array(let elements):
            if !prefix.isEmpty { out.append(SamplePath(path: prefix, preview: "[\(elements.count)]", array: true)) }
            if let first = elements.first, case .object = first {
                flatten(first, prefix: prefix, seen: seen + 1, into: &out)
            }
        case .object(let members):
            for member in members {
                let path = prefix.isEmpty ? member.key : prefix + "." + member.key
                switch member.value {
                case .array, .object: flatten(member.value, prefix: path, seen: seen + 1, into: &out)
                default: out.append(SamplePath(path: path, preview: previewValue(member.value)))
                }
            }
        default:
            return
        }
    }

    /// A leaf's text: 40 UTF-16 units at most, the last an ellipsis.
    private static func previewValue(_ value: OrderedJSON) -> String {
        if value == .null { return "" }
        let s = jsString(value.json)
        return JSText.utf16Count(s) > 40 ? JSText.utf16Prefix(s, 39) + "…" : s
    }

    /// `reachedDay(records, connection)`: the day a read that stopped at its
    /// limit stopped in. That day was read in part, and the ones before it
    /// weren't read. `records` come the newest added first, but any one may be
    /// dated back, so it is the latest day among the last few. nil when none
    /// of those has a date.
    public static func reachedDay(_ records: [JSONValue], connection: ConnectionConfig?, cal: JSCalendar) -> String? {
        let dateField = text(connection?.raw["dateField"])
        return records.suffix(10).compactMap {
            recordLocalDate($0, dateField: dateField.isEmpty ? "createdAt" : dateField, cal: cal)
        }.max()
    }

    // MARK: Records into days

    /// `deriveEntries(records, connection, scale, { since })`: the records'
    /// values (never a listing's whole rows) as one figure per local day, in
    /// day order, scaled to `scale`.
    ///
    /// - count: the matching records of each day; any metric but the two
    ///   below reads as this.
    /// - distinct: the values of `field` first seen that day (a list's one by
    ///   one), each known by its text, so `1` and `"1"` are one value. First
    ///   seen is worked out over every record given and only then cut to
    ///   `since`, so an artist played before connecting is not new after it.
    /// - sum: the day's total of a numeric `field` (null and "" are 0; what
    ///   isn't a number is left out).
    ///
    /// `since` drops the days before it: the forward sync passes the day it
    /// was connected, an import nothing. A total too large for a stored
    /// integer has no day here (the JS makes a value no PDS takes).
    public static func deriveEntries(_ records: [JSONValue], connection: ConnectionConfig?, scale: Int = 0,
                                     since: String? = nil, cal: JSCalendar) -> [SyntheticEntry] {
        guard let c = connection?.raw, jsTruthy(c["collection"]) else { return [] }
        let metric = metricText(c)
        let dateField = jsTruthy(c["dateField"]) ? jsString(c["dateField"]) : "createdAt"
        // What the field reads: a tracker stored before a play's artists were
        // read as a list names `artistName` (`fieldPath`).
        let field = fieldPath(text(c["collection"]), text(c["field"]))
        let since = since ?? ""
        var perDay: [String: Double] = [:]

        /// Each value's text (its bytes) and the earliest day it was seen.
        var firstSeen: [CodeUnits: String] = [:]
        for record in records {
            guard matchesFilters(record, c["filters"]),
                  let date = recordLocalDate(record, dateField: dateField, cal: cal) else { continue }
            if metric == "distinct" {
                let raw = getByPath(record, field)
                for value in raw?.arrayValue ?? [raw ?? .null] where value != .null && value != .string("") {
                    let key = CodeUnits(valueKey(value))
                    if let seen = firstSeen[key], seen <= date { continue }
                    firstSeen[key] = date
                }
            } else if date >= since {
                let amount = metric == "sum" ? jsNumber(getByPath(record, field)) : 1
                if amount.isFinite { perDay[date, default: 0] += amount }
            }
        }
        for date in firstSeen.values where date >= since { perDay[date, default: 0] += 1 }

        return perDay.sorted { $0.key < $1.key }.compactMap { date, total in
            toStored(total, scale: scale).map { SyntheticEntry(rkey: "conn-" + date, date: date, value: $0) }
        }
    }

    /// A value's text for first seen: a list or an object is its JSON (in a
    /// fixed key order, C-33: two objects with the same members are one value
    /// whatever order they came in), anything else `String(x)`.
    private static func valueKey(_ value: JSONValue) -> String {
        switch value {
        case .array, .object: OrderedJSON(value).stringify()
        default: jsString(value)
        }
    }

    // MARK: A storable connection

    /// `cleanConnection(draft)`: what a draft stores (blanks dropped, the date
    /// field only when it isn't `createdAt`), or nil with no collection.
    /// `connectedAt`, `backfilledAt` and the rows' ids are never in it: the
    /// store stamps its own.
    public static func cleanConnection(_ draft: (any ConnectionReading)?) -> ConnectionConfig? {
        guard let d = draft?.raw else { return nil }
        let collection = JSText.trim(text(d["collection"]))
        if collection.isEmpty { return nil }
        let metric = metricText(d)
        if isLinked(d) {
            guard let path = d["linkPath"]?.stringValue, path.hasPrefix(".") else { return nil }
            var link: JSONObject = ["collection": .string(collection), "metric": .string(metric == "distinct" ? metric : "count"),
                                    "linkPath": .string(path)]
            if metric == "distinct" { link["field"] = .string("did") }
            return ConnectionConfig(raw: link)
        }
        var out: JSONObject = ["collection": .string(collection), "metric": .string(metric)]
        if metric != "count", jsTruthy(d["field"]) { out["field"] = .string(fieldPath(collection, JSText.trim(text(d["field"])))) }
        // Left blank, the date field is the source's usual one, which is what
        // the form shows as its placeholder.
        let typed = JSText.trim(text(d["dateField"]))
        let dateField = typed.isEmpty ? usualDateField(collection) : typed
        if dateField != "createdAt" { out["dateField"] = .string(dateField) }
        let filters = (d["filters"]?.arrayValue ?? []).compactMap { cleanFilter($0.objectValue) }
        if !filters.isEmpty { out["filters"] = .array(filters) }
        return ConnectionConfig(raw: out)
    }

    /// A finished condition as it is stored; nil for a blank or half-filled one.
    private static func cleanFilter(_ f: JSONObject?) -> JSONValue? {
        guard let f else { return nil }
        let path = JSText.trim(text(f["path"]))
        if path.isEmpty { return nil }
        let op = opText(f)
        guard opNeedsValue(op) else { return ["path": .string(path), "op": .string(op)] }
        guard let equals = present(f["equals"]), equals != .string("") else { return nil }
        var out: JSONObject = ["path": .string(path), "op": .string(op), "equals": .string(jsString(equals))]
        // The others once each, as many as the lexicon takes.
        var seen: Set<CodeUnits> = [CodeUnits(jsString(equals))]
        let more = values(of: f).dropFirst().filter { seen.insert(CodeUnits($0)).inserted }.prefix(mostOr)
        if !more.isEmpty { out["orEquals"] = .array(more.map(JSONValue.string)) }
        return .object(out)
    }

    /// `MOST_OR`: the values a condition may have beside its first.
    private static let mostOr = 100

    /// `looksLikeNsid(s)`: at least three dot-separated segments, each a
    /// letter then letters, digits or hyphens (ASCII, either case), once
    /// trimmed. For accepting a typed collection.
    public static func looksLikeNsid(_ s: String?) -> Bool {
        let segments = JSText.trim(s ?? "").utf8.split(separator: UInt8(ascii: "."), omittingEmptySubsequences: false)
        return segments.count >= 3 && segments.allSatisfy { segment in
            guard let first = segment.first, isLetter(first) else { return false }
            return segment.dropFirst().allSatisfy { isLetter($0) || (0x30...0x39).contains($0) || $0 == UInt8(ascii: "-") }
        }
    }

    private static func isLetter(_ b: UInt8) -> Bool {
        (0x41...0x5A).contains(b) || (0x61...0x7A).contains(b)
    }

    // MARK: A preview's figures

    /// `summarizeEntries(entries, metric)`: the days, and their total still
    /// scaled.
    public static func summarizeEntries(_ entries: [SyntheticEntry], metric: String = "count") -> EntriesSummary {
        EntriesSummary(days: entries.count, total: entries.reduce(0) { $0 + Double($1.value) }, metric: metric)
    }

    /// `previewWindowStart(connection, now)`: the day a connection's past
    /// ends, its `connectedAt` day once it is connected, else today. The sync
    /// tags `backfill` at the same boundary.
    public static func previewWindowStart(_ connection: (any ConnectionReading)?, now: Date, cal: JSCalendar) -> String {
        localDateOf(connection?.raw["connectedAt"].map(text), cal: cal) ?? cal.dayKey(now)
    }

    /// `summarizePreview(res, connection, scale, now)`: the preview with its
    /// days, its real total and how many of its days only an import brings;
    /// nil without one. Its entries are scaled to `scale`.
    public static func summarizePreview(_ res: ConnectionPreview?, _ connection: (any ConnectionReading)?, scale: Int = 0,
                                        now: Date, cal: JSCalendar) -> PreviewSummary? {
        guard let res else { return nil }
        let sum = summarizeEntries(res.entries, metric: metricText(connection?.raw ?? [:]))
        let start = previewWindowStart(connection, now: now, cal: cal)
        return PreviewSummary(records: res.records, entries: res.entries, capped: res.capped, days: sum.days,
                              total: fromStored(sum.total, scale: scale),
                              past: res.entries.count { $0.date < start })
    }

    // MARK: Raw reads shared with `ConnectionForm`

    /// JS `x ?? …`: nil for `undefined` and null.
    static func present(_ v: JSONValue?) -> JSONValue? { v == .null ? nil : v }

    /// JS `String(x || '')`.
    static func text(_ v: JSONValue?) -> String { jsTruthy(v) ? jsString(v) : "" }

    /// JS `connection.metric || 'count'`, an unknown one as it is.
    static func metricText(_ c: JSONObject) -> String {
        let metric = text(c["metric"])
        return metric.isEmpty ? "count" : metric
    }

    /// JS `f.op || 'eq'`, an unknown one as it is.
    static func opText(_ f: JSONObject) -> String {
        let op = text(f["op"])
        return op.isEmpty ? "eq" : op
    }

    /// `opNeedsValue(op)`: an unknown operator does.
    static func opNeedsValue(_ op: String) -> Bool { ConnectionFilterOp(rawValue: op)?.needsValue ?? true }

    /// JS `s.includes(t)`: by bytes, so a letter is found whatever mark
    /// follows it; everything includes "".
    static func includes(_ s: String, _ t: String) -> Bool { JSText.includes(s, t) }

    /// JS `tracker.value.connection` where its `collection` is truthy.
    private static func connection(in value: JSONObject?) -> JSONObject? {
        guard let c = value?["connection"]?.objectValue, jsTruthy(c["collection"]) else { return nil }
        return c
    }

    /// JS `o[k]` for the names `getByPath` supports.
    private static func member(_ v: JSONValue, _ key: String) -> JSONValue? {
        switch v {
        case .object(let o):
            return o[key]
        case .array(let a):
            if key == "length" { return .int(a.count) }
            // Only the canonical index of an element it holds is the list's
            // own: "01", "+1" and one past the end are not.
            if let i = Int(key), a.indices.contains(i), String(i) == key { return a[i] }
            // Not the list's own: the same hop into each object or list it
            // holds (a text in a list has no parts). Nothing missing or null
            // is kept, a list found inside joins the answer, and a list that
            // gives nothing is a missing hop.
            var out: [JSONValue] = []
            for x in a {
                switch x {
                case .object, .array: break
                default: continue
                }
                guard let got = member(x, key), got != .null else { continue }
                if case .array(let inner) = got { out.append(contentsOf: inner) } else { out.append(got) }
            }
            return out.isEmpty ? nil : .array(out)
        case .string(let s):
            return key == "length" ? .int(JSText.utf16Count(s)) : nil
        default:
            return nil
        }
    }

    // MARK: Times

    /// `new Date(raw)` for a truthy JSON value: a text through `recordTime`, a
    /// number as epoch milliseconds, `true` as 1, a list through its text; nil
    /// for an Invalid Date.
    private static func time(_ raw: JSONValue, cal: JSCalendar) -> Date? {
        switch raw {
        case .string(let s): return recordTime(s, cal: cal)
        case .int, .double, .bool:
            let ms = jsNumber(raw)
            guard abs(ms) <= JSEpoch.maxMs else { return nil }
            return JSEpoch.date(ms: Int(ms))
        case .array: return recordTime(jsString(raw), cal: cal)
        case .null, .object: return nil
        }
    }

    /// `new Date(text)` for a date another app wrote. The forms `JSDate` reads
    /// for a GPX file (ISO 8601, a space for the `T`, RFC 1123), and two more
    /// V8 also takes: an offset with no colon (`…T19:02:05+0200`, what
    /// `strftime("%z")` writes) and a day whose month or date isn't padded
    /// (`2026-8-15`), at its local midnight. V8's other lenient readings
    /// ("Oct 18 2026", "2026/10/18") and a day the month doesn't have, padded
    /// ("2026-02-30") or with a time, stay no date (C-115).
    private static func recordTime(_ s: String, cal: JSCalendar) -> Date? {
        if let date = JSDate.parse(s, cal: cal, forms: .gpx) { return date }
        if JSEpoch.isoDay(s) == nil, let day = looseDay(JSText.trim(s), cal: cal) { return day }
        // `±HHMM` at the end of a date-time: the same with its colon.
        let b = Array(s.utf8)
        guard b.count >= 21, b[b.count - 5] == UInt8(ascii: "+") || b[b.count - 5] == UInt8(ascii: "-"),
              b.suffix(4).allSatisfy({ (0x30...0x39).contains($0) }) else { return nil }
        return JSDate.parse(String(decoding: b.dropLast(2) + [UInt8(ascii: ":")] + b.suffix(2), as: UTF8.self),
                            cal: cal, forms: .gpx)
    }

    /// `YYYY-M-D` (one or two digits each, a year from 100) at its local
    /// midnight; a date past the month's end rolls on, as V8 rolls it.
    private static func looseDay(_ s: String, cal: JSCalendar) -> Date? {
        let parts = s.utf8.split(separator: UInt8(ascii: "-"), omittingEmptySubsequences: false)
        guard parts.count == 3, parts[0].count == 4, (1...2).contains(parts[1].count), (1...2).contains(parts[2].count),
              parts.allSatisfy({ $0.allSatisfy { (0x30...0x39).contains($0) } }) else { return nil }
        let n = parts.map { $0.reduce(0) { $0 * 10 + Int($1 - 0x30) } }
        guard n[0] >= 100, (1...12).contains(n[1]), (1...31).contains(n[2]) else { return nil }
        return cal.make(n[0], n[1] - 1, n[2])
    }
}
