// `#connection` and `#connectionFilter` (docs/ios/port/01-model.md §2.2,
// §4.6): a number tracker that pulls its data from another collection in the
// owner's repo (auto-tracking). The pure mapping is 05's (`Connections`).

import Foundation

/// `#connection`.
public struct ConnectionConfig: LexiconObject {
    public var raw: JSONObject
    public init(raw: JSONObject) { self.raw = raw }

    public var collection: String? { get { read("collection") } set { write("collection", newValue) } }
    public var metric: ConnectionMetric? { get { read("metric") } set { write("metric", newValue) } }
    public var field: String? { get { read("field") } set { write("field", newValue) } }
    public var dateField: String? { get { read("dateField") } set { write("dateField", newValue) } }
    public var filters: [ConnectionFilter]? { get { read("filters") } set { write("filters", newValue) } }
    /// Where in other people's records the owner is named, when it counts those
    /// rather than the owner's own (`Connections.isLinked`).
    public var linkPath: String? { get { read("linkPath") } set { write("linkPath", newValue) } }
    public var connectedAt: String? { get { read("connectedAt") } set { write("connectedAt", newValue) } }
    public var backfilledAt: String? { get { read("backfilledAt") } set { write("backfilledAt", newValue) } }

    /// JS `connection.metric || 'count'`.
    public var effectiveMetric: ConnectionMetric { metric ?? .count }
    /// JS `connection.dateField || 'createdAt'`.
    public var effectiveDateField: String {
        guard let d = dateField, !d.isEmpty else { return "createdAt" }
        return d
    }
}

/// `#connectionFilter`: `{ path, op, equals, orEquals }`, AND-ed.
public struct ConnectionFilter: LexiconObject {
    public var raw: JSONObject
    public init(raw: JSONObject) { self.raw = raw }

    public var path: String? { get { read("path") } set { write("path", newValue) } }
    public var op: ConnectionFilterOp? { get { read("op") } set { write("op", newValue) } }
    public var equals: String? { get { read("equals") } set { write("equals", newValue) } }
    /// More values beside `equals`, any of which will do (`Connections.values`).
    public var orEquals: [String]? { get { read("orEquals") } set { write("orEquals", newValue) } }

    /// JS `f.op || 'eq'`.
    public var effectiveOp: ConnectionFilterOp { op ?? .eq }
}
