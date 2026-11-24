import Foundation
import Testing
import TrackerKit

/// The snapshot's reader and writer and the paint (02 §3.6, §5.21), beside
/// what trackerStore.js's `initTrackers` paints and `persist()` writes back
/// (`js-store-snapshot.json`).
extension SnapshotTests {
    private static let me = "did:plc:me"
    private static let personal = "at://did:plc:me/space/\(trackerNS).personal/self"

    private static func snapshot(_ text: String, did: String? = me) throws -> StoreSnapshot {
        StoreSnapshot(json: try TrackerJSON.decode(Data(text.utf8)), did: did)
    }

    /// A preview account's snapshot as preview-london-2026-10-18T2020.json
    /// holds it, with `known` set when one is given.
    private static func preview(_ variant: String, known: [String]? = nil) throws -> (json: JSONObject, did: String) {
        let url = try #require(Bundle.module.url(forResource: "preview-london-2026-10-18T2020", withExtension: "json", subdirectory: "Fixtures"))
        let file = try TrackerJSON.decode(Data(contentsOf: url))
        let entry = try #require(file.objectValue?["variants"]?.objectValue?[variant]?.objectValue, "no \(variant) variant")
        var snapshot = try #require(entry["snapshot"]?.objectValue)
        if let known { snapshot["known"] = .array(known.map(JSONValue.string)) }
        return (snapshot, try #require(entry["did"]?.stringValue))
    }

    // MARK: 02 §5.21

    /// The preview account's snapshot decodes and paints, with its trackers
    /// in the JS's order. (`initialize`'s `status` and `loadedAt` are the
    /// store's, unit 3k; nothing of a load is in a snapshot to paint.)
    @Test func theFixturesSnapshotPaints() throws {
        let (json, did) = try Self.preview("artboard")
        let snapshot = StoreSnapshot(json: .object(json), did: did)
        #expect(snapshot.paints)
        let painted = try #require(snapshot.painted)
        let names = (json["trackers"]?.arrayValue ?? []).compactMap { $0.objectValue?["value"]?.objectValue?["name"]?.stringValue }
        #expect(names.count == 10)
        #expect(painted.trackers?.map { $0.tracker.name } == names)
        #expect(painted.trackers?.allSatisfy { $0.substrate != nil && $0.cid != nil } == true)
        #expect(painted.entriesByTracker?.count == 9)
        #expect(painted.entriesByTracker?.values.reduce(0) { $0 + $1.count } == 317)
        #expect(painted.checkinRecords?.count == 78)
        #expect(painted.preferences?.rkey == "self" && painted.preferences?.collection == TrackerCollection.preferences.nsid)
        #expect(painted.checkins?.checkins.checkins?.isEmpty == false)
        #expect(painted.referral == nil && painted.runningTimer == nil)
        // The fixture has no `known`: nothing is confirmed.
        #expect(snapshot.known == nil && painted.known == [] && snapshot.knownSlices.isEmpty)
    }

    @Test func anEmptyTrackersListPaints() throws {
        let snapshot = try Self.snapshot(#"{"trackers":[]}"#)
        #expect(snapshot.paints)
        let painted = try #require(snapshot.painted)
        #expect(painted == StoreSnapshot(trackers: [], entriesByTracker: [:], folders: [], challenges: [], participations: [], follows: [],
                                         likes: [], blocks: [], dashboards: [], widgets: [], checkinRecords: [], known: []))
        let js = try #require(JSStoreSnapshotFixture.load().cases.first { $0.name == "02 §5.21: an empty trackers paints" })
        #expect(js.paints)
        // And with no trackers key at all, or a null one, nothing paints.
        #expect(try !Self.snapshot(#"{"folders":[]}"#).paints)
        #expect(try Self.snapshot(#"{"trackers":null}"#).painted == nil)
    }

    @Test func knownRestoresOnlyTheSlices() throws {
        let snapshot = try Self.snapshot(#"{"trackers":[],"known":["preferences","bogus"]}"#)
        #expect(snapshot.knownSlices == [.preferences])
        #expect(snapshot.known == ["preferences"] && snapshot.painted?.known == ["preferences"])
        let js = try #require(JSStoreSnapshotFixture.load().cases.first { $0.name == #"known ["preferences","bogus"]"# })
        #expect(js.known == ["preferences"])
    }

    /// The painted state written again has exactly `persist()`'s keys, the
    /// JS's own answer after each paint.
    @Test func reencodingThePaintWritesPersistsKeys() throws {
        let fixture = try JSStoreSnapshotFixture.load()
        var checked = 0
        for row in fixture.cases where row.paints {
            let persisted = try #require(row.persisted)
            let painted = try #require(try row.text.map { try Self.snapshot($0, did: fixture.did) }?.painted, "\(row.name) does not paint")
            #expect(Set(persisted.keys) == Set(JSStoreSnapshotFixture.persistKeys), "\(row.name)")
            #expect(Set(painted.json.keys) == Set(persisted.keys), "\(row.name)")
            checked += 1
        }
        #expect(checked > 100)
        #expect(Set(StoreSnapshot().json.keys) == Set(JSStoreSnapshotFixture.persistKeys))
    }

    // MARK: Beside the JS

    /// Every cached text: the port paints when `initTrackers` does, and the
    /// painted state written back is what `persist()` wrote, as the Swift
    /// reader keeps it (`JSStoreSnapshotFixture.expectedPaint`). Where the
    /// JS's paint throws (an entry list that is no list, a null entry), the
    /// port paints what it can read instead.
    @Test func everyCachedTextPaintsAsTheJSDoes() throws {
        let fixture = try JSStoreSnapshotFixture.load()
        var paints = Mismatches()
        var written = Mismatches()
        var known = Mismatches()
        var threw = 0
        for row in fixture.cases {
            let value = row.text.flatMap { try? TrackerJSON.decode(Data($0.utf8)) }
            let snapshot = value.map { StoreSnapshot(json: $0, did: fixture.did) }
            let painted = snapshot?.painted
            if row.threw != nil {
                threw += 1
                let cached = try #require(value?.objectValue, "\(row.name): the JS threw on a text that is no object")
                paints.check(painted != nil, true, "\(row.name) (the JS threw)")
                let given = cached["known"]?.arrayValue ?? []
                written.check(painted?.json, JSStoreSnapshotFixture.expectedPaint(of: cached, known: given, did: fixture.did), row.name)
                continue
            }
            paints.check(painted != nil, row.paints, row.name)
            guard row.paints, let persisted = row.persisted else { continue }
            let jsKnown = row.known ?? []
            written.check(painted?.json, JSStoreSnapshotFixture.expectedPaint(of: persisted, known: jsKnown, did: fixture.did), row.name)
            let slices = Set(jsKnown.compactMap { $0.stringValue.flatMap(SingletonSlice.init(rawValue:)) })
            known.check(snapshot?.knownSlices, slices, row.name)
        }
        paints.report("initTrackers' paint")
        written.report("persist() after the paint")
        known.report("known")
        #expect(threw > 0, "no case has the JS's paint throw")
    }

    /// The preview account's six snapshots at 20:20, painted with a `known`
    /// and written back: the JS wrote each as it was (with the confirmed
    /// slices as `knownAfter`), and the port writes every key of every
    /// record the JS wrote, with the same value, and `collection` beside
    /// them, the collection of the slice the record is in.
    @Test func everyPreviewSnapshotIsWrittenBackKeyForKey() throws {
        let fixture = try JSStoreSnapshotFixture.load()
        #expect(fixture.preview.count == 6)
        var rows = 0
        var wrong: [String] = []
        for preview in fixture.preview {
            let (json, did) = try Self.preview(preview.variant, known: preview.known)
            #expect(did == preview.did)
            let snapshot = StoreSnapshot(json: .object(json), did: did)
            let painted = try #require(snapshot.painted)
            // The snapshot the JS painted, by its counts.
            #expect(painted.trackers?.count == preview.trackers && painted.checkinRecords?.count == preview.checkinRecords)
            #expect(painted.entriesByTracker?.values.reduce(0) { $0 + $1.count } == preview.entries)
            #expect(painted.known == preview.knownAfter, "\(preview.variant)")

            var js = json
            js["known"] = .array(preview.knownAfter.map(JSONValue.string))
            let swift = painted.json
            if Set(swift.keys) != Set(js.keys) { wrong.append("\(preview.variant): keys \(swift.keys.sorted()) against \(js.keys.sorted())") }
            func compare(_ a: JSONValue?, _ b: JSONValue?, collection: (JSONObject) -> String?, at path: String) {
                guard let swiftRows = a?.arrayValue, let jsRows = b?.arrayValue, swiftRows.count == jsRows.count else {
                    if a != b { wrong.append("\(path): \(String(describing: a).prefix(80)) against \(String(describing: b).prefix(80))") }
                    return
                }
                for (n, (mine, theirs)) in zip(swiftRows, jsRows).enumerated() {
                    rows += 1
                    guard let mine = mine.objectValue, let theirs = theirs.objectValue else {
                        wrong.append("\(path)[\(n)]: a row that is no object")
                        continue
                    }
                    if Set(mine.keys) != Set(theirs.keys).union(["collection"]) { wrong.append("\(path)[\(n)]: keys \(mine.keys.sorted())") }
                    for (key, value) in theirs where mine[key] != value { wrong.append("\(path)[\(n)].\(key) differs") }
                    if mine["collection"]?.stringValue != collection(theirs) { wrong.append("\(path)[\(n)]: collection \(String(describing: mine["collection"]))") }
                }
            }
            let substrateCollection: (JSONObject) -> String? = { $0["substrate"]?.stringValue.flatMap(Substrate.init(rawValue:))?.collection.nsid }
            compare(swift["trackers"], js["trackers"], collection: substrateCollection, at: "\(preview.variant).trackers")
            let mineByTracker = swift["entriesByTracker"]?.objectValue ?? [:]
            let theirsByTracker = js["entriesByTracker"]?.objectValue ?? [:]
            if Set(mineByTracker.keys) != Set(theirsByTracker.keys) { wrong.append("\(preview.variant): entry lists under other trackers") }
            for (uri, list) in theirsByTracker {
                compare(mineByTracker[uri], list, collection: { _ in TrackerCollection.entry.nsid }, at: "\(preview.variant).entries[\(uri)]")
            }
            for (slice, nsid) in JSStoreSnapshotFixture.listSlices {
                compare(swift[slice], js[slice], collection: { _ in nsid }, at: "\(preview.variant).\(slice)")
            }
            for (slice, nsid) in JSStoreSnapshotFixture.singletons {
                let mine = swift[slice].map { $0.isNull ? JSONValue.null : JSONValue.array([$0]) }
                let theirs = js[slice].map { $0.isNull ? JSONValue.null : JSONValue.array([$0]) }
                compare(mine, theirs, collection: { _ in nsid }, at: "\(preview.variant).\(slice)")
            }
            if swift["runningTimer"] != js["runningTimer"] { wrong.append("\(preview.variant).runningTimer differs") }
            if swift["known"] != js["known"] { wrong.append("\(preview.variant).known differs") }

            // And read back, the painted state is itself.
            #expect(StoreSnapshot(json: .object(swift), did: did) == painted)
        }
        #expect(rows > 2000)
        #expect(wrong.isEmpty, "\(wrong.count) differences:\n\(wrong.prefix(12).joined(separator: "\n"))")
    }

    /// What the writer writes the reader reads back as the same snapshot,
    /// through `json` and through either coder.
    @Test func theReaderReadsBackWhatTheWriterWrites() throws {
        let fixture = try JSStoreSnapshotFixture.load()
        let decoder = JSONDecoder()
        decoder.userInfo[.trackerDid] = fixture.did
        var mismatches = Mismatches()
        for row in fixture.cases {
            guard let text = row.text, let value = try? TrackerJSON.decode(Data(text.utf8)) else { continue }
            let snapshot = StoreSnapshot(json: value, did: fixture.did)
            mismatches.check(StoreSnapshot(json: .object(snapshot.json), did: fixture.did), snapshot, "\(row.name) through json")
            mismatches.check(try decoder.decode(StoreSnapshot.self, from: Data(text.utf8)), snapshot, "\(row.name) through JSONDecoder")
            let encoded = try TrackerJSON.decode(JSONEncoder().encode(snapshot))
            mismatches.check(encoded, .object(snapshot.json), "\(row.name) through JSONEncoder")
            mismatches.check(try decoder.decode(StoreSnapshot.self, from: TrackerJSON.encoder.encode(snapshot)), snapshot, "\(row.name) both ways")
        }
        mismatches.report("the snapshot's round trip")
    }

    @Test func thePreviewThroughTheCodablePair() throws {
        let (json, did) = try Self.preview("dashboards", known: ["checkins"])
        let text = try TrackerJSON.encode(.object(json))
        let decoder = JSONDecoder()
        decoder.userInfo[.trackerDid] = did
        let decoded = try decoder.decode(StoreSnapshot.self, from: text)
        #expect(decoded == StoreSnapshot(json: .object(json), did: did))
        #expect(decoded.knownSlices == [.checkins])
        #expect(try TrackerJSON.decode(JSONEncoder().encode(decoded)) == .object(decoded.json))
        // A text that is not JSON is a decoding error to a coder; the cache reads it as no snapshot.
        #expect(throws: DecodingError.self) { try decoder.decode(StoreSnapshot.self, from: Data(#"{"trackers": ["#.utf8)) }
    }

    // MARK: The reader's rules, one by one

    @Test func aValueThatIsNoObjectHasNoSlices() throws {
        for text in ["5", #""x""#, "true", "[]", #"[{"trackers":[]}]"#, "null", "{}"] {
            let snapshot = try Self.snapshot(text)
            #expect(snapshot == StoreSnapshot(), "\(text)")
            #expect(!snapshot.paints && snapshot.painted == nil)
        }
    }

    /// `cached && cached.trackers`: falsy values do not paint; anything
    /// truthy does, a value that is no list as an empty list.
    @Test func trackersPaintWhenTheJSsAreTruthy() throws {
        for falsy in ["null", "false", "0", "-0", "0.0", #""""#] {
            #expect(try !Self.snapshot(#"{"trackers":\#(falsy)}"#).paints, "\(falsy)")
        }
        for truthy in ["{}", #"{"a":1}"#, "1", "-1", "0.5", #""x""#, "true", #"["x"]"#] {
            let snapshot = try Self.snapshot(#"{"trackers":\#(truthy)}"#)
            #expect(snapshot.paints, "\(truthy)")
            #expect(snapshot.trackers == [], "\(truthy)")
        }
    }

    /// A tracker is any of six collections, so a row must say which: by
    /// `substrate`, the older `kind`, its value's `$type`, or its URI.
    @Test func aTrackerRowMustNameItsCollection() throws {
        let snapshot = try Self.snapshot("""
        {"trackers":[
          {"substrate":"number","uri":"at://did:plc:me/to.atpota.tracker.number/3krun","cid":"bafyrun","rkey":"3krun","value":{"name":"Run"}},
          {"kind":"list","rkey":"3kjournal","value":{"name":"Journal"}},
          {"rkey":"3klifts","value":{"$type":"to.atpota.tracker.dataset"}},
          {"uri":"at://did:plc:me/to.atpota.tracker.game/3kdarts","value":{}},
          {"substrate":"habit","rkey":"3khabit","value":{"$type":"to.atpota.tracker.project"}},
          {"rkey":"3knothing","value":{"name":"Nothing says"}},
          {"value":{"$type":"to.atpota.tracker.number"}},
          null, 5, "row", []
        ]}
        """)
        let trackers = try #require(snapshot.trackers)
        #expect(trackers.map(\.rkey) == ["3krun", "3kjournal", "3klifts", "3kdarts", "3khabit"])
        #expect(trackers.map(\.substrate) == [.number, .list, .dataset, .game, .project])
        #expect(trackers.map(\.uri) == [
            "at://did:plc:me/to.atpota.tracker.number/3krun", "at://did:plc:me/to.atpota.tracker.list/3kjournal",
            "at://did:plc:me/to.atpota.tracker.dataset/3klifts", "at://did:plc:me/to.atpota.tracker.game/3kdarts",
            "at://did:plc:me/to.atpota.tracker.project/3khabit",
        ])
        // Written back as the JS shape plus `collection`: `kind` is now `substrate`.
        #expect(snapshot.json["trackers"]?.arrayValue?[1] == [
            "uri": "at://did:plc:me/to.atpota.tracker.list/3kjournal", "rkey": "3kjournal", "collection": "to.atpota.tracker.list",
            "substrate": "list", "value": ["name": "Journal"],
        ])
    }

    /// A JS optimistic entry is `{ rkey, value }`: its URI is built from the
    /// account, in the space of the tracker it is listed under.
    @Test func anOptimisticEntryIsBuiltWhereItsTrackerIs() throws {
        let spaceTracker = "\(Self.personal)/did:plc:me/to.atpota.tracker.time/3kspace"
        let group = "at://did:plc:me/space/to.atpota.tracker.group/3kgroup"
        let snapshot = try Self.snapshot("""
        {"trackers":[],"entriesByTracker":{
          "at://did:plc:me/to.atpota.tracker.number/3krun":[{"rkey":"2026-10-18-aa","value":{"$type":"to.atpota.tracker.entry"}}],
          "\(spaceTracker)":[
            {"rkey":"3kopt","value":{}},
            {"rkey":"3kown","space":"\(group)","value":{}},
            {"uri":"at://did:plc:me/to.atpota.tracker.entry/3kloaded","rkey":"3kloaded","value":{}}
          ],
          "at://did:plc:me/to.atpota.tracker.list/none":[],
          "at://did:plc:me/to.atpota.tracker.list/null":null,
          "at://did:plc:me/to.atpota.tracker.list/text":"x"
        }}
        """)
        let byTracker = try #require(snapshot.entriesByTracker)
        #expect(Set(byTracker.keys) == ["at://did:plc:me/to.atpota.tracker.number/3krun", spaceTracker, "at://did:plc:me/to.atpota.tracker.list/none"])
        #expect(byTracker["at://did:plc:me/to.atpota.tracker.number/3krun"] == [
            RepoRecord(uri: "at://did:plc:me/to.atpota.tracker.entry/2026-10-18-aa", rkey: "2026-10-18-aa", collection: "to.atpota.tracker.entry",
                       value: ["$type": "to.atpota.tracker.entry"]),
        ])
        let spaced = try #require(byTracker[spaceTracker])
        #expect(spaced.map(\.uri) == [
            "\(Self.personal)/did:plc:me/to.atpota.tracker.entry/3kopt", "\(group)/did:plc:me/to.atpota.tracker.entry/3kown",
            "at://did:plc:me/to.atpota.tracker.entry/3kloaded",
        ])
        #expect(spaced.map(\.space) == [Self.personal, group, nil])
        #expect(byTracker["at://did:plc:me/to.atpota.tracker.list/none"] == [])
    }

    /// A row that is no object, or no record, is left out; a record is
    /// filled in from the slice it is in.
    @Test func rowsThatAreNoRecordsAreLeftOut() throws {
        let snapshot = try Self.snapshot("""
        {"trackers":[],"folders":[null,5,"x",[],{},{"value":{"n":1}},{"cid":"bafy"},{"rkey":"r"},
          {"uri":"at://did:plc:me/to.atpota.tracker.folder/fromuri"},
          {"uri":"at://did:plc:me/to.atpota.tracker.folder/c","cid":null,"rkey":"c","value":{"n":2},"extra":true}]}
        """)
        #expect(snapshot.folders == [
            RepoRecord(uri: "at://did:plc:me/to.atpota.tracker.folder/r", rkey: "r", collection: "to.atpota.tracker.folder", value: [:]),
            RepoRecord(uri: "at://did:plc:me/to.atpota.tracker.folder/fromuri", rkey: "fromuri", collection: "to.atpota.tracker.folder", value: [:]),
            RepoRecord(uri: "at://did:plc:me/to.atpota.tracker.folder/c", rkey: "c", collection: "to.atpota.tracker.folder", value: ["n": 2]),
        ])
        // A null cid is no cid: it is left out when written.
        #expect(snapshot.json["folders"]?.arrayValue?.last == [
            "uri": "at://did:plc:me/to.atpota.tracker.folder/c", "rkey": "c", "collection": "to.atpota.tracker.folder", "value": ["n": 2],
        ])
        // A slice that is no list is none, and paints empty.
        let odd = try Self.snapshot(#"{"trackers":[],"folders":{"0":{"rkey":"r"}},"likes":"x","blocks":5}"#)
        #expect(odd.folders == nil && odd.likes == nil && odd.blocks == nil)
        #expect(odd.painted?.folders == [] && odd.painted?.likes == [] && odd.painted?.blocks == [])
    }

    /// With no account to build a URI from, a row with none is left out.
    @Test func aRowWithNoURIWantsTheAccount() throws {
        let text = #"{"trackers":[],"folders":[{"rkey":"r","value":{}}],"preferences":{"rkey":"self","value":{}},"#
            + #""entriesByTracker":{"at://did:plc:me/to.atpota.tracker.number/3krun":[{"rkey":"e","value":{}}]}}"#
        let without = try Self.snapshot(text, did: nil)
        #expect(without.folders == [] && without.preferences == nil)
        #expect(without.entriesByTracker == ["at://did:plc:me/to.atpota.tracker.number/3krun": []])
        let empty = try Self.snapshot(text, did: "")
        #expect(empty == without)
        let with = try Self.snapshot(text)
        #expect(with.folders?.map(\.uri) == ["at://did:plc:me/to.atpota.tracker.folder/r"])
        #expect(with.preferences?.uri == "at://did:plc:me/to.atpota.tracker.preferences/self")
        #expect(with.entriesByTracker?.values.first?.first?.uri == "at://did:plc:me/to.atpota.tracker.entry/e")
        // JSONDecoder takes the account from its userInfo.
        let decoder = JSONDecoder()
        #expect(try decoder.decode(StoreSnapshot.self, from: Data(text.utf8)) == without)
        decoder.userInfo[.trackerDid] = Self.me
        #expect(try decoder.decode(StoreSnapshot.self, from: Data(text.utf8)) == with)
    }

    @Test func aSingletonIsARecordOrNone() throws {
        let record = #"{"uri":"at://did:plc:me/to.atpota.tracker.profile/self","cid":"bafy","rkey":"self","value":{"displayName":"Alex"}}"#
        let snapshot = try Self.snapshot(#"{"trackers":[],"profile":\#(record),"preferences":"x","progress":5,"referral":[],"checkins":{"value":{}}}"#)
        #expect(snapshot.profile == RepoRecord(uri: "at://did:plc:me/to.atpota.tracker.profile/self", rkey: "self", cid: "bafy",
                                               collection: "to.atpota.tracker.profile", value: ["displayName": "Alex"]))
        #expect(snapshot.preferences == nil && snapshot.progress == nil && snapshot.referral == nil)
        // No rkey and no URI: no record.
        #expect(snapshot.checkins == nil)
        // Written as the JS writes a singleton it does not hold.
        #expect(snapshot.json["preferences"] == .null && snapshot.json["checkins"] == .null)
    }

    /// The clock is held with its four keys; one with no tracker or start
    /// is none, and a category or note that is not text is none.
    @Test func theClockIsReadLooselyAndWrittenWhole() throws {
        let threeKeys = try Self.snapshot(
            #"{"trackers":[],"runningTimer":{"trackerUri":"at://did:plc:me/to.atpota.tracker.time/3kread","startedAt":"2026-10-18T19:00:00.000Z","category":"Novel"}}"#)
        #expect(threeKeys.runningTimer == RunningClock(trackerUri: "at://did:plc:me/to.atpota.tracker.time/3kread",
                                                         startedAt: "2026-10-18T19:00:00.000Z", category: "Novel"))
        #expect(threeKeys.json["runningTimer"] == [
            "trackerUri": "at://did:plc:me/to.atpota.tracker.time/3kread", "startedAt": "2026-10-18T19:00:00.000Z", "category": "Novel", "note": .null,
        ])
        let odd = try Self.snapshot(
            #"{"trackers":[],"runningTimer":{"trackerUri":"at://x","startedAt":"2026-10-18T19:00:00.000Z","category":3,"note":{"a":1}}}"#)
        #expect(odd.runningTimer == RunningClock(trackerUri: "at://x", startedAt: "2026-10-18T19:00:00.000Z"))
        for clock in [#"{"startedAt":"2026-10-18T19:00:00.000Z"}"#, #"{"trackerUri":"at://x","startedAt":5}"#, #""x""#, "true", "[]"] {
            #expect(try Self.snapshot(#"{"trackers":[],"runningTimer":\#(clock)}"#).runningTimer == nil, "\(clock)")
        }
    }

    /// `known` keeps the five slice names, each once, in its order. The JS
    /// filter also lets `Object.prototype`'s names through, and a list
    /// holding a slice name; neither is kept here.
    @Test func knownKeepsTheFiveSlicesOnce() throws {
        let snapshot = try Self.snapshot(
            #"{"trackers":[],"known":["checkins","toString","__proto__","preferences","checkins",["profile"],5,null,"Profile","referral "]}"#)
        #expect(snapshot.known == ["checkins", "preferences"])
        #expect(snapshot.knownSlices == [.checkins, .preferences])
        for odd in [#""preferences""#, #"{"preferences":true}"#, "5", "null"] {
            let read = try Self.snapshot(#"{"trackers":[],"known":\#(odd)}"#)
            #expect(read.known == nil && read.knownSlices.isEmpty && read.painted?.known == [], "\(odd)")
        }
        let js = try #require(JSStoreSnapshotFixture.load().cases.first { $0.name.hasPrefix(#"known ["toString""#) })
        #expect(js.known?.contains("toString") == true && js.known?.contains("profile") == true)
        // A snapshot made in code is painted with its known names cleaned too.
        #expect(StoreSnapshot(trackers: [], known: ["profile", "x", "profile"]).painted?.known == ["profile"])
    }

    /// Every key `persist()` writes is written, a slice that is nil as
    /// `null`, so a nil reads back as nil and an empty list as an empty one.
    @Test func aNilSliceIsWrittenAsNull() throws {
        let empty = StoreSnapshot().json
        #expect(empty.count == 18 && empty.values.allSatisfy(\.isNull))
        let some = StoreSnapshot(trackers: [], entriesByTracker: ["at://t": []], runningTimer: RunningClock(trackerUri: "at://t", startedAt: "s"),
                                 known: [])
        #expect(some.json["trackers"] == [] && some.json["entriesByTracker"] == ["at://t": []] && some.json["known"] == [])
        #expect(some.json["folders"] == .null && some.json["preferences"] == .null)
        #expect(StoreSnapshot(json: .object(some.json), did: nil) == some)
        #expect(StoreSnapshot(json: .object(empty), did: nil) == StoreSnapshot())
    }

    /// The app's preview snapshot (`ios/Tracker/Resources/Preview/fixture-snapshot.json`,
    /// 00 §3.15) paints too. It is outside the package; a copy of the
    /// package with no app beside it has nothing to read.
    @Test func theAppsPreviewSnapshotPaints() throws {
        let ios = URL(fileURLWithPath: #filePath)
            .deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()
            .deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()
        guard FileManager.default.fileExists(atPath: ios.appendingPathComponent("Tracker").path) else { return }
        let url = ios.appendingPathComponent("Tracker/Resources/Preview/fixture-snapshot.json")
        let snapshot = StoreSnapshot(json: try TrackerJSON.decode(Data(contentsOf: url)), did: "did:plc:preview7harness7fixturez")
        let painted = try #require(snapshot.painted)
        #expect(painted.trackers?.count == 10)
        #expect(painted.preferences?.preferences.theme == .system)
    }
}
