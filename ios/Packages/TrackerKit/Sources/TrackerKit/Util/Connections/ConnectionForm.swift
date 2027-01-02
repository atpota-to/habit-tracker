// Auto-tracking's form (docs/ios/port/05-utils-trackers.md §1.22, §2.22,
// §3.3; vectors §5.15; `src/utils/connectionForm.js`): what New tracker's
// "From another app" kind and a tracker's "From another app" settings share.
// The reads are the store's, the mapping is `Connections`; this holds the
// rules around the connection being edited:
//
// - where it can count from: the repo's collections as choices, the apps we
//   know in plain words, an NSID only for one we don't; this app's own
//   records and one-per-account records are never a source, listed or typed;
// - what it counts (records, new ones or a total) and over which field, with
//   the fields a sample of records offers;
// - conditions and the date field, their rows with an id while they are
//   edited (`Connections.cleanConnection` drops it on save);
// - what stops it being saved, in words;
// - the preview's figures and words;
// - in a tracker's settings: whether it can be connected there (or again),
//   when its source is fixed, what a save recounts and which days it keeps,
//   and the connected summary.
//
// A function that only reads a connection takes a stored one or a draft (any
// `ConnectionReading`) and reads it as the JS reads the object: a metric or
// an operator this build doesn't know keeps its text through an edit. Words
// that print a figure take the reader's `locale:`, and those that print a
// day `cal:` too (C-31). Every sentence is spec §7's copy, with ASCII
// apostrophes, as the JS writes them.

import Foundation

/// A condition as the form edits it: a stored one with a row id.
public struct ConditionRow: Sendable, Hashable, Identifiable {
    /// Only while editing; never stored.
    public var id: String
    public var path: String
    /// The operator's stored text, kept when this build doesn't know it.
    public var opRaw: String
    public var equals: String?
    /// The values beside it, any of which will do: kept as the first is edited.
    public var orEquals: [String]

    /// JS `f.op || 'eq'`; an unknown one reads as eq.
    public var op: ConnectionFilterOp {
        get { ConnectionFilterOp(rawValue: opRaw) ?? .eq }
        set { opRaw = newValue.rawValue }
    }

    public init(id: String, path: String = "", op: ConnectionFilterOp = .eq, equals: String? = "", orEquals: [String] = []) {
        self.id = id
        self.path = path
        self.opRaw = op.rawValue
        self.equals = equals
        self.orEquals = orEquals
    }
}

/// A connection as the form edits it (`editableConnection`).
public struct ConnectionDraft: Sendable, Hashable {
    public var collection: String?
    /// The metric's stored text, kept when this build doesn't know it.
    public var metricRaw: String
    public var field: String?
    public var dateField: String?
    public var filters: [ConditionRow]
    public var connectedAt: String?
    public var backfilledAt: String?

    /// JS `connection.metric || 'count'`; an unknown one reads as count.
    public var metric: ConnectionMetric {
        get { ConnectionMetric(rawValue: metricRaw) ?? .count }
        set { metricRaw = newValue.rawValue }
    }

    public init(collection: String? = nil, metric: ConnectionMetric = .count, field: String? = nil,
                dateField: String? = nil, filters: [ConditionRow] = [], connectedAt: String? = nil,
                backfilledAt: String? = nil) {
        self.collection = collection
        self.metricRaw = metric.rawValue
        self.field = field
        self.dateField = dateField
        self.filters = filters
        self.connectedAt = connectedAt
        self.backfilledAt = backfilledAt
    }

    /// The draft as a tracker draft holds it: the whole object, blanks and row
    /// ids included, never what is stored (`readyConnection`).
    public var config: ConnectionConfig { ConnectionConfig(raw: raw) }
}

/// A condition the words read: a stored one or a row.
public protocol ConditionReading: Sendable {
    var raw: JSONObject { get }
}

extension ConnectionFilter: ConditionReading {}

extension ConditionRow: ConditionReading {
    public var raw: JSONObject {
        var o: JSONObject = ["id": .string(id), "path": .string(path), "op": .string(opRaw)]
        if let equals { o["equals"] = .string(equals) }
        if !orEquals.isEmpty { o["orEquals"] = .array(orEquals.map(JSONValue.string)) }
        return o
    }
}

extension ConnectionDraft: ConnectionReading {
    public var raw: JSONObject {
        var o: JSONObject = ["metric": .string(metricRaw), "filters": .array(filters.map { .object($0.raw) })]
        for (key, value) in [("collection", collection), ("field", field), ("dateField", dateField),
                             ("connectedAt", connectedAt), ("backfilledAt", backfilledAt)] {
            if let value { o[key] = .string(value) }
        }
        return o
    }
}

/// What `withSource` and `withMetric` read and write of a tracker draft
/// (05 §3.3's `TrackerDraft`, with `connectionUnit` its `config.unit`).
public protocol ConnectableDraft {
    var name: String { get set }
    var connectionUnit: String? { get set }
    var connection: ConnectionConfig? { get set }
}

/// One of the picker's collections.
public struct SourceChoice: Sendable, Hashable, Identifiable {
    /// The NSID.
    public var value: String
    /// "Bluesky posts", or the NSID of an app we don't know.
    public var title: String
    /// "Each post you write", or "From statusphere.xyz".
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

/// One of the three ways to count, a radio card.
public struct MetricOption: Sendable, Hashable, Identifiable {
    public var value: ConnectionMetric
    public var title: String
    public var description: String
    public var id: ConnectionMetric { value }

    public init(value: ConnectionMetric, title: String, description: String) {
        self.value = value
        self.title = title
        self.description = description
    }
}

/// A field a sample of records offers.
public struct FieldChoice: Sendable, Hashable, Identifiable {
    /// The dot path, and what the choice is called.
    public var value: String
    public var label: String
    /// The sample's value, cut at 24 UTF-16 units; nil for a date field.
    public var sub: String?
    public var id: String { value }

    public init(value: String, label: String, sub: String? = nil) {
        self.value = value
        self.label = label
        self.sub = sub
    }
}

/// The preview's figures (`previewFacts`): real numbers, not scaled.
public struct PreviewFacts: Sendable, Hashable {
    /// Records read, and whether there were more than the reads took.
    public var records: Int
    public var capped: Bool
    /// Days that have a value, and their sum.
    public var days: Int
    public var total: Double
    /// Days only an import brings.
    public var past: Int
    /// nil when today has none.
    public var today: Double?
    /// The seven days ending today, nil for a day with none, and their keys.
    public var last7: [Double?]
    public var dates: [String]
    /// The first day counted, "" for none.
    public var firstDate: String

    public init(records: Int, capped: Bool = false, days: Int, total: Double, past: Int = 0, today: Double? = nil,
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

/// The preview in words (`previewWords`): each "" when it has nothing to say.
public struct PreviewWords: Sendable, Hashable {
    public var headline: String
    public var today: String
    public var past: String
    public var capped: String
    /// Nothing counts: there is no week to draw.
    public var empty: Bool

    public init(headline: String = "", today: String = "", past: String = "", capped: String = "", empty: Bool = false) {
        self.headline = headline
        self.today = today
        self.past = past
        self.capped = capped
        self.empty = empty
    }
}

/// `connectOffer`'s answer.
public struct ConnectOffer: Sendable, Hashable {
    public var can: Bool
    /// "rating", "logged", "again", or "".
    public var why: String

    public init(can: Bool, why: String) {
        self.can = can
        self.why = why
    }
}

/// A read-only row of a connected tracker's settings.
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

public enum ConnectionForm {
    // MARK: Where it counts from

    /// `KNOWN_SOURCES`, as the JS re-exports it.
    public static let knownSources = Connections.knownSources

    /// `CONNECTION_HONESTY` (`ConnectionFields.jsx`): the line under "Where it
    /// counts from".
    public static let honesty = "It reads your own public records and catches up each time you open the app, not in the background."

    /// One record per account: nothing to count day by day.
    private static let singletons = ["app.bsky.actor.profile", "chat.bsky.actor.declaration",
                                     "app.bsky.notification.declaration"]

    private static func isOwn(_ c: String) -> Bool {
        JSText.utf8Equal(c, trackerNS) || c.utf8.starts(with: "\(trackerNS).".utf8)
    }

    /// `isHiddenSource(collection)`: never offered, listed or typed: this
    /// app's own records (counting them is circular) and one-per-account ones.
    public static func isHiddenSource(_ collection: String?) -> Bool {
        !hiddenWhy(collection).isEmpty
    }

    /// `hiddenWhy(collection)`: why it can't be a source, "" when it can.
    public static func hiddenWhy(_ collection: String?) -> String {
        let c = JSText.trim(collection ?? "")
        if isOwn(c) { return "That's this app's own records, so it would count itself" }
        if singletons.contains(where: { JSText.utf8Equal($0, c) }) {
            return "There's one of those per account, so there's nothing to count"
        }
        return ""
    }

    /// `authorityOf(nsid)`: the app's domain, "xyz.statusphere.status" →
    /// "statusphere.xyz"; "" under three segments.
    public static func authorityOf(_ nsid: String?) -> String {
        let parts = segments(JSText.trim(nsid ?? ""))
        if parts.count < 3 { return "" }
        return parts.dropLast().reversed().joined(separator: ".")
    }

    /// `sourceOf(collection)`: a collection in words. An app we don't know is
    /// named by its NSID, "From statusphere.xyz", its records "records".
    public static func sourceOf(_ collection: String?) -> KnownSource {
        Connections.knownSource(collection) ?? unnamed(collection)
    }

    private static func unnamed(_ collection: String?) -> KnownSource {
        let c = JSText.trim(collection ?? "")
        let domain = authorityOf(c)
        return KnownSource(collection: c, name: c, one: "record", many: "records",
                           about: domain.isEmpty ? "" : "From \(domain)",
                           dateField: Connections.usualDateField(c), known: false)
    }

    /// The same for a whole connection, which may count records that name its
    /// owner (`Connections.isLinked`).
    public static func sourceOf(connection: JSONObject?) -> KnownSource {
        if let known = Connections.knownSource(of: connection) { return known }
        let collection = Connections.text(connection?["collection"])
        return Connections.isLinked(connection) ? unnamed(collection) : sourceOf(collection)
    }

    /// `recordsWords(n, source)`: "1 post", "1,200 posts"; "records" with no
    /// source.
    public static func recordsWords(_ n: Double, _ source: KnownSource?, locale: Locale) -> String {
        let s = source ?? sourceOf("")
        return "\(JSFormat.formatNum(n, locale: locale)) \(n == 1 ? s.one : s.many)"
    }

    /// `namePlaceholderFor(connection)`: a name to suggest, the app's own words
    /// ("Bluesky posts"), else the NSID's last part ("Status"), else "Posts".
    public static func namePlaceholderFor(_ connection: (any ConnectionReading)?) -> String {
        let c = JSText.trim(collection(connection))
        guard Connections.looksLikeNsid(c) else { return "Posts" }
        let s = sourceOf(c)
        if s.known { return s.name }
        let last = segments(c).last ?? ""          // ASCII, never empty (looksLikeNsid)
        return last.prefix(1).uppercased() + last.dropFirst()
    }

    /// `sourceChoices(collections, { query })`: the repo's collections as
    /// choices, the apps we know first (in `knownSources`' order), then the
    /// rest by NSID; duplicates, hidden ones and what isn't an NSID left out.
    /// `query` matches the name, the NSID or the line, whatever the case.
    public static func sourceChoices(_ collections: [String]?, query: String = "") -> [SourceChoice] {
        var seen: Set<String> = []
        var list: [SourceChoice] = []
        for c in collections ?? [] {
            let id = JSText.trim(c)
            guard Connections.looksLikeNsid(id), !isHiddenSource(id), seen.insert(id).inserted else { continue }
            let s = sourceOf(id)
            list.append(SourceChoice(value: id, title: s.name, description: s.about, known: s.known))
        }
        // A known app by its place, the rest after every one of them.
        func rank(_ x: SourceChoice) -> Int {
            knownSources.firstIndex { $0.collection == x.value } ?? knownSources.count
        }
        list = list.stableSorted { a, b in
            rank(a) != rank(b) ? rank(a) < rank(b) : jsLocaleCompare(a.value, b.value) < 0
        }
        let q = GoalText.jsLowerCase(JSText.trim(query))
        if q.isEmpty { return list }
        return list.filter { x in
            [x.title, x.value, x.description].contains { Connections.includes(GoalText.jsLowerCase($0), q) }
        }
    }

    /// `typedError(text)`: why a typed collection name can't be used, "" when
    /// it can or nothing is typed.
    public static func typedError(_ text: String?) -> String {
        let t = JSText.trim(text ?? "")
        if t.isEmpty { return "" }
        if !Connections.looksLikeNsid(t) { return "Write it like app.bsky.feed.post" }
        return hiddenWhy(t)
    }

    // MARK: What it counts

    /// `METRICS`, in the cards' order.
    public static let metrics: [ConnectionMetric] = [.count, .distinct, .sum]

    /// `needsField(metric)`: new ones and a total read a field.
    public static func needsField(_ metric: ConnectionMetric?) -> Bool {
        metric == .distinct || metric == .sum
    }

    /// `EXAMPLES`: what "new ones" and "a total" might read in a source we
    /// know; nothing for the rest. Both of teal.fm's collections read the
    /// same words (`PLAY_EXAMPLES`).
    private static let playExamples = (distinct: "a new artist", sum: "the seconds played")
    private static let examples: [String: (distinct: String, sum: String)] = [
        "app.bsky.feed.post": ("a new language", ""),
        "fm.teal.feed.play": playExamples,
        "fm.teal.alpha.feed.play": playExamples,
        "app.bsky.graph.follow": ("", ""),
    ]

    /// `metricOptions(source)`: the three ways to count, in one source's words.
    public static func metricOptions(_ source: KnownSource?) -> [MetricOption] {
        let s = source ?? sourceOf("")
        let example = examples[s.collection] ?? ("", "")
        func like(_ words: String) -> String { words.isEmpty ? "" : ", like \(words)" }
        return [
            MetricOption(value: .count, title: "How many \(s.many)",
                         description: "Each \(s.one) counts once, on its day."),
            MetricOption(value: .distinct, title: "How many new ones",
                         description: "A value counts the first time it shows up\(like(example.distinct))."),
            MetricOption(value: .sum, title: "A total",
                         description: "Adds up a number in each \(s.one)\(like(example.sum))."),
        ]
    }

    /// `metricTitle(connection)`: the chosen card's words, "How many posts",
    /// "How many new ones" or "A total"; a count for an unknown metric.
    public static func metricTitle(_ connection: (any ConnectionReading)?) -> String {
        let options = metricOptions(sourceOf(collection(connection)))
        let metric = ConnectionMetric(rawValue: metricText(connection))
        return (options.first { $0.value == metric } ?? options[0]).title
    }

    /// `isDateLike(preview)`: a sample's value reads as a date and a time
    /// (`/^\d{4}-\d{2}-\d{2}T\d{2}:\d{2}/`).
    public static func isDateLike(_ preview: String?) -> Bool {
        let b = Array((preview ?? "").utf8.prefix(16))
        return b.count == 16 && zip(b, "0000-00-00T00:00".utf8).allSatisfy { byte, shape in
            shape == UInt8(ascii: "0") ? isDigit(byte) : byte == shape
        }
    }

    /// `/^-?\d+(\.\d+)?$/`.
    private static func isNumeric(_ s: String) -> Bool {
        let body = s.utf8.first == UInt8(ascii: "-") ? s.utf8.dropFirst() : s.utf8[...]
        let parts = body.split(separator: UInt8(ascii: "."), omittingEmptySubsequences: false)
        return parts.count <= 2 && parts.allSatisfy { !$0.isEmpty && $0.allSatisfy(isDigit) }
    }

    private static func isDigit(_ b: UInt8) -> Bool { (0x30...0x39).contains(b) }

    /// `fieldChoices(fields, metric, max)`: the fields a sample offers for
    /// what it counts. A total reads the numeric ones; new ones any value that
    /// isn't blank or a date; neither a list nor a type tag.
    public static func fieldChoices(_ fields: [SamplePath]?, _ metric: ConnectionMetric?, max: Int = 10) -> [FieldChoice] {
        var out: [FieldChoice] = []
        for f in fields ?? [] {
            if f.path.isEmpty || f.array || isTypeTag(f.path) { continue }
            let p = f.preview
            if metric == .sum && !isNumeric(p) { continue }
            if metric == .distinct && (isDateLike(p) || p.isEmpty) { continue }
            let sub = JSText.utf16Count(p) > 24 ? JSText.utf16Prefix(p, 23) + "…" : p
            out.append(FieldChoice(value: f.path, label: f.path, sub: sub))
            if out.count >= max { break }
        }
        return out
    }

    /// `/(^|\.)\$type$/`.
    private static func isTypeTag(_ path: String) -> Bool {
        JSText.utf8Equal(path, "$type") || path.utf8.suffix(6).elementsEqual(".$type".utf8)
    }

    /// `dateChoices(fields, max)`: the date fields a sample offers, `createdAt`
    /// first, then by path.
    public static func dateChoices(_ fields: [SamplePath]?, max: Int = 6) -> [FieldChoice] {
        let dates = (fields ?? []).filter { !$0.path.isEmpty && !$0.array && isDateLike($0.preview) }
            .map { FieldChoice(value: $0.path, label: $0.path) }
            .stableSorted { a, b in
                let (first, second) = (a.value == "createdAt", b.value == "createdAt")
                return first || second ? first && !second : jsLocaleCompare(a.value, b.value) < 0
            }
        return Array(dates.prefix(Swift.max(0, max)))
    }

    // MARK: The draft

    private static func rowId() -> String { "c" + UUID().uuidString }

    /// `editableConnection(connection)`: a stored connection as the form edits
    /// it, or a fresh count dated by `createdAt`: its conditions get row ids
    /// (one that has its own keeps it), its date field is spelled out, and its
    /// field is the path it reads (a play's old `artistName` is
    /// `artists.artistName`: `Connections.fieldPath`).
    public static func editableConnection(_ connection: (any ConnectionReading)?) -> ConnectionDraft {
        guard let c = connection?.raw else { return ConnectionDraft(dateField: "createdAt") }
        func string(_ key: String) -> String? { Connections.present(c[key]).map(jsString) }
        var out = ConnectionDraft(collection: string("collection"), field: string("field"),
                                  dateField: string("dateField"), connectedAt: string("connectedAt"),
                                  backfilledAt: string("backfilledAt"))
        out.metricRaw = Connections.metricText(c)
        if (out.dateField ?? "").isEmpty { out.dateField = Connections.usualDateField(out.collection) }
        if let field = out.field, !field.isEmpty { out.field = Connections.fieldPath(out.collection, field) }
        out.filters = (c["filters"]?.arrayValue ?? []).compactMap(\.objectValue).map { f in
            let id = Connections.text(f["id"])
            var row = ConditionRow(id: id.isEmpty ? rowId() : id, path: Connections.text(f["path"]),
                                   equals: Connections.present(f["equals"]).map(jsString) ?? "",
                                   orEquals: Array(Connections.values(of: f).dropFirst()))
            row.opRaw = Connections.opText(f)
            return row
        }
        return out
    }

    /// `chooseSource(connection, collection)`: another collection starts over
    /// on what it reads (a field and conditions are another app's paths) and
    /// takes its own date field, unless that was changed by hand. The same one
    /// changes nothing.
    public static func chooseSource(_ connection: (any ConnectionReading)?, _ collection: String?) -> ConnectionDraft {
        var c = editableConnection(connection)
        let next = JSText.trim(collection ?? "")
        if JSText.utf8Equal(next, c.collection ?? "") { return c }
        let date = c.dateField ?? ""
        if date.isEmpty || date == "createdAt" || JSText.utf8Equal(date, sourceOf(c.collection).dateField) {
            c.dateField = sourceOf(next).dateField
        }
        c.collection = next
        c.filters = []
        c.field = nil
        return c
    }

    /// `chooseMetric(connection, metric)`: how it counts; counting records
    /// reads no field. nil (a metric this build doesn't know) is a count.
    public static func chooseMetric(_ connection: (any ConnectionReading)?, _ metric: ConnectionMetric?) -> ConnectionDraft {
        var c = editableConnection(connection)
        c.metric = metric ?? .count
        if !needsField(metric) { c.field = nil }
        return c
    }

    /// `addCondition(connection)`: a blank condition at the end.
    public static func addCondition(_ connection: (any ConnectionReading)?) -> ConnectionDraft {
        var c = editableConnection(connection)
        c.filters.append(ConditionRow(id: rowId()))
        return c
    }

    /// `updateCondition(connection, id, patch)`: the row with that id, each
    /// value given replaced.
    public static func updateCondition(_ connection: (any ConnectionReading)?, id: String, path: String? = nil,
                                       op: ConnectionFilterOp? = nil, equals: String? = nil) -> ConnectionDraft {
        var c = editableConnection(connection)
        for i in c.filters.indices where JSText.utf8Equal(c.filters[i].id, id) {
            if let path { c.filters[i].path = path }
            if let op { c.filters[i].op = op }
            if let equals { c.filters[i].equals = equals }
        }
        return c
    }

    /// `removeCondition(connection, id)`.
    public static func removeCondition(_ connection: (any ConnectionReading)?, id: String) -> ConnectionDraft {
        var c = editableConnection(connection)
        c.filters.removeAll { JSText.utf8Equal($0.id, id) }
        return c
    }

    /// `conditionError(f)`: a condition's problem in words, "" when it is
    /// complete or still blank.
    public static func conditionError(_ f: (any ConditionReading)?) -> String {
        conditionError(raw: f?.raw ?? [:])
    }

    private static func conditionError(raw f: JSONObject) -> String {
        let blank = JSText.trim(Connections.text(f["path"])).isEmpty
        let equals = Connections.present(f["equals"])
        let hasValue = equals != nil && equals != .string("")
        if blank { return hasValue ? "Name the field this checks" : "" }
        return Connections.opNeedsValue(Connections.opText(f)) && !hasValue ? "Give it a value to match" : ""
    }

    /// `connectionBlocker(connection)`: what stops it being saved, "" when
    /// nothing does: a source, named like an NSID, from another app; the field
    /// new ones and a total read; a condition half filled in, which a save
    /// would drop without a word. New tracker adds " to continue" to it.
    public static func connectionBlocker(_ connection: (any ConnectionReading)?) -> String {
        guard let connection else { return "" }
        let c = JSText.trim(collection(connection))
        if c.isEmpty { return "Pick where it counts from" }
        if !Connections.looksLikeNsid(c) { return "Name the records like app.bsky.feed.post" }
        if isHiddenSource(c) { return "Pick records from another app" }
        let raw = connection.raw
        if needsField(ConnectionMetric(rawValue: metricText(connection))),
           JSText.trim(Connections.text(raw["field"])).isEmpty { return "Choose the field it reads" }
        if conditions(connection).contains(where: { !conditionError(raw: $0).isEmpty }) {
            return "Finish or remove the condition"
        }
        return ""
    }

    /// `readyConnection(connection)`: what a valid draft stores
    /// (`Connections.cleanConnection`), nil while it is blocked.
    public static func readyConnection(_ connection: (any ConnectionReading)?) -> ConnectionConfig? {
        connectionBlocker(connection).isEmpty ? Connections.cleanConnection(connection) : nil
    }

    /// `conditionWords(f)`: "embed.$type is app.bsky.embed.external", "reply
    /// is empty"; "" with no field, or for an operator this build doesn't know.
    public static func conditionWords(_ f: (any ConditionReading)?) -> String {
        conditionWords(raw: f?.raw ?? [:])
    }

    private static func conditionWords(raw f: JSONObject) -> String {
        let path = JSText.trim(Connections.text(f["path"]))
        guard let op = ConnectionFilterOp(rawValue: Connections.opText(f)), !path.isEmpty else { return "" }
        if !op.needsValue { return "\(path) \(op.label)" }
        return JSText.trim("\(path) \(op.label) \(Connections.values(of: f).joined(separator: " or "))")
    }

    /// `moreValuesWords(f)`: what else a condition takes, under its value, since
    /// the form edits the first alone: "Or nl." "" when there is no other.
    public static func moreValuesWords(_ f: (any ConditionReading)?) -> String {
        guard let f = f?.raw, Connections.opNeedsValue(Connections.opText(f)) else { return "" }
        let more = Connections.values(of: f).dropFirst()
        return more.isEmpty ? "" : "Or \(more.joined(separator: " or "))."
    }

    /// `refineMeta(connection, source)`: the disclosure's meta, "None", "1
    /// condition", "2 conditions · indexedAt" (a date field that isn't the
    /// source's own).
    public static func refineMeta(_ connection: (any ConnectionReading)?, _ source: KnownSource? = nil) -> String {
        let n = conditions(connection).count { !JSText.trim(Connections.text($0["path"])).isEmpty }
        var bits: [String] = n > 0 ? ["\(n) \(n == 1 ? "condition" : "conditions")"] : []
        let date = JSText.trim(Connections.text(connection?.raw["dateField"]))
        let own = (source ?? sourceOf(collection(connection))).dateField
        if !date.isEmpty, !JSText.utf8Equal(date, own.isEmpty ? "createdAt" : own) { bits.append(date) }
        return bits.isEmpty ? "None" : bits.joined(separator: " · ")
    }

    /// `autoUnitHint(connection)` (`ConnectionFields.jsx`): the unit's
    /// placeholder for a count, "posts" or "records"; "" for new ones and a
    /// total.
    public static func autoUnitHint(_ connection: (any ConnectionReading)?) -> String {
        metricText(connection) == "count" ? sourceOf(collection(connection)).many : ""
    }

    /// `autoUnit(connection)`: the unit a source fills in for a count, a known
    /// app's plural, else "".
    private static func autoUnit(_ connection: (any ConnectionReading)?) -> String {
        let s = sourceOf(collection(connection))
        return s.known && metricText(connection) == "count" ? s.many : ""
    }

    /// `followUnit(unit, before, after)`: the unit once the connection changes:
    /// what the new one fills in, unless one was typed (neither blank nor what
    /// the old one filled in).
    public static func followUnit(_ unit: String?, before: (any ConnectionReading)?,
                                  after: (any ConnectionReading)?) -> String {
        let u = unit ?? ""
        return JSText.trim(u).isEmpty || JSText.utf8Equal(u, autoUnit(before)) ? autoUnit(after) : u
    }

    /// `withSource(draft, collection)`: a tracker draft after choosing a
    /// source, with the name and the unit an app we know fills in, unless they
    /// were typed.
    public static func withSource<Draft: ConnectableDraft>(_ draft: Draft, _ collection: String?) -> Draft {
        func autoName(_ s: KnownSource) -> String { s.known ? s.name : "" }
        var out = connecting(draft, chooseSource(draft.connection, collection))
        if JSText.trim(draft.name).isEmpty
            || JSText.utf8Equal(draft.name, autoName(sourceOf(Self.collection(draft.connection)))) {
            out.name = autoName(sourceOf(collection))
        }
        return out
    }

    /// `withMetric(draft, metric)`: a tracker draft after choosing how it
    /// counts; the unit follows while the source filled it in.
    public static func withMetric<Draft: ConnectableDraft>(_ draft: Draft, _ metric: ConnectionMetric?) -> Draft {
        connecting(draft, chooseMetric(draft.connection, metric))
    }

    /// The draft on `connection`, its unit followed (written only when it
    /// changes, so an absent one stays absent).
    private static func connecting<Draft: ConnectableDraft>(_ draft: Draft, _ connection: ConnectionDraft) -> Draft {
        var out = draft
        let unit = followUnit(draft.connectionUnit, before: draft.connection, after: connection)
        out.connection = connection.config
        if !JSText.utf8Equal(unit, draft.connectionUnit ?? "") { out.connectionUnit = unit }
        return out
    }

    // MARK: The preview

    /// `previewFacts(res, { scale, connectedAt, now })`: the preview's figures;
    /// nil without a result. `scale` is what its entries are scaled to;
    /// `connectedAt` the stored connection's, where the past ends, else it
    /// ends today.
    public static func previewFacts(_ res: ConnectionPreview?, scale: Int = 0, connectedAt: String? = nil, now: Date,
                                    cal: JSCalendar) -> PreviewFacts? {
        guard let sum = Connections.summarizePreview(res, ConnectionDraft(connectedAt: connectedAt), scale: scale,
                                                     now: now, cal: cal) else { return nil }
        let byDate = Dictionary(sum.entries.map { ($0.date, fromStored($0.value, scale: scale)) }) { $1 }
        let days = dates(cal, neutral)
        let last = (0 ... 6).map { days.plusDays($0 - 6, from: now) }
        return PreviewFacts(records: sum.records, capped: sum.capped, days: sum.days, total: sum.total, past: sum.past,
                            today: byDate[cal.dayKey(now)], last7: last.map { byDate[$0] }, dates: last,
                            firstDate: byDate.keys.filter { !$0.isEmpty }.min() ?? "")
    }

    /// `amount(n, unit)`: "1,234.5 seconds".
    private static func amount(_ n: Double, _ unit: String, _ locale: Locale) -> String {
        JSFormat.formatNum(n, locale: locale) + (unit.isEmpty ? "" : " \(unit)")
    }

    /// `figureWords(n, { connection, unit })`: one day's figure, "2 posts" for
    /// a count whatever the unit, "3 artists" or "245 seconds" otherwise.
    private static func figureWords(_ n: Double, _ connection: (any ConnectionReading)?, _ unit: String,
                                    _ locale: Locale) -> String {
        metricText(connection) == "count" ? recordsWords(n, sourceOf(collection(connection)), locale: locale)
            : amount(n, unit, locale)
    }

    /// `previewWords(facts, { … })`: the preview in words.
    ///
    /// `unit` is the tracker's. `connectedAt` says the past ends there rather
    /// than today, `backfilledAt` that those days were already brought in.
    /// `changed`: the draft counts differently from the stored connection, so
    /// days brought in before still hold the old count and the past line says
    /// nothing (it would claim they came in the new way). `counted`: it is
    /// being connected again and holds days it counted, so the past line says
    /// nothing either.
    public static func previewWords(_ facts: PreviewFacts?, connection: (any ConnectionReading)?, unit: String = "",
                                    connectedAt: String? = nil, backfilledAt: String? = nil, changed: Bool = false,
                                    counted: Bool = false, cal: JSCalendar, locale: Locale) -> PreviewWords {
        var out = PreviewWords()
        guard let facts else { return out }
        let s = sourceOf(collection(connection))
        let metric = metricText(connection)
        func num(_ n: Double) -> String { JSFormat.formatNum(n, locale: locale) }
        func records(_ n: Double) -> String { recordsWords(n, s, locale: locale) }
        if facts.records == 0 {
            out.empty = true
            out.headline = "No \(s.many) in your account yet"
            out.today = "It starts counting with the next one."
            return out
        }
        if facts.days == 0 {
            let filtered = conditions(connection).contains { !JSText.trim(Connections.text($0["path"])).isEmpty }
            out.empty = true
            out.headline = "None of your \(records(Double(facts.records))) count"
            out.today = filtered ? "Check the conditions, or the field it reads."
                : needsField(ConnectionMetric(rawValue: metric)) ? "Check the field it reads." : "Check the date field."
            return out
        }
        let dayWords = "\(num(Double(facts.days))) \(facts.days == 1 ? "day" : "days")"
        switch metric {
        case "distinct":
            out.headline = "\(num(facts.total)) different \(facts.total == 1 ? "value" : "values") over \(dayWords)"
        case "sum":
            out.headline = "\(amount(facts.total, unit, locale)) in all, over \(dayWords)"
        default:
            out.headline = "\(records(facts.total)) on \(dayWords)"
        }
        out.today = facts.today.map { "Today: \(figureWords($0, connection, unit, locale))." } ?? "Today: none yet."
        let connected = connectedAt ?? "", backfilled = backfilledAt ?? ""
        let broughtIn = !connected.isEmpty && !backfilled.isEmpty
        if facts.past != 0, !counted, !(broughtIn && changed) {
            let days = dates(cal, locale)
            let before = connected.isEmpty ? "before today" : "before it was connected on \(days.shortDate(connected))"
            let one = facts.past == 1
            let which = facts.past == facts.days ? (facts.days == 1 ? "That day is" : "All of those days are")
                : "\(num(Double(facts.past))) of those days \(one ? "is" : "are")"
            out.past = broughtIn
                ? "\(which) \(before). \(one ? "It was" : "They were") brought in on \(days.shortDate(backfilled))."
                : "\(which) \(before), so \(one ? "it comes" : "they come") in only if you bring in past history."
        }
        if facts.capped { out.capped = "It read your latest \(records(Double(facts.records))). Older ones aren't counted." }
        return out
    }

    /// `last7Label(facts, { dayName, connection, unit })`: the seven bars in
    /// words, "Last 7 days: Mon 12: 2 posts, Tue 13: none"; "" without facts.
    /// `dayName` names a day's key; with no connection a figure is a plain
    /// number.
    public static func last7Label(_ facts: PreviewFacts?, dayName: (String) -> String = { $0 },
                                  connection: (any ConnectionReading)? = nil, unit: String = "",
                                  locale: Locale) -> String {
        guard let facts else { return "" }
        let days = facts.dates.enumerated().map { i, date in
            let figure = (facts.last7.indices.contains(i) ? facts.last7[i] : nil).map { n in
                connection == nil ? JSFormat.formatNum(n, locale: locale) : figureWords(n, connection, unit, locale)
            }
            return "\(dayName(date)): \(figure ?? "none")"
        }
        return "Last 7 days: \(days.joined(separator: ", "))"
    }

    // MARK: A tracker's settings

    /// `connectOffer(tracker, entryCount, handCount)`: can a tracker that
    /// isn't connected start counting records from its settings? A rating can't
    /// ("rating"), nor can one with days logged by hand ("logged"): it would
    /// mix what it logged with what it counts. One whose every day was counted
    /// from another app can be connected again ("again"). `handCount` is how
    /// many of the `entryCount` days were logged by hand, all of them when nil.
    public static func connectOffer(_ t: TrackerRef?, _ entryCount: Int = 0, handCount: Int? = nil) -> ConnectOffer {
        if t?.value["inputMethod"] == .string("rating") { return ConnectOffer(can: false, why: "rating") }
        if min(entryCount, handCount ?? entryCount) > 0 { return ConnectOffer(can: false, why: "logged") }
        return ConnectOffer(can: true, why: entryCount > 0 ? "again" : "")
    }

    /// `keptDays(entries, connection, now)`: the days a save leaves as they
    /// are: before the stored connection's day (a forward sync counts from
    /// there), or before today for one being connected. While there are any,
    /// the precision stays (`shapeScale`).
    public static func keptDays(_ entries: [EntryRef]?, _ connection: (any ConnectionReading)? = nil, now: Date,
                                cal: JSCalendar) -> Int {
        let connected = connectedDay(connection, cal: cal)
        let from = connected.isEmpty ? cal.dayKey(now) : connected
        return (entries ?? []).count { entry in
            let day = Connections.text(entry.value["date"])
            return !day.isEmpty && day.utf16.lexicographicallyPrecedes(from.utf16)
        }
    }

    /// `metricChanged(stored, draft)`: the draft counts another way (how many,
    /// new ones, a total).
    public static func metricChanged(_ stored: (any ConnectionReading)?, _ draft: (any ConnectionReading)?) -> Bool {
        guard !collection(stored).isEmpty, draft != nil else { return false }
        return !JSText.utf8Equal(metricText(stored), metricText(draft))
    }

    /// `shapeScale(metric, chosen, { storedScale, kept })`: the precision a
    /// save writes: a total's choice, else whole numbers, unless it keeps days
    /// it won't count again, which are read at the stored one.
    public static func shapeScale(_ metric: ConnectionMetric?, _ chosen: Int, storedScale: Int = 0, kept: Int = 0) -> Int {
        if kept > 0 { return max(0, storedScale) }
        return metric == .sum ? max(0, chosen) : 0
    }

    /// `sourceLocked(entryCount)`: a connected tracker's source is fixed once
    /// it has counted days: another would put two kinds of record under one
    /// name and one unit.
    public static func sourceLocked(_ entryCount: Int = 0) -> Bool { entryCount > 0 }

    /// `definition(c)`: a connection by what it counts, not when it started or
    /// was brought in.
    private static func definition(_ c: (any ConnectionReading)?) -> String {
        Connections.cleanConnection(c).map { OrderedJSON($0.json).stringify() } ?? ""
    }

    /// `definitionChanged(stored, draft)`: the draft counts differently
    /// (source, metric, field, conditions or date).
    public static func definitionChanged(_ stored: (any ConnectionReading)?, _ draft: (any ConnectionReading)?) -> Bool {
        !JSText.utf8Equal(definition(stored), definition(draft))
    }

    /// `changesSource(stored, draft)`: the draft is another source, so it
    /// starts again from today.
    public static func changesSource(_ stored: (any ConnectionReading)?, _ draft: (any ConnectionReading)?) -> Bool {
        let (a, b) = (collection(stored), collection(draft))
        return !a.isEmpty && !b.isEmpty && !JSText.utf8Equal(JSText.trim(a), JSText.trim(b))
    }

    /// `recountWords(stored, draft)`: what saving an edit does to the days it
    /// counted, "" when nothing: the days since it was connected are counted
    /// again; days brought in before keep the old count.
    public static func recountWords(_ stored: (any ConnectionReading)?, _ draft: (any ConnectionReading)?,
                                    cal: JSCalendar, locale: Locale) -> String {
        guard let stored, !collection(stored).isEmpty, definitionChanged(stored, draft),
              !changesSource(stored, draft) else { return "" }
        let since = dates(cal, locale).shortDate(Connections.text(stored.raw["connectedAt"]))
        let head = since.isEmpty ? "Saving counts the days since it was connected again, the new way."
            : "Saving counts the days since \(since) again, the new way."
        return jsTruthy(stored.raw["backfilledAt"])
            ? "\(head) The days brought in before that keep the old count unless you bring them in again." : head
    }

    /// `checkinStopWords(names)`: "The Morning check-in stops asking for it."
    /// for the check-ins that ask for it, "" for none. A name that already ends
    /// in "check-in" isn't said twice.
    public static func checkinStopWords(_ names: [String]?) -> String {
        let list = (names ?? []).map { withoutCheckin(JSText.trim($0)) }.filter { !$0.isEmpty }
        guard let last = list.last else { return "" }
        if list.count == 1 { return "The \(last) check-in stops asking for it." }
        return "The \(list.dropLast().joined(separator: ", ")) and \(last) check-ins stop asking for it."
    }

    /// `name.replace(/\s*check-?in$/i, '')`; `TrackerPage.askedIn` names
    /// check-ins so too.
    static func withoutCheckin(_ name: String) -> String {
        let scalars = Array(name.unicodeScalars)
        for word in ["check-in", "checkin"] {
            let tail = scalars.suffix(word.count)
            guard tail.count == word.count, zip(tail, word.unicodeScalars).allSatisfy({ scalar, letter in
                scalar == letter || (0x41...0x5A).contains(scalar.value) && scalar.value + 0x20 == letter.value
            }) else { continue }
            return JSText.trimEnd(String(String.UnicodeScalarView(scalars.dropLast(word.count))))
        }
        return name
    }

    /// `summaryRows(connection, { pastFrom })`: the read-only rows of a
    /// connected tracker's settings: Counts, As, Reads, Only in (the
    /// publications picked, which the web names), Only when, Day from (a
    /// date field that isn't the source's own), Since and The days before.
    /// `pastFrom` is `pastFrom(connection, entries)`.
    public static func summaryRows(_ connection: (any ConnectionReading)?, pastFrom: String = "", cal: JSCalendar,
                                   locale: Locale) -> [SummaryRow] {
        guard let c = connection?.raw, !collection(connection).isEmpty else { return [] }
        let s = sourceOf(connection: c), isLinked = Connections.isLinked(c)
        let days = dates(cal, locale)
        var rows = [SummaryRow(id: "source", title: "Counts", value: s.name)]
        if !isLinked { rows.append(SummaryRow(id: "metric", title: "As", value: metricTitle(connection))) }
        // The path it reads, which for a play's old `artistName` is not the stored one.
        let field = Connections.fieldPath(collection(connection), JSText.trim(Connections.text(c["field"])))
        if !isLinked, needsField(ConnectionMetric(rawValue: metricText(connection))), !field.isEmpty {
            rows.append(SummaryRow(id: "field", title: "Reads", value: field))
        }
        if let picked = Publications.picked(c) {
            rows.append(SummaryRow(id: "publications", title: "Only in", value: Publications.words(picked)))
        }
        let conditions = Publications.otherConditions(c).map { conditionWords(raw: $0) }.filter { !$0.isEmpty }
        if !conditions.isEmpty {
            rows.append(SummaryRow(id: "filters", title: "Only when", value: conditions.joined(separator: "; ")))
        }
        let date = jsTruthy(c["dateField"]) ? jsString(c["dateField"]) : "createdAt"
        if !JSText.utf8Equal(date, s.dateField) { rows.append(SummaryRow(id: "date", title: "Day from", value: date)) }
        let since = days.shortDate(Connections.text(c["connectedAt"]))
        rows.append(SummaryRow(id: "since", title: "Since", value: since.isEmpty ? "It was connected" : since))
        let backfilled = Connections.text(c["backfilledAt"])
        let past = !backfilled.isEmpty ? "Brought in \(days.shortDate(backfilled))"
            : pastFrom.isEmpty ? "Not brought in" : "From \(days.shortDate(pastFrom))"
        rows.append(SummaryRow(id: "past", title: "The days before", value: past))
        return rows
    }

    /// `pastFromOf(connection, entries)`: the first day a part import brought
    /// in, when the whole past wasn't: a tracker suggested in first run starts
    /// with its last 30 days, so its settings say "From 1 Dec" of days that
    /// are there and not "Not brought in". "" with none.
    public static func pastFrom(_ connection: (any ConnectionReading)?, _ entries: [EntryRef]) -> String {
        guard let connection, !collection(connection).isEmpty, !jsTruthy(connection.raw["backfilledAt"]) else { return "" }
        return entries.compactMap { entry in
            jsTruthy(entry.value["auto"]) && jsTruthy(entry.value["backfill"]) ? entry.value["date"]?.stringValue : nil
        }.min { Analytics.precedes($0, $1) } ?? ""
    }

    /// `connectedDay(connection)`: the local day a stored connection started,
    /// "" when none.
    public static func connectedDay(_ connection: (any ConnectionReading)?, cal: JSCalendar) -> String {
        Connections.localDateOf(connection.map { Connections.text($0.raw["connectedAt"]) }, cal: cal) ?? ""
    }

    // MARK: Raw reads

    /// JS `String(connection?.collection || '')`, not trimmed.
    private static func collection(_ c: (any ConnectionReading)?) -> String { Connections.text(c?.raw["collection"]) }

    /// JS `connection?.metric || 'count'`, an unknown one as it is.
    private static func metricText(_ c: (any ConnectionReading)?) -> String { Connections.metricText(c?.raw ?? [:]) }

    /// JS `connection?.filters || []`, the ones that are objects.
    private static func conditions(_ c: (any ConnectionReading)?) -> [JSONObject] {
        (c?.raw["filters"]?.arrayValue ?? []).compactMap(\.objectValue)
    }

    /// JS `s.split('.')`.
    private static func segments(_ s: String) -> [String] {
        s.unicodeScalars.split(separator: ".", omittingEmptySubsequences: false).map { String($0) }
    }

    /// For the days that print no words.
    private static let neutral = Locale(identifier: "en_US_POSIX")

    private static func dates(_ cal: JSCalendar, _ locale: Locale) -> Dates {
        Dates(cal: cal, words: DateWords(locale: locale, cal: cal))
    }
}
