import Foundation
import Testing
@testable import TrackerKit

/// How an answer of `GET /oauth/session` is read (03 §2.4.3, §2.2):
/// `SessionResponse`, which is internal, so this is the one file of the
/// suite with `@testable import`. Each key is read as
/// oauth-client-backend.js reads it, and no odd key makes the answer
/// unreadable: an answer that failed to decode would sign the person out.
/// At the end, the client's other internal reading: which token the
/// session check in flight was sent with.
extension BFFClientTests {
    private func response(_ json: String) throws -> SessionResponse {
        SessionResponse(json: try TrackerJSON.decode(Data(json.utf8)))
    }

    /// 03 §5.2 row 2's answer, with the profile keys the app does not read.
    @Test func aConfirmedSessionIsReadWithoutTheProfilesOtherKeys() throws {
        let answer = try response("""
        {"success":true,"authenticated":true,"oauthSessionMissing":false,"capabilities":{"spaces":true},
         "user":{"did":"did:plc:x","handle":"x.test","displayName":"X","avatar":"a","description":"bio","followersCount":3,
                 "followsCount":2,"postsCount":1,"banner":"b"}}
        """)
        #expect(answer.success == true && answer.authenticated == true && answer.oauthSessionMissing == false)
        #expect(answer.code == nil && answer.error == nil)
        #expect(answer.capabilities == BFFCapabilities(spaces: true))
        #expect(answer.user?.did == "did:plc:x" && answer.user?.handle == "x.test")
        #expect(answer.user?.displayName == "X" && answer.user?.avatar == "a")
    }

    /// 03 §2.4.3's table, row by row.
    @Test func eachAnswerOfTheSessionEndpointIsRead() throws {
        // 401, no header: `authenticated: false` and no code.
        let noHeader = try response(#"{"success":false,"error":"Missing or invalid authorization header","authenticated":false}"#)
        #expect(noHeader.success == false && noHeader.authenticated == false && noHeader.code == nil)
        #expect(noHeader.error == "Missing or invalid authorization header" && noHeader.user == nil && noHeader.capabilities == nil)
        // 503.
        let transient = try response("""
        {"success":false,"error":"Session validation temporarily unavailable, please retry","authenticated":false,"code":"VALIDATION_TRANSIENT_ERROR"}
        """)
        #expect(transient.code == "VALIDATION_TRANSIENT_ERROR" && SignInReason(code: transient.code) == nil)
        // 401, the token is unknown.
        let invalid = try response(#"{"success":false,"error":"Invalid or expired session","authenticated":false,"code":"FRONTEND_SESSION_INVALID"}"#)
        #expect(invalid.authenticated == false && SignInReason(code: invalid.code) == .expired)
        // 200 with the PDS grant gone, and no profile: `user` is `{ did }`.
        let missing = try response(#"{"success":true,"authenticated":true,"oauthSessionMissing":true,"capabilities":{"spaces":false},"user":{"did":"did:plc:x"}}"#)
        #expect(missing.authenticated == true && missing.oauthSessionMissing == true)
        #expect(missing.capabilities == BFFCapabilities() && missing.user?.did == "did:plc:x")
        #expect(missing.user?.handle == nil && missing.user?.displayName == nil && missing.user?.avatar == nil)
        // 500.
        let failed = try response(#"{"success":false,"error":"boom","authenticated":false}"#)
        #expect(failed.error == "boom" && failed.authenticated == false)
    }

    /// `data.authenticated` and `!!data.oauthSessionMissing` are read by
    /// truthiness, and `data?.authenticated === false` by the boolean.
    @Test func theTwoFlagsAreReadAsTheJSReadsThem() throws {
        for truthy in ["true", "1", #""yes""#, #""false""#, "[]", "{}", "-1", "0.5"] {
            let answer = try response(#"{"authenticated":\#(truthy),"oauthSessionMissing":\#(truthy)}"#)
            #expect(answer.authenticated == true && answer.oauthSessionMissing == true, "\(truthy)")
        }
        let off = try response(#"{"authenticated":false,"oauthSessionMissing":false}"#)
        #expect(off.authenticated == false && off.oauthSessionMissing == false)
        // Falsy, and not the boolean false: neither signed in nor "=== false".
        for neither in ["null", "0", #""""#] {
            let answer = try response(#"{"authenticated":\#(neither),"oauthSessionMissing":\#(neither)}"#)
            #expect(answer.authenticated == nil && answer.oauthSessionMissing == nil, "\(neither)")
        }
        let absent = try response("{}")
        #expect(absent.authenticated == nil && absent.oauthSessionMissing == nil && absent.success == nil)
        // `success` is only ever compared with the boolean false.
        #expect(try response(#"{"success":0}"#).success == nil && response(#"{"success":"false"}"#).success == nil)
    }

    @Test func anOddKeyNeverMakesTheAnswerUnreadable() throws {
        // `data.capabilities || { spaces: false }`: an object is read, with or without `spaces`.
        #expect(try response(#"{"capabilities":{}}"#).capabilities == BFFCapabilities())
        #expect(try response(#"{"capabilities":{"spaces":"true"}}"#).capabilities == BFFCapabilities())
        #expect(try response(#"{"capabilities":{"spaces":true,"x":[1]}}"#).capabilities == BFFCapabilities(spaces: true))
        for none in ["null", "false", "0", #""""#, "true", #""spaces""#, "[true]"] {
            #expect(try response(#"{"authenticated":true,"capabilities":\#(none)}"#).capabilities == nil, "\(none)")
        }
        // `data.user || { did: this.userDid }`: a user is one with a DID.
        for none in ["null", "false", #""did:plc:x""#, "{}", #"{"did":""}"#, #"{"did":7}"#, #"{"did":null,"handle":"x.test"}"#,
                     #"["did:plc:x"]"#] {
            let answer = try response(#"{"authenticated":true,"user":\#(none)}"#)
            #expect(answer.user == nil && answer.authenticated == true, "\(none)")
        }
        // A name, a handle or an avatar that is not text is missing; the rest is still read.
        let odd = try response(#"{"authenticated":true,"user":{"did":"did:plc:x","handle":7,"displayName":null,"avatar":{"ref":1}},"code":7,"error":["x"]}"#)
        #expect(odd.authenticated == true && odd.user?.did == "did:plc:x")
        #expect(odd.user?.handle == nil && odd.user?.displayName == nil && odd.user?.avatar == nil)
        #expect(odd.code == nil && odd.error == nil)
        // A body that is no object has no key at all (`res.json().catch(() => ({}))` gives `{}`).
        for body in ["[]", "null", #""authenticated""#, "true", "7"] {
            #expect(try response(body) == SessionResponse(json: [:]), "\(body)")
        }
        #expect(SessionResponse(json: nil) == SessionResponse(json: [:]))
        #expect(SessionResponse(json: nil).authenticated == nil && SessionResponse(json: nil).user == nil)
    }

    /// `Decodable` goes through the same reading.
    @Test func decodingAnAnswerReadsItTheSameWay() throws {
        let texts = [
            #"{"success":true,"authenticated":true,"oauthSessionMissing":false,"capabilities":{"spaces":true},"user":{"did":"did:plc:x","handle":"x.test","followersCount":3}}"#,
            #"{"success":false,"error":"Invalid or expired session","authenticated":false,"code":"FRONTEND_SESSION_INVALID"}"#,
            #"{"authenticated":1,"capabilities":{},"user":{"did":7}}"#,
            "{}",
            "[]",
        ]
        for text in texts {
            #expect(try TrackerJSON.decoder.decode(SessionResponse.self, from: Data(text.utf8)) == response(text), "\(text)")
        }
        // Only a text that is not JSON fails: the caller reads that as `{}`.
        #expect(throws: (any Error).self) { try TrackerJSON.decoder.decode(SessionResponse.self, from: Data("<html>".utf8)) }
    }

    /// The readings behind the public `Decodable` conformances, on values
    /// that are not there at all.
    @Test func aMissingValueReadsAsNothing() {
        #expect(BFFCapabilities(json: nil) == BFFCapabilities())
        #expect(BFFCapabilities(json: .null) == BFFCapabilities())
        #expect(BFFSessionInfo(json: nil) == nil && BFFSessionInfo(json: .null) == nil && BFFSessionInfo(json: "did:plc:x") == nil)
        #expect(BFFSessionInfo(json: ["did": "did:plc:x"]) == BFFSessionInfo(did: "did:plc:x"))
        // `data.data` of an answer with no `data`.
        #expect(SpaceReadResult(json: nil) == SpaceReadResult())
        #expect(SpaceReadResult(json: .null) == SpaceReadResult())
        #expect(SpaceReadRecord(json: nil) == nil)
    }

    // MARK: The check in flight

    /// A check that ends after a sign-in began afresh does not take the
    /// place of the new token's check, which calls go on sharing.
    @Test func anOldCheckEndingLeavesTheNewOneInFlight() async throws {
        let bench = try Bench()
        bench.save(token: "old")
        await bench.launch(nil)
        let old = MockGate()
        let new = MockGate()
        bench.transport.enqueue(.json(401, Self.expired), after: old)
        do {
            let first = Task { [client = bench.client] in await client.revalidate() }
            #expect(await bench.transport.waitForRequests(2))
            #expect(await bench.client.revalidatingToken == "old")
            // A sign-in begins afresh: no check is in flight for it.
            bench.transport.enqueue(throwing: URLError(.timedOut))
            let callback = try #require(URL(string: "tracker://oauth/callback?session=new&did=did:plc:x"))
            #expect(await bench.client.completeSignIn(callbackURL: callback).offline == true)
            #expect(await bench.client.revalidatingToken == nil)
            bench.transport.enqueue(.json(200, Self.confirmed), after: new)
            let second = Task { [client = bench.client] in await client.revalidate() }
            #expect(await bench.transport.waitForRequests(4, within: 10))
            #expect(await bench.client.revalidatingToken == "new")
            // The old check ends, about a token the client no longer holds.
            old.open()
            #expect(await first.value == AuthStatus(offline: true, session: BFFSessionInfo(did: "did:plc:x")))
            #expect(await bench.client.revalidatingToken == "new")
            new.open()
            #expect(await second.value == AuthStatus(session: Self.confirmedSession))
            #expect(await bench.client.revalidatingToken == nil)
        }
        #expect(bench.transport.requests.map { $0.headers["Authorization"] } == ["Bearer old", "Bearer old", "Bearer new", "Bearer new"])
        #expect(await bench.finish() == [AuthStatus(session: Self.confirmedSession)])
    }
}
