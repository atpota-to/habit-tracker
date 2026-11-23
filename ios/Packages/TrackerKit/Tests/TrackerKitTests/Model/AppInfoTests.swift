import Foundation
import Testing
import TrackerKit

/// `AppInfo` (01 §3.16, §4.17) against `src/constants/app.js` itself
/// (`js-model-app.json`), and 01 §6.16's vectors. A change to the web's
/// name, or a new constant there, fails here until `AppInfo` follows.
@Suite struct AppInfoTests {
    /// `js-model-app.json`: every export of `app.js` and of `features.js`,
    /// by its JS name. `FeaturesTests` reads the second.
    struct Fixture: Decodable {
        var app: [String: String]
        var features: [String: Bool]

        static func load() throws -> Fixture {
            try JSCoreFixture.load("js-model-app")
        }
    }

    /// Every export of `app.js` is a constant of `AppInfo` with the same
    /// bytes, and `app.js` has no export `AppInfo` lacks.
    @Test func appInfoIsAppJS() throws {
        let web = try Fixture.load().app
        let ours = [
            "APP_NAME": AppInfo.name,
            "APP_SHORT_NAME": AppInfo.shortName,
            "APP_TAGLINE": AppInfo.tagline,
            "APP_DESCRIPTION": AppInfo.description,
        ]
        #expect(Set(web.keys) == Set(ours.keys))
        for (name, value) in ours {
            let theirs = try #require(web[name], "app.js has no \(name)")
            #expect(JSText.utf8Equal(value, theirs), "\(name): \"\(value)\", app.js has \"\(theirs)\"")
        }
    }

    /// 01 §6.16: the four values and their lengths in UTF-16 units.
    @Test func theSpecsVectors() {
        #expect(AppInfo.name == "[App name]")
        #expect(AppInfo.name.utf16.count == 10)
        #expect(AppInfo.shortName == "[App name]")
        #expect(AppInfo.shortName == AppInfo.name)
        #expect(AppInfo.shortName.utf16.count == 10)
        #expect(AppInfo.tagline == "Check in once or twice a day. Track anything.")
        #expect(AppInfo.tagline.utf16.count == 45)
        #expect(AppInfo.description == "Check in once or twice a day. Track anything. Your data lives in your own account.")
        #expect(AppInfo.description.utf16.count == 82)
        #expect(AppInfo.description == AppInfo.tagline + " Your data lives in your own account.")
    }

    /// 01 §6.16: all four are ASCII, with no curly quote and no dash.
    @Test func theWordsAreASCII() {
        for words in [AppInfo.name, AppInfo.shortName, AppInfo.tagline, AppInfo.description] {
            #expect(words.unicodeScalars.allSatisfy { $0.value <= 0x7F }, "\(words)")
            #expect(!words.isEmpty)
        }
    }
}
