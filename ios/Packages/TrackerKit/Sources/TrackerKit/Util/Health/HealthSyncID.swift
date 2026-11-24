import Foundation

// The identity of a sample this app saves to Apple Health (20 §6.1, the
// metadata contract). Every such sample carries a sync identifier and a sync
// version: HealthKit replaces the sample of the same identifier when the new
// version is greater, which is what makes a save an upsert, and a deleted
// sample still carries both, so a deletion in Apple Health leads back to the
// record.
//
// The pure half only. The metadata keys and the dictionary HealthKit takes
// are the app target's (`Platform/Health/HealthMetadata.swift`, 00 §2).

public enum HealthSyncID {
    /// What every sync identifier of this app starts with: the lexicon
    /// namespace and a colon.
    public static let prefix = "\(trackerNS):"

    /// The identifier of the sample one entry is saved as: a time session,
    /// a form's row, a mood. The entry's AT-URI after the prefix.
    public static func entry(_ entryURI: String) -> String {
        prefix + entryURI
    }

    /// The identifier of a number tracker's one sample for a day: the
    /// tracker's AT-URI, a bar and the local day (`YYYY-MM-DD`).
    public static func day(trackerURI: String, day: String) -> String {
        prefix + trackerURI + "|" + day
    }

    /// The sync version of a save: the whole milliseconds since 1970 of the
    /// moment this device saves the sample, cut down, never rounded up.
    ///
    /// Pass the save time (the store clock's now), not the record's
    /// `createdAt`: an edit keeps `createdAt` and an entry has no
    /// `updatedAt`, so a version made from the record would never grow and
    /// HealthKit would ignore every edit (20 §6.1).
    ///
    /// A time no `Int` holds reads as the nearest end of `Int`, and one
    /// that is not a number as 0, where 20's one-line sketch would stop the
    /// app.
    public static func version(_ savedAt: Date) -> Int {
        let ms = (savedAt.timeIntervalSince1970 * 1000).rounded(.down)
        if let whole = Int(exactly: ms) { return whole }
        if ms.isNaN { return 0 }
        return ms < 0 ? Int.min : Int.max
    }
}
