// Net/BFF/RepoAgent.swift (owner 03; docs/ios/port/03-services.md §3.5; the
// web's `oauthClient.agent`): the calls the app makes to the signed-in
// account's own host. `XRPCAgent` sends them through the backend's proxy,
// `OwnRepoReader` asks the host itself for the public records a load reads,
// and the tests' `FakeRepoAgent` answers from memory.
//
// Records go in and come out as the JSON they are (a typed model would drop
// what it doesn't know). A put may name the version it replaces
// (`SwapRecord`); the Books and Films writes send their whole input through
// `procedure`.

import Foundation

public protocol RepoAgent: Sendable {
    /// GET one XRPC query; its output.
    func query(_ nsid: String, params: QueryItems, atprotoProxy: String?) async throws -> JSONValue
    /// The same, with the members in the order the host wrote them (C-33: the
    /// fields of a sample record).
    func queryOrdered(_ nsid: String, params: QueryItems, atprotoProxy: String?) async throws -> OrderedJSON
    /// POST one XRPC procedure; its output.
    func procedure(_ nsid: String, input: JSONObject) async throws -> JSONValue
    /// The same, and where the account's limit at its host stands after it;
    /// nil when nobody says.
    func limited(_ nsid: String, input: JSONObject) async throws -> (output: JSONValue, limit: RateLimit?)
    /// `{ blob }`. Pass the image's type: the grant covers `image/*` only.
    func uploadBlob(_ bytes: Data, encoding: String?) async throws -> JSONValue
    /// One collection, newest key first, in ranges side by side: the whole of
    /// it, or its first page with the cursor to go on from, a page at a time.
    /// nil to read it a page at a time from the start, which is every agent's
    /// answer but the one that asks the host itself (`OwnRepoReader`).
    ///
    /// - Parameter cuts: the keys to start the ranges below, in any order,
    ///   asked for only when there is more than a page.
    func listInRanges(repo: String, collection: String, cuts: @escaping @Sendable () async -> [String]) async throws -> ListRecordsOutput?
}

/// The version a put replaces (`swapRecord`). The host refuses the put when it
/// holds another (`XRPCError.isSwapRefused`).
public enum SwapRecord: Sendable, Hashable {
    /// The one with this cid.
    case version(String)
    /// None: there is no record yet.
    case absent
}

public extension RepoAgent {
    func limited(_ nsid: String, input: JSONObject) async throws -> (output: JSONValue, limit: RateLimit?) {
        (try await procedure(nsid, input: input), nil)
    }

    func listInRanges(repo: String, collection: String, cuts: @escaping @Sendable () async -> [String]) async throws -> ListRecordsOutput? { nil }
}

// MARK: com.atproto.repo

public extension RepoAgent {
    /// Deletes records in one write: all of them or none. One that isn't there
    /// fails it whole, on the reference host.
    func applyDeletes(repo: String, _ records: [(collection: String, rkey: String)]) async throws -> RateLimit? {
        let writes = records.map { record in
            JSONValue.object(["$type": "com.atproto.repo.applyWrites#delete", "collection": .string(record.collection),
                              "rkey": .string(record.rkey)])
        }
        return try await limited("com.atproto.repo.applyWrites", input: ["repo": .string(repo), "writes": .array(writes)]).limit
    }

    @discardableResult
    func createRecord(_ input: JSONObject) async throws -> WriteOutput {
        WriteOutput(json: try await procedure("com.atproto.repo.createRecord", input: input))
    }

    /// - Parameter swap: the version it replaces; nil replaces whatever is
    ///   there.
    @discardableResult
    func putRecord(repo: String, collection: String, rkey: String, record: JSONObject,
                   swap: SwapRecord? = nil) async throws -> WriteOutput {
        var input: JSONObject = [
            "repo": .string(repo), "collection": .string(collection), "rkey": .string(rkey), "record": .object(record),
        ]
        switch swap {
        case .version(let cid)?: input["swapRecord"] = .string(cid)
        case .absent?: input["swapRecord"] = .null
        case nil: break
        }
        let written = try await limited("com.atproto.repo.putRecord", input: input)
        return WriteOutput(json: written.output, limit: written.limit)
    }

    func deleteRecord(repo: String, collection: String, rkey: String) async throws {
        _ = try await procedure("com.atproto.repo.deleteRecord", input: [
            "repo": .string(repo), "collection": .string(collection), "rkey": .string(rkey),
        ])
    }

    /// Throws an error `isRecordNotFound` reads when there is none.
    func getRecord(repo: String, collection: String, rkey: String) async throws -> GetRecordOutput {
        try GetRecordOutput(json: try await query("com.atproto.repo.getRecord", params: [
            ("repo", .string(repo)), ("collection", .string(collection)), ("rkey", .string(rkey)),
        ], atprotoProxy: nil))
    }

    /// Whether `getRecord`, which threw `error`, asked for a record that isn't
    /// there: the host's word for it, or its own list's.
    func isRecordMissing(_ error: any Error, repo: String, collection: String, rkey: String) async -> Bool {
        await TrackerKit.isRecordMissing(error, rkey: rkey) { try await listRecords(repo: repo, collection: collection) }
    }

    /// One page.
    func listRecords(repo: String, collection: String, limit: Int = 100, cursor: String? = nil) async throws -> ListRecordsOutput {
        try ListRecordsOutput(json: try await query("com.atproto.repo.listRecords", params: [
            ("repo", .string(repo)), ("collection", .string(collection)), ("limit", .int(limit)),
            ("cursor", cursor.map(QueryValue.string)),
        ], atprotoProxy: nil))
    }

    /// The collections in a repo; nil when the answer names none.
    func describeRepo(repo: String) async throws -> [String]? {
        try await query("com.atproto.repo.describeRepo", params: [("repo", .string(repo))], atprotoProxy: nil)
            .answered("describeRepo")["collections"]?.arrayValue?.compactMap(\.stringValue)
    }
}

// MARK: com.atproto.space

public extension RepoAgent {
    @discardableResult
    func spacePutRecord(space: String, repo: String, collection: String, rkey: String,
                        record: JSONObject) async throws -> JSONObject? {
        try await limitedSpacePut(space: space, repo: repo, collection: collection, rkey: rkey, record: record).output
    }

    /// The same, and where the account's limit at its host stands after it.
    func limitedSpacePut(space: String, repo: String, collection: String, rkey: String,
                         record: JSONObject) async throws -> (output: JSONObject?, limit: RateLimit?) {
        let written = try await limited("com.atproto.space.putRecord", input: [
            "space": .string(space), "repo": .string(repo), "collection": .string(collection), "rkey": .string(rkey),
            "record": .object(record),
        ])
        return (written.output.objectValue, written.limit)
    }

    func spaceDeleteRecord(space: String, repo: String, collection: String, rkey: String) async throws {
        _ = try await procedure("com.atproto.space.deleteRecord", input: [
            "space": .string(space), "repo": .string(repo), "collection": .string(collection), "rkey": .string(rkey),
        ])
    }

    func spaceGetRecord(space: String, repo: String, collection: String, rkey: String) async throws -> JSONObject? {
        try await query("com.atproto.space.getRecord", params: [
            ("space", .string(space)), ("repo", .string(repo)), ("collection", .string(collection)), ("rkey", .string(rkey)),
        ], atprotoProxy: nil).record()
    }

    /// One page of one repo in a space.
    func spaceListRecords(space: String, repo: String, collection: String, limit: Int = 100,
                          cursor: String? = nil) async throws -> SpaceListRecordsOutput {
        try SpaceListRecordsOutput(json: try await query("com.atproto.space.listRecords", params: [
            ("space", .string(space)), ("repo", .string(repo)), ("collection", .string(collection)), ("limit", .int(limit)),
            ("cursor", cursor.map(QueryValue.string)),
        ], atprotoProxy: nil))
    }

    /// One page of the spaces this account holds a repo in or is the authority
    /// of. A host answers only a listing this sign-in's grants cover whole, so
    /// name the type, and for the personal space its authority too.
    func listSpaces(limit: Int, cursor: String? = nil, type: String? = nil,
                    authority: String? = nil) async throws -> (uris: [String], cursor: String?) {
        let page = try await query("com.atproto.space.listSpaces", params: [
            ("limit", .int(limit)), ("cursor", cursor.map(QueryValue.string)),
            ("spaceType", type.flatMap { $0.isEmpty ? nil : .string($0) }),
            ("spaceDid", authority.flatMap { $0.isEmpty ? nil : .string($0) }),
        ], atprotoProxy: nil)
        return (try page.page("spaces", of: "listSpaces").compactMap { $0.objectValue?["space"]?.stringValue }.filter { !$0.isEmpty }, page.nextCursor)
    }

    /// `{ spaceType, skey?, policy }`; the new space's address.
    func createSpace(_ input: JSONObject) async throws -> String? {
        try await procedure("com.atproto.space.createSpace", input: input).objectValue?["space"]?.stringValue
    }

    /// Puts `policy` in place of the one it has. One of another `$type` drops
    /// what the old one kept, its members included.
    func updateSpace(space: String, policy: JSONObject) async throws {
        _ = try await procedure("com.atproto.space.updateSpace", input: ["space": .string(space), "policy": .object(policy)])
    }

    func deleteSpace(space: String) async throws {
        _ = try await procedure("com.atproto.space.deleteSpace", input: ["space": .string(space)])
    }

    /// `{ space, policy }`, for the space's authority.
    func getSpace(space: String) async throws -> JSONObject? {
        try await query("com.atproto.space.getSpace", params: [("space", .string(space))], atprotoProxy: nil).answered("getSpace")
    }
}

// MARK: com.atproto.memberspace

public extension RepoAgent {
    /// Adds members or changes what they may do, all in one write. Each one's
    /// two are replaced together.
    func putMembers(space: String, _ members: [SpaceMember]) async throws {
        _ = try await procedure("com.atproto.memberspace.putMembers", input: [
            "space": .string(space),
            "members": .array(members.map { ["did": .string($0.did), "read": .bool($0.read), "write": .bool($0.write)] }),
        ])
    }

    func removeMembers(space: String, dids: [String]) async throws {
        _ = try await procedure("com.atproto.memberspace.removeMembers", input: [
            "space": .string(space), "dids": .array(dids.map(JSONValue.string)),
        ])
    }

    /// One page of a space's members, for its authority.
    func listMembers(space: String, limit: Int = 100, cursor: String? = nil) async throws -> (members: [SpaceMember], cursor: String?) {
        let page = try await query("com.atproto.memberspace.listMembers", params: [
            ("space", .string(space)), ("limit", .int(limit)), ("cursor", cursor.map(QueryValue.string)),
        ], atprotoProxy: nil)
        return (try page.page("members", of: "listMembers").compactMap(SpaceMember.init(json:)), page.nextCursor)
    }
}
