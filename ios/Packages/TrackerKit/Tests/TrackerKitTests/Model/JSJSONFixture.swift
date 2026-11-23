import Foundation
import Testing
import TrackerKit

/// Reads `js-json.json`: JSON texts and what Node's `JSON.parse` and
/// `JSON.stringify` made of them, written by
/// `ios/Tools/trackerkit-data/json.mjs` (Fixtures/README.md). Not a suite;
/// `JSONValueTests` and `OrderedJSONTests` run every row.
struct JSJSONFixture: Decodable {
    var parse: [Parse]
    var numbers: [Number]
    var indents: [Indents]
    var doubles: [DoubleRow]
    var wholes: [Whole]

    /// `ok`: whether `text` is JSON. The rest are `JSON.stringify` of what it
    /// parsed to: `compact`, `two` with two spaces (not on every row), and
    /// `sorted`, with each object's keys put in again in sorted order.
    struct Parse: Decodable {
        var text: String
        var ok: Bool
        var compact: String?
        var two: String?
        var sorted: String?
        /// The text makes half a surrogate pair; the outputs are of the
        /// value with each half replaced by U+FFFD.
        var lone: Bool?
        /// An object holds two keys that are one `String` to Swift.
        var equivalentKeys: Bool?
    }

    /// `x`: the bits of the double `JSON.parse` reads `text` as. `i`: the
    /// whole number the text spells exactly, where 64 bits hold it.
    struct Number: Decodable {
        var text: String
        var x: String
        var i: String?
    }

    /// `JSON.stringify(JSON.parse(text), null, n)` for each `n`.
    struct Indents: Decodable {
        var text: String
        var out: [Out]

        struct Out: Decodable {
            var n: Int
            var s: String
        }
    }

    /// `JSON.stringify` of the double with the bits `x`.
    struct DoubleRow: Decodable {
        var x: String
        var s: String
    }

    /// `JSON.stringify(Number(i))`.
    struct Whole: Decodable {
        var i: String
        var s: String
    }

    static func load() throws -> JSJSONFixture {
        try JSCoreFixture.load("js-json")
    }

    /// Every generated JSON file this package holds: the fixtures of the
    /// test bundle and TrackerKit's own resources.
    static func committedFiles() throws -> [URL] {
        let models = try #require(
            Bundle.module.url(forResource: "models-fixture", withExtension: "json", subdirectory: "Fixtures"))
        let fixtures = try FileManager.default
            .contentsOfDirectory(at: models.deletingLastPathComponent(), includingPropertiesForKeys: nil, options: [.skipsHiddenFiles])
            .filter { $0.pathExtension == "json" }
            .sorted { $0.lastPathComponent < $1.lastPathComponent }
        let resources = try TrackerKitResource.allCases.map { try #require($0.url, "\($0.rawValue).json is not in TrackerKit's bundle") }
        return fixtures + resources
    }
}

extension JSONValue {
    /// Whether a whole number in the tree is past 2^53, where JS writes the
    /// nearest double and `TrackerJSON.encode` every digit.
    var holdsWholePastDouble: Bool {
        switch self {
        case .int(let number): number.magnitude > 1 << 53
        case .array(let items): items.contains(where: \.holdsWholePastDouble)
        case .object(let members): members.values.contains(where: \.holdsWholePastDouble)
        default: false
        }
    }
}
