import Foundation
import Testing
import TrackerKit

/// `OpenChallenge`, which unit 2w declared ahead of the service that lists
/// them: how a row of the AppView's challenges is read (03 §2.8.8), then
/// every row of `js-value-types.json`, as challengeService.js listed it.
///
/// K3.2 adds 03 §5.11's cases with the service itself.
@Suite struct ChallengeServiceTests {
    private static let uri = "at://did:plc:jonasberg/to.atpota.tracker.challenge/3kopen1"

    @Test func aRowIsItsRecordItsOwnerAndItsCount() {
        let record: JSONObject = ["$type": "to.atpota.tracker.challenge", "name": "100 km in November", "substrate": "number"]
        let row: JSONObject = [
            "uri": .string(Self.uri), "did": "did:plc:jonasberg", "handle": "jonasberg.bsky.social", "name": "100 km in November",
            "start_date": "2026-11-01T00:00:00+00:00", "end_date": "2026-11-30T23:59:59.999+00:00", "visibility": "public",
            "record": .object(record),
        ]
        #expect(OpenChallenge(row: row, joined: 214) == OpenChallenge(
            uri: Self.uri, did: "did:plc:jonasberg", handle: "jonasberg.bsky.social", value: record, joined: 214))
        // The record is read through the challenge lens (06 §3.5).
        #expect(ChallengeValue(raw: OpenChallenge(row: row, joined: 0).value).name == "100 km in November")
    }

    /// `handle: r.handle || ''`.
    @Test func aRowWithNoHandleHasAnEmptyOne() {
        let record: JSONObject = ["substrate": "time"]
        for handle: JSONValue? in [nil, .null, ""] {
            var row: JSONObject = ["uri": .string(Self.uri), "did": "did:plc:jonasberg", "record": .object(record)]
            row["handle"] = handle
            #expect(OpenChallenge(row: row, joined: 3) == OpenChallenge(uri: Self.uri, did: "did:plc:jonasberg", value: record, joined: 3))
        }
    }

    /// `value: r.record || { name: r.name }`. `loadOpenChallenges` never
    /// lists such a row (a record with no substrate is not a challenge to
    /// join), so this is the expression alone.
    @Test func aRowWithNoRecordHoldsItsName() {
        let base: JSONObject = ["uri": .string(Self.uri), "did": "did:plc:jonasberg", "handle": "jonasberg.bsky.social"]
        var named = base
        named["name"] = "Autumn kilometres"
        named["record"] = .null
        #expect(OpenChallenge(row: named, joined: 1).value == ["name": "Autumn kilometres"])
        named["record"] = nil
        #expect(OpenChallenge(row: named, joined: 1).value == ["name": "Autumn kilometres"])
        // The key is there with whatever the column holds, and absent with the column.
        var unnamed = base
        unnamed["name"] = .null
        #expect(OpenChallenge(row: unnamed, joined: 1).value == ["name": .null])
        #expect(OpenChallenge(row: base, joined: 1).value == [:])
        // An empty record is a record.
        named["record"] = [:]
        #expect(OpenChallenge(row: named, joined: 1).value == [:])
    }

    // MARK: Against challengeService.js

    private struct Fixture: Decodable {
        var openChallenges: Open

        struct Open: Decodable { var listed: [Listed]; var dropped: [JSONObject] }
        struct Listed: Decodable { var row: JSONObject; var item: Item }
        struct Item: Decodable { var uri: String; var did: String; var handle: String; var value: JSONObject; var joined: Int }
    }

    @Test func everyListedRowIsMappedAsTheJSMapsIt() throws {
        let js = try JSCoreFixture.load("js-value-types", as: Fixture.self).openChallenges
        var wrong = Mismatches()
        for (position, listed) in js.listed.enumerated() {
            let item = listed.item
            wrong.check(OpenChallenge(row: listed.row, joined: item.joined),
                        OpenChallenge(uri: item.uri, did: item.did, handle: item.handle, value: item.value, joined: item.joined),
                        "loadOpenChallenges[\(position)]")
        }
        #expect(js.listed.count >= 5)
        // The fixture holds a handle of each kind the column can be.
        #expect(js.listed.contains { $0.row["handle"] == nil } && js.listed.contains { $0.row["handle"] == .null })
        #expect(js.listed.contains { $0.row["handle"] == "" } && js.listed.contains { $0.item.handle != "" })
        wrong.report("OpenChallenge(row:joined:)")
        // What the JS did not list: a row with no record among them.
        #expect(js.dropped.contains { $0["record"] == .null })
    }
}
