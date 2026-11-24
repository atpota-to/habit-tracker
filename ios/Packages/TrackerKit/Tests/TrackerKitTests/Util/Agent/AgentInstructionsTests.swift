import Foundation
import Testing
@testable import TrackerKit

/// `AgentInstructions` against utils/agentInstructions.js: 05 §5.16's
/// documents byte for byte (length, lines, SHA-256), check-you's space
/// trackers, Apple Health's links (00 C-8), then every row of
/// `js-readers-agent.json`.
@Suite struct AgentInstructionsTests {
    static func fixture() throws -> JSAgentFixture {
        try JSReadersFixture.load("js-readers-agent", as: JSAgentFixture.self)
    }

    static func set(_ name: String, in fixture: JSAgentFixture) throws -> [TrackerRef] {
        try (try #require(fixture.sets[name], "no set \(name)")).map(JSReadersFixture.tracker)
    }

    /// `length` as JS counts it: UTF-16 code units.
    static func length(_ s: String) -> Int { s.utf16.count }
    static func lines(_ s: String) -> Int { s.split(separator: "\n", omittingEmptySubsequences: false).count }

    // MARK: 05 §5.16

    @Test func loggableTrackersOfTheFixture() throws {
        let trackers = try Self.set("spec", in: Self.fixture())
        #expect(AgentInstructions.loggableTrackers(trackers, healthDevice: nil).map(\.tracker.name)
            == ["Water", "Mood", "Mood|B", "Run", "Steps", "", "Gym", "NoInput", "Focus", "Clock", "Journal", "Coffee", "Lifts"])
    }

    @Test func theTable() throws {
        let trackers = try Self.set("spec", in: Self.fixture())
        let doc = AgentInstructions.build(AgentContext(handle: "alice.test", did: "did:plc:abc", trackers: trackers), healthDevice: nil)
        let table = #"""
        | Name | Substrate | Input | Tracker AT-URI | What to write |
        | --- | --- | --- | --- | --- |
        | Water | number | counter | `at://did:plc:abc/to.atpota.tracker.number/w1` | the day's count — a non-negative integer (e.g. 1, 2, 3…); `0` clears it (scale 0) |
        | Mood | number | rating | `at://did:plc:abc/to.atpota.tracker.number/m1` | a plain integer from 0 to 10 (rating) |
        | Mood\|B | number | rating | `at://did:plc:abc/to.atpota.tracker.number/m2` | a plain integer from 1 to 5 (rating) |
        | Run | number | value | `at://did:plc:abc/to.atpota.tracker.number/r1` | scaled integer = round(value × 100) (scale 2, unit km; e.g. 2.5 km → 250) |
        | Steps | number | value | `at://did:plc:abc/to.atpota.tracker.number/r2` | plain integer in steps (e.g. 7 steps → 7) |
        | (unnamed) | number | value | `at://did:plc:abc/to.atpota.tracker.number/r3` | plain integer (e.g. 7 → 7) |
        | Gym | number | toggle | `at://did:plc:abc/to.atpota.tracker.number/g1` | use `1` to mark done today, `0` to clear it |
        | NoInput | number | — | `at://did:plc:abc/to.atpota.tracker.number/n1` | plain integer (e.g. 7 → 7) |
        | Focus | time | clock | `at://did:plc:abc/to.atpota.tracker.time/t1` | append a session (TID rkey); `value` = the duration in **whole seconds** (scale 0), with `startedAt`/`endedAt` + optional `choice` (a category); see the time section |
        | Clock | time | clock | `at://did:plc:abc/to.atpota.tracker.time/t2` | append a session (TID rkey); `value` = the duration in **whole seconds** (scale 0), with `startedAt`/`endedAt`; see the time section |
        | Journal | list | note | `at://did:plc:abc/to.atpota.tracker.list/l1` | append a page (TID rkey); `value` is always `1` — the payload is `note` (+ optional `title`) (+ up to 4 images); see the list section |
        | Coffee | list | choice | `at://did:plc:abc/to.atpota.tracker.list/l2` | append a page (TID rkey); `value` is always `1` — the payload is `note` / `choice` (+ up to 4 images); see the list section |
        | Lifts | dataset | form | `at://did:plc:abc/to.atpota.tracker.dataset/d1` | append a row (TID rkey); **omit `value`** — the data goes in `fields[]`; see the dataset section |
        """#
        #expect(doc.contains(table + "\n\n"))
    }

    @Test func wholeDocuments() throws {
        let trackers = try Self.set("spec", in: Self.fixture())
        let alice = AgentInstructions.build(AgentContext(handle: "alice.test", did: "did:plc:abc", trackers: trackers), healthDevice: nil)
        #expect(Self.length(alice) == 15723 && Self.lines(alice) == 323)
        #expect(JSReadersFixture.sha256(alice) == "389a41c09b6fb97d292f413d1616f291821151604909f3f8a05ccd78d961b2b8")
        let empty = AgentInstructions.build(AgentContext(), healthDevice: nil)
        #expect(Self.length(empty) == 13762)
        #expect(JSReadersFixture.sha256(empty) == "9930caa0959a4b1923e82ace3abf20276014138fec800ad0771f6530a55adb8b")
        let skill = AgentInstructions.skillFile(AgentContext(handle: "alice.test"), healthDevice: nil)
        #expect(Self.length(skill) == 14089)
        #expect(JSReadersFixture.sha256(skill) == "9caa163e9b2ecc05f144e9ae61425a893e863af6828dbe4f2e7e6d8a4ece2c7a")

        // The 13th line is the blank one after the PDS line.
        #expect(alice.split(separator: "\n", omittingEmptySubsequences: false).prefix(13).joined(separator: "\n") == #"""
        # Working with my "tracker" data (`to.atpota.tracker.*`)

        I track habits, goals, and metrics as records in **my own AT Protocol repo**,
        under the `to.atpota.tracker.*` collections. This explains how that data is modeled so you
        can help me read it and log to it. It's all standard `com.atproto.repo.*`
        records — there's no third-party API.

        ## My repo

        - **Handle:** `alice.test`
        - **DID:** `did:plc:abc`
        - **PDS:** resolve it from the DID (the DID doc's `#atproto_pds` service, via the PLC directory or `.well-known/did.json`).

        """#)

        #expect(empty.contains("- **Handle:** `your-handle`\n- **DID:** `did:plc:...`\n"))
        #expect(empty.contains("\n| _(no manual trackers yet \u{2014} create one in the app first)_ | | | | |\n"))
        let pds = AgentInstructions.build(AgentContext(pdsEndpoint: "https://pds.example"), healthDevice: nil)
        #expect(pds.contains("\n- **PDS:** `https://pds.example`\n"))
        #expect(skill.split(separator: "\n", omittingEmptySubsequences: false).prefix(5).joined(separator: "\n") == """
        ---
        name: tracker-log
        description: Read and log numbers, timed sessions, lists, and structured datasets stored in alice.test's AT Protocol repo as to.atpota.tracker.* records. Use when asked to log a habit, record a value, mark something done, log time spent, add a log entry, fill in a form/row, or check tracker progress.
        ---
        # Working with my "tracker" data (`to.atpota.tracker.*`)
        """)
        for doc in [alice, empty, skill] {
            #expect(doc.hasSuffix("The full record schemas live in the app's source under `lexicons/to.atpota.tracker.*.json`.\n"))
        }
    }

    // MARK: check-you: never a tracker in a space

    @Test func spaceTrackersAreLeftOut() throws {
        let fixture = try Self.fixture()
        let all = try Self.set("spaces", in: fixture)
        let ts = Array(all.prefix(3))
        #expect(AgentInstructions.loggableTrackers(ts, healthDevice: nil).map(\.tracker.name) == ["Water"])
        #expect(AgentInstructions.spaceTrackersLeftOut(ts, healthDevice: nil).map(\.tracker.name) == ["Resting pulse", "Group notes"])
        // An archived one, a project and a connected number are left out anyway.
        #expect(AgentInstructions.spaceTrackersLeftOut(Array(all.dropFirst(3)), healthDevice: nil).isEmpty)
        #expect(AgentInstructions.loggableTrackers(Array(all.dropFirst(3)), healthDevice: nil).isEmpty)
        #expect(AgentInstructions.spaceTrackersLeftOut([], healthDevice: nil).isEmpty)
        let doc = AgentInstructions.skillFile(AgentContext(handle: "x.test", did: "did:plc:x", trackers: ts), healthDevice: nil)
        #expect(doc.contains("Water") && !doc.contains("Resting pulse") && !doc.contains("Group notes") && !doc.contains("/space/"))
    }

    // MARK: 00 C-8: a tracker Apple Health fills in is not named

    @Test func appleHealthTrackersAreLeftOut() {
        func tracker(_ rkey: String, _ value: JSONObject) -> TrackerRef {
            TrackerRef(uri: "at://did:plc:x/to.atpota.tracker.number/\(rkey)", rkey: rkey, collection: TrackerCollection.number.nsid, value: value)
        }
        let steps = tracker("steps", ["name": "Steps", "inputMethod": "counter", "health": ["metric": "steps", "direction": "read"]])
        let saved = tracker("water", ["name": "Water", "inputMethod": "counter", "health": ["metric": "water", "direction": "write"]])
        let mood = tracker("mood", ["name": "Mood", "inputMethod": "rating"])
        let ts = [steps, saved, mood]
        #expect(AgentInstructions.loggableTrackers(ts, healthDevice: nil).map(\.tracker.name) == ["Water", "Mood"])
        // A sensitive type's link is only on this device.
        let held: JSONObject = ["metric": "stateOfMind", "direction": "read"]
        let device = HealthDeviceState(trackers: [mood.uri: HealthDeviceEntry(syncHere: true, metric: "stateOfMind", localLink: held)])
        #expect(AgentInstructions.loggableTrackers(ts, healthDevice: device).map(\.tracker.name) == ["Water"])
        let doc = AgentInstructions.build(AgentContext(trackers: ts), healthDevice: device)
        #expect(doc.contains("| Water |") && !doc.contains("| Mood |") && !doc.contains("| Steps |"))
    }

    // MARK: Generated (js-readers-agent.json)

    /// Whole scales past 10^22 print V8's `10 ** n`, which is neither the
    /// nearest double everywhere (26 and 29 are one ulp off it) nor glibc's
    /// `pow` (which is off at 23). The JS's own rows.
    @Test func largeWholeScalesPrintV8sPower() {
        func row(_ scale: JSONValue) -> String {
            let t = TrackerRef(uri: "at://did:plc:x/to.atpota.tracker.number/a", rkey: "a", collection: TrackerCollection.number.nsid,
                               value: ["name": "R", "inputMethod": "value", "unit": "km", "scale": scale])
            return AgentInstructions.valueGuidance(t)
        }
        #expect(row(22) == "scaled integer = round(value \u{D7} 1e+22) (scale 22, unit km; e.g. 2.5 km \u{2192} 2.5e+22)")
        #expect(row(23) == "scaled integer = round(value \u{D7} 1e+23) (scale 23, unit km; e.g. 2.5 km \u{2192} 2.5e+23)")
        #expect(row(26) == "scaled integer = round(value \u{D7} 9.999999999999999e+25) (scale 26, unit km; e.g. 2.5 km \u{2192} 2.4999999999999997e+26)")
        #expect(row(29) == "scaled integer = round(value \u{D7} 1.0000000000000001e+29) (scale 29, unit km; e.g. 2.5 km \u{2192} 2.5e+29)")
        #expect(row(308) == "scaled integer = round(value \u{D7} 1e+308) (scale 308, unit km; e.g. 2.5 km \u{2192} Infinity)")
        #expect(row(309) == "scaled integer = round(value \u{D7} Infinity) (scale 309, unit km; e.g. 2.5 km \u{2192} Infinity)")
        #expect(row(.double(1e21)) == "scaled integer = round(value \u{D7} Infinity) (scale 1e+21, unit km; e.g. 2.5 km \u{2192} Infinity)")
    }

    /// `v8Pow10(n)` is V8's `10 ** n` for every whole n the fixture holds.
    @Test func powersOfTenMatchV8() throws {
        let fixture = try Self.fixture()
        #expect(fixture.pow10.count == 331)
        var m = Mismatches()
        for (n, js) in fixture.pow10.enumerated() {
            m.checkText(jsNumberString(AgentInstructions.v8Pow10(Double(n))), js, "10 ** \(n)")
        }
        m.report("10 ** n")
    }

    @Test func matchesTheJS() throws {
        let fixture = try Self.fixture()
        var m = Mismatches()
        for row in fixture.docs {
            let trackers = try row.ctx.set.map { try Self.set($0, in: fixture) } ?? []
            let ctx = AgentContext(handle: row.ctx.handle, did: row.ctx.did, pdsEndpoint: row.ctx.pdsEndpoint, trackers: trackers)
            let doc = row.call == "skill" ? AgentInstructions.skillFile(ctx, healthDevice: nil) : AgentInstructions.build(ctx, healthDevice: nil)
            if let text = row.text { m.checkText(doc, text, "text of \(row.name)") }
            m.check(Self.length(doc), row.length, "length of \(row.name)")
            m.check(Self.lines(doc), row.lines, "lines of \(row.name)")
            m.check(JSReadersFixture.sha256(doc), row.sha256, "SHA-256 of \(row.name)")
        }
        for row in fixture.lists {
            let trackers = try Self.set(row.set, in: fixture)
            m.check(AgentInstructions.loggableTrackers(trackers, healthDevice: nil).map(\.uri), row.loggable, "loggable of \(row.set)")
            m.check(AgentInstructions.spaceTrackersLeftOut(trackers, healthDevice: nil).map(\.uri), row.spaceLeftOut, "left out of \(row.set)")
            let doc = AgentInstructions.build(AgentContext(trackers: trackers), healthDevice: nil)
            m.checkText(Self.tableRows(doc), row.rows, "rows of \(row.set)")
        }
        m.report("agentInstructions")
    }

    /// The table body: the lines after the header's rule, up to a blank one.
    static func tableRows(_ doc: String) -> String {
        let lines = doc.split(separator: "\n", omittingEmptySubsequences: false).map(String.init)
        guard let at = lines.firstIndex(of: "| --- | --- | --- | --- | --- |") else { return "" }
        return lines[(at + 1)...].prefix { !$0.isEmpty }.joined(separator: "\n")
    }
}
