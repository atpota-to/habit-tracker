// The build's own version (docs/ios/port/03-services.md §3.10).

import Foundation
import Testing
@testable import TrackerKit

@Suite struct AppVersionTests {
    @Test func fromTheInfoPlist() {
        let stamped = AppVersion(version: "1.2.0", commit: "ddecb23", buildTimestamp: "1792351200")
        #expect(stamped == AppVersion(version: "1.2.0", commit: "ddecb23", buildTime: Date(timeIntervalSince1970: 1_792_351_200)))
    }

    /// What a build with nothing stamped into it reads as.
    @Test func whatIsMissing() {
        let bare = AppVersion(version: "0.0.0", commit: "dev")
        #expect(AppVersion(version: nil, commit: nil, buildTimestamp: nil) == bare)
        #expect(AppVersion(version: " ", commit: "", buildTimestamp: "0") == bare)
        #expect(AppVersion(version: nil, commit: nil, buildTimestamp: "$(BUILD_TIMESTAMP)") == bare)
        #expect(AppVersion(version: nil, commit: nil, buildTimestamp: "-5") == bare)
    }
}
