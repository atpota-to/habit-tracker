// This build's version, commit and time, from the app's Info.plist
// (docs/ios/port/03-services.md §3.10).

import Foundation
import TrackerKit

extension AppVersion {
    static let current = AppVersion(version: plist("CFBundleShortVersionString"), commit: plist("TrackerCommit"),
                                    buildTimestamp: plist("TrackerBuildTimestamp"))

    /// The build's number, as TestFlight and the App Store count them: "42".
    static let build = plist("CFBundleVersion")

    private static func plist(_ key: String) -> String? { Bundle.main.object(forInfoDictionaryKey: key) as? String }
}
