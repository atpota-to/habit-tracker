import Foundation
import Testing
import TrackerKit

/// `OrderedJSON` (00 §3.1b): the order JS gives an object's keys, and the
/// text `JSON.stringify` writes. Every expected string is Node's own
/// (`js-json.json`), except the cases at the end, which are about inputs a
/// JS string cannot hold or a difference kept on purpose.
@Suite struct OrderedJSONTests {
    typealias Member = OrderedJSON.Member

    private static func parse(_ text: String) throws -> OrderedJSON {
        try OrderedJSON.parse(Data(text.utf8))
    }

    private static func members(_ value: OrderedJSON) throws -> [Member] {
        guard case .object(let members) = value else {
            Issue.record("not an object: \(value)")
            return []
        }
        return members
    }

    /// 00 §3.1b's vector, from node: array-index keys first, in number
    /// order, then the rest as first written; `"01"` is not an index, and
    /// the second `"b"` gives its value to the first one's place.
    @Test func membersAreInTheOrderJSListsThem() throws {
        let value = try Self.parse(#"{"b":1,"2":2,"a":3,"1":4,"01":5,"b":6}"#)
        #expect(try Self.members(value) == [
            Member("1", .int(4)), Member("2", .int(2)), Member("b", .int(6)), Member("a", .int(3)), Member("01", .int(5)),
        ])
        #expect(try Self.members(value).map(\.key) == ["1", "2", "b", "a", "01"])
        // And inside a list, inside an object.
        let nested = try Self.parse(#"{"z":[{"b":1,"0":2}],"10":{"y":1,"x":2},"9":null}"#)
        #expect(nested.stringify() == #"{"9":null,"10":{"y":1,"x":2},"z":[{"0":2,"b":1}]}"#)
    }

    /// Every text of the fixture: JSON or not as `JSON.parse` says, and
    /// written back as `JSON.stringify` writes it, compact and with two
    /// spaces. That covers the order of keys, every number spelling, every
    /// escape, and about 700 texts one edit away from a whole one.
    @Test func readsAndWritesAsJSDoes() throws {
        let fixture = try JSJSONFixture.load()
        var verdicts = Mismatches()
        var compact = Mismatches()
        var two = Mismatches()
        for row in fixture.parse {
            let value: OrderedJSON?
            do {
                value = try Self.parse(row.text)
            } catch is JSONSyntaxError {
                value = nil
            }
            verdicts.check(value != nil, row.ok, "is \(row.text.debugDescription) JSON")
            guard let value, row.ok else { continue }
            compact.checkText(value.stringify(), row.compact, "JSON.stringify(JSON.parse(\(row.text.debugDescription)))")
            if let want = row.two {
                two.checkText(value.stringify(indent: 2), want, "JSON.stringify(JSON.parse(\(row.text.debugDescription)), null, 2)")
            }
        }
        verdicts.report("JSON.parse: is the text JSON")
        compact.report("JSON.stringify of what was parsed")
        two.report("JSON.stringify with two spaces")
        #expect(fixture.parse.filter(\.ok).count > 500)
        #expect(fixture.parse.filter { !$0.ok }.count > 400)
    }

    /// `indent` is the spaces of one level, held to 0...10. Empty lists and
    /// objects stay on one line.
    @Test func indents() throws {
        var rows = Mismatches()
        for doc in try JSJSONFixture.load().indents {
            let value = try Self.parse(doc.text)
            for out in doc.out {
                rows.checkText(value.stringify(indent: out.n), out.s, "JSON.stringify(\(doc.text.debugDescription), null, \(out.n))")
            }
            rows.checkText(value.stringify(), doc.out.first { $0.n == 0 }?.s, "no indent given: \(doc.text.debugDescription)")
        }
        rows.report("JSON.stringify at each indent")

        let value = try Self.parse(#"{"a":1,"b":[1,{"c":null}],"e":{},"f":[]}"#)
        #expect(value.stringify(indent: 2) == """
        {
          "a": 1,
          "b": [
            1,
            {
              "c": null
            }
          ],
          "e": {},
          "f": []
        }
        """)
        #expect(value.stringify(indent: .max) == value.stringify(indent: 10))
        #expect(value.stringify(indent: .min) == value.stringify())
    }

    /// A number is written as JS writes it. NaN and the infinities, which no
    /// JSON text spells, are `null`; `-0` is `0`; and a whole number past
    /// 2^53 is the nearest double, because that is the number JS holds.
    @Test func numbersAreWrittenAsJSWritesThem() throws {
        let fixture = try JSJSONFixture.load()
        var rows = Mismatches()
        for row in fixture.doubles {
            let number = try JSCoreFixture.double(row.x)
            rows.checkText(OrderedJSON.double(number).stringify(), row.s, "JSON.stringify of the double \(row.x)")
            rows.checkText(OrderedJSON.array([.double(number)]).stringify(indent: 1), "[\n \(row.s)\n]", "in a list: \(row.x)")
        }
        for row in fixture.wholes {
            let number = try #require(Int(row.i), "\(row.i) is not an Int")
            rows.checkText(OrderedJSON.int(number).stringify(), row.s, "JSON.stringify(\(row.i))")
        }
        rows.report("JSON.stringify of a number")

        #expect(OrderedJSON.int(9_007_199_254_740_993).stringify() == "9007199254740992")
        #expect(OrderedJSON.int(.max).stringify() == "9223372036854776000")
        #expect(OrderedJSON.int(.min).stringify() == "-9223372036854776000")
        #expect(OrderedJSON.double(.nan).stringify() == "null")
        #expect(OrderedJSON.double(-0.0).stringify() == "0")
    }

    /// How each number spelling is read: the whole number it spells when it
    /// spells one an `Int` holds, with every digit; otherwise the double
    /// `JSON.parse` reads, which is an `.int` again when it is whole.
    @Test func numbersAreReadByTheirDigits() throws {
        var rows = Mismatches()
        for row in try JSJSONFixture.load().numbers {
            let got = try Self.parse(row.text)
            let double = try JSCoreFixture.double(row.x)
            let want: OrderedJSON
            if let digits = row.i {
                want = .int(try #require(Int(digits), "\(digits) is not an Int"))
            } else if let whole = Int(exactly: double) {
                want = .int(whole)
            } else {
                want = .double(double)
            }
            rows.check(Self.spelled(got), Self.spelled(want), row.text)
            // Whichever case it is, it is the number JS holds.
            let held: Double? = switch got {
            case .int(let number): Double(number)
            case .double(let number): number
            default: nil
            }
            rows.check(held.map { $0 == 0 ? 0 : $0.bitPattern }, double == 0 ? 0 : double.bitPattern, "the double of \(row.text)")
        }
        rows.report("how a number is read")
    }

    /// A number with its case and, for a double, its bits: `==` on
    /// `.double` would call 0 and -0 the same.
    private static func spelled(_ value: OrderedJSON) -> String {
        switch value {
        case .int(let number): "int \(number)"
        case .double(let number): "double \(String(number.bitPattern, radix: 16))"
        default: "\(value)"
        }
    }

    /// An order for a value that has none: array-index keys by number, then
    /// the rest by UTF-16 code unit, as `Object.keys(o).sort()` puts them.
    /// By code unit, an emoji (a surrogate pair, D83D) sorts before U+FF21.
    @Test func aValueWithoutOrderGetsOne() throws {
        var rows = Mismatches()
        for row in try JSJSONFixture.load().parse where row.ok && row.equivalentKeys != true {
            let value = try TrackerJSON.decode(Data(row.text.utf8))
            rows.checkText(OrderedJSON(value).stringify(), row.sorted, "keys sorted: \(row.text.debugDescription)")
        }
        rows.report("JSON.stringify with each object's keys sorted")

        let ordered = OrderedJSON(["b": 1, "a": 2, "10": 3, "9": 4, "01": 5, "\u{FF21}": 6, "\u{1F600}": 7, "B": 8, "": 9])
        #expect(try Self.members(ordered).map(\.key) == ["9", "10", "", "01", "B", "a", "b", "\u{1F600}", "\u{FF21}"])
        #expect(OrderedJSON(.array([.object(["b": .null, "a": [true]]), 1.5, "x"])).stringify() == #"[{"a":[true],"b":null},1.5,"x"]"#)
    }

    @Test func droppingTheOrderGivesTheSameValue() throws {
        for row in try JSJSONFixture.load().parse where row.ok && row.equivalentKeys != true {
            let data = Data(row.text.utf8)
            let ordered = try OrderedJSON.parse(data)
            #expect(ordered.json == (try TrackerJSON.decode(data)), "\(row.text.debugDescription)")
            // Back through a value: the same members, in sorted order.
            #expect(OrderedJSON(ordered.json).json == ordered.json, "\(row.text.debugDescription)")
        }
        // A list can name a key twice: one built by hand, or one read from
        // a text with two keys that are one `String` to Swift (below). The
        // last one in the list wins, as in a JS object literal; written
        // out, both are there.
        let twice = OrderedJSON.object([Member("a", .int(1)), Member("b", .null), Member("a", .string("x"))])
        #expect(twice.json == .object(["a": "x", "b": .null]))
        #expect(twice.stringify() == #"{"a":1,"b":null,"a":"x"}"#)
    }

    /// Two keys that are one `String` to Swift (01 §3.12): the list keeps
    /// both, as JS does, and the dictionary made from it keeps one. Which
    /// value that one holds goes by the order of the list, and the list is
    /// in JS's order, not the text's: so it is not always the value
    /// `TrackerJSON.decode` keeps, which is the one written last.
    @Test func twoSpellingsOfOneKeyBecomeOneWhenTheOrderIsDropped() throws {
        let nfc = "\u{E9}"
        let nfd = "e\u{301}"
        let text = "{\"\(nfc)\":1,\"\(nfd)\":2,\"\(nfc)\":3}"
        let ordered = try Self.parse(text)
        // JS: {"é":3,"é":2}, two members (`js-json.json` has the row).
        #expect(try Self.members(ordered).map(\.value) == [.int(3), .int(2)])
        #expect(ordered.stringify().utf8.elementsEqual("{\"\(nfc)\":3,\"\(nfd)\":2}".utf8))
        #expect(ordered.json == .object([nfc: 2]))                    // the last of the list
        #expect(try TrackerJSON.decode(Data(text.utf8)) == .object([nfc: 3]))   // the last of the text

        // Every such row of the fixture: both ways keep the same keys,
        // whichever value each holds.
        var rows = 0
        for row in try JSJSONFixture.load().parse where row.equivalentKeys == true {
            let data = Data(row.text.utf8)
            let dropped = try OrderedJSON.parse(data).json
            let decoded = try TrackerJSON.decode(data)
            #expect(Self.keyPaths(dropped) == Self.keyPaths(decoded), "\(row.text.debugDescription)")
            rows += 1
        }
        #expect(rows >= 5)
    }

    /// Every key of every object in the value, with the keys above it, as
    /// Swift compares keys.
    private static func keyPaths(_ value: JSONValue, under path: String = "") -> Set<String> {
        switch value {
        case .array(let items):
            return items.enumerated().reduce(into: []) { $0.formUnion(keyPaths($1.element, under: "\(path)[\($1.offset)]")) }
        case .object(let members):
            return members.reduce(into: []) { paths, member in
                let here = "\(path)/\(member.key)"
                paths.insert(here)
                paths.formUnion(keyPaths(member.value, under: here))
            }
        default:
            return []
        }
    }

    /// Two spellings of one letter are two keys to JS, which compares code
    /// units, and one `String` to Swift. The reader keeps both.
    @Test func keysAreComparedByCodeUnit() throws {
        let value = try Self.parse("{\"\u{E9}\":1,\"e\u{301}\":2,\"\u{E9}\":3}")
        let members = try Self.members(value)
        #expect(members.count == 2)
        #expect(members.map { Array($0.key.unicodeScalars).map(\.value) } == [[0xE9], [0x65, 0x301]])
        #expect(members.map(\.value) == [.int(3), .int(2)])
        // Past the number of keys the reader walks one by one, too.
        var text = "{"
        for n in 0..<40 { text += "\"k\(n)\":\(n)," }
        text += "\"\u{E9}\":1,\"e\u{301}\":2,\"k7\":\"again\",\"\u{E9}\":3}"
        let wide = try Self.members(try Self.parse(text))
        #expect(wide.count == 42)
        #expect(wide[7] == Member("k7", .string("again")))
        #expect(wide[40].value == .int(3) && wide[41].value == .int(2))
    }

    // MARK: Where the reader is not JSON.parse, on purpose

    /// Half a surrogate pair cannot be written as UTF-8, so it is read as
    /// U+FFFD; a whole pair is its character.
    @Test func halfASurrogatePairIsReplaced() throws {
        #expect(try Self.parse(#""\ud83d\ude00""#) == .string("\u{1F600}"))
        #expect(try Self.parse(#""\uD83D\uDE00""#) == .string("\u{1F600}"))
        #expect(try Self.parse(#""\ud83d""#) == .string("\u{FFFD}"))
        #expect(try Self.parse(#""\ude00""#) == .string("\u{FFFD}"))
        #expect(try Self.parse(#""a\ud83dz""#) == .string("a\u{FFFD}z"))
        #expect(try Self.parse(#""\ud83d\u0041""#) == .string("\u{FFFD}A"))
        #expect(try Self.parse(#""\ud83d\ud83d\ude00""#) == .string("\u{FFFD}\u{1F600}"))
        #expect(try Self.parse(#""\ude00\ud83d""#) == .string("\u{FFFD}\u{FFFD}"))
    }

    /// Bytes that are not UTF-8: a JS string never holds them, because
    /// `response.json()` has already put U+FFFD in their place. Inside a
    /// string the reader does the same; anywhere else they are not JSON.
    @Test func bytesThatAreNotUTF8() throws {
        let quote = UInt8(ascii: "\"")
        #expect(try OrderedJSON.parse(Data([quote, 0x61, 0xFF, 0x62, quote])) == .string("a\u{FFFD}b"))
        #expect(try OrderedJSON.parse(Data([quote, 0xC3, quote])) == .string("\u{FFFD}"))
        #expect(try OrderedJSON.parse(Data([quote, 0x5C, 0x6E, 0xFF, quote])) == .string("\n\u{FFFD}"))   // after an escape
        #expect(try OrderedJSON.parse(Data([quote, 0xED, 0xA0, 0xBD, quote])) == .string("\u{FFFD}\u{FFFD}\u{FFFD}"))  // a surrogate, as bytes
        #expect(throws: JSONSyntaxError(.unexpectedCharacter, at: 0)) { try OrderedJSON.parse(Data([0xFF])) }
        #expect(throws: JSONSyntaxError(.unexpectedCharacter, at: 1)) { try OrderedJSON.parse(Data([0x31, 0xFF])) }
    }

    /// A byte order mark at the very start is skipped, as `response.json()`
    /// skips it. Anywhere else it is not a space.
    @Test func aByteOrderMarkAtTheStartIsSkipped() throws {
        #expect(try Self.parse("\u{FEFF}{\"a\":1}") == .object([Member("a", .int(1))]))
        #expect(try Self.parse("\u{FEFF} 1") == .int(1))
        #expect(throws: JSONSyntaxError(.unexpectedCharacter, at: 3)) { try Self.parse("\u{FEFF}\u{FEFF}1") }
        #expect(throws: JSONSyntaxError(.unexpectedCharacter, at: 1)) { try Self.parse(" \u{FEFF}1") }
        #expect(throws: JSONSyntaxError(.endOfText, at: 3)) { try Self.parse("\u{FEFF}") }
    }

    /// `TrackerJSON.maxDepth` lists and objects inside one another are read
    /// and one more is refused, by both ways in. The reader keeps its own
    /// stack, so a text far deeper than that is refused and not a crash.
    /// `JSONValueTests.theDeepestTextFitsTheStackOfAnIPhoneThread` has what
    /// the limit is for.
    @Test func nestingStopsAtTheLimit() throws {
        let limit = TrackerJSON.maxDepth
        #expect(limit == 64)
        func nested(_ depth: Int, open: String = "[", close: String = "]") -> String {
            String(repeating: open, count: depth) + String(repeating: close, count: depth)
        }
        var value = try Self.parse(nested(limit))
        var depth = 0
        while case .array(let items) = value {
            depth += 1
            guard let inner = items.first else { break }
            value = inner
        }
        #expect(depth == limit)
        #expect(throws: JSONSyntaxError(.tooDeep, at: limit)) { try Self.parse(nested(limit + 1)) }
        #expect(throws: JSONSyntaxError(.tooDeep, at: limit)) { try TrackerJSON.decode(Data(nested(limit + 1).utf8)) }

        // Objects: `{"a":` is five bytes, so the one too many opens at
        // byte 5 * limit.
        let objects = nested(limit, open: #"{"a":"#, close: "}").replacingOccurrences(of: ":}", with: ":1}")
        #expect(objects.utf8.count == limit * 6 + 1)
        #expect(try Self.parse(objects).stringify() == objects)
        #expect(try TrackerJSON.decode(Data(objects.utf8)) == (try Self.parse(objects)).json)
        let onePast = nested(limit + 1, open: #"{"a":"#, close: "}").replacingOccurrences(of: ":}", with: ":1}")
        #expect(throws: JSONSyntaxError(.tooDeep, at: limit * 5)) { try Self.parse(onePast) }
        #expect(throws: JSONSyntaxError(.tooDeep, at: limit * 5)) { try TrackerJSON.decode(Data(onePast.utf8)) }
        // The two taking turns: with one more list around them, the last
        // object is the one too many.
        let turns = nested(limit / 2, open: #"[{"a":"#, close: "}]").replacingOccurrences(of: ":}", with: ":1}")
        #expect(try Self.parse(turns).stringify() == turns)
        #expect(throws: JSONSyntaxError(.tooDeep, at: (limit / 2 - 1) * 6 + 2)) { try Self.parse("[" + turns + "]") }

        // A value that is not a list or an object is no level: the deepest
        // list holds as many of those as it likes.
        let full = nested(limit).replacingOccurrences(of: "[]", with: #"[1,"x",null,true,2.5]"#)
        #expect(try Self.parse(full).stringify() == full)
        #expect(try TrackerJSON.decode(Data(full.utf8)) == (try Self.parse(full)).json)

        #expect(throws: JSONSyntaxError(.tooDeep, at: limit)) { try Self.parse(String(repeating: "[", count: 200_000)) }
        #expect(throws: JSONSyntaxError(.tooDeep, at: limit)) { try TrackerJSON.decode(Data(String(repeating: "[", count: 200_000).utf8)) }
        // Many values side by side are not depth.
        let wide = "[" + Array(repeating: "[[]]", count: 5000).joined(separator: ",") + "]"
        #expect(try Self.parse(wide).stringify() == wide)

        // The error names the limit.
        #expect(JSONSyntaxError(.tooDeep, at: 0).description == "Not JSON: lists and objects nested more than \(limit) deep, at byte 0.")
    }

    // MARK: What a wide object costs

    private static func wideObject(_ members: Int) -> String {
        var text = "{"
        for n in 0..<members {
            if n > 0 { text += "," }
            text += "\"k\(n)\":\(n)"
        }
        return text + "}"
    }

    /// The reader adds each member to an object nobody else holds, so no
    /// member copies the ones before it. It once read the key from the open
    /// object inside the call that adds the member, and the copy made for
    /// that read was a second owner of the members: an object of 32,000
    /// members took 7 seconds to read in a release build, and takes 13 ms.
    @Test func noMemberCopiesTheObjectReadSoFar() throws {
        guard case .object(let members, let addedWhileShared) = try JSONReaderProbe.read(Self.wideObject(2000)) else {
            Issue.record("not an object")
            return
        }
        #expect(members == 2000)
        #expect(addedWhileShared == 0)

        // Inside a list and inside another object, and with lists between.
        let nested = #"[{"a":1,"b":{"c":[1,2,{"d":null,"e":[]}],"f":2,"g":{}},"h":[{"i":1,"j":2}],"k":3}]"#
        guard case .list = try JSONReaderProbe.read(nested) else {
            Issue.record("not a list")
            return
        }
        guard case .object(let outer, let shared) = try JSONReaderProbe.read(String(nested.dropFirst().dropLast())) else {
            Issue.record("not an object")
            return
        }
        #expect(outer == 4)
        #expect(shared == 0)
    }

    /// The same, by the clock, for both ways in and for keys that come back:
    /// 40,000 members in one pass take 40 to 120 ms in a debug build here,
    /// and took 15 seconds and more when each member copied the object. Two
    /// seconds tell the two apart on any machine.
    @Test func aWideObjectIsReadInOnePass() throws {
        let members = 40_000
        let data = Data(Self.wideObject(members).utf8)
        let clock = ContinuousClock()

        var value: JSONValue = .null
        let decoding = try clock.measure { value = try TrackerJSON.decode(data) }
        #expect(value.objectValue?.count == members)
        #expect(decoding < .seconds(2), "TrackerJSON.decode took \(decoding) for \(members) members")

        var ordered: OrderedJSON = .null
        let parsing = try clock.measure { ordered = try OrderedJSON.parse(data) }
        #expect(try Self.members(ordered).count == members)
        #expect(parsing < .seconds(2), "OrderedJSON.parse took \(parsing) for \(members) members")

        // Every key written a second time: the same members, new values.
        var twice = String(decoding: data, as: UTF8.self)
        twice.removeLast()
        for n in 0..<members { twice += ",\"k\(n)\":true" }
        twice += "}"
        let again = try clock.measure { ordered = try OrderedJSON.parse(Data(twice.utf8)) }
        #expect(try Self.members(ordered).count == members)
        #expect(try Self.members(ordered).last == Member("k\(members - 1)", .bool(true)))
        #expect(again < .seconds(4), "OrderedJSON.parse took \(again) for \(members) members written twice")
    }

    /// What is wrong, and at which byte.
    @Test func anErrorSaysWhatAndWhere() {
        let rows: [(String, JSONSyntaxError.Problem, Int)] = [
            ("", .endOfText, 0), ("  ", .endOfText, 2), ("[1,", .endOfText, 3), ("{\"a\"", .endOfText, 4), ("{\"a\":", .endOfText, 5),
            ("\"abc", .endOfText, 4), ("\"abc\\", .endOfText, 5), ("nul", .endOfText, 3), ("-", .endOfText, 1), ("1.", .endOfText, 2),
            ("1e", .endOfText, 2), ("\"\\u12", .endOfText, 5), ("[", .endOfText, 1), ("{", .endOfText, 1),
            ("1 2", .unexpectedCharacter, 2), ("[1 2]", .unexpectedCharacter, 3), ("{a:1}", .unexpectedCharacter, 1),
            ("{\"a\" 1}", .unexpectedCharacter, 5), ("[1,]", .unexpectedCharacter, 3), ("nulx", .unexpectedCharacter, 3),
            ("+1", .unexpectedCharacter, 0), (".5", .unexpectedCharacter, 0), ("'a'", .unexpectedCharacter, 0), ("{\"a\":1,}", .unexpectedCharacter, 7),
            ("\u{0B}1", .unexpectedCharacter, 0), ("NaN", .unexpectedCharacter, 0), ("0x10", .unexpectedCharacter, 1), ("{}x", .unexpectedCharacter, 2),
            ("01", .badNumber, 1), ("-01", .badNumber, 2), ("1.e5", .badNumber, 2), ("-x", .badNumber, 1), ("1e+", .endOfText, 3), ("[1e+]", .badNumber, 4),
            ("\"\\x41\"", .badEscape, 2), ("\"\\u12G4\"", .badEscape, 5), ("\"\\ud83d\\uZZZZ\"", .badEscape, 9), ("\"\\'\"", .badEscape, 2),
            ("\"a\tb\"", .controlCharacter, 2), ("\"a\\n\u{01}\"", .controlCharacter, 4), ("\"\u{0}\"", .controlCharacter, 1),
        ]
        for (text, problem, offset) in rows {
            #expect(throws: JSONSyntaxError(problem, at: offset), "\(text.debugDescription)") { try Self.parse(text) }
            #expect(throws: JSONSyntaxError(problem, at: offset), "\(text.debugDescription)") { try TrackerJSON.decode(Data(text.utf8)) }
        }
        #expect(JSONSyntaxError(.badNumber, at: 4).description == "Not JSON: a number JSON does not allow, at byte 4.")
        #expect(Set(JSONSyntaxError.Problem.allCases.map(\.rawValue)).count == 6)
    }

    /// Every generated file of the package reads, writes and reads back to
    /// the same members in the same order.
    @Test func committedFilesRoundTrip() throws {
        let files = try JSJSONFixture.committedFiles()
        #expect(files.count >= 30)
        for url in files {
            let ordered = try OrderedJSON.parse(Data(contentsOf: url))
            #expect(try OrderedJSON.parse(Data(ordered.stringify().utf8)) == ordered, "\(url.lastPathComponent)")
            #expect(try OrderedJSON.parse(Data(ordered.stringify(indent: 2).utf8)) == ordered, "\(url.lastPathComponent), two spaces")
        }
    }
}
