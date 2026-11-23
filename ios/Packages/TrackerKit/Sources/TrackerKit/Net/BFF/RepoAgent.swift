// The one repo protocol (00 §3.6, 03 §3.5): what a service calls where the
// web calls `oauthClient.agent.*` (oauth-client-backend.js#_buildAgent).
//
// A service takes `any RepoAgent`, never the backend client, so the way the
// app is signed in stays swappable and a test hands it a repo kept in
// memory. `XRPCAgent` is the agent over the backend's proxy.
//
// The protocol is four primitives. The typed calls below are the agent's
// methods as the web's services use them: each names its NSID, sends the
// parameters in the order the JS object literal has them, and reads the
// answer the way the service reads `res?.data` (`AtprotoOutputs.swift`).

import Foundation

public protocol RepoAgent: Sendable {
    /// An XRPC query (GET): the `data` of the answer, `.null` when it has
    /// none.
    ///
    /// - Throws: `XRPCError`, with the status and the code as the host or
    ///   the backend sent them, and no status when there was no answer.
    func query(_ nsid: String, params: QueryItems, atprotoProxy: String?) async throws -> JSONValue

    /// The same query with the order of every object's keys kept, for the
    /// one reader that depends on it: a sample record's fields
    /// (connection.js#flattenPaths, 00 C-33).
    func queryOrdered(_ nsid: String, params: QueryItems, atprotoProxy: String?) async throws -> OrderedJSON

    /// An XRPC procedure (POST) with `input` as its JSON body: the `data`
    /// of the answer.
    func procedure(_ nsid: String, input: JSONObject) async throws -> JSONValue

    /// Uploads a blob: `{ blob }`, the reference a record embeds. nil for
    /// `encoding` sends `application/octet-stream`.
    func uploadBlob(_ bytes: Data, encoding: String?) async throws -> JSONValue
}

/// appViewService.js#getAppViewProxyHeader: the `X-Atproto-Proxy` value
/// that sends a signed-in read to Bluesky's AppView. A constant, not the
/// person's choice of public AppView.
///
/// The one place the literal is written. `HostSettings.appViewProxyHeader`
/// (unit 3c) is defined from it.
enum AppViewProxy {
    static let header = "did:web:api.bsky.app#bsky_appview"
}

// MARK: - com.atproto.repo

public extension RepoAgent {
    /// `com.atproto.repo.createRecord(input)`.
    func createRecord(_ input: JSONObject) async throws -> WriteOutput {
        WriteOutput(json: try await procedure("com.atproto.repo.createRecord", input: input))
    }

    /// `com.atproto.repo.putRecord({ repo, collection, rkey, record })`.
    func putRecord(repo: String, collection: String, rkey: String, record: JSONObject) async throws -> WriteOutput {
        WriteOutput(json: try await procedure("com.atproto.repo.putRecord", input: [
            "repo": .string(repo), "collection": .string(collection), "rkey": .string(rkey), "record": .object(record),
        ]))
    }

    /// `com.atproto.repo.deleteRecord({ repo, collection, rkey })`.
    func deleteRecord(repo: String, collection: String, rkey: String) async throws {
        _ = try await procedure("com.atproto.repo.deleteRecord", input: [
            "repo": .string(repo), "collection": .string(collection), "rkey": .string(rkey),
        ])
    }

    /// `com.atproto.repo.getRecord({ repo, collection, rkey })`.
    ///
    /// - Throws: an `XRPCError` that `isRecordNotFound` when the record is
    ///   not there (a PDS answers 400 `RecordNotFound`).
    func getRecord(repo: String, collection: String, rkey: String) async throws -> GetRecordOutput {
        GetRecordOutput(json: try await query("com.atproto.repo.getRecord", params: [
            ("repo", .string(repo)), ("collection", .string(collection)), ("rkey", .string(rkey)),
        ], atprotoProxy: nil))
    }

    /// `com.atproto.repo.listRecords({ repo, collection, limit, cursor })`:
    /// one page. The first call has no cursor, and a loader goes on while
    /// the answer has one.
    func listRecords(repo: String, collection: String, limit: Int = 100, cursor: String? = nil) async throws -> ListRecordsOutput {
        ListRecordsOutput(json: try await query("com.atproto.repo.listRecords", params: [
            ("repo", .string(repo)), ("collection", .string(collection)), ("limit", .int(limit)), ("cursor", cursor.map(QueryValue.string)),
        ], atprotoProxy: nil))
    }

    /// `com.atproto.repo.describeRepo({ repo })`: the NSIDs of the
    /// collections in the repo. nil when the answer lists none at all
    /// (connectionService.js reads that as `[]`).
    func describeRepo(repo: String) async throws -> [String]? {
        let data = try await query("com.atproto.repo.describeRepo", params: [("repo", .string(repo))], atprotoProxy: nil)
        return data.objectValue?["collections"]?.arrayValue?.compactMap(\.stringValue)
    }
}

// MARK: - com.atproto.space (records in a permissioned repo)

public extension RepoAgent {
    /// `com.atproto.space.putRecord({ space, repo, collection, rkey, record })`:
    /// the answer's `data`, nil when it has none.
    func spacePutRecord(space: String, repo: String, collection: String, rkey: String, record: JSONObject) async throws -> JSONObject? {
        try await procedure("com.atproto.space.putRecord", input: [
            "space": .string(space), "repo": .string(repo), "collection": .string(collection), "rkey": .string(rkey),
            "record": .object(record),
        ]).objectValue
    }

    /// `com.atproto.space.deleteRecord({ space, repo, collection, rkey })`.
    func spaceDeleteRecord(space: String, repo: String, collection: String, rkey: String) async throws {
        _ = try await procedure("com.atproto.space.deleteRecord", input: [
            "space": .string(space), "repo": .string(repo), "collection": .string(collection), "rkey": .string(rkey),
        ])
    }

    /// `com.atproto.space.getRecord({ space, repo, collection, rkey })`: the
    /// answer's `data` (`{ value, … }`), nil when it has none.
    func spaceGetRecord(space: String, repo: String, collection: String, rkey: String) async throws -> JSONObject? {
        try await query("com.atproto.space.getRecord", params: [
            ("space", .string(space)), ("repo", .string(repo)), ("collection", .string(collection)), ("rkey", .string(rkey)),
        ], atprotoProxy: nil).objectValue
    }

    /// `com.atproto.space.listRecords({ space, repo, collection, limit, cursor })`:
    /// one page of the caller's own repo in a space.
    func spaceListRecords(space: String, repo: String, collection: String, limit: Int = 100,
                          cursor: String? = nil) async throws -> SpaceListRecordsOutput {
        SpaceListRecordsOutput(json: try await query("com.atproto.space.listRecords", params: [
            ("space", .string(space)), ("repo", .string(repo)), ("collection", .string(collection)), ("limit", .int(limit)),
            ("cursor", cursor.map(QueryValue.string)),
        ], atprotoProxy: nil))
    }

    /// `com.atproto.space.listSpaces({ limit, cursor, type? })`: one page of
    /// the spaces this account holds a repo in. `type` is sent only when it
    /// is not empty (`...(type ? { type } : {})`).
    func listSpaces(limit: Int, cursor: String? = nil, type: String? = nil) async throws -> (uris: [String], cursor: String?) {
        let named = type.flatMap { $0.isEmpty ? nil : QueryValue.string($0) }
        return AtprotoOutput.spaces(try await query("com.atproto.space.listSpaces", params: [
            ("limit", .int(limit)), ("cursor", cursor.map(QueryValue.string)), ("type", named),
        ], atprotoProxy: nil))
    }
}

// MARK: - com.atproto.simplespace (the spaces themselves)

public extension RepoAgent {
    /// `com.atproto.simplespace.createSpace(input)`: the new space's URI,
    /// nil when the answer names none.
    ///
    /// - Throws: an `XRPCError` with the code `SpaceAlreadyExists` for a
    ///   space that is there already.
    func createSpace(_ input: JSONObject) async throws -> String? {
        try await procedure("com.atproto.simplespace.createSpace", input: input).objectValue?["uri"].flatMap(AtprotoOutput.text)
    }

    /// `com.atproto.simplespace.updateSpace(input)`.
    func updateSpace(_ input: JSONObject) async throws {
        _ = try await procedure("com.atproto.simplespace.updateSpace", input: input)
    }

    /// `com.atproto.simplespace.deleteSpace({ space })`.
    func deleteSpace(space: String) async throws {
        _ = try await procedure("com.atproto.simplespace.deleteSpace", input: ["space": .string(space)])
    }

    /// `com.atproto.simplespace.getSpace({ space })`:
    /// `{ uri, readPolicy, writePolicy, appAccess }`, nil when the answer
    /// has no `data`.
    func getSpace(space: String) async throws -> JSONObject? {
        try await query("com.atproto.simplespace.getSpace", params: [("space", .string(space))], atprotoProxy: nil).objectValue
    }

    /// `com.atproto.simplespace.putMember({ space, did, read, write })`:
    /// adds a member, or replaces their access.
    func putMember(space: String, did: String, read: Bool, write: Bool) async throws {
        _ = try await procedure("com.atproto.simplespace.putMember", input: [
            "space": .string(space), "did": .string(did), "read": .bool(read), "write": .bool(write),
        ])
    }

    /// `com.atproto.simplespace.removeMember({ space, did })`.
    func removeMember(space: String, did: String) async throws {
        _ = try await procedure("com.atproto.simplespace.removeMember", input: ["space": .string(space), "did": .string(did)])
    }

    /// `com.atproto.simplespace.listMembers({ space, limit, cursor })`: one
    /// page.
    func listMembers(space: String, limit: Int = 100, cursor: String? = nil) async throws -> (members: [SpaceMember], cursor: String?) {
        AtprotoOutput.members(try await query("com.atproto.simplespace.listMembers", params: [
            ("space", .string(space)), ("limit", .int(limit)), ("cursor", cursor.map(QueryValue.string)),
        ], atprotoProxy: nil))
    }
}

// MARK: - app.bsky

public extension RepoAgent {
    /// `app.bsky.actor.getProfile({ actor })`, sent through the proxy to
    /// Bluesky's AppView as the signed-in account: the profile view, `[:]`
    /// when the answer has none. (The web keeps this call and does not use
    /// it today.)
    func getProfileViaProxy(actor: String) async throws -> JSONObject {
        try await query("app.bsky.actor.getProfile", params: [("actor", .string(actor))],
                        atprotoProxy: AppViewProxy.header).objectValue ?? [:]
    }
}
