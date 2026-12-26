// What a workout tracker gets from Apple Health (docs/ios/port/20-healthkit.md
// §7.6): of the workouts its window holds, which are shown on this device,
// which may be copied into it, and why the rest are neither. Pure: the store
// asks Apple Health, then this.
//
// ONE WORKOUT, ONE ROW. The same run may be in Apple Health twice (the Watch's
// and another app's), in a file already imported, and logged by hand. A row
// that is already there stands, and the workout only names it. Of two in Apple
// Health one is kept.
//
// A COPY IS MADE ONCE. One the person deleted is never made again, on this
// device: `HealthWorkoutLedger` remembers it.

import Foundation

/// Why a workout is neither shown nor copied.
public enum HealthWorkoutSkip: String, Sendable, Hashable, Codable {
    /// This app saved it to Apple Health.
    case ownWrite
    case otherSport
    /// It started before 1970, so it has no key.
    case noKey
    case noStart
    /// Before the day its tracker reads from, and not picked.
    case beforeWindow
    /// Another tracker holds it.
    case elsewhere
    /// This device copied it, and the row has been deleted since.
    case deletedHere
    /// It was matched with a row in an earlier pass.
    case sameAs
    /// It is a row that was already there.
    case matched
    /// Apple Health holds it twice, and the other one is kept.
    case duplicate
    /// None of its figures is a column the tracker has on.
    case noFigures
}

/// One row to write, if `HealthGate.publish` agrees to its day. Never a heart
/// rate (I-81).
public struct HealthWorkoutCopy: Sendable, Hashable {
    public var rkey: String
    /// The local day it started on.
    public var date: String
    public var startedAt: String
    public var endedAt: String?
    /// `Workout.importFields`: at least one.
    public var fields: [JSONValue]
    /// A record's `#route`.
    public var route: JSONObject?
    /// It started more than 48 hours ago.
    public var importBackfill: Bool

    public init(rkey: String, date: String, startedAt: String, endedAt: String?, fields: [JSONValue], route: JSONObject?,
                importBackfill: Bool) {
        self.rkey = rkey
        self.date = date
        self.startedAt = startedAt
        self.endedAt = endedAt
        self.fields = fields
        self.route = route
        self.importBackfill = importBackfill
    }
}

public struct HealthWorkoutPlan: Sendable, Hashable {
    /// The rows to show here, oldest first, each with its heart rate.
    public var overlay: [EntryRef] = []
    /// Oldest first.
    public var copies: [HealthWorkoutCopy] = []
    /// The rkeys of those whose route may still be on its way: only shown, for
    /// now.
    public var waiting: [String] = []
    /// The workouts found to be a row already there: rkey → the row's rkey.
    public var sameAs: [String: String] = [:]
    /// A stored row's rkey → the `hr` and `hrMax` cells Apple Health has for it.
    public var heartRate: [String: [JSONValue]] = [:]
    /// By the workout's uuid, as one may have no key. One this tracker already
    /// holds under its own key isn't here: it was copied.
    public var skipped: [String: HealthWorkoutSkip] = [:]

    public init() {}
}

extension HealthWorkouts {
    /// A route can reach Apple Health a little after its workout, so a workout
    /// without one is copied only this long after it ended.
    static let routeWait: Double = 15 * 60 * 1000

    /// The workouts whose route to ask for: those that would be shown, are new
    /// to this device's overlay, and aren't the same as one whose route is
    /// already here.
    ///
    /// - Parameters:
    ///   - routes: where the tracker's routes go now
    ///     (`WorkoutImport.readerRoutes`); nil asks for none.
    ///   - overlay: the rkeys whose route was asked for before.
    ///   - picked: the rkeys brought in from before the window.
    /// - Returns: their uuids, oldest first.
    public static func needsRoute(_ ws: [HealthWorkout], tracker: TrackerRef, routes: RouteVisibility?, rows: [EntryRef],
                                  held: [String: String], ledger: HealthWorkoutLedger.Entry, overlay: Set<String>, windowStart: String,
                                  picked: Set<String> = [], cal: JSCalendar) -> [String] {
        guard routes != nil else { return [] }
        let new = sorted(ws, tracker: tracker, rows: rows, held: held, ledger: ledger, windowStart: windowStart, picked: picked, now: nil,
                         cal: cal).new
            .filter { !$0.fields.isEmpty }
        let known = new.filter { $0.workout.route != nil }
        return new.filter { w in
            w.workout.route == nil && !overlay.contains(w.rkey) && !known.contains { $0.isSame(as: w, cal: cal) }
        }.map(\.workout.uuid)
    }

    /// What to do with the workouts of one tracker's window.
    ///
    /// - Parameters:
    ///   - ws: each with its route, where it has one.
    ///   - rows: the tracker's stored rows.
    ///   - held: every stored entry's rkey and its tracker (`heldEntryRkeys`).
    ///   - windowStart: the first local day the tracker reads.
    ///   - picked: the rkeys of the workouts from before it that were brought
    ///     in (26 §3.6).
    public static func plan(_ ws: [HealthWorkout], tracker: TrackerRef, routes: RouteVisibility?, rows: [EntryRef],
                            held: [String: String], ledger: HealthWorkoutLedger.Entry, windowStart: String,
                            picked: Set<String> = [], now: Date, cal: JSCalendar) -> HealthWorkoutPlan {
        let nowMs = Double(JSEpoch.ms(now))
        var (new, plan) = sorted(ws, tracker: tracker, rows: rows, held: held, ledger: ledger, windowStart: windowStart, picked: picked, now: nowMs,
                                 cal: cal)
        for i in new.indices where routes == nil { new[i].workout.route = nil }

        for w in kept(new, picked: picked, skipped: &plan.skipped, cal: cal) {
            guard !w.fields.isEmpty else {
                plan.skipped[w.workout.uuid] = .noFigures
                continue
            }
            plan.overlay.append(row(w, of: tracker))
            // Its heart rate and nothing else: there is no row to write.
            let fields = Workout.importFields(tracker, copySummary(w.workout.summary))
            guard !fields.isEmpty else { continue }
            if routes != nil, w.workout.route == nil, nowMs - w.endMs(cal) < routeWait {
                plan.waiting.append(w.rkey)
                continue
            }
            plan.copies.append(HealthWorkoutCopy(rkey: w.rkey, date: w.times.date, startedAt: w.times.startedAt, endedAt: w.times.endedAt,
                                                 fields: fields, route: w.workout.route, importBackfill: w.times.backfill))
        }
        return plan
    }

    /// The `hr` and `hrMax` cells among a row's.
    static func heartRate(in fields: [JSONValue]) -> [JSONValue] {
        fields.filter { cell in [WorkoutKey.hr, .hrMax].contains { cell.objectValue?["key"] == .string($0.rawValue) } }
    }

    // MARK: Which are new

    /// A workout that no row of any tracker is.
    struct NewWorkout {
        var workout: HealthWorkout
        let rkey: String
        let times: ImportTimes
        let ms: Double
        /// All the columns it fills, heart rate among them.
        let fields: [JSONValue]

        func isSame(as other: NewWorkout, cal: JSCalendar) -> Bool {
            WorkoutRoute.sameWorkout(startedAtA: times.startedAt, distanceA: workout.summary.distance, startedAtB: other.times.startedAt,
                                     distanceB: other.workout.summary.distance, cal: cal)
        }

        func endMs(_ cal: JSCalendar) -> Double { JSDate.parseMs(times.endedAt, cal: cal) ?? ms }

        /// Of two of the same workout, is this the one to keep? The one that
        /// fills a column, then the one with a route, then with more columns,
        /// then the one that started first.
        func isKept(over other: NewWorkout) -> Bool {
            if fields.isEmpty != other.fields.isEmpty { return other.fields.isEmpty }
            if (workout.route != nil) != (other.workout.route != nil) { return workout.route != nil }
            if fields.count != other.fields.count { return fields.count > other.fields.count }
            if ms != other.ms { return ms < other.ms }
            // Two that start together have one key now and then: 1 in 1024.
            let (a, b) = rkey == other.rkey ? (workout.uuid, other.workout.uuid) : (rkey, other.rkey)
            return a.utf8.lexicographicallyPrecedes(b.utf8)
        }
    }

    /// The workouts no row is yet, oldest first, and what is said of the rest.
    static func sorted(_ ws: [HealthWorkout], tracker: TrackerRef, rows: [EntryRef], held: [String: String],
                       ledger: HealthWorkoutLedger.Entry, windowStart: String, picked: Set<String>, now: Double?,
                       cal: JSCalendar) -> (new: [NewWorkout], plan: HealthWorkoutPlan) {
        var plan = HealthWorkoutPlan(), new: [NewWorkout] = []
        let copied = Set(ledger.copied), sport = Workout.storedSportOf(tracker)
        let started = ws.map { (workout: $0, ms: JSDate.parseMs($0.startedAt, cal: cal) ?? -.infinity) }.sorted {
            $0.ms != $1.ms ? $0.ms < $1.ms : $0.workout.uuid.utf8.lexicographicallyPrecedes($1.workout.uuid.utf8)
        }
        var stored = StoredRows(rows, cal: cal)
        // A row logged by hand that a workout is already known to be isn't
        // another one of the same length that day.
        for (w, _) in started {
            guard let rkey = rkey(w, cal: cal), let row = ledger.sameAs[rkey] else { continue }
            stored.take(row, for: .init(w))
        }

        for (w, ms) in started {
            func skip(_ why: HealthWorkoutSkip) { plan.skipped[w.uuid] = why }
            /// It is this row, which gets its heart rate and nothing else.
            func isRow(_ row: String) {
                guard stored.holds(row) else { return }
                let cells = Workout.importFields(tracker, WorkoutSummary(hr: w.summary.hr, hrMax: w.summary.hrMax))
                if !cells.isEmpty, plan.heartRate[row] == nil { plan.heartRate[row] = cells }
            }
            if w.fromThisApp {
                skip(.ownWrite)
                continue
            }
            guard w.sport.rawValue == sport else {
                skip(.otherSport)
                continue
            }
            var summary = w.summary
            summary.startedAt = w.startedAt
            if let problem = WorkoutFile.importProblem(summary, cal: cal) {
                skip(problem == .noStart ? .noStart : .noFigures)
                continue
            }
            guard let rkey = rkey(w, cal: cal), let times = WorkoutRoute.importTimes(startedAt: w.startedAt, endedAt: w.endedAt, nowMs: now, cal: cal)
            else {
                skip(.noKey)
                continue
            }
            if Analytics.precedes(times.date, windowStart), !picked.contains(rkey) {
                skip(.beforeWindow)
            } else if let holder = held[rkey], !JSText.utf8Equal(holder, tracker.uri) {
                skip(.elsewhere)
            } else if held[rkey] != nil || stored.holds(rkey) {
                isRow(rkey)
            } else if copied.contains(rkey) {
                skip(.deletedHere)
            } else if let row = ledger.sameAs[rkey] {
                skip(.sameAs)
                isRow(row)
            } else if let row = stored.row(of: .init(w), ms: ms, date: times.date) {
                stored.take(row, for: .init(w))
                plan.sameAs[rkey] = row
                skip(.matched)
                isRow(row)
            } else {
                new.append(NewWorkout(workout: w, rkey: rkey, times: times, ms: ms, fields: Workout.importFields(tracker, w.summary)))
            }
        }
        return (new, plan)
    }

    /// One of each, oldest first. The best is kept before the rest are looked
    /// at, so what goes is always the same workout as one that stays: the
    /// first and last of three in a row needn't be the same as each other. One
    /// the person brought in comes before any other record of it.
    static func kept(_ new: [NewWorkout], picked: Set<String>, skipped: inout [String: HealthWorkoutSkip], cal: JSCalendar) -> [NewWorkout] {
        let reach = WorkoutRoute.sameWorkoutSeconds * 1000
        var out: [NewWorkout] = [], byTime: [Int: [NewWorkout]] = [:]
        func isBetter(_ a: NewWorkout, _ b: NewWorkout) -> Bool {
            let (first, second) = (isPicked(a), isPicked(b))
            return first == second ? a.isKept(over: b) : first
        }
        func isPicked(_ w: NewWorkout) -> Bool { picked.contains(w.rkey) && !w.fields.isEmpty }
        for w in new.sorted(by: isBetter) {
            let slot = Int((w.ms / reach).rounded(.down))
            if (slot - 1 ... slot + 1).contains(where: { byTime[$0]?.contains { $0.rkey == w.rkey || $0.isSame(as: w, cal: cal) } == true }) {
                skipped[w.workout.uuid] = .duplicate
            } else {
                byTime[slot, default: []].append(w)
                out.append(w)
            }
        }
        return out.sorted { $0.ms != $1.ms ? $0.ms < $1.ms : $0.rkey.utf8.lexicographicallyPrecedes($1.rkey.utf8) }
    }

    /// The row this device shows, under the key its copy would have.
    private static func row(_ w: NewWorkout, of tracker: TrackerRef) -> EntryRef {
        var fields: JSONObject = ["startedAt": .string(w.times.startedAt), "fields": .array(w.fields)]
        fields["endedAt"] = w.times.endedAt.map(JSONValue.string)
        fields["route"] = w.workout.route.map(JSONValue.object)
        let entry = TrackerCollection.entry.nsid, space = tracker.spaceURI
        let did = Permalinks.splitAtUri(tracker.uri)?.did ?? ""
        let uri = SpaceURI.buildRecord(spaceUri: space, authorDid: did, collection: entry, rkey: w.rkey)
            ?? buildAtUri(did: did, collection: entry, rkey: w.rkey)
        let value = HealthDerivation.record(.init(rkey: w.rkey, date: w.times.date, fields: fields), of: tracker)
        return EntryRef(uri: uri, rkey: w.rkey, cid: nil, collection: entry, space: space, value: value)
    }

    // MARK: Which row it is

    /// The tracker's rows, looked up by start and by day, so that a long
    /// history beside a long history never compares every pair.
    struct StoredRows {
        /// When a workout started and how far it went: what a row is told by.
        struct Mark {
            var startedAt: String
            var distance: Double?

            init(startedAt: String, distance: Double?) {
                self.startedAt = startedAt
                self.distance = distance
            }
            init(_ w: HealthWorkout) { self.init(startedAt: w.startedAt, distance: w.summary.distance) }
        }

        private var rkeys: Set<String> = []
        /// Those with a start, oldest first.
        private var started: [(ms: Double, rkey: String, shape: ImportRowShape)] = []
        /// Those logged by hand, by day.
        private var byHand: [String: [(rkey: String, shape: ImportRowShape)]] = [:]
        /// Rows logged by hand, and the workout each is.
        private var taken: [String: Mark] = [:]
        private let cal: JSCalendar

        init(_ rows: [EntryRef], cal: JSCalendar) {
            self.cal = cal
            for row in rows {
                rkeys.insert(row.rkey)
                let shape = WorkoutImport.rowShape(row)
                if let start = shape.startedAt {
                    if let ms = JSDate.parseMs(start, cal: cal) { started.append((ms, row.rkey, shape)) }
                } else if let day = shape.date {
                    byHand[day, default: []].append((row.rkey, shape))
                }
            }
            started.sort { $0.ms < $1.ms }
        }

        func holds(_ rkey: String) -> Bool { rkeys.contains(rkey) }

        mutating func take(_ rkey: String, for w: Mark) { if taken[rkey] == nil { taken[rkey] = w } }

        /// The rkey of the row that is this workout.
        func row(of w: Mark, ms: Double, date: String) -> String? {
            func isIt(_ shape: ImportRowShape) -> Bool {
                WorkoutImport.rowIsWorkout(shape, startedAt: w.startedAt, date: date, distance: w.distance, cal: cal)
            }
            let reach = WorkoutRoute.sameWorkoutSeconds * 1000
            var low = 0, high = started.count
            while low < high {
                let mid = (low + high) / 2
                if started[mid].ms < ms - reach { low = mid + 1 } else { high = mid }
            }
            while low < started.count, started[low].ms <= ms + reach {
                if isIt(started[low].shape) { return started[low].rkey }
                low += 1
            }
            return byHand[date]?.first { row in
                guard isIt(row.shape) else { return false }
                guard let other = taken[row.rkey] else { return true }
                return WorkoutRoute.sameWorkout(startedAtA: other.startedAt, distanceA: other.distance, startedAtB: w.startedAt,
                                                distanceB: w.distance, cal: cal)
            }?.rkey
        }
    }
}
