import Foundation
import Testing
import TrackerKit

/// The leak rule (02 §1.5, §2.10, 00 C-28): 02 §5.7's table, the boundary
/// of `namesSpace`'s depth, and every row of `js-store-pure-leak.json`,
/// which ran trackerStore.js's own functions.
@Suite struct LeakRuleTests {
    private static let run = "at://did:plc:me/to.atpota.tracker.time/t1"
    private static let personal = "at://did:plc:me/space/to.atpota.tracker.personal/self"
    private static let sp = "\(personal)/did:plc:me/to.atpota.tracker.time/s1"
    private static let groupG = "at://did:plc:me/space/to.atpota.tracker.group/g"
    private static let entry = "to.atpota.tracker.entry"

    // MARK: 02 §5.7

    @Test func theSpecsTable() {
        #expect(LeakRule.canReference(dest: nil, uri: Self.run))
        #expect(!LeakRule.canReference(dest: nil, uri: Self.sp))
        #expect(LeakRule.canReference(dest: Self.personal, uri: Self.sp))
        #expect(!LeakRule.canReference(dest: "at://did:plc:me/space/to.atpota.tracker.group/x", uri: Self.sp))
        #expect(LeakRule.canReference(dest: "at://did:plc:me/space/to.atpota.tracker.group/x", uri: Self.run))
        #expect(LeakRule.namesSpace(["a": [["b": .string(Self.sp)]]]))
        #expect(!LeakRule.namesSpace(["a": .string(Self.run)]))
        #expect(LeakRule.namesSpace(.string("at://did:plc:me/space/x/y")))
        #expect(LeakRule.inferSpace(collection: Self.entry, record: ["tracker": .string(Self.sp)]) == Self.personal)
        #expect(LeakRule.inferSpace(collection: "to.atpota.tracker.dashboard.widget", record: ["tracker": .string(Self.sp)]) == nil)
        #expect(LeakRule.inferSpace(collection: "to.atpota.tracker.comment",
                                    record: ["subject": .string("\(Self.personal)/did:plc:me/to.atpota.tracker.entry/e1")]) == nil)
        #expect(LeakRule.inferSpace(collection: "to.atpota.tracker.comment",
                                    record: ["subject": .string("\(Self.groupG)/did:plc:me/to.atpota.tracker.entry/e1")]) == Self.groupG)
        #expect(LeakRule.inferSpace(collection: Self.entry, record: ["tracker": .string(Self.run)]) == nil)
    }

    @Test func theParentFieldsAndTheirOrder() {
        #expect(LeakRule.parentURIFields == ["tracker", "challenge", "subject"])
        // The first parent that names a space decides, though a later one
        // would have taken the record.
        let group = "\(Self.groupG)/did:plc:me/to.atpota.tracker.challenge/c1"
        #expect(LeakRule.inferSpace(collection: "to.atpota.tracker.comment", record: ["tracker": .string(Self.sp), "challenge": .string(group)]) == nil)
        // A parent that is no string, or names no space, is passed over.
        #expect(LeakRule.inferSpace(collection: "to.atpota.tracker.comment", record: ["tracker": .int(5), "challenge": .string(group)]) == Self.groupG)
        #expect(LeakRule.inferSpace(collection: Self.entry, record: ["tracker": .string(Self.run), "subject": .string(Self.sp)]) == Self.personal)
        #expect(LeakRule.inferSpace(collection: Self.entry, record: nil) == nil)
    }

    @Test func namesSpaceLooksSixteenDeepAndReadsAStringBelowThat() {
        func nested(_ depth: Int) -> JSONValue {
            (0..<depth).reduce(JSONValue.string(Self.sp)) { inner, _ in .object(["k": inner]) }
        }
        // The string under 17 objects is read (its object is at depth 16);
        // under 18 its object is past the limit.
        #expect(LeakRule.namesSpace(nested(17)))
        #expect(!LeakRule.namesSpace(nested(18)))
        func listed(_ depth: Int) -> JSONValue {
            (0..<depth).reduce(JSONValue.string(Self.sp)) { inner, _ in .array([.int(0), inner]) }
        }
        #expect(LeakRule.namesSpace(listed(17)))
        #expect(!LeakRule.namesSpace(listed(18)))
        #expect(!LeakRule.namesSpace(nested(3), depth: 15))
        #expect(LeakRule.namesSpace(nested(2), depth: 15))
        #expect(!LeakRule.namesSpace(nil))
        #expect(!LeakRule.namesSpace(.null))
        #expect(!LeakRule.namesSpace(.int(1)))
    }

    @Test func spaceOfIsTheRecordsSpaceOrItsURIs() {
        let inSpace = RepoRecord(uri: Self.sp, rkey: "s1", collection: "to.atpota.tracker.time", value: [:])
        #expect(LeakRule.spaceOf(inSpace) == Self.personal)
        let named = RepoRecord(uri: Self.run, rkey: "t1", collection: "to.atpota.tracker.time", space: Self.groupG, value: [:])
        #expect(LeakRule.spaceOf(named) == Self.groupG)
        let blank = RepoRecord(uri: Self.sp, rkey: "s1", collection: "to.atpota.tracker.time", space: "", value: [:])
        #expect(LeakRule.spaceOf(blank) == Self.personal)
        #expect(LeakRule.spaceOf(nil) == nil)
    }

    // MARK: js-store-pure-leak.json

    @Test func everyRowOfTheJS() throws {
        let fixture = try JSStorePureFixture.load("js-store-pure-leak", as: JSStorePureFixture.Leak.self)
        var mismatches = Mismatches()
        for row in fixture.canReference {
            mismatches.check(LeakRule.canReference(dest: row.dest, uri: row.uri), row.result, "canReference(\(row.dest ?? "nil"), \(row.uri ?? "nil"))")
        }
        for row in fixture.namesSpace {
            mismatches.check(LeakRule.namesSpace(row.value), row.result, "namesSpace(\(row.value))")
        }
        for row in fixture.inferSpace {
            mismatches.check(LeakRule.inferSpace(collection: row.collection, record: row.record), row.result,
                             "inferSpace(\(row.collection), \(row.record.map { "\($0)" } ?? "nil"))")
        }
        for row in fixture.spaceOf {
            let uri = try #require(row.record["uri"]?.stringValue)
            let record = RepoRecord(uri: uri, rkey: "r", collection: "c", space: row.record["space"]?.stringValue, value: [:])
            mismatches.check(LeakRule.spaceOf(record), row.result, "spaceOf(\(row.record))")
        }
        #expect(mismatches.checked == fixture.canReference.count + fixture.namesSpace.count + fixture.inferSpace.count + fixture.spaceOf.count)
        #expect(mismatches.checked > 900)
        mismatches.report("js-store-pure-leak")
    }
}
