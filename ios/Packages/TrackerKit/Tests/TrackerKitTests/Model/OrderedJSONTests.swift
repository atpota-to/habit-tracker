// OrderedJSON (docs/ios/port/00-conventions.md §3.1b; 01-model.md §4.2) and
// TrackerJSON's reader and writer over it. Every expected string was printed
// by Node 22 (`Object.keys(JSON.parse(doc))`, `JSON.stringify(JSON.parse(doc))`
// and `JSON.stringify(v, null, n)`) at web HEAD, except the rows marked as
// the port's two deliberate differences (an integer literal past 2^53 kept
// exact, a lone surrogate read as U+FFFD) and the byte-order mark, which
// `Response#json()` skips and `JSON.parse` rejects.

import Foundation
import Testing
@testable import TrackerKit

@Suite struct OrderedJSONTests {
    private func parse(_ text: String) throws -> OrderedJSON {
        try OrderedJSON.parse(Data(text.utf8))
    }

    private func keys(_ value: OrderedJSON) -> [String]? {
        guard case .object(let members) = value else { return nil }
        return members.map(\.key)
    }

    @Test func memberOrderIsTheJSOrder() throws {
        // 00 §3.1b's vector: index keys first, ascending; the rest in
        // first-occurrence order; a repeat keeps its place and the last value.
        let v = try parse(#"{"b":1,"2":2,"a":3,"1":4,"01":5,"b":6}"#)
        #expect(keys(v) == ["1", "2", "b", "a", "01"])
        #expect(v["b"] == .int(6))
        #expect(v.stringify() == #"{"1":4,"2":2,"b":6,"a":3,"01":5}"#)

        // Only canonical indices below 2^32 - 1 count.
        let w = try parse(#"{"b":1,"4294967295":2,"4294967294":3,"1":4,"-1":5,"1.5":6,"0":7, "00":8, "9007199254740993":9}"#)
        #expect(keys(w) == ["0", "1", "4294967294", "b", "4294967295", "-1", "1.5", "00", "9007199254740993"])
        #expect(w.stringify() == #"{"0":7,"1":4,"4294967294":3,"b":1,"4294967295":2,"-1":5,"1.5":6,"00":8,"9007199254740993":9}"#)

        // Nested objects are ordered too.
        let n = try parse(#"{"z":{"y":1,"0":2},"a":[{"c":1,"b":2}]}"#)
        #expect(keys(n) == ["z", "a"])
        #expect(n.stringify() == #"{"z":{"0":2,"y":1},"a":[{"c":1,"b":2}]}"#)
    }

    @Test func stringifyWithIndent() throws {
        let v = try parse(#"{"z":{"y":1,"0":2},"a":[{"c":1,"b":2}]}"#)
        #expect(v.stringify(indent: 2) == "{\n  \"z\": {\n    \"0\": 2,\n    \"y\": 1\n  },\n  \"a\": [\n    {\n      \"c\": 1,\n      \"b\": 2\n    }\n  ]\n}")
        let e = try parse(#"{"b":1,"2":2,"a":[1,{"x":[]},{}],"e":{}}"#)
        #expect(e.stringify() == #"{"2":2,"b":1,"a":[1,{"x":[]},{}],"e":{}}"#)
        #expect(e.stringify(indent: 2) == "{\n  \"2\": 2,\n  \"b\": 1,\n  \"a\": [\n    1,\n    {\n      \"x\": []\n    },\n    {}\n  ],\n  \"e\": {}\n}")
        let s = try parse(" \t\n\r[ 1 , \"a\" , { } , [ ] , null , true , false ] \n")
        #expect(s.stringify() == #"[1,"a",{},[],null,true,false]"#)
        #expect(s.stringify(indent: 2) == "[\n  1,\n  \"a\",\n  {},\n  [],\n  null,\n  true,\n  false\n]")

        // The gap is clamped to 10; 0 and below are compact.
        let c = OrderedJSON.object([.init("a", .array([.int(1), .array([]), .object([])])),
                                    .init("b", .object([.init("c", .string("d"))]))])
        let ten = "{\n          \"a\": [\n                    1,\n                    [],\n                    {}\n          ],\n          \"b\": {\n                    \"c\": \"d\"\n          }\n}"
        #expect(c.stringify(indent: 10) == ten)
        #expect(c.stringify(indent: 11) == ten)
        let one = OrderedJSON.object([.init("a", .array([.int(1)]))])
        #expect(one.stringify(indent: 0) == #"{"a":[1]}"#)
        #expect(one.stringify(indent: -3) == #"{"a":[1]}"#)
    }

    @Test func stringEscapes() throws {
        // `/`, DEL, U+2028 and other non-ASCII are written raw; C0 controls escaped.
        let doc = #"{"name":"Run","nested":{"z":[1,2,{"y":null,"x":true}],"a":[]},"e":{},"s":"q\"\\\/\b\f\n\r\t\u0001\u001f\u007f\u2028é😀"}"#
        let v = try parse(doc)
        #expect(keys(v) == ["name", "nested", "e", "s"])
        let tail = #"q\"\\/\b\f\n\r\t\u0001\u001f"# + "\u{7f}\u{2028}é😀"
        #expect(v.stringify() == #"{"name":"Run","nested":{"z":[1,2,{"y":null,"x":true}],"a":[]},"e":{},"s":""# + tail + #""}"#)
        #expect(v["s"] == .string("q\"\\/\u{8}\u{c}\n\r\t\u{1}\u{1f}\u{7f}\u{2028}é😀"))
        #expect(try parse(#""\ud83d\ude00 \u00e9 \u0041""#) == .string("😀 é A"))
        #expect(OrderedJSON.string("\u{0}\u{b}").stringify() == #""\u0000\u000b""#)
    }

    @Test func numbers() throws {
        // Node: JSON.stringify(JSON.parse(doc)).
        let doc = "[1.0,-0,1e400,-1e400,1e-400,12345678901234567890,1E2,0.1e1,1.5,0.30000000000000004,1e21,1e-7,5e-7,2e-6,1e16,100000000000000000000,-1.5e-10,123.456,-0.0,0e5,9223372036854775808,4.35,1e-6,123e-20]"
        let v = try parse(doc)
        #expect(v.stringify() == "[1,0,null,null,0,12345678901234567000,100,1,1.5,0.30000000000000004,1e+21,1e-7,5e-7,0.000002,10000000000000000,100000000000000000000,-1.5e-10,123.456,0,0,9223372036854776000,4.35,0.000001,1.23e-18]")
        // Integer literals in Int range and other integral values up to 2^53
        // are `.int`; the rest `.double` (±∞ past the range).
        guard case .array(let a) = v else { Issue.record("not an array"); return }
        #expect(a[0] == .int(1))
        #expect(a[1] == .int(0))
        #expect(a[2] == .double(.infinity))
        #expect(a[3] == .double(-.infinity))
        #expect(a[4] == .int(0))
        #expect(a[5] == .double(12_345_678_901_234_567_168))   // the double nearest 12345678901234567890
        #expect(a[6] == .int(100))
        #expect(a[7] == .int(1))
        #expect(a[8] == .double(1.5))
        #expect(a[14] == .double(1e16))   // past 2^53 and not an integer literal
        #expect(a[15] == .double(1e20))
        #expect(a[20] == .double(0x1p63))
    }

    @Test func bigIntegersStayExact() throws {
        // The port's deliberate difference: JS prints 9007199254740992,
        // 9223372036854776000 and -9223372036854776000 (the doubles it holds).
        let v = try parse("[9007199254740993,9223372036854775807,-9223372036854775808]")
        #expect(v == .array([.int(9_007_199_254_740_993), .int(.max), .int(.min)]))
        #expect(v.stringify() == "[9007199254740993,9223372036854775807,-9223372036854775808]")
    }

    @Test func integralDoublesPast2To53PrintAsJS() throws {
        // K1.2 review: a fraction or exponent literal whose Double is integral
        // past 2^53 stays `.double`, so it prints JS's shortest digits, not
        // the binary's (`1152921504606846976`). Node: JSON.stringify(JSON.parse(doc)).
        let rows: [(String, String)] = [
            ("1.152921504606847e18", "1152921504606847000"),
            ("[4611686018427387904.0]", "[4611686018427388000]"),
            (#"{"v":1152921504606846976.5}"#, #"{"v":1152921504606847000}"#),
            ("[4.611686018427388e18]", "[4611686018427388000]"),
            ("[1.2345678901234567e17]", "[123456789012345660]"),
            ("[9007199254740993e1]", "[90071992547409940]"),
            ("[1e17]", "[100000000000000000]"),
            (#"{"a":123456789012345680.0}"#, #"{"a":123456789012345680}"#),
            ("9007199254740993.0", "9007199254740992"),
            ("9007199254740994.0", "9007199254740994"),
            ("-1152921504606846976.0", "-1152921504606847000"),
            ("[9007199254740993.5,9007199254740995.9,12345678901234567.8,123456789012345678.9,18014398509481985.25,-9007199254740993.5,9007199254740991.5]",
             "[9007199254740994,9007199254740996,12345678901234568,123456789012345680,18014398509481984,-9007199254740994,9007199254740992]"),
            ("[2e18,9.2e18,1e16,-9007199254740992.0]", "[2000000000000000000,9200000000000000000,10000000000000000,-9007199254740992]"),
            // -2^63 as a Double (an integer literal past Int, or not an integer literal).
            ("-9223372036854775809", "-9223372036854776000"),
            ("[-9223372036854775808.0]", "[-9223372036854776000]"),
            ("-9.223372036854775808e18", "-9223372036854776000"),
        ]
        for (doc, node) in rows {
            #expect(try parse(doc).stringify() == node, "\(doc)")
            #expect(String(decoding: try TrackerJSON.encode(TrackerJSON.decode(Data(doc.utf8))), as: UTF8.self) == node, "\(doc)")
        }
        // Up to 2^53 an integral value is `.int`; past it `.double`.
        #expect(try parse("9007199254740992.0") == .int(9_007_199_254_740_992))
        #expect(try parse("-9007199254740992.0") == .int(-9_007_199_254_740_992))
        #expect(try parse("9007199254740994.0") == .double(9_007_199_254_740_994))
        #expect(try parse("1.152921504606847e18") == .double(0x1p60))
        // A Double computed in Swift prints the same way through `Double.json`.
        for d in [0x1p60, 1.152921504606847e18, 4_611_686_018_427_387_904.0, -1_152_921_504_606_846_976.0] {
            #expect(OrderedJSON(d.json).stringify() == jsNumberString(d))
        }
        #expect(OrderedJSON(Double(0x1p60).json).stringify() == "1152921504606847000")
        #expect(OrderedJSON(Double(2e18).json).stringify() == "2000000000000000000")
        // An integer literal is the deliberate difference: exact.
        #expect(try parse("1152921504606846976").stringify() == "1152921504606846976")
    }

    @Test func refusesWhatJSONParseRefuses() {
        // Node: each of these makes JSON.parse throw.
        let bad = ["", " ", "[1,]", #"{"a":1,}"#, "{'a':1}", "{a:1}", "01", "+1", ".5", "1.", "-", "1e", "1e+",
                   "NaN", "Infinity", "\"a\tb\"", "\"a\nb\"", "\"abc", #""\x""#, #""\u12""#, #""\u12G4""#, "1 2",
                   "[1 2]", #"{"a" 1}"#, #"{"a":1 "b":2}"#, "tru", "nul", "true false", "[", "]", "{", "}", "-01",
                   "--1", "1.e5", "0x10", #""\U0041""#, "[1,,2]", "{,}", #"{"a":}"#, "undefined", "'a'"]
        for text in bad {
            #expect(throws: OrderedJSON.ParseError.self, "\(text.debugDescription)") { try parse(text) }
        }
    }

    @Test func byteOrderMarkAndInvalidUTF8() throws {
        // A leading BOM is skipped (Response#json()); one anywhere else is an error.
        #expect(try OrderedJSON.parse(Data([0xEF, 0xBB, 0xBF] + Array("{\"a\":1}".utf8))) == .object([.init("a", .int(1))]))
        #expect(throws: OrderedJSON.ParseError.self) { try OrderedJSON.parse(Data(Array(" ".utf8) + [0xEF, 0xBB, 0xBF] + Array("1".utf8))) }
        // Invalid UTF-8 inside a string reads as U+FFFD.
        #expect(try OrderedJSON.parse(Data([0x22, 0xFF, 0x61, 0x22])) == .string("\u{FFFD}a"))
    }

    @Test func loneSurrogatesReadAsReplacement() throws {
        // The port's deliberate difference: JS keeps the lone code unit
        // (node: d800; d800 78; de00 d83d; d83d 41; d83d 1f600).
        #expect(try parse(#""\ud800""#) == .string("\u{FFFD}"))
        #expect(try parse(#""\ud800x""#) == .string("\u{FFFD}x"))
        #expect(try parse(#""\ude00\ud83d""#) == .string("\u{FFFD}\u{FFFD}"))
        #expect(try parse(#""\ud83d\u0041""#) == .string("\u{FFFD}A"))
        #expect(try parse(#""\ud83d\ud83d\ude00""#) == .string("\u{FFFD}😀"))
    }

    @Test func depthLimit() throws {
        let ok = String(repeating: "[", count: 512) + String(repeating: "]", count: 512)
        #expect(throws: Never.self) { try parse(ok) }
        let deep = String(repeating: "[", count: 513) + String(repeating: "]", count: 513)
        #expect(throws: OrderedJSON.ParseError.self) { try parse(deep) }
        let deepObject = String(repeating: #"{"a":"#, count: 512) + "1" + String(repeating: "}", count: 512)
        #expect(throws: OrderedJSON.ParseError.self) { try parse(deepObject) }
    }

    /// A file of the app's own holds an answer's deepest value inside its own layers.
    @Test func aKeptValueMayBeDeeper() throws {
        let wrapped = Data((String(repeating: "[", count: 520) + String(repeating: "]", count: 520)).utf8)
        #expect(throws: OrderedJSON.ParseError.self) { try TrackerJSON.decode(wrapped) }
        #expect(try TrackerJSON.encode(TrackerJSON.decodeKept(wrapped)) == wrapped)
        #expect(throws: OrderedJSON.ParseError.self) {
            try TrackerJSON.decodeKept(Data((String(repeating: "[", count: 600) + String(repeating: "]", count: 600)).utf8))
        }
    }

    @Test func nesting() {
        let three: JSONValue = ["a": [["b": 1]], "c": 2]
        #expect(three.nests(past: 2) && !three.nests(past: 3))
        #expect(!JSONValue.string("x").nests(past: 0) && JSONValue.array([]).nests(past: 0))
    }

    /// The deepest value it reads also prints, converts and goes back on this
    /// thread: Darwin gives a secondary thread 512 KB, Linux 8 MB.
    @Test func deepestValueFitsASecondaryThread() throws {
        let doc = String(repeating: #"{"a":["#, count: 255) + "1" + String(repeating: "]}", count: 255)
        let value = try parse(doc)
        #expect(value.stringify() == doc)
        #expect(OrderedJSON(value.json) == value)
        #expect(value.stringify(indent: 2).hasPrefix("{\n  \"a\": [\n    {"))
    }

    /// A key said again keeps its place and takes the last value, however many
    /// there are: a long object finds its keys another way than a short one.
    @Test(arguments: [5, 23, 24, 25, 60]) func aKeySaidAgain(_ count: Int) throws {
        var text = (0..<count).map { "\"k\($0)\":\($0)" }
        text += ["\"k3\":\"again\"", "\"k\(count - 1)\":\"last\"", "\"\u{e9}\":1", "\"e\u{301}\":2", "\"\u{e9}\":3"]
        guard case .object(let members) = try parse("{\(text.joined(separator: ","))}") else { Issue.record("no object"); return }
        #expect(members.map(\.key.utf8.count) == (0..<count).map { "k\($0)".utf8.count } + [2, 3], "one that is spelled another way is another")
        #expect(members[3].value == .string("again") && members[count - 1].value == .string("last"))
        #expect(members.suffix(2).map(\.value) == [.int(3), .int(2)])
    }

    /// With an escape anywhere, or none.
    @Test func stringsWithAndWithoutEscapes() throws {
        for (text, value) in [
            ("\"\"", ""), (#""plain é 😀""#, "plain é 😀"), (#""\n""#, "\n"), (#""a\"b""#, "a\"b"), (#""\u00e9tude""#, "étude"),
            (#""at the end\\""#, "at the end\\"), (#""\ud83d\ude00!""#, "😀!"),
        ] { #expect(try parse(text) == .string(value), "\(text)") }
        for text in ["\"", #""open"#, "\"a\u{1}\"", "\"line\nbreak\"", #""open\"#, #""\x""#] {
            #expect(throws: (any Error).self, "\(text)") { try parse(text) }
        }
    }

    /// Reading takes time in proportion to the text: a container copied for
    /// each value it holds took minutes on a repo's worth of records.
    @Test func readsLongContainersInProportion() throws {
        func seconds(_ count: Int) throws -> Double {
            let list = "[" + (0..<count).map { "{\"n\":\($0)}" }.joined(separator: ",") + "]"
            let object = "{" + (0..<count).map { "\"k\($0)\":\($0)" }.joined(separator: ",") + "}"
            return try cpuSeconds {
                guard case .array(let a) = try OrderedJSON.parse(Data(list.utf8)),
                      case .object(let o) = try OrderedJSON.parse(Data(object.utf8)) else { Issue.record("wrong kind"); return }
                #expect(a.count == count && o.count == count && o.last?.key == "k\(count - 1)")
            }
        }
        // 16 times the text: 16 times as long, or 256 when each value copies.
        let small = try seconds(2_000), large = try seconds(32_000)
        #expect(large < small * 80, "2,000 values: \(small) s; 32,000: \(large) s")
    }

    @Test func fromJSONValueOrder() {
        // Index keys ascending, then UTF-16 code-unit order (node's sort of the
        // same keys: "" first, uppercase before lowercase, 😀 (D83D) before ～ (FF5E)).
        let value: JSONValue = ["b": 1, "a": 2, "10": 3, "9": 4, "é": 5, "z": 6, "😀": 7, "\u{FF5E}": 8,
                                "4294967295": 9, "Z": 10, "": 11]
        #expect(keys(OrderedJSON(value)) == ["9", "10", "", "4294967295", "Z", "a", "b", "z", "é", "😀", "\u{FF5E}"])
    }

    @Test func jsonDropsOrderAndRoundTrips() throws {
        let v = try parse(#"{"b":1,"2":[true,null,"x"],"a":{"d":1.5,"c":-2}}"#)
        let json: JSONValue = ["b": 1, "2": [true, .null, "x"], "a": ["d": 1.5, "c": -2]]
        #expect(v.json == json)
        #expect(OrderedJSON(json).json == json)
        // Keys that differ only by normalization stay two members in order,
        // and fold into one JSONObject key (the last value).
        let n = try parse("{\"\u{e9}\":1,\"e\u{301}\":2}")
        #expect(keys(n)?.count == 2)
        #expect(n.json.objectValue?.count == 1)
        #expect(n.json.objectValue?["\u{e9}"] == .int(2))
    }

    @Test func subscriptReadsMembers() throws {
        let v = try parse(#"{"data":{"x":1},"n":null}"#)
        #expect(v["data"] == .object([.init("x", .int(1))]))
        #expect(v["n"] == .null)
        #expect(v["missing"] == nil)
        #expect(OrderedJSON.array([])["data"] == nil)
    }

    @Test func trackerJSONEncodeAndDecode() throws {
        // JSON.stringify of the same object with its keys sorted (node).
        let value: JSONValue = ["b": ["c": "é", "a": "x/y"], "a": [1, 1.5, .null, true, .double(5.0), .double(-0.0)],
                                "n": .double(.infinity)]
        let text = String(decoding: try TrackerJSON.encode(value), as: UTF8.self)
        #expect(text == #"{"a":[1,1.5,null,true,5,0],"b":{"a":"x/y","c":"é"},"n":null}"#)
        #expect(try TrackerJSON.decode(Data(text.utf8)) == ["a": [1, 1.5, .null, true, 5, 0], "b": ["a": "x/y", "c": "é"], "n": .null])
        // A repeated key keeps the last value, as JSON.parse does (JSONDecoder keeps the first).
        #expect(try TrackerJSON.decode(Data(#"{"a":1,"a":2}"#.utf8)) == ["a": 2])
        #expect(throws: OrderedJSON.ParseError.self) { try TrackerJSON.decode(Data("{".utf8)) }
    }

    /// A negative zero reads as `.int(0)` through both decoders, where
    /// `JSON.parse` keeps -0 (01 §4.2); `encode` writes `.double(-0.0)` as
    /// `0`, as `JSON.stringify(-0)` does.
    @Test func negativeZeroReadsAsZero() throws {
        for doc in ["-0", "-0.0", "-0e5"] {
            #expect(try TrackerJSON.decode(Data(doc.utf8)) == .int(0), "\(doc)")
            #expect(try TrackerJSON.decoder.decode(JSONValue.self, from: Data(doc.utf8)) == .int(0), "\(doc)")
        }
        #expect(try TrackerJSON.decode(Data(#"{"min":-0}"#.utf8)) == ["min": .int(0)])
        #expect(String(decoding: try TrackerJSON.encode(.double(-0.0)), as: UTF8.self) == "0")
    }
}
