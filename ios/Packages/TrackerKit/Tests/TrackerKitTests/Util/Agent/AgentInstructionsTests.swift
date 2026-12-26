// What Agent access hands over: `src/utils/agentInstructions.js` (docs/ios/
// port/05-utils-trackers.md §2.34, vectors §5.16, and check-you.mjs). The
// whole documents are pinned by the SHA-256 the web's own text has.

import Foundation
import Testing
@testable import TrackerKit

@Suite struct AgentInstructionsTests {
    typealias A = AgentInstructions

    static let metric = UnitsViewer(system: .metric, did: "did:plc:x")
    static let imperial = UnitsViewer(system: .imperial, did: "did:plc:x")
    static let personal = "at://did:plc:x/space/to.atpota.tracker.personal/self"

    static func tracker(_ substrate: Substrate, _ rkey: String, _ value: JSONObject, did: String = "did:plc:x",
                        space: String? = nil) -> TrackerRef {
        let nsid = substrate.collection.nsid
        return TrackerRef(uri: "at://\(did)/\(nsid)/\(rkey)", rkey: rkey, collection: nsid, space: space, value: value)
    }

    static func doc(_ trackers: [TrackerRef], _ viewer: UnitsViewer = metric, handle: String? = "x.test",
                    did: String? = "did:plc:x") -> String {
        A.build(AgentContext(handle: handle, did: did, trackers: trackers, viewer: viewer))
    }

    static func lines(_ doc: String) -> [String] {
        doc.split(separator: "\n", omittingEmptySubsequences: false).map(String.init)
    }

    static func row(_ doc: String, _ name: String) -> String {
        lines(doc).first { $0.hasPrefix("| \(name) |") } ?? ""
    }

    /// The last cell of a row: what to write.
    static func cell(_ doc: String, _ name: String) -> String {
        row(doc, name).components(separatedBy: " | ").last ?? ""
    }

    static let plainForm = "append a row (TID rkey); **omit `value`** — the data goes in `fields[]`; see the dataset section"

    // MARK: Whole documents (05 §5.16)

    static let everyKind: [TrackerRef] = {
        func t(_ s: Substrate, _ rkey: String, _ value: JSONObject) -> TrackerRef { tracker(s, rkey, value, did: "did:plc:abc") }
        return [
            t(.number, "w1", ["name": "Water", "inputMethod": "counter"]),
            t(.number, "m1", ["name": "Mood", "inputMethod": "rating", "rating": ["min": 0, "max": 10]]),
            t(.number, "m2", ["name": "Mood|B", "inputMethod": "rating"]),
            t(.number, "r1", ["name": "Run", "inputMethod": "value", "unit": "km", "scale": 2]),
            t(.number, "r2", ["name": "Steps", "inputMethod": "value", "unit": "steps"]),
            t(.number, "r3", ["name": "", "inputMethod": "value"]),
            t(.number, "g1", ["name": "Gym", "inputMethod": "toggle"]),
            t(.number, "n1", ["name": "NoInput"]),
            t(.number, "c1", ["name": "Posts", "inputMethod": "counter", "connection": ["collection": "app.bsky.feed.post"]]),
            t(.number, "a1", ["name": "Old", "inputMethod": "toggle", "archivedAt": "2026-01-01T00:00:00Z"]),
            t(.time, "t1", ["name": "Focus", "inputMethod": "clock", "categories": ["Deep"]]),
            t(.time, "t2", ["name": "Clock", "inputMethod": "clock", "categories": []]),
            t(.list, "l1", ["name": "Journal", "inputMethod": "note"]),
            t(.list, "l2", ["name": "Coffee", "inputMethod": "choice", "vocabulary": ["a"]]),
            t(.dataset, "d1", ["name": "Lifts", "inputMethod": "form"]),
            t(.project, "p1", ["name": "Book"]),
        ]
    }()

    static let measured: [TrackerRef] = {
        func t(_ s: Substrate, _ rkey: String, _ value: JSONObject) -> TrackerRef { tracker(s, rkey, value, did: "did:plc:abc") }
        return [
            t(.number, "r1", ["name": "Run", "inputMethod": "value", "dimension": "distance", "unit": "m", "scale": 3]),
            t(.number, "w1", ["name": "Weight", "inputMethod": "value", "dimension": "mass", "unit": "g", "scale": 1,
                              "unitOverride": "lb"]),
            t(.number, "t1", ["name": "Temp", "inputMethod": "value", "dimension": "temperature", "unit": "°C", "scale": 2]),
            t(.dataset, "d1", ["name": "Strength", "inputMethod": "form", "fields": [
                ["key": "reps", "type": "number", "scale": 0],
                ["key": "weight", "type": "number", "dimension": "mass", "unit": "g", "scale": 1],
            ]]),
            t(.dataset, "d2", ["name": "Ride", "inputMethod": "form", "entryMode": "workout", "sport": "ride", "fields": [
                ["key": "distance", "type": "number", "dimension": "distance", "unit": "m", "scale": 3],
                ["key": "moving", "type": "duration", "unit": "s", "scale": 0],
                ["key": "hr", "type": "number", "unit": "bpm", "scale": 0, "visibility": "private"],
            ]]),
            t(.dataset, "d3", ["name": "Swim", "inputMethod": "form", "entryMode": "workout", "sport": "swim", "fields": [
                ["key": "moving", "type": "duration", "unit": "s", "scale": 0, "visibility": "private"],
                ["key": "spo2", "type": "number", "visibility": "private"],
            ]]),
            t(.dataset, "d4", ["name": "Odd", "inputMethod": "form", "entryMode": "workout", "sport": "Bad Sport!", "fields": []]),
        ]
    }()

    @Test func theWebsOwnBytes() {
        func pin(_ text: String, _ length: Int, _ count: Int, _ hash: String, _ what: Comment) {
            #expect(text.utf16.count == length, what)
            #expect(Self.lines(text).count == count, what)
            #expect(SHA256.hash(Array(text.utf8)).map { String(format: "%02x", $0) }.joined() == hash, what)
        }
        let abc = "did:plc:abc"
        for viewer in [Self.metric, Self.imperial] {
            pin(Self.doc(Self.everyKind, viewer, handle: "alice.test", did: abc), 16957, 339,
                "892b5d3876404bb8febcdd80b5369555f6bf19417190c90b6c8f851bc21d81f2", "every kind")
            pin(Self.doc([], viewer, handle: nil, did: nil), 14996, 327,
                "a2edef7d4328b5493c18a6bc2d5b2edb41fc0e7e8de9c449c522cd81a5dbe476", "nothing known")
            pin(A.skillFile(AgentContext(handle: "alice.test", viewer: viewer)), 15323, 331,
                "123be53b6bbeef291625dded35ff22dc2b211f6dc78708951eb72032fc0b9b81", "the skill")
        }
        pin(Self.doc(Self.measured, Self.metric, handle: "alice.test", did: abc), 17822, 342,
            "378a2031bac6235b91adf7fd1a7aad8a6617c04410f8c61f9e3b4d75e31b255d", "measured, metric")
        pin(Self.doc(Self.measured, Self.imperial, handle: "alice.test", did: abc), 17824, 342,
            "6c74d14e03a8ae3d4fad3048dd0676cdef6858281c54aca46dfefdb998a9e4e2", "measured, imperial")
    }

    @Test func aDayWrittenAgainKeepsItsNoteAndAPhotoLosesItsPlace() {
        let said = Self.doc([]).split(whereSeparator: \.isWhitespace).joined(separator: " ")
        #expect(said.contains("Writing a day again replaces its **whole record**: `getRecord` it first, and keep its `note` unless I give you a new one. Pass the `cid` you read as `swapRecord`: a write refused with `InvalidSwap` met a change made since, so read the day again."))
        #expect(said.contains("Before you upload a picture, here or on a dataset row, take out of the file where it was taken (its EXIF location): anyone can download it."))
    }

    @Test func theTable() {
        let doc = Self.doc(Self.everyKind, handle: "alice.test", did: "did:plc:abc")
        let at = "at://did:plc:abc/to.atpota.tracker"
        let page = "append a page (TID rkey); `value` is always `1` — the payload is"
        let session = "append a session (TID rkey); `value` = the duration in **whole seconds** (scale 0), with `startedAt`/`endedAt`"
        let want = [
            "| Name | Substrate | Input | Tracker AT-URI | What to write |",
            "| --- | --- | --- | --- | --- |",
            "| Water | number | counter | `\(at).number/w1` | the day's count — a non-negative integer (e.g. 1, 2, 3…); `0` clears it (scale 0) |",
            "| Mood | number | rating | `\(at).number/m1` | a plain integer from 0 to 10 (rating) |",
            "| Mood\\|B | number | rating | `\(at).number/m2` | a plain integer from 1 to 5 (rating) |",
            "| Run | number | value | `\(at).number/r1` | scaled integer = round(value × 100) (scale 2, unit km; e.g. 2.5 km → 250) |",
            "| Steps | number | value | `\(at).number/r2` | plain integer in steps (e.g. 7 steps → 7) |",
            "| (unnamed) | number | value | `\(at).number/r3` | plain integer (e.g. 7 → 7) |",
            "| Gym | number | toggle | `\(at).number/g1` | use `1` to mark done today, `0` to clear it |",
            "| NoInput | number | — | `\(at).number/n1` | plain integer (e.g. 7 → 7) |",
            "| Focus | time | clock | `\(at).time/t1` | \(session) + optional `choice` (a category); see the time section |",
            "| Clock | time | clock | `\(at).time/t2` | \(session); see the time section |",
            "| Journal | list | note | `\(at).list/l1` | \(page) `note` (+ optional `title`) (+ up to 4 images); see the list section |",
            "| Coffee | list | choice | `\(at).list/l2` | \(page) `note` / `choice` (+ up to 4 images); see the list section |",
            "| Lifts | dataset | form | `\(at).dataset/d1` | \(Self.plainForm) |",
        ]
        #expect(Self.lines(doc).filter { $0.hasPrefix("|") } == want)
    }

    @Test func theHead() {
        let head = """
        # Working with my "tracker" data (`to.atpota.tracker.*`)

        I track habits, goals, and metrics as records in **my own AT Protocol repo**,
        under the `to.atpota.tracker.*` collections. This explains how that data is modeled so you
        can help me read it and log to it. It's all standard `com.atproto.repo.*`
        records — there's no third-party API.

        ## My repo

        - **Handle:** `alice.test`
        - **DID:** `did:plc:abc`
        - **PDS:** resolve it from the DID (the DID doc's `#atproto_pds` service, via the PLC directory or `.well-known/did.json`).

        """
        let doc = Self.doc(Self.everyKind, handle: "alice.test", did: "did:plc:abc")
        #expect(doc.hasPrefix(head))
        #expect(doc.hasSuffix("under `lexicons/to.atpota.tracker.*.json`.\n"))
        #expect(doc.contains("${trackerUri}|${date}"), "the sample's own template, not ours")
        let bare = Self.doc([], handle: nil, did: nil)
        #expect(bare.contains("- **Handle:** `your-handle`\n- **DID:** `did:plc:...`\n"))
        #expect(bare.contains("\n| _(no manual trackers yet — create one in the app first)_ | | | | |\n"))
        let hosted = A.build(AgentContext(pdsEndpoint: "https://pds.example", viewer: Self.metric))
        #expect(hosted.contains("\n- **PDS:** `https://pds.example`\n"))
        let skill = A.skillFile(AgentContext(handle: "alice.test", viewer: Self.metric))
        #expect(Self.lines(skill)[..<5] == [
            "---", "name: tracker-log",
            "description: Read and log numbers, timed sessions, lists, and structured datasets stored in alice.test's AT Protocol repo as to.atpota.tracker.* records. Use when asked to log a habit, record a value, mark something done, log time spent, add a log entry, fill in a form/row, or check tracker progress.",
            "---", "# Working with my \"tracker\" data (`to.atpota.tracker.*`)",
        ])
    }

    // MARK: Which trackers

    @Test func whichAreNamed() {
        #expect(A.loggableTrackers(Self.everyKind).map { $0.value["name"]?.stringValue }
            == ["Water", "Mood", "Mood|B", "Run", "Steps", "", "Gym", "NoInput", "Focus", "Clock", "Journal", "Coffee", "Lifts"])
        #expect(A.spaceTrackersLeftOut(Self.everyKind) == [])
    }

    @Test func aSpaceIsNeverNamed() {
        let pulseUri = "\(Self.personal)/did:plc:x/to.atpota.tracker.number/pulse"
        func inSpace(_ value: JSONObject) -> TrackerRef {
            TrackerRef(uri: pulseUri, rkey: "pulse", collection: "to.atpota.tracker.number", value: value)
        }
        let pulse = inSpace(["name": "Resting pulse", "inputMethod": "value"])
        let notes = Self.tracker(.list, "notes", ["name": "Group notes", "inputMethod": "note"], space: Self.personal)
        let water = Self.tracker(.number, "water", ["name": "Water", "inputMethod": "counter"])
        let all = [water, pulse, notes]
        #expect(A.loggableTrackers(all) == [water])
        #expect(A.spaceTrackersLeftOut(all) == [pulse, notes])
        #expect(A.spaceTrackersLeftOut([
            inSpace(["name": "Old", "archivedAt": "2026-01-01T00:00:00Z"]),
            inSpace(["name": "Posts", "connection": ["collection": "app.bsky.feed.post"]]),
            Self.tracker(.project, "p", ["name": "Book"], space: Self.personal),
        ]) == [])
        let skill = A.skillFile(AgentContext(handle: "x.test", did: "did:plc:x", trackers: all, viewer: Self.metric))
        #expect(skill.contains("| Water |") && !skill.contains("Resting pulse") && !skill.contains("Group notes"))
        #expect(!skill.contains("/space/"))
    }

    // MARK: Units (D-24)

    @Test func whatAMeasureStores() {
        let sentence = "measures distance: `value` = round(m × 1000), metres (`m`) at scale 3, whatever unit I say it in. "
            + "Convert first: 1 km = 1000 m, 1 mi = 1609.344 m, 1 yd = 0.9144 m (e.g. 2.5 km → 2500000). "
            + "If a figure comes without a unit, ask which |"
        let metric = Self.doc(Self.measured), imperial = Self.doc(Self.measured, Self.imperial)
        #expect(Self.cell(metric, "Run") == sentence)
        #expect(Self.cell(imperial, "Run") == sentence.replacingOccurrences(of: "2.5 km → 2500000", with: "2.5 mi → 4023360"))
        let weight = "measures weight: `value` = round(g × 10), grams (`g`) at scale 1, whatever unit I say it in. "
            + "Convert first: 1 kg = 1000 g, 1 lb = 453.59237 g, 1 oz = 28.349523125 g (e.g. 2.5 lb → 11340). "
            + "`unitOverride` (lb) is only how I read it, never what is stored. If a figure comes without a unit, ask which |"
        #expect(Self.cell(metric, "Weight") == weight && Self.cell(imperial, "Weight") == weight)
        #expect(Self.cell(metric, "Temp").contains("Convert first: °C = (°F − 32) ÷ 1.8 (e.g. 2.5 °C → 250)."))
        #expect(Self.cell(imperial, "Temp").contains("(e.g. 2.5 °F → -1639)"))
        #expect(Self.cell(metric, "Strength")
            == "\(Self.plainForm); `weight` measures weight: grams (`g`) at scale 1, e.g. 2.5 kg → 25000 |")
        #expect(Self.cell(imperial, "Strength").hasSuffix("e.g. 2.5 lb → 11340 |"))
        let pool = Self.tracker(.number, "swim", ["name": "Swim", "inputMethod": "value", "dimension": "distance",
                                                  "unit": "m", "scale": 3, "unitOverride": "yd"])
        for viewer in [Self.metric, Self.imperial] {
            #expect(Self.cell(Self.doc([pool], viewer), "Swim").contains("e.g. 2.5 yd → 2286"), "the owner's pin, on any system")
        }
    }

    @Test func theMeasuredSection() {
        let section = """
        ### Measured trackers and columns

        A number tracker with input `value`, or a dataset `number` column, can name
        a `dimension`. Its figures are then **always stored in that dimension's base
        unit at a fixed scale**, whatever unit I say them in, and the record's own
        `unit` and `scale` already hold that base: `distance` and `elevation`: `m` at scale 3; `mass`: `g` at scale 1; `volume`: `ml` at scale 1; `length`: `m` at scale 4; `temperature`: `°C` at scale 2; `speed`: `m/s` at scale 3. Convert a figure to the
        base first, then scale it (5 km is 5000 m → `5000000`): 1 km = 1000 m, 1 mi = 1609.344 m, 1 yd = 0.9144 m, 1 kg = 1000 g, 1 lb = 453.59237 g, 1 oz = 28.349523125 g, 1 L = 1000 ml, 1 fl oz = 29.5735295625 ml, 1 cm = 0.01 m, 1 in = 0.0254 m, 1 mm = 0.001 m, 1 ft = 0.3048 m, °C = (°F − 32) ÷ 1.8, 1 km/h = 0.277777777778 m/s, 1 mph = 0.44704 m/s.
        `unitOverride` is only the unit I read it in, never what is stored. If I give
        a figure without a unit, ask which.

        ## Reading my data
        """
        for doc in [Self.doc([]), Self.doc(Self.measured, Self.imperial)] {
            #expect(doc.contains("on its existing rkey (never the day rkey).\n\n\(section)"))
            // The example row stays a free-text one.
            #expect(doc.contains("\"value\": 1005 }") && !doc.contains("1005000"))
        }
    }

    @Test func theDatasetSectionNamesAMeasuredColumn() {
        #expect(Self.doc(Self.measured).contains("""
          toggle is 1/0). A `number` column with a `dimension` stores its
          base unit instead (the example above has none). On Strength, `weight` measures weight: grams (`g`) at scale 1, e.g. 2.5 kg → 25000
          (see Measured trackers and columns).
        - `text` columns → `text`.
        """))
        let free = Self.doc([Self.tracker(.dataset, "n", ["name": "Notes", "inputMethod": "form",
                                                          "fields": [["key": "reps", "type": "number"]]])])
        #expect(free.contains("  toggle is 1/0).\n- `text` columns") && !free.contains("the example above has none"))
        #expect(Self.cell(free, "Notes") == "\(Self.plainForm) |")
    }

    // MARK: Private columns (D-26)

    static func ride(_ visibility: [String: String] = ["hr": "private", "calories": "unlisted"], more: [JSONValue] = [],
                     space: String? = nil) -> TrackerRef {
        func column(_ field: JSONObject) -> JSONValue {
            var field = field
            if let v = field["key"]?.stringValue.flatMap({ visibility[$0] }) { field["visibility"] = .string(v) }
            return .object(field)
        }
        return tracker(.dataset, "ride", ["name": "Ride", "inputMethod": "form", "visibility": "public", "fields": .array([
            column(["key": "distance", "label": "Distance", "type": "number", "dimension": "distance", "unit": "m", "scale": 3]),
            column(["key": "moving", "label": "Moving time", "type": "duration", "unit": "min", "scale": 0]),
            column(["key": "hr", "label": "Heart rate", "type": "number", "unit": "bpm", "scale": 0]),
            column(["key": "calories", "label": "Calories", "type": "number", "unit": "kcal", "scale": 0]),
        ] + more)], space: space)
    }

    static let lift = tracker(.dataset, "lift", ["name": "Lift", "inputMethod": "form",
                                                 "fields": [["key": "exercise", "type": "text"], ["key": "reps", "type": "number"]]])
    static let water = tracker(.number, "water", ["name": "Water", "inputMethod": "value", "unit": "glasses", "scale": 1])

    @Test func privateColumns() {
        #expect(A.privateColumns(Self.ride()) == ["hr"])
        #expect(A.privateColumns(Self.ride([:])) == [])
        #expect(A.privateColumns(Self.water) == [])
        #expect(A.privateColumns(Self.ride(space: Self.personal)) == [])
        #expect(A.privateColumns(nil) == [])
    }

    static let left = "; `hr` is private: leave it out (the app keeps its values in my private space)"
    static let columnNote = """

    - A column whose `visibility` is `private` keeps its values in my private
      space, apart from the entry: **never write it into an entry** (entries are
      public). Leave it out of `fields`. On Ride, `hr` is private.
      An `unlisted` column is written as usual (its values are still public data).
    """
    static let readNote = """

    - **A private column** (one whose `visibility` is `private`, like
      `hr` on Ride): its values aren't in `value.fields`. The app
      keeps them in my private space, which these reads don't reach.
    """

    @Test func aPrivateColumnIsLeftOut() {
        let doc = Self.doc([Self.ride(), Self.lift, Self.water])
        let row = Self.row(doc, "Ride")
        #expect(row.hasSuffix("\(Self.left) |") && row.contains("`distance` measures distance") && !row.contains("calories"))
        #expect(Self.cell(doc, "Lift") == "\(Self.plainForm) |")
        #expect(doc.contains("- `choice` columns → `choice` (one of the field's `vocabulary`).\(Self.columnNote)\n"))
        #expect(doc.contains("optional `value.choice` category.\(Self.readNote)\n"))
        let skill = A.skillFile(AgentContext(handle: "x.test", did: "did:plc:x", trackers: [Self.ride()], viewer: Self.metric))
        for text in [doc, skill] {
            for word in ["/space/", "entryPart", "to.atpota.tracker.personal"] { #expect(!text.contains(word), "\(word)") }
        }
        // Without one the document is as it was: those three lines are the only difference.
        let before = Self.doc([Self.ride([:]), Self.lift, Self.water])
        #expect(!before.lowercased().contains("private"))
        #expect(Self.doc([Self.ride(["hr": "unlisted", "calories": "unlisted"]), Self.lift, Self.water]) == before)
        let stripped = [Self.left, Self.columnNote, Self.readNote].reduce(doc) { $0.replacingOccurrences(of: $1, with: "") }
        #expect(stripped == before)
    }

    @Test func severalPrivateColumns() {
        let two = Self.doc([Self.ride(more: [["key": "spo2", "label": "SpO2", "type": "number", "visibility": "private"]])])
        #expect(Self.row(two, "Ride")
            .hasSuffix("; `hr` and `spo2` are private: leave them out (the app keeps their values in my private space) |"))
        #expect(two.contains("On Ride, `hr` is private."), "the section's example is the first")
        let three = Self.doc([Self.ride(["distance": "private", "moving": "private", "hr": "private"])])
        #expect(Self.row(three, "Ride").contains("; `distance`, `moving` and `hr` are private: leave them out"))
    }

    // MARK: Workouts (D-28)

    static func workout(_ sport: String?, _ name: String, columns: [String]? = nil, hidden: String? = nil,
                        space: String? = nil) -> TrackerRef {
        let fields = Workout.workoutColumns(Workout.sportEntry(sport ?? "run"), keys: columns).map { f in
            var f = f
            if let hidden, f["key"] == .string(hidden) { f["visibility"] = "private" }
            return JSONValue.object(f)
        }
        var value: JSONObject = ["name": .string(name), "inputMethod": "form", "entryMode": "workout", "fields": .array(fields)]
        if let sport { value["sport"] = .string(sport) }
        return tracker(.dataset, "w", value, space: space)
    }

    static func clause(_ sport: String) -> String {
        "; a \(sport) workout (`entryMode` workout, `sport` \(sport)): `moving` is moving time in whole seconds (scale 0)"
    }

    @Test func aWorkoutNamesItsSport() {
        let running = Self.workout("run", "Running"), swim = Self.workout("swim", "Pool swims")
        let doc = Self.doc([running, swim, Self.lift, Self.water])
        let run = Self.row(doc, "Running")
        #expect(run.hasSuffix("\(Self.clause("run")) |"))
        #expect(run.contains("`distance` measures distance: metres (`m`) at scale 3, e.g. 2.5 km → 2500000"))
        #expect(run.contains("; `elevation` measures elevation"))
        #expect(Self.row(doc, "Pool swims").hasSuffix("\(Self.clause("swim")) |"))
        #expect(Self.row(doc, "Pool swims").contains("e.g. 2.5 m → 2500"), "in the unit its sport reads")
        #expect(Self.row(Self.doc([swim], Self.imperial), "Pool swims").contains("e.g. 2.5 yd → 2286"))
        // As a plain form it reads as it always did: the clause is the only difference.
        var form = running
        form.value["entryMode"] = nil
        form.value["sport"] = nil
        let plain = Self.doc([form, Self.lift, Self.water])
        for word in ["workout", "entryMode", "sport"] { #expect(!plain.contains(word), "\(word)") }
        #expect(Self.doc([running, Self.lift, Self.water]).replacingOccurrences(of: Self.clause("run"), with: "") == plain)
    }

    @Test func aWorkoutsMovingTime() {
        func row(_ t: TrackerRef, _ name: String) -> String { Self.row(Self.doc([t]), name) }
        #expect(row(Self.workout("run", "Runs", hidden: "hr"), "Runs").hasSuffix("\(Self.left)\(Self.clause("run")) |"))
        #expect(row(Self.workout("run", "Runs", hidden: "moving"), "Runs").hasSuffix(
            "; `moving` is private: leave it out (the app keeps its values in my private space); a run workout (`entryMode` workout, `sport` run) |"))
        #expect(row(Self.workout("walk", "Walking", columns: ["distance"]), "Walking")
            .hasSuffix("; a walk workout (`entryMode` workout, `sport` walk) |"))
        #expect(row(Self.workout(nil, "Sessions"), "Sessions")
            .hasSuffix("; a workout (`entryMode` workout): `moving` is moving time in whole seconds (scale 0) |"))
        #expect(row(Self.workout("kayak", "Paddles"), "Paddles").contains("a kayak workout (`entryMode` workout, `sport` kayak)"))
        for bad in ["Not | a sport", "Run", "1run", String(repeating: "a", count: 33)] {
            #expect(row(Self.workout(bad, "Odd"), "Odd").contains("; a workout (`entryMode` workout)"), "\(bad)")
        }
        #expect(!Self.doc([Self.workout("run", "Running", space: Self.personal)]).contains("workout"))
    }

    // MARK: The preview account

    @Test func thePreviewAccount() throws {
        func skill(_ variant: String) throws -> (text: String, trackers: [TrackerRef]) {
            let alex = try PreviewAccount(variant)
            return (A.skillFile(AgentContext(handle: "alex.test", did: alex.did, trackers: alex.trackers, viewer: Self.metric)),
                    alex.trackers)
        }
        let plain = try skill("artboard").text
        #expect(!plain.contains("workout") && !plain.contains("entryMode"))
        let workouts = try skill("workouts").text
        for (name, sport) in [("Running", "run"), ("Cycling", "ride"), ("Pool swims", "swim")] {
            #expect(Self.row(workouts, name).contains("a \(sport) workout (`entryMode` workout, `sport` \(sport))"))
        }
        let hidden = try skill("metrics,private-fields")
        let forms = A.loggableTrackers(hidden.trackers).filter { !A.privateColumns($0).isEmpty }
        #expect(!forms.isEmpty)
        for t in forms {
            let row = Self.row(hidden.text, try #require(t.value["name"]?.stringValue))
            #expect(row.contains("`\(A.privateColumns(t)[0])`") && row.contains("private: leave"))
        }
        #expect(!hidden.text.contains("/space/"))
    }
}
