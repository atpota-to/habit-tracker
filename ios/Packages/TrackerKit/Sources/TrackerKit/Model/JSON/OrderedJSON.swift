// JSON with the JS key order (docs/ios/port/00-conventions.md §3.1b, C-33): the
// three places the web depends on object key order (05 `flattenPaths` over a
// sample record, 05 `exportDocument` and 12's tracker export, written with
// `JSON.stringify(v, null, 2)`). Also the reader and writer behind
// `TrackerJSON.decode`/`encode`.
//
// Member order is ECMAScript's OrdinaryOwnPropertyKeys, what `JSON.parse`,
// `Object.entries` and `JSON.stringify` produce: the array-index keys
// (canonical `"0"`…`"4294967294"`, no leading zero, so `"01"` is not one)
// first in ascending numeric order, then every other key in first-occurrence
// order; a repeated key keeps its first position and takes its last value.
// Keys compare as the JS compares them, by code units (UTF-8 bytes here), so
// `"é"` and `"e\u{301}"` are two members; `json` folds them into one
// `JSONObject` key, which Swift's `String` equality cannot keep apart
// (01 §3.12).

import Foundation

public enum OrderedJSON: Sendable, Hashable {
    case null
    case bool(Bool)
    case int(Int)
    case double(Double)
    case string(String)
    case array([OrderedJSON])
    case object([Member])

    /// One object member, in order.
    public struct Member: Sendable, Hashable {
        public var key: String
        public var value: OrderedJSON
        public init(_ key: String, _ value: OrderedJSON) {
            self.key = key
            self.value = value
        }
    }

    /// Why `parse` refused its input: what was wrong and the byte offset.
    public struct ParseError: Error, Sendable, Hashable, CustomStringConvertible {
        public var offset: Int
        public var message: String
        public init(offset: Int, message: String) {
            self.offset = offset
            self.message = message
        }
        public var description: String { "\(message) at byte \(offset)" }
    }

    // MARK: Reading

    /// How deep an answer may nest.
    public static let maxNesting = 512

    /// RFC 8259, as JS `JSON.parse` reads it, with the members in JS order.
    /// A leading UTF-8 byte-order mark is skipped (`Response#json()` decodes
    /// with it skipped; `JSON.parse` of a string holding one throws), invalid
    /// UTF-8 reads as U+FFFD, and a lone surrogate escape is U+FFFD. A number
    /// is `.int` when it is an integer literal inside `Int` (exactly), or
    /// another literal whose `Double` is integral up to 2^53 (`1.0`, `1e2`);
    /// else `.double`, the value JS holds: a fraction, an integral value past
    /// 2^53 that was not an integer literal (`1.152921504606847e18`, printed
    /// back as JS prints it), and ±∞ past the `Double` range (JS `Infinity`).
    /// Nesting deeper than `nesting` throws.
    public static func parse(_ data: Data, nesting: Int = maxNesting) throws -> OrderedJSON {
        var reader = Reader(bytes: Array(data), maxDepth: nesting)
        if reader.bytes.starts(with: [0xEF, 0xBB, 0xBF]) { reader.at = 3 }
        reader.skipSpace()
        let value = try reader.value()
        reader.skipSpace()
        guard reader.at == reader.bytes.count else { throw reader.fail("Unexpected data after the JSON value") }
        return value
    }

    /// An unordered `JSONValue` in a fixed order: array-index keys ascending,
    /// then the rest in UTF-16 code-unit order (JS's default `sort`).
    public init(_ value: JSONValue) {
        self = OrderedJSON.convert(value, read: { (value: JSONValue) -> Node<JSONValue, OrderedJSON> in
            switch value {
            case .null: return .leaf(.null)
            case .bool(let b): return .leaf(.bool(b))
            case .int(let i): return .leaf(.int(i))
            case .double(let d): return .leaf(.double(d))
            case .string(let s): return .leaf(.string(s))
            case .array(let a): return .array(a)
            case .object(let o):
                let keys = o.keys.sorted(by: OrderedJSON.keyPrecedes)
                return .object(keys: keys, values: keys.map { o[$0]! })
            }
        }, array: { .array($0) }, object: { keys, values in
            .object(zip(keys, values).map { Member($0, $1) })
        })
    }

    /// The value without its order (a repeated or canonically equal key keeps
    /// the last value).
    public var json: JSONValue {
        OrderedJSON.convert(self, read: { (value: OrderedJSON) -> Node<OrderedJSON, JSONValue> in
            switch value {
            case .null: return .leaf(.null)
            case .bool(let b): return .leaf(.bool(b))
            case .int(let i): return .leaf(.int(i))
            case .double(let d): return .leaf(.double(d))
            case .string(let s): return .leaf(.string(s))
            case .array(let a): return .array(a)
            case .object(let members): return .object(keys: members.map(\.key), values: members.map(\.value))
            }
        }, array: { .array($0) }, object: { keys, values in
            .object(JSONObject(zip(keys, values), uniquingKeysWith: { _, last in last }))
        })
    }

    private enum Node<From, To> {
        case leaf(To)
        case array([From])
        case object(keys: [String], values: [From])
    }

    /// A container `convert` has not finished (`keys` nil: an array).
    private struct Open<From, To> {
        var keys: [String]?
        var values: [From]
        var built: [To] = []
    }

    /// One JSON tree into another, children first. Like the reader and the
    /// writer it keeps the open containers in an array, not on the call stack:
    /// a Darwin secondary thread has 512 KB, too little for the deepest value
    /// `parse` reads.
    private static func convert<From, To>(
        _ root: From, read: (From) -> Node<From, To>, array: ([To]) -> To, object: ([String], [To]) -> To
    ) -> To {
        var open: [Open<From, To>] = []
        var next = root
        while true {
            var done: To
            switch read(next) {
            case .leaf(let leaf): done = leaf
            case .array(let values):
                if let first = values.first { open.append(Open(keys: nil, values: values)); next = first; continue }
                done = array([])
            case .object(let keys, let values):
                if let first = values.first { open.append(Open(keys: keys, values: values)); next = first; continue }
                done = object([], [])
            }
            // Hand the finished value up, closing every container it completes.
            while true {
                guard !open.isEmpty else { return done }
                let top = open.count - 1
                open[top].built.append(done)
                if open[top].built.count < open[top].values.count {
                    next = open[top].values[open[top].built.count]
                    break
                }
                let full = open.removeLast()
                done = if let keys = full.keys { object(keys, full.built) } else { array(full.built) }
            }
        }
    }

    /// An object's member by key (code units, as JS reads `o[key]`); nil for
    /// a missing key or a value that is not an object.
    public subscript(key: String) -> OrderedJSON? {
        guard case .object(let members) = self else { return nil }
        return members.last(where: { $0.key.utf8.elementsEqual(key.utf8) })?.value
    }

    // MARK: Writing

    /// JS `JSON.stringify(value, null, indent)`: compact for `indent <= 0`,
    /// else each member and element on its own line under `min(indent, 10)`
    /// spaces per level (`"key": value`; `[]` and `{}` stay empty). Strings
    /// escape `"`, `\` and the C0 controls (`\b \f \n \r \t`, the rest as
    /// `\u00xx`); `/`, DEL, U+2028 and all other non-ASCII are written raw.
    /// A `.double` is `jsNumberString` (a non-finite one `null`); an `.int`
    /// its exact digits: JS's text up to 2^53, and past it the one deliberate
    /// difference, an integer literal JS would round (a `.int` built in Swift
    /// past 2^53 prints exactly too; a `.double` prints as JS prints it).
    public func stringify(indent: Int = 0) -> String {
        var out = ""
        let gap = String(repeating: " ", count: max(0, min(indent, 10)))
        // The containers still open are kept here, not on the call stack: a
        // Darwin secondary thread has 512 KB, too little for a deep value.
        var open: [(container: OrderedJSON, next: Int)] = []
        var current: OrderedJSON? = self
        while true {
            if let value = current {
                current = nil
                switch value {
                case .null: out += "null"
                case .bool(let b): out += b ? "true" : "false"
                case .int(let i): out += String(i)
                case .double(let d): out += d.isFinite ? jsNumberString(d) : "null"
                case .string(let s): OrderedJSON.quote(s, into: &out)
                case .array(let elements):
                    out += "["
                    if elements.isEmpty { out += "]" } else { open.append((value, 0)) }
                case .object(let members):
                    out += "{"
                    if members.isEmpty { out += "}" } else { open.append((value, 0)) }
                }
            }
            guard let (container, next) = open.last else { return out }
            let count: Int, close: String
            switch container {
            case .array(let elements): (count, close) = (elements.count, "]")
            case .object(let members): (count, close) = (members.count, "}")
            default: return out
            }
            if next == count {
                open.removeLast()
                newline(open.count)
                out += close
                continue
            }
            if next > 0 { out += "," }
            newline(open.count)
            open[open.count - 1].next = next + 1
            switch container {
            case .array(let elements): current = elements[next]
            case .object(let members):
                OrderedJSON.quote(members[next].key, into: &out)
                out += gap.isEmpty ? ":" : ": "
                current = members[next].value
            default: break
            }
        }

        func newline(_ level: Int) {
            guard !gap.isEmpty else { return }
            out += "\n"
            for _ in 0..<level { out += gap }
        }
    }

    /// ECMAScript QuoteJSONString (a Swift string holds no lone surrogate, so
    /// none is escaped).
    static func quote(_ s: String, into out: inout String) {
        out += "\""
        for scalar in s.unicodeScalars {
            switch scalar.value {
            case 0x22: out += "\\\""
            case 0x5C: out += "\\\\"
            case 0x08: out += "\\b"
            case 0x0C: out += "\\f"
            case 0x0A: out += "\\n"
            case 0x0D: out += "\\r"
            case 0x09: out += "\\t"
            case 0x00..<0x20:
                let hex = String(scalar.value, radix: 16)
                out += "\\u" + String(repeating: "0", count: 4 - hex.count) + hex
            default: out.unicodeScalars.append(scalar)
            }
        }
        out += "\""
    }

    // MARK: Key order

    /// A canonical array index's value (`"0"`…`"4294967294"`), else nil.
    static func arrayIndex(_ key: String) -> UInt32? {
        // Almost every key is a word.
        guard let first = key.utf8.first, first >= 0x30, first <= 0x39 else { return nil }
        let bytes = Array(key.utf8)
        guard bytes.count <= 10, bytes.allSatisfy({ $0 >= 0x30 && $0 <= 0x39 }) else { return nil }
        if bytes.count > 1 && bytes[0] == 0x30 { return nil }
        let value = bytes.reduce(UInt64(0)) { $0 * 10 + UInt64($1 - 0x30) }
        return value <= 4_294_967_294 ? UInt32(value) : nil
    }

    /// The fixed order of an unordered object's keys: array indices ascending
    /// first, then UTF-16 code-unit order.
    static func keyPrecedes(_ a: String, _ b: String) -> Bool {
        switch (arrayIndex(a), arrayIndex(b)) {
        case let (x?, y?): return x < y
        case (.some, nil): return true
        case (nil, .some): return false
        case (nil, nil): return a.utf16.lexicographicallyPrecedes(b.utf16)
        }
    }

    /// Parsed members (first-occurrence order, last value) into JS order:
    /// the array indices pulled to the front, ascending; the rest kept.
    static func jsOrdered(_ members: [Member]) -> [Member] {
        guard members.contains(where: { arrayIndex($0.key) != nil }) else { return members }
        let indexed = members.compactMap { m in arrayIndex(m.key).map { ($0, m) } }
        let rest = members.filter { arrayIndex($0.key) == nil }
        return indexed.sorted { $0.0 < $1.0 }.map(\.1) + rest
    }
}

// MARK: - The reader

private struct Reader {
    let bytes: [UInt8]
    let maxDepth: Int
    var at = 0

    func fail(_ message: String) -> OrderedJSON.ParseError {
        OrderedJSON.ParseError(offset: at, message: message)
    }

    var peek: UInt8? { at < bytes.count ? bytes[at] : nil }

    mutating func skipSpace() {
        while let b = peek, b == 0x20 || b == 0x09 || b == 0x0A || b == 0x0D { at += 1 }
    }

    /// A container still open: an object with the member name its next value
    /// goes under (`key`), or an array (`key` nil).
    private struct Frame {
        var key: String?
        var members: [OrderedJSON.Member] = []
        /// Where each member is, once there are too many to look through: a
        /// record has a dozen, and there are thousands of records.
        var position: [CodeUnits: Int] = [:]
        var elements: [OrderedJSON] = []

        private static let few = 24

        mutating func add(_ value: OrderedJSON) {
            guard let key else { return elements.append(value) }
            if let i = place(of: key) {
                members[i].value = value
                return
            }
            if !position.isEmpty { position[CodeUnits(key)] = members.count }
            members.append(OrderedJSON.Member(key, value))
            if members.count == Frame.few {
                for (i, member) in members.enumerated() { position[CodeUnits(member.key)] = i }
            }
        }

        private func place(of key: String) -> Int? {
            position.isEmpty ? members.firstIndex { JSText.utf8Equal($0.key, key) } : position[CodeUnits(key)]
        }
    }

    /// One value. The open containers are kept in `frames`, never on the call
    /// stack: a secondary thread has 512 KB on Darwin, and one call per level
    /// overran it well before `maxDepth`. They are changed in place: taking a
    /// container out to add to it would copy it for every value it holds.
    mutating func value() throws -> OrderedJSON {
        var frames: [Frame] = []
        next: while true {
            guard frames.count < maxDepth else { throw fail("Nesting deeper than \(maxDepth)") }
            guard let b = peek else { throw fail("Unexpected end of input") }
            var done: OrderedJSON
            switch b {
            case UInt8(ascii: "{"):
                at += 1
                skipSpace()
                if peek == UInt8(ascii: "}") {
                    at += 1
                    done = .object([])
                } else {
                    frames.append(Frame(key: try memberName()))
                    continue next
                }
            case UInt8(ascii: "["):
                at += 1
                skipSpace()
                if peek == UInt8(ascii: "]") {
                    at += 1
                    done = .array([])
                } else {
                    frames.append(Frame())
                    continue next
                }
            case UInt8(ascii: "\""): done = .string(try string())
            case UInt8(ascii: "t"): try literal("true"); done = .bool(true)
            case UInt8(ascii: "f"): try literal("false"); done = .bool(false)
            case UInt8(ascii: "n"): try literal("null"); done = .null
            case UInt8(ascii: "-"), UInt8(ascii: "0")...UInt8(ascii: "9"): done = try number()
            default: throw fail("Unexpected character")
            }
            // `done` goes into the innermost open container; one that closes
            // here is the next `done`.
            while !frames.isEmpty {
                let top = frames.count - 1, isObject = frames[top].key != nil
                skipSpace()
                frames[top].add(done)
                switch peek {
                case UInt8(ascii: ","):
                    at += 1
                    skipSpace()
                    if isObject { frames[top].key = try memberName() }
                    continue next
                case UInt8(ascii: "}") where isObject:
                    at += 1
                    done = .object(OrderedJSON.jsOrdered(frames.removeLast().members))
                case UInt8(ascii: "]") where !isObject:
                    at += 1
                    done = .array(frames.removeLast().elements)
                default: throw fail(isObject ? "Expected ',' or '}'" : "Expected ',' or ']'")
                }
            }
            return done
        }
    }

    /// `"name" :`, up to its value.
    mutating func memberName() throws -> String {
        guard peek == UInt8(ascii: "\"") else { throw fail("Expected a member name") }
        let key = try string()
        skipSpace()
        guard peek == UInt8(ascii: ":") else { throw fail("Expected ':'") }
        at += 1
        skipSpace()
        return key
    }

    mutating func literal(_ word: String) throws {
        let expected = Array(word.utf8)
        let count = expected.count
        guard at + count <= bytes.count, bytes[at..<(at + count)].elementsEqual(expected) else {
            throw fail("Unexpected token")
        }
        at += count
    }

    mutating func string() throws -> String {
        at += 1   // opening quote
        // Few strings hold an escape: up to one, the bytes are the text.
        let start = at
        while let b = peek, b != UInt8(ascii: "\""), b != UInt8(ascii: "\\"), b >= 0x20 { at += 1 }
        if peek == UInt8(ascii: "\"") {
            at += 1
            return String(decoding: bytes[start..<(at - 1)], as: UTF8.self)
        }
        var buffer = Array(bytes[start..<at])
        while true {
            guard let b = peek else { throw fail("Unterminated string") }
            switch b {
            case UInt8(ascii: "\""):
                at += 1
                return String(decoding: buffer, as: UTF8.self)
            case UInt8(ascii: "\\"):
                at += 1
                guard let e = peek else { throw fail("Unterminated string") }
                at += 1
                switch e {
                case UInt8(ascii: "\""): buffer.append(0x22)
                case UInt8(ascii: "\\"): buffer.append(0x5C)
                case UInt8(ascii: "/"): buffer.append(0x2F)
                case UInt8(ascii: "b"): buffer.append(0x08)
                case UInt8(ascii: "f"): buffer.append(0x0C)
                case UInt8(ascii: "n"): buffer.append(0x0A)
                case UInt8(ascii: "r"): buffer.append(0x0D)
                case UInt8(ascii: "t"): buffer.append(0x09)
                case UInt8(ascii: "u"):
                    let unit = try hex4()
                    var scalar = Unicode.Scalar(unit)
                    if (0xD800...0xDBFF).contains(unit), bytes.count >= at + 6,
                       bytes[at] == UInt8(ascii: "\\"), bytes[at + 1] == UInt8(ascii: "u") {
                        let mark = at
                        at += 2
                        let low = try hex4()
                        if (0xDC00...0xDFFF).contains(low) {
                            scalar = Unicode.Scalar(0x10000 + ((UInt32(unit) - 0xD800) << 10) + (UInt32(low) - 0xDC00))
                        } else {
                            at = mark   // the next escape is read on its own
                        }
                    }
                    buffer.append(contentsOf: String(scalar ?? "\u{FFFD}").utf8)
                default:
                    at -= 1
                    throw fail("Bad escape")
                }
            case 0x00..<0x20:
                throw fail("Control character in a string")
            default:
                buffer.append(b)
                at += 1
            }
        }
    }

    mutating func hex4() throws -> UInt16 {
        guard at + 4 <= bytes.count else { throw fail("Bad \\u escape") }
        var unit: UInt16 = 0
        for b in bytes[at..<(at + 4)] {
            let digit: UInt8
            switch b {
            case 0x30...0x39: digit = b - 0x30
            case 0x41...0x46: digit = b - 0x41 + 10
            case 0x61...0x66: digit = b - 0x61 + 10
            default: throw fail("Bad \\u escape")
            }
            unit = unit << 4 | UInt16(digit)
        }
        at += 4
        return unit
    }

    /// `-? (0 | [1-9][0-9]*) (. [0-9]+)? ([eE] [+-]? [0-9]+)?`
    mutating func number() throws -> OrderedJSON {
        let start = at
        func digits() -> Int {
            let from = at
            while let b = peek, b >= 0x30 && b <= 0x39 { at += 1 }
            return at - from
        }
        if peek == UInt8(ascii: "-") { at += 1 }
        if peek == UInt8(ascii: "0") {
            at += 1
        } else if digits() == 0 {
            throw fail("Bad number")
        }
        var integral = true
        if peek == UInt8(ascii: ".") {
            integral = false
            at += 1
            guard digits() > 0 else { throw fail("Bad number") }
        }
        if peek == UInt8(ascii: "e") || peek == UInt8(ascii: "E") {
            integral = false
            at += 1
            if peek == UInt8(ascii: "+") || peek == UInt8(ascii: "-") { at += 1 }
            guard digits() > 0 else { throw fail("Bad number") }
        }
        let text = String(decoding: bytes[start..<at], as: UTF8.self)
        if integral, let i = Int(text) { return .int(i) }
        guard let d = Double(text) else { throw fail("Bad number") }
        if let i = JSONValue.safeInt(d) { return .int(i) }
        return .double(d)
    }
}
