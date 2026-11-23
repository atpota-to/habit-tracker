import Foundation
import Testing
import TrackerKit

/// `ActorSummary`, which unit 2w declared ahead of the two services that
/// answer with it: how an actor of Bluesky's search or follow list is read
/// (03 §2.8.5, §2.8.6; §5.9's "actors lacking `displayName`"), then every
/// actor of `js-value-types.json`, as bskyService.js and friendsService.js
/// mapped it.
///
/// K3.2 adds the rest of 03 §5.9 with the services themselves.
@Suite struct BskyFriendsServiceTests {
    @Test func anActorLackingANameOrAnAvatarHasEmptyOnes() throws {
        let actor = try #require(ActorSummary(row: ["did": "did:plc:jonasberg", "handle": "jonasberg.bsky.social"]))
        #expect(actor == ActorSummary(did: "did:plc:jonasberg", handle: "jonasberg.bsky.social", displayName: "", avatar: ""))
        #expect(actor == ActorSummary(did: "did:plc:jonasberg", handle: "jonasberg.bsky.social"))
        // null reads as missing, and so does a value that is not text.
        #expect(ActorSummary(row: ["did": "did:plc:jonasberg", "handle": "jonasberg.bsky.social", "displayName": .null, "avatar": 7]) == actor)
    }

    @Test func anActorIsReadAsItIs() {
        let mira: JSONObject = [
            "did": "did:plc:miraokafor", "handle": "miraokafor.bsky.social", "displayName": "  Mira Okafor ",
            "avatar": "https://cdn.example/avatar/mira.jpg", "description": "Runs.", "viewer": ["muted": false],
        ]
        // Nothing is trimmed, and what a summary does not hold is dropped.
        #expect(ActorSummary(row: mira) == ActorSummary(
            did: "did:plc:miraokafor", handle: "miraokafor.bsky.social", displayName: "  Mira Okafor ", avatar: "https://cdn.example/avatar/mira.jpg"))
        #expect(ActorSummary(row: mira)?.row == [
            "did": "did:plc:miraokafor", "handle": "miraokafor.bsky.social", "displayName": "  Mira Okafor ",
            "avatar": "https://cdn.example/avatar/mira.jpg",
        ])
    }

    /// The follow list's `if (p?.did)`: an actor with no `did` is no one.
    @Test func anActorWithNoDidIsLeftOut() {
        #expect(ActorSummary(row: [:]) == nil)
        #expect(ActorSummary(row: ["handle": "nodid.test", "displayName": "No did"]) == nil)
        #expect(ActorSummary(row: ["did": "", "handle": "emptydid.test"]) == nil)
        #expect(ActorSummary(row: ["did": .null, "handle": "nulldid.test"]) == nil)
        #expect(ActorSummary(row: ["did": 5, "handle": "numberdid.test"]) == nil)
        // A missing handle is "", as friendsService's `handle || ''`.
        #expect(ActorSummary(row: ["did": "did:plc:nohandle"]) == ActorSummary(did: "did:plc:nohandle", handle: ""))
    }

    // MARK: Against bskyService.js and friendsService.js

    private struct Fixture: Decodable {
        var actors: Actors

        struct Actors: Decodable { var search: [Row]; var follows: [Row] }
        /// `out` is absent for an actor the follow list left out.
        struct Row: Decodable { var actor: JSONObject; var out: Mapped? }
        struct Mapped: Decodable { var did: String; var handle: String; var displayName: String; var avatar: String }
    }

    @Test func everyActorIsMappedAsTheJSMapsIt() throws {
        let js = try JSCoreFixture.load("js-value-types", as: Fixture.self).actors
        var wrong = Mismatches()
        for (list, rows) in [("searchActorsTypeahead", js.search), ("loadBskyFollows", js.follows)] {
            for (position, row) in rows.enumerated() {
                let got = ActorSummary(row: row.actor)
                let want = row.out.map { ActorSummary(did: $0.did, handle: $0.handle, displayName: $0.displayName, avatar: $0.avatar) }
                wrong.check(got, want, "\(list)[\(position)]")
                // Compared by code unit too: Swift's == would call two spellings of one name the same.
                wrong.checkText(got?.displayName, want?.displayName, "\(list)[\(position)].displayName")
                wrong.checkText(got?.handle, want?.handle, "\(list)[\(position)].handle")
            }
        }
        #expect(js.search.count >= 8 && js.follows.count >= 15)
        #expect(js.search.allSatisfy { $0.out != nil })
        #expect(js.follows.filter { $0.out == nil }.count >= 4)
        wrong.report("ActorSummary(row:)")
    }

    // MARK: Codable

    @Test func asJSONAnActorIsTheActor() throws {
        let text = Data(#"[{"did":"did:plc:a","handle":"a.test","displayName":"A","avatar":"https://x/a.jpg"},{"did":"did:plc:b","handle":"b.test","avatar":null}]"#.utf8)
        let actors = try JSONDecoder().decode([ActorSummary].self, from: text)
        #expect(actors == [
            ActorSummary(did: "did:plc:a", handle: "a.test", displayName: "A", avatar: "https://x/a.jpg"),
            ActorSummary(did: "did:plc:b", handle: "b.test"),
        ])
        #expect(try TrackerJSON.decode(JSONEncoder().encode(actors[1])) == ["did": "did:plc:b", "handle": "b.test", "displayName": "", "avatar": ""])
        #expect(try JSONDecoder().decode([ActorSummary].self, from: JSONEncoder().encode(actors)) == actors)
        // A coder that rewrites keys leaves an actor's alone.
        let snake = JSONDecoder()
        snake.keyDecodingStrategy = .convertFromSnakeCase
        #expect(try snake.decode([ActorSummary].self, from: text) == actors)
        #expect(throws: DecodingError.self) { try JSONDecoder().decode(ActorSummary.self, from: Data(#"{"handle":"nodid.test"}"#.utf8)) }
        #expect(throws: DecodingError.self) { try JSONDecoder().decode(ActorSummary.self, from: Data(#""did:plc:a""#.utf8)) }
    }
}
