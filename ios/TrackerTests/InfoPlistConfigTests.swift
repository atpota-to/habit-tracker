import Foundation
import Testing

// These tests run inside the app (it is their host), so `Bundle.main` is the
// app's bundle and its Info.plist carries the values of Config/*.xcconfig
// (00 §1.3 edit 4, §1.4).
@Suite struct InfoPlistConfigTests {
    /// The xcconfig writes the callback as `to.atpota.tracker:/$()/oauth/callback`
    /// because two slashes start a comment there; the built Info.plist must
    /// hold the real URL (00 §2).
    @Test func oauthCallbackComesThroughTheXcconfig() {
        let value = Bundle.main.object(forInfoDictionaryKey: "TrackerOAuthCallbackURL") as? String
        #expect(value == "to.atpota.tracker://oauth/callback")
    }
}
