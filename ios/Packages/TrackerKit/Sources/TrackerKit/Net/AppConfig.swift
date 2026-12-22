// The build's addresses, the web's `VITE_*` variables
// (docs/ios/port/03-services.md §3.2; C-135): what the legal pages (11 §2.2)
// and every service read. Reading them from the Info.plist is the app's and
// 03's.

import Foundation

public struct AppConfig: Sendable, Hashable {
    /// `VITE_BACKEND_URL`. nil: signing in, reports and support aren't set up.
    public var backendURL: URL?
    /// `VITE_SUPABASE_URL`.
    public var supabaseURL: URL?
    /// `VITE_SUPABASE_ANON_KEY`.
    public var supabaseAnonKey: String?
    /// `VITE_APP_URL`: invite links, share links, card images.
    public var webAppURL: URL?
    /// Where a sign-in returns, exactly as the backend lists it.
    public var oauthCallbackURL: URL
    public var termsURL: URL
    public var privacyPolicyURL: URL?
    /// `VITE_BOOKHIVE_URL`.
    public var bookhiveURL: URL
    /// `VITE_WIKIDATA_SPARQL_URL`.
    public var wikidataSparqlURL: URL
    public var supabaseSchema: String = "trackerapp"

    /// Apple's standard licence agreement, until the app names terms of its own.
    public static let standardEULA = URL(string: "https://www.apple.com/legal/internet-services/itunes/dev/stdeula/")!
    public static let defaultBookhive = URL(string: "https://bookhive.buzz")!
    public static let defaultWikidataSparql = URL(string: "https://query.wikidata.org/sparql")!

    public init(backendURL: URL?, supabaseURL: URL?, supabaseAnonKey: String?, webAppURL: URL?,
                oauthCallbackURL: URL, termsURL: URL = AppConfig.standardEULA, privacyPolicyURL: URL? = nil,
                bookhiveURL: URL = AppConfig.defaultBookhive,
                wikidataSparqlURL: URL = AppConfig.defaultWikidataSparql) {
        self.backendURL = backendURL
        self.supabaseURL = supabaseURL
        self.supabaseAnonKey = supabaseAnonKey
        self.webAppURL = webAppURL
        self.oauthCallbackURL = oauthCallbackURL
        self.termsURL = termsURL
        self.privacyPolicyURL = privacyPolicyURL
        self.bookhiveURL = bookhiveURL
        self.wikidataSparqlURL = wikidataSparqlURL
    }

    /// Whether there is an AppView to read (`supabase !== null`).
    public var appViewConfigured: Bool { supabaseURL != nil && !(supabaseAnonKey ?? "").isEmpty }
}
