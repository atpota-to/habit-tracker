// The fixtures at another moment (docs/ios/README.md A4.3). They are built at
// the artboards' moment, a Sunday evening in London; `-now`, or a device in
// another zone, wants the same days around another one. Every date moves by
// whole days and keeps its time on the clock, read where the app runs, which
// is what building them there would have given: `fixture.mjs` sets every
// moment as so many days back at an hour. The keys made of a date move with
// it: a TID's own microseconds, the key of a number's day, a like's (its
// subject's), a check-in's occurrence.

#if DEBUG
import Foundation

/// Not `Sendable`: it keeps the addresses it has worked out.
struct PreviewShift {
    /// Where the fixtures were built, and where they are read.
    let from: JSCalendar
    let to: JSCalendar
    /// Whole days from the one they were built on.
    let days: Int
    /// The names of the dates that are facts, not days of this account's (a
    /// film's release).
    let fixed: Set<String>
    /// Every record by the URI it was built at: whether a key was made of
    /// its record's date is in the record.
    let records: [String: JSONObject]
    private var addresses: [String: String] = [:]

    init(from: JSCalendar, to: JSCalendar, days: Int, fixed: Set<String>, records: [String: JSONObject]) {
        self.from = from
        self.to = to
        self.days = days
        self.fixed = fixed
        self.records = records
    }

    /// Nothing would move.
    var isIdentity: Bool { days == 0 && from.timeZone.identifier == to.timeZone.identifier }

    mutating func moved(_ row: PreviewRow) -> PreviewRow {
        guard !isIdentity else { return row }
        var out = row
        if let space = row.space { out.space = address(space) }
        out.rkey = key(of: row.uri, did: row.did, collection: row.collection, rkey: row.rkey)
        out.value = moved(row.value)
        if row.collection == TrackerCollection.challenge.nsid {
            // Its days are stored at their noon in UTC, wherever it is.
            for name in ["startDate", "endDate"] {
                guard let stamp = row.value[name]?.stringValue, stamp.hasSuffix("T12:00:00.000Z") else { continue }
                out.value[name] = .string("\(day(String(stamp.prefix(10))))T12:00:00.000Z")
            }
        }
        if row.collection == TrackerCollection.entry.nsid {
            keepLength(of: row.value, in: &out.value)
            // A connected tracker's day is written at its noon in UTC, wherever it is.
            if row.value["auto"] == .bool(true), let date = row.value["date"]?.stringValue,
               row.value["createdAt"]?.stringValue == "\(date)T12:00:00.000Z" {
                out.value["createdAt"] = .string("\(day(date))T12:00:00.000Z")
            }
        }
        return out
    }

    /// A session is as long as it was over a night the clocks change, and one
    /// logged as it stopped still is.
    private func keepLength(of was: JSONObject, in out: inout JSONObject) {
        func at(_ value: JSONObject, _ key: String) -> Date? { value[key]?.stringValue.flatMap { JSDate.parse($0, cal: to) } }
        guard let start = at(was, "startedAt"), let end = at(was, "endedAt"), let moved = at(out, "startedAt") else { return }
        let stopped = JSONValue.string(ISOTime.string(moved.addingTimeInterval(end.timeIntervalSince(start))))
        if was["createdAt"] == was["endedAt"] { out["createdAt"] = stopped }
        out["endedAt"] = stopped
    }

    mutating func moved(_ value: JSONObject) -> JSONObject {
        guard !isIdentity else { return value }
        var out = value
        for (name, held) in value { out[name] = moved(held, name, in: nil) }
        return out
    }

    private mutating func moved(_ value: JSONValue, _ name: String?, in list: String?) -> JSONValue {
        switch value {
        case .string(let text):
            if let name, fixed.contains(name) { return value }
            if name == "id", list == "milestones", Self.isTid(text) { return .string(tid(text)) }
            return .string(self.text(text))
        case .array(let items):
            return .array(items.map { moved($0, name, in: name) })
        case .object(let held):
            var out = held
            for (key, value) in held { out[key] = moved(value, key, in: list) }
            return .object(out)
        default:
            return value
        }
    }

    // MARK: One text

    private mutating func text(_ s: String) -> String {
        if s.hasPrefix("at://") { return address(s) }
        let bytes = s.utf8
        guard let first = bytes.first, (0x30 ... 0x39).contains(first) else { return s }
        if bytes.count == 10, Self.isDay(s) { return day(s) }
        guard bytes.count == 20 || bytes.count == 24, bytes.last == UInt8(ascii: "Z"), Self.isDay(String(s.prefix(10))),
              let at = JSDate.parse(s, cal: to) else { return s }
        return ISOTime.string(moment(at))
    }

    /// The same time on the clock, `days` later.
    func moment(_ date: Date) -> Date {
        let p = from.parts(of: date)
        return to.makeRaw(p.year, p.month0, p.day + days, p.hour, p.minute, p.second, p.millisecond)
    }

    func day(_ key: String) -> String {
        let numbers = key.split(separator: "-").compactMap { Int($0) }
        guard numbers.count == 3 else { return key }
        // At noon in a zone with no changes, so a day is a day.
        let utc = JSCalendar(timeZone: TimeZone(secondsFromGMT: 0)!)
        return utc.dayKey(utc.make(numbers[0], numbers[1] - 1, numbers[2] + days, 12))
    }

    // MARK: Keys

    /// A TID's moment moved, its microseconds and its clock kept.
    func tid(_ key: String) -> String {
        guard let (micros, clock) = Self.parts(ofTid: key) else { return key }
        let at = JSEpoch.ms(moment(JSEpoch.date(ms: Int(micros / 1000))))
        return TID.encode(micros: UInt64(max(0, at)) * 1000 + micros % 1000, clockId: clock)
    }

    /// Where a record or a space will be.
    mutating func address(_ uri: String) -> String {
        if let known = addresses[uri] { return known }
        let parts = uri.dropFirst("at://".count).split(separator: "/", omittingEmptySubsequences: false).map(String.init)
        var out = uri
        if parts.count >= 4, parts[1] == SpaceURI.marker {
            out = "at://\(parts[0])/\(parts[1])/\(parts[2])/\(Self.isTid(parts[3]) ? tid(parts[3]) : parts[3])"
            if parts.count == 7 {
                out += "/\(parts[4])/\(parts[5])/\(key(of: uri, did: parts[4], collection: parts[5], rkey: parts[6]))"
            }
        } else if parts.count == 3 {
            out = "at://\(parts[0])/\(parts[1])/\(key(of: uri, did: parts[0], collection: parts[1], rkey: parts[2]))"
        }
        addresses[uri] = out
        return out
    }

    private mutating func key(of uri: String, did: String, collection: String, rkey: String) -> String {
        if collection == TrackerCollection.checkin.nsid, let occurrence = Self.occurrence(rkey) {
            return "\(occurrence.id)-\(day(occurrence.date))-\(occurrence.n)"
        }
        guard Self.isTid(rkey) else { return rkey }
        let value = records[uri]
        if let tracker = value?["tracker"]?.stringValue, let date = value?["date"]?.stringValue,
           Self.isHashed(rkey, "\(tracker)|\(date)") {
            return deterministicEntryRkey(trackerUri: address(tracker), date: day(date))
        }
        if let subject = value?["subject"]?.stringValue, Self.isHashed(rkey, "\(did)|\(subject)") {
            return deterministicRkey("\(did)|\(address(subject))")
        }
        return tid(rkey)
    }

    /// Whether a key is the hash of `text` rather than a TID. Hashing every
    /// row's to ask is most of a launch's work, so a key that would be a
    /// moment outside this century's middle is taken for a hash as it is.
    private static func isHashed(_ rkey: String, _ text: @autoclosure () -> String) -> Bool {
        guard let (micros, _) = parts(ofTid: rkey) else { return true }
        let years = 1_577_836_800_000_000 ..< 2_208_988_800_000_000 as Range<UInt64>      // 2020 to 2040
        return !years.contains(micros) || deterministicRkey(text()) == rkey
    }

    /// `^[2-7a-z]{13}$`.
    static func isTid(_ s: String) -> Bool {
        s.utf8.count == 13 && s.utf8.allSatisfy { (0x32 ... 0x37).contains($0) || (0x61 ... 0x7A).contains($0) }
    }

    /// A key's 53 bits of microseconds and 10 of clock, whatever it is; nil
    /// when its first bit is set, which no TID's is.
    private static func parts(ofTid s: String) -> (micros: UInt64, clock: UInt16)? {
        var n: UInt64 = 0
        for (i, byte) in s.utf8.enumerated() {
            let digit = byte >= 0x61 ? UInt64(byte - 0x61 + 6) : UInt64(byte - 0x32)
            if i == 0, digit > 15 { return nil }
            n = n << 5 | digit
        }
        return (n >> 10, UInt16(n & 0x3FF))
    }

    /// `<id>-<YYYY-MM-DD>-<n>`.
    private static func occurrence(_ rkey: String) -> (id: Substring, date: String, n: Substring)? {
        guard let last = rkey.lastIndex(of: "-") else { return nil }
        let n = rkey[rkey.index(after: last)...], head = rkey[..<last]
        guard !n.isEmpty, n.utf8.allSatisfy({ (0x30 ... 0x39).contains($0) }), head.utf8.count > 11 else { return nil }
        let date = String(head.suffix(10)), id = head.dropLast(11)
        guard isDay(date), head.dropLast(10).last == "-", !id.isEmpty else { return nil }
        return (id, date, n)
    }

    /// `^\d{4}-\d\d-\d\d$`.
    static func isDay(_ s: String) -> Bool {
        let bytes = Array(s.utf8)
        return bytes.count == 10 && bytes.enumerated().allSatisfy { i, byte in
            i == 4 || i == 7 ? byte == UInt8(ascii: "-") : (0x30 ... 0x39).contains(byte)
        }
    }
}
#endif
