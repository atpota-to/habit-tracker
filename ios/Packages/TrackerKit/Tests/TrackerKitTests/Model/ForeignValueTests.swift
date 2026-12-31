// What someone else's record may bring onto a screen.

import Foundation
import Testing
@testable import TrackerKit

@Suite struct ForeignValueTests {
    /// What the app writes itself comes through as it was written.
    @Test func aRecordWithinTheLimitsIsNotTouched() {
        let record: JSONValue = [
            "name": "Läufe um 6 — früh 🏃🏽‍♀️", "description": "Two lines.\n\nAnd a third.", "unit": "km", "targetValue": 5,
            "note": .string(String(repeating: "é", count: 3000)), "polyline": .string(String(repeating: "_p~iF~ps|U", count: 720)),
            "allowlist": .array((0..<500).map { .string("did:plc:p\($0)") }), "title": "مرحبا بالعالم",
            "avatar": "https://cdn.example.com/a?x=1&y=2", "goal": ["type": "reach", "met": .null, "pinned": true],
        ]
        #expect(record.foreign == record)
        #expect(JSONValue.array([record]).foreign == .array([record]))
        for plain: JSONValue in [.null, "", 0, 1.5, false, [], [:]] { #expect(plain.foreign == plain) }
    }

    @Test func aTextIsNoLongerThanItsKind() {
        let long = String(repeating: "lorem ipsum ", count: 90_000)
        func length(_ key: String, _ text: String) -> Int { JSONValue.object([key: .string(text)]).foreign.objectValue?[key]?.stringValue?.count ?? -1 }
        #expect(length("name", long) == 200)
        #expect(length("name", String(repeating: "W", count: 900_000)) == 200)
        #expect(length("name", "http://" + long) == 200)
        #expect(length("handle", String(repeating: "a.", count: 126)) == 252)
        #expect(length("expr", String(repeating: "a + ", count: 128)) == 512)
        #expect(length("note", long) == 3000)
        #expect(length("polyline", String(repeating: "_p", count: 90_000)) == 7200)
        #expect(length("uri", "at://" + String(repeating: "a", count: 90_000)) == 3000)
        #expect(length("uri", "at:space/did:web:" + String(repeating: "a", count: 400) + "/x/y") == 421)
        // One character, of four hundred thousand marks.
        let marked = JSONValue.object(["name": .string("a" + String(repeating: "\u{301}", count: 400_000))]).foreign.objectValue?["name"]?.stringValue
        #expect(marked?.unicodeScalars.count == 9)
    }

    /// It is written back as it was read when the role is saved: cut, it would
    /// lose the actions that narrow it.
    @Test func whatARoleAllowsComesWhole() {
        let allows = "space:x?" + String(repeating: "collection=app.ethogram.number&", count: 12) + "action=read"
        let group = "did:plc:walkers", role: JSONValue = ["permissions": [.string(allows)], "displayName": "Coach"]
        let row: JSONValue = ["did": .string(group), "collection": .string(AtGrp.role), "rkey": "coach", "uri": "x", "value": role]
        let roster = AtGroupRoster(records: [SpaceReadRecord(json: row, reader: "did:plc:me")].compactMap(\.self), group: group)
        #expect(AtGroups.roleRecord(AtGroupAdmin.roleDraft(roster.role("coach")))["permissions"] == [.string(allows)])
    }

    @Test func aListIsNoLongerThanAnyOfThem() {
        let steps = JSONValue.array((0..<30_000).map { ["title": .string("Step \($0)")] })
        let page = JSONValue.array([["value": ["milestones": steps]]]).foreign
        #expect(page.arrayValue?.first?.objectValue?["value"]?.objectValue?["milestones"]?.arrayValue?.count == 500)
        // The rows of an answer are not a record's.
        #expect(JSONValue.array(Array(repeating: ["a": 1], count: 2000)).foreign.arrayValue?.count == 2000)
    }

    @Test func aListInAListInAList() {
        var deep: JSONValue = "in here"
        for _ in 0..<400 { deep = .array([deep]) }
        #expect(!JSONValue.object(["goal": deep, "name": "Run"]).foreign.nests(past: 32))
    }

    /// As a page of the web's draws them.
    @Test func aNameIsOneLine() {
        let record: JSONValue = ["name": "Tom\n\n\n\n Vega\t ", "choice": "a  b", "vocabulary": ["One\r\nword"], "note": "Dry.\n\n\n\n\n\n\nAt last.\n\nYes."]
        let held = record.foreign.objectValue ?? [:]
        #expect(held["name"] == "Tom Vega ")
        #expect(held["choice"] == "a b")
        #expect(held["vocabulary"] == ["One word"])
        #expect(held["note"] == "Dry.\n\n\nAt last.\n\nYes.")
    }

    @Test(arguments: ["\u{200B}", "\u{202E}\u{2060}", " \u{3164}\n", "\u{2800}\u{2800}", "\u{E0001}\u{AD}", "   ", "\u{7}"])
    func aNameWithNothingToSeeIsNone(_ name: String) {
        #expect(JSONValue.object(["name": .string(name)]).foreign.objectValue?["name"] == "")
        let later = String(repeating: "\u{200B}", count: 300) + "Run"
        #expect(JSONValue.object(["name": .string(later)]).foreign.objectValue?["name"] == "")
    }

    /// The index keeps `unknown` for an account whose handle it can't confirm.
    @Test(arguments: ["handle", "actor_handle", "participant_handle"])
    func anUnknownHandleIsNone(_ key: String) {
        let row = JSONValue.array([[key: "unknown", "name": "unknown"]]).foreign
        #expect(row == .array([[key: "", "name": "unknown"]]))
        #expect(JSONValue.object([key: "unknown.test"]).foreign == .object([key: "unknown.test"]))
    }

    /// `U+202E` turns round what it stands in front of, to the end of the paragraph.
    @Test func aNameTurnsOnlyItself() {
        func held(_ text: String) -> String? { JSONValue.object(["displayName": .string(text)]).foreign.objectValue?["displayName"]?.stringValue }
        #expect(held("Mira \u{202E}")?.unicodeScalars.elementsEqual("Mira \u{202E}\u{202C}".unicodeScalars) == true)
        #expect(held("\u{2067}a\u{202E}b")?.unicodeScalars.elementsEqual("\u{2067}a\u{202E}b\u{202C}\u{2069}".unicodeScalars) == true)
        let closed = "\u{2067}a\u{202E}b\u{2069}c"
        #expect(held(closed)?.unicodeScalars.elementsEqual(closed.unicodeScalars) == true)
    }
}
