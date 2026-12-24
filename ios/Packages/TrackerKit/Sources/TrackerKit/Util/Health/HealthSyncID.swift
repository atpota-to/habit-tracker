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

    /// The day a sample of this app's says it is of, which is all Apple Health
    /// keeps of one that was deleted; nil for an entry's, or another app's.
    public static func day(in syncID: String) -> String? {
        guard syncID.utf8.starts(with: prefix.utf8) else { return nil }
        // A tracker URI holds no "|"; what follows the day tells apart several
        // samples of one.
        let parts = syncID.split(separator: "|", omittingEmptySubsequences: false)
        guard parts.count > 1, JSEpoch.isoDay(String(parts[1])) != nil else { return nil }
        return String(parts[1])
    }

    /// The entry a sample of this app's says it is of; nil for a day's, or
    /// another app's.
    public static func entryURI(in syncID: String) -> String? {
        guard syncID.utf8.starts(with: prefix.utf8), !syncID.utf8.contains(UInt8(ascii: "|")) else { return nil }
        return String(syncID.dropFirst(prefix.count))
    }

    /// The version of a save made at `savedAt`: whole milliseconds since 1970.
    /// Pass the moment of the save, never the record's `createdAt`, which an
    /// edit keeps, so an edited sample would never replace the old one.
    public static func version(_ savedAt: Date) -> Int {
        JSEpoch.ms(savedAt)
    }
}
