// A preview's Atmosphere Groups (docs/ios/README.md A4.3, `-groups`): every
// `/groups/*` route against what the web's fake host answers to the same
// requests (`PreviewGroupAnswers`), then what this one refuses and does that
// the web's doesn't. 00 §4.6 names no suite for it.

import Foundation
import Testing
@testable import TrackerKit

@Suite(.enabled(if: PreviewRig.isInRepo, "the app's fixtures aren't here"))
struct PreviewGroupHostTests {
    private static let me = "did:plc:preview7harness7fixturez"
    private static let longrun = group("longrun"), walkers = group("walkers"), swimmers = group("swimmers"), closed = group("closed"), track = group("track")
    private static let made = AtGrp.trackerSpaceType + "/3mtjjjjjjjj22"

    private static func group(_ key: String) -> String { "did:plc:preview7group7\(key)" }
    private static func meta(_ group: String) -> String { "at:space/\(group)/org.atgrp.meta/self" }
    private static func members(_ group: String) -> String { "at:space/\(group)/org.atgrp.members/self" }

    /// The preview's hosts, asked as the app asks them.
    private struct Rig {
        let world: PreviewWorld

        init(_ arguments: PreviewArguments = PreviewArguments(groups: true)) throws {
            world = try PreviewRig.world(arguments)
        }

        func ask(_ path: String, _ body: JSONObject? = nil, query: QueryItems = [], method: HTTPMethod? = nil,
                 token: String? = PreviewTransport.sessionToken, headers: [String: String] = [:]) async throws -> HTTPResponse {
            var headers = headers
            headers["Authorization"] = token.map { "Bearer \($0)" }
            let tail = query.isEmpty ? "" : "?" + FormURLEncoding.query(items: query)
            return try await world.transport.send(HTTPRequest(
                method: method ?? (body == nil ? .GET : .POST), url: #require(URL(string: PreviewTransport.backend + path + tail)), headers: headers,
                body: body.map { try TrackerJSON.encode(.object($0)) }))
        }

        /// One of `PreviewGroupAnswers`' requests: `read`, or a route.
        func ask(_ route: String, sent: JSONObject, token: String? = PreviewTransport.sessionToken) async throws -> HTTPResponse {
            switch route {
            case "read": try await ask("/spaces/read", sent, token: token)
            case "act", "rpc", "logout", "upload": try await ask("/groups/\(route)", sent, token: token)
            default: try await ask("/groups/\(route)", query: sent.map { ($0.key, .string($0.value.stringValue ?? "")) }, token: token)
            }
        }

        func act(_ group: String, _ method: String, _ input: JSONObject = [:], params: JSONObject = [:],
                 token: String? = PreviewTransport.sessionToken) async throws -> HTTPResponse {
            try await ask("act", sent: ["group": .string(group), "method": .string(method), "input": .object(input), "params": .object(params)], token: token)
        }

        func rpc(_ method: String, _ group: String? = nil, _ input: JSONObject = [:], token: String? = PreviewTransport.sessionToken) async throws -> HTTPResponse {
            var body: JSONObject = ["method": .string(method), "input": .object(input)]
            body["group"] = group.map(JSONValue.string)
            return try await ask("rpc", sent: body, token: token)
        }

        func read(_ space: String, _ collections: String..., token: String? = PreviewTransport.sessionToken) async throws -> HTTPResponse {
            try await ask("read", sent: ["space": .string(space), "collections": .array(collections.map(JSONValue.string))], token: token)
        }

        /// The account's own host, through the backend.
        func proxy(_ method: String, _ body: JSONObject? = nil, query: QueryItems = []) async throws -> HTTPResponse {
            try await ask("/oauth/proxy", body, query: query, headers: ["X-XRPC-Method": method])
        }
    }

    private static func data(_ answer: HTTPResponse) throws -> JSONObject {
        try #require(answer.json().objectValue?["data"]?.objectValue, "\(answer.text)")
    }

    /// "404 GroupNotFound", or the words where there is no code.
    private static func refusal(_ answer: HTTPResponse) throws -> String {
        let body = try #require(answer.json().objectValue)
        #expect(body["success"] == false && body["data"] == nil)
        return "\(answer.status) \(body["code"]?.stringValue ?? body["error"]?.stringValue ?? "")"
    }

    // MARK: As the web's

    /// `<longrun>` and the others, in full.
    private static func whole(_ text: String) -> String {
        var out = text.replacing("<me>", with: me)
        for key in ["longrun", "walkers", "swimmers", "closed", "track", "made1", "made2"] { out = out.replacing("<\(key)>", with: group(key)) }
        for key in ["rowan", "imani", "sam", "jo", "kai"] { out = out.replacing("<\(key)>", with: "did:plc:preview7member7\(key)") }
        return out
    }

    private static func lines(_ text: String) throws -> [[JSONValue]] {
        try whole(text).split(separator: "\n").map { try #require(TrackerJSON.decode(Data($0.utf8)).arrayValue) }
    }

    /// No two hosts name a version alike.
    private static func masked(_ value: JSONValue) -> JSONValue {
        switch value {
        case .string(let text) where text.hasPrefix("bafyrei") || text.hasPrefix("bafkrei"): "CID"
        case .array(let items): .array(items.map(masked))
        case .object(let held): .object(held.mapValues(masked))
        default: value
        }
    }

    /// An answer as `PreviewGroupAnswers` writes it. A read's rows are in no
    /// order; each is where its address says.
    private static func said(_ route: String, _ answer: HTTPResponse) throws -> JSONValue {
        let body = try #require(answer.json().objectValue)
        guard body["success"] == true, var data = body["data"]?.objectValue else { return [body["error"] ?? .null, body["code"] ?? .null] }
        if route == "login" {
            data["authUrl"] = nil
            data["redirect_uri"] = nil
        }
        guard route == "read" else { return masked(.object(data)) }
        #expect(data["partial"] == false && data["failures"] == [])
        let rows = try (data["records"]?.arrayValue ?? []).map { row -> JSONValue in
            let row = try #require(row.objectValue), value = try #require(row["value"]?.objectValue)
            let did = try #require(row["did"]), collection = try #require(row["collection"]), rkey = try #require(row["rkey"]?.stringValue)
            #expect(row["uri"]?.stringValue == "\(row["space"]?.stringValue ?? "")/\(did.stringValue ?? "")/\(collection.stringValue ?? "")/\(rkey)")
            #expect(row["cid"]?.stringValue?.hasPrefix("bafyrei") == true)
            let isMade = value["space"]?.stringValue?.hasSuffix(made) == true
            return [did, collection, .string(isMade ? "MADE" : rkey), .object(value)]
        }
        return ["records": .array(sorted(rows)), "members": .array(sorted(data["members"]?.arrayValue ?? []))]
    }

    private static func sorted(_ items: [JSONValue]) -> [JSONValue] {
        items.map { (PreviewRig.canonical($0), $0) }.sorted { $0.0 < $1.0 }.map(\.1)
    }

    @Test(arguments: [
        (PreviewGroupAnswers.aStranger, nil), (PreviewGroupAnswers.asTheGroup, .signedIn),
        (PreviewGroupAnswers.asThePerson, nil), (PreviewGroupAnswers.anInvite, nil),
    ] as [(String, PreviewArguments.GroupSession?)])
    func everyRouteAnswersAsTheWebs(_ requests: String, _ session: PreviewArguments.GroupSession?) async throws {
        let rig = try Rig(PreviewArguments(groups: true, groupSession: session))
        for line in try Self.lines(requests) {
            let route = try #require(line[0].stringValue), sent = try #require(line[1].objectValue)
            let answer = try await rig.ask(route, sent: sent), asked = "\(route) \(PreviewRig.canonical(line[1]))"
            #expect(answer.status == line[2].intValue, "\(asked)")
            var want = line[3]
            if route == "read", var data = want.objectValue {
                for name in ["records", "members"] { data[name] = .array(Self.sorted(data[name]?.arrayValue ?? [])) }
                want = .object(data)
            }
            #expect(PreviewRig.canonical(try Self.said(route, answer)) == PreviewRig.canonical(want), "\(asked)")
        }
    }

    /// The fixture whole, at the moment it was built, months on, and before.
    @Test(arguments: PreviewGroupAnswers.wholes)
    func theGroupsAreTheWebsAtAnyMoment(_ now: String, _ answers: String) async throws {
        let rig = try Rig(PreviewArguments(now: now, groupSession: .signedIn))
        let whole = ["about", "config", "rule", "space", "role", "membership", "confirmation", "invite"].map { JSONValue.string("org.atgrp.\($0)") }
        let ours = ["dataset", "number", "entry", "challenge", "challengeParticipant", "time", "list", "game", "project", "folder"]
            .map { JSONValue.string("app.ethogram.\($0)") }
        for line in try Self.lines(answers) {
            let route = try #require(line[0].stringValue), what = try #require(line[1].stringValue)
            let sent: JSONObject = switch route {
            case "read": ["space": .string(what), "collections": .array(what.contains("app.ethogram.group") ? ours : what.contains("inbox") ? ["org.atgrp.invite"] : whole)]
            default: ["method": .string(what), "group": .string(Self.longrun)]
            }
            let answer = try await rig.ask(route, sent: sent)
            #expect(answer.status == line[2].intValue, "\(what)")
            var body = try #require(Self.masked(try answer.json()).objectValue)
            if route == "read", var data = body["data"]?.objectValue {
                func uri(_ row: JSONValue) -> String { row.objectValue?["uri"]?.stringValue ?? "" }
                let rows = (data["records"]?.arrayValue ?? []).sorted { uri($0) < uri($1) }
                #expect(rows.count == line[3].intValue, "\(what)")
                data["records"] = .array(rows)
                data["members"] = .array(Self.sorted(data["members"]?.arrayValue ?? []))
                body["data"] = .object(data)
            }
            #expect(PreviewRig.sha(PreviewRig.canonical(.object(body))) == line[4].stringValue, "\(now) \(what)")
        }
    }

    // MARK: What it can't answer

    /// As `backend/api/groups/[action].js` refuses them, then as a host does.
    @Test func nothingWrongIsAnEmptySuccess() async throws {
        let rig = try Rig(PreviewArguments(groupSession: .signedIn)), L = Self.longrun
        let inMeta: JSONObject = ["space": .string(Self.meta(L)), "repo": .string(L), "collection": "org.atgrp.about", "rkey": "self"]
        func about(_ change: (inout JSONObject) -> Void) -> JSONObject {
            var input = inMeta.merging(["record": ["$type": "org.atgrp.about", "displayName": "X"]]) { $1 }
            change(&input)
            return input
        }
        // The routes.
        for path in ["/groups/", "/groups/nothing", "/groups/notify", "/groups/callback"] {
            #expect(try await Self.refusal(rig.ask(path)) == "404 Not found")
        }
        #expect(try await Self.refusal(rig.ask("/groups/host", [:])) == "405 Method not allowed")
        #expect(try await Self.refusal(rig.ask("/groups/act")) == "405 Method not allowed")
        #expect(try await Self.refusal(rig.ask("/groups/host", token: nil)) == "401 Missing authorization")
        let stranger = try await rig.ask("/groups/host", token: "someone-elses")
        #expect(try Self.refusal(stranger) == "401 Invalid or expired session" && stranger.json().objectValue?["authenticated"] == false)
        // Which group.
        for name in ["", "long run", "longrun"] {
            #expect(try await Self.refusal(rig.ask("/groups/resolve", query: [("group", .string(name))])) == "400 InvalidGroup")
        }
        #expect(try await Self.refusal(rig.ask("/groups/login")) == "400 InvalidGroup")
        for route in ["session", "logout", "act", "upload"] {
            #expect(try await Self.refusal(rig.ask(route, sent: ["group": "longrun.groups.test"])) == "400 A group DID is required")
        }
        // As the group: no method it isn't let make, nor anywhere but its own.
        for method in ["", "com.atproto.space.applyWrites", "com.atproto.space.deleteSpace", "com.atproto.space.getRecord", "com.atproto.space.listRecords"] {
            #expect(try await Self.refusal(rig.act(L, method, ["space": .string(Self.meta(L))])) == "400 InvalidRequest", "\(method)")
        }
        #expect(try await Self.refusal(rig.act(L, "com.atproto.repo.putRecord", ["repo": .string(L), "collection": "app.bsky.actor.profile", "rkey": "self"]))
            == "403 As the group, the app writes to its public repo only to list it for finding")
        let put = "com.atproto.space.putRecord"
        #expect(try await Self.refusal(rig.act(L, put, about { $0["space"] = nil })) == "400 A space is required")
        #expect(try await Self.refusal(rig.act(L, put, about { $0["space"] = .string("at://\(L)/x") })) == "400 Not a space URI")
        #expect(try await Self.refusal(rig.act(L, put, about { $0["space"] = .string(Self.meta(Self.walkers)) }))
            == "403 As the group, the app writes only in the group’s spaces and invites in someone’s inbox")
        // An invite is written into an inbox, never over another.
        let invite: JSONObject = ["space": "at:space/did:plc:preview7member7jo/org.atgrp.inbox/self", "repo": .string(L), "collection": "org.atgrp.invite",
                                  "rkey": "3mtjjjjjjjj2b", "record": ["$type": "org.atgrp.invite"]]
        #expect(try await Self.refusal(rig.act(L, put, invite)).hasPrefix("403 "))
        // What a host wants of a write.
        #expect(try await Self.refusal(rig.act(L, put, about { $0["repo"] = .string(Self.me) })) == "400 InvalidRequest")
        #expect(try await Self.refusal(rig.act(L, put, about { $0["rkey"] = nil })) == "400 InvalidRequest")
        #expect(try await Self.refusal(rig.act(L, put, about { $0["collection"] = nil })) == "400 InvalidRequest")
        #expect(try await Self.refusal(rig.act(L, put, about { $0["record"] = nil })) == "400 InvalidRequest")
        #expect(try await Self.refusal(rig.act(L, put, about { $0["record"] = ["$type": "org.atgrp.config"] })) == "400 InvalidRequest")
        #expect(try await Self.refusal(rig.act(L, put, about { $0["space"] = .string("at:space/\(L)/\(Self.made)") })) == "400 SpaceNotFound")
        #expect(try await Self.refusal(rig.act(L, "com.atproto.space.deleteRecord", ["space": .string(Self.meta(L)), "repo": .string(L)])) == "400 InvalidRequest")
        #expect(try await Self.refusal(rig.act(L, "org.atgrp.denyJoinRequest")) == "400 InvalidRequest")
        for method in ["getSpace", "updateSpace"] {
            let there: JSONObject = ["space": .string("at:space/\(L)/\(Self.made)"), "policy": .object(AtGroupPolicy.trackerSpace.json)]
            #expect(try await Self.refusal(rig.act(L, "com.atproto.space.\(method)", there, params: there)) == "400 SpaceNotFound")
        }
        func space(_ type: JSONValue, _ skey: JSONValue, _ policy: JSONObject = AtGroupPolicy.trackerSpace.json) async throws -> HTTPResponse {
            try await rig.act(L, "com.atproto.space.createSpace", ["spaceType": type, "skey": skey, "policy": .object(policy)])
        }
        #expect(try await Self.refusal(space(.null, "3mtjjjjjjjj22")) == "400 InvalidRequest")
        #expect(try await Self.refusal(space("app.ethogram.group", "self")) == "400 InvalidRequest")
        #expect(try await Self.refusal(space("app.ethogram.group", "3mtjjjjjjjj22", SpacePolicy.member())) == "400 UnsupportedPolicy")
        #expect(try await space("app.ethogram.group", "3mtjjjjjjjj22").ok)
        #expect(try await Self.refusal(space("app.ethogram.group", "3mtjjjjjjjj22")) == "400 SpaceAlreadyExists")
        // As the person.
        #expect(try await Self.refusal(rig.rpc("")) == "400 InvalidRequest")
        #expect(try await Self.refusal(rig.rpc("org.atgrp.requestJoin")) == "400 InvalidGroup")
        for (handle, name, code) in [("", "X", "InvalidHandle"), ("new.elsewhere.test", "X", "InvalidHandle"), ("a_b.groups.test", "X", "InvalidHandle"),
                                     ("new.groups.test", "", "InvalidRequest")] {
            #expect(try await Self.refusal(rig.rpc("org.atgrp.internal.createGroup", nil, ["handle": .string(handle), "displayName": .string(name)])) == "400 \(code)")
        }
        // Nothing of all that was written.
        let rows = try await Self.data(rig.read(Self.meta(L), "org.atgrp.about", "org.atgrp.config"))["records"]?.arrayValue
        #expect(rows?.count == 2 && rows?.contains { $0.objectValue?["value"]?.objectValue?["displayName"] == "Saturday Long Run" } == true)
    }

    @Test func withoutItThereAreNoGroups() async throws {
        let rig = try Rig(PreviewArguments(spaces: .on))
        for route in ["host", "act", "nothing"] { #expect(try await Self.refusal(rig.ask(route, sent: [:])) == "503 GroupsDisabled") }
        #expect(try await Self.refusal(rig.read(Self.meta(Self.longrun), "org.atgrp.about")) == "400 SpaceNotFound")
        func capabilities(_ rig: Rig) async throws -> JSONValue? { try await rig.ask("/oauth/session").json().objectValue?["capabilities"] }
        #expect(try await capabilities(rig) == ["spaces": true, "accountDeletion": true, "moderator": false])
        // `-groups` brings the spaces with it.
        #expect(try await capabilities(Rig()) == ["spaces": true, "accountDeletion": true, "moderator": false, "groups": true,
                                                  "groupHost": "groups.test", "groupGrant": true])
    }

    /// `-terms` and `-email`, as `flags.mjs#contactAnswer` answers them.
    @Test func whatTheBackendSaysOfTheTermsAndTheEmail() async throws {
        func said(_ rig: Rig, _ key: String) async throws -> JSONValue? { try await rig.ask("/oauth/session").json().objectValue?[key] }
        let plain = try Rig(PreviewArguments())
        #expect(try await said(plain, "terms") == nil)
        #expect(try await said(plain, "email") == nil)
        #expect(try await Self.refusal(plain.ask("/account/terms", ["version": 1])) == "503 not_configured")
        let rig = try Rig(PreviewArguments(terms: .due, email: .kept))
        #expect(try await said(rig, "terms") == ["accepted": 0])
        #expect(try await said(rig, "email") == ["held": true])
        let answer = try await rig.ask("/account/terms", ["version": .int(Terms.version), "news": true]).json()
        #expect(answer == ["success": true, "accepted": .int(Terms.version), "news": true])
        #expect(try await said(rig, "terms") == ["accepted": .int(Terms.version)])
        let kept = try #require(EmailChoices(json: try await rig.ask("/account/email").json().objectValue ?? [:]))
        #expect(kept == EmailChoices(email: "alex@example.com", confirmed: true, news: true))
        #expect(try await said(Rig(PreviewArguments(terms: .accepted)), "terms") == ["accepted": .int(Terms.version)])
        #expect(try await Self.refusal(Rig(PreviewArguments(terms: .fail)).ask("/account/terms", ["version": 1])) == "503 not_configured")
        #expect(try await EmailChoices(json: Rig(PreviewArguments(email: PreviewArguments.EmailMode.none)).ask("/account/email").json().objectValue ?? [:]) == EmailChoices())
    }

    // MARK: Signing in as a group

    @Test func aSignInComesBackToTheApp() async throws {
        let rig = try Rig(), home = AppConfig.defaultOAuthCallback.absoluteString
        func login(_ rig: Rig, _ back: String?) async throws -> (said: JSONObject, back: URL) {
            let said = try await Self.data(rig.ask("/groups/login", query: [("group", .string("walkers.groups.test")), ("redirect_uri", back.map(QueryValue.string))]))
            let url = try #require(said["authUrl"]?.stringValue.flatMap { URL(string: $0) })
            return (said, try await rig.world.authenticator.authenticate(url: url, callback: .customScheme("app.ethogram")))
        }
        let (said, back) = try await login(rig, home)
        #expect(said["group"]?.stringValue == Self.walkers && said["redirect_uri"]?.stringValue == home)
        #expect(back.absoluteString == "\(home)?group-signin=done&group=did%3Aplc%3Apreview7group7walkers")
        #expect(try await Self.data(rig.ask("session", sent: ["group": .string(Self.walkers)]))["signedIn"] == true)
        // Any other address ends on the website, and says so.
        for other in ["app.other://oauth/callback", nil] {
            let (said, back) = try await login(rig, other)
            #expect(said["redirect_uri"]?.stringValue == PreviewTransport.webApp && back.absoluteString.hasPrefix(PreviewTransport.webApp + "?group-signin=done"))
        }

        // `-group-session denied`.
        let refused = try Rig(PreviewArguments(groupSession: .denied))
        let (_, no) = try await login(refused, home)
        #expect(FormURLEncoding.decodeForm(no.query(percentEncoded: true) ?? "").map { "\($0.0): \($0.1)" }
            == ["group-signin: failed", "error: The request was denied"])
        #expect(try await Self.data(refused.ask("session", sent: ["group": .string(Self.walkers)]))["signedIn"] == false)
        #expect(try await Self.refusal(refused.act(Self.walkers, AtGrp.listJoinRequests)) == "401 GROUP_SESSION_MISSING")
    }

    /// Mira is on this device too: her sessions and her invites are her own.
    @Test func aSessionIsOnePersons() async throws {
        let rig = try Rig(PreviewArguments(accounts: true, groupSession: .signedIn))
        let mira = "preview-account-mira", L: JSONObject = ["group": .string(Self.longrun)]
        #expect(try await Self.data(rig.ask("session", sent: L))["signedIn"] == true)
        #expect(try await Self.data(rig.ask("session", sent: L, token: mira))["signedIn"] == false)
        #expect(try await Self.refusal(rig.act(Self.longrun, AtGrp.listJoinRequests, token: mira)) == "401 GROUP_SESSION_MISSING")
        #expect(try await Self.data(rig.rpc(AtGrp.getActorInvites, token: mira))["invites"] == [])
        #expect(try await Self.data(rig.rpc(AtGrp.getActorInvites))["invites"]?.arrayValue?.count == 1)
        #expect(try await Self.refusal(rig.read(Self.members(Self.longrun), AtGrp.membership, token: mira)) == "403 NotAuthorized")
        #expect(try await rig.read(Self.meta(Self.longrun), AtGrp.about, token: mira).ok)
    }

    // MARK: What a real host does

    @Test func lettingSomeoneInAnswersThem() async throws {
        let rig = try Rig(PreviewArguments(groupSession: .signedIn)), jo = "did:plc:preview7member7jo"
        #expect(try await Self.data(rig.act(Self.longrun, AtGrp.listJoinRequests))["requests"]?.arrayValue?.count == 1)
        #expect(try await rig.act(Self.longrun, "com.atproto.space.putRecord", [
            "space": .string(Self.members(Self.longrun)), "repo": .string(Self.longrun), "collection": "org.atgrp.membership", "rkey": .string(jo),
            "record": .object(AtGroups.membershipRecord(roles: [], createdAt: "2026-10-18T19:20:00.000Z")),
        ]).ok)
        #expect(try await Self.data(rig.act(Self.longrun, AtGrp.listJoinRequests))["requests"] == [])
    }

    /// An invite is sent with no key: the host's is a TID, and it is in the inbox.
    @Test func theHostNamesWhatHasNoKey() async throws {
        let rig = try Rig(PreviewArguments(groupSession: .signedIn)), jo = "did:plc:preview7member7jo"
        let sent = try await Self.data(rig.act(Self.longrun, "com.atproto.space.createRecord", [
            "space": .string("at:space/\(jo)/org.atgrp.inbox/self"), "repo": .string(Self.longrun), "collection": "org.atgrp.invite",
            "record": .object(AtGroups.inviteRecord(message: "Come along", now: rig.world.clock.now())),
        ]))
        let uri = try #require(sent["uri"]?.stringValue), at = try #require(SpaceURI.parse(uri))
        #expect(at.rkey.map(TID.isTID) == true && at.did == Self.longrun)
        let invites = try await Self.data(rig.rpc(AtGrp.listInvites, Self.longrun))["invites"]?.arrayValue ?? []
        #expect(invites.first?.objectValue?["uri"]?.stringValue == uri && invites.count == 2)
        // Nobody else's inbox is anyone's to read.
        #expect(try await Self.refusal(rig.read("at:space/\(jo)/org.atgrp.inbox/self", AtGrp.invite)) == "400 SpaceNotFound")
    }

    @Test func aGroupKeepsItsSpacesToItsMembers() async throws {
        let rig = try Rig(PreviewArguments(groupSession: .signedIn)), L = Self.longrun
        let policy: JSONObject = ["$type": "org.atgrp.policy", "grants": [["role": "member", "read": true]]]
        #expect(try await rig.act(L, "com.atproto.space.updateSpace", ["space": .string(Self.meta(L)), "policy": .object(policy)]).ok)
        #expect(try await rig.act(L, "com.atproto.space.createSpace", ["spaceType": "app.ethogram.group", "skey": "3mtjjjjjjjj22",
                                                                       "policy": .object(AtGroupPolicy.trackerSpace.json)]).ok)
        let own = "at:space/\(L)/\(Self.made)", spaces = [Self.meta(L), Self.members(L), own]
        for space in spaces { #expect(try await rig.read(space, AtGrp.about).ok, "\(space)") }
        #expect(try await rig.rpc(AtGrp.leaveGroup, L).ok)
        for space in spaces { #expect(try await Self.refusal(rig.read(space, AtGrp.about)) == "403 NotAuthorized", "\(space)") }
        // One it never made, and one of a group that keeps its profile to itself from the start.
        #expect(try await Self.refusal(rig.read("at:space/\(L)/app.ethogram.group/3mtjjjjjjjj2c", "app.ethogram.number")) == "400 SpaceNotFound")
        let quiet = try await Self.data(rig.rpc(AtGrp.createGroup, nil, ["handle": "quiet.groups.test", "displayName": "Quiet", "metaPublicRead": false]))
        let made = try #require(quiet["did"]?.stringValue)
        #expect(try await rig.ask("login", sent: ["group": .string(made)]).ok)
        #expect(try await Self.data(rig.act(made, "com.atproto.space.getSpace", params: ["space": .string(Self.meta(made))]))["policy"] == .object(policy))
    }

    @Test func aDeletedGroupIsGone() async throws {
        let rig = try Rig(PreviewArguments(groupSession: .signedIn)), L = Self.longrun
        func mine(_ type: String) async throws -> [String] {
            try await (Self.data(rig.proxy("com.atproto.space.listSpaces", query: [("spaceType", .string(type))]))["spaces"]?.arrayValue ?? [])
                .compactMap { $0.objectValue?["space"]?.stringValue }
        }
        #expect(try await mine(AtGrp.members) == [Self.members(L)])
        #expect(try await mine(AtGrp.trackerSpaceType).contains { $0.contains(L) })
        #expect(try await rig.rpc(AtGrp.deleteGroup, L).ok)
        #expect(try await mine(AtGrp.members).isEmpty)
        #expect(try await !mine(AtGrp.trackerSpaceType).contains { $0.contains(L) })
        #expect(try await Self.refusal(rig.read(Self.meta(L), AtGrp.about)) == "400 SpaceNotFound")
        #expect(try await Self.refusal(rig.act(L, "com.atproto.server.getSession")) == "404 GroupNotFound")
        #expect(try await Self.data(rig.ask("session", sent: ["group": .string(L)]))["signedIn"] == false)
        // The account's own private group is no group of a host's.
        #expect(try await !mine(AtGrp.trackerSpaceType).isEmpty)
    }

    // MARK: The rest of the preview with them

    /// Joining is two records: the group's, then the person's own yes, which
    /// makes it one of theirs.
    @Test func aConfirmationMakesItOnesOwn() async throws {
        let rig = try Rig(), space = Self.members(Self.walkers)
        func confirm() async throws -> HTTPResponse {
            try await rig.proxy("com.atproto.space.putRecord", ["space": .string(space), "repo": .string(Self.me), "collection": .string(AtGrp.confirmation),
                                                                "rkey": "self", "record": .object(AtGroups.confirmationRecord(now: rig.world.clock.now()))])
        }
        #expect(try await rig.rpc(AtGrp.requestJoin, Self.walkers).ok)
        #expect(try await confirm().ok)
        let listed = try await Self.data(rig.proxy("com.atproto.space.listSpaces", query: [("spaceType", .string(AtGrp.members))]))["spaces"]?.arrayValue
        #expect(listed?.count == 2)
        let rows = try await Self.data(rig.read(space, AtGrp.confirmation))["records"]?.arrayValue ?? []
        #expect(Set(rows.compactMap { $0.objectValue?["did"]?.stringValue }) == [Self.me, "did:plc:preview7member7imani"])
    }

    @Test func aPictureIsServedToWhoMayReadIt() async throws {
        let rig = try Rig(PreviewArguments(groupSession: .signedIn)), L = Self.longrun, png = Data([0x89, 0x50, 0x4E, 0x47, 1, 2, 3])
        func upload(_ type: String, _ bytes: Data) async throws -> HTTPResponse {
            try await rig.ask("upload", sent: ["group": .string(L), "encoding": .string(type), "blob": .string(bytes.base64EncodedString())])
        }
        func picture(_ cid: String, _ space: String = Self.meta(Self.longrun), _ repo: String = Self.longrun) async throws -> HTTPResponse {
            try await rig.ask("/groups/blob", query: [("space", .string(space)), ("repo", .string(repo)), ("cid", .string(cid))])
        }
        let blob = try #require(try await Self.data(upload("image/webp", png))["blob"]?.objectValue)
        #expect(blob["$type"] == "blob" && blob["mimeType"] == "image/webp" && blob["size"] == 7)
        let cid = try #require(blob["ref"]?.objectValue?["$link"]?.stringValue)
        let kept = try await picture(cid)
        #expect(kept.status == 200 && kept.header("content-type") == "image/webp" && kept.body == png)
        // The fixture's own, a picture of two pixels by two, for any other name.
        let other = try await picture("bafkreigh2akiscaildcqabsyg3dfr6chu3fgpregiymsck7e7aqa4s52zy")
        #expect(other.status == 200 && other.header("content-type") == "image/png" && other.body.prefix(4) == png.prefix(4))

        for (type, bytes, words) in [("image/gif", png, "400 A PNG, JPEG or WebP image is required"), ("image/png", Data(), "413 The image must be under 2 MB"),
                                     ("image/png", Data(count: 2_000_001), "413 The image must be under 2 MB")] {
            #expect(try await Self.refusal(upload(type, bytes)) == words)
        }
        #expect(try await Self.refusal(rig.ask("upload", sent: ["group": .string(Self.walkers), "encoding": "image/png", "blob": "AAAA"])) == "401 GROUP_SESSION_MISSING")
        for (name, space, repo) in [("short", Self.meta(L), L), (cid, "nowhere", L), (cid, Self.meta(L), "longrun.groups.test"), (cid, "\(Self.meta(L))/\(L)/org.atgrp.about/self", L)] {
            #expect(try await Self.refusal(picture(name, space, repo)) == "400 A space, a repo and a CID are required")
        }
        #expect(try await Self.refusal(picture(cid, Self.meta(Self.closed), Self.closed)) == "403 NotAuthorized")
        #expect(try await Self.refusal(picture(cid, "at:space/did:plc:nobody/org.atgrp.meta/self", "did:plc:nobody")) == "400 SpaceNotFound")
    }

    /// `addGroupDeclarations`: three asked to be found, the newest first.
    @Test func findAGroupHasTheOnesDeclared() async throws {
        func declared(_ arguments: PreviewArguments) async throws -> [JSONObject] {
            let world = try PreviewRig.world(arguments)
            let url = "\(PreviewTransport.appView)/rest/v1/trackerapp_group_declarations?select=did,handle,indexed_at&order=indexed_at.desc&limit=50"
            return try await (world.transport.send(HTTPRequest(method: .GET, url: #require(URL(string: url)))).json().arrayValue ?? []).compactMap(\.objectValue)
        }
        let rows = try await declared(PreviewArguments(social: true, groups: true))
        #expect(rows.compactMap { $0["handle"]?.stringValue } == ["swim.groups.test", "closed.groups.test", "walkers.groups.test"])
        #expect(rows.map(\.count) == [3, 3, 3] && rows.first?["did"]?.stringValue == Self.swimmers)
        #expect(rows.compactMap { $0["indexed_at"]?.stringValue.map { String($0.prefix(16)) } } == ["2026-10-15T09:00", "2026-10-12T09:00", "2026-09-18T09:00"])
        #expect(try await declared(PreviewArguments(social: true)).isEmpty)
    }

    /// The people only the groups bring have names, and are in no search.
    @Test func itsMembersHaveNames() async throws {
        let kai = "did:plc:preview7member7kai", rowan = "did:plc:preview7member7rowan"
        for social in [false, true] {
            let world = try PreviewRig.world(PreviewArguments(social: social, groups: true))
            let bsky = BskyService(appView: PublicAppView(hosts: HostSettings(kv: world.kv), transport: world.transport))
            let known = await bsky.getProfiles([kai, rowan])
            #expect(known[kai]?.displayName == "Kai" && known[rowan]?.handle == "rowan.tracker.test", "\(social)")
            #expect(await bsky.searchActorsTypeahead("kai").allSatisfy { $0.did != kai })
        }
    }

    /// The app's own store over it: the groups, who invited the account, and
    /// something done in one, as a screen shows them.
    @Test @MainActor func theStoreOverIt() async throws {
        let run = try PreviewRun(PreviewArguments(groups: true, groupSession: .signedIn)), groups = run.groups
        try await run.open()
        try await run.until("the groups are read") { groups.status == .ready && groups.groups[Self.longrun]?.requestsState == .ready }
        #expect(groups.mine == [Self.longrun] && groups.invites.map(\.group) == [Self.walkers] && groups.host == .unread)
        #expect(groups.groups[Self.longrun]?.trackerSpace.map { run.spaces.allSpaceUris.contains($0) } == true)
        #expect(groups.noticeRows.map { $0["type"] }.contains("group_requests") && groups.noticeRows.count == 2)
        #expect(await groups.join(Self.walkers, invite: groups.invites.first?.uri) == .admitted)
        #expect(groups.mine == [Self.longrun, Self.walkers] && groups.noticeRows.count == 1)
        #expect(run.toasts.toasts.isEmpty)
    }

    /// The last launch knew the group's own space, as it did the account's.
    @Test @MainActor func theDeviceRemembersItsTrackerSpace() async throws {
        let world = try PreviewRig.world(PreviewArguments(groups: true))
        let kept = try #require(world.kv.string(forKey: "tracker-spaces-\(Self.me)"))
        #expect(kept.contains(Self.longrun) && kept.contains(Self.me) && !kept.contains("org.atgrp"))
        let without = try PreviewRig.world(PreviewArguments(spaces: .on))
        #expect(world.snapshot != nil && world.snapshot == without.snapshot)
    }
}
