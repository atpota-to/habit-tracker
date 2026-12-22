// 03-services.md §5.17 (`hooks/useWriteAccess.js`) and §5.2 row 30
// (`grantAllowsWrite` over the backend's `describeGrant`).

import Foundation
import Testing
@testable import TrackerKit

struct WriteAccessTests {
    private func words(_ code: String?, _ retryAfter: Int? = nil) -> String {
        AccessWords.words(for: XRPCError(status: 400, code: code, message: "x", retryAfter: retryAfter))
    }

    @Test func accessWords() {
        func pending(_ time: String) -> String {
            "Your account’s server needs a moment to see this connection. Try again in about \(time)."
        }
        #expect(words("SCOPE_PENDING", 600) == pending("10 minutes"))
        #expect(words("SCOPE_PENDING", 360) == pending("6 minutes"))
        #expect(words("SCOPE_PENDING", 61) == pending("2 minutes"))
        for seconds in [60, 30, 0, nil] { #expect(words("SCOPE_PENDING", seconds) == pending("1 minute")) }
        #expect(words("TOO_MANY_NEW") == "You’ve connected a lot of new kinds of records today. Try again tomorrow.")
        for code in ["REGISTRY_FULL", "REGISTRY_UNAVAILABLE"] {
            #expect(words(code) == "The app can’t connect new kinds of records right now. Try again later.")
        }
        #expect(words("COLLECTION_REFUSED") == "That kind of record can’t be connected.")
        for code in ["FRONTEND_SESSION_INVALID", "OAUTH_SESSION_MISSING"] {
            #expect(words(code) == "Sign in again first, then try once more.")
        }
        let otherwise = "That didn’t start. Check your connection and try again."
        #expect(words("BAD_REDIRECT") == otherwise && words(nil) == otherwise)
        #expect(AccessWords.words(for: nil) == otherwise)
        #expect(AccessWords.words(for: URLError(.notConnectedToInternet)) == otherwise)
    }

    /// Row 30. The grants are what `describeGrant` gives for each scope.
    @Test func row30GrantAllowsWrite() throws {
        func grants(_ json: String) throws -> BFFGrants { try TrackerJSON.decoder.decode(BFFGrants.self, from: Data(json.utf8)) }
        let generic = try grants(#"{"generic":true,"anyCollection":true,"collections":[],"missingAppCollections":[],"images":true}"#)
        #expect(grantAllowsWrite(generic, "fm.teal.alpha.feed.play") == true)
        let any = try grants(#"{"generic":false,"anyCollection":true,"collections":[],"missingAppCollections":[],"images":false}"#)
        #expect(grantAllowsWrite(any, "x.y.z") == true)
        // `atproto repo:to.atpota.tracker.entry`: every other collection of the app's is missing.
        let one = try grants(#"{"generic":false,"anyCollection":false,"collections":[],"missingAppCollections":["to.atpota.tracker.block","to.atpota.tracker.number","to.atpota.tracker.timer"],"images":false}"#)
        #expect(grantAllowsWrite(one, "to.atpota.tracker.entry") == true && grantAllowsWrite(one, "to.atpota.tracker.number") == false)
        let base = try #require(BFFGrants(json: BFFRig.base))
        #expect(grantAllowsWrite(base, "to.atpota.tracker.entryPart") == true && grantAllowsWrite(base, "to.atpota.trackerx.y") == false)
        #expect(grantAllowsWrite(try grants(#"{"collections":[]}"#), "to.atpota.tracker.anything") == true)
        #expect(grantAllowsWrite(nil, "to.atpota.tracker.entry") == nil)
        #expect(grantAllowsWrite(base, "") == nil && grantAllowsWrite(base, nil) == nil)
        // check-library, "access: the write grants each library asks for".
        let books = try grants(#"{"known":true,"collections":["buzz.bookhive.book"]}"#)
        #expect(grantAllowsWrite(books, "buzz.bookhive.book") == true && grantAllowsWrite(books, "social.popfeed.feed.log") == false)
    }

    @Test func grantsReadLeniently() throws {
        let odd = try TrackerJSON.decoder.decode(BFFGrants.self, from: Data(
            #"{"scope":5,"generic":"yes","collections":"all","missingAppCollections":["a",1,"b"],"images":1}"#.utf8))
        #expect(odd == BFFGrants(missingAppCollections: ["a", "b"]))
        #expect(BFFGrants(json: .null) == nil && BFFGrants(json: "x") == nil && BFFGrants(json: nil) == nil)
        let base = try #require(BFFGrants(json: BFFRig.base))
        #expect(try TrackerJSON.decoder.decode(BFFGrants.self, from: TrackerJSON.encoder.encode(base)) == base)
    }

    @Test(arguments: [
        ([true, true], true), ([true, nil], nil), ([nil, false], false), ([true, false, nil], false), ([nil, true], nil), ([], true),
    ] as [([Bool?], Bool?)])
    func allowed(_ answers: [Bool?], _ expected: Bool?) {
        let names = ["a", "b", "c"].prefix(answers.count).map(\.self)
        var asked: [String] = []
        let got = allowedFor(names) { name in
            asked.append(name)
            return answers[asked.count - 1]
        }
        #expect(got == expected)
        #expect(asked == names)
    }

    private static let books = "buzz.bookhive.book"
    private static let films = ["log", "review", "listItem", "list"].map { "social.popfeed.feed.\($0)" }

    /// §5.17's table: the list form, over a session with that grant.
    @MainActor @Test func hasWriteAccess() async {
        let (books, films, entry) = (Self.books, Self.films, "to.atpota.tracker.entry")
        let rows: [([String], JSONValue?, Bool?)] = [
            ([books], BFFRig.base, false),
            ([books], BFFRig.grant([books]), true),
            (films, BFFRig.grant([books]), false),
            (films, BFFRig.grant(Array(films.prefix(3))), false),
            (films, BFFRig.grant(films), true),
            (films, nil, nil),
            ([], BFFRig.base, false),
            (["", books], BFFRig.grant([books]), true),
            ([entry, books], BFFRig.base, false),
            ([entry, "app.bsky.feed.post"], BFFRig.base, true),
        ]
        for (collections, grants, expected) in rows {
            let rig = BFFRig(.json(BFFRig.session("did:plc:x", grants: grants)), tokens: ["did:plc:x": "tok"], active: "did:plc:x")
            let auth = AuthSession(client: rig.client, web: FakeWebAuthenticator(), kv: rig.kv, coordinator: FakeCoordinator())
            await auth.start()
            #expect(await auth.hasWriteAccess(collections) == expected, "\(collections)")
        }
        // Signed out, whatever the last grant was.
        let rig = BFFRig(.json(BFFRig.session("did:plc:x", grants: BFFRig.grant(films))), .status(200), tokens: ["did:plc:x": "tok"], active: "did:plc:x")
        let auth = AuthSession(client: rig.client, web: FakeWebAuthenticator(), kv: rig.kv, coordinator: FakeCoordinator())
        await auth.start()
        #expect(await auth.hasWriteAccess(films) == true)
        _ = await auth.logout()
        #expect(await auth.hasWriteAccess(films) == false)
    }
}
