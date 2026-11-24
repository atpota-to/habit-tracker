import Foundation

// utils/connectionForm.js (05 §2.22): the rules of auto-tracking's form,
// which New tracker's "From another app" kind and a tracker's settings
// share. Where it can count from (the repo's collections as choices, this
// app's own records and one-per-account records never offered), what it
// counts and over which field, conditions with row ids while editing, what
// stops a save, the preview's figures and words, and, in a tracker's
// settings, whether it can be connected there, what a save recounts and the
// connected summary. The mapping of records to days is `Connections`.
//
// Two exports of the screen file `ConnectionFields.jsx` live here too, as 12
// §13 puts them: `autoUnitHint` and `CONNECTION_HONESTY`.
//
// A connection reaches these functions as a `ConnectionDraft`: the editor's
// draft (`editableConnection`'s answer), or a stored connection read as it
// is (`ConnectionDraft(_:)`), since the JS hands both to the same
// functions and they read a stored one without the draft's defaults.
//
// Every regular expression of the JS is matched by hand over UTF-16 code
// units (05 §2.0.3): `NUMERIC`, `DATE_LIKE`, the `$type` test and the
// check-in suffix. None needs more than a fixed shape, so there is no
// pattern engine here.

/// A condition row of a connection draft (`{ id, path, op, equals }`).
///
/// `op` is the operator as the connection holds it: a draft's row always
/// has one (`eq` filled in), a stored condition read as it is may have
/// none (`""`, which reads as `eq`), and an operator this app does not know
/// is kept, so a save writes it back as the JS does. `filterOp` is the known
/// one. `equals` is the value as text (`String(x)`), nil where the condition
/// has none.
public struct ConditionRow: Sendable, Hashable, Identifiable {
    /// The editor's row id; `""` on a stored condition, which has none.
    /// Never stored (`cleanConnection` drops it).
    public var id: String
    public var path: String
    public var op: String
    public var equals: String?

    public init(id: String = "", path: String = "", op: String = "eq", equals: String? = "") {
        self.id = id
        self.path = path
        self.op = op
        self.equals = equals
    }

    /// The operator, `eq` when the row names none; nil for one this app does
    /// not know.
    public var filterOp: ConnectionFilterOp? {
        ConnectionFilterOp(rawValue: op.isEmpty ? "eq" : op)
    }
}

/// A connection as the form edits it (`editableConnection`'s answer), or a
/// stored one read as it is.
///
/// `metric` is the metric as written, nil where there is none: one this app
/// does not know (a newer client's) is kept, as in the JS, so a save writes
/// it back; `metricChoice` is what the form shows. Keys of a stored
/// connection outside these are not kept: `cleanConnection`, which every
/// save goes through, drops them too.
public struct ConnectionDraft: Sendable, Hashable {
    public var collection: String?
    public var metric: String?
    public var field: String?
    public var dateField: String?
    public var filters: [ConditionRow]
    public var connectedAt: String?
    public var backfilledAt: String?

    public init(collection: String? = nil, metric: String? = nil, field: String? = nil, dateField: String? = nil,
                filters: [ConditionRow] = [], connectedAt: String? = nil, backfilledAt: String? = nil) {
        self.collection = collection
        self.metric = metric
        self.field = field
        self.dateField = dateField
        self.filters = filters
        self.connectedAt = connectedAt
        self.backfilledAt = backfilledAt
    }

    /// A stored connection read as it is: nothing filled in, no row ids.
    /// A key holding something other than a string reads as missing (the
    /// JS would throw on most of them); a condition's `equals` is read as
    /// the text `String(x)` gives, and a condition that is no object is a
    /// row with nothing in it, which every reader here passes over.
    public init(_ config: ConnectionConfig) {
        let raw = config.raw
        self.init(collection: raw["collection"]?.stringValue, metric: raw["metric"]?.stringValue,
                  field: raw["field"]?.stringValue, dateField: raw["dateField"]?.stringValue,
                  connectedAt: raw["connectedAt"]?.stringValue, backfilledAt: raw["backfilledAt"]?.stringValue)
        filters = (raw["filters"]?.arrayValue ?? []).map { item in
            let f = item.objectValue ?? [:]
            let equals = f["equals"].flatMap { $0.isNull ? nil : jsString($0) }
            return ConditionRow(id: f["id"]?.stringValue ?? "", path: f["path"]?.stringValue ?? "",
                                op: f["op"]?.stringValue ?? "", equals: equals)
        }
    }

    /// `ConnectionDraft(_:)` of an optional: nil stays nil.
    public init?(_ config: ConnectionConfig?) {
        guard let config else { return nil }
        self.init(config)
    }

    /// The metric the form shows: the one written when it is one of the
    /// three, else `count` (metricTitle's rule).
    public var metricChoice: ConnectionMetric {
        ConnectionMetric(rawValue: metric ?? "") ?? .count
    }

    /// The draft as the JS object it stands for, row ids included. What
    /// `cleanConnection` reads; not a record to store.
    public var config: ConnectionConfig {
        var raw: JSONObject = [:]
        if let collection { raw["collection"] = .string(collection) }
        if let metric { raw["metric"] = .string(metric) }
        if let field { raw["field"] = .string(field) }
        if let dateField { raw["dateField"] = .string(dateField) }
        raw["filters"] = .array(filters.map { row in
            var f: JSONObject = ["path": .string(row.path)]
            if !row.id.isEmpty { f["id"] = .string(row.id) }
            if !row.op.isEmpty { f["op"] = .string(row.op) }
            if let equals = row.equals { f["equals"] = .string(equals) }
            return .object(f)
        })
        if let connectedAt { raw["connectedAt"] = .string(connectedAt) }
        if let backfilledAt { raw["backfilledAt"] = .string(backfilledAt) }
        return ConnectionConfig(raw: raw)
    }
}

/// A collection in words (`sourceOf`): a known app by its own name, any
/// other by its NSID, "From statusphere.xyz".
public struct ConnectionSource: Sendable, Hashable {
    public var collection: String
    public var name: String
    public var one: String
    public var many: String
    public var about: String
    public var dateField: String
    public var known: Bool

    public init(collection: String, name: String, one: String, many: String, about: String, dateField: String, known: Bool) {
        self.collection = collection
        self.name = name
        self.one = one
        self.many = many
        self.about = about
        self.dateField = dateField
        self.known = known
    }
}

/// One of the repo's collections as a choice for the picker.
public struct SourceChoice: Sendable, Hashable, Identifiable {
    public var value: String
    public var title: String
    public var description: String
    public var known: Bool
    public var id: String { value }

    public init(value: String, title: String, description: String, known: Bool) {
        self.value = value
        self.title = title
        self.description = description
        self.known = known
    }
}

/// One of the three ways to count, in words for one source (a radio card).
public struct MetricOption: Sendable, Hashable, Identifiable {
    public var value: ConnectionMetric
    public var title: String
    public var description: String
    public var id: String { value.rawValue }

    public init(value: ConnectionMetric, title: String, description: String) {
        self.value = value
        self.title = title
        self.description = description
    }
}

/// A field of a sample offered as a choice: its path, and for `fieldChoices`
/// a short preview of a value (`sub`; `dateChoices` has none).
public struct FieldChoice: Sendable, Hashable, Identifiable {
    public var value: String
    public var label: String
    public var sub: String?
    public var id: String { value }

    public init(value: String, label: String, sub: String? = nil) {
        self.value = value
        self.label = label
        self.sub = sub
    }
}

/// The preview's figures (`previewFacts`). `total`, `today` and the last
/// seven days are real (unscaled) numbers; `today` and a day of `last7` are
/// nil where the day has nothing. `dates` are the seven day keys, oldest
/// first; `firstDate` is the earliest day with anything, `""` for none.
public struct PreviewFacts: Sendable, Hashable {
    public var records: Int
    public var capped: Bool
    public var days: Int
    public var total: Double
    public var past: Int
    public var today: Double?
    public var last7: [Double?]
    public var dates: [String]
    public var firstDate: String

    public init(records: Int, capped: Bool = false, days: Int, total: Double, past: Int, today: Double?,
                last7: [Double?] = [], dates: [String] = [], firstDate: String = "") {
        self.records = records
        self.capped = capped
        self.days = days
        self.total = total
        self.past = past
        self.today = today
        self.last7 = last7
        self.dates = dates
        self.firstDate = firstDate
    }
}

/// The preview in words (`previewWords`); each `""` when it has nothing to
/// say. `empty`: nothing would be counted.
public struct PreviewWords: Sendable, Hashable {
    public var headline: String
    public var today: String
    public var past: String
    public var capped: String
    public var empty: Bool

    public init(headline: String = "", today: String = "", past: String = "", capped: String = "", empty: Bool = false) {
        self.headline = headline
        self.today = today
        self.past = past
        self.capped = capped
        self.empty = empty
    }
}

/// Whether a tracker that is not connected can start counting records from
/// its settings (`connectOffer`). `why` is the JS's word: `rating` and
/// `logged` (it cannot), `again` (every day it has was counted, so it can
/// connect again), `""` (nothing logged).
public struct ConnectOffer: Sendable, Hashable {
    public var can: Bool
    public var why: String

    public init(can: Bool, why: String) {
        self.can = can
        self.why = why
    }
}

/// A read-only row of a connected tracker's settings (`summaryRows`). `id`
/// is one of `source metric field filters date since past`.
public struct SummaryRow: Sendable, Hashable, Identifiable {
    public var id: String
    public var title: String
    public var value: String

    public init(id: String, title: String, value: String) {
        self.id = id
        self.title = title
        self.value = value
    }
}

/// A condition row's edit (`updateCondition`'s `patch`): nil leaves that
/// part as it is.
public struct ConditionPatch: Sendable, Hashable {
    public var path: String?
    public var op: String?
    public var equals: String?

    public init(path: String? = nil, op: String? = nil, equals: String? = nil) {
        self.path = path
        self.op = op
        self.equals = equals
    }
}

/// What choosing a source or a metric does to a tracker draft
/// (`withSource`, `withMetric`): the new connection, and the name and unit
/// to set, nil where the draft keeps its own.
public struct ConnectionDraftChange: Sendable, Hashable {
    public var connection: ConnectionDraft
    public var name: String?
    public var unit: String?

    public init(connection: ConnectionDraft, name: String? = nil, unit: String? = nil) {
        self.connection = connection
        self.name = name
        self.unit = unit
    }
}

public enum ConnectionForm {
    // MARK: Where it counts from

    /// KNOWN_SOURCES (connection.js's, re-exported).
    public static var knownSources: [KnownSource] { Connections.knownSources }

    /// One record per account: nothing to count day by day.
    static let singletons = ["app.bsky.actor.profile", "chat.bsky.actor.declaration", "app.bsky.notification.declaration"]

    /// isHiddenSource: not offered as a source, listed or typed: this app's
    /// own records (counting them is circular) and one-per-account records.
    public static func isHiddenSource(_ collection: String?) -> Bool {
        let c = JSText.trim(collection ?? "")
        return isOwn(c) || isSingleton(c)
    }

    /// hiddenWhy: why a collection cannot be a source, `""` when it can.
    public static func hiddenWhy(_ collection: String?) -> String {
        let c = JSText.trim(collection ?? "")
        if isOwn(c) { return "That's this app's own records, so it would count itself" }
        if isSingleton(c) { return "There's one of those per account, so there's nothing to count" }
        return ""
    }

    /// authorityOf: an NSID's authority as the app's domain,
    /// `xyz.statusphere.status` → `statusphere.xyz`; `""` for fewer than
    /// three parts.
    public static func authorityOf(_ nsid: String?) -> String {
        let parts = split(JSText.trim(nsid ?? ""))
        guard parts.count >= 3 else { return "" }
        return parts.dropLast().reversed().joined(separator: ".")
    }

    /// sourceOf: a collection in words. A known app by its name; any other
    /// by its NSID, one `record` and many `records`, "From <domain>".
    public static func sourceOf(_ collection: String?) -> ConnectionSource {
        let c = JSText.trim(collection ?? "")
        if let k = Connections.knownSource(c) {
            return ConnectionSource(collection: k.collection, name: k.name, one: k.one, many: k.many, about: k.about,
                                    dateField: k.dateField, known: true)
        }
        let domain = authorityOf(c)
        return ConnectionSource(collection: c, name: c, one: "record", many: "records", about: domain.isEmpty ? "" : "From \(domain)",
                                dateField: Connections.usualDateField(c), known: false)
    }

    /// recordsWords: the record in words, counted: "1 post", "1,200 posts".
    /// No source is an unknown one: "records".
    public static func recordsWords(_ n: Double, _ source: ConnectionSource? = nil, locale: Locale) -> String {
        let s = source ?? sourceOf("")
        return "\(JSFormat.formatNum(n, locale: locale)) \(n == 1 ? s.one : s.many)"
    }

    /// namePlaceholderFor: a name to suggest for a tracker that counts a
    /// source: a known app's own words ("Bluesky posts"), else the NSID's
    /// last part with a capital ("Status"), else "Posts".
    public static func namePlaceholderFor(_ connection: ConnectionDraft?) -> String {
        let c = JSText.trim(connection?.collection ?? "")
        guard Connections.looksLikeNsid(c) else { return "Posts" }
        let s = sourceOf(c)
        if s.known { return s.name }
        // An NSID's segments start with an ASCII letter, so the first code
        // unit's capital is ASCII too.
        guard let last = split(c).last, let first = last.unicodeScalars.first else { return "Posts" }
        return first.properties.uppercaseMapping + String(last.unicodeScalars.dropFirst())
    }

    /// sourceChoices: the repo's collections as the picker's choices, each
    /// once (trimmed), hidden ones and ones not written like an NSID left
    /// out. The known apps first, in KNOWN_SOURCES order, then the rest by
    /// NSID. A `query` keeps those whose name, NSID or line holds it, case
    /// folded.
    public static func sourceChoices(_ collections: [String]?, query: String = "") -> [SourceChoice] {
        var seen = JSStringMap<Bool>()
        var list: [SourceChoice] = []
        for c in collections ?? [] {
            let id = JSText.trim(c)
            guard !id.isEmpty, seen[id] == nil, !isHiddenSource(id), Connections.looksLikeNsid(id) else { continue }
            seen.set(id, true)
            let s = sourceOf(id)
            list.append(SourceChoice(value: id, title: s.name, description: s.about, known: s.known))
        }
        let known = Connections.knownSources
        func rank(_ x: SourceChoice) -> Int {
            x.known ? (known.firstIndex { JSText.utf8Equal($0.collection, x.value) } ?? -1) : known.count
        }
        list = list.stableSorted { a, b in
            let byRank = rank(a) - rank(b)
            return byRank != 0 ? byRank < 0 : jsLocaleCompare(a.value, b.value) < 0
        }
        let q = JSText.lowercased(JSText.trim(query))
        guard !q.isEmpty else { return list }
        return list.filter { x in
            [x.title, x.value, x.description].contains { JSText.includes(JSText.lowercased($0), q) }
        }
    }

    /// typedError: why a typed collection name cannot be used; `""` when it
    /// can, or when nothing is typed.
    public static func typedError(_ text: String?) -> String {
        let t = JSText.trim(text ?? "")
        if t.isEmpty { return "" }
        if !Connections.looksLikeNsid(t) { return "Write it like app.bsky.feed.post" }
        return hiddenWhy(t)
    }

    /// The line under "Where it counts from" (ConnectionFields.jsx).
    public static let connectionHonesty =
        "It reads your own public records and catches up each time you open the app, not in the background."

    /// autoUnitHint (ConnectionFields.jsx): the unit a count fills in, the
    /// source's plural (`records` for an app this one does not know); `""`
    /// for a metric other than `count`.
    public static func autoUnitHint(_ connection: ConnectionDraft?) -> String {
        isCount(connection?.metric) ? sourceOf(connection?.collection).many : ""
    }

    // MARK: What it counts

    /// METRICS, in the cards' order.
    public static let metrics: [ConnectionMetric] = [.count, .distinct, .sum]

    /// needsField: a metric reads a field (new ones and a total do).
    public static func needsField(_ metric: String?) -> Bool {
        guard let metric else { return false }
        return JSText.utf8Equal(metric, "distinct") || JSText.utf8Equal(metric, "sum")
    }

    /// What "new ones" and "a total" might read in a source this app knows.
    private static let examples: [String: (distinct: String, sum: String)] = [
        "app.bsky.feed.post": ("a new language", ""),
        "fm.teal.alpha.feed.play": ("a new artist", "the seconds played"),
        "app.bsky.graph.follow": ("", ""),
    ]

    private static func example(_ collection: String) -> (distinct: String, sum: String) {
        guard let match = examples.first(where: { JSText.utf8Equal($0.key, collection) }) else { return ("", "") }
        return match.value
    }

    /// metricOptions: the three ways to count, in words for one source.
    public static func metricOptions(_ source: ConnectionSource? = nil) -> [MetricOption] {
        let s = source ?? sourceOf("")
        let ex = example(s.collection)
        return [
            MetricOption(value: .count, title: "How many \(s.many)", description: "Each \(s.one) counts once, on its day."),
            MetricOption(value: .distinct, title: "How many new ones",
                         description: "A value counts the first time it shows up\(ex.distinct.isEmpty ? "" : ", like \(ex.distinct)")."),
            MetricOption(value: .sum, title: "A total",
                         description: "Adds up a number in each \(s.one)\(ex.sum.isEmpty ? "" : ", like \(ex.sum)")."),
        ]
    }

    /// metricTitle: the chosen card's own words ("How many posts", "How many
    /// new ones", "A total"). A metric this app does not know is a count.
    public static func metricTitle(_ connection: ConnectionDraft?) -> String {
        let m = connection?.metricChoice ?? .count
        let options = metricOptions(sourceOf(connection?.collection))
        return options.first { $0.value == m }?.title ?? options[0].title
    }

    /// isDateLike: does a sample's preview read as a date and a time
    /// (`/^\d{4}-\d{2}-\d{2}T\d{2}:\d{2}/`)?
    public static func isDateLike(_ preview: String?) -> Bool {
        let u = Array((preview ?? "").utf16)
        guard u.count >= 16 else { return false }
        let digits = [0, 1, 2, 3, 5, 6, 8, 9, 11, 12, 14, 15]
        return digits.allSatisfy { isDigit(u[$0]) } && u[4] == hyphen && u[7] == hyphen && u[10] == 0x54 && u[13] == 0x3A
    }

    /// fieldChoices: the fields a sample offers for what it counts. Lists
    /// and `$type` tags never; for a total, only numeric previews; for new
    /// ones, any value that is not a date or empty. `sub` is the preview,
    /// cut to 23 UTF-16 units and an ellipsis past 24. At most `max`.
    public static func fieldChoices(_ fields: [SamplePath]?, metric: String?, max: Int = 10) -> [FieldChoice] {
        var out: [FieldChoice] = []
        for f in fields ?? [] {
            if f.path.isEmpty || f.array || isTypeTag(f.path) { continue }
            let p = f.preview
            if let metric, JSText.utf8Equal(metric, "sum"), !isNumeric(p) { continue }
            if let metric, JSText.utf8Equal(metric, "distinct"), isDateLike(p) || p.isEmpty { continue }
            let sub = JSText.utf16Count(p) > 24 ? JSText.utf16Prefix(p, 23) + "\u{2026}" : p
            out.append(FieldChoice(value: f.path, label: f.path, sub: sub))
            if out.count >= max { break }
        }
        return out
    }

    /// dateChoices: the date fields a sample offers, `createdAt` first, then
    /// by path; at most `max`.
    public static func dateChoices(_ fields: [SamplePath]?, max: Int = 6) -> [FieldChoice] {
        let out = (fields ?? [])
            .filter { !$0.path.isEmpty && !$0.array && isDateLike($0.preview) }
            .map { FieldChoice(value: $0.path, label: $0.path) }
            .stableSorted { a, b in
                let aFirst = JSText.utf8Equal(a.value, "createdAt")
                let bFirst = JSText.utf8Equal(b.value, "createdAt")
                if aFirst || bFirst { return aFirst && !bFirst }
                return jsLocaleCompare(a.value, b.value) < 0
            }
        // `out.slice(0, max)`: a negative `max` counts back from the end.
        return Array(out.prefix(max < 0 ? Swift.max(out.count + max, 0) : max))
    }

    // MARK: The draft

    /// editableConnection: a connection as the form edits it. A metric is
    /// filled in (`count`), and the date field spelled out (the source's
    /// usual one); conditions get row ids, an operator and a value. With no
    /// connection: a count on `createdAt`.
    ///
    /// `newId` makes a row id (the JS's `rowId()`, `Date.now()` and a
    /// counter; only its uniqueness matters). It has no default: TrackerKit
    /// reads no random source of its own (00 §3.8, C-31), so the editor
    /// passes its `IDSource`'s, or a counter.
    public static func editableConnection(_ connection: ConnectionDraft?, newId: () -> String) -> ConnectionDraft {
        var c = connection ?? ConnectionDraft(metric: "count", dateField: "createdAt")
        if c.metric?.isEmpty ?? true { c.metric = "count" }
        if c.dateField?.isEmpty ?? true { c.dateField = Connections.usualDateField(c.collection) }
        c.filters = c.filters.map { f in
            ConditionRow(id: f.id.isEmpty ? newId() : f.id, path: f.path, op: f.op.isEmpty ? "eq" : f.op, equals: f.equals ?? "")
        }
        return c
    }

    /// chooseSource: where it counts from. Another collection starts over
    /// on what it reads (its field and conditions name another app's paths)
    /// and takes that source's date field, unless it was changed by hand.
    /// The same collection (after trimming) changes nothing.
    public static func chooseSource(_ connection: ConnectionDraft?, _ collection: String?,
                                    newId: () -> String) -> ConnectionDraft {
        var c = editableConnection(connection, newId: newId)
        let next = JSText.trim(collection ?? "")
        if JSText.utf8Equal(next, c.collection ?? "") { return c }
        let before = sourceOf(c.collection)
        let date = c.dateField ?? ""
        let dateField = date.isEmpty || JSText.utf8Equal(date, "createdAt") || JSText.utf8Equal(date, before.dateField)
            ? sourceOf(next).dateField : date
        c.collection = next
        c.dateField = dateField
        c.filters = []
        c.field = nil
        return c
    }

    /// chooseMetric: how it counts; a metric this app does not know is a
    /// count, and counting records reads no field.
    public static func chooseMetric(_ connection: ConnectionDraft?, _ metric: String?,
                                    newId: () -> String) -> ConnectionDraft {
        var c = editableConnection(connection, newId: newId)
        let m = metric.flatMap(ConnectionMetric.init(rawValue:)) ?? .count
        c.metric = m.rawValue
        if !needsField(m.rawValue) { c.field = nil }
        return c
    }

    /// addCondition: a blank condition row at the end.
    public static func addCondition(_ connection: ConnectionDraft?, newId: () -> String) -> ConnectionDraft {
        var c = editableConnection(connection, newId: newId)
        c.filters.append(ConditionRow(id: newId(), path: "", op: "eq", equals: ""))
        return c
    }

    /// updateCondition: the row with this id, edited.
    public static func updateCondition(_ connection: ConnectionDraft?, id: String, _ patch: ConditionPatch,
                                       newId: () -> String) -> ConnectionDraft {
        var c = editableConnection(connection, newId: newId)
        c.filters = c.filters.map { f in
            guard JSText.utf8Equal(f.id, id) else { return f }
            var row = f
            if let path = patch.path { row.path = path }
            if let op = patch.op { row.op = op }
            if let equals = patch.equals { row.equals = equals }
            return row
        }
        return c
    }

    /// removeCondition: the row with this id, gone.
    public static func removeCondition(_ connection: ConnectionDraft?, id: String, newId: () -> String) -> ConnectionDraft {
        var c = editableConnection(connection, newId: newId)
        c.filters.removeAll { JSText.utf8Equal($0.id, id) }
        return c
    }

    /// conditionError: a condition's problem in words, `""` when it is
    /// complete or still blank.
    public static func conditionError(_ f: ConditionRow?) -> String {
        let path = JSText.trim(f?.path ?? "")
        let hasValue = !(f?.equals?.isEmpty ?? true)
        if path.isEmpty, !hasValue { return "" }
        if path.isEmpty { return "Name the field this checks" }
        if opNeedsValue(f?.op ?? ""), !hasValue { return "Give it a value to match" }
        return ""
    }

    /// connectionBlocker: what stops the connection being saved, in words,
    /// `""` when nothing does: a source, written like an NSID, from another
    /// app; the field new ones and a total read; a condition half filled in.
    /// The create flow adds " to continue", so each reads before it.
    public static func connectionBlocker(_ connection: ConnectionDraft?) -> String {
        guard let connection else { return "" }
        let c = JSText.trim(connection.collection ?? "")
        if c.isEmpty { return "Pick where it counts from" }
        if !Connections.looksLikeNsid(c) { return "Name the records like app.bsky.feed.post" }
        if isHiddenSource(c) { return "Pick records from another app" }
        if needsField(connection.metric), JSText.trim(connection.field ?? "").isEmpty { return "Choose the field it reads" }
        if connection.filters.contains(where: { !conditionError($0).isEmpty }) { return "Finish or remove the condition" }
        return ""
    }

    /// readyConnection: the connection a valid draft stores
    /// (`cleanConnection`), nil while it is blocked.
    public static func readyConnection(_ connection: ConnectionDraft?) -> ConnectionConfig? {
        guard let connection, connectionBlocker(connection).isEmpty else { return nil }
        return Connections.cleanConnection(connection.config)
    }

    /// conditionWords: a condition in words, "embed.$type is
    /// app.bsky.embed.external", "reply is empty"; `""` with no path or an
    /// operator this app does not know.
    public static func conditionWords(_ f: ConditionRow?) -> String {
        let path = JSText.trim(f?.path ?? "")
        guard let f, let op = f.filterOp, !path.isEmpty else { return "" }
        return op.needsValue ? JSText.trim("\(path) \(op.label) \(f.equals ?? "")") : "\(path) \(op.label)"
    }

    /// refineMeta: the conditions disclosure's meta: "None", "1 condition",
    /// "2 conditions · indexedAt" (a date field other than the source's
    /// usual one shows).
    public static func refineMeta(_ connection: ConnectionDraft?, source: ConnectionSource? = nil) -> String {
        let n = (connection?.filters ?? []).count { !JSText.trim($0.path).isEmpty }
        let date = JSText.trim(connection?.dateField ?? "")
        var bits: [String] = n > 0 ? ["\(n) \(n == 1 ? "condition" : "conditions")"] : []
        let usualDate = (source ?? sourceOf(connection?.collection)).dateField
        let usual = usualDate.isEmpty ? "createdAt" : usualDate
        if !date.isEmpty, !JSText.utf8Equal(date, usual) { bits.append(date) }
        return bits.isEmpty ? "None" : bits.joined(separator: " \u{B7} ")
    }

    /// The unit a source fills in for a count: a known app's plural
    /// ("posts"), else nothing.
    static func autoUnit(_ connection: ConnectionDraft?) -> String {
        guard let connection, let collection = connection.collection, !collection.isEmpty else { return "" }
        let s = sourceOf(collection)
        return s.known && isCount(connection.metric) ? s.many : ""
    }

    /// followUnit: the unit once the connection changes from `before` to
    /// `after`: what the source fills in, unless one was typed (kept when it
    /// is neither blank nor what the last source filled in).
    public static func followUnit(_ unit: String?, before: ConnectionDraft?, after: ConnectionDraft?) -> String {
        let u = unit ?? ""
        if JSText.trim(u).isEmpty || JSText.utf8Equal(u, autoUnit(before)) { return autoUnit(after) }
        return u
    }

    /// withSource: a tracker draft after choosing a source: the connection,
    /// and a name and a unit for an app this one knows, unless they were
    /// typed (still blank, or still what the last source filled in). The
    /// draft's `name`, `config.unit` and `connection` go in; the answer's
    /// `name` and `unit` are nil where the draft keeps its own.
    public static func withSource(name: String?, unit: String?, connection: ConnectionDraft?, collection: String?,
                                  newId: () -> String) -> ConnectionDraftChange {
        let before = (connection?.collection).flatMap { $0.isEmpty ? nil : sourceOf($0) }
        let after = sourceOf(collection)
        let next = chooseSource(connection, collection, newId: newId)
        func autoName(_ s: ConnectionSource?) -> String { s?.known == true ? s?.name ?? "" : "" }
        let typed = name ?? ""
        var change = ConnectionDraftChange(connection: next)
        if JSText.trim(typed).isEmpty || JSText.utf8Equal(typed, autoName(before)) { change.name = autoName(after) }
        let followed = followUnit(unit, before: connection, after: next)
        if !JSText.utf8Equal(followed, unit ?? "") { change.unit = followed }
        return change
    }

    /// withMetric: a tracker draft after choosing a metric: a count's unit
    /// follows the source while it was the one filled in for it. The
    /// answer's `name` is always nil.
    public static func withMetric(unit: String?, connection: ConnectionDraft?, metric: String?,
                                  newId: () -> String) -> ConnectionDraftChange {
        let next = chooseMetric(connection, metric, newId: newId)
        var change = ConnectionDraftChange(connection: next)
        let followed = followUnit(unit, before: connection, after: next)
        if !JSText.utf8Equal(followed, unit ?? "") { change.unit = followed }
        return change
    }

    /// withSource over a whole draft (`{ ...d, connection, name?, config: {
    /// ...config, unit }? }`): the source chosen, and a known app's name and
    /// unit filled in unless they were typed.
    public static func withSource(_ d: TrackerDraft, _ collection: String?, newId: () -> String) -> TrackerDraft {
        applying(withSource(name: d.name, unit: d.config.unit, connection: d.connection, collection: collection, newId: newId), to: d)
    }

    /// withMetric over a whole draft: a count's unit follows the source
    /// while it was the one filled in for it.
    public static func withMetric(_ d: TrackerDraft, _ metric: String?, newId: () -> String) -> TrackerDraft {
        applying(withMetric(unit: d.config.unit, connection: d.connection, metric: metric, newId: newId), to: d)
    }

    /// A change applied to a draft: the connection, and the name and unit
    /// where it sets them.
    private static func applying(_ change: ConnectionDraftChange, to d: TrackerDraft) -> TrackerDraft {
        var out = d
        out.connection = change.connection
        if let name = change.name { out.name = name }
        if let unit = change.unit { out.config.unit = unit }
        return out
    }

    // MARK: The preview

    /// previewFacts: the preview's figures, nil without a preview. `res` is
    /// `previewConnection`'s answer (its entries scaled to `scale`).
    /// `connectedAt` is the stored connection's when it is connected (the
    /// past ends there), else the past ends today.
    public static func previewFacts(_ res: ConnectionPreview?, scale: Int = 0, connectedAt: String? = nil, now: Date,
                                    cal: JSCalendar) -> PreviewFacts? {
        guard let res else { return nil }
        var config = ConnectionConfig()
        if let connectedAt { config.raw["connectedAt"] = .string(connectedAt) }
        guard let sum = Connections.summarizePreview(res, config, scale: scale, now: now, cal: cal) else { return nil }
        var byDate = JSStringMap<Double>()
        for entry in res.entries { byDate.set(entry.date, fromStored(entry.value, scale: scale)) }
        let today = cal.dayKey(now)
        let dates = (0...6).reversed().map { cal.dayKey(cal.addingDays(-$0, to: now)) }
        let sorted = byDate.keys.filter { !$0.isEmpty }.sorted { $0.utf16.lexicographicallyPrecedes($1.utf16) }
        return PreviewFacts(records: res.records, capped: res.capped, days: sum.days, total: sum.total, past: sum.past,
                            today: byDate[today], last7: dates.map { byDate[$0] }, dates: dates, firstDate: sorted.first ?? "")
    }

    /// previewWords: the preview in words. `unit` is the tracker's unit.
    /// `connectedAt` says the past ends there rather than today, and
    /// `backfilledAt` that those days were already brought in. `changed`:
    /// the draft counts differently from the stored connection, so days
    /// brought in before hold the old count, and the past line says nothing.
    /// `counted`: it is being connected again and already holds days it
    /// counted, so the past line says nothing either.
    public static func previewWords(_ facts: PreviewFacts?, connection: ConnectionDraft?, unit: String = "", connectedAt: String? = nil,
                                    backfilledAt: String? = nil, changed: Bool = false, counted: Bool = false,
                                    cal: JSCalendar, locale: Locale) -> PreviewWords {
        var out = PreviewWords()
        guard let facts else { return out }
        let s = sourceOf(connection?.collection)
        let metric = connection?.metric.flatMap { $0.isEmpty ? nil : $0 } ?? "count"
        let filters = (connection?.filters ?? []).contains { !JSText.trim($0.path).isEmpty }
        let num = { (n: Double) in JSFormat.formatNum(n, locale: locale) }
        if facts.records == 0 {
            out.empty = true
            out.headline = "No \(s.many) in your account yet"
            out.today = "It starts counting with the next one."
            return out
        }
        if facts.days == 0 {
            out.empty = true
            out.headline = "None of your \(recordsWords(Double(facts.records), s, locale: locale)) count"
            out.today = filters ? "Check the conditions, or the field it reads."
                : needsField(metric) ? "Check the field it reads." : "Check the date field."
            return out
        }
        let dayWords = "\(num(Double(facts.days))) \(facts.days == 1 ? "day" : "days")"
        if JSText.utf8Equal(metric, "distinct") {
            out.headline = "\(num(facts.total)) different \(facts.total == 1 ? "value" : "values") over \(dayWords)"
        } else if JSText.utf8Equal(metric, "sum") {
            out.headline = "\(amount(facts.total, unit, locale: locale)) in all, over \(dayWords)"
        } else {
            out.headline = "\(recordsWords(facts.total, s, locale: locale)) on \(dayWords)"
        }
        if let today = facts.today {
            out.today = "Today: \(figureWords(today, connection: connection, unit: unit, locale: locale))."
        } else {
            out.today = "Today: none yet."
        }
        let connected = !(connectedAt ?? "").isEmpty
        let broughtIn = !(backfilledAt ?? "").isEmpty
        if facts.past != 0, !counted, !(connected && broughtIn && changed) {
            let dates = Dates(cal: cal, locale: locale)
            let before = connected ? "before it was connected on \(dates.shortDate(connectedAt))" : "before today"
            let one = facts.past == 1
            let which = facts.past == facts.days
                ? (facts.days == 1 ? "That day is" : "All of those days are")
                : "\(num(Double(facts.past))) of those days \(one ? "is" : "are")"
            out.past = connected && broughtIn
                ? "\(which) \(before). \(one ? "It was" : "They were") brought in on \(dates.shortDate(backfilledAt))."
                : "\(which) \(before), so \(one ? "it comes" : "they come") in only if you bring in past history."
        }
        if facts.capped {
            out.capped = "It read your latest \(recordsWords(Double(facts.records), s, locale: locale)). Older ones aren't counted."
        }
        return out
    }

    /// last7Label: the seven bars' text alternative, "Last 7 days: Mon 12: 2
    /// posts, Tue 13: none, ...". With a connection a figure is in its
    /// words, else a plain number. `dayName` names a day key (the key itself
    /// by default).
    public static func last7Label(_ facts: PreviewFacts?, dayName: (String) -> String = { $0 }, connection: ConnectionDraft? = nil,
                                  unit: String = "", locale: Locale) -> String {
        guard let facts else { return "" }
        func words(_ n: Double?) -> String {
            guard let n else { return "none" }
            return connection != nil ? figureWords(n, connection: connection, unit: unit, locale: locale) : JSFormat.formatNum(n, locale: locale)
        }
        let days = facts.dates.enumerated().map { i, d in
            "\(dayName(d)): \(words(i < facts.last7.count ? facts.last7[i] : nil))"
        }
        return "Last 7 days: \(days.joined(separator: ", "))"
    }

    // MARK: A tracker's settings

    /// connectOffer: can a tracker that is not connected start counting
    /// records from its settings? Not a rating (`rating`), and not one with
    /// days logged by hand (`logged`): both make a new tracker instead. One
    /// whose every day was counted from another app can connect again
    /// (`again`). `handCount` is how many of the `entryCount` days were
    /// logged by hand (all of them when not given).
    public static func connectOffer(_ tracker: TrackerRef?, entryCount: Int = 0, handCount: Int? = nil) -> ConnectOffer {
        let input = jsTruthyText(tracker?.value["inputMethod"]) ?? "value"
        if JSText.utf8Equal(input, "rating") { return ConnectOffer(can: false, why: "rating") }
        let n = entryCount
        if min(n, handCount ?? entryCount) > 0 { return ConnectOffer(can: false, why: "logged") }
        if n > 0 { return ConnectOffer(can: true, why: "again") }
        return ConnectOffer(can: true, why: "")
    }

    /// keptDays: the days a save leaves as they are: before the stored
    /// connection's day (a forward sync counts from there on), or before
    /// today for one being connected. An import counts them again; nothing
    /// else does, so while there are any the precision stays (`shapeScale`).
    public static func keptDays(_ entries: [EntryRef]?, connection: ConnectionDraft? = nil, now: Date, cal: JSCalendar) -> Int {
        let day = connectedDay(connection, cal: cal)
        let from = day.isEmpty ? cal.dayKey(now) : day
        return (entries ?? []).count { entry in
            guard let d = jsTruthyText(entry.value["date"]) else { return false }
            return d.utf16.lexicographicallyPrecedes(from.utf16)
        }
    }

    /// metricChanged: does the edited draft count another way (how many, new
    /// ones, a total) than the stored connection? False without a stored
    /// source or a draft.
    public static func metricChanged(_ stored: ConnectionDraft?, _ draft: ConnectionDraft?) -> Bool {
        guard let stored, !(stored.collection ?? "").isEmpty, let draft else { return false }
        return !JSText.utf8Equal(orCount(stored.metric), orCount(draft.metric))
    }

    /// shapeScale: the precision a save writes: a total's choice, else whole
    /// numbers, unless it keeps days it will not count again (`kept`), which
    /// are read at the stored precision, so that one stays.
    public static func shapeScale(_ metric: String?, chosen: Int, storedScale: Int = 0, kept: Int = 0) -> Int {
        if kept > 0 { return max(0, storedScale) }
        return JSText.utf8Equal(metric ?? "", "sum") ? max(0, chosen) : 0
    }

    /// sourceLocked: a connected tracker's source is fixed once it has
    /// counted days.
    public static func sourceLocked(_ entryCount: Int = 0) -> Bool {
        entryCount > 0
    }

    /// definitionChanged: does the draft count differently from the stored
    /// connection (source, metric, field, conditions, date)? Each is
    /// compared as `cleanConnection` writes it, so row ids, `connectedAt`
    /// and `backfilledAt` are not part of it.
    public static func definitionChanged(_ stored: ConnectionDraft?, _ draft: ConnectionDraft?) -> Bool {
        definition(stored) != definition(draft)
    }

    /// changesSource: is the draft a different source from the stored one
    /// (so it starts again from today)? Both need one.
    public static func changesSource(_ stored: ConnectionDraft?, _ draft: ConnectionDraft?) -> Bool {
        guard let a = stored?.collection, !a.isEmpty, let b = draft?.collection, !b.isEmpty else { return false }
        return !JSText.utf8Equal(JSText.trim(a), JSText.trim(b))
    }

    /// recountWords: what saving an edit to a connected tracker does, `""`
    /// when it changes nothing counted (or moves to another source): the
    /// days since it was connected are counted again, and days brought in
    /// before that keep the old count.
    public static func recountWords(_ stored: ConnectionDraft?, _ draft: ConnectionDraft?, cal: JSCalendar, locale: Locale) -> String {
        guard let stored, !(stored.collection ?? "").isEmpty, definitionChanged(stored, draft), !changesSource(stored, draft) else {
            return ""
        }
        let since = Dates(cal: cal, locale: locale).shortDate(stored.connectedAt)
        let head = since.isEmpty ? "Saving counts the days since it was connected again, the new way."
            : "Saving counts the days since \(since) again, the new way."
        guard !(stored.backfilledAt ?? "").isEmpty else { return head }
        return "\(head) The days brought in before that keep the old count unless you bring them in again."
    }

    /// checkinStopWords: "The Morning check-in stops asking for it." for the
    /// check-ins that ask for it; `""` for none. A name's own "check-in" (or
    /// "checkin", any case) is not said twice.
    public static func checkinStopWords(_ names: [String] = []) -> String {
        let list = names.map { stripCheckin(JSText.trim($0)) }.filter { !$0.isEmpty }
        guard let first = list.first, let last = list.last else { return "" }
        if list.count == 1 { return "The \(first) check-in stops asking for it." }
        let all = list.count == 2 ? "\(first) and \(last)" : "\(list.dropLast().joined(separator: ", ")) and \(last)"
        return "The \(all) check-ins stop asking for it."
    }

    /// summaryRows: the read-only rows of a connected tracker's settings
    /// (Counts, As, Reads, Only when, Day from, Since, The days before);
    /// none without a source.
    public static func summaryRows(_ connection: ConnectionDraft?, cal: JSCalendar, locale: Locale) -> [SummaryRow] {
        guard let connection, let collection = connection.collection, !collection.isEmpty else { return [] }
        let s = sourceOf(collection)
        let dates = Dates(cal: cal, locale: locale)
        var rows = [
            SummaryRow(id: "source", title: "Counts", value: s.name),
            SummaryRow(id: "metric", title: "As", value: metricTitle(connection)),
        ]
        let field = JSText.trim(connection.field ?? "")
        if needsField(connection.metric), !field.isEmpty { rows.append(SummaryRow(id: "field", title: "Reads", value: field)) }
        let conds = connection.filters.map(conditionWords).filter { !$0.isEmpty }
        if !conds.isEmpty { rows.append(SummaryRow(id: "filters", title: "Only when", value: conds.joined(separator: "; "))) }
        let date = connection.dateField.flatMap { $0.isEmpty ? nil : $0 } ?? "createdAt"
        if !JSText.utf8Equal(date, s.dateField) { rows.append(SummaryRow(id: "date", title: "Day from", value: date)) }
        let since = dates.shortDate(connection.connectedAt)
        rows.append(SummaryRow(id: "since", title: "Since", value: since.isEmpty ? "It was connected" : since))
        let past = (connection.backfilledAt ?? "").isEmpty ? "Not brought in" : "Brought in \(dates.shortDate(connection.backfilledAt))"
        rows.append(SummaryRow(id: "past", title: "The days before", value: past))
        return rows
    }

    /// connectedDay: the local day a stored connection started, `""` for
    /// none.
    public static func connectedDay(_ connection: ConnectionDraft?, cal: JSCalendar) -> String {
        Connections.localDateOf(connection?.connectedAt, cal: cal) ?? ""
    }

    // MARK: Private

    private static let hyphen: UInt16 = 0x2D

    private static func isDigit(_ u: UInt16) -> Bool {
        u >= 0x30 && u <= 0x39
    }

    /// `c === NS || c.startsWith(`${NS}.`)`.
    private static func isOwn(_ c: String) -> Bool {
        JSText.utf8Equal(c, trackerNS) || c.utf8.starts(with: (trackerNS + ".").utf8)
    }

    private static func isSingleton(_ c: String) -> Bool {
        singletons.contains { JSText.utf8Equal($0, c) }
    }

    /// `s.split('.')`, by the code unit: a dot an accent follows still cuts.
    private static func split(_ s: String) -> [String] {
        s.unicodeScalars.split(separator: ".", omittingEmptySubsequences: false).map { String(String.UnicodeScalarView($0)) }
    }

    /// `(metric || 'count') === 'count'`.
    private static func isCount(_ metric: String?) -> Bool {
        JSText.utf8Equal(orCount(metric), "count")
    }

    /// `metric || 'count'`.
    private static func orCount(_ metric: String?) -> String {
        guard let metric, !metric.isEmpty else { return "count" }
        return metric
    }

    /// FILTER_OPS' `needsValue` of an operator; one this app does not know
    /// needs a value. An empty one is `eq`.
    private static func opNeedsValue(_ op: String) -> Bool {
        ConnectionFilterOp(rawValue: op.isEmpty ? "eq" : op)?.needsValue ?? true
    }

    /// `/^-?\d+(\.\d+)?$/`.
    static func isNumeric(_ s: String) -> Bool {
        let u = Array(s.utf16)
        var i = 0
        if i < u.count, u[i] == hyphen { i += 1 }
        let whole = i
        while i < u.count, isDigit(u[i]) { i += 1 }
        guard i > whole else { return false }
        guard i < u.count else { return true }
        guard u[i] == 0x2E else { return false }
        i += 1
        let fraction = i
        while i < u.count, isDigit(u[i]) { i += 1 }
        return i > fraction && i == u.count
    }

    /// `/(^|\.)\$type$/`: the path is `$type` or ends in `.$type`.
    static func isTypeTag(_ path: String) -> Bool {
        let u = Array(path.utf16)
        let tag = Array("$type".utf16)
        guard u.count >= tag.count, u.suffix(tag.count).elementsEqual(tag) else { return false }
        return u.count == tag.count || u[u.count - tag.count - 1] == 0x2E
    }

    /// `s.replace(/\s*check-?in$/i, '')`: a "check-in" or "checkin" at the
    /// end, in any ASCII case, goes with the whitespace before it. The `i`
    /// of a regex without `u` folds ASCII letters only, so a look-alike
    /// (the Kelvin sign for `k`) is no match.
    static func stripCheckin(_ s: String) -> String {
        var u = Array(s.utf16)
        let tail: [UInt16]
        let plain = Array("checkin".utf16)
        let dashed = Array("check-in".utf16)
        func endsWith(_ suffix: [UInt16]) -> Bool {
            u.count >= suffix.count && zip(u.suffix(suffix.count), suffix).allSatisfy { lowerASCII($0) == $1 }
        }
        if endsWith(dashed) { tail = dashed } else if endsWith(plain) { tail = plain } else { return s }
        u.removeLast(tail.count)
        // `\s*` before it, all of the run: the leftmost match starts there.
        while let last = u.last, let scalar = Unicode.Scalar(UInt32(last)), JSText.isWhitespace(scalar) { u.removeLast() }
        return String(decoding: u, as: UTF16.self)
    }

    private static func lowerASCII(_ u: UInt16) -> UInt16 {
        u >= 0x41 && u <= 0x5A ? u + 0x20 : u
    }

    /// `${formatNum(n)}${unit ? ` ${unit}` : ''}`.
    private static func amount(_ n: Double, _ unit: String, locale: Locale) -> String {
        JSFormat.formatNum(n, locale: locale) + (unit.isEmpty ? "" : " \(unit)")
    }

    /// figureWords: one day's figure in words: records for a count ("2
    /// posts"), else the number and the tracker's unit ("245 seconds").
    private static func figureWords(_ n: Double, connection: ConnectionDraft?, unit: String, locale: Locale) -> String {
        isCount(connection?.metric) ? recordsWords(n, sourceOf(connection?.collection), locale: locale) : amount(n, unit, locale: locale)
    }

    /// `c?.collection ? JSON.stringify(cleanConnection(c)) : ''`: the
    /// written form, code unit for code unit (`cleanConnection` puts its
    /// keys in one order, so the text is the structure).
    private static func definition(_ c: ConnectionDraft?) -> Data? {
        guard let c, !(c.collection ?? "").isEmpty, let clean = Connections.cleanConnection(c.config) else { return nil }
        return try? TrackerJSON.encode(.object(clean.raw))
    }
}
