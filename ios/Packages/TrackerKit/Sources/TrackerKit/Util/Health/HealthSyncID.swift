// The sync identifiers this app gives the samples it saves to Apple Health
// (docs/ios/port/20-healthkit.md §6.1). Apple Health replaces a sample when one
// is saved with the same identifier and a greater version, so an edit never
// makes a second sample.

import Foundation

public enum HealthSyncID {
    public static let prefix = "to.atpota.tracker:"

    /// A sample of one entry: a time session, a form row, a mood.
    public static func entry(_ entryURI: String) -> String {
        prefix + entryURI
    }

    /// A number tracker's one contribution for a local day (`YYYY-MM-DD`).
    public static func day(trackerURI: String, day: String) -> String {
        prefix + trackerURI + "|" + day
    }

    /// The version of a save made at `savedAt`: whole milliseconds since 1970.
    /// Pass the moment of the save, never the record's `createdAt`, which an
    /// edit keeps, so an edited sample would never replace the old one.
    public static func version(_ savedAt: Date) -> Int {
        JSEpoch.ms(savedAt)
    }
}
