// A workout's week and the head of a tracker's page (docs/ios/port/
// 05-utils-trackers.md §5.5, §5.5.1; check-trackers.mjs). UTC, Sunday 18
// October 2026, 20:20.

import Foundation
import Testing
@testable import TrackerKit

@Suite struct TrackerPageHeadTests {
    typealias B = PageBench
    private let bench = PageBench.metric

    // MARK: A workout's week

    @Test func aWorkoutsWeek() throws {
        let run = B.workout(), runs = B.runs
        let w = try #require(bench.week(run, runs))
        #expect(w == WorkoutWeek(hasDistance: true, held: false, distance: WorkoutDistance(value: "27.5", unit: "km", text: "27.5 km"),
                                 count: 3, countText: "3 runs", goal: nil, streak: nil, lastDate: "2026-10-17"))
        let last = try #require(bench.week(run, runs, offset: -1))
        #expect("\(last.distance?.text ?? "") · \(last.countText)" == "26.7 km · 4 runs")
        #expect(last.lastDate == "2026-10-17", "the latest of any week")
        let a = try PageAccount.load("default")
        #expect(try bench.week(a.t("Strength"), a.e("Strength")) == nil && bench.week(a.t("Run"), a.e("Run")) == nil)
        #expect(bench.week(run, []) == WorkoutWeek(hasDistance: true, held: false,
                                                   distance: WorkoutDistance(value: "0", unit: "km", text: "0 km"), count: 0,
                                                   countText: "0 runs", goal: nil, streak: nil, lastDate: nil))
        #expect(PageBench.imperial.week(run, runs)?.distance == WorkoutDistance(value: "17.09", unit: "mi", text: "17.09 mi"))
        // The owner's pin is read by the owner alone.
        var pinned = run
        pinned.value["fields"] = .array((run.value["fields"]?.arrayValue ?? []).map { f in
            guard var o = f.objectValue, o["key"] == "distance" else { return f }
            o["unitOverride"] = "mi"
            return .object(o)
        })
        #expect(bench.week(pinned, runs)?.distance?.text == "17.09 mi")
        #expect(PageBench.theirs.week(pinned, runs)?.distance?.text == "27.5 km")
    }

    @Test func aWorkoutsWeeklyGoals() throws {
        let goal = try #require(bench.week(B.reach, B.half)?.goal)
        #expect(goal == WorkoutGoal(current: "17.3", target: "40 km", progress: 17.3 / 40, left: "22.7 km", met: false))
        let over = B.half + [B.row(3, "2026-10-17", 25, 7000)]
        let met = try #require(bench.week(B.reach, over)?.goal)
        #expect(met.met && met.left.isEmpty && met.progress == 1)
        #expect(bench.week(B.three, B.runs)?.streak == WorkoutStreak(done: 3, of: 3))
        // A week back, the goal still sums everything since that Monday, as the web does.
        #expect(bench.week(B.reach, B.half, offset: -1)?.goal?.current == "17.3")
        let weekly = B.workout("run", "Running", ["goal": ["type": "streak", "cadence": ["frequency": "weekly"]]])
        #expect(bench.week(weekly, B.runs)?.streak == WorkoutStreak(done: 3, of: 1))
        let daily = B.workout("run", "Running", ["goal": ["type": "streak", "cadence": ["frequency": "daily"]]])
        #expect(bench.week(daily, B.runs)?.streak == nil)
    }

    @Test func aWorkoutWithoutItsDistance() throws {
        let off = try #require(bench.week(B.timed, B.undistanced))
        #expect(!off.hasDistance && off.distance == nil && off.count == 3)
        let held = try #require(bench.week(B.priv, B.undistanced))
        #expect(held.held && held.distance == nil && held.goal == nil && held.count == 3)
        let nowhere = ProjectContext(trackers: [], entriesByTracker: [:], partsState: PartsState(read: false, reachable: false))
        #expect(bench.week(B.priv, B.undistanced, nowhere)?.held == true, "nor where the parts can't be read")
        // Rows carrying their parts, as the owner's joined rows do.
        let joined = B.runs.map { e in
            B.joined(e, part: ["fields": .array((e.value["fields"]?.arrayValue ?? []).filter { $0.objectValue?["key"] == "distance" })])
        }
        #expect(bench.week(B.priv, joined)?.distance?.text == "27.5 km")
        let read = try #require(bench.week(B.priv, B.undistanced, B.read))
        #expect(!read.held && read.distance?.text == "0 km", "the public rows read as they are")
    }

    @Test func aWorkoutsRow() throws {
        let run = B.workout(), runs = B.runs
        #expect(bench.rowWords(run, runs) == "27.5 km this week")
        #expect(PageBench.imperial.rowWords(run, runs) == "17.09 mi this week")
        #expect(bench.rowWords(B.reach, B.half) == "17.3 of 40 km this week")
        #expect(bench.rowWords(B.three, Array(runs.dropLast())) == "2 of 3 runs this week")
        #expect(bench.rowWords(B.timed, B.undistanced) == "3 runs this week")
        #expect(bench.rowWords(run, []) == "No runs yet")
        #expect(bench.rowWords(run, [B.row(1, "2026-09-20", 8, 2600)]) == "0 km this week")
        #expect(bench.rowWords(B.priv, B.undistanced) == "", "never a 0 that reads as none")
        #expect(bench.rowWords(B.workout("swim", "Pool swims"), [B.row(1, "2026-10-14", 1.5, 1680), B.row(2, "2026-10-16", 1, 1200)])
            == "2,500 m this week")
        let a = try PageAccount.load("default")
        #expect(try bench.rowWords(a.t("Strength"), a.e("Strength")) == nil && bench.rowWords(a.t("Run"), a.e("Run")) == nil)
    }
}
