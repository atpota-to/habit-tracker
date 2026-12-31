// What every sample this app saves says of itself (docs/ios/port/
// 20-healthkit.md §6.1). The identifier and its version are what let a later
// save replace this one; the tracker is how its own samples are told when they
// are read back, and all of them found to be taken out.

import Foundation
import HealthKit
import TrackerKit

nonisolated struct HealthMetadata: Sendable, Hashable {
    static let trackerKey = "app.ethogram.health.tracker"
    static let entryKey = "app.ethogram.health.entry"

    /// `HealthSyncID`'s.
    var syncID: String
    /// Apple Health replaces a sample only by one with a greater version.
    var version: Int
    var trackerURI: String
    /// The entry it is of; nil for a figure that is in no entry.
    var entryURI: String?
    /// An identifier: where the person was.
    var timeZone: String

    var dictionary: [String: Any] {
        var metadata: [String: Any] = [
            HKMetadataKeySyncIdentifier: syncID,
            HKMetadataKeySyncVersion: version,
            HKMetadataKeyWasUserEntered: true,
            HKMetadataKeyTimeZone: timeZone,
            Self.trackerKey: trackerURI,
        ]
        metadata[Self.entryKey] = entryURI
        return metadata
    }
}

nonisolated extension HKObject {
    /// The tracker this app saved it for; nil for another app's.
    var trackerURI: String? { metadata?[HealthMetadata.trackerKey] as? String }
    /// The entry it is of, when it says one.
    var entryURI: String? { metadata?[HealthMetadata.entryKey] as? String }
    var syncID: String? { metadata?[HKMetadataKeySyncIdentifier] as? String }
}
