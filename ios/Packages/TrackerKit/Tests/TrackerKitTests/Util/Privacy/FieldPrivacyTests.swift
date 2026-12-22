// FieldPrivacy: `src/utils/fieldPrivacy.js` (docs/ios/port/08-utils-privacy-areas.md
// §2.1, §3.2, vectors §5.1). Every row was computed by Node 22 from the web
// module. `PrivacyFixtures` is shared with `RowLocksTests` and
// `PrivateInputsTests`.

import Foundation
import Testing
@testable import TrackerKit

/// 08 §5's fixtures.
enum PrivacyFixtures {
    static let me = "did:plc:me"
    static let them = "did:plc:them"
    static let personal = "at://did:plc:me/space/to.atpota.tracker.personal/self"
    static let group = "at://did:plc:me/space/to.atpota.tracker.group/3kgroup"
    static let now = Date(timeIntervalSince1970: 1_793_698_200) // 2026-11-03T09:30:00Z
    static let later = Date(timeIntervalSince1970: 1_793_815_200) // 2026-11-04T18:00:00Z
    static let written = Date(timeIntervalSince1970: 1_793_642_400) // 2026-11-02T18:00:00Z

    static func kv(_ key: String, _ value: JSONValue) -> JSONValue { ["key": .string(key), "value": value] }
    static func kt(_ key: String, _ text: String) -> JSONValue { ["key": .string(key), "text": .string(text)] }

    static func col(_ key: String, _ label: String, _ extra: JSONObject = [:]) -> JSONValue {
        let base: JSONObject = ["key": .string(key), "label": .string(label), "type": "number"]
        return .object(base.merging(extra) { $1 })
    }
    static func total(_ key: String, _ label: String, _ expr: String) -> JSONValue {
        ["key": .string(key), "label": .string(label), "expr": .string(expr)]
    }

    static let distance = col("distance", "Distance", ["unit": "m", "scale": 3, "dimension": "distance"])
    static let moving = col("moving", "Moving time", ["type": "duration", "unit": "min", "scale": 0])
    static let hr = col("hr", "Heart rate", ["unit": "bpm", "scale": 0, "visibility": "private"])
    static let kcal = col("kcal", "Calories", ["unit": "kcal", "scale": 0, "visibility": "unlisted"])
    static let note = col("note", "Note", ["type": "text"])
    static let cols = [distance, moving, hr, kcal, note]
    static let rollups = [
        total("beats", "Beats", "hr * moving"), total("pacepart", "Moving per km", "moving / distance"),
        total("burn", "Burn", "kcal * 1"),
    ]

    static func record(_ name: String, _ rkey: String, _ value: JSONObject, uri: String? = nil,
                       space: String? = nil) -> TrackerRef {
        TrackerRef(uri: uri ?? "at://\(me)/to.atpota.tracker.\(name)/\(rkey)", rkey: rkey,
                   collection: name.isEmpty ? "" : "to.atpota.tracker.\(name)", space: space, value: value)
    }

    static let ride = record("dataset", "3kride", [
        "$type": "to.atpota.tracker.dataset", "name": "Ride", "inputMethod": "form", "visibility": "public",
        "fields": .array(cols), "rollups": .array(rollups), "createdAt": "2026-10-01T08:00:00Z",
    ])
    static func with(_ t: TrackerRef, _ change: (inout JSONObject) -> Void) -> TrackerRef {
        var out = t
        change(&out.value)
        return out
    }
    static func ride(cols: [JSONValue], rollups more: [JSONValue] = []) -> TrackerRef {
        with(ride) {
            $0["fields"] = .array(cols)
            $0["rollups"] = .array(rollups + more)
        }
    }
    static let unlistedRide = with(ride) { $0["visibility"] = "unlisted" }
    static let bareRide = with(ride) { $0["visibility"] = nil }
    static let spaceRide = record("dataset", "3ksride", ride.value,
                                  uri: "\(group)/did:plc:me/to.atpota.tracker.dataset/3ksride", space: group)
    static let strength = record("dataset", "3kstr", [
        "$type": "to.atpota.tracker.dataset", "name": "Strength", "inputMethod": "form", "visibility": "public",
        "fields": [
            ["key": "exercise", "label": "Exercise", "type": "text"], ["key": "reps", "label": "Reps", "type": "number"],
            ["key": "weight", "label": "Weight", "type": "number", "unit": "g", "scale": 1, "dimension": "mass"],
        ],
        "rollups": [["key": "volume", "label": "Volume", "expr": "reps * weight"]],
    ])
    static let run = record("number", "3krun", [
        "name": "Run", "visibility": "public", "inputMethod": "value", "unit": "km", "scale": 1,
    ])
    /// `ride` with no visibility on `hr`.
    static let madePublic = ride(cols: [distance, moving, dropping("visibility", hr), kcal, note])
    /// `ride` with `distance` private too.
    static let madePrivate = ride(cols: [setting("visibility", "private", distance), moving, hr, kcal, note])

    static func setting(_ key: String, _ value: JSONValue, _ v: JSONValue) -> JSONValue {
        var o = v.objectValue ?? [:]
        o[key] = value
        return .object(o)
    }
    static func dropping(_ key: String, _ v: JSONValue) -> JSONValue {
        var o = v.objectValue ?? [:]
        o[key] = nil
        return .object(o)
    }

    static func rideFields(_ n: Int, _ over: [String: JSONValue] = [:], without: String? = nil) -> [JSONValue] {
        [("distance", 20000 * n), ("moving", 60 * n), ("hr", 140 + n), ("kcal", 500 * n)]
            .filter { $0.0 != without }.map { kv($0.0, over[$0.0] ?? .int($0.1)) } + [kt("note", "Ride \(n)")]
    }

    static func entryRow(_ t: TrackerRef, _ rkey: String, _ fields: [JSONValue]?, _ extra: JSONObject = [:]) -> EntryRef {
        var value: JSONObject = [
            "$type": "to.atpota.tracker.entry", "tracker": .string(t.uri), "trackerKind": "dataset",
            "date": "2026-11-02", "visibility": t.value["visibility"] ?? "unlisted",
            "createdAt": "2026-11-02T18:00:00.000Z",
        ]
        value["fields"] = fields.map(JSONValue.array)
        return EntryRef(uri: "at://\(me)/to.atpota.tracker.entry/\(rkey)", rkey: rkey, cid: "cid-\(rkey)",
                        collection: "to.atpota.tracker.entry", value: value.merging(extra) { $1 })
    }
    static func partRow(_ t: TrackerRef, _ rkey: String, _ fields: [JSONValue]) -> RepoRecord {
        partRow(rkey, [
            "$type": "to.atpota.tracker.entryPart", "entry": .string("at://\(me)/to.atpota.tracker.entry/\(rkey)"),
            "tracker": .string(t.uri), "fields": .array(fields), "createdAt": "2026-11-02T18:00:00.000Z",
        ])
    }
    static func partRow(_ rkey: String, _ value: JSONObject) -> RepoRecord {
        RepoRecord(uri: "\(personal)/did:plc:me/to.atpota.tracker.entryPart/\(rkey)", rkey: rkey, cid: "pcid-\(rkey)",
                   collection: "to.atpota.tracker.entryPart", space: personal, value: value)
    }
    /// `written(t, rkey, fields)`: the row's entry and its part, as stored.
    static func written(_ t: TrackerRef, _ rkey: String, _ fields: [JSONValue]) -> (entry: EntryRef, part: RepoRecord?) {
        let split = FieldPrivacy.splitRow(t, fields)
        return (entryRow(t, rkey, split.entryFields),
                split.partFields.isEmpty ? nil : partRow(t, rkey, split.partFields))
    }
    static let a = written(ride, "3kaaa", rideFields(1))
    static let joined1 = FieldPrivacy.joinPart(a.entry, a.part, tracker: ride)

    // MARK: Workouts

    static let line = "_p~iF~ps|U_ulLnnqC_mqNvxq`@"
    static let line2 = "_p~iF~ps|U_ulLnnqC"
    static let pub: JSONValue = ["polyline": .string(line), "trimmed": 500]
    static let priv: JSONValue = ["polyline": .string(line2)]
    static let whr = col("hr", "Average heart rate", ["unit": "bpm", "scale": 0])
    static let wcols = [distance, col("moving", "Moving time", ["type": "duration", "unit": "s", "scale": 0]), whr]
    static let hrPrivate = [wcols[0], wcols[1], setting("visibility", "private", whr)]
    static func workout(_ routes: String?, _ rkey: String, _ cols: [JSONValue] = wcols, uri: String? = nil,
                        space: String? = nil) -> TrackerRef {
        var value: JSONObject = [
            "name": "Running", "inputMethod": "form", "entryMode": "workout", "sport": "run", "visibility": "public",
            "fields": .array(cols),
        ]
        if let routes { value["routes"] = ["visibility": .string(routes)] }
        return record("dataset", rkey, value, uri: uri, space: space)
    }
    static let pubRun = workout("public", "3kwpub")
    static let privRun = workout("private", "3kwrun")
    static let offRun = workout(nil, "3kwoff")
    static let unknownRun = workout("friends", "3kwunk")
    static let privHrRun = workout("private", "3kwhr", hrPrivate)
    static let pubHrRun = workout("public", "3kwph", hrPrivate)
    static let spaceRun = workout("public", "3kswrun", uri: "\(group)/did:plc:me/to.atpota.tracker.dataset/3kswrun",
                                  space: group)
    static let routedRide = with(ride) { $0["routes"] = ["visibility": "public"] }
    static func publicRunFields(_ n: Int) -> [JSONValue] { [kv("distance", .int(8_541_000 + n)), kv("moving", .int(2700 + n))] }
    static func runFields(_ n: Int, hr: Int? = nil) -> [JSONValue] { publicRunFields(n) + [kv("hr", .int(hr ?? 150 + n))] }
    static func bareEntry(_ rkey: String) -> EntryRef {
        EntryRef(uri: "", rkey: rkey, collection: "to.atpota.tracker.entry", value: [:])
    }
    static func routePart(_ t: TrackerRef, _ rkey: String, _ fields: [JSONValue], _ route: JSONValue) -> RepoRecord {
        partRow(rkey, FieldPrivacy.partFor(entry: bareEntry(rkey), partFields: fields, did: me, trackerURI: t.uri,
                                           now: written, route: .put(route)) ?? [:])
    }
    static let j1 = FieldPrivacy.joinPart(entryRow(privRun, "3kr1", runFields(1)), routePart(privRun, "3kr1", [], priv),
                                          tracker: privRun)
    static let jh = FieldPrivacy.joinPart(entryRow(privHrRun, "3kh1", publicRunFields(1)),
                                          routePart(privHrRun, "3kh1", [kv("hr", 151)], priv), tracker: privHrRun)
    static let e2 = entryRow(pubRun, "3kp1", publicRunFields(1), ["route": pub])
}

@Suite struct FieldPrivacyTests {
    typealias F = PrivacyFixtures
    typealias P = FieldPrivacy

    private func kv(_ key: String, _ value: JSONValue) -> JSONValue { F.kv(key, value) }
    private func kt(_ key: String, _ text: String) -> JSONValue { F.kt(key, text) }
    private func keys(_ fields: [JSONValue]?) -> [String] { (fields ?? []).map { $0.objectValue?["key"]?.stringValue ?? "?" } }
    private func keys(_ fields: [FieldDef]) -> [String] { fields.map { $0.key ?? "?" } }
    private func fields(_ row: EntryRef?) -> [JSONValue]? { row?.value["fields"]?.arrayValue }
    private func fields(_ o: JSONObject?) -> [JSONValue]? { o?["fields"]?.arrayValue }
    private func column(_ v: JSONValue) -> FieldDef { FieldDef(raw: v.objectValue ?? [:]) }

    // MARK: 5.1.1 Vocabulary

    @Test func vocabulary() {
        #expect(P.visibilities == [.public, .unlisted, .private])
        #expect(P.visibilities.map { P.visibilityWords[$0] } == ["Public", "Off your profile", "A private space"])
        #expect(P.visibilities.map { P.visibilityReading[$0] } == ["public", "off your profile", "private"])
        #expect(P.privacyNotes == [.private: "Its name and goal stay in the public record.",
                                   .unlisted: "Its values are still in the public record."])
        #expect(P.lockWords == [.unavailable: "Kept in your private space, which isn’t available here.",
                                .loading: "Kept in your private space, which hasn’t loaded yet."])
        #expect(P.routeHoldWords == [
            .unavailable: "Routes are kept in your private space, which isn’t available here, so no route is saved.",
            .loading: "Routes are kept in your private space, which hasn’t loaded yet.",
        ])
        #expect(P.partCollection == "to.atpota.tracker.entryPart")
        let said = Array(P.visibilityWords.values) + P.visibilityReading.values + P.privacyNotes.values
            + P.lockWords.values + P.routeHoldWords.values
        for words in said {
            #expect(!words.contains("\u{2014}") && !words.lowercased().contains("encrypt"))
        }
    }

    @Test(.enabled(if: LexiconSet.insideRepo())) func lexicons() throws {
        let lexicons = try #require(try LexiconSet.load())
        func field(_ short: String) -> JSONValue? { dig(lexicons.doc(short), "defs", "field", "properties") }
        let visibility = dig(field("dataset"), "visibility")
        #expect(dig(visibility, "knownValues") == .array(P.visibilities.map { .string($0.rawValue) }))
        #expect(visibility != nil && dig(visibility, "default") == nil)
        let part = lexicons.doc("entryPart")
        #expect(dig(part, "defs", "main", "key") == dig(lexicons.doc("entry"), "defs", "main", "key"))
        #expect(dig(part, "defs", "main", "record", "properties", "fields", "items", "ref")
            == "to.atpota.tracker.entry#fieldValue")
        func collections(_ short: String) -> [JSONValue]? {
            dig(lexicons.doc(short), "defs", "main", "collections")?.arrayValue
        }
        #expect(try #require(collections("personal")).contains(.string(P.partCollection)))
        #expect(!(try #require(collections("group")).contains(.string(P.partCollection))))
        for short in ["challenge", "game"] {
            #expect(field(short) != nil && dig(field(short), "visibility") == nil, "\(short)")
        }
    }

    // MARK: 5.1.2 A tracker and a column

    @Test func trackerVisibility() {
        #expect([F.ride, F.unlistedRide, F.bareRide, F.spaceRide].map { P.trackerVisibility($0) }
            == [.public, .unlisted, .unlisted, .private])
        #expect(P.trackerVisibility(F.record("dataset", "", ["visibility": "space"], uri: "")) == .private)
        #expect(P.trackerVisibility(F.record("dataset", "", ["visibility": "public"], uri: "", space: F.personal)) == .private)
        #expect(P.trackerVisibility(nil) == .unlisted)
        #expect([[:], ["visibility": "public"], ["visibility": "unlisted"], ["visibility": "private"],
                 ["visibility": "secret"]].map { P.ownFieldVisibility(FieldDef(raw: $0)) }
            == [.public, .public, .unlisted, .private, .public])
        #expect(P.ownFieldVisibility(nil) == .public)
    }

    @Test func fieldVisibility() {
        let ks: [ColumnRef] = ["distance", "moving", "hr", "kcal", "note"]
        #expect(ks.map { P.fieldVisibility(F.ride, $0) } == [.public, .public, .private, .unlisted, .public])
        for t in [F.unlistedRide, F.bareRide] {
            #expect(ks.map { P.fieldVisibility(t, $0) } == [.unlisted, .unlisted, .private, .unlisted, .unlisted])
        }
        #expect(ks.map { P.fieldVisibility(F.spaceRide, $0) } == Array(repeating: .private, count: 5))
        #expect(P.fieldVisibility(F.ride, "gone") == .public)
        #expect(P.fieldVisibility(F.unlistedRide, "gone") == .unlisted)
        #expect(P.fieldVisibility(F.ride, .column(FieldDef(raw: ["key": "draft", "visibility": "unlisted"]))) == .unlisted)
        #expect(P.fieldVisibility(F.ride, "") == .public)
        #expect(P.fieldVisibility(F.run, "x") == .public)
        // 05's holder: no substrate, one column.
        func holder(_ visibility: String, _ column: JSONValue, space: String? = nil) -> FieldVisibility {
            P.fieldVisibility(F.record("", "", ["visibility": .string(visibility), "fields": [column]], uri: "", space: space), "a")
        }
        #expect(holder("public", ["key": "a", "visibility": "private"]) == .private)
        #expect(holder("unlisted", ["key": "a"]) == .unlisted)
        #expect(holder("public", ["key": "a"], space: "x") == .private)
    }

    @Test func privateColumns() {
        func read(_ t: TrackerRef) -> [String] {
            ["\(P.hasFieldVisibility(t))", P.privateFieldKeys(t).joined(separator: ","), "\(P.hasPrivateColumns(t))"]
        }
        #expect(read(F.ride) == ["true", "hr", "true"])
        for t in [F.strength, F.spaceRide, F.run] { #expect(read(t) == ["false", "", "false"]) }
        let one: JSONObject = ["visibility": "public", "fields": [["key": "a", "visibility": "private"]]]
        #expect(read(F.record("game", "g", one)) == ["false", "", "false"])
        #expect(read(F.record("", "", one, uri: "")) == ["true", "a", "true"])
    }

    // MARK: 5.1.3 The column control

    @Test func columnControl() {
        func ids(_ choices: [VisibilityChoice]) -> [String] { choices.map { $0.id.rawValue + ($0.unavailable ? "!" : "") } }
        #expect(P.visibilityChoices(F.ride, spacesWork: true) == [
            VisibilityChoice(id: .public, word: "Public"), VisibilityChoice(id: .unlisted, word: "Off your profile"),
            VisibilityChoice(id: .private, word: "A private space"),
        ])
        #expect(ids(P.visibilityChoices(F.ride, spacesWork: false)) == ["public", "unlisted"])
        #expect(ids(P.visibilityChoices(F.ride)) == ["public", "unlisted"])
        #expect(ids(P.visibilityChoices(F.unlistedRide, spacesWork: true)) == ["unlisted", "private"])
        // Off your profile is the tracker's own word here, so with no private
        // choice there is nothing to choose.
        #expect(ids(P.visibilityChoices(F.unlistedRide, spacesWork: false)) == [])
        for t in [F.spaceRide, F.record("dataset", "", ["visibility": "space"], uri: ""),
                  F.record("", "", ["visibility": "public"], uri: "", space: "x")] {
            #expect(P.visibilityChoices(t, spacesWork: true).isEmpty)
        }
        #expect(ids(P.visibilityChoices(F.ride, spacesWork: false, field: .column(column(F.hr))))
            == ["public", "unlisted", "private!"])
        #expect(ids(P.visibilityChoices(F.unlistedRide, spacesWork: false, field: "hr")) == ["unlisted", "private!"])
    }

    // MARK: 5.1.4 Who reads a column

    @Test func whoReads() {
        #expect([P.fieldShownToOthers(F.ride, "kcal"), P.fieldShownToOthers(F.ride, "hr"),
                 P.fieldShownToOthers(F.spaceRide, "hr"), P.fieldShownToOthers(F.ride, "gone")]
            == [true, false, true, true])
        #expect([P.fieldOnBroadcast(F.ride, "distance"), P.fieldOnBroadcast(F.ride, "kcal"),
                 P.fieldOnBroadcast(F.ride, "hr"), P.fieldOnBroadcast(F.spaceRide, "distance"),
                 P.fieldOnBroadcast(F.unlistedRide, "distance")] == [true, false, false, false, true])
    }

    // MARK: 5.1.5 Splitting a new row

    @Test func splitting() {
        let all = F.rideFields(1)
        let split = RowSplit(entryFields: [kv("distance", 20000), kv("moving", 60), kv("kcal", 500), kt("note", "Ride 1")],
                             partFields: [kv("hr", 141)])
        #expect(P.splitRow(F.ride, all) == split)
        #expect(P.splitRow(F.unlistedRide, all) == split)
        #expect(P.splitRow(F.strength, all) == RowSplit(entryFields: all, partFields: []))
        #expect(P.splitRow(F.spaceRide, all) == RowSplit(entryFields: all, partFields: []))
        #expect(P.splitRow(F.ride, nil) == RowSplit(entryFields: [], partFields: []))
        let gone = F.ride(cols: [F.distance, F.moving, F.kcal, F.note])
        #expect(P.splitRow(gone, [kv("hr", 150), kv("distance", 1)], partKeys: ["hr"])
            == RowSplit(entryFields: [kv("distance", 1)], partFields: [kv("hr", 150)]))
        #expect(P.splitRow(gone, [kv("hr", 150)]) == RowSplit(entryFields: [kv("hr", 150)], partFields: []))
        #expect(P.splitRow(F.ride, [kt("note", "n"), kv("hr", 1), kv("distance", 2), kv("hr", 3)])
            == RowSplit(entryFields: [kt("note", "n"), kv("distance", 2)], partFields: [kv("hr", 1), kv("hr", 3)]))
        #expect(P.splitRow(F.spaceRide, [kv("hr", 1)], partKeys: ["hr"])
            == RowSplit(entryFields: [kv("hr", 1)], partFields: []))
        #expect(P.splitRow(F.ride, [.null, kv("hr", 1)]) == RowSplit(entryFields: [.null], partFields: [kv("hr", 1)]))
    }

    // MARK: 5.1.6 The part record and its URI

    @Test func partRecord() throws {
        let row = F.entryRow(F.ride, "3kaaa", [])
        let first = try #require(P.partFor(entry: row, partFields: [kv("hr", 141)], now: F.now))
        #expect(first == [
            "$type": "to.atpota.tracker.entryPart", "entry": "at://did:plc:me/to.atpota.tracker.entry/3kaaa",
            "tracker": "at://did:plc:me/to.atpota.tracker.dataset/3kride", "fields": [kv("hr", 141)],
            "createdAt": "2026-11-03T09:30:00.000Z",
        ])
        var bare = F.bareEntry("3kbbb")
        bare.value = ["tracker": .string(F.ride.uri)]
        let made = P.partFor(entry: bare, partFields: [kv("hr", 1)], did: F.me, now: F.now)
        #expect(made?["entry"] == "at://did:plc:me/to.atpota.tracker.entry/3kbbb")
        #expect(fields(made) == [kv("hr", 1)] && made?["createdAt"] == "2026-11-03T09:30:00.000Z")
        #expect(P.partFor(entry: bare, partFields: [kv("hr", 1)], now: F.now) == nil)
        #expect(P.partFor(entry: row, partFields: [], now: F.now) == nil)
        #expect(P.partFor(entry: row, partFields: [["value": 3]], now: F.now) == nil)
        #expect(P.partFor(entry: row, partFields: [kv("hr", 1)], trackerURI: F.spaceRide.uri, now: F.now) == nil)
        var spaced = row
        spaced.uri = "\(F.group)/did:plc:me/to.atpota.tracker.entry/3kaaa"
        #expect(P.partFor(entry: spaced, partFields: [kv("hr", 1)], now: F.now) == nil)
        let edited = P.partFor(entry: row, partFields: [kv("hr", 150)], now: F.later, prior: first)
        #expect(edited?["createdAt"] == "2026-11-03T09:30:00.000Z" && edited?["updatedAt"] == "2026-11-04T18:00:00.000Z")
        #expect(fields(edited) == [kv("hr", 150)])
        let unkeyed = EntryRef(uri: "at://did:plc:me/to.atpota.tracker.entry/3kccc", rkey: "",
                               collection: "to.atpota.tracker.entry", value: [:])
        #expect(P.partFor(entry: unkeyed, partFields: [kv("hr", 1)], trackerURI: F.ride.uri, now: F.now)?["entry"]
            == "at://did:plc:me/to.atpota.tracker.entry/3kccc")
        #expect(fields(P.partFor(entry: row, partFields: [kv("hr", 1), .null, "x", kv("  ", 2), kv("kcal", 3)], now: F.now))
            == [kv("hr", 1), kv("kcal", 3)])
    }

    @Test func partURI() {
        let whole = "at://did:plc:me/space/to.atpota.tracker.personal/self/did:plc:me/to.atpota.tracker.entryPart/3kaaa"
        #expect(P.partRecordURI(personal: F.personal, did: F.me, rkey: "3kaaa") == whole)
        #expect(P.partRecordURI(personal: F.group, did: F.me, rkey: "3kaaa") == nil)
        let theirs = "at://did:plc:them/space/to.atpota.tracker.personal/self"
        #expect(P.partRecordURI(personal: theirs, did: F.me, rkey: "3kaaa") == nil)
        #expect(P.partRecordURI(personal: F.personal, did: F.me, rkey: "") == nil)
        #expect(P.partRecordURI(personal: F.personal + "/did:plc:me/to.atpota.tracker.entry/x", did: F.me, rkey: "3kaaa") == whole)
        let asked: [(String?, String?)] = [
            (F.personal, F.me), (F.personal, nil), (whole, F.me), (F.group, nil),
            ("at://did:plc:me/to.atpota.tracker.entry/x", nil), (F.personal, F.them),
            ("at://did:plc:me/space/to.atpota.tracker.personal/other", F.me), (nil, nil),
        ]
        #expect(asked.map { P.isPersonalSpaceURI($0.0, did: $0.1) } == [true, true, true, false, false, false, false, false])
    }

    // MARK: 5.1.7 Joining

    @Test func joining() throws {
        let w3 = F.written(F.ride, "3kaaa", F.rideFields(3))
        let part = try #require(w3.part)
        let stored = [kv("distance", 60000), kv("moving", 180), kv("kcal", 1500), kt("note", "Ride 3")]
        #expect(fields(w3.entry) == stored && fields(part.value) == [kv("hr", 143)])
        let joined = try #require(P.joinPart(w3.entry, part, tracker: F.ride))
        #expect(fields(joined) == [kv("distance", 60000), kv("moving", 180), kv("hr", 143), kv("kcal", 1500), kt("note", "Ride 3")])
        #expect(joined.part == JoinedPart(uri: part.uri, rkey: "3kaaa", cid: "pcid-3kaaa", space: F.personal,
                                          value: part.value, entryFields: stored))
        #expect(joined.uri == w3.entry.uri && joined.cid == w3.entry.cid)
        #expect(P.publicValue(of: joined) == w3.entry.value)
        #expect(P.unjoinRow(joined) == UnjoinedRow(entry: w3.entry.value, part: part.value))
        #expect(P.publicRow(joined) == w3.entry)
        #expect(P.partKeys(of: joined) == ["hr"] && P.partKeys(of: w3.entry) == [])
        #expect(keys(fields(P.joinPart(w3.entry, part))) == ["distance", "moving", "kcal", "note", "hr"])

        let kept = P.joinPart(F.entryRow(F.ride, "3kbbb", [kv("distance", 1), kv("hr", 120)]),
                              F.partRow(F.ride, "3kbbb", [kv("hr", 150)]))
        #expect(fields(kept) == [kv("distance", 1), kv("hr", 150)])
        #expect(fields(P.publicValue(of: kept)) == [kv("distance", 1), kv("hr", 120)])

        let none = P.joinPart(F.entryRow(F.ride, "3kccc", nil), F.partRow(F.ride, "3kccc", [kv("hr", 99)]))
        #expect(fields(none) == [kv("hr", 99)] && none?.part != nil && none?.part?.entryFields == nil)
        #expect(P.publicValue(of: none).map { $0["fields"] == nil } == true)

        let odd = F.entryRow(F.ride, "3kodd", [.null, kv("distance", 1)])
        let oddPart = F.partRow(F.ride, "3kodd", [kv("hr", 9)])
        #expect(fields(P.joinPart(odd, oddPart, tracker: F.ride)) == [kv("distance", 1), kv("hr", 9), .null])
        #expect(fields(P.joinPart(odd, oddPart)) == [.null, kv("distance", 1), kv("hr", 9)])

        var broken = part
        broken.value["fields"] = "nope"
        #expect(P.joinPart(w3.entry, broken) == w3.entry)
        #expect(P.unjoinRow(w3.entry) == UnjoinedRow(entry: w3.entry.value, part: nil))
        #expect(P.unjoinRow(nil) == UnjoinedRow(entry: nil, part: nil))
        #expect(P.joinPart(joined, part, tracker: F.ride) == joined)
        let strange = F.partRow(F.ride, "3kaaa", [["key": "hr"], ["key": 5], .null, ["key": ""]])
        #expect(P.partKeys(of: P.joinPart(w3.entry, strange)) == ["hr", ""])
    }

    // MARK: 5.1.8 The owner's join and well-formed parts

    @Test func ownersJoin() throws {
        let a = F.a, b = F.written(F.ride, "3kbbb", F.rideFields(2))
        let s = F.written(F.strength, "3ksss", [kt("exercise", "Squat"), kv("reps", 5)])
        let aPart = try #require(a.part), bPart = try #require(b.part)
        let ebt = [F.ride.uri: [a.entry, b.entry], F.strength.uri: [s.entry]]
        let joined = P.joinEntryParts(ebt, parts: [aPart, bPart], did: F.me, trackers: [F.ride, F.strength])
        #expect(joined[F.ride.uri]?.map { fields($0) } == [
            [kv("distance", 20000), kv("moving", 60), kv("hr", 141), kv("kcal", 500), kt("note", "Ride 1")],
            [kv("distance", 40000), kv("moving", 120), kv("hr", 142), kv("kcal", 1000), kt("note", "Ride 2")],
        ])
        #expect(joined[F.strength.uri] == ebt[F.strength.uri])
        #expect(P.joinEntryParts(ebt, parts: [], did: F.me) == ebt)
        #expect(P.joinEntryParts(joined, parts: [bPart], did: F.me, trackers: [F.ride])[F.ride.uri]?.first == a.entry)
        #expect(keys(fields(P.joinEntryParts([F.ride.uri: [a.entry]], parts: [aPart], did: F.me)[F.ride.uri]?.first))
            == ["distance", "moving", "kcal", "note", "hr"])
        let twice = P.joinEntryParts([F.ride.uri: [a.entry]], parts: [F.partRow(F.ride, "3kaaa", [kv("hr", 1)]),
                                                                      F.partRow(F.ride, "3kaaa", [kv("hr", 2)])], did: F.me)
        #expect(fields(twice[F.ride.uri]?.first)?.last == kv("hr", 2))
        let spaced = [F.spaceRide.uri: [F.entryRow(F.spaceRide, "3kaaa", [kv("distance", 1)])]]
        #expect(P.joinEntryParts(spaced, parts: [F.partRow(F.spaceRide, "3kaaa", [kv("hr", 1)])], did: F.me) == spaced)
        var held = F.ride
        held.space = F.group
        #expect(P.joinEntryParts([F.ride.uri: [a.entry]], parts: [aPart], did: F.me, trackers: [held])
            == [F.ride.uri: [a.entry]])
    }

    @Test func wellFormedParts() throws {
        let part = try #require(F.a.part)
        func read(_ p: RepoRecord) -> [Bool] { [P.isPartRow(p, did: F.me), P.isPartRow(p)] }
        func changed(_ change: (inout RepoRecord) -> Void) -> RepoRecord {
            var p = part
            change(&p)
            return p
        }
        #expect(read(F.partRow(F.ride, "3kzzz", [kv("hr", 1)])) == [true, true])
        #expect(read(F.partRow(F.strength, "3kaaa", [kv("hr", 1)])) == [true, true])
        #expect(read(changed { $0.value["entry"] = "at://did:plc:me/to.atpota.tracker.entry/3kbbb" }) == [false, false])
        #expect(read(changed { $0.value["entry"] = "at://did:plc:them/to.atpota.tracker.entry/3kaaa" }) == [false, true])
        #expect(read(changed {
            $0.uri = "\(F.group)/did:plc:me/to.atpota.tracker.entryPart/3kaaa"
            $0.space = F.group
        }) == [false, false])
        #expect(read(changed {
            $0.uri = "at://did:plc:me/to.atpota.tracker.entryPart/3kaaa"
            $0.space = nil
        }) == [false, false])
        #expect(read(changed { $0.uri = "\(F.personal)/did:plc:me/to.atpota.tracker.entry/3kaaa" }) == [false, false])
        #expect(read(changed { $0.value["fields"] = "x" }) == [false, false])
        #expect(read(changed { $0.value["tracker"] = .string(F.spaceRide.uri) }) == [false, false])
        #expect(read(part) == [true, true])
        #expect(P.isPartRow(changed { $0.rkey = "" }, did: F.me))
        #expect(P.isPartRow(changed { $0.space = nil }, did: F.me))
    }

    // MARK: 5.1.9 An edit

    @Test func edits() {
        let edited = F.rideFields(1, ["hr": 160, "distance": 21000])
        let edited2 = F.rideFields(1, ["hr": 190, "kcal": 1])
        let old = F.entryRow(F.ride, "3kold", F.rideFields(4))
        let noHr = F.rideFields(1, without: "hr")
        let moved = [kv("distance", 21000), kv("moving", 60), kv("kcal", 500), kt("note", "Ride 1")]
        #expect(P.resplitRow(F.ride, edited, row: F.joined1, writable: true)
            == Resplit(entryFields: moved, partFields: [kv("hr", 160)], part: .put))
        #expect(P.resplitRow(F.ride, F.rideFields(1, ["distance": 21000], without: "hr"), row: F.joined1, writable: true)
            == Resplit(entryFields: moved, partFields: [], part: .delete))
        #expect(P.resplitRow(F.ride, noHr, row: F.a.entry, writable: true)
            == Resplit(entryFields: noHr, partFields: [], part: .noPart))
        #expect(P.resplitRow(F.ride, nil, row: F.joined1, writable: true)
            == Resplit(entryFields: noHr, partFields: [kv("hr", 141)], part: .keep))
        #expect(P.resplitRow(F.ride, nil, row: F.a.entry, writable: true)
            == Resplit(entryFields: noHr, partFields: [], part: .noPart))
        #expect(P.resplitRow(F.ride, nil, row: F.entryRow(F.ride, "3knone", nil), writable: true)
            == Resplit(entryFields: nil, partFields: [], part: .noPart))
        #expect(P.resplitRow(F.madePublic, fields(F.joined1), row: F.joined1, writable: true)
            == Resplit(entryFields: F.rideFields(1), partFields: [], part: .delete))
        #expect(P.resplitRow(F.madePrivate, fields(F.joined1), row: F.joined1, writable: true)
            == Resplit(entryFields: [kv("moving", 60), kv("kcal", 500), kt("note", "Ride 1")],
                       partFields: [kv("distance", 20000), kv("hr", 141)], part: .put))
        let locked = Resplit(entryFields: [kv("distance", 20000), kv("moving", 60), kv("kcal", 1), kt("note", "Ride 1")],
                             partFields: [kv("hr", 141)], part: .keep)
        #expect(P.resplitRow(F.ride, edited2, row: F.joined1, writable: false) == locked)
        #expect(P.resplitRow(F.ride, edited2, row: F.joined1) == locked)
        let still = Resplit(entryFields: F.rideFields(4), partFields: [], part: .noPart)
        #expect(P.resplitRow(F.ride, F.rideFields(4, ["hr": 1]), row: old, writable: false) == still)
        #expect(P.resplitRow(F.ride, F.rideFields(4, without: "hr"), row: old, writable: false) == still)
        #expect(P.resplitRow(F.madePublic, edited2, row: F.joined1, writable: false) == locked)
    }

    // MARK: 5.1.10 What each audience reads

    @Test func audiences() throws {
        let one = F.rideFields(1)
        let shown = [kv("distance", 20000), kv("moving", 60), kt("note", "Ride 1")]
        #expect(P.broadcastFields(F.ride, one) == shown)
        #expect(keys(P.broadcastFields(F.unlistedRide, one)) == ["distance", "moving", "note"])
        #expect(P.broadcastFields(F.spaceRide, one) == [] && P.broadcastFields(F.spaceRide, []) == [])
        #expect(P.broadcastFields(F.ride, [kv("gone", 1)]) == [kv("gone", 1)] && P.broadcastFields(F.ride, nil) == [])
        var value = try #require(P.publicValue(of: F.joined1))
        value["fields"] = .array(shown)
        #expect(P.broadcastValue(F.ride, F.joined1) == value)
        #expect(keys(fields(P.broadcastValue(F.madePublic, F.joined1))) == ["distance", "moving", "note"])
        let old = F.entryRow(F.ride, "3kold", one)
        #expect(keys(fields(P.broadcastValue(F.ride, old))) == ["distance", "moving", "note"])
        #expect(P.broadcastValue(F.ride, nil) == nil)
        let joined = try #require(F.joined1)
        let second = F.entryRow(F.ride, "3kbbb", P.splitRow(F.ride, F.rideFields(2)).entryFields)
        let rows = P.broadcastRows(F.ride, [joined, second])
        #expect(rows.allSatisfy { $0.part == nil })
        #expect(rows.map { fields($0) } == [shown, [kv("distance", 40000), kv("moving", 120), kt("note", "Ride 2")]])
        #expect(keys(P.viewerFields(F.ride, one)) == ["distance", "moving", "kcal", "note"])
        #expect(P.viewerFields(F.ride, one, owner: true) == one && P.viewerFields(F.spaceRide, one) == one)
        let seen = P.viewerRows(F.ride, [joined, old])
        #expect(seen.allSatisfy { $0.part == nil })
        #expect(seen.map { fields($0) } == Array(repeating: F.rideFields(1, without: "hr"), count: 2))
    }

    // MARK: 5.1.11 Totals, metrics and goals

    /// `m(over)`.
    private func m(_ over: JSONObject = [:]) -> MetricDef {
        let base: JSONObject = ["key": "m", "label": "", "basis": "field", "field": "distance", "aggregation": "sum",
                                "period": "week"]
        return MetricDef(raw: base.merging(over) { $1 })
    }
    private var pace: MetricDef { m(["key": "pace", "label": "Pace", "basis": "ratio", "field": "moving", "over": "distance"]) }
    private var ahr: MetricDef { m(["key": "ahr", "label": "Average heart rate", "field": "hr", "aggregation": "mean"]) }
    private var kcalWeek: MetricDef { m(["key": "kcal", "label": "Calories this week", "field": "kcal"]) }
    private var rides: MetricDef { m(["key": "rows", "label": "Rides", "basis": "count", "aggregation": "count"]) }

    @Test func totals() {
        #expect(keys(P.rollupInputs(F.ride, "beats")) == ["hr", "moving"])
        for r: RollupRef in ["gone", .rollup(RollupDef(raw: ["key": "bad", "expr": "hr +"])),
                             .rollup(RollupDef(raw: ["key": "u", "expr": "hr * zzz"]))] {
            #expect(P.rollupInputs(F.ride, r).isEmpty)
        }
        #expect(P.rollupVisibility(F.ride, "beats") == Reading(visibility: .private, inputs: [
            ReadingInput(key: "hr", label: "Heart rate", visibility: .private),
            ReadingInput(key: "moving", label: "Moving time", visibility: .public),
        ]))
        #expect([P.rollupVisibility(F.ride, "pacepart"), P.rollupVisibility(F.ride, "burn"),
                 P.rollupVisibility(F.unlistedRide, "pacepart"), P.rollupVisibility(F.spaceRide, "pacepart")]
            .map(\.visibility) == [.public, .unlisted, .unlisted, .private])
    }

    @Test func metricReadings() {
        let asked: [MetricDef?] = [pace, ahr, m(["basis": "rollup", "field": "beats"]), rides,
                                   m(["basis": "ratio", "field": "moving", "over": "moving"]), nil]
        #expect(asked.map { keys(P.metricInputs(F.ride, $0)) }
            == [["distance", "moving"], ["hr"], ["moving", "hr"], [], ["moving"], []])
        #expect(P.metricVisibility(F.ride, pace) == Reading(visibility: .public, inputs: [
            ReadingInput(key: "distance", label: "Distance", visibility: .public),
            ReadingInput(key: "moving", label: "Moving time", visibility: .public),
        ]))
        let seen: [(TrackerRef, MetricDef)] = [
            (F.ride, ahr), (F.ride, m(["basis": "ratio", "field": "kcal", "over": "distance"])),
            (F.ride, m(["basis": "ratio", "field": "hr", "over": "kcal"])), (F.unlistedRide, rides), (F.unlistedRide, pace),
        ]
        #expect(seen.map { P.metricVisibility($0.0, $0.1).visibility } == [.private, .unlisted, .private, .unlisted, .unlisted])
        #expect(P.metricVisibility(F.ride, rides) == Reading(visibility: .public, inputs: []))
        #expect([P.metricReadsPrivate(F.ride, ahr), P.metricReadsPrivate(F.ride, pace), P.metricReadsPrivate(F.ride, kcalWeek),
                 P.metricReadsPrivate(F.spaceRide, ahr)] == [true, false, false, false])
        #expect([P.metricShownToOthers(F.ride, pace), P.metricShownToOthers(F.ride, kcalWeek),
                 P.metricShownToOthers(F.ride, ahr), P.metricShownToOthers(F.spaceRide, ahr)] == [true, true, false, true])
        #expect([P.metricOnBroadcast(F.ride, pace), P.metricOnBroadcast(F.ride, kcalWeek), P.metricOnBroadcast(F.ride, ahr),
                 P.metricOnBroadcast(F.ride, rides), P.metricOnBroadcast(F.spaceRide, pace)]
            == [true, false, false, true, false])
    }

    private func reach(_ basis: String, _ key: String) -> Goal {
        Goal(raw: ["type": "reach", "basis": .string(basis), "key": .string(key)])
    }

    @Test func goalReadings() {
        let count = Goal(raw: ["type": "streak", "basis": "count"])
        #expect(keys(P.goalInputs(F.ride, goal: reach("field", "hr"))) == ["hr"])
        #expect(keys(P.goalInputs(F.ride, goal: reach("rollup", "beats"))) == ["moving", "hr"])
        #expect(P.goalInputs(F.ride, goal: count).isEmpty)
        let own = F.with(F.ride) { $0["goal"] = .object(self.reach("field", "kcal").raw) }
        #expect(keys(P.goalInputs(own)) == ["kcal"])
        #expect(P.goalVisibility(F.ride, goal: reach("field", "distance")) == Reading(visibility: .public, inputs: [
            ReadingInput(key: "distance", label: "Distance", visibility: .public),
        ]))
        #expect(P.goalReadsPrivate(F.ride, goal: reach("rollup", "beats")))
        #expect(!P.goalReadsPrivate(F.ride, goal: reach("field", "kcal")))
        #expect([P.goalOnBroadcast(F.ride, goal: reach("field", "distance")), P.goalOnBroadcast(F.ride, goal: reach("field", "kcal")),
                 P.goalOnBroadcast(F.ride, goal: count), P.goalOnBroadcast(F.strength), P.goalOnBroadcast(F.ride, goal: nil),
                 P.goalOnBroadcast(F.spaceRide, goal: count)] == [true, false, true, true, true, false])
    }

    // MARK: 5.1.12 The metric editor's reading line

    @Test func readingLine() {
        func says(_ t: TrackerRef?, _ metric: MetricDef?, _ words: String, name: String? = nil,
                  _ at: SourceLocation = #_sourceLocation) {
            #expect(P.metricVisibilityWords(t, metric, name: name) == words, sourceLocation: at)
        }
        says(F.ride, pace, "Pace uses Distance and Moving time, and both are public")
        says(F.ride, ahr, "Average heart rate uses Heart rate, which is private")
        says(F.ride, kcalWeek, "Calories this week uses Calories, which is off your profile")
        says(F.ride, m(["label": "Beats", "basis": "rollup", "field": "beats"]),
             "Beats uses Moving time and Heart rate, and Heart rate is private, so it is too")
        says(F.ride, m(["label": "Mix", "basis": "ratio", "field": "hr", "over": "kcal"]),
             "Mix uses Heart rate and Calories, and Heart rate is private, so it is too")
        says(F.ride, rides, "Rides counts rows, which are public")
        says(F.unlistedRide, pace, "Pace uses Distance and Moving time, and both are off your profile")
        says(F.unlistedRide, rides, "Rides counts rows, which are off your profile")
        let cadence = F.col("note2", "Cadence")
        let three = F.ride(cols: F.cols + [cadence], rollups: [F.total("all3", "All", "distance + moving + note2")])
        says(three, m(["label": "All", "basis": "rollup", "field": "all3"]),
             "All uses Distance, Moving time and Cadence, and all three are public")
        let four = F.ride(cols: F.cols + [cadence, F.col("c4", "Power")],
                          rollups: [F.total("all4", "All", "distance + moving + note2 + c4")])
        says(four, m(["label": "All4", "basis": "rollup", "field": "all4"]),
             "All4 uses Distance, Moving time, Cadence and Power, and all are public")
        let power = F.ride(cols: F.cols + [F.col("c4", "Power", ["visibility": "private"])],
                           rollups: [F.total("m3", "M3", "hr + kcal + c4")])
        says(power, m(["label": "M3", "basis": "rollup", "field": "m3"]),
             "M3 uses Heart rate, Calories and Power, and Heart rate and Power are private, so it is too")
        says(F.ride, pace, "My pace uses Distance and Moving time, and both are public", name: "My pace")
        says(F.ride, m(), "This week’s distance uses Distance, which is public")
        says(F.ride, m(["field": "gone"]), "")
        says(F.spaceRide, pace, "")
        says(F.run, MetricDef(raw: ["key": "v", "basis": "value", "aggregation": "sum", "period": "week"]), "")
        says(F.ride, nil, "")
        says(F.record("", "", F.ride.value, uri: ""), pace, "")
    }

    // MARK: 5.1.13 Challenges and records

    @Test func challenges() {
        #expect(P.challengeCountProblem(F.ride, goal: reach("field", "hr")) == ChallengeCountProblem(key: "hr", label: "Heart rate"))
        #expect(P.challengeCountProblem(F.ride, goal: reach("rollup", "beats")) == ChallengeCountProblem(key: "beats", label: "Beats"))
        #expect(ChallengeCountProblem(key: "hr", label: "Heart rate").code == "private")
        for goal in [reach("field", "distance"), reach("field", "kcal"), reach("rollup", "pacepart"),
                     Goal(raw: ["type": "streak", "basis": "count"]), nil] {
            #expect(P.challengeCountProblem(F.ride, goal: goal) == nil)
        }
        #expect(P.challengeCountProblem(F.spaceRide, goal: reach("field", "hr")) == nil)
        let blank = F.with(F.ride(cols: [F.distance, F.setting("label", "", F.hr)])) {
            $0["rollups"] = [["key": "bb", "expr": "hr * 2"]]
        }
        #expect(P.challengeCountProblem(blank, goal: reach("field", "hr"))?.label == "hr")
        #expect(P.challengeCountProblem(blank, goal: reach("rollup", "bb"))?.label == "bb")
        #expect(!P.canCountForChallenge(F.ride, goal: reach("field", "hr")))
        #expect(P.canCountForChallenge(F.ride, goal: reach("field", "distance")))
        // C-153: a challenge's status carries it; nothing else sets it.
        #expect(GoalStatus().stopped == nil)
        #expect(GoalStatus(stopped: ChallengeCountProblem(key: "hr", label: "Heart rate")).stopped?.key == "hr")
    }

    @Test func cleaning() {
        #expect(P.stripForTemplate(F.cols) == F.cols.map { F.dropping("visibility", $0) })
        #expect(P.stripForTemplate(nil) == nil)
        #expect(P.stripForTemplate([["key": "a", "visibility": .null], ["key": "b"]]) == [["key": "a"], ["key": "b"]])
        let record: JSONObject = ["name": "Ride", "fields": .array(F.cols + [
            ["key": "x", "visibility": "public"], ["key": "y", "visibility": "secret"],
        ])]
        func visibilities(_ o: JSONObject?) -> [String] {
            (fields(o) ?? []).map { $0.objectValue?["visibility"]?.stringValue ?? "–" }
        }
        #expect(visibilities(P.cleanFieldPrivacy(substrate: .dataset, record: record))
            == ["–", "–", "private", "unlisted", "–", "–", "–"])
        #expect(visibilities(P.cleanFieldPrivacy(substrate: .dataset, record: record, inSpace: true))
            == Array(repeating: "–", count: 7))
        #expect(P.cleanFieldPrivacy(substrate: .game, record: [
            "roundFields": [["key": "pts", "label": "Points", "visibility": "private"]],
        ]) == ["roundFields": [["key": "pts", "label": "Points"]]])
        #expect(P.cleanFieldPrivacy(substrate: .number, record: ["fields": [["key": "a", "visibility": "unlisted"]]])
            == ["fields": [["key": "a"]]])
        #expect(P.cleanFieldPrivacy(substrate: .dataset, record: nil) == nil)
        #expect(P.cleanFieldPrivacy(substrate: .dataset, record: ["fields": [["key": "a", "visibility": .null]]])
            == ["fields": [["key": "a"]]])
    }

    // MARK: 5.1.14 Locks and holds

    @Test func locks() {
        let u = "Kept in your private space, which isn’t available here."
        let l = "Kept in your private space, which hasn’t loaded yet."
        let hrU = InputLocks([InputLock(key: "hr", words: u)])
        let hrL = InputLocks([InputLock(key: "hr", words: l)])
        #expect(P.privateInputLocks(F.ride, writable: false) == hrU && P.privateInputLocks(F.ride) == hrU)
        #expect(P.privateInputLocks(F.ride, writable: true) == .empty)
        #expect(P.privateInputLocks(F.ride, writable: true, loaded: false) == .empty)
        #expect(P.privateInputLocks(F.ride, writable: true, loaded: false, row: F.a.entry) == hrL)
        #expect(P.privateInputLocks(F.ride, writable: true, loaded: true, row: F.joined1) == .empty)
        #expect(P.privateInputLocks(F.madePublic, writable: false, row: F.joined1) == hrU)
        #expect(P.privateInputLocks(F.madePublic, writable: true, loaded: false, row: F.joined1) == hrL)
        #expect(P.privateInputLocks(F.strength, writable: false) == .empty)
        #expect(P.privateInputLocks(F.spaceRide, writable: false) == .empty)
        let joined = P.joinPart(F.entryRow(F.ride, "3kzz", []), F.partRow(F.ride, "3kzz", [kv("zz", 1), kv("hr", 2)]))
        #expect(P.privateInputLocks(F.madePrivate, writable: false, row: joined)
            == InputLocks(["distance", "hr", "zz"].map { InputLock(key: $0, words: u) }))
    }

    @Test func holds() throws {
        let entry = F.a.entry, joined = try #require(F.joined1)
        let read = PartsState(read: true), out = PartsState(reachable: false)
        #expect(P.privatePartsHold(F.ride, entries: [entry]) == .loading)
        #expect(P.privatePartsHold(F.ride, entries: nil) == .loading)
        #expect(P.privatePartsHold(F.ride, entries: [entry], state: read) == nil)
        #expect(P.privatePartsHold(F.ride, entries: [entry, joined]) == nil)
        #expect(P.privatePartsHold(F.ride, entries: [entry], state: out) == .unavailable)
        #expect(P.privatePartsHold(F.ride, entries: [entry], state: PartsState(read: true, reachable: false)) == nil)
        for t in [F.strength, F.spaceRide, nil] { #expect(P.privatePartsHold(t, entries: [], state: out) == nil) }
    }

    // MARK: 5.1.15 Routes

    @Test func routeSettings() {
        func read(_ t: TrackerRef?) -> [String] {
            [P.routeVisibility(t)?.rawValue ?? "nil", "\(P.hasPrivateRoutes(t))", "\(P.writesParts(t))"]
        }
        #expect(read(F.pubRun) == ["public", "false", "false"])
        #expect(read(F.privRun) == ["private", "true", "true"] && read(F.privHrRun) == ["private", "true", "true"])
        #expect(read(F.pubHrRun) == ["public", "false", "true"])
        for t in [F.offRun, F.unknownRun, F.spaceRun, F.run, nil] { #expect(read(t) == ["nil", "false", "false"]) }
        #expect(read(F.routedRide) == ["nil", "false", "true"] && read(F.ride) == ["nil", "false", "true"])
        #expect(P.routeVisibility(F.with(F.pubRun) { $0["visibility"] = "space" }) == nil)
    }

    @Test func routeSplits() {
        let all = F.runFields(1), pub = RouteValue(json: F.pub), priv = RouteValue(json: F.priv)
        func dropped(_ t: TrackerRef, _ route: JSONValue, _ why: RouteDropped, partWritable: Bool = true,
                     _ at: SourceLocation = #_sourceLocation) {
            #expect(P.splitRow(t, all, route: route, partWritable: partWritable)
                == RowSplit(entryFields: all, partFields: [], routeDropped: why), sourceLocation: at)
        }
        #expect(P.splitRow(F.pubRun, all, route: F.pub) == RowSplit(entryFields: all, partFields: [], entryRoute: pub))
        dropped(F.pubRun, F.priv, .untrimmed)
        #expect(P.splitRow(F.privRun, all, route: F.priv) == RowSplit(entryFields: all, partFields: [], partRoute: priv))
        #expect(P.splitRow(F.privRun, all, route: F.pub) == RowSplit(entryFields: all, partFields: [], partRoute: pub))
        dropped(F.privRun, F.priv, .unavailable, partWritable: false)
        dropped(F.offRun, F.pub, .off)
        dropped(F.unknownRun, F.pub, .off)
        #expect(P.splitRow(F.run, [], route: F.pub).routeDropped == .off)
        dropped(F.spaceRun, F.pub, .space)
        let split = RowSplit(entryFields: F.publicRunFields(1), partFields: [kv("hr", 151)])
        #expect(P.splitRow(F.privHrRun, all, route: F.priv)
            == RowSplit(entryFields: split.entryFields, partFields: split.partFields, partRoute: priv))
        #expect(P.splitRow(F.pubHrRun, all, route: F.pub)
            == RowSplit(entryFields: split.entryFields, partFields: split.partFields, entryRoute: pub))
        dropped(F.pubRun, F.setting("points", [[1, 2]], F.pub), .invalid)
        dropped(F.pubRun, ["polyline": "x", "trimmed": 500], .invalid)
        dropped(F.pubRun, "abc", .invalid)
        dropped(F.pubRun, F.setting("start", 1, F.pub), .invalid)
        #expect(P.splitRow(F.pubRun, [], route: .null) == RowSplit(entryFields: [], partFields: []))
    }

    @Test func routeParts() throws {
        func part(_ t: TrackerRef, _ fields: [JSONValue], _ route: PartRouteChoice = .keepPrior, prior: JSONObject? = nil,
                  now: Date = F.now) -> JSONObject? {
            P.partFor(entry: F.bareEntry("3kr1"), partFields: fields, did: F.me, trackerURI: t.uri, now: now, prior: prior,
                      route: route)
        }
        #expect(part(F.privRun, [], .put(F.priv)) == [
            "$type": "to.atpota.tracker.entryPart", "entry": "at://did:plc:me/to.atpota.tracker.entry/3kr1",
            "tracker": .string(F.privRun.uri), "fields": [], "route": ["polyline": .string(F.line2)],
            "createdAt": "2026-11-03T09:30:00.000Z",
        ])
        let made = part(F.privHrRun, [kv("hr", 151)], .put(F.priv))
        #expect(fields(made) == [kv("hr", 151)] && made?["route"] == F.priv)
        let prior = try #require(part(F.privHrRun, [kv("hr", 151)], .put(F.priv), now: F.written))
        let kept = part(F.privHrRun, [kv("hr", 160)], prior: prior, now: F.later)
        #expect(fields(kept) == [kv("hr", 160)] && kept?["route"] == F.priv)
        #expect(kept?["createdAt"] == "2026-11-02T18:00:00.000Z" && kept?["updatedAt"] == "2026-11-04T18:00:00.000Z")
        let gone = try #require(part(F.privHrRun, [kv("hr", 160)], .drop, prior: prior, now: F.later))
        #expect(gone["route"] == nil && gone["fields"] == [kv("hr", 160)])
        let alone = part(F.privHrRun, [], prior: prior, now: F.later)
        #expect(alone?["fields"] == [] && alone?["route"] == F.priv)
        #expect(part(F.privRun, []) == nil && part(F.privRun, [], .put(["polyline": "x"])) == nil)
    }

    @Test func routeJoins() throws {
        let j1 = try #require(F.j1), pub = RouteValue(json: F.pub), priv = RouteValue(json: F.priv)
        #expect(j1.value["route"] == nil && fields(j1) == F.runFields(1))
        #expect(j1.part?.entryFields?.count == 3 && j1.part?.value["route"] == F.priv)
        #expect(P.routeOf(j1) == priv && P.routeIsPrivate(j1))
        #expect(P.routeOf(F.e2) == pub && !P.routeIsPrivate(F.e2))
        let both = P.joinPart(F.e2, F.routePart(F.pubRun, "3kp1", [], F.priv))
        #expect(P.routeOf(both) == priv)
        #expect(P.routeOf(nil) == nil)
        #expect(P.routeOf(F.entryRow(F.pubRun, "3kx", [], ["route": ["polyline": "x"]])) == nil)
    }

    @Test func routeEdits() {
        let entry = F.publicRunFields(1)
        #expect(P.resplitRow(F.privHrRun, F.runFields(1, hr: 160), row: F.jh, writable: true)
            == Resplit(entryFields: entry, partFields: [kv("hr", 160)], part: .put))
        #expect(P.resplitRow(F.privHrRun, entry, row: F.jh, writable: true)
            == Resplit(entryFields: entry, partFields: [], part: .put))
        for writable in [true, false] {
            #expect(P.resplitRow(F.privRun, F.runFields(2), row: F.j1, writable: writable)
                == Resplit(entryFields: F.runFields(2), partFields: [], part: .keep))
        }
        #expect(P.resplitRow(F.workout("private", "3kwhr"), F.runFields(1), row: F.jh, writable: true)
            == Resplit(entryFields: F.runFields(1), partFields: [], part: .put))
    }

    @Test func routeAudiences() throws {
        let j1 = try #require(F.j1), jh = try #require(F.jh), pub = RouteValue(json: F.pub)
        func entry(_ t: TrackerRef, _ route: JSONValue) -> EntryRef { F.entryRow(t, "3kz", F.publicRunFields(1), ["route": route]) }
        #expect(P.broadcastRoute(F.pubRun, F.e2) == pub)
        #expect(P.broadcastRoute(F.privRun, entry(F.privRun, F.pub)) == nil)
        #expect(P.broadcastRoute(F.offRun, entry(F.offRun, F.pub)) == nil)
        #expect(P.broadcastRoute(F.pubRun, entry(F.pubRun, F.priv)) == nil)
        #expect(P.broadcastRoute(F.privRun, j1) == nil)
        #expect(P.broadcastRoute(F.spaceRun, entry(F.spaceRun, F.pub)) == nil)
        #expect(P.viewerRoute(F.privRun, j1, owner: true) == RouteValue(json: F.priv))
        #expect(P.viewerRoute(F.privRun, j1, owner: false) == nil)
        #expect(try #require(P.broadcastValue(F.privRun, entry(F.privRun, F.pub)))["route"] == nil)
        #expect(P.broadcastValue(F.pubRun, F.e2)?["route"] == F.pub)
        #expect(P.broadcastRows(F.offRun, [entry(F.offRun, F.pub)]).map { $0.value["route"] } == [nil])
        #expect(P.broadcastRows(F.pubRun, [F.e2]) == [F.e2])
        let seen = P.viewerRows(F.privHrRun, [jh])
        #expect(seen.count == 1 && seen[0].part == nil && seen[0].value["route"] == nil)
        #expect(keys(fields(seen[0])) == ["distance", "moving"])
    }

    @Test func refusals() {
        func refuses(_ t: TrackerRef?, _ route: JSONValue, prior: JSONValue? = nil) -> Bool {
            P.refusesEntryRoute(t, record: ["route": route], prior: prior)
        }
        #expect(!refuses(F.pubRun, F.pub) && refuses(F.pubRun, F.priv) && refuses(F.privRun, F.pub))
        #expect(!refuses(F.privRun, F.pub, prior: F.pub))
        // C-172: the JS compares by `JSON.stringify`, so by key order.
        #expect(!refuses(F.privRun, F.pub, prior: ["trimmed": 500, "polyline": .string(F.line)]))
        for t in [F.offRun, F.spaceRun, F.ride, nil] { #expect(refuses(t, F.pub)) }
        #expect(!P.refusesEntryRoute(F.privRun, record: ["fields": []]) && !P.refusesEntryRoute(F.privRun, record: nil))
        #expect(refuses(F.pubRun, .null))
    }

    @Test func routeHolds() throws {
        let entry = F.entryRow(F.privRun, "3kr1", F.runFields(1)), j1 = try #require(F.j1)
        let out = PartsState(reachable: false)
        #expect(P.routeHold(F.privRun, entries: [entry]) == .loading)
        #expect(P.routeHold(F.privRun, entries: [entry], state: PartsState(read: true)) == nil)
        #expect(P.routeHold(F.privRun, entries: [entry], state: out) == .unavailable)
        #expect(P.routeHold(F.privRun, entries: [j1]) == nil)
        for t in [F.pubRun, F.offRun, F.spaceRun] { #expect(P.routeHold(t, entries: [], state: out) == nil) }
        #expect(P.privatePartsHold(F.privRun, entries: [entry], state: out) == nil)
        #expect(P.privatePartsHold(F.privHrRun, entries: [], state: out) == .unavailable)
        #expect(P.privateInputLocks(F.privRun, writable: false, row: j1) == .empty)
        #expect(P.privateInputLocks(F.privRun, writable: false) == .empty && P.partKeys(of: j1) == [])
    }
}
