// What the built app carries (docs/ios/port/00-conventions.md §1.3, §1.4, §2):
// the Info.plist keys project.yml writes and the asset colours the system reads.
// These run inside the app, so `Bundle.main` is Tracker.app.

import Foundation
import Testing
import TrackerKit
import UIKit

@testable import Tracker

@Suite struct AppBundleTests {
    private func info<T>(_ key: String, as type: T.Type = T.self) -> T? {
        Bundle.main.object(forInfoDictionaryKey: key) as? T
    }

    @Test func identifiers() {
        #expect(Bundle.main.bundleIdentifier == "to.atpota.tracker")
        #expect(info("CFBundleShortVersionString", as: String.self)?.contains("$") == false)
        #expect(info("CFBundleVersion", as: String.self)?.contains("$") == false)
        #expect(info("CFBundleDisplayName", as: String.self)?.isEmpty == false)
    }

    /// Every configuration key reaches the app, empty where nothing is set,
    /// and none with an unexpanded build setting in it.
    @Test(arguments: [
        "TrackerBackendURL", "TrackerSupabaseURL", "TrackerSupabaseAnonKey", "TrackerWebAppURL", "TrackerTermsURL",
        "TrackerPrivacyPolicyURL", "TrackerOAuthCallbackURL", "TrackerBookhiveURL", "TrackerWikidataSparqlURL",
        "TrackerCommit", "TrackerBuildTimestamp",
    ])
    func configKey(_ key: String) throws {
        let value = try #require(info(key, as: String.self))
        #expect(!value.contains("$"))
    }

    /// The `$()` break in Base.xcconfig keeps a URL's `//` from being read as a
    /// comment: a URL cut there would end in `:`.
    @Test func urlsAreWhole() throws {
        #expect(info("TrackerTermsURL", as: String.self)
            == "https://www.apple.com/legal/internet-services/itunes/dev/stdeula/")
        let callback = try #require(info("TrackerOAuthCallbackURL", as: String.self))
        #expect(callback.contains("://"))
        #expect(URL(string: callback)?.scheme != nil)
    }

    @Test func fileKeys() throws {
        #expect(info("UIBackgroundModes") == ["fetch"])
        #expect(info("NSUserActivityTypes") == OnscreenActivity.allCases.map(\.rawValue))
        #expect(info("BGTaskSchedulerPermittedIdentifiers")
            == ["to.atpota.tracker.refresh", "to.atpota.tracker.health-refresh"])
        #expect(info("UILaunchScreen") == ["UIColorName": "LaunchBackground"])
        #expect(info("ITSAppUsesNonExemptEncryption") == false)
        #expect(info("NSSupportsLiveActivities") == true)
        #expect(info("NSHealthShareUsageDescription", as: String.self)?.isEmpty == false)
        #expect(info("NSHealthUpdateUsageDescription", as: String.self)?.isEmpty == false)
        // None of these is ever added (00 §1.3 edit 9).
        for key in ["CFBundleURLTypes", "CFBundleDocumentTypes", "LSSupportsOpeningDocumentsInPlace"] {
            #expect(Bundle.main.object(forInfoDictionaryKey: key) == nil, "\(key)")
        }
    }

    /// The asset colours are the web's tokens: the launch screen is the page
    /// (10 §3.6) and the accent is ink, in each appearance.
    @Test(arguments: [
        ("LaunchBackground", NeutralTokens.page), ("AccentColor", NeutralTokens.ink),
    ])
    func assetColour(_ name: String, _ token: ThemedColor) throws {
        let asset = try #require(UIColor(named: name))
        for (style, want) in [(UIUserInterfaceStyle.light, token.light), (.dark, token.dark)] {
            var (r, g, b, a) = (CGFloat.zero, CGFloat.zero, CGFloat.zero, CGFloat.zero)
            let resolved = asset.resolvedColor(with: UITraitCollection(userInterfaceStyle: style))
            #expect(resolved.getRed(&r, green: &g, blue: &b, alpha: &a))
            #expect(abs(r * 255 - want.r) < 0.01 && abs(g * 255 - want.g) < 0.01 && abs(b * 255 - want.b) < 0.01)
            // `Double(a)`: `#expect(a == want.a)` compares a CGFloat with a
            // Double unconverted, and is false for equal numbers.
            #expect(Double(a) == want.a)
        }
    }
}
