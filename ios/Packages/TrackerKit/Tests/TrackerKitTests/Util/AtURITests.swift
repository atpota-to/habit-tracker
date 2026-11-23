import Foundation
import Testing
import TrackerKit

/// `Util/AtURI.swift` against trackerService.js#buildAtUri and the
/// expression folders.js#collectionOf reads a public URI with
/// (`js-model-registry.json`).
@Suite struct AtURITests {
    struct Fixture: Decodable {
        var buildAtUri: [Build]
        var publicCollection: [Row]

        struct Build: Decodable {
            var a: [String]
            var uri: String
        }

        /// `uri` is null for a value that is not a string.
        struct Row: Decodable {
            var uri: String?
            var c: String?
        }
    }

    @Test func buildAtUriJoinsItsParts() throws {
        var rows = Mismatches()
        for row in try JSCoreFixture.load("js-model-registry", as: Fixture.self).buildAtUri {
            try #require(row.a.count == 3)
            rows.checkText(buildAtUri(did: row.a[0], collection: row.a[1], rkey: row.a[2]), row.uri, "buildAtUri(\(row.a))")
        }
        rows.report("buildAtUri")
        // 03 §5's vector.
        #expect(buildAtUri(did: "did:plc:x", collection: "to.atpota.tracker.number", rkey: "3k") == "at://did:plc:x/to.atpota.tracker.number/3k")
    }

    @Test func theCollectionOfAPublicURI() throws {
        var rows = Mismatches()
        for row in try JSCoreFixture.load("js-model-registry", as: Fixture.self).publicCollection {
            rows.checkText(collectionOfPublicUri(row.uri), row.c, "the collection of \(row.uri.map { $0.debugDescription } ?? "null")")
        }
        rows.report("collectionOfPublicUri")
        #expect(collectionOfPublicUri("at://did:plc:me/to.atpota.tracker.challenge/3k") == TrackerCollection.challenge.nsid)
        #expect(collectionOfPublicUri(nil) == nil)
    }
}
