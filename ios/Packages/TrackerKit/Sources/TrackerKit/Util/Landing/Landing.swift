import Foundation

// utils/landingSample.js (05 §2.32.1): the landing page's sample week. Alex
// Rivera's week from the artboards, in the store's own record shapes, so
// the landing can run the board's own models over it. Nothing here is a
// picture of a week: it is a week.
//
// Everything is dated relative to `now`, and nothing is dated after it. The
// landing builds it at `moment(now)`, the Sunday evening on or before the
// visit, so the calendar week the models read is always whole.
//
// `LandingModel` (utils/landingModel.js), which draws this through the
// board's tiles, joins this file at 05 §4.2 step 6.

/// The sample account, as `buildLandingWeek` returns it.
public struct LandingWeek: Sendable, Hashable {
    /// The sample's DID (`LandingSample.weekDid`).
    public var did: String
    /// The ten trackers, in store order.
    public var trackers: [TrackerRef]
    /// Each tracker's entries by its URI, in the store's order (by date,
    /// then `createdAt`). Every tracker has a list, the project an empty one.
    public var entriesByTracker: [String: [EntryRef]]
    /// The check-in setup: Morning and Evening.
    public var checkins: CheckinsRef
    /// One occurrence for each check-in kept.
    public var checkinRecords: [OccurrenceRef]
    /// This device's times, by check-in id, as `state/checkinDevice.js`
    /// keeps them: `{ times, window, remind }`. Clock times live here only.
    public var device: JSONObject
    /// The local day of `now`.
    public var today: String

    public init(did: String, trackers: [TrackerRef], entriesByTracker: [String: [EntryRef]], checkins: CheckinsRef,
                checkinRecords: [OccurrenceRef], device: JSONObject, today: String) {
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
    /// LANDING_WEEK_DID: the sample account's DID, so nothing in the sample
    /// is mistaken for a real one.
    public static let weekDid = "did:plc:samplelanding"

    /// LANDING_TIME: the sample's hour and minute. The artboards' 20:20, ten
    /// minutes before the evening check-in asks.
    public static let time: (hour: Int, minute: Int) = (20, 20)

    /// landingMoment: the moment the sample is drawn at: the Sunday on or
    /// before `now` in `cal`'s zone, at 20:20. The same all week long; a
    /// Sunday visit before 20:20 gets that evening.
    public static func moment(_ now: Date, cal: JSCalendar) -> Date {
        let start = cal.startOfDay(now)
        let sunday = cal.parts(of: cal.addingDays(-cal.parts(of: start).weekday0, to: start))
        return cal.date(year: Double(sunday.year), month0: Double(sunday.month0), day: Double(sunday.day),
                        hour: Double(time.hour), minute: Double(time.minute))
    }

    /// buildLandingWeek: the sample account at `now`. Ten trackers (Water,
    /// Stretch, Mood, Run, Strength and Garden log in the evening check-in;
    /// Meditate and Weight in the morning one; Reading and Kitchen reno in
    /// none), two weeks of entries up to `now`, the check-ins record, this
    /// device's times and the occurrence records behind the evening's
    /// 23-day streak. Tonight's evening check-in has not happened; the
    /// morning one and today's water and reading fill in as the clock
    /// passes them. The same for the same `now` and zone.
    public static func buildWeek(_ now: Date, cal: JSCalendar) -> LandingWeek {
        var week = Builder(now: now, cal: cal)
        return week.build()
    }

    // MARK: The week's figures (verbatim)

    // By day offset back from today: index 1 is yesterday, 13 the furthest.
    private static let water: [Double] = [0, 8, 8, 6, 8, 7, 8, 7, 8, 7, 8, 6, 8, 7]
    private static let stretch: [Double] = [0, 1, 1, 1, 1, 1, 0, 1, 1, 1, 0, 1, 1, 1]
    private static let mood: [Double] = [0, 4, 4, 3, 2, 4, 3, 3, 4, 4, 2, 3, 4, 3]
    private static let run: [Int: Double] = [1: 6.1, 3: 8.0, 8: 5.2, 10: 8.4, 12: 6.0]
    // Offset 0 is today.
    private static let weight: [Double] = [71.4, 71.5, 71.6, 71.6, 71.7, 71.9, 71.8, 72.0, 71.9, 72.1, 72.0, 72.2, 72.1, 72.3]
    // Minutes read, by offset.
    private static let reading: [Int: Int] = [1: 80, 3: 30, 4: 55, 6: 40, 7: 45, 9: 35, 10: 50, 12: 25, 13: 60]
    private static let todayReading: [(hour: Double, minutes: Int, category: String)] = [(7.5, 25, "Fiction"), (12.5, 41, "Non-fiction")]
    private static let lifts: [Int: [(exercise: String, sets: Int, reps: Int, kg: Double)]] = [
        3: [("Squat", 5, 5, 80), ("Bench", 5, 5, 55)],
        6: [("Squat", 5, 5, 77.5), ("Row", 3, 8, 60)],
        10: [("Deadlift", 1, 5, 120)],
        13: [("Squat", 5, 5, 75), ("Press", 3, 5, 40)],
    ]
    private static let notes: [Int: String] = [
        3: "Garlic in, bed three. Mulched with the last of the straw.",
        5: "Lifted the last potatoes.",
        10: "Sowed winter lettuce under the cloche.",
    ]
    // Title, due in days from today, done.
    private static let steps: [(title: String, due: Int, done: Bool)] = [
        ("Demo", -97, true), ("Electrics", -76, true), ("Plumbing", -48, true), ("Cabinets in", -30, true), ("Worktop", -3, true),
        ("Splashback", 9, false), ("Paint", 21, false), ("Flooring", 31, false), ("Snag list", 41, false),
    ]
    // The evening check-in has been kept every evening this far back; the
    // morning one was set up two weeks ago.
    private static let eveningDays = 23
    private static let morningDays = 13

    // MARK: The builder

    private struct Builder {
        let now: Date
        let cal: JSCalendar
        let today: Date
        let created: String

        var trackers: [TrackerRef] = []
        var entriesByTracker: [String: [EntryRef]] = [:]
        var seq = 0

        init(now: Date, cal: JSCalendar) {
            self.now = now
            self.cal = cal
            today = cal.startOfDay(now)
            created = ISOTime.string(cal.addingDays(-90, to: today))
        }

        func uri(_ collection: String, _ rkey: String) -> String {
            "at://\(LandingSample.weekDid)/\(trackerNS).\(collection)/\(rkey)"
        }

        func day(_ offset: Int) -> Date {
            cal.addingDays(-offset, to: today)
        }

        /// `when <= now`, as two JS dates compare: by the whole millisecond.
        func landed(_ when: Date) -> Bool {
            JSTime.ms(when) <= JSTime.ms(now)
        }

        /// atHour: local midnight of `day`, then `hour` hours of wall clock
        /// on, to the millisecond (21.05 is 21:03:00). `setMilliseconds`
        /// counts on the local clock, so a day the clocks change keeps its
        /// wall times.
        func at(_ day: Date, _ hour: Double) -> Date {
            let p = cal.parts(of: cal.startOfDay(day))
            return cal.date(year: Double(p.year), month0: Double(p.month0), day: Double(p.day),
                            hour: Double(p.hour), minute: Double(p.minute), second: Double(p.second),
                            millisecond: jsRound(hour * 3600 * 1000))
        }

        mutating func track(_ substrate: Substrate, _ rkey: String, _ value: JSONObject) -> TrackerRef {
            var record: JSONObject = ["$type": .string(substrate.collection.nsid), "visibility": "public"]
            record.merge(value) { _, new in new }
            record["createdAt"] = .string(created)
            record["updatedAt"] = .string(created)
            let tracker = TrackerRef(uri: uri(substrate.rawValue, rkey), rkey: rkey, collection: substrate.collection.nsid, value: record)
            trackers.append(tracker)
            entriesByTracker[tracker.uri] = []
            return tracker
        }

        /// An entry lands only once it has happened: nothing is dated after now.
        mutating func entry(_ tracker: TrackerRef, _ when: Date, _ value: JSONObject) {
            guard landed(when) else { return }
            seq += 1
            let rkey = "week" + JSTime.padded(seq, 4)
            var record: JSONObject = [
                "$type": .string(TrackerCollection.entry.nsid), "tracker": .string(tracker.uri),
                "visibility": tracker.value["visibility"] ?? "public", "createdAt": .string(ISOTime.string(when)),
            ]
            record.merge(value) { _, new in new }
            entriesByTracker[tracker.uri, default: []].append(
                EntryRef(uri: uri("entry", rkey), rkey: rkey, collection: TrackerCollection.entry.nsid, value: record))
        }

        mutating func number(_ tracker: TrackerRef, _ offset: Int, _ hour: Double, _ real: Double) {
            let scaled = jsRound(real * Scale.pow10[tracker.tracker.effectiveScale])
            entry(tracker, at(day(offset), hour), [
                "trackerKind": "number", "date": .string(cal.dayKey(day(offset))), "value": scaled.json,
            ])
        }

        mutating func session(_ tracker: TrackerRef, _ offset: Int, _ hour: Double, _ minutes: Int, _ category: String) {
            let start = at(day(offset), hour)
            let end = JSTime.date(ms: JSTime.ms(start) + Double(minutes * 60 * 1000))
            entry(tracker, end, [
                "trackerKind": "time", "date": .string(cal.dayKey(start)), "value": .int(minutes * 60),
                "startedAt": .string(ISOTime.string(start)), "endedAt": .string(ISOTime.string(end)), "choice": .string(category),
            ])
        }

        mutating func build() -> LandingWeek {
            let daily: JSONValue = ["type": "streak", "cadence": ["frequency": "daily"]]
            let water = track(.number, "water", [
                "name": "Water", "prompt": "How many glasses of water today?", "inputMethod": "counter", "unit": "glasses", "scale": 0,
                "color": "slate",
                "goal": ["type": "reach", "basis": "value", "aggregation": "latest", "direction": "increase", "targetValue": 8,
                         "cadence": ["frequency": "daily"]],
            ])
            let stretch = track(.number, "stretch", [
                "name": "Stretch", "prompt": "Did you stretch today?", "inputMethod": "toggle", "scale": 0, "color": "moss", "goal": daily,
            ])
            let mood = track(.number, "mood", [
                "name": "Mood", "prompt": "How was today, overall?", "inputMethod": "rating", "scale": 0,
                "rating": ["min": 1, "max": 5, "labels": ["Awful", "Low", "Okay", "Good", "Great"]],
                "color": "plum", "visibility": "unlisted",
            ])
            let run = track(.number, "run", [
                "name": "Run", "prompt": "How far did you run?", "inputMethod": "value", "unit": "km", "scale": 1, "color": "brick",
                "presets": [
                    ["id": "easy", "label": "5 km", "value": 50, "op": "set"],
                    ["id": "long", "label": "10 km", "value": 100, "op": "set"],
                ],
                "goal": ["type": "reach", "basis": "value", "aggregation": "sum", "direction": "increase", "targetValue": 200,
                         "period": "week", "scope": "current", "cadence": ["frequency": "weekly"]],
            ])
            let strength = track(.dataset, "strength", [
                "name": "Strength", "prompt": "Did you train today?", "inputMethod": "form", "color": "kraft",
                "fields": [
                    ["key": "exercise", "label": "Exercise", "type": "text", "required": true],
                    ["key": "sets", "label": "Sets", "type": "number", "scale": 0],
                    ["key": "reps", "label": "Reps", "type": "number", "scale": 0],
                    ["key": "weight", "label": "Weight", "type": "number", "unit": "kg", "scale": 1],
                ],
                "rollups": [["key": "volume", "label": "Volume", "expr": "sets * reps * weight", "unit": "kg", "scale": 0]],
                "goal": ["type": "streak", "basis": "count", "cadence": ["frequency": "weekly", "timesPerPeriod": 3]],
            ])
            let garden = track(.list, "garden", [
                "name": "Garden log", "prompt": "Anything from the garden today?", "inputMethod": "note", "color": "mustard",
            ])
            let meditate = track(.number, "meditate", [
                "name": "Meditate", "prompt": "Did you meditate this morning?", "inputMethod": "toggle", "scale": 0, "color": "moss",
                "goal": daily,
            ])
            let weight = track(.number, "weight", [
                "name": "Weight", "prompt": "What did you weigh this morning?", "inputMethod": "value", "unit": "kg", "scale": 1,
            ])
            let reading = track(.time, "reading", [
                "name": "Reading", "prompt": "How long did you read?", "inputMethod": "clock", "categories": ["Fiction", "Non-fiction"],
                "color": "mustard",
            ])
            let milestones = LandingSample.steps.enumerated().map { index, step -> JSONValue in
                let due = ISOTime.string(at(cal.addingDays(step.due, to: today), 12.5))
                var milestone: JSONObject = [
                    "id": .string("step\(index + 1)"), "title": .string(step.title), "order": .int(index), "weight": 1,
                    "dueDate": .string(due), "done": .bool(step.done),
                ]
                if step.done { milestone["doneAt"] = .string(due) }
                return .object(milestone)
            }
            _ = track(.project, "kitchen", [
                "name": "Kitchen reno", "color": "kraft",
                "startDate": .string(ISOTime.string(cal.addingDays(-99, to: today))),
                "targetDate": .string(ISOTime.string(cal.addingDays(41, to: today))),
                "milestones": .array(milestones),
            ])

            for offset in stride(from: 13, through: 1, by: -1) {
                number(water, offset, 21.0, LandingSample.water[offset])
                number(stretch, offset, 21.02, LandingSample.stretch[offset])
                number(mood, offset, 21.03, LandingSample.mood[offset])
                if let km = LandingSample.run[offset] { number(run, offset, 21.04, km) }
                number(meditate, offset, 7.2, 1)
                number(weight, offset, 7.08, LandingSample.weight[offset])
                for (k, lift) in (LandingSample.lifts[offset] ?? []).enumerated() {
                    let fields: JSONValue = [
                        ["key": "exercise", "text": .string(lift.exercise)],
                        ["key": "sets", "value": .int(lift.sets)],
                        ["key": "reps", "value": .int(lift.reps)],
                        ["key": "weight", "value": jsRound(lift.kg * 10).json],
                    ]
                    entry(strength, at(day(offset), 21.05 + Double(k) * 0.01), [
                        "trackerKind": "dataset", "date": .string(cal.dayKey(day(offset))), "fields": fields,
                    ])
                }
                if let note = LandingSample.notes[offset] {
                    entry(garden, at(day(offset), 21.1), [
                        "trackerKind": "list", "date": .string(cal.dayKey(day(offset))), "value": 1, "note": .string(note),
                    ])
                }
                if let minutes = LandingSample.reading[offset] {
                    session(reading, offset, 22, minutes, offset % 3 != 0 ? "Fiction" : "Non-fiction")
                }
            }

            // Today: the morning check-in, water through the day (one glass
            // by 08:00, then one every two hours, five at most before the
            // evening asks), reading at breakfast and lunch.
            number(weight, 0, 7.08, LandingSample.weight[0])
            number(meditate, 0, 7.2, 1)
            let clock = cal.parts(of: now)
            let hours = Double(clock.hour) + Double(clock.minute) / 60
            let glasses = max(0, min(5, ((hours - 8) / 2).rounded(.down) + 1))
            if glasses > 0 { number(water, 0, 8 + (glasses - 1) * 2, glasses) }
            for read in LandingSample.todayReading { session(reading, 0, read.hour, read.minutes, read.category) }

            for (uri, list) in entriesByTracker { entriesByTracker[uri] = list.stableSorted(by: byEntryTime) }

            let evening = [water, stretch, mood, run, strength, garden]
            let morning = [meditate, weight]
            func checkin(_ id: String, _ name: String, _ members: [TrackerRef]) -> JSONValue {
                ["id": .string(id), "name": .string(name), "trackers": .array(members.map { .string($0.uri) }),
                 "schedule": ["kind": "times", "count": 1]]
            }
            let checkins = CheckinsRef(
                uri: uri("checkins", singletonRkey), rkey: singletonRkey, collection: TrackerCollection.checkins.nsid,
                value: [
                    "$type": .string(TrackerCollection.checkins.nsid),
                    "checkins": [checkin("morning", "Morning", morning), checkin("evening", "Evening", evening)],
                    "createdAt": .string(created), "updatedAt": .string(created),
                ])
            let device: JSONObject = [
                "morning": ["times": ["07:00"], "window": .null, "remind": false],
                "evening": ["times": ["20:30"], "window": .null, "remind": false],
            ]

            // One occurrence for each check-in kept: a tracker with an entry
            // that day was answered, one without was a real "no" (skipped).
            var records: [OccurrenceRef] = []
            func occurrence(_ id: String, _ offset: Int, _ members: [TrackerRef], _ startHour: Double, _ finishHour: Double) {
                let finished = at(day(offset), finishHour)
                guard landed(finished) else { return }
                let date = cal.dayKey(day(offset))
                var answered: [JSONValue] = []
                var skipped: [JSONValue] = []
                for member in members {
                    let logged = (entriesByTracker[member.uri] ?? []).contains { $0.value["date"] == .string(date) }
                    if logged { answered.append(.string(member.uri)) } else { skipped.append(.string(member.uri)) }
                }
                let rkey = "\(id)-\(date)-1"
                records.append(OccurrenceRef(
                    uri: uri("checkin", rkey), rkey: rkey, collection: TrackerCollection.checkin.nsid,
                    value: [
                        "$type": .string(TrackerCollection.checkin.nsid), "checkin": .string(id), "date": .string(date), "n": 1,
                        "answered": .array(answered), "skipped": .array(skipped),
                        "startedAt": .string(ISOTime.string(at(day(offset), startHour))), "finishedAt": .string(ISOTime.string(finished)),
                    ]))
            }
            for offset in stride(from: LandingSample.eveningDays, through: 1, by: -1) { occurrence("evening", offset, evening, 20.98, 21.15) }
            for offset in stride(from: LandingSample.morningDays, through: 0, by: -1) { occurrence("morning", offset, morning, 7.05, 7.2) }

            return LandingWeek(did: LandingSample.weekDid, trackers: trackers, entriesByTracker: entriesByTracker, checkins: checkins,
                               checkinRecords: records, device: device, today: cal.dayKey(now))
        }
    }
}
