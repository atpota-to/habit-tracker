// `BFFClient+Groups.swift` against `oauth-client-backend.js`'s "Atmosphere
// Groups" block and `backend/api/groups/[action].js` (docs/ios/port/
// 03-services.md §2.4.15): what each call sends, as whom, and whose session a
// refusal is about.

import Foundation
import Testing
@testable import TrackerKit

struct BFFGroupsTests {
    private static let me = "did:plc:x", other = "did:plc:b", crew = "did:plc:crew"
    private static let missing: MockTransport.Answer = .json(
        ["success": false, "error": "Sign in as the group to do this", "code": "GROUP_SESSION_MISSING"], status: 401)

    private func rig() async -> BFFRig { await .signedIn(Self.me, others: [Self.other: "tok-b"]) }

    private func ok(_ data: JSONValue) -> MockTransport.Answer { .json(["success": true, "data": data]) }

    /// What was sent since the launch: method, address, body and token.
    private func sent(_ rig: BFFRig) -> [[String]] {
        rig.net.requests.dropFirst().map {
            [$0.method.rawValue, String($0.url.absoluteString.dropFirst(BFFRig.backend.count)), $0.bodyText ?? "", $0.bearer ?? "-"]
        }
    }

    // MARK: What each sends

    @Test func theReads() async throws {
        let rig = await rig()
        rig.net.enqueue(ok(["url": "https://groups.test", "host": "groups.test", "did": "did:web:groups.test", "domains": ["groups.test"]]),
                        ok(["url": .null, "host": .null, "did": .null, "domains": []]),
                        ok(["did": .string(Self.crew), "handle": "crew.groups.test", "host": "https://groups.test", "hostDid": .null]),
                        ok(["signedIn": true, "scope": "atproto"]), ok(["signedIn": false, "scope": .null]))
        #expect(try await rig.client.groupHost() == AtGroupHost(url: "https://groups.test", host: "groups.test", did: "did:web:groups.test", domains: ["groups.test"]))
        #expect(try await rig.client.groupHost() == nil)
        #expect(try await rig.client.resolveGroup("@crew.groups.test")
            == AtGroupIdentity(did: Self.crew, handle: "crew.groups.test", host: "https://groups.test"))
        #expect(try await rig.client.groupSession(Self.crew) == AtGroupSession(isSignedIn: true, scope: "atproto"))
        #expect(try await rig.client.groupSession(Self.crew) == .signedOut)
        #expect(sent(rig) == [
            ["GET", "/groups/host", "", "tok"], ["GET", "/groups/host", "", "tok"], ["GET", "/groups/resolve?group=%40crew.groups.test", "", "tok"],
            ["GET", "/groups/session?group=did%3Aplc%3Acrew", "", "tok"], ["GET", "/groups/session?group=did%3Aplc%3Acrew", "", "tok"],
        ])
    }

    /// A body that doesn't say isn't a no.
    @Test(arguments: [JSONValue.null, [:], ["signedIn": "yes"], []]) func anAnswerThatSaysNothing(_ data: JSONValue) async {
        let rig = await rig()
        for _ in 0 ..< 3 { rig.net.enqueue(ok(data)) }
        #expect(await rig.refusal { _ = try await rig.client.groupSession(Self.crew) }?.status == nil)
        #expect(await rig.refusal { _ = try await rig.client.resolveGroup("crew.test") }?.status == nil)
        #expect(await rig.refusal { _ = try await rig.client.groupSignIn(Self.crew) }?.status == nil)
        // Not JSON at all.
        rig.net.enqueue(.text("<html>"))
        #expect(await rig.refusal { _ = try await rig.client.groupHost() } == XRPCError(status: nil, code: nil, message: "Group call failed (200)"))
    }

    @Test func thePosts() async throws {
        let rig = await rig()
        for data in [JSONValue.null, ["uri": "at:space/x"], [:], [:], [:], ["blob": ["ref": "c"]], ["signedIn": false]] { rig.net.enqueue(ok(data)) }
        #expect(try await rig.client.asGroup(Self.crew, .getSpace, params: ["space": "at:space/x"]) == .null)
        #expect(try await rig.client.asGroup(Self.crew, .createRecord, input: ["repo": "r"]) == ["uri": "at:space/x"])
        _ = try await rig.client.asGroup(Self.crew, .getSession)
        _ = try await rig.client.groupRpc(.requestJoin, group: Self.crew, input: ["group": "g"])
        // No group for what the app's own host answers, and an empty query is still one.
        _ = try await rig.client.groupRpc(.getActorInvites, params: [:])
        #expect(try await rig.client.uploadGroupBlob(Data([1, 2, 3]), encoding: "image/png", group: Self.crew) == ["blob": ["ref": "c"]])
        try await rig.client.groupSignOut(Self.crew)
        #expect(sent(rig) == [
            ["POST", "/groups/act", #"{"group":"did:plc:crew","method":"com.atproto.space.getSpace","params":{"space":"at:space/x"}}"#, "tok"],
            ["POST", "/groups/act", #"{"group":"did:plc:crew","method":"com.atproto.space.createRecord","input":{"repo":"r"}}"#, "tok"],
            ["POST", "/groups/act", #"{"group":"did:plc:crew","method":"com.atproto.server.getSession"}"#, "tok"],
            ["POST", "/groups/rpc", #"{"method":"org.atgrp.requestJoin","group":"did:plc:crew","input":{"group":"g"}}"#, "tok"],
            ["POST", "/groups/rpc", #"{"method":"org.atgrp.internal.getActorInvites","params":{}}"#, "tok"],
            ["POST", "/groups/upload", #"{"group":"did:plc:crew","blob":"AQID","encoding":"image/png"}"#, "tok"],
            ["POST", "/groups/logout", #"{"group":"did:plc:crew"}"#, "tok"],
        ])
        #expect(rig.net.requests.dropFirst().allSatisfy { $0.headers["Content-Type"] == "application/json" })
    }

    /// The methods are the ones the backend lets through.
    @Test(.enabled(if: LexiconSet.insideRepo(), "outside a repo checkout")) func theMethods() throws {
        #expect(Set([GroupRPCMethod.requestJoin, .cancelJoinRequest, .leaveGroup, .getJoinRequest, .getGroup, .listInvites, .declineInvite,
                     .deleteGroup, .createGroup, .getActorInvites].map(\.rawValue))
            == [AtGrp.requestJoin, AtGrp.cancelJoinRequest, AtGrp.leaveGroup, AtGrp.getJoinRequest, AtGrp.getGroup, AtGrp.listInvites,
                AtGrp.declineInvite, AtGrp.deleteGroup, AtGrp.createGroup, AtGrp.getActorInvites])
        let source = try #require(UnitsParityTests.read("backend/api/groups/[action].js"))
        func listed(_ name: String) throws -> Set<String> {
            let from = try #require(source.firstRange(of: "const \(name) = {")), end = try #require(source[from.upperBound...].firstRange(of: "\n};"))
            return Set(source[from.upperBound ..< end.lowerBound].split(separator: "\n").compactMap { line in
                let line = line.trimmingPrefix(while: \.isWhitespace)
                return line.first == "'" ? line.split(separator: "'").first.map(String.init) : nil
            })
        }
        #expect(try listed("ACT_METHODS") == Set(GroupActMethod.allCases.map(\.rawValue)))
        #expect(try listed("RPC_METHODS") == Set(GroupRPCMethod.allCases.map(\.rawValue)))
    }

    // MARK: Where the trip starts

    @Test func theLogin() async throws {
        let rig = await rig()
        rig.net.enqueue(ok(["authUrl": "https://groups.test/authorize?x=1", "group": .string(Self.crew), "redirect_uri": .string(BFFRig.callback.absoluteString)]))
        #expect(try await rig.client.groupSignIn("crew.groups.test") == AtGroupTrip(url: URL(string: "https://groups.test/authorize?x=1")!, group: Self.crew))
        #expect(sent(rig) == [["GET", "/groups/login?group=crew.groups.test&redirect_uri=app.ethogram%3A%2F%2Foauth%2Fcallback", "", "tok"]])
    }

    /// A trip that would end anywhere but here opens no sheet.
    @Test func aLoginThatEndsElsewhere() async {
        let home = BFFRig.callback.absoluteString, group = JSONValue.string(Self.crew)
        for data: JSONValue in [
            ["authUrl": "https://groups.test/a", "group": group], ["authUrl": "https://groups.test/a", "group": group, "redirect_uri": "https://ethogram.app"],
            ["authUrl": "https://groups.test/a", "group": group, "redirect_uri": .string(home + "/")],
            ["authUrl": "javascript:alert(1)", "group": group, "redirect_uri": .string(home)], ["group": group, "redirect_uri": .string(home)],
            ["authUrl": "https://groups.test/a", "group": "crew", "redirect_uri": .string(home)], ["authUrl": "https://groups.test/a", "redirect_uri": .string(home)],
        ] {
            let rig = await rig()
            rig.net.enqueue(ok(data))
            #expect(await rig.refusal { _ = try await rig.client.groupSignIn(Self.crew) }
                == XRPCError(status: nil, code: nil, message: "Couldn\u{2019}t sign in as the group."), "\(data)")
        }
    }

    // MARK: As whom

    @Test func asTheAccountItIsAskedFor() async throws {
        let rig = await rig(), did = Self.other
        for _ in 0 ..< 4 { rig.net.enqueue(ok(["signedIn": true])) }
        rig.net.enqueue(.response(HTTPResponse(status: 200, headers: ["content-type": "image/png"], body: Data([1]))))
        _ = try await rig.client.groupSession(Self.crew, as: did)
        _ = try await rig.client.asGroup(Self.crew, .getSession, as: did)
        _ = try await rig.client.groupRpc(.getGroup, group: Self.crew, as: did)
        try await rig.client.groupSignOut(Self.crew, as: did)
        _ = try await rig.client.groupBlob(space: "s", repo: "r", cid: "c", as: did)
        #expect(rig.net.requests.dropFirst().map(\.bearer) == Array(repeating: "tok-b", count: 5))
        #expect(await rig.client.userDid == Self.me && rig.tokens.activeDid() == Self.me)
        // An account with no session here sends nothing.
        #expect(await rig.refusal { _ = try await rig.client.asGroup(Self.crew, .getSession, as: "did:plc:gone") }?.code == "ACCOUNT_CHANGED")
        #expect(await rig.refusal { _ = try await rig.client.groupBlob(space: "s", repo: "r", cid: "c", as: "did:plc:gone") }?.code == "ACCOUNT_CHANGED")
        #expect(rig.net.requests.count == 6)
    }

    // MARK: Whose session is over

    /// No session as the group says nothing of the person's own.
    @Test func noSessionAsTheGroup() async {
        let rig = await rig()
        for _ in 0 ..< 3 { rig.net.enqueue(Self.missing) }
        let act = await rig.refusal { _ = try await rig.client.asGroup(Self.crew, .getSession) }
        #expect(act?.status == 401 && act?.code == "GROUP_SESSION_MISSING" && act?.message == "Sign in as the group to do this")
        #expect(await rig.refusal { _ = try await rig.client.uploadGroupBlob(Data(), encoding: "image/png", group: Self.crew) }?.code == "GROUP_SESSION_MISSING")
        #expect(await rig.refusal { _ = try await rig.client.groupBlob(space: "s", repo: "r", cid: "c") }?.code == "GROUP_SESSION_MISSING")
        #expect(await rig.client.needsSignIn == false)
        #expect(await rig.client.sessionToken == "tok")
        #expect(await rig.yields().isEmpty)
    }

    @Test(arguments: ["host", "act", "blob"]) func thePersonsOwnSession(_ route: String) async {
        for (body, status, reason): (JSONValue, Int, SignInReason?) in [
            (["success": false, "authenticated": false, "error": "Session expired"], 401, .expired),
            (["success": false, "error": "Sign in again", "code": "OAUTH_SESSION_MISSING"], 401, .reauth),
            // The check itself was down: nobody said the session is over.
            (["success": false, "authenticated": false, "error": "Try again"], 503, nil),
        ] {
            let rig = await rig()
            rig.net.enqueue(.json(body, status: status))
            // The session check is asked first, and can't say.
            if reason != nil { rig.net.enqueue(.status(503)) }
            _ = await rig.refusal {
                switch route {
                case "host": _ = try await rig.client.groupHost()
                case "act": _ = try await rig.client.asGroup(Self.crew, .getSession)
                default: _ = try await rig.client.groupBlob(space: "s", repo: "r", cid: "c")
                }
            }
            #expect(await rig.client.signInReason == reason && rig.net.unused == 0, "\(status) \(body)")
        }
    }

    /// Another account's refusal is no word on the one the app is in.
    @Test func anotherAccountsSession() async {
        let rig = await rig()
        rig.net.enqueue(.json(["authenticated": false], status: 401))
        _ = await rig.refusal { _ = try await rig.client.groupHost(as: Self.other) }
        #expect(await rig.client.needsSignIn == false)
    }

    // MARK: Refusals and pictures

    @Test func aRefusalSaysWhatTheServerSaid() async {
        let rig = await rig()
        rig.net.enqueue(.json(["success": false, "error": "That group could not be found", "code": "GroupNotFound"], status: 404), .status(502), .offline)
        #expect(await rig.refusal { _ = try await rig.client.resolveGroup("x.test") } == XRPCError(status: 404, code: "GroupNotFound", message: "That group could not be found"))
        #expect(await rig.refusal { _ = try await rig.client.groupHost() } == XRPCError(status: 502, code: nil, message: "Group call failed (502)"))
        await #expect(throws: URLError.self) { try await rig.client.groupHost() }
    }

    @Test func aPicture() async throws {
        let rig = await rig()
        rig.net.enqueue(.response(HTTPResponse(status: 200, headers: ["Content-Type": "image/webp"], body: Data([9, 8]))),
                        .json(["error": "Not an image", "code": "NotAnImage"], status: 415), .text("<html>", headers: ["content-type": "text/html"]),
                        .response(HTTPResponse(status: 200, headers: ["content-type": "image/png"])), .status(500))
        func ask() async throws -> AtGroupPicture {
            try await rig.client.groupBlob(space: "at:space/did:plc:crew/org.atgrp.meta/self", repo: Self.crew, cid: "bafk")
        }
        #expect(try await ask() == AtGroupPicture(data: Data([9, 8]), type: "image/webp"))
        #expect(await rig.refusal { _ = try await ask() } == XRPCError(status: 415, code: "NotAnImage", message: "Not an image"))
        // Somebody's page, and nothing at all.
        #expect(await rig.refusal { _ = try await ask() }?.status == nil)
        #expect(await rig.refusal { _ = try await ask() }?.status == nil)
        #expect(await rig.refusal { _ = try await ask() } == XRPCError(status: 500, code: nil, message: "Image failed (500)"))
        #expect(sent(rig).first == ["GET", "/groups/blob?space=at%3Aspace%2Fdid%3Aplc%3Acrew%2Forg.atgrp.meta%2Fself&repo=did%3Aplc%3Acrew&cid=bafk", "", "tok"])
    }
}
