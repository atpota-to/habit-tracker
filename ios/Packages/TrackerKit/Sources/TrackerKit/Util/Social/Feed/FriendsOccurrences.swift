// Someone else's check-in occurrences, for their Friends cards
// (docs/ios/port/06-utils-social.md §2.4, §3.5;
// `src/utils/friendsOccurrences.js`). The AppView doesn't index them (D-2), so
// a card's check-in comes from its author's own PDS: their check-ins singleton
// for the names, and their occurrence records (rkey
// `<checkinId>-<YYYY-MM-DD>-<n>`). This plans those reads and reads their
// answers; `FriendsFeed.occurrenceIndex` does the matching.
//
// A PDS lists a collection by rkey, highest first, and its cursor is an rkey:
// a page from `<id>-<day after the newest card>` down holds that check-in's
// latest occurrences.

import Foundation

public enum FriendsOccurrences {
    /// The local day of an epoch-millisecond time.
    public static func localDay(_ ms: Double, cal: JSCalendar) -> String {
        cal.dayKey(JSEpoch.date(ms: Int(ms)))
    }

    /// The day after a `YYYY-MM-DD`, by the calendar alone; "" for anything
    /// else.
    public static func dayAfter(_ day: String?) -> String {
        guard let day = day.flatMap(JSEpoch.isoDay) else { return "" }
        // `Date.UTC` takes a year of two digits for one of the 1900s.
        let year = (0 ... 99).contains(day.year) ? 1900 + day.year : day.year
        let next = JSEpoch.civil(fromDays: JSEpoch.floorDiv(
            JSEpoch.localMs(year, day.month - 1, day.day + 1, 0, 0, 0, 0), JSEpoch.msPerDay))
        return "\(next.year)-\(JSEpoch.pad2(next.month))-\(JSEpoch.pad2(next.day))"
    }

    /// The listing cursor that starts a check-in's occurrences at `latest` and
    /// runs back; "" without both.
    public static func occurrenceCursor(id: String?, latest: String?) -> String {
        let after = dayAfter(latest)
        guard let id, !id.isEmpty, !after.isEmpty else { return "" }
        return "\(id)-\(after)"
    }

    /// Is `rkey` one of check-in `id`'s occurrences, not another whose id starts
    /// the same ("mood-sample")?
    public static func isOccurrenceOf(_ rkey: String?, id: String?) -> Bool {
        guard let id, !id.isEmpty, let read = CheckinModel.parseOccurrenceRkey(rkey) else { return false }
        return JSText.utf8Equal(read.id, id)
    }

    /// The check-ins a singleton names: valid ids only, each once, at most
    /// `max`.
    public static func checkinIds(_ config: CheckinsValue?, max: Int = 8) -> [String] {
        var ids: [String] = []
        for checkin in config?.checkins ?? [] {
            let id = JSText.trim(checkin.id ?? "")
            if isValidCheckinId(id), !ids.contains(id) { ids.append(id) }
            if ids.count >= max { break }
        }
        return ids
    }

    /// Whose occurrences need reading, and up to which day: the newest local
    /// day among each author's items, in the order they first appear. Left
    /// out: the viewer, whose own come from the store, and an item with no
    /// author or no time. `timeOf` gives an item's time where its `createdAt`
    /// isn't the one to read.
    public static func authorsToRead(_ items: [FeedItem], viewerDid: String?,
                                     timeOf: ((FeedItem) -> Double?)? = nil,
                                     cal: JSCalendar) -> [(did: String, day: String)] {
        var out: [(did: String, day: String)] = []
        var place: [String: Int] = [:]
        for item in items {
            guard let did = item.actorDid, !did.isEmpty, did != viewerDid else { continue }
            let day: String
            if let date = item.date, JSEpoch.isoDay(date) != nil {
                day = date
            } else if let at = timeOf.map({ $0(item) }) ?? JSDate.parseMs(item.createdAt, cal: cal), at.isFinite {
                day = localDay(at, cal: cal)
            } else {
                continue
            }
            if let i = place[did] {
                if Analytics.precedes(out[i].day, day) { out[i].day = day }
            } else {
                place[did] = out.count
                out.append((did, day))
            }
        }
        return out
    }

    /// A listing page's records that belong to check-in `id`: the page can run
    /// on into the next id down.
    public static func pageFor(id: String, records: [OccurrenceRecord]) -> [OccurrenceRecord] {
        records.filter { record in
            let rkey = (record.uri ?? "").split(separator: "/", omittingEmptySubsequences: false).last.map(String.init)
            return isOccurrenceOf(rkey, id: id)
        }
    }
}
