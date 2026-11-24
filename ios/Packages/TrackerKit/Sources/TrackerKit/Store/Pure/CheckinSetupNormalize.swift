import Foundation

// trackerStore.js's check-in setup normalisation (02 §1.14, §2.18): what every
// write of the `to.atpota.tracker.checkins` singleton passes each check-in
// through, so the record keeps the lexicon's shape and nothing of this
// device's (D-1).
//
// The store's setup actions (unit 3m) call these over the raw JSON they
// hold: a check-in and its schedule keep the fields a newer client wrote,
// so they are `JSONObject`s here and not `CheckinDef`s.
//
// Where a JS function of the same list is not here:
// - `dropUndefined({ ...cur, ...fields })` is `RecordPatch.applied(to:)`: a
//   `JSONObject` holds no `undefined`, and a patch's `.remove` is the JS
//   `undefined` key that the merge drops;
// - `refuseSpaceTrackers(list)` toasts, so the store keeps it; its test is
//   `namesSpaceTracker(_:)`, and its words `StoreRefusal.checkinSpaceTracker`;
// - `putCheckins`, `updateCheckin`, `pauseCheckins` and `resumeCheckins` read
//   and write the store's state, so they are the store's (unit 3m).
//
// `clampText` here is the store's own: trim, then cut to code points (JS
// `Array.from`), so a name never has more graphemes than the lexicon's
// limit. It is not `JSText.clampText`, which cuts between graphemes.
//
// A timestamp is read as `JSDate.parse` reads it (`timeOf`), which is
// narrower than V8's `Date.parse` (01 §3.6): a pause whose start or end only
// V8 reads is dropped here and kept there. Every writer of pauses writes
// `toISOString()`, which both read.

/// The check-in setup's normalisers, each the trackerStore.js function of
/// the same name.
public enum CheckinSetupNormalize {
    /// `KNOWN_SCHEDULE_KINDS`: the schedule kinds this app reads. Another
    /// kind, from a newer client, passes through as it came.
    public static let knownScheduleKinds = ["anytime", "times", "random", "count"]

    /// The most weekdays and counts a schedule holds (`Math.min(24, c)`).
    static let maxScheduleCount = 24

    // MARK: Text

    /// trackerStore.js#clampText: `String(value ?? '')`, trimmed (JS `trim`),
    /// then its first `max` code points. A negative `max` counts back from
    /// the end, as `slice` does.
    public static func clampText(_ value: JSONValue?, _ max: Int) -> String {
        let text: String
        switch value {
        case nil, .null?: text = ""
        default: text = jsString(value)
        }
        return JSText.scalarPrefix(JSText.trim(text), max)
    }

    /// `clampText` of a string, nil being `undefined`.
    public static func clampText(_ s: String?, _ max: Int) -> String {
        clampText(s.map(JSONValue.string), max)
    }

    // MARK: Pauses

    /// trackerStore.js#timeOf: the milliseconds of a string the way
    /// `Date.parse` reads it, nil for NaN and for anything but a string.
    static func timeOf(_ value: JSONValue?, cal: JSCalendar) -> Double? {
        guard case .string(let text)? = value, let date = JSDate.parse(text, cal: cal) else { return nil }
        return JSTime.ms(date)
    }

    /// trackerStore.js#cleanPauses: the lexicon's `#pause` stretches,
    /// `{ start }` or `{ start, end }`, oldest first, the newest 64.
    ///
    /// A stretch whose `start` does not parse is dropped, and so is one
    /// whose `end` is there (not null) but does not parse or is not after
    /// its start. Each kept one is a fresh object of those keys only, so a
    /// caller may set its `end`. Stretches that start at one moment keep
    /// their order. Anything but a list is none.
    public static func cleanPauses(_ list: JSONValue?, cal: JSCalendar) -> [JSONObject] {
        var kept: [(start: Double, pause: JSONObject)] = []
        for item in list?.arrayValue ?? [] {
            // p?.start: only an object has one.
            guard let pause = item.objectValue, let start = pause["start"], let at = timeOf(start, cal: cal) else { continue }
            switch pause["end"] {
            case nil, .null?:
                kept.append((at, ["start": start]))
            case let end?:
                if let until = timeOf(end, cal: cal), until > at { kept.append((at, ["start": start, "end": end])) }
            }
        }
        // Array#sort is stable: a tie keeps the order the list had.
        let sorted = kept.enumerated().sorted { a, b in
            a.element.start != b.element.start ? a.element.start < b.element.start : a.offset < b.offset
        }
        return sorted.suffix(StoreConstants.maxPauses).map(\.element.pause)
    }

    /// trackerStore.js#endPausesAt: every stretch still running at `at` (no
    /// end, or one after it) ends there, as `at.toISOString()`; then
    /// `cleanPauses`, which drops a stretch that would now end before it
    /// starts (one that started after `at`).
    public static func endPausesAt(_ pauses: [JSONObject], at: Date, cal: JSCalendar) -> [JSONObject] {
        let stamp = ISOTime.string(at)
        let t = timeOf(.string(stamp), cal: cal)
        var ended = pauses
        for index in ended.indices {
            let end = ended[index]["end"]
            let running: Bool
            switch end {
            case nil, .null?: running = true
            // timeOf(p.end) > t: false when either is NaN.
            default: running = timeOf(end, cal: cal).flatMap { until in t.map { until > $0 } } ?? false
            }
            if running { ended[index]["end"] = .string(stamp) }
        }
        return cleanPauses(.array(ended.map(JSONValue.object)), cal: cal)
    }

    // MARK: Trackers

    /// trackerStore.js#cleanCheckinTrackers: the strings that start with
    /// `at://` and name no space, each once (by code unit), in order, at
    /// most 64. A check-in is a public record: a tracker in a space is
    /// never listed in one.
    public static func cleanCheckinTrackers(_ list: JSONValue?) -> [String] {
        var out: [String] = []
        for item in list?.arrayValue ?? [] {
            guard case .string(let uri) = item, uri.utf8.starts(with: "at://".utf8), SpaceURI.spaceOf(uri) == nil,
                  !out.contains(where: { JSText.utf8Equal($0, uri) })
            else { continue }
            out.append(uri)
            if out.count >= StoreConstants.maxCheckinTrackers { break }
        }
        return out
    }

    /// The test of trackerStore.js#refuseSpaceTrackers: whether a list holds
    /// a string naming a space. The store then toasts
    /// `StoreRefusal.checkinSpaceTracker`, and `cleanCheckinTrackers` drops
    /// the tracker.
    public static func namesSpaceTracker(_ list: JSONValue?) -> Bool {
        (list?.arrayValue ?? []).contains { item in
            if case .string(let uri) = item { SpaceURI.spaceOf(uri) != nil } else { false }
        }
    }

    // MARK: Schedules and check-ins

    /// trackerStore.js#normalizeSchedule: a schedule in the lexicon's shape
    /// (D-11), without this device's fields.
    ///
    /// - The device's keys (`CheckinModel.deviceOnlyKeys`) go, whatever the
    ///   kind. Anything but an object is `{}`.
    /// - `kind` is the string there, or `anytime` for none and for `""`.
    /// - A kind this app does not know passes through as it came, so
    ///   renaming a check-in never rewrites a newer client's schedule.
    /// - A known kind keeps its other fields and only the ones of its own
    ///   from `count`, `period` and `days`: `anytime` none; every other kind
    ///   `count`, `Math.trunc(Number(count))` held to 1...24, and 1 when
    ///   that is not finite; `count` a `period` of `week` or else `day`;
    ///   `times` and `random` the `days` that cut to 1...7, each once,
    ///   sorted, and none when that leaves none.
    public static func normalizeSchedule(_ schedule: JSONValue?) -> JSONObject {
        let source = CheckinModel.withoutDeviceFields(schedule)
        let kind: String
        if case .string(let named)? = source["kind"], !named.isEmpty { kind = named } else { kind = "anytime" }
        guard knownScheduleKinds.contains(where: { JSText.utf8Equal($0, kind) }) else {
            var out = source
            out["kind"] = .string(kind)
            return out
        }
        var out = source
        for key in ["count", "period", "days"] { out.removeValue(forKey: key) }
        out["kind"] = .string(kind)
        if kind == "anytime" { return out }
        let count = jsNumber(source["count"]).rounded(.towardZero)
        out["count"] = .int(count.isFinite ? Int(max(1, min(Double(maxScheduleCount), count))) : 1)
        if kind == "count" {
            let weekly = source["period"]?.stringValue.map { JSText.utf8Equal($0, "week") } ?? false
            out["period"] = .string(weekly ? "week" : "day")
        }
        if kind == "times" || kind == "random" {
            var weekdays = Set<Int>()
            for day in source["days"]?.arrayValue ?? [] {
                let weekday = jsNumber(day).rounded(.towardZero)
                if weekday >= 1, weekday <= 7 { weekdays.insert(Int(weekday)) }
            }
            if !weekdays.isEmpty { out["days"] = .array(weekdays.sorted().map { .int($0) }) }
        }
        return out
    }

    /// trackerStore.js#normalizeCheckin: one check-in in the lexicon's
    /// shape, or nil for anything but an object with an `id` that is a
    /// string and not empty.
    ///
    /// The device's keys go and every other field is kept; `name` is
    /// `clampText(name, 64)`, `trackers` `cleanCheckinTrackers`, `schedule`
    /// `normalizeSchedule`. `paused` is `true` when it was truthy and gone
    /// otherwise. `pauses` are `cleanPauses`, and for a check-in that is not
    /// paused every stretch still running ends at `now` (resuming ends the
    /// stretch); none left is no key. So any edit of the setup ends an
    /// unpaused check-in's open stretch.
    public static func normalizeCheckin(_ checkin: JSONValue?, now: Date, cal: JSCalendar) -> JSONObject? {
        guard let object = checkin?.objectValue, case .string(let id)? = object["id"], !id.isEmpty else { return nil }
        var out = CheckinModel.withoutDeviceFields(.object(object))
        out["name"] = .string(clampText(object["name"], StoreConstants.checkinNameMax))
        out["trackers"] = .array(cleanCheckinTrackers(object["trackers"]).map(JSONValue.string))
        out["schedule"] = .object(normalizeSchedule(object["schedule"]))
        let paused = jsTruthy(object["paused"])
        if paused { out["paused"] = true } else { out.removeValue(forKey: "paused") }
        let cleaned = cleanPauses(object["pauses"], cal: cal)
        let pauses = paused ? cleaned : endPausesAt(cleaned, at: now, cal: cal)
        if pauses.isEmpty {
            out.removeValue(forKey: "pauses")
        } else {
            out["pauses"] = .array(pauses.map(JSONValue.object))
        }
        return out
    }

    // MARK: Ids and order

    /// The longest slug a wanted id is cut to, before a `-2` … `-999`.
    static let slugMax = 28

    /// trackerStore.js#newCheckinId: an id safe as a record key's prefix
    /// that no check-in has and no stored occurrence names, so a deleted
    /// check-in's id is never used again (its old occurrences' keys would
    /// be the new one's).
    ///
    /// `wanted` is lower-cased (JS `toLowerCase`), every run of anything but
    /// `a-z`, `0-9` and `-` becomes one `-`, runs of `-` become one, it is
    /// cut to 28 and stripped of `-` at either end. Nothing left is a TID.
    /// A slug in use takes the first free `-2` to `-999`, and a TID past
    /// that. Ids compare by code unit. `checkins` are the setup's check-ins
    /// (their `id`), `occurrences` the occurrence records (their
    /// `checkin`); a value that is not a string uses nothing.
    public static func newCheckinId(_ wanted: String?, checkins: [JSONObject], occurrences: [RepoRecord], ids: any IDSource) -> String {
        var used = Set<[UInt8]>()
        for checkin in checkins {
            if case .string(let id)? = checkin["id"] { used.insert(Array(id.utf8)) }
        }
        for record in occurrences {
            if case .string(let id)? = record.value["checkin"] { used.insert(Array(id.utf8)) }
        }
        let dash = UInt8(ascii: "-")
        var slug: [UInt8] = []
        for scalar in JSText.lowercased(wanted ?? "").unicodeScalars {
            if ("a"..."z").contains(scalar) || ("0"..."9").contains(scalar) {
                slug.append(UInt8(scalar.value))
            } else if slug.last != dash {
                // /[^a-z0-9-]+/g → '-', then /-+/g → '-'
                slug.append(dash)
            }
        }
        var base = Array(slug.prefix(slugMax))
        while base.first == dash { base.removeFirst() }
        while base.last == dash { base.removeLast() }
        guard !base.isEmpty else { return ids.tid() }
        if !used.contains(base) { return String(decoding: base, as: UTF8.self) }
        for n in 2..<1000 {
            let candidate = base + Array("-\(n)".utf8)
            if !used.contains(candidate) { return String(decoding: candidate, as: UTF8.self) }
        }
        return ids.tid()
    }

    /// trackerStore.js#reorderBy with `c => c.id`: the check-ins in the order
    /// of `orderedIds`, then the ones it leaves out in their old order, so a
    /// stale list never loses one.
    ///
    /// An id it names that no check-in has, or names twice, is passed over.
    /// Of two check-ins with one id it names, the later is placed there and
    /// the earlier keeps its turn among the rest (the JS's Map keeps the
    /// last). Ids compare by code unit.
    public static func reorderBy(_ items: [JSONObject], ids orderedIds: [String]?) -> [JSONObject] {
        var byKey: [[UInt8]: Int] = [:]
        for (index, item) in items.enumerated() {
            if case .string(let id)? = item["id"] { byKey[Array(id.utf8)] = index }
        }
        var order: [Int] = []
        var placed = Set<Int>()
        for key in orderedIds ?? [] {
            guard let index = byKey[Array(key.utf8)], placed.insert(index).inserted else { continue }
            order.append(index)
        }
        for index in items.indices where placed.insert(index).inserted {
            order.append(index)
        }
        return order.map { items[$0] }
    }

    /// trackerStore.js#reorderBy with `u => u`: tracker URIs in the order of
    /// `orderedKeys`, then the rest in their old order.
    ///
    /// A key that is not in the list, is there twice, or is `""` (falsy in
    /// the JS) is passed over. A URI the list holds twice is kept once
    /// (`next.includes` compares strings by value). Strings compare by code
    /// unit.
    public static func reorderBy(_ items: [String], _ orderedKeys: [String]?) -> [String] {
        let present = Set(items.map { Array($0.utf8) })
        var placed = Set<[UInt8]>()
        var out: [String] = []
        for key in orderedKeys ?? [] {
            let bytes = Array(key.utf8)
            guard !key.isEmpty, present.contains(bytes), placed.insert(bytes).inserted else { continue }
            out.append(key)
        }
        for item in items where placed.insert(Array(item.utf8)).inserted {
            out.append(item)
        }
        return out
    }
}
