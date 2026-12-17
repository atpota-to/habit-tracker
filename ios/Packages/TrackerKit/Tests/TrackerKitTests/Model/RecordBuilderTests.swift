// The pure halves of `trackerService.js` (docs/ios/port/01-model.md §4.15,
// vectors §6.11 and §6.12; compared with `.sortedKeys`). The rows past the
// spec's were computed by Node 22 on the same inputs.

import Foundation
import Testing
@testable import TrackerKit

@Suite struct RecordBuilderTests {
    static let trackerUri = "at://did:plc:abc/to.atpota.tracker.number/3kabc"
    static let now = "2026-10-20T08:00:00.000Z"
    static let later = "2026-10-21T09:00:00.000Z"

    private func sortedJSON<T: Encodable>(_ value: T) throws -> String {
        let encoder = TrackerJSON.encoder
        encoder.outputFormatting.insert(.sortedKeys)
        return String(decoding: try encoder.encode(value), as: UTF8.self)
    }

    // MARK: §6.11 projectPercent

    private func project(_ milestones: JSONValue) -> TrackerValue { TrackerValue(raw: ["milestones": milestones]) }

    @Test func projectPercentVector() {
        let linked: JSONValue = [["trackerUri": "u"], ["done": true]]
        #expect(RecordBuilders.projectPercent(project([])) == 0)
        #expect(RecordBuilders.projectPercent(project([["done": true], ["done": false]])) == 0.5)
        #expect(RecordBuilders.projectPercent(project([["done": true, "weight": 3], ["done": false, "weight": 1]])) == 0.75)
        #expect(RecordBuilders.projectPercent(project(linked)) == 0.5)
        #expect(RecordBuilders.projectPercent(project(linked)) { _ in true } == 1)
        #expect(RecordBuilders.projectPercent(project(linked)) { _ in nil } == 0.5)
        #expect(RecordBuilders.projectPercent(project([["done": true, "weight": 0], ["done": false, "weight": 2]]))
            == 0.3333333333333333)
        #expect(RecordBuilders.projectPercent(nil) == 0)
    }

    @Test func projectPercentEdges() {
        // Node: weights summing to 0 give 0; a truthy non-number weight is
        // Number(w); `!!m.done`; an empty trackerUri is not linked; a
        // milestones value that isn't an array is no steps.
        #expect(RecordBuilders.projectPercent(project([["done": true, "weight": -1], ["done": false, "weight": 1]])) == 0)
        #expect(RecordBuilders.projectPercent(project([["done": "yes", "weight": 2.5], ["done": 0, "weight": true]]))
            == 0.7142857142857143)
        #expect(RecordBuilders.projectPercent(project([["trackerUri": "", "done": true]])) == 1)
        #expect(RecordBuilders.projectPercent(project([:])) == 0)
        #expect(RecordBuilders.projectPercent(project([["trackerUri": "u", "done": true]])) { _ in false } == 0)
        // resolveDone sees the step.
        var seen: [String] = []
        _ = RecordBuilders.projectPercent(project([["id": "s1", "trackerUri": "u"]])) { step in
            seen.append(step.id ?? "")
            return true
        }
        #expect(seen == ["s1"])
    }

    // MARK: §6.12 Record builders

    @Test func numberEntryVector() throws {
        let entry = RecordBuilders.numberEntry(trackerUri: Self.trackerUri, date: "2026-10-20", value: 15, note: nil,
                                               visibility: .public, now: Self.now)
        #expect(try sortedJSON(entry) == #"{"$type":"to.atpota.tracker.entry","createdAt":"2026-10-20T08:00:00.000Z","date":"2026-10-20","tracker":"at://did:plc:abc/to.atpota.tracker.number/3kabc","trackerKind":"number","value":15,"visibility":"public"}"#)
        #expect(deterministicEntryRkey(trackerUri: Self.trackerUri, date: "2026-10-20") == "p253xkuz3ucjy")
        let empty = RecordBuilders.numberEntry(trackerUri: Self.trackerUri, date: "2026-10-20", value: 15, note: "",
                                               visibility: .public, now: Self.now)
        #expect(empty.raw["note"] == nil)
        let spaces = RecordBuilders.numberEntry(trackerUri: Self.trackerUri, date: "2026-10-20", value: 15, note: "  ",
                                                visibility: .public, now: Self.now)
        #expect(spaces.note == "  ")                       // the service doesn't trim
        let unlisted = RecordBuilders.numberEntry(trackerUri: Self.trackerUri, date: "2026-10-20", value: 0, note: nil,
                                                  now: Self.now)
        #expect(unlisted.visibility == .unlisted)
        #expect(unlisted.raw["value"] == .int(0))          // a toggle's 0 is written
    }

    @Test func appendedEntryList() throws {
        let input = RecordBuilders.AppendEntryInput(trackerUri: "T", substrate: .list, date: "2026-10-20",
                                                    note: "Planted tomatoes", title: "", choice: nil, fields: nil,
                                                    images: [], visibility: .unlisted)
        let entry = RecordBuilders.appendedEntry(input, now: Self.now)
        #expect(Set(entry.raw.keys) == ["$type", "tracker", "trackerKind", "date", "visibility", "createdAt", "value", "note"])
        #expect(try sortedJSON(entry) == #"{"$type":"to.atpota.tracker.entry","createdAt":"2026-10-20T08:00:00.000Z","date":"2026-10-20","note":"Planted tomatoes","tracker":"T","trackerKind":"list","value":1,"visibility":"unlisted"}"#)
    }

    @Test func appendedEntryDataset() throws {
        let fields = [FieldValue(raw: ["key": "reps", "value": 10]), FieldValue(raw: ["key": "weight", "value": 625])]
        let entry = RecordBuilders.appendedEntry(
            .init(trackerUri: "T", substrate: .dataset, date: "2026-10-20", fields: fields), now: Self.now)
        #expect(entry.fields?.count == 2)
        #expect(!entry.hasValueKey)
        #expect(entry.trackerKind == .dataset)
        #expect(try sortedJSON(entry) == #"{"$type":"to.atpota.tracker.entry","createdAt":"2026-10-20T08:00:00.000Z","date":"2026-10-20","fields":[{"key":"reps","value":10},{"key":"weight","value":625}],"tracker":"T","trackerKind":"dataset","visibility":"unlisted"}"#)
        let none = RecordBuilders.appendedEntry(
            .init(trackerUri: "T", substrate: .dataset, date: "2026-10-20", fields: []), now: Self.now)
        #expect(none.raw["fields"] == nil)
        // Title, choice and images when non-empty.
        let image = EntryImage(raw: ["image": ["$type": "blob", "ref": ["$link": "bafk"]], "alt": "a"])
        let full = RecordBuilders.appendedEntry(
            .init(trackerUri: "T", substrate: .list, date: "2026-10-20", note: "n", title: "t", choice: "c",
                  images: [image], visibility: .public), now: Self.now)
        #expect(full.title == "t" && full.choice == "c" && full.images?.count == 1 && full.visibility == .public)
    }

    @Test func stripLinkedDoneVector() {
        let input: [JSONValue] = [
            ["id": "a", "title": "A", "done": true, "doneAt": "X"],
            ["id": "b", "title": "B", "trackerUri": "U", "done": true, "doneAt": "Y", "order": 1],
            "junk", .null,
        ]
        let want: [JSONValue] = [
            ["id": "a", "title": "A", "done": true, "doneAt": "X"],
            ["id": "b", "title": "B", "trackerUri": "U", "order": 1],
            "junk", .null,
        ]
        #expect(RecordBuilders.stripLinkedDone(input) == want)
        // An empty trackerUri is not linked.
        #expect(RecordBuilders.stripLinkedDone([["trackerUri": "", "done": true]]) == [["trackerUri": "", "done": true]])
    }

    @Test func toggledMilestonesVector() {
        #expect(RecordBuilders.toggledMilestones([["id": "a", "done": false]], id: "a", now: Self.now)
            == [["id": "a", "done": true, "doneAt": .string(Self.now)]])
        #expect(RecordBuilders.toggledMilestones([["id": "a", "done": true, "doneAt": "X"]], id: "a", now: Self.now)
            == [["id": "a", "done": false]])
        let linked: [JSONValue] = [["id": "b", "trackerUri": "U"]]
        #expect(RecordBuilders.toggledMilestones(linked, id: "b", now: Self.now) == linked)
        let ms: [JSONValue] = [["id": "a", "done": false], "junk", ["id": "c"]]
        #expect(RecordBuilders.toggledMilestones(ms, id: "zzz", now: Self.now) == ms)
        // No `done` toggles to true (JS `!undefined`).
        #expect(RecordBuilders.toggledMilestones([["id": "c"]], id: "c", now: Self.now)
            == [["id": "c", "done": true, "doneAt": .string(Self.now)]])
    }

    @Test func serviceTrackerVector() throws {
        let made = RecordBuilders.serviceTracker(.number, fields: ["name": .set("Run"), "inputMethod": .set("value")],
                                                 now: Self.now)
        #expect(try sortedJSON(made) == #"{"$type":"to.atpota.tracker.number","createdAt":"2026-10-20T08:00:00.000Z","inputMethod":"value","name":"Run","updatedAt":"2026-10-20T08:00:00.000Z","visibility":"unlisted"}"#)
        let open = RecordBuilders.serviceTracker(.number, fields: ["name": .set("Run"), "visibility": .set("public")],
                                                 now: Self.now)
        #expect(open.visibility == .public)                // fields win
        let time = RecordBuilders.serviceTracker(.time, fields: RecordPatch(), now: Self.now)
        #expect(time.lexType == "to.atpota.tracker.time")
        #expect(time.createdAt == Self.now && time.updatedAt == Self.now)
    }

    @Test func updatedTrackerVector() throws {
        let existing = TrackerValue(raw: [
            "$type": "to.atpota.tracker.list", "name": "Run", "futureKey": 1, "goal": ["type": "streak"],
            "createdAt": .string(Self.now), "updatedAt": .string(Self.now),
        ])
        let updated = RecordBuilders.updatedTracker(existing, .number, fields: RecordPatch(removing: ["goal"]),
                                                    now: Self.later)
        #expect(updated.raw["futureKey"] == 1)
        #expect(updated.raw["goal"] == nil)
        #expect(updated.lexType == "to.atpota.tracker.number")     // re-stamped
        #expect(updated.updatedAt == Self.later)
        #expect(updated.createdAt == Self.now)
        #expect(try sortedJSON(updated) == #"{"$type":"to.atpota.tracker.number","createdAt":"2026-10-20T08:00:00.000Z","futureKey":1,"name":"Run","updatedAt":"2026-10-21T09:00:00.000Z"}"#)
        // A `$type` in the fields never wins over the stamp.
        let typed = RecordBuilders.updatedTracker(existing, .list, fields: ["$type": .set("x")], now: Self.later)
        #expect(typed.lexType == "to.atpota.tracker.list")
    }
}
