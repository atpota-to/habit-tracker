// The shape a check-in's setup is written in (docs/ios/port/02-store.md
// §2.18, vectors §5.9; `src/state/trackerStore.js` "check-ins setup"). The
// record is public, so what belongs to one device (clock times, a random
// window, a reminder, Later) is taken out of it here, whatever a caller sends
// (decisions D-1, D-2); a field this version doesn't know is kept.
//
// Every write of the setup goes through these for every check-in in it.

import Foundation

public enum CheckinSetupNormalize {
    // MARK: Pauses

    /// `cleanPauses`: stretches that start at a time and, when they have an
    /// end, end after it, oldest first, the newest 64.
    public static func cleanPauses(_ list: JSONValue?, cal: JSCalendar) -> [PauseStretch] {
        let pauses = (list?.arrayValue ?? []).compactMap { item -> (start: Double, pause: JSONObject)? in
            guard let given = item.objectValue, let at = given["start"], let start = time(at, cal) else { return nil }
            var pause: JSONObject = ["start": at]
            if let end = given["end"], end != .null {
                guard let ends = time(end, cal), ends > start else { return nil }
                pause["end"] = end
            }
            return (start, pause)
        }
        return pauses.stableSorted { $0.start < $1.start }.suffix(StoreLimits.pauses)
            .map { PauseStretch(raw: $0.pause) }
    }

    /// `endPausesAt`: every stretch still open, or that ends later, ends at
    /// `at` (ISO 8601). One that would then end before it starts goes.
    public static func endPauses(_ pauses: [PauseStretch], at: String, cal: JSCalendar) -> [PauseStretch] {
        let now = JSDate.parseMs(at, cal: cal)
        return cleanPauses(.array(pauses.map { pause in
            var raw = pause.raw
            let end = time(raw["end"], cal)
            let later = end.flatMap { end in now.map { end > $0 } } ?? false
            if raw["end"] == nil || raw["end"] == .null || later { raw["end"] = .string(at) }
            return .object(raw)
        }), cal: cal)
    }

    private static func time(_ value: JSONValue?, _ cal: JSCalendar) -> Double? {
        value?.stringValue.flatMap { JSDate.parseMs($0, cal: cal) }
    }

    // MARK: Trackers

    /// `cleanCheckinTrackers`: public tracker URIs, each once, at most 64. A
    /// tracker in a space is never one: the setup is a public record.
    public static func cleanTrackers(_ list: JSONValue?) -> [String] {
        var out: [String] = []
        for item in list?.arrayValue ?? [] where out.count < StoreLimits.checkinTrackers {
            guard let uri = item.stringValue, uri.utf8.starts(with: "at://".utf8), SpaceURI.spaceOf(uri) == nil,
                  !out.contains(where: { JSText.utf8Equal($0, uri) }) else { continue }
            out.append(uri)
        }
        return out
    }

    /// `withoutDeviceFields`: a copy without what one device alone knows;
    /// anything but an object reads as empty.
    static func withoutDeviceFields(_ value: JSONValue?) -> JSONObject {
        var out = value?.objectValue ?? [:]
        for key in ["times", "window", "remind", "reminders", "later"] { out[key] = nil }
        return out
    }

    // MARK: The schedule

    /// `normalizeSchedule`: the shape alone, with only what its kind has:
    /// nothing for `anytime`, a count of 1 to 24, a period for `count`, and
    /// weekdays (1 = Monday, in order) for `times` and `random`. A kind this
    /// version doesn't know passes as it is.
    public static func schedule(_ value: JSONValue?) -> CheckinSchedule {
        var out = withoutDeviceFields(value)
        let name = out["kind"]?.stringValue.flatMap { $0.isEmpty ? nil : $0 } ?? ScheduleKind.anytime.rawValue
        out["kind"] = .string(name)
        guard let kind = ScheduleKind(rawValue: name) else { return CheckinSchedule(raw: out) }
        let given = (count: out["count"], period: out["period"], days: out["days"])
        for key in ["count", "period", "days"] { out[key] = nil }
        if kind == .anytime { return CheckinSchedule(raw: out) }
        let count = jsNumber(given.count).rounded(.towardZero)
        out["count"] = .int(count.isFinite ? Int(max(1, min(24, count))) : 1)
        if kind == .count {
            out["period"] = .string(given.period?.stringValue == "week" ? "week" : "day")
        } else {
            let days = Set((given.days?.arrayValue ?? []).map { jsNumber($0).rounded(.towardZero) })
                .filter { (1 ... 7).contains($0) }.sorted()
            if !days.isEmpty { out["days"] = .array(days.map { .int(Int($0)) }) }
        }
        return CheckinSchedule(raw: out)
    }

    // MARK: A check-in

    /// `normalizeCheckin`: nil without an id. One that isn't paused has any
    /// stretch still open ended `now`: resuming it is what ends it.
    public static func checkin(_ value: JSONValue?, now: String, cal: JSCalendar) -> CheckinDef? {
        guard let given = value?.objectValue, let id = given["id"]?.stringValue, !id.isEmpty else { return nil }
        var out = withoutDeviceFields(value)
        out["name"] = .string(clampedName(given["name"]))
        out["trackers"] = .array(cleanTrackers(given["trackers"]).map(JSONValue.string))
        out["schedule"] = .object(schedule(given["schedule"]).raw)
        let paused = jsTruthy(given["paused"])
        out["paused"] = paused ? true : nil
        let kept = cleanPauses(given["pauses"], cal: cal)
        let pauses = paused ? kept : endPauses(kept, at: now, cal: cal)
        out["pauses"] = pauses.isEmpty ? nil : .array(pauses.map { .object($0.raw) })
        return CheckinDef(raw: out)
    }

    /// `clampText(name, 64)`: trimmed, at most 64 code points.
    public static func clampedName(_ value: JSONValue?) -> String {
        guard let value, value != .null else { return "" }
        return JSText.scalarPrefix(JSText.trim(jsString(value)), StoreLimits.checkinName)
    }

    /// `newCheckinId`: `wanted` as a record key would have it, numbered when
    /// it is taken, else a TID.
    ///
    /// - Parameter used: every check-in's id, and every one an occurrence
    ///   names: a deleted check-in's id is never used again, or its old
    ///   occurrences would be the new one's.
    public static func newID(_ wanted: String?, used: Set<String>, tid: () -> String) -> String {
        var base = ""
        for byte in GoalText.jsLowerCase(wanted ?? "").utf8 {
            let kept = (UInt8(ascii: "a") ... UInt8(ascii: "z")).contains(byte)
                || (UInt8(ascii: "0") ... UInt8(ascii: "9")).contains(byte)
            if kept { base.unicodeScalars.append(Unicode.Scalar(byte)) } else if base.last != "-" { base.append("-") }
        }
        base = String(base.prefix(28).drop { $0 == "-" })
        while base.last == "-" { base.removeLast() }
        if base.isEmpty { return tid() }
        if !used.contains(base) { return base }
        return (2 ..< 1000).lazy.map { "\(base)-\($0)" }.first { !used.contains($0) } ?? tid()
    }

    /// `reorderBy`: `items` in the order of `keys`; one they don't name comes
    /// after, where it was among those like it.
    public static func reorder<Item>(_ items: [Item], by keys: [String], key: (Item) -> String) -> [Item] {
        let named = items.map(key)
        var order: [Int] = []
        for wanted in keys {
            guard let i = named.lastIndex(where: { JSText.utf8Equal($0, wanted) }), !order.contains(i) else { continue }
            order.append(i)
        }
        order += items.indices.filter { !order.contains($0) }
        return order.map { items[$0] }
    }
}
