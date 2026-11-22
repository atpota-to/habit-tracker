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

    /// The decode order: null, Bool, Int, Double, String, array, object.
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
