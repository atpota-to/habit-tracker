import Foundation
import Testing
import TrackerKit

/// Reads the `js-readers-*.json` fixtures: cases and what the web's own
/// spec.js, oneTap.js and agentInstructions.js answered for them, written by
/// `ios/Tools/trackerkit-data/readers.mjs` (Fixtures/README.md). Not a
/// suite; SpecTests, OneTapTests and AgentInstructionsTests run every row,
/// with `Mismatches`.
enum JSReadersFixture {
    /// The folder a larger run of the same exporter was written to, when the
    /// environment names one (`readers.mjs#build`). The committed files are
    /// a few hundred rows a function; this is how thousands are compared
    /// without committing them.
    static let override = ProcessInfo.processInfo.environment["TRACKERKIT_READERS_FIXTURES"].flatMap { $0.isEmpty ? nil : $0 }

    static let did = "did:plc:test"
    static let london = JSCalendar(timeZone: TimeZone(identifier: "Europe/London") ?? .gmt)
    static let locale = Locale(identifier: "en_US")

    static func load<T: Decodable>(_ name: String, as type: T.Type = T.self) throws -> T {
        let url: URL
        if let override {
            url = URL(fileURLWithPath: override).appendingPathComponent("\(name).json")
        } else {
            url = try #require(
                Bundle.module.url(forResource: name, withExtension: "json", subdirectory: "Fixtures"),
                "\(name).json is not in the test bundle: run node ios/Tools/export-trackerkit-data.mjs")
        }
        let decoder = JSONDecoder()
        decoder.userInfo[.trackerDid] = did
        return try decoder.decode(T.self, from: Data(contentsOf: url))
    }

    /// A tracker as a row holds it (`{ substrate, uri, rkey?, space?, value }`).
    /// An empty `uri` (the JS's "no uri") is kept empty, where `RepoRecord`'s
    /// reading would build one.
    static func tracker(_ json: JSONValue) throws -> TrackerRef {
        let object = try #require(json.objectValue, "a tracker row is no object")
        let record = try RepoRecord(persisted: object, defaultCollection: TrackerCollection.number.nsid, did: did)
        guard object["uri"]?.stringValue == "" else { return record }
        return RepoRecord(uri: "", rkey: record.rkey, collection: record.collection, space: record.space, value: record.value)
    }

    static func entries(_ list: [JSONValue]) throws -> [EntryRef] {
        try list.map { item in
            try RepoRecord(persisted: try #require(item.objectValue, "an entry row is no object"),
                           defaultCollection: TrackerCollection.entry.nsid, did: did)
        }
    }

    /// A JSON value as the text it is written as, keys sorted. `JSONValue`'s
    /// `==` is Swift's, which calls two spellings of one character the same
    /// string; the JS tells them apart, and so does this.
    static func written(_ value: JSONValue?) -> String {
        guard let value else { return "undefined" }
        return (try? TrackerJSON.encode(value)).map { String(decoding: $0, as: UTF8.self) } ?? "not JSON: \(value)"
    }

    /// The SHA-256 of a text's UTF-8 bytes, in lower-case hex.
    static func sha256(_ text: String) -> String {
        SHA256.hash(Array(text.utf8)).map { byte in
            let digits = String(byte, radix: 16)
            return digits.count == 1 ? "0" + digits : digits
        }.joined()
    }
}

/// `js-readers-spec.json` (SpecTests).
struct JSSpecFixture: Decodable {
    var zone: String
    var serialize: [Serialize]
    var bare: [Bare]
    var verdicts: [Verdict]

    struct Item: Decodable { var key: String; var label: String; var value: String }
    struct Serialize: Decodable { var name: String; var tracker: JSONValue; var hint: String?; var text: String; var items: [Item]? }
    struct Bare: Decodable { var name: String; var value: JSONObject; var hint: String?; var text: String }
    struct Result: Decodable { var total: Int; var understood: Int; var text: String }
    struct Verdict: Decodable { var text: String; var errors: [String]; var result: Result }
}

/// `js-readers-spec-parse.json` (SpecTests).
struct JSSpecParseFixture: Decodable {
    var zone: String
    var parse: [Row]

    struct Row: Decodable { var name: String; var text: String; var ok: Bool; var errors: [String]; var value: JSONValue }
}

/// `js-readers-onetap.json` (OneTapTests).
struct JSOneTapFixture: Decodable {
    var zone: String
    var rows: [Row]

    struct Row: Decodable {
        var name: String
        var tracker: JSONValue
        var entries: [JSONValue]
        var running: JSONValue?
        var now: String
        var result: JSONValue?
    }
}

/// `js-readers-agent.json` (AgentInstructionsTests).
struct JSAgentFixture: Decodable {
    var sets: [String: [JSONValue]]
    var docs: [Doc]
    var lists: [List]
    /// `String(10 ** n)` for n = 0 to 330.
    var pow10: [String]

    struct Context: Decodable { var handle: String?; var did: String?; var pdsEndpoint: String?; var set: String? }
    struct Doc: Decodable {
        var name: String
        var call: String
        var ctx: Context
        var length: Int
        var lines: Int
        var sha256: String
        var text: String?
    }
    struct List: Decodable { var set: String; var loggable: [String]; var spaceLeftOut: [String]; var rows: String }
}
