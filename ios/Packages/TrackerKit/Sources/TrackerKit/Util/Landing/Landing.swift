// The landing's sample week (docs/ios/port/05-utils-trackers.md §2.32.1;
// `src/utils/landingSample.js`; vectors §5.13.6): Alex Rivera's week from the
// artboards, as real records of an account that doesn't exist, so the landing
// can draw it with Home's and the board's own models. Nothing in it is
// dated after its moment, a Sunday evening, so the calendar week those models
// read is always full. The board over it, `landingModel.js`' `LandingModel`,
// is a later step's (it needs `BoardTiles`) and joins this file.
//
// The JS reads a missing or invalid `now` as the clock; here `now` is always
// a date (C-31).

import Foundation

/// `buildLandingWeek`'s account, in the store's own shapes.
public struct LandingWeek: Sendable, Hashable {
    public var did: String
    public var trackers: [TrackerRef]
    public var entriesByTracker: [String: [EntryRef]]
    public var checkins: CheckinsRef
    public var checkinRecords: [OccurrenceRef]
    /// Each check-in's times, which stay on the device (D-1).
    public var device: [String: CheckinDevice]
    /// The moment's day.
    public var today: String

    public init(did: String, trackers: [TrackerRef], entriesByTracker: [String: [EntryRef]], checkins: CheckinsRef,
                checkinRecords: [OccurrenceRef], device: [String: CheckinDevice], today: String) {
        self.did = did
        self.trackers = trackers
        self.entriesByTracker = entriesByTracker
        self.checkins = checkins
        self.checkinRecords = checkinRecords
        self.device = device
        self.today = today
    }
}

public enum LandingSample {
    /// `LANDING_WEEK_DID`: the sample account's, so nothing in it is taken
    /// for someone's record.
    public static let weekDid = "did:plc:samplelanding"
    /// `LANDING_TIME`: 20:20, ten minutes before the evening check-in asks.
    public static let time = (hour: 20, minute: 20)

    /// `landingMoment(now)`: 20:20 on the Sunday on or before the visit, so
    /// the sample is a whole week whatever day someone comes, and the same
    /// one all week.
    public static func moment(_ now: Date, cal: JSCalendar) -> Date {
        let p = cal.parts(of: now)
        return cal.makeRaw(p.year, p.month0, p.day - p.weekday0, time.hour, time.minute)
    }

    /// `buildLandingWeek(now)`: ten trackers, two weeks of entries up to
    /// `now`, the check-ins and what each one answered. The same for the same
    /// `now`, down to its record keys.
    public static func buildWeek(_ now: Date, cal: JSCalendar) -> LandingWeek {
        var b = Builder(now: now, cal: cal)
        let evening = [
            b.track(.number, "water", [
                "name": "Water", "prompt": "How many glasses of water today?", "inputMethod": "counter",
                "unit": "glasses", "scale": 0, "color": "slate",
                "goal": ["type": "reach", "basis": "value", "aggregation": "latest", "direction": "increase", "targetValue": 8,
                         "cadence": ["frequency": "daily"]],
            ]),
            b.track(.number, "stretch", [
                "name": "Stretch", "prompt": "Did you stretch today?", "inputMethod": "toggle", "scale": 0, "color": "moss",
                "goal": ["type": "streak", "cadence": ["frequency": "daily"]],
            ]),
            b.track(.number, "mood", [
                "name": "Mood", "prompt": "How was today, overall?", "inputMethod": "rating", "scale": 0,
                "rating": ["min": 1, "max": 5, "labels": ["Awful", "Low", "Okay", "Good", "Great"]],
                "color": "plum", "visibility": "unlisted",
            ]),
            b.track(.number, "run", [
                "name": "Run", "prompt": "How far did you run?", "inputMethod": "value", "unit": "km", "scale": 1, "color": "brick",
                "presets": [
                    ["id": "easy", "label": "5 km", "value": 50, "op": "set"],
                    ["id": "long", "label": "10 km", "value": 100, "op": "set"],
                ],
                "goal": ["type": "reach", "basis": "value", "aggregation": "sum", "direction": "increase", "targetValue": 200,
                         "period": "week", "scope": "current", "cadence": ["frequency": "weekly"]],
            ]),
            b.track(.dataset, "strength", [
                "name": "Strength", "prompt": "Did you train today?", "inputMethod": "form", "color": "kraft",
                "fields": [
                    ["key": "exercise", "label": "Exercise", "type": "text", "required": true],
                    ["key": "sets", "label": "Sets", "type": "number", "scale": 0],
                    ["key": "reps", "label": "Reps", "type": "number", "scale": 0],
                    ["key": "weight", "label": "Weight", "type": "number", "unit": "kg", "scale": 1],
                ],
                "rollups": [["key": "volume", "label": "Volume", "expr": "sets * reps * weight", "unit": "kg", "scale": 0]],
                "goal": ["type": "streak", "basis": "count", "cadence": ["frequency": "weekly", "timesPerPeriod": 3]],
            ]),
            b.track(.list, "garden", [
                "name": "Garden log", "prompt": "Anything from the garden today?", "inputMethod": "note", "color": "mustard",
            ]),
        ]
        let morning = [
            b.track(.number, "meditate", [
                "name": "Meditate", "prompt": "Did you meditate this morning?", "inputMethod": "toggle", "scale": 0, "color": "moss",
                "goal": ["type": "streak", "cadence": ["frequency": "daily"]],
            ]),
            b.track(.number, "weight", [
                "name": "Weight", "prompt": "What did you weigh this morning?", "inputMethod": "value", "unit": "kg", "scale": 1,
            ]),
        ]
        let reading = b.track(.time, "reading", [
            "name": "Reading", "prompt": "How long did you read?", "inputMethod": "clock",
            "categories": ["Fiction", "Non-fiction"], "color": "mustard",
        ])
        b.track(.project, "kitchen", [
            "name": "Kitchen reno", "color": "kraft", "startDate": b.iso(b.day(99)), "targetDate": b.iso(b.day(-41)),
            "milestones": .array(steps.enumerated().map { i, step in
                let due = b.iso(b.at(12.5, day: -step.due))
                var m: JSONObject = ["id": .string("step\(i + 1)"), "title": .string(step.title), "order": .int(i), "weight": 1,
                                     "dueDate": due, "done": .bool(step.done)]
                if step.done { m["doneAt"] = due }
                return .object(m)
            }),
        ])
        let (water, stretch, mood) = (evening[0], evening[1], evening[2])
        let (run, strength, garden) = (evening[3], evening[4], evening[5])
        let (meditate, weight) = (morning[0], morning[1])

        for o in stride(from: 13, through: 1, by: -1) {
            b.number(water, o, 21.0, Double(glasses[o - 1]))
            b.number(stretch, o, 21.02, stretched[o - 1] ? 1 : 0)
            b.number(mood, o, 21.03, Double(moods[o - 1]))
            if let km = kilometres[o] { b.number(run, o, 21.04, km) }
            b.number(meditate, o, 7.2, 1)
            b.number(weight, o, 7.08, kilos[o])
            for (k, lift) in (lifts[o] ?? []).enumerated() {
                b.entry(strength, b.at(21.05 + Double(k) * 0.01, day: o), [
                    "trackerKind": "dataset", "date": b.date(o),
                    "fields": [
                        ["key": "exercise", "text": .string(lift.name)],
                        ["key": "sets", "value": .int(lift.sets)],
                        ["key": "reps", "value": .int(lift.reps)],
                        ["key": "weight", "value": .int(Int(jsRound(lift.kg * 10)))],
                    ],
                ])
            }
            if let note = notes[o] {
                b.entry(garden, b.at(21.1, day: o), ["trackerKind": "list", "date": b.date(o), "value": 1, "note": .string(note)])
            }
            if let minutes = readingMinutes[o] {
                b.session(reading, o, 22, minutes, o % 3 == 0 ? "Non-fiction" : "Fiction")
            }
        }
        // Today, as far as it has gone: the morning check-in, a glass by
        // 08:00 and one every two hours, reading at breakfast and lunch.
        b.number(weight, 0, 7.08, kilos[0])
        b.number(meditate, 0, 7.2, 1)
        let clock = cal.parts(of: now)
        let hour = Double(clock.hour) + Double(clock.minute) / 60
        let drunk = max(0, min(5, Int(((hour - 8) / 2).rounded(.down)) + 1))
        if drunk > 0 { b.number(water, 0, Double(8 + (drunk - 1) * 2), Double(drunk)) }
        b.session(reading, 0, 7.5, 25, "Fiction")
        b.session(reading, 0, 12.5, 41, "Non-fiction")

        let entries = b.entries.mapValues { list in
            list.map { (entry: $0, date: jsString($0.value["date"]), at: jsString($0.value["createdAt"])) }
                .stableSorted {
                    let byDate = jsLocaleCompare($0.date, $1.date)
                    return byDate != 0 ? byDate < 0 : jsLocaleCompare($0.at, $1.at) < 0
                }
                .map(\.entry)
        }

        let made = b.iso(b.day(90))
        func checkin(_ id: String, _ name: String, _ members: [TrackerRef]) -> JSONValue {
            ["id": .string(id), "name": .string(name), "trackers": .array(members.map { .string($0.uri) }),
             "schedule": ["kind": "times", "count": 1]]
        }
        // An occurrence for each one kept: a tracker with an entry that day
        // was answered, one without was a real no.
        let days = entries.mapValues { Set($0.compactMap { $0.value["date"] }) }
        let kept = (1 ... 23).reversed().compactMap { b.occurrence("evening", $0, evening, days, 20.98, 21.15) }
            + (0 ... 13).reversed().compactMap { b.occurrence("morning", $0, morning, days, 7.05, 7.2) }
        return LandingWeek(
            did: weekDid, trackers: b.trackers, entriesByTracker: entries,
            checkins: b.record(TrackerCollection.checkins, "self", [
                "checkins": [checkin("morning", "Morning", morning), checkin("evening", "Evening", evening)],
                "createdAt": made, "updatedAt": made,
            ]),
            checkinRecords: kept,
            device: ["morning": CheckinDevice(times: ["07:00"], remind: false), "evening": CheckinDevice(times: ["20:30"], remind: false)],
            today: cal.dayKey(now))
    }

    // MARK: The figures, by days back from the moment's

    /// Glasses of water, yesterday first (as the next two).
    private static let glasses = [8, 8, 6, 8, 7, 8, 7, 8, 7, 8, 6, 8, 7]
    private static let stretched = [true, true, true, true, true, false, true, true, true, false, true, true, true]
    private static let moods = [4, 4, 3, 2, 4, 3, 3, 4, 4, 2, 3, 4, 3]
    private static let kilometres: [Int: Double] = [1: 6.1, 3: 8.0, 8: 5.2, 10: 8.4, 12: 6.0]
    /// Weight, today first.
    private static let kilos = [71.4, 71.5, 71.6, 71.6, 71.7, 71.9, 71.8, 72.0, 71.9, 72.1, 72.0, 72.2, 72.1, 72.3]
    private static let readingMinutes: [Int: Int] = [1: 80, 3: 30, 4: 55, 6: 40, 7: 45, 9: 35, 10: 50, 12: 25, 13: 60]
    private static let lifts: [Int: [(name: String, sets: Int, reps: Int, kg: Double)]] = [
        3: [("Squat", 5, 5, 80), ("Bench", 5, 5, 55)],
        6: [("Squat", 5, 5, 77.5), ("Row", 3, 8, 60)],
        10: [("Deadlift", 1, 5, 120)],
        13: [("Squat", 5, 5, 75), ("Press", 3, 5, 40)],
    ]
    private static let notes = [
        3: "Garlic in, bed three. Mulched with the last of the straw.",
        5: "Lifted the last potatoes.",
        10: "Sowed winter lettuce under the cloche.",
    ]
    /// The kitchen's steps: each one's title, its day from the moment's, and
    /// whether it is done.
    private static let steps: [(title: String, due: Int, done: Bool)] = [
        ("Demo", -97, true), ("Electrics", -76, true), ("Plumbing", -48, true), ("Cabinets in", -30, true), ("Worktop", -3, true),
        ("Splashback", 9, false), ("Paint", 21, false), ("Flooring", 31, false), ("Snag list", 41, false),
    ]

    // MARK: Building it

    private struct Builder {
        let now: Date
        let cal: JSCalendar
        let today: Date
        var trackers: [TrackerRef] = []
        var entries: [String: [EntryRef]] = [:]
        /// How many entries have landed.
        private var count = 0

        init(now: Date, cal: JSCalendar) {
            self.now = now
            self.cal = cal
            today = cal.startOfDay(now)
        }

        /// The day `offset` days back (a negative one is to come).
        func day(_ offset: Int) -> Date { cal.addingDays(-offset, to: today) }
        func date(_ offset: Int) -> JSONValue { .string(cal.dayKey(day(offset))) }
        func iso(_ date: Date) -> JSONValue { .string(ISOTime.string(date)) }

        /// `atHour`: a day's wall clock at `hour`, a fraction as the artboards
        /// write their times (12.17 is 12:10).
        func at(_ hour: Double, day offset: Int) -> Date {
            let p = cal.parts(of: cal.startOfDay(day(offset)))
            return cal.makeRaw(p.year, p.month0, p.day, p.hour, p.minute, p.second, Int(jsRound(hour * 3600 * 1000)))
        }

        func record(_ collection: TrackerCollection, _ rkey: String, _ value: JSONObject) -> RepoRecord {
            var value = value
            value["$type"] = .string(collection.nsid)
            return RepoRecord(uri: buildAtUri(did: weekDid, collection: collection.nsid, rkey: rkey), rkey: rkey,
                              collection: collection.nsid, value: value)
        }

        @discardableResult
        mutating func track(_ substrate: Substrate, _ rkey: String, _ value: JSONObject) -> TrackerRef {
            var value = value
            if value["visibility"] == nil { value["visibility"] = "public" }
            value["createdAt"] = iso(day(90))
            value["updatedAt"] = value["createdAt"]
            let t = record(substrate.collection, rkey, value)
            trackers.append(t)
            entries[t.uri] = []
            return t
        }

        /// An entry lands only once it has happened.
        mutating func entry(_ t: TrackerRef, _ when: Date, _ value: JSONObject) {
            guard when <= now else { return }
            count += 1
            var value = value
            value["tracker"] = .string(t.uri)
            value["visibility"] = t.value["visibility"]
            value["createdAt"] = iso(when)
            entries[t.uri, default: []].append(record(.entry, "week" + JSEpoch.pad(count, 4), value))
        }

        mutating func number(_ t: TrackerRef, _ offset: Int, _ hour: Double, _ real: Double) {
            let stored = Int(jsRound(real * Scale.pow10[t.tracker.effectiveScale]))
            entry(t, at(hour, day: offset), ["trackerKind": "number", "date": date(offset), "value": .int(stored)])
        }

        mutating func session(_ t: TrackerRef, _ offset: Int, _ hour: Double, _ minutes: Int, _ category: String) {
            let start = at(hour, day: offset)
            let end = start.addingTimeInterval(Double(minutes * 60))
            entry(t, end, ["trackerKind": "time", "date": .string(cal.dayKey(start)), "value": .int(minutes * 60),
                           "startedAt": iso(start), "endedAt": iso(end), "choice": .string(category)])
        }

        func occurrence(_ id: String, _ offset: Int, _ members: [TrackerRef], _ days: [String: Set<JSONValue>],
                        _ start: Double, _ finish: Double) -> OccurrenceRef? {
            let finished = at(finish, day: offset)
            guard finished <= now else { return nil }
            let date = date(offset)
            func uris(_ wasAnswered: Bool) -> JSONValue {
                .array(members.filter { (days[$0.uri]?.contains(date) ?? false) == wasAnswered }.map { .string($0.uri) })
            }
            return record(.checkin, "\(id)-\(jsString(date))-1", [
                "checkin": .string(id), "date": date, "n": 1, "answered": uris(true), "skipped": uris(false),
                "startedAt": iso(at(start, day: offset)), "finishedAt": iso(finished),
            ])
        }
    }
}
