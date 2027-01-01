// Net/Public/PublicAppView.swift (owner 03; docs/ios/port/03-services.md §2.7,
// §3.7): signed-out reads of Bluesky's public AppView, `fetch(buildXrpcUrl(…))`
// as the services call it. An answer of any status comes back with its body;
// what each service does with a failure is its own rule.

import Foundation

public struct PublicAppView: Sendable {
    private let hosts: HostSettings
    private let transport: any HTTPTransport

    public init(hosts: HostSettings, transport: any HTTPTransport) {
        self.hosts = hosts
        self.transport = transport
    }

    /// Whom a search for people asks, in order.
    var peopleSearchHosts: [String] { hosts.peopleSearchHosts() }

    /// GET `<appView>/xrpc/<method>?<params>`, or the same of `base`. `json` is nil when the body
    /// isn't JSON (where the JS `res.json()` throws): with a 2xx status that
    /// is a failed read, never an empty one. Throws only without a response.
    @concurrent public func get(_ method: String, _ params: QueryItems, at base: String? = nil,
                                timeout: TimeInterval? = nil) async throws -> (status: Int, json: JSONValue?) {
        try await read(hosts.xrpcURL(method, params, at: base), timeout: timeout)
    }

    /// GET `app.bsky.actor.getProfiles` with its query already written
    /// (`actorsQuery`): `actors` repeats, which `QueryItems` never does. At
    /// most 25 accounts a call.
    @concurrent public func getProfiles(rawQuery: String) async throws -> (status: Int, json: JSONValue?) {
        try await read(hosts.xrpcURL("app.bsky.actor.getProfiles", rawQuery: rawQuery))
    }

    /// `actors.map((a) => 'actors=' + encodeURIComponent(a)).join('&')`.
    public static func actorsQuery(_ actors: [String]) -> String {
        actors.map { "actors=" + URIComponent.encode($0) }.joined(separator: "&")
    }

    private func read(_ url: URL, timeout: TimeInterval? = nil) async throws -> (status: Int, json: JSONValue?) {
        let response = try await transport.send(HTTPRequest(method: .GET, url: url, timeout: timeout))
        return (response.status, (try? response.json())?.foreign)
    }
}
