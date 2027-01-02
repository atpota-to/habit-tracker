// The bytes a file and a request are written with (docs/ios/port/01-model.md
// §4.2): `JSONByteWriter` gives what `OrderedJSON`'s writer does, which
// `OrderedJSONTests` holds to Node's `JSON.stringify`, for every fixture and
// for values made up to be awkward.

import Foundation
import Testing
@testable import TrackerKit

@Suite struct JSONByteWriterTests {
    private func expectSame(_ value: JSONValue, _ what: String, sourceLocation: SourceLocation = #_sourceLocation) {
        let written = JSONByteWriter.write(value), plain = Array(OrderedJSON(value).stringify().utf8)
        // Not in the expectation: a failure would print megabytes.
        let isSame = written == plain
        #expect(isSame, "\(what)", sourceLocation: sourceLocation)
    }

    /// Whole accounts as their snapshots hold them, and every other file the
    /// web's own JS wrote for these tests.
    @Test func everyFixture() throws {
        let folder = URL(filePath: #filePath).deletingLastPathComponent().deletingLastPathComponent().appending(path: "Fixtures")
        let files = try FileManager.default.contentsOfDirectory(at: folder, includingPropertiesForKeys: nil).filter { $0.pathExtension == "json" }
        #expect(files.count > 15)
        for file in files {
            let value = try TrackerJSON.decode(Data(contentsOf: file))
            expectSame(value, file.lastPathComponent)
            #expect(try TrackerJSON.decode(TrackerJSON.encode(value)) == value)
        }
    }

    @Test func textsToTheByte() {
        let controls = String(String.UnicodeScalarView((0 ... 0x9F).compactMap(Unicode.Scalar.init)))
        let long = String(repeating: "a long note, é. ", count: 20_000)
        let texts = [
            "", "a", "\"", "\\", "/", "\n", "\u{0}", "\u{1F}", "\u{20}", "\u{7F}", "\u{80}", "\u{2028}\u{2029}", "\u{FEFF}", "\u{FFFD}", "\u{FFFF}", "\u{10FFFF}",
            "\"\"", "a\"b", "\"a", "a\"", "\\\"\\", "line\r\nline\ttab\u{8}\u{C}", controls, controls + controls,
            // One letter as one scalar and as two, and letters of several.
            "é", "e\u{301}", "👩‍👩‍👧‍👦🏳️‍🌈", "\u{1F1EC}\u{1F1E7}", "क्षि", "\u{D7FF}\u{E000}",
            long, long + "\"", "\"" + long, long + "\u{1}" + long,
        ]
        for (i, text) in texts.enumerated() {
            expectSame(.string(text), "text \(i)")
            expectSame([text: .string(text)], "a member named by text \(i)")
        }
        // Held as Foundation holds one.
        expectSame(.string(NSString(string: "é \"bridged\" 👍").appending("\n")), "a bridged string")
        #expect(String(decoding: JSONByteWriter.write(["a\u{1}\u{1F}": "b\"\\\n\u{B}"]), as: UTF8.self) == #"{"a\u0001\u001f":"b\"\\\n\u000b"}"#)
    }

    @Test func numbersAndTheRest() {
        let doubles = [0, -0.0, 0.1, 1.5, -2.75, 1e21, 1e-7, 123456789.125, 5e-324, .greatestFiniteMagnitude, .infinity, -.infinity, .nan, 9007199254740993, 1 / 3]
        expectSame(.array(doubles.map(JSONValue.double)), "doubles")
        expectSame([0, -1, 7, .int(.max), .int(.min), .null, true, false, [], [:], [[]], [[:]], ["a": []]], "the rest")
    }

    /// The order worked out for one object is tried on the next beside it.
    @Test func keysInTheirOrder() {
        func object(_ keys: [String]) -> JSONValue { .object(JSONObject(keys.map { ($0, .string($0)) }) { $1 }) }
        expectSame(.array([
            object(["b", "a", "c"]), object(["c", "b", "a"]), object(["a", "b"]), object(["a", "b", "d"]), object([]), object(["a", "b", "c"]),
            object(["10", "9", "x", "01", "-1", "4294967295", "4294967294"]), object(["9", "10", "x", "01", "-1", "4294967295", "4294967294"]),
            // As UTF-16 sorts them, not as UTF-8 does.
            object(["\u{FFFD}", "\u{1F600}", "z"]), object(["\u{1F600}", "z", "\u{FFFD}"]),
            // One key to a dictionary, two to the file: as each is spelled.
            object(["\u{E9}", "a"]), object(["e\u{301}", "a"]), object(["K", "a"]), object(["\u{212A}", "a"]), object(["K", "a"]),
        ]), "keys")
        // The same at another depth, and between two of one shape.
        expectSame([["v": ["a": 1, "b": ["a": 1]], "w": 1], ["v": ["b": 2, "a": ["b": 1, "c": 2]], "w": 2], ["w": 3, "v": 4]], "shapes")
    }

    @Test func asDeepAsAnAnswerMayBeAndDeeper() {
        var value: JSONValue = "x"
        for i in 0 ..< 3000 { value = i % 2 == 0 ? ["k\(i % 3)": value, "n": .int(i)] : [value, .int(i)] }
        expectSame(value, "3,000 deep")
    }

    @Test func madeUpValues() {
        var random = Mulberry32(7)
        let words = ["$type", "tracker", "value", "note", "date", "createdAt", "0", "12", "é", "e\u{301}", "\u{1F600}", "", "a b", "\n"]
        func text() -> String {
            guard random.next() % 3 == 0 else { return words[Int(random.next() % UInt64(words.count))] }
            return String(String.UnicodeScalarView((0 ..< random.next() % 24).compactMap { _ in
                switch random.next() % 5 {
                case 0: Unicode.Scalar(UInt32(random.next() % 0x30))
                case 1: Unicode.Scalar(UInt32(0x2000 + random.next() % 0x60))
                case 2: Unicode.Scalar(UInt32(0x1F300 + random.next() % 0x300))
                case 3: Unicode.Scalar(UInt32(random.next() % 0x11_0000))
                default: Unicode.Scalar(UInt32(0x20 + random.next() % 0x60))
                }
            }))
        }
        func value(_ depth: Int) -> JSONValue {
            switch random.next() % (depth > 5 ? 6 : 9) {
            case 0: .null
            case 1: .bool(random.next() % 2 == 0)
            case 2: .int(Int(truncatingIfNeeded: random.next() &* 0x9E37_79B9_7F4A_7C15))
            case 3: .double(Double(bitPattern: random.next() &* 0x9E37_79B9_7F4A_7C15))
            case 4, 5: .string(text())
            case 6: .array((0 ..< random.next() % 6).map { _ in value(depth + 1) })
            default: .object(JSONObject((0 ..< random.next() % 7).map { _ in (text(), value(depth + 1)) }) { $1 })
            }
        }
        for n in 0 ..< 3000 { expectSame(value(0), "value \(n)") }
    }
}
