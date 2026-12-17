// FitDecoder: `src/utils/routeParse.js#parseFit` and `fitWorkouts`
// (docs/ios/port/09-utils-workouts-routes.md §2.2.4 to §2.2.7, vectors
// §5.2.2 to §5.2.4 and §5.2.6), over S0.8's encoded files. `FitBytes`
// builds a few more files by hand (little endian, both CRCs); what the
// web reads from those exact bytes was taken with Node 22 from the web
// module (K2.1c's differential run): rows marked Node.

import Foundation
import Testing
@testable import TrackerKit

/// A FIT file built by hand: a 14-byte header, little-endian definitions,
/// both CRCs. A helper, not a suite.
enum FitBytes {
    /// 2026-10-20T07:00:00Z in FIT seconds.
    static let t0: UInt64 = 1_161_414_000

    static func le(_ v: UInt64, _ n: Int) -> [UInt8] { (0..<n).map { UInt8(truncatingIfNeeded: v >> (8 * $0)) } }

    static func crc(_ b: [UInt8]) -> UInt16 { b.withUnsafeBytes { FitDecoder.crc($0, 0..<b.count) } }

    static func file(_ body: [UInt8]) -> Data {
        var head: [UInt8] = [14, 0x20] + le(2156, 2) + le(UInt64(body.count), 4) + Array(".FIT".utf8)
        head += le(UInt64(crc(head)), 2)
        let all = head + body
        return Data(all + le(UInt64(crc(all)), 2))
    }

    /// A definition: its local type, global number and fields (number, size, base type).
    static func define(_ local: UInt8, _ global: UInt16, _ fields: [(UInt8, UInt8, UInt8)]) -> [UInt8] {
        [0x40 | local, 0, 0] + le(UInt64(global), 2) + [UInt8(fields.count)] + fields.flatMap { [$0.0, $0.1, $0.2] }
    }

    /// Records (local 0: timestamp, lat, lon) at `records` seconds after
    /// t0, each before the session of the same index when there is one, and
    /// sessions (local 1: start_time, timestamp, sport) with no elapsed
    /// time, so none is timed: a nil start is the uint32 invalid value.
    static func sessions(_ sessions: [(start: Int?, end: Int, sport: UInt8)], records: [Int] = []) -> Data {
        var body = define(0, 20, [(253, 4, 0x86), (0, 4, 0x85), (1, 4, 0x85)])
            + define(1, 18, [(2, 4, 0x86), (253, 4, 0x86), (5, 1, 0x00)])
        func record(_ s: Int) -> [UInt8] {
            let lat = Int32(((51.5 + Double(s) * 1e-4) * 2_147_483_648 / 180).rounded())
            let lon = Int32((-0.1 * 2_147_483_648 / 180).rounded())
            return [0] + le(t0 + UInt64(s), 4) + le(UInt64(UInt32(bitPattern: lat)), 4)
                + le(UInt64(UInt32(bitPattern: lon)), 4)
        }
        for i in 0..<max(sessions.count, records.count) {
            if i < records.count { body += record(records[i]) }
            if i < sessions.count {
                let s = sessions[i]
                body += [1] + le(s.start.map { t0 + UInt64($0) } ?? 0xFFFF_FFFF, 4) + le(t0 + UInt64(s.end), 4)
                    + [s.sport]
            }
        }
        return file(body)
    }
}

@Suite struct FitDecoderTests {
    typealias J = WorkoutFileJSON
    let cal = WorkoutFileJSON.london

    func parse(_ path: String) throws -> ParsedWorkoutFile { try FitDecoder.parse(J.bytes(path), cal: cal) }

    func problem(_ path: String) throws -> FileProblem? {
        let bytes = try J.bytes(path)
        do throws(FileProblem) {
            _ = try FitDecoder.parse(bytes, cal: cal)
            return nil
        } catch {
            return error
        }
    }

    /// `[sport, start, end, points]` per workout.
    func rows(_ f: ParsedWorkoutFile) -> [String] {
        f.workouts.map { "\($0.sport?.rawValue ?? "nil") \($0.startedAt ?? "nil") \($0.endedAt ?? "nil") \($0.points.count)" }
    }

    // MARK: 5.2.2 CRC

    @Test func crc() {
        #expect(FitBytes.crc(Array("123456789".utf8)) == 47933)
        #expect(FitBytes.crc([]) == 0)
        #expect(FitBytes.crc([0x00]) == 0)
        #expect(FitBytes.crc([0xFF]) == 16448)
        #expect(FitBytes.crc([0x0E, 0x20, 0x54, 0x08, 0xEC, 0x01, 0x00, 0x00, 0x2E, 0x46, 0x49, 0x54]) == 0x0CA7)
        // A range inside a buffer.
        let padded: [UInt8] = [9, 9] + Array("123456789".utf8) + [9]
        #expect(padded.withUnsafeBytes { FitDecoder.crc($0, 2..<11) } == 0xBB3D)
    }

    // MARK: 5.2.3 Layouts

    @Test func layouts() throws {
        let plainBytes = [UInt8](try J.bytes("encoded/spec-plain.fit"))
        #expect(Array(plainBytes.prefix(14)) == [0x0E, 0x20, 0x54, 0x08, 0xEC, 0x01, 0x00, 0x00, 0x2E, 0x46, 0x49, 0x54,
                                                 0xA7, 0x0C])
        let plain = try parse("encoded/spec-plain.fit")
        let rows: [(String, Int, String, [UInt8])] = [
            ("spec-plain", 508, "7284a85130d8fd2f", [0x63, 0xC7]),
            ("spec-big-endian", 508, "98d6632fae22a0e2", [0x1C, 0x46]),
            ("spec-compressed", 506, "220668afb8d7a6bc", [0x86, 0xCB]),
            ("spec-developer", 532, "dedb319fc85d4ebc", [0x59, 0xC0]),
            ("spec-header12", 506, "752de67d9cc6adcd", [0xE4, 0xEC]),
            ("spec-all", 532, "6a9c6d82eaa3407c", [0x0A, 0xCE]),
        ]
        for (name, size, sha, fileCrc) in rows {
            let bytes = [UInt8](try J.bytes("encoded/\(name).fit"))
            #expect(bytes.count == size, "\(name)")
            #expect(Self.sha(bytes) == sha, "\(name)")
            #expect(Array(bytes.suffix(2)) == fileCrc, "\(name)")
            #expect(try parse("encoded/\(name).fit") == plain, "\(name) parses as plain")
        }
    }

    @Test func plainParse() throws {
        let f = try parse("encoded/spec-plain.fit")
        #expect(f.format == .fit && f.name == nil)
        #expect(f.time == "2026-10-20T06:59:00.000Z")
        #expect(f.fileId == FitFileId(type: .number(4), manufacturer: .number(1), product: .number(3121),
                                      serialNumber: .number(3_141_592_653), timeCreated: "2026-10-20T06:59:00.000Z"))
        #expect(f.activity == FitActivity(timestamp: "2026-10-20T07:10:40.000Z", timer: nil, sessions: .number(2)))
        #expect(f.workouts.count == 2)
        let run = f.workouts[0]
        #expect(run.sport == .run && run.sourceSport == .number(1) && run.subSport == nil && run.name == nil)
        #expect(run.startedAt == "2026-10-20T07:00:00.000Z" && run.endedAt == "2026-10-20T07:00:50.000Z")
        #expect(run.points.count == 6)
        #expect(run.points.first == TrackPoint(lat: 51.50000003166497, lon: -0.09999996051192284, ele: 12,
                                               t: 1_792_479_600_000, hr: 140, cad: 84.5, dist: 0, speed: 3.34, seg: 0))
        #expect(run.points.last == TrackPoint(lat: 51.501499973237514, lon: -0.09999996051192284, ele: 17,
                                              t: 1_792_479_650_000, hr: 145, cad: 84.5, dist: 167, speed: 3.34, seg: 0))
        #expect(run.totals == WorkoutTotals(distance: 167, elapsed: 50, timer: 49.5, moving: nil, ascent: .number(5),
                                            hr: 142, hrMax: 145, cadence: 84.5, calories: .number(12)))
        #expect(run.laps == [FitLap(start: 1_792_479_600_000, ts: 1_792_479_650_000, elapsed: 50, timer: 50, distance: 167)])
        let ride = f.workouts[1]
        #expect(ride.sport == .ride && ride.sourceSport == .number(2))
        #expect(ride.startedAt == "2026-10-20T07:10:00.000Z" && ride.endedAt == "2026-10-20T07:10:30.000Z")
        #expect(ride.points.count == 4)
    }

    @Test func benchFiles() throws {
        let plain = try parse("encoded/bench-plain.fit")
        #expect(plain.workouts.map(\.points.count) == [361, 361])
        #expect(plain.workouts[0].totals == WorkoutTotals(distance: 5012.34, elapsed: 1800, timer: 1795.5, moving: nil,
                                                          ascent: .number(42), hr: 151, hrMax: 178, cadence: 84.5,
                                                          calories: .number(412)))
        // Every compressed timestamp exact: the other layouts read as the plain file.
        for name in ["bench-fancy", "bench-short", "bench-big-endian-compressed"] {
            #expect(try parse("encoded/\(name).fit") == plain, "\(name)")
        }
        // A run alone then a ride alone, chained: the same two workouts; each file's lap is read for both.
        let chained = try parse("encoded/bench-chained.fit")
        #expect(chained.workouts.map(\.points) == plain.workouts.map(\.points))
        #expect(chained.workouts.map(\.totals) == plain.workouts.map(\.totals))
        #expect(chained.workouts.map(\.laps) == plain.workouts.map { $0.laps + $0.laps })
        #expect(try parse("encoded/bench-records-only.fit").workouts.map(\.points.count) == [361])
        #expect(try parse("encoded/bench-relative-time.fit").time == nil)
        #expect(try parse("encoded/bench-fileid-only.fit").workouts.isEmpty)
    }

    // MARK: 5.2.4 Failures and files

    @Test func failures() throws {
        let rows: [(String, FileProblem)] = [
            ("spec-bad-crc", .damaged), ("spec-header-crc-flipped", .damaged), ("spec-header-crc-zero", .damaged),
            ("two-records-file-crc-zero", .damaged), ("spec-less-3", .damaged), ("spec-less-20", .damaged),
            ("spec-first-11", .unknown), ("spec-first-4", .unknown), ("forty-sevens", .unknown),
            ("spec-byte-8-slash", .unknown), ("spec-first-12", .damaged), ("spec-first-14", .damaged),
            ("spec-local-9", .damaged), ("bench-bad-crc", .damaged), ("bench-header-crc-flipped", .damaged),
            ("bench-byte-200-flipped", .damaged), ("bench-less-20", .damaged),
        ]
        for (name, want) in rows { #expect(try problem("encoded/\(name).fit") == want, "\(name)") }
        #expect(try problem("encoded/two-records-header-crc-zero.fit") == nil)
        #expect(try parse("encoded/two-records-header-crc-zero.fit").workouts.count == 1)
        #expect(try parse("encoded/spec-trailing-junk.fit").workouts.count == 2)
        #expect(throws: FileProblem.unknown) { try FitDecoder.parse(Data(), cal: cal) }
    }

    @Test func chainedAndTwice() throws {
        let chained = try parse("encoded/spec-chained-serial-7.fit")
        #expect(chained.workouts.count == 4)
        #expect(chained.time == "2026-10-20T06:59:00.000Z")
        #expect(chained.fileId?.serialNumber == .number(3_141_592_653))
        let twice = try parse("encoded/spec-twice.fit")
        #expect(twice.workouts.map { "\($0.sport?.rawValue ?? "nil") \($0.points.count) \($0.laps.count)" }
            == ["run 12 2", "run 12 2", "ride 8 2", "ride 8 2"])
    }

    @Test func relativeTimeAndRecordsOnly() throws {
        let relative = try parse("encoded/spec-relative-time.fit")
        #expect(relative.time == nil && relative.fileId?.timeCreated == nil)
        let records = try parse("encoded/spec-records-only.fit")
        #expect(records.workouts.count == 1)
        let w = records.workouts[0]
        #expect(w.sport == nil && w.sourceSport == nil && w.totals == nil)
        #expect(w.startedAt == "2026-10-20T07:00:00.000Z" && w.endedAt == "2026-10-20T07:00:50.000Z")
        #expect(w.points.count == 6)
    }

    // MARK: 5.2.4 Hand-built files

    @Test func rangeErrorsAreDamaged() throws {
        for name in ["raw-session-start-1e300", "raw-session-elapsed-1e13", "raw-fileid-created-1e300",
                     "raw-activity-3e38", "raw-untimed-session-ts-1e300"] {
            let bytes = try J.bytes("encoded/\(name).fit")
            #expect(try problem("encoded/\(name).fit") == .damaged, "\(name)")
            #expect(WorkoutFile.previewFile(.bytes(bytes), sport: nil, routes: .private, cal: cal) == .failure(.damaged))
        }
    }

    @Test func extendedYears() throws {
        let nine = 1_792_486_800_000.0 // 2026-10-20T09:00:00Z
        let start3e11 = try parse("encoded/raw-session-start-3e11.fit")
        #expect(start3e11.workouts.map(\.startedAt) == ["+011496-08-14T05:20:00.000Z"])
        #expect(start3e11.workouts.map(\.endedAt) == ["+011496-08-14T05:36:40.000Z"])
        let p1 = WorkoutFile.previews(start3e11, sport: nil, routes: nil, cal: cal)
        #expect(p1.map(\.problem) == [.noFigures] && p1.map(\.rkey) == [nil])

        let minus = try parse("encoded/raw-session-elapsed-minus-1e11.fit")
        #expect(minus.workouts.map(\.endedAt) == ["-001143-12-04T21:13:20.000Z"])
        #expect(minus.workouts.map(\.points.count) == [0])
        let p2 = WorkoutFile.previews(minus, sport: nil, routes: nil, cal: cal)
        #expect(p2.map(\.sourceId) == ["fit:dd942c79"] && p2.map(\.rkey) == ["3myc2qxaj222c"] && p2.map(\.problem) == [nil])
        let t2 = WorkoutRoute.importTimes(startedAt: p2[0].summary.startedAt, endedAt: p2[0].summary.endedAt,
                                          nowMs: nine, cal: cal)
        #expect(t2?.startedAt == "2026-10-20T07:00:00.000Z" && t2?.endedAt == nil)

        let untimed = try parse("encoded/raw-untimed-session-ts-3e11.fit")
        #expect(rows(untimed) == ["run 2026-10-20T07:00:00.000Z +011496-08-14T05:20:00.000Z 2"])
        let p3 = WorkoutFile.previews(untimed, sport: nil, routes: nil, cal: cal)
        #expect(p3.map(\.sourceId) == ["fit:dd942c79"] && p3.map(\.rkey) == ["3myc2qxaj222c"] && p3.map(\.problem) == [nil])
        let t3 = WorkoutRoute.importTimes(startedAt: p3[0].summary.startedAt, endedAt: p3[0].summary.endedAt,
                                          nowMs: nine, cal: cal)
        #expect(t3?.endedAt == "+011496-08-14T05:20:00.000Z")

        for name in ["raw-lap-1e300", "raw-session-ts-1e300"] {
            let f = try parse("encoded/\(name).fit")
            #expect(rows(f) == ["run 2026-10-20T07:00:00.000Z 2026-10-20T07:00:10.000Z 2"], "\(name)")
            #expect(f.workouts.map(\.laps.count) == [0], "\(name)")
        }
    }

    @Test func compressedAfterAFloatTimestamp() throws {
        let t0 = 1_792_479_600_000.0
        let rows: [(String, [Double?])] = [
            ("raw-compressed-5-12", [t0 + 250, t0 + 21_000, t0 + 28_000]),
            ("raw-compressed-0-7", [t0 + 250, t0 + 16_000, t0 + 23_000]),
            ("raw-compressed-16-23", [t0 + 250, t0 + 32_000, t0 + 39_000]),
        ]
        for (name, times) in rows {
            #expect(try parse("encoded/\(name).fit").workouts.first?.points.map(\.t) == times, "\(name)")
        }
    }

    // MARK: 5.2.6 Session order

    @Test func sessionOrder() throws {
        #expect(rows(try parse("encoded/order-1.fit")) == [
            "run 2026-10-20T07:05:00.000Z 2026-10-20T07:05:20.000Z 2",
            "ride nil 2026-10-20T07:05:30.000Z 0",
            "swim 2026-10-20T07:01:40.000Z 2026-10-20T07:02:00.000Z 2",
        ])
        #expect(rows(try parse("encoded/order-2.fit")) == [
            "ride 2026-10-20T07:01:40.000Z 2026-10-20T07:02:00.000Z 2",
            "run 2026-10-20T07:05:00.000Z 2026-10-20T07:05:20.000Z 2",
            "swim nil 2026-10-20T07:05:30.000Z 0",
        ])
        #expect(rows(try parse("encoded/order-3.fit")) == [
            "run 2026-10-20T07:00:00.000Z 2026-10-20T07:00:50.000Z 7",
            "swim 2026-10-20T07:00:00.000Z 2026-10-20T07:00:20.000Z 3",
            "ride 2026-10-20T07:01:40.000Z 2026-10-20T07:02:00.000Z 2",
        ])
        #expect(rows(try parse("encoded/spec-untimed-sessions.fit")) == [
            "run 2026-10-20T07:00:00.000Z 2026-10-20T07:00:50.000Z 10",
            "ride nil 2026-10-20T07:10:30.000Z 0",
        ])
    }

    static func sha(_ bytes: [UInt8]) -> String { SHA256.hash(bytes).prefix(8).map { String(format: "%02x", $0) }.joined() }

    /// Node: 12 untimed sessions, every third without a start (whose start
    /// is then its first record's), a record before each: V8's one run and
    /// binary insertion sort, and which records each untimed session takes.
    @Test func mixedStartsUnder64() throws {
        let sessions: [(start: Int?, end: Int, sport: UInt8)] = (0..<12).map { i in
            (i % 3 == 1 ? nil : ((i * 7) % 12) * 60, 1000 + i, [1, 2, 5, 11][i % 4])
        }
        let bytes = FitBytes.sessions(sessions, records: (0..<12).map { $0 * 10 })
        #expect(Self.sha([UInt8](bytes)) == "7274711a8858ee62" && bytes.count == 322)
        #expect(rows(try FitDecoder.parse(bytes, cal: cal)) == Self.mixedUnder64)
    }

    static let mixedUnder64 = [
        "run 2026-10-20T07:00:00.000Z 2026-10-20T07:16:40.000Z 1",
        "ride 2026-10-20T07:00:10.000Z 2026-10-20T07:16:41.000Z 1",
        "swim 2026-10-20T07:02:00.000Z 2026-10-20T07:16:42.000Z 1",
        "ride 2026-10-20T07:03:00.000Z 2026-10-20T07:16:49.000Z 7",
        "walk 2026-10-20T07:05:00.000Z 2026-10-20T07:16:51.000Z 2",
        "swim 2026-10-20T07:06:00.000Z 2026-10-20T07:16:46.000Z 0",
        "run 2026-10-20T07:08:00.000Z 2026-10-20T07:16:48.000Z 2",
        "walk 2026-10-20T07:09:00.000Z 2026-10-20T07:16:43.000Z 0",
        "run 2026-10-20T07:00:40.000Z 2026-10-20T07:16:44.000Z 1",
        "ride 2026-10-20T07:11:00.000Z 2026-10-20T07:16:45.000Z 1",
        "walk 2026-10-20T07:01:00.000Z 2026-10-20T07:16:47.000Z 2",
        "swim 2026-10-20T07:01:20.000Z 2026-10-20T07:16:50.000Z 3",
    ]

    /// Node: 70 sessions, every start shared by two: by start, ties in
    /// file order, as at any size when every session has a start.
    @Test func allStartsOver64() throws {
        let sessions: [(start: Int?, end: Int, sport: UInt8)] = (0..<70).map { i in
            (((i * 37) % 35) * 10, 5000 + i, [1, 2, 5][i % 3])
        }
        let bytes = FitBytes.sessions(sessions)
        #expect(Self.sha([UInt8](bytes)) == "0dfde0c301374a44" && bytes.count == 746)
        let f = try FitDecoder.parse(bytes, cal: cal)
        let want = sessions.indices.sorted { a, b in
            sessions[a].start! != sessions[b].start! ? sessions[a].start! < sessions[b].start! : a < b
        }
        #expect(f.workouts.map(\.endedAt) == want.map { ISOTime.string(ms: Double(FitBytes.t0 + 631_065_600 + UInt64(5000 + $0)) * 1000) })
        #expect(f.workouts.count == 70)
    }

    /// Node (K2.1c's verification, the same bytes from FitBytes copied to
    /// JS): 70 sessions with no start, ends falling, a record before each
    /// and 20 records after the last: file order, as at any size when no
    /// session has a start; each untimed session takes the record since the
    /// one before it, and the records after the last session go nowhere.
    @Test func noStartsOver64() throws {
        let sessions: [(start: Int?, end: Int, sport: UInt8)] = (0..<70).map { i in
            (nil, 2000 - i * 7, [1, 2, 5, 11, 17][i % 5])
        }
        let bytes = FitBytes.sessions(sessions, records: (0..<90).map { ($0 * 13) % 900 })
        #expect(Self.sha([UInt8](bytes)) == "7eaf347e2a5b73cd" && bytes.count == 1916)
        let at = { (s: Int) in ISOTime.string(ms: Double(FitBytes.t0 + 631_065_600 + UInt64(s)) * 1000) ?? "" }
        let names = ["run", "ride", "swim", "walk", "hike"]
        let want = (0..<70).map { i in "\(names[i % 5]) \(at((i * 13) % 900)) \(at(2000 - i * 7)) 1" }
        #expect(rows(try FitDecoder.parse(bytes, cal: cal)) == want)
    }
}
