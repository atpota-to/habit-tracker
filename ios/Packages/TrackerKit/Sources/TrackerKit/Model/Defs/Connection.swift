// `#connection` and `#connectionFilter` (01 §2.2, §4.6): a number tracker
// that takes its days from another collection of the owner's own repo
// instead of from logs. Number trackers only (R7).

/// A number tracker's `connection`.
///
/// `collection` is the NSID to read. `metric` says how its records become
/// a day's number, and `field` is the dot-path it counts distinct values
/// of or sums (unused for `count`). `dateField` is the dot-path to the
/// timestamp a record is put on a local day by. Every one of `filters`
/// has to pass for a record to count.
///
/// `connectedAt` and `backfilledAt` are datetime strings: when the
/// connection was made (only days from then on are taken, until history is
/// asked for), and when history was last brought in.
public struct ConnectionConfig: LexiconObject {
    public var raw: JSONObject
    public init(raw: JSONObject) { self.raw = raw }

    public var collection: String? { get { read("collection") } set { write("collection", newValue) } }
    public var metric: ConnectionMetric? { get { read("metric") } set { write("metric", newValue) } }
    public var field: String? { get { read("field") } set { write("field", newValue) } }
    public var dateField: String? { get { read("dateField") } set { write("dateField", newValue) } }
    public var filters: [ConnectionFilter]? { get { read("filters") } set { write("filters", newValue) } }
    public var connectedAt: String? { get { read("connectedAt") } set { write("connectedAt", newValue) } }
    public var backfilledAt: String? { get { read("backfilledAt") } set { write("backfilledAt", newValue) } }

    /// `metric`, or the lexicon's default: one per record.
    public var effectiveMetric: ConnectionMetric { metric ?? .count }

    /// `dateField`, or the lexicon's default, `createdAt`. An empty string
    /// is the default too: connection.js reads `dateField || 'createdAt'`.
    public var effectiveDateField: String {
        guard let dateField, !dateField.isEmpty else { return "createdAt" }
        return dateField
    }
}

/// An item of `connection.filters`: a condition on a source record. The
/// value at the dot-path `path` is compared with `equals` as text, item by
/// item when it is a list. `exists` and `absent` need no `equals`.
public struct ConnectionFilter: LexiconObject {
    public var raw: JSONObject
    public init(raw: JSONObject) { self.raw = raw }

    public var path: String? { get { read("path") } set { write("path", newValue) } }
    public var op: ConnectionFilterOp? { get { read("op") } set { write("op", newValue) } }
    public var equals: String? { get { read("equals") } set { write("equals", newValue) } }

    /// `op`, or the lexicon's default: equals.
    public var effectiveOp: ConnectionFilterOp { op ?? .eq }
}
