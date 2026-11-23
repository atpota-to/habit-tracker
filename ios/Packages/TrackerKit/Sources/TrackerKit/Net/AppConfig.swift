// Where the app's servers are (03 §3.2, as 00 §4.1 and C-15 have it): the
// web's `VITE_*` build variables. The app fills it from its Info.plist
// (`App/AppConfig+InfoPlist.swift`, 00 §1.4), where an empty value reads as
// nil.
//
// Two things differ from 03 §3.2, which 00 overrides: there is no
// `patreonURL` (iOS shows no Patreon or web link, C-91, C-93), and the
// callback's default is `to.atpota.tracker://oauth/callback` (C-15), not
// `tracker://oauth/callback`. `termsURL` and `privacyPolicyURL` (24 §6.6)
// are added with supporters (K3.8), not here.

import Foundation

public struct AppConfig: Sendable, Hashable {
    /// `VITE_BACKEND_URL`: the BFF. nil means nothing that needs it is set
    /// up: sign-in, reports and support all say so. Addresses on it are
    /// built from `backendBase`, never from this as it stands.
    public var backendURL: URL?
    /// `VITE_SUPABASE_URL`: the AppView's project.
    public var supabaseURL: URL?
    /// `VITE_SUPABASE_ANON_KEY`.
    public var supabaseAnonKey: String?
    /// `VITE_APP_URL`: the deployed web app, where invite links, share
    /// links and share cards point.
    public var webAppURL: URL?
    /// Where the backend sends a finished sign-in. It must be one of the
    /// backend's `NATIVE_REDIRECT_URIS`, spelled exactly as it is there
    /// (03 §2.5).
    public var oauthCallbackURL: URL
    /// The Postgres schema every AppView read names (`db: { schema }`).
    public var supabaseSchema: String = "trackerapp"

    /// The app's own callback address (00 C-15).
    public static let defaultOAuthCallbackURL = URL(string: "to.atpota.tracker://oauth/callback")!

    public init(backendURL: URL?, supabaseURL: URL?, supabaseAnonKey: String?, webAppURL: URL?,
                oauthCallbackURL: URL = AppConfig.defaultOAuthCallbackURL) {
        self.backendURL = backendURL
        self.supabaseURL = supabaseURL
        self.supabaseAnonKey = supabaseAnonKey
        self.webAppURL = webAppURL
        self.oauthCallbackURL = oauthCallbackURL
    }

    /// supabase.js: there is an AppView client only with both the address
    /// and the key (`url && anonKey`). Without one, the AppView is dark.
    public var appViewConfigured: Bool {
        supabaseURL != nil && !(supabaseAnonKey ?? "").isEmpty
    }

    /// The scheme the web sign-in sheet watches for. "" for a callback
    /// address that has none, which no sheet can end on.
    public var callbackScheme: String {
        oauthCallbackURL.scheme ?? ""
    }

    /// The backend's address as every JS module keeps it,
    /// `(VITE_BACKEND_URL || '').replace(/\/+$/, '')`: every "/" at the end
    /// taken off. nil where the JS has `''`: no backend, or nothing left of
    /// its address.
    public var backendBase: String? {
        guard let backendURL else { return nil }
        var bytes = Array(backendURL.absoluteString.utf8)
        while bytes.last == UInt8(ascii: "/") { bytes.removeLast() }
        return bytes.isEmpty ? nil : String(decoding: bytes, as: UTF8.self)
    }

    /// `${backendUrl}${path}`, with `?query` after it when the query is not
    /// empty: the address of one backend route. `path` starts with "/" and
    /// `query` is already encoded (`FormURLEncoding.query`). nil with no
    /// backend.
    public func backendEndpoint(_ path: String, query: String = "") -> URL? {
        guard let backendBase else { return nil }
        return URL(string: backendBase + path + (query.isEmpty ? "" : "?" + query))
    }
}
