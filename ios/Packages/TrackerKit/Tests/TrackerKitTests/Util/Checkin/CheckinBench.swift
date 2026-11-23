import Foundation
@testable import TrackerKit

/// The fixtures of scripts/check-checkin.mjs as Swift builders (04 §5.2):
/// check-ins, this device's settings, trackers, entries and occurrence
/// records in their stored shapes, at the bench's pinned moments. Not a
/// suite; CheckinModelTests, CheckinStreakTests and CheckinFlowMergeTests
/// read it.
enum CheckinBench {
    static let london = JSCalendar(timeZone: TimeZone(identifier: "Europe/London")!)
    static let model = CheckinModel(cal: london)

    static let did = "did:plc:test"
    static let ns = "to.atpota.tracker"

    /// The artboards' moment: Sunday 18 October 2026, 20:20. The evening
    /// check-in asks at 20:30; MON_AM is the next morning before noon.
    static let now = london.make(2026, 9, 18, 20, 20)
    static let monAM = london.make(2026, 9, 19, 7, 30)
    static let today = "2026-10-18"
    static let monday = "2026-10-19"

    /// `back(n)`: n days before Sunday 18 October, by plain calendar maths
    /// at local noon (not the model's own).
    static func back(_ n: Int) -> String {
        london.dayKey(london.make(2026, 9, 18 - n, 12))
    }

    /// The bench's `at(day, 'HH:MM')`: `new Date(y, m - 1, d, h, mi)`.
    static func at(_ day: String, _ hm: String, cal: JSCalendar = london) -> Date {
        let d = day.split(separator: "-").map { Int($0)! }
        let t = hm.split(separator: ":").map { Int($0)! }
        return cal.make(d[0], d[1] - 1, d[2], t[0], t[1])
    }

    static func iso(_ day: String, _ hm: String, cal: JSCalendar = london) -> String {
        ISOTime.string(at(day, hm, cal: cal))
    }

    static func plus(_ date: Date, minutes: Int) -> Date {
        Date(timeIntervalSince1970: date.timeIntervalSince1970 + Double(minutes) * 60)
    }

    // MARK: Trackers

    static func tracker(_ substrate: Substrate, _ rkey: String, _ value: JSONObject) -> TrackerRef {
        var full: JSONObject = ["$type": .string("\(ns).\(substrate.rawValue)"), "visibility": "public", "createdAt": .string(iso("2026-09-01", "09:00"))]
        full.merge(value) { _, new in new }
        return TrackerRef(uri: "at://\(did)/\(ns).\(substrate.rawValue)/\(rkey)", rkey: rkey, collection: substrate.collection.nsid, value: full)
    }

    static let water = tracker(.number, "water", ["name": "Water", "inputMethod": "counter", "unit": "glasses", "scale": 0, "color": "slate",
                                                  "goal": ["type": "reach", "aggregation": "latest", "targetValue": 8, "cadence": ["frequency": "daily"]]])
    static let stretch = tracker(.number, "stretch", ["name": "Stretch", "inputMethod": "toggle", "scale": 0, "color": "moss",
                                                      "goal": ["type": "streak", "cadence": ["frequency": "daily"]]])
    static let mood = tracker(.number, "mood", ["name": "Mood", "inputMethod": "rating", "scale": 0, "rating": ["min": 1, "max": 5], "color": "plum",
                                                "visibility": "unlisted", "prompt": "How was today, overall?"])
    static let run = tracker(.number, "run", ["name": "Run", "inputMethod": "value", "unit": "km", "scale": 1, "color": "brick", "prompt": "How far did you run?"])
    static let strength = tracker(.dataset, "strength", ["name": "Strength", "inputMethod": "form", "color": "kraft", "prompt": "Did you train today?",
                                                         "fields": [["key": "exercise", "label": "Exercise", "type": "text"],
                                                                    ["key": "weight", "label": "Weight", "type": "number", "unit": "kg", "scale": 1]]])
    static let garden = tracker(.list, "garden", ["name": "Garden log", "inputMethod": "note", "color": "mustard"])
    static let meditate = tracker(.number, "meditate", ["name": "Meditate", "inputMethod": "toggle", "scale": 0, "color": "moss"])
    static let weight = tracker(.number, "weight", ["name": "Weight", "inputMethod": "value", "unit": "kg", "scale": 1])
    static let reading = tracker(.time, "reading", ["name": "Reading", "inputMethod": "clock", "categories": ["Fiction", "Non-fiction"]])
    static let old = tracker(.number, "old", ["name": "Old habit", "inputMethod": "toggle", "scale": 0, "archivedAt": .string(iso("2026-10-01", "09:00"))])
    static let steps = tracker(.number, "steps", ["name": "Posts", "inputMethod": "value", "scale": 0,
                                                  "connection": ["collection": "app.bsky.feed.post", "metric": "count"]])
    static let space = "at://\(did)/space/\(ns).space.personal/self"
    static let secret = TrackerRef(uri: "\(space)/\(did)/\(ns).number/secret", rkey: "secret", collection: Substrate.number.collection.nsid, space: space,
                                   value: ["name": "Secret", "inputMethod": "toggle", "scale": 0, "visibility": "unlisted"])
    static let gone = "at://\(did)/\(ns).number/gone"
    static let trackers = [water, stretch, mood, run, strength, garden, meditate, weight, reading, old, steps, secret]

    static func uris(_ list: TrackerRef...) -> [String] {
        list.map(\.uri)
    }

    // MARK: Entries

    /// An entry on `date`. The bench numbers its URIs with a counter; here
    /// the tracker, the day and `tag` make each one its own.
    static func entry(_ t: TrackerRef, _ date: String, _ value: Int?, tag: String = "", extra: JSONObject = [:]) -> EntryRef {
        let rkey = "\(t.rkey)-\(date)\(tag)"
        var v: JSONObject = ["$type": .string("\(ns).entry"), "tracker": .string(t.uri), "trackerKind": .string(t.substrate?.rawValue ?? ""),
                             "date": .string(date), "createdAt": .string(iso(date, "12:00"))]
        if let value { v["value"] = .int(value) }
        if let visibility = t.value["visibility"] { v["visibility"] = visibility }
        v.merge(extra) { _, new in new }
        return EntryRef(uri: "at://\(did)/\(ns).entry/\(rkey)", rkey: rkey, collection: TrackerCollection.entry.nsid, value: v)
    }

    /// The sample week, Mon 12 to Sun 18 October. Water's 5 today was
    /// logged outside the check-in; Meditate and Weight were answered this
    /// morning.
    static let entries: [String: [EntryRef]] = {
        var e: [String: [EntryRef]] = [:]
        e[water.uri] = [8, 7, 8, 6, 8, 8, 5].enumerated().map { entry(water, back(6 - $0.offset), $0.element) }
        e[stretch.uri] = (0..<5).map { entry(stretch, back(5 - $0), 1) }
        e[mood.uri] = [3, 4, 2, 3, 4, 4].enumerated().map { entry(mood, back(6 - $0.offset), $0.element) }
        e[run.uri] = [entry(run, back(3), 80), entry(run, back(1), 61)]
        e[strength.uri] = [entry(strength, back(6), nil, extra: ["fields": [["key": "exercise", "text": "Squat"]]]),
                           entry(strength, back(3), nil, extra: ["fields": [["key": "exercise", "text": "Squat"]]])]
        e[garden.uri] = [entry(garden, back(5), 1, extra: ["note": "Beans up."]), entry(garden, back(3), 1, extra: ["note": "Garlic in, bed three."])]
        e[meditate.uri] = (0..<13).map { entry(meditate, back(12 - $0), 1) }
        e[weight.uri] = [718, 719, 717, 716, 716, 715, 714].enumerated().map { entry(weight, back(6 - $0.offset), $0.element) }
        return e
    }()

    static func adding(_ entry: EntryRef, for t: TrackerRef, to base: [String: [EntryRef]] = entries) -> [String: [EntryRef]] {
        var e = base
        e[t.uri, default: []].append(entry)
        return e
    }

    // MARK: Check-ins and this device

    static func checkin(_ raw: JSONObject) -> CheckinDef {
        CheckinDef(raw: raw)
    }

    static func with(_ c: CheckinDef, _ changes: JSONObject) -> CheckinDef {
        var raw = c.raw
        raw.merge(changes) { _, new in new }
        return CheckinDef(raw: raw)
    }

    static let morning = checkin(["id": "morning", "name": "Morning", "trackers": uris(meditate, weight).json,
                                  "schedule": ["kind": "times", "count": 1, "days": [1, 2, 3, 4, 5, 6, 7]]])
    static let evening = checkin(["id": "evening", "name": "Evening", "trackers": uris(water, stretch, mood, run, strength, garden).json,
                                  "schedule": ["kind": "times", "count": 1]])
    static let moodSample = checkin(["id": "mood-sample", "name": "Mood", "trackers": uris(mood).json, "schedule": ["kind": "random", "count": 3],
                                     "paused": true])
    static let moodLive = with(moodSample, ["paused": false])
    static let weighIn = checkin(["id": "weigh-in", "name": "Weigh in", "trackers": uris(weight).json,
                                  "schedule": ["kind": "count", "count": 2, "period": "week"]])
    static let review = checkin(["id": "weekend-review", "name": "Weekend review", "trackers": uris(garden, reading).json,
                                 "schedule": ["kind": "anytime"]])
    static let checkins = [morning, evening, moodSample, weighIn, review]

    /// This device: the times and the window never leave it (D-1).
    static let devM = CheckinDevice(times: ["07:00"], remind: true)
    static let devE = CheckinDevice(times: ["20:30"], remind: true)
    static let devR = CheckinDevice(window: CheckinWindow(from: "10:00", to: "20:00"))
    static let devices: [String: CheckinDevice] = ["morning": devM, "evening": devE, "mood-sample": devR]

    // MARK: Occurrence records

    /// The bench's `occ(id, date, n, { answered, skipped, start, finish, finishedAt, entries })`:
    /// a store record `{ uri, rkey, value }`. `finish: nil` writes no
    /// `finishedAt`.
    static func occ(_ id: String, _ date: String, _ n: Int, answered: [String] = [], skipped: [String] = [], start: String = "20:31",
                    finish: String? = "20:52", finishedAt: String? = nil, entries: [String]? = nil, cal: JSCalendar = london) -> OccurrenceRecord {
        let rkey = "\(id)-\(date)-\(n)"
        var value: JSONObject = ["$type": .string("\(ns).checkin"), "checkin": .string(id), "date": .string(date), "n": .int(n),
                                 "answered": answered.json, "skipped": skipped.json, "startedAt": .string(iso(date, start, cal: cal)),
                                 "createdAt": .string(iso(date, start, cal: cal))]
        if let finishedAt {
            value["finishedAt"] = .string(finishedAt)
        } else if let finish {
            value["finishedAt"] = .string(iso(date, finish, cal: cal))
        }
        if let entries { value["entries"] = entries.json }
        return OccurrenceRecord(uri: "at://\(did)/\(ns).checkin/\(rkey)", rkey: rkey, value: value)
    }

    /// Morning kept 0 to 23 days back (today answered at 07:12), evening 1
    /// to 23: the "23-day streak" before tonight (D1) and "24" after (D3).
    static let morningHistory = (0..<24).map { occ("morning", back($0), 1, answered: uris(meditate, weight), start: "07:00", finish: "07:12") }
    static func eveningHistory(from: Int = 1) -> [OccurrenceRecord] {
        (0..<(24 - from)).map { occ("evening", back($0 + from), 1, answered: uris(water, stretch, mood, run, strength, garden)) }
    }
    static let records = morningHistory + eveningHistory()

    // MARK: Reading answers

    static func ms(_ date: Date?) -> Double? {
        date.map(JSTime.ms)
    }
}
