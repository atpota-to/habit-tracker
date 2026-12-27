// A tracker Apple Health fills in reads like a connected one: a check-in never
// asks it, counts it or offers it (docs/ios/port/00-conventions.md C-8, C-214;
// 25-health-opt-in.md §7), whether its link is in the record or, for a
// sensitive type, only on this device. One that only saves is asked as ever,
// and so is a workout, whose rows are answered by hand beside the ones that
// come in.

import Foundation
import Testing
@testable import TrackerKit

@Suite struct CheckinHealthTests {
    typealias B = CheckinBench
    typealias S = CheckinSetup

    /// Where a tracker's link is kept.
    enum Kept: String, CaseIterable { case record, device }

    static func link(_ direction: String, _ metric: String = "steps") -> JSONObject {
        ["metric": .string(metric), "direction": .string(direction)]
    }

    /// `t` linked: its record's own link, or this device's.
    static func linked(_ t: TrackerRef, _ direction: String, _ kept: Kept) -> (tracker: TrackerRef, health: [String: HealthDeviceEntry]) {
        switch kept {
        case .record:
            var t = t
            t.value["health"] = .object(link(direction))
            return (t, [:])
        case .device:
            let entry = HealthDeviceEntry(syncHere: true, metric: "stateOfMind", localLink: link(direction, "stateOfMind"))
            return (t, [t.uri: entry])
        }
    }

    static let evening = B.checkin("evening", ["kind": "times", "count": 1], name: "Evening", trackers: B.u(B.water, B.mood, B.run))
    static let workout = B.tracker("dataset", "running", [
        "name": "Running", "entryMode": "workout", "sport": "run", "fields": [["key": "distance", "label": "Distance", "type": "number"]],
    ])
    static let now = B.at(B.TODAY, "20:20")

    static func trackers(_ t: TrackerRef) -> [TrackerRef] { B.TRACKERS.filter { $0.uri != t.uri } + [t] }

    /// How many the evening asks, as each screen counts them: the queue, its
    /// numbers, Home, the sidebar, Trackers, the flow and the setup.
    static func asked(_ trackers: [TrackerRef], _ health: [String: HealthDeviceEntry], _ c: CheckinDef = evening) -> [String: Int] {
        let config = CheckinsValue(raw: ["checkins": [.object(c.raw)]]), devices = ["evening": B.devE], model = B.model
        let askable = CheckinModel.askable(trackers, health: health)
        let home = HomeModel.homeCheckins(config, devices: .map(devices), trackers: trackers, health: health, now: now, cal: B.london)
        let groups = BoardGroups.checkinGroups(trackers, checkins: config, health: health, now: now, cal: B.london, device: { devices[$0] })
        let byUri = Dictionary(uniqueKeysWithValues: trackers.map { ($0.uri, $0) })
        return [
            "queue": model.queueFor(c, occurrence: nil, trackers: askable, entriesByTracker: [:], later: [], day: B.TODAY).count,
            "progress": model.progressFor(c, occurrence: nil, trackers: askable, entriesByTracker: [:], later: [], day: B.TODAY).total,
            "home": home.hero?.toGo ?? 0,
            "pending": home.pending.count,
            "sidebar": NextCheckin.summary(config, devices: .map(devices), records: [], trackers: trackers, health: health,
                                           entriesByTracker: [:], now: now, cal: B.london)?.toGo ?? 0,
            "trackers": groups.first { $0.checkinId == "evening" }?.toGo ?? 0,
            "setup": S.askedTrackers(c, byUri, health: health).count,
            "draft": S.trackerCounts(c.trackers ?? [], byUri, health: health).asked,
        ]
    }

    @Test(arguments: Kept.allCases, ["read", "both"])
    func oneItFillsInIsNeverAsked(_ kept: Kept, _ direction: String) {
        let (run, health) = Self.linked(B.run, direction, kept)
        let counts = Self.asked(Self.trackers(run), health)
        #expect(counts.allSatisfy { $0.value == 2 }, "\(counts)")
        // Alone in a check-in, it leaves nothing to ask.
        let only = B.checkin("evening", ["kind": "times", "count": 1], name: "Evening", trackers: [run.uri])
        #expect(Self.asked(Self.trackers(run), health, only).allSatisfy { $0.value == 0 })
    }

    @Test(arguments: Kept.allCases)
    func oneItOnlySavesIsAsked(_ kept: Kept) {
        let (run, health) = Self.linked(B.run, "write", kept)
        let counts = Self.asked(Self.trackers(run), health)
        #expect(counts.allSatisfy { $0.value == 3 }, "\(counts)")
    }

    @Test func aWorkoutIsAsked() {
        let (running, _) = Self.linked(Self.workout, "read", .record)
        let c = B.checkin("evening", ["kind": "times", "count": 1], name: "Evening", trackers: [running.uri])
        #expect(Self.asked(B.TRACKERS + [running], [:], c).allSatisfy { $0.value == 1 })
    }

    /// Drawn under its check-in still, as a connected one is.
    @Test func trackersStillDrawsIt() throws {
        let (run, _) = Self.linked(B.run, "read", .record)
        let group = try #require(BoardGroups.checkinGroups(Self.trackers(run), checkins: CheckinsValue(raw: ["checkins": [.object(Self.evening.raw)]]),
                                                           health: [:], now: Self.now, cal: B.london, device: { _ in B.devE }).first)
        #expect(group.trackers.map(\.uri) == B.u(B.water, B.mood, B.run) && group.meta == "20:30 · 2 to go")
    }

    // MARK: The setup

    @Test(arguments: Kept.allCases)
    func theSetupSaysWhy(_ kept: Kept) throws {
        let (run, health) = Self.linked(B.run, "read", kept)
        let all = Self.trackers(run), by = Dictionary(uniqueKeysWithValues: all.map { ($0.uri, $0) })
        let why = "Logs itself from Apple Health, so a check-in doesn’t ask it"
        #expect(S.notAskedWhy(run, device: health[run.uri]) == why && !S.canAsk(run, device: health[run.uri]))
        let off = try #require(S.trackerChoices(all, included: [], health: health).first { $0.uri == run.uri })
        #expect(off.blocked == .connected && off.connected && off.why == why)
        // One already in it can be taken out, and never put back.
        #expect(try #require(S.trackerChoices(all, included: [run.uri], health: health).first { $0.uri == run.uri }).blocked == nil)
        #expect(S.toggleIn([], uri: run.uri, on: true, by, health: health).isEmpty)
        #expect(S.toggleIn([run.uri], uri: run.uri, on: false, by, health: health).isEmpty)
        let row = try #require(S.orderRows(B.u(B.water, B.run), by, health: health).last)
        #expect(row.connected && !row.asked && row.why == why)
        #expect(S.checkinRow(Self.evening, device: B.devE, byUri: by, health: health).subtitle == "Every day at 20:30 · 2 trackers")

        let (saved, savedHere) = Self.linked(B.run, "write", kept)
        #expect(S.notAskedWhy(saved, device: savedHere[saved.uri]).isEmpty && S.canAsk(saved, device: savedHere[saved.uri]))
    }

    @Test(arguments: Kept.allCases)
    func theSetupPageCountsWhatItAsks(_ kept: Kept) {
        let (run, health) = Self.linked(CheckinSetupStateTests.run, "read", kept)
        var world = CheckinSetupStateTests.World()
        world.trackers = [B.water, run]
        world.health = health
        let s = CheckinSetupStateTests.open("evening", world)
        #expect(s.asked == 1 && s.missing == 0 && s.health == health)
    }

    // MARK: The flow

    @MainActor @Test(arguments: Kept.allCases)
    func theFlowNeverShowsACardForIt(_ kept: Kept) {
        let bench = CheckinFlowEngineTests()
        let (run, health) = Self.linked(bench.run, "read", kept)
        let s = bench.store([bench.mood, run, bench.stretch]) { $0.health = health }
        #expect(s.engine.sequence.map(\.uri) == [bench.mood.uri, bench.stretch.uri])
        // With nothing else to ask there is no card, and no record is written.
        let alone = bench.store([run]) { $0.health = health }
        #expect(alone.engine.phase == .empty && alone.records.isEmpty)
    }
}
