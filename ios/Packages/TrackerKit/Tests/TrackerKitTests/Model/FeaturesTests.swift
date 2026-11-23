import Foundation
import Testing
import TrackerKit

/// `FeatureFlags` (01 §3.15, 00 §4.1): the web's flags against
/// `src/constants/features.js` itself (`js-model-app.json`), and the one
/// flag only this app has.
@Suite struct FeaturesTests {
    /// Every export of `features.js` is a flag here with the same value,
    /// and it has no export `FeatureFlags` lacks.
    @Test func theFlagsAreFeaturesJS() throws {
        let web = try AppInfoTests.Fixture.load().features
        #expect(web == ["SHOW_PROFILE_BANNER": FeatureFlags.showProfileBanner])
    }

    /// 01 §3.15: the banner is hidden for now.
    @Test func theProfileBannerIsHidden() {
        let shown = FeatureFlags.showProfileBanner
        #expect(!shown)
    }

    /// 25 §10.2, 00 I-12: the app is submitted with copying on. The flag
    /// goes to false only if App Review objects.
    @Test func healthCopyingShipsOn() {
        let copying = FeatureFlags.healthCopying
        #expect(copying)
    }
}
