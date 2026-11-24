import Foundation
import Testing
@testable import TrackerKit

/// The store's project-step helpers (02 §5.8; check-timeprojgame.mjs
/// "projects: the store moves the steps the page draws (one order)"), then
/// trackerStore.js's own functions over `js-store-entries-milestones.json`.
///
/// 02 §5.8's `projectPercent` row is the store's `projectPercent` over
/// `projectMilestoneStatus`, unit 3n's (`TrackerStore+Projects.swift`), and
/// is run there.
@Suite struct MilestoneOpsTests {
    static let personal = "at://did:plc:me/space/\(trackerNS).personal/self"
    static let sp = "\(personal)/did:plc:me/\(TrackerCollection.number.nsid)/3ksecretnm22"
    static let run = "at://did:plc:me/\(TrackerCollection.number.nsid)/3kruntrack22"

    /// `{ id, title: id, order? }`, as check-timeprojgame.mjs's `step`.
    static func step(_ id: String, _ order: JSONValue? = nil) -> JSONValue {
        var m: JSONObject = ["id": .string(id), "title": .string(id)]
        if let order { m["order"] = order }
        return .object(m)
    }

    static func ids(_ ms: [JSONValue]?) -> String? {
        ms.map { $0.map { $0.objectValue?["id"]?.stringValue ?? "?" }.joined() }
    }

    static func orders(_ ms: [JSONValue]?) -> [JSONValue]? {
        ms.map { $0.map { $0.objectValue?["order"] ?? .null } }
    }

    // MARK: - 02 §5.8: the two filters

    @Test func stripLinkedDone() {
        let ms: [JSONValue] = [["id": "a", "done": true, "doneAt": "x", "trackerUri": "N"], ["id": "b", "done": true, "doneAt": "y"]]
        #expect(MilestoneOps.stripLinkedDone(ms) == [["id": "a", "trackerUri": "N"], ["id": "b", "done": true, "doneAt": "y"]])
    }

    @Test func keepReachableLinks() {
        let ms: [JSONValue] = [["id": "a", "trackerUri": .string(Self.sp), "title": "S", "done": true], ["id": "b", "trackerUri": .string(Self.run)]]
        #expect(MilestoneOps.keepReachableLinks(ms, space: nil) == [["id": "a", "title": "S", "done": false], ["id": "b", "trackerUri": .string(Self.run)]])

        let inSpace: [JSONValue] = [["id": "a", "trackerUri": .string(Self.sp), "title": "S"]]
        #expect(MilestoneOps.keepReachableLinks(inSpace, space: Self.personal) == inSpace, "the project in the same space keeps it")
    }

    /// An unreachable link keeps `doneAt` (only `trackerUri` goes), so the
    /// strip after it, which reads `trackerUri`, leaves the step alone: what
    /// `putProject` writes for it.
    @Test func anUnreachableLinkThenTheStrip() {
        let ms: [JSONValue] = [["id": "a", "trackerUri": .string(Self.sp), "done": true, "doneAt": "x"], "junk", .null, 5]
        let reached = MilestoneOps.keepReachableLinks(ms, space: "")
        #expect(reached == [["id": "a", "done": false, "doneAt": "x"], "junk", .null, 5])
        #expect(MilestoneOps.stripLinkedDone(reached) == reached)
    }

    // MARK: - 02 §5.8 and check-timeprojgame.mjs: the moves

    /// Written out of order by another client: the array says A, B, C;
    /// `order` says B, C, A.
    static let abc: [JSONValue] = [step("A", 2), step("B", 0), step("C", 1)]

    @Test func theStoreMovesTheStepsThePageDraws() {
        #expect(Self.ids(ProjectModel.stepsInOrder(Self.abc)) == "BCA", "the page draws by order")

        let up = MilestoneOps.move(Self.abc, id: "C", by: -1)
        #expect(Self.ids(up.map(ProjectModel.stepsInOrder)) == "CBA", "Move up moves the step drawn above it")
        #expect(Self.orders(up) == [0, 1, 2], "and rewrites order to the new places")

        #expect(Self.ids(MilestoneOps.move(Self.abc, id: "A", to: 0)) == "ABC", "a drop at the top lands there")
        #expect(MilestoneOps.move(Self.abc, id: "B", by: -1) == nil, "the first step drawn can go no higher")
        #expect(Self.ids(MilestoneOps.reorder(Self.abc, orderedIds: ["A"])) == "ABC", "a short list keeps the rest in the page's order")
    }

    @Test func stepsInOrder() {
        #expect(Self.ids(ProjectModel.stepsInOrder([Self.step("x"), Self.step("y", 0), Self.step("z")])) == "xyz")
        #expect(Self.ids(ProjectModel.stepsInOrder([Self.step("x", 5), Self.step("y"), Self.step("z", .null)])) == "yzx")
        #expect(Self.ids(ProjectModel.stepsInOrder([Self.step("x", 1), Self.step("y", 1), Self.step("z", 0)])) == "zxy")
    }

    @Test func movesThatWriteNothing() {
        #expect(MilestoneOps.move(Self.abc, id: "A", by: 1) == nil, "the last step drawn can go no lower")
        #expect(MilestoneOps.move(Self.abc, id: "Z", by: 1) == nil, "no such step")
        #expect(MilestoneOps.move([], id: "A", by: 0) == nil)
        #expect(MilestoneOps.move(Self.abc, id: "B", by: .max) == nil, "a slot past the end, however far")
        #expect(MilestoneOps.move(Self.abc, id: "A", by: .min) == nil)
        #expect(MilestoneOps.move(Self.abc, id: "A", to: 2) == nil, "already there")
        #expect(MilestoneOps.move(Self.abc, id: "Z", to: 0) == nil)
    }

    @Test func movesThatWrite() {
        // A move by 0 swaps the step with itself and still writes the order.
        #expect(Self.ids(MilestoneOps.move(Self.abc, id: "A", by: 0)) == "BCA")
        #expect(Self.orders(MilestoneOps.move(Self.abc, id: "A", by: 0)) == [0, 1, 2])
        #expect(Self.ids(MilestoneOps.move(Self.abc, id: "B", to: 99)) == "CAB", "a slot past the end is the end")
        #expect(Self.ids(MilestoneOps.move(Self.abc, id: "A", to: -5)) == "ABC", "a slot before the start is the start")
        #expect(Self.ids(MilestoneOps.reorder(Self.abc, orderedIds: ["C", "B", "A"])) == "CBA")
        #expect(Self.ids(MilestoneOps.reorder(Self.abc, orderedIds: [])) == "BCA", "no ids: the page's order, order rewritten")
        #expect(Self.ids(MilestoneOps.reorder(Self.abc, orderedIds: ["Z", "B", "B", "A"])) == "BAC", "an unknown id and a repeat count for nothing")
    }

    /// Two steps share an id: the list names the later one, the earlier is
    /// left out, and nothing is written.
    @Test func aSharedIdTheListNames() {
        let ms: [JSONValue] = [Self.step("A"), ["id": "A", "title": "again"], Self.step("B")]
        #expect(MilestoneOps.reorder(ms, orderedIds: ["A"]) == nil)
        #expect(MilestoneOps.reorder(ms, orderedIds: ["B"]) == [["id": "B", "title": "B", "order": 0], ["id": "A", "title": "A", "order": 1],
                                                                ["id": "A", "title": "again", "order": 2]])
    }

    /// A `null` the JS reads `id` of throws there, and nothing is written;
    /// one after the step asked for is never read.
    @Test func aNullStep() {
        let ms: [JSONValue] = [Self.step("a"), .null, Self.step("b")]
        #expect(MilestoneOps.move(ms, id: "b", by: -1) == nil)
        #expect(MilestoneOps.move(ms, id: "a", by: 1) == [["order": 0], ["id": "a", "title": "a", "order": 1], ["id": "b", "title": "b", "order": 2]])
        #expect(MilestoneOps.reorder([Self.step("A"), .null], orderedIds: ["A"]) == nil)
    }

    /// A step that is no object is written as the JS spread makes it.
    @Test func aStepThatIsNoObject() {
        let ms: [JSONValue] = [Self.step("a"), "xy", 5, [1], Self.step("b")]
        #expect(MilestoneOps.move(ms, id: "b", by: -1) == [
            ["id": "a", "title": "a", "order": 0], ["0": "x", "1": "y", "order": 1], ["order": 2], ["id": "b", "title": "b", "order": 3],
            ["0": 1, "order": 4],
        ])
    }

    /// Ids are matched by code unit: "é" typed as one character is not "e"
    /// with a combining accent.
    @Test func idsByCodeUnit() throws {
        let composed = "\u{E9}", decomposed = "e\u{301}"
        let ms: [JSONValue] = [Self.step(composed), Self.step(decomposed)]
        let moved = try #require(MilestoneOps.move(ms, id: decomposed, by: -1))
        #expect(moved.map { $0.objectValue?["id"]?.stringValue?.unicodeScalars.count } == [2, 1])
        let reordered = try #require(MilestoneOps.reorder(ms, orderedIds: [decomposed]))
        #expect(reordered.map { $0.objectValue?["id"]?.stringValue?.unicodeScalars.count } == [2, 1])
        #expect(MilestoneOps.move([Self.step(composed)], id: decomposed, to: 0) == nil)
    }

    // MARK: - trackerStore.js, over js-store-entries-milestones.json

    struct Fixture: Decodable {
        var cases: [Case]
    }

    struct Case: Decodable {
        var op: String
        var milestones: [JSONValue]
        var space: String?
        var id: String?
        var dir: Int?
        var to: Int?
        var ids: [String]?
        /// The steps answered or written, or `null` when a move wrote
        /// nothing.
        var result: JSONValue
        var threw: Bool?
    }

    /// The bytes of a value, so two strings are compared by code unit (a
    /// `JSONValue`'s `==` compares Swift strings, which call two spellings
    /// of "é" equal).
    static func bytes(_ steps: [JSONValue]?) throws -> Data? {
        try steps.map { try TrackerJSON.encode(.array($0)) }
    }

    /// The committed file, or a larger run of `store-entries.mjs#build` in
    /// the folder `TRACKERKIT_STORE_ENTRIES_FIXTURES` names, when it holds
    /// one (`JSStoreEntriesFixture.override`).
    static func fixture() throws -> Fixture {
        if let folder = JSStoreEntriesFixture.override {
            let url = URL(fileURLWithPath: folder).appendingPathComponent("js-store-entries-milestones.json")
            if FileManager.default.fileExists(atPath: url.path) { return try JSONDecoder().decode(Fixture.self, from: Data(contentsOf: url)) }
        }
        return try JSCoreFixture.load("js-store-entries-milestones")
    }

    @Test func theJSFunctions() throws {
        let fixture = try Self.fixture()
        #expect(fixture.cases.count > 200)
        var threw = 0
        for (n, c) in fixture.cases.enumerated() {
            let got: [JSONValue]?
            switch c.op {
            case "strip": got = MilestoneOps.stripLinkedDone(c.milestones)
            case "reach": got = MilestoneOps.keepReachableLinks(c.milestones, space: c.space)
            case "move": got = MilestoneOps.move(c.milestones, id: try #require(c.id), by: try #require(c.dir))
            case "moveTo": got = MilestoneOps.move(c.milestones, id: try #require(c.id), to: try #require(c.to))
            case "reorder": got = MilestoneOps.reorder(c.milestones, orderedIds: try #require(c.ids))
            default: Issue.record("case \(n): no op \(c.op)"); continue
            }
            if c.threw == true { threw += 1 }
            var want: [JSONValue]?
            if !c.result.isNull {
                let list: [JSONValue] = try #require(c.result.arrayValue, "case \(n)")
                want = list
            }
            #expect(try Self.bytes(got) == Self.bytes(want), "case \(n) (\(c.op)): \(String(describing: got)) is not \(c.result)")
        }
        #expect(threw >= 3, "the cases the JS throws on are there")
    }
}
