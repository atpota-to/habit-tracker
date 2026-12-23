// 03-services.md §3.2: the build's addresses and the Info.plist rules.

import Foundation
import Testing
@testable import TrackerKit

struct AppConfigTests {
    private func config(callback: String) throws -> AppConfig {
        AppConfig(backendURL: nil, supabaseURL: nil, supabaseAnonKey: nil, webAppURL: nil,
                  oauthCallbackURL: try #require(URL(string: callback)))
    }

    @Test func trailingSlashes() throws {
        let c = AppConfig(backendURL: URL(string: "https://api.example//"), supabaseURL: URL(string: "https://db.example/"),
                          supabaseAnonKey: "k", webAppURL: nil, oauthCallbackURL: AppConfig.defaultOAuthCallback,
                          bookhiveURL: try #require(URL(string: "https://books.example///")),
                          wikidataSparqlURL: try #require(URL(string: "https://wd.example/sparql/")))
        #expect(c.backendURL?.absoluteString == "https://api.example")
        #expect(c.bookhiveURL.absoluteString == "https://books.example")
        #expect(c.supabaseURL?.absoluteString == "https://db.example/")
        #expect(c.wikidataSparqlURL.absoluteString == "https://wd.example/sparql/")
        #expect(c.supabaseSchema == "trackerapp")
        #expect(c.appViewConfigured)
    }

    @Test func theCallback() throws {
        #expect(try config(callback: "to.atpota.tracker://oauth/callback").nativeCallback == .customScheme("to.atpota.tracker"))
        #expect(try config(callback: "https://app.example/oauth/native").nativeCallback
            == .https(host: "app.example", path: "/oauth/native"))
        #expect(try config(callback: "/oauth/callback").nativeCallback == nil)
        #expect(try config(callback: "https:/oauth").nativeCallback == nil)
    }

    /// Only the address itself, with what the backend adds to it.
    @Test func whatIsTheCallback() throws {
        func takes(_ callback: String, _ address: String) throws -> Bool {
            try config(callback: callback).isOAuthCallback(#require(URL(string: address)))
        }
        let scheme = "to.atpota.tracker://oauth/callback", web = "https://app.example/oauth/native"
        for own in [scheme, web] {
            for more in ["", "?session=x&did=did%3Aplc%3Aa", "?error=Denied", "?", "#x", "?session=x#x"] {
                #expect(try takes(own, own + more), "\(own)\(more)")
            }
            for other in ["/", "/x", "%20", ".x", "/?session=x"] { #expect(try !takes(own, own + other), "\(own)\(other)") }
        }
        for other in ["to.atpota.tracker://elsewhere/callback", "to.atpota.tracker://oauth", "to.atpota.tracker:/oauth/callback",
                      "to.atpota.tracker://oauth/./callback", web] {
            #expect(try !takes(scheme, "\(other)?session=x"), "\(other)")
        }
        for other in ["http://app.example/oauth/native", "https://app.example:444/oauth/native", "https://evil.example/oauth/native",
                      "https://me@app.example/oauth/native", scheme] {
            #expect(try !takes(web, "\(other)?session=x"), "\(other)")
        }
    }

    @Test func nothingSet() {
        for empty in ["", "  ", nil] {
            let c = AppConfig(values: { _ in empty })
            #expect(c == AppConfig(backendURL: nil, supabaseURL: nil, supabaseAnonKey: nil, webAppURL: nil,
                                   oauthCallbackURL: AppConfig.defaultOAuthCallback))
            #expect(c.bookhiveURL.absoluteString == "https://bookhive.buzz")
            #expect(c.wikidataSparqlURL.absoluteString == "https://query.wikidata.org/sparql")
            #expect(c.termsURL.absoluteString == "https://www.apple.com/legal/internet-services/itunes/dev/stdeula/")
            #expect(c.oauthCallbackURL.absoluteString == "to.atpota.tracker://oauth/callback")
            #expect(!c.appViewConfigured)
        }
    }

    @Test func everyKey() {
        let c = AppConfig(values: { key in key == .supabaseAnonKey ? "anon" : "https://\(key).example/a/" })
        #expect(c.backendURL?.absoluteString == "https://backendURL.example/a")
        #expect(c.supabaseURL?.absoluteString == "https://supabaseURL.example/a/")
        #expect(c.supabaseAnonKey == "anon")
        #expect(c.webAppURL?.absoluteString == "https://webAppURL.example/a/")
        #expect(c.termsURL.absoluteString == "https://termsURL.example/a/")
        #expect(c.privacyPolicyURL?.absoluteString == "https://privacyPolicyURL.example/a/")
        #expect(c.oauthCallbackURL.absoluteString == "https://oauthCallbackURL.example/a/")
        #expect(c.bookhiveURL.absoluteString == "https://bookhiveURL.example/a")
        #expect(c.wikidataSparqlURL.absoluteString == "https://wikidataSparqlURL.example/a/")
        #expect(AppConfig.Key.allCases.map(\.rawValue) == [
            "TrackerBackendURL", "TrackerSupabaseURL", "TrackerSupabaseAnonKey", "TrackerWebAppURL", "TrackerTermsURL",
            "TrackerPrivacyPolicyURL", "TrackerOAuthCallbackURL", "TrackerBookhiveURL", "TrackerWikidataSparqlURL",
        ])
    }

    /// An `.xcconfig` cuts `https://…` at `//`; what is left isn't an address.
    @Test(arguments: ["https:", "https://", "api.example", "not an address"])
    func whatIsNotAnAddress(_ text: String) {
        let c = AppConfig(values: { $0 == .supabaseAnonKey ? "k" : text })
        #expect(c.backendURL == nil)
        #expect(!c.appViewConfigured)
        #expect(c.bookhiveURL == AppConfig.defaultBookhive)
        #expect(c.oauthCallbackURL == AppConfig.defaultOAuthCallback)
    }
}
