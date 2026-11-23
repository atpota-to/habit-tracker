import Foundation

// utils/connection.js (05 §2.21): auto-tracking. A number tracker can take
// its days from another collection of the owner's own repo (posts a day,
// plays a day, artists heard for the first time). These are the pure
// halves: which records count, the local day each falls on, and the
// per-day figures as entries. The reads are 03's `ConnectionService`.
//
// The records are other apps' data, so nothing here trusts a shape: a
// missing path, a value of the wrong kind and a date that does not parse
// are ordinary input, and no function traps or throws on any JSON. Where
// the JS reads a key loosely (`x || 'count'`, `String(x)`), these read the
// raw value the same way and not through a typed lens, which would turn a
// value of the wrong kind into "missing".
//
// Not here: `Connections.logsItself` (00 C-8). It asks the tracker's Apple
// Health link too, the record's or this device's (25 §9.3), and those
// types come with K2.10.

/// An app this one can name (KNOWN_SOURCES): its collection, the name the
/// picker shows, one record and many in words, the picker's line, and the
/// date its records are put on a day by.
public struct KnownSource: Sendable, Hashable {
    public let collection: String
    public let name: String
    public let one: String
    public let many: String
    public let about: String
    public let dateField: String

    public init(collection: String, name: String, one: String, many: String, about: String, dateField: String) {
        self.collection = collection
        self.name = name
        self.one = one
        self.many = many
        self.about = about
        self.dateField = dateField
    }
}

/// One field of a sample record, for the condition builder's suggestions
/// (`flattenPaths`): its dot-path, a short preview of its value, and whether
/// it is a list (previewed as `[3]`).
public struct SamplePath: Sendable, Hashable {
    public var path: String
    public var preview: String
    public var array: Bool

    public init(path: String, preview: String, array: Bool = false) {
        self.path = path
        self.preview = preview
        self.array = array
    }
}

/// A day's figure derived from a connection, shaped like an entry's
/// `{ date, value }`: `value` is the scaled integer a record would store.
/// Derived, never written as it is (the store builds the real record).
public struct SyntheticEntry: Sendable, Hashable {
    public var date: String
    public var value: Int

    /// `conn-2026-10-12`: the JS's key for a derived day.
    public var rkey: String { "conn-" + date }

    public init(date: String, value: Int) {
        self.date = date
        self.value = value
    }
}

// MOVE(K3.2): belongs in Services/ConnectionService.swift (00 §3.7), which
// builds it. Declared here until then because `summarizePreview` reads it.
/// What a connection preview read: how many records, the per-day entries
/// they come to, and whether the read stopped at its page limit.
public struct ConnectionPreview: Sendable, Hashable {
    public var records: Int
    public var entries: [SyntheticEntry]
    public var capped: Bool

    public init(records: Int, entries: [SyntheticEntry], capped: Bool) {
        self.records = records
        self.entries = entries
        self.capped = capped
    }
}

/// `summarizePreview`'s answer: the preview, with the days that have a
/// value, the real (unscaled) total, and how many of those days fall before
/// the connection's window and so arrive only through an import.
public struct PreviewSummary: Sendable, Hashable {
    public var records: Int
    public var entries: [SyntheticEntry]
    public var capped: Bool
    public var days: Int
    public var total: Double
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

public extension ConnectionFilterOp {
    /// FILTER_OPS' word for the operator: is, is not, contains, exists, is empty.
    var label: String {
        switch self {
        case .eq: "is"
        case .neq: "is not"
        case .contains: "contains"
        case .exists: "exists"
        case .absent: "is empty"
        }
    }

    /// Whether the condition compares with a value. `exists` and `absent` do not.
    var needsValue: Bool {
        switch self {
        case .eq, .neq, .contains: true
        case .exists, .absent: false
        }
    }
}

public enum Connections {
    // MARK: Constants

    /// KNOWN_SOURCES, in the picker's order.
    public static let knownSources: [KnownSource] = [
        KnownSource(collection: "app.bsky.feed.post", name: "Bluesky posts", one: "post", many: "posts",
                    about: "Each post you write", dateField: "createdAt"),
        KnownSource(collection: "fm.teal.alpha.feed.play", name: "teal.fm plays", one: "play", many: "plays",
                    about: "Each song you play", dateField: "playedTime"),
        KnownSource(collection: "app.bsky.feed.like", name: "Bluesky likes", one: "like", many: "likes",
                    about: "Each post you like", dateField: "createdAt"),
        KnownSource(collection: "app.bsky.feed.repost", name: "Bluesky reposts", one: "repost", many: "reposts",
                    about: "Each post you repost", dateField: "createdAt"),
        KnownSource(collection: "app.bsky.graph.follow", name: "Bluesky follows", one: "follow", many: "follows",
                    about: "Each account you follow", dateField: "createdAt"),
    ]

    /// FILTER_OPS, in the picker's order: eq, neq, contains, exists, absent.
    /// Each one's words are `label` and `needsValue`.
    public static let filterOps: [ConnectionFilterOp] = ConnectionFilterOp.allCases

    // MARK: A tracker's connection

    /// hasConnection: `!!tracker?.value?.connection?.collection`. True for
    /// a tracker of any substrate whose record names a collection.
    public static func hasConnection(_ tracker: TrackerRef?) -> Bool {
        hasConnection(value: tracker?.value)
    }

    /// The same for a tracker's value alone, for one that is not a stored
    /// record: a draft, as the tracker it would save as (`TrackerGlyph`).
    static func hasConnection(value: JSONObject?) -> Bool {
        jsTruthy(value?["connection"]?.objectValue?["collection"])
    }

    /// knownSource: the known app with this collection (trimmed), or nil.
    public static func knownSource(_ collection: String?) -> KnownSource? {
        let id = JSText.trim(collection ?? "")
        return knownSources.first { JSText.utf8Equal($0.collection, id) }
    }

    /// usualDateField: the date a source's records are put on a day by when
    /// none is named: `playedTime` for teal.fm, else `createdAt`.
    public static func usualDateField(_ collection: String?) -> String {
        knownSource(collection)?.dateField ?? "createdAt"
    }

    /// countsRecords: does a connected tracker count records (how many, or
    /// how many new ones), and not add up a number? False without a
    /// connection, and for a metric that is neither `count` nor `distinct`.
    public static func countsRecords(_ tracker: TrackerRef?) -> Bool {
        guard hasConnection(tracker) else { return false }
        // `metric || 'count'`: a connection with no metric counts.
        guard let metric = truthy(connection(of: tracker)?["metric"]) else { return true }
        return metric == .string("count") || metric == .string("distinct")
    }

    /// unitFor: a connected count's unit for one figure, so one record reads
    /// singular: "1 post", "2 posts". The source's plural becomes its
    /// singular and `records` becomes `record`; any other unit, any other
    /// number, a tracker that is not a connected count, comes back as stored.
    ///
    /// nil for `n` is JS `undefined`: never one.
    public static func unitFor(_ tracker: TrackerRef?, _ n: Double?) -> String {
        let unit = text(orEmpty: tracker?.value["unit"])
        guard n == 1, !unit.isEmpty, hasConnection(tracker), let config = connection(of: tracker) else { return unit }
        if let metric = truthy(config["metric"]), metric != .string("count") { return unit }
        if let known = knownSource(text(orEmpty: config["collection"])), JSText.utf8Equal(unit, known.many) { return known.one }
        return JSText.utf8Equal(unit, "records") ? "record" : unit
    }

    // MARK: Reading a record

    /// getByPath: the value at a dot-path (`embed.external.uri`), or nil
    /// when a hop is missing. A `null` that is there comes back as `.null`.
    ///
    /// A segment names an object's key, a list's item by its index (`langs.0`)
    /// or the `length` of a list or a string (in UTF-16 units, as JS counts).
    /// An empty or missing path is nil.
    ///
    /// The JS reads a property, so it also finds what a value inherits
    /// (`text.constructor`, a character of a string by its index). Nothing
    /// asks for those, and here they are nil (00 C-52).
    public static func getByPath(_ obj: JSONValue?, _ path: String?) -> JSONValue? {
        guard let path, !path.isEmpty else { return nil }
        var current = obj
        // Cut at the scalar: an accent typed after a dot joins it into one Character.
        for segment in path.unicodeScalars.split(separator: ".", omittingEmptySubsequences: false) {
            guard let value = current, !value.isNull else { return nil }
            current = member(of: value, String(String.UnicodeScalarView(segment)))
        }
        return current
    }

    /// recordLocalDate: the local day `YYYY-MM-DD` a record falls on, by
    /// the timestamp at `dateField`, else its own `createdAt`, else its
    /// `indexedAt`. nil when there is none or it does not parse.
    ///
    /// A date field that is there but empty (`""`, `0`, `false`) does not
    /// fall back: the record has no day. A string is read as `JSDate.parse`
    /// reads one (ISO forms, 01 §3.6; narrower than V8, which also takes
    /// "May 1, 2024"), and a number as milliseconds since 1970.
    public static func recordLocalDate(_ rec: JSONValue?, dateField: String = "createdAt", cal: JSCalendar) -> String? {
        let raw = present(getByPath(rec, dateField)) ?? present(own(rec, "createdAt")) ?? present(own(rec, "indexedAt"))
        return localDate(ofRaw: raw, cal: cal)
    }

    /// localDateOf: the local day of a timestamp (a connection's
    /// `connectedAt`), or nil when it is empty or does not parse.
    public static func localDateOf(_ iso: String?, cal: JSCalendar) -> String? {
        localDate(ofRaw: iso.map(JSONValue.string), cal: cal)
    }

    // MARK: Conditions

    /// matchesFilters: does a record pass every condition? True with none.
    ///
    /// The value at a condition's `path` is compared as text (`String(v)`:
    /// `5` is `"5"`, `true` is `"true"`), and item by item when it is a
    /// list. `exists` is "there and not empty"; `absent` is missing, `null`,
    /// `""` or an empty list. An operator this app does not know compares
    /// as `eq`.
    public static func matchesFilters(_ rec: JSONValue?, _ filters: [ConnectionFilter]?) -> Bool {
        matches(rec, filters: filters.map { .array($0.map(\.json)) })
    }

    /// `matchesFilters` over the list as the connection holds it: an item
    /// that is `null` (or any falsy value) fails every record, as in the JS.
    static func matches(_ rec: JSONValue?, filters: JSONValue?) -> Bool {
        guard let filters = filters?.arrayValue, !filters.isEmpty else { return true }
        return filters.allSatisfy { jsTruthy($0) && test(rec, $0) }
    }

    // MARK: A sample record's fields

    /// flattenPaths: a record's leaf fields as dot-paths with a short
    /// preview, in the record's own key order, for the condition builder.
    ///
    /// An object is walked; a list is one row (`[3]`) and, when its first
    /// item is an object, that item's keys under the list's own path with no
    /// index (`embed.images.alt`). A `null` is a leaf with an empty preview.
    /// A preview longer than 40 UTF-16 units is cut to 39 and an ellipsis.
    /// Anything nested more than five levels down is left out.
    public static func flattenPaths(_ obj: OrderedJSON?, prefix: String = "") -> [SamplePath] {
        var out: [SamplePath] = []
        if let obj { flatten(obj, prefix: prefix, into: &out, seen: 0) }
        return out
    }

    // MARK: Records to entries

    /// deriveEntries: other apps' records as one figure per local day, by
    /// the connection's metric. `records` are the record values.
    ///
    /// - `count` (and any metric this app does not know): the records of
    ///   each day that pass the conditions.
    /// - `distinct`: the values of `field` seen for the first time that
    ///   day. First-seen is worked out over every record read and only then
    ///   cut to the window, so a value met before `since` is not new after
    ///   it. A list counts item by item; a value is told by its text, so `1`
    ///   and `"1"` are one value, and an object by its JSON (with its keys
    ///   in a fixed order here, in the record's own order on the web).
    /// - `sum`: each day's total of the number at `field`, read as JS
    ///   `Number()` reads it (`"12"` is 12, `""` and `null` are 0); a value
    ///   that is no number is skipped.
    ///
    /// `since` (a day key) drops the days before it. A record with no
    /// readable date is skipped. The days come back in order, each scaled
    /// with `toStored`.
    ///
    /// A day whose figure is past what a record can hold (a sum beyond
    /// `Int`, where the JS has a number no PDS takes) is left out.
    public static func deriveEntries(_ records: [JSONValue], _ connection: ConnectionConfig?, scale: Int = 0, since: String? = nil,
                                     cal: JSCalendar) -> [SyntheticEntry] {
        guard let config = connection?.raw, jsTruthy(config["collection"]) else { return [] }
        let metric = truthy(config["metric"])
        let dateField = path(config["dateField"]) ?? "createdAt"
        let field = path(config["field"])
        let since = since.flatMap { $0.isEmpty ? nil : $0 }

        var dated: [(record: JSONValue, date: String)] = []
        for record in records {
            guard matches(record, filters: config["filters"]),
                  let date = recordLocalDate(record, dateField: dateField, cal: cal)
            else { continue }
            dated.append((record, date))
        }

        var perDay: [String: Double] = [:]
        if metric == .string("distinct") {
            var firstSeen: [OrderedJSON.ExactKey: String] = [:]
            for (record, date) in dated {
                let raw = getByPath(record, field)
                let values: [JSONValue?] = raw?.arrayValue ?? [raw]
                for case let value? in values where !value.isNull && value != .string("") {
                    let key = OrderedJSON.ExactKey(distinctKey(value))
                    if let earlier = firstSeen[key], !precedes(date, earlier) { continue }
                    firstSeen[key] = date
                }
            }
            for date in firstSeen.values {
                if let since, precedes(date, since) { continue }
                perDay[date, default: 0] += 1
            }
        } else {
            let sums = metric == .string("sum")
            for (record, date) in dated {
                if let since, precedes(date, since) { continue }
                if sums {
                    let number = jsNumber(getByPath(record, field))
                    guard number.isFinite else { continue }
                    perDay[date, default: 0] += number
                } else {
                    perDay[date, default: 0] += 1
                }
            }
        }

        return perDay.keys.sorted(by: precedes).compactMap { date in
            toStored(perDay[date] ?? 0, scale: scale).map { SyntheticEntry(date: date, value: $0) }
        }
    }

    // MARK: A connection to store

    /// cleanConnection: an editor's draft as the connection a record
    /// stores, or nil when it names no collection.
    ///
    /// The collection is trimmed. A metric other than `count` keeps its
    /// `field`. A blank date field is the source's usual one, and
    /// `createdAt` is never stored. A condition with no path, or one that
    /// needs a value and has none, is dropped; `exists` and `absent` keep
    /// no value; a value is stored as text. `connectedAt`, `backfilledAt`
    /// and the editor's row ids are not carried (the caller stamps
    /// `connectedAt`).
    ///
    /// Where the JS would throw on a `collection`, `field`, `dateField` or
    /// `path` that is not a string, this reads it as blank.
    public static func cleanConnection(_ draft: ConnectionConfig?) -> ConnectionConfig? {
        guard let draft = draft?.raw else { return nil }
        let collection = JSText.trim(draft["collection"]?.stringValue ?? "")
        guard !collection.isEmpty else { return nil }

        let metric = truthy(draft["metric"]) ?? .string("count")
        var out: JSONObject = ["collection": .string(collection), "metric": metric]
        if metric != .string("count"), let field = draft["field"]?.stringValue, !field.isEmpty {
            out["field"] = .string(JSText.trim(field))
        }

        let typed = JSText.trim(draft["dateField"]?.stringValue ?? "")
        let dateField = typed.isEmpty ? usualDateField(collection) : typed
        if !JSText.utf8Equal(dateField, "createdAt") { out["dateField"] = .string(dateField) }

        var filters: [JSONValue] = []
        for filter in draft["filters"]?.arrayValue ?? [] {
            guard let filter = filter.objectValue else { continue }
            let path = JSText.trim(filter["path"]?.stringValue ?? "")
            if path.isEmpty { continue }
            let op = truthy(filter["op"]) ?? .string("eq")
            let needsValue = op.stringValue.flatMap(ConnectionFilterOp.init(rawValue:))?.needsValue ?? true
            var condition: JSONObject = ["path": .string(path), "op": op]
            if needsValue {
                guard let equals = present(filter["equals"]), equals != .string("") else { continue }
                condition["equals"] = .string(jsString(equals))
            }
            filters.append(.object(condition))
        }
        if !filters.isEmpty { out["filters"] = .array(filters) }
        return ConnectionConfig(raw: out)
    }

    // MARK: The preview's figures

    /// summarizeEntries: how many days have a value, and their total as
    /// stored (scaled).
    public static func summarizeEntries(_ entries: [SyntheticEntry], metric: ConnectionMetric = .count)
        -> (days: Int, total: Double, metric: ConnectionMetric) {
        (entries.count, entries.reduce(0) { $0 + Double($1.value) }, metric)
    }

    /// looksLikeNsid: at least three segments joined by dots, each an ASCII
    /// letter then ASCII letters, digits or hyphens. Space around it is
    /// ignored. `app.bsky` and `1app.bsky.x` are not.
    public static func looksLikeNsid(_ s: String?) -> Bool {
        let segments = JSText.trim(s ?? "").utf8.split(separator: UInt8(ascii: "."), omittingEmptySubsequences: false)
        guard segments.count >= 3 else { return false }
        return segments.allSatisfy { segment in
            guard let first = segment.first, isASCIILetter(first) else { return false }
            return segment.dropFirst().allSatisfy { isASCIILetter($0) || JSTime.isDigit($0) || $0 == UInt8(ascii: "-") }
        }
    }

    /// previewWindowStart: the day a connection's "past" ends: the local
    /// day of its `connectedAt` when it has one that parses, else today.
    /// The same line the sync marks `backfill` at.
    public static func previewWindowStart(_ connection: ConnectionConfig?, now: Date, cal: JSCalendar) -> String {
        localDate(ofRaw: connection?.raw["connectedAt"], cal: cal) ?? cal.dayKey(now)
    }

    /// summarizePreview: a preview's figures, or nil without a preview.
    /// `days` are the days with a value, `total` the real (unscaled) sum,
    /// and `past` the days before `previewWindowStart`.
    public static func summarizePreview(_ res: ConnectionPreview?, _ connection: ConnectionConfig?, scale: Int = 0, now: Date,
                                        cal: JSCalendar) -> PreviewSummary? {
        guard let res else { return nil }
        let sum = summarizeEntries(res.entries, metric: connection?.effectiveMetric ?? .count)
        let start = previewWindowStart(connection, now: now, cal: cal)
        let past = res.entries.count { precedes($0.date, start) }
        return PreviewSummary(records: res.records, entries: res.entries, capped: res.capped, days: sum.days,
                              total: fromStored(sum.total, scale: scale), past: past)
    }

    // MARK: Private

    /// `tracker?.value?.connection`, when it is an object.
    private static func connection(of tracker: TrackerRef?) -> JSONObject? {
        tracker?.value["connection"]?.objectValue
    }

    /// JS `x || undefined`: the value when it is truthy.
    private static func truthy(_ value: JSONValue?) -> JSONValue? {
        jsTruthy(value) ? value : nil
    }

    /// JS `x ?? undefined`: the value unless it is missing or `null`.
    private static func present(_ value: JSONValue?) -> JSONValue? {
        guard let value, !value.isNull else { return nil }
        return value
    }

    /// JS `String(x || '')`.
    private static func text(orEmpty value: JSONValue?) -> String {
        jsTruthy(value) ? jsString(value) : ""
    }

    /// JS `String(x ?? '')`: a value as the text a condition compares.
    private static func text(_ value: JSONValue?) -> String {
        present(value).map { jsString($0) } ?? ""
    }

    /// A path as `getByPath` takes it from a record: nil when falsy, else
    /// `String(path)`.
    private static func path(_ value: JSONValue?) -> String? {
        jsTruthy(value) ? jsString(value) : nil
    }

    /// JS `a < b` for two strings: by UTF-16 code unit.
    private static func precedes(_ a: String, _ b: String) -> Bool {
        a.utf16.lexicographicallyPrecedes(b.utf16)
    }

    private static func isASCIILetter(_ byte: UInt8) -> Bool {
        (byte >= UInt8(ascii: "a") && byte <= UInt8(ascii: "z")) || (byte >= UInt8(ascii: "A") && byte <= UInt8(ascii: "Z"))
    }

    /// JS `value?.[key]` for a key of the value's own.
    private static func own(_ value: JSONValue?, _ key: String) -> JSONValue? {
        guard let value, !value.isNull else { return nil }
        return member(of: value, key)
    }

    /// JS `value[key]`, for what a JSON value holds itself: an object's
    /// key, a list's item or `length`, a string's `length`.
    private static func member(of value: JSONValue, _ key: String) -> JSONValue? {
        switch value {
        case .object(let object):
            // A dictionary finds "é" under "e" + U+0301 too; JS does not.
            guard let index = object.index(forKey: key), JSText.utf8Equal(object[index].key, key) else { return nil }
            return object[index].value
        case .array(let items):
            if JSText.utf8Equal(key, "length") { return .int(items.count) }
            guard let index = OrderedJSON.arrayIndex(key), Int(index) < items.count else { return nil }
            return items[Int(index)]
        case .string(let text):
            return JSText.utf8Equal(key, "length") ? .int(JSText.utf16Count(text)) : nil
        case .null, .bool, .int, .double:
            return nil
        }
    }

    /// The local day of `new Date(raw)`, or nil when `raw` is falsy or the
    /// date is invalid.
    private static func localDate(ofRaw raw: JSONValue?, cal: JSCalendar) -> String? {
        guard let raw, jsTruthy(raw), let date = instant(of: raw, cal: cal) else { return nil }
        return cal.dayKey(date)
    }

    /// JS `new Date(raw)`: a string is parsed, a number (or `true`, which
    /// is 1) is milliseconds since 1970, a list is its text parsed, and an
    /// object is no date.
    private static func instant(of raw: JSONValue, cal: JSCalendar) -> Date? {
        switch raw {
        case .string(let text): JSDate.parse(text, cal: cal)
        case .int(let ms): instant(ms: Double(ms))
        case .double(let ms): instant(ms: ms)
        case .bool(let flag): instant(ms: flag ? 1 : 0)
        case .array: JSDate.parse(jsString(raw), cal: cal)
        case .object, .null: nil
        }
    }

    /// TimeClip: whole milliseconds, toward zero, within ±8.64e15.
    private static func instant(ms: Double) -> Date? {
        guard ms.isFinite, abs(ms) <= JSTime.maxMs else { return nil }
        return JSTime.date(ms: ms.rounded(.towardZero))
    }

    /// testFilter: one condition against one record. `filter` is truthy; one
    /// that is no object has no path, the default operator and no value.
    private static func test(_ rec: JSONValue?, _ filter: JSONValue) -> Bool {
        let condition = filter.objectValue
        let value = getByPath(rec, path(condition?["path"]))
        let op = condition?["op"]?.stringValue.flatMap(ConnectionFilterOp.init(rawValue:)) ?? .eq
        switch op {
        case .exists:
            return present(value) != nil && value != .string("")
        case .absent:
            return present(value) == nil || value == .string("") || value?.arrayValue?.isEmpty == true
        case .contains:
            let target = text(condition?["equals"])
            if let items = value?.arrayValue { return items.contains { JSText.includes(text($0), target) } }
            return JSText.includes(text(value), target)
        case .neq:
            let target = text(condition?["equals"])
            if let items = value?.arrayValue { return !items.contains { JSText.utf8Equal(text($0), target) } }
            return !JSText.utf8Equal(text(value), target)
        case .eq:
            let target = text(condition?["equals"])
            if let items = value?.arrayValue { return items.contains { JSText.utf8Equal(text($0), target) } }
            return JSText.utf8Equal(text(value), target)
        }
    }

    /// A `distinct` value's key: `JSON.stringify(v)` for an object or a
    /// list, `String(v)` for anything else.
    private static func distinctKey(_ value: JSONValue) -> String {
        switch value {
        case .object, .array: OrderedJSON(value).stringify()
        default: jsString(value)
        }
    }

    private static func flatten(_ value: OrderedJSON, prefix: String, into out: inout [SamplePath], seen: Int) {
        guard seen <= 4 else { return }
        switch value {
        case .array(let items):
            if !prefix.isEmpty { out.append(SamplePath(path: prefix, preview: "[\(items.count)]", array: true)) }
            if case .object? = items.first, let first = items.first { flatten(first, prefix: prefix, into: &out, seen: seen + 1) }
        case .object(let members):
            for member in members {
                let path = prefix.isEmpty ? member.key : prefix + "." + member.key
                switch member.value {
                case .object, .array: flatten(member.value, prefix: path, into: &out, seen: seen + 1)
                default: out.append(SamplePath(path: path, preview: preview(member.value)))
                }
            }
        case .null, .bool, .int, .double, .string:
            return
        }
    }

    /// previewValue: `String(v)`, `""` for `null`, cut to 39 UTF-16 units
    /// and an ellipsis when it is longer than 40.
    private static func preview(_ value: OrderedJSON) -> String {
        let text = value == .null ? "" : jsString(value.json)
        return JSText.utf16Count(text) > 40 ? JSText.utf16Prefix(text, 39) + "\u{2026}" : text
    }
}

// MOVE(Util/Core): belongs in Util/Core/JSText.swift, beside `utf8Equal`.
// Kept here, internal, so that this unit does not edit a file other lanes
// are adding to; `TrackerList.matchesQuery` uses it too.
extension JSText {
    /// `s.includes(needle)`: is `needle` in `s`, code unit for code unit?
    /// Swift's own `contains` goes by character, where `"é"` holds no `"e"`
    /// however it is typed and `"e"` + U+0301 equals `"é"`. The empty string
    /// is in every string.
    static func includes(_ s: String, _ needle: String) -> Bool {
        let pin = Array(needle.utf8)
        guard let first = pin.first else { return true }
        let hay = Array(s.utf8)
        guard hay.count >= pin.count else { return false }
        // UTF-8 starts every character on a byte no other position can
        // hold, so a match of bytes is a match of whole characters, as a
        // match of UTF-16 units is.
        for start in 0...(hay.count - pin.count) where hay[start] == first {
            if hay[start..<(start + pin.count)].elementsEqual(pin) { return true }
        }
        return false
    }
}
