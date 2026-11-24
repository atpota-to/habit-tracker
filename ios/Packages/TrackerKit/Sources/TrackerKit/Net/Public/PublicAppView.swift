// Reads of the public Bluesky AppView, with no sign-in (03 §2.7, §3.7):
// the `fetch(buildXrpcUrl(...))` that bskyService.js, friendsService.js and
// didResolver.js make, and getProfiles' own address with its repeated
// `actors=`. The services read the answer the way the JS does: the status
// first, the body only when it is 2xx.
//
// `PublicFetch` below is the one GET every public read here and in
// `IdentityResolver` goes through.

import Foundation
#if canImport(FoundationNetworking)
import FoundationNetworking
#endif

public struct PublicAppView: Sendable {
    /// The hosts it reads (`HostSettings.appViewURL()`, at every call).
    public let hosts: HostSettings
    private let transport: any HTTPTransport

    public init(hosts: HostSettings, transport: any HTTPTransport) {
        self.hosts = hosts
        self.transport = transport
    }

    /// `fetch(buildXrpcUrl(method, params))`: a GET with no headers.
    ///
    /// `json` is the body read as JSON when the status is 2xx (`res.ok`),
    /// and nil for any other status, whose body no caller reads. A 2xx body
    /// that is JSON's `null` is `.null`.
    ///
    /// - Throws: what the transport threw when there was no answer, and
    ///   `URLError(.badURL)` when the AppView's address makes no URL: both
    ///   the JS `fetch`'s TypeError. `JSONSyntaxError` when a 2xx body is
    ///   not JSON: `res.json()`'s SyntaxError.
    public func get(_ method: String, _ params: QueryItems = []) async throws -> (status: Int, json: JSONValue?) {
        try await PublicFetch.read(hosts.xrpcURL(method, params), on: transport)
    }

    /// bskyService.js#getProfiles' request for one chunk of at most 25:
    /// `<AppView>/xrpc/app.bsky.actor.getProfiles?<rawQuery>`, where
    /// `rawQuery` is `profilesQuery(actors:)`'s. Answers and throws as
    /// `get(_:_:)`.
    public func getProfiles(rawQuery: String) async throws -> (status: Int, json: JSONValue?) {
        let text = hosts.appViewURL() + "/xrpc/app.bsky.actor.getProfiles?" + rawQuery
        return try await PublicFetch.read(HostSettings.address(text), on: transport)
    }

    /// `chunk.map((d) => `actors=${encodeURIComponent(d)}`).join('&')`: the
    /// parameter repeated once per actor, in order, each value
    /// `encodeURIComponent`'d (not form-encoded: a space is `%20`). The
    /// chunking and the de-duplication are the caller's (`BskyService`).
    public static func profilesQuery(actors: [String]) -> String {
        actors.map { "actors=" + URIComponent.encode($0) }.joined(separator: "&")
    }
}

/// `fetch(url)` with no options, and `res.json()`, as every public read
/// here makes them.
enum PublicFetch {
    /// A GET with no headers and no body.
    ///
    /// - Throws: `URLError(.badURL)` for a nil address (the text was no
    ///   URL, `HostSettings.address`), and the transport's own error when
    ///   there was no answer.
    static func send(_ url: URL?, on transport: any HTTPTransport) async throws -> HTTPResponse {
        guard let url else { throw URLError(.badURL) }
        return try await transport.send(HTTPRequest(method: .GET, url: url))
    }

    /// The status, and the body read as JSON when the status is 2xx.
    static func read(_ url: URL?, on transport: any HTTPTransport) async throws -> (status: Int, json: JSONValue?) {
        let response = try await send(url, on: transport)
        guard response.ok else { return (response.status, nil) }
        return (response.status, try await json(response.body))
    }

    /// `res.json()`: the body as JSON, a byte order mark at its start
    /// skipped. Parsed off the caller's actor, as a page of records can be
    /// large (00 §6.1).
    ///
    /// - Throws: `JSONSyntaxError` when the body is not JSON (an empty one
    ///   included), where the JS throws a SyntaxError, and when it nests
    ///   deeper than `TrackerJSON.maxDepth` (00 §3.1), which `JSON.parse`
    ///   reads (03 §2.7).
    @concurrent
    static func json(_ body: Data) async throws -> JSONValue {
        try TrackerJSON.decode(body)
    }

    /// `json(body)` as an object, `[:]` for JSON that is not one: a reader
    /// that answers a JSON object, where the JS hands on whatever was there
    /// and its callers read keys off it (a key of a list, a string or
    /// `null` reads as none).
    static func object(_ body: Data) async throws -> JSONObject {
        try await json(body).objectValue ?? [:]
    }
}
