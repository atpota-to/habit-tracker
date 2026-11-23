// JSON text to a value and back (00 §3.1, 01 §4.2): `TrackerJSON`, and the
// reader and writer behind it and behind `OrderedJSON`.
//
// The reader and the writer are this package's own, for three reasons.
// Foundation has no parser that keeps the order of an object's keys, which
// `OrderedJSON` is for. `JSONDecoder` can only be asked for a value kind by
// kind, which costs ten times a single pass over a snapshot. And both must
// treat a number the same way on Linux and on Apple platforms, which a type
// that forgets whether it was written `1` or `1.5` (`NSNumber`, behind
// `JSONSerialization`) cannot promise.
//
// HOW A NUMBER BECOMES `.int` OR `.double` (00 A2, C-2). The reader decides
// from the digits of the text and never from a decoded type:
//
// 1. Digits only (`15`, `-3`): read straight into an `Int`, digit by digit.
//    It never passes through a `Double`, so every digit is kept up to
//    `Int.max`.
// 2. A fraction or an exponent that still spells a whole number an `Int`
//    holds (`1.0`, `1e2`, `9007199254740993.0`): that whole number, exactly,
//    worked out from the digits. atproto has no float type, so this is the
//    same value as the one written without the fraction.
// 3. Anything else (`1.5`, `1e21`, `9223372036854775808`): the nearest
//    double to the exact decimal, which is what `JSON.parse` holds. If that
//    double is a whole number an `Int` holds (`7.0000000000000001`), it is
//    `.int`; otherwise `.double`.
//
// So `.double` only ever holds a number with a fraction or one past `Int`.
//
// `JSONValue.init(from:)`, the `Codable` way in, comes to the same answer
// through `JSONDecoder`, which it asks for an `Int` first. Measured on Linux
// with Swift 6.4.1 (`JSONValueTests` holds the agreement), the two agree on
// every whole number written as digits, on every number below 2^53, and on
// every number as `JSON.stringify` writes it, which covers what this app
// and the web write. They can differ on a number of 2^53 or more that is
// written with a fraction or an exponent, which no JS writes: there
// `JSONDecoder` cuts a fraction off (`9007199254740993.5` is
// 9007199254740993 to it, and 9007199254740994 to JS and to this reader),
// and it does not see `9223372036854775807.0` as a whole number. And it
// refuses a number past the largest double.
//
// The writer keeps the difference: an `.int` is written as its digits, a
// `.double` as JavaScript writes the number (`1.5`, `1e+21`).

import Foundation

/// The package's one JSON configuration: request bodies, replies, the outbox
/// log and the snapshot all go through it (it absorbs 03's `JSONBody`).
public enum TrackerJSON {
    /// How many lists and objects may sit inside one another in a text,
    /// the outermost counted: `decode`, `OrderedJSON.parse` and `JSONValue`'s
    /// `Codable` all refuse one more.
    ///
    /// The readers here keep their own stack, but what is done with a value
    /// afterwards goes down the machine's, a few frames for each level: it
    /// is compared, hashed, written, built by a `JSONDecoder` and handed to
    /// a `JSONEncoder`. Those two cost the most: 3 KB a level in a release
    /// build and 4 KB in a debug one, measured on Linux. Every thread of an
    /// iPhone but the main one has 512 KB of stack. `JSON.parse` has no
    /// limit to copy, so this one is the package's own: at 64 levels the
    /// costliest path takes 192 KB of that stack in a release build and
    /// 244 KB in a debug one. A record of this app with every key set nests
    /// 6 deep, and the deepest file committed here 12.
    ///
    /// The limit is on a text. A value read near it and put inside
    /// something else (a record inside a snapshot) can pass it: `encode`
    /// still writes that value, and no reader here reads the text back.
    public static let maxDepth = 64

    /// What every reader says of a text nested deeper than `maxDepth`.
    static let tooDeep = "Lists and objects nested more than \(maxDepth) deep."

    /// A new encoder for `Codable` types. `/` is not escaped, as
    /// `JSON.stringify` does not escape it. Tests add `.sortedKeys`.
    public static var encoder: JSONEncoder {
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.withoutEscapingSlashes]
        return encoder
    }

    /// A new decoder for `Codable` types.
    public static var decoder: JSONDecoder {
        JSONDecoder()
    }

    /// The value as compact JSON text, UTF-8.
    ///
    /// The same value always gives the same bytes: an object's keys are
    /// written in the order `OrderedJSON(value)` puts them in (array-index
    /// keys in number order, then the rest by UTF-16 code unit), where a
    /// `JSONEncoder` writes them in the dictionary's order of the moment.
    /// The PDS does not care (it stores DAG-CBOR); tests and logs do.
    ///
    /// An `.int` is written as its digits, every one of them. A `.double` is
    /// written as `JSON.stringify` writes the number, so NaN and the
    /// infinities are `null`. Strings are written as `JSON.stringify` writes
    /// them: `/` and everything past ASCII as they are.
    ///
    /// It does not throw today; `throws` is the declared shape (00 §3.1).
    public static func encode(_ value: JSONValue) throws -> Data {
        var writer = JSONWriter()
        writer.write(value)
        return Data(writer.bytes)
    }

    /// The value a JSON text spells (RFC 8259, UTF-8), read in one pass.
    ///
    /// It reads what `JSON.parse` reads and refuses what it refuses. That
    /// includes a comma before a closing bracket and a NUL between tokens,
    /// both of which Foundation's `JSONDecoder` reads on Linux. The
    /// differences from `JSON.parse`, each on purpose:
    /// - a number is `.int` or `.double` by the rules at the top of this
    ///   file, and a number past the largest double is an infinity (as in
    ///   JS; `JSONDecoder` refuses it);
    /// - a key written twice keeps its last value, as in JS (`JSONDecoder`
    ///   keeps the first). Two keys that are one `String` to Swift (`"é"`
    ///   and `"e"` + U+0301) are one key of the dictionary, in the spelling
    ///   written first and with the value written last, where JS has two;
    ///   `OrderedJSON.parse` keeps both;
    /// - half of a surrogate pair written as an escape (`"\ud83d"`) and
    ///   bytes that are not UTF-8 inside a string become U+FFFD, which is
    ///   what JS makes of them when it writes the string out;
    /// - a UTF-8 byte order mark at the very start is skipped, as
    ///   `response.json()` skips it;
    /// - lists and objects may be nested `maxDepth` deep and no deeper, so
    ///   that no text can exhaust the stack later, when the value is
    ///   compared, hashed, written or encoded.
    ///
    /// - Throws: `JSONSyntaxError` when the text is not JSON.
    public static func decode(_ data: Data) throws -> JSONValue {
        try JSONReader<JSONValue>.read(data)
    }
}

/// Why a text is not JSON, and where.
public struct JSONSyntaxError: Error, Sendable, Hashable, CustomStringConvertible {
    public enum Problem: String, Sendable, Hashable, CaseIterable {
        /// The text stops inside a value, or holds no value at all.
        case endOfText = "the text ends before the value does"
        /// A byte that cannot stand where it is, text after the value
        /// included.
        case unexpectedCharacter = "a character that cannot be there"
        /// A number JSON does not allow: `01`, `1.`, `1e`.
        case badNumber = "a number JSON does not allow"
        /// A backslash before something that is not an escape, or `\u`
        /// without four hex digits.
        case badEscape = "an escape JSON does not have"
        /// A character below U+0020 written as it is inside a string.
        case controlCharacter = "a control character inside a string"
        /// More than `TrackerJSON.maxDepth` lists and objects inside one
        /// another.
        case tooDeep = "lists and objects nested more than 64 deep"
    }

    public let problem: Problem
    /// The offset, in bytes, of the byte that could not be read. The length
    /// of the text when it ended too early.
    public let offset: Int

    public init(_ problem: Problem, at offset: Int) {
        self.problem = problem
        self.offset = offset
    }

    public var description: String {
        "Not JSON: \(problem.rawValue), at byte \(offset)."
    }
}

// MARK: - What the reader builds

/// The two trees the reader can build: `JSONValue` and `OrderedJSON`. The
/// enum cases of each are the first six requirements.
protocol JSONTree {
    /// An object while its members are still being read.
    associatedtype Members

    static var null: Self { get }
    static func bool(_ value: Bool) -> Self
    static func int(_ value: Int) -> Self
    static func double(_ value: Double) -> Self
    static func string(_ value: String) -> Self
    static func array(_ items: [Self]) -> Self

    static func noMembers() -> Members
    /// One more `key: value` of the text, in the text's order. A key that
    /// was there already takes the new value.
    static func add(_ key: String, _ value: Self, to members: inout Members)
    static func object(closing members: Members) -> Self
}

extension JSONValue: JSONTree {
    static func noMembers() -> JSONObject {
        [:]
    }

    static func add(_ key: String, _ value: JSONValue, to members: inout JSONObject) {
        members[key] = value
    }

    static func object(closing members: JSONObject) -> JSONValue {
        .object(members)
    }
}

// MARK: - The reader

/// An RFC 8259 parser over UTF-8 bytes, building either tree in one pass.
///
/// It keeps its own stack of the lists and objects it is inside, so the
/// machine's stack does not grow with the text's nesting.
struct JSONReader<Tree: JSONTree> {
    static var maxDepth: Int { TrackerJSON.maxDepth }

    static func read(_ data: Data) throws -> Tree {
        try data.withUnsafeBytes { raw in
            var reader = JSONReader(bytes: raw.bindMemory(to: UInt8.self))
            return try reader.document()
        }
    }

    private let bytes: UnsafeBufferPointer<UInt8>
    private var index = 0

    private init(bytes: UnsafeBufferPointer<UInt8>) {
        self.bytes = bytes
    }

    /// A list or an object that is still open.
    private struct Frame {
        var isObject: Bool
        var items: [Tree] = []
        var members = Tree.noMembers()
        /// The key whose value is being read.
        var key = ""
    }

    private func failure(_ problem: JSONSyntaxError.Problem) -> JSONSyntaxError {
        JSONSyntaxError(problem, at: index)
    }

    /// `endOfText` when nothing is left, else `problem`.
    private func failureHere(_ problem: JSONSyntaxError.Problem) -> JSONSyntaxError {
        failure(index < bytes.count ? problem : .endOfText)
    }

    private mutating func document() throws -> Tree {
        if bytes.count >= 3, bytes[0] == 0xEF, bytes[1] == 0xBB, bytes[2] == 0xBF { index = 3 }
        var stack: [Frame] = []

        while true {
            // A value starts here.
            skipSpace()
            guard index < bytes.count else { throw failure(.endOfText) }
            var value: Tree
            switch bytes[index] {
            case UInt8(ascii: "{"):
                guard stack.count < Self.maxDepth else { throw failure(.tooDeep) }
                index += 1
                skipSpace()
                if index < bytes.count, bytes[index] == UInt8(ascii: "}") {
                    index += 1
                    value = Tree.object(closing: Tree.noMembers())
                } else {
                    var frame = Frame(isObject: true)
                    frame.key = try key()
                    stack.append(frame)
                    continue
                }
            case UInt8(ascii: "["):
                guard stack.count < Self.maxDepth else { throw failure(.tooDeep) }
                index += 1
                skipSpace()
                if index < bytes.count, bytes[index] == UInt8(ascii: "]") {
                    index += 1
                    value = Tree.array([])
                } else {
                    stack.append(Frame(isObject: false))
                    continue
                }
            case UInt8(ascii: "\""):
                value = Tree.string(try string())
            case UInt8(ascii: "-"), UInt8(ascii: "0")...UInt8(ascii: "9"):
                value = try number()
            case UInt8(ascii: "t"):
                try word("true")
                value = Tree.bool(true)
            case UInt8(ascii: "f"):
                try word("false")
                value = Tree.bool(false)
            case UInt8(ascii: "n"):
                try word("null")
                value = Tree.null
            default:
                throw failure(.unexpectedCharacter)
            }

            // The value is whole. It goes into the list or object it sits
            // in, and that one, when this closes it, into the next one out.
            while true {
                skipSpace()
                guard !stack.isEmpty else {
                    guard index == bytes.count else { throw failure(.unexpectedCharacter) }
                    return value
                }
                guard index < bytes.count else { throw failure(.endOfText) }
                let byte = bytes[index]
                let top = stack.count - 1
                if stack[top].isObject {
                    // The key is read out on a line of its own. Read inside
                    // the call, it comes with a copy of the whole frame that
                    // lives until the call returns, so `members` has a
                    // second owner while it is written to, and every member
                    // copies the object read so far.
                    let name = stack[top].key
                    Tree.add(name, value, to: &stack[top].members)
                    if byte == UInt8(ascii: ",") {
                        index += 1
                        skipSpace()
                        stack[top].key = try key()
                        break
                    }
                    guard byte == UInt8(ascii: "}") else { throw failure(.unexpectedCharacter) }
                    index += 1
                    value = Tree.object(closing: stack.removeLast().members)
                } else {
                    stack[top].items.append(value)
                    if byte == UInt8(ascii: ",") {
                        index += 1
                        break
                    }
                    guard byte == UInt8(ascii: "]") else { throw failure(.unexpectedCharacter) }
                    index += 1
                    value = Tree.array(stack.removeLast().items)
                }
            }
        }
    }

    /// The four characters JSON allows between tokens. Not U+000B, U+000C,
    /// U+00A0 or any other space.
    private mutating func skipSpace() {
        while index < bytes.count {
            switch bytes[index] {
            case 0x20, 0x09, 0x0A, 0x0D: index += 1
            default: return
            }
        }
    }

    private mutating func word(_ text: StaticString) throws {
        let count = text.utf8CodeUnitCount
        for offset in 0..<count {
            guard index + offset < bytes.count else {
                index = bytes.count
                throw failure(.endOfText)
            }
            guard bytes[index + offset] == text.utf8Start[offset] else {
                index += offset
                throw failure(.unexpectedCharacter)
            }
        }
        index += count
    }

    /// A member's key and the colon after it.
    private mutating func key() throws -> String {
        guard index < bytes.count, bytes[index] == UInt8(ascii: "\"") else { throw failureHere(.unexpectedCharacter) }
        let key = try string()
        skipSpace()
        guard index < bytes.count, bytes[index] == UInt8(ascii: ":") else { throw failureHere(.unexpectedCharacter) }
        index += 1
        return key
    }

    // MARK: Strings

    /// The string that opens at `index`.
    private mutating func string() throws -> String {
        index += 1
        let start = index
        // Most strings have no escape: one look at each byte, one copy.
        scan: while index < bytes.count {
            switch bytes[index] {
            case UInt8(ascii: "\""):
                let text = String(decoding: UnsafeBufferPointer(rebasing: bytes[start..<index]), as: UTF8.self)
                index += 1
                return text
            case UInt8(ascii: "\\"):
                break scan
            case 0..<0x20:
                throw failure(.controlCharacter)
            default:
                index += 1
            }
        }

        var text = [UInt8](UnsafeBufferPointer(rebasing: bytes[start..<index]))
        while index < bytes.count {
            let byte = bytes[index]
            switch byte {
            case UInt8(ascii: "\""):
                index += 1
                // `String(decoding:)` puts U+FFFD where the bytes are not UTF-8.
                return String(decoding: text, as: UTF8.self)
            case UInt8(ascii: "\\"):
                index += 1
                guard index < bytes.count else { throw failure(.endOfText) }
                let escape = bytes[index]
                switch escape {
                case UInt8(ascii: "\""), UInt8(ascii: "\\"), UInt8(ascii: "/"): text.append(escape)
                case UInt8(ascii: "b"): text.append(0x08)
                case UInt8(ascii: "f"): text.append(0x0C)
                case UInt8(ascii: "n"): text.append(0x0A)
                case UInt8(ascii: "r"): text.append(0x0D)
                case UInt8(ascii: "t"): text.append(0x09)
                case UInt8(ascii: "u"):
                    index += 1
                    Self.appendUTF8(try escapedScalar(), to: &text)
                    continue
                default:
                    throw failure(.badEscape)
                }
                index += 1
            case 0..<0x20:
                throw failure(.controlCharacter)
            default:
                text.append(byte)
                index += 1
            }
        }
        throw failure(.endOfText)
    }

    /// The code point of a `\uXXXX` whose four digits start at `index`, or
    /// of two of them when they are a surrogate pair. Half a pair on its own
    /// is U+FFFD: JS keeps the half in the string, but UTF-8 has no way to
    /// write it, and a Swift `String` no way to hold it.
    private mutating func escapedScalar() throws -> UInt32 {
        let unit = try fourHexDigits()
        switch unit {
        case 0xD800...0xDBFF:
            guard index + 1 < bytes.count, bytes[index] == UInt8(ascii: "\\"), bytes[index + 1] == UInt8(ascii: "u") else { return 0xFFFD }
            let after = index
            index += 2
            let low = try fourHexDigits()
            guard (0xDC00...0xDFFF).contains(low) else {
                // Not the other half: that escape is read again, on its own.
                index = after
                return 0xFFFD
            }
            return 0x10000 + ((unit - 0xD800) << 10) + (low - 0xDC00)
        case 0xDC00...0xDFFF:
            return 0xFFFD
        default:
            return unit
        }
    }

    private mutating func fourHexDigits() throws -> UInt32 {
        var unit: UInt32 = 0
        for _ in 0..<4 {
            guard index < bytes.count else { throw failure(.endOfText) }
            let byte = bytes[index]
            let digit: UInt8
            switch byte {
            case UInt8(ascii: "0")...UInt8(ascii: "9"): digit = byte - UInt8(ascii: "0")
            case UInt8(ascii: "a")...UInt8(ascii: "f"): digit = byte - UInt8(ascii: "a") + 10
            case UInt8(ascii: "A")...UInt8(ascii: "F"): digit = byte - UInt8(ascii: "A") + 10
            default: throw failure(.badEscape)
            }
            unit = unit << 4 | UInt32(digit)
            index += 1
        }
        return unit
    }

    /// `scalar` is a code point that is not a surrogate.
    private static func appendUTF8(_ scalar: UInt32, to text: inout [UInt8]) {
        switch scalar {
        case 0..<0x80:
            text.append(UInt8(scalar))
        case 0x80..<0x800:
            text.append(UInt8(0xC0 | scalar >> 6))
            text.append(UInt8(0x80 | scalar & 0x3F))
        case 0x800..<0x10000:
            text.append(UInt8(0xE0 | scalar >> 12))
            text.append(UInt8(0x80 | scalar >> 6 & 0x3F))
            text.append(UInt8(0x80 | scalar & 0x3F))
        default:
            text.append(UInt8(0xF0 | scalar >> 18))
            text.append(UInt8(0x80 | scalar >> 12 & 0x3F))
            text.append(UInt8(0x80 | scalar >> 6 & 0x3F))
            text.append(UInt8(0x80 | scalar & 0x3F))
        }
    }

    // MARK: Numbers

    private static func isDigit(_ byte: UInt8) -> Bool {
        byte >= UInt8(ascii: "0") && byte <= UInt8(ascii: "9")
    }

    /// The number that starts at `index`, as `.int` or `.double` by the
    /// rules at the top of this file.
    ///
    /// The grammar is JSON's: an optional `-`, then `0` or digits that do not
    /// start with 0, then an optional `.` and digits, then an optional `e` or
    /// `E`, sign and digits. No `+` in front, no `.5`, no `1.`, no `0x`.
    private mutating func number() throws -> Tree {
        let start = index
        let negative = bytes[index] == UInt8(ascii: "-")
        if negative { index += 1 }

        let wholeStart = index
        guard index < bytes.count, Self.isDigit(bytes[index]) else { throw failureHere(.badNumber) }
        if bytes[index] == UInt8(ascii: "0") {
            index += 1
            if index < bytes.count, Self.isDigit(bytes[index]) { throw failure(.badNumber) }    // 01
        } else {
            while index < bytes.count, Self.isDigit(bytes[index]) { index += 1 }
        }
        let wholeEnd = index

        var fractionStart = index
        var fractionEnd = index
        if index < bytes.count, bytes[index] == UInt8(ascii: ".") {
            index += 1
            fractionStart = index
            while index < bytes.count, Self.isDigit(bytes[index]) { index += 1 }
            fractionEnd = index
            guard fractionEnd > fractionStart else { throw failureHere(.badNumber) }           // 1.
        }

        var exponent = 0
        var hasExponent = false
        if index < bytes.count, bytes[index] | 0x20 == UInt8(ascii: "e") {
            hasExponent = true
            index += 1
            var down = false
            if index < bytes.count, bytes[index] == UInt8(ascii: "+") || bytes[index] == UInt8(ascii: "-") {
                down = bytes[index] == UInt8(ascii: "-")
                index += 1
            }
            guard index < bytes.count, Self.isDigit(bytes[index]) else { throw failureHere(.badNumber) }   // 1e, 1e+
            while index < bytes.count, Self.isDigit(bytes[index]) {
                // Held where it already decides the answer, so no run of digits overflows.
                exponent = min(exponent * 10 + Int(bytes[index] - UInt8(ascii: "0")), 1_000_000_000)
                index += 1
            }
            if down { exponent = -exponent }
        }

        // Rule 1: digits only.
        let wholeCount = wholeEnd - wholeStart
        if fractionEnd == fractionStart, !hasExponent,
           let value = wholeNumber(digits: wholeCount, tens: 0, negative: negative, wholeStart: wholeStart, wholeCount: wholeCount, fractionStart: fractionStart) {
            return Tree.int(value)
        }

        // The number is digits * 10^tens, the digits being those of the
        // whole part and the fraction from the first that is not 0 to the
        // last that is not 0.
        let count = wholeCount + (fractionEnd - fractionStart)
        func digit(_ position: Int) -> UInt8 {
            (position < wholeCount ? bytes[wholeStart + position] : bytes[fractionStart + position - wholeCount]) - UInt8(ascii: "0")
        }
        var first = 0
        while first < count, digit(first) == 0 { first += 1 }
        guard first < count else { return Tree.int(0) }                                         // 0.0, -0, 0e5
        var last = count - 1
        while digit(last) == 0 { last -= 1 }
        let significant = last - first + 1
        let tens = exponent - (fractionEnd - fractionStart) + (count - 1 - last)

        // Rule 2: a whole number an Int holds, however it is written.
        if tens >= 0, significant + tens <= 19,
           let value = wholeNumber(digits: significant, tens: tens, negative: negative, wholeStart: wholeStart, wholeCount: wholeCount,
                                   fractionStart: fractionStart, from: first) {
            return Tree.int(value)
        }

        // Rule 3: the nearest double. Up to 15 digits and 10^22 are doubles
        // exactly, so one multiplication or division rounds once, correctly.
        // Past that, the exact decimal is rounded in whole-number arithmetic
        // (`jsStringToNumber`, which reads every JSON number as JS does).
        let magnitude: Double
        if significant <= 15, abs(tens) <= 22 {
            var mantissa: Double = 0
            for position in first...last { mantissa = mantissa * 10 + Double(digit(position)) }
            magnitude = tens >= 0 ? mantissa * powersOfTen[tens] : mantissa / powersOfTen[-tens]
        } else {
            let literal = String(decoding: UnsafeBufferPointer(rebasing: bytes[(negative ? start + 1 : start)..<index]), as: UTF8.self)
            magnitude = jsStringToNumber(literal)
        }
        let value = negative ? -magnitude : magnitude
        if let whole = Int(exactly: value) { return Tree.int(whole) }
        return Tree.double(value)
    }

    /// `digits` digits, from position `from` of the whole part and the
    /// fraction taken as one run, times `10^tens`: the `Int` they spell, or
    /// nil when an `Int` does not hold it.
    private func wholeNumber(digits: Int, tens: Int, negative: Bool, wholeStart: Int, wholeCount: Int, fractionStart: Int,
                             from first: Int = 0) -> Int? {
        // Counted downward, so that Int.min, which has no positive twin, is reached.
        var value = 0
        for position in first..<(first + digits) {
            let byte = position < wholeCount ? bytes[wholeStart + position] : bytes[fractionStart + position - wholeCount]
            let (tenfold, overflowed) = value.multipliedReportingOverflow(by: 10)
            let (next, underflowed) = tenfold.subtractingReportingOverflow(Int(byte - UInt8(ascii: "0")))
            if overflowed || underflowed { return nil }
            value = next
        }
        for _ in 0..<tens {
            let (tenfold, overflowed) = value.multipliedReportingOverflow(by: 10)
            if overflowed { return nil }
            value = tenfold
        }
        if negative { return value }
        return value == .min ? nil : -value
    }
}

/// 10^0 to 10^22: the powers of ten a double holds exactly.
private let powersOfTen: [Double] = [
    1, 1e1, 1e2, 1e3, 1e4, 1e5, 1e6, 1e7, 1e8, 1e9, 1e10, 1e11, 1e12, 1e13, 1e14, 1e15, 1e16, 1e17, 1e18, 1e19, 1e20, 1e21, 1e22,
]

// MARK: - The writer

/// Writes JSON text as `JSON.stringify` writes it.
struct JSONWriter {
    private(set) var bytes: [UInt8] = []

    /// Compact text, an object's keys in `OrderedJSON.keyPrecedes` order.
    mutating func write(_ value: JSONValue) {
        switch value {
        case .null: literal("null")
        case .bool(let flag): literal(flag ? "true" : "false")
        case .int(let number): digits(of: number)
        case .double(let number): double(number)
        case .string(let text): quoted(text)
        case .array(let items):
            bytes.append(UInt8(ascii: "["))
            for (position, item) in items.enumerated() {
                if position > 0 { bytes.append(UInt8(ascii: ",")) }
                write(item)
            }
            bytes.append(UInt8(ascii: "]"))
        case .object(let members):
            bytes.append(UInt8(ascii: "{"))
            var isFirst = true
            for (key, member) in members.sorted(by: { OrderedJSON.keyPrecedes($0.key, $1.key) }) {
                if !isFirst { bytes.append(UInt8(ascii: ",")) }
                isFirst = false
                quoted(key)
                bytes.append(UInt8(ascii: ":"))
                write(member)
            }
            bytes.append(UInt8(ascii: "}"))
        }
    }

    /// `JSON.stringify(value, null, gap)`: members in the order they are in.
    /// `gap` is the spaces of one level, 0 for compact text.
    mutating func write(_ value: OrderedJSON, gap: Int, level: Int = 0) {
        switch value {
        case .null: literal("null")
        case .bool(let flag): literal(flag ? "true" : "false")
        case .int(let number):
            // JS holds a whole number as a double, so past 2^53 it writes the
            // nearest one: 9007199254740993 comes out as 9007199254740992.
            if number.magnitude <= 1 << 53 { digits(of: number) } else { double(Double(number)) }
        case .double(let number): double(number)
        case .string(let text): quoted(text)
        case .array(let items):
            bytes.append(UInt8(ascii: "["))
            for (position, item) in items.enumerated() {
                if position > 0 { bytes.append(UInt8(ascii: ",")) }
                newLine(gap: gap, level: level + 1)
                write(item, gap: gap, level: level + 1)
            }
            if !items.isEmpty { newLine(gap: gap, level: level) }
            bytes.append(UInt8(ascii: "]"))
        case .object(let members):
            bytes.append(UInt8(ascii: "{"))
            for (position, member) in members.enumerated() {
                if position > 0 { bytes.append(UInt8(ascii: ",")) }
                newLine(gap: gap, level: level + 1)
                quoted(member.key)
                bytes.append(UInt8(ascii: ":"))
                if gap > 0 { bytes.append(UInt8(ascii: " ")) }
                write(member.value, gap: gap, level: level + 1)
            }
            if !members.isEmpty { newLine(gap: gap, level: level) }
            bytes.append(UInt8(ascii: "}"))
        }
    }

    private mutating func newLine(gap: Int, level: Int) {
        guard gap > 0 else { return }
        bytes.append(0x0A)
        bytes.append(contentsOf: repeatElement(UInt8(ascii: " "), count: gap * level))
    }

    private mutating func literal(_ text: StaticString) {
        bytes.append(contentsOf: UnsafeBufferPointer(start: text.utf8Start, count: text.utf8CodeUnitCount))
    }

    private mutating func digits(of number: Int) {
        bytes.append(contentsOf: String(number).utf8)
    }

    /// `JSON.stringify` of a number: `Number#toString`, and `null` for NaN
    /// and the infinities. `-0` is `0`.
    private mutating func double(_ number: Double) {
        guard number.isFinite else { return literal("null") }
        bytes.append(contentsOf: jsNumberString(number).utf8)
    }

    /// ECMA-262 QuoteJSONString: `"` and `\` behind a backslash, the short
    /// escapes for U+0008 to U+000D where JSON has one, `\u00xx` for the
    /// other characters below U+0020, and everything else as it is: `/`,
    /// U+007F, U+2028 and what is past ASCII.
    private mutating func quoted(_ text: String) {
        bytes.append(UInt8(ascii: "\""))
        var text = text
        text.withUTF8 { utf8 in
            var run = 0
            for position in 0..<utf8.count {
                let byte = utf8[position]
                if byte >= 0x20, byte != UInt8(ascii: "\""), byte != UInt8(ascii: "\\") { continue }
                bytes.append(contentsOf: UnsafeBufferPointer(rebasing: utf8[run..<position]))
                run = position + 1
                bytes.append(UInt8(ascii: "\\"))
                switch byte {
                case UInt8(ascii: "\""), UInt8(ascii: "\\"): bytes.append(byte)
                case 0x08: bytes.append(UInt8(ascii: "b"))
                case 0x09: bytes.append(UInt8(ascii: "t"))
                case 0x0A: bytes.append(UInt8(ascii: "n"))
                case 0x0C: bytes.append(UInt8(ascii: "f"))
                case 0x0D: bytes.append(UInt8(ascii: "r"))
                default:
                    let hex = Array("0123456789abcdef".utf8)
                    bytes.append(contentsOf: [UInt8(ascii: "u"), UInt8(ascii: "0"), UInt8(ascii: "0"), hex[Int(byte >> 4)], hex[Int(byte & 15)]])
                }
            }
            bytes.append(contentsOf: UnsafeBufferPointer(rebasing: utf8[run..<utf8.count]))
        }
        bytes.append(UInt8(ascii: "\""))
    }
}
