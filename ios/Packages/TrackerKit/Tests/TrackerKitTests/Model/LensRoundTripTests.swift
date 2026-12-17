// Lens round trips (docs/ios/port/01-model.md §6.13; 00-conventions.md
// §3.2–§3.4). The rows over the lens machinery and the envelope (items 5,
// 7, 11, 12 and 21's envelope half, the Codable pass-through, `RecordPatch`
// and `RepoRecord`'s decoding rules) come first; the record and def lenses'
// rows (items 1–4, 6, 8–10, 13–20, 22, 23 and the typed halves of 7, 12 and 21:
// `EntryValue.value`, `TrackerValue.color`, `entry.fields`,
// `part.lens.route`) follow in the extension below. Item 14 builds its
// maximal records from the repo's lexicons (Support/Lexicons.swift).

import Foundation
import Testing
@testable import TrackerKit

@Suite struct LensRoundTripTests {
    static let did = "did:plc:me"
    /// P of §6.13.
    static let personal = "at://did:plc:me/space/to.atpota.tracker.personal/self"

    private func sortedJSON<T: Encodable>(_ value: T) throws -> String {
        let encoder = TrackerJSON.encoder
        encoder.outputFormatting.insert(.sortedKeys)
        return String(decoding: try encoder.encode(value), as: UTF8.self)
    }

    private func decode<T: Decodable>(_ type: T.Type, _ json: String, did: String? = nil) throws -> T {
        let decoder = TrackerJSON.decoder
        if let did { decoder.userInfo[.trackerDid] = did }
        return try decoder.decode(type, from: Data(json.utf8))
    }

    // MARK: The Codable pass-through (00 §3.2)

    @Test func lensCodableIsTheRawObject() throws {
        // Item 1's record: every key, unknown ones and a nested null included,
        // survives a decode and an encode through a lens, and one write
        // changes one key.
        let json = #"{"$type":"to.atpota.tracker.number","name":"Run","inputMethod":"value","unit":"km","scale":1,"visibility":"public","createdAt":"2026-10-01T08:00:00.000Z","share":{"enabled":true,"every":3,"trigger":"goal","futureShareKey":7},"goal":{"type":"reach","aggregation":"sum","targetValue":4000,"futureGoalKey":"x"},"futureField":{"a":[1,2,{"b":null}]}}"#
        let input = try decode(JSONValue.self, json)
        var lens = try decode(TrackerValue.self, json)
        #expect(lens.raw == input.objectValue)
        #expect(try sortedJSON(lens) == (try sortedJSON(input)))
        #expect(!(try sortedJSON(lens)).contains(#""raw""#))
        lens.write("unit", "mi")
        var want = try #require(input.objectValue)
        want["unit"] = "mi"
        #expect(try sortedJSON(lens) == (try sortedJSON(JSONValue.object(want))))
        #expect(lens.goal?.type == .reach)
        #expect(lens.goal?.targetValue == 4000)
        #expect(lens.goal?.isActive == true)
        #expect(lens.goal?.raw["futureGoalKey"] == "x")
        // A lens is JSONConvertible over an object only.
        #expect(TrackerValue(json: "x") == nil)
        #expect(TrackerValue(json: ["name": "y"])?.raw == ["name": "y"])
        #expect(TrackerValue().raw.isEmpty)
    }

    @Test func readWriteHasRemove() {
        var goal = Goal(raw: ["type": "streak", "targetValue": "12", "key": .null])
        #expect(goal.read("type", as: String.self) == "streak")
        #expect(goal.targetValue == nil)          // mistyped reads nil
        #expect(goal.raw["targetValue"] == "12")  // and stays
        #expect(goal.has("key"))                  // a null is present (JS !== undefined)
        #expect(goal.key == nil)
        goal.write("targetValue", 5)
        #expect(goal.raw["targetValue"] == .int(5))
        goal.write("targetValue", nil as Int?)    // nil removes; never writes null
        #expect(goal.raw["targetValue"] == nil)
        goal.remove("key")
        #expect(!goal.has("key"))
        goal.type = .limit
        #expect(goal.raw["type"] == "limit")
    }

    @Test func goalPresenceAndDefaults() {
        // Item 4: active by presence, not by a known type.
        let unknown = Goal(raw: ["type": "frobnicate"])
        #expect(unknown.type == nil)
        #expect(unknown.typeRaw == "frobnicate")
        #expect(unknown.isActive)
        #expect(!Goal(raw: [:]).isActive)
        #expect(!Goal(raw: ["type": .null]).isActive)
        #expect(Goal(raw: [:]).effectiveBasis == .value)
        #expect(Goal(raw: [:]).effectiveStartValue == 0)
        let cadence = Goal(raw: ["cadence": ["frequency": "weekly", "timesPerPeriod": 3]]).cadence
        #expect(cadence?.frequency == .weekly)
        #expect(cadence?.effectiveTimesPerPeriod == 3)
        #expect(Cadence(raw: [:]).effectiveTimesPerPeriod == 1)
    }

    @Test func stampTypeIsTheCollection() {
        var entry = EntryValue(raw: ["$type": "wrong", "date": "2026-10-20"])
        entry.stampType()
        #expect(entry.raw["$type"] == "to.atpota.tracker.entry")
        var widget = DashboardWidgetValue()
        widget.stampType()
        #expect(widget.raw == ["$type": "to.atpota.tracker.dashboard.widget"])
        #expect(EntryPartValue.collection == .entryPart)
        #expect(FolderPartValue.collection == .folderPart)
        #expect(CheckinsValue.collection == .checkins)
        #expect(CheckinOccurrenceValue.collection == .checkin)
    }

    // MARK: RecordPatch (00 §3.4)

    @Test func item5RemovalNotEmpty() {
        let tracker = TrackerValue(raw: ["name": "x", "goal": ["type": "streak"]])
        let removed = tracker.merged(with: RecordPatch(removing: ["goal"]))
        #expect(removed.raw == ["name": "x"])          // no goal key: not {}, not null
        var patch = RecordPatch()
        patch.set("goal", nil as Goal?)
        #expect(tracker.merged(with: patch).raw == ["name": "x"])
        #expect(patch.touches("goal"))
        #expect(!patch.touches("name"))
    }

    @Test func recordPatchAPI() {
        var patch: RecordPatch = ["goal": .remove, "name": .set("Run")]
        #expect(patch.values == ["name": "Run"])
        #expect(patch.removed == ["goal"])
        #expect(patch["goal"] == .remove)
        #expect(!patch.isEmpty)
        patch.setJSON("color", .null)                // kept as null
        patch.setJSON("icon", nil)                   // removes
        patch.set("scale", 2)
        patch.remove("unit")
        #expect(patch.values == ["name": "Run", "color": .null, "scale": 2])
        #expect(patch.removed == ["goal", "icon", "unit"])
        patch["scale"] = nil                         // drops the change: left alone
        #expect(!patch.touches("scale"))
        let raw: JSONObject = ["goal": ["type": "streak"], "icon": "x", "scale": 1, "keep": ["deep": 1]]
        #expect(patch.applied(to: raw) == ["name": "Run", "color": .null, "scale": 1, "keep": ["deep": 1]])
        // Shallow: a nested object is replaced whole.
        let nested = RecordPatch(["keep": ["other": 2]])
        #expect(nested.applied(to: raw)["keep"] == ["other": 2])
        // A key both set and removed is removed.
        #expect(RecordPatch(["a": 1], removing: ["a"]).removed == ["a"])
        #expect(RecordPatch().isEmpty)
        #expect(RecordPatch([:]).isEmpty)
        #expect(RecordPatch() == RecordPatch([:], removing: []))
    }

    // MARK: Numbers and nulls

    @Test func item7IntegersStayIntegers() throws {
        let one = try decode(EntryValue.self, #"{"value":1.0}"#)
        #expect(one.raw["value"] == .int(1))
        #expect(one.read("value", as: Int.self) == 1)
        #expect(try sortedJSON(one) == #"{"value":1}"#)
        let half = try decode(EntryValue.self, #"{"value":1.5}"#)
        #expect(half.raw["value"] == .double(1.5))
        #expect(half.read("value", as: Int.self) == nil)
        #expect(try sortedJSON(half) == #"{"value":1.5}"#)
    }

    @Test func item12NullIsKept() throws {
        var t = try decode(TrackerValue.self, #"{"name":"x","color":null}"#)
        #expect(try sortedJSON(t) == #"{"color":null,"name":"x"}"#)
        #expect(t.read("color", as: String.self) == nil)
        t.write("color", nil as String?)
        #expect(try sortedJSON(t) == #"{"name":"x"}"#)
    }

    // MARK: RepoRecord (00 §3.3; 01 §4.4)

    @Test func item11LegacyCachedTracker() throws {
        let kind = try decode(RepoRecord.self, #"{"kind":"list","uri":"at://did/to.atpota.tracker.list/r","rkey":"r","value":{"name":"x"}}"#)
        #expect(kind.substrate == .list)
        #expect(kind.collection == "to.atpota.tracker.list")
        let type = try decode(RepoRecord.self, #"{"uri":"at://did/x/r","rkey":"r","value":{"$type":"to.atpota.tracker.game"}}"#)
        #expect(type.substrate == .game)
        let uri = try decode(RepoRecord.self, #"{"uri":"at://did/to.atpota.tracker.time/r","rkey":"r","value":{}}"#)
        #expect(uri.substrate == .time)
        // A space URI's parsed collection.
        let space = try decode(RepoRecord.self, #"{"uri":"\#(Self.personal)/did:plc:me/to.atpota.tracker.dataset/r","rkey":"r","value":{}}"#)
        #expect(space.substrate == .dataset)
        #expect(space.spaceURI == Self.personal)
        // `collection` wins; an invalid substrate or kind is skipped.
        let named = try decode(RepoRecord.self, #"{"collection":"to.atpota.tracker.entry","substrate":"time","uri":"at://did/to.atpota.tracker.number/r","rkey":"r","value":{}}"#)
        #expect(named.collection == "to.atpota.tracker.entry")
        #expect(named.substrate == nil)
        let bogus = try decode(RepoRecord.self, #"{"substrate":"bogus","kind":"list","uri":"at://did/r","rkey":"r","value":{}}"#)
        #expect(bogus.substrate == .list)
        // Nothing to read a collection from: throws.
        #expect(throws: DecodingError.self) {
            try decode(RepoRecord.self, #"{"uri":"at://did/r","rkey":"r","value":{}}"#)
        }
    }

    @Test func envelopeEncoding() throws {
        let tracker = RepoRecord(uri: "at://did:plc:me/to.atpota.tracker.time/3k", rkey: "3k",
                                 collection: "to.atpota.tracker.time", value: ["name": "Focus"])
        #expect(try sortedJSON(tracker) == #"{"collection":"to.atpota.tracker.time","rkey":"3k","substrate":"time","uri":"at://did:plc:me/to.atpota.tracker.time/3k","value":{"name":"Focus"}}"#)
        let follow = RepoRecord(uri: "at://did:plc:me/to.atpota.tracker.follow/f", rkey: "f", cid: "bafy",
                                collection: TrackerCollection.follow.nsid, space: Self.personal,
                                value: ["subject": "did:plc:you"])
        #expect(try sortedJSON(follow) == #"{"cid":"bafy","collection":"to.atpota.tracker.follow","rkey":"f","space":"at://did:plc:me/space/to.atpota.tracker.personal/self","uri":"at://did:plc:me/to.atpota.tracker.follow/f","value":{"subject":"did:plc:you"}}"#)
        for record in [tracker, follow] {
            #expect(try decode(RepoRecord.self, try sortedJSON(record)) == record)
        }
        #expect(tracker.id == tracker.uri)
        #expect(tracker.trackerCollection == .time)
        #expect(follow.trackerCollection == .follow)
        #expect(follow.substrate == nil)
        #expect(follow.spaceURI == Self.personal)
        #expect(tracker.spaceURI == nil)
    }

    @Test func envelopeDecodingRules() throws {
        // A missing uri (a JS optimistic entry) is rebuilt from the account's DID.
        let optimistic = #"{"rkey":"3mycl","collection":"to.atpota.tracker.entry","value":{"date":"2026-10-20"}}"#
        let rebuilt = try decode(RepoRecord.self, optimistic, did: Self.did)
        #expect(rebuilt.uri == "at://did:plc:me/to.atpota.tracker.entry/3mycl")
        #expect(throws: DecodingError.self) { try decode(RepoRecord.self, optimistic) }
        // In a space, the space-record form.
        let inSpace = try decode(RepoRecord.self, #"{"rkey":"3mycl","space":"\#(Self.personal)","value":{"$type":"to.atpota.tracker.entry"}}"#, did: Self.did)
        #expect(inSpace.uri == "\(Self.personal)/did:plc:me/to.atpota.tracker.entry/3mycl")
        #expect(inSpace.space == Self.personal)
        // A missing rkey is the URI's; a missing or null value is {}; a cid that isn't a string is nil.
        let loose = try decode(RepoRecord.self, #"{"uri":"at://did:plc:me/to.atpota.tracker.like/lk","cid":7,"value":null}"#)
        #expect(loose.rkey == "lk")
        #expect(loose.value == [:])
        #expect(loose.cid == nil)
        let bare = try decode(RepoRecord.self, #"{"uri":"at://did:plc:me/to.atpota.tracker.like/lk"}"#)
        #expect(bare.value == [:])
        #expect(bare.collection == "to.atpota.tracker.like")
        #expect(throws: DecodingError.self) {
            try decode(RepoRecord.self, #"{"uri":"at://did:plc:me/to.atpota.tracker.like/lk","value":"x"}"#)
        }
        // The persisted shape: the slice's collection is the last step.
        let persisted = try RepoRecord(persisted: ["rkey": "3f", "value": ["name": "AM"]],
                                       defaultCollection: TrackerCollection.folder.nsid, did: Self.did)
        #expect(persisted.collection == "to.atpota.tracker.folder")
        #expect(persisted.uri == "at://did:plc:me/to.atpota.tracker.folder/3f")
        #expect(throws: DecodingError.self) {
            try RepoRecord(persisted: ["rkey": "3f", "value": [:]], defaultCollection: TrackerCollection.folder.nsid,
                           did: nil)
        }
        // `$type` comes before the slice's default.
        let typed = try RepoRecord(persisted: ["rkey": "3c", "value": ["$type": "to.atpota.tracker.challenge"]],
                                   defaultCollection: TrackerCollection.folder.nsid, did: Self.did)
        #expect(typed.collection == "to.atpota.tracker.challenge")
    }

    @Test func lensesOverTheEnvelope() {
        var record = RepoRecord(uri: "at://did:plc:me/to.atpota.tracker.number/3k", rkey: "3k",
                                collection: "to.atpota.tracker.number", value: ["name": "Water", "goal": ["type": "reach"]])
        #expect(record.tracker.goal?.type == .reach)
        record.tracker.inputMethod = .value
        #expect(record.value["inputMethod"] == "value")
        let result = record.modify(Goal.self) { goal in
            goal.write("name", "renamed")
            return goal.raw.count
        }
        #expect(result == 3)
        #expect(record.value["name"] == "renamed")
        #expect(record.lens(TrackerValue.self).raw == record.value)
        var entry = RepoRecord(uri: "at://did:plc:me/to.atpota.tracker.entry/e", rkey: "e",
                               collection: TrackerCollection.entry.nsid, value: [:])
        entry.entry.stampType()
        #expect(entry.value == ["$type": "to.atpota.tracker.entry"])
        #expect(entry.dayValue == DayValue(date: nil, value: nil))
        entry.value["date"] = "2026-10-20"
        entry.value["value"] = 42
        #expect(entry.dayValue == DayValue(date: "2026-10-20", value: 42))
        entry.value["value"] = "42"
        #expect(entry.dayValue.value == nil)
    }

    // MARK: Item 21, the envelope half

    static let joinedRow = #"{"uri":"at://did:plc:me/to.atpota.tracker.entry/3mycljfew222b","cid":"bafyx","rkey":"3mycljfew222b","value":{"$type":"to.atpota.tracker.entry","tracker":"at://did:plc:me/to.atpota.tracker.dataset/3kdat","trackerKind":"dataset","date":"2026-10-20","startedAt":"2026-10-20T07:00:00.000Z","endedAt":"2026-10-20T07:52:10.000Z","fields":[{"key":"distance","value":10200000},{"key":"moving","value":3130},{"key":"hr","value":152}],"visibility":"public","auto":true,"createdAt":"2026-10-20T07:00:00.000Z"},"part":{"uri":"at://did:plc:me/space/to.atpota.tracker.personal/self/did:plc:me/to.atpota.tracker.entryPart/3mycljfew222b","cid":null,"rkey":"3mycljfew222b","space":"at://did:plc:me/space/to.atpota.tracker.personal/self","value":{"$type":"to.atpota.tracker.entryPart","entry":"at://did:plc:me/to.atpota.tracker.entry/3mycljfew222b","tracker":"at://did:plc:me/to.atpota.tracker.dataset/3kdat","fields":[{"key":"hr","value":152}],"route":{"polyline":"kviyHviWkCbkB{JkjC"},"createdAt":"2026-10-20T08:00:00.000Z"},"entryFields":[{"key":"distance","value":10200000},{"key":"moving","value":3130}]}}"#

    private func persisted(_ json: String) throws -> RepoRecord {
        let object = try #require(try TrackerJSON.decode(Data(json.utf8)).objectValue)
        return try RepoRecord(persisted: object, defaultCollection: TrackerCollection.entry.nsid, did: Self.did)
    }

    @Test func item21JoinedRowFromTheSnapshot() throws {
        let row = try persisted(Self.joinedRow)
        #expect(row.collection == "to.atpota.tracker.entry")
        #expect(row.value["fields"]?.arrayValue?.count == 3)   // the merged row
        let part = try #require(row.part)
        #expect(part.rkey == row.rkey)
        #expect(part.cid == nil)
        #expect(part.space == Self.personal)
        #expect(part.entryFields?.count == 2)
        #expect(part.value["route"]?.objectValue?["polyline"] == "kviyHviWkCbkB{JkjC")
        #expect(part.lens.raw == part.value)
        #expect(part.record.collection == TrackerCollection.entryPart.nsid)
        #expect(part.record.uri == part.uri)
        #expect(part.record.space == Self.personal)

        // Encode then decode gives an equal record; the part has no cid key
        // and keeps entryFields.
        let encoded = try sortedJSON(row)
        #expect(try decode(RepoRecord.self, encoded) == row)
        let partJSON = try #require(try TrackerJSON.decode(Data(encoded.utf8)).objectValue?["part"]?.objectValue)
        #expect(partJSON["cid"] == nil)
        #expect(partJSON["entryFields"]?.arrayValue?.count == 2)

        // entryFields null: nil, and encoded as null.
        let nullFields = try persisted(Self.joinedRow.replacingOccurrences(
            of: #""entryFields":[{"key":"distance","value":10200000},{"key":"moving","value":3130}]"#,
            with: #""entryFields":null"#))
        #expect(nullFields.part != nil)
        #expect(nullFields.part?.entryFields == nil)
        let nullJSON = try #require(try TrackerJSON.decode(Data(try sortedJSON(nullFields).utf8)).objectValue?["part"]?.objectValue)
        #expect(nullJSON["entryFields"] == .null)
        #expect(try decode(RepoRecord.self, try sortedJSON(nullFields)) == nullFields)

        // A row without part decodes part == nil and encodes no part key.
        var plain = try #require(try TrackerJSON.decode(Data(Self.joinedRow.utf8)).objectValue)
        plain.removeValue(forKey: "part")
        let unjoined = try RepoRecord(persisted: plain, defaultCollection: TrackerCollection.entry.nsid, did: Self.did)
        #expect(unjoined.part == nil)
        #expect(!(try sortedJSON(unjoined)).contains(#""part""#))
        // A part that isn't an object is nil.
        plain["part"] = .null
        #expect(try RepoRecord(persisted: plain, defaultCollection: TrackerCollection.entry.nsid, did: Self.did).part == nil)
    }

    @Test func joinedPartWithoutURI() throws {
        // A JS optimistic part has no uri: rebuilt in its space with the DID.
        let json = #"{"rkey":"3e","space":"\#(Self.personal)","value":{"fields":[]},"entryFields":null}"#
        let part = try decode(JoinedPart.self, json, did: Self.did)
        #expect(part.uri == "\(Self.personal)/did:plc:me/to.atpota.tracker.entryPart/3e")
        #expect(part.entryFields == nil)
        #expect(throws: DecodingError.self) { try decode(JoinedPart.self, json) }
        let missing = try decode(JoinedPart.self, #"{"uri":"\#(Self.personal)/did:plc:me/to.atpota.tracker.entryPart/3e","space":"\#(Self.personal)","value":{}}"#)
        #expect(missing.rkey == "3e")
        #expect(missing.entryFields == nil)
        #expect(try sortedJSON(missing).contains(#""entryFields":null"#))
    }
}

// MARK: - The record and def lenses (K1.2 (b))

extension LensRoundTripTests {
    /// `sortedJSON` of a JSON literal decoded as an untyped value.
    private func sortedLiteral(_ json: String) throws -> String {
        try sortedJSON(try decode(JSONValue.self, json))
    }

    @Test func item1UnknownKeysSurviveATypedEdit() throws {
        let json = #"{"$type":"to.atpota.tracker.number","name":"Run","inputMethod":"value","unit":"km","scale":1,"visibility":"public","createdAt":"2026-10-01T08:00:00.000Z","share":{"enabled":true,"every":3,"trigger":"goal","futureShareKey":7},"goal":{"type":"reach","aggregation":"sum","targetValue":4000,"futureGoalKey":"x"},"futureField":{"a":[1,2,{"b":null}]}}"#
        var t = try decode(TrackerValue.self, json)
        #expect(t.name == "Run")
        #expect(t.unit == "km")
        #expect(t.scale == 1)
        #expect(t.share?.trigger == .goal)
        #expect(t.share?.every == 3)
        #expect(t.goal?.type == .reach)
        #expect(t.goal?.targetValue == 4000)
        #expect(t.goal?.isActive == true)
        #expect(t.lexType == "to.atpota.tracker.number")
        #expect(t.visibility == .public)
        t.unit = "mi"
        let want = try sortedLiteral(json.replacingOccurrences(of: #""unit":"km""#, with: #""unit":"mi""#))
        #expect(try sortedJSON(t) == want)
        for kept in [#""futureField":{"a":[1,2,{"b":null}]}"#, #""futureShareKey":7"#, #""futureGoalKey":"x""#] {
            #expect(try sortedJSON(t).contains(kept))
        }
        // An edit through a nested lens keeps that object's unknown keys.
        t.share?.every = 5
        #expect(t.raw["share"]?.objectValue?["futureShareKey"] == 7)
        #expect(t.share?.every == 5)
    }

    @Test func item2MistypedValue() throws {
        var t = try decode(TrackerValue.self, #"{"name":"x","scale":"2"}"#)
        #expect(t.scale == nil)
        #expect(t.effectiveScale == 0)
        #expect(try sortedJSON(t) == #"{"name":"x","scale":"2"}"#)
        t.scale = 3
        #expect(try sortedJSON(t) == #"{"name":"x","scale":3}"#)
        #expect(t.effectiveScale == 3)
        // clampScale: truncated, held to 0…6.
        #expect(TrackerValue(raw: ["scale": 2.9]).effectiveScale == 2)
        #expect(TrackerValue(raw: ["scale": 9]).effectiveScale == 6)
        #expect(TrackerValue(raw: ["scale": -1]).effectiveScale == 0)
    }

    @Test func item3UnknownEnumValue() throws {
        let t = try decode(TrackerValue.self, #"{"name":"x","inputMethod":"hologram"}"#)
        #expect(t.inputMethod == nil)
        #expect(try sortedJSON(t) == #"{"inputMethod":"hologram","name":"x"}"#)
        #expect(Kinds.goalsForInput(substrate: "number", inputMethod: "hologram") == [.none])
        #expect(t.effectiveInputMethod(.number) == Substrate.number.lexiconDefaultInputMethod)
        #expect(TrackerValue(raw: ["inputMethod": "rating"]).effectiveInputMethod(.number) == .rating)
    }

    @Test func item4ActiveGoalByPresence() throws {
        let unknown = try decode(TrackerValue.self, #"{"goal":{"type":"frobnicate"}}"#)
        #expect(unknown.goal?.type == nil)
        #expect(unknown.goal?.isActive == true)
        #expect(try decode(TrackerValue.self, #"{"goal":{}}"#).goal?.isActive == false)
        #expect(try decode(TrackerValue.self, #"{"goal":{"type":null}}"#).goal?.isActive == false)
        #expect(try decode(TrackerValue.self, #"{"goal":null}"#).goal == nil)
    }

    @Test func item6DatasetEntryHasNoValue() throws {
        let json = #"{"tracker":"T","trackerKind":"dataset","date":"2026-10-20","fields":[{"key":"reps","value":10}],"visibility":"unlisted","createdAt":"N"}"#
        let e = try decode(EntryValue.self, json)
        #expect(!e.hasValueKey)
        #expect(e.value == nil)
        #expect(e.hasFieldsKey)
        #expect(e.fields?.first?.key == "reps")
        #expect(e.fields?.first?.value == 10)
        #expect(e.trackerKind == .dataset)
        #expect(e.substrateOrNumber == .dataset)
        #expect(e.effectiveVisibility == .unlisted)
        #expect(try sortedJSON(e) == (try sortedLiteral(json)))
        #expect(e.raw["value"] == nil)
        // A null value is a key (JS `'value' in`); no trackerKind reads number.
        let nullValue = EntryValue(raw: ["value": .null])
        #expect(nullValue.hasValueKey)
        #expect(nullValue.value == nil)
        #expect(nullValue.substrateOrNumber == .number)
        #expect(EntryValue(raw: ["trackerKind": "bogus"]).substrateOrNumber == .number)
    }

    @Test func item7TypedValue() throws {
        #expect(try decode(EntryValue.self, #"{"value":1.0}"#).value == 1)
        #expect(try decode(EntryValue.self, #"{"value":1.5}"#).value == nil)
        var e = EntryValue()
        e.value = 15
        #expect(e.raw["value"] == .int(15))
    }

    @Test func item8QuickLogWireShape() throws {
        let json = #"{"quickLog":{"items":[{"type":"folder","id":"f1","name":"AM","items":[{"type":"tracker","uri":"at://a/b/c","size":"square"}]},{"uri":"at://x/y/z","size":"full","presetId":"p1"},{"type":"tracker"},"junk"],"removed":["at://r/s/t"]}}"#
        var prefs = try decode(PreferencesValue.self, json)
        let items = try #require(prefs.quickLog?.items)
        #expect(items.count == 2)
        guard case .folder(let folder) = items[0], case .tracker(let tracker) = items[1] else {
            Issue.record("expected a folder then a tracker: \(items)")
            return
        }
        #expect(folder.id == "f1")
        #expect(folder.name == "AM")
        #expect(folder.items?.count == 1)
        #expect(folder.items?.first?.size == .square)
        #expect(tracker.uri == "at://x/y/z")
        #expect(tracker.size == .full)
        #expect(tracker.tap == nil)
        #expect(tracker.legacyPresetId == "p1")
        #expect(tracker.effectiveTap == "p1")
        #expect(prefs.quickLog?.removed == ["at://r/s/t"])
        // The raw array keeps all four until a typed setter writes it.
        #expect(prefs.raw["quickLog"]?.objectValue?["items"]?.arrayValue?.count == 4)
        #expect(try sortedJSON(prefs) == (try sortedLiteral(json)))
        prefs.quickLog?.items = items
        #expect(prefs.raw["quickLog"]?.objectValue?["items"]?.arrayValue?.count == 2)
        // Each item writes back its raw object, `type` included.
        #expect(items[0].json.objectValue?["type"] == "folder")
        #expect(items[1].json.objectValue?["presetId"] == "p1")
        #expect(QuickLogItem(json: ["type": "folder"]) != nil)
        #expect(QuickLogItem(json: ["type": "tracker", "uri": 7]) == nil)
        #expect(QuickLogItem(json: "at://x/y/z") == nil)
        // JS `it.tap ?? it.presetId`, then `if (tap)`: a null tap falls back,
        // an empty one doesn't.
        #expect(QuickLogTrackerItem(raw: ["tap": "done", "presetId": "p1"]).effectiveTap == "done")
        #expect(QuickLogTrackerItem(raw: ["tap": .null, "presetId": "p1"]).effectiveTap == "p1")
        #expect(QuickLogTrackerItem(raw: ["tap": "", "presetId": "p1"]).effectiveTap == nil)
        #expect(QuickLogTrackerItem(raw: [:]).effectiveTap == nil)
    }

    @Test func item9BlobRefs() throws {
        let json = #"{"$type":"blob","ref":{"$link":"bafkreiabc"},"mimeType":"image/jpeg","size":12345}"#
        let blob = try decode(BlobRef.self, json)
        #expect(blob.cid == "bafkreiabc")
        #expect(blob.lexType == "blob")
        #expect(blob.mimeType == "image/jpeg")
        #expect(blob.size == 12345)
        #expect(try sortedJSON(blob) == (try sortedLiteral(json)))
        #expect(try decode(BlobRef.self, #"{"ref":"bafkreixyz"}"#).cid == "bafkreixyz")
        #expect(BlobRef(raw: [:]).cid == nil)
        #expect(BlobRef(raw: ["ref": 7]).cid == nil)
        // Through the records that carry one.
        let image = try decode(EntryImage.self, #"{"image":\#(json),"alt":"Tomatoes"}"#)
        #expect(image.image?.cid == "bafkreiabc")
        #expect(image.alt == "Tomatoes")
        let profile = try decode(ProfileValue.self, #"{"displayName":"Me","description":"Hi","avatar":\#(json)}"#)
        #expect(profile.avatar?.cid == "bafkreiabc")
        #expect(profile.banner == nil)
        #expect(profile.descriptionText == "Hi")
    }

    @Test func item10LinkedByTruthiness() throws {
        #expect(!(try decode(Milestone.self, #"{"id":"m","title":"T","trackerUri":""}"#)).isLinked)
        #expect(try decode(Milestone.self, #"{"id":"m","title":"T","trackerUri":"at://did:plc:me/to.atpota.tracker.number/3k"}"#).isLinked)
        #expect(!Milestone(raw: ["id": "m"]).isLinked)
        #expect(!Milestone(raw: ["trackerUri": .null]).isLinked)
        #expect(Milestone(raw: ["trackerUri": 1]).isLinked)        // truthy, though no string
        #expect(Milestone(raw: ["trackerUri": 1]).trackerUri == nil)
    }

    @Test func item12TypedColor() throws {
        var t = try decode(TrackerValue.self, #"{"name":"x","color":null}"#)
        #expect(t.color == nil)
        #expect(t.has("color"))
        #expect(try sortedJSON(t) == #"{"color":null,"name":"x"}"#)
        t.color = nil
        #expect(try sortedJSON(t) == #"{"name":"x"}"#)
        t.color = "moss"
        #expect(t.raw["color"] == "moss")
    }

    @Test func item13DefaultsAreNotWritten() throws {
        var t = TrackerValue()
        t.name = "Walk"
        #expect(try sortedJSON(t) == #"{"name":"Walk"}"#)
        #expect(t.effectiveVisibility == .unlisted)
        #expect(t.effectiveEngagement == .everyone)
        #expect(t.effectiveScale == 0)
        #expect(t.effectiveFormat == .versus)
        #expect(t.effectiveEntryMode == .generic)
        #expect(t.effectiveFormEntryMode == .generic)
        #expect(t.effectiveResultMode == .derived)
        #expect(!t.isArchived)
        #expect(t.raw.count == 1)
        // A solo game without a mode has none; a stored one wins.
        #expect(TrackerValue(raw: ["format": "solo"]).effectiveResultMode == GameResultMode.none)
        #expect(TrackerValue(raw: ["format": "solo", "resultMode": "manual"]).effectiveResultMode == .manual)
        #expect(TrackerValue(raw: ["archivedAt": "2026-10-20T08:00:00.000Z"]).isArchived)
        #expect(!TrackerValue(raw: ["archivedAt": ""]).isArchived)
        #expect(!TrackerValue(raw: ["archivedAt": .null]).isArchived)
        // The other read defaults, each never written.
        let empty: [any LexiconObject] = [
            EntryValue(), ChallengeValue(), CommentValue(), ShareConfig(), ConnectionConfig(), ConnectionFilter(),
            ScoringRule(), CheckinSchedule(), PreferencesValue(), FieldDef(),
        ]
        for lens in empty { #expect(lens.raw.isEmpty) }
        #expect(EntryValue().effectiveVisibility == .unlisted)
        #expect(ChallengeValue().effectiveVisibility == .public)
        #expect(CommentValue().effectiveVisibility == .public)
        #expect(ShareConfig().effectiveEvery == 1)
        #expect(ShareConfig().effectiveIncludeStreak)
        #expect(!ShareConfig(raw: ["includeStreak": false]).effectiveIncludeStreak)
        #expect(ShareConfig().effectiveTrigger == .cadence)
        #expect(!ShareConfig().effectiveEnabled)
        #expect(ShareConfig(raw: ["enabled": 1]).effectiveEnabled)
        #expect(ConnectionConfig().effectiveMetric == .count)
        #expect(ConnectionConfig().effectiveDateField == "createdAt")
        #expect(ConnectionConfig(raw: ["dateField": ""]).effectiveDateField == "createdAt")
        #expect(ConnectionConfig(raw: ["dateField": "playedTime"]).effectiveDateField == "playedTime")
        #expect(ConnectionFilter().effectiveOp == .eq)
        #expect(ScoringRule().effectiveAggregation == .sum)
        #expect(ScoringRule().effectiveDirection == .high)
        #expect(FieldDef().effectiveType == .number)
        #expect(FieldDef().ownVisibility == .public)
        let schedule = CheckinSchedule(raw: ["kind": "fortnightly", "period": "decade"])
        #expect(schedule.kind == nil)
        #expect(schedule.kindRaw == "fortnightly")
        #expect(schedule.effectiveKind == .anytime)
        #expect(schedule.effectivePeriod == .day)
        #expect(ChallengeTemplate().effectiveEntryMode == .generic)
    }

    @Test func preferencesReadsAreTheJS() {
        // 01 §2.7: not all plain "absent → default".
        let empty = PreferencesValue()
        #expect(empty.effectiveHaptics)
        #expect(empty.effectiveAutoShareEnabled)
        #expect(!empty.effectiveShowStreak)
        #expect(empty.effectiveDefaultVisibility == .unlisted)
        #expect(empty.effectiveDefaultEngagement == .everyone)
        #expect(empty.effectiveHand == .right)
        #expect(empty.effectiveTheme == .system)
        #expect(empty.effectiveScheme == .sky)
        #expect(empty.effectiveUIStyle == .default)
        let set = PreferencesValue(raw: [
            "haptics": false, "autoShareEnabled": false, "showStreak": true, "defaultVisibility": "public",
            "defaultEngagement": "mutuals", "theme": "dark",
        ])
        #expect(!set.effectiveHaptics)
        #expect(!set.effectiveAutoShareEnabled)
        #expect(set.effectiveShowStreak)
        #expect(set.effectiveDefaultVisibility == .public)
        #expect(set.effectiveDefaultEngagement == .mutuals)
        #expect(set.effectiveTheme == .dark)
        // `!== false` and `=== true` are exact: a truthy non-boolean is neither.
        let loose = PreferencesValue(raw: ["haptics": 0, "autoShareEnabled": .null, "showStreak": 1,
                                           "defaultVisibility": "PUBLIC"])
        #expect(loose.effectiveHaptics)
        #expect(loose.effectiveAutoShareEnabled)
        #expect(!loose.effectiveShowStreak)
        #expect(loose.effectiveDefaultVisibility == .unlisted)
    }

    // MARK: Item 14: every lexicon example

    @Test(.enabled(if: LexiconSet.insideRepo(), "outside a repo checkout: no lexicons/ to read"))
    func item14EveryLexiconExample() throws {
        let lexicons = try #require(try LexiconSet.load())
        let examples = LexiconExamples(lexicons: lexicons)
        let encoder = TrackerJSON.encoder
        encoder.outputFormatting.insert(.sortedKeys)
        func check(_ table: LensTable, _ example: JSONObject, _ what: String) throws {
            let data = try encoder.encode(JSONValue.object(example))
            #expect(try table.roundTrip(data) == data, "\(what): \(table.name) round trip")
            for (key, value) in example where key != "$type" || table.props["$type"] != nil {
                guard let prop = table.props[key] else {
                    Issue.record("\(what): \(table.name) has no property for \(key)")
                    continue
                }
                #expect(prop.get(example) == value, "\(what).\(key): the getter")
                #expect(prop.copy(example) == [key: value], "\(what).\(key): the setter")
            }
        }
        var records = 0
        for collection in TrackerCollection.allCases {
            let short = collection.rawValue
            var example = try examples.record(short)
            example["$type"] = .string(collection.nsid)
            let table = try #require(LensTables.record(short))
            try check(table, example, short)
            records += 1
            for (name, _) in dig(lexicons.doc(short), "defs")?.objectValue ?? [:] where name != "main" {
                let def = try examples.def(short, name)
                let defTable = try #require(LensTables.defs[name], "\(short)#\(name): no lens")
                try check(defTable, def, "\(short)#\(name)")
            }
        }
        #expect(records == 25)
    }

    // MARK: Since ddecb23 (items 15–22)

    static let workout = #"{"$type":"to.atpota.tracker.dataset","name":"Running","inputMethod":"form","entryMode":"workout","sport":"run","routes":{"visibility":"public"},"fields":[{"key":"distance","label":"Distance","type":"number","unit":"m","scale":3,"dimension":"distance","unitOverride":"mi"},{"key":"moving","label":"Moving time","type":"duration","unit":"s","scale":0},{"key":"hr","label":"Heart rate","type":"number","unit":"bpm","scale":0,"visibility":"private"}],"metrics":[{"key":"week-distance","label":"This week","basis":"field","field":"distance","aggregation":"sum","period":"week","goal":{"type":"reach","targetValue":20000000,"direction":"increase"}},{"key":"pace","label":"Pace","basis":"ratio","field":"moving","over":"distance","aggregation":"mean","period":"month"}],"visibility":"public","createdAt":"2026-10-01T08:00:00.000Z"}"#

    @Test func item15AWorkoutTracker() throws {
        var t = try decode(TrackerValue.self, Self.workout)
        #expect(t.formEntryMode == .workout)
        #expect(t.effectiveFormEntryMode == .workout)
        #expect(t.entryMode == nil)                 // the game's getter doesn't know "workout"
        #expect(t.effectiveEntryMode == .generic)
        #expect(t.entryModeRaw == "workout")
        #expect(t.sport == .run)
        #expect(t.sportRaw == "run")
        #expect(t.routes?.visibility == .public)
        #expect(t.fields?[0].dimension == .distance)
        #expect(t.fields?[0].unitOverride == "mi")
        #expect(t.fields?[0].ownVisibility == .public)
        #expect(t.fields?[1].effectiveType == .duration)
        #expect(t.fields?[2].visibility == .private)
        #expect(t.metrics?.count == 2)
        #expect(t.metrics?[1].basis == .ratio)
        #expect(t.metrics?[1].over == "distance")
        #expect(t.metrics?[1].aggregation == .mean)
        #expect(t.metrics?[1].period == .month)
        #expect(t.metrics?[0].goal?.targetValue == 20000000)
        #expect(t.metrics?[0].goal?.direction == .increase)
        #expect(try sortedJSON(t) == (try sortedLiteral(Self.workout)))
        t.sport = .ride
        #expect(try sortedJSON(t) == (try sortedLiteral(Self.workout.replacingOccurrences(of: #""sport":"run""#, with: #""sport":"ride""#))))
        // The two entryMode readings write the same key.
        t.entryMode = .cricket
        #expect(t.raw["entryMode"] == "cricket")
        #expect(t.formEntryMode == nil)
        t.formEntryMode = .workout
        #expect(t.raw["entryMode"] == "workout")
    }

    @Test func item16UnknownPhase8StringsStay() throws {
        let json = Self.workout
            .replacingOccurrences(of: #""sport":"run""#, with: #""sport":"kayak""#)
            .replacingOccurrences(of: #""entryMode":"workout""#, with: #""entryMode":"relay""#)
            .replacingOccurrences(of: #""routes":{"visibility":"public"}"#, with: #""routes":{"visibility":"friends"}"#)
            .replacingOccurrences(of: #""unitOverride":"mi"}"#, with: #""unitOverride":"mi","visibility":"secret"}"#)
            .replacingOccurrences(of: #""dimension":"distance""#, with: #""dimension":"luminance""#)
        let t = try decode(TrackerValue.self, json)
        #expect(t.sport == nil)
        #expect(t.sportRaw == "kayak")
        #expect(t.formEntryMode == nil)
        #expect(t.effectiveFormEntryMode == .generic)
        #expect(t.entryModeRaw == "relay")
        #expect(t.routes?.visibility == nil)
        #expect(t.routes?.visibilityRaw == "friends")
        let field = try #require(t.fields?.first)
        #expect(field.visibility == nil)
        #expect(field.visibilityRaw == "secret")
        #expect(field.ownVisibility == .public)
        #expect(field.dimension == nil)
        #expect(field.dimensionRaw == "luminance")
        #expect(try sortedJSON(t) == (try sortedLiteral(json)))
        for raw in ["kayak", "relay", "friends", "secret", "luminance"] {
            #expect(try sortedJSON(t).contains(#""\#(raw)""#))
        }
        // The other raw readers.
        let metric = MetricDef(raw: ["basis": "median", "aggregation": "p90", "period": "fortnight"])
        #expect(metric.basis == nil && metric.basisRaw == "median")
        #expect(metric.aggregation == nil && metric.aggregationRaw == "p90")
        #expect(metric.period == nil && metric.periodRaw == "fortnight")
        #expect(TrackerValue(raw: ["dimension": "luminance"]).dimensionRaw == "luminance")
        #expect(RollupDef(raw: ["dimension": "luminance"]).dimensionRaw == "luminance")
        #expect(PreferencesValue(raw: ["units": "nautical"]).unitsRaw == "nautical")
    }

    @Test func item17AMeasuredNumberTracker() throws {
        let json = #"{"$type":"to.atpota.tracker.number","name":"Water","inputMethod":"value","unit":"ml","scale":1,"dimension":"volume","unitOverride":"fl oz","createdAt":"N"}"#
        let t = try decode(TrackerValue.self, json)
        #expect(t.dimension == .volume)
        #expect(t.unitOverride == "fl oz")
        #expect(MeasureUnit(rawValue: try #require(t.unitOverride)) == .flOz)
        #expect(t.effectiveScale == 1)
        #expect(try sortedJSON(t) == (try sortedLiteral(json)))
        let fahrenheit = try decode(TrackerValue.self, json.replacingOccurrences(of: "fl oz", with: "°F"))
        #expect(fahrenheit.unitOverride == "\u{00B0}F")
        #expect(Array(try #require(fahrenheit.unitOverride).utf8) == [0xC2, 0xB0, 0x46])
        #expect(MeasureUnit(rawValue: "\u{00B0}F") == .fahrenheit)
        let bytes = Array(try sortedJSON(fahrenheit).utf8)
        #expect(bytes.firstRange(of: [0x22, 0xC2, 0xB0, 0x46, 0x22]) != nil)
    }

    /// Item 18: the joined row's entry with its two public values and a
    /// public route.
    static let importedEntry = #"{"$type":"to.atpota.tracker.entry","tracker":"at://did:plc:me/to.atpota.tracker.dataset/3kdat","trackerKind":"dataset","date":"2026-10-20","startedAt":"2026-10-20T07:00:00.000Z","endedAt":"2026-10-20T07:52:10.000Z","fields":[{"key":"distance","value":10200000},{"key":"moving","value":3130}],"route":{"polyline":"kviyHviWkCbkB{JkjC","trimmed":500},"visibility":"public","auto":true,"createdAt":"2026-10-20T07:00:00.000Z"}"#

    @Test func item18AnImportedWorkoutEntry() throws {
        let e = try decode(EntryValue.self, Self.importedEntry)
        #expect(e.route?.polyline == "kviyHviWkCbkB{JkjC")
        #expect(e.route?.trimmed == 500)
        #expect(e.auto == true)
        #expect(e.backfill == nil)
        #expect(!e.hasValueKey)
        #expect(e.hasFieldsKey)
        #expect(e.fields?.map(\.key) == ["distance", "moving"])
        #expect(e.startedAt == "2026-10-20T07:00:00.000Z")
        #expect(e.endedAt == "2026-10-20T07:52:10.000Z")
        #expect(try sortedJSON(e) == (try sortedLiteral(Self.importedEntry)))
        let emptyFields = Self.importedEntry.replacingOccurrences(
            of: #""fields":[{"key":"distance","value":10200000},{"key":"moving","value":3130}]"#, with: #""fields":[]"#)
        let empty = try decode(EntryValue.self, emptyFields)
        #expect(empty.fields == [])
        #expect(empty.hasFieldsKey)
        #expect(try sortedJSON(empty).contains(#""fields":[]"#))
        #expect(try sortedJSON(empty) == (try sortedLiteral(emptyFields)))
    }

    static let newPart = #"{"$type":"to.atpota.tracker.entryPart","entry":"at://did:plc:me/to.atpota.tracker.entry/3mycljfew222b","tracker":"at://did:plc:me/to.atpota.tracker.dataset/3kdat","fields":[{"key":"hr","value":152}],"route":{"polyline":"kviyHviWkCbkB{JkjC"},"createdAt":"2026-10-20T08:00:00.000Z"}"#

    @Test func item19TheEntryPart() throws {
        let part = try decode(EntryPartValue.self, Self.newPart)
        #expect(part.entry == "at://did:plc:me/to.atpota.tracker.entry/3mycljfew222b")
        #expect(part.tracker == "at://did:plc:me/to.atpota.tracker.dataset/3kdat")
        #expect(part.fields?.first?.key == "hr")
        #expect(part.fields?.first?.value == 152)
        #expect(part.route?.polyline == "kviyHviWkCbkB{JkjC")
        #expect(part.route?.trimmed == nil)
        #expect(part.updatedAt == nil)
        #expect(try sortedJSON(part) == (try sortedLiteral(Self.newPart)))
        #expect(EntryPartValue.collection.nsid == "to.atpota.tracker.entryPart")
        #expect(EntryPartValue.collection == .entryPart)

        let routeOnlyJSON = Self.newPart.replacingOccurrences(of: #"[{"key":"hr","value":152}]"#, with: "[]")
        let routeOnly = try decode(EntryPartValue.self, routeOnlyJSON)
        #expect(routeOnly.fields == [])
        #expect(try sortedJSON(routeOnly) == (try sortedLiteral(routeOnlyJSON)))

        let editedJSON = Self.newPart
            .replacingOccurrences(of: #""value":152"#, with: #""value":150"#)
            .replacingOccurrences(of: #""createdAt":"2026-10-20T08:00:00.000Z"}"#,
                                  with: #""createdAt":"2026-10-20T08:00:00.000Z","updatedAt":"2026-10-21T09:00:00.000Z"}"#)
        let edited = try decode(EntryPartValue.self, editedJSON)
        #expect(edited.fields?.first?.value == 150)
        #expect(edited.updatedAt == "2026-10-21T09:00:00.000Z")
        #expect(edited.createdAt == "2026-10-20T08:00:00.000Z")
        #expect(try sortedJSON(edited) == (try sortedLiteral(editedJSON)))
        // The edit through the lens gives the same record.
        var lensEdit = part
        lensEdit.fields?[0].value = 150
        lensEdit.updatedAt = "2026-10-21T09:00:00.000Z"
        #expect(lensEdit == edited)
    }

    @Test func item20TheFolderPart() throws {
        let json = #"{"$type":"to.atpota.tracker.folderPart","folder":"at://did:plc:me/to.atpota.tracker.folder/3kfol","members":["at://did:plc:me/to.atpota.tracker.number/3kpub","at://did:plc:me/space/to.atpota.tracker.personal/self/did:plc:me/to.atpota.tracker.number/3knum","at://did:plc:me/to.atpota.tracker.challenge/3kch"],"createdAt":"2026-10-20T08:00:00.000Z","updatedAt":"2026-10-20T08:00:00.000Z"}"#
        let part = try decode(FolderPartValue.self, json)
        #expect(part.folder == "at://did:plc:me/to.atpota.tracker.folder/3kfol")
        #expect(part.members?.count == 3)
        #expect(SpaceURI.isSpace(try #require(part.members?[1])))
        #expect(!SpaceURI.isSpace(try #require(part.members?[0])))
        #expect(part.createdAt == part.updatedAt)
        #expect(try sortedJSON(part) == (try sortedLiteral(json)))
        #expect(FolderPartValue.collection.nsid == "to.atpota.tracker.folderPart")
    }

    @Test func item21TheJoinedRowTyped() throws {
        let object = try #require(try TrackerJSON.decode(Data(Self.joinedRow.utf8)).objectValue)
        let row = try RepoRecord(persisted: object, defaultCollection: TrackerCollection.entry.nsid, did: Self.did)
        #expect(row.entry.fields?.count == 3)
        #expect(row.entry.fields?.map(\.key) == ["distance", "moving", "hr"])
        #expect(row.entry.trackerKind == .dataset)
        #expect(row.entry.auto == true)
        let part = try #require(row.part)
        #expect(part.lens.route?.polyline == "kviyHviWkCbkB{JkjC")
        #expect(part.lens.route?.trimmed == nil)
        #expect(part.lens.fields?.first?.value == 152)
        #expect(part.record.entryPart.entry == row.uri)
        #expect(part.entryFields?.compactMap { FieldValue(json: $0)?.key } == ["distance", "moving"])
    }

    @Test func item22TemplatesAndPreferences() throws {
        let json = #"{"inputMethod":"form","entryMode":"workout","sport":"ride","dimension":"distance","fields":[{"key":"distance","label":"Distance","type":"number","unit":"m","scale":3,"dimension":"distance"}]}"#
        let template = try decode(ChallengeTemplate.self, json)
        #expect(template.inputMethod == .form)
        #expect(template.entryMode == .workout)
        #expect(template.effectiveEntryMode == .workout)
        #expect(template.sport == .ride)
        #expect(template.dimension == .distance)
        #expect(template.fields?[0].dimension == .distance)
        #expect(try sortedJSON(template) == (try sortedLiteral(json)))
        #expect(ChallengeTemplate.templateKeys == ["inputMethod", "unit", "scale", "dimension", "rating", "vocabulary",
                                                  "categories", "fields", "rollups", "milestones"])
        let challenge = try decode(ChallengeValue.self, #"{"name":"Easy rides","substrate":"dataset","template":\#(json)}"#)
        #expect(challenge.template?.sport == .ride)
        #expect(challenge.substrate == .dataset)

        #expect(try decode(PreferencesValue.self, #"{"units":"imperial"}"#).units == .imperial)
        #expect(try decode(PreferencesValue.self, #"{"units":"metric"}"#).units == .metric)
        let nautical = try decode(PreferencesValue.self, #"{"units":"nautical"}"#)
        #expect(nautical.units == nil)
        #expect(nautical.unitsRaw == "nautical")
        #expect(try sortedJSON(nautical) == #"{"units":"nautical"}"#)
        let absent = try decode(PreferencesValue.self, #"{"theme":"dark"}"#)
        #expect(absent.units == nil)
        #expect(try sortedJSON(absent) == #"{"theme":"dark"}"#)
    }

    // MARK: Since 42a9fe7 (item 23: P9.2, P9.3, D-30)

    /// Item 23: a list tracker whose goal is `goalForm.goalFromForm`'s print
    /// (Node 22, `TZ=Europe/London`): 24 books by 31 December, counted from
    /// 1 January, two checkpoints (the form orders them toward the target).
    static let plannedBooks = #"{"$type":"to.atpota.tracker.list","name":"Books","inputMethod":"note","visibility":"public","createdAt":"2026-01-01T09:00:00.000Z","goal":{"type":"reach","basis":"count","targetValue":24,"deadline":"2026-12-31T12:00:00.000Z","checkpoints":[{"value":6},{"value":12,"date":"2026-06-30T12:00:00.000Z","name":"Halfway"}],"countFrom":"start","startDate":"2026-01-01T12:00:00.000Z"}}"#

    @Test func item23AGoalWithAPlan() throws {
        var t = try decode(TrackerValue.self, Self.plannedBooks)
        let goal = try #require(t.goal)
        #expect(goal.type == .reach && goal.basis == .count && goal.targetValue == 24)
        #expect(goal.deadline == "2026-12-31T12:00:00.000Z")
        #expect(goal.startDate == "2026-01-01T12:00:00.000Z")
        #expect(goal.countFrom == .start)
        #expect(goal.countFromRaw == "start")
        let cps = try #require(goal.checkpoints)
        #expect(cps.count == 2)
        #expect(cps[0].value == 6 && cps[0].date == nil && cps[0].name == nil)
        #expect(cps[0].raw == ["value": 6])
        #expect(cps[1].value == 12)
        #expect(cps[1].date == "2026-06-30T12:00:00.000Z")
        #expect(cps[1].name == "Halfway")
        #expect(try sortedJSON(t) == (try sortedLiteral(Self.plannedBooks)))
        // An edit through the nested lenses changes one key.
        t.goal?.checkpoints?[1].name = "Half"
        #expect(try sortedJSON(t) == (try sortedLiteral(Self.plannedBooks.replacingOccurrences(of: "Halfway", with: "Half"))))
        // Removing countFrom removes the key (absent reads all), never null.
        t.goal?.countFrom = nil
        #expect(t.goal?.has("countFrom") == false)
        #expect(t.goal?.countFromRaw == nil)
        #expect(t.goal?.startDate == "2026-01-01T12:00:00.000Z")
        t.goal?.countFrom = .all
        #expect(t.goal?.raw["countFrom"] == "all")
    }

    @Test func item23UnknownPlanValuesStay() throws {
        let json = Self.plannedBooks
            .replacingOccurrences(of: #""countFrom":"start""#, with: #""countFrom":"since""#)
            .replacingOccurrences(of: #"{"value":6}"#, with: #"{"value":"6","futureCheckpointKey":true}"#)
            .replacingOccurrences(of: #""startDate":"2026-01-01T12:00:00.000Z""#, with: #""startDate":20260101"#)
        let t = try decode(TrackerValue.self, json)
        let goal = try #require(t.goal)
        #expect(goal.countFrom == nil)
        #expect(goal.countFromRaw == "since")
        #expect(goal.startDate == nil)
        #expect(goal.raw["startDate"] == 20260101)
        let first = try #require(goal.checkpoints?.first)
        #expect(first.value == nil)
        #expect(first.raw["value"] == "6")
        #expect(first.raw["futureCheckpointKey"] == true)
        #expect(try sortedJSON(t) == (try sortedLiteral(json)))
        for kept in [#""countFrom":"since""#, #""value":"6""#, #""futureCheckpointKey":true"#, #""startDate":20260101"#] {
            #expect(try sortedJSON(t).contains(kept))
        }
        // A non-object checkpoint reads as none, and stays until a typed set.
        var odd = try decode(Goal.self, #"{"type":"reach","checkpoints":[{"value":3},"x",null]}"#)
        #expect(odd.checkpoints?.map(\.value) == [3])
        #expect(odd.raw["checkpoints"]?.arrayValue?.count == 3)
        let typed = odd.checkpoints
        odd.checkpoints = typed
        #expect(odd.raw["checkpoints"] == [["value": 3]])
        // The challenge's #goal declares none of the three: the one lens reads nil.
        let challenge = try decode(ChallengeValue.self, #"{"name":"Read","substrate":"list","goal":{"type":"reach","basis":"count","targetValue":12}}"#)
        #expect(challenge.goal?.startDate == nil && challenge.goal?.countFrom == nil && challenge.goal?.checkpoints == nil)
        #expect(GoalCountFrom.allCases.map(\.rawValue) == ["all", "start"])
    }

    // MARK: The other lenses

    @Test func checkinsAndOccurrences() throws {
        let json = #"{"$type":"to.atpota.tracker.checkins","checkins":[{"id":"morning","name":"Morning","trackers":["at://did:plc:me/to.atpota.tracker.number/3k"],"schedule":{"kind":"times","days":[1,2,3,4,5]},"paused":false,"pauses":[{"start":"2026-10-01T08:00:00.000Z"}]},{"id":"evening","name":"Evening","trackers":[],"schedule":{"kind":"count","count":2,"period":"week"}}],"pausedUntil":"2026-11-01T00:00:00.000Z","createdAt":"N"}"#
        let checkins = try decode(CheckinsValue.self, json)
        let defs = try #require(checkins.checkins)
        #expect(defs.map(\.id) == ["morning", "evening"])
        #expect(defs[0].schedule?.kind == .times)
        #expect(defs[0].schedule?.days == [1, 2, 3, 4, 5])
        #expect(defs[0].pauses?.first?.end == nil)
        #expect(defs[1].schedule?.effectivePeriod == .week)
        #expect(defs[1].schedule?.count == 2)
        #expect(checkins.pausedUntil == "2026-11-01T00:00:00.000Z")
        #expect(try sortedJSON(checkins) == (try sortedLiteral(json)))
        let occurrence = try decode(CheckinOccurrenceValue.self, #"{"checkin":"morning","date":"2026-10-20","n":1,"answered":[],"skipped":[],"startedAt":"S","createdAt":"S"}"#)
        #expect(occurrence.n == 1)
        #expect(occurrence.answered == [])
        #expect(occurrence.entries == nil)
    }

    @Test func socialAndReportLenses() throws {
        let folder = try decode(FolderValue.self, #"{"name":"Body","description":"d","members":["a",7,"b"],"visibility":"public"}"#)
        #expect(folder.members == ["a", "b"])                  // non-strings drop on the typed read
        #expect(folder.raw["members"]?.arrayValue?.count == 3)  // and stay in raw
        #expect(folder.descriptionText == "d")
        let widget = try decode(DashboardWidgetValue.self, #"{"dashboard":"D","tracker":"T","type":"distribution","config":{"rangeDays":30,"period":"week","basis":"field","fieldKey":"reps"}}"#)
        #expect(widget.type == .distribution)
        #expect(widget.config?.basis == .field)
        #expect(widget.config?.fieldKey == "reps")
        #expect(widget.config?.period == .week)
        let comment = try decode(CommentValue.self, #"{"subject":"S","subjectCollection":"to.atpota.tracker.entry"}"#)
        #expect(comment.text == "")
        let participant = try decode(ChallengeParticipantValue.self, #"{"challenge":"C","tracker":"T","trackerKind":"game","joinedVia":"clone"}"#)
        #expect(participant.trackerKind == .game)   // decoded leniently (01 §2.11 item 2)
        #expect(participant.joinedVia == .clone)
        var timer = TimerValue()
        timer.tracker = "T"
        timer.startedAt = "S"
        timer.createdAt = "S"
        timer.stampType()
        #expect(try sortedJSON(timer) == #"{"$type":"to.atpota.tracker.timer","createdAt":"S","startedAt":"S","tracker":"T"}"#)
    }

    @Test func healthLink() throws {
        // C-8's off-lexicon key; 20 §10 (with the K1.2 follow-up: seven
        // aggregations and `HealthCategoryMap`).
        let json = #"{"name":"Steps","health":{"metric":"steps","direction":"read","aggregation":"count","unit":"count","publish":true,"publishFrom":"2026-10-20","categoryMap":[{"category":"Run","activity":"running"}],"linkedAt":"L","futureHealthKey":1}}"#
        let t = try decode(TrackerValue.self, json)
        let link = try #require(t.health)
        #expect(link.metric == "steps")
        #expect(link.direction == .read)
        #expect(link.aggregation == .count)
        #expect(link.aggregationRaw == "count")
        #expect(link.publish == true)
        #expect(link.publishFrom == "2026-10-20")
        #expect(link.categoryMap?.count == 1)
        #expect(link.categoryMap?.first?.category == "Run")
        #expect(link.categoryMap?.first?.activity == "running")
        #expect(link.categoryMap?.first?.sport == nil)        // an activity this build doesn't know
        #expect(link.categoryMap?.first?.isMindful == false)
        #expect(link.linkedAt == "L")
        #expect(link.backfilledAt == nil)
        #expect(try sortedJSON(t) == (try sortedLiteral(json)))
        #expect(HealthLinkDirection.allCases.map(\.rawValue) == ["read", "write", "both"])
        #expect(HealthAggregation.allCases.count == 7)
        #expect(HealthAggregation.allCases.map(\.rawValue) == ["sum", "mean", "latest", "min", "max", "count", "any"])

        // A sport id and mindful read typed; an unknown aggregation stays raw.
        let mapped = try decode(TrackerValue.self, #"{"name":"Training","health":{"metric":"workout","aggregation":"median","categoryMap":[{"category":"Run","activity":"run"},{"category":"Calm","activity":"mindful"},{"category":"Yoga"}]}}"#)
        let categories = try #require(mapped.health?.categoryMap)
        #expect(categories.map(\.sport) == [.run, nil, nil])
        #expect(categories.map(\.isMindful) == [false, true, false])
        #expect(mapped.health?.aggregation == nil)
        #expect(mapped.health?.aggregationRaw == "median")
        var edited = try #require(mapped.health)
        edited.aggregation = .any
        edited.categoryMap = [HealthCategoryMap(raw: ["category": "Ride", "activity": "ride"])]
        #expect(edited.raw["aggregation"] == "any")
        #expect(edited.categoryMap?.first?.sport == .ride)
    }
}
