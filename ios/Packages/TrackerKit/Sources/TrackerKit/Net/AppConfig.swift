// Net/AppConfig.swift (owner 03; docs/ios/port/03-services.md §3.2; 24 §6.6,
// 14 §3.7, C-135): the build's addresses, the web's `VITE_*` variables. The
// app reads them from its Info.plist (`Tracker/App/AppConfig+InfoPlist.swift`
// over `AppConfig(values:)`); a missing backend or AppView is a value, not an
// error: the screens behind it say it isn't set up.

import Foundation

public struct AppConfig: Sendable, Hashable {
    /// `VITE_BACKEND_URL`, no trailing `/`. nil: signing in, reports and support aren't set up.
    public var backendURL: URL?
    /// `VITE_SUPABASE_URL`.
    public var supabaseURL: URL?
    /// `VITE_SUPABASE_ANON_KEY`.
    public var supabaseAnonKey: String?
    /// `VITE_APP_URL`: invite links, share links, card images.
    public var webAppURL: URL?
    /// Where a sign-in returns. Listed exactly, character for character, in
    /// the backend's `NATIVE_HTTPS_REDIRECTS` or `NATIVE_REDIRECT_URIS`.
    public var oauthCallbackURL: URL
    public var termsURL: URL
    public var privacyPolicyURL: URL?
    /// `VITE_BOOKHIVE_URL`, no trailing `/`s.
    public var bookhiveURL: URL
    /// `VITE_WIKIDATA_SPARQL_URL`, as given.
    public var wikidataSparqlURL: URL
    public var supabaseSchema: String = "trackerapp"

    /// Apple's standard licence agreement, until the app names terms of its own.
    public static let standardEULA = URL(string: "https://www.apple.com/legal/internet-services/itunes/dev/stdeula/")!
    public static let defaultBookhive = URL(string: "https://bookhive.buzz")!
    public static let defaultWikidataSparql = URL(string: "https://query.wikidata.org/sparql")!
    /// The custom-scheme return address, for development and as the fallback.
    public static let defaultOAuthCallback = URL(string: "to.atpota.tracker://oauth/callback")!

    public init(backendURL: URL?, supabaseURL: URL?, supabaseAnonKey: String?, webAppURL: URL?,
                oauthCallbackURL: URL, termsURL: URL = AppConfig.standardEULA, privacyPolicyURL: URL? = nil,
                bookhiveURL: URL = AppConfig.defaultBookhive,
                wikidataSparqlURL: URL = AppConfig.defaultWikidataSparql) {
        self.backendURL = backendURL.map(Self.withoutTrailingSlashes)
        self.supabaseURL = supabaseURL
        self.supabaseAnonKey = supabaseAnonKey
        self.webAppURL = webAppURL
        self.oauthCallbackURL = oauthCallbackURL
        self.termsURL = termsURL
        self.privacyPolicyURL = privacyPolicyURL
        self.bookhiveURL = Self.withoutTrailingSlashes(bookhiveURL)
        self.wikidataSparqlURL = wikidataSparqlURL
    }

    /// The Info.plist keys, each filled from the build's `.xcconfig`.
    public enum Key: String, Sendable, CaseIterable {
        case backendURL = "TrackerBackendURL"
        case supabaseURL = "TrackerSupabaseURL"
        case supabaseAnonKey = "TrackerSupabaseAnonKey"
        case webAppURL = "TrackerWebAppURL"
        case termsURL = "TrackerTermsURL"
        case privacyPolicyURL = "TrackerPrivacyPolicyURL"
        case oauthCallbackURL = "TrackerOAuthCallbackURL"
        case bookhiveURL = "TrackerBookhiveURL"
        case wikidataSparqlURL = "TrackerWikidataSparqlURL"
    }

    /// The configuration from the Info.plist's strings. A missing or empty
    /// one (an unset `.xcconfig` variable), or one that isn't an address,
    /// reads as nil, and as its default where there is one (the web's `||`).
    public init(values: (Key) -> String?) {
        func text(_ key: Key) -> String? {
            guard let s = values(key).map(JSText.trim), !s.isEmpty else { return nil }
            return s
        }
        func url(_ key: Key) -> URL? {
            guard let u = text(key).flatMap({ URL(string: $0) }), let scheme = u.scheme?.lowercased() else { return nil }
            // `https:` alone is what an `.xcconfig` leaves of an address whose `//` it read as a comment.
            if scheme == "https" || scheme == "http", (u.host() ?? "").isEmpty { return nil }
            return u
        }
        self.init(backendURL: url(.backendURL), supabaseURL: url(.supabaseURL), supabaseAnonKey: text(.supabaseAnonKey),
                  webAppURL: url(.webAppURL), oauthCallbackURL: url(.oauthCallbackURL) ?? Self.defaultOAuthCallback,
                  termsURL: url(.termsURL) ?? Self.standardEULA, privacyPolicyURL: url(.privacyPolicyURL),
                  bookhiveURL: url(.bookhiveURL) ?? Self.defaultBookhive,
                  wikidataSparqlURL: url(.wikidataSparqlURL) ?? Self.defaultWikidataSparql)
    }

    /// Whether there is an AppView to read (`supabase !== null`).
    public var appViewConfigured: Bool { supabaseURL != nil && !(supabaseAnonKey ?? "").isEmpty }

    /// How the web auth sheet recognises the return address (C-135): an https
    /// one by its host and path, any other by its scheme. nil only for an
    /// address with no scheme, or an https one with no host.
    public var nativeCallback: NativeCallback? {
        guard let scheme = oauthCallbackURL.scheme, !scheme.isEmpty else { return nil }
        guard scheme.lowercased() == "https" else { return .customScheme(scheme) }
        guard let host = oauthCallbackURL.host(), !host.isEmpty else { return nil }
        return .https(host: host, path: oauthCallbackURL.path())
    }

    /// Whether an address the web auth sheet came back to is the one it was
    /// sent to, letter for letter up to the query the backend adds. The system
    /// knows a scheme's address by its scheme alone, so a page in the sheet
    /// could name any host or path under it.
    public func isOAuthCallback(_ url: URL) -> Bool {
        let ends = [UInt8(ascii: "?"), UInt8(ascii: "#")]
        return url.absoluteString.utf8.prefix { !ends.contains($0) }.elementsEqual(oauthCallbackURL.absoluteString.utf8)
    }

    /// `url.replace(/\/+$/, '')`.
    private static func withoutTrailingSlashes(_ url: URL) -> URL {
        let text = url.absoluteString
        let trimmed = HostSettings.withoutTrailingSlashes(text)
        return trimmed == text ? url : URL(string: trimmed) ?? url
    }
}

public enum NativeCallback: Sendable, Hashable {
    /// One of the backend's `NATIVE_HTTPS_REDIRECTS`: the one to use.
    case https(host: String, path: String)
    /// One of its `NATIVE_REDIRECT_URIS`: the fallback (`to.atpota.tracker`).
    case customScheme(String)
}
