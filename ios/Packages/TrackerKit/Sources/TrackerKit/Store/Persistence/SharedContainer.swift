// The App Group's folder (docs/ios/port/21-appintents-siri.md §3.4;
// 00-conventions.md §3.16): what the app shares with its widgets and intents.
// Its small values are `UserDefaults(suiteName: SharedContainer.groupID)`,
// which only Apple's platforms have.

import Foundation

public enum SharedContainer {
    public static let groupID = "group.to.atpota.tracker"

    /// Nil where the group isn't in the app's entitlements, and on Linux.
    public static func url() -> URL? {
        #if canImport(Darwin)
        FileManager.default.containerURL(forSecurityApplicationGroupIdentifier: groupID)
        #else
        nil
        #endif
    }
}
