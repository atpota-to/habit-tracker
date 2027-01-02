// Where the two long lists of an account's own repo are cut into ranges, to be
// read side by side (docs/ios/port/03-services.md §2.8.1;
// `src/services/trackerService.js#entryCuts`, `#occurrenceCuts`). A cut is
// only where a range starts: whatever the keys are, every record is read once
// (`OwnRepoReader.listInRanges`), and a cut in the wrong place only leaves one
// range longer than the others.

import Foundation

enum OwnReadCuts {
    /// A number's day is keyed by a hash, spread evenly over a to z and 2 to
    /// 7. Everything else is a TID, which sorts by its time and starts with a
    /// 3: those go by their age.
    static func entries(now: Date) -> [String] {
        ["v", "r", "n", "j", "f", "b", "5"] + [60, 180, 365, 730].compactMap { tidFrom(micros: daysAgo($0, now) * 1000) }
    }

    /// `<check-in>-<day>-<n>`: each check-in of the setup, by age. One that was
    /// removed since is read with the one above it.
    static func occurrences(setup: JSONObject?, now: Date) -> [String] {
        let ids = (setup?["checkins"]?.arrayValue ?? []).compactMap { $0.objectValue?["id"]?.stringValue }.filter { !$0.isEmpty }
        return ids.prefix(4).flatMap { id in
            [-1, 180, 365, 730].map { "\(id)-\(ISOTime.string(JSEpoch.date(ms: daysAgo($0, now))).prefix(10))" }
        }
    }

    private static func daysAgo(_ days: Int, _ now: Date) -> Int { JSEpoch.ms(now) - days * 86_400_000 }
}
