import Foundation
import Testing
import TrackerKit

/// 01 §6.13: what a lens keeps through a read, an edit and a write.
///
/// First the lens infrastructure (00 §3.2 to §3.4, 01 §4.3 and §4.4), tried
/// through small lenses written the way the record lenses are, and the
/// `RepoRecord` envelope: §6.13's rows 5, 7, 11 and 12, and 1, 2, 3 and 13
/// at that level, and its rows about the shared defs (4, 9 and 10). Then,
/// at the end, the fourteen rows with the record lenses themselves.
@Suite struct LensRoundTripTests {
    // MARK: Lenses written as 01 §4.3 writes them

    struct Probe: LexiconObject {
        var raw: JSONObject
        init(raw: JSONObject) { self.raw = raw }

        var name: String { get { read("name") ?? "" } set { write("name", newValue) } }
        var unit: String? { get { read("unit") } set { write("unit", newValue) } }
        var color: String? { get { read("color") } set { write("color", newValue) } }
        var scale: Int? { get { read("scale") } set { write("scale", newValue) } }
        var value: Int? { get { read("value") } set { write("value", newValue) } }
        var ratio: Double? { get { read("ratio") } set { write("ratio", newValue) } }
        var done: Bool? { get { read("done") } set { write("done", newValue) } }
        var substrate: Substrate? { get { read("substrate") } set { write("substrate", newValue) } }
        var members: [String]? { get { read("members") } set { write("members", newValue) } }
        var goal: ProbeGoal? { get { read("goal") } set { write("goal", newValue) } }
        var steps: [ProbeGoal]? { get { read("steps") } set { write("steps", newValue) } }
        var extra: JSONValue? { get { read("extra") } set { write("extra", newValue) } }
    }

    struct ProbeGoal: LexiconObject {
        var raw: JSONObject
        init(raw: JSONObject) { self.raw = raw }

        var type: String? { get { read("type") } set { write("type", newValue) } }
        var targetValue: Int? { get { read("targetValue") } set { write("targetValue", newValue) } }
    }

    struct ProbeFolder: LexiconRecord {
        static let collection = TrackerCollection.folder
        var raw: JSONObject
        init(raw: JSONObject) { self.raw = raw }

        var name: String { get { read("name") ?? "" } set { write("name", newValue) } }
    }

    private static func decode<T: Decodable>(_ json: String, as type: T.Type = T.self) throws -> T {
        try TrackerJSON.decoder.decode(T.self, from: Data(json.utf8))
    }

    /// The JSON of a lens, the same bytes for the same value.
    private static func text(_ lens: some LexiconObject) throws -> String {
        String(decoding: try TrackerJSON.encode(lens.json), as: UTF8.self)
    }

    private static func object(_ json: String) throws -> JSONObject {
        try #require(try TrackerJSON.decode(Data(json.utf8)).objectValue)
    }

    /// 01 §6.13 test 1's record.
    private static let run = #"{"$type":"to.atpota.tracker.number","name":"Run","inputMethod":"value","unit":"km","scale":1,"visibility":"public","createdAt":"2026-10-01T08:00:00.000Z","share":{"enabled":true,"every":3,"trigger":"goal","futureShareKey":7},"goal":{"type":"reach","aggregation":"sum","targetValue":4000,"futureGoalKey":"x"},"futureField":{"a":[1,2,{"b":null}]}}"#

    // MARK: What survives

    /// 01 §6.13 test 1: keys the lens does not know, at the top and inside a
    /// nested object, survive an edit of another key.
    @Test func unknownKeysSurviveAnEdit() throws {
        var probe = try Self.decode(Self.run, as: Probe.self)
        #expect(probe.name == "Run")
        #expect(probe.unit == "km")
        #expect(probe.scale == 1)
        #expect(probe.goal?.type == "reach")
        #expect(probe.goal?.targetValue == 4000)

        probe.unit = "mi"
        var want = try Self.object(Self.run)
        want["unit"] = "mi"
        #expect(probe.raw == want)
        #expect(try Self.text(probe) == String(decoding: try TrackerJSON.encode(.object(want)), as: UTF8.self))
        // And through Codable, with the keys sorted.
        let encoder = TrackerJSON.encoder
        encoder.outputFormatting.insert(.sortedKeys)
        #expect(try encoder.encode(probe) == encoder.encode(JSONValue.object(want)))

        // An edit inside the nested object keeps what is beside it there.
        var goal = try #require(probe.goal)
        goal.targetValue = 5000
        probe.goal = goal
        #expect(probe.raw["goal"] == ["type": "reach", "aggregation": "sum", "targetValue": 5000, "futureGoalKey": "x"])
        #expect(probe.raw["futureField"] == ["a": [1, 2, ["b": .null]]])
        #expect(probe.raw["share"]?.objectValue?["futureShareKey"] == 7)
    }

    /// 01 §6.13 test 2: a value of the wrong kind reads as nil and stays.
    @Test func aMistypedValueReadsAsNilAndStays() throws {
        var probe = try Self.decode(#"{"name":"Run","scale":"2"}"#, as: Probe.self)
        #expect(probe.scale == nil)
        #expect(Scale.clamp(probe.raw["scale"]) == 0)                 // clampScale("2") is 0, not 2
        #expect(try Self.text(probe) == #"{"name":"Run","scale":"2"}"#)
        probe.scale = 3
        #expect(try Self.text(probe) == #"{"name":"Run","scale":3}"#)
    }

    /// 01 §6.13 test 3: an enum value this app does not know.
    @Test func anUnknownEnumValueReadsAsNilAndStays() throws {
        var probe = try Self.decode(#"{"substrate":"hologram"}"#, as: Probe.self)
        #expect(probe.substrate == nil)
        #expect(probe.has("substrate"))
        #expect(try Self.text(probe) == #"{"substrate":"hologram"}"#)
        probe.substrate = .game
        #expect(probe.substrate == .game)
        #expect(try Self.text(probe) == #"{"substrate":"game"}"#)
    }

    /// 01 §6.13 test 5: removing a key removes it. It is not `{}` and not
    /// `null`.
    @Test func removalIsNotEmpty() throws {
        let probe = try Self.decode(Self.run, as: Probe.self)
        let merged = probe.merged(with: RecordPatch([:], removing: ["goal"]))
        #expect(merged.raw["goal"] == nil)
        #expect(!merged.has("goal"))
        #expect(merged.goal == nil)
        var want = try Self.object(Self.run)
        want.removeValue(forKey: "goal")
        #expect(merged.raw == want)

        var patch = RecordPatch()
        patch.set("goal", nil as ProbeGoal?)
        #expect(probe.merged(with: patch) == merged)
        #expect(patch.touches("goal"))
        #expect(!patch.touches("name"))
        #expect(probe.merged(with: ["goal": .remove]) == merged)
        #expect(probe.raw["goal"] != nil)                             // the lens merged from is untouched
    }

    /// 01 §6.13 test 7: `1.0` is the Int 1 and is written `1`; `1.5` stays a
    /// double, and no Int is read from it.
    @Test func integersStayIntegers() throws {
        for decode in [{ try Self.decode($0, as: Probe.self) }, { Probe(raw: try Self.object($0)) }] as [(String) throws -> Probe] {
            let whole = try decode(#"{"value":1.0}"#)
            #expect(whole.raw["value"] == .int(1))
            #expect(whole.value == 1)
            #expect(try Self.text(whole) == #"{"value":1}"#)
            let encoder = TrackerJSON.encoder
            #expect(String(decoding: try encoder.encode(whole), as: UTF8.self) == #"{"value":1}"#)

            let half = try decode(#"{"value":1.5}"#)
            #expect(half.raw["value"] == .double(1.5))
            #expect(half.value == nil)
            #expect(half.read("value", as: Double.self) == 1.5)
            #expect(try Self.text(half) == #"{"value":1.5}"#)
            #expect(String(decoding: try encoder.encode(half), as: UTF8.self) == #"{"value":1.5}"#)
        }
    }

    /// 01 §6.13 test 12: a `null` is kept; reading it gives nil; writing nil
    /// removes the key.
    @Test func nullIsKept() throws {
        var probe = try Self.decode(#"{"name":"x","color":null}"#, as: Probe.self)
        #expect(probe.raw == ["name": "x", "color": .null])
        #expect(probe.color == nil)
        #expect(probe.has("color"))
        #expect(probe.extra == nil)
        #expect(probe.read("color", as: JSONValue.self) == .null)
        #expect(try Self.text(probe) == #"{"color":null,"name":"x"}"#)
        #expect(String(decoding: try TrackerJSON.encoder.encode(probe), as: UTF8.self).contains(#""color":null"#))
        probe.write("color", nil as String?)
        #expect(!probe.has("color"))
        #expect(try Self.text(probe) == #"{"name":"x"}"#)
    }

    /// 01 §6.13 test 13, for any lens: nothing is written that was not set.
    @Test func defaultsAreNotWritten() throws {
        var probe = Probe()
        #expect(probe.raw.isEmpty)
        #expect(probe.name == "")                                     // a fallback is a reading, not a write
        probe.name = "Run"
        #expect(try Self.text(probe) == #"{"name":"Run"}"#)
        #expect(String(decoding: try TrackerJSON.encoder.encode(probe), as: UTF8.self) == #"{"name":"Run"}"#)
    }

    // MARK: Lenient reads

    /// A value of the wrong kind is nil for every type, and nothing traps,
    /// whatever the number.
    @Test func aReadNeverFailsOrTraps() {
        let values: [JSONValue] = [
            .null, true, false, 0, 1, -1, .int(.max), .int(.min), 1.5, .double(1e300), .double(-1e300), .double(.nan), .double(.infinity),
            .double(-.infinity), .double(-0.0), .double(9.223372036854775807e18), .double(-9.223372036854775808e18), "", "2", "true", "null",
            [], [1, "a", .null], [:], ["type": "reach"], ["a": ["b": [1]]],
        ]
        for value in values {
            let probe = Probe(raw: [
                "name": value, "unit": value, "scale": value, "ratio": value, "done": value, "substrate": value, "members": value,
                "goal": value, "steps": value, "extra": value,
            ])
            #expect(probe.name == (value.stringValue ?? ""))
            #expect(probe.unit == value.stringValue)
            #expect(probe.scale == value.intValue)
            #expect(probe.ratio?.bitPattern == value.doubleValue?.bitPattern)
            #expect(probe.done == value.boolValue)
            #expect(probe.substrate == nil)
            #expect((probe.members != nil) == (value.arrayValue != nil))
            #expect((probe.goal != nil) == (value.objectValue != nil))
            #expect((probe.steps != nil) == (value.arrayValue != nil))
            #expect(probe.extra.map(Self.bits) == Self.bits(value))
            #expect(probe.raw.count == 10)                             // reading changes nothing
        }
    }

    /// A value in a form that tells NaN from NaN and 0 from -0, which `==`
    /// does not.
    private static func bits(_ value: JSONValue) -> String {
        if case .double(let number) = value { "double \(number.bitPattern)" } else { "\(value)" }
    }

    @Test func eachTypeReadsItsOwnKind() {
        #expect(String(json: "x") == "x")
        #expect(String(json: 2) == nil)                               // a number is not its digits
        #expect(String(json: .null) == nil)
        #expect(Bool(json: true) == true)
        #expect(Bool(json: 1) == nil)                                 // no JS truthiness here
        #expect(Bool(json: "true") == nil)
        #expect(Int(json: 7) == 7)
        #expect(Int(json: .double(7)) == 7)
        #expect(Int(json: 7.5) == nil)
        #expect(Int(json: "7") == nil)
        #expect(Int(json: true) == nil)
        #expect(Int(json: .double(1e19)) == nil)
        #expect(Double(json: 7) == 7)
        #expect(Double(json: 7.5) == 7.5)
        #expect(Double(json: "7.5") == nil)
        #expect(JSONValue(json: .null) == .null)
        #expect([String](json: ["a", "b"]) == ["a", "b"])
        #expect([String](json: "a") == nil)
        #expect([String](json: [:]) == nil)
        #expect([[Int]](json: [[1, 2], [3], "x", [4, "y"]]) == [[1, 2], [3], [4]])
        #expect(ProbeGoal(json: ["type": "streak"])?.type == "streak")
        #expect(ProbeGoal(json: []) == nil)
        #expect(ProbeGoal(json: "reach") == nil)
    }

    @Test func eachTypeWritesItsOwnKind() {
        #expect("x".json == .string("x"))
        #expect(true.json == .bool(true))
        #expect(7.json == .int(7))
        #expect(JSONValue.null.json == .null)
        #expect(["a", "b"].json == .array(["a", "b"]))
        #expect([[1], []].json == .array([[1], []]))
        #expect(ProbeGoal(raw: ["type": "reach"]).json == ["type": "reach"])
        #expect(Substrate.time.json == "time")
        // A whole Double is written as the Int it reads back as; a
        // fraction, a number past Int and NaN stay doubles.
        #expect(7.0.json == .int(7))
        #expect((-0.0).json == .int(0))
        #expect(7.5.json == .double(7.5))
        #expect(1e19.json == .double(1e19))
        #expect(Double.infinity.json == .double(.infinity))
        if case .double(let number) = Double.nan.json { #expect(number.isNaN) } else { Issue.record("NaN is not a .double") }
    }

    /// A list keeps the items of its kind and leaves the rest out, as the
    /// web's normalizers do; writing it back writes what was kept.
    @Test func aListKeepsItsKind() throws {
        var probe = Probe(raw: ["members": ["at://a/b/c", 7, .null, "at://d/e/f", ["x"]], "steps": [["type": "reach", "k": 1], "junk", .null, [:]]])
        #expect(probe.members == ["at://a/b/c", "at://d/e/f"])
        #expect(probe.steps?.map(\.type) == ["reach", nil])
        #expect(probe.raw["members"]?.arrayValue?.count == 5)         // still all there
        probe.members = probe.members
        probe.steps = probe.steps
        #expect(probe.raw["members"] == ["at://a/b/c", "at://d/e/f"])
        #expect(probe.raw["steps"] == [["type": "reach", "k": 1], [:]])
        probe.members = []
        #expect(probe.raw["members"] == [])                           // an empty list is a value
        probe.members = nil
        #expect(!probe.has("members"))
    }

    @Test func hasRemoveAndWrite() {
        var probe = Probe(raw: ["name": "Run", "color": .null, "done": false, "scale": 0, "unit": ""])
        #expect(probe.has("name") && probe.has("color") && probe.has("done") && probe.has("scale") && probe.has("unit"))
        #expect(!probe.has("goal"))
        probe.remove("color")
        probe.remove("never there")
        #expect(probe.raw == ["name": "Run", "done": false, "scale": 0, "unit": ""])
        probe.write("ratio", 0.5)
        probe.write("extra", JSONValue.null)                          // an explicit null, through the JSONValue itself
        probe.write("done", nil as Bool?)
        #expect(probe.raw == ["name": "Run", "scale": 0, "unit": "", "ratio": 0.5, "extra": .null])
        #expect(probe.read("ratio") == 0.5)
        #expect(probe.read("scale", as: Int.self) == 0)
        #expect(probe.read("missing", as: String.self) == nil)
    }

    // MARK: Codable and Hashable

    /// The pass-through of 00 §3.2: a lens encodes as its raw object and
    /// decodes from one, with no pair of its own. Synthesis would have
    /// written `{"raw":{…}}`.
    @Test func aLensIsItsRawObjectInCodable() throws {
        let probe = Probe(raw: ["name": "Run", "goal": ["type": "reach"]])
        let data = try TrackerJSON.encoder.encode(probe)
        #expect(try TrackerJSON.decode(data) == ["name": "Run", "goal": ["type": "reach"]])
        #expect(try TrackerJSON.decoder.decode(Probe.self, from: data) == probe)
        #expect(throws: DecodingError.self) { try Self.decode("[1]", as: Probe.self) }
        #expect(throws: DecodingError.self) { try Self.decode(#""x""#, as: Probe.self) }

        // Inside another Codable type, beside a lexicon enum.
        struct Box: Codable, Equatable {
            var lens: Probe
            var goals: [ProbeGoal]
            var kind: Substrate
            var folder: ProbeFolder?
        }
        let box = Box(lens: probe, goals: [ProbeGoal(raw: ["targetValue": 3])], kind: .dataset, folder: nil)
        let boxed = try TrackerJSON.encoder.encode(box)
        #expect(try TrackerJSON.decode(boxed) == ["lens": ["name": "Run", "goal": ["type": "reach"]], "goals": [["targetValue": 3]], "kind": "dataset"])
        #expect(try TrackerJSON.decoder.decode(Box.self, from: boxed) == box)
    }

    @Test func lensesCompareByTheirRawObject() {
        let a = Probe(raw: ["name": "Run", "scale": 1])
        var b = Probe()
        b.scale = 1
        b.name = "Run"
        #expect(a == b)
        #expect(a.hashValue == b.hashValue)
        #expect(Set([a, b]).count == 1)
        b.scale = nil
        #expect(a != b)
        #expect(Probe(raw: ["color": .null]) != Probe())                // a null is not an absence
        #expect(Probe(json: ["name": "Run", "scale": 1]) == a)
        #expect(a.json == ["name": "Run", "scale": 1])
    }

    @Test func aRecordLensStampsItsType() {
        var folder = ProbeFolder()
        folder.name = "Mornings"
        folder.raw["$type"] = "something.else"
        folder.stampType()
        #expect(folder.raw == ["name": "Mornings", "$type": "to.atpota.tracker.folder"])
        #expect(ProbeFolder.collection.nsid == "to.atpota.tracker.folder")
    }

    // MARK: The shared defs (01 §4.6)

    /// 01 §6.13 test 1, for the two objects inside its record: the typed
    /// reads of `share` and `goal`, and an edit inside each keeps the keys
    /// this app does not know there.
    @Test func theSharedDefsOfARecord() throws {
        var probe = try Self.decode(Self.run, as: Probe.self)
        var share = try #require(probe.read("share", as: ShareConfig.self))
        #expect(share.trigger == .goal)
        #expect(share.every == 3)
        #expect(share.enabled == true)
        var goal = try #require(probe.read("goal", as: Goal.self))
        #expect(goal.type == .reach)
        #expect(goal.aggregation == .sum)
        #expect(goal.targetValue == 4000)
        #expect(goal.isActive)

        share.every = 5
        goal.targetValue = 5000
        probe.write("share", share)
        probe.write("goal", goal)
        var want = try Self.object(Self.run)
        want["share"] = ["enabled": true, "every": 5, "trigger": "goal", "futureShareKey": 7]
        want["goal"] = ["type": "reach", "aggregation": "sum", "targetValue": 5000, "futureGoalKey": "x"]
        #expect(probe.raw == want)
    }

    /// 01 §6.13 test 4: a goal is active by its `type` being there, a type
    /// this app does not know included.
    @Test func aGoalIsActiveByPresence() throws {
        let unknown = try Self.decode(#"{"type":"frobnicate"}"#, as: Goal.self)
        #expect(unknown.type == nil)
        #expect(unknown.isActive == true)
        #expect(try Self.text(unknown) == #"{"type":"frobnicate"}"#)

        let empty = try Self.decode("{}", as: Goal.self)
        #expect(empty.isActive == false)

        let null = try Self.decode(#"{"type":null}"#, as: Goal.self)
        #expect(null.isActive == false)
        #expect(try Self.text(null) == #"{"type":null}"#)
    }

    /// 01 §6.13 test 9: a blob's CID from `ref.$link`, or from a `ref` that
    /// is a bare string, and the blob written back as it was read.
    @Test func blobRefs() throws {
        let text = #"{"$type":"blob","ref":{"$link":"bafkreiabc"},"mimeType":"image/jpeg","size":12345}"#
        let blob = try Self.decode(text, as: BlobRef.self)
        #expect(blob.cid == "bafkreiabc")
        // Byte for byte, once the keys are in one order: the writer's own,
        // and `.sortedKeys` through Codable.
        #expect(try Self.text(blob) == #"{"$type":"blob","mimeType":"image/jpeg","ref":{"$link":"bafkreiabc"},"size":12345}"#)
        let encoder = TrackerJSON.encoder
        encoder.outputFormatting.insert(.sortedKeys)
        let read = try Self.decode(text, as: JSONValue.self)
        #expect(try encoder.encode(blob) == encoder.encode(read))
        #expect(try Self.object(text) == blob.raw)

        let bare = try Self.decode(#"{"ref":"bafkreixyz"}"#, as: BlobRef.self)
        #expect(bare.cid == "bafkreixyz")
        #expect(try Self.text(bare) == #"{"ref":"bafkreixyz"}"#)
    }

    /// 01 §6.13 test 10: a step is linked when its `trackerUri` is truthy.
    @Test func linkedByTruthiness() throws {
        let manual = try Self.decode(#"{"id":"m","title":"T","trackerUri":""}"#, as: Milestone.self)
        #expect(manual.isLinked == false)
        #expect(manual.trackerUri == "")
        let linked = try Self.decode(#"{"id":"m","title":"T","trackerUri":"at://did:plc:abc/to.atpota.tracker.number/3kabc"}"#, as: Milestone.self)
        #expect(linked.isLinked == true)
    }

    // MARK: RecordPatch

    /// 02 writes a patch as the JS writes `fields`: `["goal": .remove]`,
    /// `["theme": "dark"]`.
    @Test func aPatchIsWrittenAsTheJSObject() {
        let patch: RecordPatch = ["goal": .remove, "name": "Run", "scale": 2, "ratio": 1.5, "done": true, "color": .set(.null),
                                  "members": ["a", "b"], "share": ["enabled": true]]
        #expect(patch.values == ["name": "Run", "scale": 2, "ratio": 1.5, "done": true, "color": .null, "members": ["a", "b"], "share": ["enabled": true]])
        #expect(patch.removed == ["goal"])
        #expect(patch["goal"] == .remove)
        #expect(patch["name"] == .set("Run"))
        #expect(patch["color"] == .set(.null))                        // a null is set, not removed
        #expect(patch["missing"] == nil)
        #expect(patch.changes.count == 8)
        #expect(!patch.isEmpty)
        #expect(RecordPatch().isEmpty)
        #expect(([:] as RecordPatch).isEmpty)
        // A key written twice keeps its last entry.
        let twice: RecordPatch = ["a": 1, "a": .remove]
        #expect(twice.removed == ["a"] && twice.values.isEmpty)
        #expect(RecordPatch(["a": 1, "b": 2], removing: ["b", "c"]) == ["a": 1, "b": .remove, "c": .remove])
        #expect(RecordPatch(["a": 1]) == ["a": 1])
    }

    /// A whole number written as a float literal is the `.int` it reads
    /// back as, so a record a patch was applied to equals its reloaded copy.
    @Test func aWholeFloatLiteralInAPatchIsAnInt() throws {
        let patch: RecordPatch = ["scale": 2.0, "ratio": 1.5, "big": 1e21, "zero": -0.0]
        #expect(patch["scale"] == .set(.int(2)))
        #expect(patch["scale"] == 2)
        #expect(patch["ratio"] == .set(.double(1.5)))
        #expect(patch["big"] == .set(.double(1e21)))
        #expect(patch["zero"] == .set(.int(0)))
        var typed = RecordPatch()
        typed.set("scale", 2.0)
        #expect(typed["scale"] == patch["scale"])

        let applied = patch.applied(to: try Self.object(Self.run))
        let reloaded = try TrackerJSON.decode(try TrackerJSON.encode(.object(applied)))
        #expect(reloaded == .object(applied))
        #expect(reloaded.hashValue == JSONValue.object(applied).hashValue)
        #expect(applied["scale"] == .int(2))
    }

    @Test func settingAndRemovingThroughAPatch() {
        var patch = RecordPatch()
        patch.set("name", "Run")
        patch.set("scale", 2)
        patch.set("substrate", Substrate.list)
        patch.set("goal", ProbeGoal(raw: ["type": "streak"]))
        patch.set("unit", nil as String?)
        patch.setJSON("color", .null)
        patch.setJSON("extra", nil)
        patch.remove("done")
        #expect(patch == ["name": "Run", "scale": 2, "substrate": "list", "goal": ["type": "streak"], "unit": .remove, "color": .set(.null),
                          "extra": .remove, "done": .remove])
        for key in ["name", "scale", "substrate", "goal", "unit", "color", "extra", "done"] { #expect(patch.touches(key), "\(key)") }
        #expect(!patch.touches("prompt"))

        // The last word on a key wins, and a key can be taken out of the patch.
        patch.set("unit", "km")
        patch.remove("name")
        patch["scale"] = nil
        patch["ratio"] = .set(0.5)
        #expect(patch["unit"] == .set("km") && patch["name"] == .remove)
        #expect(!patch.touches("scale") && patch.touches("ratio"))
    }

    /// JS `{ ...raw, ...fields }`: shallow. A nested object is replaced
    /// whole, never merged into; keys the patch does not name stay.
    @Test func applyingAPatchIsAShallowSpread() throws {
        let raw = try Self.object(Self.run)
        let patch: RecordPatch = ["goal": ["type": "streak"], "unit": .remove, "color": .set(.null), "name": "Walk", "never": .remove]
        let next = patch.applied(to: raw)
        #expect(next["goal"] == ["type": "streak"])                    // futureGoalKey went with the old goal
        #expect(next["unit"] == nil)
        #expect(next["color"] == .null)
        #expect(next["name"] == "Walk")
        #expect(next["futureField"] == raw["futureField"])
        #expect(next["share"] == raw["share"])
        #expect(next.count == raw.count)                              // one key gone, one new
        #expect(RecordPatch().applied(to: raw) == raw)
        #expect(patch.applied(to: [:]) == ["goal": ["type": "streak"], "color": .null, "name": "Walk"])
        #expect(Probe(raw: raw).merged(with: patch).raw == next)
    }

    // MARK: RepoRecord

    private static let did = "did:plc:abc"
    private static let group = "at://did:plc:abc/space/to.atpota.tracker.group/3kgrp"

    @Test func theEnvelope() {
        let record = RepoRecord(uri: "at://did:plc:abc/to.atpota.tracker.number/3kabc", rkey: "3kabc",
                                collection: TrackerCollection.number.nsid, value: ["name": "Run"])
        #expect(record.id == record.uri)
        #expect(record.cid == nil && record.space == nil)
        #expect(record.substrate == .number)
        #expect(record.trackerCollection == .number)
        #expect(record.spaceURI == nil)

        var entry = RepoRecord(uri: "\(Self.group)/did:plc:abc/to.atpota.tracker.entry/3kent", rkey: "3kent", cid: "bafy",
                               collection: TrackerCollection.entry.nsid, space: Self.group, value: [:])
        #expect(entry.substrate == nil)
        #expect(entry.trackerCollection == .entry)
        #expect(entry.spaceURI == Self.group)
        // JS spaceOf(record): `space || spaceOfUri(uri)`, an empty space counting as none.
        entry.space = nil
        #expect(entry.spaceURI == Self.group)
        entry.space = ""
        #expect(entry.spaceURI == Self.group)
        entry.uri = "at://did:plc:abc/to.atpota.tracker.entry/3kent"
        #expect(entry.spaceURI == nil)

        let foreign = RepoRecord(uri: "at://did:plc:abc/app.bsky.feed.post/3k", rkey: "3k", collection: "app.bsky.feed.post", value: [:])
        #expect(foreign.substrate == nil && foreign.trackerCollection == nil)
        // The aliases are the one type.
        let tracker: TrackerRef = record
        let asEntry: EntryRef = tracker
        #expect(asEntry == record)
    }

    @Test func aLensOverARecord() throws {
        var record = RepoRecord(uri: "at://did:plc:abc/to.atpota.tracker.number/3kabc", rkey: "3kabc",
                                collection: TrackerCollection.number.nsid, value: try Self.object(Self.run))
        #expect(record.lens(Probe.self).name == "Run")
        let goal: ProbeGoal = record.lens()                           // the wrong lens finds nothing, and does not fail
        #expect(goal.type == nil)

        let old = record.modify(Probe.self) { probe -> String? in
            let old = probe.unit
            probe.unit = "mi"
            probe.goal = nil
            return old
        }
        #expect(old == "km")
        #expect(record.value["unit"] == "mi")
        #expect(record.value["goal"] == nil)
        #expect(record.value["futureField"] == ["a": [1, 2, ["b": .null]]])

        // A body that throws leaves the record as it was.
        struct Refused: Error {}
        let before = record
        #expect(throws: Refused.self) {
            try record.modify(Probe.self) { probe in
                probe.name = "half done"
                throw Refused()
            }
        }
        #expect(record == before)
    }

    /// 00 §3.3: keys `uri`, `cid` (left out when nil), `rkey`, `collection`,
    /// `space` and `value`, and `substrate` on a tracker.
    @Test func theSnapshotShape() throws {
        let tracker = RepoRecord(uri: "at://did:plc:abc/to.atpota.tracker.time/3kabc", rkey: "3kabc",
                                 collection: TrackerCollection.time.nsid, value: ["name": "Deep work", "futureKey": [1, .null]])
        let written = try TrackerJSON.decode(try TrackerJSON.encoder.encode(tracker))
        #expect(written == [
            "uri": "at://did:plc:abc/to.atpota.tracker.time/3kabc", "rkey": "3kabc", "collection": "to.atpota.tracker.time",
            "substrate": "time", "value": ["name": "Deep work", "futureKey": [1, .null]],
        ])
        #expect(try TrackerJSON.decoder.decode(RepoRecord.self, from: try TrackerJSON.encoder.encode(tracker)) == tracker)
        // `persisted` is that object with no encoder in between, and
        // `init(persisted:)` reads it back.
        #expect(JSONValue.object(tracker.persisted) == written)
        #expect(try RepoRecord(persisted: tracker.persisted, defaultCollection: "the.default", did: nil) == tracker)

        let entry = RepoRecord(uri: "\(Self.group)/did:plc:abc/to.atpota.tracker.entry/3kent", rkey: "3kent", cid: "bafyentry",
                               collection: TrackerCollection.entry.nsid, space: Self.group, value: ["value": 1])
        #expect(try TrackerJSON.decode(try TrackerJSON.encoder.encode(entry)) == [
            "uri": .string(entry.uri), "cid": "bafyentry", "rkey": "3kent", "collection": "to.atpota.tracker.entry", "space": .string(Self.group),
            "value": ["value": 1],
        ])
        #expect(try TrackerJSON.decoder.decode([RepoRecord].self, from: try TrackerJSON.encoder.encode([entry, tracker])) == [entry, tracker])
        #expect(JSONValue.object(entry.persisted) == (try TrackerJSON.decode(try TrackerJSON.encoder.encode(entry))))
        #expect(try RepoRecord(persisted: entry.persisted, defaultCollection: "the.default", did: nil) == entry)

        // A snapshot written and read with no `Codable` in it: the records
        // as `persisted`, through the package's own writer and reader.
        let snapshot: JSONValue = ["trackers": [.object(tracker.persisted)], "entriesByTracker": [.init(tracker.uri): [.object(entry.persisted)]]]
        let text = try TrackerJSON.encode(snapshot)
        #expect(String(decoding: text, as: UTF8.self) == #"{"entriesByTracker":{"at://did:plc:abc/to.atpota.tracker.time/3kabc":[{"cid":"bafyentry","#
            + #""collection":"to.atpota.tracker.entry","rkey":"3kent","space":"at://did:plc:abc/space/to.atpota.tracker.group/3kgrp","#
            + #""uri":"at://did:plc:abc/space/to.atpota.tracker.group/3kgrp/did:plc:abc/to.atpota.tracker.entry/3kent","value":{"value":1}}]},"#
            + #""trackers":[{"collection":"to.atpota.tracker.time","rkey":"3kabc","substrate":"time","#
            + #""uri":"at://did:plc:abc/to.atpota.tracker.time/3kabc","value":{"futureKey":[1,null],"name":"Deep work"}}]}"#)
        let back = try #require(try TrackerJSON.decode(text).objectValue)
        let trackers = try (back["trackers"]?.arrayValue ?? []).map {
            try RepoRecord(persisted: try #require($0.objectValue), defaultCollection: "the.default", did: nil)
        }
        let entries = try (back["entriesByTracker"]?.objectValue?[tracker.uri]?.arrayValue ?? []).map {
            try RepoRecord(persisted: try #require($0.objectValue), defaultCollection: TrackerCollection.entry.nsid, did: nil)
        }
        #expect(trackers == [tracker] && entries == [entry])
    }

    /// A record's keys are never a coder's to change. `TrackerJSON`'s coders
    /// have no key strategy; one that has (`convertFromSnakeCase` for rows
    /// of the AppView, say) leaves a lens, an envelope and a raw value as
    /// they are all the same.
    @Test func aKeyStrategyLeavesARecordsKeysAlone() throws {
        struct Row: Codable, Equatable {
            var goal: Goal?
            var raw: JSONObject?
            var any: JSONValue?
            var record: RepoRecord?
        }
        let text = #"{"any":{"camelKey":2,"snake_key":{"inner_key":1}},"goal":{"camelKey":2,"snake_key":1,"type":"reach"},"#
            + #""raw":{"camelKey":2,"snake_key":1},"record":{"collection":"to.atpota.tracker.number","rkey":"r","substrate":"number","#
            + #""uri":"at://did:plc:abc/to.atpota.tracker.number/r","value":{"camelKey":2,"snake_key":{"inner_key":1}}}}"#
        let decoder = TrackerJSON.decoder
        decoder.keyDecodingStrategy = .convertFromSnakeCase
        let row = try decoder.decode(Row.self, from: Data(text.utf8))
        #expect(row == (try TrackerJSON.decoder.decode(Row.self, from: Data(text.utf8))))
        #expect(row.goal?.raw == ["camelKey": 2, "snake_key": 1, "type": "reach"])
        #expect(row.raw == ["camelKey": 2, "snake_key": 1])
        #expect(row.any == ["snake_key": ["inner_key": 1], "camelKey": 2])
        #expect(row.record?.value == ["camelKey": 2, "snake_key": ["inner_key": 1]])

        let encoder = TrackerJSON.encoder
        encoder.keyEncodingStrategy = .convertToSnakeCase
        encoder.outputFormatting.insert(.sortedKeys)
        #expect(String(decoding: try encoder.encode(row), as: UTF8.self) == text)
    }

    /// 01 §6.13 test 11: a tracker cached by an older build, or by the web.
    @Test func aLegacyCachedTracker() throws {
        let byKind = try Self.decode(#"{"kind":"list","uri":"at://did/to.atpota.tracker.list/r","rkey":"r","value":{"name":"x"}}"#, as: RepoRecord.self)
        #expect(byKind.substrate == .list)
        #expect(byKind.collection == "to.atpota.tracker.list")
        #expect(byKind.uri == "at://did/to.atpota.tracker.list/r" && byKind.rkey == "r" && byKind.cid == nil && byKind.space == nil)
        #expect(byKind.value == ["name": "x"])

        let byType = try Self.decode(#"{"uri":"at://did/to.atpota.tracker.list/r","rkey":"r","value":{"name":"x","$type":"to.atpota.tracker.game"}}"#, as: RepoRecord.self)
        #expect(byType.substrate == .game)

        let byURI = try Self.decode(#"{"uri":"at://did/to.atpota.tracker.time/r","rkey":"r","value":{"name":"x"}}"#, as: RepoRecord.self)
        #expect(byURI.substrate == .time)

        // The web's own shape, and the order the ways are tried in.
        let web = try Self.decode(#"{"substrate":"dataset","uri":"at://did/to.atpota.tracker.dataset/r","cid":null,"rkey":"r","value":{}}"#, as: RepoRecord.self)
        #expect(web.substrate == .dataset && web.cid == nil)
        let named = try Self.decode(#"{"collection":"to.atpota.tracker.folder","substrate":"number","kind":"list","uri":"at://did/to.atpota.tracker.time/r","rkey":"r","value":{"$type":"to.atpota.tracker.game"}}"#, as: RepoRecord.self)
        #expect(named.collection == "to.atpota.tracker.folder")
        let substrateFirst = try Self.decode(#"{"substrate":"number","kind":"list","uri":"at://did/to.atpota.tracker.time/r","rkey":"r","value":{"$type":"to.atpota.tracker.game"}}"#, as: RepoRecord.self)
        #expect(substrateFirst.substrate == .number)
        // A kind from before the substrates is not one: the next way is tried.
        let habit = try Self.decode(#"{"kind":"habit","uri":"at://did/to.atpota.tracker.number/r","rkey":"r","value":{}}"#, as: RepoRecord.self)
        #expect(habit.substrate == .number)
        // In a space, the URI's collection is the parsed one.
        let inSpace = try Self.decode(#"{"uri":"at://did/space/to.atpota.tracker.group/3kgrp/did:plc:me/to.atpota.tracker.project/r","rkey":"r","value":{}}"#, as: RepoRecord.self)
        #expect(inSpace.substrate == .project)
        #expect(inSpace.spaceURI == "at://did/space/to.atpota.tracker.group/3kgrp")

        // Nothing says which collection: that fails, and names no default.
        #expect(throws: DecodingError.self) { try Self.decode(#"{"uri":"nonsense","rkey":"r","value":{}}"#, as: RepoRecord.self) }
        #expect(throws: DecodingError.self) { try Self.decode(#"{"rkey":"r","value":{"name":"x"}}"#, as: RepoRecord.self) }
        #expect(throws: DecodingError.self) { try Self.decode(#"[]"#, as: RepoRecord.self) }
    }

    /// A record as the JS `persist()` wrote it, slice by slice (00 §3.3).
    @Test func aRecordAsTheWebCachedIt() throws {
        let entryNSID = TrackerCollection.entry.nsid
        // A JS optimistic entry: `{ rkey, value }`, and a value with no $type.
        let optimistic: JSONObject = ["rkey": "p253xkuz3ucjy", "value": ["tracker": "at://did:plc:abc/to.atpota.tracker.number/3kabc", "value": 15]]
        let entry = try RepoRecord(persisted: optimistic, defaultCollection: entryNSID, did: Self.did)
        #expect(entry.uri == "at://did:plc:abc/to.atpota.tracker.entry/p253xkuz3ucjy")
        #expect(entry.collection == entryNSID && entry.rkey == "p253xkuz3ucjy" && entry.cid == nil && entry.space == nil)
        #expect(entry.value == ["tracker": "at://did:plc:abc/to.atpota.tracker.number/3kabc", "value": 15])
        #expect(throws: DecodingError.self) { try RepoRecord(persisted: optimistic, defaultCollection: entryNSID, did: nil) }
        #expect(throws: DecodingError.self) { try RepoRecord(persisted: optimistic, defaultCollection: entryNSID, did: "") }

        // Through a decoder, the DID rides in userInfo and the value must say its collection.
        var typed = optimistic
        typed["value"] = ["$type": .string(entryNSID), "value": 15]
        let decoder = TrackerJSON.decoder
        decoder.userInfo[.trackerDid] = Self.did
        let data = try TrackerJSON.encode(.object(typed))
        #expect(try decoder.decode(RepoRecord.self, from: data).uri == "at://did:plc:abc/to.atpota.tracker.entry/p253xkuz3ucjy")
        #expect(throws: DecodingError.self) { try TrackerJSON.decoder.decode(RepoRecord.self, from: data) }

        // In a space the built URI is the space's form.
        var spaced = optimistic
        spaced["space"] = .string(Self.group)
        let inSpace = try RepoRecord(persisted: spaced, defaultCollection: entryNSID, did: Self.did)
        #expect(inSpace.uri == "\(Self.group)/did:plc:abc/to.atpota.tracker.entry/p253xkuz3ucjy")
        #expect(inSpace.space == Self.group && inSpace.spaceURI == Self.group)

        // The default is the last resort; the record's own word comes first.
        let folder: JSONObject = ["uri": "at://did:plc:abc/to.atpota.tracker.folder/3kf", "cid": "bafy", "rkey": "3kf", "value": ["name": "AM"]]
        #expect(try RepoRecord(persisted: folder, defaultCollection: entryNSID, did: nil).collection == TrackerCollection.folder.nsid)
        // No rkey: the URI's. No value: an empty one, as a found record with no value reads.
        let bare = try RepoRecord(persisted: ["uri": "at://did:plc:abc/to.atpota.tracker.folder/3kf"], defaultCollection: entryNSID, did: nil)
        #expect(bare.rkey == "3kf" && bare.value == [:] && bare.collection == TrackerCollection.folder.nsid)
        #expect(throws: DecodingError.self) { try RepoRecord(persisted: ["value": [:]], defaultCollection: entryNSID, did: Self.did) }
        // Keys of the wrong kind count as missing.
        let odd = try RepoRecord(persisted: ["uri": 7, "cid": 7, "rkey": "r", "space": .null, "collection": false, "value": "x"],
                                 defaultCollection: entryNSID, did: Self.did)
        #expect(odd == RepoRecord(uri: "at://did:plc:abc/to.atpota.tracker.entry/r", rkey: "r", collection: entryNSID, value: [:]))
    }

    /// Every record of the preview account's snapshot, as the web's
    /// `persist()` shapes it: read slice by slice, each lands in its own
    /// collection with nothing changed, and comes back from `Codable`.
    @Test func everyRecordOfThePreviewSnapshot() throws {
        let slices: [(String, TrackerCollection?)] = [
            ("trackers", nil), ("folders", .folder), ("challenges", .challenge), ("participations", .challengeParticipant),
            ("follows", .follow), ("likes", .like), ("blocks", .block), ("dashboards", .dashboard), ("widgets", .dashboardWidget),
            ("checkinRecords", .checkin), ("preferences", .preferences), ("progress", .progress), ("referral", .referral),
            ("profile", .profile), ("checkins", .checkins),
        ]
        let url = try #require(Bundle.module.url(forResource: "preview-london-2026-10-18T2020", withExtension: "json", subdirectory: "Fixtures"))
        let variants = try #require(try TrackerJSON.decode(Data(contentsOf: url)).objectValue?["variants"]?.objectValue)
        var seen = 0
        var collections = Set<String>()
        for (name, variant) in variants {
            let did = try #require(variant.objectValue?["did"]?.stringValue)
            let snapshot = try #require(variant.objectValue?["snapshot"]?.objectValue)
            var lists: [(String, TrackerCollection?, [JSONValue])] = []
            for (slice, collection) in slices {
                switch snapshot[slice] {
                case .array(let records)?: lists.append((slice, collection, records))
                case .object?: lists.append((slice, collection, [snapshot[slice] ?? .null]))
                default: break                                         // a singleton that is not there is null
                }
            }
            for (trackerUri, entries) in snapshot["entriesByTracker"]?.objectValue ?? [:] {
                lists.append(("entriesByTracker[\(trackerUri)]", .entry, entries.arrayValue ?? []))
            }
            for (slice, collection, records) in lists {
                for (position, held) in records.enumerated() {
                    let envelope = try #require(held.objectValue, "\(name).\(slice)[\(position)]")
                    let uri = try #require(envelope["uri"]?.stringValue)
                    let want = collection?.nsid ?? "\(trackerNS).\(envelope["substrate"]?.stringValue ?? "")"
                    // The default is a word no slice uses, so a record that
                    // falls back to it shows.
                    let record = try RepoRecord(persisted: envelope, defaultCollection: "the.default", did: nil)
                    #expect(record.collection == want, "\(name).\(slice)[\(position)]")
                    #expect(record.uri == uri && record.rkey == envelope["rkey"]?.stringValue && record.cid == envelope["cid"]?.stringValue)
                    #expect(record.value == envelope["value"]?.objectValue)
                    #expect(record.space == nil && record.spaceURI == nil)
                    #expect(record.substrate?.rawValue == envelope["substrate"]?.stringValue)
                    #expect(record.trackerCollection?.nsid == want)
                    // With the URI and the $type gone, as an optimistic JS
                    // record has it, the slice's collection and the DID
                    // build the same record.
                    var stripped = envelope
                    stripped.removeValue(forKey: "uri")
                    var value = envelope["value"]?.objectValue ?? [:]
                    value.removeValue(forKey: "$type")
                    stripped["value"] = .object(value)
                    var rebuilt = try RepoRecord(persisted: stripped, defaultCollection: want, did: did)
                    #expect(rebuilt.uri == uri, "\(name).\(slice)[\(position)]")
                    rebuilt.value = record.value
                    #expect(rebuilt == record)
                    seen += 1
                    collections.insert(record.collection)
                    // What `persisted` holds reads back as the record, and
                    // is what the `Codable` way writes.
                    #expect(try RepoRecord(persisted: record.persisted, defaultCollection: "the.default", did: nil) == record)
                    if position < 3 {
                        let data = try TrackerJSON.encoder.encode(record)
                        #expect(try TrackerJSON.decode(data) == .object(record.persisted), "\(name).\(slice)[\(position)]")
                        #expect(try TrackerJSON.decoder.decode(RepoRecord.self, from: data) == record, "\(name).\(slice)[\(position)]")
                        // The web's own JSON for it reads as the same record wherever the record names its collection.
                        #expect(try TrackerJSON.decoder.decode(RepoRecord.self, from: try TrackerJSON.encode(held)) == record)
                    }
                }
            }
        }
        #expect(seen > 1000)
        #expect(collections.count >= 16)
    }

    /// The preview account's records in its two spaces, which the web holds
    /// by space, author and collection with no URI: each gets the space
    /// form of its URI.
    @Test func recordsInASpace() throws {
        let url = try #require(Bundle.module.url(forResource: "preview-space-london-2026-10-18T2020", withExtension: "json", subdirectory: "Fixtures"))
        let repos = try #require(try TrackerJSON.decode(Data(contentsOf: url)).objectValue?["space"]?.objectValue?["repos"]?.objectValue)
        var seen = 0
        for (space, authors) in repos {
            for (author, held) in authors.objectValue ?? [:] {
                for (collection, records) in held.objectValue ?? [:] {
                    for item in records.arrayValue ?? [] {
                        var envelope = try #require(item.objectValue)
                        envelope["space"] = .string(space)
                        envelope.removeValue(forKey: "collection")
                        let record = try RepoRecord(persisted: envelope, defaultCollection: collection, did: author)
                        let rkey = try #require(envelope["rkey"]?.stringValue)
                        #expect(record.uri == SpaceURI.buildRecord(spaceUri: space, authorDid: author, collection: collection, rkey: rkey))
                        #expect(record.collection == collection && record.space == space && record.spaceURI == space)
                        #expect(SpaceURI.parse(record.uri)?.collection == collection)
                        #expect(try TrackerJSON.decoder.decode(RepoRecord.self, from: try TrackerJSON.encoder.encode(record)) == record)
                        #expect(record.persisted["space"] == .string(space))
                        #expect(try RepoRecord(persisted: record.persisted, defaultCollection: "the.default", did: nil) == record)
                        seen += 1
                    }
                }
            }
        }
        #expect(seen > 10)
    }

    // MARK: 01 §6.13 with the record lenses

    private static func sorted(_ value: some Encodable) throws -> String {
        let encoder = TrackerJSON.encoder
        encoder.outputFormatting.insert(.sortedKeys)
        return String(decoding: try encoder.encode(value), as: UTF8.self)
    }

    /// Test 1: unknown and off-lexicon keys survive an edit.
    @Test func aTrackerKeepsWhatItDoesNotKnow() throws {
        var tracker = try Self.decode(Self.run, as: TrackerValue.self)
        #expect(tracker.name == "Run")
        #expect(tracker.unit == "km")
        #expect(tracker.scale == 1)
        #expect(tracker.share?.trigger == .goal)
        #expect(tracker.share?.every == 3)
        #expect(tracker.goal?.type == .reach)
        #expect(tracker.goal?.targetValue == 4000)
        #expect(tracker.goal?.isActive == true)
        #expect(tracker.lexType == "to.atpota.tracker.number" && tracker.inputMethod == .value && tracker.visibility == .public)

        tracker.unit = "mi"
        // Identical to the input, itself decoded and written with sorted
        // keys, except for the unit.
        let input = try Self.sorted(try Self.decode(Self.run, as: JSONValue.self))
        let written = try Self.sorted(tracker)
        #expect(input.contains(#""unit":"km""#))
        #expect(written == input.replacingOccurrences(of: #""unit":"km""#, with: #""unit":"mi""#))
        for kept in [#"{"b":null}"#, #""futureField":{"a":[1,2,{"b":null}]}"#, #""futureShareKey":7"#, #""futureGoalKey":"x""#] {
            #expect(written.contains(kept), "\(kept)")
        }
        // The package's own writer agrees.
        var want = try Self.object(Self.run)
        want["unit"] = "mi"
        #expect(tracker.raw == want)
        #expect(try Self.text(tracker) == String(decoding: try TrackerJSON.encode(.object(want)), as: UTF8.self))
    }

    /// Test 2: a mistyped value.
    @Test func aTrackersScaleThatIsAString() throws {
        var tracker = try Self.decode(#"{"name":"Run","scale":"2"}"#, as: TrackerValue.self)
        #expect(tracker.scale == nil)
        #expect(tracker.effectiveScale == 0)
        #expect(try Self.sorted(tracker) == #"{"name":"Run","scale":"2"}"#)
        tracker.scale = 3
        #expect(try Self.sorted(tracker) == #"{"name":"Run","scale":3}"#)
        #expect(tracker.scale == 3 && tracker.effectiveScale == 3)
    }

    /// Test 3: an unknown enum value. Its last line,
    /// `Kinds.goalsForInput(substrate: "number", inputMethod: "hologram") == [.none]`,
    /// belongs with that function and the table it reads (`KindsTests`).
    @Test func aTrackersInputMethodThisAppDoesNotKnow() throws {
        var tracker = try Self.decode(#"{"inputMethod":"hologram","name":"Run"}"#, as: TrackerValue.self)
        #expect(tracker.inputMethod == nil)
        #expect(try Self.sorted(tracker) == #"{"inputMethod":"hologram","name":"Run"}"#)
        // An edit beside it leaves it; a set writes over it.
        tracker.name = "Walk"
        #expect(try Self.sorted(tracker) == #"{"inputMethod":"hologram","name":"Walk"}"#)
        tracker.inputMethod = .counter
        #expect(try Self.sorted(tracker) == #"{"inputMethod":"counter","name":"Walk"}"#)
    }

    /// Test 4: an active goal by presence, read off the tracker.
    @Test func aTrackersGoalIsActiveByPresence() throws {
        let unknown = try Self.decode(#"{"name":"Run","goal":{"type":"frobnicate"}}"#, as: TrackerValue.self)
        #expect(unknown.goal?.type == nil)
        #expect(unknown.goal?.isActive == true)
        let empty = try Self.decode(#"{"name":"Run","goal":{}}"#, as: TrackerValue.self)
        #expect(empty.goal != nil && empty.goal?.isActive == false)
        let null = try Self.decode(#"{"name":"Run","goal":{"type":null}}"#, as: TrackerValue.self)
        #expect(null.goal?.isActive == false)
        #expect(try Self.sorted(null) == #"{"goal":{"type":null},"name":"Run"}"#)
        // No goal at all.
        #expect(try Self.decode(#"{"name":"Run"}"#, as: TrackerValue.self).goal == nil)
        #expect(try Self.decode(#"{"name":"Run","goal":null}"#, as: TrackerValue.self).goal == nil)
    }

    /// Test 5: removal, not empty.
    @Test func removingATrackersGoal() throws {
        let tracker = try Self.decode(Self.run, as: TrackerValue.self)
        let merged = tracker.merged(with: RecordPatch([:], removing: ["goal"]))
        #expect(!merged.has("goal") && merged.goal == nil)
        // Not `{}` and not `null`: the key is gone from what is written.
        // (`"goal"` is still there as the share's trigger.)
        let written = try Self.sorted(merged)
        let hasGoalKey = written.contains(#""goal":"#)
        #expect(!hasGoalKey, "\(written)")
        #expect(try TrackerJSON.decode(Data(written.utf8)).objectValue?["goal"] == nil)
        var patch = RecordPatch()
        patch.set("goal", nil as Goal?)
        #expect(tracker.merged(with: patch) == merged)
        #expect(patch.touches("goal"))
        // The same through the typed setter.
        var edited = tracker
        edited.goal = nil
        #expect(edited == merged)
        #expect(merged.unit == "km" && merged.share?.every == 3 && merged.raw["futureField"] != nil)
    }

    /// Test 6: a dataset entry has no value.
    @Test func aDatasetEntryHasNoValue() throws {
        let text = #"{"tracker":"T","trackerKind":"dataset","date":"2026-10-20","fields":[{"key":"reps","value":10}],"visibility":"unlisted","createdAt":"N"}"#
        let entry = try Self.decode(text, as: EntryValue.self)
        #expect(entry.hasValueKey == false)
        #expect(entry.value == nil)
        #expect(entry.trackerKind == .dataset && entry.tracker == "T" && entry.date == "2026-10-20" && entry.createdAt == "N")
        #expect(entry.fields?.first?.key == "reps" && entry.fields?.first?.value == 10)
        // Written back as it came, with no `value` at its top.
        let written = try Self.sorted(entry)
        #expect(written == (try Self.sorted(try Self.decode(text, as: JSONValue.self))))
        #expect(try TrackerJSON.decode(Data(written.utf8)).objectValue?["value"] == nil)
        #expect(Set(entry.raw.keys) == ["tracker", "trackerKind", "date", "fields", "visibility", "createdAt"])
    }

    /// Test 7: integers stay integers, in an entry's `value`.
    @Test func anEntrysValueStaysAnInteger() throws {
        let whole = try Self.decode(#"{"value":1.0}"#, as: EntryValue.self)
        #expect(whole.raw["value"] == .int(1))
        #expect(whole.value == 1)
        #expect(try Self.sorted(whole) == #"{"value":1}"#)
        let half = try Self.decode(#"{"value":1.5}"#, as: EntryValue.self)
        #expect(half.raw["value"] == .double(1.5))
        #expect(half.value == nil)
        #expect(half.hasValueKey)                                      // the key is there; it holds no Int
        #expect(try Self.sorted(half) == #"{"value":1.5}"#)
    }

    /// Test 8: the Quick Log's wire shape.
    @Test func theQuickLogsWireShape() throws {
        let text = #"{"quickLog":{"items":[{"type":"folder","id":"f1","name":"AM","items":[{"type":"tracker","uri":"at://a/b/c","size":"square"}]},{"uri":"at://x/y/z","size":"full","presetId":"p1"},{"type":"tracker"},"junk"]}}"#
        var preferences = try Self.decode(text, as: PreferencesValue.self)
        let items = try #require(preferences.quickLog?.items)
        #expect(items.count == 2)
        guard case .folder(let folder) = items[0], case .tracker(let tracker) = items[1] else {
            Issue.record("the items are a folder and a tracker: \(items)")
            return
        }
        #expect(folder.id == "f1")
        #expect(folder.items?.count == 1)
        #expect(folder.items?.first?.size == .square)
        #expect(tracker.uri == "at://x/y/z")
        #expect(tracker.effectiveTap == "p1")
        #expect(tracker.tap == nil && tracker.legacyPresetId == "p1" && tracker.size == .full)

        // The raw list still has four, until a typed setter writes it.
        #expect(preferences.raw["quickLog"]?.objectValue?["items"]?.arrayValue?.count == 4)
        #expect(try Self.sorted(preferences) == Self.sorted(try Self.decode(text, as: JSONValue.self)))
        var layout = try #require(preferences.quickLog)
        layout.items = items
        preferences.quickLog = layout
        #expect(preferences.raw["quickLog"]?.objectValue?["items"]?.arrayValue?.count == 2)
        #expect(preferences.quickLog?.items == items)
    }

    /// Test 9: blob refs, where a record holds one: a profile's pictures
    /// and an entry's image.
    @Test func aRecordsBlobs() throws {
        let blob = #"{"$type":"blob","ref":{"$link":"bafkreiabc"},"mimeType":"image/jpeg","size":12345}"#
        let profileText = #"{"avatar":\#(blob),"banner":{"ref":"bafkreixyz"},"displayName":"Alex"}"#
        let profile = try Self.decode(profileText, as: ProfileValue.self)
        #expect(profile.avatar?.cid == "bafkreiabc")
        #expect(profile.banner?.cid == "bafkreixyz")
        #expect(try Self.sorted(profile) == Self.sorted(try Self.decode(profileText, as: JSONValue.self)))

        let entryText = #"{"images":[{"alt":"A tomato plant","image":\#(blob)}],"note":"Planted"}"#
        var entry = try Self.decode(entryText, as: EntryValue.self)
        #expect(entry.images?.first?.image?.cid == "bafkreiabc")
        #expect(entry.images?.first?.image?.mimeType == "image/jpeg" && entry.images?.first?.image?.size == 12345)
        #expect(try Self.sorted(entry) == Self.sorted(try Self.decode(entryText, as: JSONValue.self)))
        // An edit beside the image keeps the blob as the PDS made it.
        entry.note = "Planted tomatoes"
        #expect(entry.raw["images"] == (try Self.object(entryText))["images"])
    }

    /// Test 10: linked by truthiness, in a project's steps.
    @Test func aProjectsStepIsLinkedByTruthiness() throws {
        let text = #"{"milestones":[{"id":"m","title":"T","trackerUri":""},{"id":"n","title":"U","trackerUri":"at://did:plc:abc/to.atpota.tracker.number/3kabc"}],"name":"Kitchen"}"#
        let project = try Self.decode(text, as: TrackerValue.self)
        #expect(project.milestones?.map(\.isLinked) == [false, true])
        #expect(project.milestones?.first?.trackerUri == "")
        #expect(try Self.sorted(project) == text)
    }

    /// Test 11, read on through the named lens: a tracker cached by an
    /// older build.
    @Test func aLegacyCachedTrackerThroughItsLens() throws {
        let ref: TrackerRef = try Self.decode(#"{"kind":"list","uri":"at://did/to.atpota.tracker.list/r","rkey":"r","value":{"name":"x"}}"#)
        #expect(ref.substrate == .list)
        #expect(ref.tracker.name == "x")
        #expect(ref.tracker.effectiveInputMethod(.list) == nil && ref.tracker.effectiveVisibility == .unlisted)
    }

    /// Test 12: a null is kept.
    @Test func aTrackersNullIsKept() throws {
        var tracker = try Self.decode(#"{"name":"x","color":null}"#, as: TrackerValue.self)
        #expect(try Self.sorted(tracker) == #"{"color":null,"name":"x"}"#)
        #expect(tracker.color == nil)
        tracker.name = "y"
        #expect(try Self.sorted(tracker) == #"{"color":null,"name":"y"}"#)
        tracker.write("color", nil as String?)
        #expect(try Self.sorted(tracker) == #"{"name":"y"}"#)
        // The typed setter does the same.
        var other = try Self.decode(#"{"name":"x","color":null}"#, as: TrackerValue.self)
        other.color = nil
        #expect(!other.has("color"))
    }

    /// Test 13: defaults are not written.
    @Test func aNewTrackerWritesOnlyWhatWasSet() throws {
        var tracker = TrackerValue()
        tracker.name = "Run"
        #expect(try Self.sorted(tracker) == #"{"name":"Run"}"#)
        #expect(try Self.text(tracker) == #"{"name":"Run"}"#)
        #expect(tracker.effectiveVisibility == .unlisted)
        // Reading every default writes none of them.
        _ = (tracker.effectiveEngagement, tracker.effectiveScale, tracker.effectiveFormat, tracker.effectiveEntryMode, tracker.effectiveResultMode)
        _ = (tracker.isArchived, tracker.effectiveInputMethod(.time), tracker.goal?.effectiveBasis, tracker.share?.effectiveEvery)
        #expect(tracker.raw == ["name": "Run"])
        for key in ["visibility", "scale", "engagement", "inputMethod", "format", "entryMode", "resultMode"] {
            #expect(!tracker.has(key), "\(key)")
        }
        // The same for the other records with a default to read.
        var entry = EntryValue()
        entry.date = "2026-10-20"
        _ = (entry.effectiveVisibility, entry.substrateOrNumber)
        #expect(entry.raw == ["date": "2026-10-20"])
        var preferences = PreferencesValue()
        preferences.theme = .dark
        _ = (preferences.effectiveHaptics, preferences.effectiveAutoShareEnabled, preferences.effectiveDefaultVisibility, preferences.effectiveShowStreak)
        #expect(preferences.raw == ["theme": "dark"])
    }

    /// Test 14: every lexicon example. For each of the 23 record lexicons,
    /// a record with every declared key set (made from the lexicon by
    /// `records.mjs`), decoded with the matching lens and written back
    /// byte for byte, and each typed getter gives the value set, at every
    /// depth.
    @Test(.lexicons) func everyLexiconExample() throws {
        let lexicons = try LexiconFiles.all().filter { $0.mainType == "record" }
        let web = try JSRecordsFixture.load()
        #expect(lexicons.count == 23)
        #expect(web.records.map(\.id) == lexicons.map(\.id))
        var objects = 0
        for lexicon in lexicons {
            let collection = try #require(TrackerCollection(nsid: lexicon.id), "\(lexicon.id)")
            let whole = try web.whole(collection).record
            #expect(whole["$type"] == .string(lexicon.id))
            // The record is whole: it has every key its lexicon declares,
            // in every object inside it.
            #expect(RecordLensTests.missingKeys(in: whole, of: lexicon) == [], "\(lexicon.name): run node ios/Tools/export-trackerkit-data.mjs")
            let table = try RecordLensTests.table(of: collection)
            try table.checkRoundTrip(whole, at: lexicon.name)
            objects += try RecordLensTests.checkDeep(whole, of: lexicon, at: lexicon.name)
        }
        // 23 records and the objects inside them.
        #expect(objects > 100, "\(objects)")
    }
}
