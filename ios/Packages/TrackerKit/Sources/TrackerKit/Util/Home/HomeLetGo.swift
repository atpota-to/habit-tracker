// "Let it go": last night's unfinished check-ins this device chose not to
// catch up on (docs/ios/port/05-utils-trackers.md §2.11;
// `src/utils/homeLetGo.js`; vectors §5.17). Their keys, "<id>|<day>|<n>", are
// kept by `CheckinDeviceStore`. Home, the sidebar's next check-in and the
// check-in route rank over the records with those occurrences read as
// finished, so Start opens tonight's, not last night's.
//
// For ranking only (fact 14): streaks read the real records.

import Foundation

public enum HomeLetGo {
    /// `letGoKey(id, date, n)`: one occurrence's key.
    public static func letGoKey(_ id: String, _ date: String, _ n: Int) -> String { "\(id)|\(date)|\(n)" }

    /// `withLetGo(records, letGo, now)`: the records with every let-go
    /// occurrence finished at `now`. One never started gets a stand-in.
    /// The JS's `now` may be missing and reads as 1970; here it is given.
    public static func withLetGo(_ records: [OccurrenceRecord], letGo: Set<String>, now: Date, cal: JSCalendar) -> [OccurrenceRecord] {
        guard !letGo.isEmpty else { return records }
        let model = CheckinModel(cal: cal), stamp = JSONValue.string(ISOTime.string(now))
        var seen: Set<String> = []
        var out = records
        for i in out.indices {
            guard let o = model.readOccurrence(out[i]) else { continue }
            let key = letGoKey(o.checkin, o.date, o.n)
            guard letGo.contains(key) else { continue }
            seen.insert(key)
            if !o.finished { out[i].value["finishedAt"] = stamp }
        }
        // A Set has no order here; nothing reads the stand-ins' own.
        for key in letGo.subtracting(seen).sorted() {
            let parts = parts(key)
            let n = parts.count > 2 ? jsNumber(string: parts[2]) : .nan
            guard parts.count > 1, let whole = Int(exactly: n), let rkey = occurrenceRkey(checkinId: parts[0], date: parts[1], n: whole)
            else { continue }
            out.append(OccurrenceRecord(rkey: rkey, value: [
                "checkin": .string(parts[0]), "date": .string(parts[1]), "n": .int(whole),
                "answered": [], "skipped": [], "startedAt": stamp, "finishedAt": stamp,
            ]))
        }
        return out
    }

    /// `laterWithLetGo(laterFor, letGo)`: what was put off till later, with
    /// nothing on a day that check-in was let go, so its Later cards don't
    /// bring it back.
    public static func laterWithLetGo(_ laterFor: @escaping @Sendable (_ id: String, _ date: String) -> [String],
                                      letGo: Set<String>) -> @Sendable (_ id: String, _ date: String) -> [String] {
        guard !letGo.isEmpty else { return laterFor }
        let days = Set(letGo.compactMap { key -> String? in
            let parts = parts(key)
            return parts.count > 1 && !parts[0].isEmpty && !parts[1].isEmpty ? "\(parts[0])|\(parts[1])" : nil
        })
        return { id, date in days.contains("\(id)|\(date)") ? [] : laterFor(id, date) }
    }

    /// `letGoContext(…)`: both, for `CheckinFlow.resolveOccurrence`.
    public static func letGoContext(records: [OccurrenceRecord], laterFor: @escaping @Sendable (_ id: String, _ date: String) -> [String],
                                    letGo: Set<String>, now: Date, cal: JSCalendar)
        -> (records: [OccurrenceRecord], laterFor: @Sendable (_ id: String, _ date: String) -> [String]) {
        (withLetGo(records, letGo: letGo, now: now, cal: cal), laterWithLetGo(laterFor, letGo: letGo))
    }

    private static func parts(_ key: String) -> [String] {
        key.split(separator: "|", omittingEmptySubsequences: false).map(String.init)
    }
}
