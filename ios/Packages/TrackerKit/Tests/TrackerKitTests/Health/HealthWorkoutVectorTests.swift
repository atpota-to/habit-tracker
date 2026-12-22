// The rows of docs/ios/port/20-healthkit.md §11's workout table that 09's own
// functions answer: a Health workout's rkey, its times, which workouts are the
// same one, its cells and its route. The values are the web's (Node 22,
// `TZ=Europe/London`). What `HealthWorkouts` itself decides (its plan and its
// ledger, §7.6) is `HealthWorkoutTests`' (K3.7b).

import Foundation
import Testing
@testable import TrackerKit

@Suite struct HealthWorkoutVectorTests {
    static let cal = JSCalendar(timeZone: TimeZone(identifier: "Europe/London")!)
    static let id = "healthkit:8F4A2C1E-3B5D-4E6F-9A0B-1C2D3E4F5A6B"
    static let start = "2026-12-12T08:30:00.000Z"

    static func rkey(_ id: String?, _ start: String?) -> String? {
        WorkoutRoute.importRkey(id, startedAt: start, cal: cal)
    }

    @Test func rkeys() {
        let later = "2026-12-13T17:05:30.250Z"
        #expect(WorkoutRoute.hash32(Self.id) & 0x3ff == 60)
        #expect(Self.rkey(Self.id, Self.start) == "3n4hiioj6k23w")
        #expect(Self.rkey(Self.id, later) == "3n4kvrfeask3w")
        // Case changes the key, so a UUID is written as HealthKit prints it.
        #expect(Self.rkey(Self.id.lowercased(), Self.start) == "3n4hiioj6k2dw")
        #expect(Self.rkey(Self.id, "2026-12-12T08:30:00.123Z") == "3n4hiiomwns3w")
        let other = "healthkit:C0FFEE00-1111-2222-3333-444455556666"
        #expect(Self.rkey(other, Self.start) == "3n4hiioj6k2mg" && Self.rkey(other, later) == "3n4kvrfeaskmg")
        #expect(Self.rkey("healthkit:00000000-0000-0000-0000-000000000000", Self.start) == "3n4hiioj6k22x")
        #expect(Self.rkey("", Self.start) == nil && Self.rkey(Self.id, nil) == nil)
    }

    @Test func times() throws {
        func times(_ start: String, _ end: String?, now: String?) -> ImportTimes? {
            WorkoutRoute.importTimes(startedAt: start, endedAt: end, nowMs: JSDate.parseMs(now, cal: Self.cal), cal: Self.cal)
        }
        let end = "2026-12-12T09:22:10.000Z"
        #expect(times(Self.start, end, now: "2026-12-12T10:00:00.000Z") == ImportTimes(
            date: "2026-12-12", startedAt: Self.start, endedAt: end, createdAt: Self.start, backfill: false))
        // Exactly 48 hours is still today's news.
        #expect(times(Self.start, end, now: "2026-12-14T08:30:00.000Z")?.backfill == false)
        #expect(times(Self.start, end, now: "2026-12-14T08:30:00.001Z")?.backfill == true)
        #expect(times(Self.start, end, now: "2026-12-15T09:00:00.000Z")?.backfill == true)
        let night = try #require(times("2026-06-30T23:30:00.000Z", "2026-07-01T00:20:00.000Z", now: "2026-07-01T01:00:00.000Z"))
        #expect(night.date == "2026-07-01" && !night.backfill)
        #expect(times(Self.start, "2026-12-12T08:00:00.000Z", now: "2026-12-12T10:00:00.000Z")?.endedAt == nil)
        #expect(times(Self.start, end, now: nil)?.backfill == true)
    }

    @Test func theSameWorkout() {
        func same(_ a: String, _ da: Double?, _ b: String, _ db: Double?) -> Bool {
            WorkoutRoute.sameWorkout(startedAtA: "2026-12-12T\(a)Z", distanceA: da, startedAtB: "2026-12-12T\(b)Z", distanceB: db,
                                     cal: Self.cal)
        }
        #expect(same("08:30:02", 10200.4, "08:30:00", 10180))
        #expect(!same("08:30:02", 10200.4, "08:30:00", 9900))
        #expect(!same("08:30:02", 10200.4, "08:31:03", 10200.4))
        #expect(same("08:30:02", 10200.4, "08:30:00", nil))
        // The Watch, and another app's own record of the run.
        #expect(same("08:30:00", 10200.4, "08:30:41", 10105) && !same("08:30:00", 10200.4, "08:31:01", 10200))
        #expect([(10000, 10180), (10000, 10200), (10000, 10205), (10000, 10250), (0, 10000)].map {
            WorkoutRoute.sameDistance($0.0, $0.1)
        } == [true, true, false, false, false])
    }

    static func cells(_ sport: String, _ keys: [String], _ s: WorkoutSummary) -> [String: Int] {
        let columns = Workout.workoutColumns(Workout.sportEntry(sport), keys: keys)
        let t = HealthScopeTrackers.workout("T", sport: sport, columns.map(JSONValue.object))
        var out: [String: Int] = [:]
        for cell in Workout.importFields(t, s) {
            if let o = cell.objectValue, let key = o["key"]?.stringValue, case .int(let v)? = o["value"] { out[key] = v }
        }
        return out
    }

    /// A summary as it is copied: without its heart rate (I-81).
    static func copied(_ s: WorkoutSummary) -> WorkoutSummary {
        var s = s
        s.hr = nil
        s.hrMax = nil
        return s
    }

    @Test func cells() {
        let every = Workout.keys.map(\.rawValue)
        func defaults(_ id: SportID) -> [String] { Workout.sportEntry(id.rawValue).defaultColumns.map(\.rawValue) }
        let run = WorkoutSummary(distance: 10200.4, moving: 3130.4, elevation: 84.25, hr: 151.6, hrMax: 178, calories: 712.3)
        #expect(Self.cells("run", every, run)
            == ["distance": 10_200_400, "moving": 3130, "elevation": 84250, "hr": 152, "hrMax": 178, "calories": 712])
        #expect(Self.cells("run", every, Self.copied(run))
            == ["distance": 10_200_400, "moving": 3130, "elevation": 84250, "calories": 712])
        #expect(Self.cells("run", defaults(.run), Self.copied(run)) == ["distance": 10_200_400, "moving": 3130, "elevation": 84250])
        #expect(Self.cells("ride", defaults(.ride), WorkoutSummary(distance: 40500, moving: 5400.2, elevation: 312.7,
                                                                   cadence: 86.4, cadenceUnit: .rpm, calories: 980))
            == ["distance": 40_500_000, "moving": 5400, "elevation": 312_700, "cadence": 86])
        #expect(Self.cells("swim", defaults(.swim), WorkoutSummary(distance: 1500, moving: 1925.6, calories: 400))
            == ["distance": 1_500_000, "moving": 1926])
        // Indoors, with no distance.
        #expect(Self.cells("run", defaults(.run), WorkoutSummary(moving: 1800)) == ["moving": 1800])
        #expect(Self.cells("run", every, WorkoutSummary(elevation: 0, calories: 0)) == ["elevation": 0])
        #expect(Self.cells("run", every, WorkoutSummary(distance: 1000, moving: 360_000)) == ["distance": 1_000_000])
        // A ride's rpm never goes into a run's steps.
        #expect(Self.cells("run", every, WorkoutSummary(distance: 1000, cadence: 86, cadenceUnit: .rpm)) == ["distance": 1_000_000])
        #expect(Self.cells("run", ["distance"], WorkoutSummary(moving: 1800)).isEmpty)
        // Only the heart rate on: a row to show here, and nothing to copy (C-217).
        let beats = WorkoutSummary(distance: 10200.4, hr: 151.6)
        #expect(Self.cells("run", ["hr"], beats) == ["hr": 152] && Self.cells("run", ["hr"], Self.copied(beats)).isEmpty)
    }

    /// A straight line north from 51.5, -0.12: a point every 10 m and 3 s.
    static func line(_ count: Int) -> [GeoPoint] {
        let step = 10 / (6_371_000 * Double.pi / 180)
        return (0..<count).map { GeoPoint(lat: 51.5 + Double($0) * step, lon: -0.12, t: 1_765_528_200_000 + Double($0) * 3000) }
    }

    @Test func routes() throws {
        let line = Self.line(301)
        let clean = RouteValue(raw: ["polyline": "itjyH~lV_cB?", "trimmed": 500])
        #expect(WorkoutRoute.storedRoute(line, visibility: .public) == clean)
        #expect(WorkoutRoute.storedRoute(line, visibility: .private) == RouteValue(raw: ["polyline": "_riyH~lVsgD?"]))
        #expect(WorkoutRoute.storedRoute(line, visibility: nil) == nil)
        let short = Self.line(91)
        #expect(WorkoutRoute.storedRoute(short, visibility: .public) == nil)
        #expect(WorkoutRoute.storedRoute(short, visibility: .private) != nil)
        let still = line.map { GeoPoint(lat: 51.5, lon: -0.12, t: $0.t) }
        #expect(WorkoutRoute.storedRoute(still, visibility: .public) == nil
            && WorkoutRoute.storedRoute(still, visibility: .private) == nil)
        // Bad fixes and points out of order leave the public route as it was.
        let first = line[0].t!
        #expect(WorkoutRoute.storedRoute([GeoPoint(lat: 0, lon: 0, t: first - 3000)] + line, visibility: .public) == clean)
        #expect(WorkoutRoute.storedRoute(Array(line.reversed()), visibility: .public) == clean)
        let stale = GeoPoint(lat: 51.545, lon: -0.12, t: first - 120_000)
        #expect(WorkoutRoute.storedRoute([stale] + line, visibility: .public) == clean)
    }

    @Test func whatCannotComeIn() {
        func problem(_ s: WorkoutSummary) -> ImportProblem? { WorkoutFile.importProblem(s, cal: Self.cal) }
        let at = "2026-12-12T08:00:00.000Z"
        #expect(problem(WorkoutSummary(startedAt: at, moving: 0, calories: 300)) == .noFigures)
        #expect(problem(WorkoutSummary(startedAt: at, distance: 0, moving: 0, hr: 140)) == .noFigures)
        #expect(problem(WorkoutSummary(distance: 5000, moving: 1800)) == .noStart)
        #expect(problem(WorkoutSummary(startedAt: at, moving: 1)) == nil)
    }
}
