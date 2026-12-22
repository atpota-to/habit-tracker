// A small PostgREST over rows in memory (docs/ios/README.md A4.3;
// `scripts/preview/appview.mjs#runQuery`): what `PostgRESTQuery` can ask, the
// way the AppView answers it. A read it doesn't understand is an error, never
// a guess: a screen must not look right on a query production would refuse.

#if DEBUG
import Foundation

enum PreviewPostgREST {
    /// Supabase's default `db-max-rows`.
    private static let mostRows = 1000

    /// A read this can't run, in words.
    struct Unreadable: Error {
        var words: String
    }

    /// `runQuery`: the rows, how many matched before `limit` and `offset`, and
    /// where they start.
    static func run(_ rows: [JSONObject], _ params: [(String, String)]) throws -> (rows: [JSONObject], total: Int, offset: Int) {
        var nodes: [Node] = []
        for (name, value) in params where !reserved.contains(name) {
            nodes.append(try isLogic(name) ? logic(name, value) : .filter(filter(name, value)))
        }
        var out = try rows.filter { row in try nodes.allSatisfy { try $0.test(row) == true } }

        func param(_ name: String) -> String? { params.first { $0.0 == name }?.1 }
        let terms = order(param("order"))
        if !terms.isEmpty {
            // Each row's keys are read once: a sort compares them many times.
            let keyed = out.enumerated().map { i, row in (i: i, keys: terms.map { $0.column.read(row) }) }
            out = keyed.sorted { a, b in
                for (i, term) in terms.enumerated() {
                    let (x, y) = (a.keys[i], b.keys[i])
                    if x.isNull || y.isNull {
                        if x.isNull && y.isNull { continue }
                        return x.isNull == term.nullsFirst
                    }
                    let c = compare(x, y)
                    if c != 0 { return term.descending ? c > 0 : c < 0 }
                }
                return a.i < b.i
            }.map { out[$0.i] }
        }
        let total = out.count
        let offset = max(0, param("offset").flatMap(Int.init) ?? 0)
        let limit = min(param("limit").map { max(0, Int($0) ?? 0) } ?? mostRows, mostRows)
        out = Array(out.dropFirst(offset).prefix(limit))
        let items = try select(param("select"))
        return (out.map { row in project(row, items) }, total, offset)
    }

    /// The first column a query names that `columns` lacks.
    static func missingColumn(_ params: [(String, String)], in columns: Set<String>) throws -> String? {
        var named: [String] = []
        func walk(_ node: Node) {
            switch node {
            case .filter(let f): named.append(f.column.name)
            case .tree(_, _, let items): items.forEach(walk)
            }
        }
        for (name, value) in params {
            switch name {
            case "select": named += try select(value).compactMap(\.column?.name)
            case "order": named += order(value).map(\.column.name)
            case _ where reserved.contains(name): continue
            case _ where isLogic(name): walk(try logic(name, value))
            default: named.append(Column(name).name)
            }
        }
        return named.first { !columns.contains($0) }
    }

    private static let reserved: Set<String> = ["select", "order", "limit", "offset", "columns", "on_conflict"]

    // MARK: Columns

    /// `a->b->>c::text`.
    private struct Column {
        var name: String
        var path: [String] = []
        /// Its last step was `->>`: read as text.
        var text = false

        init(_ raw: String) {
            var rest = Substring(raw.trimmingCharacters(in: .whitespaces))
            if let cast = rest.range(of: "::") { rest = rest[..<cast.lowerBound] }
            var parts: [Substring] = []
            while let arrow = rest.range(of: "->") {
                parts.append(rest[..<arrow.lowerBound])
                rest = rest[arrow.upperBound...]
                text = rest.first == ">"
                if text { rest.removeFirst() }
            }
            parts.append(rest)
            name = PreviewPostgREST.unquoted(String(parts[0]))
            path = parts.dropFirst().map { PreviewPostgREST.unquoted($0.trimmingCharacters(in: CharacterSet(charactersIn: "'"))) }
        }

        /// What a select names it.
        var key: String { path.last ?? name }

        func read(_ row: JSONObject) -> JSONValue {
            var value = row[name] ?? .null
            for step in path {
                if let items = value.arrayValue, let i = Int(step) {
                    value = items.indices.contains(i) ? items[i] : .null
                } else {
                    value = value.objectValue?[step] ?? .null
                }
            }
            guard text, !value.isNull else { return value }
            return .string(PreviewPostgREST.text(value))
        }
    }

    /// JS `String(v)`, a list or an object as its JSON.
    private static func text(_ value: JSONValue) -> String {
        switch value {
        case .string(let s): s
        case .array, .object: OrderedJSON(value).stringify()
        default: jsString(value)
        }
    }

    // MARK: Filters

    private struct Filter {
        var column: Column
        var op: String
        var value: String
        var negate: Bool
    }

    private indirect enum Node {
        case filter(Filter)
        case tree(and: Bool, negate: Bool, [Node])

        /// true, false, or nil for SQL's unknown.
        func test(_ row: JSONObject) throws -> Bool? {
            switch self {
            case .filter(let f):
                return try PreviewPostgREST.test(row, f).map { $0 != f.negate }
            case .tree(let and, let negate, let items):
                let results = try items.map { try $0.test(row) }
                let decides = !and
                let result: Bool? = results.contains(decides) ? decides : results.contains(nil) ? nil : and
                return result.map { $0 != negate }
            }
        }
    }

    private static func isLogic(_ name: String) -> Bool {
        ["or", "and", "not.or", "not.and"].contains(name)
    }

    /// `op.value`, `not.op.value`.
    private static func filter(_ column: String, _ raw: String) throws -> Filter {
        var rest = Substring(raw)
        let negate = rest.hasPrefix("not.")
        if negate { rest = rest.dropFirst(4) }
        guard let dot = rest.firstIndex(of: ".") else { throw Unreadable(words: "\(column)=\(raw) has no operator") }
        return Filter(column: Column(column), op: String(rest[..<dot]), value: String(rest[rest.index(after: dot)...]), negate: negate)
    }

    /// `or=(…)`, `not.and=(…)`.
    private static func logic(_ name: String, _ value: String) throws -> Node {
        let negate = name.hasPrefix("not.")
        return .tree(and: name.hasSuffix("and"), negate: negate, try split(inBrackets(value)).map(logicItem))
    }

    private static func logicItem(_ raw: String) throws -> Node {
        let item = raw.trimmingCharacters(in: .whitespaces)
        for name in ["and", "or", "not.and", "not.or"] where item.hasPrefix(name + "(") && item.hasSuffix(")") {
            return try logic(name, String(item.dropFirst(name.count)))
        }
        guard let dot = item.firstIndex(of: ".") else { throw Unreadable(words: "\(item) isn't a filter") }
        return .filter(try filter(String(item[..<dot]), String(item[item.index(after: dot)...])))
    }

    private static func test(_ row: JSONObject, _ f: Filter) throws -> Bool? {
        let held = f.column.read(row)
        if f.op == "is" {
            switch f.value.lowercased() {
            case "null": return held.isNull
            case "not_null": return !held.isNull
            case "true": return held == .bool(true)
            case "false": return held == .bool(false)
            default: throw Unreadable(words: "is.\(f.value)")
            }
        }
        let known = ["eq", "neq", "gt", "gte", "lt", "lte", "in", "like", "ilike"]
        guard known.contains(f.op) else { throw Unreadable(words: "operator \(f.op) not understood") }
        if held.isNull { return nil }
        switch f.op {
        case "in": return items(f.value).contains { compare(held, text: $0) == 0 }
        case "like": return isLike(text(held), f.value)
        case "ilike": return isLike(text(held).lowercased(), f.value.lowercased())
        default:
            let c = compare(held, text: f.value)
            return switch f.op {
            case "eq": c == 0
            case "neq": c != 0
            case "gt": c > 0
            case "gte": c >= 0
            case "lt": c < 0
            default: c <= 0
            }
        }
    }

    /// `%` and `*` stand for any run, `_` for any one character.
    private static func isLike(_ text: String, _ pattern: String) -> Bool {
        let s = Array(text.unicodeScalars), p = Array(pattern.unicodeScalars)
        var (i, j) = (0, 0)
        var star: (pattern: Int, text: Int)?
        while i < s.count {
            if j < p.count, p[j] == "%" || p[j] == "*" {
                star = (j, i)
                j += 1
            } else if j < p.count, p[j] == "_" || p[j] == s[i] {
                i += 1
                j += 1
            } else if let last = star {
                star = (last.pattern, last.text + 1)
                (i, j) = (last.text + 1, last.pattern + 1)
            } else {
                return false
            }
        }
        return p[j...].allSatisfy { $0 == "%" || $0 == "*" }
    }

    // MARK: Order

    private static let utc = JSCalendar(timeZone: TimeZone(secondsFromGMT: 0)!)

    private static func compare(_ a: String, _ b: String) -> Int {
        // Two instants as the app writes them sort as text.
        func isInstant(_ s: String) -> Bool { s.utf8.count == 24 && s.utf8.last == UInt8(ascii: "Z") }
        func isMoment(_ s: String) -> Bool {
            let bytes = Array(s.utf8.prefix(16))
            return bytes.count == 16 && PreviewShift.isDay(String(s.prefix(10))) && bytes[13] == UInt8(ascii: ":")
        }
        if !(isInstant(a) && isInstant(b)), isMoment(a), isMoment(b), let x = JSDate.parseMs(a, cal: utc), let y = JSDate.parseMs(b, cal: utc) {
            return x < y ? -1 : x > y ? 1 : 0
        }
        return a.utf16.lexicographicallyPrecedes(b.utf16) ? -1 : b.utf16.lexicographicallyPrecedes(a.utf16) ? 1 : 0
    }

    /// A stored value against a query's text.
    private static func compare(_ value: JSONValue, text: String) -> Int {
        if let number = value.doubleValue {
            let wanted = Double(text) ?? .nan
            return number < wanted ? -1 : number > wanted ? 1 : 0
        }
        if case .bool(let b) = value { return b == (text.lowercased() == "true") ? 0 : b ? 1 : -1 }
        return compare(Self.text(value), text)
    }

    private static func compare(_ a: JSONValue, _ b: JSONValue) -> Int {
        if let x = a.doubleValue, let y = b.doubleValue { return x < y ? -1 : x > y ? 1 : 0 }
        if case .bool(let x) = a, case .bool(let y) = b { return x == y ? 0 : x ? 1 : -1 }
        return compare(text(a), text(b))
    }

    /// `order=a.desc,b.asc.nullslast`. PostgreSQL puts NULLs last ascending,
    /// first descending.
    private static func order(_ raw: String?) -> [(column: Column, descending: Bool, nullsFirst: Bool)] {
        split(raw ?? "").compactMap { term in
            var bits = term.trimmingCharacters(in: .whitespaces).split(separator: ".")
            guard !bits.isEmpty else { return nil }
            var descending = false
            var nullsFirst: Bool?
            while bits.count > 1, let last = bits.last, ["asc", "desc", "nullsfirst", "nullslast"].contains(last) {
                switch last {
                case "asc": descending = false
                case "desc": descending = true
                default: nullsFirst = last == "nullsfirst"
                }
                bits.removeLast()
            }
            return (Column(bits.joined(separator: ".")), descending, nullsFirst ?? descending)
        }
    }

    // MARK: Select

    private struct Item {
        /// nil: every column.
        var column: Column?
        var alias: String?
    }

    private static func select(_ raw: String?) throws -> [Item] {
        let text = (raw ?? "").trimmingCharacters(in: .whitespaces)
        return try split(text.isEmpty ? "*" : text).map { part in
            var item = part.trimmingCharacters(in: .whitespaces)
            if item == "*" { return Item() }
            if item.contains("(") { throw Unreadable(words: "embedded resources aren't answered: \(item)") }
            var alias: String?
            if let colon = item.firstIndex(of: ":"), !item[colon...].hasPrefix("::") {
                alias = String(item[..<colon])
                item = String(item[item.index(after: colon)...])
            }
            return Item(column: Column(item), alias: alias)
        }
    }

    private static func project(_ row: JSONObject, _ items: [Item]) -> JSONObject {
        var out: JSONObject = [:]
        for item in items {
            guard let column = item.column else {
                out.merge(row) { _, held in held }
                continue
            }
            out[item.alias ?? column.key] = column.read(row)
        }
        return out
    }

    // MARK: Text

    /// Splits at the commas outside brackets and double quotes.
    private static func split(_ s: String) -> [String] {
        var out: [String] = []
        var current = ""
        var depth = 0
        var quoted = false, escaped = false
        for ch in s {
            if quoted {
                if escaped { escaped = false } else if ch == "\\" { escaped = true } else if ch == "\"" { quoted = false }
            } else if ch == "\"" {
                quoted = true
            } else if ch == "(" {
                depth += 1
            } else if ch == ")" {
                depth -= 1
            } else if ch == ",", depth == 0 {
                out.append(current)
                current = ""
                continue
            }
            current.append(ch)
        }
        if !current.isEmpty { out.append(current) }
        return out
    }

    private static func inBrackets(_ s: String) -> String {
        var s = Substring(s)
        if s.hasPrefix("(") { s.removeFirst() }
        if s.hasSuffix(")") { s.removeLast() }
        return String(s)
    }

    private static func items(_ list: String) -> [String] {
        split(inBrackets(list)).map { unquoted($0.trimmingCharacters(in: .whitespaces)) }
    }

    fileprivate static func unquoted(_ s: String) -> String {
        guard s.count >= 2, s.hasPrefix("\""), s.hasSuffix("\"") else { return s }
        var out = ""
        var escaped = false
        for ch in s.dropFirst().dropLast() {
            if ch == "\\", !escaped { escaped = true; continue }
            escaped = false
            out.append(ch)
        }
        return out
    }
}
#endif
