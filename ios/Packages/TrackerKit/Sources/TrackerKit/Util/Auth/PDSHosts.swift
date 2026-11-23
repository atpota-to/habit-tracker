// config/pdsHosts.js (11 §11.2): the hosts offered on Create an account.
//
// A host's `host` is a PDS or entryway base URL. It goes to the same
// `login` a handle does, since a host's address is one of the three things
// that call takes (a handle, a DID, a host). The host's own page then makes
// the account (a handle, its terms, its checks) and sends the person back
// signed in. The app collects no handle and no password.

/// One host a new account can live on.
public struct PDSHost: Sendable, Hashable, Identifiable {
    public let id: String
    public let name: String
    /// What `login` receives.
    public let host: String
    public let domain: String
    /// Where the host's servers are, which is where the account's data
    /// lives.
    public let region: String
    public let recommended: Bool

    public init(id: String, name: String, host: String, domain: String, region: String, recommended: Bool = false) {
        self.id = id
        self.name = name
        self.host = host
        self.domain = domain
        self.region = region
        self.recommended = recommended
    }
}

public enum PDSHosts {
    /// PDS_HOSTS, in the order they are offered.
    public static let all: [PDSHost] = [
        PDSHost(id: "bluesky", name: "Bluesky", host: "https://bsky.social", domain: "bsky.social", region: "United States", recommended: true),
        PDSHost(id: "blacksky", name: "Blacksky", host: "https://blacksky.app", domain: "blacksky.app", region: "United States"),
        PDSHost(id: "eurosky", name: "Eurosky", host: "https://eurosky.social", domain: "eurosky.social", region: "Germany"),
        // The name has a hyphen; the address has none.
        PDSHost(id: "selfhosted", name: "self-hosted.social", host: "https://selfhosted.social", domain: "selfhosted.social", region: "United States"),
    ]
}
