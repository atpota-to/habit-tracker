import Foundation
import Testing
import TrackerKit

/// `JSONValue` as 00 §3.1 and 01 §4.2 declare it: what K1.3 wrote the type
/// against. K1.2 adds the rest of the model's JSON vectors here.
@Suite struct JSONValueTests {
    private static func decode(_ json: String) throws -> JSONValue {
        try JSONDecoder().decode(JSONValue.self, from: Data(json.utf8))
    }

    private static func encode(_ value: JSONValue) throws -> String {
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.sortedKeys, .withoutEscapingSlashes]
        return String(decoding: try encoder.encode(value), as: UTF8.self)
    }

    /// Each kind of JSON value reads as its own case.
    @Test func decodesEachKind() throws {
        let value = try Self.decode(
            #"{"n":null,"t":true,"f":false,"i":7,"neg":-3,"zero":0,"one":1,"half":1.5,"big":1e21,"s":"x","digits":"2","a":[1,"two",null,[]],"o":{"k":0}}"#)
        let object = try #require(value.objectValue)
        #expect(object["n"] == .null)
        #expect(object["t"] == .bool(true))
        #expect(object["f"] == .bool(false))
        #expect(object["i"] == .int(7))
        #expect(object["neg"] == .int(-3))
        #expect(object["zero"] == .int(0))                 // never a Bool
        #expect(object["one"] == .int(1))
        #expect(object["half"] == .double(1.5))
        #expect(object["big"] == .double(1e21))            // past Int
        #expect(object["s"] == .string("x"))
        #expect(object["digits"] == .string("2"))          // a string stays a string
        #expect(object["a"] == .array([.int(1), .string("two"), .null, .array([])]))
        #expect(object["o"] == .object(["k": .int(0)]))
        #expect(object["missing"] == nil)
    }

    /// 01 §6.13 test 7: a whole number written with a fraction is the same
    /// atproto value, and reads as an Int.
    @Test func wholeNumbersReadAsInt() throws {
        #expect(try Self.decode("1.0") == .int(1))
        #expect(try Self.decode(#"{"value":1.0}"#) == .object(["value": .int(1)]))
        #expect(try Self.encode(try Self.decode(#"{"value":1.0}"#)) == #"{"value":1}"#)
        #expect(try Self.decode(#"{"value":1.5}"#) == .object(["value": .double(1.5)]))
        // However it is written.
        #expect(try Self.decode("[1e2, 0.1e1, 3.00000, -7.0, 7.0000000000000001]") == .array([.int(100), .int(1), .int(3), .int(-7), .int(7)]))
        // Past Int it is a Double, and a whole number an Int holds keeps every digit.
        #expect(try Self.decode("[9223372036854775808, 1e19]") == .array([.double(9_223_372_036_854_775_808), .double(1e19)]))
        #expect(try Self.decode("[9223372036854775807, 9007199254740993]") == .array([.int(.max), .int(9_007_199_254_740_993)]))
    }

    /// Which case a number becomes is settled by its value, not by the
    /// decoder: this one gives an `Int` only for a number written as one,
    /// as a stricter Foundation than today's would.
    @Test func wholeNumbersReadAsIntFromAnyDecoder() throws {
        let rows: [(String, JSONValue)] = [
            ("1.0", .int(1)), ("1e2", .int(100)), ("0.1e1", .int(1)), ("3.00000", .int(3)), ("-7.0", .int(-7)), ("0.0", .int(0)),
            ("7", .int(7)), ("-3", .int(-3)), ("1.5", .double(1.5)), ("1e21", .double(1e21)), ("9223372036854775808", .double(9_223_372_036_854_775_808)),
        ]
        for (literal, want) in rows {
            #expect(try JSONValue(from: OneValueDecoder(.number(literal))) == want, "\(literal)")
        }
    }

    /// A try that fails builds a `DecodingError`, and those were most of
    /// what decoding a snapshot cost. A string, which is most of a record,
    /// is the first thing asked for; a number never reaches the list.
    @Test func theCommonKindsAreAskedForFirst() throws {
        let string = OneValueDecoder(.string("Run"))
        #expect(try JSONValue(from: string) == .string("Run"))
        #expect(string.asked.kinds == ["String"])

        let number = OneValueDecoder(.number("7"))
        #expect(try JSONValue(from: number) == .int(7))
        #expect(number.asked.kinds == ["String", "object", "Bool", "Int"])

        let flag = OneValueDecoder(.bool(true))
        #expect(try JSONValue(from: flag) == .bool(true))
        #expect(flag.asked.kinds == ["String", "object", "Bool"])

        let null = OneValueDecoder(.null)
        #expect(try JSONValue(from: null) == .null)
        #expect(null.asked.kinds.isEmpty)
    }

    /// What the order of the tries rests on: `JSONDecoder` reads each kind
    /// of value as itself and as nothing else.
    @Test func jsonDecoderReadsNoKindAsAnother() {
        func reads<T: Decodable>(_ json: String, as type: T.Type) -> Bool {
            (try? JSONDecoder().decode(type, from: Data(json.utf8))) != nil
        }
        #expect(reads("1", as: Int.self) && reads("1", as: Double.self))
        #expect(!reads("1", as: Bool.self) && !reads("0", as: Bool.self))
        #expect(!reads("1", as: String.self))
        #expect(!reads("1", as: JSONObject.self) && !reads("1", as: [JSONValue].self))
        #expect(reads("true", as: Bool.self))
        #expect(!reads("true", as: Int.self) && !reads("true", as: Double.self) && !reads("true", as: String.self))
        #expect(reads(#""2""#, as: String.self))
        #expect(!reads(#""2""#, as: Int.self) && !reads(#""2""#, as: Double.self) && !reads(#""true""#, as: Bool.self))
        #expect(!reads(#""Infinity""#, as: Double.self) && !reads(#""NaN""#, as: Double.self))
        #expect(!reads("{}", as: String.self) && !reads("{}", as: [JSONValue].self))
        #expect(!reads("[]", as: String.self) && !reads("[]", as: JSONObject.self))
        #expect(!reads("1.5", as: Int.self))                       // an Int is never a cut-off fraction
    }

    @Test func roundTripKeepsEveryValue() throws {
        let json = #"{"a":[1,2,{"b":null}],"at":"at://did:plc:me/to.atpota.tracker.number/3kabc","flag":false,"n":-12,"name":"Run","nested":{"deep":{"deeper":[]}},"real":2.5}"#
        let value = try Self.decode(json)
        #expect(try Self.encode(value) == json)            // keys sorted, as the literal is; "/" not escaped
        #expect(try Self.decode(try Self.encode(value)) == value)
    }

    @Test func literals() {
        let record: JSONValue = [
            "name": "Run", "scale": 1, "weight": 1.5, "archived": false, "tags": ["a", 2, nil as JSONValue? ?? .null],
            "goal": ["type": "reach", "targetValue": 4000],
        ]
        #expect(record == .object([
            "name": .string("Run"), "scale": .int(1), "weight": .double(1.5), "archived": .bool(false),
            "tags": .array([.string("a"), .int(2), .null]),
            "goal": .object(["type": .string("reach"), "targetValue": .int(4000)]),
        ]))
        let object: JSONObject = ["$type": "com.atproto.simplespace.defs#publicPolicy"]
        #expect(object["$type"]?.stringValue == "com.atproto.simplespace.defs#publicPolicy")
        // A key written twice keeps its last value, as in a JS object literal.
        let twice: JSONValue = ["a": 1, "a": 2]
        #expect(twice == .object(["a": .int(2)]))
    }

    @Test func accessors() {
        #expect(JSONValue.string("x").stringValue == "x")
        #expect(JSONValue.int(1).stringValue == nil)
        #expect(JSONValue.bool(true).boolValue == true)
        #expect(JSONValue.int(1).boolValue == nil)                 // 1 is not true
        #expect(JSONValue.int(7).intValue == 7)
        #expect(JSONValue.double(7).intValue == 7)
        #expect(JSONValue.double(7.5).intValue == nil)
        #expect(JSONValue.double(1e21).intValue == nil)
        #expect(JSONValue.double(.nan).intValue == nil)
        #expect(JSONValue.double(.infinity).intValue == nil)
        #expect(JSONValue.string("7").intValue == nil)             // a string is never parsed
        #expect(JSONValue.int(7).doubleValue == 7)
        #expect(JSONValue.double(7.5).doubleValue == 7.5)
        #expect(JSONValue.string("7.5").doubleValue == nil)
        #expect(JSONValue.bool(true).doubleValue == nil)
        #expect(JSONValue.array([1]).arrayValue == [.int(1)])
        #expect(JSONValue.object([:]).arrayValue == nil)
        #expect(JSONValue.object(["k": 1]).objectValue == ["k": .int(1)])
        #expect(JSONValue.array([]).objectValue == nil)
        #expect(JSONValue.null.isNull)
        #expect(!JSONValue.int(0).isNull)
        #expect(!JSONValue.string("").isNull)
    }
}

/// A decoder holding one value that is not a list or an object. It gives an
/// `Int` only for a number written as a whole one (`1.0` is refused), and it
/// keeps what it was asked for, in order.
private struct OneValueDecoder: Decoder, SingleValueDecodingContainer {
    enum Held {
        case null
        case bool(Bool)
        /// A number as JSON spells it.
        case number(String)
        case string(String)
    }

    final class Asked {
        var kinds: [String] = []
    }

    let held: Held
    let asked = Asked()

    init(_ held: Held) {
        self.held = held
    }

    var codingPath: [any CodingKey] { [] }
    var userInfo: [CodingUserInfoKey: Any] { [:] }

    private func refuse<T>(_ type: T.Type) -> DecodingError {
        DecodingError.typeMismatch(type, DecodingError.Context(codingPath: [], debugDescription: "not a \(type)"))
    }

    func container<Key: CodingKey>(keyedBy type: Key.Type) throws -> KeyedDecodingContainer<Key> {
        asked.kinds.append("object")
        throw refuse([String: JSONValue].self)
    }

    func unkeyedContainer() throws -> any UnkeyedDecodingContainer {
        asked.kinds.append("array")
        throw refuse([JSONValue].self)
    }

    func singleValueContainer() throws -> any SingleValueDecodingContainer { self }

    func decodeNil() -> Bool {
        if case .null = held { true } else { false }
    }

    func decode(_ type: Bool.Type) throws -> Bool {
        asked.kinds.append("Bool")
        guard case .bool(let value) = held else { throw refuse(type) }
        return value
    }

    func decode(_ type: String.Type) throws -> String {
        asked.kinds.append("String")
        guard case .string(let value) = held else { throw refuse(type) }
        return value
    }

    func decode(_ type: Int.Type) throws -> Int {
        asked.kinds.append("Int")
        guard case .number(let literal) = held, let value = Int(literal) else { throw refuse(type) }
        return value
    }

    func decode(_ type: Double.Type) throws -> Double {
        asked.kinds.append("Double")
        guard case .number(let literal) = held, let value = Double(literal) else { throw refuse(type) }
        return value
    }

    func decode(_ type: Float.Type) throws -> Float { throw refuse(type) }
    func decode(_ type: Int8.Type) throws -> Int8 { throw refuse(type) }
    func decode(_ type: Int16.Type) throws -> Int16 { throw refuse(type) }
    func decode(_ type: Int32.Type) throws -> Int32 { throw refuse(type) }
    func decode(_ type: Int64.Type) throws -> Int64 { throw refuse(type) }
    func decode(_ type: UInt.Type) throws -> UInt { throw refuse(type) }
    func decode(_ type: UInt8.Type) throws -> UInt8 { throw refuse(type) }
    func decode(_ type: UInt16.Type) throws -> UInt16 { throw refuse(type) }
    func decode(_ type: UInt32.Type) throws -> UInt32 { throw refuse(type) }
    func decode(_ type: UInt64.Type) throws -> UInt64 { throw refuse(type) }

    /// A list or an object: `Dictionary` and `Array` ask the decoder for
    /// their container, which is refused above.
    func decode<T: Decodable>(_ type: T.Type) throws -> T {
        try T(from: self)
    }
}
