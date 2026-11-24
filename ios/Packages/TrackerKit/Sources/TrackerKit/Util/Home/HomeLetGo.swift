import Foundation

// utils/homeLetGo.js (05 §1.11, §2.11; D1b): "Let it go". Last night's
// unfinished occurrences this device chose not to catch up on, as keys
// `<checkinId>|<YYYY-MM-DD>|<n>` (kept by `CheckinDeviceStore`, in the order
// they were let go). Home (`HomeModel.homeCheckins`), the sidebar's next
// check-in and the check-in route rank occurrences over `withLetGo(records,
// keys, now)`, so a let-go catch-up stops competing everywhere at once:
// Start opens tonight's occurrence, not last night's.
//
// For ranking only (05 §0 fact 14): streaks always read the real records.
//
// The keys are told apart by code unit, as the JS `Set` tells them apart,
// and walked in their order; a key that is there twice counts once.

/// homeLetGo.js in one time zone: an occurrence's day has to be a day in
/// `model`'s zone, as checkin.js reads one.
public struct HomeLetGo: Sendable {
    /// What reads an occurrence record and its day.
    public let model: CheckinModel

    public init(model: CheckinModel) {
        self.model = model
    }

    public init(cal: JSCalendar) {
        self.init(model: CheckinModel(cal: cal))
    }

    /// `letGoKey`: the key for one occurrence, `<id>|<date>|<n>`, `n` as
    /// JS `String` writes it (`undefined` for none).
    public static func letGoKey(_ id: String, _ date: String, _ n: Int?) -> String {
        "\(id)|\(date)|\(n.map(String.init) ?? "undefined")"
    }

    /// `withLetGo`: the occurrence records with every let-go occurrence read
    /// as finished at `now` (the epoch for no moment), for ranking only.
    ///
    /// A record of a let-go occurrence that is not finished gains a
    /// `finishedAt`; one already finished is kept as it is. A let-go slot
    /// with no record (never started) gets a stand-in after the records:
    /// `{ uri: null, rkey, value: { checkin, date, n, answered: [],
    /// skipped: [], startedAt, finishedAt } }`. A key that names no
    /// occurrence (`occurrenceRkey` refuses it) has none. No let-go keys:
    /// the records as they are.
    public func withLetGo(_ records: [OccurrenceRecord], letGo: [String], now: Date?) -> [OccurrenceRecord] {
        guard !letGo.isEmpty else { return records }
        let keys = Self.ordered(letGo)
        let stamp = ISOTime.string(now.flatMap { $0.timeIntervalSince1970.isFinite ? $0 : nil } ?? Date(timeIntervalSince1970: 0))
        var out: [OccurrenceRecord] = []
        var seen = Set<[UInt8]>()
        for r in records {
            guard let o = model.readOccurrence(r) else {
                out.append(r)
                continue
            }
            let key = Self.letGoKey(o.checkin, o.date, o.n)
            guard keys.has(key) else {
                out.append(r)
                continue
            }
            seen.insert(Array(key.utf8))
            if o.finished {
                out.append(r)
            } else {
                var value = r.value
                value["finishedAt"] = .string(stamp)
                out.append(OccurrenceRecord(uri: r.uri, rkey: r.rkey, value: value))
            }
        }
        for key in keys.list where !seen.contains(Array(key.utf8)) {
            // const [id, date, nStr] = key.split('|'); const n = Number(nStr)
            let parts = Self.split(key)
            guard parts.count >= 3 else { continue }
            let (id, date) = (parts[0], parts[1])
            let n = jsStringToNumber(parts[2])
            // occurrenceRkey(id, date, n): a valid id, a day in this zone, a whole n in 1...99.
            guard n == n.rounded(.towardZero), n >= 1, n <= 99, model.isDay(date),
                  let rkey = occurrenceRkey(checkinId: id, date: date, n: Int(n))
            else { continue }
            out.append(OccurrenceRecord(uri: nil, rkey: rkey, value: [
                "checkin": .string(id), "date": .string(date), "n": .int(Int(n)), "answered": [], "skipped": [],
                "startedAt": .string(stamp), "finishedAt": .string(stamp),
            ]))
        }
        return out
    }

    /// `laterWithLetGo`: a `laterFor(id, date)` that reads nothing put off
    /// on a day with a let-go occurrence of that check-in: the occurrence
    /// let go reads as finished, and its Later cards must not bring it back
    /// as a "later" catch-up. A nil `laterFor` reads nothing on any day.
    public static func laterWithLetGo(_ laterFor: (@Sendable (String, String) -> [String])?, letGo: [String])
        -> @Sendable (String, String) -> [String] {
        let read: @Sendable (String, String) -> [String] = laterFor ?? { _, _ in [] }
        guard !letGo.isEmpty else { return read }
        var days = Set<[UInt8]>()
        for key in letGo {
            let parts = split(key)
            // if (id && date) days.add(`${id}|${date}`)
            guard parts.count >= 2, !parts[0].isEmpty, !parts[1].isEmpty else { continue }
            days.insert(Array("\(parts[0])|\(parts[1])".utf8))
        }
        let held = days
        return { id, date in held.contains(Array("\(id)|\(date)".utf8)) ? [] : read(id, date) }
    }

    /// `letGoContext`: what the check-in route ranks over
    /// (`CheckinFlow.resolveOccurrence`'s `records` and `laterFor`), with
    /// this device's let-go occurrences read as finished, as Home and the
    /// sidebar read them.
    public func letGoContext(records: [OccurrenceRecord], laterFor: (@Sendable (String, String) -> [String])?, letGo: [String],
                             now: Date?) -> (records: [OccurrenceRecord], laterFor: @Sendable (String, String) -> [String]) {
        (withLetGo(records, letGo: letGo, now: now), Self.laterWithLetGo(laterFor, letGo: letGo))
    }

    // MARK: - Pieces

    /// The keys once each, in their order, and whether a key is one of
    /// them, by code unit.
    private struct OrderedKeys {
        var list: [String] = []
        var members = Set<[UInt8]>()

        func has(_ key: String) -> Bool {
            members.contains(Array(key.utf8))
        }
    }

    private static func ordered(_ keys: [String]) -> OrderedKeys {
        var out = OrderedKeys()
        for key in keys where out.members.insert(Array(key.utf8)).inserted {
            out.list.append(key)
        }
        return out
    }

    /// JS `key.split('|')`: every piece, empty ones included, cut at each
    /// `|` scalar (a `Character` split would not see one that a combining
    /// mark follows).
    private static func split(_ key: String) -> [String] {
        key.unicodeScalars.split(separator: "|", omittingEmptySubsequences: false).map { String(String.UnicodeScalarView($0)) }
    }
}
