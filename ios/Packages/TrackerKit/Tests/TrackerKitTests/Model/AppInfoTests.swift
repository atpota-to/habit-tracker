// src/constants/app.js and src/constants/features.js (docs/ios/port/
// 01-model.md §3.16, §4.17; vectors §6.16). Node 22 printed the strings and
// their lengths at web HEAD. 00 §4.6 names no suite for Model/Features.swift;
// its two flags are checked here.

import Foundation
import Testing
@testable import TrackerKit

@Suite struct AppInfoTests {
    @Test func equalsAppJS() {
        #expect(AppInfo.name == "Ethogram")
        #expect(AppInfo.shortName == "Ethogram")
        #expect(AppInfo.tagline == "Track anything in your life, alone or with friends.")
        #expect(AppInfo.description == "Track anything in your life, alone or with friends. Your data lives in your own account.")
        #expect([AppInfo.name, AppInfo.shortName, AppInfo.tagline, AppInfo.description].map(\.utf16.count)
            == [8, 8, 51, 88])
        #expect([AppInfo.name, AppInfo.tagline, AppInfo.description].allSatisfy { $0.unicodeScalars.allSatisfy(\.isASCII) })
    }

    @Test func featureFlags() {
        #expect(FeatureFlags.showProfileBanner == false)   // features.js SHOW_PROFILE_BANNER
        #expect(FeatureFlags.healthCopying == true)        // 25 §10.2: on unless App Review needs it off
    }
}
