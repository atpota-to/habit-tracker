// Net/AppView/PostgRESTQuery.swift (owner 03; docs/ios/port/03-services.md
// §2.6, §3.6): one read of the AppView, built as supabase-js builds it
// (`postgrest-js@2.108.2`), so the query string is the web's byte for byte.
//
// `select`, `order` and `limit` set their parameter where it first stood
// (`searchParams.set`); every filter adds one (`searchParams.append`).

import Foundation

public enum PostgRESTCount: String, Sendable {
    case exact
}

/// One pair of a query, as built. (Not a tuple: tuples aren't `Hashable`.)
struct QueryParam: Sendable, Hashable {
    var name: String
    var value: String
}

public struct PostgRESTQuery: Sendable, Hashable {
    public private(set) var table: String
    private(set) var params: [QueryParam] = []
    private(set) var count: PostgRESTCount?
    private(set) var head = false
    private(set) var single = false

    public init(_ table: String) {
        self.table = table
    }

    /// The same read of another table or view (`AppViewClient.execute(_:onView:)`).
    public func on(_ table: String) -> Self {
        var q = self
        q.table = table
        return q
    }

    /// `.select(columns, { count, head })`. Whitespace outside double quotes
    /// is dropped. `head` asks for the count alone (a HEAD request).
    public func select(_ columns: String = "*", count: PostgRESTCount? = nil, head: Bool = false) -> Self {
        var quoted = false
        var cleaned = String.UnicodeScalarView()
        for scalar in columns.unicodeScalars {
            if !quoted && JSText.isWhitespace(scalar) { continue }
            if scalar == "\"" { quoted.toggle() }
            cleaned.append(scalar)
        }
        var q = setting("select") { _ in String(cleaned) }
        q.count = count
        q.head = head
        return q
    }

    public func eq(_ column: String, _ value: String) -> Self { adding(column, "eq." + value) }
    public func gt(_ column: String, _ value: String) -> Self { adding(column, "gt." + value) }
    public func gte(_ column: String, _ value: String) -> Self { adding(column, "gte." + value) }
    public func lt(_ column: String, _ value: String) -> Self { adding(column, "lt." + value) }
    public func lte(_ column: String, _ value: String) -> Self { adding(column, "lte." + value) }

    /// `%` and `*` in the pattern are wildcards; nothing is escaped.
    public func ilike(_ column: String, _ pattern: String) -> Self { adding(column, "ilike." + pattern) }

    /// Repeats dropped (the first kept), and a value holding `,`, `(` or `)` in double quotes.
    public func `in`(_ column: String, _ values: [String]) -> Self {
        var seen = Set<[UInt8]>()
        let list = values.filter { seen.insert(Array($0.utf8)).inserted }.map { value in
            value.utf8.contains { Self.reserved.contains($0) } ? "\"" + value + "\"" : value
        }
        return adding(column, "in.(" + list.joined(separator: ",") + ")")
    }

    /// `not.<op>.<value>`, the value as it is (a list brings its own brackets).
    public func not(_ column: String, _ op: String, _ value: String) -> Self {
        adding(column, "not." + op + "." + value)
    }

    /// `or=(<filters>)`, the filters as they are; a value inside one goes through `quoted`.
    public func or(_ filters: String) -> Self { adding("or", "(" + filters + ")") }

    /// A second `order` sorts within the first. Where a null goes is the
    /// database's to say until `nullsFirst` does.
    public func order(_ column: String, ascending: Bool = true, nullsFirst: Bool? = nil) -> Self {
        let nulls = nullsFirst.map { $0 ? ".nullsfirst" : ".nullslast" } ?? ""
        return setting("order") { ($0.map { $0 + "," } ?? "") + column + (ascending ? ".asc" : ".desc") + nulls }
    }

    public func limit(_ n: Int) -> Self { setting("limit") { _ in String(n) } }

    /// `.range(from, from + limit - 1)`: `limit` rows past the first `from`.
    public func range(from: Int, limit: Int) -> Self { setting("offset") { _ in String(from) }.limit(limit) }

    /// The answer is one row or none; more than one is an error (`PGRST116`).
    public func maybeSingle() -> Self {
        var q = self
        q.single = true
        return q
    }

    /// The part after `?`, form encoded, the parameters in the order built.
    public var queryString: String {
        FormURLEncoding.query(items: params.map { ($0.name, .string($0.value)) })
    }

    public var method: HTTPMethod { head ? .HEAD : .GET }

    /// A value inside an `or(…)` filter or a `not(…, "in", …)` list (C-49):
    /// as it is, unless it holds `,`, `(`, `)` or `"`, which PostgREST reads
    /// as its own; then in double quotes, `"` and `\` escaped with a `\`. The
    /// web never quotes there; a did:plc reads the same either way.
    public static func quoted(_ value: String) -> String {
        guard value.utf8.contains(where: { reserved.contains($0) || $0 == UInt8(ascii: "\"") }) else { return value }
        var out = "\""
        for scalar in value.unicodeScalars {
            if scalar == "\"" || scalar == "\\" { out.unicodeScalars.append("\\") }
            out.unicodeScalars.append(scalar)
        }
        return out + "\""
    }

    /// postgrest-js's `PostgrestReservedCharsRegexp`, `/[,()]/`.
    private static let reserved: [UInt8] = [UInt8(ascii: ","), UInt8(ascii: "("), UInt8(ascii: ")")]

    private func adding(_ name: String, _ value: String) -> Self {
        var q = self
        q.params.append(QueryParam(name: name, value: value))
        return q
    }

    private func setting(_ name: String, _ value: (String?) -> String) -> Self {
        var q = self
        if let i = q.params.firstIndex(where: { $0.name == name }) {
            q.params[i].value = value(q.params[i].value)
        } else {
            q.params.append(QueryParam(name: name, value: value(nil)))
        }
        return q
    }
}
