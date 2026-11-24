// One read of the Supabase AppView, as supabase-js builds it (03 §2.6,
// §3.6): `supabase.from(table).select(...).eq(...).order(...)`, ported from
// @supabase/postgrest-js 2.108.2 (PostgrestQueryBuilder.ts#select,
// PostgrestFilterBuilder.ts, PostgrestTransformBuilder.ts). The query is a
// value; `AppViewClient.execute` sends it.
//
// The parameters are kept as the web's `URLSearchParams` keeps them: an
// ordered list where a name may repeat. A filter APPENDS a pair
// (`searchParams.append`). `select`, `order` and `limit` SET theirs
// (`searchParams.set`): the first pair of that name takes the new value
// where it stands, and any later pair of the name goes. Names are compared
// code unit for code unit, as JS compares them.
//
// Only the reads the app makes are here (no insert, update or rpc), so a
// query is always a GET, or a HEAD for a count alone.

/// What `select(_:count:head:)` asks PostgREST to count. The app counts
/// exactly; supabase-js also has `planned` and `estimated`.
public enum PostgRESTCount: String, Sendable, Hashable {
    case exact
}

/// One parameter of a query string, before it is encoded.
///
/// Two are equal when their names and values are the same code units: a
/// Swift `String`'s `==` would call "é" and "e" + U+0301 one value, where
/// they are two different requests.
public struct QueryParam: Sendable, Hashable, CustomStringConvertible {
    public var name: String
    public var value: String

    public init(name: String, value: String) {
        self.name = name
        self.value = value
    }

    public static func == (a: QueryParam, b: QueryParam) -> Bool {
        JSText.utf8Equal(a.name, b.name) && JSText.utf8Equal(a.value, b.value)
    }

    public func hash(into hasher: inout Hasher) {
        hasher.combine(Array(name.utf8))
        hasher.combine(Array(value.utf8))
    }

    public var description: String { "\(name)=\(value)" }
}

/// A read of one table or view of the AppView: the builder supabase-js
/// hands back from `from(table)`, as a value. Each method returns a new
/// query; none changes the one it is called on.
///
/// ```swift
/// let q = PostgRESTQuery("trackerapp_levels").select("did,handle,xp,equipped_badge").eq("did", did).maybeSingle()
/// let answer = await client.execute(q)
/// ```
public struct PostgRESTQuery: Sendable, Hashable {
    /// The table or view, put after `/rest/v1/` as it is.
    public let table: String
    /// The query's parameters in the order they are sent.
    public private(set) var params: [QueryParam] = []
    /// What the request asks PostgREST to count (`Prefer: count=<count>`);
    /// the answer's `count` reads `Content-Range` only then.
    public private(set) var count: PostgRESTCount?
    /// Whether it is a HEAD: rows counted, none sent back.
    public private(set) var head = false
    /// `maybeSingle()`: no row answers nil, one row answers that row, more
    /// than one is an error (`PGRST116`, status 406).
    public private(set) var isMaybeSingle = false

    public init(_ table: String) {
        self.table = table
    }

    // MARK: The columns

    /// `select(columns, { count, head })`: `select=<columns>`, with every JS
    /// whitespace character outside double quotes taken out
    /// (`'did, handle'` is sent as `did,handle`; `'"my col"'` keeps its
    /// space).
    ///
    /// The web calls it once, first. Called again here, it sets `select=`
    /// in place, and keeps a count or a HEAD an earlier call asked for: on
    /// the web a header once added and the method once chosen stay.
    public func select(_ columns: String = "*", count: PostgRESTCount? = nil, head: Bool = false) -> Self {
        var next = setting("select", PostgRESTQuery.cleanedColumns(columns))
        if let count { next.count = count }
        if head { next.head = true }
        return next
    }

    // MARK: Filters (each appends a pair)

    /// `eq(column, value)`: `column=eq.<value>`.
    public func eq(_ column: String, _ value: String) -> Self {
        appending(column, "eq." + value)
    }

    /// `gt(column, value)`: `column=gt.<value>`.
    public func gt(_ column: String, _ value: String) -> Self {
        appending(column, "gt." + value)
    }

    /// `gte(column, value)`: `column=gte.<value>`.
    public func gte(_ column: String, _ value: String) -> Self {
        appending(column, "gte." + value)
    }

    /// `lt(column, value)`: `column=lt.<value>`.
    public func lt(_ column: String, _ value: String) -> Self {
        appending(column, "lt." + value)
    }

    /// `lte(column, value)`: `column=lte.<value>`.
    public func lte(_ column: String, _ value: String) -> Self {
        appending(column, "lte." + value)
    }

    /// `ilike(column, pattern)`: `column=ilike.<pattern>`. `%` and `*` are
    /// PostgREST's wildcards, and nothing in `pattern` is escaped.
    public func ilike(_ column: String, _ pattern: String) -> Self {
        appending(column, "ilike." + pattern)
    }

    /// `in(column, values)`: `column=in.(<v1>,<v2>,…)`. The values lose
    /// their repeats, the first of each kept where it was (`new Set`, which
    /// compares code units), and a value holding `,`, `(` or `)` is put in
    /// double quotes (nothing inside it is escaped). An empty list sends
    /// `in.()`.
    public func `in`(_ column: String, _ values: [String]) -> Self {
        var seen = Set<[UInt8]>()
        var items: [String] = []
        for value in values where seen.insert(Array(value.utf8)).inserted {
            let reserved = value.utf8.contains { $0 == UInt8(ascii: ",") || $0 == UInt8(ascii: "(") || $0 == UInt8(ascii: ")") }
            items.append(reserved ? "\"" + value + "\"" : value)
        }
        return appending(column, "in.(" + items.joined(separator: ",") + ")")
    }

    /// `not(column, op, value)`: `column=not.<op>.<value>`, both as they
    /// are (feedService.js passes a list as `(a,b)`, unquoted).
    public func not(_ column: String, _ op: String, _ value: String) -> Self {
        appending(column, "not." + op + "." + value)
    }

    /// `or(filters)`: `or=(<filters>)`, the filters as they are. Quoting a
    /// value inside them is the caller's (00 C-49).
    public func or(_ filters: String) -> Self {
        appending("or", "(" + filters + ")")
    }

    // MARK: Order and limit (each sets its pair)

    /// `order(column, { ascending })`: `order=<column>.asc` or `.desc`. A
    /// second call adds its column after a comma
    /// (`order=save_count.desc,created_at.desc`).
    public func order(_ column: String, ascending: Bool = true) -> Self {
        let held = first("order") ?? ""
        return setting("order", (held.isEmpty ? "" : held + ",") + column + "." + (ascending ? "asc" : "desc"))
    }

    /// `limit(n)`: `limit=<n>`.
    public func limit(_ n: Int) -> Self {
        setting("limit", String(n))
    }

    /// `maybeSingle()`: the answer is one row or none (`isMaybeSingle`). It
    /// changes nothing in the request; the client reads the rows that come
    /// back.
    public func maybeSingle() -> Self {
        var next = self
        next.isMaybeSingle = true
        return next
    }

    // MARK: The request

    /// The query string, without the "?": each name and value in the
    /// order they were added, form-encoded as `URLSearchParams` writes
    /// them (a space is "+", "+" is `%2B`, so an `indexed_at` cursor
    /// survives the trip).
    public var queryString: String {
        params.map { FormURLEncoding.encode($0.name) + "=" + FormURLEncoding.encode($0.value) }.joined(separator: "&")
    }

    /// HEAD when `head`, else GET.
    public var method: HTTPMethod {
        head ? .HEAD : .GET
    }

    public static func == (a: PostgRESTQuery, b: PostgRESTQuery) -> Bool {
        JSText.utf8Equal(a.table, b.table) && a.params == b.params && a.count == b.count
            && a.head == b.head && a.isMaybeSingle == b.isMaybeSingle
    }

    public func hash(into hasher: inout Hasher) {
        hasher.combine(Array(table.utf8))
        hasher.combine(params)
        hasher.combine(count)
        hasher.combine(head)
        hasher.combine(isMaybeSingle)
    }

    // MARK: URLSearchParams

    /// `searchParams.append(name, value)`.
    private func appending(_ name: String, _ value: String) -> Self {
        var next = self
        next.params.append(QueryParam(name: name, value: value))
        return next
    }

    /// `searchParams.set(name, value)`: the first pair of that name takes
    /// the value where it stands and every later one goes; with none, the
    /// pair is appended.
    private func setting(_ name: String, _ value: String) -> Self {
        var next = self
        guard let at = params.firstIndex(where: { JSText.utf8Equal($0.name, name) }) else {
            next.params.append(QueryParam(name: name, value: value))
            return next
        }
        next.params[at].value = value
        var index = at + 1
        while index < next.params.count {
            if JSText.utf8Equal(next.params[index].name, name) {
                next.params.remove(at: index)
            } else {
                index += 1
            }
        }
        return next
    }

    /// `searchParams.get(name)`: the first pair's value.
    private func first(_ name: String) -> String? {
        params.first { JSText.utf8Equal($0.name, name) }?.value
    }

    /// select()'s `cleanedColumns`: each character in turn, a JS whitespace
    /// one (`/\s/`) dropped unless a `"` before it opened a quote. Every
    /// such character is in the Basic Multilingual Plane, so going by
    /// scalar is going by code unit.
    static func cleanedColumns(_ columns: String) -> String {
        var quoted = false
        var out = String.UnicodeScalarView()
        for scalar in columns.unicodeScalars {
            if JSText.isWhitespace(scalar) && !quoted { continue }
            if scalar == "\"" { quoted.toggle() }
            out.append(scalar)
        }
        return String(out)
    }
}
