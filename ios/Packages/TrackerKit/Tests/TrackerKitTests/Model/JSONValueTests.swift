import Foundation
import Testing
import TrackerKit

/// `JSONValue` as 00 §3.1 and 01 §4.2 declare it, by both ways in: its
/// `Codable` (through `JSONDecoder`) and `TrackerJSON` (the package's own
/// reader and writer, checked against Node in `js-json.json`).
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

    /// A float literal is the case the same number has by every other way
    /// in: `.int` for a whole number inside `Int`, so a value written in
    /// code equals the same value read back.
    @Test func aWholeFloatLiteralIsAnInt() throws {
        #expect((2.0 as JSONValue) == .int(2))
        #expect((2.0 as JSONValue) == 2.0.json)
        #expect((1e3 as JSONValue) == .int(1000))
        #expect((-7.0 as JSONValue) == .int(-7))
        #expect((-0.0 as JSONValue) == .int(0))
        #expect((1.5 as JSONValue) == .double(1.5))
        #expect((1e21 as JSONValue) == .double(1e21))                 // past Int
        #expect((0.1 as JSONValue) == .double(0.1))
        #expect(try Self.read(try Self.write(2.0)) == (2.0 as JSONValue))
        #expect(try Self.decode(try Self.encode(2.0)) == (2.0 as JSONValue))

        let built: JSONObject = ["scale": 2.0, "weight": 1.5, "steps": [1.0, 2.5]]
        #expect(built == ["scale": .int(2), "weight": .double(1.5), "steps": [.int(1), .double(2.5)]])
        #expect(try Self.read(try Self.write(.object(built))) == .object(built))
        var seen: Set<JSONValue> = [2.0]
        #expect(!seen.insert(.int(2)).inserted)                       // one value, one hash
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

    // MARK: TrackerJSON

    private static func read(_ json: String) throws -> JSONValue {
        try TrackerJSON.decode(Data(json.utf8))
    }

    private static func write(_ value: JSONValue) throws -> String {
        String(decoding: try TrackerJSON.encode(value), as: UTF8.self)
    }

    /// `TrackerJSON.decode` on every text of the fixture: JSON or not as
    /// `JSON.parse` says, the value `OrderedJSON.parse` reads with its order
    /// dropped, and written back by `TrackerJSON.encode` as `JSON.stringify`
    /// writes it with each object's keys sorted.
    @Test func trackerJSONReadsAndWritesAsJSDoes() throws {
        let fixture = try JSJSONFixture.load()
        var verdicts = Mismatches()
        var written = Mismatches()
        var again = Mismatches()
        for row in fixture.parse {
            let value: JSONValue?
            do {
                value = try Self.read(row.text)
            } catch is JSONSyntaxError {
                value = nil
            }
            verdicts.check(value != nil, row.ok, "is \(row.text.debugDescription) JSON")
            guard let value, row.ok else { continue }
            let text = try Self.write(value)
            // Two keys that are one String are one key here, and a whole
            // number past 2^53 keeps the digits JS rounds.
            if row.equivalentKeys != true, !value.holdsWholePastDouble {
                written.checkText(text, row.sorted, "written back: \(row.text.debugDescription)")
            }
            // What was written reads back as the same value. An infinity
            // (from `1e400`) is written as null, as JS writes it.
            again.check(try Self.read(text), value.withNullForNonFinite, "read again: \(row.text.debugDescription)")
        }
        verdicts.report("TrackerJSON.decode: is the text JSON")
        written.report("TrackerJSON.encode of what was decoded")
        again.report("TrackerJSON.decode of what was encoded")
    }

    /// 01 §6.13 test 7, and the rule behind it (the top of JSONCoding.swift):
    /// digits alone are an Int with every digit kept; a whole number written
    /// with a fraction or an exponent is the same Int; anything else is the
    /// double JS reads, and an Int again when that double is whole.
    @Test func integersStayIntegersAndFloatsFloats() throws {
        #expect(try Self.read(#"{"value":1.0}"#) == .object(["value": .int(1)]))
        #expect(try Self.write(try Self.read(#"{"value":1.0}"#)) == #"{"value":1}"#)
        #expect(try Self.read(#"{"value":1.5}"#) == .object(["value": .double(1.5)]))
        #expect(try Self.read(#"{"value":1.5}"#).objectValue?["value"]?.intValue == nil)
        #expect(try Self.write(try Self.read(#"{"value":1.5}"#)) == #"{"value":1.5}"#)

        let rows: [(String, JSONValue, String)] = [
            ("0", .int(0), "0"), ("-0", .int(0), "0"), ("-0.0", .int(0), "0"), ("0e5", .int(0), "0"),
            ("15", .int(15), "15"), ("-3", .int(-3), "-3"), ("1e2", .int(100), "100"), ("0.1e1", .int(1), "1"), ("3.00000", .int(3), "3"),
            ("15e-1", .double(1.5), "1.5"), ("0.1", .double(0.1), "0.1"), ("1e-7", .double(1e-7), "1e-7"),
            // Past 2^53, where a double no longer holds every whole number.
            ("9007199254740993", .int(9_007_199_254_740_993), "9007199254740993"),
            ("-9007199254740993", .int(-9_007_199_254_740_993), "-9007199254740993"),
            ("9007199254740993.0", .int(9_007_199_254_740_993), "9007199254740993"),
            ("9.007199254740993e15", .int(9_007_199_254_740_993), "9007199254740993"),
            ("9223372036854775807", .int(.max), "9223372036854775807"),
            ("-9223372036854775808", .int(.min), "-9223372036854775808"),
            ("9223372036854775807.0", .int(.max), "9223372036854775807"),
            ("1e18", .int(1_000_000_000_000_000_000), "1000000000000000000"),
            // Not whole as written: the double JS reads, which is whole.
            ("7.0000000000000001", .int(7), "7"), ("9007199254740993.5", .int(9_007_199_254_740_994), "9007199254740994"),
            // Past Int: a double.
            ("9223372036854775808", .double(9_223_372_036_854_775_808), "9223372036854776000"),
            ("1e19", .double(1e19), "10000000000000000000"), ("1e21", .double(1e21), "1e+21"),
            ("18446744073709551616", .double(18_446_744_073_709_551_616), "18446744073709552000"),
            ("-9223372036854775809", .int(.min), "-9223372036854775808"),      // the nearest double is -2^63, which an Int holds
        ]
        for (text, want, back) in rows {
            let got = try Self.read(text)
            #expect(got == want, "\(text)")
            #expect(try Self.write(got) == back, "\(text) written back")
            #expect(try Self.read("[\(text)]") == .array([want]), "\(text) in a list")
        }
        // A number past the largest double is an infinity, as in JS, and is
        // written as null, as JS writes it.
        #expect(try Self.read("1e400") == .double(.infinity))
        #expect(try Self.read("-1e400") == .double(-.infinity))
        #expect(try Self.write(.double(.infinity)) == "null")
        #expect(try Self.read("1e-400") == .int(0))
    }

    /// Every number spelling of the fixture, read as `OrderedJSON.parse`
    /// reads it (`OrderedJSONTests.numbersAreReadByTheirDigits` checks those
    /// against JS), and read back the same after `TrackerJSON.encode`.
    @Test func numbersReadTheSameBothWaysAndComeBack() throws {
        var rows = Mismatches()
        for row in try JSJSONFixture.load().numbers {
            let data = Data(row.text.utf8)
            let got = try TrackerJSON.decode(data)
            rows.check(got, try OrderedJSON.parse(data).json, row.text)
            rows.check(try TrackerJSON.decode(try TrackerJSON.encode(got)), got.withNullForNonFinite, "\(row.text) written and read")
            if case .int(let number) = got {
                rows.checkText(try Self.write(got), String(number), "\(row.text) written")
            }
        }
        rows.report("TrackerJSON on each number spelling")
    }

    /// The same value always gives the same bytes: array-index keys by
    /// number, then the rest by code unit. `/` and what is past ASCII are
    /// written as they are.
    @Test func encodeIsCompactAndTheSameEveryTime() throws {
        let value: JSONValue = [
            "name": "Run", "$type": "to.atpota.tracker.number", "b": [1, 1.5, true, .null, [:], []], "a": ["z": 1, "10": 2, "9": 3],
            "uri": "at://did:plc:me/to.atpota.tracker.number/3kabc", "text": "é 日本 😀 \" \\ \n \t \u{01} \u{7F} \u{2028}", "": false,
        ]
        let text = #"{"":false,"$type":"to.atpota.tracker.number","a":{"9":3,"10":2,"z":1},"b":[1,1.5,true,null,{},[]],"name":"Run","#
            + #""text":"é 日本 😀 \" \\ \n \t \u0001 "# + "\u{7F} \u{2028}" + #"","uri":"at://did:plc:me/to.atpota.tracker.number/3kabc"}"#
        #expect(try Self.write(value) == text)
        #expect(try Self.read(text) == value)
        // A dictionary built another way round is the same value, and the
        // same bytes.
        var other: JSONObject = [:]
        for (key, member) in (value.objectValue ?? [:]).sorted(by: { $0.key > $1.key }) { other[key] = member }
        #expect(try TrackerJSON.encode(.object(other)) == TrackerJSON.encode(value))
        #expect(try Self.write(.string("a/b")) == #""a/b""#)
        #expect(try Self.write(.object([:])) == "{}")
        #expect(try Self.write(.array([])) == "[]")
    }

    /// A `.double` holding a whole number is written without a fraction, as
    /// JS writes it, and so reads back as an `.int`: the same atproto value.
    @Test func aWholeDoubleIsWrittenAsAWholeNumber() throws {
        #expect(try Self.write(.double(5)) == "5")
        #expect(try Self.read(try Self.write(.double(5))) == .int(5))
        #expect(try Self.write(.double(-0.0)) == "0")
        #expect(try Self.write(.double(1e21)) == "1e+21")
        #expect(try Self.read("1e+21") == .double(1e21))
        #expect(try Self.write(.double(.nan)) == "null")
        #expect(try Self.write(.array([.double(-.infinity), 2.5])) == "[null,2.5]")
    }

    /// The `Codable` way writes NaN and the infinities as null too, where
    /// `JSONEncoder` would throw and take the whole document with it.
    @Test func codableWritesNonFiniteAsNull() throws {
        #expect(try Self.encode(.array([.double(.nan), .double(.infinity), .double(-.infinity), .double(1.5), .int(2)])) == "[null,null,null,1.5,2]")
        #expect(try Self.encode(.object(["x": .double(.infinity)])) == #"{"x":null}"#)
        #expect(try Self.decode(try Self.encode(.double(.nan))) == .null)
    }

    /// `TrackerJSON.decode` and `JSONValue`'s `Codable` build the same value
    /// from every generated file of the package, and each way's own text
    /// reads back as that value by either way.
    @Test func theTwoWaysInAgreeOnEveryCommittedFile() throws {
        let files = try JSJSONFixture.committedFiles()
        #expect(files.count >= 30)
        for url in files {
            let data = try Data(contentsOf: url)
            let value = try TrackerJSON.decode(data)
            #expect(value == (try TrackerJSON.decoder.decode(JSONValue.self, from: data)), "\(url.lastPathComponent)")
            #expect(value.objectValue != nil, "\(url.lastPathComponent)")
            let mine = try TrackerJSON.encode(value)
            #expect(try TrackerJSON.decode(mine) == value, "\(url.lastPathComponent), TrackerJSON.encode")
            // The Codable way is slow in a debug build: the largest files
            // are left to the comparison above.
            guard data.count < 100_000 else { continue }
            let theirs = try TrackerJSON.encoder.encode(value)
            #expect(try TrackerJSON.decode(theirs) == value, "\(url.lastPathComponent), JSONEncoder")
            #expect(try TrackerJSON.decoder.decode(JSONValue.self, from: mine) == value, "\(url.lastPathComponent), JSONDecoder")
        }
    }

    /// The `Codable` way reads a number as `TrackerJSON.decode` does: every
    /// whole number written as digits, every number below 2^53, and every
    /// number as `JSON.stringify` writes it. Past that the two can differ,
    /// as the top of JSONCoding.swift says (measured on Linux, and not
    /// asserted here, since it is Foundation's to change): `JSONDecoder`
    /// refuses a number past the largest double, and where a number of 2^53
    /// or more is written with a fraction it cuts the fraction off.
    @Test func theTwoWaysInAgreeOnTheNumbersThatAreWritten() throws {
        var rows = Mismatches()
        func compare(_ text: String) throws {
            let data = Data(text.utf8)
            rows.check(try TrackerJSON.decoder.decode(JSONValue.self, from: data), try TrackerJSON.decode(data), text)
        }
        for row in try JSJSONFixture.load().numbers {
            let double = try JSCoreFixture.double(row.x)
            guard double.isFinite else { continue }
            let isDigits = row.text.utf8.allSatisfy { $0 == UInt8(ascii: "-") || ($0 >= UInt8(ascii: "0") && $0 <= UInt8(ascii: "9")) }
            if isDigits || double.magnitude < 9_007_199_254_740_992 { try compare(row.text) }
            try compare(jsNumberString(double))                       // the same number as JS writes it
        }
        rows.report("JSONDecoder and TrackerJSON.decode on a number")
        #expect(rows.checked > 900)
        // Where they can differ, `TrackerJSON.decode` holds the number JS holds.
        #expect(try Self.read("9007199254740993.5") == .int(9_007_199_254_740_994))
        #expect(try Self.read("1e400") == .double(.infinity))
    }

    /// 01 §4.2: `/` is not escaped, and each use gets an encoder of its own,
    /// so a test's `.sortedKeys` stays with that test.
    @Test func theSharedConfiguration() throws {
        let encoder = TrackerJSON.encoder
        #expect(encoder.outputFormatting == [.withoutEscapingSlashes])
        #expect(String(decoding: try encoder.encode(JSONValue.string("at://did/c/r")), as: UTF8.self) == #""at://did/c/r""#)
        encoder.outputFormatting.insert(.sortedKeys)
        #expect(TrackerJSON.encoder.outputFormatting == [.withoutEscapingSlashes])
        #expect(try TrackerJSON.decoder.decode(JSONValue.self, from: Data("[1]".utf8)) == .array([.int(1)]))
    }

    /// Where `TrackerJSON.decode` is `JSON.parse` and `JSONDecoder` is not.
    @Test func aKeyWrittenTwiceKeepsItsLastValue() throws {
        #expect(try Self.read(#"{"a":1,"b":2,"a":3}"#) == .object(["a": .int(3), "b": .int(2)]))
        #expect(try Self.read(#"{"a":{"x":1},"a":{"y":2}}"#) == .object(["a": .object(["y": .int(2)])]))
        #expect(try Self.read(#"{"a":1,"a":2}"#) == .object(["a": .int(2)]))
    }

    /// Where a `JSONObject` is not a JS object, on purpose (01 §3.12, §4.3):
    /// two keys that are one `String` to Swift are one key of the
    /// dictionary. JS compares keys by code unit and keeps both, and so does
    /// `OrderedJSON`. A record's own keys are ASCII, and one key in either
    /// spelling comes back byte for byte.
    @Test func twoSpellingsOfOneKeyAreOneKey() throws {
        let nfc = "\u{E9}"                                            // é
        let nfd = "e\u{301}"                                          // e, then a combining acute
        let kelvin = "\u{212A}"                                       // the Kelvin sign, which is K
        #expect(nfc == nfd && "K" == kelvin)
        #expect(!JSText.utf8Equal(nfc, nfd) && !JSText.utf8Equal("K", kelvin))

        // JS: {"é":1,"é":2,"name":"Run"}, three members. Here two, the one
        // holding the value written last, under either spelling.
        let object = try #require(try Self.read("{\"\(nfc)\":1,\"\(nfd)\":2,\"name\":\"Run\"}").objectValue)
        #expect(object.count == 2)
        #expect(object[nfc] == .int(2) && object[nfd] == .int(2))
        #expect(try Self.read("{\"K\":1,\"\(kelvin)\":2}") == .object(["K": 2]))
        #expect(try Self.read("{\"\(nfc)\":1,\"\(nfd)\":2,\"\(nfc)\":3}") == .object([nfc: 3]))
        // The `Codable` way and a literal have one key for the pair too.
        #expect(try Self.decode("{\"\(nfc)\":1,\"\(nfd)\":2}").objectValue?.count == 1)
        #expect(([nfc: 1, nfd: 2] as JSONValue) == .object([nfc: 2]))

        // One key, in whichever spelling, is written back as it was read.
        for key in [nfc, nfd, "K", kelvin] {
            let text = "{\"\(key)\":1}"
            #expect(try Self.write(try Self.read(text)).utf8.elementsEqual(text.utf8), "\(Array(key.unicodeScalars))")
            #expect(try Self.encode(try Self.decode(text)).utf8.elementsEqual(text.utf8), "\(Array(key.unicodeScalars))")
        }

        // A patch finds the key by either spelling. JS `{ ...raw, 'é': 2 }`
        // has both keys, and `{ ...raw, 'é': undefined }` keeps the first.
        let record: JSONObject = [nfc: 1, "name": "Run"]
        #expect(([nfd: 2] as RecordPatch).applied(to: record) == [nfc: 2, "name": "Run"])
        #expect(([nfd: .remove] as RecordPatch).applied(to: record) == ["name": "Run"])
    }

    // MARK: How deep

    /// `depth` lists, `depth` objects around a 1, or the two taking turns
    /// `depth` deep.
    private enum Shape: String, CaseIterable, Sendable {
        case lists, objects, turns

        func text(depth: Int) -> String {
            switch self {
            case .lists: String(repeating: "[", count: depth) + String(repeating: "]", count: depth)
            case .objects: String(repeating: #"{"a":"#, count: depth) + "1" + String(repeating: "}", count: depth)
            case .turns:
                // A list innermost, holding a 1.
                (0..<depth).map { ($0 + depth) % 2 == 1 ? "[" : #"{"a":"# }.joined() + "1"
                    + (0..<depth).reversed().map { ($0 + depth) % 2 == 1 ? "]" : "}" }.joined()
            }
        }
    }

    /// `JSONValue`'s `Codable` stops where `TrackerJSON.decode` stops:
    /// `TrackerJSON.maxDepth` lists and objects inside one another, and no
    /// more. A `JSONDecoder` alone reads 512 levels, each through several
    /// frames of its own and this initializer's.
    @Test func codableStopsAtTheSameDepth() throws {
        let limit = TrackerJSON.maxDepth
        let said = "Lists and objects nested more than \(limit) deep."
        for shape in Shape.allCases {
            let deepest = shape.text(depth: limit)
            let value = try Self.decode(deepest)
            #expect(value == (try Self.read(deepest)), "\(shape)")
            #expect(try Self.encode(value) == deepest, "\(shape)")

            // One more level is refused by both readers, and the error says why.
            let onePast = shape.text(depth: limit + 1)
            #expect(throws: JSONSyntaxError.self, "\(shape)") { try Self.read(onePast) }
            do {
                _ = try Self.decode(onePast)
                Issue.record("\(shape): \(limit + 1) levels were decoded")
            } catch let DecodingError.dataCorrupted(context) {
                #expect(context.debugDescription == said, "\(shape)")
                #expect(context.codingPath.count == limit, "\(shape)")
            }
            // And much deeper, where the decoder stops on its own.
            for depth in [limit + 2, 200, 512, 513, 5000] {
                #expect(throws: DecodingError.self, "\(shape) \(depth)") { try Self.decode(shape.text(depth: depth)) }
            }

            // A value built in code can be deeper. The `Codable` way refuses
            // to write it; `TrackerJSON.encode` writes it, and no reader
            // here reads that text.
            for deeper in [JSONValue.array([value]), .object(["k": value])] {
                do {
                    _ = try Self.encode(deeper)
                    Issue.record("\(shape): \(limit + 1) levels were encoded")
                } catch let EncodingError.invalidValue(_, context) {
                    #expect(context.debugDescription == said, "\(shape)")
                    #expect(context.codingPath.count == limit, "\(shape)")
                }
                let text = try TrackerJSON.encode(deeper)
                #expect(throws: JSONSyntaxError.self, "\(shape)") { try TrackerJSON.decode(text) }
                #expect(throws: DecodingError.self, "\(shape)") { try TrackerJSON.decoder.decode(JSONValue.self, from: text) }
            }
        }

        // What is not a list or an object is no level.
        let full = Shape.lists.text(depth: limit).replacingOccurrences(of: "[]", with: #"[1,"x",null,true,2.5,1e21]"#)
        #expect(try Self.decode(full) == (try Self.read(full)))
        #expect(try Self.decode(try Self.encode(try Self.decode(full))) == (try Self.read(full)))
    }

    /// The depth is counted from the top of the document, as a reader of
    /// the text counts it: a record's value inside a list of records has
    /// three levels above it.
    @Test func codableCountsFromTheTopOfTheDocument() throws {
        struct Page: Codable, Equatable {
            var records: [Row]

            struct Row: Codable, Equatable {
                var value: JSONObject
                var goal: Goal?
            }
        }
        let limit = TrackerJSON.maxDepth
        func page(valueDepth: Int) -> String {
            #"{"records":[{"value":"# + Shape.objects.text(depth: valueDepth) + #","goal":"# + Shape.objects.text(depth: valueDepth) + "}]}"
        }
        let deepest = page(valueDepth: limit - 3)
        let read = try TrackerJSON.decoder.decode(Page.self, from: Data(deepest.utf8))
        #expect(JSONValue.object(read.records[0].value) == (try Self.read(Shape.objects.text(depth: limit - 3))))
        #expect(read.records[0].goal?.raw == read.records[0].value)
        #expect(try TrackerJSON.decoder.decode(Page.self, from: try TrackerJSON.encoder.encode(read)) == read)
        #expect(try TrackerJSON.decode(Data(deepest.utf8)) == (try TrackerJSON.decode(try TrackerJSON.encoder.encode(read))))

        let onePast = page(valueDepth: limit - 2)
        #expect(throws: JSONSyntaxError.self) { try Self.read(onePast) }
        #expect(throws: DecodingError.self) { try TrackerJSON.decoder.decode(Page.self, from: Data(onePast.utf8)) }
        // The same value one level further in, as a snapshot might hold it.
        struct Snapshot: Codable {
            var pages: [Page]
        }
        #expect(throws: EncodingError.self) { try TrackerJSON.encoder.encode(Snapshot(pages: [read])) }
    }

    /// What the limit is for. A thread on Linux has 8 MB of stack; every
    /// thread of an iPhone but the main one has 512 KB, and that is where
    /// the app reads what it loads. The readers keep a stack of their own,
    /// but everything done with a value afterwards goes down the machine's:
    /// it is compared, hashed, written, given an order, and handed to a
    /// `JSONEncoder` or built by a `JSONDecoder`, which cost the most. Here
    /// the deepest text there can be goes through all of it on such a
    /// thread, and deeper ones are refused on it.
    ///
    /// Measured on Linux in a debug build, the costliest of these (a
    /// `JSONEncoder` over 64 objects) needs 244 KB. With the limit at 512,
    /// where it was, this test ends the process.
    @Test func theDeepestTextFitsTheStackOfAnIPhoneThread() throws {
        let limit = TrackerJSON.maxDepth
        let failures = try onThread(stackKilobytes: iPhoneThreadStackKilobytes) { () throws -> [String] in
            var failures: [String] = []
            func check(_ holds: Bool, _ what: String) {
                if !holds { failures.append(what) }
            }
            func refuses(_ what: String, _ body: () throws -> Void) {
                do {
                    try body()
                    failures.append("\(what) was not refused")
                } catch {}
            }

            for shape in Shape.allCases {
                let text = shape.text(depth: limit)
                let data = Data(text.utf8)
                // Read twice, so the two share no storage and `==` walks both.
                let value = try TrackerJSON.decode(data)
                let twin = try TrackerJSON.decode(data)
                check(value == twin, "\(shape): ==")
                check(value.hashValue == twin.hashValue, "\(shape): hash")
                check(Set([value, twin]).count == 1, "\(shape): Set")
                check(try TrackerJSON.encode(value) == data, "\(shape): TrackerJSON.encode")

                let ordered = try OrderedJSON.parse(data)
                check(ordered.json == value, "\(shape): OrderedJSON.json")
                check(OrderedJSON(value) == ordered, "\(shape): OrderedJSON(value)")
                check(ordered.stringify() == text, "\(shape): stringify")
                check(try OrderedJSON.parse(Data(ordered.stringify(indent: 2).utf8)) == ordered, "\(shape): stringify with two spaces")
                check(ordered.hashValue == OrderedJSON(twin).hashValue, "\(shape): OrderedJSON hash")

                check(jsTruthy(value), "\(shape): jsTruthy")
                check(jsString(value) == (shape == .lists ? "" : "[object Object]"), "\(shape): jsString")
                check(jsNumber(value).isNaN == (shape != .lists), "\(shape): jsNumber")

                // The `Codable` way, both directions.
                check(try TrackerJSON.decoder.decode(JSONValue.self, from: data) == value, "\(shape): JSONDecoder")
                check(try TrackerJSON.decode(try TrackerJSON.encoder.encode(value)) == value, "\(shape): JSONEncoder")
                if shape == .objects {
                    let goal = try TrackerJSON.decoder.decode(Goal.self, from: data)
                    check(goal.json == value, "a lens from a JSONDecoder")
                    check(try TrackerJSON.decode(try TrackerJSON.encoder.encode(goal)) == value, "a lens to a JSONEncoder")
                }

                // A record as deep as a list of records can hold one: the
                // list, the envelope and the value are three levels.
                let inner = try TrackerJSON.decode(Data(shape.text(depth: limit - 3).utf8))
                let record = RepoRecord(uri: "at://did:plc:abc/to.atpota.tracker.number/3kabc", rkey: "3kabc",
                                        collection: "to.atpota.tracker.number", value: ["k": inner])
                let coded = try TrackerJSON.encoder.encode([record])
                check(try TrackerJSON.decoder.decode([RepoRecord].self, from: coded) == [record], "\(shape): a record, Codable")
                let written = try TrackerJSON.encode([.object(record.persisted)])
                check(try TrackerJSON.decode(written) == (try TrackerJSON.decode(coded)), "\(shape): a record, persisted")

                // Deeper is an error on this stack, not the end of the process.
                for depth in [limit + 1, 200, 512, 513, 100_000] {
                    let deeper = Data(shape.text(depth: depth).utf8)
                    refuses("\(shape) \(depth) deep, TrackerJSON.decode") { _ = try TrackerJSON.decode(deeper) }
                    refuses("\(shape) \(depth) deep, OrderedJSON.parse") { _ = try OrderedJSON.parse(deeper) }
                    refuses("\(shape) \(depth) deep, JSONDecoder") { _ = try TrackerJSON.decoder.decode(JSONValue.self, from: deeper) }
                    refuses("\(shape) \(depth) deep, a lens from a JSONDecoder") { _ = try TrackerJSON.decoder.decode(Goal.self, from: deeper) }
                }
                // A value built in code, 40 levels past the limit: the
                // encoder stops at the limit.
                var built = value
                for _ in 0..<40 { built = shape == .objects ? .object(["a": built]) : .array([built]) }
                refuses("\(shape) built deeper, JSONEncoder") { _ = try TrackerJSON.encoder.encode(built) }
            }
            return failures
        }
        #expect(failures == [])
    }
}

private extension JSONValue {
    /// The value as it reads after being written: NaN and the infinities
    /// are written as null.
    var withNullForNonFinite: JSONValue {
        switch self {
        case .double(let number) where !number.isFinite: .null
        case .array(let items): .array(items.map(\.withNullForNonFinite))
        case .object(let members): .object(members.mapValues(\.withNullForNonFinite))
        default: self
        }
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
