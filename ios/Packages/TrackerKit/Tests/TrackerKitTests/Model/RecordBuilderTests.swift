import Foundation
import Testing
import TrackerKit

/// `Model/RecordBuilders.swift` (01 §3.7 to §3.11, §4.15) against
/// trackerService.js's own writers, run with an agent that keeps the record
/// each one puts (`js-model-builders.json`), and 01 §6.11 and §6.12's
/// vectors.
@Suite struct RecordBuilderTests {
    // MARK: The fixture

    struct Fixture: Decodable {
        var created: [Created]
        var typed: [Created]
        var updated: [Updated]
        var numbers: [NumberRow]
        var appended: [Appended]
        var stripped: [Stripped]
        var toggled: [Toggled]
        var percents: [Percent]

        /// `createTracker(agent, did, substrate, fields)` at `now`. The
        /// keys of `removed` are fields set to `undefined`. No `fields` is
        /// the call without them.
        struct Created: Decodable {
            var substrate: String
            var fields: JSONObject?
            var removed: [String]
            var now: String
            var record: JSONObject
        }

        /// `updateTracker(agent, did, substrate, rkey, fields)` at `now`,
        /// where a read of the tracker returns `existing`.
        struct Updated: Decodable {
            var substrate: String
            var existing: JSONObject
            var fields: JSONObject
            var removed: [String]
            var now: String
            var record: JSONObject
        }

        /// `logNumber(agent, did, { trackerUri, date, value, note, visibility })`
        /// at `now`, and the `rkey` it put at.
        struct NumberRow: Decodable {
            var trackerUri: String
            var date: String
            var value: Int
            var note: String?
            var visibility: String?
            var now: String
            var rkey: String
            var record: JSONObject
        }

        /// `appendEntry(agent, did, input)` at `now`.
        struct Appended: Decodable {
            var input: Input
            var now: String
            var record: JSONObject

            struct Input: Decodable {
                var trackerUri: String
                var substrate: String
                var date: String
                var note: String?
                var title: String?
                var choice: String?
                var fields: [JSONObject]?
                var images: [JSONObject]?
                var visibility: String?
            }
        }

        /// `stripLinkedDone(milestones)`.
        struct Stripped: Decodable {
            var milestones: [JSONValue]
            var stripped: [JSONValue]
        }

        /// `toggleMilestone(agent, did, rkey, id)` at `now`: `mapped` is what
        /// its mapper makes of the steps, and `result` the steps it puts,
        /// which are those passed through `stripLinkedDone`. `throws` where
        /// the JS throws, and then there is neither.
        struct Toggled: Decodable {
            var milestones: [JSONValue]
            var id: String
            var now: String
            var mapped: [JSONValue]?
            var result: [JSONValue]?
            var `throws`: Bool?
        }

        /// `projectPercent(project, { resolveDone })` as the bits of a
        /// double. No `project` is `undefined` or `null`. `resolve` names
        /// the `resolveDone`.
        struct Percent: Decodable {
            var project: JSONObject?
            var resolve: String
            var x: String?
            var `throws`: Bool?
        }

        static func load() throws -> Fixture {
            try JSCoreFixture.load("js-model-builders")
        }
    }

    private static func patch(_ fields: JSONObject?, removing removed: [String]) -> RecordPatch {
        RecordPatch(fields ?? [:], removing: Set(removed))
    }

    private static func substrate(_ name: String) throws -> Substrate {
        try #require(Substrate(rawValue: name), "\(name) is no substrate")
    }

    private static func visibility(_ name: String?) throws -> TrackerVisibility? {
        try name.map { try #require(TrackerVisibility(rawValue: $0), "\($0) is no visibility") }
    }

    /// The fixture's `resolveDone`s, by name. `none` is no function at all.
    private static func resolver(_ name: String) throws -> ((Milestone) -> Bool?)? {
        switch name {
        case "none": return nil
        case "true": return { _ in true }
        case "false": return { _ in false }
        case "null": return { _ in nil }
        // By the step it is handed.
        case "byId": return { step in step.id == "a" ? true : step.id == "b" ? false : nil }
        default:
            Issue.record("the fixture names a resolveDone this test does not have: \(name)")
            return nil
        }
    }

    /// The same number: the same bits, or both NaN.
    private static func same(_ a: Double, _ b: Double) -> Bool {
        a.bitPattern == b.bitPattern || (a.isNaN && b.isNaN)
    }

    private static func text(_ value: JSONValue) -> String {
        (try? TrackerJSON.encode(value)).map { String(decoding: $0, as: UTF8.self) } ?? "\(value)"
    }

    private static let tracker = "at://did:plc:abc/to.atpota.tracker.number/3kabc"
    private static let now = "2026-10-20T08:00:00.000Z"

    // MARK: 01 §6.11

    @Test func theSpecsProjectPercent() {
        func project(_ milestones: [JSONValue]) -> TrackerValue {
            TrackerValue(raw: ["milestones": .array(milestones)])
        }
        let linked: [JSONValue] = [["trackerUri": "u"], ["done": true]]
        #expect(RecordBuilders.projectPercent(project([])) == 0)
        #expect(RecordBuilders.projectPercent(project([["done": true], ["done": false]])) == 0.5)
        #expect(RecordBuilders.projectPercent(project([["done": true, "weight": 3], ["done": false, "weight": 1]])) == 0.75)
        #expect(RecordBuilders.projectPercent(project(linked)) == 0.5)
        #expect(RecordBuilders.projectPercent(project(linked), resolveDone: { _ in true }) == 1)
        #expect(RecordBuilders.projectPercent(project(linked), resolveDone: { _ in nil }) == 0.5)
        // A weight of 0 counts as 1.
        #expect(RecordBuilders.projectPercent(project([["done": true, "weight": 0], ["done": false, "weight": 2]])) == 0.3333333333333333)
        #expect(RecordBuilders.projectPercent(nil) == 0)

        // 03 §5.5
        let three: [JSONValue] = [["weight": 2, "done": true], ["done": false], ["trackerUri": "x"]]
        #expect(RecordBuilders.projectPercent(project(three), resolveDone: { _ in true }) == 0.75)
        #expect(RecordBuilders.projectPercent(project(three)) == 0.5)
        #expect(RecordBuilders.projectPercent(project([["trackerUri": "x", "weight": 0]]), resolveDone: { _ in nil }) == 0)
    }

    // MARK: 01 §6.12

    @Test func theSpecsNumberEntry() throws {
        let entry = RecordBuilders.numberEntry(trackerUri: Self.tracker, date: "2026-10-20", value: 15, note: nil, visibility: .public, now: Self.now)
        #expect(
            Self.text(entry.json)
                == #"{"$type":"to.atpota.tracker.entry","createdAt":"2026-10-20T08:00:00.000Z","date":"2026-10-20","tracker":"at://did:plc:abc/to.atpota.tracker.number/3kabc","trackerKind":"number","value":15,"visibility":"public"}"#
        )
        // The key it is written at.
        #expect(deterministicEntryRkey(trackerUri: Self.tracker, date: "2026-10-20") == "p253xkuz3ucjy")

        // An empty note is no note. A note of spaces is kept as it is: the
        // service does not trim.
        let empty = RecordBuilders.numberEntry(trackerUri: Self.tracker, date: "2026-10-20", value: 15, note: "", visibility: .public, now: Self.now)
        #expect(!empty.has("note"))
        #expect(empty == entry)
        let spaces = RecordBuilders.numberEntry(trackerUri: Self.tracker, date: "2026-10-20", value: 15, note: "  ", visibility: .public, now: Self.now)
        #expect(spaces.raw["note"] == "  ")

        // The entry lexicon declares no `updatedAt`, and visibility is the
        // lexicon's default when the caller names none.
        #expect(!entry.has("updatedAt"))
        #expect(RecordBuilders.numberEntry(trackerUri: Self.tracker, date: "2026-10-20", value: 1, note: nil, now: Self.now).visibility == .unlisted)
    }

    @Test func theSpecsAppendedEntries() {
        let listTracker = "at://did:plc:me/to.atpota.tracker.list/3kgarden"
        let list = RecordBuilders.appendedEntry(
            .init(trackerUri: listTracker, substrate: .list, date: "2026-10-20", note: "Planted tomatoes", title: "", choice: nil, fields: nil, images: [], visibility: .unlisted),
            now: Self.now)
        #expect(Set(list.raw.keys) == ["$type", "tracker", "trackerKind", "date", "visibility", "createdAt", "value", "note"])
        #expect(list.raw == [
            "$type": "to.atpota.tracker.entry", "tracker": .string(listTracker), "trackerKind": "list", "date": "2026-10-20",
            "visibility": "unlisted", "createdAt": .string(Self.now), "value": 1, "note": "Planted tomatoes",
        ])
        #expect(!list.has("title") && !list.has("images"))

        let cells = [FieldValue(raw: ["key": "reps", "value": 10]), FieldValue(raw: ["key": "weight", "value": 625])]
        let dataset = RecordBuilders.appendedEntry(.init(trackerUri: listTracker, substrate: .dataset, date: "2026-10-20", fields: cells), now: Self.now)
        #expect(dataset.fields?.count == 2)
        #expect(dataset.raw["fields"] == [["key": "reps", "value": 10], ["key": "weight", "value": 625]])
        #expect(!dataset.hasValueKey)
        #expect(dataset.raw["trackerKind"] == "dataset")
        #expect(dataset.trackerKind == .dataset)

        let noCells = RecordBuilders.appendedEntry(.init(trackerUri: listTracker, substrate: .dataset, date: "2026-10-20", fields: []), now: Self.now)
        #expect(!noCells.has("fields"))
        #expect(!noCells.hasValueKey)
    }

    @Test func theSpecsStripLinkedDone() {
        let steps: [JSONValue] = [
            ["id": "a", "title": "A", "done": true, "doneAt": "X"],
            ["id": "b", "title": "B", "trackerUri": "U", "done": true, "doneAt": "Y", "order": 1],
            "junk", .null,
        ]
        #expect(RecordBuilders.stripLinkedDone(steps) == [
            ["id": "a", "title": "A", "done": true, "doneAt": "X"],
            ["id": "b", "title": "B", "trackerUri": "U", "order": 1],
            "junk", .null,
        ])
        // 03 §5.5
        #expect(RecordBuilders.stripLinkedDone([["id": "a", "done": true, "doneAt": "t"], ["id": "b", "trackerUri": "u", "done": true, "doneAt": "t"]]) == [
            ["id": "a", "done": true, "doneAt": "t"], ["id": "b", "trackerUri": "u"],
        ])
        #expect(RecordBuilders.stripLinkedDone([]) == [])
    }

    @Test func theSpecsToggledMilestones() {
        let now = "2026-10-20T08:00:00.000Z"
        #expect(RecordBuilders.toggledMilestones([["id": "a", "done": false]], id: "a", now: now) == [["id": "a", "done": true, "doneAt": .string(now)]])
        // Un-ticked: `doneAt` is removed, not emptied.
        #expect(RecordBuilders.toggledMilestones([["id": "a", "done": true, "doneAt": "X"]], id: "a", now: now) == [["id": "a", "done": false]])
        // A linked step is left as it is.
        #expect(RecordBuilders.toggledMilestones([["id": "b", "trackerUri": "U"]], id: "b", now: now) == [["id": "b", "trackerUri": "U"]])
        // An id no step has: nothing changes.
        let steps: [JSONValue] = [["id": "a", "done": false], ["id": "b", "trackerUri": "U"]]
        #expect(RecordBuilders.toggledMilestones(steps, id: "nope", now: now) == steps)
        // Only the step with the id is touched, and what else it holds is kept.
        #expect(RecordBuilders.toggledMilestones([["id": "a", "title": "A", "future": 1], ["id": "c", "done": true]], id: "a", now: now) == [
            ["id": "a", "title": "A", "future": 1, "done": true, "doneAt": .string(now)], ["id": "c", "done": true],
        ])
    }

    @Test func theSpecsServiceTracker() {
        let made = RecordBuilders.serviceTracker(.number, fields: ["name": "Run", "inputMethod": "value"], now: Self.now)
        #expect(made.raw == [
            "$type": "to.atpota.tracker.number", "visibility": "unlisted", "name": "Run", "inputMethod": "value",
            "createdAt": .string(Self.now), "updatedAt": .string(Self.now),
        ])
        // The fields win over the default.
        let open = RecordBuilders.serviceTracker(.number, fields: ["name": "Run", "inputMethod": "value", "visibility": "public"], now: Self.now)
        #expect(open.visibility == .public)
        #expect(open.raw.count == made.raw.count)
    }

    @Test func theSpecsUpdatedTracker() {
        let existing = TrackerValue(raw: [
            "$type": "to.atpota.tracker.list", "name": "Run", "inputMethod": "value", "visibility": "public",
            "createdAt": "2026-10-01T08:00:00.000Z", "updatedAt": "2026-10-01T08:00:00.000Z", "futureKey": 1,
            "goal": ["type": "reach", "targetValue": 4000],
        ])
        let later = "2026-10-21T09:30:00.000Z"
        let updated = RecordBuilders.updatedTracker(existing, .number, fields: RecordPatch([:], removing: ["goal"]), now: later)
        #expect(updated.raw["futureKey"] == 1)
        #expect(!updated.has("goal"))
        #expect(updated.goal == nil)
        // `$type` is stamped again, over a wrong one.
        #expect(updated.lexType == "to.atpota.tracker.number")
        #expect(updated.updatedAt == later)
        #expect(updated.createdAt == "2026-10-01T08:00:00.000Z")
        #expect(updated.raw.count == existing.raw.count - 1)
        // The same patch written as a literal.
        #expect(RecordBuilders.updatedTracker(existing, .number, fields: ["goal": .remove], now: later) == updated)
    }

    // MARK: Against trackerService.js: trackers

    /// `createTracker`'s record for every substrate, with fields that set
    /// `visibility`, `createdAt` and `updatedAt`, fields that remove them,
    /// and keys this app does not know.
    @Test func serviceTrackerMatchesJS() throws {
        let rows = try Fixture.load().created
        var found = Mismatches()
        for row in rows {
            let made = RecordBuilders.serviceTracker(try Self.substrate(row.substrate), fields: Self.patch(row.fields, removing: row.removed), now: row.now)
            found.check(made.raw, row.record, "createTracker(\(row.substrate), \(Self.text(.object(row.fields ?? [:]))), removing \(row.removed))")
        }
        found.report("trackerService.js#createTracker")
        #expect(rows.count > 90)
        #expect(Set(rows.map(\.substrate)) == Set(Substrate.allCases.map(\.rawValue)))
        // The table has a row whose fields take `visibility` away, and one
        // with none at all.
        #expect(rows.contains { $0.record["visibility"] == nil } && rows.contains { $0.fields == nil })
    }

    /// A `$type` among the fields. The JS spreads the fields over the
    /// collection's, so it writes whatever they say. Here `$type` is set
    /// last and is always the collection's (01 §3.8); the rest of the
    /// record is the JS's.
    @Test func aTypeAmongTheFieldsIsNotWritten() throws {
        let rows = try Fixture.load().typed
        #expect(!rows.isEmpty)
        for row in rows {
            let substrate = try Self.substrate(row.substrate)
            let made = RecordBuilders.serviceTracker(substrate, fields: Self.patch(row.fields, removing: row.removed), now: row.now)
            #expect(row.record["$type"] != .string(substrate.collection.nsid), "the JS no longer writes the fields' $type")
            #expect(made.lexType == substrate.collection.nsid)
            var rest = row.record
            rest["$type"] = .string(substrate.collection.nsid)
            #expect(made.raw == rest)
        }
    }

    /// `updateTracker`'s record: a stored tracker and a patch that sets,
    /// replaces and removes keys, `$type` and `updatedAt` among them.
    @Test func updatedTrackerMatchesJS() throws {
        let rows = try Fixture.load().updated
        var found = Mismatches()
        for row in rows {
            let updated = RecordBuilders.updatedTracker(
                TrackerValue(raw: row.existing), try Self.substrate(row.substrate), fields: Self.patch(row.fields, removing: row.removed), now: row.now)
            found.check(
                updated.raw, row.record,
                "updateTracker(\(row.substrate), \(Self.text(.object(row.fields))), removing \(row.removed)) over \(Self.text(.object(row.existing)))")
        }
        found.report("trackerService.js#updateTracker")
        #expect(rows.count > 90)
        // Rows that keep a key the patch does not name, and rows that
        // remove one the tracker had.
        #expect(rows.contains { $0.existing["futureKey"] != nil && $0.record["futureKey"] == $0.existing["futureKey"] && $0.fields["futureKey"] == nil })
        #expect(rows.contains { row in row.removed.contains { row.existing[$0] != nil } })
    }

    // MARK: Against trackerService.js: entries

    /// `logNumber`'s record, and the key it is put at.
    @Test func numberEntryMatchesJS() throws {
        let rows = try Fixture.load().numbers
        var found = Mismatches()
        for row in rows {
            let label = "logNumber(\(row.trackerUri), \(row.date), \(row.value), note \(row.note?.debugDescription ?? "none"))"
            let entry: EntryValue
            if let visibility = try Self.visibility(row.visibility) {
                entry = RecordBuilders.numberEntry(trackerUri: row.trackerUri, date: row.date, value: row.value, note: row.note, visibility: visibility, now: row.now)
            } else {
                // The parameter's default.
                entry = RecordBuilders.numberEntry(trackerUri: row.trackerUri, date: row.date, value: row.value, note: row.note, now: row.now)
            }
            found.check(entry.raw, row.record, label)
            found.check(deterministicEntryRkey(trackerUri: row.trackerUri, date: row.date), row.rkey, "the key of \(label)")
        }
        found.report("trackerService.js#logNumber")
        #expect(rows.count > 70)
        #expect(rows.contains { $0.note == "  " && $0.record["note"] == "  " })
        #expect(rows.contains { $0.visibility == nil })
    }

    /// `appendEntry`'s record: a list's and a dataset's, with and without
    /// each optional part, and the same for the substrates it has no branch
    /// for.
    @Test func appendedEntryMatchesJS() throws {
        let rows = try Fixture.load().appended
        var found = Mismatches()
        for row in rows {
            var input = RecordBuilders.AppendEntryInput(
                trackerUri: row.input.trackerUri, substrate: try Self.substrate(row.input.substrate), date: row.input.date,
                note: row.input.note, title: row.input.title, choice: row.input.choice,
                fields: row.input.fields?.map(FieldValue.init(raw:)), images: row.input.images?.map(EntryImage.init(raw:)))
            // No visibility is the initializer's default.
            if let visibility = try Self.visibility(row.input.visibility) { input.visibility = visibility }
            found.check(RecordBuilders.appendedEntry(input, now: row.now).raw, row.record, "appendEntry(\(Self.text(.object(row.record))))")
        }
        found.report("trackerService.js#appendEntry")
        #expect(rows.count > 100)
        #expect(Set(rows.map(\.input.substrate)) == Set(Substrate.allCases.map(\.rawValue)))
        // R15: 1 for a list, no key for anything else.
        for row in rows {
            #expect((row.record["value"] == 1) == (row.input.substrate == "list"))
            #expect((row.record["value"] == nil) == (row.input.substrate != "list"))
        }
    }

    // MARK: Against trackerService.js: a project's steps

    /// `stripLinkedDone`, through the write that calls it: manual and
    /// linked steps, a `trackerUri` of every kind, and items that are no
    /// step.
    @Test func stripLinkedDoneMatchesJS() throws {
        let rows = try Fixture.load().stripped
        var found = Mismatches()
        var changed = 0
        for row in rows {
            let ours = RecordBuilders.stripLinkedDone(row.milestones)
            found.check(ours, row.stripped, "stripLinkedDone(\(Self.text(.array(row.milestones))))")
            if row.stripped != row.milestones { changed += 1 }
            // Stripping what is stripped changes nothing.
            #expect(RecordBuilders.stripLinkedDone(ours) == ours)
        }
        found.report("trackerService.js#stripLinkedDone")
        #expect(rows.count > 80 && changed > 20)
    }

    /// `toggleMilestone`: what its mapper makes of the steps, and the
    /// steps it then puts, which are those passed through `stripLinkedDone`.
    @Test func toggledMilestonesMatchJS() throws {
        let rows = try Fixture.load().toggled
        var found = Mismatches()
        var thrown = 0
        var ticked = 0
        var stripped = 0
        for row in rows {
            let label = "toggleMilestone(\(Self.text(.array(row.milestones))), \(row.id.debugDescription))"
            let mapped = RecordBuilders.toggledMilestones(row.milestones, id: row.id, now: row.now)
            if row.throws == true {
                // The JS reads `id` off a `null` and throws. Here the `null`
                // passes through, as every item that is no step does.
                thrown += 1
                #expect(row.milestones.contains(.null), "\(label)")
                #expect(mapped.count == row.milestones.count, "\(label)")
                continue
            }
            let theirs = try #require(row.mapped, "\(label) has no mapped steps")
            let result = try #require(row.result, "\(label) has no result")
            found.check(mapped, theirs, "the mapper of \(label)")
            found.check(RecordBuilders.stripLinkedDone(mapped), result, label)
            if theirs != row.milestones { ticked += 1 }
            if result != theirs { stripped += 1 }
        }
        found.report("trackerService.js#toggleMilestone")
        // Rows that tick or un-tick a step, and rows where the write then
        // takes `done` off a linked one.
        #expect(rows.count > 100 && thrown > 0 && ticked > 30 && stripped > 30)
    }

    /// `projectPercent`, with each kind of `resolveDone`: weights of every
    /// kind, linked steps, items that are no step, and projects with no
    /// steps.
    @Test func projectPercentMatchesJS() throws {
        let rows = try Fixture.load().percents
        var differing: [String] = []
        var checked = 0
        var thrown = 0
        var fractions = 0
        for row in rows {
            let project = row.project.map(TrackerValue.init(raw:))
            let ours = RecordBuilders.projectPercent(project, resolveDone: try Self.resolver(row.resolve))
            let label = "projectPercent(\(row.project.map { Self.text(.object($0)) } ?? "none"), resolveDone: \(row.resolve))"
            guard let bits = row.x else {
                // Where the JS throws: a `null` among the steps, or steps
                // that are no list. Here that is a number all the same.
                #expect(row.throws == true, "\(label) has no answer")
                thrown += 1
                continue
            }
            checked += 1
            let theirs = try JSCoreFixture.double(bits)
            if !Self.same(ours, theirs) { differing.append("\(label): got \(ours), JS \(theirs)") }
            if theirs > 0 && theirs < 1 { fractions += 1 }
        }
        #expect(differing.isEmpty, "\(differing.count) of \(checked) rows differ from JS.\n\(differing.prefix(12).joined(separator: "\n"))")
        #expect(checked > 280 && thrown > 0 && fractions > 80)
    }

    // MARK: What the builders promise beyond the rows

    /// Where the JS throws, the answer here is still the one its rules
    /// give for every item that is no step: it weighs 1 and is not done.
    @Test func aNullAmongTheSteps() {
        let project = TrackerValue(raw: ["milestones": [.null, ["done": true]]])
        #expect(RecordBuilders.projectPercent(project) == 0.5)
        #expect(RecordBuilders.projectPercent(TrackerValue(raw: ["milestones": ["junk", ["done": true]]])) == 0.5)
        #expect(RecordBuilders.toggledMilestones([.null, ["id": "a"]], id: "a", now: Self.now) == [.null, ["id": "a", "done": true, "doneAt": .string(Self.now)]])
        // Steps that are no list are no steps.
        #expect(RecordBuilders.projectPercent(TrackerValue(raw: ["milestones": "abc"])) == 0)
        #expect(RecordBuilders.projectPercent(TrackerValue(raw: [:])) == 0)
    }

    /// A weight that is not a number is joined on as text, as JS `+` joins
    /// one: `0 + "2" + 1` is `"021"`, so two steps weighing "2" and 1, the
    /// first done, are 2 of 21.
    @Test func aWeightOfTextIsJoinedOn() {
        let project = TrackerValue(raw: ["milestones": [["done": true, "weight": "2"], ["done": false]]])
        #expect(RecordBuilders.projectPercent(project) == 2.0 / 21.0)
        // Text that is no number makes the answer NaN.
        #expect(RecordBuilders.projectPercent(TrackerValue(raw: ["milestones": [["done": true, "weight": "abc"]]])).isNaN)
        // A negative weight is subtracted.
        #expect(RecordBuilders.projectPercent(TrackerValue(raw: ["milestones": [["done": true, "weight": -1], ["done": false, "weight": 3]]])) == -0.5)
    }

    /// `resolveDone` is asked about linked steps only, and is handed the
    /// step.
    @Test func resolveDoneIsHandedTheLinkedStep() {
        let project = TrackerValue(raw: ["milestones": [
            ["id": "a", "trackerUri": "at://did:plc:me/to.atpota.tracker.number/3k1", "done": true],
            ["id": "b", "done": true],
            ["id": "c", "trackerUri": "at://did:plc:me/to.atpota.tracker.number/3k2", "weight": 2],
        ]])
        var asked: [String] = []
        let percent = RecordBuilders.projectPercent(project) { step in
            asked.append(step.id ?? "")
            #expect(step.isLinked)
            return step.id == "c"
        }
        #expect(asked == ["a", "c"])
        // b (1) and c (2) of 4. The linked step's own `done` is not read.
        #expect(percent == 0.75)
    }

    /// An entry is built whole: no key but the ones its writer names, and
    /// never an `updatedAt` (01 §3.8).
    @Test func anEntryHasNoUpdatedAt() throws {
        let fixture = try Fixture.load()
        for record in fixture.numbers.map(\.record) + fixture.appended.map(\.record) {
            #expect(record["updatedAt"] == nil)
            #expect(record["$type"] == .string(TrackerCollection.entry.nsid))
        }
        let known: Set<String> = ["$type", "tracker", "trackerKind", "date", "value", "visibility", "createdAt", "note", "title", "choice", "fields", "images"]
        let input = RecordBuilders.AppendEntryInput(
            trackerUri: Self.tracker, substrate: .list, date: "2026-10-20", note: "n", title: "t", choice: "c",
            fields: [FieldValue(raw: ["key": "k"])], images: [EntryImage(raw: ["alt": "a"])], visibility: .public)
        #expect(Set(RecordBuilders.appendedEntry(input, now: Self.now).raw.keys) == known)
    }

    /// A tracker's writers stamp what the lexicon wants and add no default
    /// but `visibility` (01 §0 fact 8).
    @Test func aServiceTrackerAddsOnlyVisibility() {
        for substrate in Substrate.allCases {
            let made = RecordBuilders.serviceTracker(substrate, fields: RecordPatch(), now: Self.now)
            #expect(made.raw == [
                "$type": .string(substrate.collection.nsid), "visibility": "unlisted", "createdAt": .string(Self.now), "updatedAt": .string(Self.now),
            ])
            // An update of it adds nothing either.
            let updated = RecordBuilders.updatedTracker(made, substrate, fields: RecordPatch(), now: "2026-10-21T00:00:00.000Z")
            #expect(Set(updated.raw.keys) == Set(made.raw.keys))
            #expect(updated.createdAt == Self.now && updated.updatedAt == "2026-10-21T00:00:00.000Z")
        }
    }
}
