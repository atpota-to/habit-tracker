// The check-in suites' fixtures (docs/ios/port/04-utils-core.md §5.2, from
// `scripts/check-checkin.mjs`): the bench's trackers, entries, check-ins,
// device settings and records in their stored shapes, in Europe/London at the
// artboards' moment, Sunday 18 October 2026, 20:20. A helper, not a suite.

import Foundation
@testable import TrackerKit

enum CheckinBench {
    static let london = JSCalendar(timeZone: TimeZone(identifier: "Europe/London")!)
    static let model = CheckinModel(cal: london)

    static let TODAY = "2026-10-18"
    static let MONDAY = "2026-10-19"
    static let NOW = at(TODAY, "20:20")
    /// The next morning before noon (D1b).
    static let MON_AM = at(MONDAY, "07:30")

    /// `new Date(y, m, d, h, mi)`, read off the text and not through the model.
    static func at(_ day: String, _ hm: String, cal: JSCalendar = london) -> Date {
        let d = day.split(separator: "-").map { Int($0)! }
        let t = hm.split(separator: ":").map { Int($0)! }
        return cal.make(d[0], d[1] - 1, d[2], t[0], t[1])
    }

    static func iso(_ day: String, _ hm: String) -> String { ISOTime.string(at(day, hm)) }

    /// n days before Sunday 18 October.
    static func back(_ n: Int) -> String { london.dayKey(london.make(2026, 9, 18 - n, 12)) }

    static func plus(_ d: Date, _ minutes: Int) -> Date { d.addingTimeInterval(Double(minutes * 60)) }

    // MARK: Trackers

    static let DID = "did:plc:test"
    static let NS = "to.atpota.tracker"
    static let SPACE = "at://\(DID)/space/\(NS).space.personal/self"
    static let GONE = "at://\(DID)/\(NS).number/gone"

    static func tracker(_ substrate: String, _ rkey: String, _ value: JSONObject) -> TrackerRef {
        TrackerRef(uri: "at://\(DID)/\(NS).\(substrate)/\(rkey)", rkey: rkey, collection: "\(NS).\(substrate)",
                   value: ["$type": .string("\(NS).\(substrate)"), "visibility": "public",
                           "createdAt": .string(iso("2026-09-01", "09:00"))].merging(value) { $1 })
    }

    static let water = tracker("number", "water", [
        "name": "Water", "inputMethod": "counter", "unit": "glasses", "scale": 0, "color": "slate",
        "goal": ["type": "reach", "aggregation": "latest", "targetValue": 8, "cadence": ["frequency": "daily"]],
    ])
    static let stretch = tracker("number", "stretch", [
        "name": "Stretch", "inputMethod": "toggle", "scale": 0, "color": "moss",
        "goal": ["type": "streak", "cadence": ["frequency": "daily"]],
    ])
    static let mood = tracker("number", "mood", [
        "name": "Mood", "inputMethod": "rating", "scale": 0, "rating": ["min": 1, "max": 5], "color": "plum",
        "visibility": "unlisted", "prompt": "How was today, overall?",
    ])
    static let run = tracker("number", "run", [
        "name": "Run", "inputMethod": "value", "unit": "km", "scale": 1, "color": "brick", "prompt": "How far did you run?",
    ])
    static let strength = tracker("dataset", "strength", [
        "name": "Strength", "inputMethod": "form", "color": "kraft", "prompt": "Did you train today?",
        "fields": [["key": "exercise", "label": "Exercise", "type": "text"],
                   ["key": "weight", "label": "Weight", "type": "number", "unit": "kg", "scale": 1]],
    ])
    static let garden = tracker("list", "garden", ["name": "Garden log", "inputMethod": "note", "color": "mustard"])
    static let meditate = tracker("number", "meditate", ["name": "Meditate", "inputMethod": "toggle", "scale": 0, "color": "moss"])
    static let weight = tracker("number", "weight", ["name": "Weight", "inputMethod": "value", "unit": "kg", "scale": 1])
    static let reading = tracker("time", "reading", ["name": "Reading", "inputMethod": "clock", "categories": ["Fiction", "Non-fiction"]])
    static let old = tracker("number", "old", ["name": "Old habit", "inputMethod": "toggle", "scale": 0,
                                               "archivedAt": .string(iso("2026-10-01", "09:00"))])
    static let steps = tracker("number", "steps", ["name": "Posts", "inputMethod": "value", "scale": 0,
                                                   "connection": ["collection": "app.bsky.feed.post", "metric": "count"]])
    static let secret = TrackerRef(uri: "\(SPACE)/\(DID)/\(NS).number/secret", rkey: "secret", collection: "\(NS).number",
                                   space: SPACE, value: ["name": "Secret", "inputMethod": "toggle", "scale": 0,
                                                         "visibility": "unlisted"])
    static let TRACKERS = [water, stretch, mood, run, strength, garden, meditate, weight, reading, old, steps, secret]

    static func u(_ ts: TrackerRef...) -> [String] { ts.map(\.uri) }

    // MARK: Entries

    static func entry(_ t: TrackerRef, _ date: String, _ value: Int?) -> EntryRef {
        var v: JSONObject = ["$type": .string("\(NS).entry"), "tracker": .string(t.uri), "date": .string(date),
                             "trackerKind": .string(t.substrate!.rawValue), "createdAt": .string(iso(date, "12:00"))]
        v["value"] = value.map(JSONValue.int)
        let rkey = "\(t.rkey)-\(date)-\(value ?? 0)"
        return EntryRef(uri: "at://\(DID)/\(NS).entry/\(rkey)", rkey: rkey, collection: "\(NS).entry", value: v)
    }

    /// `values` ending `last` days before Sunday, one a day.
    private static func days(_ t: TrackerRef, _ values: [Int], last: Int) -> [EntryRef] {
        values.enumerated().map { i, v in entry(t, back(last + values.count - 1 - i), v) }
    }

    /// Monday 12 to Sunday 18 October. Water's 5 today was logged outside the
    /// check-in; Meditate and Weight were answered this morning.
    static let ENTRIES: [String: [EntryRef]] = [
        water.uri: days(water, [8, 7, 8, 6, 8, 8, 5], last: 0),
        stretch.uri: days(stretch, [1, 1, 1, 1, 1], last: 1),
        mood.uri: days(mood, [3, 4, 2, 3, 4, 4], last: 1),
        run.uri: [entry(run, back(3), 80), entry(run, back(1), 61)],
        strength.uri: [entry(strength, back(6), nil), entry(strength, back(3), nil)],
        garden.uri: [entry(garden, back(5), 1), entry(garden, back(3), 1)],
        meditate.uri: days(meditate, Array(repeating: 1, count: 13), last: 0),
        weight.uri: days(weight, [718, 719, 717, 716, 716, 715, 714], last: 0),
    ]

    /// The same with one entry more.
    static func adding(_ t: TrackerRef, _ date: String, _ value: Int) -> [String: [EntryRef]] {
        var e = ENTRIES
        e[t.uri, default: []].append(entry(t, date, value))
        return e
    }

    // MARK: Check-ins and this device

    static func checkin(_ id: String, _ schedule: JSONObject, name: String? = nil, trackers: [String] = [],
                        paused: Bool? = nil, pauses: [JSONValue]? = nil) -> CheckinDef {
        var raw: JSONObject = ["id": .string(id), "trackers": trackers.json, "schedule": .object(schedule)]
        raw["name"] = name.map(JSONValue.string)
        raw["paused"] = paused.map(JSONValue.bool)
        raw["pauses"] = pauses.map(JSONValue.array)
        return CheckinDef(raw: raw)
    }

    static let morning = checkin("morning", ["kind": "times", "count": 1, "days": [1, 2, 3, 4, 5, 6, 7]], name: "Morning",
                                 trackers: u(meditate, weight))
    static let evening = checkin("evening", ["kind": "times", "count": 1], name: "Evening",
                                 trackers: u(water, stretch, mood, run, strength, garden))
    static let moodLive = checkin("mood-sample", ["kind": "random", "count": 3], name: "Mood", trackers: u(mood), paused: false)
    static let moodSample = paused(moodLive)
    static let weighIn = checkin("weigh-in", ["kind": "count", "count": 2, "period": "week"], name: "Weigh in", trackers: u(weight))
    static let review = checkin("weekend-review", ["kind": "anytime"], name: "Weekend review", trackers: u(garden, reading))
    static let CHECKINS = [morning, evening, moodSample, weighIn, review]
    static let weekdays = checkin("work", ["kind": "times", "days": [1, 2, 3, 4, 5]])

    static func paused(_ c: CheckinDef, pauses: [JSONValue]? = nil) -> CheckinDef {
        var c = with(c, pauses: pauses)
        c.raw["paused"] = true
        return c
    }

    static func with(_ c: CheckinDef, pauses: [JSONValue]?) -> CheckinDef {
        var c = c
        c.raw["pauses"] = pauses.map(JSONValue.array)
        return c
    }

    static func stretches(_ pauses: [JSONValue]) -> [PauseStretch] { pauses.compactMap { $0.objectValue.map(PauseStretch.init) } }

    static func times(_ t: String...) -> CheckinDevice { CheckinDevice(times: t) }
    static func window(_ from: String?, _ to: String?) -> CheckinDevice { CheckinDevice(window: CheckinWindow(from: from, to: to)) }
    static let devM = CheckinDevice(times: ["07:00"], remind: true)
    static let devE = CheckinDevice(times: ["20:30"], remind: true)
    static let devR = window("10:00", "20:00")
    static let DEVICES = ["morning": devM, "evening": devE, "mood-sample": devR]

    // MARK: Records

    static func occ(_ id: String, _ date: String, _ n: Int, answered: [JSONValue] = [], skipped: [String] = [],
                    start: String = "20:31", finish: String? = "20:52", finishedAt: String? = nil, entries: [String]? = nil)
        -> OccurrenceRecord {
        let rkey = "\(id)-\(date)-\(n)"
        var v: JSONObject = ["$type": .string("\(NS).checkin"), "checkin": .string(id), "date": .string(date), "n": .int(n),
                             "answered": .array(answered), "skipped": skipped.json,
                             "startedAt": .string(iso(date, start)), "createdAt": .string(iso(date, start))]
        v["finishedAt"] = (finishedAt ?? finish.map { iso(date, $0) }).map(JSONValue.string)
        v["entries"] = entries?.json
        return OccurrenceRecord(uri: "at://\(DID)/\(NS).checkin/\(rkey)", rkey: rkey, value: v)
    }

    static func answers(_ ts: TrackerRef...) -> [JSONValue] { ts.map { .string($0.uri) } }

    /// Morning kept today and the 23 days before (today at 07:12), evening the
    /// 23 days before: "23-day streak" before tonight (D1), 24 after (D3).
    static let RECORDS = (0 ... 23).map { occ("morning", back($0), 1, answered: answers(meditate, weight), start: "07:00", finish: "07:12") }
        + (1 ... 23).map { occ("evening", back($0), 1, answered: answers(water, stretch, mood, run, strength, garden)) }

    /// Tonight's evening check-in, added to the history.
    static func tonight(_ answered: [JSONValue] = [], start: String = "20:31", finish: String? = nil) -> [OccurrenceRecord] {
        RECORDS + [occ("evening", TODAY, 1, answered: answered, start: start, finish: finish)]
    }
}
