import Foundation
import Testing
import TrackerKit

/// `Completions` (04 §2.18.3, §3.8): completions.js's snapshot, the events
/// between two and their titles, with 04 §5.17's vectors (check-tracker-models'
/// "completions" group) and the web's answers over accounts whose entries
/// change step by step (`js-projects-completions.json`).
@Suite struct CompletionsTests {
    private typealias F = JSAnalyticsFixture
    private typealias X = JSProjectsFixture
    private static let cal = X.london
    private static let completions = Completions(cal: cal)

    private static func entry(_ tracker: TrackerRef, _ date: String, _ value: JSONValue, rkey: String) -> EntryRef {
        JSSmallFixture.record(.entry, rkey: rkey, value: [
            "tracker": .string(tracker.uri), "trackerKind": .string(tracker.substrate?.rawValue ?? ""), "date": .string(date), "value": value,
        ])
    }

    private static func tracker(_ trackers: [TrackerRef], _ rkey: String) throws -> TrackerRef {
        try #require(trackers.first { $0.rkey == rkey })
    }

    // MARK: - 04 §5.17

    @Test func theFirstSnapshotCelebratesNothing() throws {
        let (trackers, entries, now) = try X.models()
        let s0 = Self.completions.snapshot(trackers, entries, now: now)
        #expect(Completions.events(prev: nil, next: s0, trackers: trackers).isEmpty)
        #expect(Completions.events(prev: s0, next: s0, trackers: trackers).isEmpty, "nothing changed, nothing new")
        let old = try Self.tracker(trackers, "old")
        let floss = try Self.tracker(trackers, "floss")
        #expect(s0.met[old.uri] == nil && !s0.order.contains(old.uri), "archived trackers are skipped")
        #expect(s0.streaks[floss.uri] != nil, "yes-or-no streaks are watched")
        // Every live tracker once, in the order given.
        #expect(s0.order == trackers.filter { $0.value["archivedAt"] == nil }.map(\.uri))
    }

    @Test func aGoalMetAndTheProjectItFinishesAreCompletions() throws {
        let (trackers, entries, now) = try X.models()
        let kitchen = try Self.tracker(trackers, "kitchen")
        let water = try Self.tracker(trackers, "water")
        // The kitchen with every manual step done; its linked step is water's goal.
        var allDone = kitchen
        allDone.value["milestones"] = .array((kitchen.value["milestones"]?.arrayValue ?? []).map { item in
            guard var m = item.objectValue, m["trackerUri"] == nil else { return item }
            m["done"] = true
            return .object(m)
        })
        let before = trackers.filter { $0.uri != kitchen.uri } + [allDone]
        let today = Self.cal.dayKey(now)
        var waterLow = entries
        waterLow[water.uri] = [Self.entry(water, today, 3, rkey: "low")]
        var waterHigh = entries
        waterHigh[water.uri] = [Self.entry(water, today, 8, rkey: "high")]
        let a = Self.completions.snapshot(before, waterLow, now: now)
        let b = Self.completions.snapshot(before, waterHigh, now: now)
        let events = Completions.events(prev: a, next: b, trackers: before)
        #expect(events.contains(CompletionEvent(kind: .goal, uri: water.uri)), "a goal met is a completion: \(events)")
        #expect(events.contains(CompletionEvent(kind: .project, uri: kitchen.uri)), "a linked step finishing the project is a completion")
    }

    /// The bench dates these from the real clock; here from `now`, which is
    /// the clock the Swift reads (04 §6 question 4).
    @Test func aStreakMilestoneIsACompletion() throws {
        let (trackers, _, now) = try X.models()
        let floss = try Self.tracker(trackers, "floss")
        let day = { (n: Int) in Self.cal.dayKey(Self.cal.addingDays(n, to: now)) }
        let two = [Self.entry(floss, day(-2), 1, rkey: "a"), Self.entry(floss, day(-1), 1, rkey: "b")]
        let three = two + [Self.entry(floss, day(0), 1, rkey: "c")]
        let sa = Self.completions.snapshot([floss], [floss.uri: two], now: now)
        let sb = Self.completions.snapshot([floss], [floss.uri: three], now: now)
        #expect(sa.streaks[floss.uri] == 0 && sb.streaks[floss.uri] == 3)
        let events = Completions.events(prev: sa, next: sb, trackers: [floss])
        #expect(events.contains(CompletionEvent(kind: .streak, uri: floss.uri, milestone: 3)), "\(events)")
    }

    @Test func aTrackerFirstSeenCompleteIsNotATransition() throws {
        let (trackers, entries, now) = try X.models()
        let water = try Self.tracker(trackers, "water")
        var waterHigh = entries
        waterHigh[water.uri] = [Self.entry(water, Self.cal.dayKey(now), 8, rkey: "high")]
        let fresh = Self.completions.snapshot([water], waterHigh, now: now)
        #expect(fresh.met[water.uri] == true)
        #expect(Completions.events(prev: CompletionSnapshot(), next: fresh, trackers: [water]).isEmpty)
    }

    /// A project that reads a full 100% while a step cannot be told is not
    /// complete: a weight of 1e17 swallows a weight of 1 in a double, and
    /// Node says the same (`{ percent: 1, indeterminate: true }`, met false).
    @Test func anIndeterminateProjectIsNeverComplete() {
        let notes = X.tracker("list", "n", ["name": "N", "goal": ["type": "reach", "basis": "count", "aggregation": "sum", "targetValue": 2]])
        let p = X.project(["milestones": [["id": "a", "weight": 1e17, "done": true], ["id": "b", "trackerUri": .string(notes.uri)]]])
        let now = Self.cal.make(2026, 9, 18, 20, 20)
        let progress = Self.completions.project.projectProgress(p, trackers: [notes, p], now: now)
        #expect(progress.percent == 1 && progress.indeterminate)
        let snap = Self.completions.snapshot([notes, p], [:], now: now)
        #expect(snap.order == [notes.uri, p.uri] && snap.met == [notes.uri: false, p.uri: false], "\(snap.met)")
    }

    @Test func titlesWithNoExclamationMarks() {
        #expect(Completions.title(CompletionEvent(kind: .goal, uri: "u")) == "Goal reached")
        #expect(Completions.title(CompletionEvent(kind: .project, uri: "u")) == "Project complete")
        #expect(Completions.title(CompletionEvent(kind: .streak, uri: "u", milestone: 7)) == "7-day streak")
        #expect(Completions.title(nil) == "Goal reached")
        #expect(Completions.title(CompletionEvent(kind: .streak, uri: "u")) == "undefined-day streak")
    }

    // MARK: - The web's answers

    @Test func theWebsAnswersOverChangingAccounts() throws {
        let fixture = try X.load("js-projects-completions")
        var m = Mismatches()
        var states = 0
        for (s, scenario) in try F.rows(fixture["scenarios"]).enumerated() {
            let trackers = try X.records(scenario["trackers"])
            let byUri = Dictionary(trackers.map { ($0.uri, $0) }, uniquingKeysWith: { first, _ in first })
            var prev: CompletionSnapshot?
            for (k, state) in try F.rows(scenario["states"]).enumerated() {
                states += 1
                let row = "scenario \(s), state \(k)"
                let now = JSCoreFixture.date(ms: try F.int(state["now"]))
                var entries: [String: [EntryRef]] = [:]
                for (uri, pairs) in try F.object(state["entries"]) {
                    let tracker = try #require(byUri[uri])
                    entries[uri] = try F.lists(pairs).enumerated().map { index, pair in
                        Self.entry(tracker, try F.string(pair[0]), pair[1], rkey: "s\(s)k\(k)e\(index)")
                    }
                }
                let snap = Self.completions.snapshot(trackers, entries, now: now)
                let met = try F.lists(state["met"])
                m.check(snap.order, try met.map { try F.string($0[0]) }, "\(row): the order of met")
                m.check(snap.order.map { snap.met[$0] ?? false }, try met.map { try F.bool($0[1]) }, "\(row): met")
                let streaks = try F.lists(state["streaks"])
                m.check(snap.streaks, Dictionary(uniqueKeysWithValues: try streaks.map { (try F.string($0[0]), try F.int($0[1])) }), "\(row): streaks")
                let events = Completions.events(prev: prev, next: snap, trackers: trackers)
                let want = try F.lists(state["events"]).map { "\(try F.string($0[0])) \(try F.string($0[1])) \($0[2].intValue.map(String.init) ?? "-")" }
                m.check(events.map { "\($0.kind.rawValue) \($0.uri) \($0.milestone.map(String.init) ?? "-")" }, want, "\(row): events")
                m.check(events.map(Completions.title), try F.list(state["titles"]).map { try F.string($0) }, "\(row): titles")
                m.check(Completions.events(prev: CompletionSnapshot(), next: snap, trackers: trackers).count, try F.int(state["fromEmpty"]),
                        "\(row): against an empty snapshot")
                prev = snap
            }
        }
        for cell in try F.lists(fixture["titles"]) {
            let kind = cell[0].stringValue.flatMap(CompletionKind.init(rawValue:))
            // A kind the port has no case for reads as none, as the JS's `else` does.
            let event = kind.map { CompletionEvent(kind: $0, uri: "u", milestone: cell[1].intValue) }
            m.check(Completions.title(event), try F.string(cell[2]), "completionTitle of \(cell)")
        }
        m.report("completions.js over changing accounts")
        X.note("completions.js over changing accounts", m)
        if X.committed { #expect(states == 84, "the completions fixture has lost states (\(states))") }
    }
}
