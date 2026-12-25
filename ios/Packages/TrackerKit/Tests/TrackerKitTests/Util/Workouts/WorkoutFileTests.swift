// WorkoutFile: `src/utils/routeParse.js`'s `summarise`, `sportFromFit`,
// `importProblem`, `sourceIdOf`, `previewWorkouts`, `parseWorkoutFile`
// and `fileProblemLine`, with the worker's `previewFile`
// (docs/ios/port/09-utils-workouts-routes.md §2.2, §2.4, vectors §5.2.5,
// §5.2.7 to §5.2.9 and §5.4). The fixture check reads all 65 files of
// S0.8's `workout-files.json` against what the web read from them. Rows
// marked Node were computed by Node 22 with `TZ=Europe/London` from the
// web module (K2.1c's differential run).

import Foundation
import Testing
@testable import TrackerKit

/// The JSON shapes the fixtures hold, built from TrackerKit's values, and
/// a deep compare whose numbers agree within 1e-12 relative (the libm
/// noise of a summed haversine; 09 §2.1). A helper, not a suite.
enum WorkoutFileJSON {
    static let london = JSCalendar(timeZone: TimeZone(identifier: "Europe/London")!)

    static func num(_ x: Double?) -> JSONValue {
        guard let x, x.isFinite else { return .null }
        return .double(x)
    }

    static func str(_ s: String?) -> JSONValue { s.map(JSONValue.string) ?? .null }

    static func source(_ v: SourceValue?) -> JSONValue {
        switch v {
        case .number(let n)?: num(n)
        case .text(let s)?: .string(s)
        case nil: .null
        }
    }

    static func point(_ p: TrackPoint, fit: Bool) -> JSONValue {
        var o: JSONObject = ["lat": num(p.lat), "lon": num(p.lon), "ele": num(p.ele), "t": num(p.t), "hr": num(p.hr),
                             "cad": num(p.cad), "dist": num(p.dist), "seg": .int(p.seg)]
        if fit { o["speed"] = num(p.speed) }
        return .object(o)
    }

    static func summary(_ s: WorkoutSummary) -> JSONValue {
        .object(["sport": str(s.sport?.rawValue), "sportNamed": .bool(s.sportNamed), "startedAt": str(s.startedAt),
                 "endedAt": str(s.endedAt), "distance": num(s.distance), "moving": num(s.moving),
                 "elevation": num(s.elevation), "hr": num(s.hr), "hrMax": num(s.hrMax), "cadence": num(s.cadence),
                 "cadenceUnit": str(s.cadenceUnit?.rawValue), "calories": num(s.calories), "points": .int(s.points)])
    }

    static func preview(_ p: WorkoutPreview) -> JSONValue {
        .object(["index": .int(p.index), "summary": summary(p.summary), "sourceId": str(p.sourceId),
                 "rkey": str(p.rkey), "problem": str(p.problem?.rawValue),
                 "route": p.route.map { .object($0.raw) } ?? .null])
    }

    /// `readWorkoutFiles`' answer for one file.
    static func result(_ r: WorkoutFileResult) -> JSONValue {
        switch r.outcome {
        case .workouts(let ps): .object(["name": .string(r.name), "workouts": .array(ps.map(preview))])
        case .problem(let p): .object(["name": .string(r.name), "problem": .string(p.rawValue)])
        }
    }

    /// The exporter's parse head: each workout's points as `pointCount`,
    /// `firstPoints` (3) and `lastPoints` (3).
    static func head(_ f: ParsedWorkoutFile) -> JSONValue {
        let fit = f.format == .fit
        var o: JSONObject = ["format": .string(f.format.rawValue), "name": str(f.name), "time": str(f.time)]
        if fit {
            o["fileId"] = f.fileId.map { id in
                .object(["type": source(id.type), "manufacturer": source(id.manufacturer),
                         "product": source(id.product), "serialNumber": source(id.serialNumber),
                         "timeCreated": str(id.timeCreated)])
            } ?? .null
            o["activity"] = f.activity.map { a in
                .object(["timestamp": str(a.timestamp), "timer": num(a.timer), "sessions": source(a.sessions)])
            } ?? .null
        }
        o["workouts"] = .array(f.workouts.map { w in
            var wo: JSONObject = ["sport": str(w.sport?.rawValue), "sourceSport": source(w.sourceSport),
                                  "name": str(w.name), "startedAt": str(w.startedAt), "endedAt": str(w.endedAt),
                                  "pointCount": .int(w.points.count),
                                  "firstPoints": .array(w.points.prefix(3).map { point($0, fit: fit) }),
                                  "lastPoints": .array(w.points.suffix(3).map { point($0, fit: fit) }),
                                  "laps": .array(w.laps.map { l in
                                      .object(["start": num(l.start), "ts": num(l.ts), "elapsed": num(l.elapsed),
                                               "timer": num(l.timer), "distance": num(l.distance)])
                                  })]
            if fit { wo["subSport"] = source(w.subSport) }
            wo["totals"] = w.totals.map { t in
                .object(["distance": num(t.distance), "elapsed": num(t.elapsed), "timer": num(t.timer),
                         "moving": num(t.moving), "ascent": source(t.ascent), "hr": num(t.hr), "hrMax": num(t.hrMax),
                         "cadence": num(t.cadence), "calories": source(t.calories)])
            } ?? .null
            return .object(wo)
        })
        return .object(o)
    }

    static func number(_ v: JSONValue) -> Double? {
        switch v {
        case .int(let i): Double(i)
        case .double(let d): d
        default: nil
        }
    }

    /// Where `got` and `want` differ (keys both ways; numbers within 1e-12 relative).
    static func differences(_ got: JSONValue, _ want: JSONValue, at path: String = "$") -> [String] {
        if let a = number(got), let b = number(want) {
            return a == b || abs(a - b) <= 1e-12 * max(abs(a), abs(b)) ? [] : ["\(path): \(a) != \(b)"]
        }
        switch (got, want) {
        case (.object(let a), .object(let b)):
            var out: [String] = []
            for key in Set(a.keys).union(b.keys).sorted() {
                guard let x = a[key], let y = b[key] else {
                    out.append("\(path).\(key): \(a[key] == nil ? "missing" : "extra")")
                    continue
                }
                out += differences(x, y, at: "\(path).\(key)")
            }
            return out
        case (.array(let a), .array(let b)):
            guard a.count == b.count else { return ["\(path): \(a.count) items != \(b.count)"] }
            return zip(a, b).enumerated().flatMap { differences($0.element.0, $0.element.1, at: "\(path)[\($0.offset)]") }
        default:
            return got == want ? [] : ["\(path): \(got) != \(want)"]
        }
    }

    /// `workout-files.json` (S0.8).
    static func files() throws -> (order: [String], files: JSONObject) {
        let top = try TrackerJSON.decode(Fixtures.data("workout-files.json")).objectValue ?? [:]
        return ((top["order"]?.arrayValue ?? []).compactMap(\.stringValue), top["files"]?.objectValue ?? [:])
    }

    static func bytes(_ path: String) throws -> Data { try Fixtures.data("WorkoutFiles/\(path)") }

    /// The parse the fixture's head came from: FIT by its magic, else the
    /// text as GPX, before `parseWorkoutFile`'s empty check.
    static func parseHead(_ bytes: Data) -> Result<ParsedWorkoutFile, FileProblem> {
        do throws(FileProblem) {
            return .success(WorkoutFile.hasFitMagic(bytes)
                ? try FitDecoder.parse(bytes, cal: london)
                : try GpxReader.parse(WorkoutFile.gpxText(bytes), cal: london))
        } catch {
            return .failure(error)
        }
    }

    /// A parsed file, or the test fails.
    static func parsed(_ path: String) throws -> ParsedWorkoutFile {
        try parseHead(bytes(path)).get()
    }
}

@Suite struct WorkoutFileTests {
    typealias J = WorkoutFileJSON
    typealias F = WorkoutFile
    let cal = WorkoutFileJSON.london

    // MARK: The 65 files of workout-files.json

    @Test func everyFixtureFile() throws {
        let (order, files) = try J.files()
        #expect(order.count == 65)
        var counts: [String: Int] = [:]
        for path in order {
            let entry = try #require(files[path]?.objectValue, "\(path)")
            let bytes = try J.bytes(path)
            let name = String(path.split(separator: "/").last ?? "")
            let sport = entry["sport"]?.stringValue.flatMap(SportID.init(rawValue:))

            // The sniff, from the first 64 bytes.
            #expect(J.str(WorkoutFileReader.sniffFormat(bytes.prefix(64), name: name)?.rawValue) == entry["sniff"],
                    "\(path) sniff")

            // The parse head.
            let wantParse = try #require(entry["parse"]?.objectValue, "\(path)")
            switch J.parseHead(bytes) {
            case .success(let parsed):
                #expect(wantParse["problem"] == nil && wantParse["error"] == nil, "\(path) read")
                let diffs = J.differences(J.head(parsed), .object(wantParse))
                #expect(diffs.isEmpty, "\(path): \(diffs.prefix(5))")
                counts["parsed", default: 0] += 1
            case .failure(let problem):
                if wantParse["error"] != nil {
                    // The JS's RangeError ("Invalid time value", no code): Swift's .damaged (09 2.2.6).
                    #expect(wantParse["error"]?.stringValue == "RangeError: Invalid time value", "\(path)")
                    #expect(problem == .damaged, "\(path)")
                    counts["rangeError", default: 0] += 1
                } else {
                    #expect(wantParse["problem"]?.stringValue == problem.rawValue, "\(path)")
                    counts[problem.rawValue, default: 0] += 1
                }
            }

            // readWorkoutFiles of the file alone: routes off, public and private.
            let results = try #require(entry["results"]?.objectValue, "\(path)")
            var publicRoutes: [RouteValue?]?
            for (key, routes) in [("off", RouteVisibility?.none), ("public", .public), ("private", .private)] {
                let got = WorkoutFileResult(name: name, outcome: WorkoutFileReader.outcome(
                    bytes, name: name, sport: sport, routes: routes, cal: cal))
                let diffs = J.differences(J.result(got), results[key] ?? .null)
                #expect(diffs.isEmpty, "\(path) \(key): \(diffs.prefix(5))")
                if key == "public", case .workouts(let ps) = got.outcome { publicRoutes = ps.map(\.route) }
            }

            // The OG card's coarse line of each public route (route.js#coarseRoute).
            let coarse: JSONValue = publicRoutes.map { routes in
                .array(routes.map { J.str(WorkoutRoute.coarseRoute($0?.polyline)) })
            } ?? .null
            #expect(coarse == entry["coarse"], "\(path) coarse")
        }
        #expect(counts == ["parsed": 42, "damaged": 14, "unknown": 4, "rangeError": 5])
    }

    // MARK: 5.2.5 Summaries of FIT workouts

    @Test func fitSummaries() throws {
        let plain = try J.parsed("encoded/spec-plain.fit")
        #expect(F.summarise(plain.workouts[0]) == WorkoutSummary(
            sport: .run, sportNamed: true, startedAt: "2026-10-20T07:00:00.000Z", endedAt: "2026-10-20T07:00:50.000Z",
            distance: 167, moving: 49.5, elevation: 5, hr: 142, hrMax: 145, cadence: 169, cadenceUnit: .spm,
            calories: 12, points: 6))
        #expect(F.summarise(plain.workouts[1]) == WorkoutSummary(
            sport: .ride, sportNamed: true, startedAt: "2026-10-20T07:10:00.000Z", endedAt: "2026-10-20T07:10:30.000Z",
            distance: 333.6, moving: 30, elevation: 0, hr: 120, hrMax: 121, cadence: 88, cadenceUnit: .rpm,
            calories: 9, points: 4))
        let recordsOnly = try J.parsed("encoded/spec-records-only.fit")
        #expect(F.summarise(recordsOnly.workouts[0]) == WorkoutSummary(
            sport: nil, sportNamed: false, startedAt: "2026-10-20T07:00:00.000Z", endedAt: "2026-10-20T07:00:50.000Z",
            distance: 167, moving: 50, elevation: 4, hr: 142.5, hrMax: 145, cadence: nil, cadenceUnit: nil,
            calories: nil, points: 6))

        #expect(plain.workouts.map { F.sourceId(plain, workout: $0) } == ["fit:fdd4a162", "fit:fdd4a162"])
        #expect(WorkoutRoute.hash32("1|3141592653|2026-10-20T06:59:00.000Z") == 0xfdd4_a162)
        #expect(F.sourceId(plain) == "fit:fdd4a162")
        let previews = F.previews(plain, sport: nil, routes: .public, cal: cal)
        #expect(previews.map(\.rkey) == ["3myc2qxaj22ia", "3myc3cth2k2ia"])
        #expect(previews.map(\.route) == [nil, nil])
        #expect(previews.map(\.problem) == [nil, nil])
        let privates = F.previews(plain, sport: nil, routes: .private, cal: cal)
        #expect(privates.map { $0.route?.polyline } == ["_riyH~oRkH?", "_c}yH~`f@wQ?"])
        #expect(privates.map { $0.route?.trimmed } == [nil, nil])
        #expect(F.previews(plain, sport: nil, routes: nil, cal: cal).map(\.route) == [nil, nil])

        // Without a serial (manufacturer 255): the manufacturer and each session's start.
        let noSerial = try J.parsed("encoded/spec-no-serial.fit")
        #expect(noSerial.workouts.map { F.sourceId(noSerial, workout: $0) } == ["fit:08fe1003", "fit:ce4a8c82"])
        #expect(WorkoutRoute.hash32("255|2026-10-20T07:00:00.000Z") == 0x08fe_1003)
        #expect(WorkoutRoute.hash32("255|2026-10-20T07:10:00.000Z") == 0xce4a_8c82)
    }

    /// K2.1b's `WorkoutTests.fitRun` is the bench file's run, read here.
    @Test func benchRunIsFitRun() throws {
        let bench = try J.parsed("encoded/bench-plain.fit")
        #expect(F.summarise(bench.workouts[0]) == WorkoutTests.fitRun)
    }

    // MARK: 5.2.7 summarise by hand

    /// 2026-10-20T07:00:00Z.
    static let t0 = 1_792_479_600_000.0

    /// The table's point i: (51.5 + 0.0001·i, -0.1) at t0 + i s.
    static func p(_ i: Int, lat: Double? = nil, ele: Double? = nil, t: Double? = nil, hr: Double? = nil,
                  cad: Double? = nil, dist: Double? = nil, seg: Int = 0) -> TrackPoint {
        TrackPoint(lat: lat ?? 51.5 + 0.0001 * Double(i), lon: -0.1, ele: ele, t: t ?? t0 + Double(i) * 1000, hr: hr,
                   cad: cad, dist: dist, seg: seg)
    }

    static func track(_ points: [TrackPoint], sport: SportID? = nil, totals: WorkoutTotals? = nil,
                      sourceSport: SourceValue? = nil) -> ParsedWorkout {
        ParsedWorkout(sport: sport, sourceSport: sourceSport, points: points, totals: totals)
    }

    @Test func elevation() {
        let eles = [10, 11, 11.9, 12.5, 12, 10.4, 10.6, 13, 13, 15.5]
        #expect(F.summarise(Self.track(eles.enumerated().map { Self.p($0.offset, ele: $0.element) })).elevation == 7.6)
        #expect(F.summarise(Self.track([Self.p(0, ele: 10), Self.p(1), Self.p(2)])).elevation == nil)
    }

    @Test func movingTime() {
        // 10 s moving, 15 s standing, 5 s moving, 8 s standing, 3 s moving: the 15 s stop is left out.
        var points = [Self.p(0)]
        var step = 0, second = 0
        for (moves, seconds) in [(true, 10), (false, 15), (true, 5), (false, 8), (true, 3)] {
            for _ in 0..<seconds {
                second += 1
                if moves { step += 1 }
                points.append(Self.p(step, t: Self.t0 + Double(second) * 1000))
            }
        }
        #expect(points.count == 42)
        #expect(F.summarise(Self.track(points)).moving == 26)

        // Two segments, the second 99 s after the first ends: the gap is left out.
        let two = F.summarise(Self.track([Self.p(0), Self.p(1), Self.p(2, t: Self.t0 + 100_000, seg: 1),
                                          Self.p(3, t: Self.t0 + 101_000, seg: 1)]))
        #expect(two.moving == 2)
        #expect(two.distance == 22.239016047444842)

        // Four timed points with no position and no dist.
        let blind = F.summarise(Self.track((0..<4).map { TrackPoint(lat: nil, lon: nil, t: Self.t0 + Double($0) * 1000) }))
        #expect(blind.moving == 3)
        #expect(blind.points == 0)

        // 13 points 111 m apart whose dist says 0.1 m a second: all slow, over 10 s.
        let slow = F.summarise(Self.track((0..<13).map {
            Self.p(0, lat: 51.5 + 0.001 * Double($0), t: Self.t0 + Double($0) * 1000, dist: 0.1 * Double($0))
        }))
        #expect(slow.moving == nil)
        #expect(slow.distance == 1.2000000000000002)
    }

    @Test func cadence() {
        let pts = [Self.p(0, cad: 80), Self.p(1, cad: 90)]
        for sport in [SportID.run, .walk, .hike] {
            let s = F.summarise(Self.track(pts, sport: sport))
            #expect(s.cadence == 170 && s.cadenceUnit == .spm, "\(sport)")
        }
        let ride = F.summarise(Self.track(pts, sport: .ride))
        #expect(ride.cadence == 85 && ride.cadenceUnit == .rpm)
        let row = F.summarise(Self.track(pts, sport: .row))
        #expect(row.cadence == 85 && row.cadenceUnit == .spm)
        for sport in [SportID.swim, nil] {
            let s = F.summarise(Self.track(pts, sport: sport))
            #expect(s.cadence == nil && s.cadenceUnit == nil)
        }
        // The track's own ride wins over the tracker's run.
        let own = F.summarise(Self.track([Self.p(0, cad: 80), Self.p(1, cad: 80)], sport: .ride), sport: .run)
        #expect(own.cadence == 80 && own.cadenceUnit == .rpm)
        // No sport in the file: the tracker's.
        #expect(F.summarise(Self.track(pts), sport: .ride).cadenceUnit == .rpm)
        // A total cadence of 0 is no reading: the points'.
        let zero = F.summarise(Self.track([Self.p(0, cad: 80)], sport: .ride, totals: WorkoutTotals(cadence: 0)))
        #expect(zero.cadence == 80)
    }

    @Test func heartRateAndOrder() {
        let s = F.summarise(Self.track([Self.p(0, hr: 0), Self.p(1, hr: 150), Self.p(2, hr: 161)]))
        #expect(s.hr == 155.5)
        #expect(s.hrMax == 161)
        #expect(F.summarise(Self.track([Self.p(0, hr: 150)], totals: WorkoutTotals(hr: 0))).hr == 0)

        // No track times: the first and the last point's, not the min and max.
        let order = F.summarise(Self.track([Self.p(5), Self.p(1), Self.p(3)]))
        #expect(order.startedAt == "2026-10-20T07:00:05.000Z")
        #expect(order.endedAt == "2026-10-20T07:00:03.000Z")

        // Nothing at all.
        #expect(F.summarise(ParsedWorkout()) == WorkoutSummary())
    }

    @Test func benchPausedRun() throws {
        let paused = try J.parsed("encoded/bench-paused.gpx")
        let run = F.summarise(paused.workouts[0])
        #expect(run.moving == 1895)
        #expect(run.cadence == 170 && run.cadenceUnit == .spm)
        #expect(run.calories == nil)
        let ride = F.summarise(paused.workouts[1])
        #expect(ride.cadence == nil && ride.hr == nil && ride.hrMax == nil && ride.elevation == nil)
        #expect(ride.moving == 490)
    }

    @Test func sportNamed() {
        let rows: [(SourceValue?, Bool)] = [(.number(0), false), (.number(255), false), (.number(3), true),
                                            (.number(1.5), false), (.text("12"), false), (.text(" "), false),
                                            (.text("Yoga"), true), (nil, false), (.text(" 12 "), false),
                                            (.text("kayaking"), true), (.number(-1), false), (.number(.nan), false)]
        for (code, named) in rows {
            #expect(F.summarise(ParsedWorkout(sourceSport: code)).sportNamed == named, "\(String(describing: code))")
        }
        #expect(F.summarise(ParsedWorkout(sport: .run)).sportNamed)
    }

    @Test func importProblem() {
        let at = "2026-10-20T07:00:00.000Z"
        #expect(F.importProblem(WorkoutSummary(), cal: cal) == .noStart)
        #expect(F.importProblem(WorkoutSummary(startedAt: "x", distance: 10), cal: cal) == .noStart)
        #expect(F.importProblem(WorkoutSummary(startedAt: "", distance: 10), cal: cal) == .noStart)
        #expect(F.importProblem(WorkoutSummary(startedAt: at), cal: cal) == .noFigures)
        #expect(F.importProblem(WorkoutSummary(startedAt: at, distance: 0, moving: 0), cal: cal) == .noFigures)
        #expect(F.importProblem(WorkoutSummary(startedAt: at, moving: 1), cal: cal) == nil)
        #expect(F.importProblem(WorkoutSummary(startedAt: at, distance: 1), cal: cal) == nil)
        #expect(F.importProblem(WorkoutSummary(startedAt: at, distance: .nan, moving: -1), cal: cal) == .noFigures)
        // The local forms a summary's start may hold (Date.parse).
        #expect(F.importProblem(WorkoutSummary(startedAt: "2026-10-20T07:00:00", distance: 1), cal: cal) == nil)
        #expect(ImportProblem.noStart.rawValue == "no-start" && ImportProblem.noFigures.rawValue == "no-figures")
    }

    // MARK: 5.2.8 sourceIdOf, sportFromFit

    @Test func sourceIds() {
        func gpx(_ time: String?, _ points: [TrackPoint]) -> String? {
            let w = ParsedWorkout(points: points)
            return F.sourceId(ParsedWorkoutFile(format: .gpx, time: time, workouts: [w]), workout: w)
        }
        let seven = Self.t0
        #expect(gpx("2026-10-20T06:59:00.000Z", [TrackPoint(lat: 51.5, lon: -0.1),
                                                 TrackPoint(lat: 51.6, lon: -0.1, t: seven)]) == "gpx:2e2b67bb")
        #expect(WorkoutRoute.hash32("2026-10-20T06:59:00.000Z|2026-10-20T07:00:00.000Z|51.50000|-0.10000") == 0x2e2b_67bb)
        #expect(gpx(nil, [TrackPoint(lat: 1.000005, lon: 2.123456789)]) == "gpx:a924acdb")
        #expect(gpx(nil, []) == nil)
        #expect(F.sourceId(ParsedWorkoutFile(format: .gpx)) == nil)
        #expect(gpx(nil, [TrackPoint(lat: 51.5, lon: -0.12, t: 0)]) == "gpx:6746f0f1")
        #expect(gpx(nil, [TrackPoint(lat: 51.5, lon: -0.12)]) == "gpx:9fd81138")
        #expect(gpx(nil, [TrackPoint(lat: -0.000001, lon: 1.000005)]) == "gpx:64f76cf8")
        #expect(gpx(nil, [TrackPoint(lat: -0.0, lon: -0.000004)]) == "gpx:e556b6fc")
        #expect(WorkoutRoute.hash32("||0.00000|-0.00000") == 0xe556_b6fc)
        // A time but no position.
        #expect(gpx(nil, [TrackPoint(lat: nil, lon: nil, t: seven)]) != nil)

        func fit(_ id: FitFileId?, start: String?) -> String? {
            let w = ParsedWorkout(startedAt: start)
            return F.sourceId(ParsedWorkoutFile(format: .fit, fileId: id, workouts: [w]), workout: w)
        }
        #expect(fit(nil, start: nil) == nil)
        #expect(fit(nil, start: "2026-10-20T07:00:00.000Z") == "fit:dd942c79")
        #expect(fit(FitFileId(manufacturer: .number(1), serialNumber: .number(0), timeCreated: "2026-10-20T06:59:00.000Z"),
                    start: "2026-10-20T07:00:00.000Z") == "fit:93e5611d")
        #expect(WorkoutRoute.hash32("1|0|2026-10-20T06:59:00.000Z") == 0x93e5_611d)
    }

    @Test func sportFromFitCodes() {
        let codes: [(Double, SportID)] = [(1, .run), (2, .ride), (5, .swim), (11, .walk), (15, .row), (17, .hike)]
        for (code, sport) in codes { #expect(F.sportFromFit(.number(code)) == sport, "\(code)") }
        for code in [0, 3, 4, 6, 10, 12, 16, 254, 255, -1, 1.5, .nan] {
            #expect(F.sportFromFit(.number(code)) == nil, "\(code)")
        }
        #expect(F.sportFromFit(nil) == nil)
    }

    @Test func sportFromFitWords() {
        let words: [(String, SportID?)] = [
            ("running", .run), ("Running", .run), (" trail running ", .run), ("TrailRun", .run), ("VirtualRun", .run),
            ("treadmill_running", .run), ("RUNNING", .run), ("run\u{00A0}", .run),
            ("EBikeRide", .ride), ("E-Bike-Ride", .ride), ("mountain-biking", .ride), ("MountainBikeRide", .ride),
            ("GravelRide", .ride), ("bi\u{212A}ing", .ride),
            ("EMountainBikeRide", nil), ("Workout", nil),
            ("Swim", .swim), ("open water swimming", .swim), ("Walk", .walk), ("Hike", .hike),
            ("Rowing", .row), ("IndoorRowing", .row),
            // check-routes' sportFromFit group.
            ("trail running", .run), ("cycling", .ride), ("biking", .ride), ("Ride", .ride), ("VirtualRide", .ride),
            ("swimming", .swim), ("walking", .walk), ("hiking", .hike), ("indoor-rowing", .row),
            ("", nil), ("9", nil), ("transition", nil), ("yoga", nil), ("kayaking", nil), ("generic", nil),
        ]
        for (word, sport) in words { #expect(F.sportFromFit(.text(word)) == sport, "\(word)") }
        // C-179: the JS returns an Object.prototype member for these; own keys only here.
        for word in ["constructor", "CONSTRUCTOR", "__proto__", " Constructor "] {
            #expect(F.sportFromFit(.text(word)) == nil, "\(word)")
        }
    }

    /// Node: a GPX type of `__proto__` makes the JS's `track.sport`
    /// `Object.prototype` (truthy), so the tracker's sport is never read and
    /// the cadence is null. Swift's sport is nil (C-179), so the tracker's
    /// run reads 152 spm: a difference that stands (own keys only).
    @Test func protoTypeCadence() throws {
        let text = "<gpx><trk><type>__proto__</type><trkseg>"
            + (0..<3).map { "<trkpt lat=\"51.5\(Int($0))\" lon=\"-0.1\"><cad>76</cad></trkpt>" }.joined()
            + "</trkseg></trk></gpx>"
        let parsed = try F.parse(text: text, cal: cal)
        #expect(parsed.workouts[0].sport == nil)
        #expect(parsed.workouts[0].sourceSport == .text("__proto__"))
        let s = F.summarise(parsed.workouts[0], sport: .run)
        #expect(s.cadence == 152 && s.cadenceUnit == .spm)
        #expect(s.sportNamed)
    }

    // MARK: 5.2.9 parseWorkoutFile, fileProblemLine

    @Test func parseWorkoutFile() throws {
        let fit = try J.bytes("encoded/spec-plain.fit")
        let parsedFit = try F.parse(bytes: fit, cal: cal)
        #expect(parsedFit.format == .fit && parsedFit.workouts.count == 2)
        // A slice whose indices don't start at 0.
        let sliced = (Data([1, 2, 3]) + fit).dropFirst(3)
        #expect(try F.parse(bytes: sliced, cal: cal) == parsedFit)

        let text = "<gpx><trk><trkseg><trkpt lat=\"51.5\" lon=\"-0.1\"/></trkseg></trk></gpx>"
        let withBom = try F.parse(bytes: Data([0xEF, 0xBB, 0xBF]) + Data(text.utf8), cal: cal)
        #expect(withBom.format == .gpx && withBom.workouts.count == 1)
        #expect(try F.parse(text: text, cal: cal).workouts.count == 1)
        #expect(throws: FileProblem.empty) { try F.parse(text: "<gpx></gpx>", cal: cal) }
        #expect(throws: FileProblem.empty) { try F.parse(text: "<gpx ", cal: cal) }
        #expect(throws: FileProblem.empty) { try F.parse(bytes: J.bytes("encoded/spec-fileid-only.fit"), cal: cal) }
        #expect(throws: FileProblem.unknown) { try F.parse(bytes: Data(), cal: cal) }
        #expect(throws: FileProblem.unknown) { try F.parse(text: "", cal: cal) }
        #expect(throws: FileProblem.empty) {
            try F.parse(bytes: Data("<gpx>".utf8) + Data([0xFF]) + Data("</gpx>".utf8), cal: cal)
        }
        #expect(throws: FileProblem.unknown) { try F.parse(text: "hello", cal: cal) }
        #expect(throws: FileProblem.damaged) { try F.parse(text: "<gpx><trk>", cal: cal) }
    }

    /// Node: `TextDecoder` and `String(decoding:as:)` repair invalid UTF-8
    /// alike (one U+FFFD per maximal subpart); a BOM inside the text stays.
    @Test func invalidUTF8() throws {
        let rows: [([UInt8], String)] = [
            ([0xC0, 0x80], "\u{FFFD}\u{FFFD}"), ([0xED, 0xA0, 0x80], "\u{FFFD}\u{FFFD}\u{FFFD}"),
            ([0xF4, 0x90, 0x80, 0x80], "\u{FFFD}\u{FFFD}\u{FFFD}\u{FFFD}"), ([0xE0, 0x80], "\u{FFFD}\u{FFFD}"),
            ([0xE2, 0x82], "\u{FFFD}"), ([0xE2, 0x82, 0x41], "\u{FFFD}A"), ([0xF0, 0x9F, 0x98], "\u{FFFD}"),
            ([0xF0, 0x9F, 0x98, 0x41], "\u{FFFD}A"), ([0x80, 0x80], "\u{FFFD}\u{FFFD}"),
            ([0xFF, 0xFE], "\u{FFFD}\u{FFFD}"), ([0xC2], "\u{FFFD}"),
            ([0xF8, 0x88, 0x80, 0x80, 0x80], "\u{FFFD}\u{FFFD}\u{FFFD}\u{FFFD}\u{FFFD}"),
            ([0xE0, 0xA0, 0xC0], "\u{FFFD}\u{FFFD}"), ([0xF5, 0x80], "\u{FFFD}\u{FFFD}"),
            ([0xEF, 0xBB, 0xBF], "\u{FEFF}"), ([0xC3, 0xA9], "\u{E9}"),
        ]
        for (bytes, want) in rows {
            let file = Data("<gpx><trk><name>a".utf8) + Data(bytes)
                + Data("b</name><trkseg><trkpt lat=\"1\" lon=\"1\"/></trkseg></trk></gpx>".utf8)
            let name = try F.parse(bytes: file, cal: cal).workouts.first?.name
            #expect(name.map { Array($0.unicodeScalars) } == Array("a\(want)b".unicodeScalars), "\(bytes)")
        }
    }

    /// A file from anyone, named to break the sentence it is said in.
    @Test func aFileNamedToMislead() {
        func says(_ name: String, _ line: String) -> Bool {
            F.problemLine(name: name, problem: .damaged).unicodeScalars.elementsEqual(line.unicodeScalars)
        }
        #expect(says("run \u{202E}xpg.gpx", "Couldn’t read run \u{202E}xpg.gpx\u{202C}: it’s damaged or incomplete."))
        #expect(says("one\n\n\n\ntwo.gpx", "Couldn’t read one two.gpx: it’s damaged or incomplete."))
        #expect(says("\u{200B}\u{2060}", "Couldn’t read this file: it’s damaged or incomplete."))
    }

    @Test func problemLines() {
        #expect(F.problemLine(name: "morning.fit", problem: .damaged) == "Couldn’t read morning.fit: it’s damaged or incomplete.")
        #expect(F.problemLine(name: "big ride.gpx", problem: .tooBig)
            == "Couldn’t read big ride.gpx: it’s too big to read in this browser.")
        #expect(F.problemLine(name: "", problem: .empty) == "Couldn’t read this file: it holds no workouts.")
        #expect(F.problemLine(name: "  ", problem: .unknown) == "Couldn’t read this file: it isn’t a GPX or FIT file.")
        #expect(F.problemLine(name: nil, problem: FileProblem(rawValue: "nope")) == "Couldn’t read this file: it isn’t a GPX or FIT file.")
        #expect(F.problemLine(name: " x.gpx ", problem: nil) == "Couldn’t read x.gpx: it isn’t a GPX or FIT file.")
        #expect(FileProblem.allCases.map(\.rawValue) == ["unknown", "damaged", "empty", "too-big"])
    }

    // MARK: 5.4 previewFile and the samples

    @Test func previewFileShapes() {
        func problem(_ input: WorkoutFileInput) -> FileProblem? {
            if case .failure(let p) = F.previewFile(input, sport: nil, routes: nil, cal: cal) { p } else { nil }
        }
        #expect(problem(.text("hello")) == .unknown)
        #expect(problem(.text("<gpx><trk>")) == .damaged)
        #expect(problem(.text("<gpx></gpx>")) == .empty)
        #expect(problem(.bytes(Data())) == .unknown)
        #expect(problem(.bytes(Data("hello".utf8))) == .unknown)
    }

    @Test func samples() throws {
        typealias Row = (file: String, index: Int, summary: WorkoutSummary, sourceId: String, rkey: String,
                         pub: (chars: Int, points: Int, hash: UInt32, start: String),
                         priv: (chars: Int, points: Int, hash: UInt32, start: String))
        let rows: [Row] = [
            ("samples/run-morning.gpx", 0,
             WorkoutSummary(sport: .run, sportNamed: true, startedAt: "2026-10-17T08:20:00.000Z",
                            endedAt: "2026-10-17T09:02:30.000Z", distance: 8399.87057376107, moving: 2550, elevation: 68.7,
                            hr: 152.94788858939802, hrMax: 155, cadence: 170.0305480682839, cadenceUnit: .spm,
                            calories: nil, points: 1113),
             "gpx:e9e5dece", "3my2ntain22b5", (413, 112, 1_027_044_580, "an_yGhpz_EaBEeB?aBBgBJyA"),
             (377, 99, 1_421_313_812, "_m~xG~zz_EsDwAaDgAcD}@uC")),
            ("samples/run-archive.gpx", 0,
             WorkoutSummary(sport: .run, sportNamed: true, startedAt: "2026-09-18T07:30:00.000Z",
                            endedAt: "2026-09-18T08:04:00.000Z", distance: 6400.05074645355, moving: 2040,
                            elevation: 53.599999999999994, hr: 148.9568261376896, hrMax: 151, cadence: 168,
                            cadenceUnit: .spm, calories: nil, points: 857),
             "gpx:297cf3d5", "3mvrnj545k2nb", (292, 79, 1_964_384_162, "ml_yGnl{_EqCtBuBlBiBvB_B"),
             (363, 97, 1_774_813_383, "_m~xG~zz_E}MrFkHfDsBfAoB")),
            ("samples/run-archive.gpx", 1,
             WorkoutSummary(sport: .run, sportNamed: true, startedAt: "2026-09-25T07:30:00.000Z",
                            endedAt: "2026-09-25T08:18:00.000Z", distance: 9000.538774519848, moving: 2880,
                            elevation: 89.9, hr: 151.02, hrMax: 153, cadence: 167.94, cadenceUnit: .spm, calories: nil,
                            points: 1200),
             "gpx:d59dd311", "3mwdarldfk2mh", (428, 115, 429_502_229, "ca_yGbb|_EyCvH_ApC{@lCs@"),
             (414, 109, 1_543_011_883, "_m~xG~zz_EcGbOqIbSwBnFiC")),
            ("samples/rides.fit", 0,
             WorkoutSummary(sport: .ride, sportNamed: true, startedAt: "2026-10-17T14:00:00.000Z",
                            endedAt: "2026-10-17T14:55:00.000Z", distance: 24603.41, moving: 3300, elevation: 180,
                            hr: 139, hrMax: 141, cadence: 86, cadenceUnit: .rpm, calories: 578, points: 3033),
             "fit:ad8d0f79", "3my3at7ha226x", (758, 197, 3_126_089_469, "cj_yGhd|_EkFlKwFxLsFpMwF"),
             (751, 194, 912_602_111, "_m~xG~zz_EiCjDsC`EiCzDqC")),
            ("samples/rides.fit", 1,
             WorkoutSummary(sport: .run, sportNamed: true, startedAt: "2026-10-17T15:00:00.000Z",
                            endedAt: "2026-10-17T15:26:00.000Z", distance: 5100.31, moving: 1560, elevation: 25,
                            hr: 158, hrMax: 160, cadence: 172, cadenceUnit: .spm, calories: 325, points: 680),
             "fit:ad8d0f79", "3my3e6ioj226x", (243, 64, 2_309_783_892, "ul~xGnk|_EZxE\\vD\\xC`@jCd"),
             (326, 89, 3_882_921_992, "_m~xG~zz_EWfCSjCKxCExC@z")),
        ]
        func close(_ a: Double?, _ b: Double?) -> Bool {
            guard let a, let b else { return a == nil && b == nil }
            return a == b || abs(a - b) <= 1e-12 * max(abs(a), abs(b))
        }
        for row in rows {
            let bytes = try J.bytes(row.file)
            let sport: SportID = row.file.hasSuffix(".fit") ? .ride : .run
            let input: WorkoutFileInput = row.file.hasSuffix(".fit") ? .bytes(bytes) : .text(F.gpxText(bytes))
            var summaries: [WorkoutSummary] = []
            for routes in [RouteVisibility?.none, .public, .private] {
                let previews = try F.previewFile(input, sport: sport, routes: routes, cal: cal).get()
                let p = try #require(previews.dropFirst(row.index).first)
                summaries.append(p.summary)
                #expect(p.index == row.index)
                #expect(p.sourceId == row.sourceId && p.rkey == row.rkey && p.problem == nil, "\(row.file)")
                let want = routes == .public ? row.pub : row.priv
                if let routes {
                    let route = try #require(p.route, "\(row.file) \(routes)")
                    let line = try #require(route.polyline)
                    #expect(line.utf8.count == want.chars, "\(row.file) \(routes)")
                    #expect(WorkoutRoute.decodePolyline(line).count == want.points, "\(row.file) \(routes)")
                    #expect(WorkoutRoute.hash32(line) == want.hash, "\(row.file) \(routes)")
                    #expect(line.hasPrefix(want.start), "\(row.file) \(routes)")
                    #expect(route.trimmed == (routes == .public ? 500 : nil))
                } else {
                    #expect(p.route == nil)
                }
            }
            // The same summary for every routes setting.
            #expect(Set(summaries).count == 1)
            let s = summaries[0], w = row.summary
            #expect(s.sport == w.sport && s.sportNamed == w.sportNamed && s.startedAt == w.startedAt
                && s.endedAt == w.endedAt && s.cadenceUnit == w.cadenceUnit && s.points == w.points, "\(row.file)")
            for (a, b) in [(s.distance, w.distance), (s.moving, w.moving), (s.elevation, w.elevation), (s.hr, w.hr),
                           (s.hrMax, w.hrMax), (s.cadence, w.cadence), (s.calories, w.calories)] {
                #expect(close(a, b), "\(row.file) #\(row.index): \(String(describing: a)) != \(String(describing: b))")
            }
        }
        for routes in [RouteVisibility?.none, .public, .private] {
            let broken = F.previewFile(.text(F.gpxText(try J.bytes("samples/broken.gpx"))), sport: .run, routes: routes,
                                       cal: cal)
            #expect(broken == .failure(.damaged))
        }
    }

    @Test func sampleHeads() throws {
        let morning = try J.parsed("samples/run-morning.gpx")
        #expect(morning.name == "Morning run" && morning.time == "2026-10-17T08:20:00.000Z")
        #expect(morning.workouts.map(\.name) == ["Morning run"])
        #expect(morning.workouts.map(\.sourceSport) == [.text("running")])
        let archive = try J.parsed("samples/run-archive.gpx")
        #expect(archive.name == "Runs" && archive.time == "2026-09-25T08:18:00.000Z")
        #expect(archive.workouts.count == 2)
        let rides = try J.parsed("samples/rides.fit")
        #expect(rides.fileId == FitFileId(type: .number(4), manufacturer: .number(255), product: .number(1),
                                          serialNumber: .number(3_141_592_653), timeCreated: "2026-10-17T15:26:00.000Z"))
        #expect(rides.activity == FitActivity(timestamp: "2026-10-17T15:26:00.000Z", timer: nil, sessions: .number(2)))
        #expect(rides.workouts.map(\.laps.count) == [1, 1])
        for name in ["run-morning.gpx", "run-archive.gpx", "rides.fit", "broken.gpx"] {
            let head = try J.bytes("samples/\(name)").prefix(64)
            #expect(WorkoutFileReader.sniffFormat(head, name: name)?.rawValue == String(name.suffix(3)), "\(name)")
        }
    }
}
