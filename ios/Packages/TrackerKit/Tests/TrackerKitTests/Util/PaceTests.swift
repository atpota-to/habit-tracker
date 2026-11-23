import Foundation
import Testing
import TrackerKit

private typealias F = JSAnalyticsFixture
private typealias G = JSGoalsFixture

/// utils/pace.js (04 §2.15): the row of 04 §5.15, then every row of
/// `js-goals-pace-<zone>.json` and the paces of `js-goals-accounts.json`,
/// which hold what the web's own functions answered.
@Suite struct PaceTests {
    private static let cal = JSCoreFixture.london
    private static let pace = Pace(cal: cal)

    private static func d(_ day: Int, _ hour: Int = 9) -> Date {
        cal.make(2026, 9, day, hour)
    }

    // MARK: - 04 §5.15

    /// A straight line: from 0 to 100 over 10 days, 5 gone, at 40.
    @Test func aStraightLine() {
        let p = Self.pace.targetPace(startValue: 0, targetValue: 100, startDate: Self.d(1), targetDate: Self.d(11), direction: "increase",
                                     current: 40, today: Self.d(6))
        #expect(p == TargetPace(hasPace: true, onPace: false, expectedToday: 50, requiredRate: 10, projectedFinishValue: 80,
                                deltaFromExpected: -10))
        // The same from the record's own strings.
        let iso = Self.pace.targetPace(startValue: 0, targetValue: 100, startDate: ISOTime.string(Self.d(1)),
                                       targetDate: ISOTime.string(Self.d(11)), direction: "increase", current: 40, today: Self.d(6))
        #expect(iso == p)
    }

    @Test func goingDownIsOnPaceAtOrUnderTheLine() {
        let p = Self.pace.targetPace(startValue: 80, targetValue: 70, startDate: Self.d(1), targetDate: Self.d(11), direction: "decrease",
                                     current: 74, today: Self.d(6))
        #expect(p == TargetPace(hasPace: true, onPace: true, expectedToday: 75, requiredRate: -1, projectedFinishValue: 68,
                                deltaFromExpected: -1))
        // Any direction but the exact `increase` is read as going down.
        let odd = Self.pace.targetPace(startValue: 80, targetValue: 70, startDate: Self.d(1), targetDate: Self.d(11), direction: "x",
                                       current: 74, today: Self.d(6))
        #expect(odd.onPace == true)
    }

    @Test func noPaceWithoutBothDates() {
        let none = TargetPace(hasPace: false, onPace: nil, expectedToday: nil, requiredRate: nil, projectedFinishValue: nil,
                              deltaFromExpected: nil)
        #expect(Self.pace.targetPace(targetValue: 100, startDate: nil, targetDate: Self.d(11), today: Self.d(6)) == none)
        #expect(Self.pace.targetPace(targetValue: 100, startDate: Self.d(1), targetDate: nil, today: Self.d(6)) == none)
        let text: String? = nil
        #expect(Self.pace.targetPace(targetValue: 100, startDate: text, targetDate: "2026-10-11", today: Self.d(6)) == none)
        #expect(Self.pace.projectPace(startDate: nil, targetDate: Self.d(11), today: Self.d(6)) == ProjectPaceResult(hasPace: false))
        #expect(Self.pace.projectPace(startDate: "2026-10-01", targetDate: text, today: Self.d(6)) == ProjectPaceResult(hasPace: false))
    }

    @Test func theSpanIsADayAtLeastAndTodayIsHeldInsideIt() {
        // The start and the target on one day: one day, and nothing gone.
        let same = Self.pace.targetPace(startValue: 0, targetValue: 100, startDate: Self.d(1), targetDate: Self.d(1), current: 40,
                                        today: Self.d(1))
        #expect(same == TargetPace(hasPace: true, onPace: true, expectedToday: 0, requiredRate: 100, projectedFinishValue: 40,
                                   deltaFromExpected: 40))
        // Past the target day the line stays at the target.
        let late = Self.pace.targetPace(startValue: 0, targetValue: 100, startDate: Self.d(1), targetDate: Self.d(11), current: 40,
                                        today: Self.d(25))
        #expect(late.expectedToday == 100)
        #expect(late.projectedFinishValue == 40)
        // Before the start nothing has gone.
        let early = Self.pace.projectPace(startDate: Self.d(10), targetDate: Self.d(20), actualPct: 0, today: Self.d(2))
        #expect(early == ProjectPaceResult(hasPace: true, onPace: true, expectedPct: 0))
    }

    @Test func daysAreLocalDays() {
        let p = Self.pace
        #expect(p.daysBetween(Self.d(1), Self.d(11)) == 10)
        #expect(p.daysBetween(Self.d(11), Self.d(1)) == -10)
        // The hour of the day does not count.
        #expect(p.daysBetween(Self.d(1, 23), Self.d(2, 0)) == 1)
        #expect(p.daysBetween(Self.d(1, 0), Self.d(1, 23)) == 0)
        // Across a change of clocks a day is 23 or 25 hours, and still one day.
        #expect(p.daysBetween(Self.cal.make(2026, 2, 28, 12), Self.cal.make(2026, 2, 30, 12)) == 2)
        #expect(p.daysBetween(Self.cal.make(2026, 9, 24, 12), Self.cal.make(2026, 9, 26, 12)) == 2)
        #expect(p.daysBetween(Self.cal.make(2026, 2, 29, 0), Self.cal.make(2026, 2, 29, 23)) == 0)
    }

    @Test func aProjectsPace() {
        let half = Self.pace.projectPace(startDate: Self.d(1), targetDate: Self.d(11), actualPct: 0.5, today: Self.d(6))
        #expect(half == ProjectPaceResult(hasPace: true, onPace: true, expectedPct: 0.5))
        let behind = Self.pace.projectPace(startDate: Self.d(1), targetDate: Self.d(11), actualPct: 0.25, today: Self.d(6))
        #expect(behind == ProjectPaceResult(hasPace: true, onPace: false, expectedPct: 0.5))
        // The same from the record's strings.
        let iso = Self.pace.projectPace(startDate: ISOTime.string(Self.d(1)), targetDate: ISOTime.string(Self.d(11)), actualPct: 0.25,
                                        today: Self.d(6))
        #expect(iso == behind)
    }

    /// Text that is no date is an Invalid Date in the JS: the pace is
    /// there, in NaN, and not on pace.
    @Test func aDateThatIsNoDate() {
        let p = Self.pace.targetPace(startValue: 0, targetValue: 100, startDate: "nonsense", targetDate: "2026-10-11", current: 40,
                                     today: Self.d(6))
        #expect(p.hasPace)
        #expect(p.onPace == false)
        #expect(p.expectedToday?.isNaN == true)
        #expect(p.requiredRate?.isNaN == true)
        #expect(p.projectedFinishValue?.isNaN == true)
        #expect(p.deltaFromExpected?.isNaN == true)
        let project = Self.pace.projectPace(startDate: "2026-10-01", targetDate: "", actualPct: 1, today: Self.d(6))
        #expect(project.hasPace)
        #expect(project.onPace == false)
        #expect(project.expectedPct?.isNaN == true)
    }

    /// A pace over a date that is no date holds NaN, and is still equal to
    /// itself: a view that watches it sees no change on every pass.
    @Test func aPaceThatHoldsNaNIsEqualToItself() {
        let p = Self.pace.targetPace(startValue: 0, targetValue: 100, startDate: "soon", targetDate: "2026-10-11", current: 40,
                                     today: Self.d(6))
        let again = p
        #expect(p.expectedToday?.isNaN == true)
        #expect(p == again && p.hashValue == again.hashValue)
        #expect(Set([p, again]).count == 1)
        #expect(jsInt(saturating: p.expectedToday ?? 0) == 0)
        let project = Self.pace.projectPace(startDate: "soon", targetDate: "2026-10-11", actualPct: 1, today: Self.d(6))
        let projectAgain = project
        #expect(project.expectedPct?.isNaN == true)
        #expect(project == projectAgain && project.hashValue == projectAgain.hashValue)
        #expect(Set([project, projectAgain]).count == 1)
    }

    /// The equalities are written out by hand (for NaN), so every field
    /// has to be in them.
    @Test func everyFieldOfAPaceCountsInItsEquality() {
        let base = TargetPace(hasPace: true, onPace: true, expectedToday: 50, requiredRate: 10, projectedFinishValue: 80,
                              deltaFromExpected: -10)
        var variants: [TargetPace] = []
        func change(_ edit: (inout TargetPace) -> Void) {
            var copy = base
            edit(&copy)
            variants.append(copy)
        }
        change { $0.hasPace = false }
        change { $0.onPace = false }
        change { $0.onPace = nil }
        change { $0.expectedToday = 51 }
        change { $0.expectedToday = nil }
        change { $0.expectedToday = .nan }
        change { $0.requiredRate = 11 }
        change { $0.requiredRate = nil }
        change { $0.requiredRate = .nan }
        change { $0.projectedFinishValue = 81 }
        change { $0.projectedFinishValue = nil }
        change { $0.projectedFinishValue = .nan }
        change { $0.deltaFromExpected = -11 }
        change { $0.deltaFromExpected = nil }
        change { $0.deltaFromExpected = .nan }
        for variant in variants {
            #expect(variant != base, "\(variant)")
            #expect(variant == variant, "\(variant)")
        }
        #expect(Set(variants + variants + [base]).count == 16)

        let project = ProjectPaceResult(hasPace: true, onPace: true, expectedPct: 0.5)
        let others = [
            ProjectPaceResult(hasPace: false, onPace: true, expectedPct: 0.5),
            ProjectPaceResult(hasPace: true, onPace: false, expectedPct: 0.5),
            ProjectPaceResult(hasPace: true, onPace: nil, expectedPct: 0.5),
            ProjectPaceResult(hasPace: true, onPace: true, expectedPct: 0.25),
            ProjectPaceResult(hasPace: true, onPace: true, expectedPct: nil),
            ProjectPaceResult(hasPace: true, onPace: true, expectedPct: .nan),
        ]
        for other in others {
            #expect(other != project, "\(other)")
            #expect(other == other, "\(other)")
        }
        #expect(Set(others + others + [project]).count == 7)
    }

    @Test func aTrackersPace() {
        func tracker(_ value: JSONObject) -> TrackerRef { G.tracker("number", value) }
        let start = ISOTime.string(Self.d(1))
        let end = ISOTime.string(Self.d(11))
        let weight = tracker(["scale": 1, "startDate": .string(start),
                              "goal": ["type": "reach", "targetValue": 700, "startValue": 800, "direction": "decrease", "deadline": .string(end)]])
        let p = Self.pace.targetPace(for: weight, current: 74, today: Self.d(6))
        #expect(p == TargetPace(hasPace: true, onPace: true, expectedToday: 75, requiredRate: -1, projectedFinishValue: 68,
                                deltaFromExpected: -1))

        // The record's `targetDate` stands in for a deadline.
        let dated = tracker(["startDate": .string(start), "targetDate": .string(end), "goal": ["type": "reach", "targetValue": 100]])
        #expect(Self.pace.targetPace(for: dated, current: 40, today: Self.d(6)).expectedToday == 50)

        // No pace: another kind of goal, no target, no start, nothing to be there by, a date that is no string.
        let none = TargetPace(hasPace: false)
        #expect(Self.pace.targetPace(for: tracker(["startDate": .string(start), "targetDate": .string(end),
                                                   "goal": ["type": "limit", "targetValue": 100]]), today: Self.d(6)) == none)
        #expect(Self.pace.targetPace(for: tracker(["startDate": .string(start), "targetDate": .string(end), "goal": ["type": "reach"]]),
                                     today: Self.d(6)) == none)
        #expect(Self.pace.targetPace(for: tracker(["targetDate": .string(end), "goal": ["type": "reach", "targetValue": 100]]),
                                     today: Self.d(6)) == none)
        #expect(Self.pace.targetPace(for: tracker(["startDate": .string(start), "goal": ["type": "reach", "targetValue": 100]]),
                                     today: Self.d(6)) == none)
        #expect(Self.pace.targetPace(for: tracker(["startDate": 1790841600000, "targetDate": .string(end),
                                                   "goal": ["type": "reach", "targetValue": 100]]), today: Self.d(6)) == none)
        #expect(Self.pace.targetPace(for: tracker([:]), today: Self.d(6)) == none)
    }

    // MARK: - The web's own answers

    /// A date of a row: an instant (ms), a string, or none.
    private static func date(_ value: JSONValue?) -> Date? {
        value?.intValue.map(JSCoreFixture.date(ms:))
    }

    /// The same as the ISO string the JS would read to the same Date.
    private static func stamp(_ value: JSONValue?) -> String? {
        value?.stringValue ?? date(value).map(ISOTime.string)
    }

    @Test(arguments: JSGoalsFixture.zones)
    func everyRowOfThePaceFixture(zone: String) throws {
        let (fixture, cal, zoneData, tz) = try G.loadZone("js-goals-pace-\(zone)")
        let pace = Pace(cal: cal)
        var m = Mismatches()

        for row in try F.lists(fixture["days"]) {
            let a = try F.int(row[0])
            let b = try F.int(row[1])
            m.check(pace.daysBetween(JSCoreFixture.date(ms: a), JSCoreFixture.date(ms: b)), try F.int(row[2]), "\(zone) daysBetween(\(a), \(b))",
                    zoneDataDiffers: zoneData.differs(near: a) || zoneData.differs(near: b))
        }
        for (index, row) in try F.rows(fixture["target"]).enumerated() {
            let today = try F.int(row["today"])
            let startValue = try F.number(row["startValue"])
            let targetValue = try F.number(row["targetValue"])
            let current = try F.number(row["current"])
            let direction = try F.string(row["direction"])
            let got: TargetPace
            if row["startDate"]?.stringValue != nil || row["targetDate"]?.stringValue != nil {
                got = pace.targetPace(startValue: startValue, targetValue: targetValue, startDate: Self.stamp(row["startDate"]),
                                      targetDate: Self.stamp(row["targetDate"]), direction: direction, current: current,
                                      today: JSCoreFixture.date(ms: today))
            } else {
                got = pace.targetPace(startValue: startValue, targetValue: targetValue, startDate: Self.date(row["startDate"]),
                                      targetDate: Self.date(row["targetDate"]), direction: direction, current: current,
                                      today: JSCoreFixture.date(ms: today))
            }
            m.checkLines([G.line(got)], [try G.paceLine(row["r"])], "\(zone) target[\(index)] \(row)",
                         zoneDataDiffers: zoneData.differs(near: today))
        }
        for (index, row) in try F.rows(fixture["tracker"]).enumerated() {
            let today = try F.int(row["today"])
            let tracker = G.tracker("number", try F.object(row["v"]))
            let got = pace.targetPace(for: tracker, current: try F.number(row["current"]), today: JSCoreFixture.date(ms: today))
            m.checkLines([G.line(got)], [try G.paceLine(row["r"])], "\(zone) tracker[\(index)] \(row)",
                         zoneDataDiffers: zoneData.differs(near: today))
        }
        for (index, row) in try F.rows(fixture["project"]).enumerated() {
            let today = try F.int(row["today"])
            let actualPct = try F.number(row["actualPct"])
            let got: ProjectPaceResult
            if row["startDate"]?.stringValue != nil || row["targetDate"]?.stringValue != nil {
                got = pace.projectPace(startDate: Self.stamp(row["startDate"]), targetDate: Self.stamp(row["targetDate"]), actualPct: actualPct,
                                       today: JSCoreFixture.date(ms: today))
            } else {
                got = pace.projectPace(startDate: Self.date(row["startDate"]), targetDate: Self.date(row["targetDate"]), actualPct: actualPct,
                                       today: JSCoreFixture.date(ms: today))
            }
            let want = try F.list(row["r"])
            m.checkLines(["\(G.flag(got.hasPace)) | \(G.flag(got.onPace)) | \(F.text(got.expectedPct))"],
                         ["\(G.flag(try F.bool(want[0]))) | \(G.flag(want[1].boolValue)) | \(F.text(try F.num(want[2])))"],
                         "\(zone) project[\(index)] \(row)", zoneDataDiffers: zoneData.differs(near: today))
        }
        m.report("pace.js in \(zone)", tz: tz)
        G.note("pace.js in \(zone)", m)
        #expect(m.checked > (zone == "london" ? 280 : 100), "the pace fixture has lost rows (\(m.checked) checked)")
    }

    @Test func twoWholeAccounts() throws {
        let answers = try G.load("js-goals-accounts")
        let engine = GoalEngine(cal: Self.cal)
        var m = Mismatches()
        func check(_ account: String, _ data: (trackers: [TrackerRef], entries: [String: [EntryRef]]), _ answers: JSONObject) throws {
            let now = JSCoreFixture.date(ms: try F.int(answers["now"]))
            let byURI = try F.object(answers["trackers"])
            for tracker in data.trackers {
                let want = try F.object(byURI[tracker.uri])
                // As the page does: the reading is the goal's own.
                let current = engine.deriveGoalStatus(tracker, entries: data.entries[tracker.uri] ?? [], now: now).current ?? 0
                m.checkLines([G.line(Self.pace.targetPace(for: tracker, current: current, today: now))], [try G.paceLine(want["targetPace"])],
                             "\(account) \(tracker.tracker.name) targetPaceForTracker")
            }
        }
        let models = try G.other("models-fixture")
        try check("models", try G.account(models["trackers"], models["entriesByTracker"]), try F.object(answers["models"]))
        let preview = try F.object(try G.other("preview-london-2026-10-18T2020")["variants"])
        for (variant, answer) in try F.object(answers["preview"]) {
            let snapshot = try F.object(preview[variant]?.objectValue?["snapshot"])
            try check("preview \(variant)", try G.account(snapshot["trackers"], snapshot["entriesByTracker"]), try F.object(answer))
        }
        m.report("pace.js over whole accounts")
        #expect(m.checked > 30, "the accounts fixture has lost rows (\(m.checked) checked)")
    }
}
