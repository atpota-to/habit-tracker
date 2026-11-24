import Foundation
import Testing
@testable import TrackerKit

/// Reads the `js-home-*.json` fixtures (what the web's own homeModel.js and
/// firstRun.js answered, written by `ios/Tools/trackerkit-data/home.mjs`)
/// and the preview account's files, and spells the port's answers in the
/// fixtures' shapes, so a row is one comparison. Not a suite: HomeModelTests
/// and FirstRunTests run every row, with `Mismatches`.
enum JSHomeFixture {
    /// The folder a larger run of the same exporter was written to, when the
    /// environment names one (`home.mjs#build`).
    static let override = ProcessInfo.processInfo.environment["TRACKERKIT_HOME_FIXTURES"].flatMap { $0.isEmpty ? nil : $0 }

    static let did = "did:plc:test"
    static let cal = JSCalendar(timeZone: TimeZone(identifier: "Europe/London") ?? .gmt)
    static let locale = Locale(identifier: "en_US")
    static let home = HomeModel(cal: cal, locale: locale)

    /// A `js-home-*` file (from the override folder when there is one), or
    /// any other fixture, as JSON.
    static func load(_ name: String) throws -> JSONObject {
        let url: URL
        if let override, name.hasPrefix("js-home-"), FileManager.default.fileExists(atPath: "\(override)/\(name).json") {
            url = URL(fileURLWithPath: override).appendingPathComponent("\(name).json")
        } else {
            url = try #require(
                Bundle.module.url(forResource: name, withExtension: "json", subdirectory: "Fixtures"),
                "\(name).json is not in the test bundle: run node ios/Tools/export-trackerkit-data.mjs")
        }
        return try #require(try TrackerJSON.decode(Data(contentsOf: url)).objectValue, "\(name).json is no object")
    }

    // MARK: Records

    /// A record as a JS row holds it (`{ substrate?, uri, rkey, value }`).
    static func record(_ json: JSONValue?, collection: String) throws -> RepoRecord {
        let object = try #require(json?.objectValue, "a record row is no object")
        return try RepoRecord(persisted: object, defaultCollection: collection, did: did)
    }

    static func tracker(_ json: JSONValue?) throws -> TrackerRef {
        try record(json, collection: TrackerCollection.number.nsid)
    }

    static func date(_ json: JSONValue?) throws -> Date {
        JSTime.date(ms: Double(try #require(json?.intValue, "no moment: \(String(describing: json))")))
    }

    static func ms(_ date: Date?) -> JSONValue {
        date.map { .int(Int(JSTime.ms($0))) } ?? .null
    }

    static func text(_ s: String?) -> JSONValue {
        s.map(JSONValue.string) ?? .null
    }

    static func int(_ n: Int?) -> JSONValue {
        n.map(JSONValue.int) ?? .null
    }

    static func strings(_ list: [String]) -> JSONValue {
        .array(list.map(JSONValue.string))
    }

    // MARK: The preview account

    /// One variant of a `preview-*` file: its snapshot, and this device's
    /// check-in settings and Later lists.
    struct Preview {
        var snapshot: StoreSnapshot
        var settings: [String: CheckinDevice]
        var later: [String: [String]]

        var trackers: [TrackerRef] { snapshot.trackers ?? [] }
        var entriesByTracker: [String: [EntryRef]] { snapshot.entriesByTracker ?? [:] }
        var records: [OccurrenceRecord] { (snapshot.checkinRecords ?? []).map(OccurrenceRecord.init) }
        var config: CheckinsValue? { snapshot.checkins?.checkins }

        func tracker(_ name: String) throws -> TrackerRef {
            try #require(trackers.first { $0.tracker.name == name }, "no tracker \(name)")
        }
    }

    static func preview(_ file: String, _ variant: String) throws -> Preview {
        let root = try load(file)
        let held = try #require(root["variants"]?.objectValue?[variant]?.objectValue, "\(file) has no \(variant)")
        let account = try #require(held["did"]?.stringValue)
        let decoder = JSONDecoder()
        decoder.userInfo[.trackerDid] = account
        let snapshot = try decoder.decode(StoreSnapshot.self, from: try TrackerJSON.encode(held["snapshot"] ?? .object([:])))
        var settings: [String: CheckinDevice] = [:]
        for (id, value) in held["device"]?.objectValue?["settings"]?.objectValue ?? [:] {
            settings[id] = CheckinDevice(json: value)
        }
        var later: [String: [String]] = [:]
        for (key, value) in held["device"]?.objectValue?["later"]?.objectValue ?? [:] {
            later[key] = (value.arrayValue ?? []).compactMap(\.stringValue)
        }
        return Preview(snapshot: snapshot, settings: settings, later: later)
    }

    /// The inputs `homeCheckins` and the rest take (check-home's `stateOf`).
    struct State {
        var config: CheckinsValue?
        var settings: [String: CheckinDevice]
        var records: [OccurrenceRecord]
        var trackers: [TrackerRef]
        var entriesByTracker: [String: [EntryRef]]
        var later: [String: [String]]
        var letGo: [String] = []
        var remindersLive = true
        var now: Date
        var healthDevice: HealthDeviceState?

        var deviceFor: CheckinDeviceLookup { .map(settings) }
        var laterFor: @Sendable (String, String) -> [String] {
            let held = later
            return { id, day in held["\(id)|\(day)"] ?? [] }
        }

        func checkins(_ home: HomeModel = JSHomeFixture.home) -> HomeCheckins {
            home.homeCheckins(config: config, deviceFor: deviceFor, records: records, trackers: trackers, entriesByTracker: entriesByTracker,
                              laterFor: laterFor, letGo: letGo, remindersLive: remindersLive, now: now, healthDevice: healthDevice)
        }

        /// The config with only these check-ins (check-home's `only`).
        mutating func keepOnly(_ ids: [String]) {
            guard var raw = config?.raw else { return }
            raw["checkins"] = .array((raw["checkins"]?.arrayValue ?? []).filter { c in
                ids.contains { $0 == c.objectValue?["id"]?.stringValue }
            })
            config = CheckinsValue(raw: raw)
        }
    }

    static func state(_ p: Preview, now: Date) -> State {
        State(config: p.config, settings: p.settings, records: p.records, trackers: p.trackers, entriesByTracker: p.entriesByTracker,
              later: p.later, now: now)
    }

    /// check-home's `modelOf`: the check-ins, and the rest read with their
    /// pending trackers and the ledger in their order.
    struct Model {
        var checkins: HomeCheckins
        var soFar: [SoFarRow]
        var newWeek: [NewWeekRow]
        var today: TodaySplit
        var ledger: WeekLedger
    }

    static func model(_ st: State, hrefFor: (TrackerRef) -> String? = { _ in nil }) -> Model {
        let checkins = st.checkins()
        let order = ([checkins.hero, checkins.upcoming].compactMap { $0 } + checkins.others).map(\.id)
        return Model(
            checkins: checkins,
            soFar: home.soFarToday(trackers: st.trackers, entriesByTracker: st.entriesByTracker, config: st.config, pending: checkins.pending,
                                   now: st.now, healthDevice: st.healthDevice),
            newWeek: home.newWeekReadings(trackers: st.trackers, entriesByTracker: st.entriesByTracker, config: st.config, now: st.now,
                                          healthDevice: st.healthDevice),
            today: home.todayTrackers(trackers: st.trackers, entriesByTracker: st.entriesByTracker, config: st.config, now: st.now,
                                      healthDevice: st.healthDevice),
            ledger: home.weekLedger(trackers: st.trackers, entriesByTracker: st.entriesByTracker, config: st.config, order: order,
                                    pending: checkins.pending, pendingWord: checkins.pendingWord, now: st.now, hrefFor: hrefFor))
    }

    // MARK: The answers, spelled as the fixtures spell them

    static func described(_ d: DescribedCheckin?) -> JSONValue {
        guard let d else { return .null }
        return .array([
            .string(d.id), .string(d.state.rawValue), .bool(d.actionable), .bool(d.soon), .bool(d.catchUp), .bool(d.today), .string(d.date),
            int(d.n), text(d.rkey), ms(d.at), int(d.remaining), int(d.done), int(d.total), int(d.toGo), text(d.headline), text(d.line),
            text(d.lineDesktop), text(d.startLabel), .bool(d.startable), .string(d.subtitle),
            .array(d.queue.map { .array([.string($0.id), .string($0.name), .string($0.color.rawValue)]) }), strings(d.pending),
            text(d.streak), text(d.streakRkey),
        ])
    }

    static func checkins(_ h: HomeCheckins) -> JSONObject {
        [
            "has": .bool(h.hasCheckins),
            "hero": described(h.hero),
            "upcoming": described(h.upcoming),
            "others": .array(h.others.map(described)),
            "catchUps": .array(h.catchUps.map { c in
                .array([.string(c.key), .string(c.id), .string(c.name), .string(c.date), int(c.n), text(c.rkey), .string(c.reason.rawValue),
                        .string(c.title), .string(c.text), .string(c.color.rawValue), strings(c.uris), strings(c.names)])
            }),
            "lastNight": h.lastNight.map { l in
                .array([.string(l.id), .string(l.date), .int(l.n), .string(l.rkey), .string(l.title), .string(l.subtitle)])
            } ?? .null,
            "pending": .array(h.pending.items.map { .array([.string($0.uri), ms($0.at)]) }),
            "word": .string(h.pendingWord),
            "allPaused": .bool(h.allPaused),
        ]
    }

    static func row(_ r: SoFarRow) -> JSONValue {
        .array([.string(r.uri), .string(r.name), .string(r.color.rawValue), .string(r.glyph.rawValue), .string(r.value)])
    }

    static func ledger(_ L: WeekLedger) -> JSONObject {
        [
            "caption": .string(L.caption),
            "days": .array(L.days.map { .array([.string($0.short), .string($0.long), .bool($0.today)]) }),
            "groups": .array(L.groups.map { g in
                .array([.string(g.id), text(g.title), .array(g.rows.map { r in
                    .array([.string(r.id), .string(r.name), .string(r.color.rawValue), .bool(r.offProfile), text(r.href),
                            .array(r.cells.map { .array([.string($0.kind.rawValue), text($0.text), text($0.sr)]) }), .string(r.summary)])
                })])
            }),
            "footnote": .string(L.footnote),
            "kind": .string(L.footnoteKind.rawValue),
            "words": text(L.pendingWords),
            "empty": .bool(L.empty),
        ]
    }

    /// Each key of an answer the fixture holds, compared on its own so a
    /// failure names the part that differs.
    static func compare(_ got: JSONObject, _ want: JSONObject, _ keys: [String], _ m: inout Mismatches, _ what: String) {
        for key in keys {
            m.check(got[key] ?? .null, want[key] ?? .null, "\(what) \(key)")
        }
    }

    // MARK: js-home-synth's inputs

    /// The pool, every drawn case's trackers.
    static func pool(_ root: JSONObject) throws -> [TrackerRef] {
        try (root["pool"]?.arrayValue ?? []).map(tracker)
    }

    /// An entry of an entry set (`home.mjs#entryOf`).
    static func entry(_ row: [JSONValue], index k: Int, pool: [TrackerRef]) throws -> EntryRef {
        let ti = try #require(row[0].intValue)
        let t = pool[ti]
        let date = try #require(row[1].stringValue)
        let created = ISOTime.string(try JSHomeFixture.date(row[3]))
        var v: JSONObject = ["$type": .string("\(trackerNS).entry"), "tracker": .string(t.uri),
                             "trackerKind": .string(t.substrate?.rawValue ?? ""), "date": .string(date), "createdAt": .string(created)]
        if !row[2].isNull { v["value"] = row[2] }
        if t.substrate == .time { v["startedAt"] = .string(created) }
        if !row[4].isNull { v["updatedAt"] = .string(ISOTime.string(try JSHomeFixture.date(row[4]))) }
        let rkey = t.substrate == .number ? "\(t.rkey)-\(date)" : "e\(k)"
        return RepoRecord(uri: "at://\(did)/\(trackerNS).entry/e\(k)", rkey: rkey, collection: TrackerCollection.entry.nsid, value: v)
    }

    static func entriesByTracker(_ set: [JSONValue], pool: [TrackerRef]) throws -> [String: [EntryRef]] {
        var by: [String: [EntryRef]] = [:]
        for t in pool { by[t.uri] = [] }
        for (k, row) in set.enumerated() {
            let e = try entry(try #require(row.arrayValue), index: k, pool: pool)
            by[e.value["tracker"]?.stringValue ?? "", default: []].append(e)
        }
        return by
    }

    /// An occurrence record (`home.mjs#recordOf`).
    static func occurrence(_ row: [JSONValue], uris: [String]) throws -> OccurrenceRecord {
        let id = try #require(row[0].stringValue)
        let date = try #require(row[1].stringValue)
        let n = try #require(row[2].intValue)
        func list(_ v: JSONValue) -> JSONValue { .array((v.arrayValue ?? []).compactMap(\.intValue).map { .string(uris[$0]) }) }
        var value: JSONObject = ["$type": .string("\(trackerNS).checkin"), "checkin": .string(id), "date": .string(date), "n": .int(n),
                                 "answered": list(row[3]), "skipped": list(row[4]), "startedAt": .string(ISOTime.string(try JSHomeFixture.date(row[5])))]
        if !row[6].isNull { value["finishedAt"] = .string(ISOTime.string(try JSHomeFixture.date(row[6]))) }
        let rkey = "\(id)-\(date)-\(n)"
        return OccurrenceRecord(uri: "at://\(did)/\(trackerNS).checkin/\(rkey)", rkey: rkey, value: value)
    }

    static func settings(_ json: JSONValue?) -> [String: CheckinDevice] {
        var out: [String: CheckinDevice] = [:]
        for (id, value) in json?.objectValue ?? [:] { out[id] = CheckinDevice(json: value) }
        return out
    }

    static func later(_ json: JSONValue?) -> [String: [String]] {
        var out: [String: [String]] = [:]
        for (key, value) in json?.objectValue ?? [:] { out[key] = (value.arrayValue ?? []).compactMap(\.stringValue) }
        return out
    }
}
