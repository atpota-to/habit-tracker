// Net/BFF/XRPCAgent.swift (owner 03; docs/ios/port/03-services.md §3.5):
// `RepoAgent` over the backend's proxy (`BFFClient.agent`).

import Foundation

public struct XRPCAgent: RepoAgent {
    let client: BFFClient
    /// nil: the account the app is in. Set: every call goes out as this one,
    /// with its own token, whichever account the app is in by then (C-128).
    let did: String?

    public func query(_ nsid: String, params: QueryItems, atprotoProxy: String?) async throws -> JSONValue {
        try await client.proxyCall(.GET, nsid, params: params, atprotoProxy: atprotoProxy, as: did)
    }

    public func queryOrdered(_ nsid: String, params: QueryItems, atprotoProxy: String?) async throws -> OrderedJSON {
        try await Self.data(of: client.proxyCallData(.GET, nsid, params: params, atprotoProxy: atprotoProxy, as: did))
    }

    /// Off the caller's actor: a page of someone's records can be large.
    @concurrent private static func data(of body: Data) async throws -> OrderedJSON {
        try OrderedJSON.parse(body)["data"] ?? .null
    }

    public func procedure(_ nsid: String, input: JSONObject) async throws -> JSONValue {
        try await client.proxyCall(.POST, nsid, body: input, as: did)
    }

    public func limited(_ nsid: String, input: JSONObject) async throws -> (output: JSONValue, limit: RateLimit?) {
        try await client.proxyWrite(nsid, body: input, as: did)
    }

    public func uploadBlob(_ bytes: Data, encoding: String?) async throws -> JSONValue {
        try await client.uploadBlob(bytes, encoding: encoding, as: did)
    }
}
