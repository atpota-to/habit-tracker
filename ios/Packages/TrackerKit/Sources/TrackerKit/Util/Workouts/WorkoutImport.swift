// Import from a file: what the import sheet lists and writes.
// `src/utils/workoutImport.js` (docs/ios/port/09-utils-workouts-routes.md
// §2.6, §3.7).
//
// `WorkoutFileReader` reads the files into previews; `importCandidates`
// lists them (a line per workout, newest first, with the one note it needs
// and whether it starts ticked; a line per file or workout that can't be
// imported); `importRows` turns the ticked ones into the store's input;
// `TrackerStore.importWorkouts` writes them. Nothing here holds a point.
//
// "Already here" is a hint read from what this device holds, never proof
// that a workout is new: importing one again upserts the same rkey. Another
// source of the same workout (a FIT of a GPX already imported, a run logged
// by hand, a re-export chosen beside its original) has another rkey, so it
// starts unticked with its note rather than being written twice.
//
// Apple Health's copies use `readerRoutes`, `rowShape`, `rowIsWorkout` and
// `importRows(_:previews:cal:)` too, so both write the same row (C-185).

import Foundation

/// Where a workout found in a file already is.
public enum ImportAlready: String, Sendable, Hashable {
    /// This tracker holds it, or a row of it is the same workout.
    case here
    /// Another tracker holds it: never written here.
    case elsewhere
    /// The same workout is listed above it, from another file.
    case listed
}

/// One workout found, as the sheet lists it.
public struct ImportCandidate: Sendable, Hashable, Identifiable {
    /// The rkey it would be written under.
    public var id: String
    public var fileName: String
    /// The local day of the start.
    public var date: String
    /// "Today", "Thu 15".
    public var day: String
    /// The start's local time, "08:00".
    public var time: String
    /// `day`, with the time when two found share it: "Thu 15, 07:30".
    public var label: String
    /// Its row's line in the file's sport; "" when none.
    public var figure: String
    public var note: String?
    public var already: ImportAlready?
    /// Whether it starts ticked; the person's own ticks are `WorkoutImportState`'s.
    public var checked: Bool
    /// Already in another tracker.
    public var disabled: Bool
    public var summary: WorkoutSummary
    public var startedAt: String
    public var endedAt: String?
    /// The other tracker's name, only with `.elsewhere`.
    public var elsewhereName: String?
    /// `{ polyline, trimmed? }`, as the preview carried it.
    public var route: RouteValue?
    /// Set with `route`: "Route of the run today, 10.2 km".
    public var routeLabel: String?

    public init(id: String, fileName: String, date: String, day: String, time: String, label: String, figure: String,
                note: String? = nil, already: ImportAlready? = nil, checked: Bool = true, disabled: Bool = false,
                summary: WorkoutSummary, startedAt: String, endedAt: String? = nil, elsewhereName: String? = nil,
                route: RouteValue? = nil, routeLabel: String? = nil) {
        self.id = id
        self.fileName = fileName
        self.date = date
        self.day = day
        self.time = time
        self.label = label
        self.figure = figure
        self.note = note
        self.already = already
        self.checked = checked
        self.disabled = disabled
        self.summary = summary
        self.startedAt = startedAt
        self.endedAt = endedAt
        self.elsewhereName = elsewhereName
        self.route = route
        self.routeLabel = routeLabel
    }
}

/// What the files hold: the workouts found, newest first, and the lines for
/// what can't be imported, in file order.
public struct ImportCandidates: Sendable, Hashable {
    public var found: [ImportCandidate]
    public var problems: [String]

    public init(found: [ImportCandidate] = [], problems: [String] = []) {
        self.found = found
        self.problems = problems
    }
}

/// The sheet's one privacy sentence.
public struct ImportPrivacyNote: Sendable, Hashable {
    /// `note` is a plain line, no icon.
    public enum Kind: String, Sendable, Hashable { case `public`, space, note }
    public var kind: Kind
    public var text: String
    /// `SpaceCopy.notEncrypted`, always shown beside a `.space` note.
    public var notEncrypted: String?

    public init(kind: Kind, text: String, notEncrypted: String? = nil) {
        self.kind = kind
        self.text = text
        self.notEncrypted = notEncrypted
    }
}

/// A row the tracker holds, as an import compares it.
public struct ImportRowShape: Sendable, Hashable {
    /// nil for a row logged by hand, which asks no start.
    public var startedAt: String?
    public var date: String?
    /// Metres.
    public var distance: Double?

    public init(startedAt: String?, date: String?, distance: Double?) {
        self.startedAt = startedAt
        self.date = date
        self.distance = distance
    }
}

public enum WorkoutImport {
    // MARK: The words

    /// `IMPORT_DESCRIPTION`: what the sheet takes.
    public static let description = "GPX or FIT files, several at once."
    /// `IMPORT_WAITING_WORDS`: while routes wait for the private space (the commit waits too).
    public static let waitingWords = "Waiting for your private space."
    /// `IMPORT_NOTHING_WORDS`: when the store wrote nothing.
    public static let nothingWords = "Nothing was imported. Try again."

    /// The sheet's title: "Import runs" ("Import workouts" for a sport the app doesn't know).
    public static func importTitle(_ t: TrackerRef?) -> String {
        "Import \(Workout.sportEntry(of: t).plural)"
    }

    /// The list's legend: "2 runs found". It counts in the neutral noun when
    /// any of them is another sport, or names one the app doesn't know, so
    /// the count is never false: "3 workouts found" over two runs and a ride.
    public static func foundWords(_ found: [ImportCandidate], _ t: TrackerRef?, locale: Locale) -> String {
        let mixed = found.contains { Workout.importSportLine(t, $0.summary) != nil }
        return "\(Workout.countWords(Double(found.count), mixed ? Workout.fallback : Workout.sportEntry(of: t), locale: locale)) found"
    }

    /// The legend of a bare count, in the tracker's sport.
    public static func foundWords(count: Double?, _ t: TrackerRef?, locale: Locale) -> String {
        "\(Workout.countWords(count, Workout.sportEntry(of: t), locale: locale)) found"
    }

    /// The commit button: "Import 2 runs", or the title with none ticked.
    public static func commitWords(_ k: Int, _ t: TrackerRef?, locale: Locale) -> String {
        k > 0 ? "Import \(Workout.countWords(Double(k), Workout.sportEntry(of: t), locale: locale))" : importTitle(t)
    }

    /// While files are read: "Reading 1 file", "Reading 3 files".
    public static func readingWords(_ n: Int) -> String {
        n > 1 ? "Reading \(n) files" : "Reading 1 file"
    }

    /// The toast once they are written: "Imported 2 runs".
    public static func importedWords(_ k: Int, _ t: TrackerRef?, locale: Locale) -> String {
        "Imported \(Workout.countWords(Double(k), Workout.sportEntry(of: t), locale: locale))"
    }

    /// The chooser: "Choose files", then "Choose more files".
    public static func chooseWords(_ hasFiles: Bool) -> String {
        hasFiles ? "Choose more files" : "Choose files"
    }

    /// The line for the workouts of one file that can't be imported:
    /// "Couldn’t import 2 workouts in rides.fit: they have no distance or
    /// time." nil reads as no figures (C-179).
    public static func workoutProblemLine(name: String?, problem: ImportProblem?, count: Int = 1) -> String {
        let trimmed = JSText.trim(name ?? "")
        let who = trimmed.isEmpty ? "this file" : trimmed
        let lacks = problem == .noStart ? "start time" : "distance or time"
        return count > 1
            ? "Couldn’t import \(count) workouts in \(who): they have no \(lacks)."
            : "Couldn’t import a workout in \(who): it has no \(lacks)."
    }

    /// The sheet's one privacy sentence, from where the store would write
    /// routes now; nil with routes off or in a space, where none is written.
    public static func importPrivacyNote(_ writeState: RouteWriteState?, viewer: UnitsViewer) -> ImportPrivacyNote? {
        switch writeState {
        case .public: ImportPrivacyNote(kind: .public, text: TrackerForm.routePublicWords(system: viewer.system, locale: viewer.locale))
        case .private: ImportPrivacyNote(kind: .space, text: "Routes are kept in your private space.",
                                         notEncrypted: SpaceCopy.notEncrypted)
        case .unavailable: ImportPrivacyNote(kind: .note, text: TrackerForm.routesUnavailableNote)
        case .loading: ImportPrivacyNote(kind: .note, text: waitingWords)
        case nil: nil
        }
    }

    /// The note as one string, the not-encrypted sentence after a private one.
    public static func importPrivacyLine(_ writeState: RouteWriteState?, viewer: UnitsViewer) -> String? {
        importPrivacyNote(writeState, viewer: viewer).map { note in
            note.notEncrypted.map { "\(note.text) \($0)" } ?? note.text
        }
    }

    // MARK: The match

    /// The route the reader is asked to put in each preview: the tracker's
    /// routes in effect, none where a private route can't be saved on this
    /// device (the hook's `routes`).
    public static func readerRoutes(_ t: TrackerRef?, writeState: RouteWriteState?) -> RouteVisibility? {
        writeState == .unavailable ? nil : FieldPrivacy.routeVisibility(t)
    }

    /// A workout's row as the match reads it. A blank start or day is none.
    public static func rowShape(_ row: EntryRef) -> ImportRowShape {
        let date: String? = if case .string(let day)? = row.value["date"], !day.isEmpty { day } else { nil }
        return ImportRowShape(startedAt: Analytics.truthyString(row.value["startedAt"]), date: date,
                              distance: Workout.rowDistance(fields: row.value["fields"]?.arrayValue ?? []))
    }

    /// Is a row this workout? One with a start: `WorkoutRoute.sameWorkout`
    /// (within 60 s and 2 %). One logged by hand: the same local day and a
    /// distance within 2 %, so one without a distance never is.
    public static func rowIsWorkout(_ shape: ImportRowShape, startedAt: String, date: String, distance: Double?,
                                    cal: JSCalendar) -> Bool {
        if let started = shape.startedAt, !started.isEmpty {
            return WorkoutRoute.sameWorkout(startedAtA: started, distanceA: shape.distance, startedAtB: startedAt,
                                            distanceB: distance, cal: cal)
        }
        guard let day = shape.date, !day.isEmpty, day == date else { return false }
        return WorkoutRoute.sameDistance(shape.distance, distance)
    }

    /// This tracker's rows, looked up by start and by day, so a workout is
    /// compared only with the rows it could be: a long history imported
    /// beside a long history never compares every pair.
    private struct HeldRows {
        private var rkeys: Set<String> = []
        /// The rows with a start that reads, oldest first.
        private var started: [(ms: Double, shape: ImportRowShape)] = []
        /// The rows logged by hand, by day.
        private var byHand: [String: [ImportRowShape]] = [:]
        private let cal: JSCalendar

        init(_ rows: [EntryRef], cal: JSCalendar) {
            self.cal = cal
            for row in rows {
                rkeys.insert(row.rkey)
                let shape = WorkoutImport.rowShape(row)
                if let start = shape.startedAt {
                    if let ms = JSDate.parseMs(start, cal: cal) { started.append((ms, shape)) }
                } else if let day = shape.date {
                    byHand[day, default: []].append(shape)
                }
            }
            started.sort { $0.ms < $1.ms }
        }

        func hold(rkey: String, ms: Double, startedAt: String, date: String, distance: Double?) -> Bool {
            if rkeys.contains(rkey) { return true }
            func same(_ shape: ImportRowShape) -> Bool {
                WorkoutImport.rowIsWorkout(shape, startedAt: startedAt, date: date, distance: distance, cal: cal)
            }
            if byHand[date]?.contains(where: same) == true { return true }
            // The rows starting within the match's reach of it.
            let reach = WorkoutRoute.sameWorkoutSeconds * 1000
            var low = 0
            var high = started.count
            while low < high {
                let mid = (low + high) / 2
                if started[mid].ms < ms - reach { low = mid + 1 } else { high = mid }
            }
            while low < started.count, started[low].ms <= ms + reach {
                if same(started[low].shape) { return true }
                low += 1
            }
            return false
        }
    }

    // MARK: The list

    /// The workouts the files hold, as the sheet lists them, newest first
    /// (two that start together keep file order). `held` is the store's
    /// `heldEntryRkeys` (`[rkey: tracker URI]`), `rows` this tracker's rows as
    /// the store holds them, `trackerNames` the trackers' names by URI.
    ///
    /// A row has one note: "Already in Cycling." (another tracker holds it:
    /// disabled), else its sport's ("This is a ride."), else "Already here.",
    /// else "Also in pauses.gpx." (the same workout is listed above it from
    /// that file). One with a note, or listed twice, starts unticked. A
    /// workout found again under one key (the same file chosen twice) is
    /// listed once.
    public static func importCandidates(_ t: TrackerRef?, _ files: [WorkoutFileResult], held: [String: String],
                                        rows: [EntryRef], trackerNames: [String: String], now: Date, dates: Dates,
                                        viewer: UnitsViewer) -> ImportCandidates {
        guard let t, Workout.isWorkout(t) else { return ImportCandidates() }
        let cal = dates.cal
        var problems: [String] = []
        var listed: [(item: ImportCandidate, ms: Double)] = []
        var seen: Set<String> = []
        lazy var own = HeldRows(rows, cal: cal)

        for file in files {
            let name = JSText.trim(file.name)
            let previews: [WorkoutPreview]
            switch file.outcome {
            case .problem(let problem):
                problems.append(WorkoutFile.problemLine(name: name, problem: problem))
                continue
            case .workouts(let found): previews = found
            }
            // What this file holds that can't be imported, each reason where it was first met.
            var cant: [(problem: ImportProblem, count: Int)] = []
            for preview in previews {
                let summary = preview.summary
                guard preview.problem == nil, let rkey = preview.rkey, !rkey.isEmpty,
                      let times = WorkoutRoute.importTimes(startedAt: summary.startedAt, endedAt: summary.endedAt,
                                                           nowMs: nil, cal: cal),
                      let ms = JSDate.parseMs(times.startedAt, cal: cal)
                else {
                    let problem = preview.problem ?? .noStart
                    if let i = cant.firstIndex(where: { $0.problem == problem }) {
                        cant[i].count += 1
                    } else {
                        cant.append((problem, 1))
                    }
                    continue
                }
                guard seen.insert(rkey).inserted else { continue }
                var item = candidate(t, preview, rkey: rkey, times: times, fileName: name, now: now, dates: dates,
                                     viewer: viewer)
                if let holder = held[rkey], !holder.isEmpty, holder != t.uri {
                    let other = JSText.trim(trackerNames[holder] ?? "")
                    let otherName = other.isEmpty ? "another tracker" : other
                    item.already = .elsewhere
                    item.elsewhereName = otherName
                    item.disabled = true
                    item.note = "Already in \(otherName)."
                } else {
                    if held[rkey] == t.uri || own.hold(rkey: rkey, ms: ms, startedAt: times.startedAt, date: times.date,
                                                       distance: summary.distance) {
                        item.already = .here
                    }
                    item.note = Workout.importSportLine(t, summary) ?? (item.already == .here ? "Already here." : nil)
                }
                item.checked = item.note == nil
                listed.append((item, ms))
            }
            for (problem, count) in cant {
                problems.append(workoutProblemLine(name: name, problem: problem, count: count))
            }
        }

        listed = listed.stableSorted { $0.ms > $1.ms }
        noteTwins(&listed, cal: cal)

        // Two found on one day are told apart by their start.
        var perDay: [String: Int] = [:]
        for (item, _) in listed { perDay[item.date, default: 0] += 1 }
        let found = listed.map { item, _ in
            var item = item
            if perDay[item.date, default: 0] > 1, !item.time.isEmpty { item.label = "\(item.day), \(item.time)" }
            return item
        }
        return ImportCandidates(found: found, problems: problems)
    }

    /// A workout's line before its note: its day, its figure and its route
    /// in the file's sport when the app knows it, so a ride found on Running
    /// reads its own speed and is named a ride. The figure reads what would
    /// be stored: a column the tracker has off is missing from it.
    private static func candidate(_ t: TrackerRef, _ preview: WorkoutPreview, rkey: String, times: ImportTimes,
                                  fileName: String, now: Date, dates: Dates, viewer: UnitsViewer) -> ImportCandidate {
        let summary = preview.summary
        let fields = Workout.importFields(t, summary)
        let fileSport = summary.sport.flatMap { Workout.getSport($0.rawValue) }
        var reader = WorkoutSubject(t)
        if let id = fileSport?.id { reader = reader.readingSport(id.rawValue) }
        let reading = Workout.rowReading(reader, fields: fields, viewer: viewer)
        let day = TrackerPage.dayWords(times.date, now: now, cal: dates.cal)
        var item = ImportCandidate(id: rkey, fileName: fileName, date: times.date, day: day,
                                   time: dates.hhmm(times.startedAt), label: day, figure: reading?.text ?? "",
                                   summary: summary, startedAt: times.startedAt, endedAt: times.endedAt)
        if WorkoutRoute.isRouteShape(preview.route) {
            item.route = preview.route
            item.routeLabel = Workout.routeLabel(fileSport ?? Workout.sportEntry(of: t),
                                                 day: dates.routeDayWords(times.date, now: now),
                                                 distance: reading?.distanceText)
        }
        return item
    }

    /// The same workout found twice under two keys (a GPX and its re-export,
    /// a GPX and a FIT of one run): the one listed lower names the first file
    /// above it that has it, and starts unticked, so what starts ticked
    /// writes it once. `listed` is newest first.
    private static func noteTwins(_ listed: inout [(item: ImportCandidate, ms: Double)], cal: JSCalendar) {
        let reach = WorkoutRoute.sameWorkoutSeconds * 1000
        for i in listed.indices where listed[i].item.already == nil {
            let item = listed[i].item
            var twin: Int?
            // Only those just above can start within the match's reach.
            var j = i - 1
            while j >= 0, listed[j].ms - listed[i].ms <= reach {
                let above = listed[j].item
                if WorkoutRoute.sameWorkout(startedAtA: above.startedAt, distanceA: above.summary.distance,
                                            startedAtB: item.startedAt, distanceB: item.summary.distance, cal: cal) {
                    twin = j
                }
                j -= 1
            }
            guard let twin else { continue }
            let file = JSONValue.foreignLine(listed[twin].item.fileName)
            listed[i].item.already = .listed
            if item.note == nil { listed[i].item.note = "Also in \(file.isEmpty ? "another file" : file)." }
            listed[i].item.checked = false
        }
    }

    // MARK: The rows

    /// The store's input for the workouts picked: only the columns the
    /// tracker has on, never a `value`, and the route as its routes say now
    /// (none when off or in a space, a trimmed one when Public, the line
    /// alone when private). A disabled one, and one with no start or no
    /// figure, is left out.
    public static func importRows(_ t: TrackerRef?, _ picked: [ImportCandidate], cal: JSCalendar) -> [ImportWorkout] {
        guard let t, Workout.isWorkout(t) else { return [] }
        let routes = FieldPrivacy.routeVisibility(t)
        return picked.compactMap {
            $0.disabled ? nil : row(t, rkey: $0.id, $0.summary, $0.route, routes: routes, cal: cal)
        }
    }

    /// The same over previews, in the order given. It never reads a
    /// preview's `problem`, as the web's doesn't: ask
    /// `WorkoutFile.importProblem` first.
    public static func importRows(_ t: TrackerRef?, previews: [WorkoutPreview], cal: JSCalendar) -> [ImportWorkout] {
        guard let t, Workout.isWorkout(t) else { return [] }
        let routes = FieldPrivacy.routeVisibility(t)
        return previews.compactMap { row(t, rkey: $0.rkey, $0.summary, $0.route, routes: routes, cal: cal) }
    }

    private static func row(_ t: TrackerRef, rkey: String?, _ summary: WorkoutSummary, _ route: RouteValue?,
                            routes: RouteVisibility?, cal: JSCalendar) -> ImportWorkout? {
        guard let rkey, !rkey.isEmpty,
              let times = WorkoutRoute.importTimes(startedAt: summary.startedAt, endedAt: summary.endedAt, nowMs: nil,
                                                   cal: cal) else { return nil }
        let fields = Workout.importFields(t, summary)
        guard !fields.isEmpty else { return nil }
        return ImportWorkout(rkey: rkey, startedAt: times.startedAt, endedAt: times.endedAt, fields: fields,
                             route: kept(route, routes: routes))
    }

    /// The route a row carries under the tracker's routes setting: one read
    /// for another setting never goes public untrimmed, and one kept private
    /// loses its trimmed mark.
    private static func kept(_ route: RouteValue?, routes: RouteVisibility?) -> JSONObject? {
        guard let routes, let polyline = route?.raw["polyline"] else { return nil }
        var raw: JSONObject = ["polyline": polyline]
        switch routes {
        case .public:
            raw["trimmed"] = route?.raw["trimmed"]
            return WorkoutRoute.isPublicRoute(RouteValue(raw: raw)) ? raw : nil
        case .private:
            return WorkoutRoute.isRouteShape(RouteValue(raw: raw)) ? raw : nil
        }
    }
}
