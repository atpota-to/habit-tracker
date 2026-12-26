// The workouts from before a tracker's start (docs/ios/port/
// 26-health-history.md §3.4, §3.6): what the step lists, and how a row shown
// here stays one row, and goes with its workout.
//
// THE SAME CHECKS AS A COPY. What is offered goes through `HealthWorkouts`'
// own order of them, so nothing is listed that couldn't come in, and what
// can't be ticked says why.

import Foundation

extension HealthPast {
    /// What a workout is listed under when another tracker of no name holds it,
    /// as an import says it.
    private static let unnamed = "another tracker"

    /// The workouts before `start` that the step lists, newest first.
    ///
    /// - Parameters:
    ///   - rows: the tracker's stored entries only. One brought in and shown on
    ///     this device alone is still offered.
    ///   - held: every stored entry's rkey and its tracker (`heldEntryRkeys`).
    ///   - picked: the rkeys brought in before.
    public static func workouts(_ found: [HealthWorkout], tracker: TrackerRef, start: String, rows: [EntryRef], held: [String: String],
                                ledger: HealthWorkoutLedger.Entry, picked: Set<String>, trackerNames: [String: String], now: Date,
                                dates: Dates, viewer: UnitsViewer) -> [HealthPastWorkout] {
        let cal = dates.cal
        var (new, plan) = HealthWorkouts.sorted(found, tracker: tracker, rows: rows, held: held, ledger: ledger, windowStart: "", picked: picked,
                                                now: Double(JSEpoch.ms(now)), cal: cal)
        let own = HealthWorkouts.StoredRows(rows, cal: cal)
        let unlisted = Set(new.map(\.workout.uuid))
        var lines: [Line] = []

        // Those that can't come in. Two records of one row are one line, under
        // the row's own key if either has it.
        var byRow: [String: Int] = [:]
        for w in found where !unlisted.contains(w.uuid) {
            guard let rkey = HealthWorkouts.rkey(w, cal: cal), let standing = standing(plan.skipped[w.uuid], of: rkey),
                  let line = Line(w, rkey, standing.is, cal: cal) else { continue }
            guard let row = standing.row else {
                lines.append(line)
                continue
            }
            if let i = byRow[row] {
                if (rank(line.rkey, row), lines[i].ms) < (rank(lines[i].rkey, row), line.ms) { lines[i] = line }
            } else {
                byRow[row] = lines.count
                lines.append(line)
            }
        }
        // Another record of one of those doesn't bring it in, or say again that
        // it was deleted.
        var bySlot: [Int: [Line]] = [:]
        func isListed(_ w: HealthWorkout, _ ms: Double) -> Bool {
            (slot(ms) - 1 ... slot(ms) + 1).contains { bySlot[$0]?.contains { $0.isSame(as: w, cal: cal) } == true }
        }
        let gone = lines.filter { $0.standing == .deletedHere }
        lines.removeAll { $0.standing == .deletedHere }
        for line in lines { bySlot[slot(line.ms), default: []].append(line) }
        for line in gone where !isListed(line.workout, line.ms) {
            bySlot[slot(line.ms), default: []].append(line)
            lines.append(line)
        }
        new.removeAll { isListed($0.workout, $0.ms) }
        lines += HealthWorkouts.kept(new, picked: picked, skipped: &plan.skipped, cal: cal).filter { !$0.fields.isEmpty }
            .compactMap { Line($0.workout, $0.rkey, .offered, cal: cal) }

        lines = lines.filter { Analytics.precedes($0.date, start) }.sorted {
            $0.ms != $1.ms ? $0.ms > $1.ms : $0.rkey.utf8.lexicographicallyPrecedes($1.rkey.utf8)
        }
        let perDay = Dictionary(lines.map { ($0.date, 1) }, uniquingKeysWith: +)
        return lines.map { line in
            // As the import sheet has it: two of one day are told apart by when they started.
            let day = TrackerPage.dayWords(line.date, now: now, cal: cal)
            let label = perDay[line.date, default: 0] > 1 ? "\(day), \(dates.hhmm(JSEpoch.date(ms: Int(line.ms))))" : day
            let fields = Workout.importFields(tracker, line.workout.summary)
            return HealthPastWorkout(rkey: line.rkey, date: line.date, label: label,
                                     figure: Workout.rowReading(tracker, fields: fields, viewer: viewer)?.text ?? "", standing: line.standing)
        }

        /// What the row says of one that isn't new, and the stored row it is;
        /// nil for one that isn't listed.
        func standing(_ skip: HealthWorkoutSkip?, of rkey: String) -> (is: HealthPastWorkout.Standing, row: String?)? {
            switch skip {
            case nil: return (.here, rkey)
            case .matched: return (.here, plan.sameAs[rkey])
            case .sameAs:
                // Its row was logged by hand, and may have been deleted since.
                guard let row = ledger.sameAs[rkey], own.holds(row) else { return (.deletedHere, nil) }
                return (.here, row)
            case .deletedHere: return (.deletedHere, nil)
            case .elsewhere:
                let name = JSText.trim(held[rkey].flatMap { trackerNames[$0] } ?? "")
                return (.elsewhere(name.isEmpty ? unnamed : name), nil)
            case .ownWrite, .otherSport, .noKey, .noStart, .noFigures, .duplicate, .beforeWindow: return nil
            }
        }
        /// Which of a row's records stands for it: its own, then one brought in.
        func rank(_ rkey: String, _ row: String) -> Int { rkey == row ? 0 : picked.contains(rkey) ? 1 : 2 }
    }

    /// One listed, before its words.
    private struct Line {
        var workout: HealthWorkout
        var rkey: String
        var standing: HealthPastWorkout.Standing
        var ms: Double
        var date: String

        /// nil without a start.
        init?(_ workout: HealthWorkout, _ rkey: String, _ standing: HealthPastWorkout.Standing, cal: JSCalendar) {
            guard let ms = JSDate.parseMs(workout.startedAt, cal: cal) else { return nil }
            self.workout = workout
            self.rkey = rkey
            self.standing = standing
            self.ms = ms
            date = cal.dayKey(JSEpoch.date(ms: Int(ms)))
        }

        func isSame(as other: HealthWorkout, cal: JSCalendar) -> Bool {
            WorkoutRoute.sameWorkout(startedAtA: workout.startedAt, distanceA: workout.summary.distance, startedAtB: other.startedAt,
                                     distanceB: other.summary.distance, cal: cal)
        }
    }

    /// Two that are the same workout are in one slot, or in two side by side.
    private static func slot(_ ms: Double) -> Int { Int((ms / (WorkoutRoute.sameWorkoutSeconds * 1000)).rounded(.down)) }

    // MARK: Rows shown here (§3.6)

    /// Rows shown only on this device that a stored row now is, from an import
    /// or a hand log: rkey → that row's rkey, for `HealthWorkoutLedger`'s
    /// `sameAs`. One logged by hand is one workout, the first of its length
    /// that day.
    ///
    /// - Parameters:
    ///   - rows: the tracker's stored entries.
    ///   - known: `sameAs` as it is, so a row that is a workout already isn't
    ///     another one of the same length that day.
    public static func pairs(_ shown: [EntryRef], rows: [EntryRef], known: [String: String], cal: JSCalendar) -> [String: String] {
        guard !shown.isEmpty, !rows.isEmpty else { return [:] }
        var stored = HealthWorkouts.StoredRows(rows, cal: cal), out: [String: String] = [:]
        for (rkey, row) in known.sorted(by: { $0.key.utf8.lexicographicallyPrecedes($1.key.utf8) }) {
            guard let start = startMs(of: rkey).flatMap(ISOTime.string(ms:)) else { continue }
            stored.take(row, for: .init(startedAt: start, distance: nil))
        }
        for row in shown.inEntryOrder() where known[row.rkey] == nil && !stored.holds(row.rkey) {
            let shape = WorkoutImport.rowShape(row)
            guard let start = shape.startedAt, let day = shape.date, let ms = JSDate.parseMs(start, cal: cal) else { continue }
            let mark = HealthWorkouts.StoredRows.Mark(startedAt: start, distance: shape.distance)
            guard let same = stored.row(of: mark, ms: ms, date: day) else { continue }
            stored.take(same, for: mark)
            out[row.rkey] = same
        }
        return out
    }

    /// When the workout under this key started.
    private static func startMs(of rkey: String) -> Double? { TID.micros(of: rkey).map { Double($0 / 1000) } }

    /// The rows shown here that a workout deleted from Apple Health may have
    /// made, by rkey. A key holds when its workout started and ten bits of its
    /// uuid, so one uuid fits about one row in a thousand that isn't its own:
    /// only Apple Health, asked for the workouts of each one's day, can say
    /// which has gone.
    public static func maybeGone(_ shown: [EntryRef], deleted uuids: Set<String>, cal: JSCalendar) -> Set<String> {
        let clocks = Dictionary(grouping: uuids) { Int(WorkoutRoute.hash32(HealthWorkouts.sourceID($0)) & 0x3ff) }
        return Set(shown.lazy.filter { row in
            guard let clock = TID.parts(of: row.rkey)?.clockId, let uuid = clocks[clock]?.first else { return false }
            return WorkoutRoute.importRkey(HealthWorkouts.sourceID(uuid), startedAt: row.value["startedAt"]?.stringValue, cal: cal) == row.rkey
        }.map(\.rkey))
    }
}
