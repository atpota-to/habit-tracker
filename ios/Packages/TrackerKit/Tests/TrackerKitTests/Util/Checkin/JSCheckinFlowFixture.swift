import Foundation
import Testing
@testable import TrackerKit

/// Reads the `js-checkin-flow-*.json` fixtures: inputs and what the web's
/// own checkinFlow.js answered for them, written by
/// `ios/Tools/trackerkit-data/checkin-flow.mjs` (Fixtures/README.md), and
/// the preview account's variants out of the `preview-*.json` files the
/// bench's vectors are read against. Not a suite; CheckinFlowTests runs
/// every row.
enum JSCheckinFlowFixture {
    typealias F = JSAnalyticsFixture

    static let london = JSCalendar(timeZone: TimeZone(identifier: "Europe/London")!)
    static let flow = CheckinFlow(cal: london, locale: Locale(identifier: "en_US"))
    static let flowGB = CheckinFlow(cal: london, locale: Locale(identifier: "en_GB"))

    /// The flow in a locale as the JS spells it (`en-US`, `en-GB`).
    static func flow(_ locale: String) -> CheckinFlow {
        locale == "en-GB" ? flowGB : flow
    }

    /// The fixture `name`. When `TRACKERKIT_CHECKIN_FLOW_FIXTURES` names a
    /// folder that holds the file, it is read from there: a larger run of
    /// the same exporter, kept outside the repository.
    static func load(_ name: String) throws -> JSONObject {
        var url = try #require(
            Bundle.module.url(forResource: name, withExtension: "json", subdirectory: "Fixtures"),
            "\(name).json is not in the test bundle: run node ios/Tools/export-trackerkit-data.mjs")
        if let folder = larger {
            let other = URL(fileURLWithPath: folder).appendingPathComponent("\(name).json")
            if FileManager.default.fileExists(atPath: other.path) { url = other }
        }
        return try F.object(try TrackerJSON.decode(Data(contentsOf: url)))
    }

    static let larger = ProcessInfo.processInfo.environment["TRACKERKIT_CHECKIN_FLOW_FIXTURES"].flatMap { $0.isEmpty ? nil : $0 }

    static func note(_ what: String, _ rows: Mismatches) {
        guard larger != nil else { return }
        print("larger run: \(what): \(rows.checked) comparisons")
    }

    // MARK: - Records

    /// A drawn tracker, `{ substrate, uri, rkey, value }`. A substrate this
    /// app does not know (`hologram`) makes a record that is no tracker.
    static func tracker(_ o: JSONObject) throws -> TrackerRef {
        let substrate = try F.string(o["substrate"])
        return TrackerRef(uri: try F.string(o["uri"]), rkey: try F.string(o["rkey"]), collection: "to.atpota.tracker.\(substrate)",
                          value: try F.object(o["value"]))
    }

    /// An entry `{ rkey?, uri?, value }`. One with no rkey (a JS entry
    /// whose rkey is `undefined`) has the empty rkey.
    static func entry(_ o: JSONObject) throws -> EntryRef {
        let rkey = o["rkey"]?.stringValue ?? ""
        return EntryRef(uri: o["uri"]?.stringValue ?? "at://did:plc:test/to.atpota.tracker.entry/\(rkey)", rkey: rkey,
                        collection: TrackerCollection.entry.nsid, value: try F.object(o["value"]))
    }

    /// An entry of the test account, built in a test.
    static func entryRef(rkey: String, value: JSONObject) -> EntryRef {
        EntryRef(uri: "at://did:plc:test/to.atpota.tracker.entry/\(rkey)", rkey: rkey, collection: TrackerCollection.entry.nsid, value: value)
    }

    /// A tracker of the test account, built in a test; nil is a record of
    /// no substrate (the bench's `{ value: { prompt } }`).
    static func trackerRef(_ substrate: Substrate?, _ value: JSONObject) -> TrackerRef {
        let collection = substrate?.collection.nsid ?? "to.atpota.tracker.hologram"
        return TrackerRef(uri: "at://did:plc:test/\(collection)/t", rkey: "t", collection: collection, value: value)
    }

    static func entries(_ value: JSONValue?) throws -> [EntryRef] {
        try F.rows(value).map(entry)
    }

    /// A text, nil for `null` and for a missing key.
    static func text(_ value: JSONValue?) -> String? {
        value?.stringValue
    }

    static func strings(_ value: JSONValue?) throws -> [String] {
        try F.list(value).map { try F.string($0) }
    }

    /// Indexes into a list of the case's entries.
    static func picked(_ value: JSONValue?, from list: [EntryRef]) throws -> [EntryRef] {
        try F.list(value).map { list[try F.int($0)] }
    }

    /// A quick pick as one line: its value's bits, its label, its sub.
    static func line(_ p: QuickPick) -> String {
        "\(F.text(p.value))|\(p.label)|\(p.sub ?? "-")"
    }

    static func pickLines(_ value: JSONValue?) throws -> [String] {
        try F.lists(value).map { "\(F.text(try F.num($0[0])))|\(try F.string($0[1]))|\($0[2].stringValue ?? "-")" }
    }

    // MARK: - The preview account

    /// One variant of the preview account, as the bench's `load(variant)`
    /// reads it, with what an occurrence fixture adds to it.
    struct Account {
        var trackers: [TrackerRef]
        var entriesByTracker: [String: [EntryRef]]
        var records: [OccurrenceRecord]
        var checkins: [CheckinDef]
        var devices: [String: CheckinDevice]
        var later: [String: [String]]
        var pausedUntil: String?
        var pauses: [PauseStretch]?

        func tracker(_ name: String) throws -> TrackerRef {
            try #require(trackers.first { $0.tracker.name == name }, "no tracker \(name)")
        }

        func entries(_ t: TrackerRef) -> [EntryRef] {
            entriesByTracker[t.uri] ?? []
        }

        func checkin(_ id: String) throws -> CheckinDef {
            try #require(checkins.first { $0.id == id }, "no check-in \(id)")
        }

        func record(_ rkey: String) throws -> OccurrenceRecord {
            try #require(records.first { $0.rkey == rkey }, "no record \(rkey)")
        }

        /// The bench's `ctx(id)`.
        func ctx(_ id: String) -> FlowContext {
            let later = later
            return FlowContext(device: devices[id], records: records, trackers: trackers, entriesByTracker: entriesByTracker,
                               laterFor: { id, date in later["\(id)|\(date)"] ?? [] }, pausedUntil: pausedUntil, pauses: pauses)
        }

        /// A tracker by its place in `trackers`, or a URI that is none of them.
        func ref(_ uri: String) -> String {
            trackers.firstIndex { JSText.utf8Equal($0.uri, uri) }.map(String.init) ?? uri
        }

        static func ref(_ value: JSONValue) throws -> String {
            if let i = value.intValue { return String(i) }
            return try F.string(value)
        }
    }

    /// The three preview files the bench's variants are in, read once.
    static let previews: [String: JSONObject] = {
        var out: [String: JSONObject] = [:]
        for name in ["preview-london-2026-10-18T2020", "preview-london-2026-10-18T2040", "preview-london-2026-10-18T2114"] {
            guard let url = Bundle.module.url(forResource: name, withExtension: "json", subdirectory: "Fixtures"),
                  let data = try? Data(contentsOf: url), let value = try? TrackerJSON.decode(data), let object = value.objectValue
            else { continue }
            out[name] = object
        }
        return out
    }()

    /// Where the bench builds each variant: the file that holds it.
    static let benchFiles = [
        "artboard": "preview-london-2026-10-18T2020", "evening:2": "preview-london-2026-10-18T2020", "count": "preview-london-2026-10-18T2020",
        "random-due": "preview-london-2026-10-18T2020", "no-checkins": "preview-london-2026-10-18T2020",
        "evening:3": "preview-london-2026-10-18T2040", "evening:done": "preview-london-2026-10-18T2114",
    ]

    static func account(_ variant: String, file: String? = nil) throws -> Account {
        let name = try #require(file ?? benchFiles[variant], "no file for \(variant)")
        let preview = try #require(previews[name], "\(name).json is not in the test bundle")
        let v = try F.object(try F.object(preview["variants"])[variant])
        let s = try F.object(v["snapshot"])
        let trackers = try F.rows(s["trackers"]).map { try RepoRecord(persisted: $0, defaultCollection: "the.default", did: "did:plc:test") }
        var entries: [String: [EntryRef]] = [:]
        for (uri, list) in try F.object(s["entriesByTracker"]) { entries[uri] = try F.entries(list) }
        let records = JSCheckinFixture.records(try F.list(s["checkinRecords"]))
        let singleton = CheckinsValue(raw: s["checkins"]?.objectValue?["value"]?.objectValue ?? [:])
        let device = try F.object(v["device"])
        var devices: [String: CheckinDevice] = [:]
        for (id, value) in device["settings"]?.objectValue ?? [:] { devices[id] = CheckinDevice(json: value) }
        var later: [String: [String]] = [:]
        for (key, value) in device["later"]?.objectValue ?? [:] { later[key] = (value.arrayValue ?? []).compactMap(\.stringValue) }
        return Account(trackers: trackers, entriesByTracker: entries, records: records, checkins: singleton.checkins ?? [], devices: devices,
                       later: later, pausedUntil: singleton.pausedUntil, pauses: singleton.pauses)
    }

    /// A source of the occurrence fixtures, with `extra` added as the
    /// exporter's `accountOf` adds it: the check-ins only on `extraOn`.
    static func account(source: JSONObject, extra: JSONObject, extraOn: [String]) throws -> Account {
        let variant = try F.string(source["variant"])
        var a = try account(variant, file: try F.string(source["file"]))
        a.trackers += try F.rows(extra["trackers"]).map { try RepoRecord(persisted: $0, defaultCollection: "the.default", did: "did:plc:test") }
        for (uri, list) in try F.object(extra["entries"]) { a.entriesByTracker[uri] = try F.entries(list) }
        a.records += JSCheckinFixture.records(try F.list(extra["records"]))
        if extraOn.contains(variant) { a.checkins += try F.rows(extra["checkins"]).map(CheckinDef.init(raw:)) }
        for (id, value) in try F.object(extra["devices"]) { a.devices[id] = CheckinDevice(json: value) }
        for (key, value) in try F.object(extra["later"]) { a.later[key] = (value.arrayValue ?? []).compactMap(\.stringValue) }
        return a
    }

    // MARK: - An action

    static func line(_ action: FlowAction) -> String {
        switch action {
        case .resume(let rkey, let date, let n): "resume|\(rkey ?? "-")|\(date)|\(n)"
        case .start(let date, let n): "start|\(date)|\(n)"
        case .summary(let rkey, let date): "summary|\(rkey ?? "-")|\(date)"
        case .none(let next, let logged): "none|\(next.map { String(JSCoreFixture.ms($0)) } ?? "-")|\(logged)"
        }
    }

    /// A row of `resolves` from its fifth cell on, the same way.
    static func actionLine(_ cells: ArraySlice<JSONValue>) throws -> String {
        let c = Array(cells)
        switch try F.string(c[0]) {
        case "resume": return "resume|\(c[1].stringValue ?? "-")|\(try F.string(c[2]))|\(try F.int(c[3]))"
        case "start": return "start|\(try F.string(c[1]))|\(try F.int(c[2]))"
        case "summary": return "summary|\(c[1].stringValue ?? "-")|\(try F.string(c[2]))"
        default: return "none|\(c[1].intValue.map(String.init) ?? "-")|\(try F.bool(c[2]))"
        }
    }
}
