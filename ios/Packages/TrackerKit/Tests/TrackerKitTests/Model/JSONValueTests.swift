// JSONValue, its Codable through Foundation's coders, its literals and
// accessors, and the JSONConvertible conformances (docs/ios/port/
// 00-conventions.md §3.1, §3.2; 01-model.md §4.2, §4.3).

import Foundation
import Testing
@testable import TrackerKit

@Suite struct JSONValueTests {
    private func decode(_ text: String) throws -> JSONValue {
        try TrackerJSON.decoder.decode(JSONValue.self, from: Data(text.utf8))
    }

    private func encode(_ value: JSONValue) throws -> String {
        let encoder = TrackerJSON.encoder
        encoder.outputFormatting.insert(.sortedKeys)
        return String(decoding: try encoder.encode(value), as: UTF8.self)
    }

    @Test func decodeOrderThroughJSONDecoder() throws {
        #expect(try decode("null") == .null)
        #expect(try decode("true") == .bool(true))
        #expect(try decode("0") == .int(0))        // never a Bool
        #expect(try decode("1") == .int(1))
        #expect(try decode("1.0") == .int(1))      // a foreign 1.0 is an integer
        #expect(try decode("1e2") == .int(100))
        #expect(try decode("-0") == .int(0))
        #expect(try decode("1.5") == .double(1.5))
        #expect(try decode("12345678901234567890") == .double(12_345_678_901_234_567_168))
        #expect(try decode("\"x\"") == .string("x"))
        #expect(try decode(#"[1,"a",null]"#) == .array([.int(1), .string("a"), .null]))
        #expect(try decode(#"{"a":{"b":[true]}}"#) == .object(["a": .object(["b": .array([.bool(true)])])]))
    }

    @Test func fractionsPast2To52AreNotTruncated() throws {
        // K1.2 review: Foundation's `Int` takes a fraction from 2^52 up and
        // truncates it (`9007199254740993.5` → `…993`); the decoder keeps an
        // Int only when the literal is exactly that integer, else reads the
        // Double, as JSON.parse does. Node: JSON.stringify(JSON.parse(text)).
        let rows: [(String, JSONValue, String)] = [
            ("9007199254740993.5", .double(Double("9007199254740993.5")!), "9007199254740994"),
            ("9007199254740995.9", .double(Double("9007199254740995.9")!), "9007199254740996"),
            ("12345678901234567.8", .double(Double("12345678901234567.8")!), "12345678901234568"),
            ("123456789012345678.9", .double(Double("123456789012345678.9")!), "123456789012345680"),
            ("18014398509481985.25", .double(Double("18014398509481985.25")!), "18014398509481984"),
            ("-9007199254740993.5", .double(Double("-9007199254740993.5")!), "-9007199254740994"),
            ("1152921504606846976.5", .double(0x1p60), "1152921504606847000"),
            ("9007199254740991.5", .int(9_007_199_254_740_992), "9007199254740992"),   // its Double is 2^53
            ("2.5", .double(2.5), "2.5"),
            ("100.9", .double(100.9), "100.9"),
            ("0.99999999999999999", .int(1), "1"),
            ("1e-400", .int(0), "0"),
        ]
        for (text, value, node) in rows {
            let read = try decode(text)
            #expect(read == value, "\(text)")
            #expect(read == (try TrackerJSON.decode(Data(text.utf8))), "\(text)")
            #expect(String(decoding: try TrackerJSON.encode(read), as: UTF8.self) == node, "\(text)")
        }
        // An integer literal stays exact, as `TrackerJSON.decode` keeps it.
        #expect(try decode("9007199254740993") == .int(9_007_199_254_740_993))
        #expect(try decode("-9223372036854775808") == .int(.min))
        #expect(try decode("1152921504606846976") == .int(1_152_921_504_606_846_976))
    }

    @Test func whereTheDecoderDiffersFromTrackerJSONDecode() throws {
        // JSONCoding.swift's header: none of these is in a Swift-written snapshot.
        // A number whose exact value is an integer is that `.int` however it
        // is spelled (`decode` reads `9007199254740993.0` through its Double,
        // as JS does: 9007199254740992; and `1e16` as `.double(1e16)`).
        #expect(try decode("9007199254740993.0") == .int(9_007_199_254_740_993))
        #expect(try TrackerJSON.decode(Data("9007199254740993.0".utf8)) == .int(9_007_199_254_740_992))
        #expect(try decode("1e16") == .int(10_000_000_000_000_000))
        #expect(try TrackerJSON.decode(Data("1e16".utf8)) == .double(1e16))
        // A number past the Double range and a lone surrogate throw.
        #expect(throws: DecodingError.self) { try decode("1e400") }
        #expect(throws: DecodingError.self) { try decode(#"[1e400]"#) }
        #expect(throws: DecodingError.self) { try decode(#""\ud800x""#) }
        #expect(try TrackerJSON.decode(Data("[1e400]".utf8)) == .array([.double(.infinity)]))
        #expect(try TrackerJSON.decode(Data(#""\ud800x""#.utf8)) == .string("\u{FFFD}x"))
        // A repeated key keeps its first value (JSON.parse, the last).
        #expect(try decode(#"{"a":1,"a":2}"#) == ["a": 1])
        #expect(try TrackerJSON.decode(Data(#"{"a":1,"a":2}"#.utf8)) == ["a": 2])
        // Keys equal under canonical equivalence are one key, the first value.
        #expect(try decode("{\"\u{e9}\":1,\"e\u{301}\":2}") == ["\u{e9}": 1])
    }

    @Test func encodeThroughJSONEncoder() throws {
        #expect(try encode(["value": .double(1.0)]) == #"{"value":1}"#)
        #expect(try encode(["value": .double(-0.0)]) == #"{"value":0}"#)
        #expect(try encode(["value": .double(.infinity)]) == #"{"value":null}"#)
        #expect(try encode(["value": .double(1.5)]) == #"{"value":1.5}"#)
        #expect(try encode(["u": "a/b", "b": true, "n": .null, "i": 3]) == #"{"b":true,"i":3,"n":null,"u":"a/b"}"#)
        // An integral `.double` past 2^53 is written as its exact integer, so a
        // snapshot reads it back with the same intValue and doubleValue
        // (`TrackerJSON.encode` prints JS's 1152921504606847000).
        #expect(try encode(["value": .double(0x1p60)]) == #"{"value":1152921504606846976}"#)
        let big = try decode(try encode(.double(0x1p60)))
        #expect(big == .int(1_152_921_504_606_846_976))
        #expect(big.intValue == JSONValue.double(0x1p60).intValue)
        #expect(big.doubleValue == 0x1p60)
        #expect(String(decoding: try TrackerJSON.encode(.double(0x1p60)), as: UTF8.self) == "1152921504606847000")
        // Round trip through both coders.
        let value: JSONValue = ["a": [1, 2.5, "x", .null, ["k": false]], "b": ""]
        let data = try TrackerJSON.encoder.encode(value)
        #expect(try TrackerJSON.decoder.decode(JSONValue.self, from: data) == value)
        #expect(try TrackerJSON.decode(data) == value)
    }

    @Test func literals() {
        let v: JSONValue = ["a": 1, "b": 1.0, "c": "s", "d": true, "e": [1, "x"], "f": .null]
        #expect(v.objectValue?["a"] == .int(1))
        #expect(v.objectValue?["b"] == .double(1.0))   // a float literal is .double as written
        #expect(JSONValue.double(1.0) != JSONValue.int(1))
        #expect(v.objectValue?["e"] == .array([.int(1), .string("x")]))
        // A repeated key keeps the last value, as a JS object literal does.
        let r: JSONValue = ["k": 1, "k": 2]
        #expect(r == .object(["k": .int(2)]))
    }

    @Test func accessors() {
        #expect(JSONValue.int(3).intValue == 3)
        #expect(JSONValue.double(3.0).intValue == 3)
        #expect(JSONValue.double(3.5).intValue == nil)
        #expect(JSONValue.double(1e19).intValue == nil)
        #expect(JSONValue.double(-9.1e18).intValue == -9_100_000_000_000_000_000)
        #expect(JSONValue.string("3").intValue == nil)
        #expect(JSONValue.int(2).doubleValue == 2)
        #expect(JSONValue.double(2.5).doubleValue == 2.5)
        #expect(JSONValue.string("2").doubleValue == nil)
        #expect(JSONValue.string("s").stringValue == "s")
        #expect(JSONValue.int(1).stringValue == nil)
        #expect(JSONValue.bool(false).boolValue == false)
        #expect(JSONValue.int(1).boolValue == nil)
        #expect(JSONValue.array([1]).arrayValue == [.int(1)])
        #expect(JSONValue.object([:]).arrayValue == nil)
        #expect(JSONValue.object(["a": 1]).objectValue == ["a": .int(1)])
        #expect(JSONValue.null.isNull)
        #expect(!JSONValue.string("").isNull)
    }

    @Test func convertibleConformances() {
        #expect(String(json: "a") == "a")
        #expect(String(json: 1) == nil)
        #expect(Int(json: .double(2.0)) == 2)
        #expect(Int(json: .double(2.5)) == nil)
        #expect(Int(json: "2") == nil)
        #expect(Double(json: 2) == 2.0)
        #expect(Double(json: "2") == nil)
        #expect(Double(2.0).json == .int(2))
        #expect(Double(1.5).json == .double(1.5))
        #expect(Double(-0.0).json == .int(0))
        // `.int` up to 2^53 (where Int's digits are JS's), `.double` past it.
        #expect(Double(0x1p53).json == .int(9_007_199_254_740_992))
        #expect(Double(-0x1p53).json == .int(-9_007_199_254_740_992))
        #expect(Double(0x1p53 + 2).json == .double(0x1p53 + 2))
        #expect(Double(0x1p60).json == .double(0x1p60))
        #expect(Int(json: .double(0x1p60)) == 1_152_921_504_606_846_976)   // still read as an Int
        #expect(Bool(json: true) == true)
        #expect(Bool(json: 1) == nil)
        #expect(JSONValue(json: .null) == .null)
        // Arrays: .array only; elements that don't convert are dropped.
        #expect([String](json: ["a", 1, "b", .null]) == ["a", "b"])
        #expect([String](json: "a") == nil)
        #expect([Int](json: [1, 2.0, 2.5]) == [1, 2])
        #expect(["a", "b"].json == .array(["a", "b"]))
    }

    @Test func lexEnums() throws {
        #expect(Substrate(json: "time") == .time)
        #expect(Substrate(json: "Time") == nil)
        #expect(Substrate(json: 1) == nil)
        #expect(Substrate.time.json == .string("time"))
        #expect(MeasureUnit(json: "fl oz") == .flOz)
        #expect(MeasureUnit.fahrenheit.json == .string("\u{b0}F"))
        // LexEnum is Codable: a raw string on the wire.
        let data = try TrackerJSON.encoder.encode([Substrate.dataset, .game])
        #expect(String(decoding: data, as: UTF8.self) == #"["dataset","game"]"#)
        #expect(try TrackerJSON.decoder.decode([GameResultMode].self, from: Data(#"["none"]"#.utf8)) == [GameResultMode.none])
        #expect(throws: DecodingError.self) { try TrackerJSON.decoder.decode(Substrate.self, from: Data(#""bogus""#.utf8)) }
    }
}
