// Net/BFF/BFFClient+Groups.swift (owner 03; docs/ios/port/03-services.md
// §2.4.15, §3.4; `oauth-client-backend.js`, "Atmosphere Groups"): the calls to
// `/groups/*` (docs/GROUPS.md).
//
// There are two sessions behind them, never mixed. `groupRpc` and `groupBlob`
// are the person's own, sent on by their host. `asGroup` and `uploadGroupBlob`
// go through this person's session as the group, which the server keeps. Without
// one those are refused with `GROUP_SESSION_MISSING`: that is about the group,
// and says nothing of who is signed in here.
//
// Each goes out as the account it names, whichever the app is in by then (C-128).

import Foundation

extension BFFClient {
    /// The host New group starts groups on; nil where there is none.
    public func groupHost(as did: String? = nil) async throws -> AtGroupHost? {
        AtGroupHost(json: .object(try await groups("host", as: did).answered("groups/host")))
    }

    /// Who a group named by its handle or DID is.
    public func resolveGroup(_ group: String, as did: String? = nil) async throws -> AtGroupIdentity {
        guard let found = AtGroupIdentity(json: try await groups("resolve", [("group", group)], as: did)) else {
            throw JSONValue.unanswered("groups/resolve")
        }
        return found
    }

    /// Where the person signs this app in as `group`, coming back to the
    /// sign-in's own address (C-291). A server that would end the trip
    /// anywhere else, or doesn't say where, is refused before a sheet opens:
    /// the person would be left on its page.
    func groupSignIn(_ group: String, as did: String? = nil) async throws -> AtGroupTrip {
        let home = config.oauthCallbackURL.absoluteString
        let answer = try await groups("login", [("group", group), ("redirect_uri", home)], as: did).objectValue
        guard let url = Self.webAddress(answer?["authUrl"]), let named = answer?["group"]?.stringValue, AtGroups.isDID(named),
              let end = answer?["redirect_uri"]?.stringValue, JSText.utf8Equal(end, home) else {
            throw Self.unreadable("Couldn’t sign in as the group.")
        }
        return AtGroupTrip(url: url, group: named)
    }

    /// This person's session as the group, a DID.
    public func groupSession(_ group: String, as did: String? = nil) async throws -> AtGroupSession {
        guard let session = AtGroupSession(json: try await groups("session", [("group", group)], as: did)) else {
            throw JSONValue.unanswered("groups/session")
        }
        return session
    }

    /// Gives this person's session as the group back.
    public func groupSignOut(_ group: String, as did: String? = nil) async throws {
        _ = try await groups("logout", body: [.init("group", .string(group))], as: did)
    }

    /// One call as the group; its output, `.null` when it has none.
    public func asGroup(_ group: String, _ method: GroupActMethod, params: JSONObject? = nil, input: JSONObject? = nil,
                        as did: String? = nil) async throws -> JSONValue {
        try await groups("act", body: [.init("group", .string(group)), .init("method", .string(method.rawValue))]
            + Self.member("params", params) + Self.member("input", input), as: did)
    }

    /// One of the person's own calls to a group's host. `group` is nil for the
    /// two the app's own group host answers.
    public func groupRpc(_ method: GroupRPCMethod, group: String? = nil, params: JSONObject? = nil, input: JSONObject? = nil,
                         as did: String? = nil) async throws -> JSONValue {
        let named = group.flatMap { $0.isEmpty ? nil : OrderedJSON.Member("group", .string($0)) }
        return try await groups("rpc", body: [.init("method", .string(method.rawValue))] + (named.map { [$0] } ?? [])
            + Self.member("input", input) + Self.member("params", params), as: did)
    }

    /// Uploads the group's picture, as the group: `{ blob }`. A PNG, JPEG or
    /// WebP under 2 MB.
    public func uploadGroupBlob(_ bytes: Data, encoding: String, group: String, as did: String? = nil) async throws -> JSONValue {
        try await groups("upload", body: [
            .init("group", .string(group)), .init("blob", .string(bytes.base64EncodedString())), .init("encoding", .string(encoding)),
        ], as: did)
    }

    /// A picture in a group's space, read as the person. The answer is the
    /// picture itself, so only a refusal of it is JSON.
    public func groupBlob(space: String, repo: String, cid: String, as did: String? = nil) async throws -> AtGroupPicture {
        let token = try await token(for: did)
        let response = try await transport.send(HTTPRequest(
            method: .GET, url: try endpoint("/groups/blob", query: [
                ("space", .string(space)), ("repo", .string(repo)), ("cid", .string(cid)),
            ]), headers: ["Authorization": "Bearer \(token)"]))
        let fallback = "Image failed (\(response.status))"
        if response.ok {
            // A network's own page can answer 200 too.
            guard let type = response.header("content-type"), type.lowercased().hasPrefix("image/"), !response.body.isEmpty else {
                throw Self.unreadable(fallback)
            }
            return AtGroupPicture(data: response.body, type: type)
        }
        let error = failure(response.status, Self.object(response) ?? [:], fallback: fallback, token: token)
        if response.status == 401, let reason = SignInReason.ofCode(error.code) { await sessionEnded(reason, token: token) }
        throw error
    }

    // MARK: One request

    /// `_groups`, a GET: a parameter with nothing in it is left out.
    private func groups(_ action: String, _ query: [(String, String)] = [], as did: String?) async throws -> JSONValue {
        let token = try await token(for: did)
        let url = try endpoint("/groups/\(action)", query: query.map { ($0.0, $0.1.isEmpty ? nil : .string($0.1)) })
        let answer = try await ask(HTTPRequest(method: .GET, url: url, headers: ["Authorization": "Bearer \(token)"]), token: token,
                                   fallback: Self.groupFailed).data
        return heard(answer, token: token)
    }

    /// `_groups`, a POST.
    private func groups(_ action: String, body: [OrderedJSON.Member], as did: String?) async throws -> JSONValue {
        let token = try await token(for: did)
        return heard(try await post("/groups/\(action)", body, token: token, fallback: Self.groupFailed), token: token)
    }

    private func heard(_ answer: JSONObject, token: String) -> JSONValue {
        if token == sessionToken { noteSuccess() }
        return answer["data"] ?? .null
    }

    private static func groupFailed(_ status: Int) -> String { "Group call failed (\(status))" }

    private static func member(_ key: String, _ value: JSONObject?) -> [OrderedJSON.Member] {
        value.map { [.init(key, OrderedJSON(.object($0)))] } ?? []
    }
}
