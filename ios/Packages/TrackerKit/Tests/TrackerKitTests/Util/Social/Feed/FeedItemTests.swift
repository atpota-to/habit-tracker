// FeedItem, the row 04's Readings and 06's feeds share (docs/ios/port/
// 06-utils-social.md §3's type; 01's decoding rules): what a stored or sent
// one decodes to.

import Foundation
import Testing
@testable import TrackerKit

@Suite struct FeedItemTests {
    static func decode(_ json: String) throws -> FeedItem {
        try JSONDecoder().decode(FeedItem.self, from: Data(json.utf8))
    }

    @Test func aSparseRowTakesItsDefaults() throws {
        #expect(try Self.decode(#"{"id":"a"}"#) == FeedItem(id: "a"))
        #expect(try Self.decode(#"{"id":"a","type":"milestone"}"#).type == .milestone)
        #expect(try Self.decode(#"{"id":"a","type":"later"}"#).type == .entry)
        #expect(throws: DecodingError.self) { try Self.decode("{}") }
    }

    @Test func figuresAreNumbers() throws {
        let row = try Self.decode(#"{"id":"a","value":"61","scale":"1","target":null}"#)
        #expect(row.value == 61 && row.scale == 1 && row.target == nil)
        #expect(try Self.decode(#"{"id":"a","value":"x"}"#).value == nil)
    }

    @Test func aRowComesBackWhole() throws {
        let row = FeedItem(id: "at://x/e/1", uri: "at://x/e/1", trackerUri: "at://did:plc:them/to.atpota.tracker.number/run",
                           actorName: "Mira", substrate: "number", inputMethod: "value", name: "Run", unit: "m", scale: 3,
                           goal: Goal(raw: ["type": "reach", "targetValue": 20_000_000]), dimension: "distance",
                           value: 6_100_000, note: "Along the canal", likeCount: 2, mine: true)
        let back = try JSONDecoder().decode(FeedItem.self, from: JSONEncoder().encode(row))
        #expect(back == row)
    }

    /// 07's figures read the row through a holder of its own words.
    @Test func itsHolder() {
        let row = FeedItem(id: "a", trackerUri: "at://did:plc:them/to.atpota.tracker.dataset/w", substrate: "dataset",
                           inputMethod: "form", fieldSchema: [FieldDef(raw: ["key": "distance", "type": "number"])],
                           entryMode: "workout", sport: "run")
        #expect(row.holderRecord.uri == row.trackerUri && row.holderRecord.collection == "")
        #expect(Workout.isWorkout(row.holderRecord))
        let own = BenchFixtures.run
        #expect(FeedItem(id: "b", tracker: own).holderRecord == own)
    }
}
