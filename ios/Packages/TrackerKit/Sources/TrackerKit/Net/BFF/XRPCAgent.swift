// The repo agent over the backend's proxy (00 §3.6, 03 §3.5):
// oauth-client-backend.js#_buildAgent. Every call is one `BFFClient` call,
// through `/oauth/proxy` or `/oauth/upload-blob`.
//
// The web's agent is null while signed out. This one always exists
// (`BFFClient.agent`), and a call made with no session throws
// `XRPCError.notAuthenticated` before anything is sent.

import Foundation

public struct XRPCAgent: RepoAgent {
    let client: BFFClient

    public init(client: BFFClient) {
        self.client = client
    }

    public func query(_ nsid: String, params: QueryItems, atprotoProxy: String?) async throws -> JSONValue {
        try await client.proxyCall(.GET, nsid, params: params, atprotoProxy: atprotoProxy)
    }

    /// The same request as `query`, read with its key order kept: the
    /// answer's `data` member, `.null` where `query` answers `.null` (no
    /// `data`, or a body that is not a JSON object).
    public func queryOrdered(_ nsid: String, params: QueryItems, atprotoProxy: String?) async throws -> OrderedJSON {
        let body = try await client.proxyCallData(.GET, nsid, params: params, atprotoProxy: atprotoProxy)
        return await XRPCAgent.orderedData(of: body)
    }

    public func procedure(_ nsid: String, input: JSONObject) async throws -> JSONValue {
        try await client.proxyCall(.POST, nsid, body: input)
    }

    public func uploadBlob(_ bytes: Data, encoding: String?) async throws -> JSONValue {
        try await client.uploadBlob(bytes, encoding: encoding)
    }

    /// `data` of a proxy reply `{ success, data }`, in JS's key order. A
    /// page of sample records is parsed off the caller's actor (00 §6.1).
    @concurrent
    static func orderedData(of body: Data) async -> OrderedJSON {
        guard case .object(let members)? = try? OrderedJSON.parse(body) else { return .null }
        // No key is there twice after `parse`.
        return members.first { JSText.utf8Equal($0.key, "data") }?.value ?? .null
    }
}
