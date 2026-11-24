import Foundation
import Testing
import TrackerKit

/// Reads the `js-sharing-*.json` fixtures: inputs and what the web's own
/// shareText.js, shareCompose.js and shareTriggers.js answered for them,
/// written by `ios/Tools/trackerkit-data/sharing.mjs` (Fixtures/README.md).
/// Not a suite; `ShareTextTests`, `ShareComposeTests` and
/// `ShareTriggersTests` run every row, with `Mismatches`.
enum JSSharingFixture {
    typealias F = JSAnalyticsFixture

    /// The folder a larger run of the same exporter was written to, when the
    /// environment names one (`sharing.mjs`). The committed files are a few
    /// dozen rows a function; this is how thousands are compared without
    /// committing them.
    static let override = ProcessInfo.processInfo.environment["TRACKERKIT_SHARING_FIXTURES"].flatMap { $0.isEmpty ? nil : $0 }

    /// The fixture `name`: from the larger run's folder when it holds the
    /// file, else the committed one.
    static func load(_ name: String) throws -> JSONObject {
        var url = try #require(
            Bundle.module.url(forResource: name, withExtension: "json", subdirectory: "Fixtures"),
            "\(name).json is not in the test bundle: run node ios/Tools/export-trackerkit-data.mjs")
        if let override {
            let other = URL(fileURLWithPath: override).appendingPathComponent("\(name).json")
            if FileManager.default.fileExists(atPath: other.path) { url = other }
        }
        return try F.object(try TrackerJSON.decode(Data(contentsOf: url)))
    }

    /// Says how many rows a suite compared, when the fixtures are a larger run.
    static func note(_ what: String, _ rows: Mismatches) {
        guard override != nil else { return }
        print("larger run: \(what): \(rows.checked) comparisons")
    }

    /// The JSON text of a value, the same bytes for the same value, so two
    /// answers compare code unit for code unit.
    static func text(_ value: JSONValue) -> String {
        (try? String(decoding: TrackerJSON.encode(value), as: UTF8.self)) ?? "unwritable"
    }

    // MARK: Reading a row

    static func string(_ o: JSONObject?, _ key: String) -> String? {
        o?[key]?.stringValue
    }

    /// A record as a row holds it: `{ "$ref": key }` into the file's
    /// `records`, or the record itself (`{ substrate?, uri, rkey, space?,
    /// value }`). `null` or no key is nil. An empty `uri` (the JS's "no
    /// uri") stays empty, where `RepoRecord`'s reading would build one.
    static func record(_ value: JSONValue?, records: JSONObject, collection: String = TrackerCollection.number.nsid) throws -> RepoRecord? {
        guard var object = value?.objectValue else { return nil }
        if let key = object["$ref"]?.stringValue {
            object = try F.object(records[key])
        }
        let read = try RepoRecord(persisted: object, defaultCollection: collection, did: "did:plc:alex")
        guard object["uri"]?.stringValue == "" else { return read }
        return RepoRecord(uri: "", rkey: read.rkey, collection: read.collection, space: read.space, value: read.value)
    }

    static func records(_ value: JSONValue?, records pool: JSONObject, collection: String) throws -> [RepoRecord] {
        try (value?.arrayValue ?? []).compactMap { try record($0, records: pool, collection: collection) }
    }

    static func session(_ value: JSONValue?) -> ShareSession? {
        guard let o = value?.objectValue else { return nil }
        return ShareSession(did: o["did"]?.stringValue, handle: o["handle"]?.stringValue)
    }

    static func mention(_ value: JSONValue?) -> ComposeMention? {
        guard let o = value?.objectValue else { return nil }
        return ComposeMention(did: o["did"]?.stringValue, handle: o["handle"]?.stringValue, displayName: o["displayName"]?.stringValue,
                              status: o["status"]?.stringValue.flatMap(MentionStatus.init(rawValue:)))
    }

    static func mentions(_ value: JSONValue?) -> [ComposeMention] {
        (value?.arrayValue ?? []).compactMap(mention)
    }

    /// A payload the JS was handed as an object (`{ message?, link?, … }`):
    /// what Swift requires and the object lacks is empty, which every
    /// reader of it treats as the JS treats none.
    static func payload(_ value: JSONValue?) -> SharePayload? {
        guard let o = value?.objectValue else { return nil }
        let mentions = o["mentions"]?.arrayValue.map { list in
            list.compactMap(\.objectValue).map { Mention(did: $0["did"]?.stringValue ?? "", handle: $0["handle"]?.stringValue ?? "") }
        }
        return SharePayload(
            kind: o["kind"]?.stringValue.flatMap(ShareKind.init(rawValue:)) ?? .log, message: o["message"]?.stringValue ?? "",
            mentions: mentions, embed: o["embed"]?.objectValue.flatMap(ExternalEmbed.init(json:)), link: o["link"]?.stringValue ?? "",
            ogImageUrl: o["ogImageUrl"]?.stringValue ?? "", subject: o["subject"]?.stringValue, trackerUri: o["trackerUri"]?.stringValue,
            visibility: o["visibility"]?.stringValue, omitted: o["omitted"]?.arrayValue?.compactMap(\.stringValue),
            omittedAll: o["omittedAll"]?.boolValue)
    }

    // MARK: Writing an answer as the JS's

    static func json(_ embed: ExternalEmbed?) -> JSONValue {
        embed.map { .object($0.json) } ?? .null
    }

    /// A payload as the JS object it ports: the keys the JS sets, those it
    /// leaves undefined left out.
    static func json(_ p: SharePayload?) -> JSONValue {
        guard let p else { return .null }
        var o: JSONObject = ["kind": .string(p.kind.rawValue), "message": .string(p.message), "embed": json(p.embed),
                             "link": .string(p.link), "ogImageUrl": .string(p.ogImageUrl)]
        if let mentions = p.mentions {
            o["mentions"] = .array(mentions.map { .object(["did": .string($0.did), "handle": .string($0.handle)]) })
        }
        if let subject = p.subject { o["subject"] = .string(subject) }
        if let trackerUri = p.trackerUri { o["trackerUri"] = .string(trackerUri) }
        if let firstRun = p.firstRun { o["firstRun"] = .bool(firstRun) }
        if let visibility = p.visibility { o["visibility"] = .string(visibility) }
        if let omitted = p.omitted { o["omitted"] = .array(omitted.map(JSONValue.string)) }
        if let omittedAll = p.omittedAll { o["omittedAll"] = .bool(omittedAll) }
        return .object(o)
    }

    static func json(_ s: String?) -> JSONValue {
        s.map(JSONValue.string) ?? .null
    }

    /// A row's `result`, `null` when the key holds null.
    static func result(_ row: JSONObject) -> JSONValue {
        row["result"] ?? .null
    }

    /// A row's label for a failure message: its arguments.
    static func label(_ row: JSONObject, _ key: String = "args") -> String {
        text(row[key] ?? .null)
    }
}
