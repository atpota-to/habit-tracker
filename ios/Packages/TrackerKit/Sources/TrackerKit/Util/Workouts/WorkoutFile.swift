// Reading a workout file: the rest of `src/utils/routeParse.js` and the
// worker's `previewFile` (`src/services/routeParse.worker.js`;
// docs/ios/port/09-utils-workouts-routes.md §2.2, §2.4, §3.3, §3.4). The
// readers are `GpxReader` and `FitDecoder`; this file holds the types they
// give and `WorkoutFile`: a file's workouts whichever format it is, a
// workout's figures (`summarise`), its source id, and the previews.
//
// THE FULL TRACK STAYS HERE: a `ParsedWorkoutFile` and its `TrackPoint`s
// (every point, its time, heart rate and elevation) are locals of
// `previewFile`, which hands back only `WorkoutPreview`s: a summary, the
// import's key and the route `WorkoutRoute.storedRoute` gives (§2.4, the
// privacy boundary). Nothing here writes, stores or logs.
//
// Pure: no clock, no store; `cal` is for `Date.parse`'s local-time forms.

import Foundation

// MARK: - The parse types (09 §3.3)

/// Why a file couldn't be read (`FILE_PROBLEMS`).
public enum FileProblem: String, Sendable, Hashable, CaseIterable, Error {
    case unknown, damaged, empty
    /// The web's refusal of a file too big for its page; never produced on iOS (C-177).
    case tooBig = "too-big"

    /// `FILE_PROBLEMS[code]` (2.2.1, verbatim; the apostrophes are U+2019).
    public var words: String {
        switch self {
        case .unknown: "it isn’t a GPX or FIT file"
        case .damaged: "it’s damaged or incomplete"
        case .empty: "it holds no workouts"
        case .tooBig: "it’s too big to read in this browser"
        }
    }
}

/// Which reader read a file.
public enum WorkoutFileFormat: String, Sendable, Hashable { case gpx, fit }

/// A field as a file holds it: a FIT number, or a string (a FIT string
/// field, a GPX type).
public enum SourceValue: Sendable, Hashable {
    case number(Double)
    case text(String)

    /// JS `String(x)`: a number through `jsNumberString` (sourceIdOf's join).
    public var jsString: String {
        switch self {
        case .number(let n): jsNumberString(n)
        case .text(let s): s
        }
    }

    /// The number when it is one and finite (the JS's `isNum`).
    var finite: Double? {
        if case .number(let n) = self, n.isFinite { n } else { nil }
    }
}

/// A point as a file holds it: a GPX `trkpt`/`rtept` or a FIT record.
public struct TrackPoint: Sendable, Hashable, RouteTimed {
    /// nil: a FIT record with no position (GPX points always have one).
    public var lat: Double?
    public var lon: Double?
    /// Metres.
    public var ele: Double?
    /// Epoch milliseconds.
    public var t: Double?
    /// As the file holds them (GPX keeps hr 0 and cad -3).
    public var hr: Double?
    public var cad: Double?
    /// A FIT record's distance, metres.
    public var dist: Double?
    /// FIT only, m/s.
    public var speed: Double?
    /// The GPX `trkseg` index; 0 for FIT.
    public var seg: Int

    public init(lat: Double?, lon: Double?, ele: Double? = nil, t: Double? = nil, hr: Double? = nil,
                cad: Double? = nil, dist: Double? = nil, speed: Double? = nil, seg: Int = 0) {
        self.lat = lat
        self.lon = lon
        self.ele = ele
        self.t = t
        self.hr = hr
        self.cad = cad
        self.dist = dist
        self.speed = speed
        self.seg = seg
    }
}

/// A FIT session's totals, as the file holds them (scaled to metres and seconds).
public struct WorkoutTotals: Sendable, Hashable {
    /// Metres.
    public var distance: Double?
    /// Seconds.
    public var elapsed: Double?
    public var timer: Double?
    /// Field 59, kept but never read (`summarise` reads `timer`).
    public var moving: Double?
    /// Metres climbed, as read (a string field stays a string).
    public var ascent: SourceValue?
    public var hr: Double?
    public var hrMax: Double?
    /// The session's average, its fraction added.
    public var cadence: Double?
    /// kcal, as read.
    public var calories: SourceValue?

    public init(distance: Double? = nil, elapsed: Double? = nil, timer: Double? = nil, moving: Double? = nil,
                ascent: SourceValue? = nil, hr: Double? = nil, hrMax: Double? = nil, cadence: Double? = nil,
                calories: SourceValue? = nil) {
        self.distance = distance
        self.elapsed = elapsed
        self.timer = timer
        self.moving = moving
        self.ascent = ascent
        self.hr = hr
        self.hrMax = hrMax
        self.cadence = cadence
        self.calories = calories
    }
}

/// One workout of a file: a GPX `trk` (or `rte`), a FIT session.
public struct ParsedWorkout: Sendable, Hashable {
    public var sport: SportID?
    /// The FIT code, or the GPX type text (digits kept).
    public var sourceSport: SourceValue?
    /// FIT only.
    public var subSport: SourceValue?
    /// A GPX trk or rte name: may name a place, never written.
    public var name: String?
    public var startedAt: String?
    public var endedAt: String?
    public var points: [TrackPoint]
    /// FIT sessions only.
    public var totals: WorkoutTotals?
    public var laps: [FitLap]

    public init(sport: SportID? = nil, sourceSport: SourceValue? = nil, subSport: SourceValue? = nil,
                name: String? = nil, startedAt: String? = nil, endedAt: String? = nil, points: [TrackPoint] = [],
                totals: WorkoutTotals? = nil, laps: [FitLap] = []) {
        self.sport = sport
        self.sourceSport = sourceSport
        self.subSport = subSport
        self.name = name
        self.startedAt = startedAt
        self.endedAt = endedAt
        self.points = points
        self.totals = totals
        self.laps = laps
    }
}

/// A file's workouts (`parseWorkoutFile`'s result).
public struct ParsedWorkoutFile: Sendable, Hashable {
    public var format: WorkoutFileFormat
    /// The GPX metadata name; never written.
    public var name: String?
    /// ISO: the GPX metadata's (or GPX 1.0's top-level) time, the FIT file_id's `time_created`.
    public var time: String?
    /// FIT only.
    public var fileId: FitFileId?
    /// FIT only.
    public var activity: FitActivity?
    public var workouts: [ParsedWorkout]

    public init(format: WorkoutFileFormat, name: String? = nil, time: String? = nil, fileId: FitFileId? = nil,
                activity: FitActivity? = nil, workouts: [ParsedWorkout] = []) {
        self.format = format
        self.name = name
        self.time = time
        self.fileId = fileId
        self.activity = activity
        self.workouts = workouts
    }
}

// MARK: - The figures and the previews (09 §3.4)

/// A summary's cadence unit: steps (or strokes) a minute, or a ride's revolutions.
public enum CadenceUnit: String, Sendable, Hashable { case spm, rpm }

/// Why a summarised workout can't be imported.
public enum ImportProblem: String, Sendable, Hashable {
    /// No time to key it by.
    case noStart = "no-start"
    /// No distance and no time.
    case noFigures = "no-figures"
}

/// `summarise`'s result (`SUMMARY_KEYS`, in order): a workout's figures in base units.
public struct WorkoutSummary: Sendable, Hashable {
    public var sport: SportID?
    public var sportNamed: Bool
    public var startedAt: String?
    public var endedAt: String?
    /// Metres.
    public var distance: Double?
    /// Seconds (a FIT session's may hold a fraction: 1795.5).
    public var moving: Double?
    /// Metres climbed.
    public var elevation: Double?
    public var hr: Double?
    public var hrMax: Double?
    public var cadence: Double?
    public var cadenceUnit: CadenceUnit?
    /// kcal.
    public var calories: Double?
    public var points: Int

    public init(sport: SportID? = nil, sportNamed: Bool = false, startedAt: String? = nil, endedAt: String? = nil,
                distance: Double? = nil, moving: Double? = nil, elevation: Double? = nil, hr: Double? = nil,
                hrMax: Double? = nil, cadence: Double? = nil, cadenceUnit: CadenceUnit? = nil,
                calories: Double? = nil, points: Int = 0) {
        self.sport = sport
        self.sportNamed = sportNamed
        self.startedAt = startedAt
        self.endedAt = endedAt
        self.distance = distance
        self.moving = moving
        self.elevation = elevation
        self.hr = hr
        self.hrMax = hrMax
        self.cadence = cadence
        self.cadenceUnit = cadenceUnit
        self.calories = calories
        self.points = points
    }
}

/// What crosses back from the reader: never a point, a point's time, a
/// heart rate sample or a name (the worker's `previewFile` answer).
public struct WorkoutPreview: Sendable, Hashable {
    public var index: Int
    public var summary: WorkoutSummary
    public var sourceId: String?
    public var rkey: String?
    public var problem: ImportProblem?
    /// `{ polyline, trimmed? }` only: what `storedRoute` gives for the tracker's routes setting.
    public var route: RouteValue?

    public init(index: Int, summary: WorkoutSummary, sourceId: String?, rkey: String?, problem: ImportProblem?,
                route: RouteValue?) {
        self.index = index
        self.summary = summary
        self.sourceId = sourceId
        self.rkey = rkey
        self.problem = problem
        self.route = route
    }
}

/// A file's contents as `previewFile` takes them: the GPX text, or the bytes.
public enum WorkoutFileInput: Sendable {
    case text(String)
    case bytes(Data)
}

public enum WorkoutFile {
    // MARK: Words

    /// `fileProblemLine`: "Couldn’t read morning.fit: it’s damaged or
    /// incomplete." The name trimmed (`this file` when blank); nil is
    /// `unknown`'s words.
    public static func problemLine(name: String?, problem: FileProblem?) -> String {
        let why = (problem ?? .unknown).words
        let trimmed = JSText.trim(JSONValue.foreignLine(name ?? ""))
        let who = trimmed.isEmpty ? "this file" : trimmed
        return "Couldn’t read \(who): \(why)."
    }

    // MARK: Reading

    /// `parseWorkoutFile` of bytes: FIT by its header's `.FIT` (bytes 8 to
    /// 11), else the UTF-8 text (invalid sequences repaired, a leading BOM
    /// dropped, as `TextDecoder` does) as GPX. A file that reads but holds
    /// no workout is `.empty`.
    public static func parse(bytes: Data, cal: JSCalendar) throws(FileProblem) -> ParsedWorkoutFile {
        let parsed: ParsedWorkoutFile
        if hasFitMagic(bytes) {
            parsed = try FitDecoder.parse(bytes, cal: cal)
        } else {
            parsed = try GpxReader.parse(gpxText(bytes), cal: cal)
        }
        if parsed.workouts.isEmpty { throw .empty }
        return parsed
    }

    /// `parseWorkoutFile` of a string: GPX. No workouts is `.empty`.
    public static func parse(text: String, cal: JSCalendar) throws(FileProblem) -> ParsedWorkoutFile {
        let parsed = try GpxReader.parse(text, cal: cal)
        if parsed.workouts.isEmpty { throw .empty }
        return parsed
    }

    /// `.FIT` at bytes 8 to 11 of at least 12.
    static func hasFitMagic(_ bytes: Data) -> Bool {
        bytes.withUnsafeBytes { b in
            b.count >= 12 && b[8] == 0x2E && b[9] == 0x46 && b[10] == 0x49 && b[11] == 0x54
        }
    }

    /// `TextDecoder('utf-8').decode(bytes)`: invalid sequences as U+FFFD, a leading BOM dropped.
    static func gpxText<C: Collection<UInt8>>(_ bytes: C) -> String {
        let text = String(decoding: bytes, as: UTF8.self)
        if text.unicodeScalars.first == "\u{FEFF}" { return String(text.unicodeScalars.dropFirst()) }
        return text
    }

    // MARK: Sports

    private static let sportCodes: [Double: SportID] = [1: .run, 2: .ride, 5: .swim, 11: .walk, 15: .row, 17: .hike]
    private static let sportNames: [String: SportID] = [
        "run": .run, "running": .run, "trail_run": .run, "trail_running": .run, "virtual_run": .run,
        "treadmill_running": .run,
        "ride": .ride, "cycling": .ride, "biking": .ride, "road_biking": .ride, "mountain_biking": .ride,
        "mountain_bike_ride": .ride, "gravel_ride": .ride, "e_bike_ride": .ride, "virtual_ride": .ride,
        "indoor_cycling": .ride,
        "swim": .swim, "swimming": .swim, "lap_swimming": .swim, "open_water_swimming": .swim,
        "pool_swimming": .swim,
        "walk": .walk, "walking": .walk,
        "hike": .hike, "hiking": .hike,
        "row": .row, "rowing": .row, "indoor_rowing": .row,
    ]

    /// A FIT sport code, its profile name or a GPX type's word → the app's
    /// sport (1 run, 2 ride, 5 swim, 11 walk, 15 row, 17 hike; "running",
    /// "TrailRun", "E-Bike Ride", …); anything else nil. Own keys only
    /// (C-179): `constructor` and `__proto__` are nil.
    public static func sportFromFit(_ code: SourceValue?) -> SportID? {
        switch code {
        case .number(let n)?:
            // JS reads the key as String(n): 0, 1.5 and NaN name nothing.
            return sportCodes[n]
        case .text(let s)?:
            return sportNames[sportWord(s)]
        case nil:
            return nil
        }
    }

    /// The word `sportFromFit` looks up: trimmed; `_` between an ASCII
    /// lowercase letter and the uppercase one after it (left to right, no
    /// overlap); a leading `E` before an uppercase letter becomes `E_`;
    /// lowercased (Unicode default); each run of JS white space or `-` one `_`.
    static func sportWord(_ code: String) -> String {
        let scalars = Array(JSText.trim(code).unicodeScalars)
        func lower(_ s: Unicode.Scalar) -> Bool { s.value >= 0x61 && s.value <= 0x7A }
        func upper(_ s: Unicode.Scalar) -> Bool { s.value >= 0x41 && s.value <= 0x5A }
        var split = String.UnicodeScalarView()
        var i = 0
        while i < scalars.count {
            if i + 1 < scalars.count, lower(scalars[i]), upper(scalars[i + 1]) {
                split.append(scalars[i])
                split.append("_")
                split.append(scalars[i + 1])
                i += 2
            } else {
                split.append(scalars[i])
                i += 1
            }
        }
        var word = Array(split)
        if word.count >= 2, word[0] == "E", upper(word[1]) { word.insert("_", at: 1) }
        var lowered = String.UnicodeScalarView()
        lowered.append(contentsOf: word)
        var out = String.UnicodeScalarView()
        var inRun = false
        for s in String(lowered).lowercased().unicodeScalars {
            if JSText.isWhitespace(s) || s == "-" {
                if !inRun { out.append("_") }
                inRun = true
            } else {
                out.append(s)
                inRun = false
            }
        }
        return String(out)
    }

    /// Did the source name a sport (one the app may have no words for)? Not
    /// FIT's generic (0) nor 255, nor a GPX type that is only digits.
    static func sportNamedBy(_ code: SourceValue?) -> Bool {
        switch code {
        case .number(let n)?:
            return n.isFinite && n.rounded(.towardZero) == n && n > 0 && n != 255
        case .text(let s)?:
            let t = JSText.trim(s)
            return !t.isEmpty && !allDigits(t)
        case nil:
            return false
        }
    }

    /// `/^\d+$/`: ASCII digits only, at least one.
    static func allDigits(_ s: String) -> Bool {
        !s.isEmpty && s.utf8.allSatisfy { $0 >= 0x30 && $0 <= 0x39 }
    }

    // MARK: A workout's figures

    /// A workout's figures in base units (2.2.10): the source's totals where
    /// it has them, else worked out from the points; cadence by the source's
    /// sport, else `sport` (the tracker's). Nothing is rounded.
    public static func summarise(_ track: ParsedWorkout, sport: SportID? = nil) -> WorkoutSummary {
        let pts = track.points
        let tot = track.totals ?? WorkoutTotals()
        var firstTime: Double?
        var lastTime: Double?
        for p in pts {
            guard let t = p.t, t.isFinite else { continue }
            if firstTime == nil { firstTime = t }
            lastTime = t
        }
        let startedAt = nonEmpty(track.startedAt) ?? firstTime.flatMap { ISOTime.string(ms: $0) }
        let endedAt = nonEmpty(track.endedAt) ?? lastTime.flatMap { ISOTime.string(ms: $0) }
        var recDist: Double?
        for p in pts {
            guard let d = p.dist, d.isFinite else { continue }
            if recDist == nil || d > recDist! { recDist = d }
        }
        let path = segmentDistance(pts)
        var distance: Double?
        if let d = tot.distance, d > 0 {
            distance = d
        } else if let d = recDist, d > 0 {
            distance = d
        } else if path > 0 {
            distance = path
        }
        let fromPoints = movingFromPoints(pts)
        let moving: Double? = if let m = tot.timer, m > 0 { m } else if let m = fromPoints, m > 0 { m } else { nil }
        let elevation = tot.ascent?.finite ?? elevationGain(pts)
        let hrs = pts.compactMap { p -> Double? in
            guard let h = p.hr, h.isFinite, h > 0 else { return nil }
            return h
        }
        let hr = finite(tot.hr) ?? mean(hrs)
        let hrMax = finite(tot.hrMax) ?? (hrs.isEmpty ? nil : hrs.dropFirst().reduce(hrs[0]) { $1 > $0 ? $1 : $0 })
        let cads = pts.compactMap { p -> Double? in
            guard let c = p.cad, c.isFinite, c > 0 else { return nil }
            return c
        }
        let raw: Double? = if let c = finite(tot.cadence), c > 0 { c } else { mean(cads) }
        let (cadence, cadenceUnit) = cadenceFor(raw, track.sport ?? sport)
        let calories: Double? = if let c = tot.calories?.finite, c > 0 { c } else { nil }
        return WorkoutSummary(
            sport: track.sport, sportNamed: track.sport != nil || sportNamedBy(track.sourceSport),
            startedAt: startedAt, endedAt: endedAt, distance: distance, moving: moving, elevation: elevation,
            hr: hr, hrMax: hrMax, cadence: cadence, cadenceUnit: cadenceUnit, calories: calories,
            points: WorkoutRoute.positions(pts).count)
    }

    private static func nonEmpty(_ s: String?) -> String? {
        if let s, !s.isEmpty { s } else { nil }
    }

    private static func finite(_ x: Double?) -> Double? {
        if let x, x.isFinite { x } else { nil }
    }

    /// The mean, summed left to right (nil for none).
    private static func mean(_ xs: [Double]) -> Double? {
        xs.isEmpty ? nil : xs.reduce(0, +) / Double(xs.count)
    }

    /// Cadence a minute in the file → the sport's: a run's, walk's and
    /// hike's strides doubled to steps; a ride's rpm and a row's strokes as
    /// they are; a swim (or no sport) none.
    private static func cadenceFor(_ raw: Double?, _ sport: SportID?) -> (Double?, CadenceUnit?) {
        guard let raw, raw.isFinite, raw > 0 else { return (nil, nil) }
        switch sport {
        case .run?, .walk?, .hike?: return (raw * 2, .spm)
        case .ride?: return (raw, .rpm)
        case .row?: return (raw, .spm)
        case .swim?, nil: return (nil, nil)
        }
    }

    /// Metres gained over the points with an elevation: a rise of 2 m or
    /// more from the reference adds and moves it, a fall of 2 m moves it;
    /// nil with fewer than two such points.
    private static func elevationGain(_ points: [TrackPoint], threshold: Double = 2) -> Double? {
        var ref: Double?
        var gain = 0.0
        var n = 0
        for p in points {
            guard let ele = p.ele, ele.isFinite else { continue }
            n += 1
            guard let r = ref else {
                ref = ele
                continue
            }
            let d = ele - r
            if d >= threshold {
                gain += d
                ref = ele
            } else if d <= -threshold {
                ref = ele
            }
        }
        return n >= 2 ? gain : nil
    }

    private static func geo(_ p: TrackPoint) -> GeoPoint? {
        guard let lat = p.lat, let lon = p.lon, WorkoutRoute.validPos(lat, lon) else { return nil }
        return GeoPoint(lat: lat, lon: lon)
    }

    /// The distance within each segment (a gap between segments is not run).
    private static func segmentDistance(_ points: [TrackPoint]) -> Double {
        var d = 0.0
        var prev: (geo: GeoPoint, seg: Int)?
        for p in points {
            guard let g = geo(p) else { continue }
            if let prev, prev.seg == p.seg { d += WorkoutRoute.haversine(prev.geo, g) }
            prev = (g, p.seg)
        }
        return d
    }

    /// Moving seconds from the points' times: every interval within a
    /// segment, less stretches slower than 0.5 m/s that last over 10 s.
    /// nil when no interval moved forward in time.
    private static func movingFromPoints(_ points: [TrackPoint]) -> Double? {
        var moving = 0.0
        var slow = 0.0
        var prev: TrackPoint?
        var any = false
        for p in points {
            guard let t = p.t, t.isFinite else { continue }
            if let q = prev, q.seg == p.seg {
                let dt = (t - q.t!) / 1000
                if dt > 0 {
                    any = true
                    var dd: Double?
                    if let a = finite(p.dist), let b = finite(q.dist) {
                        dd = a - b
                    } else if let a = geo(p), let b = geo(q) {
                        dd = WorkoutRoute.haversine(b, a)
                    }
                    if let dd, dd / dt < 0.5 {
                        slow += dt
                    } else {
                        if slow <= 10 { moving += slow }
                        slow = 0
                        moving += dt
                    }
                }
            } else {
                if slow <= 10 { moving += slow }
                slow = 0
            }
            prev = p
        }
        if slow <= 10 { moving += slow }
        return any ? moving : nil
    }

    /// `importProblem`: no start a `Date.parse` reads → `.noStart`; neither a
    /// distance nor a moving time above 0 → `.noFigures`; else nil.
    public static func importProblem(_ s: WorkoutSummary, cal: JSCalendar) -> ImportProblem? {
        guard let start = nonEmpty(s.startedAt), JSDate.parseMs(start, cal: cal) != nil else { return .noStart }
        let hasDistance = s.distance.map { $0 > 0 } ?? false
        let hasMoving = s.moving.map { $0 > 0 } ?? false
        if !hasDistance && !hasMoving { return .noFigures }
        return nil
    }

    // MARK: Keying an import

    /// `sourceIdOf`: a workout's source id (`fit:` or `gpx:` and its parts'
    /// `hash32` as 8 hex digits), never written; nil with nothing to key it
    /// by. FIT: the file_id's manufacturer, serial number and time created,
    /// else the manufacturer and the workout's start. GPX: the file's time,
    /// the first point's time and the first position (`toFixed(5)`).
    /// `workout` defaults to the file's first.
    public static func sourceId(_ file: ParsedWorkoutFile, workout: ParsedWorkout? = nil) -> String? {
        guard let w = workout ?? file.workouts.first else { return nil }
        switch file.format {
        case .fit:
            let f = file.fileId ?? FitFileId()
            let maker = f.manufacturer?.jsString ?? ""
            let parts: [String]
            if let serial = f.serialNumber, let created = nonEmpty(f.timeCreated) {
                parts = [maker, serial.jsString, created]
            } else if let start = nonEmpty(w.startedAt) {
                parts = [maker, start]
            } else {
                return nil
            }
            return "fit:" + hex8(WorkoutRoute.hash32(parts.joined(separator: "|")))
        case .gpx:
            let first = w.points.lazy.compactMap(geo).first
            let t = w.points.lazy.compactMap { p -> Double? in
                guard let t = p.t, t.isFinite else { return nil }
                return t
            }.first
            if first == nil && t == nil { return nil }
            let parts = [
                file.time ?? "",
                t.flatMap { ISOTime.string(ms: $0) } ?? "",
                first.map { jsToFixed($0.lat, 5) } ?? "",
                first.map { jsToFixed($0.lon, 5) } ?? "",
            ]
            return "gpx:" + hex8(WorkoutRoute.hash32(parts.joined(separator: "|")))
        }
    }

    /// `n.toString(16).padStart(8, '0')`.
    static func hex8(_ n: UInt32) -> String {
        let s = String(n, radix: 16)
        return String(repeating: "0", count: max(0, 8 - s.count)) + s
    }

    /// `previewWorkouts`, each preview as the worker hands it back: the
    /// summary, the source id, the problem, the rkey (nil for `no-start`)
    /// and the route `storedRoute` gives for `routes` (nil when off).
    public static func previews(_ file: ParsedWorkoutFile, sport: SportID?, routes: RouteVisibility?,
                                cal: JSCalendar) -> [WorkoutPreview] {
        file.workouts.enumerated().map { index, w in
            let summary = summarise(w, sport: sport)
            let sourceId = sourceId(file, workout: w)
            let problem = importProblem(summary, cal: cal)
            let rkey = problem == .noStart
                ? nil : WorkoutRoute.importRkey(sourceId, startedAt: summary.startedAt, cal: cal)
            let route = routes.flatMap { WorkoutRoute.storedRoute(w.points, visibility: $0) }
            return WorkoutPreview(index: index, summary: summary, sourceId: sourceId, rkey: rkey,
                                  problem: problem, route: route)
        }
    }

    /// The worker's `previewFile`: the file read and previewed, or why it
    /// couldn't be. Never throws; the parsed file and its points stay inside.
    public static func previewFile(_ input: WorkoutFileInput, sport: SportID?, routes: RouteVisibility?,
                                   cal: JSCalendar) -> Result<[WorkoutPreview], FileProblem> {
        do throws(FileProblem) {
            let parsed: ParsedWorkoutFile
            switch input {
            case .text(let text): parsed = try parse(text: text, cal: cal)
            case .bytes(let bytes): parsed = try parse(bytes: bytes, cal: cal)
            }
            return .success(previews(parsed, sport: sport, routes: routes, cal: cal))
        } catch {
            return .failure(error)
        }
    }
}
