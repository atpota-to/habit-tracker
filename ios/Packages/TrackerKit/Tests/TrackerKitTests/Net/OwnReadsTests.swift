// 03-services.md §3.5a (`scripts/check-services.mjs`): what the client tells a
// load of the account's own public records: where its host is, when to ask the
// backend instead, and whether the session still stands.

import Foundation
import Testing
@testable import TrackerKit

struct OwnReadsTests {
    private let x = "did:plc:x"
    private static let origin = "https://host.test"

    private static func session(_ did: String = "did:plc:x", pds: JSONValue? = .string(origin), missing: Bool = false) -> JSONValue {
        var body = BFFRig.session(did, missing: missing).objectValue!
        body["pds"] = pds
        return .object(body)
    }

    private func signedIn(pds: JSONValue? = .string(origin)) async -> BFFRig {
        let rig = BFFRig(.json(Self.session(pds: pds)), tokens: [x: "tok"], active: x)
        _ = await rig.client.initialize()
        return rig
    }

    private func asksHost(_ rig: BFFRig, of did: String? = nil) async -> Bool { await rig.client.ownReads(of: did ?? x) is OwnRepoReader }

    @Test(arguments: [
        ("https://host.test", "https://host.test"), ("https://host.test/", "https://host.test"), ("https://Host.test:8443/a?b", "https://host.test:8443"),
        ("http://localhost:2583", "http://localhost:2583"), ("http://127.0.0.1:2583", "http://127.0.0.1:2583"),
        (nil, nil), ("", nil), ("host.test", nil), ("http://host.test", nil), ("javascript:alert(1)", nil), ("file:///etc", nil),
        (7, nil), (["url": "https://host.test"], nil), (.null, nil),
    ] as [(JSONValue?, String?)])
    func anAddressTheBackendGives(said: JSONValue?, host: String?) async {
        let rig = await signedIn(pds: said)
        #expect(await rig.client.pds == host)
        #expect(await asksHost(rig) == (host != nil))
        // Another account's repo is never read that way.
        #expect(await asksHost(rig, of: "did:plc:b") == false)
        // Nor is it ever kept on the device.
        #expect(rig.kvKeys.allSatisfy { rig.kv.string(forKey: $0)?.contains("host.test") != true })
    }

    /// The token is good but nothing behind it is: the host would answer what
    /// the backend can't, and the sign-in asked for would look needless.
    @Test func aSessionWithNothingBehindItIsNotReadAround() async {
        let rig = BFFRig(.json(Self.session(missing: true)), tokens: [x: "tok"], active: x)
        _ = await rig.client.initialize()
        #expect(await rig.client.pds == nil)
        #expect(await asksHost(rig) == false)
        // The first call through it says it is back, and the session is asked about again.
        rig.net.enqueue(.json(["success": true, "data": [:]]), .json(Self.session()))
        _ = try? await rig.client.proxyCall(.GET, "a.b.c")
        while await rig.client.pds == nil { await Task.yield() }
        #expect(await asksHost(rig))
    }

    @Test func offlineTheFirstCallThroughTheBackendStillEndsIt() async throws {
        let rig = BFFRig(.offline, tokens: [x: "tok"], active: x)
        #expect(await rig.client.initialize().offline == true)
        #expect(await asksHost(rig) == false)
        rig.net.enqueue(.json(["success": true, "data": ["records": []]]), .json(Self.session()))
        _ = try await rig.client.ownReads(of: x).listRecords(repo: x, collection: "a.b.c")
        while await rig.client.pds == nil { await Task.yield() }
        #expect(await asksHost(rig))
    }

    @Test func whetherTheSessionStillStands() async {
        let gone = MockTransport.Answer.json(["authenticated": false, "code": "FRONTEND_SESSION_INVALID"], status: 401)
        let answers: [(String, MockTransport.Answer, stands: Bool)] = [
            ("the same host", .json(Self.session()), true),
            ("no host said", .json(Self.session(pds: nil)), true),
            ("another host", .json(Self.session(pds: "https://new.test")), false),
            ("nothing behind it", .json(Self.session(missing: true)), false),
            ("refused", gone, false),
            ("someone else's", .json(Self.session("did:plc:b")), false),
            ("deleted", .json(["authenticated": false, "code": "DATA_DELETED"], status: 401), false),
            ("no answer", .offline, true), ("a server error", .status(500), true), ("too many", .status(429), true),
            ("a page of HTML", .text("<html></html>"), true),
        ]
        for (what, answer, stands) in answers {
            let rig = await signedIn()
            rig.net.enqueue(answer)
            #expect(await rig.client.sessionStands(x, readAt: Self.origin, since: "tok") == stands, "\(what)")
            #expect(rig.net.requests.count == 2, "\(what): asked once")
        }
        // Refused, nothing more is asked of the host; the token and the queue stay.
        let rig = await signedIn()
        rig.net.enqueue(gone)
        _ = await rig.client.sessionStands(x, readAt: Self.origin, since: "tok")
        #expect(await asksHost(rig) == false)
        #expect(await rig.client.pds == nil)
        #expect(rig.tokens.token(for: x) == "tok")
    }

    /// Signed in again to the same account while a load was out: the session
    /// that is asked about isn't the one it began with.
    @Test func signedInAgainMeanwhile() async {
        for (what, again, stands) in [("the same host", Self.session(), true), ("another", Self.session(pds: "https://new.test"), false),
                                      ("not said", Self.session(pds: nil), false)] {
            let rig = await signedIn(), reads = await rig.client.ownReads(of: x) as? OwnRepoReader
            rig.net.enqueue(.json(again))
            _ = await rig.client.completeSignIn(callbackURL: URL(string: "app.ethogram://oauth/callback?session=tok2&did=\(x)")!)
            rig.net.enqueue(.json(again))
            #expect(await reads?.stands() == stands, "\(what)")
        }
        // Signed out, or in another account.
        let out = await signedIn()
        out.net.enqueue(.status(200))
        await out.client.signOut()
        #expect(await out.client.sessionStands(x, readAt: Self.origin, since: "tok") == false)
    }
}
