// The hosts Create an account offers
// (docs/ios/port/11-screens-home-checkin.md §11.2; `src/config/pdsHosts.js`).

import Foundation

/// A host an account can be made on. Its address goes to the same sign-in a
/// handle does: the host's own page makes the account, then returns signed in.
public struct PDSHost: Sendable, Hashable, Identifiable {
    public let id: String
    public let name: String
    /// Its address, which the sign-in takes.
    public let host: String
    public let domain: String
    /// Where its servers are, and so the account's data.
    public let region: String
    public let recommended: Bool
    /// Its page to delete an account, `{did}` standing for the account's DID:
    /// "/account/u/{did}/manage". nil opens `/account`, which shows whichever
    /// account the browser is signed in to there.
    public let accountPath: String?

    public init(
        id: String, name: String, host: String, domain: String, region: String, recommended: Bool = false, accountPath: String? = nil
    ) {
        self.id = id
        self.name = name
        self.host = host
        self.domain = domain
        self.region = region
        self.recommended = recommended
        self.accountPath = accountPath
    }

    /// The row's spoken name. `value` is what the row shows beside it:
    /// `Recommended`, or `Redirecting` on the one pressed.
    public func label(value: String?) -> String {
        let base = "Create an account on \(name), \(region)"
        guard let value, !value.isEmpty else { return base }
        return "\(base), \(value.lowercased())"
    }
}

public enum PDSHosts {
    /// `PDS_HOSTS`, in order.
    public static let all: [PDSHost] = [
        PDSHost(id: "bluesky", name: "Bluesky", host: "https://bsky.social", domain: "bsky.social", region: "United States",
                recommended: true),
        PDSHost(id: "blacksky", name: "Blacksky", host: "https://blacksky.app", domain: "blacksky.app", region: "United States"),
        PDSHost(id: "eurosky", name: "Eurosky", host: "https://eurosky.social", domain: "eurosky.social", region: "Germany"),
        PDSHost(id: "selfhosted", name: "self-hosted.social", host: "https://selfhosted.social", domain: "selfhosted.social",
                region: "United States"),
    ]

    /// The page on an account's own server where the account itself can be
    /// deleted (docs/design/account-deletion.md §12), for Safari: the person
    /// types their password there. nil for anything but a bare host name.
    public static func accountPage(server: String, did: String, among hosts: [PDSHost] = all) -> URL? {
        guard !server.isEmpty, WebAddress.hostname("https://\(server)") == server else { return nil }
        let path = hosts.first { WebAddress.hostname($0.host) == server }?.accountPath ?? "/account"
        return URL(string: "https://\(server)" + path.replacing("{did}", with: URIComponent.encode(did)))
    }
}
